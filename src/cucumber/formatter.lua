local fs = require("cucumber.fs")

local formatter = {}

local modules = {
  pretty = "cucumber.formatters.pretty",
  progress = "cucumber.formatters.progress",
  json = "cucumber.formatters.json",
  junit = "cucumber.formatters.junit",
  rerun = "cucumber.formatters.rerun",
  summary = "cucumber.formatters.summary",
}
local loaded = {}

function formatter.register(name, mod)
  assert(type(name) == "string" and name ~= "", "formatter name must be a non-empty string")
  assert(
    type(mod) == "table" and type(mod.format) == "function",
    "formatter must have a format(report, options) function"
  )
  loaded[name] = mod
end

function formatter.get(name)
  name = name or "pretty"
  if loaded[name] then
    return loaded[name]
  end
  local mod_path = modules[name]
  if not mod_path then
    return nil, "unknown format: " .. tostring(name)
  end
  loaded[name] = require(mod_path)
  return loaded[name]
end

function formatter.format(report, options)
  options = options or {}
  local selected, err = formatter.get(options.format)
  if not selected then
    return nil, err
  end
  return selected.format(report, options)
end

function formatter.print(report, options)
  options = options or {}
  local render_options = options
  if options.out and options.color == nil then
    render_options = {}
    for key, value in pairs(options) do
      render_options[key] = value
    end
    render_options.color = false
  end
  local output, err = formatter.format(report, render_options)
  if not output then
    return nil, err
  end
  if options.out and options.out ~= "-" then
    local ok, write_error = fs.write_file(options.out, output .. "\n")
    if not ok then
      return nil, write_error
    end
  else
    io.write(output, "\n")
  end
  return output
end

return formatter
