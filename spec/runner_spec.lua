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
    equal(table.concat(order, ","), "tagged-before,before,step,tagged-after,after,before,other,after")
    prepare()
    After(function() after = after + 1 end)
    Before(function() error("before failed") end)
    local failed = runner.run({features = {assert(gherkin.parse("Feature: Hook failure\nScenario: Before\n Given step\n", "hook.feature"))}})
    equal(failed.scenarios[1].status, "failed")
    equal(after, 1)
  end)
end)
