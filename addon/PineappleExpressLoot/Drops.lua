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
D.CHEST_WINDOW = 900         -- the same for a chest, which can only be a boss's
D.BACKFILL_WINDOW = 900      -- seconds after drop to backfill newly-assigned lockoutId
D.PREFIX = "PXLD"            -- instant drop delta + mid-raid ML swap catch-up channel
D.CATCHUP_WINDOW = 24 * 3600 -- how far back officers reply when a new ML requests catch-up

local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
local fmtDate = function(fmt, t)
  local fn = date or (os and os.date)
  return fn and fn(fmt, t) or ""
end

local lastBoss = nil          -- { name, zone, t }
local pendingRaidInfo = false
local pendingFlush = false
local pendingFlushHasReal = false
local pendingDropsUI = false
local lastRaidInfoReq = 0
local lastCatchUpReq = 0
local catchUpPending = false  -- true while a newly promoted ML is accepting officer B; catch-up replies
local sendQ, qActive = {}, false
local catchUpSeq = 0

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

function D:NotifyChanged(suppressRev)
  if inCombat() then
    pendingFlush = true
    if not suppressRev then pendingFlushHasReal = true end
    return false
  end
  if PEL.Fire then
    if suppressRev and PEL.Live then
      local prev = PEL.Live._suppressRev
      PEL.Live._suppressRev = true
      PEL:Fire("DATA")
      PEL.Live._suppressRev = prev
    else
      PEL:Fire("DATA")
    end
    PEL:Fire("DROPS")
  end
  return true
end

function D:NotifyDropsUI()
  if inCombat() then
    pendingDropsUI = true
    return false
  end
  if PEL.Fire then PEL:Fire("DROPS") end
  return true
end

function D:OnCombatEnd()
  if pendingRaidInfo then
    pendingRaidInfo = false
    D.requestRaidInfo()
  end
  if pendingFlush then
    local suppressRev = not pendingFlushHasReal
    pendingFlush = false
    pendingFlushHasReal = false
    pendingDropsUI = false
    if PEL.Fire then
      if suppressRev and PEL.Live then
        local prev = PEL.Live._suppressRev
        PEL.Live._suppressRev = true
        PEL:Fire("DATA")
        PEL.Live._suppressRev = prev
      else
        PEL:Fire("DATA")
      end
      PEL:Fire("DROPS")
    end
  elseif pendingDropsUI then
    pendingDropsUI = false
    if PEL.Fire then PEL:Fire("DROPS") end
  end
end

-- Test helper to inspect/reset internal state cleanly.
function D._state()
  return { lastBoss = lastBoss, pendingRaidInfo = pendingRaidInfo, pendingFlush = pendingFlush,
           pendingDropsUI = pendingDropsUI, catchUpPending = catchUpPending }
end
function D._reset()
  lastBoss = nil
  D._forgetNames()
  pendingRaidInfo = false
  pendingFlush = false
  pendingFlushHasReal = false
  pendingDropsUI = false
  lastRaidInfoReq = 0
  lastCatchUpReq = 0
  catchUpPending = false
  sendQ = {}
  qActive = false
  catchUpSeq = catchUpSeq + 1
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

