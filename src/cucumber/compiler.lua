local fs = require("cucumber.fs")
local tag_expression = require("cucumber.tag_expression")

local compiler = {}

local function copy_tags(tags)
  local out = {}
  for _, tag in ipairs(tags or {}) do
    out[#out + 1] = tag
  end
  return out
end

local function merge_tags(...)
  local out, seen = {}, {}
  for i = 1, select("#", ...) do
    for _, tag in ipairs(select(i, ...) or {}) do
      if not seen[tag] then
        out[#out + 1] = tag
        seen[tag] = true
      end
    end
  end
  return out
end

local function substitute(text, values)
  if type(text) ~= "string" then
    return text
  end
  return (
    text:gsub("<([^<>]+)>", function(key)
      local value = values[key]
      if value == nil then
        return "<" .. key .. ">"
      end
      return tostring(value)
    end)
  )
end

local function substitute_step(step, values)
  local out = {}
  for k, v in pairs(step) do
    if k == "text" then
      out[k] = substitute(v, values)
    elseif k == "argument" and v then
      local arg = {}
      for ak, av in pairs(v) do
        arg[ak] = av
      end
      if arg.type == "doc_string" then
        arg.value = substitute(arg.value, values)
      elseif arg.type == "data_table" then
        arg.value = arg.value:map_cells(function(cell)
          return substitute(cell, values)
        end)
      end
      out[k] = arg
    else
      out[k] = v
    end
  end
  return out
end

local function expand_scenarios(feature, scenarios, rule)
  local out = {}
  for _, scenario in ipairs(scenarios or {}) do
    if scenario.type == "scenario_outline" then
      for _, examples in ipairs(scenario.examples or {}) do
        for _, row in ipairs(examples.data or {}) do
          local values = row.values or {}
          local steps = {}
          for i, step in ipairs(scenario.steps or {}) do
            steps[i] = substitute_step(step, values)
          end
          out[#out + 1] = {
            type = "scenario",
            keyword = scenario.keyword,
            name = substitute(scenario.name, values),
            description = scenario.description,
            line = row.line,
            outline_line = scenario.line,
            tags = merge_tags(feature.tags, rule and rule.tags, scenario.tags, examples.tags),
            steps = steps,
            examples = examples,
            rule = rule,
          }
        end
      end
    else
      local clone = {}
      for k, v in pairs(scenario) do
        clone[k] = v
      end
      clone.tags = merge_tags(feature.tags, rule and rule.tags, scenario.tags)
      clone.rule = rule
      out[#out + 1] = clone
    end
  end
  return out
end

function compiler.expand(feature)
  local out = expand_scenarios(feature, feature.scenarios)
  for _, rule in ipairs(feature.rules or {}) do
    local scenarios = expand_scenarios(feature, rule.scenarios, rule)
    for _, scenario in ipairs(scenarios) do
      out[#out + 1] = scenario
    end
  end
  return out
end

local function matches_line(feature, scenario, line)
  if
    line == feature.line
    or line == scenario.line
    or line == scenario.outline_line
    or line == (scenario.examples and scenario.examples.line)
    or line == (scenario.rule and scenario.rule.line)
  then
    return true
  end
  if feature.background and line == feature.background.line then
    return true
  end
  if scenario.rule and scenario.rule.background and line == scenario.rule.background.line then
    return true
  end
  for _, step in ipairs(scenario.steps or {}) do
    if line == step.line then
      return true
    end
  end
  for _, step in ipairs(feature.background and feature.background.steps or {}) do
    if line == step.line then
      return true
    end
  end
  for _, step in ipairs(scenario.rule and scenario.rule.background and scenario.rule.background.steps or {}) do
    if line == step.line then
      return true
    end
  end
  return false
end

local function selected_by_line(feature, scenario, filter, line_filters)
  local norm_path = fs.normalize(feature.path)
  if line_filters and norm_path and line_filters[norm_path] then
    for _, line in ipairs(line_filters[norm_path]) do
      if matches_line(feature, scenario, tonumber(line)) then
        return true
      end
    end
    return false
  end
  if not filter then
    return true
  end
  local file, line
  if type(filter) == "table" then
    file, line = fs.normalize(filter.path), tonumber(filter.line)
  elseif type(filter) == "number" then
    line = filter
  else
    file, line = tostring(filter):match("^(.*):(%d+)$")
    file, line = fs.normalize(file), tonumber(line)
  end
  if not line then
    return true
  end
  if file and file ~= norm_path then
    return false
  end
  return matches_line(feature, scenario, line)
end

local function selected_by_name(scenario, patterns)
  if not patterns or (type(patterns) == "table" and #patterns == 0) then
    return true
  end
  if type(patterns) ~= "table" then
    patterns = { patterns }
  end
  for _, pattern in ipairs(patterns) do
    if string.find(scenario.name or "", pattern) then
      return true
    end
  end
  return false
end

local function make_prng(seed)
  local state = math.floor(tonumber(seed) or os.time()) % 2147483647
  if state <= 0 then
    state = 1
  end
  return function(n)
    state = (state * 48271) % 2147483647
    return (state % n) + 1
  end
end

local function shuffle_items(items, seed)
  local rand = make_prng(seed)
  for i = #items, 2, -1 do
    local j = rand(i)
    items[i], items[j] = items[j], items[i]
  end
end

function compiler.parse_order(order_opt)
  if not order_opt or order_opt == "defined" then
    return "defined", nil
  end
  if order_opt == "random" then
    return "random", os.time()
  end
  local seed = tostring(order_opt):match("^random:(%d+)$")
  if seed then
    return "random", tonumber(seed)
  end
  error("invalid order option: " .. tostring(order_opt), 0)
end

function compiler.compile(features, opts)
  opts = opts or {}
  local compiled_tags = tag_expression.parse(opts.tags)
  local order_mode, seed = compiler.parse_order(opts.order)

  local work_items, feature_map = {}, {}
  for _, feature in ipairs(features or {}) do
    local feature_result = {
      name = feature.name,
      keyword = feature.keyword,
      description = feature.description,
      path = feature.path,
      line = feature.line,
      tags = copy_tags(feature.tags),
      scenarios = {},
    }
    feature_map[feature] = feature_result
    for _, scenario in ipairs(compiler.expand(feature)) do
      local tags = scenario.tags or merge_tags(feature.tags)
      if
        selected_by_line(feature, scenario, opts.line, opts.line_filters)
        and compiled_tags.evaluate(tags)
        and selected_by_name(scenario, opts.name)
      then
        work_items[#work_items + 1] = { feature = feature, scenario = scenario }
      end
    end
  end

  if order_mode == "random" then
    shuffle_items(work_items, seed)
  end

  return {
    work_items = work_items,
    feature_map = feature_map,
    seed = order_mode == "random" and seed or nil,
  }
end

return compiler
