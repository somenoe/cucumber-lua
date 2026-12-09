local status = require("cucumber.status")

local junit = {}

local function escape(value)
  return tostring(value or "")
    :gsub("&", "&amp;")
    :gsub("<", "&lt;")
    :gsub(">", "&gt;")
    :gsub('"', "&quot;")
    :gsub("'", "&apos;")
end

local function scenario_message(scenario)
  if scenario.hook_error then
    return scenario.hook_error
  end
  for _, step in ipairs(scenario.steps or {}) do
    if step.error then
      return step.error
    end
  end
  return "Scenario " .. (scenario.status or "failed")
end

function junit.format(report, options)
  options = options or {}
  local lines = { '<?xml version="1.0" encoding="UTF-8"?>' }
  local suites, total_tests, total_failures, total_errors, total_skipped = {}, 0, 0, 0, 0

  for _, feature in ipairs(report and report.features or {}) do
    local cases, tests, failures, errors, skipped, duration = {}, 0, 0, 0, 0, 0
    for _, scenario in ipairs(feature.scenarios or {}) do
      tests = tests + 1
      duration = duration + (scenario.duration or 0)
      local name = scenario.name or ""
      local classname = feature.name or ""
      if scenario.rule and scenario.rule.name then
        classname = classname .. "." .. scenario.rule.name
      end
      local state = scenario.status or "passed"
      local content = ""
      if status.is_failure(state, options.strict) then
        failures = failures + 1
        local msg = escape(scenario_message(scenario))
        content = '<failure message="' .. msg .. '">' .. msg .. "</failure>"
      elseif state == "skipped" or state == "undefined" or state == "pending" then
        skipped = skipped + 1
        content = '<skipped message="' .. escape(state) .. '"/>'
      end
      cases[#cases + 1] = string.format(
        '    <testcase classname="%s" name="%s" time="%.6f">%s</testcase>',
        escape(classname),
        escape(name),
        scenario.duration or 0,
        content
      )
    end

    if #suites == 0 then
      for _, message in ipairs(report and report.hook_errors or {}) do
        errors = errors + 1
        local escaped = escape(message)
        cases[#cases + 1] = '    <testcase classname="'
          .. escape(feature.name or "")
          .. '" name="suite hook"><error message="'
          .. escaped
          .. '">'
          .. escaped
          .. "</error></testcase>"
        tests = tests + 1
      end
    end

    if tests > 0 then
      suites[#suites + 1] = string.format(
        '  <testsuite name="%s" tests="%d" failures="%d" errors="%d" skipped="%d" time="%.6f">',
        escape(feature.name or ""),
        tests,
        failures,
        errors,
        skipped,
        duration
      )
      for _, case in ipairs(cases) do
        suites[#suites + 1] = case
      end
      suites[#suites + 1] = "  </testsuite>"
      total_tests = total_tests + tests
      total_failures = total_failures + failures
      total_errors = total_errors + errors
      total_skipped = total_skipped + skipped
    end
  end

  if #suites == 0 and report and report.hook_errors and #report.hook_errors > 0 then
    local err_count = #report.hook_errors
    suites[#suites + 1] = string.format(
      '  <testsuite name="cucumber" tests="%d" failures="0" errors="%d" skipped="0" time="0">',
      err_count,
      err_count
    )
    for _, message in ipairs(report.hook_errors) do
      local escaped = escape(message)
      suites[#suites + 1] = '    <testcase classname="cucumber" name="suite hook">'
        .. '<error message="'
        .. escaped
        .. '">'
        .. escaped
        .. "</error></testcase>"
    end
    suites[#suites + 1] = "  </testsuite>"
    total_tests = err_count
    total_errors = err_count
  end

  lines[#lines + 1] = string.format(
    '<testsuites tests="%d" failures="%d" errors="%d" skipped="%d" time="%.6f">',
    total_tests,
    total_failures,
    total_errors,
    total_skipped,
    report and report.duration or 0
  )
  for _, line in ipairs(suites) do
    lines[#lines + 1] = line
  end
  lines[#lines + 1] = "</testsuites>"
  return table.concat(lines, "\n")
end

return junit
