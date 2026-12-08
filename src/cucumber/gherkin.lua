local i18n = require("cucumber.i18n")

local gherkin = {}

local DataTable = {}
DataTable.__index = DataTable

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
      if char == "n" then
        cell[#cell + 1] = "\n"
      else
        cell[#cell + 1] = char
      end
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

local function new_table(rows)
  return setmetatable(rows, DataTable)
end

function DataTable:__tostring()
  local out = {}
  for _, row in ipairs(self) do
    local cells = {}
    for _, value in ipairs(row) do
      cells[#cells + 1] = tostring(value)
    end
    out[#out + 1] = "| " .. table.concat(cells, " | ") .. " |"
  end
  return table.concat(out, "\n")
end

function DataTable:raw()
  local out = {}
  for i, row in ipairs(self) do
    local copy = {}
    for j, value in ipairs(row) do
      copy[j] = value
    end
    out[i] = copy
  end
  return out
end

function DataTable:rows()
  local out = {}
  for i = 2, #self do
    local copy = {}
    for j, value in ipairs(self[i]) do
      copy[j] = value
    end
    out[#out + 1] = copy
  end
  return out
end

function DataTable:hashes()
  local out, header = {}, self[1] or {}
  for i = 2, #self do
    local item = {}
    for j, key in ipairs(header) do
      item[key] = self[i][j]
    end
    out[#out + 1] = item
  end
  return out
end

function DataTable:rows_hash()
  local out = {}
  for i = 1, #self do
    if self[i][1] ~= nil then
      out[self[i][1]] = self[i][2]
    end
  end
  return out
end

function DataTable:transpose()
  if #self == 0 then
    return new_table({})
  end
  local col_count = #self[1]
  local out = {}
  for c = 1, col_count do
    local row = {}
    for r = 1, #self do
      row[r] = self[r][c]
    end
    out[c] = row
  end
  return new_table(out)
end

gherkin.DataTable = DataTable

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

function gherkin.parse(text, path)
  local lines = {}
  text = (text or ""):gsub("^\239\187\191", ""):gsub("\r\n", "\n"):gsub("\r", "\n")
  for line in (text .. "\n"):gmatch("(.-)\n") do
    lines[#lines + 1] = line
  end
  if #lines > 0 and lines[#lines] == "" then
    lines[#lines] = nil
  end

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
      local body, closing_indent = {}, indent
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
        local dedented = value:sub(math.min(leading, closing_indent) + 1)
        body[j] = dedented:gsub(escaped_delim, delimiter)
      end
      step.argument = {
        type = "doc_string",
        content_type = media ~= "" and media or nil,
        value = table.concat(body, "\n"),
        line = line_no,
      }
      i = i + 1
    elseif trimmed:sub(1, 1) == "|" then
      seen_content = true
      if current and current.current_examples then
        local examples = current.current_examples
        local cells = split_cells(raw)
        if #examples.rows > 0 and #cells ~= #examples.rows[1].cells then
          return nil, feature_error(path, line_no, "inconsistent cell count in Examples table")
        end
        examples.rows[#examples.rows + 1] = {cells = cells, line = line_no}
        description_target = nil
        i = i + 1
      else
        if not current or not current.steps or not current.steps[#current.steps] then
          return nil, feature_error(path, line_no, "DataTable without a step")
        end
        local step = current.steps[#current.steps]
        if step.argument then
          return nil, feature_error(path, line_no, "Step already has an argument")
        end
        local rows = {}
        local expected_cols = nil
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
        step.argument = {type = "data_table", value = new_table(rows), line = line_no}
      end
    else
      seen_content = true
      local f_kw, f_name = match_colon_keyword(trimmed, dialect.feature)
      local r_kw, r_name = nil, nil
      local b_kw, b_name = nil, nil
      local so_kw, so_name = nil, nil
      local s_kw, s_name = nil, nil
      local ex_kw, ex_name = nil, nil

      if not f_kw then r_kw, r_name = match_colon_keyword(trimmed, dialect.rule) end
      if not f_kw and not r_kw then b_kw, b_name = match_colon_keyword(trimmed, dialect.background) end
      if not f_kw and not r_kw and not b_kw then
        so_kw, so_name = match_colon_keyword(trimmed, dialect.scenario_outline)
      end
      if not f_kw and not r_kw and not b_kw and not so_kw then
        s_kw, s_name = match_colon_keyword(trimmed, dialect.scenario)
      end
      if not f_kw and not r_kw and not b_kw and not so_kw and not s_kw then
        ex_kw, ex_name = match_colon_keyword(trimmed, dialect.examples)
      end

      if f_kw then
        if feature then
          return nil, feature_error(path, line_no, "multiple Feature declarations")
        end
        feature = {
          type = "feature",
          keyword = f_kw,
          name = f_name,
          line = line_no,
          path = path,
          tags = pending_tags or {},
          scenarios = {},
          rules = {},
        }
        current_rule = nil
        pending_tags = nil
        description_target = feature
        last_primary = nil
        i = i + 1
      elseif r_kw then
        if not feature then
          return nil, feature_error(path, line_no, "Rule before Feature")
        end
        local rule = {
          type = "rule",
          keyword = r_kw,
          name = r_name,
          line = line_no,
          tags = pending_tags or {},
          background = nil,
          scenarios = {},
        }
        feature.rules[#feature.rules + 1] = rule
        current_rule, current = rule, nil
        pending_tags = nil
        description_target = rule
        last_primary = nil
        i = i + 1
      elseif b_kw then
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
          keyword = b_kw,
          name = b_name,
          line = line_no,
          steps = {},
          tags = {},
        }
        container.background = background
        current = background
        description_target = background
        last_primary = nil
        i = i + 1
      elseif so_kw or s_kw then
        if not feature then
          return nil, feature_error(path, line_no, "Scenario before Feature")
        end
        local keyword = so_kw or s_kw
        local scenario_name = so_kw and so_name or s_name
        current = {
          type = so_kw and "scenario_outline" or "scenario",
          keyword = keyword,
          name = scenario_name,
          line = line_no,
          tags = pending_tags or {},
          steps = {},
          examples = {},
        }
        local scenarios = current_rule and current_rule.scenarios or feature.scenarios
        scenarios[#scenarios + 1] = current
        pending_tags = nil
        description_target = current
        last_primary = nil
        i = i + 1
      elseif ex_kw then
        if not current or current.type ~= "scenario_outline" then
          return nil, feature_error(path, line_no, "Examples outside Scenario Outline")
        end
        local examples = {
          keyword = ex_kw,
          name = ex_name,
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

  finalize_scenarios(feature.scenarios)
  for _, rule in ipairs(feature.rules) do
    finalize_scenarios(rule.scenarios)
  end
  return feature
end

return gherkin
