local cucumber = {
  _VERSION = "0.0-3",
  fs = require("cucumber.fs"),
  i18n = require("cucumber.i18n"),
  gherkin = require("cucumber.gherkin"),
  tag_expression = require("cucumber.tag_expression"),
  expression = require("cucumber.expression"),
  dsl = require("cucumber.dsl"),
  runner = require("cucumber.runner"),
  formatter = require("cucumber.formatter"),
  cli = require("cucumber.cli"),
}

cucumber.install_globals = cucumber.dsl.install_globals

function cucumber.parse(text, path)
  return cucumber.gherkin.parse(text, path)
end

function cucumber.run(options)
  return cucumber.runner.run(options or {})
end

function cucumber.reset()
  return cucumber.dsl.reset()
end

return cucumber
