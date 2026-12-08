local formatter = {}
local fs = require("cucumber.fs")
local modules = {
  pretty = "cucumber.formatters.pretty",
  progress = "cucumber.formatters.progress",
  json = "cucumber.formatters.json",
  junit = "cucumber.formatters.junit",
}
local loaded = {}

function formatter.get(name)
  name = name or "pretty"
  local module = modules[name]
  if not module then return nil, "unknown format: " .. tostring(name) end
  if not loaded[name] then loaded[name] = require(module) end
  return loaded[name]
end

function formatter.format(report, options)
  options = options or {}
  local selected, err = formatter.get(options.format)
  if not selected then return nil, err end
  return selected.format(report, options)
end

function formatter.print(report, options)
  options = options or {}
  local render_options = options
  if options.out and options.color == nil then
    render_options = {}
    for key, value in pairs(options) do render_options[key] = value end
    render_options.color = false
  end
  local output, err = formatter.format(report, render_options)
  if not output then return nil, err end
  if options.out then
    local ok, write_error = fs.write_file(options.out, output .. "\n")
    if not ok then return nil, write_error end
  else
    io.write(output, "\n")
  end
  return output
end

return formatter
