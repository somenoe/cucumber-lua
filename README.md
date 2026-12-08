# Cucumber-Lua

A standalone Lua command-line runner for Gherkin `.feature` files and Lua step definitions. No Ruby runtime or wire protocol server is required.

## Installation

Requires Lua 5.1–5.4 or LuaJIT. Install with LuaRocks:

```sh
luarocks build cucumber-lua-0.0-3.rockspec
```

`luafilesystem` is optional and improves filesystem discovery; the runner has a shell-based fallback when it is unavailable.

## Usage

Run the `features` directory (the default):

```sh
cucumber-lua
```

Run selected files or directories:

```sh
cucumber-lua features examples/calculator/features/addition.feature
```

Options:

* `-r, --require PATH` — load Lua files under a support or step-definition directory; repeatable.
* `-t, --tags EXPR` — filter scenarios using `@tag`, `not`, `and`, `or`, and parentheses.
* `-f, --format FORMAT` — select `pretty` (default), `progress`, `json`, or `junit`.
* `-o, --out FILE` — write formatter output to a file; ANSI colors are disabled by default.
* `-n, --name PATTERN` — select expanded scenario names with repeatable Lua patterns (OR matched).
* `--dry-run` — resolve steps without running hooks or step bodies.
* `--fail-fast` — stop after the first failed scenario.
* `--no-color` — disable ANSI colors.
* `--strict` — return exit status 1 for undefined or pending steps.
* `-h, --help` — show usage.
* `-v, --version` — show version.

Feature paths may include `:LINE` to select a scenario or outline example row:

```sh
cucumber-lua features/calculator.feature:12
```

## Gherkin support

The parser supports `Feature`, `Background`, `Rule`, `Scenario`/`Example`, `Scenario Outline`/`Scenario Template`, `Examples`/`Scenarios`, tags, comments, `Given`/`When`/`Then`/`And`/`But`/`*`, DocStrings, and DataTables. Rules support tags, descriptions, rule-level backgrounds, scenarios, and outline examples. Feature and rule backgrounds run before each applicable scenario. Feature and rule lines are valid `:LINE` selectors. Outline placeholders are expanded from each Examples row. DataTables provide `:raw()`, `:rows()`, `:hashes()`, and `:rows_hash()` and are also indexable by row and column.

## Lua step definitions

By default, `features/support` files load before `features/step_definitions` files. Register steps with Lua patterns; captures are passed as arguments. A DocString or DataTable is passed as the final argument:

```lua
local Calculator = require("calculator")

Before(function()
  Calculator:Reset()
end)

Given("I have entered (%d+) into the calculator", function(number)
  Calculator:Enter(number)
end)

When("I press add", function()
  Calculator:Add()
end)

Then("the result should be (%d+) on the screen", function(number)
  assert(Calculator.result == tonumber(number))
end)
```

`Given`, `When`, `Then`, `And`, and `But` register definitions. `Before([tag_expression,] fn)` and `After([tag_expression,] fn)` register scenario hooks. `BeforeAll(fn)` and `AfterAll(fn)` run once per suite; `BeforeStep([tag_expression,] fn)` and `AfterStep([tag_expression,] fn)` run around resolved steps. `World` is a fresh table for each scenario; call `Pending(message)` to report an unfinished step.

## Running checks and examples

```sh
lua spec/runner.lua
lua bin/cucumber-lua
make example
```
