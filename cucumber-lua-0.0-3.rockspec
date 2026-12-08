package = "Cucumber-Lua"
version = "0.0-3"
source = {
  url = "git+https://github.com/cucumber/cucumber-lua.git"
}
description = {
  summary = "A standalone pure-Lua Cucumber runner",
  detailed = [[
    A Lua command-line runner for Gherkin feature files and Lua step definitions.
    No Ruby runtime or wire protocol dependencies are required.
  ]],
  homepage = "http://github.com/cucumber/cucumber-lua",
  maintainer = "Josh Chisholm, Featurist <josh@featurist.co.uk>",
  license = "MIT"
}
dependencies = {
  "lua >= 5.1"
}
build = {
  type = "builtin",
  modules = {
    cucumber = "src/cucumber.lua",
    ["cucumber.fs"] = "src/cucumber/fs.lua",
    ["cucumber.gherkin"] = "src/cucumber/gherkin.lua",
    ["cucumber.dsl"] = "src/cucumber/dsl.lua",
    ["cucumber.runner"] = "src/cucumber/runner.lua",
    ["cucumber.formatter"] = "src/cucumber/formatter.lua",
    ["cucumber.formatters.pretty"] = "src/cucumber/formatters/pretty.lua",
    ["cucumber.formatters.progress"] = "src/cucumber/formatters/progress.lua",
    ["cucumber.formatters.json"] = "src/cucumber/formatters/json.lua",
    ["cucumber.formatters.junit"] = "src/cucumber/formatters/junit.lua",
    ["cucumber.cli"] = "src/cucumber/cli.lua"
  },
  install = {
    bin = { "bin/cucumber-lua" }
  }
}
