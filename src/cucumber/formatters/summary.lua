local common = require("cucumber.formatters.common")

local summary = {}

function summary.format(report)
  local lines = {}
  local counts = report and report.counts or {}

  common.append_scenario_groups(lines, report and report.scenarios, function(scenario)
    return "cucumber-lua "
      .. common.location(scenario.path, scenario.line)
      .. " # "
      .. (scenario.keyword or "Scenario")
      .. ": "
      .. (scenario.name or "")
  end)

  lines[#lines + 1] = common.summarize("scenarios", counts.scenarios) .. ", " .. common.summarize("steps", counts.steps)
  if report and report.seed then
    lines[#lines + 1] = "Randomized with seed " .. tostring(report.seed)
  end

  common.append_snippets(lines, common.collect_snippets(report, false))
  return table.concat(lines, "\n")
end

return summary
