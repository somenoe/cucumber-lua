local junit = {}
local function escape(value)
  return tostring(value or ""):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;"):gsub("'", "&apos;")
end
local function scenario_message(scenario)
  if scenario.hook_error then return scenario.hook_error end
  for _, step in ipairs(scenario.steps or {}) do if step.error then return step.error end end
  return "Scenario " .. (scenario.status or "failed")
end
function junit.format(report, options)
  options = options or {}
  local lines = {'<?xml version="1.0" encoding="UTF-8"?>'}
  local suites, total_tests, total_failures, total_errors, total_skipped = {}, 0, 0, 0, 0
  for _, feature in ipairs(report and report.features or {}) do
    local cases, tests, failures, errors, skipped, duration = {}, 0, 0, 0, 0, 0
    for _, scenario in ipairs(feature.scenarios or {}) do
      tests = tests + 1
      duration = duration + (scenario.duration or 0)
      local name = scenario.name or ""
      local classname = feature.name or ""
      if scenario.rule and scenario.rule.name then classname = classname .. "." .. scenario.rule.name end
      local status = scenario.status or "passed"
      local content = ""
      if status == "failed" or status == "ambiguous" or ((status == "undefined" or status == "pending") and options.strict) then
        failures = failures + 1
        content = '<failure message="' .. escape(scenario_message(scenario)) .. '">' .. escape(scenario_message(scenario)) .. '</failure>'
      elseif status == "skipped" or status == "undefined" or status == "pending" then
        skipped = skipped + 1
        content = '<skipped message="' .. escape(status) .. '"/>'
      end
      cases[#cases + 1] = string.format('    <testcase classname="%s" name="%s" time="%.6f">%s</testcase>', escape(classname), escape(name), scenario.duration or 0, content)
    end
    if #suites == 0 then
      for _, message in ipairs(report and report.hook_errors or {}) do
        errors = errors + 1
        cases[#cases + 1] = '    <testcase classname="' .. escape(feature.name or "") .. '" name="suite hook"><error message="' .. escape(message) .. '">' .. escape(message) .. '</error></testcase>'
        tests = tests + 1
      end
    end
    suites[#suites + 1] = string.format('  <testsuite name="%s" tests="%d" failures="%d" errors="%d" skipped="%d" time="%.6f">', escape(feature.name or ""), tests, failures, errors, skipped, duration)
    for _, case in ipairs(cases) do suites[#suites + 1] = case end
    suites[#suites + 1] = "  </testsuite>"
    total_tests, total_failures, total_errors, total_skipped = total_tests + tests, total_failures + failures, total_errors + errors, total_skipped + skipped
  end
  if #suites == 0 and report and report.hook_errors and #report.hook_errors > 0 then
    suites[#suites + 1] = '  <testsuite name="cucumber" tests="' .. #report.hook_errors .. '" failures="0" errors="' .. #report.hook_errors .. '" skipped="0" time="0">'
    for _, message in ipairs(report.hook_errors) do suites[#suites + 1] = '    <testcase classname="cucumber" name="suite hook"><error message="' .. escape(message) .. '">' .. escape(message) .. '</error></testcase>' end
    suites[#suites + 1] = "  </testsuite>"
    total_tests, total_errors = #report.hook_errors, #report.hook_errors
  end
  lines[#lines + 1] = string.format('<testsuites tests="%d" failures="%d" errors="%d" skipped="%d" time="%.6f">', total_tests, total_failures, total_errors, total_skipped, report and report.duration or 0)
  for _, line in ipairs(suites) do lines[#lines + 1] = line end
  lines[#lines + 1] = "</testsuites>"
  return table.concat(lines, "\n")
end
return junit
