local Cart = {}
Cart.__index = Cart

function Cart.new()
  return setmetatable({
    items = {},
    discount_percent = 0,
    note = "",
    vip = false,
  }, Cart)
end

function Cart:add_item(name, qty, price)
  self.items[name] = {
    qty = (self.items[name] and self.items[name].qty or 0) + qty,
    price = price,
  }
end

function Cart:apply_discount(percent)
  self.discount_percent = percent
end

function Cart:item_count()
  local count = 0
  for _, entry in pairs(self.items) do
    count = count + entry.qty
  end
  return count
end

function Cart:total()
  local sum = 0
  for _, entry in pairs(self.items) do
    sum = sum + entry.qty * entry.price
  end
  if self.discount_percent > 0 then
    sum = sum * (1 - self.discount_percent / 100)
  end
  return math.floor(sum * 100 + 0.5) / 100
end

return Cart
