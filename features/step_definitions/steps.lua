Given("the test world is ready", function()
  World.value = nil
  World.passed = false
end)

Given("a passing step", function()
  World.passed = true
end)

Then("the passing step completed", function()
  assert(World.passed, "passing step did not update World")
end)

Given("the value (.+) is registered", function(value)
  World.value = value
end)

Then("the registered value is (.+)", function(value)
  assert(World.value == value, "expected " .. value .. ", got " .. tostring(World.value))
end)

Given("a document string is accepted", function(doc_string)
  assert(doc_string == "cucumber-lua", "unexpected DocString")
end)

Given("a table is accepted", function(data_table)
  local row = data_table:hashes()[1]
  assert(row.name == "parser" and row.status == "ready", "unexpected DataTable")
end)
Then("this acceptance step is pending", function()
  Pending("not implemented yet")
end)
