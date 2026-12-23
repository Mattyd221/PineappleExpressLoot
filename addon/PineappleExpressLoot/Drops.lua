-- Drops.lua: raid loot drop tracking, per-corpse high-water deduplication,
-- boss & raid lockout attribution, combat/secret-value taint protection,
-- and 1-to-1 outcome resolution against awards and held tradable bags.
local _, PEL = ...
PEL = PEL or (_G.PEL_TEST or {})
local U = PEL.Util

local D = {}
PEL.Drops = D

D.MAX_DROPS = 1000
D.MAX_AGE_DAYS = 90
D.SEEN_TTL = 24 * 3600
D.BOSS_WINDOW = 300          -- seconds after boss kill to attribute boss/chest loot
D.BACKFILL_WINDOW = 900      -- seconds after drop to backfill newly-assigned lockoutId

local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
local fmtDate = function(fmt, t)
  local fn = date or (os and os.date)
  return fn and fn(fmt, t) or ""
end

local lastBoss = nil          -- { name, zone, t }
local pendingRaidInfo = false
local pendingFlush = false
local lastRaidInfoReq = 0

local function inCombat()
  return InCombatLockdown and InCombatLockdown() and true or false
end

local function isHidden(...)
  return U and U.hidden and U.hidden(...) or false
end

local function safeVal(v)
  if isHidden(v) then return nil end
  return v
end

local function safeStr(v)
  v = safeVal(v)
  if type(v) == "string" and v ~= "" then return v end
  return nil
end

local function safeNum(v)
  v = safeVal(v)
  if type(v) == "number" then return v end
  return nil
end

----------------------------------------------------------------------
-- Settings (stored per-DB under PEL.db.settings.drops)
----------------------------------------------------------------------
local DEFAULTS = {
  enabled = true,
  minQuality = 4,       -- Epic+ default (2=Uncommon, 3=Rare, 4=Epic)
  includeTrash = true,  -- track both boss and raid trash drops by default
  worldBosses = true,   -- also record world bosses while in a raid group
}

function D.settings()
  if not PEL.db then return DEFAULTS end
  PEL.db.settings = PEL.db.settings or {}
  local s = PEL.db.settings.drops
  if type(s) ~= "table" then
    s = { enabled = DEFAULTS.enabled, minQuality = DEFAULTS.minQuality,
          includeTrash = DEFAULTS.includeTrash, worldBosses = DEFAULTS.worldBosses }
    PEL.db.settings.drops = s
  end
  if s.enabled == nil then s.enabled = DEFAULTS.enabled end
  if s.minQuality == nil then s.minQuality = DEFAULTS.minQuality end
  if s.includeTrash == nil then s.includeTrash = DEFAULTS.includeTrash end
  if s.worldBosses == nil then s.worldBosses = DEFAULTS.worldBosses end
  return s
end

function D.set(key, val)
  local s = D.settings()
  s[key] = val
  if PEL.Fire then PEL:Fire("DROPS") end
end

----------------------------------------------------------------------
-- Combat-safe raid info & change notification
----------------------------------------------------------------------
function D.requestRaidInfo()
  if not RequestRaidInfo then return false end
  if inCombat() then
    pendingRaidInfo = true
    return false
  end
  local now = (GetTime and GetTime()) or time()
  if now - lastRaidInfoReq < 5 then return false end
  lastRaidInfoReq = now
  pcall(RequestRaidInfo)
  return true
end

function D:NotifyChanged()
  if inCombat() then
    pendingFlush = true
    return false
  end
  if PEL.Fire then
    PEL:Fire("DATA")
    PEL:Fire("DROPS")
  end
  return true
end

function D:OnCombatEnd()
  if pendingRaidInfo then
    pendingRaidInfo = false
    D.requestRaidInfo()
  end
  if pendingFlush then
    pendingFlush = false
    if PEL.Fire then
      PEL:Fire("DATA")
      PEL:Fire("DROPS")
    end
  end
end

-- Test helper to inspect/reset internal state cleanly.
function D._state()
  return { lastBoss = lastBoss, pendingRaidInfo = pendingRaidInfo, pendingFlush = pendingFlush }
