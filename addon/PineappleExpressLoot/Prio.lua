-- Prio.lua: the guild's loot priority per item, plus a text importer.
-- Text format, one item per line (blank lines and lines starting with # are skipped):
--     <item id, item:ID or a Wowhead link> | <priority> | <optional note>
-- Fields can be split by | or tab, or by commas (the note may contain commas).
-- Priority reads left to right: ">" ranks higher, "=" is a tie, "MS" is optional.
--     ROG Combat MS = MAG MS > HUN MS > All OS
--     ROG:Combat = MAG > HUN          (same thing, spec after a colon)
--     TEAM                             (Team Rank Prio item)
-- Everything after "All OS" / "OS" / "DE" is ignored: OS is open to everyone anyway.
local _, PEL = ...
PEL = PEL or (_G.PEL_TEST or {})
local U = PEL.Util

local P = {}
PEL.Prio = P

local CLASSES = {
  WAR = "WARRIOR", WARRIOR = "WARRIOR",
  PAL = "PALADIN", PALADIN = "PALADIN",
  HUN = "HUNTER", HUNTER = "HUNTER",
  ROG = "ROGUE", ROGUE = "ROGUE",
  PRI = "PRIEST", PRIEST = "PRIEST",
  SHM = "SHAMAN", SHA = "SHAMAN", SHAMAN = "SHAMAN",
  MAG = "MAGE", MAGE = "MAGE",
  WRL = "WARLOCK", WLK = "WARLOCK", LOCK = "WARLOCK", WARLOCK = "WARLOCK",
  DRU = "DRUID", DRUID = "DRUID",
}
local STOP = { OS = true, DE = true, DISENCHANT = true, TM = true, TRANSMOG = true, ALL = true, ANYONE = true, EVERYONE = true }
local TEAM = { TEAM = true, ["TEAM RANK"] = true, ["TEAM RANK PRIO"] = true }

local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end

local function itemIdFrom(field)
  field = trim(field or "")
  return tonumber(field:match("^(%d+)$"))
      or tonumber(field:match("item:(%d+)"))
      or tonumber(field:match("item=(%d+)"))
      or tonumber(field:match("/item/(%d+)"))
end

function P.classOf(text) return CLASSES[trim(text or ""):upper()] end
function P.itemIdFrom(field) return itemIdFrom(field) end

-- One entry: "ROG Combat MS", "ROG:Combat", "Rogue (Combat)". Returns "ROGUE:Combat" or an error.
local function parseEntry(text)
  text = trim(text):gsub("%((.-)%)", " %1 "):gsub(":", " ")
  local words = {}
  for w in text:gmatch("%S+") do words[#words + 1] = w end
  local first = words[1] and words[1]:upper()
  if not first then return nil, "empty entry" end
  local class = CLASSES[first]
  if not class then return nil, "unknown class '" .. words[1] .. "'" end
  local spec = {}
  for i = 2, #words do
    if words[i]:upper() ~= "MS" then spec[#spec + 1] = words[i] end
  end
  if #spec > 0 then return class .. ":" .. table.concat(spec, " ") end
  return class
end

-- Parse the priority expression. Returns { prio = tiers, teamRank = bool } or nil, error.
function P.parseExpr(expr)
  expr = trim(expr or "")
  if expr == "" or expr == "-" or expr == "—" then return { prio = {} } end
  if TEAM[expr:upper()] then return { prio = {}, teamRank = true } end
  local out = { prio = {} }
  for tierText in expr:gmatch("[^>]+") do
    local tier, stop = {}, false
    for entry in tierText:gmatch("[^=]+") do
      local first = trim(entry):match("^(%S+)")
      if first and (STOP[first:upper()] or STOP[trim(entry):upper()]) then
        stop = true
      elseif first and TEAM[trim(entry):upper()] then
        out.teamRank = true
      else
        local v, err = parseEntry(entry)
        if not v then return nil, err end
        tier[#tier + 1] = v
      end
    end
    if #tier > 0 then out.prio[#out.prio + 1] = tier end
    if stop then break end
  end
  return out
end

local function splitFields(line)
  if line:find("|", 1, true) then
    local f = {}
    for part in (line .. "|"):gmatch("(.-)|") do f[#f + 1] = part end
    return f
  elseif line:find("\t", 1, true) then
    local f = {}
    for part in (line .. "\t"):gmatch("(.-)\t") do f[#f + 1] = part end
    return f
  end
  local a, b, c = line:match("^([^,]*),([^,]*),?(.*)$")
  if a then return { a, b, c } end
  return { line }
end

-- Returns entries (list of {id, prio, teamRank, note}) and errors (list of "line N: why").
function P.parse(text)
  local entries, errors, seen = {}, {}, {}
  local n = 0
  for raw in ((text or "") .. "\n"):gmatch("(.-)\r?\n") do
    n = n + 1
    local line = trim(raw)
    if line ~= "" and line:sub(1, 1) ~= "#" then
      local f = splitFields(line)
      local id = itemIdFrom(f[1])
      if not id then
        -- a header row ("Item,Priority,Notes") is skipped quietly
        if n > 1 then errors[#errors + 1] = "line " .. n .. ": no item id in '" .. trim(f[1] or "") .. "'" end
      else
        local e, err = P.parseExpr(f[2] or "")
        if not e then
          errors[#errors + 1] = "line " .. n .. ": " .. err
        else
          e.id, e.note = id, trim(f[3] or "")
          if seen[id] then
            errors[#errors + 1] = "line " .. n .. ": item " .. id .. " is listed twice; the later line wins"
            for i, old in ipairs(entries) do if old.id == id then table.remove(entries, i) break end end
          end
          seen[id] = true
          entries[#entries + 1] = e
        end
      end
    end
  end
  return entries, errors
end

-- Readable form: "ROGUE:Combat = MAGE > HUNTER > All OS"
function P.format(e)
  if not e then return "—" end
  local parts = {}
  for _, tier in ipairs(e.prio or {}) do parts[#parts + 1] = table.concat(tier, " = ") end
  local s = table.concat(parts, " > ")
  if e.teamRank then s = (s ~= "" and (s .. " · ") or "") .. "Team Rank" end
  if s == "" then return "Open (no prio)" end
  return s .. " > All OS"
end

function P.store()
  PEL.state.prio = PEL.state.prio or {}
  return PEL.state.prio
end

function P.count()
  local n = 0
  for _ in pairs(P.store()) do n = n + 1 end
  return n
end

-- Prio for an item: officers' own entry if there is one, otherwise what the BiS lists give.
function P.effective(itemId)
  local manual = P.store()[tonumber(itemId)]
  if manual then return manual, "manual" end
  local d = PEL.Bis and PEL.Bis.derive(itemId)
  if d then return d, "bis" end
  return nil
end

-- What the rules engine needs for an item.
-- present (optional): the players in the raid. For prio that came from BiS lists, players
-- who already wear this item or something better in that slot are left out of prio.
-- Prio can be switched off (state.cfg.prioEnabled). The lists stay saved, but
-- no item has prio: no prio stages, no "Prio:" lines, nobody skipped for gear.
function P.enabled()
  return (PEL.state and PEL.state.cfg and PEL.state.cfg.prioEnabled) and true or false
end

function P:ItemFor(itemId, category, present)
  if not P.enabled() then return { id = tonumber(itemId), category = category, prio = {}, teamRank = false } end
  local e, src = P.effective(itemId)
  local item = { id = tonumber(itemId), category = category, prio = e and e.prio or {}, teamRank = e and e.teamRank or false }
  if src == "bis" and present and PEL.Bis then item.skip = PEL.Bis.skipList(itemId, present) end
  return item
end

-- mode "merge" adds or updates the listed items; "replace" drops everything else first.
function P.apply(entries, mode)
  if not (PEL.Awards and PEL.Awards.canEdit and PEL.Awards.canEdit()) then
    PEL:Print("Only the master looter, or an officer outside a group, can import prio.")
    return false
  end
  local store = P.store()
  local before = P.count()
  if mode == "replace" then
    PEL.state.prioArchive = PEL.state.prioArchive or {}
    PEL.state.prioArchive[#PEL.state.prioArchive + 1] = { t = time(), by = PEL:Me(), prio = store }
    PEL.state.prio = {}
    store = PEL.state.prio
  end
  for _, e in ipairs(entries) do
    store[e.id] = { prio = e.prio, teamRank = e.teamRank or nil, note = e.note ~= "" and e.note or nil }
  end
  PEL:Audit("prio_import", { items = #entries, mode = mode, before = before, after = P.count() })
  PEL:Fire("DATA")
  return true
end

function P.set(itemId, exprText, note)
  if not (PEL.Awards and PEL.Awards.canEdit and PEL.Awards.canEdit()) then
    PEL:Print("Only the master looter, or an officer outside a group, can edit prio.")
    return false
  end
  local e, err = P.parseExpr(exprText)
  if not e then PEL:Print("Could not read that prio: " .. tostring(err)) return false end
  P.store()[tonumber(itemId)] = { prio = e.prio, teamRank = e.teamRank or nil, note = (note and note ~= "") and note or nil }
  PEL:Audit("prio_set", { item = itemId, prio = exprText })
  PEL:Fire("DATA")
  return true
end

function P.clear(itemId)
  if not (PEL.Awards and PEL.Awards.canEdit and PEL.Awards.canEdit()) then
    PEL:Print("Only the master looter, or an officer outside a group, can edit prio.")
    return false
  end
  P.store()[tonumber(itemId)] = nil
  PEL:Audit("prio_clear", { item = itemId })
  PEL:Fire("DATA")
  return true
end
