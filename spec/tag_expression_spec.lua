local tag_expression = require("cucumber.tag_expression")

describe("Tag expressions", function()
  it("evaluates and, or, not, and parentheses", function()
    equal(tag_expression.match("@a and @b", { "@a", "@b" }), true)
    equal(tag_expression.match("@a and not @b", { "@a" }), true)
    equal(tag_expression.match("@a and not @b", { "@a", "@b" }), false)
    equal(tag_expression.match("(@a or @b) and not @c", { "@b" }), true)
    equal(tag_expression.match("(@a or @b) and not @c", { "@b", "@c" }), false)
    equal(tag_expression.match("", { "@a" }), true)
    equal(tag_expression.match(nil, {}), true)
  end)

  it("rejects invalid tag expressions and non-@ tokens", function()
    local ok1, err1 = pcall(tag_expression.parse, "@a and foo")
    equal(ok1, false)
    assert(err1:match("invalid tag token"))

    local ok2, err2 = pcall(tag_expression.parse, "(@a or @b")
    equal(ok2, false)
    assert(err2:match("unclosed parenthesis"))

    local ok3 = pcall(tag_expression.parse, "@a @b")
    equal(ok3, false)

    local ok4 = pcall(tag_expression.parse, "()")
    equal(ok4, false)
  end)
end)
