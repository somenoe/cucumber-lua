# Cucumber-Lua

Cucumber-Lua runs Gherkin `.feature` files with Lua step definitions. This repository is a fork of [cucumber/cucumber-lua](https://github.com/cucumber/cucumber-lua). The runner is written entirely in Lua and needs neither Ruby nor a wire protocol server.

## Quick start

You need Lua 5.1 through 5.4 or LuaJIT. Install with LuaRocks:

```sh
luarocks install somenoe/cucumber-lua
```

Run `cucumber-lua` from your project root. It reads the `features/` directory by default. Use `cucumber-lua --help` for options.

## Examples and development

- See the [calculator example](examples/calculator) for a feature file and its Lua step definitions.
- See the [Makefile](Makefile) for development targets.
