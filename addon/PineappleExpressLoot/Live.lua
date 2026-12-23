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
local KEYS = { "cfg", "currentWeek", "winsWeek", "players", "wins", "weeks", "spent", "active", "counted", "applied",
               "nextId", "log", "archive", "trades", "drops", "nextDropId", "dropClears", "prio", "bisCfg", "held", "dismissed" }
L.KEYS = KEYS
local LABELS = { players = "roster", wins = "wins and plus ones", weeks = "reserve weeks", spent = "reserve weeks",
                 active = "this week's reserves", counted = "this week's reserves", log = "awards", archive = "reset history",
                 trades = "trades", drops = "raid drops", dropClears = "raid drops", prio = "prio", bisCfg = "BiS settings", cfg = "loot rules", dismissed = "dismissed mismatches" }

L.pending = nil            -- { doc, from, at } waiting for an officer's review
L.status = { sent = nil, sentTo = nil, got = nil, gotFrom = nil, progress = nil }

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
  d.nextId = d.nextId or 0
  d.nextDropId = d.nextDropId or 0
  d.log = U.array(st.log or {})
  d.archive = U.array(st.archive or {})
  d.trades = U.array(st.trades or {})
  d.drops = U.array(st.drops or {})
  if type(d.held) == "table" and type(d.held.items) == "table" then U.array(d.held.items) end
  return d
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
  for _, k in ipairs(KEYS) do out[k] = lib():Adler32(U.jsonEncode({ v = d[k] })) end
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

local function pump()
  if #queue == 0 then sending = false L.status.progress = nil PEL:Fire("LIVE") return end
  sending = true
  local item = queue[1]
  if rawSend(item.text) then
    table.remove(queue, 1)
    if item.part then L.status.progress = item.part .. "/" .. item.total PEL:Fire("LIVE") end
    if C_Timer and C_Timer.After then C_Timer.After(0.12, pump) else pump() end
  else
    -- throttled: the game lets about one message a second through after a burst
    if C_Timer and C_Timer.After then C_Timer.After(1.1, pump) end
  end
end

