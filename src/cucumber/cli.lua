local cli_args = require("cucumber.cli.args")
local dsl = require("cucumber.dsl")
local formatter = require("cucumber.formatter")
local fs = require("cucumber.fs")
local gherkin = require("cucumber.gherkin")
local loader = require("cucumber.loader")
local runner = require("cucumber.runner")
local version = require("cucumber.version")

local cli = {}

local function fail_cli(message)
  io.stderr:write("cucumber-lua: " .. tostring(message) .. "\n")
  return 1
end

local function execute_suite(opts)
  local raw_paths, expand_err = loader.expand_argfiles(opts.paths)
  if not raw_paths then
    return nil, expand_err
  end
  if #raw_paths == 0 then
    raw_paths[1] = "features"
  end

  local requires = #opts.requires > 0 and opts.requires or loader.default_require_paths(raw_paths)
  dsl.reset()
  dsl.install_globals()
  local loaded, load_error = loader.load_files(requires)
  if not loaded then
    return nil, load_error
  end

  local paths, path_error = loader.feature_files(raw_paths)
  if not paths then
    return nil, path_error
  end

  local features = {}
  for _, path in ipairs(paths) do
    local text, read_error = fs.read_file(path)
    if not text then
      return nil, read_error
    end
    local feature, parse_error = gherkin.parse(text, path)
    if not feature then
      return nil, parse_error
    end
    features[#features + 1] = feature
  end

  local ok, report = pcall(runner.run, {
    features = features,
    tags = opts.tags,
    line_filters = loader.collect_line_filters(raw_paths),
    strict = opts.strict,
    dry_run = opts.dry_run,
    fail_fast = opts.fail_fast,
    name = opts.name,
    order = opts.order,
    retry = opts.retry,
  })
  if not ok then
    return nil, report
  end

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
    if not output then
      return nil, output_error
    end
  end

  return report
end

---@param args? string[]
---@return integer
function cli.main(args)
  args = args or _G.arg or {}
  local opts, err = cli_args.parse(args)
  if not opts then
    io.stderr:write("cucumber-lua: " .. err .. "\n\n" .. cli_args.usage() .. "\n")
    return 1
  end
  if opts.help then
    io.write(cli_args.usage(), "\n")
    return 0
  end
  if opts.version then
    io.write("cucumber-lua " .. version._VERSION .. "\n")
    return 0
  end

  for _, entry in ipairs(opts.formats) do
    local selected, format_error = formatter.get(entry.format)
    if not selected then
      return fail_cli(format_error)
    end
  end

  local report, suite_err = execute_suite(opts)
  dsl.uninstall_globals()
  if not report then
    return fail_cli(suite_err)
  end
  return report.success and 0 or 1
end

cli.parse_args = cli_args.parse
return cli
