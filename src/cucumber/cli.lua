local dsl = require("cucumber.dsl")
local formatter = require("cucumber.formatter")
local fs = require("cucumber.fs")
local gherkin = require("cucumber.gherkin")
local runner = require("cucumber.runner")
local status = require("cucumber.status")
local version = require("cucumber.version")

local cli = {}

local function usage()
  return table.concat({
    "Usage: cucumber-lua [options] [paths...]",
    "",
    "Options:",
    "  -r, --require PATH      Load Lua support/step files (repeatable)",
    "  -t, --tags EXPR         Run scenarios matching a tag expression",
    "  -f, --format FMT[:OUT]  Output: pretty, progress, json, junit, rerun, summary",
    "  -o, --out FILE          Write last formatter output to FILE (or - for stdout)",
    "  -n, --name PATTERN      Run matching scenario names (repeatable)",
    "      --order ORDER       Execution order: defined, random, or random:SEED",
    "      --retry N           Retry failed scenarios up to N times",
    "      --dry-run           Resolve steps without running hooks or steps",
    "      --fail-fast         Stop after the first failed scenario",
    "      --no-color          Disable ANSI colors",
    "      --strict            Fail on undefined or pending steps",
    "  -h, --help              Show this help",
    "  -v, --version           Show version",
  }, "\n")
end

local function parse_format_spec(spec)
  local name, out = spec:match("^([^:]+):(.+)$")
  if name then
    return {format = name, out = out}
  end
  return {format = spec}
end

local FLAG_OPTIONS = {
  ["-h"] = function(opts) opts.help = true end,
  ["--help"] = function(opts) opts.help = true end,
  ["-v"] = function(opts) opts.version = true end,
  ["--version"] = function(opts) opts.version = true end,
  ["--no-color"] = function(opts) opts.color = false end,
  ["--strict"] = function(opts) opts.strict = true end,
  ["--dry-run"] = function(opts) opts.dry_run = true end,
  ["--fail-fast"] = function(opts) opts.fail_fast = true end,
}

