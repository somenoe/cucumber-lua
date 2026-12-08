local cucumber = {
  fs = require("cucumber.fs"),
  gherkin = require("cucumber.gherkin"),
  dsl = require("cucumber.dsl"),
  runner = require("cucumber.runner"),
  formatter = require("cucumber.formatter"),
  cli = require("cucumber.cli")
}

cucumber.dsl.install_globals()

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
