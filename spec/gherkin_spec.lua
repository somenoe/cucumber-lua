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
    equal(table_arg:rows_hash().key, "value")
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

  it("parses Rule blocks, rule backgrounds, descriptions, tags, and outlines", function()
    local feature = assert(gherkin.parse([[@feature
Feature: Rule support
  Feature description
  @rule
  Rule: Account access
    Rule description
    Background:
      Given an account exists
    @scenario
    Scenario: signs in
      When the user signs in
    Scenario Outline: greets <name>
      Then the greeting is <name>
      Examples:
        | name |
        | Ada  |
]]))
    equal(#feature.rules, 1)
    local rule = feature.rules[1]
    equal(rule.name, "Account access")
    equal(rule.description, "Rule description")
    equal(rule.tags[1], "@rule")
    equal(rule.background.steps[1].text, "an account exists")
    equal(#rule.scenarios, 2)
    equal(rule.scenarios[2].examples[1].data[1].values.name, "Ada")
    equal(rule.scenarios[2].current_examples, nil)
  end)

  it("reports Rule before Feature", function()
    local feature, err = gherkin.parse("Rule: misplaced", "bad.feature")
    equal(feature, nil)
    assert(err:match("bad%.feature:1: Rule before Feature"))
  end)
  it("preserves DocString indentation relative to delimiter and rejects multiple Features", function()
    local feature = assert(gherkin.parse([[Feature: DocStrings
  Scenario: Indented
    Given text:
      """
        indented
      """not-closing
      """
]], "doc.feature"))
    equal(feature.scenarios[1].steps[1].argument.value, '  indented\n"""not-closing')
    local bad, err = gherkin.parse("Feature: First\nFeature: Second\n", "dup.feature")
    equal(bad, nil)
    assert(err:match("multiple Feature declarations"))
  end)

  it("reports malformed structures", function()
    local feature, err = gherkin.parse("Scenario: misplaced", "bad.feature")
    equal(feature, nil)
    assert(err:match("bad%.feature:1"))
  end)
end)
