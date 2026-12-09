std = "lua51+lua52+lua53+lua54+luajit"
max_line_length = 120
unused_args = false
exclude_files = {"spec/support/inspect.lua"}

local DSL_GLOBALS = {
  "Given", "When", "Then", "And", "But",
  "Before", "After", "BeforeAll", "AfterAll",
  "BeforeStep", "AfterStep", "Around", "Pending", "World",
  "ParameterType", "DefineStep", "SetWorldConstructor",
}

local SPEC_GLOBALS = {"describe", "it", "equal", "fail"}
for _, name in ipairs(DSL_GLOBALS) do
  SPEC_GLOBALS[#SPEC_GLOBALS + 1] = name
end

files["spec/**"] = {globals = SPEC_GLOBALS}
files["features/step_definitions/**"] = {globals = DSL_GLOBALS}
files["examples/**"] = {globals = DSL_GLOBALS}