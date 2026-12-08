local cli = {}

local function usage()
  return table.concat({
    "Usage: cucumber-lua [options] [paths...]",
    "",
    "Options:",
    "  -r, --require PATH  Load Lua support/step files (repeatable)",
    "  -t, --tags EXPR     Run scenarios matching a tag expression",
    "      --no-color      Disable ANSI colors",
    "      --strict        Fail on undefined or pending steps",
    "  -h, --help          Show this help",
    "  -v, --version       Show version",
  }, "\n")
end

local function option_value(args, index, option, inline)
  if inline ~= nil then return inline, index end
  local value = args[index + 1]
  if not value or value:sub(1, 1) == "-" then
    return nil, index, "missing value for " .. option
  end
  return value, index + 1
end

local function parse_args(args)
  local opts = {requires = {}, paths = {}}
  local positional = false
  local i = 1
  while i <= #args do
    local value = args[i]
    if not positional and value == "--" then
      positional = true
    elseif not positional and (value == "-h" or value == "--help") then
      opts.help = true
    elseif not positional and (value == "-v" or value == "--version") then
      opts.version = true
    elseif not positional and (value == "--no-color") then
      opts.color = false
    elseif not positional and value == "--strict" then
      opts.strict = true
    elseif not positional and (value == "-r" or value == "--require" or value == "-t" or value == "--tags") then
      local option = value
      local arg, next_index, err = option_value(args, i, option)
      if not arg then return nil, err end
      if option == "-r" or option == "--require" then opts.requires[#opts.requires + 1] = arg
      else opts.tags = arg end
      i = next_index
    elseif not positional and (value:match("^%-%-require=") or value:match("^%-%-tags=")) then
      local option, arg = value:match("^(%-%-[^=]+)=(.*)$")
      if arg == "" then return nil, "missing value for " .. option end
      if option == "--require" then opts.requires[#opts.requires + 1] = arg
      elseif option == "--tags" then opts.tags = arg
      else return nil, "unknown option: " .. option end
    elseif not positional and value:sub(1, 1) == "-" then
      return nil, "unknown option: " .. value
    else
      opts.paths[#opts.paths + 1] = value
    end
    i = i + 1
  end
  if #opts.paths == 0 then opts.paths[1] = "features" end
  return opts
end

local function split_line(path)
  local file, line = path:match("^(.*):(%d+)$")
  if file and file ~= "" then return file, tonumber(line) end
  return path
end

local function collect_lua(fs, path)
  if fs.is_file(path) then
    if path:match("%.lua$") then return {path} end
    return {}
  end
  if fs.is_dir(path) then return fs.find_files(path, ".lua") end
  return nil, "cannot find require path: " .. path
end

local function load_files(fs, paths)
  for _, path in ipairs(paths) do
    local files, err = collect_lua(fs, path)
    if not files then return nil, err end
    for _, file in ipairs(files) do
      local ok, load_error = pcall(dofile, file)
      if not ok then return nil, tostring(load_error) end
    end
  end
  return true
end

local function feature_files(fs, paths)
  local files, seen = {}, {}
  for _, original in ipairs(paths) do
    local path = split_line(original)
    if fs.is_file(path) then
      if path:match("%.feature$") and not seen[path] then
        files[#files + 1], seen[path] = path, true
      elseif not path:match("%.feature$") then
        return nil, "not a feature file: " .. path
      end
    elseif fs.is_dir(path) then
      for _, file in ipairs(fs.find_files(path, ".feature")) do
        if not seen[file] then files[#files + 1], seen[file] = file, true end
      end
    else
      return nil, "cannot find feature path: " .. path
    end
  end
  table.sort(files)
  return files
end

local function report_failed(report, strict)
  local counts = report and report.counts or {}
  if (counts.failed or 0) > 0 or (counts.ambiguous or 0) > 0 then return true end
  if strict and ((counts.undefined or 0) > 0 or (counts.pending or 0) > 0) then return true end
  for _, feature in ipairs(report and report.features or {}) do
    for _, scenario in ipairs(feature.scenarios or {}) do
      local status = scenario.status or scenario.result
      if status == "failed" or status == "ambiguous" then return true end
      if strict and (status == "undefined" or status == "pending") then return true end
      for _, step in ipairs(scenario.steps or {}) do
        local state = type(step) == "table" and (step.status or step.result)
        if state == "failed" or state == "ambiguous" then return true end
        if strict and (state == "undefined" or state == "pending") then return true end
      end
    end
  end
  return false
end

function cli.main(args)
  args = args or _G.arg or {}
  local opts, err = parse_args(args)
  if not opts then io.stderr:write("cucumber-lua: " .. err .. "\n\n" .. usage() .. "\n"); return 1 end
  if opts.help then io.write(usage(), "\n"); return 0 end
  if opts.version then io.write("cucumber-lua 0.0-3\n"); return 0 end

  local fs = require("cucumber.fs")
  local gherkin = require("cucumber.gherkin")
  local dsl = require("cucumber.dsl")
  local runner = require("cucumber.runner")
  local formatter = require("cucumber.formatter")

  local requires = opts.requires
  local defaults = #requires == 0
  if defaults then requires = {"features/support", "features/step_definitions"} end
  dsl.reset()
  dsl.install_globals()
  if defaults then
    for i = #requires, 1, -1 do
      if not fs.is_dir(requires[i]) and not fs.is_file(requires[i]) then table.remove(requires, i) end
    end
  end
  local loaded, load_error = load_files(fs, requires)
  if not loaded then io.stderr:write("cucumber-lua: " .. load_error .. "\n"); return 1 end

  local paths, path_error = feature_files(fs, opts.paths)
  if not paths then io.stderr:write("cucumber-lua: " .. path_error .. "\n"); return 1 end
  local features = {}
  for _, path in ipairs(paths) do
    local text, read_error = fs.read_file(path)
    if not text then io.stderr:write("cucumber-lua: " .. tostring(read_error) .. "\n"); return 1 end
    local feature, parse_error = gherkin.parse(text, path)
    if not feature then io.stderr:write("cucumber-lua: " .. tostring(parse_error) .. "\n"); return 1 end
    features[#features + 1] = feature
  end

  local line_filter
  for _, path in ipairs(opts.paths) do
    local file, line = split_line(path)
    if line then line_filter = {path = file, line = line}; break end
  end
  local ok, report = pcall(runner.run, {features = features, tags = opts.tags, line = line_filter, strict = opts.strict})
  if not ok then io.stderr:write("cucumber-lua: " .. tostring(report) .. "\n"); return 1 end
  formatter.print(report, {color = opts.color ~= false})
  return report_failed(report, opts.strict) and 1 or 0
end

cli.parse_args = parse_args
return cli
