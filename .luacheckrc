std = "lua51+lua52+lua53+lua54+luajit"
max_line_length = 120
unused_args = false
exclude_files = {"spec/inspect.lua"}

files["spec/**"] = {
  globals = {
    "describe", "it", "equal", "fail",
    "Given", "When", "Then", "And", "But",
    "Before", "After", "BeforeAll", "AfterAll",
    "BeforeStep", "AfterStep", "Around", "Pending", "World",
    "ParameterType", "DefineStep", "SetWorldConstructor"
  }
}

files["features/step_definitions/**"] = {
  globals = {
    "Given", "When", "Then", "And", "But",
    "Before", "After", "BeforeAll", "AfterAll",
    "BeforeStep", "AfterStep", "Around", "Pending", "World",
    "ParameterType", "DefineStep", "SetWorldConstructor"
  }
}

files["examples/**"] = {
  globals = {
    "Given", "When", "Then", "And", "But",
    "Before", "After", "BeforeAll", "AfterAll",
    "BeforeStep", "AfterStep", "Around", "Pending", "World",
    "ParameterType", "DefineStep", "SetWorldConstructor"
  }
}
