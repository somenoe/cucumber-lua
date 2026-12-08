local expression = require("cucumber.expression")

local dsl = {}

local function new_registry()
  return {
    steps = {},
    before = {},
    after = {},
    around = {},
    before_all = {},
    after_all = {},
    before_step = {},
    after_step = {},
    parameter_types = expression.new_registry(),
    world_constructor = nil,
  }
end

local registry = new_registry()
local unpack_values = unpack or table.unpack
local pending_marker = {}

local function pack(...)
  return {n = select("#", ...), ...}
end

local function source_location(level)
  local info = debug and debug.getinfo and debug.getinfo(level, "Sl")
  if not info then return nil end
  return {file = info.short_src or info.source, line = info.currentline}
end

local function register_step(keyword, pattern, fn)
  assert(type(pattern) == "string", keyword .. " pattern must be a string")
  assert(type(fn) == "function", keyword .. " definition must be a function")
  local compiled = nil
  if expression.is_cucumber_expression(pattern) then
    compiled = expression.compile(pattern, registry.parameter_types)
  end
  registry.steps[#registry.steps + 1] = {
    keyword = keyword,
    pattern = pattern,
    compiled = compiled,
    fn = fn,
    location = source_location(4),
  }
end

for _, keyword in ipairs({"Given", "When", "Then", "And", "But", "DefineStep"}) do
  local name = keyword
  dsl[name] = function(pattern, fn)
    register_step(name, pattern, fn)
  end
end

local function register_hook(list, tag_expr, fn)
  if type(tag_expr) == "function" then
    fn, tag_expr = tag_expr, nil
  end
  assert(type(fn) == "function", "hook requires a function")
  list[#list + 1] = {tag_expr = tag_expr, fn = fn, location = source_location(4)}
end

dsl.Before = function(tag_expr, fn)
  register_hook(registry.before, tag_expr, fn)
end

dsl.After = function(tag_expr, fn)
  register_hook(registry.after, tag_expr, fn)
end

dsl.Around = function(tag_expr, fn)
  register_hook(registry.around, tag_expr, fn)
end

dsl.BeforeAll = function(fn)
  assert(type(fn) == "function", "BeforeAll hook must be a function")
  registry.before_all[#registry.before_all + 1] = {fn = fn, location = source_location(3)}
end

dsl.AfterAll = function(fn)
  assert(type(fn) == "function", "AfterAll hook must be a function")
  registry.after_all[#registry.after_all + 1] = {fn = fn, location = source_location(3)}
end

dsl.BeforeStep = function(tag_expr, fn)
  register_hook(registry.before_step, tag_expr, fn)
end

dsl.AfterStep = function(tag_expr, fn)
  register_hook(registry.after_step, tag_expr, fn)
end

function dsl.ParameterType(spec)
  expression.register_type(registry.parameter_types, spec)
end

function dsl.SetWorldConstructor(fn)
  assert(fn == nil or type(fn) == "function", "World constructor must be a function or nil")
  registry.world_constructor = fn
end

function dsl.Pending(message)
  error({[pending_marker] = true, message = message or "Pending"}, 0)
end

dsl.pending_marker = pending_marker

function dsl.registry()
  return registry
end

function dsl.reset()
  registry = new_registry()
  dsl._registry = registry
end

dsl._registry = registry

local GLOBAL_NAMES = {
  "Given", "When", "Then", "And", "But", "DefineStep",
  "Before", "After", "Around", "BeforeAll", "AfterAll",
  "BeforeStep", "AfterStep", "ParameterType", "SetWorldConstructor", "Pending",
}

function dsl.install_globals()
  for _, name in ipairs(GLOBAL_NAMES) do
    _G[name] = dsl[name]
  end
  _G.World = {}
  return dsl
end

function dsl.resolve(step)
  local matches = {}
  for _, definition in ipairs(registry.steps) do
    if definition.compiled then
      local captures = definition.compiled.match(step.text)
      if captures then
        matches[#matches + 1] = {definition = definition, captures = captures}
      end
    else
      local found = pack(string.find(step.text, definition.pattern))
      if found[1] then
        local captures = {n = found.n - 2}
        for i = 3, found.n do
          captures[i - 2] = found[i]
        end
        matches[#matches + 1] = {definition = definition, captures = captures}
      end
    end
  end
  if #matches == 0 then return "undefined", nil end
  if #matches > 1 then return "ambiguous", matches end
  return "matched", matches[1]
end

function dsl.invoke(match, argument)
  local captures = match.captures
  local count = captures.n or #captures
  local args = {}
  for i = 1, count do
    args[i] = captures[i]
  end
  if argument ~= nil then
    count = count + 1
    args[count] = argument
  end
  return match.definition.fn(unpack_values(args, 1, count))
end

function dsl.is_pending(err)
  return type(err) == "table" and err[pending_marker] == true
end

function dsl.snippet(step)
  local keyword = step.primary_keyword or step.keyword or "Given"
  if keyword == "And" or keyword == "But" or keyword == "*" then
    keyword = "Given"
  end
  local escaped = step.text:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
  local arg_name = ""
  if step.argument then
    if step.argument.type == "doc_string" then
      arg_name = "doc_string"
    elseif step.argument.type == "data_table" then
      arg_name = "data_table"
    end
  end
  local msg = "Write code here that turns the phrase above into concrete actions"
  return string.format(
    "%s(%q, function(%s)\n  -- %s\n  Pending(%q)\nend)",
    keyword,
    "^" .. escaped .. "$",
    arg_name,
    msg,
    msg
  )
end

return dsl
