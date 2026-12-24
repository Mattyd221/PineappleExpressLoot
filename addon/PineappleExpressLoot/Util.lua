-- Util.lua: JSON decoding, base64, name helpers. Pure Lua 5.1, no WoW calls.
local _, PEL = ...
PEL = PEL or (_G.PEL_TEST or {})
local U = {}
PEL.Util = U

-- True if any of these was hidden by the game. Chat text can reach
-- addons as a "secret" value (boss fights, instances, once even a trade in
-- Orgrimmar): reading one is an error.
function U.hidden(...)
  if not issecretvalue then return false end
  for i = 1, select("#", ...) do
    if issecretvalue((select(i, ...))) then return true end
  end
  return false
end

----------------------------------------------------------------------
-- Base64 (standard and URL-safe alphabets, padding optional)
----------------------------------------------------------------------
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local rev = {}
for i = 1, 64 do rev[B64:sub(i, i)] = i - 1 end
rev["-"], rev["_"] = 62, 63

function U.b64decode(s)
  if type(s) ~= "string" then return nil, "no text" end
  s = s:gsub("%s+", ""):gsub("=+$", "")
  if s == "" then return nil, "empty" end
  local out, bits, nbits = {}, 0, 0
  for i = 1, #s do
    local v = rev[s:sub(i, i)]
    if not v then return nil, "not base64 (bad character at " .. i .. ")" end
    bits = bits * 64 + v
    nbits = nbits + 6
    if nbits >= 8 then
      nbits = nbits - 8
      local p = 2 ^ nbits
      local byte = math.floor(bits / p)
      bits = bits - byte * p
      out[#out + 1] = string.char(byte)
    end
  end
  return table.concat(out)
end

----------------------------------------------------------------------
-- JSON decoder
----------------------------------------------------------------------
U.null = setmetatable({}, { __tostring = function() return "null" end })

local function utf8enc(cp)
  if cp < 0x80 then return string.char(cp) end
  if cp < 0x800 then return string.char(0xC0 + math.floor(cp / 64), 0x80 + cp % 64) end
  if cp < 0x10000 then
    return string.char(0xE0 + math.floor(cp / 4096), 0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64)
  end
  return string.char(0xF0 + math.floor(cp / 262144), 0x80 + math.floor(cp / 4096) % 64,
                     0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64)
end

local ESC = { b = "\b", f = "\f", n = "\n", r = "\r", t = "\t", ['"'] = '"', ["\\"] = "\\", ["/"] = "/" }

function U.jsonDecode(str)
  local pos = 1
  local function fail(msg) error("json: " .. msg .. " at " .. pos, 0) end
  local function skip() pos = str:find("%S", pos) or (#str + 1) end

  local value

  local function parseString()
    pos = pos + 1
    local buf = {}
    while true do
      local c = str:sub(pos, pos)
      if c == "" then fail("unterminated string") end
      if c == '"' then pos = pos + 1 break end
      if c == "\\" then
        local n = str:sub(pos + 1, pos + 1)
        if n == "u" then
          local cp = tonumber(str:sub(pos + 2, pos + 5), 16)
          if not cp then fail("bad unicode escape") end
          pos = pos + 6
          if cp >= 0xD800 and cp <= 0xDBFF and str:sub(pos, pos + 1) == "\\u" then
            local lo = tonumber(str:sub(pos + 2, pos + 5), 16)
            if lo and lo >= 0xDC00 and lo <= 0xDFFF then
              cp = 0x10000 + (cp - 0xD800) * 1024 + (lo - 0xDC00)
              pos = pos + 6
            end
          end
          buf[#buf + 1] = utf8enc(cp)
        else
          local e = ESC[n]
          if not e then fail("bad escape") end
          buf[#buf + 1] = e
          pos = pos + 2
        end
      else
        local e = str:find('["\\]', pos) or (#str + 1)
        buf[#buf + 1] = str:sub(pos, e - 1)
        pos = e
      end
    end
    return table.concat(buf)
  end

  function value()
    skip()
    local c = str:sub(pos, pos)
    if c == "{" then
      local t = {}
      pos = pos + 1
      skip()
      if str:sub(pos, pos) == "}" then pos = pos + 1 return t end
      while true do
        skip()
        if str:sub(pos, pos) ~= '"' then fail("expected key") end
        local k = parseString()
        skip()
        if str:sub(pos, pos) ~= ":" then fail("expected ':'") end
        pos = pos + 1
        t[k] = value()
        skip()
        local d = str:sub(pos, pos)
        pos = pos + 1
        if d == "}" then return t end
        if d ~= "," then fail("expected ',' or '}'") end
      end
    elseif c == "[" then
      local t, n = {}, 0
      pos = pos + 1
      skip()
      if str:sub(pos, pos) == "]" then pos = pos + 1 return t end
      while true do
        n = n + 1
        t[n] = value()
        skip()
        local d = str:sub(pos, pos)
        pos = pos + 1
        if d == "]" then return t end
        if d ~= "," then fail("expected ',' or ']'") end
      end
    elseif c == '"' then
      return parseString()
    elseif str:sub(pos, pos + 3) == "true" then pos = pos + 4 return true
    elseif str:sub(pos, pos + 4) == "false" then pos = pos + 5 return false
    elseif str:sub(pos, pos + 3) == "null" then pos = pos + 4 return U.null
    else
      local num = str:match("^-?%d+%.?%d*[eE]?[+-]?%d*", pos)
      if not num or num == "" then fail("unexpected character") end
      pos = pos + #num
      return tonumber(num)
    end
  end

  local ok, res = pcall(value)
  if not ok then return nil, tostring(res) end
  return res
end

----------------------------------------------------------------------
-- Names. A character shows up as "Form", "Form-Realm" or "Form Realm"
-- depending on where the client reports it, so everything is matched on
-- the first word, case-insensitively.
----------------------------------------------------------------------
----------------------------------------------------------------------
-- JSON encoder (deterministic: object keys are sorted). Empty tables are {}
-- unless marked with U.array(t).
----------------------------------------------------------------------
local ARRAY = {}
function U.array(t) return setmetatable(t or {}, ARRAY) end

local ESC = { ['"'] = '\\"', ['\\'] = '\\\\', ['\n'] = '\\n', ['\r'] = '\\r', ['\t'] = '\\t' }
local function jstr(s)
  return '"' .. s:gsub('[%c"\\]', function(c) return ESC[c] or string.format("\\u%04x", c:byte()) end) .. '"'
end

local depth = 0   -- loot data is never deeply nested; a runaway depth means a table contains itself
function U.jsonEncode(v)
  if v == U.null then return "null" end
  local t = type(v)
  if t == "table" then
    depth = depth + 1
    if depth > 40 then depth = 0 error("data refers back to itself; can't write it out") end
    local out = U.jsonEncodeTable(v)
    depth = depth - 1
    return out
  end
  if t == "nil" then return "null"
  elseif t == "boolean" then return v and "true" or "false"
  elseif t == "number" then
    if v ~= v or v == math.huge or v == -math.huge then return "null" end
    if v == math.floor(v) and math.abs(v) < 1e15 then return string.format("%d", v) end
    return string.format("%.14g", v)
  elseif t == "string" then return jstr(v)
  end
  return "null"
end

function U.jsonEncodeTable(v)
  do
    local n = 0
    for _ in pairs(v) do n = n + 1 end
    local isArray = getmetatable(v) == ARRAY
    if not isArray and n > 0 then
      isArray = true
      for i = 1, n do if v[i] == nil then isArray = false break end end
    end
    local out = {}
    if isArray then
      for i = 1, n do out[#out + 1] = U.jsonEncode(v[i]) end
      return "[" .. table.concat(out, ",") .. "]"
    end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = tostring(k) end
    table.sort(keys)
    for _, k in ipairs(keys) do
      local val = v[k]
      if val == nil then val = v[tonumber(k)] end
      out[#out + 1] = jstr(k) .. ":" .. U.jsonEncode(val)
    end
    return "{" .. table.concat(out, ",") .. "}"
  end
end

function U.first(name)
  if type(name) ~= "string" then return "" end
  return (name:match("^[^%s%-]+")) or name
end

function U.key(name)
  return U.first(name):lower()
end

-- Strip "-Realm" suffix and normalize spaces, keeping two-word names intact
-- ("John Doe-Forever" -> "John Doe").
function U.stripRealm(name)
  if type(name) ~= "string" then return "" end
  local s = name:gsub("%-.*$", "")
  s = s:gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
  return s
end

-- Full-name comparison key ("John Doe-Forever" -> "john doe").
function U.fullKey(name)
  return U.stripRealm(name):lower()
end

-- True when two names refer to the same player:
--   - Exact full-name match (ignoring -Realm and case), OR
--   - One name is a single-word shorthand matching the first word of a two-word name.
-- Two distinct two-word names ("John Doe" vs "John Smith") return false.
function U.samePlayer(a, b)
  local fa, fb = U.fullKey(a), U.fullKey(b)
  if fa == "" or fb == "" then return false end
  if fa == fb then return true end
  local aMulti = fa:find(" ", 1, true) ~= nil
  local bMulti = fb:find(" ", 1, true) ~= nil
  if aMulti and bMulti then return false end
  return U.key(a) == U.key(b)
end

function U.sortedKeys(t)
  local keys = {}
  for k in pairs(t) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b) return tostring(a):lower() < tostring(b):lower() end)
  return keys
end

-- The raid week starts Tuesday 14:00 UTC (9:00 AM Eastern in winter, 10:00 AM in summer),
-- the same moment for everyone. Its id is still the Monday of that calendar week as
-- YYYY-MM-DD: that's what every saved award and older versions use, so updating in the
-- middle of a week changes nothing. The website works it out the same way (rules.js).
local WEEK_START = (24 + 14) * 3600   -- Monday 00:00 UTC to Tuesday 14:00 UTC
function U.weekId(now)
  now = (now or time()) - WEEK_START
  local wday = tonumber(date("!%w", now))   -- 0 = Sunday (UTC)
  local back = (wday + 6) % 7               -- days since Monday
  return date("!%Y-%m-%d", now - back * 86400)
end

-- When the raid week that now falls in started. The next reset is 7 days later.
function U.weekStart(now)
  now = (now or time()) - WEEK_START
  local back = (tonumber(date("!%w", now)) + 6) % 7
  return now - now % 86400 - back * 86400 + WEEK_START
end

-- The next reset on the player's own clock: "Tuesday at 9:00 AM".
function U.resetText(now)
  local t = U.weekStart(now) + 7 * 86400
  return date("%A", t) .. " at " .. (date("%I:%M %p", t):gsub("^0", ""))
end
