local compat = {}

---@type fun(values: table, first?: integer, last?: integer): any
compat.unpack = table.unpack or rawget(_G, "unpack")

function compat.pack(...)
  if table.pack then
    return table.pack(...)
  end
  return { n = select("#", ...), ... }
end

function compat.shell_ok(a, b, c)
  if type(a) == "number" then
    return a == 0
  end
  if a == true and b == "exit" then
    return c == 0
  end
  if type(c) == "number" then
    return c == 0
  end
  return a == true
end

return compat
