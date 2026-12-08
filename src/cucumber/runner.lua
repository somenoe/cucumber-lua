local dsl = require("cucumber.dsl")
local runner = {}

local function copy_tags(tags)
  local out = {}
  for _, tag in ipairs(tags or {}) do out[#out + 1] = tag end
  return out
end

local function merge_tags(...)
  local out, seen = {}, {}
  for i = 1, select("#", ...) do
    for _, tag in ipairs(select(i, ...) or {}) do
      if not seen[tag] then out[#out + 1], seen[tag] = tag, true end
    end
  end
  return out
end

local function tokenize(expr)
  local tokens = {}
  local i, text = 1, expr or ""
  while i <= #text do
    local c = text:sub(i, i)
    if c:match("%s") then i = i + 1
    elseif c == "(" or c == ")" then tokens[#tokens + 1], i = c, i + 1
    else
      local j = i
      while j <= #text and not text:sub(j, j):match("[%s%(%)]+") do j = j + 1 end
      tokens[#tokens + 1], i = text:sub(i, j - 1), j
    end
  end
  return tokens
end

local function tag_match(expr, tags)
  if not expr or expr == "" then return true end
  local present = {}
  for _, tag in ipairs(tags or {}) do present[tag] = true end
  local tokens, pos = tokenize(expr), 1
  local parse_or
  local function parse_primary()
    local token = tokens[pos]
    if token == "not" then pos = pos + 1; return not parse_primary() end
    if token == "(" then
      pos = pos + 1
      local value = parse_or()
      if tokens[pos] ~= ")" then error("unclosed parenthesis in tag expression") end
      pos = pos + 1
      return value
    end
    if not token or token == "and" or token == "or" or token == ")" then error("invalid tag expression") end
    pos = pos + 1
    return not not present[token]
  end
  local function parse_and()
    local value = parse_primary()
    while tokens[pos] == "and" do pos = pos + 1; local next_value = parse_primary(); value = value and next_value end
    return value
  end
  parse_or = function()
    local value = parse_and()
    while tokens[pos] == "or" do pos = pos + 1; local next_value = parse_and(); value = value or next_value end
    return value
  end
  local value = parse_or()
  if pos <= #tokens then error("unexpected token in tag expression: " .. tokens[pos]) end
  return value
end
runner.tag_match = tag_match

local function substitute(text, values)
  if type(text) ~= "string" then return text end
  return (text:gsub("<([^<>]+)>", function(key) local value = values[key]; return value == nil and "<" .. key .. ">" or tostring(value) end))
end

local function substitute_step(step, values)
  local out = {}
  for k, v in pairs(step) do
    if k == "text" then out[k] = substitute(v, values)
    elseif k == "argument" and v then
      local arg = {}; for ak, av in pairs(v) do arg[ak] = av end
      if arg.type == "doc_string" then arg.value = substitute(arg.value, values)
      elseif arg.type == "data_table" then
        local old, rows = arg.value, {}
        for ri, row in ipairs(old) do
          rows[ri] = {}; for ci, cell in ipairs(row) do rows[ri][ci] = substitute(cell, values) end
        end
        local mt = getmetatable(old); arg.value = setmetatable(rows, mt)
      end
      out[k] = arg
    else out[k] = v end
  end
  return out
end

local function expand_scenarios(feature, scenarios, rule)
  local out = {}
  for _, scenario in ipairs(scenarios or {}) do
    if scenario.type == "scenario_outline" then
      for _, examples in ipairs(scenario.examples or {}) do
        for _, row in ipairs(examples.data or {}) do
          local steps = {}; for i, step in ipairs(scenario.steps or {}) do steps[i] = substitute_step(step, row.values or {}) end
          out[#out + 1] = {type="scenario", keyword=scenario.keyword, name=substitute(scenario.name, row.values or {}), line=row.line, outline_line=scenario.line, tags=merge_tags(feature.tags, rule and rule.tags, scenario.tags, examples.tags), steps=steps, examples=examples, rule=rule}
        end
      end
    else
      local clone = {}; for k,v in pairs(scenario) do clone[k]=v end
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
    for _, scenario in ipairs(scenarios) do out[#out + 1] = scenario end
  end
  return out
end

local function normalize_path(path)
  return path and tostring(path):gsub("\\", "/") or nil
end

local function matches_line(feature, scenario, line)
  if line == feature.line or line == scenario.line or line == scenario.outline_line or line == (scenario.examples and scenario.examples.line) or line == (scenario.rule and scenario.rule.line) then return true end
  if feature.background and line == feature.background.line then return true end
  if scenario.rule and scenario.rule.background and line == scenario.rule.background.line then return true end
  for _, step in ipairs(scenario.steps or {}) do if line == step.line then return true end end
  for _, step in ipairs(feature.background and feature.background.steps or {}) do if line == step.line then return true end end
  for _, step in ipairs(scenario.rule and scenario.rule.background and scenario.rule.background.steps or {}) do if line == step.line then return true end end
  return false
end

local function selected_by_line(feature, scenario, filter, line_filters)
  local norm_path = normalize_path(feature.path)
  if line_filters and norm_path and line_filters[norm_path] then
    for _, line in ipairs(line_filters[norm_path]) do
      if matches_line(feature, scenario, tonumber(line)) then return true end
    end
    return false
  end
  if not filter then return true end
  local file, line
  if type(filter) == "table" then
    file, line = normalize_path(filter.path), tonumber(filter.line)
  elseif type(filter) == "number" then
    line = filter
  else
    file, line = tostring(filter):match("^(.*):(%d+)$")
    file, line = normalize_path(file), tonumber(line)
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
    if tag_match(hook.tag_expr, tags) then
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
    if tag_match(hook.tag_expr, tags) then
      local ok, err = pcall(hook.fn, world, ...)
      if not ok then errors[#errors + 1] = failure_message(err) end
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

local function run_scenario(feature, scenario, opts, report, skip_execution)
  local result = {name=scenario.name, keyword=scenario.keyword, line=scenario.line, tags=copy_tags(scenario.tags), steps={}, status="passed", path=feature.path, rule=scenario.rule, duration=0}
  local scenario_started = os.clock()
  local world = {}
  _G.World = world
  local reg = dsl.registry()
  local before_ok, before_err = true, nil
  if not opts.dry_run and not skip_execution then before_ok, before_err = run_hooks(reg.before, scenario.tags, world) end
  local failed = skip_execution or not before_ok
  local has_undefined, has_ambiguous = false, false
  if not before_ok then result.status, result.hook_error = "failed", failure_message(before_err) end
  local function execute(step, section)
    local record = {keyword=step.keyword, text=step.text, line=step.line, section=section, argument=step.argument}
    result.steps[#result.steps + 1] = record
    if skip_execution or (failed and not opts.dry_run) then record.status, record.duration = "skipped", 0; return end
    local started = os.clock()
    local state, match = dsl.resolve(step)
    if state == "undefined" then
      record.status, record.snippet = "undefined", dsl.snippet(step)
      report.snippets[#report.snippets + 1] = record.snippet
      has_undefined = true
      if not opts.dry_run then failed, result.status = true, "undefined" end
    elseif state == "ambiguous" then
      local names = {}; for _, item in ipairs(match) do names[#names + 1] = item.definition.location and (item.definition.location.file .. ":" .. tostring(item.definition.location.line)) or item.definition.pattern end
      record.status, record.error = "ambiguous", "Ambiguous step definition: " .. table.concat(names, ", ")
      has_ambiguous = true
      if not opts.dry_run then failed, result.status = true, "ambiguous" end
    elseif opts.dry_run then
      record.status = "skipped"
    else
      record.match_location = match.definition.location
      local before_step_ok, before_step_err = run_hooks(reg.before_step, scenario.tags, world, step)
      if not before_step_ok then
        record.status, record.error = "failed", failure_message(before_step_err)
        failed, result.status = true, "failed"
      else
        local argument = step.argument and step.argument.value
        local ok, err = pcall(dsl.invoke, match, argument)
        if ok then record.status = "passed"
        elseif dsl.is_pending(err) then record.status, record.error = "pending", err.message; failed, result.status = true, "pending"
        else record.status, record.error = "failed", failure_message(err); failed, result.status = true, "failed" end
      end
      local after_step_ok, after_step_err = run_teardown_hooks(reg.after_step, scenario.tags, world, step, record)
      if not after_step_ok then
        record.error = append_error(record.error, after_step_err)
        if record.status ~= "failed" then record.status = "failed" end
        failed, result.status = true, "failed"
      end
    end
    record.duration = os.clock() - started
  end
  if feature.background then for _, step in ipairs(feature.background.steps or {}) do execute(step, "background") end end
  if scenario.rule and scenario.rule.background then for _, step in ipairs(scenario.rule.background.steps or {}) do execute(step, "rule_background") end end
  for _, step in ipairs(scenario.steps or {}) do execute(step, "scenario") end
  if skip_execution then
    result.status = "skipped"
  elseif opts.dry_run then
    if has_ambiguous then result.status = "ambiguous"
    elseif has_undefined then result.status = "undefined"
    else result.status = "skipped" end
  else
    local after_ok, after_err = run_teardown_hooks(reg.after, scenario.tags, world)
    if not after_ok then
      result.status = "failed"
      result.hook_error = append_error(result.hook_error, after_err)
    end
  end
  result.duration = os.clock() - scenario_started
  report.scenarios[#report.scenarios + 1] = result
end

function runner.run(opts)
  opts = opts or {}
  local report = {features={}, scenarios={}, counts={scenarios={passed=0,failed=0,pending=0,undefined=0,ambiguous=0,skipped=0},steps={passed=0,failed=0,pending=0,undefined=0,ambiguous=0,skipped=0}}, snippets={}, errors={}, hook_errors={}}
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
  local stop = false
  for _, feature in ipairs(opts.features or {}) do
    if stop then break end
    local feature_result = {name=feature.name, description=feature.description, path=feature.path, line=feature.line, tags=copy_tags(feature.tags), scenarios={}}
    report.features[#report.features + 1] = feature_result
    for _, scenario in ipairs(expand(feature)) do
      local tags = scenario.tags or merge_tags(feature.tags)
      if selected_by_line(feature, scenario, opts.line, opts.line_filters) and tag_match(opts.tags, tags) and selected_by_name(scenario, opts.name) then
        local before = #report.scenarios
        run_scenario(feature, scenario, opts, report, not suite_ok)
        feature_result.scenarios[#feature_result.scenarios + 1] = report.scenarios[before + 1]
        local status = report.scenarios[before + 1].status
        if opts.fail_fast and (status == "failed" or status == "ambiguous" or (opts.strict and (status == "undefined" or status == "pending"))) then
          stop = true
          break
        end
      end
    end
  end
  if not opts.dry_run then run_suite_hooks(reg.after_all, report) end
  for _, scenario in ipairs(report.scenarios) do
    local key = scenario.status
    report.counts.scenarios[key] = (report.counts.scenarios[key] or 0) + 1
    for _, step in ipairs(scenario.steps) do report.counts.steps[step.status] = (report.counts.steps[step.status] or 0) + 1 end
  end
  report.duration = os.clock() - started
  report.success = #report.errors == 0 and report.counts.scenarios.failed == 0 and report.counts.scenarios.ambiguous == 0 and (not opts.strict or (report.counts.scenarios.undefined == 0 and report.counts.scenarios.pending == 0))
  return report
end

return runner
