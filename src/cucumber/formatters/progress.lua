local progress = {}
local colors = {passed="\27[32m", failed="\27[31m", ambiguous="\27[31m", undefined="\27[33m", pending="\27[33m", skipped="\27[36m", reset="\27[0m"}
local symbols = {passed=".", failed="F", ambiguous="F", undefined="U", pending="P", skipped="-"}
local function status(value) return type(value) == "table" and (value.status or value.result) or value end
local function escape(text) return tostring(text or ""):gsub("\27%[[%d;]*m", "") end
function progress.format(report, options)
  options = options or {}
  local enabled = options.color ~= false and options.no_color ~= true
  local output, counts, details = {}, report and report.counts or {}, {}
  for _, scenario in ipairs(report and report.scenarios or {}) do
    for _, step in ipairs(scenario.steps or {}) do
      local state = status(step) or "skipped"
      local symbol = symbols[state] or "-"
      output[#output + 1] = enabled and ((colors[state] or "") .. symbol .. colors.reset) or symbol
      if state == "failed" or state == "ambiguous" or state == "undefined" or state == "pending" then
        details[#details + 1] = string.format("%s:%s: %s: %s", scenario.path or "", tostring(step.line or ""), state, escape(step.error or step.snippet or step.text))
      end
    end
    if scenario.hook_error then details[#details + 1] = "Hook error: " .. escape(scenario.hook_error) end
  end
  output[#output + 1] = "\n"
  local seen_errors = {}
  for _, message in ipairs(report and report.hook_errors or {}) do
    local text = escape(message)
    seen_errors[text] = true
    details[#details + 1] = "Hook error: " .. text
  end
  for _, message in ipairs(report and report.errors or {}) do
    local text = escape(message)
    if not seen_errors[text] then details[#details + 1] = text end
  end
  for _, detail in ipairs(details) do output[#output + 1] = detail .. "\n" end
  local groups = {
    {label = "Failing Scenarios:", statuses = {failed = true, ambiguous = true}},
    {label = "Undefined Scenarios:", statuses = {undefined = true}},
    {label = "Pending Scenarios:", statuses = {pending = true}},
  }
  for _, group in ipairs(groups) do
    local emitted = false
    for _, scenario in ipairs(report and report.scenarios or {}) do
      if group.statuses[scenario.status] then
        if not emitted then output[#output + 1] = group.label .. "\n"; emitted = true end
        output[#output + 1] = string.format("  %s:%s %s: %s\n", scenario.path or "", tostring(scenario.line or ""), scenario.keyword or "Scenario", scenario.name or "")
      end
    end
  end
  local scenario_counts = counts.scenarios or {}
  local step_counts = counts.steps or {}
  local function summary(subject, values)
    local parts = {}
    for _, state in ipairs({"passed", "failed", "undefined", "pending", "skipped", "ambiguous"}) do if (values[state] or 0) > 0 then parts[#parts + 1] = values[state] .. " " .. state end end
    if #parts == 0 then parts[1] = "0 passed" end
    return tostring((function() local n=0; for _,v in pairs(values) do n=n+v end; return n end)()) .. " " .. subject .. " (" .. table.concat(parts, ", ") .. ")"
  end
  output[#output + 1] = summary("scenarios", scenario_counts) .. ", " .. summary("steps", step_counts)
  local snippets, seen = {}, {}
  for _, item in ipairs(report and report.snippets or {}) do
    local snippet = type(item) == "table" and (item.snippet or item.code or item.text) or item
    if snippet and not seen[snippet] then seen[snippet] = true; snippets[#snippets + 1] = snippet end
  end
  if #snippets > 0 then
    output[#output + 1] = "\nYou can implement step definitions for undefined steps with:"
    for _, snippet in ipairs(snippets) do
      for line in (tostring(snippet) .. "\n"):gmatch("(.-)\n") do output[#output + 1] = "\n  " .. line end
    end
  end
  return table.concat(output)
end
return progress
