local args = {}

function args.usage()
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
    return { format = name, out = out }
  end
  return { format = spec }
end

local FLAG_OPTIONS = {
  ["-h"] = function(opts)
    opts.help = true
  end,
  ["--help"] = function(opts)
    opts.help = true
  end,
  ["-v"] = function(opts)
    opts.version = true
  end,
  ["--version"] = function(opts)
    opts.version = true
  end,
  ["--no-color"] = function(opts)
    opts.color = false
  end,
  ["--strict"] = function(opts)
    opts.strict = true
  end,
  ["--dry-run"] = function(opts)
    opts.dry_run = true
  end,
  ["--fail-fast"] = function(opts)
    opts.fail_fast = true
  end,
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
      if entry.out then
        opts.out = entry.out
      end
    end,
  },
  out = {
    allow_dash = true,
    apply = function(opts, arg)
      opts.out = arg
      if #opts.formats > 0 then
        opts.formats[#opts.formats].out = arg
      else
        opts.formats[1] = { format = opts.format, out = arg }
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

function args.parse(argv)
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
  while i <= #argv do
    local value = argv[i]
    if not positional and value == "--" then
      positional = true
    elseif not positional and FLAG_OPTIONS[value] then
      FLAG_OPTIONS[value](opts)
    elseif not positional and VALUE_OPTIONS[value] then
      local spec = VALUE_OPTIONS[value]
      local arg = argv[i + 1]
      if not arg or (not spec.allow_dash and arg:sub(1, 1) == "-") then
        return nil, "missing value for " .. value
      end
      local apply_err = spec.apply(opts, arg)
      if apply_err then
        return nil, apply_err
      end
      i = i + 1
    elseif not positional and value:match("^%-%-[^=]+=") then
      local option, arg = value:match("^(%-%-[^=]+)=(.*)$")
      if arg == "" then
        return nil, "missing value for " .. option
      end
      local spec = VALUE_OPTIONS[option]
      if not spec then
        return nil, "unknown option: " .. option
      end
      local apply_err = spec.apply(opts, arg)
      if apply_err then
        return nil, apply_err
      end
    elseif not positional and value:sub(1, 1) == "-" then
      return nil, "unknown option: " .. value
    else
      opts.paths[#opts.paths + 1] = value
    end
    i = i + 1
  end
  if #opts.formats == 0 then
    opts.formats[1] = { format = opts.format, out = opts.out }
  end
  if #opts.paths == 0 then
    opts.paths[1] = "features"
  end
  return opts
end

return args
