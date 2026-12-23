---@alias CucumberStatus "passed" | "failed" | "undefined" | "pending" | "skipped" | "ambiguous"

local status = {}

---@type CucumberStatus[]
status.ORDER = { "passed", "failed", "undefined", "pending", "skipped", "ambiguous" }

---@return table<CucumberStatus, integer>
function status.new_counts()
  return {
    passed = 0,
    failed = 0,
    pending = 0,
    undefined = 0,
    ambiguous = 0,
    skipped = 0,
  }
end

---@param value string?
---@param strict boolean?
---@return boolean
function status.is_failure(value, strict)
  if value == "failed" or value == "ambiguous" then
    return true
  end
  if strict and (value == "undefined" or value == "pending") then
    return true
  end
  return false
end

return status
