local common = require("cucumber.formatters.common")

local progress = {}

local SYMBOLS = {
  passed = ".",
  failed = "F",
  ambiguous = "F",
  undefined = "U",
  pending = "P",
  skipped = "-",
}

local function strip_ansi(text)
  return tostring(text or ""):gsub("\27%[[%d;]*m", "")
end

function progress.format(report, options)
  local enabled = common.color_enabled(options)
  local bar, details = {}, {}
  local counts = report and report.counts or {}

  for _, scenario in ipairs(report and report.scenarios or {}) do
    for _, step in ipairs(scenario.steps or {}) do
      local state = step.status or "skipped"
      local symbol = SYMBOLS[state] or "-"
      bar[#bar + 1] = common.colorize(symbol, state, enabled)
      if state == "failed" or state == "ambiguous" or state == "undefined" or state == "pending" then
        details[#details + 1] = string.format(
          "%s:%s: %s: %s",
          scenario.path or "",
          tostring(step.line or ""),
          state,
          strip_ansi(step.error or step.snippet or step.text)
        )
      end
    end
    if scenario.hook_error then
      details[#details + 1] = "Hook error: " .. strip_ansi(scenario.hook_error)
    end
  end

  local seen_errors = {}
  for _, message in ipairs(report and report.hook_errors or {}) do
    local text = strip_ansi(message)
    seen_errors[text] = true
    details[#details + 1] = "Hook error: " .. text
  end
  for _, message in ipairs(report and report.errors or {}) do
    local text = strip_ansi(message)
    if not seen_errors[text] then
      details[#details + 1] = text
    end
  end

  local lines = {table.concat(bar)}
  for _, detail in ipairs(details) do
    lines[#lines + 1] = detail
  end

  common.append_scenario_groups(lines, report and report.scenarios, function(scenario)
    return string.format(
      "  %s %s: %s",
      common.location(scenario.path, scenario.line),
      scenario.keyword or "Scenario",
      scenario.name or ""
    )
  end)

  lines[#lines + 1] = common.summarize("scenarios", counts.scenarios)
    .. ", " .. common.summarize("steps", counts.steps)
  if report and report.seed then
    lines[#lines + 1] = "Randomized with seed " .. tostring(report.seed)
  end

  common.append_snippets(lines, common.collect_snippets(report, false))
  return table.concat(lines, "\n")
end

return progress
