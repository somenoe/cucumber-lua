local inspect = require("inspect")

local spec = {}
local passes = 0
local fails = 0
local failures = {}

local descriptions = {
  size = 0,
  items = {},
}

function descriptions:push(item)
  self.size = self.size + 1
  self.items[self.size] = item
end

function descriptions:pop()
  if self.size <= 0 then
    return nil
  end
  local item = self.items[self.size]
  self.size = self.size - 1
  return item
end

function descriptions:concatenate()
  local parts = {}
  for i = 1, self.size do
    if i == 1 then
      parts[i] = self.items[i]
    else
      parts[i] = " (" .. self.items[i] .. ")"
    end
  end
  return table.concat(parts)
end

local function red(str)
  return "\27[31m" .. str .. "\27[0m"
end

local function green(str)
  return "\27[32m" .. str .. "\27[0m"
end

local function traceback()
  local line = string.match(debug.traceback(), "[^\n]+in function <[^\n]+")
  if line then
    return (string.gsub(string.gsub(line, ": in function <.+>", ""), "%s+", ""))
  end
end

local function record_failure(name, err)
  local msg = type(err) == "table" and err.message or tostring(err or "")
  failures[#failures + 1] = red("\nFAIL ") .. descriptions:concatenate() .. " " .. name .. ":\n  - " .. msg
end

function spec.describe(name, fn)
  descriptions:push(name)
  fn()
  descriptions:pop()
end

function spec.it(name, fn)
  local pass, err = pcall(fn)
  if pass then
    passes = passes + 1
    io.write(green("."))
  else
    fails = fails + 1
    record_failure(name, err)
    io.write(red("."))
  end
end

function spec.fail(message)
  error({ message = message .. "\n    " .. (traceback() or "") })
end

function spec.equal(a, b)
  if a ~= b then
    spec.fail("expected " .. inspect(a) .. " to equal " .. inspect(b))
  end
end

function spec.print_failures()
  for _, v in ipairs(failures) do
    print(v)
  end
end

function spec.print_summary()
  print(green(passes) .. " passed, " .. red(fails) .. " failed")
  return fails
end

function spec.install_globals()
  _G.describe = spec.describe
  _G.it = spec.it
  _G.equal = spec.equal
  _G.fail = spec.fail
  return spec
end

spec.install_globals()
return spec
