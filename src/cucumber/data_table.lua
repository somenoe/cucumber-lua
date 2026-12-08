local DataTable = {}
DataTable.__index = DataTable

function DataTable.new(rows)
  return setmetatable(rows or {}, DataTable)
end

function DataTable:__tostring()
  local out = {}
  for _, row in ipairs(self) do
    local cells = {}
    for _, value in ipairs(row) do
      cells[#cells + 1] = tostring(value)
    end
    out[#out + 1] = "| " .. table.concat(cells, " | ") .. " |"
  end
  return table.concat(out, "\n")
end

function DataTable:raw()
  local out = {}
  for i, row in ipairs(self) do
    local copy = {}
    for j, value in ipairs(row) do
      copy[j] = value
    end
    out[i] = copy
  end
  return out
end

function DataTable:rows()
  local out = {}
  for i = 2, #self do
    local copy = {}
    for j, value in ipairs(self[i]) do
      copy[j] = value
    end
    out[#out + 1] = copy
  end
  return out
end

function DataTable:hashes()
  local out, header = {}, self[1] or {}
  for i = 2, #self do
    local item = {}
    for j, key in ipairs(header) do
      item[key] = self[i][j]
    end
    out[#out + 1] = item
  end
  return out
end

function DataTable:rows_hash()
  local out = {}
  for i = 1, #self do
    if self[i][1] ~= nil then
      out[self[i][1]] = self[i][2]
    end
  end
  return out
end

function DataTable:transpose()
  if #self == 0 then
    return DataTable.new({})
  end
  local col_count = #self[1]
  local out = {}
  for c = 1, col_count do
    local row = {}
    for r = 1, #self do
      row[r] = self[r][c]
    end
    out[c] = row
  end
  return DataTable.new(out)
end

function DataTable:map_cells(fn)
  local out = {}
  for r, row in ipairs(self) do
    local mapped = {}
    for c, cell in ipairs(row) do
      mapped[c] = fn(cell, r, c)
    end
    out[r] = mapped
  end
  return DataTable.new(out)
end

return DataTable
