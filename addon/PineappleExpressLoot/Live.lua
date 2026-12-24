-- Live.lua: the master looter shares the loot data with the whole group over the
-- addon channel, so officers and raiders see the same reserves, weeks and wins.
--
--   master looter  sends a copy a few seconds after any change, and when someone asks
--   raiders        always take the copy (they can't change loot data anyway)
--   officers       take it automatically too. The data is compared part by part
--                  (players, wins, awards, trades, prio...): a part the officer
--                  changed and the master looter didn't is kept; every other part
--                  follows the master looter. The data before each copy is kept,
--                  so /pxl live undo puts it back.
--
-- Only copies from the group's real master looter are accepted.
local _, PEL = ...
PEL = PEL or (_G.PEL_TEST or {})
local U = PEL.Util

local L = {}
PEL.Live = L

local PREFIX = "PXLS"
local CHUNK = 200          -- data bytes per message (limit is 255 with the header)
local DEBOUNCE = 3         -- seconds to wait after a change before sending
-- BiS lists are left out: they can be thousands of rows, each officer pulls them
-- in game, and raiders never use them. They still move with the Sync export string.
-- held: the master looter's tradable loot (Trades > Tradable now); dismissed: mismatches set aside.
local KEYS = { "rev", "revAt", "cfg", "currentWeek", "winsWeek", "players", "wins", "weeks", "spent", "active", "counted", "applied",
               "nextId", "log", "archive", "trades", "drops", "nextDropId", "dropClears", "prio", "bisCfg", "held", "dismissed" }
L.KEYS = KEYS
local LABELS = { players = "roster", wins = "wins and plus ones", weeks = "reserve weeks", spent = "reserve weeks",
                 active = "this week's reserves", counted = "this week's reserves", log = "awards", archive = "reset history",
                 trades = "trades", drops = "raid drops", dropClears = "raid drops", prio = "prio", bisCfg = "BiS settings", cfg = "loot rules", dismissed = "dismissed mismatches" }

L.pending = nil            -- { doc, from, at } waiting for an officer's review
L.status = { sent = nil, sentTo = nil, got = nil, gotFrom = nil, progress = nil }
L.staleHold = nil          -- { peer, peerInfo, mine, at } when login probe sees a newer officer
L.staleBlocked = nil       -- { from, incoming, mine, at } when receiver rejects an older snapshot
L.recoveringFrom = nil     -- officer name the ML explicitly asked for a recovery backup
L.probeState = "idle"      -- "idle" | "pending" | "probing" | "ready" | "held"
L.PROBE_SECONDS = 2.5
L.MAX_BACKUPS = 3
L.FAST_DEBOUNCE = 0.5
L._mirroring = false
L._suppressRev = false

local function now() return (GetTime and GetTime()) or time() end
local function lib() return LibStub("LibDeflate") end
local function db() return PEL.db end

local function inRaid() return IsInRaid and IsInRaid() end
local function inGroup() return IsInGroup and IsInGroup() end
local function channel() return inRaid() and "RAID" or "PARTY" end

local function plain(name) return name and (name:gsub("%-.*$", "")) or nil end
local function same(a, b) a, b = plain(a), plain(b) return a and b and a:lower() == b:lower() end

----------------------------------------------------------------------
-- What the data looks like right now, as one comparable number
----------------------------------------------------------------------
-- src is the saved state, or a copy received from the master looter.
local function payload(src)
  local st = src or PEL.state
  if not src and PEL.Bis and PEL.Bis.cfg then PEL.Bis.cfg() end   -- fill defaults so copies compare equal
  local d = { format = 1 }
  for _, k in ipairs(KEYS) do d[k] = st[k] end
  -- a table that doesn't exist yet and an empty one must look the same
  for _, k in ipairs({ "cfg", "players", "wins", "weeks", "spent", "active", "counted", "applied", "dropClears", "prio", "bisCfg", "held", "dismissed" }) do
    if d[k] == nil or d[k] == U.null then d[k] = {} end
  end
  if d.currentWeek == U.null then d.currentWeek = nil end
  d.rev = tonumber(d.rev) or 0
  d.revAt = tonumber(d.revAt) or 0
  d.nextId = d.nextId or 0
  d.nextDropId = d.nextDropId or 0
  d.log = U.array(st.log or {})
  d.archive = U.array(st.archive or {})
  d.trades = U.array(st.trades or {})
  d.drops = U.array(st.drops or {})
  if type(d.held) == "table" and type(d.held.items) == "table" then U.array(d.held.items) end
  return d
end

-- Comparable freshness snapshot for staleness/crash detection.
function L.freshness(src)
  local st = src or PEL.state or {}
  if st == PEL.state then L.bumpRev() end
  local log = st.log or {}
  local latestT = 0
  for _, e in ipairs(log) do
    local t = tonumber(e.t) or 0
    if t > latestT then latestT = t end
  end
  return {
    rev = tonumber(st.rev) or 0,
    nextId = tonumber(st.nextId) or 0,
    logCount = #log,
    latestT = latestT,
  }
end

-- Returns 1 if a is newer than b, -1 if a is older than b, 0 if equal.
-- Compares monotonic rev first; falls back to nextId / logCount / latestT when rev matches (e.g. 0 on upgrade).
function L.compareFreshness(a, b)
  a = (a and a.rev ~= nil) and a or L.freshness(a)
  b = (b and b.rev ~= nil) and b or L.freshness(b)
  if a.rev ~= b.rev then return a.rev > b.rev and 1 or -1 end
  if a.nextId ~= b.nextId then return a.nextId > b.nextId and 1 or -1 end
  if a.logCount ~= b.logCount then return a.logCount > b.logCount and 1 or -1 end
  if a.latestT ~= b.latestT then return a.latestT > b.latestT and 1 or -1 end
  return 0
end

-- Raid drops are merged by the receiver, never replaced, and new ones already go
-- out on their own (Drops.lua). So a copy carries only recent drops: the whole
-- history would make every update take minutes. An update carries the last day;
-- someone who asks for a copy (or a new master looter) sends the last 8 days.
L.DROP_AGE, L.DROP_AGE_FULL, L.DROP_MAX = 24 * 3600, 8 * 24 * 3600, 120
local MERGED = { drops = true, nextDropId = true, dropClears = true }
local function recentDrops(drops, age)
  local out, cutoff = {}, time() - age
  for _, d in ipairs(drops or {}) do if (tonumber(d.t) or 0) >= cutoff then out[#out + 1] = d end end
  while #out > L.DROP_MAX do table.remove(out, 1) end
  return out
end

-- One checksum per part of the data, so two copies can be compared part by part.
local function partPrints(src)
  local d, out = payload(src), {}
  for _, k in ipairs(KEYS) do
    if k ~= "rev" and k ~= "revAt" then out[k] = lib():Adler32(U.jsonEncode({ v = d[k] })) end
  end
  return out
end
L.partPrints = partPrints

-- The data as one JSON string (encoded once) and its checksum.
local function encoded(dropAge)
  local d = payload()
  if dropAge then d.drops = U.array(recentDrops(d.drops, dropAge)) end
  local json = U.jsonEncode(d)
  return json, lib():Adler32(json)
end

function L.fingerprint()
  return select(2, encoded())
end

----------------------------------------------------------------------
-- Who is the master looter? (name, or nil)
----------------------------------------------------------------------
function L.masterLooterName()
  local fn = (C_PartyInfo and C_PartyInfo.GetLootMethod) or GetLootMethod
  if not fn or not inGroup() then return nil end
  local method, partyIndex, raidIndex = fn()
  if method ~= "master" and method ~= 2 then return nil end
  if partyIndex == 0 then return UnitName and UnitName("player") end
  if inRaid() then
    if GetRaidRosterInfo and GetNumGroupMembers then
      for i = 1, GetNumGroupMembers() do
        local name, _, _, _, _, _, _, _, _, _, isML = GetRaidRosterInfo(i)
        if isML and name then return name end
      end
      if raidIndex and raidIndex > 0 then return (GetRaidRosterInfo(raidIndex)) end
    end
  elseif partyIndex and partyIndex > 0 and UnitName then
    return UnitName("party" .. partyIndex)
  end
  return nil
end

----------------------------------------------------------------------
-- Sending (master looter)
----------------------------------------------------------------------
local queue, sending = {}, false
local function rawSend(text)
  local fn = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
  if not fn then return true end
  local ok, res = pcall(fn, PREFIX, text, channel())
  if not ok then return true end                       -- give up on that line rather than loop
  -- Newer clients return a result code; 0/true/nil mean sent. Anything else is the throttle.
  return res == nil or res == true or res == 0 or (Enum and Enum.SendAddonMessageResult and res == Enum.SendAddonMessageResult.Success)
end

local function isProbeBlocking()
  return L.probeState == "pending" or L.probeState == "probing" or L.probeState == "held" or L.staleHold ~= nil
end

local function pump()
  if #queue == 0 then sending = false L.status.progress = nil PEL:Fire("LIVE") return end
  if not inGroup() then queue, sending = {}, false L.status.progress = nil PEL:Fire("LIVE") return end
  sending = true
  local item = queue[1]
  local okSend, sent = pcall(rawSend, item.text)
  if (not okSend) or sent then
    table.remove(queue, 1)
    if item.part then L.status.progress = item.part .. "/" .. item.total PEL:Fire("LIVE") end
    if C_Timer and C_Timer.After then C_Timer.After(0.12, pump) else pump() end
  else
    -- throttled: the game lets about one message a second through after a burst
    if C_Timer and C_Timer.After then C_Timer.After(1.1, pump) else sending = false end
  end
end

function L._resetQueue()
  queue, sending = {}, false
  L.status.progress = nil
end

local function enqueue(text, part, total)
  queue[#queue + 1] = { text = text, part = part, total = total }
  if not sending then pump() end
end

local lastSentPrint, seq = nil, 0
local function sendPacked(tag, dropAge)
  local json, fp = encoded(dropAge)
  local packed = lib():EncodeForWoWAddonChannel(lib():CompressDeflate(json))
  seq = (seq % 9999) + 1
  local id = tostring(seq)
  for i = #queue, 1, -1 do if queue[i].part then table.remove(queue, i) end end
  local total = math.ceil(#packed / CHUNK)
  for i = 1, total do
    enqueue(tag .. "|" .. id .. "|" .. i .. "|" .. total .. "|" .. fp .. "|" .. packed:sub((i - 1) * CHUNK + 1, i * CHUNK), i, total)
  end
  return fp, total
end

function L.send(force, opts)
  opts = opts or {}
  if not inGroup() or not PEL:RealMasterLooter() then return false, "not master looter" end
  if not opts.overrideStale and (L.probeState == "pending" or L.probeState == "probing") then return false, "probing" end
  if not opts.overrideStale and (L.staleHold or L.probeState == "held") then return false, "stale_hold" end
  L.bumpRev()
  local dropAge = force and L.DROP_AGE_FULL or L.DROP_AGE
  local _, fp0 = encoded(dropAge)
  if not force and fp0 == lastSentPrint then return false, "unchanged" end
  local fp, total = sendPacked(opts.overrideStale and "DF" or "D", dropAge)
  lastSentPrint = fp
  L.status.sent, L.status.sentTo = time(), channel()
  PEL:Fire("LIVE")
  return true, total
end

-- Wait for changes to settle, then send once.
-- Only the real ML in a group (or solo edits outside a group) advance state.rev,
-- and only when shared loot state actually changed (personal prefs also fire DATA).
-- Outside a group that means officers: a raider's own copy only ever follows the
-- master looter, so nothing they do may make it look newer.
-- Comparing the whole data set is slow with a long history, so changes are only
-- noted here and counted once, just before the number is needed (L.bumpRev).
local dirtyAt, dirtyDelay
local revDirty, revTimer = false, false
local probeSeq, delaySeq = 0, 0
local probeActive, probeBest = false, nil
local pendingDirty = false
local lastBlockedFp
local function revPrint()
  local d = payload()
  d.rev, d.revAt = 0, 0
  return lib():Adler32(U.jsonEncode(d))
end
-- remember what the data looks like now without counting it as a change
local function rebase() revDirty = false if PEL.state then db().revPrint = revPrint() end end
function L.bumpRev()
  if not revDirty or not PEL.state then return end
  revDirty = false
  local fp = revPrint()
  if fp ~= db().revPrint then
    PEL.state.rev = (tonumber(PEL.state.rev) or 0) + 1
    PEL.state.revAt = time()
    db().revPrint = fp
  end
end
function L.changed(delay)
  if L._mirroring then return end
  if isProbeBlocking() then
    if not L._suppressRev and PEL.state and (L.probeState == "pending" or L.probeState == "probing")
        and inGroup() and PEL:RealMasterLooter() then
      pendingDirty = true
    end
    return
  end
  if L._suppressRev then
    if not revDirty and PEL.state then rebase() end
  elseif PEL.state and ((inGroup() and PEL:RealMasterLooter()) or (not inGroup() and PEL:IsOfficer())) then
    revDirty = true
    if not (C_Timer and C_Timer.After) then L.bumpRev()
    elseif not revTimer then
      revTimer = true
      C_Timer.After(inGroup() and 0.5 or 1, function() revTimer = false L.bumpRev() end)
    end
  end
  if not inGroup() or not PEL:RealMasterLooter() or isProbeBlocking() then return end
  local wait = delay or DEBOUNCE
  dirtyAt = now()
  dirtyDelay = wait
  if C_Timer and C_Timer.After then
    C_Timer.After(wait + 0.05, function()
      if dirtyAt and now() - dirtyAt >= (dirtyDelay or wait) then
        dirtyAt = nil
        dirtyDelay = nil
        local ok, err = pcall(L.send)
        if not ok then PEL:Print("Live update could not be sent: " .. tostring(err)) end
      end
    end)
  end
end

-- Shorter debounce after high-value raid events (awards, voids, completed trades).
function L.flushSoon()
  L.changed(L.FAST_DEBOUNCE)
end

-- Probe authorized officers in the group before auto-broadcasting on login or ML promotion,
-- so a crashed ML who reconnects with stale SavedVariables doesn't wipe the raid.
local function runPostReadyHooks()
  if PEL.Drops and PEL.Drops.RequestCatchUp then pcall(PEL.Drops.RequestCatchUp, PEL.Drops) end
  if PEL.Bags and PEL.Bags.PublishHeld then pcall(PEL.Bags.PublishHeld, PEL.Bags) end
end
function L.probeBeforeSend(fresh)
  if not inGroup() or not PEL:RealMasterLooter() then
    probeSeq = probeSeq + 1
    probeActive = false
    probeBest = nil
    pendingDirty = false
    L.probeState = "idle"
    return false
  end
  if L.staleHold ~= nil or L.probeState == "held" then return false end
  probeSeq = probeSeq + 1
  local mySeq = probeSeq
  if not probeActive then probeBest = nil end
  probeActive = true
  L.probeState = "probing"
  enqueue("H")
  local function finish()
    if mySeq ~= probeSeq or not probeActive then return end
    probeActive = false
    if not inGroup() or not PEL:RealMasterLooter() then
      pendingDirty = false
      L.probeState = "idle"
      return
    end
    local mine = L.freshness(PEL.state)
    if probeBest and L.compareFreshness(probeBest.info, mine) > 0 then
      L.probeState = "held"
      pendingDirty = false
      L.staleHold = { peer = probeBest.peer, peerInfo = probeBest.info, mine = mine, at = time() }
      PEL:Print("Paused live sync: " .. tostring(probeBest.peer) .. " has newer loot data (rev " .. probeBest.info.rev
        .. ", " .. probeBest.info.logCount .. " log entries vs your rev " .. mine.rev .. ", " .. mine.logCount
        .. "). Open Distribution > Export & Sync to recover their copy, or send yours anyway.")
      PEL:Fire("LIVE")
      return
    end
    L.probeState = "ready"
    if pendingDirty then
      pendingDirty = false
      revDirty = true
    end
    pcall(PEL.ApplyMyRollButtons, PEL)
    local ok, err = pcall(L.send, fresh)
    if not ok then PEL:Print("Live update could not be sent: " .. tostring(err)) end
    runPostReadyHooks()
  end
  if C_Timer and C_Timer.After then C_Timer.After(L.PROBE_SECONDS, finish) else finish() end
  return true
end

-- ML explicitly asks an officer to stream their newer snapshot back.
function L.requestRecovery(peer)
  if not inGroup() or not PEL:RealMasterLooter() then return false, "not master looter" end
  peer = peer or (L.staleHold and L.staleHold.peer)
  if not peer or peer == "" then return false, "no peer" end
  L.recoveringFrom = plain(peer)
  enqueue("P|" .. L.recoveringFrom)
  PEL:Print("Requesting loot data recovery from " .. L.recoveringFrom .. "...")
  PEL:Fire("LIVE")
  return true
end

-- ML explicitly overrides staleHold and pushes their own copy as authoritative.
function L.forceSendMine()
  if not inGroup() or not PEL:RealMasterLooter() then return false, "not master looter" end
  local peerRev = (L.staleHold and L.staleHold.peerInfo and L.staleHold.peerInfo.rev) or 0
  PEL.state.rev = math.max((tonumber(PEL.state.rev) or 0), peerRev) + 1
  PEL.state.revAt = time()
  probeSeq = probeSeq + 1
  delaySeq = delaySeq + 1
  probeActive = false
  probeBest = nil
  pendingDirty = false
  L.staleHold = nil
  L.recoveringFrom = nil
  L.probeState = "ready"
  local ok, res = L.send(true, { overrideStale = true })
  runPostReadyHooks()
  return ok, res
end

-- Anyone joining asks the master looter for a copy.
local lastAsk = 0
function L.ask()
  if not inGroup() or PEL:RealMasterLooter() then return end
  if now() - lastAsk < 20 then return end
  lastAsk = now()
  enqueue("Q")
end

----------------------------------------------------------------------
-- Receiving (everyone else)
----------------------------------------------------------------------
local parts = {}               -- [sender] = { id, total, got, chunks }
local lastAnswer = 0

local function decode(packed, expectedFp)
  local raw = lib():DecodeForWoWAddonChannel(packed)
  if not raw then return nil, "could not decode" end
  local json = lib():DecompressDeflate(raw)
  if not json then return nil, "could not decompress" end
  if expectedFp and expectedFp ~= "" and tostring(lib():Adler32(json)) ~= tostring(expectedFp) then
    return nil, "checksum mismatch"
  end
  local doc, err = U.jsonDecode(json)
  if not doc then return nil, err end
  doc = PEL.Sync.normalizeDoc(doc)
  if doc then doc.bis = PEL.state.bis or {} end   -- BiS isn't sent; keep ours so review shows no BiS difference
  return doc
end

local function deepCopy(v, seen)
  if v == U.null or type(v) ~= "table" then return v end
  seen = seen or {}
  if seen[v] then return seen[v] end
  local out = {}
  seen[v] = out
  for k, val in pairs(v) do out[k] = deepCopy(val, seen) end
  local mt = getmetatable(v)
  if mt then setmetatable(out, mt) end
  return out
end

-- Replace local data with the master looter's copy. The old data is kept for undo.
-- take = { [key] = true } limits it to those parts (nil = every part).
function L.mirror(doc, from, take)
  local st = PEL.state
  local backup = {}
  for _, k in ipairs(KEYS) do backup[k] = deepCopy(st[k]) end
  local snap = { at = time(), data = backup }
  local stack = db().liveBackups
  if type(stack) ~= "table" then stack = {} db().liveBackups = stack end
  stack[#stack + 1] = snap
  while #stack > L.MAX_BACKUPS do table.remove(stack, 1) end
  db().liveBackup = snap
  local theirs = partPrints(doc)
  for _, k in ipairs(KEYS) do
    if not take or take[k] then
      if k == "drops" or k == "nextDropId" or k == "dropClears" then
        -- merged below so a stale ML snapshot never wipes earlier raid drops
      else
        local v = doc[k]
        if v == U.null then v = nil end
        if v ~= nil or k == "held" or k == "currentWeek" then st[k] = v end
      end
    end
  end
  if (not take or take.drops or take.dropClears) and PEL.Drops and PEL.Drops.merge then
    PEL.Drops.merge(st, doc)
  end
  st.wins, st.weeks, st.spent, st.active, st.counted = st.wins or {}, st.weeks or {}, st.spent or {}, st.active or {}, st.counted or {}
  st.log, st.archive = st.log or {}, st.archive or {}
  st.cfg = st.cfg or {}
  for k, v in pairs(PEL.Rules.defaults or {}) do if st.cfg[k] == nil then st.cfg[k] = v end end
  for name in pairs(st.players or {}) do
    st.wins[name] = st.wins[name] or {}
    for _, m in ipairs({ "weeks", "spent", "active", "counted" }) do st[m][name] = st[m][name] or {} end
  end
  -- names of items the sender's game knows
  if type(doc.items) == "table" then
    PEL.db.itemCache = PEL.db.itemCache or {}
    for id, name in pairs(doc.items) do
      local k = tonumber(id) or id
      PEL.db.itemCache[k] = PEL.db.itemCache[k] or {}
      PEL.db.itemCache[k].name = PEL.db.itemCache[k].name or name
    end
  end
  L.pending = nil
  L.staleBlocked = nil
  lastBlockedFp = nil
  L.staleHold = nil
  L.recoveringFrom = nil
  probeSeq = probeSeq + 1
  probeActive = false
  probeBest = nil
  pendingDirty = false
  L.probeState = (inGroup() and PEL:RealMasterLooter()) and "ready" or "idle"
  -- what the master looter had, part by part: the base for comparing the next copy
  db().liveBase = theirs
  db().liveFingerprint = L.fingerprint()
  db().liveFrom = plain(from)
  L.status.got, L.status.gotFrom = time(), plain(from)
  L._mirroring = true
  PEL:Fire("DATA")
  L._mirroring = false
  rebase()
  PEL:Fire("LIVE")
end

function L.undo()
  local stack = db().liveBackups
  local b
  if type(stack) == "table" and #stack > 0 then
    b = table.remove(stack)
    db().liveBackup = stack[#stack]
  else
    b = db().liveBackup
    db().liveBackup = nil
  end
  if not b then return false end
  local prevRev = tonumber(PEL.state and PEL.state.rev) or 0
  for _, k in ipairs(KEYS) do PEL.state[k] = b.data[k] end
  db().liveFingerprint = nil
  lastBlockedFp = nil
  local activeML = inGroup() and PEL:RealMasterLooter()
  if activeML then
    PEL.state.rev = math.max(prevRev, tonumber(PEL.state.rev) or 0) + 1
    PEL.state.revAt = time()
  end
  L._mirroring = true
  PEL:Fire("DATA")
  L._mirroring = false
  rebase()
  if activeML and not isProbeBlocking() then
    local ok, err = pcall(L.send, true, { overrideStale = true })
    if not ok and PEL.Print then PEL:Print("Live update could not be sent: " .. tostring(err)) end
  end
  PEL:Fire("LIVE")
  return true
end

-- Has this officer changed anything since the last copy they took?
function L.hasLocalChanges()
  local st = PEL.state
  local empty = next(st.players or {}) == nil and #(st.log or {}) == 0
  if empty then return false end
  local fp = db().liveFingerprint
  if not fp then return true end
  return fp ~= L.fingerprint()
end

-- Which parts to take from the master looter's copy. A part is kept only when this
-- officer changed it since the last copy and the master looter didn't.
-- Returns take = { key = true }, kept = { labels }, replaced = { labels }.
function L.plan(doc)
  local mine, theirs, base = partPrints(), partPrints(doc), db().liveBase or {}
  local take, kept, replaced, seenK, seenR = {}, {}, {}, {}, {}
  for _, k in ipairs(KEYS) do
    if k == "rev" or k == "revAt" or MERGED[k] then
      take[k] = true   -- rev follows ML; drops are union-merged so both sides are kept
    elseif mine[k] ~= theirs[k] then
      local b = base[k]
      if b and theirs[k] == b then
        -- only I changed it: keep mine
        local lb = LABELS[k]
        if lb and not seenK[lb] then seenK[lb] = true kept[#kept + 1] = lb end
      else
        take[k] = true
        if b and mine[k] ~= b then
          -- we both changed it: the master looter's copy wins
          local lb = LABELS[k]
          if lb and not seenR[lb] then seenR[lb] = true replaced[#replaced + 1] = lb end
        end
      end
    end
  end
  return take, kept, replaced
end

function L.receive(doc, from, forced)
  -- Layer 2 guard: never auto-overwrite newer local loot data with a strictly older ML copy
  if not forced then
    local incInfo, myInfo = L.freshness(doc), L.freshness(PEL.state)
    -- a master looter on 1.0.28 or older doesn't count changes: go by the awards instead
    if doc.rev == nil then myInfo.rev = 0 end
    if L.compareFreshness(incInfo, myInfo) < 0 then
      L.staleBlocked = { from = plain(from), incoming = incInfo, mine = myInfo, doc = doc, at = time() }
      local bfp = tostring(incInfo.rev) .. ":" .. tostring(incInfo.logCount) .. ":" .. tostring(plain(from))
      if lastBlockedFp ~= bfp then
        lastBlockedFp = bfp
        if PEL:IsOfficer() then
          PEL:Print("Ignored older loot data from " .. tostring(plain(from)) .. " (their rev " .. incInfo.rev
            .. " vs your rev " .. myInfo.rev .. "). They may have crashed — open Distribution > Export & Sync to accept their copy or recover yours.")
        end
      end
      PEL:Fire("LIVE")
      return "blocked"
    end
  end
  if not PEL:IsOfficer() then
    L.mirror(doc, from)
    return "mirrored"
  end
  local first = db().liveBase == nil and L.hasLocalChanges()
  local take, kept, replaced = L.plan(doc)
  L.mirror(doc, from, take)
  local real = false
  for k in pairs(take) do if not MERGED[k] and k ~= "rev" and k ~= "revAt" then real = true end end
  if first and real then
    PEL:Print("Now following " .. tostring(plain(from)) .. "'s loot data. Open Distribution > Export & Sync and click Undo last update to undo.")
  elseif #replaced > 0 then
    PEL:Print("Took " .. tostring(plain(from)) .. "'s loot data. It replaced your own changes to: " .. table.concat(replaced, ", ") ..
      ". Open Distribution > Export & Sync and click Undo last update to undo.")
  end
  return (#kept > 0) and "merged" or "mirrored", kept, replaced
end

-- Officer escape hatch: explicitly accept a previously blocked ML snapshot.
function L.acceptBlocked()
  local b = L.staleBlocked
  if not (b and b.doc) then return false, "nothing blocked" end
  local doc, from = b.doc, b.from
  L.staleBlocked = nil
  lastBlockedFp = nil
  L.mirror(doc, from)
  PEL:Print("Accepted loot data from " .. tostring(from) .. ".")
  return true
end

-- After an officer reviews and applies an import, treat the result as in step.
function L.reviewed()
  L.pending = nil
  db().liveFingerprint = L.fingerprint()
  PEL:Fire("LIVE")
end

local function isAuthorizedOfficer(sender)
  if PEL.Roll and PEL.Roll.isAuthorizedSender then return PEL.Roll.isAuthorizedSender(sender) end
  return false
end

local recoveryParts = {}
function L.onMessage(text, sender)
  if not text or not sender then return end
  if same(sender, UnitName and UnitName("player")) then return end
  if text == "Q" then
    if PEL:RealMasterLooter() and not isProbeBlocking() and now() - lastAnswer > 15 then
      lastAnswer = now()
      L.send(true)
    end
    return
  end
  if text == "H" then
    -- ML login probe: authorized officers reply with their freshness tuple
    if same(sender, L.masterLooterName()) and PEL.RealOfficer and PEL:RealOfficer() then
      local info = L.freshness(PEL.state)
      if info.rev > 0 or info.logCount > 0 or info.nextId > 0 then
        enqueue("R|" .. info.rev .. "|" .. info.nextId .. "|" .. info.logCount .. "|" .. info.latestT)
      end
    end
    return
  end
  local rRev, rNext, rLog, rT = text:match("^R|(%d+)|(%d+)|(%d+)|(%d+)$")
  if rRev then
    if probeActive and PEL:RealMasterLooter() and isAuthorizedOfficer(sender) then
      local info = { rev = tonumber(rRev), nextId = tonumber(rNext), logCount = tonumber(rLog), latestT = tonumber(rT) }
      if not probeBest or L.compareFreshness(info, probeBest.info) > 0 then
        probeBest = { peer = plain(sender), info = info }
      end
    end
    return
  end
  local pTarget = text:match("^P|(.+)$")
  if pTarget then
    -- ML explicitly asked this officer to send their backup copy (bounded drop window)
    if same(sender, L.masterLooterName()) and same(pTarget, UnitName and UnitName("player")) and PEL.RealOfficer and PEL:RealOfficer() then
      sendPacked("B", L.DROP_AGE_FULL)
    end
    return
  end
  local bid, bi, btotal, bfp, bdata = text:match("^B|(%d+)|(%d+)|(%d+)|(%d+)|(.*)$")
  if bid then
    if not (PEL:RealMasterLooter() and L.recoveringFrom and same(sender, L.recoveringFrom) and isAuthorizedOfficer(sender)) then return end
    bi, btotal = tonumber(bi), tonumber(btotal)
    local p = recoveryParts[sender]
    if not p or p.id ~= bid then p = { id = bid, total = btotal, got = 0, chunks = {}, fp = bfp } recoveryParts[sender] = p end
    if not p.chunks[bi] then p.chunks[bi] = bdata p.got = p.got + 1 end
    if p.got < p.total then return end
    recoveryParts[sender] = nil
    local doc, err = decode(table.concat(p.chunks), p.fp)
    if not doc then PEL:Print("Could not read recovery data from " .. plain(sender) .. ": " .. tostring(err)) return end
    L.staleHold = nil
    L.recoveringFrom = nil
    L.probeState = "ready"
    L.mirror(doc, sender)
    PEL:Print("Recovered loot data from " .. plain(sender) .. " (rev " .. tostring(PEL.state.rev or 0) .. "). Live sync resumed.")
    L.send(true)
    runPostReadyHooks()
    return
  end
  local tag, id, i, total, fp, data = text:match("^(DF?)|(%d+)|(%d+)|(%d+)|(%d+)|(.*)$")
  if not id then return end
  -- only the real master looter's copy counts
  if not same(sender, L.masterLooterName()) then return end
  i, total = tonumber(i), tonumber(total)
  local p = parts[sender]
  if not p or p.id ~= id then p = { id = id, total = total, got = 0, chunks = {}, fp = fp, forced = (tag == "DF") } parts[sender] = p end
  if not p.chunks[i] then p.chunks[i] = data p.got = p.got + 1 end
  if p.got < p.total then return end
  parts[sender] = nil
  local doc, err = decode(table.concat(p.chunks), p.fp)
  if not doc then PEL:Print("Could not read the update from " .. plain(sender) .. ": " .. tostring(err)) return end
  L.receive(doc, sender, p.forced)
end

----------------------------------------------------------------------
-- Wiring
----------------------------------------------------------------------
if PEL.On then
  PEL:On("DATA", function() L.changed() end)
end

local f = CreateFrame and CreateFrame("Frame")
if f then
  local reg = (C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or RegisterAddonMessagePrefix
  if reg then pcall(reg, PREFIX) end
  f:RegisterEvent("CHAT_MSG_ADDON")
  f:RegisterEvent("GROUP_ROSTER_UPDATE")
  f:RegisterEvent("PLAYER_ENTERING_WORLD")
  f:RegisterEvent("PARTY_LOOT_METHOD_CHANGED")
  local wasGrouped, wasML, pendingFresh = false, false, false
  f:SetScript("OnEvent", function(_, event, a1, a2, _, a4)
    if event == "CHAT_MSG_ADDON" then
      if not PEL.Util.hidden(a1, a2, a4) and a1 == PREFIX then
        local ok, err = pcall(L.onMessage, a2, a4)
        if not ok and PEL.Print then PEL:Print("Live update error: " .. tostring(err)) end
      end
      return
    end
    local grouped = inGroup()
    if not grouped then
      probeSeq = probeSeq + 1
      delaySeq = delaySeq + 1
      probeActive = false
      probeBest = nil
      pendingDirty = false
      pendingFresh = false
      L.probeState = "idle"
      L.staleHold = nil
      L.recoveringFrom = nil
      L.staleBlocked = nil
      lastBlockedFp = nil
      L._resetQueue()
      wasGrouped, wasML = false, false
      return
    end
    local isML = PEL:RealMasterLooter()
    if isML and L.staleBlocked then
      L.staleBlocked = nil
      lastBlockedFp = nil
    end
    if not isML and (wasML or L.staleHold or L.recoveringFrom or probeActive or L.probeState ~= "idle") then
      probeSeq = probeSeq + 1
      delaySeq = delaySeq + 1
      probeActive = false
      probeBest = nil
      pendingDirty = false
      pendingFresh = false
      L.probeState = "idle"
      L.staleHold = nil
      L.recoveringFrom = nil
      if wasML then L._resetQueue() end
    end
    local isRealLogin = (event == "PLAYER_ENTERING_WORLD") and (a1 or a2 or (a1 == nil and a2 == nil))
    local mlTrigger = (event == "PARTY_LOOT_METHOD_CHANGED") or (grouped and not wasGrouped) or (isML and not wasML)
    if mlTrigger or isRealLogin then
      if isML then
        if L.staleHold ~= nil or L.probeState == "held" then
          pendingFresh = false
          wasGrouped, wasML = grouped, isML
          return
        end
        if L.probeState ~= "probing" then L.probeState = "pending" end
      end
      pendingFresh = pendingFresh or mlTrigger
      delaySeq = delaySeq + 1
      local myDelay = delaySeq
      if C_Timer and C_Timer.After then
        C_Timer.After(2, function()
          if myDelay ~= delaySeq then return end
          local fresh = pendingFresh
          pendingFresh = false
          local ok, err
          if PEL:RealMasterLooter() then
            ok, err = pcall(L.probeBeforeSend, fresh)
          else
            L.probeState = "idle"
            ok, err = pcall(L.ask)
          end
          if not ok then PEL:Print("Live update error: " .. tostring(err)) end
        end)
      end
    end
    wasGrouped, wasML = grouped, isML
  end)
end
