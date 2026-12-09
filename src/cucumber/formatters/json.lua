local json = {}

local array_mt = { __json_array = true }
local function array(values)
  return setmetatable(values or {}, array_mt)
end

local function slug(text)
  return (text or ""):lower():gsub("[^%w]+", "-"):gsub("^%-+", ""):gsub("%-+$", "")
end

local function quote(value)
  local text, out = tostring(value), { '"' }
  for i = 1, #text do
    local byte = text:byte(i)
    if byte == 34 then
      out[#out + 1] = '\\"'
    elseif byte == 92 then
      out[#out + 1] = "\\\\"
    elseif byte == 8 then
      out[#out + 1] = "\\b"
    elseif byte == 9 then
      out[#out + 1] = "\\t"
    elseif byte == 10 then
      out[#out + 1] = "\\n"
    elseif byte == 12 then
      out[#out + 1] = "\\f"
    elseif byte == 13 then
      out[#out + 1] = "\\r"
    elseif byte < 32 then
      out[#out + 1] = string.format("\\u%04x", byte)
    else
      out[#out + 1] = string.char(byte)
    end
  end
  out[#out + 1] = '"'
  return table.concat(out)
end

local function encode(value)
  local kind = type(value)
  if kind == "nil" then
    return "null"
  elseif kind == "boolean" then
    return value and "true" or "false"
  elseif kind == "number" then
    if value ~= value or value == math.huge or value == -math.huge then
      return "null"
    end
    return tostring(value)
  elseif kind == "string" then
    return quote(value)
  elseif kind ~= "table" then
    return quote(tostring(value))
  end

  local parts = {}
  if getmetatable(value) == array_mt then
    for i, item in ipairs(value) do
      parts[i] = encode(item)
    end
    return "[" .. table.concat(parts, ",") .. "]"
  end

  local keys = {}
  for key in pairs(value) do
    keys[#keys + 1] = key
  end
  table.sort(keys, function(a, b)
    return tostring(a) < tostring(b)
  end)
  for _, key in ipairs(keys) do
    parts[#parts + 1] = quote(key) .. ":" .. encode(value[key])
  end
  return "{" .. table.concat(parts, ",") .. "}"
end

local function tags(values)
  local out = array()
  for _, tag in ipairs(values or {}) do
    out[#out + 1] = { name = tag }
  end
  return out
end

local function encode_embeddings(list)
  local out = array()
  for _, item in ipairs(list or {}) do
    out[#out + 1] = {
      data = item.data or "",
      mime_type = item.media_type or item.mime_type or "text/plain",
    }
  end
  return out
end

local function element(feature_id, scenario)
  local out = {
    id = feature_id .. ";" .. slug(scenario.name),
    type = "scenario",
    keyword = scenario.keyword or "Scenario",
    name = scenario.name or "",
    line = scenario.line,
    tags = tags(scenario.tags),
    steps = array(),
  }
  if scenario.description then
    out.description = scenario.description
  end
  if scenario.rule then
    out.rule = {
      name = scenario.rule.name,
      line = scenario.rule.line,
      description = scenario.rule.description,
      tags = tags(scenario.rule.tags),
    }
  end

  for _, step in ipairs(scenario.steps or {}) do
    local item = {
      keyword = step.keyword or "",
      name = step.text or step.name or "",
      line = step.line,
      result = { status = step.status or "skipped" },
    }
    if step.duration then
      item.result.duration = math.floor(step.duration * 1000000000 + 0.5)
    end
    if step.error then
      item.result.error_message = tostring(step.error)
    end
    if step.match_location then
      local where = step.match_location
      if type(where) == "table" then
        local loc = (where.file or "") .. (where.line and (":" .. tostring(where.line)) or "")
        item.match = { location = loc }
      else
        item.match = { location = tostring(where) }
      end
    else
      item.match = {}
    end
    if step.embeddings and #step.embeddings > 0 then
      item.embeddings = encode_embeddings(step.embeddings)
    end
    if step.output and #step.output > 0 then
      item.output = array(step.output)
    end
    local arg = step.argument
    if arg and (arg.type == "doc_string" or type(arg.value) == "string") then
      item.doc_string = {
        content_type = arg.content_type or "",
        value = arg.value or "",
        line = arg.line,
      }
    elseif arg and arg.type == "data_table" then
      item.rows = array()
      for _, row in ipairs(arg.value or {}) do
        local cells = array()
        for _, cell in ipairs(row) do
          cells[#cells + 1] = cell
        end
        item.rows[#item.rows + 1] = { cells = cells }
      end
    end
    out.steps[#out.steps + 1] = item
  end

  if scenario.before_hook_errors and #scenario.before_hook_errors > 0 then
    out.before = array()
    for _, msg in ipairs(scenario.before_hook_errors) do
      out.before[#out.before + 1] = { result = { status = "failed", error_message = tostring(msg) } }
    end
  end
  if scenario.after_hook_errors and #scenario.after_hook_errors > 0 then
    out.after = array()
    for _, msg in ipairs(scenario.after_hook_errors) do
      out.after[#out.after + 1] = { result = { status = "failed", error_message = tostring(msg) } }
    end
  elseif scenario.hook_error and (not scenario.before_hook_errors or #scenario.before_hook_errors == 0) then
    out.after = array({ { result = { status = "failed", error_message = tostring(scenario.hook_error) } } })
  end

  return out
end

function json.format(report)
  local features = array()
  for _, feature in ipairs(report and report.features or {}) do
    local feature_id = slug(feature.name)
    local item = {
      id = feature_id,
      uri = feature.path or "",
      keyword = feature.keyword or "Feature",
      name = feature.name or "",
      description = feature.description or "",
      line = feature.line,
      tags = tags(feature.tags),
      elements = array(),
    }
    for _, scenario in ipairs(feature.scenarios or {}) do
      item.elements[#item.elements + 1] = element(feature_id, scenario)
    end
    if report and report.hook_errors and #report.hook_errors > 0 and #features == 0 then
      item.before = array()
      for _, message in ipairs(report.hook_errors) do
        item.before[#item.before + 1] = {
          result = { status = "failed", error_message = tostring(message) },
        }
      end
    end
    features[#features + 1] = item
  end
  if #features == 0 and report and report.hook_errors and #report.hook_errors > 0 then
    local item = {
      id = "cucumber",
      uri = "",
      keyword = "Feature",
      name = "cucumber",
      description = "",
      line = 1,
      tags = array(),
      elements = array(),
      before = array(),
    }
    for _, message in ipairs(report.hook_errors) do
      item.before[#item.before + 1] = {
        result = { status = "failed", error_message = tostring(message) },
      }
    end
    features[#features + 1] = item
  end
  return encode(features)
end

return json
