package = "cucumber-lua"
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
    ["cucumber.version"] = "src/cucumber/version.lua",
    ["cucumber.compat"] = "src/cucumber/compat.lua",
    ["cucumber.status"] = "src/cucumber/status.lua",
    ["cucumber.data_table"] = "src/cucumber/data_table.lua",
    ["cucumber.fs"] = "src/cucumber/fs.lua",
    ["cucumber.i18n"] = "src/cucumber/i18n.lua",
    ["cucumber.gherkin"] = "src/cucumber/gherkin.lua",
    ["cucumber.tag_expression"] = "src/cucumber/tag_expression.lua",
    ["cucumber.expression"] = "src/cucumber/expression.lua",
    ["cucumber.dsl"] = "src/cucumber/dsl.lua",
    ["cucumber.compiler"] = "src/cucumber/compiler.lua",
    ["cucumber.loader"] = "src/cucumber/loader.lua",
    ["cucumber.runner"] = "src/cucumber/runner.lua",
    ["cucumber.formatter"] = "src/cucumber/formatter.lua",
    ["cucumber.formatters.common"] = "src/cucumber/formatters/common.lua",
    ["cucumber.formatters.pretty"] = "src/cucumber/formatters/pretty.lua",
    ["cucumber.formatters.progress"] = "src/cucumber/formatters/progress.lua",
    ["cucumber.formatters.json"] = "src/cucumber/formatters/json.lua",
    ["cucumber.formatters.junit"] = "src/cucumber/formatters/junit.lua",
    ["cucumber.formatters.rerun"] = "src/cucumber/formatters/rerun.lua",
    ["cucumber.formatters.summary"] = "src/cucumber/formatters/summary.lua",
    ["cucumber.cli"] = "src/cucumber/cli.lua",
    ["cucumber.cli.args"] = "src/cucumber/cli/args.lua"
  },
  install = {
    bin = { "bin/cucumber-lua" }
  }
}
