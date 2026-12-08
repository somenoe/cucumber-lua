spec :
	lua spec/runner.lua

cuke :
	luarocks install cucumber-lua-0.0-3.rockspec
	bundle exec cucumber

install :
	luarocks install luafilesystem
	luarocks install luasocket
	luarocks install dkjson

.PHONY: spec install
