spec:
	lua spec/runner.lua

lint:
	luacheck src spec bin/cucumber-lua examples

cuke features:
	lua bin/cucumber-lua

example:
	lua -e 'package.path = "examples/calculator/?.lua;" .. package.path' bin/cucumber-lua -r examples/calculator/features/step_definitions examples/calculator/features/addition.feature
	lua -e 'package.path = "examples/shopping_cart/?.lua;" .. package.path' bin/cucumber-lua --strict examples/shopping_cart/features

install:
	luarocks install luafilesystem

.PHONY: spec lint cuke features example install
