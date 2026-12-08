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
    Given("setup", function() World.ready = true end)
    Given("^value (%w+)$", function(value) World.value = value end)
    Then("^value is (.+)$", function(value) assert(World.ready and World.value == value); seen[#seen + 1] = value end)
    local feature = assert(gherkin.parse([[@feature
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
]], "outline.feature"))
    local report = runner.run({features = {feature}, tags = "@feature and @outline"})
    equal(report.counts.scenarios.passed, 2)
    equal(seen[1], "one")
    equal(seen[2], "two")
  end)

  it("skips following steps after failure and always runs after hooks", function()
    prepare()
    local after = 0
    Given("explode", function() error("boom") end)
    Given("never", function() error("must not run") end)
    After(function() after = after + 1 end)
    local feature = assert(gherkin.parse("Feature: Errors\n Scenario: Failure\n  Given explode\n  And never\n", "errors.feature"))
    local report = runner.run({features = {feature}})
    equal(report.counts.scenarios.failed, 1)
    equal(report.counts.steps.failed, 1)
    equal(report.counts.steps.skipped, 1)
    equal(after, 1)
  end)

  it("filters by tags and scenario step line", function()
    prepare()
    Given("pass", function() end)
    local feature = assert(gherkin.parse("Feature: Filter\n @yes\n Scenario: Included\n  Given pass\n @no\n Scenario: Excluded\n  Given pass\n", "filter.feature"))
    local report = runner.run({features = {feature}, tags = "@yes", line = {path = "filter.feature", line = 4}})
    equal(report.counts.scenarios.passed, 1)
    equal(#report.scenarios, 1)
    local none = runner.run({features = {feature}, line = {path = "filter.feature", line = 7}})
    equal(#none.scenarios, 1)
    equal(none.scenarios[1].name, "Excluded")
  end)
  
  it("filters hooks by tags, isolates World, and runs After after hook failures", function()
    prepare()
    local order, after = {}, 0
    Before("@active", function() order[#order + 1] = "tagged-before"; World.flag = true end)
    Before(function() order[#order + 1] = "before" end)
    After("@active", function() order[#order + 1] = "tagged-after" end)
    After(function() order[#order + 1] = "after" end)
    Given("tagged world", function() assert(World.flag); order[#order + 1] = "step" end)
    Given("other world is clear", function() assert(World.flag == nil); order[#order + 1] = "other" end)
    local feature = assert(gherkin.parse("Feature: Hooks\n @active\n Scenario: Active\n  Given tagged world\nScenario: Other\n  Given other world is clear\n", "hooks.feature"))
    local report = runner.run({features = {feature}})
    equal(report.scenarios[1].status, "passed")
    equal(report.scenarios[2].status, "passed")
    equal(table.concat(order, ","), "tagged-before,before,step,after,tagged-after,before,other,after")
    prepare()
    local after_order = {}
    After(function() after_order[#after_order + 1] = "first"; error("after1") end)
    After(function() after_order[#after_order + 1] = "second"; error("after2") end)
    Before(function() error("before failed") end)
    local failed = runner.run({features = {assert(gherkin.parse("Feature: Hook failure\nScenario: Before\n Given step\n", "hook.feature"))}})
    equal(failed.scenarios[1].status, "failed")
    equal(table.concat(after_order, ","), "second,first")
    assert(failed.scenarios[1].hook_error:match("before failed"))
    assert(failed.scenarios[1].hook_error:match("after2"))
    assert(failed.scenarios[1].hook_error:match("after1"))
    equal(failed.counts.steps.skipped, 1)
  end)
  it("expands rules, inherits tags, runs rule backgrounds, and filters by rule lines and names", function()
    prepare()
    local seen = {}
    Given("feature setup", function() seen[#seen + 1] = "feature" end)
    Given("rule setup", function() seen[#seen + 1] = "rule" end)
    Then("visible", function() seen[#seen + 1] = "scenario" end)
    local feature = assert(gherkin.parse([[@feature
Feature: Rules
  Background:
    Given feature setup
  @rule
  Rule: Secure
    Background:
      Given rule setup
    @scenario
    Scenario: visible item
      Then visible
    Scenario: hidden item
      Then visible
]], "rules.feature"))
    local report = runner.run({features = {feature}, tags = "@feature and @rule and @scenario", line = {path = "rules.feature", line = 6}, name = "visible"})
    equal(#report.scenarios, 1)
    equal(report.scenarios[1].rule.name, "Secure")
    equal(table.concat(report.scenarios[1].tags, ","), "@feature,@rule,@scenario")
    equal(table.concat(seen, ","), "feature,rule,scenario")
    equal(report.scenarios[1].steps[1].section, "background")
    equal(report.scenarios[1].steps[2].section, "rule_background")
    local named = runner.run({features = {feature}, name = {"hidden", "visible item"}})
    equal(#named.scenarios, 2)
    local by_feature_line = runner.run({features = {feature}, line = {path = "rules.feature", line = 2}})
    equal(#by_feature_line.scenarios, 2)
  end)

  it("runs suite and step hooks, cleans up failures, dry-runs all steps, and stops on failure", function()
    prepare()
    local order, body_count = {}, 0
    BeforeAll(function() order[#order + 1] = "before-all" end)
    AfterAll(function() order[#order + 1] = "after-all" end)
    BeforeStep(function(world, step) order[#order + 1] = "before:" .. step.text end)
    AfterStep(function(world, step, result) order[#order + 1] = "after:" .. result.status end)
    Given("fail", function() body_count = body_count + 1; error("broken") end)
    Given("pass", function() body_count = body_count + 1 end)
    local feature = assert(gherkin.parse("Feature: Hooks\nScenario: First\n Given fail\nScenario: Second\n Given pass\n", "hooks.feature"))
    local report = runner.run({features = {feature}, fail_fast = true})
    equal(#report.scenarios, 1)
    equal(table.concat(order, ","), "before-all,before:fail,after:failed,after-all")
    equal(body_count, 1)
    equal(report.scenarios[1].steps[1].match_location ~= nil, true)
    equal(report.scenarios[1].duration >= 0, true)

    prepare()
    local body, hooks = 0, 0
    BeforeAll(function() hooks = hooks + 1 end)
    Before(function() hooks = hooks + 1 end)
    AfterAll(function() hooks = hooks + 1 end)
    Given("known", function() body = body + 1 end)
    local dry = assert(gherkin.parse("Feature: Dry\nScenario: Checks all\n Given known\n And missing one\n And missing two\n", "dry.feature"))
    local dry_report = runner.run({features = {dry}, dry_run = true, strict = true})
    equal(body, 0)
    equal(hooks, 0)
    equal(dry_report.counts.steps.skipped, 1)
    equal(dry_report.counts.steps.undefined, 2)
    equal(dry_report.counts.scenarios.undefined, 1)
    equal(#dry_report.snippets, 2)

    prepare()
    local cleanup, executed = 0, 0
    BeforeAll(function() error("setup failure") end)
    AfterAll(function() cleanup = cleanup + 1 end)
    Given("never", function() executed = executed + 1 end)
    local aborted = runner.run({features = {assert(gherkin.parse("Feature: Abort\nScenario: Not run\n Given never\n"))}})
    equal(aborted.success, false)
    equal(#aborted.errors, 1)
    equal(aborted.scenarios[1].status, "skipped")
    equal(aborted.counts.steps.skipped, 1)
    equal(executed, 0)
    equal(cleanup, 1)
  end)
end)
