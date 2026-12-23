---@class ShoppingCartItem
---@field qty number
---@field price number

---@class ShoppingCart
---@field items table<string, ShoppingCartItem>
---@field discount_percent number
---@field note string
---@field vip boolean
---@field add_item fun(self: ShoppingCart, name: string, qty: number, price: number)
---@field apply_discount fun(self: ShoppingCart, percent: number)
---@field item_count fun(self: ShoppingCart): number
---@field total fun(self: ShoppingCart): number

local Cart = {}
Cart.__index = Cart

---@return ShoppingCart
function Cart.new()
  return setmetatable({
    items = {},
    discount_percent = 0,
    note = "",
    vip = false,
  }, Cart)
end

---@param name string
---@param qty number
---@param price number
---@return nil
function Cart:add_item(name, qty, price)
  self.items[name] = {
    qty = (self.items[name] and self.items[name].qty or 0) + qty,
    price = price,
  }
end

---@param percent number
---@return nil
function Cart:apply_discount(percent)
  self.discount_percent = percent
end

---@return number
function Cart:item_count()
  local count = 0
  for _, entry in pairs(self.items) do
    count = count + entry.qty
  end
  return count
end

---@return number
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
