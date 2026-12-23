local compat = require("cucumber.compat")

local fs = {}

local ok_lfs, lfs = pcall(require, "lfs")
if not ok_lfs then
  lfs = nil
end

local windows = package.config and package.config:sub(1, 1) == "\\"

local function quote(value)
  value = tostring(value)
  if windows then
    return '"' .. value:gsub('"', '""') .. '"'
  end
  return "'" .. value:gsub("'", "'\\''") .. "'"
end

function fs.normalize(path)
  if not path then
    return nil
  end
  local normalized = tostring(path):gsub("\\", "/")
  normalized = normalized:gsub("^%./", "")
  return normalized
end

function fs.join(...)
  local parts = { ... }
  local out = ""
  for i = 1, #parts do
    local part = tostring(parts[i] or ""):gsub("\\", "/")
    if part ~= "" then
      if out == "" then
        out = part:gsub("/+$", "")
        if out == "" and part:sub(1, 1) == "/" then
          out = "/"
        end
        if out:match("^%a:$") and part:match("^%a:/+$") then
          out = out .. "/"
        end
      else
        local prefix = out:gsub("/+$", "")
        if prefix == "" and out:sub(1, 1) == "/" then
          prefix = "/"
        end
        part = part:gsub("^/+", ""):gsub("/+$", "")
        out = prefix == "/" and (prefix .. part) or (prefix .. "/" .. part)
      end
    end
  end
  return out
end

local function attributes(path)
  if lfs then
    return lfs.attributes(path)
  end
  local target = windows and tostring(path):gsub("/", "\\") or path
  local command = windows and ("if exist " .. quote(target) .. " (exit 0) else (exit 1)") or ("test -e " .. quote(path))
  local a, b, c = os.execute(command)
  if not compat.shell_ok(a, b, c) then
    return nil
  end
  local dir_target = windows and (target:sub(-1) == "\\" and target or (target .. "\\")) or path
  local dir_command = windows and ("if exist " .. quote(dir_target) .. " (exit 0) else (exit 1)")
    or ("test -d " .. quote(path))
  a, b, c = os.execute(dir_command)
  return { mode = compat.shell_ok(a, b, c) and "directory" or "file" }
end

---@param path string
---@return boolean
function fs.is_dir(path)
  local attr = attributes(path)
  return attr ~= nil and attr.mode == "directory"
end

---@param path string
---@return boolean
function fs.is_file(path)
  local attr = attributes(path)
  return attr ~= nil and attr.mode == "file"
end

---@param path string
---@return string[]?, string?
function fs.list_dir(path)
  local entries = {}
  if lfs then
    local ok, iter, state = pcall(lfs.dir, path)
    if not ok then
      return nil, iter
    end
    for name in iter, state do
      if name ~= "." and name ~= ".." then
        entries[#entries + 1] = name
      end
    end
  else
    local target = windows and tostring(path):gsub("/", "\\") or path
    local command = windows and ("dir /b /a " .. quote(target) .. " 2>NUL")
      or ("ls -A " .. quote(path) .. " 2>/dev/null")
    local pipe, err = io.popen(command, "r")
    if not pipe then
      return nil, err
    end
    for name in pipe:lines() do
      if name ~= "." and name ~= ".." then
        entries[#entries + 1] = name
      end
    end
    local a, b, c = pipe:close()
    if not compat.shell_ok(a, b, c) then
      if windows and #entries == 0 and fs.is_dir(path) then
        return entries
      end
      return nil, "cannot list directory: " .. tostring(path)
    end
  end
  table.sort(entries)
  return entries
end

---@param path string
---@param suffix? string
---@return string[]?, string?
function fs.find_files(path, suffix)
  local result = {}
  local function visit(dir)
    local entries, err = fs.list_dir(dir)
    if not entries then
      return nil, err
    end
    for _, name in ipairs(entries) do
      local full = fs.join(dir, name)
      if fs.is_dir(full) then
        local ok, visit_err = visit(full)
        if not ok then
          return nil, visit_err
        end
      elseif not suffix or suffix == "" or name:sub(-#suffix) == suffix then
        result[#result + 1] = full
      end
    end
    return true
  end
  local ok, err = visit(path)
  if not ok then
    return nil, err
  end
  table.sort(result)
  return result
end

---@param path string
---@return string?, string?
function fs.read_file(path)
  local file, err = io.open(path, "rb")
  if not file then
    return nil, err
  end
  local contents, read_err = file:read("*a")
  file:close()
  if not contents then
    return nil, read_err or ("cannot read file: " .. tostring(path))
  end
  contents = contents:gsub("^\239\187\191", "")
  return (contents:gsub("\r\n", "\n"))
end

---@param path string
---@param contents string
---@return true?, string?
function fs.write_file(path, contents)
  local file, err = io.open(path, "wb")
  if not file then
    return nil, err
  end
  local ok, write_error = file:write(contents)
  if not ok then
    file:close()
    return nil, write_error
  end
  local closed, close_error = file:close()
  if not closed then
    return nil, close_error
  end
  return true
end

return fs
