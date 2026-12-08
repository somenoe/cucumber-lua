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
      transformer = function(v) return v:upper() end,
    })
    local expr = expression.compile("a {color} ball", types)
    local caps = expr.match("a red ball")
    assert(caps ~= nil)
    equal(caps[1], "RED")
  end)
end)
