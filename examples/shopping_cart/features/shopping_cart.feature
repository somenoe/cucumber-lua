@shop
Feature: Shopping Cart
  Demonstrates Cucumber Expressions, ParameterType, Rule, Background,
  Scenario Outline with DataTable/DocString, hooks, tags, and World helpers.

  Background:
    Given the store catalog is open
    And an empty shopping cart

  @audited
  Scenario: Add items using Cucumber Expressions and DocString
    When I add 2 apples priced at $1.50 to my cart
    And I add 1 bread priced at $2.00 to my basket
    And I attach a delivery note:
      """text/plain
      Leave at front door
      """
    Then the cart should contain 3 items
    And the total should be $5.00
    And the delivery note should be "Leave at front door"
    And the audit log should record start:Add items using Cucumber Expressions and DocString

  Rule: Discounts and bulk pricing
    Background:
      Given loyalty pricing is enabled

    @vip
    Example: VIP automatic 10% discount
      When I add 1 coffee priced at $10.00 to my cart
      Then the total should be $9.00

    @outline
    Scenario Outline: Bulk order <item>
      When I add the following items:
        | item   | qty   | price   |
        | <item> | <qty> | <price> |
      And I apply a <discount>% discount
      Then the cart should contain <qty> items
      And the total should be <total>

      @standard
      Examples:
        | item | qty | price | discount | total |
        | pen  | 4   | 2.50  | 0        | 10.00 |
        | book | 2   | 15.00 | 10       | 27.00 |
