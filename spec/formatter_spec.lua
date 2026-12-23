local dsl = require("cucumber.dsl")
local gherkin = require("cucumber.gherkin")
local runner = require("cucumber.runner")
local formatter = require("cucumber.formatter")

describe("Formatters", function()
  it("prints no-color results, failure detail, and undefined snippets", function()
    dsl.reset()
    dsl.install_globals()
    Given("fails", function()
      error("broken")
    end)
    local src = "Feature: Output\n Scenario: Broken\n  Given fails\n Scenario: Undefined\n  Then missing\n"
    local feature = assert(gherkin.parse(src, "output.feature"))
    local report = runner.run({ features = { feature } })
    local output = assert(formatter.format(report, { color = false }))
    assert(output:match("Feature: Output"))
    assert(output:match("broken"))
    assert(output:match("2 scenarios"))
    assert(output:match("1 failed"))
    assert(output:find('Then("^missing$"', 1, true))
    assert(not output:match("\27%["))
  end)

  it("dispatches pretty, progress, JSON, JUnit, rerun, and summary formatters", function()
    local report = {
      features = {
        {
          name = 'A & "B"',
          path = "a.feature",
          line = 1,
          tags = { "@fast" },
          scenarios = {
            {
              name = "case <one>",
              keyword = "Scenario",
              line = 2,
              path = "a.feature",
              status = "failed",
              duration = 0.01,
              rule = { name = "Rule & One", line = 3, tags = { "@rule" } },
              steps = {
                {
                  keyword = "Given",
                  text = "payload",
                  line = 4,
                  status = "passed",
                  duration = 0.001,
                  match_location = { file = "steps.lua", line = 8 },
                  output = { "logged line" },
                  embeddings = { { data = "abc", media_type = "text/plain" } },
                  argument = { type = "doc_string", content_type = "text/plain", value = "hello\nworld", line = 5 },
                },
                {
                  keyword = "Then",
                  text = "bad",
                  line = 6,
                  status = "failed",
                  error = 'bad & <xml> "value"',
                  argument = { type = "data_table", value = { { "key", "value" }, { "a", "b" } } },
                },
              },
            },
          },
        },
      },
      scenarios = {},
      counts = { scenarios = { failed = 1, undefined = 1, ambiguous = 1 }, steps = { passed = 1, failed = 1 } },
      snippets = { 'Given("missing")', 'Given("missing")' },
    }
    report.features[1].scenarios[2] = {
      name = "not implemented",
      keyword = "Scenario",
      line = 7,
      path = "a.feature",
      status = "undefined",
      steps = {},
    }
    report.features[1].scenarios[3] = {
      name = "ambiguous case",
      keyword = "Scenario",
      line = 8,
      path = "a.feature",
      status = "ambiguous",
      steps = {},
    }
    report.scenarios = report.features[1].scenarios
    report.hook_errors = { "suite failed" }
    report.errors = { "suite failed" }

    local pretty = assert(formatter.format(report, { color = false }))
    assert(pretty:match("Rule: Rule & One"))
    assert(pretty:match("logged line"))
    assert(pretty:match("cucumber%-lua a%.feature:2"))
    equal(select(2, pretty:gsub("Failing Scenarios:", "")), 1)

    local progress = assert(formatter.format(report, { format = "progress", color = false }))
    assert(progress:match("%.F"))
    assert(progress:match("bad & <xml>"))

    local encoded = assert(formatter.format(report, { format = "json" }))
    assert(encoded:match('"id":"a%-b"'))
    assert(encoded:match('"id":"a%-b;case%-one"'))
    assert(encoded:match('"embeddings":%['))
    assert(encoded:match('"output":%["logged line"%]'))
    assert(encoded:match('"duration":1000000'))

    local xml = assert(formatter.format(report, { format = "junit" }))
    assert(xml:match("<testsuites"))
    assert(xml:match("A &amp; &quot;B"))
    assert(xml:match('<skipped message="undefined"/>'))

    local rerun_out = assert(formatter.format(report, { format = "rerun" }))
    equal(rerun_out, "a.feature:2:8")
    local rerun_strict = assert(formatter.format(report, { format = "rerun", strict = true }))
    equal(rerun_strict, "a.feature:2:7:8")

    local summary_out = assert(formatter.format(report, { format = "summary" }))
    assert(summary_out:match("3 scenarios"))
    assert(summary_out:match("Failing Scenarios:"))

    local unknown, err = formatter.get("nope")
    equal(unknown, nil)
    assert(err)
    assert(err:match("unknown format"))
  end)

  it("writes formatter output to a file without default ANSI colors", function()
    local fs = require("cucumber.fs")
    local path = os.tmpname()
    local report = {
      features = { { name = "File", path = "file.feature", line = 1, scenarios = {} } },
      scenarios = {},
      counts = { scenarios = {}, steps = {} },
    }
    local output = assert(formatter.print(report, { out = path }))
    local contents = assert(fs.read_file(path))
    os.remove(path)
    equal(contents, output .. "\n")
    assert(not contents:match("\27%["))
  end)

  it("supports custom formatter registration, ANSI colors, strict JUnit, and empty-feature suite errors", function()
    formatter.register("custom_test", {
      format = function(report)
        return "custom:" .. tostring(#(report.scenarios or {}))
      end,
    })
    equal(formatter.format({ scenarios = { {} } }, { format = "custom_test" }), "custom:1")
    equal(pcall(formatter.register, "", { format = function() end }), false)
    equal(pcall(formatter.register, "bad", {}), false)

    local report = {
      features = {
        {
          name = "Suite",
          path = "s.feature",
          line = 1,
          scenarios = {
            {
              name = "Pending",
              keyword = "Scenario",
              line = 2,
              path = "s.feature",
              status = "pending",
              steps = { { keyword = "Given", text = "todo", line = 3, status = "pending", section = "background" } },
              logs = { "scenario log" },
            },
          },
        },
      },
      scenarios = {},
      counts = { scenarios = { pending = 1 }, steps = { pending = 1 } },
      seed = 99,
    }
    report.scenarios = report.features[1].scenarios

    local colored = assert(formatter.format(report, { color = true }))
    assert(colored:match("\27%["))
    assert(colored:match("Background:"))
    assert(colored:match("Pending Scenarios:"))
    assert(colored:match("Randomized with seed 99"))

    local junit_strict = assert(formatter.format(report, { format = "junit", strict = true }))
    assert(junit_strict:match("<failure "))

    local empty_err_report = {
      features = {},
      scenarios = {},
      counts = { scenarios = {}, steps = {} },
      hook_errors = { "BeforeAll exploded" },
    }
    local empty_json = assert(formatter.format(empty_err_report, { format = "json" }))
    assert(empty_json:match("BeforeAll exploded"))
    local empty_junit = assert(formatter.format(empty_err_report, { format = "junit" }))
    assert(empty_junit:match("<error "))
  end)
end)
