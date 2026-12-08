local common = require("cucumber.formatters.common")

local pretty = {}

local function append_step(lines, step, counts, enabled, path)
  local state = step.status or "skipped"
  counts.steps = counts.steps + 1
  counts.step_statuses[state] = (counts.step_statuses[state] or 0) + 1
  local keyword = step.keyword or step.primary_keyword or ""
  local prefix = "    " .. keyword .. (keyword ~= "" and " " or "")
  local text = tostring(step.text or step.name or "")
  lines[#lines + 1] = common.colorize(prefix .. text, state, enabled)
    .. common.location_comment(path, step.line, enabled)

  if step.error then
    for line in tostring(step.error):gmatch("[^\n]+") do
      lines[#lines + 1] = "      " .. common.colorize(line, state, enabled)
    end
  end
  for _, log_line in ipairs(step.output or {}) do
    lines[#lines + 1] = "      " .. tostring(log_line)
  end

  local argument = step.argument
  if type(argument) == "table" then
    if argument.type == "doc_string" or type(argument.value) == "string" then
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

local function append_rule_header(lines, rule, feature_path, enabled)
  lines[#lines + 1] = "  Rule: " .. (rule.name or "")
    .. common.location_comment(feature_path, rule.line, enabled)
  if rule.description and rule.description ~= "" then
    for line in rule.description:gmatch("[^\n]+") do
      lines[#lines + 1] = "    " .. line
    end
  end
end

function pretty.format(report, options)
  local enabled = common.color_enabled(options)
  local lines = {}
  local counts = {scenarios = 0, steps = 0, scenario_statuses = {}, step_statuses = {}}
  local features = report and report.features or {}

  for _, feature in ipairs(features) do
    if feature.tags and #feature.tags > 0 then
      lines[#lines + 1] = common.colorize(table.concat(feature.tags, " "), "location", enabled)
    end
    lines[#lines + 1] = "Feature: " .. (feature.name or "")
      .. common.location_comment(feature.path, feature.line, enabled)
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
          append_rule_header(lines, rule, feature.path, enabled)
        end
      end
      local path = scenario.path or feature.path
      local state = scenario.status or "passed"
      local label = scenario.keyword or "Scenario"
      local indent = rule and "    " or "  "
      lines[#lines + 1] = common.colorize(indent .. label .. ": " .. (scenario.name or ""), state, enabled)
        .. common.location_comment(path, scenario.line, enabled)
      counts.scenarios = counts.scenarios + 1
      counts.scenario_statuses[state] = (counts.scenario_statuses[state] or 0) + 1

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
        lines[#lines + 1] = common.colorize("      Hook error: " .. tostring(scenario.hook_error), "failed", enabled)
      end
    end
    lines[#lines + 1] = ""
  end

  local seen_errors = {}
  for _, item in ipairs(report and report.hook_errors or {}) do
    local message = type(item) == "table" and (item.message or item.error) or item
    if message then
      seen_errors[tostring(message)] = true
      lines[#lines + 1] = common.colorize("Hook error: " .. tostring(message), "failed", enabled)
    end
  end
  for _, item in ipairs(report and report.errors or {}) do
    local message = type(item) == "table" and (item.message or item.error) or item
    if message and not seen_errors[tostring(message)] then
      lines[#lines + 1] = common.colorize(tostring(message), "failed", enabled)
    end
  end

  common.append_scenario_groups(lines, report and report.scenarios, function(scenario)
    return "cucumber-lua " .. common.location(scenario.path, scenario.line)
      .. " # " .. (scenario.keyword or "Scenario") .. ": " .. (scenario.name or "")
  end)

  lines[#lines + 1] = common.summarize("scenarios", counts.scenario_statuses, counts.scenarios)
    .. ", " .. common.summarize("steps", counts.step_statuses, counts.steps)
  if report and report.seed then
    lines[#lines + 1] = "Randomized with seed " .. tostring(report.seed)
  end

  common.append_snippets(lines, common.collect_snippets(report, true))
  return table.concat(lines, "\n")
end

return pretty
