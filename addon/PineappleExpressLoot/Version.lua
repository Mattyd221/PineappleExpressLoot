-- Version.lua: officer-initiated raid version check over addon messages (PXLV).
--   Only officers and above (RealOfficer / RealMasterLooter) may trigger a raid
--   check. Every member with PEL replies over RAID/PARTY so ALL officers and
--   above receive the live results regardless of which officer initiated it.
local _, PEL = ...
PEL = PEL or (_G.PEL_TEST or {})
local U = PEL.Util

local V = {}
PEL.Version = V

local PREFIX = "PXLV"
V.PREFIX = PREFIX
V.COOLDOWN = 10
V.COLLECT_SECONDS = 3.5

V.last = nil   -- { id, by, startedAt, done, roster, responses }

local function now() return (GetTime and GetTime()) or time() end
local function inRaid() return IsInRaid and IsInRaid() end
local function inGroup() return IsInGroup and IsInGroup() end
local function channel()
  if inRaid() then return "RAID" end
  if inGroup() then return "PARTY" end
end

local function send(text)
  local ch = channel()
  if not ch then return false end
  local fn = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
  if not fn then return false end
  return pcall(fn, PREFIX, text, ch)
end
V.send = send

-- Only real officers and real Master Looters can initiate or receive raid checks.
function V.canCheck()
  if not PEL.db then return false end
  return (PEL:RealOfficer() or PEL:RealMasterLooter()) and true or false
end

