-- Bis.lua: derive loot prio from best-in-slot lists.
-- BiS data is pasted as CSV or | lines, one row per listed item:
--     class, spec, slot, rank, itemId [, source] [, list]
--     DRUID, Feral, Head, BiS, 278488, The Wild King, Phase 1
-- Ranks are the ones Wowhead uses: BiS, Alternative BiS (or Alt), Great, Good, Option.
-- Prio for a dropped item is built from the specs that list it: BiS first, then
-- Alternative, and so on down to the lowest rank the officers choose.
-- Prio entered by hand always wins over what is derived here.
local _, PEL = ...
PEL = PEL or (_G.PEL_TEST or {})

local B = {}
PEL.Bis = B

B.RANKS = { "BIS", "ALT", "GREAT", "GOOD", "OPTION" }
B.RANK_LABEL = { "BiS", "Alternative BiS", "Great", "Good", "Option" }
local RANK_ALIASES = {
  BIS = 1, ["BEST IN SLOT"] = 1, ["BIS 1"] = 1,
  ALT = 2, ALTERNATIVE = 2, ["ALT BIS"] = 2, ["ALTERNATIVE BIS"] = 2, ["ALTERNATE BIS"] = 2,
  GREAT = 3, GOOD = 4, OPTION = 5,
}

local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end

