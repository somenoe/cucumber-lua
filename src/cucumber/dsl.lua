local compat = require("cucumber.compat")
local expression = require("cucumber.expression")
local tag_expression = require("cucumber.tag_expression")

local dsl = {}

local Registry = {}
Registry.__index = Registry

local pending_marker = {}
dsl.pending_marker = pending_marker

function dsl.new_registry()
  return setmetatable({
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
  }, Registry)
end

local registry = dsl.new_registry()

local function source_location(level)
  local info = debug and debug.getinfo and debug.getinfo(level, "Sl")
  if not info then
    return nil
  end
  return { file = info.short_src or info.source, line = info.currentline }
end

function Registry:register_step(keyword, pattern, fn, level)
  assert(type(pattern) == "string", keyword .. " pattern must be a string")
  assert(type(fn) == "function", keyword .. " definition must be a function")
  local compiled = nil
  if expression.is_cucumber_expression(pattern) then
    compiled = expression.compile(pattern, self.parameter_types)
  end
  self.steps[#self.steps + 1] = {
    keyword = keyword,
    pattern = pattern,
    compiled = compiled,
    fn = fn,
    location = source_location(level or 4),
  }
end

function Registry:register_hook(kind, tag_expr, fn, level)
  if type(tag_expr) == "function" then
    fn, tag_expr = tag_expr, nil
  end
  assert(type(fn) == "function", "hook requires a function")
  local compiled_tags = tag_expression.parse(tag_expr)
  local list = self[kind]
  list[#list + 1] = {
    tag_expr = tag_expr,
    compiled_tags = compiled_tags,
    fn = fn,
    location = source_location(level or 4),
  }
end

function Registry:register_suite_hook(kind, fn, label, level)
  assert(type(fn) == "function", label .. " hook must be a function")
  local list = self[kind]
  list[#list + 1] = { fn = fn, location = source_location(level or 3) }
end

function Registry:register_parameter_type(spec)
  expression.register_type(self.parameter_types, spec)
end

function Registry:set_world_constructor(fn)
  assert(fn == nil or type(fn) == "function", "World constructor must be a function or nil")
  self.world_constructor = fn
end

function Registry:resolve(step)
  local matches = {}
  for _, definition in ipairs(self.steps) do
    if definition.compiled then
      local captures = definition.compiled.match(step.text)
      if captures then
        matches[#matches + 1] = { definition = definition, captures = captures }
      end
    else
      local found = compat.pack(string.find(step.text, definition.pattern))
      if found[1] then
        local captures = { n = found.n - 2 }
        for i = 3, found.n do
          captures[i - 2] = found[i]
        end
        matches[#matches + 1] = { definition = definition, captures = captures }
      end
    end
  end
  if #matches == 0 then
    return "undefined", nil
  end
  if #matches > 1 then
    return "ambiguous", matches
  end
  return "matched", matches[1]
end

function Registry:invoke(match, argument)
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
  return match.definition.fn(compat.unpack(args, 1, count))
end

for _, keyword in ipairs({ "Given", "When", "Then", "And", "But", "DefineStep" }) do
  local name = keyword
  dsl[name] = function(pattern, fn)
    registry:register_step(name, pattern, fn, 4)
  end
end

function dsl.Before(tag_expr, fn)
  registry:register_hook("before", tag_expr, fn, 4)
end

function dsl.After(tag_expr, fn)
  registry:register_hook("after", tag_expr, fn, 4)
end

function dsl.Around(tag_expr, fn)
  registry:register_hook("around", tag_expr, fn, 4)
end

function dsl.BeforeAll(fn)
  registry:register_suite_hook("before_all", fn, "BeforeAll", 3)
end

function dsl.AfterAll(fn)
  registry:register_suite_hook("after_all", fn, "AfterAll", 3)
end

function dsl.BeforeStep(tag_expr, fn)
  registry:register_hook("before_step", tag_expr, fn, 4)
end

function dsl.AfterStep(tag_expr, fn)
  registry:register_hook("after_step", tag_expr, fn, 4)
end

function dsl.ParameterType(spec)
  registry:register_parameter_type(spec)
end

function dsl.SetWorldConstructor(fn)
  registry:set_world_constructor(fn)
end

function dsl.Pending(message)
  error({ [pending_marker] = true, message = message or "Pending" }, 0)
end

function dsl.registry()
  return registry
end

local function set_registry(value)
  registry = value
  dsl._registry = value
end

function dsl.reset()
  set_registry(dsl.new_registry())
end

dsl._registry = registry

local GLOBAL_NAMES = {
  "Given",
  "When",
  "Then",
  "And",
  "But",
  "DefineStep",
  "Before",
  "After",
  "Around",
  "BeforeAll",
  "AfterAll",
  "BeforeStep",
  "AfterStep",
  "ParameterType",
  "SetWorldConstructor",
  "Pending",
}

local saved_globals = nil

local function snapshot_globals()
  local snapshot = {}
  for _, name in ipairs(GLOBAL_NAMES) do
    snapshot[name] = _G[name]
  end
  snapshot.World = _G.World
  return snapshot
end

local function assign_globals(world)
  for _, name in ipairs(GLOBAL_NAMES) do
    _G[name] = dsl[name]
  end
  _G.World = world
end

local function restore_globals(snapshot)
  for _, name in ipairs(GLOBAL_NAMES) do
    _G[name] = snapshot[name]
  end
  _G.World = snapshot.World
end

function dsl.install_globals()
  if not saved_globals then
    saved_globals = snapshot_globals()
  end
  assign_globals({})
  return dsl
end

function dsl.uninstall_globals()
  if not saved_globals then
    return dsl
  end
  restore_globals(saved_globals)
  saved_globals = nil
  return dsl
end

function dsl.with_isolated_globals(fn, ...)
  local prior_registry = registry
  local prior_globals = snapshot_globals()
  local prior_saved_globals = saved_globals
  saved_globals = nil
  dsl.reset()
  assign_globals({})
  local ok, report, err = pcall(fn, ...)
  set_registry(prior_registry)
  restore_globals(prior_globals)
  saved_globals = prior_saved_globals
  if not ok then
    error(report, 0)
  end
  return report, err
end

function dsl.resolve(step)
  return registry:resolve(step)
end

function dsl.invoke(match, argument)
  return registry:invoke(match, argument)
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
