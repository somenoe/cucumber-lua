local fs = require("cucumber.fs")

local loader = {}

function loader.split_lines(path)
  local lines = {}
  local current = path
  while true do
    local prefix, line = current:match("^(.*):(%d+)$")
    if prefix and prefix ~= "" then
      table.insert(lines, 1, tonumber(line))
      current = prefix
    else
      break
    end
  end
  return current, #lines > 0 and lines or nil
end

function loader.expand_argfiles(paths)
  local expanded = {}
  for _, item in ipairs(paths) do
    if item:sub(1, 1) == "@" and #item > 1 then
      local file_path = item:sub(2)
      local contents, err = fs.read_file(file_path)
      if not contents then
        return nil, "cannot read argfile: " .. tostring(err)
      end
      for token in contents:gmatch("%S+") do
        expanded[#expanded + 1] = token
      end
    else
      expanded[#expanded + 1] = item
    end
  end
  return expanded
end

local function sort_support_files(files)
  table.sort(files, function(a, b)
    local a_env = a:match("[/\\]env%.lua$") or a == "env.lua"
    local b_env = b:match("[/\\]env%.lua$") or b == "env.lua"
    if a_env and not b_env then
      return true
    end
    if b_env and not a_env then
      return false
    end
    return a < b
  end)
  return files
end

local function collect_lua(path)
  if fs.is_file(path) then
    if path:match("%.lua$") then
      return { path }
    end
    return {}
  end
  if fs.is_dir(path) then
    local files, err = fs.find_files(path, ".lua")
    if not files then
      return nil, err
    end
    return sort_support_files(files)
  end
  return nil, "cannot find require path: " .. path
end

function loader.load_files(paths)
  local loaded_seen = {}
  for _, path in ipairs(paths) do
    local files, err = collect_lua(path)
    if not files then
      return nil, err
    end
    for _, file in ipairs(files) do
      local norm = assert(fs.normalize(file))
      if not loaded_seen[norm] then
        loaded_seen[norm] = true
        local ok, load_error = pcall(dofile, file)
        if not ok then
          return nil, tostring(load_error)
        end
      end
    end
  end
  return true
end

function loader.default_require_paths(paths)
  local candidates, seen = {}, {}
  local function add_root(root)
    for _, sub in ipairs({ "support", "step_definitions" }) do
      local candidate = fs.join(root, sub)
      local norm = assert(fs.normalize(candidate))
      if not seen[norm] and (fs.is_dir(candidate) or fs.is_file(candidate)) then
        seen[norm] = true
        candidates[#candidates + 1] = candidate
      end
    end
  end

  for _, original in ipairs(paths) do
    local path = loader.split_lines(original)
    if fs.is_dir(path) then
      add_root(path)
    elseif fs.is_file(path) then
      local normalized = assert(fs.normalize(path))
      local dir = normalized:match("^(.*)/[^/]+$")
      if dir and dir ~= "" then
        add_root(dir)
      end
    end
  end
  if #candidates == 0 then
    add_root("features")
  end
  return candidates
end

function loader.feature_files(paths)
  local files, seen = {}, {}
  for _, original in ipairs(paths) do
    local path = loader.split_lines(original)
    if fs.is_file(path) then
      local norm = assert(fs.normalize(path))
      if path:match("%.feature$") and not seen[norm] then
        files[#files + 1] = path
        seen[norm] = true
      elseif not path:match("%.feature$") then
        return nil, "not a feature file: " .. path
      end
    elseif fs.is_dir(path) then
      local found, err = fs.find_files(path, ".feature")
      if not found then
        return nil, err
      end
      for _, file in ipairs(found) do
        local norm = assert(fs.normalize(file))
        if not seen[norm] then
          files[#files + 1] = file
          seen[norm] = true
        end
      end
    else
      return nil, "cannot find feature path: " .. path
    end
  end
  table.sort(files)
  return files
end

function loader.collect_line_filters(raw_paths)
  local line_filters, unfiltered, has_line_filters = {}, {}, false
  for _, path in ipairs(raw_paths) do
    local file, lines = loader.split_lines(path)
    local norm = assert(fs.normalize(file))
    if lines then
      if not unfiltered[norm] then
        line_filters[norm] = line_filters[norm] or {}
        for _, line in ipairs(lines) do
          line_filters[norm][#line_filters[norm] + 1] = line
        end
        has_line_filters = true
      end
    else
      unfiltered[norm] = true
      line_filters[norm] = nil
    end
  end
  return has_line_filters and line_filters or nil
end

return loader