local VALUE_OPTION_SPECS = {
  require = {
    apply = function(opts, arg)
      opts.requires[#opts.requires + 1] = arg
    end,
  },
  tags = {
    apply = function(opts, arg)
      opts.tags = arg
    end,
  },
  format = {
    apply = function(opts, arg)
      local entry = parse_format_spec(arg)
      opts.formats[#opts.formats + 1] = entry
      opts.format = entry.format
      if entry.out then opts.out = entry.out end
    end,
  },
  out = {
    allow_dash = true,
    apply = function(opts, arg)
      opts.out = arg
      if #opts.formats > 0 then
        opts.formats[#opts.formats].out = arg
      else
        opts.formats[1] = {format = opts.format, out = arg}
      end
    end,
  },
  name = {
    allow_dash = true,
    apply = function(opts, arg)
      opts.name[#opts.name + 1] = arg
    end,
  },
  order = {
    apply = function(opts, arg)
      opts.order = arg
    end,
  },
  retry = {
    apply = function(opts, arg)
      local n = tonumber(arg)
      if not n or n < 0 or math.floor(n) ~= n then
        return "invalid retry count: " .. arg
      end
      opts.retry = n
    end,
  },
}

local VALUE_OPTIONS = {
  ["-r"] = VALUE_OPTION_SPECS.require,
  ["--require"] = VALUE_OPTION_SPECS.require,
  ["-t"] = VALUE_OPTION_SPECS.tags,
  ["--tags"] = VALUE_OPTION_SPECS.tags,
  ["-f"] = VALUE_OPTION_SPECS.format,
  ["--format"] = VALUE_OPTION_SPECS.format,
  ["-o"] = VALUE_OPTION_SPECS.out,
  ["--out"] = VALUE_OPTION_SPECS.out,
  ["-n"] = VALUE_OPTION_SPECS.name,
  ["--name"] = VALUE_OPTION_SPECS.name,
  ["--order"] = VALUE_OPTION_SPECS.order,
  ["--retry"] = VALUE_OPTION_SPECS.retry,
}

local function parse_args(args)
  local opts = {
    requires = {},
    paths = {},
    name = {},
    formats = {},
    format = "pretty",
    order = "defined",
    retry = 0,
  }
  local positional, i = false, 1
  while i <= #args do
    local value = args[i]
    if not positional and value == "--" then
      positional = true
    elseif not positional and FLAG_OPTIONS[value] then
      FLAG_OPTIONS[value](opts)
    elseif not positional and VALUE_OPTIONS[value] then
      local spec = VALUE_OPTIONS[value]
      local arg = args[i + 1]
      if not arg or (not spec.allow_dash and arg:sub(1, 1) == "-") then
        return nil, "missing value for " .. value
      end
      local apply_err = spec.apply(opts, arg)
      if apply_err then return nil, apply_err end
      i = i + 1
    elseif not positional and value:match("^%-%-[^=]+=") then
      local option, arg = value:match("^(%-%-[^=]+)=(.*)$")
      if arg == "" then return nil, "missing value for " .. option end
      local spec = VALUE_OPTIONS[option]
      if not spec then return nil, "unknown option: " .. option end
      local apply_err = spec.apply(opts, arg)
      if apply_err then return nil, apply_err end
    elseif not positional and value:sub(1, 1) == "-" then
      return nil, "unknown option: " .. value
    else
      opts.paths[#opts.paths + 1] = value
    end
    i = i + 1
  end
  if #opts.formats == 0 then
    opts.formats[1] = {format = opts.format, out = opts.out}
  end
  if #opts.paths == 0 then opts.paths[1] = "features" end
  return opts
end

local function split_lines(path)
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

local function expand_argfiles(paths)
  local expanded = {}
  for _, item in ipairs(paths) do
    if item:sub(1, 1) == "@" and #item > 1 then
      local file_path = item:sub(2)
      local contents, err = fs.read_file(file_path)
      if not contents then return nil, "cannot read argfile: " .. tostring(err) end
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
    if a_env and not b_env then return true end
    if b_env and not a_env then return false end
    return a < b
  end)
  return files
end

local function collect_lua(path)
  if fs.is_file(path) then
    if path:match("%.lua$") then return {path} end
    return {}
  end
  if fs.is_dir(path) then
    local files, err = fs.find_files(path, ".lua")
    if not files then return nil, err end
    return sort_support_files(files)
  end
  return nil, "cannot find require path: " .. path
end

local function load_files(paths)
  local loaded_seen = {}
  for _, path in ipairs(paths) do
    local files, err = collect_lua(path)
    if not files then return nil, err end
    for _, file in ipairs(files) do
      local norm = fs.normalize(file)
      if not loaded_seen[norm] then
        loaded_seen[norm] = true
        local ok, load_error = pcall(dofile, file)
        if not ok then return nil, tostring(load_error) end
      end
    end
  end
  return true
end

local function default_require_paths(paths)
  local candidates, seen = {}, {}
  local function add_root(root)
    for _, sub in ipairs({"support", "step_definitions"}) do
      local candidate = fs.join(root, sub)
      local norm = fs.normalize(candidate)
      if not seen[norm] and (fs.is_dir(candidate) or fs.is_file(candidate)) then
        seen[norm] = true
        candidates[#candidates + 1] = candidate
      end
    end
  end

  for _, original in ipairs(paths) do
    local path = split_lines(original)
    if fs.is_dir(path) then
      add_root(path)
    elseif fs.is_file(path) then
      local dir = fs.normalize(path):match("^(.*)/[^/]+$")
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

local function feature_files(paths)
  local files, seen = {}, {}
  for _, original in ipairs(paths) do
    local path = split_lines(original)
    if fs.is_file(path) then
      local norm = fs.normalize(path)
      if path:match("%.feature$") and not seen[norm] then
        files[#files + 1] = path
        seen[norm] = true
      elseif not path:match("%.feature$") then
        return nil, "not a feature file: " .. path
      end
    elseif fs.is_dir(path) then
      local found, err = fs.find_files(path, ".feature")
      if not found then return nil, err end
      for _, file in ipairs(found) do
        local norm = fs.normalize(file)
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

local function collect_line_filters(raw_paths)
  local line_filters, unfiltered, has_line_filters = {}, {}, false
  for _, path in ipairs(raw_paths) do
    local file, lines = split_lines(path)
    local norm = fs.normalize(file)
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

local function report_failed(report, strict)
  if report and (report.success == false or #(report.errors or {}) > 0) then
    return true
  end
  local counts = report and report.counts or {}
  local scenario_counts = counts.scenarios or counts
  if (scenario_counts.failed or 0) > 0 or (scenario_counts.ambiguous or 0) > 0 then
    return true
  end
  if strict and ((scenario_counts.undefined or 0) > 0 or (scenario_counts.pending or 0) > 0) then
    return true
  end
  for _, feature in ipairs(report and report.features or {}) do
    for _, scenario in ipairs(feature.scenarios or {}) do
      if status.is_failure(scenario.status, strict) then return true end
      for _, step in ipairs(scenario.steps or {}) do
        if type(step) == "table" and status.is_failure(step.status, strict) then
          return true
        end
      end
    end
  end
  return false
end

local function fail_cli(message)
  io.stderr:write("cucumber-lua: " .. tostring(message) .. "\n")
  return 1
end

function cli.main(args)
  args = args or _G.arg or {}
  local opts, err = parse_args(args)
  if not opts then
    io.stderr:write("cucumber-lua: " .. err .. "\n\n" .. usage() .. "\n")
    return 1
  end
  if opts.help then
    io.write(usage(), "\n")
    return 0
  end
  if opts.version then
    io.write("cucumber-lua " .. version._VERSION .. "\n")
    return 0
  end

  for _, entry in ipairs(opts.formats) do
    local selected, format_error = formatter.get(entry.format)
    if not selected then return fail_cli(format_error) end
  end

  local raw_paths, expand_err = expand_argfiles(opts.paths)
  if not raw_paths then return fail_cli(expand_err) end
  if #raw_paths == 0 then raw_paths[1] = "features" end

  local requires = #opts.requires > 0 and opts.requires or default_require_paths(raw_paths)
  dsl.reset()
  dsl.install_globals()
  local loaded, load_error = load_files(requires)
  if not loaded then return fail_cli(load_error) end

  local paths, path_error = feature_files(raw_paths)
  if not paths then return fail_cli(path_error) end

  local features = {}
  for _, path in ipairs(paths) do
    local text, read_error = fs.read_file(path)
    if not text then return fail_cli(read_error) end
    local feature, parse_error = gherkin.parse(text, path)
    if not feature then return fail_cli(parse_error) end
    features[#features + 1] = feature
  end

  local ok, report = pcall(runner.run, {
    features = features,
    tags = opts.tags,
    line_filters = collect_line_filters(raw_paths),
    strict = opts.strict,
    dry_run = opts.dry_run,
    fail_fast = opts.fail_fast,
    name = opts.name,
    order = opts.order,
    retry = opts.retry,
  })
  if not ok then return fail_cli(report) end

  for _, entry in ipairs(opts.formats) do
    local format_options = {
      format = entry.format,
      out = entry.out,
      strict = opts.strict,
    }
    if opts.color ~= nil then
      format_options.color = opts.color
    elseif not entry.out or entry.out == "-" then
      format_options.color = true
    end
    local output, output_error = formatter.print(report, format_options)
    if not output then return fail_cli(output_error) end
  end

  return report_failed(report, opts.strict) and 1 or 0
end

cli.parse_args = parse_args
return cli