-- Compare semantic version strings ("1.0.25" > "1.0.9"). Returns 1, -1, or 0.
function V.compare(a, b)
  a, b = tostring(a or ""), tostring(b or "")
  if a == b then return 0 end
  local pa, pb = {}, {}
  for n in a:gmatch("%d+") do pa[#pa + 1] = tonumber(n) end
  for n in b:gmatch("%d+") do pb[#pb + 1] = tonumber(n) end
  local len = math.max(#pa, #pb)
  if len == 0 then return a > b and 1 or -1 end
  for i = 1, len do
    local na, nb = pa[i] or 0, pb[i] or 0
    if na ~= nb then return na > nb and 1 or -1 end
  end
  return 0
end

function V.snapshotRoster()
  local out, seen = {}, {}
  local function add(name, class, online)
    if not name or name == "" then return end
    local canon = PEL:Canonical(U.stripRealm(name))
    local fk = U.fullKey(canon)
    if seen[fk] then return end
    seen[fk] = true
    local pl = PEL.state and PEL.state.players and PEL.state.players[canon]
    out[#out + 1] = { name = canon, class = (class and class ~= "" and class:upper()) or (pl and pl.class) or nil, online = online ~= false }
  end
  if inRaid() and GetRaidRosterInfo and GetNumGroupMembers then
    for i = 1, GetNumGroupMembers() or 0 do
      local name, _, _, _, _, fileName, _, online = GetRaidRosterInfo(i)
      if name then add(name, fileName, online) end
    end
  elseif inGroup() then
    if UnitName then
      local _, cls = UnitClass and UnitClass("player")
      add(UnitName("player"), cls, true)
    end
    local n = GetNumGroupMembers and GetNumGroupMembers() or 0
    for i = 1, n do
      local u = "party" .. i
      local nm = UnitName and UnitName(u)
      if nm then
        local _, cls = UnitClass and UnitClass(u)
        local on = not UnitIsConnected or UnitIsConnected(u)
        add(nm, cls, on)
      end
    end
  elseif UnitName then
    local _, cls = UnitClass and UnitClass("player")
    add(UnitName("player"), cls, true)
  end
  return out
end

local lastSentAt, lastRecvAt, seq = -1000, -1000, 0

-- Start collecting responses for reqId on an officer/ML client.
function V.begin(reqId, by)
  local me = PEL:Me()
  local myVer = PEL:GetVersion()
  local roster = V.snapshotRoster()
  local responses = {}
  if me and me ~= "" then
    responses[U.fullKey(me)] = { name = me, version = myVer, at = time() }
  end
  V.last = {
    id = tostring(reqId),
    by = by or me,
    startedAt = time(),
    done = false,
    roster = roster,
    responses = responses,
  }
  PEL:Fire("VERSION")
  local idCopy = V.last.id
  if C_Timer and C_Timer.After then
    C_Timer.After(V.COLLECT_SECONDS, function()
      if V.last and V.last.id == idCopy and not V.last.done then
        V.finish(idCopy)
      end
    end)
  end
  return V.last
end

-- Build sorted rows and summary counts from the most recent check (V.last).
-- Sort order: outdated -> waiting/missing -> offline -> up to date (alpha within group).
local STATUS_ORDER = { outdated = 1, waiting = 2, missing = 2, offline = 3, ok = 4 }

function V.rows(snap)
  snap = snap or V.last
  if not snap then return {}, nil end
  local latest = PEL:GetVersion()
  for _, r in pairs(snap.responses or {}) do
    if r.version and r.version ~= "" and r.version ~= "dev" then
      if latest == "dev" or V.compare(r.version, latest) > 0 then latest = r.version end
    end
  end

  local seen, entries = {}, {}
  for _, m in ipairs(snap.roster or {}) do
    local fk = U.fullKey(m.name)
    seen[fk] = true
    local resp = snap.responses and snap.responses[fk]
    entries[#entries + 1] = { name = m.name, class = m.class, online = m.online, version = resp and resp.version or nil }
  end
  for fk, resp in pairs(snap.responses or {}) do
    if not seen[fk] then
      local pl = PEL.state and PEL.state.players and PEL.state.players[resp.name]
      entries[#entries + 1] = { name = resp.name, class = pl and pl.class or nil, online = true, version = resp.version }
    end
  end

  local sum = { latest = latest, ok = 0, outdated = 0, waiting = 0, missing = 0, offline = 0, total = #entries,
                by = snap.by, startedAt = snap.startedAt, done = snap.done and true or false }
  local rows = {}
  for _, e in ipairs(entries) do
    local status
    if e.version then
      if latest ~= "dev" and e.version ~= "dev" and V.compare(e.version, latest) < 0 then
        status = "outdated"
        sum.outdated = sum.outdated + 1
      else
        status = "ok"
        sum.ok = sum.ok + 1
      end
    elseif not e.online then
      status = "offline"
      sum.offline = sum.offline + 1
    elseif not snap.done then
      status = "waiting"
      sum.waiting = sum.waiting + 1
    else
      status = "missing"
      sum.missing = sum.missing + 1
    end
    rows[#rows + 1] = { name = e.name, class = e.class, version = e.version, status = status, online = e.online }
  end
  table.sort(rows, function(a, b)
    local oa, ob = STATUS_ORDER[a.status] or 9, STATUS_ORDER[b.status] or 9
    if oa ~= ob then return oa < ob end
    return (a.name or ""):lower() < (b.name or ""):lower()
  end)
  return rows, sum
end

function V.finish(reqId)
  local snap = V.last
  if not snap or (reqId and snap.id ~= tostring(reqId)) or snap.done then return false end
  snap.done = true
  PEL:Fire("VERSION")
  if not V.canCheck() then return true end
  local rows, sum = V.rows(snap)
  if not sum then return true end
  local parts = { sum.ok .. " up to date (v" .. tostring(sum.latest) .. ")" }
  if sum.outdated > 0 then
    local list = {}
    for _, r in ipairs(rows) do if r.status == "outdated" then list[#list + 1] = r.name .. " (v" .. r.version .. ")" end end
    parts[#parts + 1] = sum.outdated .. " outdated: " .. table.concat(list, ", ")
  end
  if sum.missing > 0 then
    local list = {}
    for _, r in ipairs(rows) do if r.status == "missing" then list[#list + 1] = r.name end end
    parts[#parts + 1] = sum.missing .. " no response: " .. table.concat(list, ", ")
  end
  PEL:Print("Version check (by " .. tostring(sum.by or "?") .. "): " .. table.concat(parts, " · "))
  return true
end

function V:Check()
  local myVer = PEL:GetVersion()
  if not inGroup() then
    PEL:Print("Pineapple Express Loot v" .. tostring(myVer) .. ".")
    return true, "solo"
  end
  if not V.canCheck() then
    PEL:Print("Pineapple Express Loot v" .. tostring(myVer) .. ". Only officers or the master looter can run a raid version check.")
    return false, "not_authorized"
  end
  local t = now()
  if t - lastSentAt < V.COOLDOWN then
    PEL:Print("Version check was just run. Wait a few seconds and try again.")
    return false, "cooldown"
  end
  lastSentAt = t
  lastRecvAt = t
  seq = (seq % 9999) + 1
  local reqId = tostring((time() % 100000) * 10 + (seq % 10))
  V.begin(reqId, PEL:Me())
  V.send("Q;" .. reqId)
  return true, reqId
end

function V:OnAddon(text, sender)
  if U.hidden(text, sender) then return end
  if not text or not sender then return end
  local op, reqId, ver = text:match("^(%a);([^;]*);?(.*)$")
  if not op or not reqId or reqId == "" then return end

  if op == "Q" then
    if PEL.Roll and PEL.Roll.isAuthorizedSender and not PEL.Roll.isAuthorizedSender(sender) then return end
    local isMe = U.samePlayer(sender, UnitName and UnitName("player") or "")
    if isMe then return end
    local t = now()
    if V.last and V.last.id == reqId then return end
    if t - lastRecvAt < V.COOLDOWN then return end
    lastRecvAt = t
    local reply = "R;" .. reqId .. ";" .. tostring(PEL:GetVersion())
    if C_Timer and C_Timer.After then
      local delay = 0.05 + (math.random and math.random() * 1.45 or 0)
      C_Timer.After(delay, function() V.send(reply) end)
    else
      V.send(reply)
    end
    if V.canCheck() and not (V.last and not V.last.done) then
      V.begin(reqId, PEL:Canonical(U.stripRealm(sender)))
    end
  elseif op == "R" then
    if not V.canCheck() then return end
    local snap = V.last
    if not snap or snap.id ~= reqId then return end
    ver = tostring(ver or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if ver == "" then return end
    local canon = PEL:Canonical(U.stripRealm(sender))
    local fk = U.fullKey(canon)
    snap.responses[fk] = { name = canon, version = ver, at = time() }
    PEL:Fire("VERSION")
  end
end

function V._resetCooldown()
  lastSentAt, lastRecvAt = -1000, -1000
end

local reg = (C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or RegisterAddonMessagePrefix
if reg then pcall(reg, PREFIX) end

local f = CreateFrame and CreateFrame("Frame")
if f then
  f:RegisterEvent("CHAT_MSG_ADDON")
  f:SetScript("OnEvent", function(_, event, a1, a2, _, a4)
    if event == "CHAT_MSG_ADDON" and not U.hidden(a1, a2, a4) and a1 == PREFIX then
      local ok, err = pcall(V.OnAddon, V, a2, a4)
      if not ok and PEL.Print then PEL:Print("Version check error: " .. tostring(err)) end
    end
  end)
end
