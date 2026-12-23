-- Gear.lua: share what each raider wears, so prio can skip players who already have
-- the item or something better in that slot. Each addon sends its own gear to the
-- group over addon messages; nothing is posted in chat.
local _, PEL = ...
PEL = PEL or (_G.PEL_TEST or {})
local U = PEL.Util

local G = {}
PEL.Gear = G

local PREFIX = "PXLG"
G.PREFIX = PREFIX

-- OneForAll slot names -> inventory slot ids.
G.SLOTS = {
  head = 1, neck = 2, shoulder = 3, chest = 5, waist = 6, legs = 7, feet = 8, wrist = 9, hands = 10,
  finger1 = 11, finger2 = 12, trinket1 = 13, trinket2 = 14, back = 15, mainhand = 16, offhand = 17, ranged = 18,
}
local ORDER = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }

-- What I am wearing: { [invSlot] = itemId or 0 }
function G.mine()
  local out = {}
  for _, inv in ipairs(ORDER) do
    out[inv] = (GetInventoryItemID and GetInventoryItemID("player", inv)) or 0
  end
  return out
end

-- "1:12587,2:22150" in chunks that fit an addon message.
function G.encode(slots)
  local chunks, cur = {}, {}
  for _, inv in ipairs(ORDER) do
    if slots[inv] ~= nil then
      cur[#cur + 1] = inv .. ":" .. (slots[inv] or 0)
      if #cur == 9 then chunks[#chunks + 1] = table.concat(cur, ",") cur = {} end
    end
  end
  if #cur > 0 then chunks[#chunks + 1] = table.concat(cur, ",") end
  return chunks
end

function G.decode(text)
  local out, n = {}, 0
  for inv, id in tostring(text or ""):gmatch("(%d+):(%d+)") do
    out[tonumber(inv)] = tonumber(id)
    n = n + 1
  end
  return out, n
end

local function store()
  PEL.db.gear = PEL.db.gear or {}
  return PEL.db.gear
end

function G.save(name, slots)
  local key = U.fullKey(name)
  local e = store()[key] or { name = U.stripRealm(name), slots = {} }
  for inv, id in pairs(slots) do e.slots[inv] = id end
  e.t = time()
  store()[key] = e
  PEL:Fire("GEAR")
end

function G.get(name)
  local s = store()
  local fk = U.fullKey(name or "")
  if fk == "" then return nil end
  if s[fk] then return s[fk] end
  -- fallback for single-word queries when unambiguous on both gear store and roster
  -- (never match a distinct two-word name like "John Smith" or an ambiguous first name)
  if not fk:find(" ", 1, true) then
    if PEL.nameIndex and PEL.nameIndex[fk] == false then return nil end
    if PEL.fullNameIndex and PEL.fullNameIndex[fk] then return nil end
    local hit, count = nil, 0
    for k, v in pairs(s) do
      if U.key(k) == fk then hit = v count = count + 1 end
    end
    if count == 1 then return hit end
  end
  return nil
end

-- The inventory slots an item can go in: one, or two for rings and trinkets.
function G.slotsFor(equipLoc)
  local inv = PEL.Roll and PEL.Roll.EQUIP_TO_INV and PEL.Roll.EQUIP_TO_INV[equipLoc or ""]
  if not inv then return nil end
  return { inv, (inv == 11 or inv == 13) and inv + 1 or nil }
end

-- What I wear where this item goes: { itemId, ... } (empty: nothing there), nil when it isn't worn.
function G.myWorn(equipLoc)
  local slots = G.slotsFor(equipLoc)
  if not slots then return nil end
  local ids = {}
  for _, slot in ipairs(slots) do
    local id = GetInventoryItemID and GetInventoryItemID("player", slot)
    if not id and GetInventoryItemLink then
      local l = GetInventoryItemLink("player", slot)
      id = l and tonumber(l:match("item:(%d+)"))
    end
    if id then ids[#ids + 1] = id end
  end
  return ids
end

-- What a player wears where this item goes. `worn` is what they sent with their
-- choice in this roll (always current); otherwise their last shared or inspected
-- gear. Nil: we don't know.
function G.worn(name, equipLoc, worn)
  local key = U.fullKey(name or "")
  if U.samePlayer(name or "", UnitName and UnitName("player") or "") then return G.myWorn(equipLoc) end
  if worn and worn[key] then return worn[key] end
  local g, slots = G.get(name), G.slotsFor(equipLoc)
  if not (g and slots) then return nil end
  local ids = {}
  for _, slot in ipairs(slots) do
    local id = g.slots[slot]
    if id and id ~= 0 then ids[#ids + 1] = id end
  end
  return ids
end

function G.count()
  local n = 0
  for _ in pairs(store()) do n = n + 1 end
  return n
end

----------------------------------------------------------------------
-- Sending and receiving
----------------------------------------------------------------------
local function channel()
  if IsInRaid and IsInRaid() then return "RAID" end
  if IsInGroup and IsInGroup() then return "PARTY" end
end

local function send(text, ch, target)
  local fn = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
  if not fn then return false end
  return pcall(fn, PREFIX, text, ch, target)
end

local lastSent = 0
function G.broadcast(force)
  local mine = G.mine()
  G.save(PEL:Me(), mine)
  local ch = channel()
  if not ch then return false, "not in a group" end
  local now = GetTime and GetTime() or time()
  if not force and now - lastSent < 10 then return false, "sent recently" end
  lastSent = now
  for _, chunk in ipairs(G.encode(mine)) do send("G;" .. chunk, ch) end
  return true
end

----------------------------------------------------------------------
-- Players without the addon don't share their gear, so the master looter's
-- addon inspects them: one at a time, only when a roll needs it and they are in
-- range, and never while you have an inspect window open yourself.
----------------------------------------------------------------------
local queue, tried, asking = {}, {}, nil
local function clock() return (GetTime and GetTime()) or time() end
local function unitOf(name) return PEL.Trade and PEL.Trade.UnitFor and PEL.Trade:UnitFor(name) or nil end

local function nextInspect()
  if asking and clock() - asking.at < 3 then return end
  asking = nil
  if not (NotifyInspect and CanInspect) then queue = {} return end
  if InspectFrame and InspectFrame.IsShown and InspectFrame:IsShown() then return end
  while #queue > 0 do
    local name = table.remove(queue, 1)
    local unit = unitOf(name)
    if unit and unit ~= "player" and CanInspect(unit) then
      asking = { name = name, unit = unit, guid = UnitGUID and UnitGUID(unit), at = clock() }
      NotifyInspect(unit)
      return
    end
  end
end

-- Look up a player's gear if we have none from this session. Safe to call often.
function G.want(name)
  local key = U.fullKey(name or "")
  if key == "" or U.samePlayer(name, UnitName and UnitName("player") or "") then return end
  if tried[key] and clock() - tried[key] < 60 then return end
  local g = G.get(name)
  if g and time() - (g.t or 0) < 3600 then return end
  tried[key] = clock()
  queue[#queue + 1] = name
  pcall(nextInspect)
end

function G.onInspect(guid)
  local a = asking
  if not a then return end
  if not U.hidden(guid) and a.guid and not U.hidden(a.guid) and guid and guid ~= a.guid then return end
  asking = nil
  -- the unit may have changed places in the raid since we asked
  if unitOf(a.name) ~= a.unit then return end
  local slots, n = {}, 0
  for _, inv in ipairs(ORDER) do
    local id = GetInventoryItemID and GetInventoryItemID(a.unit, inv)
    if U.hidden(id) then return end
    slots[inv] = id or 0
    if id then n = n + 1 end
  end
  if n > 0 then G.save(a.name, slots) end
end
if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(1.5, function() if asking or #queue > 0 then pcall(nextInspect) end end) end

-- Ask everyone in the group to send their gear.
function G.request()
  local ch = channel()
  if ch then send("?", ch) end
end

function G.onMessage(prefix, text, channelName, sender)
  if prefix ~= PREFIX or not text or not sender then return end
  if U.samePlayer(sender, PEL:Me() or "") then return end
  if text == "?" then
    G.broadcast(false)
  elseif text:sub(1, 2) == "G;" then
    local slots, n = G.decode(text:sub(3))
    if n > 0 then G.save(sender, slots) end
  end
end

----------------------------------------------------------------------
-- Events
----------------------------------------------------------------------
local reg = (C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or RegisterAddonMessagePrefix
if reg then pcall(reg, PREFIX) end

local f = CreateFrame("Frame")
f:RegisterEvent("CHAT_MSG_ADDON")
f:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
f:RegisterEvent("GROUP_ROSTER_UPDATE")
f:RegisterEvent("PLAYER_LOGIN")
pcall(f.RegisterEvent, f, "INSPECT_READY")
local pending = false
local later
function later()
  if pending then return end
  pending = true
  local delay = 2 + (math.random and math.random() * 3 or 0)
  if C_Timer and C_Timer.After then
    C_Timer.After(delay, function()
      pending = false
      if not PEL.db then return end
      -- sent moments ago: try again, or a second gear change would never go out
      local ok, why = G.broadcast(false)
      if not ok and why == "sent recently" then later() end
    end)
  else
    pending = false
  end
end
f:SetScript("OnEvent", function(_, event, a1, a2, a3, a4)
  if not PEL.db then return end
  if event == "CHAT_MSG_ADDON" then
    if not PEL.Util.hidden(a1, a2, a3, a4) then G.onMessage(a1, a2, a3, a4) end
  elseif event == "INSPECT_READY" then
    pcall(G.onInspect, a1)
  elseif event == "PLAYER_LOGIN" then
    G.save(PEL:Me(), G.mine())
  else
    later()
    if event == "GROUP_ROSTER_UPDATE" then G.request() end
  end
end)
