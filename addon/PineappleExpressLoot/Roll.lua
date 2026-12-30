-- Roll.lua: run a roll for one item.
--   The master looter or an officer starts it (Alt+Click an item, or from the Roll tab).
--   Every raider's addon gets a popup and picks MS, OS, TM or Pass; MS rolls use their
--   weighted range. Rolls are read from the system roll messages and checked against
--   the range each player should have used. The officer sees the ranked list, can click
--   any player to pick them instead of the default, and awards.
local _, PEL = ...
PEL = PEL or (_G.PEL_TEST or {})
-- This client may only have C_Item.GetItemInfo (the global was removed); look both up at call time.
local function GetItemInfo(...) local f = _G.GetItemInfo or (C_Item and C_Item.GetItemInfo) if f then return f(...) end end
local function GetItemInfoInstant(...) local f = _G.GetItemInfoInstant or (C_Item and C_Item.GetItemInfoInstant) if f then return f(...) end end
local R, U = PEL.Rules, PEL.Util

local Roll = {}
PEL.Roll = Roll

local PREFIX = "PXLR"
Roll.PREFIX = PREFIX
Roll.KINDS = { "MS", "OS", "TM", "PASS" }

-- Officers and the master looter run rolls. Alone (no group) you may too, so you can test.
function Roll.canRun()
  if PEL:CanManage() then return true end
  return not (IsInGroup and IsInGroup())
end

----------------------------------------------------------------------
-- Items
----------------------------------------------------------------------
function Roll.itemId(x)
  if type(x) == "number" then return x end
  return tonumber(tostring(x or ""):match("item:(%d+)")) or tonumber(x)
end

-- Armor each class can wear, plus relics.
local ARMOR_TIERS = { CLOTH = 1, LEATHER = 2, MAIL = 3, PLATE = 4 }
local CLASS_ARMOR = { WARRIOR = 4, PALADIN = 4, HUNTER = 3, SHAMAN = 3, ROGUE = 2, DRUID = 2, PRIEST = 1, MAGE = 1, WARLOCK = 1 }
local CLASS_SHIELD = { WARRIOR = true, PALADIN = true, SHAMAN = true }
local CLASS_RELIC = { DRUID = "Idol", PALADIN = "Libram", SHAMAN = "Totem" }

-- Weapon skills each class can learn, keyed by the item's subtype. Checked against
-- WoW Forever's own class skill table (build 1.60.1.71619), which adds one-handed
-- axes for rogues and polearms for druids to the Classic list.
-- Fishing poles and miscellaneous weapons are open to everyone.
local WEAPON_CLASSES = {
  ["one-handed axes"]   = { WARRIOR = 1, PALADIN = 1, HUNTER = 1, ROGUE = 1, SHAMAN = 1 },
  ["two-handed axes"]   = { WARRIOR = 1, PALADIN = 1, HUNTER = 1, SHAMAN = 1 },
  ["one-handed maces"]  = { WARRIOR = 1, PALADIN = 1, ROGUE = 1, SHAMAN = 1, DRUID = 1, PRIEST = 1 },
  ["two-handed maces"]  = { WARRIOR = 1, PALADIN = 1, SHAMAN = 1, DRUID = 1 },
  ["one-handed swords"] = { WARRIOR = 1, PALADIN = 1, HUNTER = 1, ROGUE = 1, MAGE = 1, WARLOCK = 1 },
  ["two-handed swords"] = { WARRIOR = 1, PALADIN = 1, HUNTER = 1 },
  ["polearms"]          = { WARRIOR = 1, PALADIN = 1, HUNTER = 1, DRUID = 1 },
  ["staves"]            = { WARRIOR = 1, HUNTER = 1, SHAMAN = 1, DRUID = 1, PRIEST = 1, MAGE = 1, WARLOCK = 1 },
  ["daggers"]           = { WARRIOR = 1, HUNTER = 1, ROGUE = 1, SHAMAN = 1, DRUID = 1, PRIEST = 1, MAGE = 1, WARLOCK = 1 },
  ["fist weapons"]      = { WARRIOR = 1, HUNTER = 1, ROGUE = 1, SHAMAN = 1, DRUID = 1 },
  ["bows"]              = { WARRIOR = 1, HUNTER = 1, ROGUE = 1 },
  ["crossbows"]         = { WARRIOR = 1, HUNTER = 1, ROGUE = 1 },
  ["guns"]              = { WARRIOR = 1, HUNTER = 1, ROGUE = 1 },
  ["thrown"]            = { WARRIOR = 1, HUNTER = 1, ROGUE = 1 },
  ["wands"]             = { PRIEST = 1, MAGE = 1, WARLOCK = 1 },
}

