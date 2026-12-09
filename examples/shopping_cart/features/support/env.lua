local Cart = require("cart")

SetWorldConstructor(function()
  return {
    cart = Cart.new(),
    audit_events = {},
  }
end)

ParameterType({
  name = "money",
  regexp = "%$?%d+%.?%d*",
  transformer = function(raw)
    local num = raw:gsub("^%$", "")
    return tonumber(num)
  end,
})

BeforeAll(function()
  -- Suite-level setup hook
end)

AfterAll(function()
  -- Suite-level teardown hook
end)

Around("@audited", function(world, block, scenario)
  world.audit_events[#world.audit_events + 1] = "start:" .. scenario.name
  block()
  world.audit_events[#world.audit_events + 1] = "end:" .. scenario.name
end)

Before("@vip", function(world)
  world.cart.vip = true
  world.cart:apply_discount(10)
end)

BeforeStep(function(world, step)
  world.last_step = step.text
end)

AfterStep(function(world, _, result)
  world.last_status = result.status
end)

After(function(world, scenario)
  if scenario.passed then
    world:log("Completed: " .. scenario.name)
  end
end)
