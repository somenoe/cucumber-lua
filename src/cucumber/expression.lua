local expression = {}

local function match_int(text, pos)
  local s, e = text:find("^%-?%d+", pos)
  if not s then
    return nil
  end
  local raw = text:sub(s, e)
  return e + 1, tonumber(raw)
end

local function match_float(text, pos)
  local s, e = text:find("^%-?%d+%.%d+", pos)
  if not s then
    s, e = text:find("^%-?%.%d+", pos)
  end
  if not s then
    s, e = text:find("^%-?%d+", pos)
  end
  if not s then
    return nil
  end
  local raw = text:sub(s, e)
  return e + 1, tonumber(raw)
end

local function match_word(text, pos)
  local s, e = text:find("^[^%s]+", pos)
  if not s then
    return nil
  end
  return e + 1, text:sub(s, e)
end

local function match_quoted_string(text, pos)
  local quote = text:sub(pos, pos)
  if quote ~= '"' and quote ~= "'" then
    return nil
  end
  local out = {}
  local i = pos + 1
  local escaped = false
  while i <= #text do
    local ch = text:sub(i, i)
    if escaped then
      out[#out + 1] = ch
      escaped = false
    elseif ch == "\\" then
      escaped = true
    elseif ch == quote then
      return i + 1, table.concat(out)
    else
      out[#out + 1] = ch
    end
    i = i + 1
  end
  return nil
end

local function make_builtin_types()
  return {
    int = { name = "int", matcher = match_int },
    float = { name = "float", matcher = match_float },
    word = { name = "word", matcher = match_word },
    string = { name = "string", matcher = match_quoted_string },
    [""] = { name = "", anonymous = true },
  }
end

function expression.new_registry()
  return make_builtin_types()
end

function expression.register_type(types, spec)
  assert(type(spec) == "table", "ParameterType spec must be a table")
  assert(type(spec.name) == "string" and spec.name ~= "", "ParameterType requires a name")
  local pat = spec.pattern or spec.regexp
  assert(type(pat) == "string" and pat ~= "", "ParameterType requires a pattern or regexp")
  local transformer = spec.transformer or function(v)
    return v
  end
  assert(type(transformer) == "function", "ParameterType transformer must be a function")

  local anchored = pat:sub(1, 1) == "^" and pat or ("^" .. pat)
  types[spec.name] = {
    name = spec.name,
    pattern = anchored,
    transformer = transformer,
    matcher = function(text, pos)
      local s, e = text:find(anchored, pos)
      if not s then
        return nil
      end
      local raw = text:sub(s, e)
      return e + 1, transformer(raw)
    end,
  }
end

function expression.is_cucumber_expression(pattern)
  if type(pattern) ~= "string" then
    return false
  end
  if pattern:sub(1, 1) == "^" or pattern:sub(-1) == "$" then
    return false
  end
  -- Lua pattern class escapes indicate a Lua pattern
  if pattern:find("%%[acdglpsuwxzACDGLPSUWXZ%.%%%+%-%*%?%[%]%(%)%^%$]") then
    return false
  end
  -- Check for unescaped {param}
  local i = 1
  while i <= #pattern do
    local c = pattern:sub(i, i)
    if c == "\\" then
      i = i + 2
    elseif c == "{" then
      local close = pattern:find("}", i + 1, true)
      if close then
        return true
      end
      i = i + 1
    else
      i = i + 1
    end
  end
  return false
end

local function parse_expression(source)
  local segments = {}
  local literal = {}
  local i, len = 1, #source

  local function flush_literal()
    if #literal > 0 then
      segments[#segments + 1] = { kind = "literal", value = table.concat(literal) }
      literal = {}
    end
  end

  while i <= len do
    local ch = source:sub(i, i)
    if ch == "\\" and i < len then
      literal[#literal + 1] = source:sub(i + 1, i + 1)
      i = i + 2
    elseif ch == "{" then
      local close = source:find("}", i + 1, true)
      if not close then
        error("unclosed parameter in Cucumber expression: " .. source, 0)
      end
      flush_literal()
      local name = source:sub(i + 1, close - 1)
      segments[#segments + 1] = { kind = "param", name = name }
      i = close + 1
    elseif ch == "(" then
      local close = source:find(")", i + 1, true)
      if not close then
        error("unclosed optional group in Cucumber expression: " .. source, 0)
      end
      flush_literal()
      segments[#segments + 1] = { kind = "optional", value = source:sub(i + 1, close - 1) }
      i = close + 1
    elseif ch == "/" then
      -- Extract preceding word from literal buffer and following alternative words
      local cur = table.concat(literal)
      local prefix, first_alt = cur:match("^(.*%s)([^%s]+)$")
      if not first_alt then
        prefix, first_alt = "", cur
      end
      literal = {}
      if prefix ~= "" then
        segments[#segments + 1] = { kind = "literal", value = prefix }
      end
      local options = { first_alt }
      while i <= len and source:sub(i, i) == "/" do
        i = i + 1
        local word = {}
        while i <= len do
          local wc = source:sub(i, i)
          if wc == "\\" and i < len then
            word[#word + 1] = source:sub(i + 1, i + 1)
            i = i + 2
          elseif wc:match("[%s/{%(]") then
            break
          else
            word[#word + 1] = wc
            i = i + 1
          end
        end
        options[#options + 1] = table.concat(word)
      end
      segments[#segments + 1] = { kind = "alt", options = options }
    else
      literal[#literal + 1] = ch
      i = i + 1
    end
  end
  flush_literal()
  return segments
end

function expression.compile(source, types)
  local segments = parse_expression(source)
  types = types or make_builtin_types()

  for _, seg in ipairs(segments) do
    if seg.kind == "param" and not types[seg.name] then
      error("undefined parameter type: {" .. seg.name .. "}", 0)
    end
  end

  local function match_at(text, seg_idx, pos, captures, cap_count)
    if seg_idx > #segments then
      if pos == #text + 1 then
        captures.n = cap_count
        return captures
      end
      return nil
    end

    local seg = segments[seg_idx]
    if seg.kind == "literal" then
      local val = seg.value
      if text:sub(pos, pos + #val - 1) == val then
        return match_at(text, seg_idx + 1, pos + #val, captures, cap_count)
      end
      return nil
    elseif seg.kind == "optional" then
      local val = seg.value
      if text:sub(pos, pos + #val - 1) == val then
        local matched = match_at(text, seg_idx + 1, pos + #val, captures, cap_count)
        if matched then
          return matched
        end
      end
      return match_at(text, seg_idx + 1, pos, captures, cap_count)
    elseif seg.kind == "alt" then
      for _, opt in ipairs(seg.options) do
        if text:sub(pos, pos + #opt - 1) == opt then
          local matched = match_at(text, seg_idx + 1, pos + #opt, captures, cap_count)
          if matched then
            return matched
          end
        end
      end
      return nil
    elseif seg.kind == "param" then
      local ptype = types[seg.name]
      if ptype.anonymous then
        -- Greedy backtracking for {}
        for end_pos = #text, pos, -1 do
          captures[cap_count + 1] = text:sub(pos, end_pos)
          local matched = match_at(text, seg_idx + 1, end_pos + 1, captures, cap_count + 1)
          if matched then
            return matched
          end
        end
        captures[cap_count + 1] = nil
        return nil
      else
        local next_pos, value = ptype.matcher(text, pos)
        if not next_pos then
          return nil
        end
        captures[cap_count + 1] = value
        local matched = match_at(text, seg_idx + 1, next_pos, captures, cap_count + 1)
        if matched then
          return matched
        end
        captures[cap_count + 1] = nil
        return nil
      end
    end
    return nil
  end

  return {
    source = source,
    match = function(text)
      return match_at(text, 1, 1, {}, 0)
    end,
  }
end

return expression
