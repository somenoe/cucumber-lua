@acceptance
Feature: Cucumber Lua
  The pure-Lua runner parses Gherkin and executes Lua step definitions.

  Background: Clean scenario state
    Given the test world is ready

  @smoke
  Scenario: Run passing steps
    Given a passing step
    Then the passing step completed

  @outline
  Scenario Outline: Substitute example values
    Given the value <value> is registered
    Then the registered value is <value>

    Examples: values
      | value |
      | alpha |
      | beta  |

  Scenario: Pass a DocString and DataTable to steps
    Given a document string is accepted:
      """text/plain
      cucumber-lua
      """
    And a table is accepted:
      | name   | status |
      | parser | ready  |

  @undefined
  Scenario: Report an undefined step
    Then this acceptance step is undefined

  @pending
  Scenario: Report a pending step
    Then this acceptance step is pending
