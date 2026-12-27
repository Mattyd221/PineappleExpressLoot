-- Awards.lua: record, edit and void awards, adjust plus ones, and reset wins.
-- Nothing is ever deleted. A voided award stays in the log, marked void, and its
-- effect on plus ones and weeks is reversed. Resets archive first (see Rules.reset).
local _, PEL = ...
PEL = PEL or (_G.PEL_TEST or {})
-- This client may only have C_Item.GetItemInfo (the global was removed); look both up at call time.
local function GetItemInfo(...) local f = _G.GetItemInfo or (C_Item and C_Item.GetItemInfo) if f then return f(...) end end
local R, U = PEL.Rules, PEL.Util

local A = {}
PEL.Awards = A

A.KINDS = { "RESERVE", "MS", "OS", "TM" }

local function winField(kind, category)
  if kind == "RESERVE" then return "reserve"
  elseif kind == "OS" then return "os"
  elseif kind == "TM" then return "tm"
  elseif kind == "DE" then return nil   -- disenchanted: no win counted
  else return (category == "weapon") and "msWeapon" or "msArmor" end
end

-- Category from the client when the caller doesn't know it.
function A.categoryFor(itemId)
  if GetItemInfo then
    local _, _, _, _, _, _, _, _, equipLoc = GetItemInfo(itemId)
    if equipLoc then return R.categoryOf(equipLoc) or "armor" end
  end
  return "armor"
end

