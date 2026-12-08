local dsl = require("cucumber.dsl")
local fs = require("cucumber.fs")
local tag_expression = require("cucumber.tag_expression")

local runner = {}
runner.tag_match = tag_expression.match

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
  if type(text) ~= "string" then return text end
  return (text:gsub("<([^<>]+)>", function(key)
    local value = values[key]
    if value == nil then return "<" .. key .. ">" end
    return tostring(value)
  end))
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
        local old, rows = arg.value, {}
        for ri, row in ipairs(old) do
          rows[ri] = {}
          for ci, cell in ipairs(row) do
            rows[ri][ci] = substitute(cell, values)
          end
        end
        arg.value = setmetatable(rows, getmetatable(old))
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

local function expand(feature)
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
  if line == feature.line
    or line == scenario.line
    or line == scenario.outline_line
    or line == (scenario.examples and scenario.examples.line)
    or line == (scenario.rule and scenario.rule.line)
  then
    return true
  end
  if feature.background and line == feature.background.line then return true end
  if scenario.rule and scenario.rule.background and line == scenario.rule.background.line then
    return true
  end
  for _, step in ipairs(scenario.steps or {}) do
    if line == step.line then return true end
  end
  for _, step in ipairs(feature.background and feature.background.steps or {}) do
    if line == step.line then return true end
  end
  for _, step in ipairs(scenario.rule and scenario.rule.background and scenario.rule.background.steps or {}) do
    if line == step.line then return true end
  end
  return false
end

local function selected_by_line(feature, scenario, filter, line_filters)
  local norm_path = fs.normalize(feature.path)
  if line_filters and norm_path and line_filters[norm_path] then
    for _, line in ipairs(line_filters[norm_path]) do
      if matches_line(feature, scenario, tonumber(line)) then return true end
    end
    return false
  end
  if not filter then return true end
  local file, line
  if type(filter) == "table" then
    file, line = fs.normalize(filter.path), tonumber(filter.line)
  elseif type(filter) == "number" then
    line = filter
  else
    file, line = tostring(filter):match("^(.*):(%d+)$")
    file, line = fs.normalize(file), tonumber(line)
  end
  if not line then return true end
  if file and file ~= norm_path then return false end
  return matches_line(feature, scenario, line)
end

