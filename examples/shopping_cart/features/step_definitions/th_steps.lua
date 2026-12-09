Given("มีตะกร้าสินค้าว่างเปล่า", function()
  assert(World.cart:item_count() == 0)
end)

When(
  "ฉันเพิ่ม {word} จำนวน {int} ชิ้น ราคา {money} บาท",
  function(item, qty, price)
    World.cart:add_item(item, qty, price)
  end
)

Then("ยอดรวมต้องเป็น {money} บาท", function(expected)
  assert(math.abs(World.cart:total() - expected) < 0.001)
end)
