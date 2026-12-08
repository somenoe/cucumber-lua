local summary = {}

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

function summary.format(report)
  local lines = {}
  local counts = report and report.counts or {}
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
        local loc = (scenario.path or "") .. (scenario.line and (":" .. tostring(scenario.line)) or "")
        lines[#lines + 1] = "cucumber-lua " .. loc
          .. " # " .. (scenario.keyword or "Scenario") .. ": " .. (scenario.name or "")
      end
    end
  end

  lines[#lines + 1] = summarize("scenarios", counts.scenarios or {})
    .. ", " .. summarize("steps", counts.steps or {})
  if report and report.seed then
    lines[#lines + 1] = "Randomized with seed " .. tostring(report.seed)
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

return summary
