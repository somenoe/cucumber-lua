local dsl = require("cucumber.dsl")

describe("Step and hook DSL", function()
  it("matches Lua-pattern captures and Cucumber Expressions", function()
    dsl.reset()
    dsl.install_globals()
    local received, arg_count
    Given("item (%w+) costs (%d+)", function(...)
      arg_count = select("#", ...)
      received = { ... }
    end)
    local state, match = dsl.resolve({ text = "item tea costs 12" })
    equal(state, "matched")
    assert(match)
    equal(match.captures[1], "tea")
    equal(match.captures[2], "12")
    dsl.invoke(match)
    equal(arg_count, 2)
    equal(received[1], "tea")
    equal(received[2], "12")

    local expr_args
    When("I buy {int} {word} for {float}", function(n, item, price)
      expr_args = { n, item, price }
    end)
    local estate, ematch = dsl.resolve({ text = "I buy 3 apples for 4.25" })
    equal(estate, "matched")
    dsl.invoke(ematch)
    equal(expr_args[1], 3)
    equal(expr_args[2], "apples")
    equal(expr_args[3], 4.25)
  end)

  it("detects undefined and ambiguous steps and creates argument-aware snippets", function()
    dsl.reset()
    dsl.install_globals()
    equal(dsl.resolve({ text = "nothing" }), "undefined")
    Given("same", function() end)
    Then("same", function() end)
    local state, matches = dsl.resolve({ text = "same" })
    equal(state, "ambiguous")
    equal(#matches, 2)

    local snippet = dsl.snippet({ keyword = "And", text = "a phrase" })
    assert(snippet:match("Given%("))
    assert(snippet:match("Pending%("))

    local dt_snippet = dsl.snippet({
      keyword = "Given",
      text = "a table",
      argument = { type = "data_table" },
    })
    assert(dt_snippet:match("function%(data_table%)"))

    local ds_snippet = dsl.snippet({
      keyword = "Given",
      text = "a doc",
      argument = { type = "doc_string" },
    })
    assert(ds_snippet:match("function%(doc_string%)"))
  end)

  it("registers and resets suite, step, Around hooks, ParameterType, and World constructor", function()
    dsl.reset()
    dsl.install_globals()
    local fn = function() end
    BeforeAll(fn)
    AfterAll(fn)
    BeforeStep("@fast", fn)
    AfterStep(fn)
    Around("@wrap", fn)
    SetWorldConstructor(function()
      return { custom = true }
    end)
    ParameterType({
      name = "hex",
      regexp = "[0-9a-f]+",
      transformer = function(v)
        return v
      end,
    })
    DefineStep("color is {hex}", fn)

    local registry = dsl.registry()
    equal(registry.before_all[1].fn, fn)
    equal(registry.after_all[1].fn, fn)
    equal(registry.before_step[1].tag_expr, "@fast")
    equal(registry.after_step[1].fn, fn)
    equal(registry.around[1].tag_expr, "@wrap")
    assert(type(registry.world_constructor) == "function")
    equal(dsl.resolve({ text = "color is ff00aa" }), "matched")

    dsl.reset()
    equal(#dsl.registry().before_all, 0)
    equal(#dsl.registry().after_all, 0)
    equal(#dsl.registry().before_step, 0)
    equal(#dsl.registry().after_step, 0)
    equal(#dsl.registry().around, 0)
    equal(dsl.registry().world_constructor, nil)
  end)

  it("raises a structured pending sentinel", function()
    dsl.reset()
    local ok, err = pcall(dsl.Pending, "later")
    equal(ok, false)
    equal(dsl.is_pending(err), true)
    ---@cast err { message: string }
    equal(err.message, "later")
  end)

  it("installs and uninstalls DSL globals cleanly", function()
    dsl.uninstall_globals()
    local sentinel = function() end
    _G.Given = sentinel
    dsl.install_globals()
    assert(_G.Given ~= sentinel)
    assert(type(_G.World) == "table")
    dsl.uninstall_globals()
    equal(_G.Given, sentinel)
    _G.Given = nil
  end)
end)