local function selected_by_name(scenario, patterns)
  if not patterns or (type(patterns) == "table" and #patterns == 0) then return true end
  if type(patterns) ~= "table" then patterns = {patterns} end
  for _, pattern in ipairs(patterns) do
    if string.find(scenario.name or "", pattern) then return true end
  end
  return false
end

local function failure_message(err)
  if type(err) == "table" then return err.message or tostring(err) end
  return tostring(err)
end

local function append_error(existing, message)
  if not existing or existing == "" then return message end
  return existing .. "\n" .. message
end

local function run_hooks(hooks, tags, world, ...)
  for _, hook in ipairs(hooks or {}) do
    if tag_expression.match(hook.tag_expr, tags) then
      local ok, err = pcall(hook.fn, world, ...)
      if not ok then return false, err end
    end
  end
  return true
end

local function run_teardown_hooks(hooks, tags, world, ...)
  local errors = {}
  for i = #(hooks or {}), 1, -1 do
    local hook = hooks[i]
    if tag_expression.match(hook.tag_expr, tags) then
      local ok, err = pcall(hook.fn, world, ...)
      if not ok then
        errors[#errors + 1] = failure_message(err)
      end
    end
  end
  if #errors > 0 then return false, table.concat(errors, "\n") end
  return true
end

local function run_suite_hooks(hooks, report)
  for i = #(hooks or {}), 1, -1 do
    local hook = hooks[i]
    local ok, err = pcall(hook.fn)
    if not ok then
      local message = failure_message(err)
      report.hook_errors[#report.hook_errors + 1] = message
      report.errors[#report.errors + 1] = message
    end
  end
end

local function make_prng(seed)
  local state = math.floor(tonumber(seed) or os.time()) % 2147483647
  if state <= 0 then state = 1 end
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

local function parse_order(order_opt)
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

local function scenario_info_of(result)
  return {
    name = result.name,
    keyword = result.keyword,
    line = result.line,
    path = result.path,
    tags = result.tags,
    status = result.status,
    failed = result.status == "failed" or result.status == "ambiguous",
    passed = result.status == "passed",
  }
end

local function run_scenario_once(feature, scenario, opts, report, skip_execution)
  local result = {
    name = scenario.name,
    keyword = scenario.keyword,
    description = scenario.description,
    line = scenario.line,
    tags = copy_tags(scenario.tags),
    steps = {},
    status = "passed",
    path = feature.path,
    rule = scenario.rule,
    duration = 0,
    before_hook_errors = {},
    after_hook_errors = {},
    attachments = {},
    logs = {},
  }
  local scenario_started = os.clock()
  local reg = dsl.registry()
  local active_record = nil

  local world = {}
  local world_ok, world_err = true, nil
  if not opts.dry_run and not skip_execution and reg.world_constructor then
    world_ok, world_err = pcall(reg.world_constructor)
    if world_ok and type(world_err) == "table" then
      world = world_err
      world_err = nil
    elseif world_ok then
      world = {}
      world_err = nil
    end
  end

  if world.attach == nil then
    world.attach = function(_, data, media_type)
      local entry = {data = tostring(data or ""), media_type = media_type or "text/plain"}
      if active_record then
        active_record.embeddings = active_record.embeddings or {}
        active_record.embeddings[#active_record.embeddings + 1] = entry
      else
        result.attachments[#result.attachments + 1] = entry
      end
    end
  end

  if world.log == nil then
    world.log = function(_, text)
      local entry = tostring(text or "")
      if active_record then
        active_record.output = active_record.output or {}
        active_record.output[#active_record.output + 1] = entry
      else
        result.logs[#result.logs + 1] = entry
      end
    end
  end

  local prev_world = _G.World
  _G.World = world

  local function execute_body()
    local before_ok, before_err = world_ok, world_err
    if before_ok and not opts.dry_run and not skip_execution then
      before_ok, before_err = run_hooks(reg.before, scenario.tags, world, scenario_info_of(result))
    end
    local failed = skip_execution or not before_ok
    local has_undefined, has_ambiguous = false, false
    if not before_ok then
      local msg = failure_message(before_err)
      result.status = "failed"
      result.before_hook_errors[#result.before_hook_errors + 1] = msg
      result.hook_error = append_error(result.hook_error, msg)
    end

    local function execute_step(step, section)
      local record = {
        keyword = step.keyword,
        text = step.text,
        line = step.line,
        section = section,
        argument = step.argument,
      }
      result.steps[#result.steps + 1] = record
      if skip_execution or (failed and not opts.dry_run) then
        record.status = "skipped"
        record.duration = 0
        return
      end

      local started = os.clock()
      local state, match = dsl.resolve(step)
      if state == "undefined" then
        record.status = "undefined"
        record.snippet = dsl.snippet(step)
        report.snippets[#report.snippets + 1] = record.snippet
        has_undefined = true
        if not opts.dry_run then
          failed = true
          result.status = "undefined"
        end
      elseif state == "ambiguous" then
        local names = {}
        for _, item in ipairs(match) do
          local loc = item.definition.location
          if loc then
            names[#names + 1] = loc.file .. ":" .. tostring(loc.line)
          else
            names[#names + 1] = item.definition.pattern
          end
        end
        record.status = "ambiguous"
        record.error = "Ambiguous step definition: " .. table.concat(names, ", ")
        has_ambiguous = true
        if not opts.dry_run then
          failed = true
          result.status = "ambiguous"
        end
      elseif opts.dry_run then
        record.status = "skipped"
      else
        record.match_location = match.definition.location
        active_record = record
        local before_step_ok, before_step_err = run_hooks(reg.before_step, scenario.tags, world, step)
        if not before_step_ok then
          record.status = "failed"
          record.error = failure_message(before_step_err)
          failed = true
          result.status = "failed"
        else
          local argument = step.argument and step.argument.value
          local ok, err = pcall(dsl.invoke, match, argument)
          if ok then
            record.status = "passed"
          elseif dsl.is_pending(err) then
            record.status = "pending"
            record.error = err.message
            failed = true
            result.status = "pending"
          else
            record.status = "failed"
            record.error = failure_message(err)
            failed = true
            result.status = "failed"
          end
        end
        local after_step_ok, after_step_err = run_teardown_hooks(reg.after_step, scenario.tags, world, step, record)
        active_record = nil
        if not after_step_ok then
          record.error = append_error(record.error, after_step_err)
          if record.status ~= "failed" then record.status = "failed" end
          failed = true
          result.status = "failed"
        end
      end
      record.duration = os.clock() - started
    end

    if feature.background then
      for _, step in ipairs(feature.background.steps or {}) do
        execute_step(step, "background")
      end
    end
    if scenario.rule and scenario.rule.background then
      for _, step in ipairs(scenario.rule.background.steps or {}) do
        execute_step(step, "rule_background")
      end
    end
    for _, step in ipairs(scenario.steps or {}) do
      execute_step(step, "scenario")
    end

    if skip_execution then
      result.status = "skipped"
    elseif opts.dry_run then
      if has_ambiguous then
        result.status = "ambiguous"
      elseif has_undefined then
        result.status = "undefined"
      else
        result.status = "skipped"
      end
    else
      local after_ok, after_err = run_teardown_hooks(reg.after, scenario.tags, world, scenario_info_of(result))
      if not after_ok then
        result.status = "failed"
        result.after_hook_errors[#result.after_hook_errors + 1] = after_err
        result.hook_error = append_error(result.hook_error, after_err)
      end
    end
  end

  -- Wrap with matching Around hooks
  local chain = execute_body
  if not opts.dry_run and not skip_execution then
    local matching_around = {}
    for _, hook in ipairs(reg.around or {}) do
      if tag_expression.match(hook.tag_expr, scenario.tags) then
        matching_around[#matching_around + 1] = hook
      end
    end
    for i = #matching_around, 1, -1 do
      local hook = matching_around[i]
      local next_fn = chain
      chain = function()
        local ok, err = pcall(hook.fn, world, next_fn, scenario_info_of(result))
        if not ok then
          local msg = failure_message(err)
          result.status = "failed"
          result.before_hook_errors[#result.before_hook_errors + 1] = msg
          result.hook_error = append_error(result.hook_error, msg)
        end
      end
    end
  end

  chain()
  _G.World = prev_world
  result.duration = os.clock() - scenario_started
  return result
end

function runner.run(opts)
  opts = opts or {}
  local compiled_tags = tag_expression.parse(opts.tags)
  local order_mode, seed = parse_order(opts.order)
  local retries = tonumber(opts.retry) or 0
  if retries < 0 then retries = 0 end

  local report = {
    features = {},
    scenarios = {},
    counts = {
      scenarios = {passed = 0, failed = 0, pending = 0, undefined = 0, ambiguous = 0, skipped = 0},
      steps = {passed = 0, failed = 0, pending = 0, undefined = 0, ambiguous = 0, skipped = 0},
    },
    snippets = {},
    errors = {},
    hook_errors = {},
    seed = order_mode == "random" and seed or nil,
  }
  local started = os.clock()
  local reg = dsl.registry()
  local suite_ok = true

  if not opts.dry_run then
    for _, hook in ipairs(reg.before_all or {}) do
      local ok, err = pcall(hook.fn)
      if not ok then
        suite_ok = false
        local message = failure_message(err)
        report.hook_errors[#report.hook_errors + 1] = message
        report.errors[#report.errors + 1] = message
        break
      end
    end
  end

  -- Collect matching scenarios per feature
  local work_items = {}
  local feature_map = {}
  for _, feature in ipairs(opts.features or {}) do
    local feature_result = {
      name = feature.name,
      description = feature.description,
      path = feature.path,
      line = feature.line,
      tags = copy_tags(feature.tags),
      scenarios = {},
    }
    feature_map[feature] = feature_result
    for _, scenario in ipairs(expand(feature)) do
      local tags = scenario.tags or merge_tags(feature.tags)
      if selected_by_line(feature, scenario, opts.line, opts.line_filters)
        and compiled_tags.evaluate(tags)
        and selected_by_name(scenario, opts.name)
      then
        work_items[#work_items + 1] = {feature = feature, scenario = scenario}
      end
    end
  end

  if order_mode == "random" then
    shuffle_items(work_items, seed)
  end

  local emitted_features = {}
  for _, item in ipairs(work_items) do
    local feature = item.feature
    local feature_result = feature_map[feature]
    if not emitted_features[feature_result] then
      emitted_features[feature_result] = true
      report.features[#report.features + 1] = feature_result
    end

    local result
    local max_attempts = (opts.dry_run or not suite_ok) and 1 or (retries + 1)
    for attempt = 1, max_attempts do
      result = run_scenario_once(feature, item.scenario, opts, report, not suite_ok)
      result.attempts = attempt
      if result.status ~= "failed" then
        break
      end
    end

    report.scenarios[#report.scenarios + 1] = result
    feature_result.scenarios[#feature_result.scenarios + 1] = result

    local status = result.status
    if opts.fail_fast
      and (status == "failed" or status == "ambiguous"
        or (opts.strict and (status == "undefined" or status == "pending")))
    then
      break
    end
  end

  if not opts.dry_run then
    run_suite_hooks(reg.after_all, report)
  end

  for _, scenario in ipairs(report.scenarios) do
    local key = scenario.status
    report.counts.scenarios[key] = (report.counts.scenarios[key] or 0) + 1
    for _, step in ipairs(scenario.steps) do
      report.counts.steps[step.status] = (report.counts.steps[step.status] or 0) + 1
    end
  end

  report.duration = os.clock() - started
  report.success = #report.errors == 0
    and report.counts.scenarios.failed == 0
    and report.counts.scenarios.ambiguous == 0
    and (not opts.strict
      or (report.counts.scenarios.undefined == 0 and report.counts.scenarios.pending == 0))
  return report
end

return runner
