local progress = {}

local colors = {
  passed = "\27[32m",
  failed = "\27[31m",
  ambiguous = "\27[31m",
  undefined = "\27[33m",
  pending = "\27[33m",
  skipped = "\27[36m",
  reset = "\27[0m",
}

local symbols = {
  passed = ".",
  failed = "F",
  ambiguous = "F",
  undefined = "U",
  pending = "P",
  skipped = "-",
}

local function status_of(value)
  if type(value) == "table" then return value.status or value.result end
  return value
end

local function strip_ansi(text)
  return tostring(text or ""):gsub("\27%[[%d;]*m", "")
end

local function summarize(subject, values)
  local parts = {}
  local total = 0
  local order = {"passed", "failed", "undefined", "pending", "skipped", "ambiguous"}
  for _, state in ipairs(order) do
    local n = values[state] or 0
    total = total + n
    if n > 0 then
      parts[#parts + 1] = n .. " " .. state
    end
  end
  if #parts == 0 then parts[1] = "0 passed" end
  return tostring(total) .. " " .. subject .. " (" .. table.concat(parts, ", ") .. ")"
end

function progress.format(report, options)
  options = options or {}
  local enabled = options.color ~= false and options.no_color ~= true
  local output, details = {}, {}
  local counts = report and report.counts or {}

  for _, scenario in ipairs(report and report.scenarios or {}) do
    for _, step in ipairs(scenario.steps or {}) do
      local state = status_of(step) or "skipped"
      local symbol = symbols[state] or "-"
      if enabled then
        output[#output + 1] = (colors[state] or "") .. symbol .. colors.reset
      else
        output[#output + 1] = symbol
      end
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

  output[#output + 1] = "\n"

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
  for _, detail in ipairs(details) do
    output[#output + 1] = detail .. "\n"
  end

  local groups = {
    {label = "Failing Scenarios:", statuses = {failed = true, ambiguous = true}},
    {label = "Undefined Scenarios:", statuses = {undefined = true}},
    {label = "Pending Scenarios:", statuses = {pending = true}},
  }
  for _, group in ipairs(groups) do
    local emitted = false
    for _, scenario in ipairs(report and report.scenarios or {}) do
      if group.statuses[scenario.status] then
        if not emitted then
          output[#output + 1] = group.label .. "\n"
          emitted = true
        end
        output[#output + 1] = string.format(
          "  %s:%s %s: %s\n",
          scenario.path or "",
          tostring(scenario.line or ""),
          scenario.keyword or "Scenario",
          scenario.name or ""
        )
      end
    end
  end

  local scenario_counts = counts.scenarios or {}
  local step_counts = counts.steps or {}
  output[#output + 1] = summarize("scenarios", scenario_counts) .. ", " .. summarize("steps", step_counts)
  if report and report.seed then
    output[#output + 1] = "\nRandomized with seed " .. tostring(report.seed)
  end

  local snippets, seen = {}, {}
  for _, item in ipairs(report and report.snippets or {}) do
    local snippet = type(item) == "table" and (item.snippet or item.code or item.text) or item
    if snippet and not seen[snippet] then
      seen[snippet] = true
      snippets[#snippets + 1] = snippet
    end
  end
  if #snippets > 0 then
    output[#output + 1] = "\nYou can implement step definitions for undefined steps with:"
    for _, snippet in ipairs(snippets) do
      for line in (tostring(snippet) .. "\n"):gmatch("(.-)\n") do
        output[#output + 1] = "\n  " .. line
      end
    end
  end
  return table.concat(output)
end

return progress