end
function D._reset()
  lastBoss = nil
  pendingRaidInfo = false
  pendingFlush = false
  lastRaidInfoReq = 0
end

----------------------------------------------------------------------
-- Zone, boss, and lockout detection (all secret-value guarded)
----------------------------------------------------------------------
local function currentZone()
  local name, instType
  if GetInstanceInfo then
    local ok, n, t = pcall(GetInstanceInfo)
    if ok then
      name = safeStr(n)
      instType = safeStr(t)
    end
  end
  if not name and GetRealZoneText then
    local ok, z = pcall(GetRealZoneText)
    if ok then name = safeStr(z) end
  end
  return name, instType
end

local function findLockoutId(zone)
  if not zone or not (GetNumSavedInstances and GetSavedInstanceInfo) then return nil end
  local okN, n = pcall(GetNumSavedInstances)
  n = okN and safeNum(n) or 0
  for i = 1, n do
    local ok, name, id, reset, _, locked, _, _, isRaid = pcall(GetSavedInstanceInfo, i)
    if ok and not isHidden(name, id, reset, locked, isRaid) then
      if name == zone and isRaid and (locked or (type(reset) == "number" and reset > 0)) then
        if id ~= nil and tostring(id) ~= "" and tostring(id) ~= "0" then
          return tostring(id)
        end
      end
    end
  end
  return nil
end

function D:OnEncounterEnd(encounterName, success)
  local okS = safeVal(success)
  if okS ~= 1 and okS ~= true then return false end
  local name = safeStr(encounterName)
  if not name then return false end
  local zone = currentZone()
  lastBoss = { name = name, zone = zone, t = time() }
  D.requestRaidInfo()
  return true
end

function D:OnBossKill(encounterName)
  local name = safeStr(encounterName)
  if not name then return false end
  local zone = currentZone()
  lastBoss = { name = name, zone = zone, t = time() }
  D.requestRaidInfo()
  return true
end

-- Backfill lockoutId on recent drops in the current raid once WoW finishes
-- updating GetSavedInstanceInfo after the first boss kill of a fresh lockout.
function D:BackfillLockout(now)
  if not PEL.state or type(PEL.state.drops) ~= "table" then return 0 end
  local zone, instType = currentZone()
  if not zone or instType ~= "raid" then return 0 end
  local lid = findLockoutId(zone)
  if not lid then return 0 end
  now = now or time()
  local changed = 0
  for _, d in ipairs(PEL.state.drops) do
    if d.zone == zone and not d.lockout and (now - (d.t or 0)) <= D.BACKFILL_WINDOW then
      d.lockout = lid
      changed = changed + 1
    end
  end
  if changed > 0 then self:NotifyChanged() end
  return changed
end

local function targetInfo()
  local tName, tClass, tDead, tExists
  if UnitExists then
    local ok, ex = pcall(UnitExists, "target")
    tExists = ok and safeVal(ex) and true or false
  end
  if tExists then
    if UnitName then
      local ok, n = pcall(UnitName, "target")
      tName = ok and safeStr(n) or nil
    end
    if UnitClassification then
      local ok, c = pcall(UnitClassification, "target")
      tClass = ok and safeStr(c) or nil
    end
    if UnitIsDead then
      local ok, dead = pcall(UnitIsDead, "target")
      tDead = ok and safeVal(dead) and true or false
    end
  end
  return tName, tClass, tDead, tExists
end

