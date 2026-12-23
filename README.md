# Cucumber-Lua

> **Note:** This repository is a fork of [cucumber/cucumber-lua](https://github.com/cucumber/cucumber-lua), rewritten as a **pure-Lua** standalone runner. Unlike the original wire-protocol implementation, no Ruby runtime or wire protocol server is required.

A standalone pure-Lua command-line runner for Gherkin `.feature` files and Lua step definitions.

## Installation

Requires Lua 5.1–5.4 or LuaJIT. Install from LuaRocks:

```sh
luarocks install somenoe/cucumber-lua
```

Or build from a local checkout:

```sh
rockspec=$(make -s rockspec) && luarocks make "$rockspec"
```

`luafilesystem` is optional and improves filesystem discovery; the runner has a shell-based fallback when it is unavailable.

For a new release, update `src/cucumber/version.lua` and run `make rockspec`.
The generated rockspec uses that version and points to the matching `v`-prefixed
Git tag. Push the tag before uploading the generated rockspec to LuaRocks.

## Usage

Run the `features` directory (the default):

```sh
cucumber-lua
```

Run selected files, directories, line selectors, or `@rerun.txt` argfiles:

```sh
cucumber-lua features examples/calculator/features/addition.feature
cucumber-lua features/calculator.feature:12:24
cucumber-lua @rerun.txt
```

Options:

* `-r, --require PATH` — load Lua files under a support or step-definition directory; repeatable.
* `-t, --tags EXPR` — filter scenarios using `@tag`, `not`, `and`, `or`, and parentheses.
* `-f, --format FMT[:OUT]` — select `pretty` (default), `progress`, `json`, `junit`, `rerun`, or `summary`; repeatable (e.g. `-f pretty -f json:report.json`).
* `-o, --out FILE` — write the last formatter's output to a file (or `-` for stdout); ANSI colors are disabled by default for files.
* `-n, --name PATTERN` — select expanded scenario names with repeatable Lua patterns (OR matched).
* `--order ORDER` — scenario execution order: `defined` (default), `random`, or `random:SEED`.
* `--retry N` — retry failed scenarios up to `N` times.
* `--dry-run` — resolve steps without running hooks or step bodies.
* `--fail-fast` — stop after the first failed scenario.
* `--no-color` — disable ANSI colors.
* `--strict` — return exit status 1 for undefined or pending steps.
* `-h, --help` — show usage.
* `-v, --version` — show version.

## Gherkin support

The parser supports `# language: <code>` dialects (`en`, `fr`, `de`, `es`, `pt`, `ja`, `zh-CN`, `ru`, `th`, plus custom dialects via `cucumber.i18n.register`), `Feature`/`Business Need`/`Ability`, `Background`, `Rule`, `Scenario`/`Example`, `Scenario Outline`/`Scenario Template`, `Examples`/`Scenarios`, tags, comments, `Given`/`When`/`Then`/`And`/`But`/`*`, DocStrings (with escaped delimiter unescaping), and DataTables.

`DataTable` provides `:raw()` (all rows as 2D array), `:rows()` (data rows excluding header), `:hashes()`, `:rows_hash()`, `:transpose()`, `tostring(table)`, and 1-based numeric indexing.

## Lua step definitions

By default, `support/env.lua` loads first, followed by remaining `support/*.lua` files and `step_definitions/*.lua` files. Register steps with Lua patterns or **Cucumber Expressions** (`{int}`, `{float}`, `{word}`, `{string}`, `{}`, optional text `cucumber(s)`, alternatives `red/blue`, and custom `ParameterType`):

```lua
local Calculator = require("calculator")

Before(function(world, scenario)
  Calculator:Reset()
end)

Given("I have entered {int} into the calculator", function(number)
  Calculator:Enter(number)
end)

When("I press add", function()
  Calculator:Add()
end)

Then("the result should be {int} on the screen", function(number)
  assert(Calculator.result == number)
end)
```

DSL functions:
* Steps: `Given`, `When`, `Then`, `And`, `But`, `DefineStep`, `Pending(message)`.
* Parameter types: `ParameterType({ name = "color", regexp = "red|blue", transformer = fn })`.
* Hooks: `Before([tag_expr,] fn)`, `After([tag_expr,] fn)`, `Around([tag_expr,] fn)`, `BeforeStep([tag_expr,] fn)`, `AfterStep([tag_expr,] fn)`, `BeforeAll(fn)`, `AfterAll(fn)`.
* World: `World` is a fresh table per scenario (customizable via `SetWorldConstructor(fn)`) with `World:attach(data, media_type)` and `World:log(text)`.

## Running checks and examples

```sh
lua spec/runner.lua
luacheck src spec bin/cucumber-lua examples
lua bin/cucumber-lua
make example
```
