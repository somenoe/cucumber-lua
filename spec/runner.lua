-- luacheck: globals printFailures printSummary
package.path = "./src/?.lua;./spec/?.lua;" .. package.path
require("dsl")

local fs = require("cucumber.fs")
local files = assert(fs.find_files("./spec", "_spec.lua"))
for _, file in ipairs(files) do
  local module = file:gsub("^%./spec/", ""):gsub("%.lua$", ""):gsub("/", ".")
  require(module)
end

print("")
printFailures()
print("")
local fails = printSummary()
print("")

if fails > 0 then
  os.exit(1)
end