----------------------------------------------------------------------
-- Which boss a corpse belongs to. Loot names the creature it came from, which is
-- surer than my target: a fight can be named after nobody in it ("Torment of the
-- Sayaad" is Ravus and Darlissa), and the client can hide a target's name.
-- [instance id] = { [creature id] = encounter id }
----------------------------------------------------------------------
local BOSS_NPCS = {
  [2981] = {   -- Hyjal Summit
    [249790] = 3337,
    [250070] = 3338, [265113] = 3338,
    [250080] = 3339, [250081] = 3339, [261790] = 3339,
    [250071] = 3340, [257638] = 3340,
    [249787] = 3341,
    [250073] = 3342, [253861] = 3342, [254160] = 3342, [254161] = 3342,
    [250074] = 3343,
    [250076] = 3344,
    [250075] = 3345, [254472] = 3345,
    [250077] = 3346,
    [250082] = 3347, [250083] = 3347, [250084] = 3347, [250085] = 3347,
    [250078] = 3348,
    [250079] = 3349,
  },
  [3052] = {   -- The Barrow Deeps
    [259866] = 3483,
    [259907] = 3484,
    [259905] = 3485, [259906] = 3485,
    [259904] = 3486,
    [259911] = 3487,
    [259913] = 3488,
    [259902] = 3489, [271308] = 3489,
    [259912] = 3490,
    [259867] = 3491,
  },
}
-- The game's own name for a fight wins once it has told us (see noteKill).
local ENCOUNTERS = {
  [3337] = "Bandalar, Summit Guardian", [3338] = "Old Gloomlurker", [3339] = "Time-Lost Battalion",
  [3340] = "Sylvestris and Stormwraith", [3341] = "Priestess of the Eclipse", [3342] = "The Restoration of Ala'ro",
  [3343] = "Tracker Stillwind", [3344] = "Ancient of Decay", [3345] = "Gharalis the Abyssal",
  [3346] = "Kathris the Haunted", [3347] = "Council of Thorns", [3348] = "Nythus the Dreambound", [3349] = "The Wild King",
  [3483] = "Well of Sorrow", [3484] = "Amethrax", [3485] = "Torment of the Sayaad", [3486] = "Elder Tangleclaw",
  [3487] = "Del'lynar Songwood", [3488] = "Umbrinoth", [3489] = "Khalith the Dreadspinner",
  [3490] = "Sonya Darkhallow", [3491] = "Chillhowl",
}
D.BOSS_NPCS, D.ENCOUNTERS = BOSS_NPCS, ENCOUNTERS
local heardNames = {}   -- [encounter id] = name in this client's language

-- The boss for one loot source, given what resolveContext made of the moment.
local function bossOfSource(guid, info)
  if info.fixed then return info.boss end
  local kind, map, id = tostring(guid or ""):match("^(%a+)%-%d+%-%d+%-(%d+)%-%d+%-(%d+)%-%x+$")
  map, id = tonumber(map), tonumber(id)
  if kind == "Creature" or kind == "Vehicle" then
    local raid = BOSS_NPCS[map]
    if not raid then return info.boss end
    local enc = raid[id]
    if enc then return heardNames[enc] or ENCOUNTERS[enc] end
    return "Trash"
  elseif kind == "GameObject" and info.lastBoss and (info.now - (info.lastBoss.t or 0)) <= D.CHEST_WINDOW then
    return info.lastBoss.name   -- a chest: some bosses give up instead of dying
  end
  return info.boss
end

function D._forgetNames() heardNames = {} end

local function noteKill(name, id)
  id = safeNum(id)
  if id then heardNames[id] = name end
  lastBoss = { name = name, zone = (currentZone()), t = time() }
  D.requestRaidInfo()
  return true
end

function D:OnEncounterEnd(encounterName, success, encounterId)
  local okS = safeVal(success)
  if okS ~= 1 and okS ~= true then return false end
  local name = safeStr(encounterName)
  if not name then return false end
  return noteKill(name, encounterId)
end

function D:OnBossKill(encounterName, encounterId)
  local name = safeStr(encounterName)
  if not name then return false end
  return noteKill(name, encounterId)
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
  local updated = {}
  for _, d in ipairs(PEL.state.drops) do
    if d.zone == zone and not d.lockout and (now - (d.t or 0)) <= D.BACKFILL_WINDOW then
      d.lockout = lid
      updated[#updated + 1] = d
    end
  end
  if #updated > 0 then
    self:Broadcast(updated)
    self:NotifyChanged()
  end
  return #updated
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
  local bossT = nil
  if not boss then
    if isWorldBoss then
      boss = tName or (lastBoss and lastBoss.name) or "World Boss"
      if lastBoss and boss == lastBoss.name and (now - (lastBoss.t or 0)) <= D.BOSS_WINDOW then bossT = lastBoss.t end
    elseif lastBoss and (now - (lastBoss.t or 0)) <= D.BOSS_WINDOW and (not lastBoss.zone or lastBoss.zone == zone) then
      -- a dead target with another name is trash; one whose name is hidden tells us nothing
      if (not tExists) or (not tDead) or tClass == "worldboss" or tName == nil or tName == lastBoss.name then
        boss = lastBoss.name
        bossT = lastBoss.t
      else
        boss = "Trash"
      end
    elseif tClass == "worldboss" and tName then
      boss = tName
    else
      boss = "Trash"
    end
  elseif lastBoss and boss == lastBoss.name and (now - (lastBoss.t or 0)) <= D.BOSS_WINDOW and (not lastBoss.zone or lastBoss.zone == zone) then
    bossT = lastBoss.t
  end

  local day = ctx.day or fmtDate("!%Y-%m-%d", now)
  return { now = now, day = day, zone = zone, instType = instType, lockout = lockout, boss = boss, bossT = bossT,
           fixed = ctx.boss ~= nil or isWorldBoss or nil,
           lastBoss = lastBoss and (not lastBoss.zone or lastBoss.zone == zone) and lastBoss or nil }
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

function D.corpseHash(guid)
  local s = tostring(guid or "")
  local ok, lib = pcall(function() return LibStub and LibStub("LibDeflate") end)
  if ok and lib and lib.Adler32 then
    return string.format("%08x", lib:Adler32(s))
  end
  local h = 5381
  for i = 1, #s do h = (h * 33 + s:byte(i)) % 2147483647 end
  return string.format("%08x", h)
end

function D.uidOf(d)
  if type(d) == "table" and type(d.uid) == "string" and d.uid ~= "" then return d.uid end
  return table.concat({
    "leg", tostring(d.id or ""), tostring(d.t or 0),
    tostring(d.zone or ""), tostring(d.boss or ""),
    tostring(d.item or 0), tostring(d.qty or 1),
  }, ":")
end

function D.isCleared(d, clears)
  if type(clears) ~= "table" or not d then return false end
  local t = tonumber(d.t) or 0
  local k1 = D.lockoutKey(d)
  if type(clears[k1]) == "number" and t <= clears[k1] then return true end
  if not d.lockout then
    local day = d.day or fmtDate("!%Y-%m-%d", t)
    if day ~= "" then
      local k2 = tostring(d.zone or "Raid") .. "#" .. tostring(day)
      if k2 ~= k1 and type(clears[k2]) == "number" and t <= clears[k2] then return true end
    end
  end
  return false
end

-- Local calendar date for human display (falls back to stored UTC day).
function D.displayDay(d)
  if type(d) ~= "table" then return "" end
  local t = tonumber(d.t)
  if t and t > 0 then return fmtDate("%Y-%m-%d", t) end
  return d.day or ""
end

local function stateCountFor(st, src, itemId, now)
  local total = 0
  for _, d in ipairs((st and st.drops) or {}) do
    if d.src == src and d.item == itemId and (now - (d.t or 0)) <= D.SEEN_TTL then
      total = total + (tonumber(d.qty) or 1)
    end
  end
  return total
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
  if type(state.dropClears) == "table" then
    for k, ts in pairs(state.dropClears) do
      if type(ts) ~= "number" or ts < cutoff then state.dropClears[k] = nil end
    end
  end
  return removed
end

-- Record all qualifying items from a LOOT_OPENED snapshot before auto-loot runs.
-- Uses both local PEL.db.dropSeen AND synced PEL.state.drops (via src hash) so
-- a mid-corpse Master Looter swap never double-logs remaining items on the boss.
-- Returns slotMap (slot -> newly created drop entry), addedCount, newEntries.
function D:RecordCorpse(slots, ctx)
  if not PEL.db or not PEL.state or type(slots) ~= "table" or #slots == 0 then return {}, 0, {} end
  local cfg = D.settings()
  if not cfg.enabled then return {}, 0, {} end

  local info = resolveContext(ctx, cfg)
  if not info then return {}, 0, {} end

  local st = PEL.state
  st.drops = st.drops or {}
  st.nextDropId = st.nextDropId or 0

  local store = seenStore(info.now)

  -- Boss loot always counts; trash loot follows the setting (reserved items excepted).
  local function countsAsTrash(it)
    local srcs = extractSources(it)
    if #srcs == 0 then return info.boss == "Trash" end
    for _, s in ipairs(srcs) do
      if bossOfSource(s.guid, info) ~= "Trash" then return false end
    end
    return true
  end

  -- Pre-scan qualifying items lacking GetLootSourceInfo so fallback corpses use a stable key
  -- across partial looting AND late reopens (>3m), without a wall-clock bucket boundary bug.
  local fbTotals = {}
  local hasFallback = false
  for _, it in ipairs(slots) do
    if type(it) == "table" then
      local itemId = safeNum(it.itemId)
      local quality = safeNum(it.quality) or 0
      local qty = safeNum(it.qty) or 1
      if qty < 1 then qty = 1 end
      if itemId then
        local res = isReserved(itemId)
        local passQual = (quality >= (cfg.minQuality or 4)) or res
        local passTrash = cfg.includeTrash or res or not countsAsTrash(it)
        if passQual and passTrash and #extractSources(it) == 0 then
          fbTotals[itemId] = (fbTotals[itemId] or 0) + qty
          hasFallback = true
        end
      end
    end
  end

  local fallbackGuid
  if hasFallback then
    local fbPrefix = "fallback:" .. info.zone .. ":" .. info.boss .. ":"
    local bestKey, bestAt = nil, -1
    for k, rec in pairs(store) do
      if type(k) == "string" and k:sub(1, #fbPrefix) == fbPrefix
          and type(rec) == "table" and type(rec.counts) == "table"
          and (info.now - (rec.at or 0)) <= 1800 then
        local covers = true
        for id, need in pairs(fbTotals) do
          if (rec.counts[id] or 0) < need then covers = false break end
        end
        if covers and (rec.at or 0) > bestAt then
          bestKey, bestAt = k, (rec.at or 0)
        end
      end
    end
    fallbackGuid = bestKey or (fbPrefix .. tostring(info.bossT or info.now))
  end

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
        local passTrash = cfg.includeTrash or res or not countsAsTrash(it)
        if passQual and passTrash then
          local srcs = extractSources(it)
          if #srcs == 0 then
            srcs[1] = { guid = fallbackGuid, qty = qty }
          end
          for _, s in ipairs(srcs) do
            if not grouped[s.guid] then
              grouped[s.guid] = { order = {}, byItem = {}, boss = bossOfSource(s.guid, info) }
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

  local slotDrops, newEntries, added = {}, {}, 0

  for _, guid in ipairs(guidOrder) do
    local g = grouped[guid]
    local src = D.corpseHash(guid)
    store[guid] = store[guid] or { at = info.now, counts = {} }
    local counts = store[guid].counts
    store[guid].at = info.now

    for _, itemId in ipairs(g.order) do
      local rec = g.byItem[itemId]
      local localPrev = counts[itemId] or 0
      local statePrev = stateCountFor(st, src, itemId, info.now)
      local prev = math.max(localPrev, statePrev)
      local delta = rec.total - prev
      if delta > 0 then
        counts[itemId] = rec.total
        if not rec.stacked then
          -- Unstacked gear/tokens: record one separate row per copy with deterministic
          -- uid (<src>:<itemId>:<copy#>) so duplicate boss drops track winners 1-to-1
          -- and never duplicate across ML swaps.
          local startIdx = math.max(1, #rec.occs - delta + 1)
          for k = 1, delta do
            st.nextDropId = st.nextDropId + 1
            local entry = {
              id = st.nextDropId,
              uid = src .. ":" .. itemId .. ":" .. (prev + k),
              src = src,
              t = info.now,
              day = info.day,
              zone = info.zone,
              lockout = info.lockout,
              boss = g.boss,
              item = itemId,
              qty = 1,
              q = rec.q,
            }
            st.drops[#st.drops + 1] = entry
            newEntries[#newEntries + 1] = entry
            added = added + 1
            local occ = rec.occs[startIdx + k - 1]
            if occ and occ.slot ~= nil then slotDrops[occ.slot] = entry end
          end
        else
          -- Stacked item (e.g., 3x crafting mat): keep one entry with qty = delta.
          st.nextDropId = st.nextDropId + 1
          local entry = {
            id = st.nextDropId,
            uid = src .. ":" .. itemId .. ":s" .. (prev + 1),
            src = src,
            t = info.now,
            day = info.day,
            zone = info.zone,
            lockout = info.lockout,
            boss = g.boss,
            item = itemId,
            qty = delta,
            q = rec.q,
          }
          st.drops[#st.drops + 1] = entry
          newEntries[#newEntries + 1] = entry
          added = added + 1
          local occ = rec.occs[1]
          if occ and occ.slot ~= nil then slotDrops[occ.slot] = entry end
        end
      elseif statePrev > localPrev then
        counts[itemId] = statePrev
      end
    end
  end

  if added > 0 then D.prune(st, info.now) end
  return slotDrops, added, newEntries
end

function D:TagAutoLoot(entry, target)
  target = safeStr(target)
  if not entry or not target then return false end
  entry.auto = PEL.Canonical and PEL:Canonical(target) or target
  return true
end

-- Find a recent untagged drop matching itemId (and optional loot sources),
-- e.g. when a corpse was first opened in combat and later reopened out of combat for auto-loot.
function D:FindUntaggedDrop(itemId, sources, now)
  itemId = tonumber(itemId)
  if not (itemId and PEL.state and type(PEL.state.drops) == "table") then return nil end
  now = now or time()
  local wantSrc = {}
  if type(sources) == "table" and #sources >= 1 then
    local i = 1
    while i <= #sources do
      local g = safeStr(sources[i])
      if g then wantSrc[D.corpseHash(g)] = true end
      i = i + 2
    end
  end
  local hasWant = next(wantSrc) ~= nil
  local fallback
  for i = #PEL.state.drops, 1, -1 do
    local d = PEL.state.drops[i]
    if d.item == itemId and not d.auto and (now - (d.t or 0)) <= 1800 then
      if hasWant and d.src and wantSrc[d.src] then return d end
      if not fallback and (not hasWant or not d.src) then fallback = d end
    end
  end
  return fallback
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
    local day = D.displayDay(d)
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
-- Copies of each item that were traded away and are still out there without an
-- award: [itemId] = { { t, to }, ... }, oldest first. A trade by whoever last got a
-- copy moves that copy on; one that goes back to where it came from isn't out.
local TRADE_WINDOW = 14 * 3600
function D.unawardedTrades(trades, awards)
  local same = U.samePlayer
  local sorted, out = {}, {}
  for i, x in ipairs(trades or {}) do
    if x.itemId and x.to then sorted[#sorted + 1] = { x = x, i = i } end
  end
  table.sort(sorted, function(a, b)
    if (a.x.t or 0) ~= (b.x.t or 0) then return (a.x.t or 0) < (b.x.t or 0) end
    return a.i < b.i
  end)
  for _, s in ipairs(sorted) do
    local x = s.x
    local t, from = x.t or 0, x.from or ""
    local list = out[x.itemId]
    if not list then list = {} out[x.itemId] = list end
    local moved
    for i, c in ipairs(list) do
      if same(c.to, from) and t - c.last <= TRADE_WINDOW then
        moved = true
        if same(c.from, x.to) then table.remove(list, i) else c.to, c.last = x.to, t end
        break
      end
    end
    if not moved then list[#list + 1] = { t = t, last = t, from = from, to = x.to } end
  end
  -- every award accounts for one copy: the one its winner has (or passed on), else,
  -- when it was handed over by trade, whichever is left
  local wins = {}
  for _, e in ipairs(awards or {}) do
    if e.type == "win" and not e.void and e.item and out[e.item] then wins[#wins + 1] = e end
  end
  table.sort(wins, function(a, b) return (a.t or 0) < (b.t or 0) end)
  local function take(e, fits)
    local list = out[e.item]
    for i, c in ipairs(list) do
      if math.abs(c.t - (e.t or 0)) <= TRADE_WINDOW and fits(c) then table.remove(list, i) return true end
    end
  end
  local rest = {}
  for _, e in ipairs(wins) do
    local name = e.name or ""
    if not take(e, function(c) return same(c.to, name) or (same(c.from, name) and not same(e.by or "", name)) end)
      and e.given == "trade" then rest[#rest + 1] = e end
  end
  for _, e in ipairs(rest) do take(e, function() return true end) end
  return out
end

-- Returns a table keyed by drop.id -> { status = "auto"|"awarded"|"held"|"traded"|"unclaimed", ... }.
-- "traded" went to someone (who) with no award; it's "held" again once it's back
-- in the master looter's bags.
function D.resolveOutcomes(drops, awards, held, now, trades)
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

  local tradedAway = D.unawardedTrades(trades, awards)
  local usedAward, usedHeld, inBags, open = {}, {}, {}, {}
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
      if matched then
        out[key] = matched
        -- not handed over yet, or the master looter's own: probably still in the bags
        local e = matched.award
        local h = (heldByItem[d.item] or {})[1]
        if not e.given or (h and U.samePlayer(e.name or "", h.by or "")) then inBags[d.item] = (inBags[d.item] or 0) + 1 end
      else
        open[#open + 1] = d
      end
    end
  end

  local function takeHeld(d, spare)
    if (now - (d.t or 0)) > 4 * 3600 then return nil end
    local list = heldByItem[d.item] or {}
    if #list - (usedHeld[d.item] or 0) <= spare then return nil end
    usedHeld[d.item] = (usedHeld[d.item] or 0) + 1
    local h = list[usedHeld[d.item]]
    return { status = "held", left = h.left, by = h.by }
  end
  local function takeTrade(d)
    for i, c in ipairs(tradedAway[d.item] or {}) do
      local dt = c.t - (d.t or 0)
      if dt >= 0 and dt <= TRADE_WINDOW then
        table.remove(tradedAway[d.item], i)
        return { status = "traded", who = c.to, t = c.last }
      end
    end
  end
  -- Bags beat the trade log (it may have come back), as long as that copy isn't one
  -- already awarded. With no trade to explain a drop, any copy in the bags is it.
  for _, d in ipairs(open) do
    out[d.id or d] = takeHeld(d, inBags[d.item] or 0) or takeTrade(d) or takeHeld(d, 0)
      or { status = "unclaimed", text = "Not awarded" }
  end
  return out
end

-- Drops nobody has been given yet, for the Up next tab: newest boss first. Only
-- from the last 4 hours, the time loot can still be traded. Resolve outcomes against
-- the full 14-hour award window first so older drops consume their own awards before slicing.
-- Each: { item, qty, boss, zone, t, status = "held"|"unclaimed", left }.
D.UPNEXT_WINDOW = 4 * 3600
function D.upNext(drops, awards, held, now, trades)
  now = now or time()
  local window14h = {}
  for _, d in ipairs(drops or {}) do
    if now - (d.t or 0) <= 14 * 3600 then window14h[#window14h + 1] = d end
  end
  local res, out = D.resolveOutcomes(window14h, awards, held, now, trades), {}
  for _, d in ipairs(window14h) do
    if now - (d.t or 0) <= D.UPNEXT_WINDOW then
      local o = res[d.id or d]
      if o and (o.status == "held" or o.status == "unclaimed") then
        out[#out + 1] = { item = d.item, qty = d.qty or 1, boss = d.boss, zone = d.zone, t = d.t or 0, id = d.id or 0,
                          status = o.status, left = o.left or (D.UPNEXT_WINDOW - (now - (d.t or 0))) }
      end
    end
  end
  table.sort(out, function(a, b)
    if a.t ~= b.t then return a.t > b.t end
    return a.id < b.id
  end)
  return out
end

function D:ClearLockout(lockoutKey)
  if not (PEL.CanEditRules and PEL:CanEditRules()) then
    if PEL.Print then PEL:Print("Only the master looter can clear raid drops.") end
    return false, 0
  end
  if not PEL.state or type(PEL.state.drops) ~= "table" then return true, 0 end
  local now = time()
  PEL.state.dropClears = PEL.state.dropClears or {}
  PEL.state.dropClears[lockoutKey] = math.max(PEL.state.dropClears[lockoutKey] or 0, now)
  local extraClears = {}
  for _, d in ipairs(PEL.state.drops) do
    if D.lockoutKey(d) == lockoutKey then
      local dt = tonumber(d.t) or 0
      local day = d.day or fmtDate("!%Y-%m-%d", dt > 0 and dt or now)
      if day ~= "" then
        local dayKey = tostring(d.zone or "Raid") .. "#" .. tostring(day)
        if dayKey ~= lockoutKey then
          extraClears[dayKey] = true
        end
      end
    end
  end
  for dk in pairs(extraClears) do
    PEL.state.dropClears[dk] = math.max(PEL.state.dropClears[dk] or 0, now)
  end
  local kept, removed = {}, 0
  for _, d in ipairs(PEL.state.drops) do
    if D.lockoutKey(d) == lockoutKey or D.isCleared(d, PEL.state.dropClears) then
      removed = removed + 1
    else
      kept[#kept + 1] = d
    end
  end
  PEL.state.drops = kept
  if PEL.Audit then PEL:Audit("drops_clear", { lockout = lockoutKey, count = removed }) end
  self:BroadcastClear(lockoutKey, now)
  for dk in pairs(extraClears) do self:BroadcastClear(dk, now) end
  self:NotifyChanged()
  return true, removed
end

----------------------------------------------------------------------
-- Union-merge & Upsert (used by Live.lua, Sync.lua, and PXLD)
----------------------------------------------------------------------
local function copyDrop(src)
  local out = {}
  for k, v in pairs(src) do
    if v ~= U.null then out[k] = v end
  end
  return out
end

-- Upsert a single drop into state.drops by uid (honoring dropClears tombstones).
-- Returns true if added or enriched (lockout/auto/qty updated).
function D.upsertDrop(st, incoming)
  if not st or type(incoming) ~= "table" or not tonumber(incoming.item) then return false end
  st.drops = st.drops or {}
  st.dropClears = st.dropClears or {}
  if D.isCleared(incoming, st.dropClears) then return false end
  local uid = D.uidOf(incoming)
  for _, cur in ipairs(st.drops) do
    if D.uidOf(cur) == uid then
      local changed = false
      if not cur.lockout and incoming.lockout and incoming.lockout ~= "" then
        cur.lockout = tostring(incoming.lockout)
        changed = true
      end
      if not cur.auto and incoming.auto and incoming.auto ~= "" then
        cur.auto = incoming.auto
        changed = true
      end
      if not cur.src and incoming.src and incoming.src ~= "" then
        cur.src = incoming.src
        changed = true
      end
      if (tonumber(incoming.qty) or 1) > (tonumber(cur.qty) or 1) then
        cur.qty = tonumber(incoming.qty)
        changed = true
      end
      return changed
    end
  end
  st.nextDropId = (tonumber(st.nextDropId) or 0) + 1
  local entry = copyDrop(incoming)
  entry.id = st.nextDropId
  entry.item = tonumber(entry.item)
  entry.t = tonumber(entry.t) or time()
  entry.qty = tonumber(entry.qty) or 1
  entry.q = tonumber(entry.q) or 4
  if not entry.uid or entry.uid == "" then entry.uid = uid end
  st.drops[#st.drops + 1] = entry
  return true
end

-- Union-merge incomingDoc.drops & dropClears into dstState so a stale ML snapshot
-- never erases drops recorded earlier in the lockout, while intentional ClearLockout
-- tombstones still propagate cleanly. Returns addedOrUpdatedCount.
function D.merge(dstState, incomingDoc)
  if not dstState or type(incomingDoc) ~= "table" then return 0 end
  dstState.drops = dstState.drops or {}
  dstState.dropClears = dstState.dropClears or {}

  -- 1. Merge lockout-clear tombstones into a fresh table (keeps Live.undo snapshots intact).
  local mergedClears = {}
  for k, ts in pairs(dstState.dropClears) do
    if type(ts) == "number" then mergedClears[k] = ts end
  end
  for k, ts in pairs(incomingDoc.dropClears or {}) do
    if type(ts) == "number" then
      mergedClears[k] = math.max(mergedClears[k] or 0, ts)
    end
  end
  dstState.dropClears = mergedClears

  -- 2. Union drops by uid, preserving existing order & merging enriched fields.
  local byUid, list, changed = {}, {}, 0
  local function add(d, isIncoming)
    if type(d) ~= "table" or not tonumber(d.item) then return end
    if D.isCleared(d, dstState.dropClears) then
      if not isIncoming then changed = changed + 1 end
      return
    end
    local uid = D.uidOf(d)
    local cur = byUid[uid]
    if cur then
      if not cur.lockout and d.lockout and d.lockout ~= "" then cur.lockout = tostring(d.lockout) changed = changed + 1 end
      if not cur.auto and d.auto and d.auto ~= "" then cur.auto = d.auto changed = changed + 1 end
      if not cur.src and d.src and d.src ~= "" then cur.src = d.src changed = changed + 1 end
      if (tonumber(d.qty) or 1) > (tonumber(cur.qty) or 1) then cur.qty = tonumber(d.qty) changed = changed + 1 end
    else
      local entry = isIncoming and copyDrop(d) or d
      entry.item = tonumber(entry.item)
      entry.t = tonumber(entry.t) or 0
      entry.qty = tonumber(entry.qty) or 1
      entry.q = tonumber(entry.q) or 4
      if not entry.uid or entry.uid == "" then entry.uid = uid end
      byUid[uid] = entry
      list[#list + 1] = entry
      if isIncoming then changed = changed + 1 end
    end
  end
  for _, d in ipairs(dstState.drops) do add(d, false) end
  for _, d in ipairs(incomingDoc.drops or {}) do add(d, true) end

  -- 3. Sort chronologically and ensure unique local IDs.
  table.sort(list, function(a, b)
    if (a.t or 0) ~= (b.t or 0) then return (a.t or 0) < (b.t or 0) end
    return D.uidOf(a) < D.uidOf(b)
  end)
  local usedIds, maxId = {}, tonumber(dstState.nextDropId) or 0
  for _, d in ipairs(list) do
    local id = tonumber(d.id)
    if not id or id <= 0 or usedIds[id] then
      maxId = maxId + 1
      d.id = maxId
    else
      if id > maxId then maxId = id end
    end
    usedIds[d.id] = true
  end
  dstState.nextDropId = maxId
  dstState.drops = list
  D.prune(dstState)
  return changed
end

----------------------------------------------------------------------
-- Instant PXLD Addon Channel (crash protection & mid-raid ML swap catch-up)
----------------------------------------------------------------------
local function plainName(n) return n and (tostring(n):gsub("%-.*$", "")) or nil end
local function sameName(a, b)
  a, b = plainName(a), plainName(b)
  return a and b and a:lower() == b:lower()
end

local function inGroup() return IsInGroup and IsInGroup() end
local function groupChannel() return (IsInRaid and IsInRaid()) and "RAID" or "PARTY" end

local function escField(v)
  if v == nil then return "" end
  return tostring(v):gsub("[;\r\n]", " ")
end

local function encodeDropMsg(tag, d)
  return table.concat({
    tag,
    escField(D.uidOf(d)),
    tostring(d.t or 0),
    escField(d.day or ""),
    escField(d.zone or ""),
    escField(d.lockout or ""),
    escField(d.boss or "Trash"),
    tostring(d.item or 0),
    tostring(d.qty or 1),
    tostring(d.q or 4),
    escField(d.src or ""),
    escField(d.auto or ""),
  }, ";")
end

local function decodeDropMsg(parts)
  local item = tonumber(parts[8])
  local t = tonumber(parts[3])
  if not item or not t then return nil end
  return {
    uid = parts[2] ~= "" and parts[2] or nil,
    t = t,
    day = parts[4] ~= "" and parts[4] or fmtDate("!%Y-%m-%d", t),
    zone = parts[5] ~= "" and parts[5] or "Raid",
    lockout = parts[6] ~= "" and parts[6] or nil,
    boss = parts[7] ~= "" and parts[7] or "Trash",
    item = item,
    qty = tonumber(parts[9]) or 1,
    q = tonumber(parts[10]) or 4,
    src = parts[11] ~= "" and parts[11] or nil,
    auto = parts[12] ~= "" and parts[12] or nil,
  }
end

local function splitSemi(text)
  local out = {}
  local pos = 1
  while true do
    local s = text:find(";", pos, true)
    if not s then
      out[#out + 1] = text:sub(pos)
      break
    end
    out[#out + 1] = text:sub(pos, s - 1)
    pos = s + 1
  end
  return out
end

function D.isAuthorizedML(sender)
  if not sender or not inGroup() then return false end
  local ml = PEL.Live and PEL.Live.masterLooterName and PEL.Live.masterLooterName()
  return ml ~= nil and sameName(sender, ml)
end

function D.isAuthorizedOfficer(sender)
  if not sender or not inGroup() then return false end
  if D.isAuthorizedML(sender) then return true end
  local offs = PEL.db and PEL.db.settings and PEL.db.settings.officers
  if offs then
    local fk = U.fullKey(sender)
    if offs[fk] then return true end
    if not fk:find(" ", 1, true) and offs[U.key(sender)] then return true end
  end
  if IsInRaid and IsInRaid() and GetNumGroupMembers and GetRaidRosterInfo then
    for i = 1, GetNumGroupMembers() do
      local name, rank = GetRaidRosterInfo(i)
      if name and U.samePlayer(name, sender) and (tonumber(rank) or 0) >= 1 then return true end
    end
  end
  if IsInGuild and IsInGuild() and GetNumGuildMembers and GetGuildRosterInfo then
    local maxRank = PEL.OFFICER_MAX_RANK or 2
    for i = 1, GetNumGuildMembers() do
      local name, _, rankIndex = GetGuildRosterInfo(i)
      if name and U.samePlayer(name, sender) and rankIndex and rankIndex <= maxRank then return true end
    end
  end
  return false
end

-- Mockable transport for tests.
function D.send(msg)
  if not inGroup() then return false end
  local ch = groupChannel()
  local fn = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
  if not fn then return false end
  local ok, res = pcall(fn, D.PREFIX, msg, ch)
  if not ok then return false end
  return res == nil or res == true or res == 0 or (Enum and Enum.SendAddonMessageResult and res == Enum.SendAddonMessageResult.Success)
end

-- Paced send queue for officer B;/BC; catch-up bursts so multiple officers don't saturate addon comms.
local function pumpDrops()
  if #sendQ == 0 then qActive = false return end
  if not inGroup() then sendQ = {} qActive = false return end
  qActive = true
  local msg = sendQ[1]
  local ok, sent = pcall(D.send, msg)
  if (not ok) or sent then
    table.remove(sendQ, 1)
    if C_Timer and C_Timer.After then C_Timer.After(0.15, pumpDrops) else pumpDrops() end
  else
    if C_Timer and C_Timer.After then C_Timer.After(1.1, pumpDrops) else qActive = false end
  end
end
local function enqueueDrop(msg)
  sendQ[#sendQ + 1] = msg
  if not qActive then pumpDrops() end
end

function D:Broadcast(entries)
  if not inGroup() or not (PEL.RealMasterLooter and PEL:RealMasterLooter()) then return 0 end
  local n = 0
  for _, d in ipairs(entries or {}) do
    if D.send(encodeDropMsg("D", d)) then n = n + 1 end
  end
  return n
end

function D:BroadcastClear(lockoutKey, clearedAt)
  if not inGroup() or not (PEL.RealMasterLooter and PEL:RealMasterLooter()) then return false end
  return D.send("C;" .. escField(lockoutKey) .. ";" .. tostring(clearedAt or time()))
end

-- Called when a player becomes or logs in as Master Looter in a raid/party:
-- asks officers for any drops/clears from the last 24h before sending Live snapshots.
local function armCatchUpWindow(sec)
  catchUpPending = true
  catchUpSeq = catchUpSeq + 1
  local token = catchUpSeq
  if C_Timer and C_Timer.After then
    C_Timer.After(sec or 8, function()
      if catchUpSeq == token then catchUpPending = false end
    end)
  end
end

function D:RequestCatchUp()
  if not inGroup() or not (PEL.RealMasterLooter and PEL:RealMasterLooter()) then return false end
  local now = (GetTime and GetTime()) or time()
  if now - lastCatchUpReq < 10 then return false end
  lastCatchUpReq = now
  armCatchUpWindow(8)
  local since = time() - D.CATCHUP_WINDOW
  D.send("Q;" .. tostring(since))
  return true
end

function D:OnAddon(text, sender)
  if isHidden(text, sender) or type(text) ~= "string" or type(sender) ~= "string" then return false end
  local me = UnitName and safeStr(UnitName("player"))
  if me and sameName(sender, me) then return false end
  if not PEL.state then return false end

  local parts = splitSemi(text)
  local tag = parts[1]

  if tag == "D" then
    -- Instant drop update from the real Master Looter.
    if not D.isAuthorizedML(sender) then return false end
    local entry = decodeDropMsg(parts)
    if not entry then return false end
    if D.upsertDrop(PEL.state, entry) then
      D.prune(PEL.state)
      self:NotifyDropsUI()
      return true
    end
    return false
  elseif tag == "C" then
    -- Lockout clear tombstone from the real Master Looter.
    if not D.isAuthorizedML(sender) then return false end
    local lk, ts = parts[2], tonumber(parts[3])
    if not lk or lk == "" or not ts then return false end
    PEL.state.dropClears = PEL.state.dropClears or {}
    PEL.state.dropClears[lk] = math.max(PEL.state.dropClears[lk] or 0, ts)
    local kept, removed = {}, 0
    for _, d in ipairs(PEL.state.drops or {}) do
      if D.isCleared(d, PEL.state.dropClears) then removed = removed + 1
      else kept[#kept + 1] = d end
    end
    PEL.state.drops = kept
    if removed > 0 then self:NotifyDropsUI() end
    return true
  elseif tag == "Q" then
    -- Catch-up request from the newly promoted / reconnected Master Looter.
    if not D.isAuthorizedML(sender) then return false end
    if PEL.RealMasterLooter and PEL:RealMasterLooter() then return false end
    local canAnswer = (PEL.RealOfficer and PEL:RealOfficer()) or D.isAuthorizedOfficer(me)
    if not canAnswer then return false end
    local since = tonumber(parts[2]) or (time() - D.CATCHUP_WINDOW)
    local batch = {}
    for _, d in ipairs(PEL.state.drops or {}) do
      if (d.t or 0) >= since and not D.isCleared(d, PEL.state.dropClears) then
        batch[#batch + 1] = encodeDropMsg("B", d)
      end
    end
    for k, ts in pairs(PEL.state.dropClears or {}) do
      if type(ts) == "number" and ts >= since then
        batch[#batch + 1] = "BC;" .. escField(k) .. ";" .. tostring(ts)
      end
    end
    if #batch == 0 then return false end
    local function flushBatch()
      for _, msg in ipairs(batch) do enqueueDrop(msg) end
    end
    if C_Timer and C_Timer.After then
      local jitter = 0.2 + (math.random and math.random() * 1.0 or 0)
      C_Timer.After(jitter, flushBatch)
    else
      flushBatch()
    end
    return true
  elseif tag == "B" then
    -- Officer backup reply to the real Master Looter (only accepted during active catchUpPending window).
    if not catchUpPending then return false end
    if not (PEL.RealMasterLooter and PEL:RealMasterLooter()) then return false end
    if not D.isAuthorizedOfficer(sender) then return false end
    armCatchUpWindow(5)
    local entry = decodeDropMsg(parts)
    if not entry then return false end
    if D.upsertDrop(PEL.state, entry) then
      D.prune(PEL.state)
      self:NotifyChanged(true)
      return true
    end
    return false
  elseif tag == "BC" then
    -- Officer clear-tombstone reply to the real Master Looter (only accepted during active catchUpPending window).
    if not catchUpPending then return false end
    if not (PEL.RealMasterLooter and PEL:RealMasterLooter()) then return false end
    if not D.isAuthorizedOfficer(sender) then return false end
    armCatchUpWindow(5)
    local lk, ts = parts[2], tonumber(parts[3])
    if not lk or lk == "" or not ts then return false end
    PEL.state.dropClears = PEL.state.dropClears or {}
    if ts > (PEL.state.dropClears[lk] or 0) then
      PEL.state.dropClears[lk] = ts
      local kept = {}
      for _, d in ipairs(PEL.state.drops or {}) do
        if not D.isCleared(d, PEL.state.dropClears) then kept[#kept + 1] = d end
      end
      PEL.state.drops = kept
      self:NotifyChanged(true)
      return true
    end
    return false
  end
  return false
end

----------------------------------------------------------------------
-- Events
----------------------------------------------------------------------
if CreateFrame then
  local reg = (C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or RegisterAddonMessagePrefix
  if reg then pcall(reg, D.PREFIX) end
  local f = CreateFrame("Frame")
  f:RegisterEvent("CHAT_MSG_ADDON")
  f:RegisterEvent("ENCOUNTER_END")
  f:RegisterEvent("BOSS_KILL")
  f:RegisterEvent("ZONE_CHANGED_NEW_AREA")
  f:RegisterEvent("PLAYER_ENTERING_WORLD")
  f:RegisterEvent("UPDATE_INSTANCE_INFO")
  f:RegisterEvent("PLAYER_REGEN_ENABLED")
  f:SetScript("OnEvent", function(_, event, a1, a2, a3, a4, a5)
    if event == "CHAT_MSG_ADDON" then
      if not isHidden(a1, a2, a4) and a1 == D.PREFIX then
        pcall(D.OnAddon, D, a2, a4)
      end
    elseif event == "ENCOUNTER_END" then
      pcall(D.OnEncounterEnd, D, a2, a5, a1)
    elseif event == "BOSS_KILL" then
      pcall(D.OnBossKill, D, a2, a1)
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
