local gherkin = {}

local DataTable = {}
DataTable.__index = DataTable

local function split_cells(line)
  local cells, cell = {}, {}
  local escaped = false
  local text = line:match("^%s*(.-)%s*$") or line
  if text:sub(1, 1) == "|" then text = text:sub(2) end
  if text:sub(-1) == "|" then text = text:sub(1, -2) end
  for i = 1, #text do
    local char = text:sub(i, i)
    if escaped then
      if char == "n" then cell[#cell + 1] = "\n" else cell[#cell + 1] = char end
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
  if escaped then cell[#cell + 1] = "\\" end
  cells[#cells + 1] = table.concat(cell):match("^%s*(.-)%s*$")
  return cells
end

function DataTable:raw()
  local out = {}
  for _, row in ipairs(self) do
    local cells = {}
    for _, value in ipairs(row) do cells[#cells + 1] = tostring(value) end
    out[#out + 1] = "| " .. table.concat(cells, " | ") .. " |"
  end
  return table.concat(out, "\n")
end

function DataTable:rows()
  local out = {}
  for i, row in ipairs(self) do
    local copy = {}
    for j, value in ipairs(row) do copy[j] = value end
    out[i] = copy
  end
  return out
end

function DataTable:hashes()
  local out, header = {}, self[1] or {}
  for i = 2, #self do
    local item = {}
    for j, key in ipairs(header) do item[key] = self[i][j] end
    out[#out + 1] = item
  end
  return out
end

function DataTable:rows_hash()
  local out = {}
  for i = 2, #self do
    if self[i][1] ~= nil then out[self[i][1]] = self[i][2] end
  end
  return out
end

local function new_table(rows)
  return setmetatable(rows, DataTable)
end

gherkin.DataTable = DataTable

local function tags_from(line)
  local tags = {}
  for tag in line:gmatch("@[%w_%-%.:]+") do tags[#tags + 1] = tag end
  return tags
end

local function append_tags(target, tags)
  for _, tag in ipairs(tags) do target[#target + 1] = tag end
end

local function feature_error(path, line, message)
  return string.format("%s:%d: %s", path or "<string>", line, message)
end

function gherkin.parse(text, path)
  local lines = {}
  text = (text or ""):gsub("\r\n", "\n"):gsub("\r", "\n")
  for line in (text .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = line end

  local feature, current, background, current_rule, pending_tags, description_target
  local i, last_primary = 1, nil
  while i <= #lines do
    local raw = lines[i]
    local trimmed = raw:match("^%s*(.-)%s*$") or raw
    local indent = #(raw:match("^(%s*)") or "")
    local line_no = i
    if trimmed == "" then
      i = i + 1
    elseif trimmed:sub(1, 1) == "#" then
      i = i + 1
    elseif trimmed:sub(1, 1) == "@" then
      pending_tags = pending_tags or {}
      append_tags(pending_tags, tags_from(trimmed))
      i = i + 1
    elseif trimmed:match('^"""') or trimmed:match("^```") then
      if not current or not current.steps or not current.steps[#current.steps] then
        return nil, feature_error(path, line_no, "DocString without a step")
      end
      local delimiter = trimmed:sub(1, 3)
      local media = trimmed:sub(4):match("^%s*(.-)%s*$")
      local body, closing_indent = {}, indent
      i = i + 1
      local closing = delimiter
      while i <= #lines and not lines[i]:match("^%s*" .. closing) do
        body[#body + 1] = lines[i]
        i = i + 1
      end
      if i > #lines then return nil, feature_error(path, line_no, "unclosed DocString") end
      local min_indent
      for _, value in ipairs(body) do
        if value:match("%S") then
          local n = #(value:match("^(%s*)") or "")
          if not min_indent or n < min_indent then min_indent = n end
        end
      end
      min_indent = min_indent or closing_indent
      for j, value in ipairs(body) do body[j] = value:sub(math.min(#value, min_indent) + 1) end
      current.steps[#current.steps].argument = {type = "doc_string", content_type = media ~= "" and media or nil, value = table.concat(body, "\n"), line = line_no}
      i = i + 1
    elseif trimmed:sub(1, 1) == "|" then
      if current and current.current_examples then
        local examples = current.current_examples
        examples.rows[#examples.rows + 1] = {cells = split_cells(raw), line = line_no}
        i = i + 1
      else
        if not current or not current.steps or not current.steps[#current.steps] then
          return nil, feature_error(path, line_no, "DataTable without a step")
        end
        local rows = {}
        while i <= #lines and lines[i]:match("^%s*|") do
          rows[#rows + 1] = split_cells(lines[i])
          i = i + 1
        end
        current.steps[#current.steps].argument = {type = "data_table", value = new_table(rows), line = line_no}
      end
    else
      local name = trimmed:match("^Feature:%s*(.-)%s*$")
      if name then
        feature = {type = "feature", name = name, line = line_no, path = path, tags = pending_tags or {}, scenarios = {}, rules = {}}
        current_rule = nil
        pending_tags = nil
        description_target = feature
        last_primary = nil
        i = i + 1
      else
        name = trimmed:match("^Rule:%s*(.-)%s*$")
        if name then
          if not feature then return nil, feature_error(path, line_no, "Rule before Feature") end
          local rule = {type = "rule", keyword = "Rule", name = name, line = line_no, tags = pending_tags or {}, background = nil, scenarios = {}}
          feature.rules[#feature.rules + 1] = rule
          current_rule, current = rule, nil
          pending_tags = nil
          description_target = rule
          last_primary = nil
          i = i + 1
        else
          name = trimmed:match("^Background:%s*(.-)%s*$")
          if name then
            if not feature then return nil, feature_error(path, line_no, "Background before Feature") end
            background = {type = "background", name = name, line = line_no, steps = {}, tags = pending_tags or {}}
            pending_tags = nil
            if current_rule then current_rule.background = background else feature.background = background end
            current = background
            description_target = background
            last_primary = nil
            i = i + 1
          else
            local keyword, scenario_name = trimmed:match("^(Scenario Outline):%s*(.-)%s*$")
            if not keyword then keyword, scenario_name = trimmed:match("^(Scenario Template):%s*(.-)%s*$") end
            if not keyword then keyword, scenario_name = trimmed:match("^(Scenario):%s*(.-)%s*$") end
            if not keyword then keyword, scenario_name = trimmed:match("^(Example):%s*(.-)%s*$") end
            if not feature and (keyword or name) then return nil, feature_error(path, line_no, "Scenario before Feature") end
            if keyword then
              current = {type = (keyword == "Scenario Outline" or keyword == "Scenario Template") and "scenario_outline" or "scenario", keyword = keyword, name = scenario_name, line = line_no, tags = pending_tags or {}, steps = {}, examples = {}}
              local scenarios = current_rule and current_rule.scenarios or feature.scenarios
              scenarios[#scenarios + 1] = current
              pending_tags = nil
              description_target = current
              last_primary = nil
              i = i + 1
            else
              local examples_name = trimmed:match("^Examples:%s*(.-)%s*$") or trimmed:match("^Scenarios:%s*(.-)%s*$")
              if examples_name then
                if not current or current.type ~= "scenario_outline" then return nil, feature_error(path, line_no, "Examples outside Scenario Outline") end
                local examples = {name = examples_name, line = line_no, tags = pending_tags or {}, rows = {}}
                pending_tags = nil
                current.examples[#current.examples + 1] = examples
                current.current_examples = examples
                description_target = nil
                i = i + 1
              else
                local step_keyword, step_text = trimmed:match("^(Given)%s+(.+)$")
                if not step_keyword then step_keyword, step_text = trimmed:match("^(When)%s+(.+)$") end
                if not step_keyword then step_keyword, step_text = trimmed:match("^(Then)%s+(.+)$") end
                if not step_keyword then step_keyword, step_text = trimmed:match("^(And)%s+(.+)$") end
                if not step_keyword then step_keyword, step_text = trimmed:match("^(But)%s+(.+)$") end
                if not step_keyword then step_keyword, step_text = trimmed:match("^(%*)%s+(.+)$") end
                if step_keyword then
                  if not current then return nil, feature_error(path, line_no, "Step before Scenario or Background") end
                  local primary = step_keyword
                  if primary == "And" or primary == "But" or primary == "*" then primary = last_primary end
                  if step_keyword ~= "And" and step_keyword ~= "But" and step_keyword ~= "*" then last_primary = step_keyword end
                  current.steps[#current.steps + 1] = {keyword = step_keyword, primary_keyword = primary, text = step_text, line = line_no}
                  description_target = nil
                  i = i + 1
                elseif trimmed:match("^|") and current and current.current_examples then
                  local examples = current.current_examples
                  local row = {cells = split_cells(raw), line = line_no}
                  examples.rows[#examples.rows + 1] = row
                  i = i + 1
                elseif description_target and not trimmed:match("^[%w_]+:") then
                  local old = description_target.description or ""
                  description_target.description = old == "" and trimmed or (old .. "\n" .. trimmed)
                  i = i + 1
                else
                  i = i + 1
                end
              end
            end
          end
        end
      end
    end
  end
  if not feature then return nil, feature_error(path, 1, "missing Feature declaration") end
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
            for c, key in ipairs(header) do item.values[key] = rows[r].cells[c] end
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
  for _, rule in ipairs(feature.rules) do finalize_scenarios(rule.scenarios) end
  return feature
end

return gherkin

