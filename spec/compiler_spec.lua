local compiler = require("cucumber.compiler")
local gherkin = require("cucumber.gherkin")

describe("Scenario compiler", function()
  it("substitutes outline placeholders in names, steps, DocStrings, and DataTables", function()
    local feature = assert(gherkin.parse(
      [[@feat
Feature: Substitution
  @rule
  Rule: Items
    @outline
    Scenario Outline: Order <item>
      Given a note:
        """
        Item: <item> (<unknown>)
        """
      And a table:
        | item   | qty   |
        | <item> | <qty> |
      @ex
      Examples:
        | item  | qty |
        | apple | 3   |
]],
      "sub.feature"
    ))

    local expanded = compiler.expand(feature)
    equal(#expanded, 1)
    local sc = expanded[1]
    equal(sc.name, "Order apple")
    equal(sc.steps[1].argument.value, "Item: apple (<unknown>)")
    equal(sc.steps[2].argument.value:hashes()[1].item, "apple")
    equal(sc.steps[2].argument.value:hashes()[1].qty, "3")
    equal(table.concat(sc.tags, ","), "@feat,@rule,@outline,@ex")
  end)

  it("filters by name patterns, line selectors, and validates order", function()
    local feature = assert(gherkin.parse(
      [[
Feature: Filtering
  Background:
    Given bg
  Rule: R1
    Background:
      Given rbg
    Scenario: Alpha one
      Given s1
    Scenario: Beta two
      Given s2
]],
      "filter.feature"
    ))

    local by_name = compiler.compile({ feature }, { name = { "Alpha", "Missing" } })
    equal(#by_name.work_items, 1)
    equal(by_name.work_items[1].scenario.name, "Alpha one")

    -- Line 4 is the Rule line, selecting all scenarios under R1
    local by_rule_line = compiler.compile({ feature }, { line = "filter.feature:4" })
    equal(#by_rule_line.work_items, 2)

    -- Line 10 is step s2
    local by_step_line = compiler.compile({ feature }, { line_filters = { ["filter.feature"] = { 10 } } })
    equal(#by_step_line.work_items, 1)
    equal(by_step_line.work_items[1].scenario.name, "Beta two")

    local mode, seed = compiler.parse_order("random:77")
    equal(mode, "random")
    equal(seed, 77)

    local ok = pcall(compiler.parse_order, "invalid-order")
    equal(ok, false)
  end)
end)
