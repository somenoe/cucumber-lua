.DEFAULT_GOAL := help

LUA ?= lua
STYLUA ?= stylua
LUACHECK ?= luacheck
LUA_LS ?= lua-language-server

.PHONY: help check typecheck test lint format cucumber example install ci ci-all

## List available targets
help:
	@printf 'Usage: make [target]\n\nTargets:\n'
	@$(list_targets)

define list_targets
awk \
	'/^##[[:space:]]+/ { sub(/^##[[:space:]]+/, ""); doc = $$0; next } \
	doc != "" && /^[[:alnum:]_][^:]*:/ { \
		sub(/:.*/, ""); printf "  %-12s  %s\n", $$0, doc \
	} \
	{ doc = "" }' "$(firstword $(MAKEFILE_LIST))"
endef


## Check formatting, types, lint, specs, features, and examples
check:
	$(STYLUA) --check src spec examples features bin/cucumber-lua
	+$(MAKE) typecheck lint test cucumber example

## Type-check source, specs, features, and examples
typecheck:
	@mkdir -p tmp/luals-log
	$(LUA_LS) --check . --checklevel=Warning --logpath=tmp/luals-log

## Run the Lua spec suite
test:
	$(LUA) spec/runner.lua

## Lint source, specs, CLI, and examples
lint:
	$(LUACHECK) src spec bin/cucumber-lua examples

## Format Lua source, specs, examples, and features
format:
	$(STYLUA) src spec examples features bin/cucumber-lua

## Run the Cucumber feature suite
cucumber:
	$(LUA) bin/cucumber-lua

## Run the example feature suites
example:
	$(LUA) -e 'package.path = "examples/calculator/?.lua;" .. package.path' bin/cucumber-lua -r examples/calculator/features/step_definitions examples/calculator/features/addition.feature
	$(LUA) -e 'package.path = "examples/shopping_cart/?.lua;" .. package.path' bin/cucumber-lua --strict examples/shopping_cart/features
## Install Lua development dependencies
install:
	luarocks install luafilesystem
	luarocks install luacheck

## Run the Lua 5.4 CI test job with act
ci:
	act -j test --matrix lua:5.4 -P ubuntu-slim=catthehacker/ubuntu:act-latest

## Run all CI Lua version jobs with act
ci-all:
	act -j test -P ubuntu-slim=catthehacker/ubuntu:act-latest
