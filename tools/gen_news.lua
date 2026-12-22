-- tools/gen_news.lua: turns CHANGELOG.md into addon/PineappleExpressLoot/News.lua,
-- the version notes the What's New window shows (the game can't read .md files).
-- Run from tools/: lua gen_news.lua   (pel_test.lua fails if News.lua is out of date)
local M = {}

local function q(s) return string.format("%q", s) end

-- Markdown in a bullet -> WoW text: **bold** white, `code` gold.
function M.inline(s)
  s = s:gsub("%*%*(.-)%*%*", "|cffffffff%1|r")
  s = s:gsub("`(.-)`", "|cffd8b25a%1|r")
  return s
end

function M.build(md)
  local out = {
    "-- News.lua: generated from CHANGELOG.md by tools/gen_news.lua. Don't edit by hand.",
    "local _, PEL = ...",
    "PEL = PEL or (_G.PEL_TEST or {})",
    "PEL.NEWS = {",
  }
  local cur
  local function flush()
    if not cur then return end
    out[#out + 1] = "  { version = " .. q(cur.version) .. ", date = " .. q(cur.date) .. ", items = {"
    for _, it in ipairs(cur.items) do out[#out + 1] = "    " .. q(it) .. "," end
    out[#out + 1] = "  } },"
  end
  for line in (md .. "\n"):gmatch("(.-)\r?\n") do
    local v, d = line:match("^## (%S+)%s*%((.-)%)")
    if not v then v = line:match("^## (%S+)") end
    if v then
      flush()
      cur = { version = v, date = d or "", items = {} }
    elseif cur then
      local item = line:match("^%- (.+)")
      if item then
        cur.items[#cur.items + 1] = M.inline(item)
      elseif line:match("^%s+%S") and #cur.items > 0 then -- wrapped bullet
        cur.items[#cur.items] = cur.items[#cur.items] .. " " .. M.inline(line:match("^%s+(.-)%s*$"))
      end
    end
  end
  flush()
  out[#out + 1] = "}"
  return table.concat(out, "\n") .. "\n"
end

M.CHANGELOG = "../CHANGELOG.md"
M.OUT = "../addon/PineappleExpressLoot/News.lua"

function M.read(path)
  local f = assert(io.open(path, "rb"))
  local s = f:read("*a")
  f:close()
  return s
end

if not ... then -- run as a script, not required
  local src = M.build(M.read(M.CHANGELOG))
  local f = assert(io.open(M.OUT, "wb"))
  f:write(src)
  f:close()
  print("wrote " .. M.OUT)
end

return M
