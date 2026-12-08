local formatter = {}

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

local function location(path, line)
  if not path then return "" end
  return tostring(path) .. (line and (":" .. tostring(line)) or "")
end

local function status_of(result)
  if type(result) == "string" then return result end
  if type(result) == "table" then return result.status or result.result or result.type end
  return nil
end

local function message_of(result)
  if type(result) ~= "table" then return nil end
  return result.error or result.message or result.exception or result.traceback
end

local function step_text(step)
  local text = tostring(step.text or step.name or "")
  local keyword = step.keyword or step.primary_keyword or ""
  return "    " .. keyword .. (keyword ~= "" and " " or "") .. text
end

local function append_step(lines, step, counts, enabled, path)
  local status = status_of(step) or "skipped"
  counts.steps = counts.steps + 1
  counts.step_statuses[status] = (counts.step_statuses[status] or 0) + 1
  local body = step_text(step)
  lines[#lines + 1] = colorize(body, status, enabled) .. " "
    .. colorize("# " .. location(path, step.line), "location", enabled)
  local message = message_of(step)
  if message then
    for line in tostring(message):gmatch("[^\n]+") do
      lines[#lines + 1] = "      " .. colorize(line, status, enabled)
    end
  end
  local argument = step.argument or step.doc_string or step.data_table
  if type(argument) == "table" then
    if argument.type == "doc_string" or argument.value ~= nil and type(argument.value) == "string" then
      lines[#lines + 1] = '      """' .. (argument.content_type or "")
      for line in (tostring(argument.value or "") .. "\n"):gmatch("(.-)\n") do
        lines[#lines + 1] = "      " .. line
      end
      lines[#lines + 1] = '      """'
    elseif argument.type == "data_table" then
      local rows = argument.value or argument
      for _, row in ipairs(rows) do
        local cells = {}
        for _, cell in ipairs(row) do cells[#cells + 1] = tostring(cell) end
        lines[#lines + 1] = "      | " .. table.concat(cells, " | ") .. " |"
      end
    end
  end
end

local function append_block(lines, block, label, path, counts, enabled)
  if not block then return end
  lines[#lines + 1] = "  " .. label .. (block.name and block.name ~= "" and (": " .. block.name) or "")
    .. " " .. colorize("# " .. location(path, block.line), "location", enabled)
  for _, step in ipairs(block.steps or {}) do append_step(lines, step, counts, enabled, path) end
end

local function scenario_status(scenario)
  local status = scenario.status or scenario.result
  if status then return status end
  local found
  for _, step in ipairs(scenario.steps or {}) do
    local current = status_of(step)
    if current and current ~= "passed" and current ~= "skipped" then return current end
    if current == "skipped" then found = found or "skipped" end
  end
  return found or "passed"
end

local function append_scenario(lines, scenario, feature, counts, enabled)
  local path = scenario.path or feature.path
  local label = scenario.type == "scenario_outline" and "Scenario Outline" or (scenario.keyword or "Scenario")
  local title = "  " .. label .. (scenario.name and (": " .. scenario.name) or "")
  local status = scenario_status(scenario)
  lines[#lines + 1] = colorize(title, status, enabled) .. " "
    .. colorize("# " .. location(path, scenario.line), "location", enabled)
  counts.scenarios = counts.scenarios + 1
  counts.scenario_statuses[status] = (counts.scenario_statuses[status] or 0) + 1
  local last_section
  for _, step in ipairs(scenario.steps or {}) do
    if step.section == "background" and last_section ~= "background" then
      lines[#lines + 1] = "    Background:"
    end
    append_step(lines, step, counts, enabled, path)
    last_section = step.section
  end
end

local function summarize(counts, noun, statuses)
  local states = {"passed", "failed", "undefined", "pending", "skipped", "ambiguous"}
  local parts = {}
  for _, status in ipairs(states) do
    if (statuses[status] or 0) > 0 then parts[#parts + 1] = statuses[status] .. " " .. status end
  end
  if #parts == 0 then parts[1] = "0 passed" end
  return counts[noun] .. " " .. noun .. " (" .. table.concat(parts, ", ") .. ")"
end

function formatter.format(report, options)
  options = options or {}
  local enabled = options.color ~= false and options.no_color ~= true
  local lines = {}
  local counts = {scenarios = 0, steps = 0, scenario_statuses = {}, step_statuses = {}}
  local features = report and report.features or {}
  for _, feature in ipairs(features) do
    lines[#lines + 1] = "Feature: " .. (feature.name or "") .. " "
      .. colorize("# " .. location(feature.path, feature.line), "location", enabled)
    if feature.description and feature.description ~= "" then
      for line in feature.description:gmatch("[^\n]+") do lines[#lines + 1] = "  " .. line end
    end
    append_block(lines, feature.background, "Background", feature.path, counts, enabled)
    for _, scenario in ipairs(feature.scenarios or {}) do append_scenario(lines, scenario, feature, counts, enabled) end
    lines[#lines + 1] = ""
  end

  for _, section in ipairs({"scenario_errors", "errors"}) do
    for _, item in ipairs(report and report[section] or {}) do
      local message = type(item) == "table" and (item.message or item.error) or item
      if message then lines[#lines + 1] = colorize(tostring(message), "failed", enabled) end
    end
  end
  local scenario_sections = {
    {status = "failed", label = "Failing Scenarios:"},
    {status = "ambiguous", label = "Failing Scenarios:"},
    {status = "undefined", label = "Undefined Scenarios:"},
    {status = "pending", label = "Pending Scenarios:"}
  }
  local emitted = {}
  for _, section in ipairs(scenario_sections) do
    local matches = {}
    for _, scenario in ipairs(report and report.scenarios or {}) do
      if scenario.status == section.status then matches[#matches + 1] = scenario end
    end
    if #matches > 0 and not emitted[section.label] then
      lines[#lines + 1] = section.label
      emitted[section.label] = true
    end
    for _, scenario in ipairs(matches) do
      local keyword = scenario.keyword or "Scenario"
      lines[#lines + 1] = "cucumber " .. location(scenario.path, scenario.line)
        .. " # " .. keyword .. ": " .. (scenario.name or "")
    end
  end
  lines[#lines + 1] = summarize(counts, "scenarios", counts.scenario_statuses) .. ", "
    .. summarize(counts, "steps", counts.step_statuses)

  local snippets = report and (report.undefined_snippets or report.snippets)
  if not snippets then
    snippets = {}
    for _, feature in ipairs(features) do
      for _, scenario in ipairs(feature.scenarios or {}) do
        for _, step in ipairs(scenario.steps or {}) do
          if status_of(step) == "undefined" and step.snippet then snippets[#snippets + 1] = step.snippet end
        end
      end
    end
  end
  if #snippets > 0 then
    lines[#lines + 1] = ""
    lines[#lines + 1] = "You can implement step definitions for undefined steps with:"
    for _, snippet in ipairs(snippets) do
      local value = type(snippet) == "table" and (snippet.snippet or snippet.code or snippet.text) or snippet
      if value then lines[#lines + 1] = "  " .. tostring(value) end
    end
  end
  return table.concat(lines, "\n")
end

function formatter.print(report, options)
  local output = formatter.format(report, options)
  io.write(output, "\n")
  return output
end

return formatter
