local tag_expression = {}

local function tokenize(expr)
  local tokens = {}
  local i, text = 1, expr or ""
  while i <= #text do
    local c = text:sub(i, i)
    if c:match("%s") then
      i = i + 1
    elseif c == "(" or c == ")" then
      tokens[#tokens + 1] = c
      i = i + 1
    else
      local j = i
      while j <= #text and not text:sub(j, j):match("[%s%(%)]") do
        j = j + 1
      end
      tokens[#tokens + 1] = text:sub(i, j - 1)
      i = j
    end
  end
  return tokens
end

local function is_valid_tag(token)
  return type(token) == "string" and token:sub(1, 1) == "@" and #token > 1
end

local function eval_node(node, present)
  if node.op == "true" then
    return true
  elseif node.op == "tag" then
    return not not present[node.value]
  elseif node.op == "not" then
    return not eval_node(node.operand, present)
  elseif node.op == "and" then
    return eval_node(node.left, present) and eval_node(node.right, present)
  elseif node.op == "or" then
    return eval_node(node.left, present) or eval_node(node.right, present)
  end
  return false
end

function tag_expression.parse(expr)
  if not expr or expr:match("^%s*$") then
    return {
      evaluate = function()
        return true
      end,
    }
  end

  local tokens, pos = tokenize(expr), 1
  local parse_or

  local function parse_primary()
    local token = tokens[pos]
    if token == "not" then
      pos = pos + 1
      return { op = "not", operand = parse_primary() }
    end
    if token == "(" then
      pos = pos + 1
      local node = parse_or()
      if tokens[pos] ~= ")" then
        error("unclosed parenthesis in tag expression", 0)
      end
      pos = pos + 1
      return node
    end
    if not token or token == "and" or token == "or" or token == ")" then
      error("invalid tag expression", 0)
    end
    if not is_valid_tag(token) then
      error("invalid tag token in tag expression: " .. tostring(token), 0)
    end
    pos = pos + 1
    return { op = "tag", value = token }
  end

  local function parse_and()
    local node = parse_primary()
    while tokens[pos] == "and" do
      pos = pos + 1
      node = { op = "and", left = node, right = parse_primary() }
    end
    return node
  end

  parse_or = function()
    local node = parse_and()
    while tokens[pos] == "or" do
      pos = pos + 1
      node = { op = "or", left = node, right = parse_and() }
    end
    return node
  end

  local ast = parse_or()
  if pos <= #tokens then
    error("unexpected token in tag expression: " .. tostring(tokens[pos]), 0)
  end

  return {
    ast = ast,
    evaluate = function(tags)
      local present = {}
      for _, tag in ipairs(tags or {}) do
        present[tag] = true
      end
      return eval_node(ast, present)
    end,
  }
end

function tag_expression.match(expr, tags)
  if not expr or expr == "" then
    return true
  end
  local compiled = tag_expression.parse(expr)
  return compiled.evaluate(tags)
end

return tag_expression