-- An unknown class (or an item type we don't know) is always allowed.
function Roll.canUse(class, itemType, subType)
  class = (class or ""):upper()
  if class == "" or not CLASS_ARMOR[class] or not subType then return true end
  local s = subType:lower()
  if itemType == "Weapon" then
    local who = WEAPON_CLASSES[s]
    if not who then return true end
    return who[class] ~= nil
  end
  if itemType ~= "Armor" then return true end
  if ARMOR_TIERS[s:upper()] then return CLASS_ARMOR[class] >= ARMOR_TIERS[s:upper()] end
  if s:find("shield") then return CLASS_SHIELD[class] or false end
  for cls, word in pairs(CLASS_RELIC) do
    if s:find(word:lower()) then return class == cls end
  end
  return true   -- cloaks, rings, necks and anything else
end

-- A player's class token (WARRIOR, ...): the roster first, then the group.
function Roll.classOf(name)
  local pl = name and PEL.state and PEL.state.players[name]
  if pl and pl.class and pl.class ~= "" then return pl.class:upper() end
  if not (name and UnitName and UnitClass and GetNumGroupMembers) then return nil end
  local raid = IsInRaid and IsInRaid()
  local units = { "player" }
  for i = 1, GetNumGroupMembers() or 0 do units[#units + 1] = (raid and "raid" or "party") .. i end
  for _, unit in ipairs(units) do
    local nm = UnitName(unit)
    if nm and U.samePlayer(nm, name) then
      local _, token = UnitClass(unit)
      return token
    end
  end
end

-- Can this player use the session's item? Unknown class or item: yes.
local function playerCanUse(s, name)
  local it = s.item or {}
  if not it.itemType and it.id then
    local info = Roll.info(it.id, true)
    it.itemType, it.subType = info.itemType, info.subType
  end
  return Roll.canUse(Roll.classOf(name), it.itemType, it.subType)
end

-- A hidden tooltip loads an item the client has not seen yet; its first line is the name.
local scanTip
local function warmName(id)
  if not (CreateFrame and id) then return nil end
  if scanTip == nil then
    local ok, f = pcall(CreateFrame, "GameTooltip", "PELScanTip", nil, "GameTooltipTemplate")
    scanTip = (ok and f) or false
  end
  if not scanTip then return nil end
  pcall(function() scanTip:SetOwner(UIParent, "ANCHOR_NONE") scanTip:SetHyperlink("item:" .. id) end)
  local fs = _G["PELScanTipTextLeft1"]
  local t = fs and fs.GetText and fs:GetText()
  -- the tooltip's first line is drawn in the item's quality colour
  local q
  if fs and fs.GetTextColor then
    local ok, r, g, b = pcall(fs.GetTextColor, fs)
    if ok and r then q = Roll.qualityFromColor(r, g, b) end
  end
  pcall(scanTip.Hide, scanTip)
  if t and t ~= "" and not t:lower():find("retrieving", 1, true) then return t, q end
end

-- Nearest item quality for a colour (0-1 floats). Nil when nothing is close.
local QCOL = { [0] = { 0.62, 0.62, 0.62 }, [1] = { 1, 1, 1 }, [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 }, [4] = { 0.64, 0.21, 0.93 }, [5] = { 1, 0.5, 0 } }
function Roll.qualityFromColor(r, g, b)
  if not (r and g and b) then return nil end
  local best, bd
  for q, c in pairs(QCOL) do
    local d = (r - c[1]) ^ 2 + (g - c[2]) ^ 2 + (b - c[3]) ^ 2
    if not bd or d < bd then best, bd = q, d end
  end
  if bd and bd < 0.06 then return best end
end

function Roll.info(itemOrLink, noRequest)
  local id = Roll.itemId(itemOrLink)
  local name, link, quality, _, _, itemType, subType, _, equipLoc, icon
  if GetItemInfo then name, link, quality, _, _, itemType, subType, _, equipLoc, icon = GetItemInfo(id or itemOrLink) end
  -- Not in the client's cache yet: the instant lookup still gives type, slot and icon.
  if (not equipLoc or not icon) and GetItemInfoInstant and id then
    local _, t, st, eq, ic = GetItemInfoInstant(id)
    itemType, subType, equipLoc, icon = itemType or t, subType or st, equipLoc or eq, icon or ic
  end
  -- Link text already carries the name and the quality colour, even when the client has no cache for it.
  -- The colour is either |cAARRGGBB or the newer |cnIQ4: form.
  if quality == nil and id and C_Item and C_Item.GetItemQualityByID then
    local ok, q = pcall(C_Item.GetItemQualityByID, id)
    if ok and type(q) == "number" then quality = q end
  end
  if (not name or not quality) and type(itemOrLink) == "string" then
    local col, nm = itemOrLink:match("|c([^|]*)|Hitem:[^|]*|h%[(.-)%]|h")
    if nm then
      name = name or nm
      local q = col:match("nIQ(%d)")
      if q then quality = quality or tonumber(q)
      elseif #col >= 8 then
        local QC = { ["9d9d9d"] = 0, ["ffffff"] = 1, ["1eff00"] = 2, ["0070dd"] = 3, ["a335ee"] = 4, ["ff8000"] = 5 }
        quality = quality or QC[col:sub(3, 8):lower()]
      end
    end
  end
  if not icon and id then
    if C_Item and C_Item.GetItemIconByID then icon = C_Item.GetItemIconByID(id)
    elseif GetItemIcon then icon = GetItemIcon(id) end
  end
  -- What the client has told us before is kept in the saved data.
  local store = PEL.db and id and (function() PEL.db.itemCache = PEL.db.itemCache or {} return PEL.db.itemCache end)()
  local seen = store and store[id]
  if seen then
    name = name or seen.name
    icon = icon or seen.icon
    quality = quality or seen.quality
  end
  if (not name or not icon or quality == nil) and id and not noRequest then
    if not name or quality == nil then
      local wn, wq = warmName(id)
      name = name or wn
      if quality == nil then quality = wq end
    end
    if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id)
    elseif GetItemInfo then GetItemInfo(id) end
    if not icon and GetItemInfoInstant then icon = select(5, GetItemInfoInstant(id)) end
  end
  if store and (name or icon) then
    store[id] = { name = name or (seen and seen.name), icon = icon or (seen and seen.icon), quality = quality or (seen and seen.quality) }
  end
  return {
    id = id, name = name, link = (type(itemOrLink) == "string" and itemOrLink:find("|H")) and itemOrLink or link,
    quality = quality, itemType = itemType, subType = subType, equipLoc = equipLoc, icon = icon, loaded = name ~= nil,
    category = (equipLoc and equipLoc ~= "" and R.categoryOf(equipLoc)) or "armor",
  }
end

-- What I am wearing in the slot this item goes in (for the popup).
local EQUIP_TO_INV = {
  INVTYPE_HEAD = 1, INVTYPE_NECK = 2, INVTYPE_SHOULDER = 3, INVTYPE_CHEST = 5, INVTYPE_ROBE = 5, INVTYPE_WAIST = 6,
  INVTYPE_LEGS = 7, INVTYPE_FEET = 8, INVTYPE_WRIST = 9, INVTYPE_HAND = 10, INVTYPE_FINGER = 11, INVTYPE_TRINKET = 13,
  INVTYPE_CLOAK = 15, INVTYPE_WEAPON = 16, INVTYPE_2HWEAPON = 16, INVTYPE_WEAPONMAINHAND = 16, INVTYPE_WEAPONOFFHAND = 17,
  INVTYPE_SHIELD = 17, INVTYPE_HOLDABLE = 17, INVTYPE_RANGED = 18, INVTYPE_RANGEDRIGHT = 18, INVTYPE_THROWN = 18, INVTYPE_RELIC = 18,
}
function Roll.wornLinks(equipLoc)
  local inv = EQUIP_TO_INV[equipLoc or ""]
  local out = {}
  if inv and GetInventoryItemLink then
    local a = GetInventoryItemLink("player", inv)
    if a then out[#out + 1] = a end
    if inv == 11 or inv == 13 then
      local b = GetInventoryItemLink("player", inv + 1)
      if b then out[#out + 1] = b end
    end
  end
  return out
end

----------------------------------------------------------------------
-- Messages
----------------------------------------------------------------------
local function channel()
  if IsInRaid and IsInRaid() then return "RAID" end
  if IsInGroup and IsInGroup() then return "PARTY" end
end
local function send(text)
  local ch = channel()
  if not ch then return false end
  local fn = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
  if not fn then return false end
  return pcall(fn, PREFIX, text, ch)
end
local function chat(text)
  if SendChatMessage and channel() then SendChatMessage(text, channel() == "RAID" and "RAID" or "PARTY") else PEL:Print(text) end
end

----------------------------------------------------------------------
-- Session (officer/ML side)
----------------------------------------------------------------------
Roll.session = nil
local nextId = 0

local ACTIVE_ROLL_TTL = 1800  -- 30 minutes: discard stale saved rolls across long logouts
function Roll.saveSession()
  if not PEL.db then return end
  local s = Roll.session
  if not s or s.awarded or s.direct then
    PEL.db.activeRoll = nil
    return
  end
  local interest, rolls, locked, worn, present = {}, {}, {}, {}, {}
  for k, v in pairs(s.interest or {}) do interest[k] = v end
  for k, r in pairs(s.rolls or {}) do rolls[k] = { value = r.value, min = r.min, max = r.max } end
  for k, v in pairs(s.lockedChoice or {}) do locked[k] = v end
  for k, w in pairs(s.worn or {}) do
    local c = {}
    for i, id in ipairs(w) do c[i] = id end
    worn[k] = c
  end
  for i, n in ipairs(s.present or {}) do present[i] = n end
  PEL.db.activeRoll = {
    id = s.id,
    item = s.item and {
      id = s.item.id, name = s.item.name, link = s.item.link, quality = s.item.quality,
      itemType = s.item.itemType, subType = s.item.subType, equipLoc = s.item.equipLoc,
      icon = s.item.icon, category = s.item.category, loaded = s.item.loaded,
    } or nil,
    interest = interest, rolls = rolls, lockedChoice = locked, worn = worn, present = present,
    startedAt = s.startedAt, seconds = s.seconds, closed = s.closed and true or false,
    selected = s.selected, kind = s.kind, reason = s.reason,
    count = s.count, winners = s.winners, snap = s.snap,
  }
end

function Roll.restoreSession()
  local saved = PEL.db and PEL.db.activeRoll
  if type(saved) ~= "table" or not saved.item or not saved.item.id then return false end
  local now = time()
  if saved.awarded or (now - (tonumber(saved.startedAt) or 0)) > ACTIVE_ROLL_TTL then
    PEL.db.activeRoll = nil
    return false
  end
  local remaining = (tonumber(saved.startedAt) or 0) + (tonumber(saved.seconds) or 30) - now
  local expired = remaining <= 0
  Roll.session = {
    id = saved.id, item = saved.item,
    interest = saved.interest or {}, rolls = saved.rolls or {},
    lockedChoice = saved.lockedChoice or {}, worn = saved.worn or {},
    present = saved.present or {},
    startedAt = saved.startedAt, startedAtT = nil,
    seconds = saved.seconds or 30,
    closed = (saved.closed or expired) and true or false,
    selected = saved.selected, kind = saved.kind, reason = saved.reason,
    count = tonumber(saved.count) or 1, winners = saved.winners or {}, snap = saved.snap,
  }
  if not Roll.session.closed and C_Timer and C_Timer.After then
    local sid = Roll.session.id
    C_Timer.After(math.max(0.1, remaining), function()
      if Roll.session and Roll.session.id == sid and not Roll.session.closed then Roll:Stop() end
    end)
  end
  PEL:Fire("ROLL")
  return true
end

function Roll.group()
  local names = {}
  local n = GetNumGroupMembers and GetNumGroupMembers() or 0
  local raid = IsInRaid and IsInRaid()
  for i = 1, n do
    local unit = (raid and "raid" or "party") .. i
    local nm = UnitName and UnitName(unit)
    if nm then names[#names + 1] = PEL:Canonical(nm) end
  end
  if not raid and UnitName then names[#names + 1] = PEL:Canonical(UnitName("player")) end
  return names
end

----------------------------------------------------------------------
-- Several copies of one item in one roll (the boss dropped two): s.count copies,
-- s.winners = who got one so far. Each award takes that player out of the ranking,
-- so the next best roll is up for the next copy. s.awarded is set with the last one.
----------------------------------------------------------------------
Roll.MAX_COPIES = 9
local function clampCopies(n, least)
  return math.max(least or 1, math.min(Roll.MAX_COPIES, math.floor(tonumber(n) or 1)))
end

-- How many of this item are waiting to be handed out: in the open loot window,
-- and in my bags with a trade timer and not awarded yet. At least 1.
function Roll.copiesOf(itemId)
  local n = 0
  if GetNumLootItems and GetLootSlotLink then
    for slot = 1, tonumber(GetNumLootItems()) or 0 do
      local link = GetLootSlotLink(slot)
      if link and not U.hidden(link) and Roll.itemId(link) == itemId then n = n + 1 end
    end
  end
  if PEL.Bags and PEL.Bags.split then
    local ok, open = pcall(PEL.Bags.split)
    for _, it in ipairs(ok and type(open) == "table" and open or {}) do if it.itemId == itemId then n = n + 1 end end
  end
  return clampCopies(n)
end

-- Copies still to hand out in this roll.
function Roll:Left(s)
  s = s or self.session
  if not s or s.awarded then return 0 end
  return math.max(0, (s.count or 1) - #(s.winners or {}))
end

-- Has this player won a copy in this roll? (Not a copy they got to disenchant.)
function Roll.wonHere(s, name)
  for _, w in ipairs(s.winners or {}) do if w.name == name and w.kind ~= "DE" then return true end end
  return false
end

-- Raiders' popups show "2x". A message of its own: versions before 1.0.34 skip it.
local function sendCopies(s)
  local msg = "C;" .. s.id .. ";" .. s.count
  if not send(msg) then Roll:OnAddon(msg, PEL:Me()) end
end

-- Change the number of copies while the roll is up. Never below what's handed out
-- plus one: Finish (Clear) ends a roll with copies left.
function Roll:SetCount(n)
  local s = self.session
  if not s or s.awarded or s.direct or not Roll.canRun() then return false end
  n = clampCopies(n, #(s.winners or {}) + 1)
  if n == s.count then return false end
  s.count = n
  if not s.closed then sendCopies(s) end
  Roll.saveSession()
  PEL:Fire("ROLL")
  return true
end

-- An item picked but not rolled yet: the roll window shows it with a Start Roll
-- button. A roll already going on is left alone; this one waits behind it.
Roll.staged = nil   -- { item = Roll.info(...), seconds = nil or a number }
function Roll:Stage(itemOrLink)
  if not Roll.canRun() then PEL:Print("Only the master looter or an officer can start a roll.") return false end
  local item = Roll.info(itemOrLink)
  if not item.id then PEL:Print("Could not read that item.") return false end
  Roll.links = Roll.links or {}
  if item.link then Roll.links[item.id] = item.link end
  self.staged = { item = item, count = Roll.copiesOf(item.id) }
  if self.session and not self.session.awarded then
    PEL:Print((item.link or item.name or "That item") .. " is next, once this roll is awarded or cancelled.")
  end
  PEL:Fire("ROLL")
  return true
end

function Roll:Unstage()
  self.staged = nil
  PEL:Fire("ROLL")
end

function Roll:StartStaged()
  local st = self.staged
  if not st then return false end
  if self.session and not self.session.closed then PEL:Print("Finish the current roll first.") return false end
  self.staged = nil
  if self:Start(st.item.link or st.item.id, st.seconds, st.count) then return true end
  self.staged = st
  return false
end

-- Give the picked item to someone without rolling. kind: "MS", "OS", "TM", "DE" or
-- nil to work it out (a reserve win if they reserved it, otherwise main spec).
function Roll:GiveStaged(name, kind)
  local st = self.staged
  if not st or not name or name == "" then return false end
  if not Roll.canRun() then PEL:Print("Only the master looter or an officer can award.") return false end
  if (IsInGroup and IsInGroup()) and PEL.Awards and PEL.Awards.canEdit and not PEL.Awards.canEdit() then
    PEL:Print("Only the master looter can award loot while in a group.")
    return false
  end
  if self.session and not self.session.awarded then PEL:Print("Finish the current roll first.") return false end
  local before = self.session
  nextId = nextId + 1
  self.session = { id = (time() % 100000) * 10 + (nextId % 10), item = st.item, interest = {}, rolls = {}, worn = {}, present = {},
                   startedAt = time(), seconds = 0, closed = true, direct = true, selected = name, kind = kind ~= "DE" and kind or nil }
  local ok, entry, how = self:Award(name, kind == "DE" and "DE" or nil)
  if not ok then self.session = before return false end
  -- more copies to hand out: the item stays picked for the next one
  if (st.count or 1) > 1 then st.count = st.count - 1 else self.staged = nil end
  PEL:Fire("ROLL")
  return true, entry, how
end

-- Names from the group that match nobody in answered (a set or list of tables keyed
-- by name). The game can give a group member's first name only ("Deckard") while the
-- roll came from "Deckard Paine", so what's left after the exact matches is paired
-- one for one on the first name: two Deckards need two answers.
function Roll.notAnswered(names, ...)
  local left, seen = {}, {}
  for i = 1, select("#", ...) do
    for name in pairs((select(i, ...)) or {}) do
      local fk = U.fullKey(name)
      if not seen[fk] then seen[fk] = true left[#left + 1] = name end
    end
  end
  local function pair(list, fits)
    local out = {}
    for _, name in ipairs(list) do
      local hit
      for i, a in ipairs(left) do if fits(name, a) then hit = i break end end
      if hit then table.remove(left, hit) else out[#out + 1] = name end
    end
    return out
  end
  local rest = pair(names or {}, function(n, a) return U.fullKey(n) == U.fullKey(a) end)
  return pair(rest, U.samePlayer)
end

-- Present players who haven't answered or rolled: { { name, offline }, ... }.
-- Anyone whose class can't use the item isn't waited for.
function Roll:Waiting(s)
  s = s or self.session
  local out = {}
  if not s then return out end
  for _, name in ipairs(Roll.notAnswered(s.present, s.interest, s.rolls)) do
    if playerCanUse(s, name) then
      local unit = PEL.Trade and PEL.Trade.UnitFor and PEL.Trade:UnitFor(name)
      local on = not (unit and UnitIsConnected) or UnitIsConnected(unit)
      out[#out + 1] = { name = name, offline = not on }
    end
  end
  table.sort(out, function(a, b)
    if a.offline ~= b.offline then return not a.offline end
    return a.name < b.name
  end)
  return out
end

-- "Won before", for the raiders' popups: W;session;Name:time,Name:time (newest first).
local function sendWinners(sid, itemId)
  local parts, len = {}, 0
  for i, w in ipairs(PEL.Awards and PEL.Awards.winners and PEL.Awards.winners(itemId) or {}) do
    local p = tostring(w.name):gsub("[;:,]", "") .. ":" .. (w.t or 0)
    len = len + #p + 1
    if i > 8 or len > 200 then break end
    parts[#parts + 1] = p
  end
  if #parts == 0 then return end
  local msg = "W;" .. sid .. ";" .. table.concat(parts, ",")
  if not send(msg) then Roll:OnAddon(msg, PEL:Me()) end
end

-- I'm the one handing out loot, the roll is over and I'm the winner, but nobody
-- pressed Award. There is nothing to trade to myself, so this is easy to miss, and
-- without an award the item stays in Raid Drops > Up next and no win is counted.
function Roll:OwnWinPending()
  local s = self.session
  if not s or not s.closed or s.awarded then return false end
  if not (PEL.Awards and PEL.Awards.canEdit and PEL.Awards.canEdit()) then return false end
  local winner = self:Winner()
  return winner ~= nil and U.samePlayer(winner, PEL:Me() or "")
end
local function remindOwnWin(s)
  local what = s.item.link or s.item.name or "this item"
  PEL:Print("You won " .. what .. ". Press Award to record it, or Cancel the roll, before you start the next one.")
  if PEL.MyRolls and PEL.MyRolls.bigText then PEL.MyRolls.bigText("You won " .. what .. ". Press Award!") end
  PEL:Fire("OWN_WIN")   -- opens the roll window, where the Award button is
end

function Roll:Start(itemOrLink, seconds, count)
  if not Roll.canRun() then PEL:Print("Only the master looter or an officer can start a roll.") return false end
  local item = Roll.info(itemOrLink)
  if not item.id then PEL:Print("Could not read that item.") return false end
  local wasOpen = self.session and not self.session.closed
  if wasOpen then self:Stop() end
  if self:OwnWinPending() then
    if not wasOpen then remindOwnWin(self.session) end   -- Stop has just said it
    return false
  end
  -- the master looter's own roll buttons are the ones this roll uses
  if PEL.ApplyMyRollButtons then pcall(PEL.ApplyMyRollButtons, PEL) end
  Roll.links = Roll.links or {}
  if item.link then Roll.links[item.id] = item.link end
  nextId = nextId + 1
  seconds = seconds or (PEL.db.settings.rollTimer or 30)
  self.session = {
    id = (time() % 100000) * 10 + (nextId % 10), item = item, interest = {}, rolls = {}, lockedChoice = {}, worn = {},
    startedAt = time(), startedAtT = GetTime and GetTime() or time(), seconds = seconds, closed = false, selected = nil, present = Roll.group(),
    count = clampCopies(count or Roll.copiesOf(item.id)), winners = {},
  }
  local s = self.session
  local startMsg = table.concat({ "S", s.id, item.id, seconds }, ";")
  if not send(startMsg) then
    -- not in a group: loop back so a solo test shows the popup
    Roll:OnAddon(startMsg, PEL:Me())
  end
  if s.count > 1 then sendCopies(s) end
  sendWinners(s.id, item.id)
  -- no raid warning from me (no lead or assist): everyone's addon shows one instead
  if PEL.Announce.pref("announceStartInRW") and PEL.Announce.channel("group", true) ~= "RAID_WARNING" then
    local note = "N;" .. s.id .. ";" .. item.id
    if not send(note) then Roll:OnAddon(note, PEL:Me()) end
  end
  local label = item.link or ("item " .. item.id)
  local sid0 = s.id
  PEL.Announce.rollStart(label, item.id, seconds, item.category, s.count)
  PEL.Announce.countdown(seconds, function() return Roll.session and Roll.session.id == sid0 and not Roll.session.closed end)
  if C_Timer and C_Timer.After then
    local sid = s.id
    C_Timer.After(seconds, function() if Roll.session and Roll.session.id == sid and not Roll.session.closed then Roll:Stop() end end)
  end
  PEL:Audit("roll_start", { item = item.id, session = s.id })
  Roll.saveSession()
  PEL:Fire("ROLL")
  return true
end

-- Tell raiders the roll is over, and close our own popup too: addon messages
-- don't reach ourselves when we are not in a group.
local function endLocal(id, op, who)
  op = op or "E"
  local msg = op .. ";" .. id .. (who and (";" .. who) or "")
  send(msg)
  if Roll.incoming and tostring(Roll.incoming.id) == tostring(id) then
    Roll.incoming = nil
    PEL:Fire("ROLL_POPUP")
  end
end

-- Say in raid chat who is rolling with a +1 for the kind of roll they made, once
-- each per roll. Waits a second so a choice sent right after the /roll is in and
-- several people share one line.
function Roll:SayPlusOnes(s)
  if not s then return end
  s.saidPlus = s.saidPlus or {}
  local out = {}
  for _, stage in ipairs(self:Ranking(s) or {}) do
    for _, e in ipairs(stage.entries) do
      if e.roll and e.valid and not s.saidPlus[e.name] then
        for _, note in ipairs(e.notes or {}) do
          local n, what = note:match("^%+(%d+) (.+)$")
          if what then
            s.saidPlus[e.name] = true
            out[#out + 1] = { name = e.name, what = what, n = tonumber(n) or 1 }
            break
          end
        end
      end
    end
  end
  PEL.Announce.plusOneRolls(out)
end
function Roll:QueuePlusOnes()
  local s = self.session
  if not s or s.closed or s.plusQueued or not (C_Timer and C_Timer.After) then return end
  s.plusQueued = true
  C_Timer.After(1, function()
    s.plusQueued = nil
    if Roll.session == s and not s.closed then Roll:SayPlusOnes(s) end
  end)
end

function Roll:Stop()
  local s = self.session
  if not s or s.closed then return end
  self:SayPlusOnes(s)   -- anyone from the last second
  s.closed = true
  endLocal(s.id)
  PEL.Announce.rollEnd()
  if self:OwnWinPending() then remindOwnWin(s) end
  Roll.saveSession()
  PEL:Fire("ROLL")
end

-- Start the same item again from scratch.
function Roll:Reroll()
  local s = self.session
  if not s then return end
  local item, left = s.item, self:Left(s)
  self:Clear()
  self:Start(item.link or item.id, nil, left > 0 and left or nil)
end

function Roll:SetKind(kind)
  local s = self.session
  if not s then return end
  if s.kind == kind then s.kind = nil else s.kind = kind end
  Roll.saveSession()
  PEL:Fire("ROLL")
end

function Roll:Clear()
  if self.session then endLocal(self.session.id) end
  self.session = nil
  Roll.saveSession()
  PEL:Fire("ROLL")
end

-- Roster name if known, else the bare character name (no realm),
-- so a sender and their roll message land on one entry without colliding
-- distinct two-word names that share the same first word ("John Doe" vs "John Smith").
local function rollName(name, s)
  local clean = U.stripRealm(name)
  if clean == "" then clean = name end
  local canon = PEL:Canonical(clean)
  if PEL.state.players[canon] then return canon end
  if s then
    local fk = U.fullKey(clean)
    local isMulti = fk:find(" ", 1, true) ~= nil
    -- 1) exact full-name match (case-insensitive, realm-stripped)
    for _, tbl in ipairs({ s.interest, s.rolls }) do
      for existing in pairs(tbl) do
        if U.fullKey(existing) == fk then return existing end
      end
    end
    -- 2) fold single-word shorthand with a two-word name only if unambiguous in this session
    local k = U.key(clean)
    local multiCount, match = 0, nil
    local seen = {}
    for _, tbl in ipairs({ s.interest, s.rolls }) do
      for existing in pairs(tbl) do
        if not seen[existing] and U.key(existing) == k then
          seen[existing] = true
          local efk = U.fullKey(existing)
          local eMulti = efk:find(" ", 1, true) ~= nil
          if eMulti then multiCount = multiCount + 1 end
          if isMulti ~= eMulti then match = existing end
        end
      end
    end
    if match and (isMulti and multiCount == 0 or (not isMulti and multiCount == 1)) then
      if #clean > #match then
        for _, t2 in ipairs({ s.interest, s.rolls, s.lockedChoice }) do
          if t2 and t2[match] ~= nil then t2[clean] = t2[match] t2[match] = nil end
        end
        return clean
      end
      return match
    end
  end
  return clean
end

-- Interest from addon messages. Anyone who rolled without one is read from the
-- /roll they typed: the MS, OS or TM number in Settings > Roll, or a weighted
-- reserve range. Any other range is ranked as MS and shown as a wrong range.
local function interestOf(s, name)
  if s.interest[name] then return s.interest[name] end
  local r = s.rolls[name]
  if r then return R.kindForRange(PEL.state.cfg, r.min, r.max) or "MS" end
  return nil
end

function Roll:Eligible(s)
  s = s or self.session
  if not s then return {}, {} end
  local present, interest = {}, {}
  local seen = {}
  for name in pairs(s.interest) do seen[name] = true end
  for name in pairs(s.rolls) do seen[name] = true end
  for name in pairs(seen) do
    local kind = interestOf(s, name)
    -- everyone who wants it is ranked, on the roster or not (Rules.evaluate treats
    -- a newcomer as a Dabber; winning adds them to the roster)
    -- a player whose class can't use the item is not ranked (see Skipped), and
    -- neither is someone who already won a copy in this roll
    if kind and kind ~= "PASS" and playerCanUse(s, name) and not Roll.wonHere(s, name) then
      present[#present + 1] = name
      interest[name] = kind
    end
  end
  table.sort(present)
  return present, interest
end

function Roll:Evaluate(s)
  s = s or self.session
  if not s then return nil end
  local present, interest = self:Eligible(s)
  local item = PEL.Prio:ItemFor(s.item.id, s.item.category, present)
  item.name = s.item.name
  return R.evaluate(PEL.state, item, present, interest), present, item
end

-- Everyone who answered or rolled but is not in the ranking, with the reason.
function Roll:Skipped(s)
  s = s or self.session
  local out = {}
  if not s or s.foreign then return out end
  local seen = {}
  for name in pairs(s.interest) do seen[name] = true end
  for name in pairs(s.rolls) do seen[name] = true end
  for name in pairs(seen) do
    local kind = interestOf(s, name)
    if Roll.wonHere(s, name) then
      -- listed with the winners
    elseif kind == "PASS" then
      out[#out + 1] = { name = name, why = "Passed" }
    elseif kind and not playerCanUse(s, name) then
      out[#out + 1] = { name = name, why = "Can't use", kind = kind, roll = s.rolls[name] and s.rolls[name].value }
    end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

-- Entries per stage with roll values attached, best roll first.
-- A roll run by another addon (see Gargul.lua): grouped by the button whose range
-- was rolled, in that raid's order. s.choices = { { id, label, min, max } }.
local function foreignRanking(s)
  local rows, by = {}, {}
  for i, c in ipairs(s.choices) do rows[i] = { label = c.label, entries = {} } by[c.min .. "-" .. c.max] = by[c.min .. "-" .. c.max] or i end
  local other = { label = "Other rolls", entries = {} }
  for name, r in pairs(s.rolls) do
    local i = by[r.min .. "-" .. r.max]
    table.insert((rows[i] or other).entries, { name = name, min = r.min, max = r.max, roll = r.value, valid = i ~= nil, stage = i or #rows + 1,
      kind = i and s.choices[i].id or nil, label = i and s.choices[i].label or "?" })
  end
  rows[#rows + 1] = other
  for _, st in ipairs(rows) do
    table.sort(st.entries, function(a, b) if a.roll ~= b.roll then return a.roll > b.roll end return a.name < b.name end)
  end
  return rows, { stages = {} }
end

function Roll:Ranking(s)
  s = s or self.session
  if s and s.foreign then return foreignRanking(s) end
  local result = self:Evaluate(s)
  if not result then return nil end
  local rows = {}
  for si, stage in ipairs(result.stages) do
    local list = {}
    for _, e in ipairs(stage.players) do
      local roll = s.rolls[e.name]
      local ok, why = true, nil
      if roll then ok, _, _, why = R.validateRoll(result, e.name, roll.min, roll.max, nil) end
      list[#list + 1] = { name = e.name, min = e.min, max = e.max, notes = e.notes, roll = roll and roll.value, valid = ok, why = why, stage = si, label = stage.label }
    end
    table.sort(list, function(a, b)
      local av, bv = (a.valid and a.roll) or -1, (b.valid and b.roll) or -1
      if av ~= bv then return av > bv end
      return a.name < b.name
    end)
    rows[#rows + 1] = { label = stage.label, counts = stage.counts, entries = list }
  end
  return rows, result
end

-- The default winner: best valid roll in the first stage that has one. Returns name, tie.
function Roll:Default()
  local rows = self:Ranking()
  if not rows then return nil end
  for _, stage in ipairs(rows) do
    local top = stage.entries[1]
    if top and top.valid and top.roll then
      local tie = stage.entries[2] and stage.entries[2].valid and stage.entries[2].roll == top.roll
      return top.name, tie and true or false, stage.label
    end
  end
end

-- Who is in line for the copies that are left, best first: { names }, and the
-- same as a set. The player you picked comes first.
function Roll:InLine(s, rows)
  s = s or self.session
  local out, set = {}, {}
  if not s then return out, set end
  local left = s.winners and self:Left(s) or s.count or 1   -- a raider's popup has no winners list
  local function add(name) if #out < left and not set[name] then out[#out + 1] = name set[name] = true end end
  if s.selected then add(s.selected) end
  for _, stage in ipairs(rows or self:Ranking(s) or {}) do
    for _, e in ipairs(stage.entries) do if e.roll and e.valid then add(e.name) end end
  end
  return out, set
end

function Roll:Select(name)
  if not Roll.canRun() then return end
  local s = self.session
  if not s then return end
  if s.selected == name then s.selected = nil else s.selected = name end
  Roll.saveSession()
  PEL:Fire("ROLL")
end

function Roll:Winner()
  local s = self.session
  if not s then return nil end
  local def = self:Default()
  return s.selected or def, def
end

----------------------------------------------------------------------
-- Award: give the item, record it, announce it
----------------------------------------------------------------------
-- gave: slots already handed out in this roll; the game empties them a moment later.
local function findLootSlot(itemId, gave)
  if not (GetNumLootItems and GetLootSlotLink) then return nil end
  for slot = 1, GetNumLootItems() do
    local link = GetLootSlotLink(slot)
    if link and Roll.itemId(link) == itemId and not (gave and gave[slot]) then return slot end
  end
end

local function candidateIndex(slot, name)
  if not GetMasterLootCandidate then return nil end
  for i = 1, 40 do
    local c = GetMasterLootCandidate(slot, i)
    if not c then break end
    if U.samePlayer(c, name) then return i end
  end
end

-- Blizzard's "You won" loot toast (the one group loot shows), for a win handed
-- out by master loot or trade. Tries each way the client may expose it and
-- remembers what happened in Roll.toastResult, so /pxl toast can report it.
local toasted = {}
local function toastLink(itemId)
  local link = Roll.links and Roll.links[itemId]
  if link then return link end
  if GetItemInfo then
    local _, l = GetItemInfo(itemId)
    if l then return l end
  end
  local info = Roll.info(itemId, true)
  local QHEX = { [0] = "ff9d9d9d", "ffffffff", "ff1eff00", "ff0070dd", "ffa335ee", "ffff8000" }
  return "|c" .. (QHEX[info.quality or 1] or "ffffffff") .. "|Hitem:" .. itemId .. "::::::::::::|h[" .. (info.name or ("Item " .. itemId)) .. "]|h|r"
end

-- A clickable link for chat. The game's own link when it has one, else one
-- built from the name we know (cache or tooltip). nil while the name is unknown.
function Roll.chatLink(itemId)
  itemId = tonumber(itemId)
  if not itemId then return nil end
  local _, link = GetItemInfo(itemId)
  if link then return link end
  local info = Roll.info(itemId)
  if info and info.name then return toastLink(itemId) end
end
function Roll.toast(itemId, sessionId, force)
  if not itemId then return false end
  local key = tostring(sessionId or itemId)
  if toasted[key] and not force then return true end
  toasted[key] = true
  local link = toastLink(itemId)
  local tries = {
    { "LootWonAlertSystem:AddAlert", function() return LootWonAlertSystem and LootWonAlertSystem.AddAlert and LootWonAlertSystem:AddAlert(link, 1, nil, nil, nil, false, false, 0, false, false, false) end, LootWonAlertSystem and LootWonAlertSystem.AddAlert },
    { "LootWonAlertFrame_ShowAlert", function() return LootWonAlertFrame_ShowAlert(link, 1, nil, nil, nil, false, false, 0, false, false) end, LootWonAlertFrame_ShowAlert },
    { "LootAlertSystem:AddAlert", function() return LootAlertSystem:AddAlert(link, 1) end, LootAlertSystem and LootAlertSystem.AddAlert },
  }
  local report = {}
  for _, t in ipairs(tries) do
    if t[3] then
      local ok, err = pcall(t[2])
      if ok then Roll.toastResult = t[1] .. " ok" return true end
      report[#report + 1] = t[1] .. " failed: " .. tostring(err)
    end
  end
  Roll.toastResult = #report > 0 and table.concat(report, " | ") or "no loot toast function found in this client"
  return false
end

-- A compact copy of a roll for the history: { n = name, c = choice, r = roll,
-- lo, hi, s = stage, ok = counted }, ranked first, then passes.
function Roll.snapshot(s, rows)
  local out, seen = {}, {}
  for _, st in ipairs(rows or {}) do
    for _, e in ipairs(st.entries or {}) do
      seen[e.name] = true
      out[#out + 1] = { n = e.name, c = s.interest[e.name] or "MS", r = e.roll, lo = e.min, hi = e.max, s = st.label,
                        ok = (e.valid ~= false) or nil }
    end
  end
  local passed = {}
  for name, k in pairs(s.interest or {}) do
    if not seen[name] and k == "PASS" then passed[#passed + 1] = name end
  end
  table.sort(passed)
  for _, name in ipairs(passed) do out[#out + 1] = { n = name, c = "PASS" } end
  return U.array(out)
end

-- The disenchanter named in Settings > Master looter (@DE in auto-loot rules), or nil.
function Roll.disenchanter()
  local s = PEL.Bags and PEL.Bags.settings and PEL.Bags.settings()
  local n = s and s.autoDisenchanter
  if n and n ~= "" then return n end
end

-- Give the item to the disenchanter. Logged as DE: no win, no +1, weeks kept.
function Roll:Disenchant()
  local de = Roll.disenchanter()
  if not de then PEL:Print("Set a disenchanter first: Settings > Master looter > Disenchanter.") return false end
  -- an old name left in the setting would get the item logged to someone who isn't here
  if IsInGroup and IsInGroup() and PEL.Trade and PEL.Trade.UnitFor and not PEL.Trade:UnitFor(de) then
    PEL:Print("Your disenchanter, " .. de .. ", isn't in the group. Change it in Settings > Master looter > Disenchanter.")
    return false
  end
  return self:Award(de, "DE")
end

function Roll:Award(name, asDE)
  if not Roll.canRun() then PEL:Print("Only the master looter or an officer can award.") return false end
  if (IsInGroup and IsInGroup()) and PEL.Awards and PEL.Awards.canEdit and not PEL.Awards.canEdit() then
    PEL:Print("Only the master looter can award loot while in a group.")
    return false
  end
  local s = self.session
  if not s or s.awarded then PEL:Print("No roll to award.") return false end
  asDE = asDE == "DE"
  name = name or self:Winner()
  if not name then PEL:Print("Pick a winner first.") return false end
  -- a winner who never reserved isn't on the roster yet: add them rather than refuse
  if not PEL.state.players[name] then name = PEL.Awards.ensurePlayer(name) end
  if not name or not PEL.state.players[name] then PEL:Print("Pick a winner first.") return false end
  local winner, default = self:Winner()
  local overridden = (not asDE) and not s.direct and (s.selected ~= nil and s.selected ~= default)

  -- which kind of win
  local rows, result = self:Ranking()
  -- what their stage counts as: "MS", "OS", "TM", or nil for Reserve / not ranked
  local counts
  for _, st in ipairs(rows or {}) do for _, e in ipairs(st.entries) do if e.name == name then counts = st.counts end end end
  local offspec = (counts == "OS" and "OS") or (counts == "TM" and "TM") or false
  local plainMS = counts == "MS"
  if s.kind == "OS" then offspec, plainMS = "OS", false elseif s.kind == "TM" then offspec, plainMS = "TM", false
  elseif s.kind == "MS" then offspec = false plainMS = true end
  local kind
  if asDE then
    kind = "DE"   -- disenchanted: logged, but no win and no +1
  elseif offspec == false and plainMS then
    kind = "MS"   -- rolled a plain MS button (1-N), so it isn't a reserve win even if they reserved it
  else
    kind = R.classifyWin(PEL.state, name, PEL.Prio:ItemFor(s.item.id, s.item.category, {}), offspec)
  end

  -- hand it over: master loot if the loot window has it, otherwise self (already in ML bags) or a trade
  local how
  local slot = findLootSlot(s.item.id, s.gave)
  local idx = slot and candidateIndex(slot, name)
  if slot and idx and GiveMasterLoot then
    if InCombatLockdown and InCombatLockdown() then
      PEL:Print("Can't hand out master loot during combat. Wait for combat to end and press Award again.")
      return false
    end
    local okGive, errGive = pcall(GiveMasterLoot, slot, idx)
    if not okGive then
      PEL:Print("Could not hand out master loot: " .. tostring(errGive))
      return false
    end
    how = "master loot"
    s.gave = s.gave or {}
    s.gave[slot] = true
  elseif U.samePlayer(name, UnitName and UnitName("player") or "") then
    how = "self"
  elseif PEL.Trade then
    PEL.Trade:Award(name, s.item.id, s.item.link)
    how = "trade"
  end

  local note = overridden and ("officer override (default was " .. tostring(default) .. ")") or nil
  if s.direct then note = "given without a roll" end
  if s.reason and s.reason ~= "" then note = (note and (note .. ". ") or "") .. s.reason end
  local rollInfo = s.rolls[name]
  -- every copy's history shows the whole roll, as it was at the first award
  s.snap = s.snap or Roll.snapshot(s, rows)
  local rollsCopy = {}
  for i, r in ipairs(s.snap) do
    rollsCopy[i] = {}
    for k, v in pairs(r) do rollsCopy[i][k] = v end
  end
  local extra = {
    rolls = U.array(rollsCopy),
    given = (how == "master loot" or how == "self") and how or nil,
    waiting = (how == "trade") or nil,
  }
  local entry = PEL.Awards:Add(name, s.item.id, kind, s.item.category, note, extra)
  if not entry then return false end
  if overridden then PEL:Audit("roll_override", { item = s.item.id, chosen = name, default = default }) end
  -- a button of its own (Biome, BiS...): say its name as well as what it counts as
  local choice = interestOf(s, name)
  local button = not asDE and not s.kind and kind ~= "RESERVE" and choice and choice ~= "MS" and choice ~= "OS" and choice ~= "TM"
    and R.button(PEL.state.cfg, choice) and R.labelOf(PEL.state.cfg, choice) or nil
  PEL.Announce.award(s.item.link or ("item " .. s.item.id), name, kind, rollInfo and rollInfo.value, button)
  endLocal(s.id, "A", name .. ";" .. s.item.id)
  -- the winner's own game shows the toast when this message arrives; show it here
  -- too when the winner is me, or when no group message can carry it (solo test)
  if U.samePlayer(name, UnitName and UnitName("player") or "") or not (IsInGroup and IsInGroup()) then
    Roll.toast(s.item.id, s.id)
  end
  s.closed = true
  local row
  for _, st in ipairs(rows or {}) do for _, e in ipairs(st.entries) do if e.name == name then row = e end end end
  s.winners = s.winners or {}
  s.winners[#s.winners + 1] = { name = name, kind = kind, roll = rollInfo and rollInfo.value, min = row and row.min, max = row and row.max }
  s.lastAwardAt = GetTime and GetTime() or time()
  if #s.winners < (s.count or 1) then
    -- copies left: the next best roll is up, with nothing carried over from this one
    s.selected, s.kind, s.reason = nil, nil, nil
    local nextUp = self:Winner()
    PEL:Print(string.format("%d of %d handed out. %s", #s.winners, s.count,
      nextUp and ("Next: " .. nextUp .. ".") or "Nobody else rolled for it: disenchant it, re-roll it or press Finish."))
    Roll.saveSession()
    PEL:Fire("ROLL")
    return true, entry, how
  end
  s.awarded = name
  Roll.saveSession()
  PEL:Fire("ROLL")
  -- show the result for a moment, then clear the window for the next item
  if C_Timer and C_Timer.After then
    C_Timer.After(2, function()
      if Roll.session == s then Roll.session = nil PEL:Fire("ROLL") end
    end)
  end
  return true, entry, how
end

-- The Award button and key. With several copies a double click would hand out two,
-- so a second press right after an award does nothing.
function Roll.pressAward(name)
  local s = Roll.session
  if s and s.lastAwardAt and not s.awarded and (GetTime and GetTime() or time()) - s.lastAwardAt < 1 then return false end
  return Roll:Award(name)
end

----------------------------------------------------------------------
-- Raider side: popup state
----------------------------------------------------------------------
Roll.incoming = nil   -- { id, itemId, seconds, startedAt, chosen }

-- The range the MS button should roll for me on this item.
function Roll.myRanges(itemId)
  local me = PEL:Canonical(UnitName and UnitName("player") or "")
  local st = PEL.state
  local reserved = st.active[me] and st.active[me][itemId]
  -- 2 reserve wins (the cap) and Reserve is done for the tier: no Reserve button,
  -- you roll MS like everyone else (Brenden, Dec 22)
  local w = st.wins and st.wins[me]
  local capped = reserved and w and (tonumber(w.reserve) or 0) >= (tonumber(st.cfg.maxReserveWins) or 2)
  if capped then reserved = nil end
  local weeks = reserved and math.max(R.weeksFor(st, me, itemId), 1) or 0
  local base = st.cfg.baseRoll
  local res = reserved and { R.rollRange(weeks, st.cfg) } or nil
  -- by[id] = { lo, hi } for every button in Settings > Roll (1-N, or a set range)
  local by = {}
  for _, b in ipairs(R.buttons(st.cfg)) do by[b.id] = { R.rangeOf(b) } end
  return { res = res, ms = by.MS or { 1, R.kindMax(st.cfg, "MS") }, os = by.OS, tm = by.TM, by = by,
           weeks = weeks, reserved = reserved and true or false }
end

-- The range a choice rolls in this roll, or nil if it isn't on offer.
local function rangeFor(kind, inc)
  if inc.foreign then
    for _, c in ipairs(inc.choices) do if c.id == kind then return { c.min, c.max } end end
    return nil
  end
  local r = Roll.myRanges(inc.itemId)
  if kind == "RES" then return r.res end
  return r.by and r.by[kind]
end

-- The roll I already made this session, if any: { min, max }.
function Roll.myRoll(inc)
  inc = inc or Roll.incoming
  if not inc then return nil end
  if inc.rolled then return inc.rolled end
  local mine = inc.rolls and inc.rolls[rollName(UnitName and UnitName("player") or "", inc)]
  if mine then return { mine.min, mine.max } end
end

-- Can I switch to this choice? Pass always; anything else only before I roll.
-- Once I've rolled with a choice I'm locked to it (Pass, then back to it, is
-- fine): a 1-week Reserve rolls 1-100 like MS, but they count differently
-- (Dec 22). A plain /roll made before picking matches a non-Reserve button
-- with that range, or Reserve only if it used a weighted (min > 1) range.
function Roll.canSwitch(kind, inc)
  inc = inc or Roll.incoming
  if not inc or inc.chosen == kind then return false end
  -- the other addon counts the /roll itself, so there's no taking it back
  if inc.foreign and Roll.myRoll(inc) then return false end
  if kind == "PASS" then return true end
  local range = rangeFor(kind, inc)
  if not range then return false end
  local done = Roll.myRoll(inc)
  if not done then return true end
  if inc.rolledKind then return kind == inc.rolledKind end
  if kind == "RES" and done[1] == 1 then return false end
  return done[1] == range[1] and done[2] == range[2]
end

function Roll:Choose(kind)
  local inc = self.incoming
  if not inc or inc.chosen == kind then return end
  if not Roll.canSwitch(kind, inc) then
    local done = Roll.myRoll(inc)
    if done then PEL:Print("You already rolled " .. done[1] .. "-" .. done[2] .. ". Your first roll counts" .. (inc.foreign and "." or ", so you can only switch to Pass.")) end
    return
  end
  inc.chosen = kind
  local range = rangeFor(kind, inc)
  local needRoll = false
  if range and kind ~= "PASS" then
    if not Roll.myRoll(inc) then
      inc.rolled = { range[1], range[2] }
      needRoll = true
    end
    if not inc.rolledKind then inc.rolledKind = kind end
  end
  if inc.foreign then
    if needRoll and RandomRoll then RandomRoll(range[1], range[2]) end
    PEL:Fire("ROLL_POPUP")
    return
  end
  -- send the choice (with what I wear in that slot) before RandomRoll so the ML receives I; before CHAT_MSG_SYSTEM
  local worn = PEL.Gear and PEL.Gear.myWorn and PEL.Gear.myWorn(Roll.info(inc.itemId, true).equipLoc)
  local msg = table.concat({ "I", inc.id, kind, worn and (#worn > 0 and table.concat(worn, ",") or "0") or nil }, ";")
  if not send(msg) then Roll:OnAddon(msg, PEL:Me()) end
  if needRoll and RandomRoll then RandomRoll(range[1], range[2]) end
  PEL:Fire("ROLL_POPUP")
end

-- Who may send roll control / drop-alert addon messages (S, E, A, D) in a group.
-- Solo: always allowed (for solo testing). In a group: the real Master Looter,
-- a raid leader/assist, party leader, guild officer (ranks 0-2), or named officer.
function Roll.isAuthorizedSender(sender)
  if not sender or sender == "" then return false end
  if not (IsInGroup and IsInGroup()) then return true end
  local fkey, key = U.fullKey(sender), U.key(sender)
  local offs = PEL.db and PEL.db.settings and PEL.db.settings.officers
  if offs and (offs[fkey] or (not fkey:find(" ", 1, true) and offs[key])) then return true end
  if PEL.Live and PEL.Live.masterLooterName then
    local ml = PEL.Live.masterLooterName()
    if ml and U.samePlayer(ml, sender) then return true end
  end
  if IsInRaid and IsInRaid() and GetRaidRosterInfo and GetNumGroupMembers then
    for i = 1, GetNumGroupMembers() or 0 do
      local name, rank, _, _, _, _, _, _, _, _, isML = GetRaidRosterInfo(i)
      if name and U.samePlayer(name, sender) then
        if isML or (rank and rank >= 1) then return true end
      end
    end
  elseif GetNumGroupMembers and UnitName and UnitIsGroupLeader then
    if U.samePlayer(UnitName("player") or "", sender) and UnitIsGroupLeader("player") then return true end
    for i = 1, GetNumGroupMembers() or 0 do
      local u = "party" .. i
      local name = UnitName(u)
      if name and U.samePlayer(name, sender) and UnitIsGroupLeader(u) then return true end
    end
  end
  if IsInGuild and IsInGuild() and GetNumGuildMembers and GetGuildRosterInfo then
    for i = 1, GetNumGuildMembers() or 0 do
      local name, _, rankIndex = GetGuildRosterInfo(i)
      if name and U.samePlayer(name, sender) and rankIndex and rankIndex <= (PEL.OFFICER_MAX_RANK or 2) then return true end
    end
  end
  return false
end

function Roll:OnAddon(text, sender)
  if U.hidden(text, sender) then return end
  if not text or not sender then return end
  local op, a, b, c = text:match("^(%a);([^;]*);?([^;]*);?([^;]*)$")
  if op == "S" then
    if not Roll.isAuthorizedSender(sender) then return end
    -- our own roll: share its clock, so the window and the popup always agree
    local own = self.session and tostring(self.session.id) == a and self.session.startedAtT
    self.incoming = { id = a, itemId = tonumber(b), seconds = tonumber(c) or 30, startedAt = own or (GetTime and GetTime() or time()),
                      interest = {}, rolls = {}, lockedChoice = {}, worn = {}, starter = sender }
    if PEL.MyRolls then PEL.MyRolls.onStart(self.incoming) end
    PEL:Fire("ROLL_POPUP")
  elseif op == "C" then
    -- several copies in this roll: C;session;count
    if not Roll.isAuthorizedSender(sender) then return end
    local inc = self.incoming
    if inc and tostring(inc.id) == a and tonumber(b) then
      inc.count = clampCopies(b)
      PEL:Fire("ROLL_POPUP")
    end
  elseif op == "D" then
    if not Roll.isAuthorizedSender(sender) then return end
    if PEL.MyRolls then PEL.MyRolls.onDrops(a) end
  elseif op == "E" or op == "A" then
    if not Roll.isAuthorizedSender(sender) then return end
    if op == "A" and b ~= "" and U.samePlayer(b, UnitName and UnitName("player") or "") then
      Roll.toast(tonumber(c) or (self.incoming and self.incoming.itemId), a)
    end
    if self.incoming and self.incoming.id == a then self.incoming = nil PEL:Fire("ROLL_POPUP") end
  elseif op == "W" then
    if not Roll.isAuthorizedSender(sender) then return end
    local inc = self.incoming
    if inc and tostring(inc.id) == a then
      inc.won = {}
      for name, t in b:gmatch("([^,:]+):(%d+)") do inc.won[#inc.won + 1] = { name = name, t = tonumber(t) } end
      PEL:Fire("ROLL_LIST")
    end
  elseif op == "N" then
    if not Roll.isAuthorizedSender(sender) then return end
    if PEL.MyRolls and PEL.MyRolls.startWarning then PEL.MyRolls.startWarning(tonumber(b), self.incoming and self.incoming.seconds, self.incoming and self.incoming.count) end
  elseif op == "T" then
    -- a trade of loot, reported by whoever made it: T;itemId;to
    if PEL.Trade and PEL.Trade.Reported then PEL.Trade:Reported(sender, a, b) end
  elseif op == "X" then
    -- that player's addon is announcing its trade with a
    if PEL.TradeChat then PEL.TradeChat.onHeard(sender, a) end
  elseif op == "I" then
    local function acceptChoice(tbl, who, choice)
      if not tbl then return false end
      if choice == "PASS" then tbl.interest[who] = choice return true end
      if tbl.rolls and tbl.rolls[who] then
        local locked = tbl.lockedChoice and tbl.lockedChoice[who]
        if locked and choice ~= locked then
          -- Versions before 1.0.29 send the choice just after the roll. Until then the
          -- lock is a guess from the range, and a 1-week Reserve (1-100) looks like MS:
          -- take the first choice that arrives with the roll if that range is really theirs.
          local guess = tbl.guessed and tbl.guessed[who]
          local r = tbl.rolls[who]
          if not guess or tbl.interest[who] or (GetTime and GetTime() or time()) - guess > 3 or not Roll.fitsChoice(who, tbl, choice, r) then return false end
          tbl.lockedChoice[who] = choice
        end
        if tbl.guessed then tbl.guessed[who] = nil end
      end
      tbl.interest[who] = choice
      return true
    end
    local inc = self.incoming
    -- 4th field (1.0.28): the sender's items in that slot, "0" for an empty slot
    local worn
    if c and c ~= "" then
      worn = {}
      for id in c:gmatch("%d+") do if id ~= "0" then worn[#worn + 1] = tonumber(id) end end
    end
    for _, x in ipairs({ inc or false, self.session or false }) do
      if x and worn and tostring(x.id) == a then x.worn = x.worn or {} x.worn[U.fullKey(rollName(sender, x))] = worn end
    end
    if inc and tostring(inc.id) == a and R.isChoice(PEL.state.cfg, b) then
      if acceptChoice(inc, rollName(sender, inc), b) then PEL:Fire("ROLL_LIST") end
    end
    local s = self.session
    if s and tostring(s.id) == a and Roll.canRun() then
      local canon = rollName(sender, s)
      if R.isChoice(PEL.state.cfg, b) then
        if acceptChoice(s, canon, b) then
          Roll.saveSession()
          self:QueuePlusOnes()
          PEL:Fire("ROLL")
        end
      end
    end
  end
end

-- Lock a player's choice once their first roll lands, so post-roll I; messages
-- can only switch to PASS or return to that exact locked choice.
function Roll.fitsChoice(who, tbl, choice, r)
  local st, itemId = PEL.state, tonumber(tbl.itemId or (tbl.item and tbl.item.id))
  local lo, hi
  if choice == "RES" then
    if not (itemId and st.active[who] and st.active[who][itemId]) then return false end
    lo, hi = R.rollRange(math.max(R.weeksFor(st, who, itemId), 1), st.cfg)
  else
    local b = R.button(st.cfg, choice)
    if not b then return false end
    lo, hi = R.rangeOf(b)
  end
  return r and r.min == lo and r.max == hi
end
local function lockRoll(tbl, who, r)
  tbl.lockedChoice = tbl.lockedChoice or {}
  local cur = tbl.interest and tbl.interest[who]
  if cur == "PASS" then cur = nil end
  if not (tbl.interest and tbl.interest[who]) then
    tbl.guessed = tbl.guessed or {}
    tbl.guessed[who] = GetTime and GetTime() or time()
  end
  tbl.lockedChoice[who] = cur or R.kindForRange(PEL.state.cfg, r.min, r.max) or "MS"
end

-- "Name rolls 109 (50-150)"
function Roll:OnSystem(msg)
  -- no roll going on: system lines (trades, logins...) are none of our business
  if not self.incoming and not (self.session and not self.session.closed) then return end
  if U.hidden(msg) then
    -- can't tell what the line says; it may have been someone's roll
    local s = self.session
    if s and not s.closed and not s.warnedHidden then
      s.warnedHidden = true
      PEL:Print("The game is hiding chat from addons right now, so some rolls may be missing here. Check the chat window for them.")
    end
    return
  end
  if not msg then return end
  local who, value, lo, hi = msg:match("^(.+) rolls (%d+) %((%d+)%-(%d+)%)$")
  if not who then return end
  local r = { value = tonumber(value), min = tonumber(lo), max = tonumber(hi) }
  -- everyone's popup keeps its own copy of the rolls, for the live list
  local inc = self.incoming
  if inc and inc.rolls then
    local cn = rollName(who, inc)
    if not inc.rolls[cn] then
      inc.rolls[cn] = r
      if not inc.foreign then lockRoll(inc, cn, r) end
      PEL:Fire("ROLL_LIST")
    end
  end
  local s = self.session
  if not s or s.closed then return end
  local canon = rollName(who, s)
  if s.rolls[canon] then return end   -- first roll counts
  s.rolls[canon] = { value = r.value, min = r.min, max = r.max }
  lockRoll(s, canon, r)
  Roll.saveSession()
  self:QueuePlusOnes()
  PEL:Fire("ROLL")
end

-- The popup's view of the current roll, shaped like a session so the same
-- ranking code runs on every raider's machine.
function Roll:View()
  local inc = self.incoming
  if not inc then return nil end
  inc.interest, inc.rolls = inc.interest or {}, inc.rolls or {}
  local item = Roll.info((Roll.links and Roll.links[inc.itemId]) or inc.itemId)
  inc.item = { id = inc.itemId, name = item.name, category = item.category or (PEL.Awards and PEL.Awards.categoryFor and PEL.Awards.categoryFor(inc.itemId)) }
  return inc
end
-- Plain names for the roll-order groups.
function Roll.stageName(label)
  label = label or ""
  if label == "Reserve (in prio)" then return "Reserved, in prio" end
  if label == "Reserve" then return "Reserved" end
  if label:find("^Prio MS") then return "Prio main spec" end
  if label == "+1 capped MS" then return "Main spec with a +1" end
  if label == "+1 capped OS" then return "Off spec with a +1" end
  local capped = label:match("^%+1 capped (.+)$")
  if capped then return capped .. " with a +1" end
  if label:find("^%+1") then return "Main spec with a +1" end
  if label == "MS" then return "Main spec" end
  if label == "OS reserve" then return "Off spec, reserved" end
  if label == "OS" then return "Off spec" end
  if label == "TMog" or label == "TM" then return "Transmog" end
  local res = label:match("^(.+) reserve$")
  if res then return res .. ", reserved" end
  return label
end

-- Plain name for a choice (RES, PASS or a button id), from Settings > Roll.
function Roll.choiceLabel(kind)
  if kind == "TM" and R.labelOf(PEL.state.cfg, "TM") == "TMog" then return "Transmog" end
  return R.labelOf(PEL.state.cfg, kind)
end

Roll.rollName = rollName
Roll.send = send
Roll.EQUIP_TO_INV = EQUIP_TO_INV

----------------------------------------------------------------------
-- Alt+Click an item to start a roll
----------------------------------------------------------------------
local hooked, lootHooked = false, false

-- Is this click on something I'm wearing (the character sheet)? where: the item
-- location newer clients pass along.
function Roll.onWornGear(where)
  if type(where) == "table" and where.IsEquipmentSlot then
    local ok, worn = pcall(where.IsEquipmentSlot, where)
    if ok and worn then return true end
  end
  local frames = GetMouseFoci and GetMouseFoci() or { GetMouseFocus and GetMouseFocus() or nil }
  for _, fr in ipairs(type(frames) == "table" and frames or {}) do
    local ok, name = pcall(function() return fr:GetName() end)
    if ok and type(name) == "string" and name:find("^Character.+Slot$") then return true end
  end
  return false
end

-- Called for every Alt+Click on an item. It's only for the master looter: for
-- everyone else (officers too) nothing happens, and nothing is said either,
-- because other addons use Alt+Click as well.
function Roll.altClick(link, source, where)
  if not PEL.db then return end
  if not link or not tostring(link):find("item:") then return end
  if not PEL:IsMasterLooter() or Roll.onWornGear(where) then return end
  -- one click can reach both the shared handler and a loot button hook
  local now = GetTime and GetTime() or 0
  if Roll._lastLink == link and now - (Roll._lastAt or -1) < 0.4 then return end
  Roll._lastLink, Roll._lastAt = link, now
  if PEL.db.settings.prefs.altClickRoll == false then return end
  -- opens the roll window with the item; the roll starts from its Start Roll button
  if Roll:Stage(link) and PEL.UI and PEL.UI.OpenRoll then PEL.UI:OpenRoll() end
end

----------------------------------------------------------------------
-- Keybindings: award without clicking
----------------------------------------------------------------------
-- The same key within 5 seconds, for anything that can't be taken back.
local armed
local function twice(what)
  local now = GetTime and GetTime() or time()
  if armed and armed.what == what and now - armed.at < 5 then armed = nil return true end
  armed = { what = what, at = now }
  return false
end

-- Award the current item to whoever is winning (or the player you picked).
function Roll.keyAward()
  local s = Roll.session
  if not s or s.awarded then PEL:Print("No roll to award.") return false end
  local name = Roll:Winner()
  if not name then PEL:Print("Nobody to award it to yet.") return false end
  if not s.closed and not twice("award" .. s.id .. name) then
    PEL:Print("The roll is still going. Press the key again to award it to " .. name .. " now.")
    return false
  end
  return Roll.pressAward(name)
end

function Roll.autoAwardTo()
  local b = PEL.Bags and PEL.Bags.settings and PEL.Bags.settings()
  local n = b and b.autoAwardTo
  if n and n ~= "" then return n, b.autoAwardKind or "TM" end
end

-- Give an item to the player set in Settings > Master looter > Auto-award: the one
-- in the roll window, or the one under the mouse. Always takes a second press.
function Roll.keyGive()
  if not Roll.canRun() then PEL:Print("Only the master looter or an officer can award.") return false end
  local to, kind = Roll.autoAwardTo()
  if not to then PEL:Print("Pick a player first: Settings > Master looter > Auto-award to.") return false end
  if IsInGroup and IsInGroup() and PEL.Trade and not PEL.Trade:UnitFor(to) then
    PEL:Print(to .. " isn't in the group. Change it in Settings > Master looter > Auto-award to.")
    return false
  end
  local s = Roll.session
  if s and not s.awarded then PEL:Print("Finish the current roll first, or use the award key for its winner.") return false end
  local link
  if GameTooltip and GameTooltip.IsShown and GameTooltip:IsShown() and GameTooltip.GetItem then
    local ok, _, l = pcall(GameTooltip.GetItem, GameTooltip)
    if ok and type(l) == "string" and not U.hidden(l) and l:find("item:") then link = l end
  end
  local id = link and Roll.itemId(link) or (Roll.staged and Roll.staged.item.id)
  if not id then PEL:Print("Point at an item in your bags or the loot window, then press the key.") return false end
  local label = link or Roll.staged.item.link or Roll.staged.item.name or "it"
  if not twice("give" .. id .. to) then
    PEL:Print("Press the key again to give " .. label .. " to " .. to .. ".")
    return false
  end
  if link and not (Roll.staged and Roll.staged.item.id == id) then
    if not Roll:Stage(link) then return false end
  end
  return Roll:GiveStaged(to, kind)
end

function Roll.hookAltClick()
  if not hooked and type(HandleModifiedItemClick) == "function" and hooksecurefunc then
    hooksecurefunc("HandleModifiedItemClick", function(link, where)
      if IsAltKeyDown and IsAltKeyDown() and not (IsShiftKeyDown and IsShiftKeyDown()) then Roll.altClick(link, "bag/chat", where) end
    end)
    hooked = true
  end
  -- Loot window buttons do not always go through HandleModifiedItemClick.
  if not lootHooked and hooksecurefunc then
    local got = false
    for i = 1, 8 do
      local b = _G["LootButton" .. i]
      if b and b.HookScript then
        b:HookScript("OnClick", function(self)
          if IsAltKeyDown and IsAltKeyDown() and not (IsShiftKeyDown and IsShiftKeyDown()) then
            local slot = self.slot or (self.GetID and self:GetID())
            local link = slot and GetLootSlotLink and GetLootSlotLink(slot)
            if link then Roll.altClick(link, "loot") end
          end
        end)
        got = true
      end
    end
    lootHooked = got
  end
end

local f = CreateFrame("Frame")
f:RegisterEvent("CHAT_MSG_SYSTEM")
f:RegisterEvent("CHAT_MSG_ADDON")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("LOOT_OPENED")
local reg = (C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or RegisterAddonMessagePrefix
if reg then pcall(reg, PREFIX) end
f:SetScript("OnEvent", function(_, event, a1, a2, a3, a4)
  if not PEL.db then return end
  if event == "CHAT_MSG_SYSTEM" then Roll:OnSystem(a1)
  elseif event == "CHAT_MSG_ADDON" then if not U.hidden(a1) and a1 == PREFIX then Roll:OnAddon(a2, a4) end
  elseif event == "PLAYER_LOGIN" then
    Roll.hookAltClick()
    pcall(Roll.restoreSession)
  end
  if event == "LOOT_OPENED" then
    Roll.hookAltClick()
    if Roll.session then Roll.session.gave = nil end   -- a new window, new slot numbers
  end
end)
