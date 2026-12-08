local gherkin = require("cucumber.gherkin")

describe("Gherkin parser", function()
  it("parses feature structure, tags, comments, and line numbers", function()
    local feature = assert(gherkin.parse("@fast\r\nFeature: Sample\r\n  Description\r\n\r\n  # ignored\r\n  @db\r\n  Scenario: Reads data\r\n    Given a row\r\n      | key | value |\r\n      | a   | b     |\r\n", "sample.feature"))
    equal(feature.name, "Sample")
    equal(feature.tags[1], "@fast")
    equal(feature.description, "Description")
    equal(feature.scenarios[1].tags[1], "@db")
    equal(feature.scenarios[1].line, 7)
    local table_arg = feature.scenarios[1].steps[1].argument.value
    equal(table_arg[2][2], "b")
    equal(table_arg:hashes()[1].key, "a")
    equal(table_arg:rows_hash().a, "b")
    equal(table_arg:raw(), "| key | value |\n| a | b |")
  end)

  it("parses outlines, DocStrings, aliases, and continuation keywords", function()
    local feature = assert(gherkin.parse([[@suite
Feature: Outline
  Background:
    Given ready
  Scenario Template: Greeting <name>
    Given hello <name>
    And again
    * last
    Examples: people
      | name |
      | Ada  |
  Scenario: DocString
    Then payload:
      """text/plain
      first
        second
      """
]]))
    local outline = feature.scenarios[1]
    equal(outline.type, "scenario_outline")
    equal(outline.steps[2].primary_keyword, "Given")
    equal(outline.steps[3].keyword, "*")
    equal(outline.examples[1].data[1].values.name, "Ada")
    equal(feature.scenarios[2].steps[1].argument.content_type, "text/plain")
    equal(feature.scenarios[2].steps[1].argument.value, "first\n  second")
  end)

  it("reports malformed structures", function()
    local feature, err = gherkin.parse("Scenario: misplaced", "bad.feature")
    equal(feature, nil)
    assert(err:match("bad%.feature:1"))
  end)
end)
