local status = require("cucumber.status")

local common = {}

common.COLORS = {
  passed = "\27[32m",
  failed = "\27[31m",
  ambiguous = "\27[31m",
  undefined = "\27[33m",
  pending = "\27[33m",
  skipped = "\27[36m",
  location = "\27[90m",
  reset = "\27[0m",
}

common.SCENARIO_GROUPS = {
  { label = "Failing Scenarios:", statuses = { failed = true, ambiguous = true } },
  { label = "Undefined Scenarios:", statuses = { undefined = true } },
  { label = "Pending Scenarios:", statuses = { pending = true } },
}

function common.color_enabled(options)
  options = options or {}
  return options.color ~= false and options.no_color ~= true
end

function common.colorize(text, state, enabled)
  if not enabled then
    return text
  end
  return (common.COLORS[state] or "") .. text .. common.COLORS.reset
end

function common.location(path, line)
  if not path or path == "" then
    return ""
  end
  return tostring(path) .. (line and (":" .. tostring(line)) or "")
end

function common.location_comment(path, line, enabled)
  local loc = common.location(path, line)
  if loc == "" then
    return ""
  end
  return " " .. common.colorize("# " .. loc, "location", enabled)
end

function common.summarize(subject, values, total_override)
  local parts = {}
  local total = 0
  values = values or {}
  for _, state in ipairs(status.ORDER) do
    local n = values[state] or 0
    total = total + n
    if n > 0 then
      parts[#parts + 1] = n .. " " .. state
    end
  end
  if total_override ~= nil then
    total = total_override
  end
  if #parts == 0 then
    parts[1] = "0 passed"
  end
  return tostring(total) .. " " .. subject .. " (" .. table.concat(parts, ", ") .. ")"
end

function common.append_scenario_groups(lines, scenarios, format_line)
  for _, group in ipairs(common.SCENARIO_GROUPS) do
    local matches = {}
    for _, scenario in ipairs(scenarios or {}) do
      if group.statuses[scenario.status] then
        matches[#matches + 1] = scenario
      end
    end
    if #matches > 0 then
      lines[#lines + 1] = group.label
      for _, scenario in ipairs(matches) do
        lines[#lines + 1] = format_line(scenario)
      end
    end
  end
end

function common.collect_snippets(report, include_feature_steps)
  local snippets, seen = {}, {}
  local function add(value)
    if value and not seen[value] then
      seen[value] = true
      snippets[#snippets + 1] = value
    end
  end
  for _, item in ipairs(report and report.snippets or {}) do
    local value = type(item) == "table" and (item.snippet or item.code or item.text) or item
    add(value)
  end
  if include_feature_steps then
    for _, feature in ipairs(report and report.features or {}) do
      for _, scenario in ipairs(feature.scenarios or {}) do
        for _, step in ipairs(scenario.steps or {}) do
          if step.status == "undefined" then
            add(step.snippet)
          end
        end
      end
    end
  end
  return snippets
end

function common.append_snippets(lines, snippets)
  if #snippets == 0 then
    return
  end
  lines[#lines + 1] = ""
  lines[#lines + 1] = "You can implement step definitions for undefined steps with:"
  for _, snippet in ipairs(snippets) do
    for line in (tostring(snippet) .. "\n"):gmatch("(.-)\n") do
      lines[#lines + 1] = "  " .. line
    end
  end
end

function common.strip_ansi(text)
  return tostring(text or ""):gsub("\27%[[%d;]*m", "")
end

function common.collect_suite_errors(report)
  local hook_errors, other_errors, seen = {}, {}, {}
  for _, item in ipairs(report and report.hook_errors or {}) do
    local message = type(item) == "table" and (item.message or item.error) or item
    if message then
      local text = tostring(message)
      seen[text] = true
      hook_errors[#hook_errors + 1] = text
    end
  end
  for _, item in ipairs(report and report.errors or {}) do
    local message = type(item) == "table" and (item.message or item.error) or item
    if message then
      local text = tostring(message)
      if not seen[text] then
        other_errors[#other_errors + 1] = text
      end
    end
  end
  return hook_errors, other_errors
end

return common
