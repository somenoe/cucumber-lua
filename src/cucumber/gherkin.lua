local DataTable = require("cucumber.data_table")
local i18n = require("cucumber.i18n")

local gherkin = {
  DataTable = DataTable,
}

local function split_cells(line)
  local cells, cell = {}, {}
  local escaped = false
  local text = line:match("^%s*(.-)%s*$") or line
  if text:sub(1, 1) == "|" then
    text = text:sub(2)
  end
  -- Strip unescaped trailing pipe
  local trailing_backslashes = 0
  if text:sub(-1) == "|" then
    local k = #text - 1
    while k >= 1 and text:sub(k, k) == "\\" do
      trailing_backslashes = trailing_backslashes + 1
      k = k - 1
    end
    if trailing_backslashes % 2 == 0 then
      text = text:sub(1, -2)
    end
  end
  for i = 1, #text do
    local char = text:sub(i, i)
    if escaped then
      cell[#cell + 1] = char == "n" and "\n" or char
      escaped = false
    elseif char == "\\" then
      escaped = true
    elseif char == "|" then
      cells[#cells + 1] = table.concat(cell):match("^%s*(.-)%s*$")
      cell = {}
    else
      cell[#cell + 1] = char
    end
  end
  if escaped then
    cell[#cell + 1] = "\\"
  end
  cells[#cells + 1] = table.concat(cell):match("^%s*(.-)%s*$")
  return cells
end

local function tags_from(line)
  local without_comment = line:gsub("%s+#.*$", "")
  local tags = {}
  for tag in without_comment:gmatch("@[^%s@#]+") do
    tags[#tags + 1] = tag
  end
  return tags
end

local function append_tags(target, tags)
  for _, tag in ipairs(tags) do
    target[#target + 1] = tag
  end
end

local function feature_error(path, line, message)
  return string.format("%s:%d: %s", path or "<string>", line, message)
end

local function match_colon_keyword(trimmed, keywords)
  for _, kw in ipairs(keywords or {}) do
    local prefix = kw .. ":"
    if trimmed:sub(1, #prefix) == prefix then
      local rest = trimmed:sub(#prefix + 1):match("^%s*(.-)%s*$")
      return kw, rest
    end
  end
  return nil
end

local BLOCK_KEYWORDS = {
  {kind = "feature", field = "feature"},
  {kind = "rule", field = "rule"},
  {kind = "background", field = "background"},
  {kind = "scenario_outline", field = "scenario_outline"},
  {kind = "scenario", field = "scenario"},
  {kind = "examples", field = "examples"},
}

local function match_block_keyword(trimmed, dialect)
  for _, entry in ipairs(BLOCK_KEYWORDS) do
    local kw, name = match_colon_keyword(trimmed, dialect[entry.field])
    if kw then
      return entry.kind, kw, name
    end
  end
  return nil
end

local function match_step_keyword(trimmed, dialect)
  if trimmed:sub(1, 2) == "* " or trimmed:sub(1, 2) == "*\t" then
    local rest = trimmed:sub(2):match("^%s*(.-)%s*$")
    if rest ~= "" then
      return "*", "*", rest
    end
  end
  local groups = {
    {primary = "Given", list = dialect.given},
    {primary = "When", list = dialect.when},
    {primary = "Then", list = dialect.then_},
    {primary = "And", list = dialect.and_},
    {primary = "But", list = dialect.but},
  }
  for _, group in ipairs(groups) do
    for _, kw in ipairs(group.list or {}) do
      if trimmed:sub(1, #kw) == kw then
        local rest = trimmed:sub(#kw + 1):match("^%s*(.-)%s*$")
        if rest ~= "" then
          local clean_kw = kw:match("^(.-)%s*$")
          return clean_kw, group.primary, rest
        end
      end
    end
  end
  return nil
end

local function split_lines(text)
  local lines = {}
  local normalized = (text or ""):gsub("^\239\187\191", ""):gsub("\r\n", "\n"):gsub("\r", "\n")
  for line in (normalized .. "\n"):gmatch("(.-)\n") do
    lines[#lines + 1] = line
  end
  if #lines > 0 and lines[#lines] == "" then
    lines[#lines] = nil
  end
  return lines
end

local function parse_doc_string(lines, i, indent, trimmed, current, path)
  local line_no = i
  if not current or not current.steps or not current.steps[#current.steps] then
    return nil, feature_error(path, line_no, "DocString without a step")
  end
  if current.current_examples then
    return nil, feature_error(path, line_no, "DocString not allowed after Examples")
  end
  local step = current.steps[#current.steps]
  if step.argument then
    return nil, feature_error(path, line_no, "Step already has an argument")
  end

  local delimiter = trimmed:sub(1, 3)
  local media = trimmed:sub(4):match("^%s*(.-)%s*$")
  local body = {}
  i = i + 1
  while i <= #lines and not lines[i]:match("^%s*" .. delimiter .. "%s*$") do
    body[#body + 1] = lines[i]
    i = i + 1
  end
  if i > #lines then
    return nil, feature_error(path, line_no, "unclosed DocString")
  end

  local escaped_delim = delimiter == '"""' and '\\"\\"\\"' or "\\`\\`\\`"
  for j, value in ipairs(body) do
    local leading = #(value:match("^(%s*)") or "")
    local dedented = value:sub(math.min(leading, indent) + 1)
    body[j] = dedented:gsub(escaped_delim, delimiter)
  end
  step.argument = {
    type = "doc_string",
    content_type = media ~= "" and media or nil,
    value = table.concat(body, "\n"),
    line = line_no,
  }
  return i + 1
end

local function parse_table_block(lines, i, current, path)
  local line_no = i
  if current and current.current_examples then
    local examples = current.current_examples
    local cells = split_cells(lines[i])
    if #examples.rows > 0 and #cells ~= #examples.rows[1].cells then
      return nil, feature_error(path, line_no, "inconsistent cell count in Examples table")
    end
    examples.rows[#examples.rows + 1] = {cells = cells, line = line_no}
    return i + 1, true
  end

  if not current or not current.steps or not current.steps[#current.steps] then
    return nil, feature_error(path, line_no, "DataTable without a step")
  end
  local step = current.steps[#current.steps]
  if step.argument then
    return nil, feature_error(path, line_no, "Step already has an argument")
  end

  local rows, expected_cols = {}, nil
  while i <= #lines do
    local row_trimmed = lines[i]:match("^%s*(.-)%s*$") or lines[i]
    if row_trimmed:sub(1, 1) == "|" then
      local cells = split_cells(lines[i])
      if expected_cols == nil then
        expected_cols = #cells
      elseif #cells ~= expected_cols then
        return nil, feature_error(path, i, "inconsistent cell count in DataTable")
      end
      rows[#rows + 1] = cells
      i = i + 1
    elseif row_trimmed:sub(1, 1) == "#" then
      i = i + 1
    else
      break
    end
  end
  step.argument = {type = "data_table", value = DataTable.new(rows), line = line_no}
  return i, false
end

local function finalize_scenarios(scenarios)
  for _, scenario in ipairs(scenarios or {}) do
    for _, examples in ipairs(scenario.examples or {}) do
      local rows = examples.rows
      if #rows > 0 then
        local header = rows[1].cells
        examples.header = header
        examples.data = {}
        for r = 2, #rows do
          local item = {line = rows[r].line, values = {}}
          for c, key in ipairs(header) do
            item.values[key] = rows[r].cells[c]
          end
          examples.data[#examples.data + 1] = item
        end
      else
        examples.header, examples.data = {}, {}
      end
    end
    scenario.current_examples = nil
  end
end

function gherkin.parse(text, path)
  local lines = split_lines(text)
  local dialect = i18n.get("en")
  local seen_content = false
  local feature, current, current_rule, pending_tags, description_target
  local i, last_primary = 1, nil

  while i <= #lines do
    local raw = lines[i]
    local trimmed = raw:match("^%s*(.-)%s*$") or raw
    local indent = #(raw:match("^(%s*)") or "")
    local line_no = i

    if trimmed == "" then
      i = i + 1
    elseif trimmed:sub(1, 1) == "#" then
      if not seen_content then
        local lang = trimmed:match("^#%s*language%s*:%s*([%w%-_]+)%s*$")
        if lang then
          local loaded = i18n.get(lang)
          if not loaded then
            return nil, feature_error(path, line_no, "unsupported language: " .. lang)
          end
          dialect = loaded
        end
      end
      i = i + 1
    elseif trimmed:sub(1, 1) == "@" then
      seen_content = true
      pending_tags = pending_tags or {}
      append_tags(pending_tags, tags_from(trimmed))
      i = i + 1
    elseif trimmed:match('^"""') or trimmed:match("^```") then
      seen_content = true
      local next_i, err = parse_doc_string(lines, i, indent, trimmed, current, path)
      if not next_i then return nil, err end
      i = next_i
    elseif trimmed:sub(1, 1) == "|" then
      seen_content = true
      local next_i, clear_desc_or_err = parse_table_block(lines, i, current, path)
      if not next_i then return nil, clear_desc_or_err end
      if clear_desc_or_err then description_target = nil end
      i = next_i
    else
      seen_content = true
      local kind, kw, name = match_block_keyword(trimmed, dialect)
      if kind == "feature" then
        if feature then
          return nil, feature_error(path, line_no, "multiple Feature declarations")
        end
        feature = {
          type = "feature",
          keyword = kw,
          name = name,
          line = line_no,
          path = path,
          tags = pending_tags or {},
          scenarios = {},
          rules = {},
        }
        current_rule, pending_tags, description_target, last_primary = nil, nil, feature, nil
        i = i + 1
      elseif kind == "rule" then
        if not feature then
          return nil, feature_error(path, line_no, "Rule before Feature")
        end
        local rule = {
          type = "rule",
          keyword = kw,
          name = name,
          line = line_no,
          tags = pending_tags or {},
          background = nil,
          scenarios = {},
        }
        feature.rules[#feature.rules + 1] = rule
        current_rule, current, pending_tags, description_target, last_primary = rule, nil, nil, rule, nil
        i = i + 1
      elseif kind == "background" then
        if not feature then
          return nil, feature_error(path, line_no, "Background before Feature")
        end
        if pending_tags and #pending_tags > 0 then
          return nil, feature_error(path, line_no, "tags are not allowed on Background")
        end
        local container = current_rule or feature
        if container.background then
          return nil, feature_error(path, line_no, "duplicate Background declaration")
        end
        if #container.scenarios > 0 then
          return nil, feature_error(path, line_no, "Background must appear before Scenarios")
        end
        local background = {
          type = "background",
          keyword = kw,
          name = name,
          line = line_no,
          steps = {},
          tags = {},
        }
        container.background = background
        current, description_target, last_primary = background, background, nil
        i = i + 1
      elseif kind == "scenario_outline" or kind == "scenario" then
        if not feature then
          return nil, feature_error(path, line_no, "Scenario before Feature")
        end
        current = {
          type = kind,
          keyword = kw,
          name = name,
          line = line_no,
          tags = pending_tags or {},
          steps = {},
          examples = {},
        }
        local scenarios = current_rule and current_rule.scenarios or feature.scenarios
        scenarios[#scenarios + 1] = current
        pending_tags, description_target, last_primary = nil, current, nil
        i = i + 1
      elseif kind == "examples" then
        if not current or current.type ~= "scenario_outline" then
          return nil, feature_error(path, line_no, "Examples outside Scenario Outline")
        end
        local examples = {
          keyword = kw,
          name = name,
          line = line_no,
          tags = pending_tags or {},
          rows = {},
        }
        pending_tags = nil
        current.examples[#current.examples + 1] = examples
        current.current_examples = examples
        description_target = examples
        i = i + 1
      else
        local step_keyword, primary_group, step_text = match_step_keyword(trimmed, dialect)
        if step_keyword then
          if not current then
            return nil, feature_error(path, line_no, "Step before Scenario or Background")
          end
          if current.current_examples then
            return nil, feature_error(path, line_no, "Step not allowed after Examples")
          end
          if pending_tags and #pending_tags > 0 then
            return nil, feature_error(path, line_no, "tags are not allowed on steps")
          end
          local primary = primary_group
          if primary == "And" or primary == "But" or primary == "*" then
            primary = last_primary
          else
            last_primary = primary
          end
          current.steps[#current.steps + 1] = {
            keyword = step_keyword,
            primary_keyword = primary,
            text = step_text,
            line = line_no,
          }
          description_target = nil
          i = i + 1
        elseif description_target then
          if pending_tags and #pending_tags > 0 then
            return nil, feature_error(path, line_no, "unexpected line after tags: " .. trimmed)
          end
          local old = description_target.description or ""
          description_target.description = old == "" and trimmed or (old .. "\n" .. trimmed)
          i = i + 1
        else
          return nil, feature_error(path, line_no, "unexpected line: " .. trimmed)
        end
      end
    end
  end

  if not feature then
    return nil, feature_error(path, 1, "missing Feature declaration")
  end
  if pending_tags and #pending_tags > 0 then
    return nil, feature_error(path, #lines, "dangling tags at end of file")
  end

  finalize_scenarios(feature.scenarios)
  for _, rule in ipairs(feature.rules) do
    finalize_scenarios(rule.scenarios)
  end
  return feature
end

return gherkin
