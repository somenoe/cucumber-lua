spec:
	lua spec/runner.lua

cuke features:
	lua bin/cucumber-lua

example:
	lua -e 'package.path = "examples/calculator/?.lua;" .. package.path' bin/cucumber-lua -r examples/calculator/features/step_definitions examples/calculator/features/addition.feature

install:
	luarocks install luafilesystem

.PHONY: spec cuke features example install
