Given("an empty shopping cart", function()
  assert(World.cart:item_count() == 0)
end)

Given("the store catalog is open", function()
  World.catalog_open = true
end)

Given("loyalty pricing is enabled", function()
  World.loyalty = true
end)

When("I add {int} {word}(s) priced at {money} to my cart/basket", function(qty, item, price)
  World.cart:add_item(item, qty, price)
end)

When("I add the following items:", function(data_table)
  for _, row in ipairs(data_table:hashes()) do
    World.cart:add_item(row.item, tonumber(row.qty), tonumber(row.price))
  end
end)

When("I attach a delivery note:", function(doc_string)
  World.cart.note = doc_string
  World:attach(doc_string, "text/plain")
end)

When("I apply a {float}% discount", function(percent)
  World.cart:apply_discount(percent)
end)

Then("the cart should contain {int} item(s)", function(expected)
  assert(World.cart:item_count() == expected)
end)

Then("the total should be {money}", function(expected)
  assert(
    math.abs(World.cart:total() - expected) < 0.001,
    string.format("expected %.2f, got %.2f", expected, World.cart:total())
  )
end)

Then("the delivery note should be {string}", function(expected)
  assert(World.cart.note == expected)
end)

Then("the audit log should record {}", function(event_name)
  assert(#World.audit_events >= 1)
  assert(World.audit_events[1] == event_name)
end)
