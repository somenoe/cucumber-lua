local pretty = {}

local colors = {
  passed = "\27[32m",
  failed = "\27[31m",
  ambiguous = "\27[31m",
  undefined = "\27[33m",
  pending = "\27[33m",
  skipped = "\27[36m",
  location = "\27[90m",
  reset = "\27[0m",
}

local function colorize(text, status, enabled)
  if not enabled then return text end
  return (colors[status] or "") .. text .. colors.reset
end

local function location_comment(path, line, enabled)
  if not path or path == "" then return "" end
  local loc = tostring(path) .. (line and (":" .. tostring(line)) or "")
  return " " .. colorize("# " .. loc, "location", enabled)
end

local function location(path, line)
  if not path then return "" end
  return tostring(path) .. (line and (":" .. tostring(line)) or "")
end

local function status_of(value)
  if type(value) == "string" then return value end
  if type(value) == "table" then return value.status or value.result or value.type end
end

local function message_of(value)
  if type(value) ~= "table" then return nil end
  return value.error or value.message or value.exception or value.traceback
end

local function append_step(lines, step, counts, enabled, path)
  local status = status_of(step) or "skipped"
  counts.steps = counts.steps + 1
  counts.step_statuses[status] = (counts.step_statuses[status] or 0) + 1
  local keyword = step.keyword or step.primary_keyword or ""
  local prefix = "    " .. keyword .. (keyword ~= "" and " " or "")
  local text = tostring(step.text or step.name or "")
  lines[#lines + 1] = colorize(prefix .. text, status, enabled)
    .. location_comment(path, step.line, enabled)
  local message = message_of(step)
  if message then
    for line in tostring(message):gmatch("[^\n]+") do
      lines[#lines + 1] = "      " .. colorize(line, status, enabled)
    end
  end
  for _, log_line in ipairs(step.output or {}) do
    lines[#lines + 1] = "      " .. tostring(log_line)
  end
  local argument = step.argument or step.doc_string or step.data_table
  if type(argument) == "table" then
    if argument.type == "doc_string" or (argument.value ~= nil and type(argument.value) == "string") then
      lines[#lines + 1] = '      """' .. (argument.content_type or "")
      for line in (tostring(argument.value or "") .. "\n"):gmatch("(.-)\n") do
        lines[#lines + 1] = "      " .. line
      end
      lines[#lines + 1] = '      """'
    elseif argument.type == "data_table" then
      for _, row in ipairs(argument.value or argument) do
        local cells = {}
        for _, cell in ipairs(row) do
          cells[#cells + 1] = tostring(cell)
        end
        lines[#lines + 1] = "      | " .. table.concat(cells, " | ") .. " |"
      end
    end
  end
end

local function summarize(counts, noun, statuses)
  local parts = {}
  local order = {"passed", "failed", "undefined", "pending", "skipped", "ambiguous"}
  for _, status in ipairs(order) do
    if (statuses[status] or 0) > 0 then
      parts[#parts + 1] = statuses[status] .. " " .. status
    end
  end
  if #parts == 0 then parts[1] = "0 passed" end
  return counts[noun] .. " " .. noun .. " (" .. table.concat(parts, ", ") .. ")"
end

function pretty.format(report, options)
  options = options or {}
  local enabled = options.color ~= false and options.no_color ~= true
  local lines = {}
  local counts = {scenarios = 0, steps = 0, scenario_statuses = {}, step_statuses = {}}
  local features = report and report.features or {}

  for _, feature in ipairs(features) do
    if feature.tags and #feature.tags > 0 then
      lines[#lines + 1] = colorize(table.concat(feature.tags, " "), "location", enabled)
    end
    lines[#lines + 1] = "Feature: " .. (feature.name or "")
      .. location_comment(feature.path, feature.line, enabled)
    if feature.description and feature.description ~= "" then
      for line in feature.description:gmatch("[^\n]+") do
        lines[#lines + 1] = "  " .. line
      end
    end

    local current_rule
    for _, scenario in ipairs(feature.scenarios or {}) do
      local rule = scenario.rule
      if rule ~= current_rule then
        current_rule = rule
        if rule then
          lines[#lines + 1] = "  Rule: " .. (rule.name or "")
            .. location_comment(feature.path, rule.line, enabled)
          if rule.description and rule.description ~= "" then
            for line in rule.description:gmatch("[^\n]+") do
              lines[#lines + 1] = "    " .. line
            end
          end
        end
      end
      local path = scenario.path or feature.path
      local status = scenario.status or "passed"
      local label = scenario.keyword or "Scenario"
      local indent = rule and "    " or "  "
      lines[#lines + 1] = colorize(indent .. label .. ": " .. (scenario.name or ""), status, enabled)
        .. location_comment(path, scenario.line, enabled)
      counts.scenarios = counts.scenarios + 1
      counts.scenario_statuses[status] = (counts.scenario_statuses[status] or 0) + 1
      local section
      for _, step in ipairs(scenario.steps or {}) do
        if step.section ~= section then
          section = step.section
          if section == "background" then
            lines[#lines + 1] = "    Background:"
          elseif section == "rule_background" then
            lines[#lines + 1] = "      Background:"
          end
        end
        append_step(lines, step, counts, enabled, path)
      end
      for _, log_line in ipairs(scenario.logs or {}) do
        lines[#lines + 1] = "      " .. tostring(log_line)
      end
      if scenario.hook_error then
        lines[#lines + 1] = colorize("      Hook error: " .. tostring(scenario.hook_error), "failed", enabled)
      end
    end
    lines[#lines + 1] = ""
  end

  local seen_errors = {}
  for _, item in ipairs(report and report.hook_errors or {}) do
    local message = type(item) == "table" and (item.message or item.error) or item
    if message then
      seen_errors[tostring(message)] = true
      lines[#lines + 1] = colorize("Hook error: " .. tostring(message), "failed", enabled)
    end
  end
  for _, item in ipairs(report and report.errors or {}) do
    local message = type(item) == "table" and (item.message or item.error) or item
    if message and not seen_errors[tostring(message)] then
      lines[#lines + 1] = colorize(tostring(message), "failed", enabled)
    end
  end

  local groups = {
    {label = "Failing Scenarios:", statuses = {failed = true, ambiguous = true}},
    {label = "Undefined Scenarios:", statuses = {undefined = true}},
    {label = "Pending Scenarios:", statuses = {pending = true}},
  }
  for _, group in ipairs(groups) do
    local matches = {}
    for _, scenario in ipairs(report and report.scenarios or {}) do
      if group.statuses[scenario.status] then
        matches[#matches + 1] = scenario
      end
    end
    if #matches > 0 then
      lines[#lines + 1] = group.label
      for _, scenario in ipairs(matches) do
        lines[#lines + 1] = "cucumber-lua " .. location(scenario.path, scenario.line)
          .. " # " .. (scenario.keyword or "Scenario") .. ": " .. (scenario.name or "")
      end
    end
  end

  lines[#lines + 1] = summarize(counts, "scenarios", counts.scenario_statuses)
    .. ", " .. summarize(counts, "steps", counts.step_statuses)
  if report and report.seed then
    lines[#lines + 1] = "Randomized with seed " .. tostring(report.seed)
  end

  local snippets, seen = {}, {}
  for _, snippet in ipairs(report and (report.undefined_snippets or report.snippets) or {}) do
    local value = type(snippet) == "table" and (snippet.snippet or snippet.code or snippet.text) or snippet
    if value and not seen[value] then
      seen[value] = true
      snippets[#snippets + 1] = value
    end
  end
  for _, feature in ipairs(features) do
    for _, scenario in ipairs(feature.scenarios or {}) do
      for _, step in ipairs(scenario.steps or {}) do
        local value = status_of(step) == "undefined" and step.snippet
        if value and not seen[value] then
          seen[value] = true
          snippets[#snippets + 1] = value
        end
      end
    end
  end
  if #snippets > 0 then
    lines[#lines + 1] = ""
    lines[#lines + 1] = "You can implement step definitions for undefined steps with:"
    for _, snippet in ipairs(snippets) do
      for line in (tostring(snippet) .. "\n"):gmatch("(.-)\n") do
        lines[#lines + 1] = "  " .. line
      end
    end
  end
  return table.concat(lines, "\n")
end

return pretty
