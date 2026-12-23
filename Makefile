.PHONY: help test lint format cucumber example install ci ci-all


test:
	lua spec/runner.lua

lint:
	luacheck src spec bin/cucumber-lua examples

format:
	stylua src spec examples features bin/cucumber-lua

cucumber features:
	lua bin/cucumber-lua

example:
	lua -e 'package.path = "examples/calculator/?.lua;" .. package.path' bin/cucumber-lua -r examples/calculator/features/step_definitions examples/calculator/features/addition.feature
	lua -e 'package.path = "examples/shopping_cart/?.lua;" .. package.path' bin/cucumber-lua --strict examples/shopping_cart/features
install:
	luarocks install luafilesystem
	luarocks install luacheck

ci:
	act -j test --matrix lua:5.4 -P ubuntu-slim=catthehacker/ubuntu:act-latest

ci-all:
	act -j test -P ubuntu-slim=catthehacker/ubuntu:act-latest

.PHONY: test lint format cucumber features example install ci ci-all