local function enqueue(text, part, total)
  queue[#queue + 1] = { text = text, part = part, total = total }
  if not sending then pump() end
end

local lastSentPrint, seq = nil, 0
function L.send(force)
  if not inGroup() or not PEL:RealMasterLooter() then return false, "not master looter" end
  local json, fp = encoded(force and L.DROP_AGE_FULL or L.DROP_AGE)
  if not force and fp == lastSentPrint then return false, "unchanged" end
  lastSentPrint = fp
  local packed = lib():EncodeForWoWAddonChannel(lib():CompressDeflate(json))
  seq = (seq % 9999) + 1
  local id = tostring(seq)
  -- drop anything still waiting from an older copy
  for i = #queue, 1, -1 do if queue[i].part then table.remove(queue, i) end end
  local total = math.ceil(#packed / CHUNK)
  for i = 1, total do
    enqueue("D|" .. id .. "|" .. i .. "|" .. total .. "|" .. fp .. "|" .. packed:sub((i - 1) * CHUNK + 1, i * CHUNK), i, total)
  end
  L.status.sent, L.status.sentTo = time(), channel()
  PEL:Fire("LIVE")
  return true, total
end

-- Wait for changes to settle, then send once.
local dirtyAt
function L.changed()
  if not inGroup() or not PEL:RealMasterLooter() then return end
  dirtyAt = now()
  if C_Timer and C_Timer.After then
    C_Timer.After(DEBOUNCE + 0.1, function()
      if dirtyAt and now() - dirtyAt >= DEBOUNCE then
        dirtyAt = nil
        local ok, err = pcall(L.send)
        if not ok then PEL:Print("Live update could not be sent: " .. tostring(err)) end
      end
    end)
  end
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

local function decode(packed)
  local raw = lib():DecodeForWoWAddonChannel(packed)
  if not raw then return nil, "could not decode" end
  local json = lib():DecompressDeflate(raw)
  if not json then return nil, "could not decompress" end
  local doc, err = U.jsonDecode(json)
  if not doc then return nil, err end
  doc = PEL.Sync.normalizeDoc(doc)
  if doc then doc.bis = PEL.state.bis or {} end   -- BiS isn't sent; keep ours so review shows no BiS difference
  return doc
end

-- Replace local data with the master looter's copy. The old data is kept for undo.
-- take = { [key] = true } limits it to those parts (nil = every part).
function L.mirror(doc, from, take)
  local st = PEL.state
  local backup = {}
  for _, k in ipairs(KEYS) do backup[k] = st[k] end
  db().liveBackup = { at = time(), data = backup }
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
  -- what the master looter had, part by part: the base for comparing the next copy
  db().liveBase = theirs
  db().liveFingerprint = L.fingerprint()
  db().liveFrom = plain(from)
  L.status.got, L.status.gotFrom = time(), plain(from)
  PEL:Fire("DATA")
  PEL:Fire("LIVE")
end

function L.undo()
  local b = db().liveBackup
  if not b then return false end
  for k, v in pairs(b.data) do PEL.state[k] = v end
  db().liveBackup = nil
  db().liveFingerprint = nil
  PEL:Fire("DATA")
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
    if MERGED[k] then
      take[k] = true   -- both sides are kept, so there is nothing to choose or report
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

function L.receive(doc, from)
  if not PEL:IsOfficer() then
    L.mirror(doc, from)
    return "mirrored"
  end
  local first = db().liveBase == nil and L.hasLocalChanges()
  local take, kept, replaced = L.plan(doc)
  L.mirror(doc, from, take)
  local real = false
  for k in pairs(take) do if not MERGED[k] then real = true end end
  if first and real then
    PEL:Print("Now following " .. tostring(plain(from)) .. "'s loot data. /pxl live undo puts back what you had before.")
  elseif #replaced > 0 then
    PEL:Print("Took " .. tostring(plain(from)) .. "'s loot data. It replaced your own changes to: " .. table.concat(replaced, ", ") ..
      ". /pxl live undo puts them back.")
  end
  return (#kept > 0) and "merged" or "mirrored", kept, replaced
end

-- After an officer reviews and applies an import, treat the result as in step.
function L.reviewed()
  L.pending = nil
  db().liveFingerprint = L.fingerprint()
  PEL:Fire("LIVE")
end

function L.onMessage(text, sender)
  if not text or not sender then return end
  if same(sender, UnitName and UnitName("player")) then return end
  if text == "Q" then
    if PEL:RealMasterLooter() and now() - lastAnswer > 15 then
      lastAnswer = now()
      L.send(true)
    end
    return
  end
  local id, i, total, fp, data = text:match("^D|(%d+)|(%d+)|(%d+)|(%d+)|(.*)$")
  if not id then return end
  -- only the real master looter's copy counts
  if not same(sender, L.masterLooterName()) then return end
  i, total = tonumber(i), tonumber(total)
  local p = parts[sender]
  if not p or p.id ~= id then p = { id = id, total = total, got = 0, chunks = {}, fp = fp } parts[sender] = p end
  if not p.chunks[i] then p.chunks[i] = data p.got = p.got + 1 end
  if p.got < p.total then return end
  parts[sender] = nil
  local doc, err = decode(table.concat(p.chunks))
  if not doc then PEL:Print("Could not read the update from " .. plain(sender) .. ": " .. tostring(err)) return end
  L.receive(doc, sender)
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
  local wasGrouped = false
  f:SetScript("OnEvent", function(_, event, a1, a2, _, a4)
    if event == "CHAT_MSG_ADDON" then
      if not PEL.Util.hidden(a1, a2, a4) and a1 == PREFIX then
        local ok, err = pcall(L.onMessage, a2, a4)
        if not ok and PEL.Print then PEL:Print("Live update error: " .. tostring(err)) end
      end
      return
    end
    local grouped = inGroup()
    if event == "PARTY_LOOT_METHOD_CHANGED" or (grouped and not wasGrouped) or event == "PLAYER_ENTERING_WORLD" then
      local fresh = event == "PARTY_LOOT_METHOD_CHANGED" or (grouped and not wasGrouped)
      if PEL:RealMasterLooter() and PEL.Drops and PEL.Drops.RequestCatchUp then
        pcall(PEL.Drops.RequestCatchUp, PEL.Drops)
      end
      if C_Timer and C_Timer.After then
        C_Timer.After(2, function()
          local ok, err
          if PEL:RealMasterLooter() then
            -- my roll buttons go out with the first copy
            pcall(PEL.ApplyMyRollButtons, PEL)
            ok, err = pcall(L.send, fresh)
          else ok, err = pcall(L.ask) end
          if not ok then PEL:Print("Live update error: " .. tostring(err)) end
        end)
      end
    end
    wasGrouped = grouped
  end)
end