-- Awards and plus ones are edited by the master looter only; everyone else reads
-- them (the master looter's copy reaches the group through live sharing).
-- Outside any group nobody is master looter, so an officer may fix things solo.
function A.canEdit()
  if PEL:IsMasterLooter() then return true end
  local grouped = IsInGroup and IsInGroup()
  return (not grouped and PEL:IsOfficer()) and true or false
end
local function needOfficer()
  if A.canEdit() then return true end
  PEL:Print("Only the master looter can change awards and plus ones.")
  return false
end

-- Record an award. Used by the award flow and by manual entry.
-- Someone who never reserved isn't on the roster yet: add them the way a Softres
-- import does (Dabber, class from the group when the game knows it).
function A.ensurePlayer(name)
  local state = PEL.state
  local canon = PEL:Canonical(name)
  if not canon or canon == "" then return nil end
  if state.players[canon] then return canon end
  canon = canon:gsub("%-.*$", "")
  local class
  if PEL.Trade and PEL.Trade.UnitFor and UnitClass then
    local unit = PEL.Trade:UnitFor(canon)
    if unit then class = select(2, UnitClass(unit)) end
  end
  R.addPlayer(state, canon, { class = class })
  PEL:BuildNameIndex()
  PEL:Audit("roster_add", { player = canon, why = "award" })
  return canon
end

function A:Add(name, itemId, kind, category, note, extra)
  -- In a group, only the master looter may record awards so shared state never diverges.
  if (IsInGroup and IsInGroup()) and not A.canEdit() then
    PEL:Print("While in a group, only the master looter can record awards.")
    return nil, "not master looter"
  end
  local state = PEL.state
  local canon = PEL:Canonical(name)
  if not state.players[canon] then canon = A.ensurePlayer(name) end
  if not canon or not state.players[canon] then return nil, "unknown player" end
  kind = (kind or "MS"):upper()
  category = category or A.categoryFor(itemId)
  extra = extra or {}
  R.recordWin(state, canon, { id = tonumber(itemId), category = category }, kind, note,
    extra.skipWins and { skipWins = true } or nil)
  local e = state.log[#state.log]
  state.nextId = (state.nextId or 0) + 1
  e.id, e.t, e.by = state.nextId, extra.t or time(), PEL:Me()
  e.uid = string.format("%d:%s:%d", e.t, e.by or "", e.id)
  e.category, e.field, e.winsWeek = category, winField(kind, category), extra.winsWeek or state.winsWeek
  if extra.editedFrom ~= nil then e.editedFrom = extra.editedFrom end
  if extra.rolls ~= nil then e.rolls = extra.rolls end
  if extra.given ~= nil then e.given = extra.given end
  if extra.waiting ~= nil then e.waiting = extra.waiting end
  PEL:Audit("award", { id = e.id, player = canon, item = itemId, kind = kind })
  PEL:Fire("DATA")
  if PEL.Live and PEL.Live.flushSoon then PEL.Live.flushSoon() end
  return e
end

-- Change the weeks counted for a player's reserved item. Same rule as award
-- edits (Brenden, Dec 22): the master looter, or an officer outside any group. Logged; reaches the group through live sharing.
function A:SetWeeks(name, itemId, n)
  if not A.canEdit() then PEL:Print("Only the master looter, or an officer outside a group, can change reserve weeks.") return false end
  local old, new = R.setWeeks(PEL.state, name, itemId, n)
  if not old then if new then PEL:Print(new) end return false end
  if old ~= new then
    PEL:Audit("weeks_set", { player = name, item = tonumber(itemId), from = old, to = new })
    PEL:Fire("DATA")
  end
  return true, new
end

function A:ById(id)
  for _, e in ipairs(PEL.state.log) do
    if e.type == "win" and e.id == tonumber(id) then return e end
  end
end

-- True if an award belongs to the current winsWeek (so its win is reflected in state.wins).
local function isCurrentWinsWeek(e)
  local ww = PEL.state and PEL.state.winsWeek
  if not ww or not e then return true end
  if e.winsWeek then return e.winsWeek == ww end
  if not e.t then return true end
  return U.weekId(e.t) == ww
end

A.isCurrentWeek = isCurrentWinsWeek

-- Reverse an award's effect and mark it void.
-- Prior-week awards do not touch current-week wins (+1s), but cumulative reserve weeks spent are always refunded.
function A:Void(e, skipUnqueue)
  if not needOfficer() then return false end
  if not e or e.void then return false end
  local state = PEL.state
  local curWeek = isCurrentWinsWeek(e)
  local w = state.wins[e.name]
  if curWeek and w and e.field then w[e.field] = math.max((w[e.field] or 0) - 1, 0) end
  if (e.weeks or 0) > 0 and e.kind ~= "TM" and e.kind ~= "DE" and state.spent[e.name] then
    state.spent[e.name][e.item] = math.max((state.spent[e.name][e.item] or 0) - e.weeks, 0)
  end
  e.void = true
  if not skipUnqueue and not e.given and PEL.Trade and PEL.Trade.Unqueue then PEL.Trade:Unqueue(e.name, e.item) end
  PEL:Audit("void", { id = e.id, player = e.name })
  PEL:Fire("DATA")
  if PEL.Live and PEL.Live.flushSoon then PEL.Live.flushSoon() end
  return true
end

-- Change who won it, or the type. Done as void + new award so both are in history.
-- The new award keeps the original date and rolls, and an item still waiting to be
-- traded waits for the new winner instead. Prior-week edits leave current-week wins untouched
-- while refunding the old winner's spent weeks and spending the new winner's weeks.
function A:Change(e, newName, newKind)
  if not needOfficer() then return nil end
  if not e or e.void then return nil, "already void" end
  local canon = PEL:Canonical(newName or e.name)
  if not PEL.state.players[canon] then canon = A.ensurePlayer(newName or e.name) end
  if not canon or not PEL.state.players[canon] then return nil, "unknown player" end
  local moved = canon ~= e.name
  local kind = newKind or e.kind
  local curWeek = A.isCurrentWeek(e)
  -- a reserve win passed to someone who didn't reserve it is a main spec win for them
  if not newKind and moved and kind == "RESERVE" and not (PEL.state.active[canon] and PEL.state.active[canon][e.item]) then kind = "MS" end
  local queued = (not e.given) and PEL.Trade and PEL.Trade:Unqueue(e.name, e.item) or nil
  if not self:Void(e, true) then
    if queued and PEL.Trade then PEL.Trade:Queue(e.name, e.item, queued.link) end
    return nil, "could not change it"
  end
  local extra = {
    editedFrom = e.id,
    t = e.t,
    rolls = e.rolls,
    skipWins = not curWeek,
    winsWeek = not curWeek and (e.winsWeek or U.weekId(e.t)) or nil,
  }
  if not moved then
    extra.given, extra.waiting = e.given, e.waiting
    if (e.waiting or queued) and PEL.Trade then PEL.Trade:Queue(canon, e.item, queued and queued.link) end
  else
    if e.waiting or queued then
      extra.waiting = true
      if PEL.Trade then PEL.Trade:Queue(canon, e.item, queued and queued.link) end
    elseif e.given and time() - (e.t or 0) > 14 * 3600 then
      extra.given = "manual"   -- an old award put right: nothing left to hand over
    end
  end
  local n = self:Add(canon, e.item, kind, e.category, "edited from #" .. tostring(e.id), extra)
  if not n then return nil, "could not add it" end
  return n
end

-- Give an award to someone else in one step, keeping its type where it still fits.
function A:ChangeWinner(e, name)
  local from = e and e.name
  local n, why = self:Change(e, name)
  if n then PEL:Print((n.name == from and "Still " or "Changed the winner to ") .. n.name .. ".")
  else PEL:Print("Could not change the winner: " .. tostring(why or "only the master looter can") .. ".") end
  return n, why
end

-- Everyone who has won this item, newest first: { { name, t, kind }, ... }. Reads
-- the award log and the history added from the website (Sync). Disenchants and
-- removed awards don't count.
function A.winners(itemId)
  itemId = tonumber(itemId)
  local out, seen, removed = {}, {}, {}
  if not itemId then return out end
  local function sig(e) return U.fullKey(e.name or "") .. "|" .. tostring(e.t) end
  local log = PEL.state and PEL.state.log or {}
  for _, e in ipairs(log) do if e.type == "win" and e.void and e.item == itemId then removed[sig(e)] = true end end
  local function add(e)
    if e.void or e.kind == "DE" or tonumber(e.item) ~= itemId or not e.name then return end
    local k = sig(e)
    if seen[k] then return end
    seen[k] = true
    out[#out + 1] = { name = e.name, t = tonumber(e.t), kind = e.kind }
  end
  for _, e in ipairs(log) do if e.type == "win" then add(e) end end
  for _, e in ipairs((PEL.db and PEL.db.history) or {}) do if not removed[sig(e)] then add(e) end end
  table.sort(out, function(a, b)
    if (a.t or 0) ~= (b.t or 0) then return (a.t or 0) > (b.t or 0) end
    return a.name < b.name
  end)
  return out
end

-- Clear every award (Distribution > All awards). Each one is voided the same
-- way as a single edit: current-week win counts go back down and weeks a reserve win
-- used come back. The entries stay in the log marked void, so it's audited.
function A:ClearAwards()
  if not needOfficer() then return false end
  local n = 0
  for _, e in ipairs(PEL.state.log) do
    if e.type == "win" and not e.void then
      local curWeek = isCurrentWinsWeek(e)
      local w = PEL.state.wins[e.name]
      if curWeek and w and e.field then w[e.field] = math.max((w[e.field] or 0) - 1, 0) end
      if (e.weeks or 0) > 0 and e.kind ~= "TM" and e.kind ~= "DE" and PEL.state.spent[e.name] then
        PEL.state.spent[e.name][e.item] = math.max((PEL.state.spent[e.name][e.item] or 0) - e.weeks, 0)
      end
      e.void = true
      if not e.given and PEL.Trade and PEL.Trade.Unqueue then PEL.Trade:Unqueue(e.name, e.item) end
      n = n + 1
    end
  end
  PEL:Audit("awards_clear", { count = n })
  PEL:Fire("DATA")
  if PEL.Live and PEL.Live.flushSoon then PEL.Live.flushSoon() end
  return true, n
end

-- Non-void wins, newest first.
function A:Entries()
  local out = {}
  for _, e in ipairs(PEL.state.log) do
    if e.type == "win" and not e.void then out[#out + 1] = e end
  end
  table.sort(out, function(a, b)
    if (a.t or 0) ~= (b.t or 0) then return (a.t or 0) > (b.t or 0) end
    return (a.id or 0) > (b.id or 0)
  end)
  return out
end

-- Most recent non-void win of a kind for a player ("MS", "OS", "TM"); MS includes reserve wins.
function A:Last(name, kind)
  local best
  for _, e in ipairs(PEL.state.log) do
    if e.type == "win" and not e.void and e.name == name then
      local k = (e.kind == "RESERVE") and "MS" or e.kind
      if k == kind and (not best or (e.t or 0) >= (best.t or 0)) then best = e end
    end
  end
  return best
end

-- Where a player's +1 comes from. what is the ranking's note without the "+1 ":
-- "off spec", "armor" or "weapon" (trinkets count as weapons). Returns this week's awards behind it
-- (newest first), and how many more were added by hand in Fix +1s.
function A.plusFrom(name, what)
  local field = (what == "off spec") and "os" or winField("MS", what)
  local w = PEL.state.wins[name]
  local n = w and w[field] or 0
  local out = {}
  if n <= 0 then return out, 0 end
  for _, e in ipairs(A:Entries()) do
    if #out >= n then break end   -- older wins than the count were reset or taken off
    if e.name == name and isCurrentWinsWeek(e) and (e.field or winField(e.kind, e.category)) == field then out[#out + 1] = e end
  end
  return out, n - #out
end

-- Plus ones: direct edit of a player's counters. which = "armor", "weapon" or "os".
function A:AdjustPlusOne(name, which, delta)
  if not needOfficer() then return false end
  local canon = PEL:Canonical(name)
  local w = PEL.state.wins[canon]
  if not w then PEL:Print(name .. " is not on the roster.") return false end
  local field = (which == "weapon" and "msWeapon") or (which == "os" and "os") or "msArmor"
  local old = w[field] or 0
  w[field] = math.max(old + delta, 0)
  PEL.state.log[#PEL.state.log + 1] = { type = "adjust", name = canon, field = field, from = old, to = w[field], t = time(), by = PEL:Me() }
  PEL:Audit("plusone", { player = canon, field = field, from = old, to = w[field] })
  PEL:Fire("DATA")
  return true
end

-- Reset one player's plus ones (wins), optionally their weeks too. History is archived.
function A:ResetPlayer(name, withWeeks)
  if not needOfficer() then return false end
  local canon = PEL:Canonical(name)
  if not PEL.state.players[canon] then PEL:Print(name .. " is not on the roster.") return false end
  R.reset(PEL.state, { canon }, { wins = true, weeks = withWeeks and true or false, label = "Reset by " .. PEL:Me() })
  PEL:Audit("reset_player", { player = canon, weeks = withWeeks and true or false })
  PEL:Fire("DATA")
  return true
end

----------------------------------------------------------------------
-- Roster (Reserves > Roster): add, rename, change class, remove, clear.
-- Same rule as awards: the master looter, or an officer outside a group.
----------------------------------------------------------------------
A.CLASSES = { "DRUID", "HUNTER", "MAGE", "PALADIN", "PRIEST", "ROGUE", "SHAMAN", "WARLOCK", "WARRIOR" }
local CLASS_OK = {}
for _, c in ipairs(A.CLASSES) do CLASS_OK[c] = true end

-- "  form issues " -> "Form Issues"
local function cleanName(name)
  name = tostring(name or ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
  name = name:gsub("(%a)([%w']*)", function(a, b) return a:upper() .. b:lower() end)
  return name
end
A.cleanName = cleanName

local function rosterDone(action, detail)
  PEL:Audit(action, detail)
  PEL:BuildNameIndex()
  PEL:Fire("DATA")
  return true
end

function A:AddPlayer(name, class)
  if not needOfficer() then return false end
  name, class = cleanName(name), tostring(class or ""):upper()
  if name == "" then return false, "Enter a name." end
  if class ~= "" and not CLASS_OK[class] then return false, "Unknown class." end
  local existing = PEL.fullNameIndex and PEL.fullNameIndex[U.fullKey(name)]
  if existing then return false, existing .. " is already on the roster." end
  R.addPlayer(PEL.state, name, { class = class ~= "" and class or nil })
  return rosterDone("roster_add", { player = name, class = class })
end

-- Save the edit card: a new name and/or class for a player on the roster.
function A:EditPlayer(name, newName, class)
  if not needOfficer() then return false end
  local pl = PEL.state.players[name]
  if not pl then return false, name .. " is not on the roster." end
  newName, class = cleanName(newName), tostring(class or ""):upper()
  if newName == "" then return false, "Enter a name." end
  if class ~= "" and not CLASS_OK[class] then return false, "Unknown class." end
  if newName ~= name then
    -- another spelling of someone else (same first word) would merge two people
    local other = PEL.fullNameIndex and PEL.fullNameIndex[U.fullKey(newName)]
    if other and other ~= name then return false, other .. " is already on the roster." end
    local ok, why = R.renamePlayer(PEL.state, name, newName)
    if not ok then return false, why end
    if PEL.Trade and PEL.Trade.MigratePending then PEL.Trade:MigratePending(name, newName) end
    for _, h in ipairs((PEL.db and PEL.db.history) or {}) do
      if h.name == name then h.name = newName end
    end
  end
  PEL.state.players[newName].class = class ~= "" and class or nil
  return rosterDone("roster_edit", { player = name, name = newName, class = class })
end

function A:RemovePlayer(name)
  if not needOfficer() then return false end
  if not R.removePlayer(PEL.state, name, "Removed by " .. PEL:Me()) then return false, name .. " is not on the roster." end
  return rosterDone("roster_remove", { player = name })
end

-- Everyone off the roster (a fresh start). Awards stay in the log.
function A:ClearRoster()
  if not needOfficer() then return false end
  local names = {}
  for n in pairs(PEL.state.players) do names[#names + 1] = n end
  for _, n in ipairs(names) do R.removePlayer(PEL.state, n, "Roster cleared by " .. PEL:Me()) end
  PEL.state.active, PEL.state.counted = {}, {}
  return rosterDone("roster_clear", { count = #names })
end

-- Reset everyone's wins and plus ones now. Reserve weeks and this week's
-- reserves are never touched (Brenden, Dec 22: "reserves are key week to week").
function A:NewTier(label)
  if not needOfficer() then return false end
  R.reset(PEL.state, nil, { wins = true, weeks = false, label = label or ("Wins reset by " .. PEL:Me()) })
  PEL:Audit("reset_all_wins", { label = label })
  PEL:Fire("DATA")
  return true
end

----------------------------------------------------------------------
-- Wins and plus ones count for one raid week (Brenden, Dec 22): when a new
-- week starts (U.weekId: Tuesday 14:00 UTC, the same week as Softres weeks) every
-- player's wins go back to 0. Reserve weeks carry over. state.winsWeek says
-- which week the counters belong to.
-- The first time (no winsWeek yet) the counters are rebuilt from this week's
-- awards. Never mid-raid: while in a raid with an award in the last 8 hours,
-- the old week's counters stay until the raid is over.
----------------------------------------------------------------------
function A.RollWeek(now)
  local st = PEL.state
  if not st or not st.wins then return false end
  now = now or time()
  local week = U.weekId(now)
  if st.winsWeek == week then return false end
  -- A version before 1.0.33 already started the coming week (it reset Monday 00:00 UTC):
  -- keep its count instead of clearing it a second time.
  if st.winsWeek and st.winsWeek == U.weekId(now + 7 * 86400) then return false end
  if st.winsWeek and IsInRaid and IsInRaid() then
    -- Scan all non-void wins (st.log is not guaranteed chronological after Change() or Sync.apply()).
    for i = #st.log, 1, -1 do
      local e = st.log[i]
      if e.type == "win" and not e.void and e.t and now - e.t < 8 * 3600 then
        return false
      end
    end
  end
  local first = st.winsWeek == nil
  for name, w in pairs(st.wins) do
    for k in pairs(w) do w[k] = 0 end
    w.msArmor, w.msWeapon, w.reserve, w.os, w.tm = 0, 0, 0, 0, 0
  end
  if first then
    -- this week's awards so far still count
    for _, e in ipairs(st.log) do
      if e.type == "win" and not e.void and e.t and e.field and U.weekId(e.t) == week then
        local w = st.wins[e.name]
        if w then w[e.field] = (w[e.field] or 0) + 1 end
      end
    end
  end
  st.winsWeek = week
  -- Automatic weekly housekeeping shouldn't inflate state.rev on a solo/offline officer
  -- ahead of an active raid Master Looter.
  if PEL.Live then PEL.Live._suppressRev = true end
  PEL:Fire("DATA")
  if PEL.Live then PEL.Live._suppressRev = false end
  return true
end
