package.path = "./src/?.lua;./spec/support/?.lua;./spec/?.lua;" .. package.path
local spec = require("dsl")

local fs = require("cucumber.fs")
local files = assert(fs.find_files("./spec", "_spec.lua"))
for _, file in ipairs(files) do
  local module = file:gsub("^%./spec/", ""):gsub("%.lua$", ""):gsub("/", ".")
  require(module)
end

print("")
spec.print_failures()
print("")
local fails = spec.print_summary()
print("")

if fails > 0 then
  os.exit(1)
end
