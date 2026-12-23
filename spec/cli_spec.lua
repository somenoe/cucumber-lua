local cli = require("cucumber.cli")

describe("Command-line options", function()
  it("parses repeatable require paths, tags, color, order, retry, and strict flags", function()
    local opts = assert(cli.parse_args({
      "--require",
      "features/support",
      "-r",
      "extra",
      "--tags",
      "@smoke and not @slow",
      "--order",
      "random:123",
      "--retry",
      "2",
      "--no-color",
      "--strict",
      "sample.feature:8:14",
    }))
    equal(#opts.requires, 2)
    equal(opts.requires[1], "features/support")
    equal(opts.tags, "@smoke and not @slow")
    equal(opts.order, "random:123")
    equal(opts.retry, 2)
    equal(opts.color, false)
    equal(opts.strict, true)
    equal(opts.paths[1], "sample.feature:8:14")
  end)

  it("handles help, version, and missing/invalid option values", function()
    equal(cli.parse_args({ "--help" }).help, true)
    equal(cli.parse_args({ "--version" }).version, true)
    local opts, err = cli.parse_args({ "--tags" })
    equal(opts, nil)
    assert(err)
    assert(err:match("missing value"))

    local bad_retry, rerr = cli.parse_args({ "--retry", "-1" })
    equal(bad_retry, nil)
    assert(rerr)
    assert(rerr:match("missing value") or rerr:match("invalid retry"))
  end)

  it("parses multiple formatters, format:out syntax, dry-run, fail-fast, and repeatable name options", function()
    local opts = assert(cli.parse_args({
      "-f",
      "progress",
      "--format=json:report.json",
      "-n",
      "^-dash",
      "--name=two",
      "--dry-run",
      "--fail-fast",
    }))
    equal(#opts.formats, 2)
    equal(opts.formats[1].format, "progress")
    equal(opts.formats[2].format, "json")
    equal(opts.formats[2].out, "report.json")
    equal(opts.name[1], "^-dash")
    equal(opts.name[2], "two")
    equal(opts.dry_run, true)
    equal(opts.fail_fast, true)

    local invalid, err = cli.parse_args({ "--format=" })
    equal(invalid, nil)
    assert(err)
    assert(err:match("missing value"))
  end)

  it("writes JSON, JUnit, and rerun through the CLI and supports multi-line selectors and @argfiles", function()
    local fs = require("cucumber.fs")
    local base = "spec/cli-output-" .. tostring(os.time())
    local feature = base .. ".feature"
    local feature2 = base .. "-2.feature"
    local json_path = base .. ".json"
    local junit_path = base .. ".xml"
    local rerun_path = base .. ".rerun"
    local ok, err = pcall(function()
      local feature_body = "Feature: CLI output\nScenario: First\n Then missing\n"
        .. "Scenario: Second\n Then missing\nScenario: Third\n Then missing\n"
      assert(fs.write_file(feature, feature_body))
      assert(fs.write_file(feature2, "Feature: Second file\nScenario: Other\n Then missing\n"))

      -- Multi-line selector :2:6
      equal(cli.main({ "--format", "json:" .. json_path, feature .. ":2:6" }), 0)
      local multi = assert(fs.read_file(json_path))
      assert(multi:match('"name":"First"'))
      assert(not multi:match('"name":"Second"'))
      assert(multi:match('"name":"Third"'))

      -- Rerun formatter + @argfile
      equal(cli.main({ "--strict", "--format", "rerun:" .. rerun_path, feature }), 1)
      local rerun_txt = assert(fs.read_file(rerun_path))
      assert(rerun_txt:match(":2:4:6"))
      equal(cli.main({ "--format", "json:" .. json_path, "@" .. rerun_path }), 0)

      -- JUnit + error cases
      equal(cli.main({ "--format=junit", "--out=" .. junit_path, feature }), 0)
      local xml = assert(fs.read_file(junit_path))
      assert(xml:match("<testsuites"))
      assert(xml:match('<skipped message="undefined"/>'))
      equal(cli.main({ "--format=json", "--out", base .. ".missing/out.json", feature }), 1)
      equal(cli.main({ "--format", "invalid" }), 1)
    end)
    os.remove(feature)
    os.remove(feature2)
    os.remove(json_path)
    os.remove(junit_path)
    os.remove(rerun_path)
    if not ok then
      error(err, 0)
    end
  end)

  it("handles -- separator, unknown options, and CLI flags end-to-end", function()
    local opts = assert(cli.parse_args({ "--", "-weird.feature" }))
    equal(opts.paths[1], "-weird.feature")

    local bad_opt, err = cli.parse_args({ "--bogus" })
    equal(bad_opt, nil)
    assert(err)
    assert(err:match("unknown option"))

    local bad_eq, err2 = cli.parse_args({ "--bogus=1" })
    equal(bad_eq, nil)
    assert(err2)
    assert(err2:match("unknown option"))

    equal(cli.main({ "--help" }), 0)
    equal(cli.main({ "--version" }), 0)
    equal(cli.main({ "--dry-run", "--no-color", "-f", "summary", "features/cucumber_lua.feature" }), 0)
    equal(cli.main({ "--strict", "-n", "Report a pending step", "features/cucumber_lua.feature" }), 1)
  end)

  it("preserves caller DSL state across CLI success and errors", function()
    local dsl = require("cucumber.dsl")
    local formatter = require("cucumber.formatter")
    local ok, err = pcall(function()
      dsl.with_isolated_globals(function()
        local pre_install_given = _G.Given
        local pre_install_world = _G.World
        dsl.install_globals()
        local caller_registry = dsl.registry()
        caller_registry:register_step("Given", "caller step", function() end)
        local given_sentinel = function() end
        local world_sentinel = { caller = true }
        _G.Given = given_sentinel
        _G.World = world_sentinel

        local action_ok, action_err = pcall(function()
          local function assert_caller_state()
            equal(_G.Given, given_sentinel)
            equal(_G.World, world_sentinel)
            equal(dsl.registry(), caller_registry)
            equal(dsl._registry, caller_registry)
            equal(caller_registry:resolve({ text = "caller step" }), "matched")
          end

          equal(cli.main({ "--dry-run", "-n", "Run passing steps", "features/cucumber_lua.feature" }), 0)
          assert_caller_state()
          equal(cli.main({ "--dry-run", "missing-cli-feature.feature" }), 1)
          assert_caller_state()

          local callback_error = {}
          formatter.register("caller-throwing-formatter-unique", {
            format = function()
              error(callback_error, 0)
            end,
          })
          local thrown, thrown_error = pcall(cli.main, {
            "--format",
            "caller-throwing-formatter-unique",
            "--dry-run",
            "-n",
            "Run passing steps",
            "features/cucumber_lua.feature",
          })
          equal(thrown, false)
          equal(thrown_error, callback_error)
          assert_caller_state()
        end)
        dsl.uninstall_globals()
        if not action_ok then
          error(action_err, 0)
        end
        equal(_G.Given, pre_install_given)
        equal(_G.World, pre_install_world)
      end)
    end)
    if not ok then
      error(err, 0)
    end
  end)
end)
