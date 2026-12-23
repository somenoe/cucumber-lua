local compat = require("cucumber.compat")
local cucumber = require("cucumber")
local DataTable = require("cucumber.data_table")
local status = require("cucumber.status")
local version = require("cucumber.version")

describe("Core foundation modules", function()
  it("exposes a consistent version from cucumber.version", function()
    equal(cucumber._VERSION, version._VERSION)
    assert(type(version._VERSION) == "string" and #version._VERSION > 0)
  end)

  it("handles compat.pack, compat.unpack, and compat.shell_ok across Lua versions", function()
    local packed = compat.pack("a", nil, "c")
    equal(packed.n, 3)
    local a, b, c = compat.unpack(packed, 1, packed.n)
    equal(a, "a")
    equal(b, nil)
    equal(c, "c")

    equal(compat.shell_ok(0), true)
    equal(compat.shell_ok(1), false)
    equal(compat.shell_ok(true, "exit", 0), true)
    equal(compat.shell_ok(nil, "exit", 2), false)
  end)

  it("evaluates status.is_failure and status.new_counts consistently", function()
    equal(status.is_failure("passed", false), false)
    equal(status.is_failure("failed", false), true)
    equal(status.is_failure("ambiguous", false), true)
    equal(status.is_failure("undefined", false), false)
    equal(status.is_failure("undefined", true), true)
    equal(status.is_failure("pending", true), true)

    local counts = status.new_counts()
    equal(counts.passed, 0)
    equal(counts.failed, 0)
    equal(counts.ambiguous, 0)
  end)

  it("supports DataTable:map_cells while preserving DataTable metatable", function()
    local dt = DataTable.new({ { "k", "v" }, { "a", "1" } })
    local mapped = dt:map_cells(function(cell)
      return cell:upper()
    end)
    equal(mapped[1][1], "K")
    equal(mapped:hashes()[1].K, "A")
  end)

  it("supports isolated Registry instances and runner.run on_event", function()
    local dsl = require("cucumber.dsl")
    local gherkin = require("cucumber.gherkin")
    local runner = require("cucumber.runner")

    local reg = dsl.new_registry()
    reg:register_step("Given", "^a local step$", function()
      World.ok = true
    end)

    local feature = gherkin.parse(
      [[
Feature: Isolated
  Scenario: Run with custom registry
    Given a local step
]],
      "isolated.feature"
    )

    local events = {}
    local report = runner.run({
      features = { feature },
      registry = reg,
      on_event = function(name)
        events[#events + 1] = name
      end,
    })

    equal(report.success, true)
    equal(report.counts.scenarios.passed, 1)
    equal(events[1], "run_started")
    equal(events[#events], "run_finished")
  end)

  it("keeps rockspec build.modules in sync with src/", function()
    local fs = require("cucumber.fs")
    local rockspec_text = assert(fs.read_file("cucumber-lua-" .. version._VERSION .. "-1.rockspec"))
    local files = assert(fs.find_files("src", ".lua"))
    for _, file in ipairs(files) do
      local norm = assert(fs.normalize(file))
      assert(rockspec_text:find(norm, 1, true), "missing module in rockspec: " .. norm)
    end
  end)
end)
