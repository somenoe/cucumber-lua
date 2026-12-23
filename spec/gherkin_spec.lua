local gherkin = require("cucumber.gherkin")

describe("Gherkin parser", function()
  it("parses feature structure, tags, comments, and standard DataTable API", function()
    local source = "@fast # ignore @comment_tag\r\n"
      .. "Feature: Sample\r\n"
      .. "  Description\r\n"
      .. "  Note: colons in descriptions are preserved\r\n\r\n"
      .. "  # ignored\r\n"
      .. "  @db\r\n"
      .. "  Scenario: Reads data\r\n"
      .. "    Given a row\r\n"
      .. "      | key | value |\r\n"
      .. "      # comment inside data table\r\n"
      .. "      | a   | b     |\r\n"
    local feature = assert(gherkin.parse(source, "sample.feature"))
    equal(feature.name, "Sample")
    equal(#feature.tags, 1)
    equal(feature.tags[1], "@fast")
    assert(feature.description:match("Note: colons"))
    equal(feature.scenarios[1].tags[1], "@db")
    equal(feature.scenarios[1].line, 8)
    local table_arg = feature.scenarios[1].steps[1].argument.value
    equal(table_arg[2][2], "b")
    equal(#table_arg:raw(), 2)
    equal(#table_arg:rows(), 1)
    equal(table_arg:rows()[1][1], "a")
    equal(table_arg:hashes()[1].key, "a")
    equal(table_arg:rows_hash().key, "value")
    equal(table_arg:rows_hash().a, "b")
    equal(table_arg:transpose()[1][2], "a")
    equal(tostring(table_arg), "| key | value |\n| a | b |")
  end)

  it("parses outlines, DocStrings with escaped delimiters, aliases, and i18n", function()
    local feature = assert(gherkin.parse([[@suite
Feature: Outline
  Background:
    Given ready
  Scenario Template: Greeting <name>
    Given hello <name>
    And again
    * last
    Examples: people
      Example description
      | name |
      | Ada  |
  Scenario: DocString
    Then payload:
      """text/plain
      first
        \"\"\"
        second
      """
]]))
    local outline = feature.scenarios[1]
    equal(outline.type, "scenario_outline")
    equal(outline.steps[2].primary_keyword, "Given")
    equal(outline.steps[3].keyword, "*")
    equal(outline.examples[1].description, "Example description")
    equal(outline.examples[1].data[1].values.name, "Ada")
    equal(feature.scenarios[2].steps[1].argument.content_type, "text/plain")
    equal(feature.scenarios[2].steps[1].argument.value, 'first\n  """\n  second')

    local french = assert(gherkin.parse(
      [[# language: fr
Fonctionnalité: Salutation
  Scénario: Dire bonjour
    Soit un utilisateur
    Alors il dit bonjour
]],
      "fr.feature"
    ))
    equal(french.name, "Salutation")
    equal(french.scenarios[1].steps[1].primary_keyword, "Given")
    equal(french.scenarios[1].steps[2].primary_keyword, "Then")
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

  it("strips UTF-8 BOM and enforces strict Gherkin structure validation", function()
    local bom_feature = assert(gherkin.parse("\239\187\191Feature: BOM\n  Scenario: Ok\n    Given ok\n"))
    equal(bom_feature.name, "BOM")

    local f1, e1 = gherkin.parse("Rule: misplaced", "bad.feature")
    equal(f1, nil)
    assert(e1)
    assert(e1:match("bad%.feature:1: Rule before Feature") ~= nil)

    local f2, e2 = gherkin.parse("Feature: First\nFeature: Second\n", "dup.feature")
    equal(f2, nil)
    assert(e2)
    assert(e2:match("multiple Feature declarations") ~= nil)

    local f3, e3 = gherkin.parse("Feature: Bad\n  @tag\n  Background:\n    Given x\n", "bg.feature")
    equal(f3, nil)
    assert(e3)
    assert(e3:match("tags are not allowed on Background") ~= nil)

    local f4, e4 = gherkin.parse("Feature: Bad\n  Scenario: S\n    Given x\n  Background:\n    Given y\n")
    equal(f4, nil)
    assert(e4)
    assert(e4:match("Background must appear before Scenarios") ~= nil)

    local f5, e5 = gherkin.parse(
      "Feature: Bad\n  Scenario Outline: O\n    Given <x>\n    Examples:\n      | x |\n      | 1 |\n    Then after\n"
    )
    equal(f5, nil)
    assert(e5)
    assert(e5:match("Step not allowed after Examples") ~= nil)

    local f6, e6 = gherkin.parse("Feature: Bad\n  Scenario: S\n    Given x\n      | a | b |\n      | 1 |\n")
    equal(f6, nil)
    assert(e6)
    assert(e6:match("inconsistent cell count") ~= nil)

    local f7, e7 = gherkin.parse("Feature: Bad\n  Scenario: S\n    Given x\n  stray text\n")
    equal(f7, nil)
    assert(e7)
    assert(e7:match("unexpected line") ~= nil)

    local f8, e8 = gherkin.parse("# language: xx\nFeature: Unknown\n")
    equal(f8, nil)
    assert(e8)
    assert(e8:match("unsupported language") ~= nil)
  end)

  it("parses backtick DocStrings, DataTable cell escapes, and multiple tagged Examples", function()
    local feature = assert(gherkin.parse([[
Feature: Edge syntax
  Scenario: Backtick and escapes
    Given code:
      ```lua
      local x = 1
      \`\`\`
      ```
    And cells:
      | col \| 1 | col \\ 2 |
      | a\nb     | trail\|  |
  Scenario Outline: Multi <v>
    Given <v>
    @first
    Examples:
      | v |
      | 1 |
    @second
    Examples:
      | v |
      | 2 |
]]))
    local ds = feature.scenarios[1].steps[1].argument
    equal(ds.content_type, "lua")
    equal(ds.value, "local x = 1\n```")

    local dt = feature.scenarios[1].steps[2].argument.value
    equal(dt[1][1], "col | 1")
    equal(dt[1][2], "col \\ 2")
    equal(dt[2][1], "a\nb")
    equal(dt[2][2], "trail|")

    local outline = feature.scenarios[2]
    equal(#outline.examples, 2)
    equal(outline.examples[1].tags[1], "@first")
    equal(outline.examples[2].tags[1], "@second")
  end)

  it("reports remaining structural validation errors", function()
    local cases = {
      { "", "missing Feature declaration" },
      { "Background:\n  Given x\n", "Background before Feature" },
      { "Scenario: S\n  Given x\n", "Scenario before Feature" },
      { "Feature: F\nBackground:\n  Given a\nBackground:\n  Given b\n", "duplicate Background declaration" },
      { "Feature: F\nScenario: S\n  Given a\nExamples:\n  | a |\n  | 1 |\n", "Examples outside Scenario Outline" },
      { "Feature: F\nGiven a\n", "Step before Scenario or Background" },
      { "Feature: F\nScenario: S\n  @bad\n  Given a\n", "tags are not allowed on steps" },
      { 'Feature: F\nScenario: S\n  """\n  hi\n  """\n', "DocString without a step" },
      { 'Feature: F\nScenario: S\n  Given a\n  """\n  unclosed\n', "unclosed DocString" },
      { "Feature: F\nScenario: S\n  | a |\n", "DataTable without a step" },
      { "Feature: F\nScenario: S\n  Given a\n    | a |\n    | b |\n", nil },
      {
        'Feature: F\nScenario: S\n  Given a\n    | a |\n    """\n    x\n    """\n',
        "Step already has an argument",
      },
      {
        "Feature: F\nScenario Outline: O\n  Given <x>\n  Examples:\n    | x | y |\n    | 1 |\n",
        "inconsistent cell count",
      },
      { "Feature: F\n@dangling\n", "dangling tags at end of file" },
    }
    for _, case in ipairs(cases) do
      local f, err = gherkin.parse(case[1], "err.feature")
      if case[2] then
        equal(f, nil)
        assert(err)
        assert(err:match(case[2]) ~= nil, "expected '" .. case[2] .. "' in: " .. tostring(err))
      else
        assert(f ~= nil)
      end
    end
  end)
end)
