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
  if s[fk] then return s[fk] end
  -- fallback for single-word queries or legacy first-word entries when unambiguous
  if fk ~= "" and not fk:find(" ", 1, true) then
    local hit, count = nil, 0
    for k, v in pairs(s) do
      if U.key(k) == fk then hit = v count = count + 1 end
    end
    if count == 1 then return hit end
  end
  return s[U.key(name or "")]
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
local pending = false
local function later()
  if pending then return end
  pending = true
  local delay = 2 + (math.random and math.random() * 3 or 0)
  if C_Timer and C_Timer.After then
    C_Timer.After(delay, function() pending = false if PEL.db then G.broadcast(false) end end)
  else
    pending = false
  end
end
f:SetScript("OnEvent", function(_, event, a1, a2, a3, a4)
  if not PEL.db then return end
  if event == "CHAT_MSG_ADDON" then
    if not PEL.Util.hidden(a1, a2, a3, a4) then G.onMessage(a1, a2, a3, a4) end
  elseif event == "PLAYER_LOGIN" then
    G.save(PEL:Me(), G.mine())
  else
    later()
    if event == "GROUP_ROSTER_UPDATE" then G.request() end
  end
end)
