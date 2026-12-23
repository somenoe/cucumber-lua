local dsl = require("cucumber.dsl")
local gherkin = require("cucumber.gherkin")
local runner = require("cucumber.runner")

local function prepare()
  dsl.reset()
  dsl.install_globals()
end

describe("Scenario runner", function()
  it("runs backgrounds and expands outlines with inherited tags", function()
    prepare()
    local seen = {}
    Given("setup", function()
      World.ready = true
    end)
    Given("^value (%w+)$", function(value)
      World.value = value
    end)
    Then("^value is (.+)$", function(value)
      assert(World.ready and World.value == value)
      seen[#seen + 1] = value
    end)
    local feature = assert(gherkin.parse(
      [[@feature
Feature: Expand
  Background:
    Given setup
  @outline
  Scenario Outline: Value <value>
    Given value <value>
    Then value is <value>
    Examples:
      | value |
      | one   |
      | two   |
]],
      "outline.feature"
    ))
    local report = runner.run({ features = { feature }, tags = "@feature and @outline" })
    equal(report.counts.scenarios.passed, 2)
    equal(seen[1], "one")
    equal(seen[2], "two")
  end)

  it("skips following steps after failure and passes scenario metadata to After hooks", function()
    prepare()
    local after_seen = nil
    Given("explode", function()
      error("boom")
    end)
    Given("never", function()
      error("must not run")
    end)
    After(function(_, scenario)
      after_seen = scenario
    end)
    local source = "Feature: Errors\n Scenario: Failure\n  Given explode\n  And never\n"
    local feature = assert(gherkin.parse(source, "errors.feature"))
    local report = runner.run({ features = { feature } })
    equal(report.counts.scenarios.failed, 1)
    equal(report.counts.steps.failed, 1)
    equal(report.counts.steps.skipped, 1)
    assert(after_seen ~= nil)
    equal(after_seen.failed, true)
    equal(after_seen.status, "failed")
    equal(after_seen.name, "Failure")
  end)

  it("filters by tags and scenario step line and omits empty features", function()
    prepare()
    Given("pass", function() end)
    local source = "Feature: Filter\n @yes\n Scenario: Included\n  Given pass\n"
      .. " @no\n Scenario: Excluded\n  Given pass\n"
    local feature = assert(gherkin.parse(source, "filter.feature"))
    local report = runner.run({ features = { feature }, tags = "@yes", line = { path = "filter.feature", line = 4 } })
    equal(report.counts.scenarios.passed, 1)
    equal(#report.scenarios, 1)
    local none = runner.run({ features = { feature }, tags = "@missing" })
    equal(#none.scenarios, 0)
    equal(#none.features, 0)
  end)

  it("supports World constructor, Around hooks, attach, log, and hook error separation", function()
    prepare()
    local order = {}
    SetWorldConstructor(function()
      return { tag = "custom" }
    end)
    Around("@active", function(world, block, scenario)
      order[#order + 1] = "around-before:" .. world.tag .. ":" .. scenario.name
      block()
      order[#order + 1] = "around-after"
    end)
    Before("@active", function(world)
      order[#order + 1] = "before"
      world.flag = true
    end)
    After("@active", function()
      order[#order + 1] = "after"
    end)
    Given("tagged world", function()
      assert(World.flag and World.tag == "custom")
      World:log("hello log")
      World:attach("payload", "text/plain")
      order[#order + 1] = "step"
    end)
    local feature = assert(gherkin.parse("Feature: Hooks\n @active\n Scenario: Active\n  Given tagged world\n"))
    local report = runner.run({ features = { feature } })
    equal(report.scenarios[1].status, "passed")
    equal(table.concat(order, ","), "around-before:custom:Active,before,step,after,around-after")
    equal(report.scenarios[1].steps[1].output[1], "hello log")
    equal(report.scenarios[1].steps[1].embeddings[1].data, "payload")

    prepare()
    local after_order = {}
    After(function()
      after_order[#after_order + 1] = "first"
      error("after1")
    end)
    After(function()
      after_order[#after_order + 1] = "second"
      error("after2")
    end)
    Before(function()
      error("before failed")
    end)
    local f = assert(gherkin.parse("Feature: Hook failure\nScenario: Before\n Given step\n", "hook.feature"))
    local failed = runner.run({ features = { f } })
    equal(failed.scenarios[1].status, "failed")
    equal(table.concat(after_order, ","), "second,first")
    equal(#failed.scenarios[1].before_hook_errors, 1)
    equal(#failed.scenarios[1].after_hook_errors, 1)
    equal(failed.counts.steps.skipped, 1)
  end)

  it("supports --retry and deterministic --order random:SEED", function()
    prepare()
    local tries = 0
    Given("flaky", function()
      tries = tries + 1
      if tries < 2 then
        error("transient")
      end
    end)
    local flaky = assert(gherkin.parse("Feature: Flaky\n Scenario: Recovers\n  Given flaky\n", "flaky.feature"))
    local retried = runner.run({ features = { flaky }, retry = 2 })
    equal(retried.scenarios[1].status, "passed")
    equal(retried.scenarios[1].attempts, 2)

    prepare()
    Given("ok", function() end)
    local f = assert(
      gherkin.parse("Feature: Order\n Scenario: A\n  Given ok\n Scenario: B\n  Given ok\n Scenario: C\n  Given ok\n")
    )
    local r1 = runner.run({ features = { f }, order = "random:42" })
    local r2 = runner.run({ features = { f }, order = "random:42" })
    equal(r1.seed, 42)
    equal(r1.scenarios[1].name, r2.scenarios[1].name)
    equal(r1.scenarios[2].name, r2.scenarios[2].name)
    equal(r1.scenarios[3].name, r2.scenarios[3].name)
  end)

  it("expands rules, runs suite/step hooks, dry-runs, and fail-fasts", function()
    prepare()
    local order, body_count = {}, 0
    BeforeAll(function()
      order[#order + 1] = "before-all"
    end)
    AfterAll(function()
      order[#order + 1] = "after-all"
    end)
    BeforeStep(function(_, step)
      order[#order + 1] = "before:" .. step.text
    end)
    AfterStep(function(_, _, result)
      order[#order + 1] = "after:" .. result.status
    end)
    Given("fail", function()
      body_count = body_count + 1
      error("broken")
    end)
    Given("pass", function()
      body_count = body_count + 1
    end)
    local source = "Feature: Hooks\nScenario: First\n Given fail\nScenario: Second\n Given pass\n"
    local feature = assert(gherkin.parse(source, "hooks.feature"))
    local report = runner.run({ features = { feature }, fail_fast = true })
    equal(#report.scenarios, 1)
    equal(table.concat(order, ","), "before-all,before:fail,after:failed,after-all")
    equal(body_count, 1)

    prepare()
    local body, hooks = 0, 0
    BeforeAll(function()
      hooks = hooks + 1
    end)
    Before(function()
      hooks = hooks + 1
    end)
    AfterAll(function()
      hooks = hooks + 1
    end)
    Given("known", function()
      body = body + 1
    end)
    local dry_src = "Feature: Dry\nScenario: Checks all\n Given known\n And missing one\n And missing two\n"
    local dry = assert(gherkin.parse(dry_src, "dry.feature"))
    local dry_report = runner.run({ features = { dry }, dry_run = true, strict = true })
    equal(body, 0)
    equal(hooks, 0)
    equal(dry_report.counts.steps.skipped, 1)
    equal(dry_report.counts.steps.undefined, 2)
    equal(#dry_report.snippets, 2)
  end)

  it("executes Rule backgrounds, Pending, ambiguous steps, and hook failures", function()
    prepare()
    local log_order = {}
    Given("feature bg", function()
      log_order[#log_order + 1] = "fbg"
    end)
    Given("rule bg", function()
      log_order[#log_order + 1] = "rbg"
    end)
    When("rule step", function()
      log_order[#log_order + 1] = "step"
    end)
    Then("pending step", function()
      Pending("todo")
    end)
    Given("dup", function() end)
    Then("dup", function() end)

    local feature = assert(gherkin.parse(
      [[
Feature: Rules and states
  Background:
    Given feature bg
  Rule: Access
    Background:
      Given rule bg
    Scenario: Passing rule
      When rule step
    Scenario: Pending case
      Then pending step
      And rule step
    Scenario: Ambiguous case
      Given dup
      And rule step
]],
      "rules.feature"
    ))

    local non_strict = runner.run({ features = { feature } })
    equal(table.concat(log_order, ","), "fbg,rbg,step,fbg,rbg,fbg,rbg")
    equal(non_strict.scenarios[1].status, "passed")
    equal(non_strict.scenarios[2].status, "pending")
    equal(non_strict.scenarios[2].steps[4].status, "skipped")
    equal(non_strict.scenarios[3].status, "ambiguous")
    equal(non_strict.success, false)

    -- BeforeAll failure skips all scenarios and still runs AfterAll
    prepare()
    local after_all_ran = false
    BeforeAll(function()
      error("suite boom")
    end)
    AfterAll(function()
      after_all_ran = true
    end)
    Given("ok", function() end)
    local f2 = assert(gherkin.parse("Feature: Suite\n  Scenario: S\n    Given ok\n", "suite.feature"))
    local suite_fail = runner.run({ features = { f2 } })
    equal(after_all_ran, true)
    equal(suite_fail.scenarios[1].status, "skipped")
    equal(suite_fail.success, false)

    -- BeforeStep and AfterStep failures
    prepare()
    local after_step_ran = false
    BeforeStep(function()
      error("bstep")
    end)
    AfterStep(function()
      after_step_ran = true
    end)
    Given("ok", function() end)
    local bstep_res = runner.run({ features = { f2 } })
    equal(after_step_ran, true)
    equal(bstep_res.scenarios[1].status, "failed")
    assert(bstep_res.scenarios[1].steps[1].error:match("bstep"))

    prepare()
    AfterStep(function()
      error("astep")
    end)
    Given("ok", function() end)
    local astep_res = runner.run({ features = { f2 } })
    equal(astep_res.scenarios[1].status, "failed")
    assert(astep_res.scenarios[1].steps[1].error:match("astep"))
  end)

  it("handles retry exhaustion, World constructor errors, and hook attachments", function()
    prepare()
    local tries = 0
    Given("always fails", function()
      tries = tries + 1
      error("nope")
    end)
    local f = assert(gherkin.parse("Feature: Retry\n  Scenario: Fails\n    Given always fails\n"))
    local r = runner.run({ features = { f }, retry = 2 })
    equal(tries, 3)
    equal(r.scenarios[1].attempts, 3)
    equal(r.scenarios[1].status, "failed")

    prepare()
    Before(function()
      World:log("before-log")
      World:attach("before-att", "text/plain")
    end)
    Given("ok", function() end)
    local f2 = assert(gherkin.parse("Feature: HookAttach\n  Scenario: S\n    Given ok\n"))
    local r2 = runner.run({ features = { f2 } })
    equal(r2.scenarios[1].logs[1], "before-log")
    equal(r2.scenarios[1].attachments[1].data, "before-att")

    prepare()
    SetWorldConstructor(function()
      error("world init failed")
    end)
    Given("ok", function() end)
    local r3 = runner.run({ features = { f2 } })
    equal(r3.scenarios[1].status, "failed")
    assert(r3.scenarios[1].before_hook_errors[1]:match("world init failed"))
  end)

  it("stops and rethrows observer failures after teardown", function()
    local registry = dsl.new_registry()
    local trace = {}
    local prior_world = { sentinel = true }
    local original_world = _G.World
    _G.World = prior_world
    registry:register_suite_hook("before_all", function()
      trace[#trace + 1] = "BeforeAll"
    end, "BeforeAll")
    registry:register_hook("around", nil, function(_, block)
      trace[#trace + 1] = "Outer Around entry"
      block()
      trace[#trace + 1] = "Outer Around calls again"
      block()
      trace[#trace + 1] = "Outer Around exit"
    end)
    registry:register_hook("around", nil, function(_, block)
      trace[#trace + 1] = "Inner Around entry"
      block()
      trace[#trace + 1] = "Inner Around calls again"
      block()
      trace[#trace + 1] = "Inner Around exit"
    end)
    registry:register_hook("after", nil, function()
      trace[#trace + 1] = "After"
    end)
    registry:register_hook("after_step", nil, function()
      trace[#trace + 1] = "AfterStep"
    end)
    registry:register_suite_hook("after_all", function()
      trace[#trace + 1] = "AfterAll"
      error("after all must not win")
    end, "AfterAll")
    registry:register_step("Given", "first", function()
      trace[#trace + 1] = "first step"
    end)
    registry:register_step("Given", "second", function()
      trace[#trace + 1] = "second step"
    end)
    local feature = assert(
      gherkin.parse(
        "Feature: Observer\nScenario: First\n Given first\n And second\nScenario: Second\n Given first\n",
        "observer.feature"
      )
    )
    local callback_error = {}
    local ok, err = pcall(runner.run, {
      features = { feature },
      registry = registry,
      retry = 2,
      on_event = function(event_name)
        if event_name == "step_finished" then
          trace[#trace + 1] = "callback"
          error(callback_error, 0)
        end
      end,
    })
    local restored_world = _G.World
    _G.World = original_world
    equal(ok, false)
    equal(err, callback_error)
    equal(restored_world, prior_world)
    equal(
      table.concat(trace, ","),
      "BeforeAll,Outer Around entry,Inner Around entry,first step,AfterStep,callback,After,"
        .. "Inner Around calls again,Inner Around exit,Outer Around calls again,Outer Around exit,AfterAll"
    )
  end)

  it("stops at scenario and run observer event failures", function()
    local feature = assert(gherkin.parse("Feature: Observer\nScenario: One\n Given step\nScenario: Two\n Given step\n"))
    local target_events = { "run_started", "feature_started", "scenario_started", "scenario_finished", "run_finished" }
    for _, target_event in ipairs(target_events) do
      local registry = dsl.new_registry()
      registry:register_step("Given", "step", function() end)
      local after_all = 0
      registry:register_suite_hook("after_all", function()
        after_all = after_all + 1
      end, "AfterAll")
      local callback_error = {}
      local seen = {}
      local ok, err = pcall(runner.run, {
        features = { feature },
        registry = registry,
        on_event = function(event_name)
          seen[#seen + 1] = event_name
          if event_name == target_event then
            error(callback_error, 0)
          end
        end,
      })
      equal(ok, false)
      equal(err, callback_error)
      equal(seen[#seen], target_event)
      equal(after_all, target_event == "run_started" and 0 or 1)
    end
  end)

  it("restores World and propagates dry-run step observer failures without hooks", function()
    local registry = dsl.new_registry()
    local prior_world = { dry = true }
    local original_world = _G.World
    _G.World = prior_world
    local body, hooks = 0, 0
    registry:register_step("Given", "step", function()
      body = body + 1
    end)
    registry:register_hook("before", nil, function()
      hooks = hooks + 1
    end)
    registry:register_hook("after", nil, function()
      hooks = hooks + 1
    end)
    registry:register_suite_hook("before_all", function()
      hooks = hooks + 1
    end, "BeforeAll")
    local feature = assert(gherkin.parse("Feature: Dry observer\nScenario: One\n Given step\n"))
    local callback_error = {}
    local ok, err = pcall(runner.run, {
      features = { feature },
      registry = registry,
      dry_run = true,
      on_event = function(event_name)
        if event_name == "step_finished" then
          error(callback_error, 0)
        end
      end,
    })
    local restored_world = _G.World
    _G.World = original_world
    equal(ok, false)
    equal(err, callback_error)
    equal(restored_world, prior_world)
    equal(body, 0)
    equal(hooks, 0)
  end)
end)