local function split(line)
  local sep = line:find("|", 1, true) and "|" or (line:find("\t", 1, true) and "\t" or ",")
  local f = {}
  for part in (line .. sep):gmatch("(.-)" .. (sep == "|" and "%|" or sep)) do f[#f + 1] = trim(part) end
  return f
end

-- Returns entries and errors. Header rows and # comments are skipped.
function B.parse(text)
  local P = PEL.Prio
  local entries, errors = {}, {}
  local n = 0
  for raw in ((text or "") .. "\n"):gmatch("(.-)\r?\n") do
    n = n + 1
    local line = trim(raw)
    if line ~= "" and line:sub(1, 1) ~= "#" then
      local f = split(line)
      local class = P.classOf(f[1])
      local rank = RANK_ALIASES[(f[4] or ""):upper()]
      local id = P.itemIdFrom(f[5])
      if not class and not rank and not id then
        if n > 1 then errors[#errors + 1] = "line " .. n .. ": not a BiS row" end
      elseif not class then errors[#errors + 1] = "line " .. n .. ": unknown class '" .. tostring(f[1]) .. "'"
      elseif not rank then errors[#errors + 1] = "line " .. n .. ": unknown rank '" .. tostring(f[4]) .. "' (use BiS, Alt, Great, Good or Option)"
      elseif not id then errors[#errors + 1] = "line " .. n .. ": no item id"
      else
        entries[#entries + 1] = { c = class, s = (f[2] ~= "" and f[2]) or nil, slot = f[3], r = rank, id = id,
                                  src = (f[6] ~= "" and f[6]) or nil, l = (f[7] ~= "" and f[7]) or nil }
      end
    end
  end
  return entries, errors
end

function B.cfg()
  PEL.state.bisCfg = PEL.state.bisCfg or { maxRank = 3, bySpec = false }
  if PEL.state.bisCfg.gear == nil then PEL.state.bisCfg.gear = true end
  return PEL.state.bisCfg
end

function B.store()
  PEL.state.bis = PEL.state.bis or {}
  return PEL.state.bis
end

local cache = { src = nil, n = nil, key = nil, index = nil }
local function index()
  local list, cfg = B.store(), B.cfg()
  local key = cfg.maxRank .. (cfg.bySpec and "s" or "c")
  if cache.src == list and cache.n == #list and cache.key == key and cache.index then return cache.index end
  local idx = {}
  for _, e in ipairs(list) do
    if e.r <= cfg.maxRank then
      local who = (cfg.bySpec and e.s) and (e.c .. ":" .. e.s) or e.c
      local t = idx[e.id] or {}
      idx[e.id] = t
      if not t[who] or e.r < t[who] then t[who] = e.r end   -- each class or spec counts at its best rank
    end
  end
  cache.src, cache.n, cache.key, cache.index = list, #list, key, idx
  return idx
end

-- Derived prio for an item: { prio = tiers, derived = true } or nil if no list mentions it.
function B.derive(itemId)
  local t = index()[tonumber(itemId)]
  if not t then return nil end
  local byRank = {}
  for who, r in pairs(t) do
    byRank[r] = byRank[r] or {}
    table.insert(byRank[r], who)
  end
  local tiers = {}
  for r = 1, 5 do
    if byRank[r] then
      table.sort(byRank[r])
      tiers[#tiers + 1] = byRank[r]
    end
  end
  return { prio = tiers, derived = true }
end

function B.count()
  return #B.store()
end

-- mode "merge" replaces rows for the same class, spec, slot and list; "replace" archives the old data.
function B.apply(entries, mode)
  if not (PEL.Awards and PEL.Awards.canEdit and PEL.Awards.canEdit()) then
    PEL:Print("Only the master looter, or an officer outside a group, can import BiS lists.")
    return false
  end
  local st = PEL.state
  if mode == "replace" then
    st.bisArchive = st.bisArchive or {}
    st.bisArchive[#st.bisArchive + 1] = { t = time(), by = PEL:Me(), bis = st.bis }
    st.bis = {}
  end
  local store = B.store()
  if mode ~= "replace" then
    local replaced = {}
    for _, e in ipairs(entries) do replaced[table.concat({ e.c, e.s or "", e.l or "" }, "|")] = true end
    local kept = {}
    for _, e in ipairs(store) do
      if not replaced[table.concat({ e.c, e.s or "", e.l or "" }, "|")] then kept[#kept + 1] = e end
    end
    st.bis = kept
    store = st.bis
  end
  for _, e in ipairs(entries) do store[#store + 1] = e end
  PEL:Audit("bis_import", { rows = #entries, mode = mode, total = #store })
  PEL:Fire("DATA")
  return true
end

function B.setMaxRank(r)
  if not PEL:CanEditRules() then PEL:Print("Only the master looter can change this.") return false end
  B.cfg().maxRank = math.max(1, math.min(5, r))
  PEL:Audit("bis_cfg", { maxRank = B.cfg().maxRank })
  PEL:Fire("DATA")
  return true
end

function B.setBySpec(on)
  if not PEL:CanEditRules() then PEL:Print("Only the master looter can change this.") return false end
  B.cfg().bySpec = on and true or false
  PEL:Audit("bis_cfg", { bySpec = B.cfg().bySpec })
  PEL:Fire("DATA")
  return true
end

-- Items that have derived prio, for the list view.
function B.items()
  local out = {}
  for id in pairs(index()) do out[#out + 1] = id end
  table.sort(out)
  return out
end

-- Which BiS rows mention an item (for the tooltip-style detail).
function B.rowsFor(itemId)
  local out = {}
  for _, e in ipairs(B.store()) do if e.id == tonumber(itemId) then out[#out + 1] = e end end
  return out
end

----------------------------------------------------------------------
-- OneForAll: read its BiS lists straight from the loaded addon.
-- Shape (confirmed in game): OneForAll.BIS_LISTS[CLASS][spec][phase][slot] = { itemId, ... }
-- in rank order. Phases are "preraid" and "t1". A negative id marks the top pick; the
-- sign is dropped here.
----------------------------------------------------------------------
-- List position to rank: 1 = BiS, 2 = Alternative, 3-5 = Great, 6-8 = Good, 9+ = Option.
function B.rankForPosition(pos)
  if pos <= 1 then return 1 elseif pos == 2 then return 2 elseif pos <= 5 then return 3 elseif pos <= 8 then return 4 end
  return 5
end

function B.oneForAllLists()
  local ofa = _G.OneForAll
  if type(ofa) == "table" and type(ofa.BIS_LISTS) == "table" then return ofa.BIS_LISTS end
end

-- phases: list such as { "t1" }. Returns entries, summary or nil, reason.
function B.pull(phases)
  local lists = B.oneForAllLists()
  if not lists then return nil, "OneForAll is not loaded (or has no BiS lists). Enable it and /reload." end
  phases = phases or { "t1" }
  local entries, specs, ids = {}, 0, {}
  for classKey, bySpec in pairs(lists) do
    local class = PEL.Prio.classOf(tostring(classKey))
    if class and type(bySpec) == "table" then
      for spec, byPhase in pairs(bySpec) do
        local used = false
        for _, phase in ipairs(phases) do
          local slots = type(byPhase) == "table" and byPhase[phase]
          if type(slots) == "table" then
            for slot, items in pairs(slots) do
              if type(items) == "table" then
                for pos, raw in ipairs(items) do
                  local id = type(raw) == "number" and math.abs(raw) or nil
                  if id and id > 0 then
                    entries[#entries + 1] = { c = class, s = tostring(spec), slot = tostring(slot), r = B.rankForPosition(pos), p = pos, id = id, l = phase, src = "OneForAll" }
                    ids[id] = true
                    used = true
                  end
                end
              end
            end
          end
        end
        if used then specs = specs + 1 end
      end
    end
  end
  local distinct = 0
  for _ in pairs(ids) do distinct = distinct + 1 end
  return entries, { rows = #entries, specs = specs, items = distinct }
end

-- Bundled rows from WoWSims Forever gear sets (MIT, see LICENSE-WoWSims.txt).
-- Sets with position 1 are the main sets, 2 alternates, 6 budget sets (below the default rank cut-off).
function B.pullSims()
  local data = PEL.BisSimsData
  if type(data) ~= "table" or #data == 0 then return nil, "The bundled WoWSims data is missing." end
  local entries, specs, ids, seenSpec = {}, 0, {}, {}
  for _, r in ipairs(data) do
    entries[#entries + 1] = { c = r[1], s = r[2], slot = r[3], r = B.rankForPosition(r[4]), p = r[4], id = r[5], l = r[6], src = "WoWSims Forever" }
    ids[r[5]] = true
    local k = r[1] .. r[2] .. r[6]
    if not seenSpec[k] then seenSpec[k] = true specs = specs + 1 end
  end
  local distinct = 0
  for _ in pairs(ids) do distinct = distinct + 1 end
  return entries, { rows = #entries, specs = specs, items = distinct }
end

----------------------------------------------------------------------
-- Does this player still need the item? Compares what they wear in the slot with
-- where the item sits in their class's list.
-- Returns true (an upgrade), false (they have it or better), or nil (no list or no gear data).
----------------------------------------------------------------------
local posCache = { src = nil, n = nil, map = nil }
local function posOf(e) return e.p or (e.r * 3) end
local function positions()
  local list = B.store()
  if posCache.src == list and posCache.n == #list and posCache.map then return posCache.map end
  local map = {}
  for _, e in ipairs(list) do
    local k = table.concat({ e.c, e.s or "", e.l or "", (e.slot or ""):lower(), e.id }, "|")
    if not map[k] or posOf(e) < map[k] then map[k] = posOf(e) end
  end
  posCache.src, posCache.n, posCache.map = list, #list, map
  return map
end

function B.needs(name, itemId)
  local pl = PEL.state.players[name]
  if not pl or not pl.class then return nil end
  local snap = PEL.Gear and PEL.Gear.get(name)
  if not snap then return nil, "no gear data" end
  local cfg = B.cfg()
  local map = positions()
  local seen, upgrade = false, false
  for _, e in ipairs(B.rowsFor(itemId)) do
    local specOk = true
    if cfg.bySpec and pl.spec and e.s then specOk = (e.s:lower() == pl.spec:lower()) end
    if e.c == (pl.class or ""):upper() and specOk and e.r <= cfg.maxRank then
      local inv = PEL.Gear.SLOTS[(e.slot or ""):lower()]
      if inv then
        seen = true
        local cur = snap.slots[inv] or 0
        local pc
        if cur == 0 then pc = 1000
        else pc = map[table.concat({ e.c, e.s or "", e.l or "", (e.slot or ""):lower(), cur }, "|")] or 500 end
        if pc > posOf(e) then upgrade = true end
      end
    end
  end
  if not seen then return nil end
  return upgrade
end

-- Players in `present` who should be dropped from prio for this item.
function B.skipList(itemId, present)
  local skip = {}
  if not B.cfg().gear then return skip end
  for _, name in ipairs(present or {}) do
    if B.needs(name, itemId) == false then skip[name] = true end
  end
  return skip
end

function B.setGear(on)
  if not PEL:CanEditRules() then PEL:Print("Only the master looter can change this.") return false end
  B.cfg().gear = on and true or false
  PEL:Audit("bis_cfg", { gear = B.cfg().gear })
  PEL:Fire("DATA")
  return true
end