local function resolveContext(ctx, cfg)
  ctx = ctx or {}
  local now = ctx.now or time()
  local zone, instType = ctx.zone, ctx.instType
  if not zone or not instType then
    local z, it = currentZone()
    zone = zone or z
    instType = instType or it
  end
  local tName, tClass, tDead, tExists
  if ctx.boss == nil and ctx.isWorldBoss == nil then
    tName, tClass, tDead, tExists = targetInfo()
  end
  local isRaidInst = (instType == "raid")
  local isWorldBoss = ctx.isWorldBoss
  if isWorldBoss == nil then
    isWorldBoss = (not isRaidInst) and cfg.worldBosses and (IsInRaid and IsInRaid()) and (tClass == "worldboss")
  end
  if not isRaidInst and not isWorldBoss then return nil end

  zone = zone or (isWorldBoss and "World Boss" or "Raid")
  local lockout = ctx.lockout
  if lockout == nil and isRaidInst then lockout = findLockoutId(zone) end
  if lockout ~= nil then lockout = tostring(lockout) end

  local boss = ctx.boss
  if not boss then
    if isWorldBoss then
      boss = tName or (lastBoss and lastBoss.name) or "World Boss"
    elseif lastBoss and (now - (lastBoss.t or 0)) <= D.BOSS_WINDOW and (not lastBoss.zone or lastBoss.zone == zone) then
      if (not tExists) or (not tDead) or tClass == "worldboss" or (tName and tName == lastBoss.name) then
        boss = lastBoss.name
      else
        boss = "Trash"
      end
    elseif tClass == "worldboss" and tName then
      boss = tName
    else
      boss = "Trash"
    end
  end

  local day = ctx.day or fmtDate("%Y-%m-%d", now)
  return { now = now, day = day, zone = zone, instType = instType, lockout = lockout, boss = boss }
end

----------------------------------------------------------------------
-- Local corpse high-water cache (PEL.db.dropSeen, never synced)
----------------------------------------------------------------------
local function seenStore(now)
  if not PEL.db then return {} end
  PEL.db.dropSeen = PEL.db.dropSeen or {}
  local store = PEL.db.dropSeen
  for k, v in pairs(store) do
    if type(v) ~= "table" or (now - (v.at or 0)) > D.SEEN_TTL then
      store[k] = nil
    end
  end
  return store
end

local function isReserved(itemId)
  return PEL.Announce and PEL.Announce.reservers and #PEL.Announce.reservers(itemId) > 0
end

