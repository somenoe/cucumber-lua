local compiler = require("cucumber.compiler")
local dsl = require("cucumber.dsl")
local status = require("cucumber.status")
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

local function failure_message(err)
  if type(err) == "table" then
    return err.message or tostring(err)
  end
  return tostring(err)
end

local function append_error(existing, message)
  if not existing or existing == "" then
    return message
  end
  return existing .. "\n" .. message
end

local function hook_matches(hook, tags)
  if hook.compiled_tags then
    return hook.compiled_tags.evaluate(tags)
  end
  return tag_expression.match(hook.tag_expr, tags)
end

local function run_hooks(hooks, tags, world, ...)
  for _, hook in ipairs(hooks or {}) do
    if hook_matches(hook, tags) then
      local ok, err = pcall(hook.fn, world, ...)
      if not ok then
        return false, err
      end
    end
  end
  return true
end

local function run_teardown_hooks(hooks, tags, world, ...)
  local errors = {}
  for i = #(hooks or {}), 1, -1 do
    local hook = hooks[i]
    if hook_matches(hook, tags) then
      local ok, err = pcall(hook.fn, world, ...)
      if not ok then
        errors[#errors + 1] = failure_message(err)
      end
    end
  end
  if #errors > 0 then
    return false, table.concat(errors, "\n")
  end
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

local function create_world(reg, opts, skip_execution, active_ref, result)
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
      local entry = { data = tostring(data or ""), media_type = media_type or "text/plain" }
      local active = active_ref.record
      if active then
        active.embeddings = active.embeddings or {}
        active.embeddings[#active.embeddings + 1] = entry
      else
        result.attachments[#result.attachments + 1] = entry
      end
    end
  end

  if world.log == nil then
    world.log = function(_, text)
      local entry = tostring(text or "")
      local active = active_ref.record
      if active then
        active.output = active.output or {}
        active.output[#active.output + 1] = entry
      else
        result.logs[#result.logs + 1] = entry
      end
    end
  end

  return world, world_ok, world_err
end

local function format_ambiguous_locations(matches)
  local names = {}
  for _, item in ipairs(matches) do
    local loc = item.definition.location
    if loc then
      names[#names + 1] = loc.file .. ":" .. tostring(loc.line)
    else
      names[#names + 1] = item.definition.pattern
    end
  end
  return "Ambiguous step definition: " .. table.concat(names, ", ")
end

local function create_emitter(opts)
  local callback = opts.on_event
  local event_failed, event_error = false, nil
  local function emit(event_name, payload)
    if event_failed then
      return false
    end
    if callback == nil then
      return true
    end
    local ok, err = pcall(callback, event_name, payload)
    if not ok then
      event_failed = true
      event_error = err
      return false
    end
    return true
  end
  return emit, function()
    return event_failed, event_error
  end
end

local function execute_step(ctx, step, section)
  local record = {
    keyword = step.keyword,
    text = step.text,
    line = step.line,
    section = section,
    argument = step.argument,
  }
  ctx.result.steps[#ctx.result.steps + 1] = record
  if ctx.skip_execution or (ctx.failed and not ctx.opts.dry_run) then
    record.status = "skipped"
    record.duration = 0
    return ctx.emit("step_finished", record)
  end

  local started = os.clock()
  local state, match = ctx.reg:resolve(step)
  if state == "undefined" then
    record.status = "undefined"
    record.snippet = dsl.snippet(step)
    ctx.snippets[#ctx.snippets + 1] = record.snippet
    ctx.has_undefined = true
    if not ctx.opts.dry_run then
      ctx.failed = true
      ctx.result.status = "undefined"
    end
  elseif state == "ambiguous" then
    record.status = "ambiguous"
    record.error = format_ambiguous_locations(match)
    ctx.has_ambiguous = true
    if not ctx.opts.dry_run then
      ctx.failed = true
      ctx.result.status = "ambiguous"
    end
  elseif ctx.opts.dry_run then
    record.status = "skipped"
  else
    record.match_location = match.definition.location
    ctx.active_ref.record = record
    local before_step_ok, before_step_err = run_hooks(ctx.reg.before_step, ctx.scenario.tags, ctx.world, step)
    if not before_step_ok then
      record.status = "failed"
      record.error = failure_message(before_step_err)
      ctx.failed = true
      ctx.result.status = "failed"
    else
      local argument = step.argument and step.argument.value
      local ok, err = pcall(ctx.reg.invoke, ctx.reg, match, argument)
      if ok then
        record.status = "passed"
      elseif dsl.is_pending(err) then
        record.status = "pending"
        record.error = err.message
        ctx.failed = true
        ctx.result.status = "pending"
      else
        record.status = "failed"
        record.error = failure_message(err)
        ctx.failed = true
        ctx.result.status = "failed"
      end
    end
    local after_step_ok, after_step_err =
      run_teardown_hooks(ctx.reg.after_step, ctx.scenario.tags, ctx.world, step, record)
    ctx.active_ref.record = nil
    if not after_step_ok then
      record.error = append_error(record.error, after_step_err)
      if record.status ~= "failed" then
        record.status = "failed"
      end
      ctx.failed = true
      ctx.result.status = "failed"
    end
  end
  record.duration = os.clock() - started
  return ctx.emit("step_finished", record)
end

local function wrap_around_hooks(reg, scenario, world, result, body, event_failure)
  local matching_around = {}
  for _, hook in ipairs(reg.around or {}) do
    if hook_matches(hook, scenario.tags) then
      matching_around[#matching_around + 1] = hook
    end
  end
  local chain = body
  for i = #matching_around, 1, -1 do
    local hook = matching_around[i]
    local next_fn = chain
    chain = function()
      if event_failure() then
        return
      end
      local ok, err = pcall(hook.fn, world, next_fn, scenario_info_of(result))
      if not ok then
        local msg = failure_message(err)
        result.status = "failed"
        result.before_hook_errors[#result.before_hook_errors + 1] = msg
        result.hook_error = append_error(result.hook_error, msg)
      end
    end
  end
  return chain
end

local function run_scenario_once(reg, feature, scenario, opts, skip_execution, emit, event_failure)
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
  local attempt_snippets = {}
  local scenario_started = os.clock()
  local active_ref = { record = nil }
  local world, world_ok, world_err = create_world(reg, opts, skip_execution, active_ref, result)

  local prev_world = _G.World
  _G.World = world

  local function execute_body()
    if event_failure() then
      return
    end
    local before_ok, before_err = world_ok, world_err
    if before_ok and not opts.dry_run and not skip_execution then
      before_ok, before_err = run_hooks(reg.before, scenario.tags, world, scenario_info_of(result))
    end
    local ctx = {
      reg = reg,
      opts = opts,
      emit = emit,
      snippets = attempt_snippets,
      scenario = scenario,
      world = world,
      result = result,
      active_ref = active_ref,
      skip_execution = skip_execution,
      failed = skip_execution or not before_ok,
      has_undefined = false,
      has_ambiguous = false,
    }
    if not before_ok then
      local msg = failure_message(before_err)
      result.status = "failed"
      result.before_hook_errors[#result.before_hook_errors + 1] = msg
      result.hook_error = append_error(result.hook_error, msg)
    end

    local function execute_section(steps, section)
      for _, step in ipairs(steps or {}) do
        if not execute_step(ctx, step, section) then
          return false
        end
      end
      return true
    end

    local sections_ok = true
    if feature.background then
      sections_ok = execute_section(feature.background.steps, "background")
    end
    if sections_ok and scenario.rule and scenario.rule.background then
      sections_ok = execute_section(scenario.rule.background.steps, "rule_background")
    end
    if sections_ok then
      sections_ok = execute_section(scenario.steps, "scenario")
    end

    if not sections_ok and not skip_execution and not opts.dry_run then
      ctx.failed = true
      result.status = "failed"
    end

    if skip_execution then
      result.status = "skipped"
    elseif opts.dry_run then
      if ctx.has_ambiguous then
        result.status = "ambiguous"
      elseif ctx.has_undefined then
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

  local chain = (opts.dry_run or skip_execution) and execute_body
    or wrap_around_hooks(reg, scenario, world, result, execute_body, event_failure)

  chain()
  _G.World = prev_world
  result.duration = os.clock() - scenario_started
  return result, attempt_snippets
end

function runner.run(opts)
  opts = opts or {}
  local reg = opts.registry or dsl.registry()
  local compiled = compiler.compile(opts.features, opts)
  local retries = tonumber(opts.retry) or 0
  if retries < 0 then
    retries = 0
  end

  local report = {
    features = {},
    scenarios = {},
    counts = {
      scenarios = status.new_counts(),
      steps = status.new_counts(),
    },
    snippets = {},
    errors = {},
    hook_errors = {},
    seed = compiled.seed,
  }
  local started = os.clock()
  local suite_ok = true
  local emit, event_failure = create_emitter(opts)

  if not emit("run_started", { seed = compiled.seed }) then
    local _, event_error = event_failure()
    error(event_error, 0)
  end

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

  local emitted_features = {}
  for _, item in ipairs(compiled.work_items) do
    local feature = item.feature
    local feature_result = compiled.feature_map[feature]
    if not emitted_features[feature_result] then
      emitted_features[feature_result] = true
      report.features[#report.features + 1] = feature_result
      if not emit("feature_started", feature_result) then
        break
      end
    end

    if not emit("scenario_started", item.scenario) then
      break
    end
    local result, attempt_snippets
    local max_attempts = (opts.dry_run or not suite_ok) and 1 or (retries + 1)
    for attempt = 1, max_attempts do
      result, attempt_snippets = run_scenario_once(reg, feature, item.scenario, opts, not suite_ok, emit, event_failure)
      result.attempts = attempt
      local callback_failed = event_failure()
      if callback_failed then
        break
      end
      if result.status ~= "failed" then
        break
      end
    end

    for _, snippet in ipairs(attempt_snippets or {}) do
      report.snippets[#report.snippets + 1] = snippet
    end
    report.scenarios[#report.scenarios + 1] = result
    feature_result.scenarios[#feature_result.scenarios + 1] = result
    if not emit("scenario_finished", result) then
      break
    end

    if opts.fail_fast and status.is_failure(result.status, opts.strict) then
      break
    end
  end

  if not opts.dry_run then
    run_suite_hooks(reg.after_all, report)
  end

  local callback_failed, callback_error = event_failure()
  if callback_failed then
    error(callback_error, 0)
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
    and (not opts.strict or (report.counts.scenarios.undefined == 0 and report.counts.scenarios.pending == 0))

  if not emit("run_finished", report) then
    local _, event_error = event_failure()
    error(event_error, 0)
  end
  return report
end

return runner
