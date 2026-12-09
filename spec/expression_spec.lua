local expression = require("cucumber.expression")

describe("Cucumber expressions", function()
  it("matches built-in int, float, word, string, and anonymous parameters", function()
    local types = expression.new_registry()
    local expr = expression.compile("I have {int} {word} costing {float} named {string}", types)
    local caps = expr.match('I have -4 apples costing 3.50 named "honey crisp"')
    assert(caps ~= nil)
    equal(caps[1], -4)
    equal(caps[2], "apples")
    equal(caps[3], 3.5)
    equal(caps[4], "honey crisp")

    local single = expression.compile("say {string}", types)
    local scaps = single.match("say 'it\\'s ok'")
    assert(scaps ~= nil)
    equal(scaps[1], "it's ok")

    local anon = expression.compile("value is {}", types)
    local acaps = anon.match("value is hello world")
    assert(acaps ~= nil)
    equal(acaps[1], "hello world")
  end)

  it("supports optional text, alternative text, and escaping", function()
    local types = expression.new_registry()
    local expr = expression.compile("I have {int} cucumber(s) in my belly/stomach", types)
    equal(expr.match("I have 1 cucumber in my belly")[1], 1)
    equal(expr.match("I have 5 cucumbers in my stomach")[1], 5)
    equal(expr.match("I have 2 cucumbers in my pocket"), nil)

    local escaped = expression.compile("literal \\{int\\} is {int}", types)
    equal(escaped.match("literal {int} is 7")[1], 7)
  end)

  it("supports custom ParameterType definitions", function()
    local types = expression.new_registry()
    expression.register_type(types, {
      name = "color",
      regexp = "[a-z]+",
      transformer = function(v)
        return v:upper()
      end,
    })
    local expr = expression.compile("a {color} ball", types)
    local caps = expr.match("a red ball")
    assert(caps ~= nil)
    equal(caps[1], "RED")
  end)

  it("distinguishes Cucumber Expressions from Lua patterns and handles edge cases", function()
    equal(expression.is_cucumber_expression("^anchored$"), false)
    equal(expression.is_cucumber_expression("has %d+ items"), false)
    equal(expression.is_cucumber_expression("literal \\{int\\}"), false)
    equal(expression.is_cucumber_expression("plain text"), false)
    equal(expression.is_cucumber_expression("has {int} items"), true)
    equal(expression.is_cucumber_expression("has {} item"), true)

    local types = expression.new_registry()
    local fexpr = expression.compile("val {float}", types)
    equal(fexpr.match("val -.5")[1], -0.5)
    equal(fexpr.match("val 42")[1], 42)

    local sexpr = expression.compile("say {string}", types)
    equal(sexpr.match('say ""')[1], "")
    equal(sexpr.match('say "unclosed'), nil)

    local multi_anon = expression.compile("{} and {}", types)
    local mcaps = multi_anon.match("left side and right side")
    assert(mcaps ~= nil)
    equal(mcaps[1], "left side")
    equal(mcaps[2], "right side")

    local alts = expression.compile("pick red/green/blue", types)
    assert(alts.match("pick green") ~= nil)
    equal(alts.match("pick yellow"), nil)

    expression.register_type(types, { name = "code", pattern = "[A-Z]+" })
    local id_expr = expression.compile("code {code}", types)
    equal(id_expr.match("code ABC")[1], "ABC")

    equal(pcall(expression.compile, "unclosed {int", types), false)
    equal(pcall(expression.compile, "unclosed (opt", types), false)
    equal(pcall(expression.compile, "unknown {nope}", types), false)
  end)
end)
