local dsl = require("cucumber.dsl")
local gherkin = require("cucumber.gherkin")
local runner = require("cucumber.runner")
local formatter = require("cucumber.formatter")

describe("Pretty formatter", function()
  it("prints no-color results, failure detail, and undefined snippets", function()
    dsl.reset()
    dsl.install_globals()
    Given("fails", function() error("broken") end)
    local feature = assert(gherkin.parse("Feature: Output\n Scenario: Broken\n  Given fails\n Scenario: Undefined\n  Then missing\n", "output.feature"))
    local report = runner.run({features = {feature}})
    local output = formatter.format(report, {color = false})
    assert(output:match("Feature: Output"))
    assert(output:match("broken"))
    assert(output:match("2 scenarios"))
    assert(output:match("1 failed"))
    assert(output:find('Then("^missing$"', 1, true))
    assert(not output:match("\27%["))
  end)

  it("dispatches pretty, progress, JSON, and JUnit formatters", function()
    local report = {
      features = {{name='A & "B"', path="a.feature", line=1, tags={"@fast"}, scenarios={{
        name="case <one>", keyword="Scenario", line=2, path="a.feature", status="failed", duration=0.01,
        rule={name="Rule & One", line=3, tags={"@rule"}},
        steps={
          {keyword="Given", text="payload", line=4, status="passed", duration=0.001, match_location={file="steps.lua", line=8}, argument={type="doc_string", content_type="text/plain", value="hello\nworld", line=5}},
          {keyword="Then", text="bad", line=6, status="failed", error='bad & <xml> "value"', argument={type="data_table", value={{"key", "value"}, {"a", "b"}}}},
        },
      }}}},
      scenarios={}, counts={scenarios={failed=1}, steps={passed=1, failed=1}}, snippets={"Given(\"missing\")", "Given(\"missing\")"},
    }
    report.scenarios = report.features[1].scenarios
    local skipped = {name="not implemented", keyword="Scenario", line=7, path="a.feature", status="undefined", steps={}}
    local ambig = {name="ambiguous case", keyword="Scenario", line=8, path="a.feature", status="ambiguous", steps={}}
    report.features[1].scenarios[2] = skipped
    report.features[1].scenarios[3] = ambig
    report.scenarios = report.features[1].scenarios
    report.hook_errors = {"suite failed"}
    report.errors = {"suite failed"}
    local pretty = formatter.format(report, {color=false})
    assert(pretty:match("Rule: Rule & One"))
    assert(pretty:match("bad & <xml>"))
    assert(pretty:match("cucumber%-lua a%.feature:2"))
    equal(select(2, pretty:gsub("Failing Scenarios:", "")), 1)
    equal(select(2, pretty:gsub('Given%("missing"%)', "")), 1)
    local progress = formatter.format(report, {format="progress", color=false})
    assert(progress:match("%.F"))
    assert(progress:match("bad & <xml>"))
    equal(select(2, progress:gsub("Failing Scenarios:", "")), 1)
    equal(select(2, progress:gsub("suite failed", "")), 1)
    local encoded = assert(formatter.format(report, {format="json"}))
    assert(encoded:match('"id":"a%-b"'))
    assert(encoded:match('"keyword":"Feature"'))
    assert(encoded:find(string.char(92) .. string.char(34), 1, true))
    assert(encoded:match('"duration":1000000'))
    assert(encoded:find([["value":"hello\nworld"]], 1, true))
    assert(encoded:match('"location":"steps.lua:8"'))
    assert(encoded:match('"rows":%[%{"cells":%["key","value"%]'))
    local empty_hook_json = assert(formatter.format({features={}, hook_errors={"boom"}}, {format="json"}))
    assert(empty_hook_json:match('"error_message":"boom"'))
    local xml = formatter.format(report, {format="junit"})
    assert(xml:match("<testsuites"))
    assert(xml:match("A &amp; &quot;B"))
    assert(xml:match("bad &amp; &lt;xml&gt; &quot;value&quot;"))
    assert(xml:match("<failure"))
    assert(xml:match('<skipped message="undefined"/>'))
    local strict_xml = formatter.format(report, {format="junit", strict=true})
    assert(strict_xml:match("<failure"))
    assert(not strict_xml:match('<skipped message="undefined"/>'))
    local unknown, err = formatter.get("nope")
    equal(unknown, nil)
    assert(err:match("unknown format"))
  end)

  it("writes formatter output to a file without default ANSI colors", function()
    local fs = require("cucumber.fs")
    local path = os.tmpname()
    local report = {features={{name="File", path="file.feature", line=1, scenarios={}}}, scenarios={}, counts={scenarios={}, steps={}}}
    local output = assert(formatter.print(report, {out=path}))
    local contents = assert(fs.read_file(path))
    os.remove(path)
    equal(contents, output .. "\n")
    assert(not contents:match("\27%["))
  end)
end)