local function extractSources(it)
  local out = {}
  if type(it.sources) == "table" and #it.sources >= 1 then
    local i = 1
    while i <= #it.sources do
      local g = safeStr(it.sources[i])
      local c = safeNum(it.sources[i + 1])
      if g then
        out[#out + 1] = { guid = g, qty = (c and c > 0) and c or (safeNum(it.qty) or 1) }
      end
      i = i + 2
    end
  elseif it.guid then
    local g = safeStr(it.guid)
    if g then out[#out + 1] = { guid = g, qty = safeNum(it.qty) or 1 } end
  end
  return out
end

function D.prune(state, now)
  state = state or PEL.state
  if not state or type(state.drops) ~= "table" then return 0 end
  now = now or time()
  local cutoff = now - D.MAX_AGE_DAYS * 86400
  local removed = 0
  local out = {}
  for _, d in ipairs(state.drops) do
    if (d.t or 0) >= cutoff then
      out[#out + 1] = d
    else
      removed = removed + 1
    end
  end
  while #out > D.MAX_DROPS do
    table.remove(out, 1)
    removed = removed + 1
  end
  state.drops = out
  return removed
end

-- Record all qualifying items from a LOOT_OPENED snapshot before auto-loot runs.
-- Returns slotMap (slot -> newly created drop entry) and addedCount.
function D:RecordCorpse(slots, ctx)
  if not PEL.db or not PEL.state or type(slots) ~= "table" or #slots == 0 then return {}, 0 end
  local cfg = D.settings()
  if not cfg.enabled then return {}, 0 end

  local info = resolveContext(ctx, cfg)
  if not info then return {}, 0 end

  local st = PEL.state
  st.drops = st.drops or {}
  st.nextDropId = st.nextDropId or 0

  -- Build a deterministic fallback key in case GetLootSourceInfo is unavailable or secret.
  local allIds = {}
  for _, it in ipairs(slots) do
    local id = it and safeNum(it.itemId)
    if id then allIds[#allIds + 1] = id end
  end
  table.sort(allIds)
  local fallbackGuid = "fallback:" .. info.zone .. ":" .. info.boss .. ":" .. table.concat(allIds, ",")

  -- Group qualifying items by (corpseGuid, itemId) in this LOOT_OPENED snapshot.
  local grouped = {}     -- [guid][itemId] = { total, stacked, q, occs = { {slot, qty} } }
  local guidOrder = {}
  for _, it in ipairs(slots) do
    if type(it) == "table" then
      local itemId = safeNum(it.itemId)
      local quality = safeNum(it.quality) or 0
      local qty = safeNum(it.qty) or 1
      if qty < 1 then qty = 1 end
      if itemId then
        local res = isReserved(itemId)
        local passQual = (quality >= (cfg.minQuality or 4)) or res
        local passTrash = (info.boss ~= "Trash") or cfg.includeTrash or res
        if passQual and passTrash then
          local srcs = extractSources(it)
          if #srcs == 0 then
            srcs[1] = { guid = fallbackGuid, qty = qty }
          end
          for _, s in ipairs(srcs) do
            if not grouped[s.guid] then
              grouped[s.guid] = { order = {}, byItem = {} }
              guidOrder[#guidOrder + 1] = s.guid
            end
            local g = grouped[s.guid]
            local rec = g.byItem[itemId]
            if not rec then
              rec = { total = 0, stacked = false, q = quality, occs = {} }
              g.byItem[itemId] = rec
              g.order[#g.order + 1] = itemId
            end
            if s.qty > 1 or qty > 1 then rec.stacked = true end
            if quality > rec.q then rec.q = quality end
            rec.total = rec.total + s.qty
            rec.occs[#rec.occs + 1] = { slot = it.slot, qty = s.qty }
          end
        end
      end
    end
  end

  local store = seenStore(info.now)
  local slotDrops, added = {}, 0

  for _, guid in ipairs(guidOrder) do
    local g = grouped[guid]
    store[guid] = store[guid] or { at = info.now, counts = {} }
    local counts = store[guid].counts
    store[guid].at = info.now

    for _, itemId in ipairs(g.order) do
      local rec = g.byItem[itemId]
      local prev = counts[itemId] or 0
      local delta = rec.total - prev
      if delta > 0 then
        counts[itemId] = rec.total
        if not rec.stacked then
          -- Unstacked gear/tokens: record one separate row per copy so duplicate boss
          -- drops track their own winners 1-to-1.
          local startIdx = math.max(1, #rec.occs - delta + 1)
          for k = 1, delta do
            st.nextDropId = st.nextDropId + 1
            local entry = {
              id = st.nextDropId,
              t = info.now,
              day = info.day,
              zone = info.zone,
              lockout = info.lockout,
              boss = info.boss,
              item = itemId,
              qty = 1,
              q = rec.q,
            }
            st.drops[#st.drops + 1] = entry
            added = added + 1
            local occ = rec.occs[startIdx + k - 1]
            if occ and occ.slot ~= nil then slotDrops[occ.slot] = entry end
          end
        else
          -- Stacked item (e.g., 3x crafting mat): keep one entry with qty = delta.
          st.nextDropId = st.nextDropId + 1
          local entry = {
            id = st.nextDropId,
            t = info.now,
            day = info.day,
            zone = info.zone,
            lockout = info.lockout,
            boss = info.boss,
            item = itemId,
            qty = delta,
            q = rec.q,
          }
          st.drops[#st.drops + 1] = entry
          added = added + 1
          local occ = rec.occs[1]
          if occ and occ.slot ~= nil then slotDrops[occ.slot] = entry end
        end
      end
    end
  end

  if added > 0 then D.prune(st, info.now) end
  return slotDrops, added
end

function D:TagAutoLoot(entry, target)
  target = safeStr(target)
  if not entry or not target then return false end
  entry.auto = PEL.Canonical and PEL:Canonical(target) or target
  return true
end

----------------------------------------------------------------------
-- Formatting, Lockout Grouping, Boss Grouping, and 1-to-1 Outcomes
----------------------------------------------------------------------
function D.formatDay(day)
  if type(day) ~= "string" then return "" end
  local _, m, d = day:match("^(%d+)%-(%d+)%-(%d+)$")
  m, d = tonumber(m), tonumber(d)
  if m and d and MONTHS[m] then return MONTHS[m] .. " " .. d end
  return day
end

function D.lockoutKey(d)
  return tostring(d.zone or "Raid") .. "#" .. tostring(d.lockout or d.day or "unknown")
end

-- Returns raid lockouts newest-first for the left selector panel.
function D.lockouts(drops)
  drops = drops or (PEL.state and PEL.state.drops) or {}
  local byKey, list = {}, {}
  for _, d in ipairs(drops) do
    local key = D.lockoutKey(d)
    local lo = byKey[key]
    if not lo then
      lo = {
        key = key,
        zone = d.zone or "Raid",
        lockout = d.lockout,
        daySet = {},
        days = {},
        count = 0,
        firstT = d.t or 0,
        lastT = d.t or 0,
        drops = {},
      }
      byKey[key] = lo
      list[#list + 1] = lo
    end
    lo.count = lo.count + 1
    lo.drops[#lo.drops + 1] = d
    if (d.t or 0) < lo.firstT then lo.firstT = d.t or 0 end
    if (d.t or 0) > lo.lastT then lo.lastT = d.t or 0 end
    local day = d.day or fmtDate("%Y-%m-%d", d.t or 0)
    if day ~= "" and not lo.daySet[day] then
      lo.daySet[day] = true
      lo.days[#lo.days + 1] = day
    end
  end
  for _, lo in ipairs(list) do
    table.sort(lo.days)
    lo.daySet = nil
    if #lo.days == 0 then
      lo.dateText = ""
    elseif #lo.days == 1 then
      lo.dateText = D.formatDay(lo.days[1])
    else
      local first, last = lo.days[1], lo.days[#lo.days]
      local f1, f2 = first:match("^%d+%-(%d+)%-(%d+)$")
      local l1, l2 = last:match("^%d+%-(%d+)%-(%d+)$")
      if f1 and l1 and f1 == l1 then
        lo.dateText = D.formatDay(first) .. "-" .. tonumber(l2)
      else
        lo.dateText = D.formatDay(first) .. " - " .. D.formatDay(last)
      end
    end
  end
  table.sort(list, function(a, b)
    if a.lastT ~= b.lastT then return a.lastT > b.lastT end
    return a.key > b.key
  end)
  return list
end

-- Group a lockout's drops by boss in chronological kill order, with "Trash" at the bottom.
function D.byBoss(drops)
  local byName, list = {}, {}
  for _, d in ipairs(drops or {}) do
    local name = (d.boss and d.boss ~= "") and d.boss or "Trash"
    local g = byName[name]
    if not g then
      g = { boss = name, firstT = d.t or 0, drops = {} }
      byName[name] = g
      list[#list + 1] = g
    end
    if (d.t or 0) < g.firstT then g.firstT = d.t or 0 end
    g.drops[#g.drops + 1] = d
  end
  for _, g in ipairs(list) do
    table.sort(g.drops, function(a, b)
      if (a.t or 0) ~= (b.t or 0) then return (a.t or 0) < (b.t or 0) end
      return (a.id or 0) < (b.id or 0)
    end)
  end
  table.sort(list, function(a, b)
    local aTrash, bTrash = (a.boss == "Trash"), (b.boss == "Trash")
    if aTrash ~= bTrash then return not aTrash end
    if a.firstT ~= b.firstT then return a.firstT < b.firstT end
    return a.boss < b.boss
  end)
  return list
end

-- 1-to-1 outcome resolution: each award or held bag item can match at most one drop.
-- Returns a table keyed by drop.id -> { status = "auto"|"awarded"|"held"|"unclaimed", ... }.
function D.resolveOutcomes(drops, awards, held, now)
  now = now or time()
  local out = {}
  local ordered = {}
  for _, d in ipairs(drops or {}) do ordered[#ordered + 1] = d end
  table.sort(ordered, function(a, b)
    if (a.t or 0) ~= (b.t or 0) then return (a.t or 0) < (b.t or 0) end
    return (a.id or 0) < (b.id or 0)
  end)

  -- Index non-void win awards by itemId, oldest first.
  local awByItem = {}
  for _, e in ipairs(awards or {}) do
    if e.type == "win" and not e.void and e.item then
      local list = awByItem[e.item]
      if not list then list = {} awByItem[e.item] = list end
      list[#list + 1] = e
    end
  end
  for _, list in pairs(awByItem) do
    table.sort(list, function(a, b)
      if (a.t or 0) ~= (b.t or 0) then return (a.t or 0) < (b.t or 0) end
      return (a.id or 0) < (b.id or 0)
    end)
  end

  -- Index currently held tradable items by itemId.
  local heldByItem = {}
  for _, h in ipairs(held or {}) do
    if h.itemId and (h.left or 0) > 0 then
      local list = heldByItem[h.itemId]
      if not list then list = {} heldByItem[h.itemId] = list end
      list[#list + 1] = h
    end
  end

  local usedAward, usedHeld = {}, {}
  for _, d in ipairs(ordered) do
    local key = d.id or d
    if d.auto then
      out[key] = { status = "auto", who = d.auto, text = "Auto-looted to " .. d.auto }
    else
      local matched
      for _, e in ipairs(awByItem[d.item] or {}) do
        if not usedAward[e] then
          local dt = (e.t or 0) - (d.t or 0)
          if dt >= -300 and dt <= 14 * 3600 then
            usedAward[e] = true
            matched = { status = "awarded", award = e, who = e.name, kind = e.kind, given = e.given }
            break
          end
        end
      end
      if not matched and (now - (d.t or 0)) <= 4 * 3600 then
        for _, h in ipairs(heldByItem[d.item] or {}) do
          if not usedHeld[h] then
            usedHeld[h] = true
            matched = { status = "held", left = h.left, by = h.by }
            break
          end
        end
      end
      out[key] = matched or { status = "unclaimed", text = "Not awarded" }
    end
  end
  return out
end

function D:ClearLockout(lockoutKey)
  if not (PEL.CanEditRules and PEL:CanEditRules()) then
    if PEL.Print then PEL:Print("Only the master looter can clear raid drops.") end
    return false, 0
  end
  if not PEL.state or type(PEL.state.drops) ~= "table" then return true, 0 end
  local kept, removed = {}, 0
  for _, d in ipairs(PEL.state.drops) do
    if D.lockoutKey(d) == lockoutKey then
      removed = removed + 1
    else
      kept[#kept + 1] = d
    end
  end
  PEL.state.drops = kept
  if PEL.Audit then PEL:Audit("drops_clear", { lockout = lockoutKey, count = removed }) end
  self:NotifyChanged()
  return true, removed
end

----------------------------------------------------------------------
-- Events
----------------------------------------------------------------------
if CreateFrame then
  local f = CreateFrame("Frame")
  f:RegisterEvent("ENCOUNTER_END")
  f:RegisterEvent("BOSS_KILL")
  f:RegisterEvent("ZONE_CHANGED_NEW_AREA")
  f:RegisterEvent("PLAYER_ENTERING_WORLD")
  f:RegisterEvent("UPDATE_INSTANCE_INFO")
  f:RegisterEvent("PLAYER_REGEN_ENABLED")
  f:SetScript("OnEvent", function(_, event, a1, a2, a3, a4, a5)
    if event == "ENCOUNTER_END" then
      pcall(D.OnEncounterEnd, D, a2, a5)
    elseif event == "BOSS_KILL" then
      pcall(D.OnBossKill, D, a2)
    elseif event == "ZONE_CHANGED_NEW_AREA" or event == "PLAYER_ENTERING_WORLD" then
      local _, instType = currentZone()
      if instType == "raid" then D.requestRaidInfo() end
    elseif event == "UPDATE_INSTANCE_INFO" then
      pcall(D.BackfillLockout, D)
    elseif event == "PLAYER_REGEN_ENABLED" then
      pcall(D.OnCombatEnd, D)
    end
  end)
end
