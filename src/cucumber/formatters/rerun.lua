local rerun = {}

function rerun.format(report, options)
  options = options or {}
  local strict = options.strict == true
  local by_file, order = {}, {}

  for _, scenario in ipairs(report and report.scenarios or {}) do
    local status = scenario.status
    local should_rerun = status == "failed"
      or status == "ambiguous"
      or (strict and (status == "undefined" or status == "pending"))
    if should_rerun and scenario.path and scenario.line then
      if not by_file[scenario.path] then
        by_file[scenario.path] = {}
        order[#order + 1] = scenario.path
      end
      by_file[scenario.path][#by_file[scenario.path] + 1] = tostring(scenario.line)
    end
  end

  local entries = {}
  for _, path in ipairs(order) do
    entries[#entries + 1] = path .. ":" .. table.concat(by_file[path], ":")
  end
  return table.concat(entries, "\n")
end

return rerun
