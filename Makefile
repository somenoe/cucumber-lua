.DEFAULT_GOAL := help

LUA ?= lua
LUAC ?= luac
STYLUA ?= stylua
LUACHECK ?= luacheck
LUA_LS ?= lua-language-server
LUA_LS_THREADS ?= $(shell cores=$$(nproc); echo $$((cores / 2 + (cores == 1))))

.PHONY: help check typecheck compile test test-unit test-e2e test-examples lint format rockspec install ci ci-all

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


## Format and check types, compile, and lint
check: format
	+@$(MAKE) --no-print-directory typecheck compile lint

## Type-check source, specs, features, and examples
typecheck:
	@mkdir -p tmp/luals-log
	@$(LUA_LS) --check . --checklevel=Warning --logpath=tmp/luals-log --num_threads=$(LUA_LS_THREADS)

## Compile-check Lua files for syntax errors
compile:
	@$(LUAC) -p $(shell find src spec examples features -type f -name '*.lua') bin/cucumber-lua


## List available test targets
test:
	@printf 'Available test targets:\n'
	@printf '  test-unit      Lua spec suite\n'
	@printf '  test-e2e       Project Cucumber feature suite\n'
	@printf '  test-examples  Example feature suites\n'

## Run the Lua spec suite
test-unit:
	$(LUA) spec/runner.lua

## Lint source, specs, CLI, and examples
lint:
	@$(LUACHECK) --quiet src spec bin/cucumber-lua examples

## Format Lua source, specs, examples, and features
format:
	@$(STYLUA) src spec examples features bin/cucumber-lua

## Run the project Cucumber feature suite
test-e2e:
	$(LUA) bin/cucumber-lua

## Run the example feature suites
test-examples:
	$(LUA) -e 'package.path = "examples/calculator/?.lua;" .. package.path' bin/cucumber-lua -r examples/calculator/features/step_definitions examples/calculator/features/addition.feature
	$(LUA) -e 'package.path = "examples/shopping_cart/?.lua;" .. package.path' bin/cucumber-lua --strict examples/shopping_cart/features

## Generate the LuaRocks rockspec and print its filename
rockspec:
	@set -e; version=$$($(LUA) -e 'io.write(dofile("src/cucumber/version.lua")._VERSION)'); \
	file="cucumber-lua-$$version-1.rockspec"; \
	sed "s/@VERSION@/$$version/g" cucumber-lua.rockspec.in > "$$file"; \
	printf '%s\n' "$$file"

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
