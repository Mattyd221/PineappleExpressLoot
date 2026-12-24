-- MyRolls.lua: each raider's own roll options (Settings > General and Auto Roll).
-- Show the roll window or not, hide it for items you can't use, tell you when an
-- item you want drops or is rolled, and roll for you on items you listed.
-- Everything here is personal: it only changes your own addon.
local _, PEL = ...
PEL = PEL or (_G.PEL_TEST or {})
local U = PEL.Util
local R = PEL.Rules
local Roll = PEL.Roll
local M = {}
PEL.MyRolls = M

M.DEFAULTS = { rollWindow = true, closeAfterRoll = true, hideUnusable = true, showRolls = true,
               notifyDrops = true, wantSound = "quest", autoRoll = false, startWarning = true }

function M.get(key)
  local p = PEL.db and PEL.db.settings and PEL.db.settings.prefs
  local v = p and p[key]
  if v == nil then return M.DEFAULTS[key] end
  return v
end

function M.set(key, v)
  PEL.db.settings.prefs[key] = v
  PEL:Fire("PREFS")
end

local function linkOf(id)
  local info = Roll.info(id)
  return info.link or info.name or ("item " .. tostring(id))
end

----------------------------------------------------------------------
-- Your item list: { { item = id, act = "ASK"|"RES"|button id|"PASS" }, ... }
----------------------------------------------------------------------
function M.items()
  local s = PEL.db.settings
  s.autoRolls = s.autoRolls or {}
  return s.autoRolls
end

function M.rule(itemId)
  for i, r in ipairs(M.items()) do if r.item == itemId then return r, i end end
end

function M.add(itemOrLink, act)
  local id = Roll.itemId(itemOrLink)
  if not id then return false end
  local r = M.rule(id)
  if r then r.act = act or r.act
  else table.insert(M.items(), 1, { item = id, act = act or "ASK" }) end
  PEL:Fire("PREFS")
  return true
end

function M.remove(itemId)
  local _, i = M.rule(itemId)
  if i then table.remove(M.items(), i) PEL:Fire("PREFS") end
end

function M.actions()
  local out = { { value = "ASK", text = "Just tell me" }, { value = "RES", text = "Reserve" } }
  for _, b in ipairs(R.buttons(PEL.state.cfg)) do out[#out + 1] = { value = b.id, text = Roll.choiceLabel(b.id) } end
  out[#out + 1] = { value = "PASS", text = "Pass" }
  return out
end

local function reserved(itemId)
  local mine = PEL.state.active[PEL:Me()]
  return mine and mine[itemId] and true or false
end

-- "reserved", "listed" (on your list, not as Pass) or nil.
function M.wants(itemId)
  if not itemId then return nil end
  if reserved(itemId) then return "reserved" end
  local r = M.rule(itemId)
  if r and r.act ~= "PASS" then return "listed" end
end

----------------------------------------------------------------------
-- Can I use it?
----------------------------------------------------------------------
-- "Classes: Mage, Priest" on the item, without my class. Unknown: no.
function M.classLocked(itemId)
  if not (C_TooltipInfo and C_TooltipInfo.GetHyperlink and ITEM_CLASSES_ALLOWED and UnitClass) then return false end
  local mine = UnitClass("player")
  local ok, data = pcall(C_TooltipInfo.GetHyperlink, "item:" .. tostring(itemId))
  if not mine or not ok or type(data) ~= "table" then return false end
  local before = ITEM_CLASSES_ALLOWED:match("^(.-)%%s") or ""
  if before == "" then return false end
  for _, line in ipairs(data.lines or {}) do
    local t = line.leftText
    if type(t) == "string" and not (issecretvalue and issecretvalue(t)) and t:sub(1, #before) == before then
      for name in (t:sub(#before + 1) .. ","):gmatch("%s*(.-)%s*,") do if name == mine then return false end end
      return true
    end
  end
  return false
end

-- Why I can't use the item: "type" (armor or weapon my class can't wear),
-- "class" or "level". Nil: I can, or the client doesn't know the item yet.
function M.cantUse(itemId)
  local info = Roll.info((Roll.links and Roll.links[itemId]) or itemId)
  local class
  if UnitClass then class = select(2, UnitClass("player")) end
  if not Roll.canUse(class, info.itemType, info.subType) then return "type" end
  if M.classLocked(itemId) then return "class" end
  local get = GetItemInfo or (C_Item and C_Item.GetItemInfo)
  local need = get and tonumber((select(5, get(itemId))))
  local level = UnitLevel and tonumber(UnitLevel("player"))
  if need and level and level > 0 and need > level then return "level" end
end

----------------------------------------------------------------------
-- A roll started
----------------------------------------------------------------------
-- Choose for me shortly after the start. Spread out a little, so a whole raid
-- doesn't answer in the same instant.
local function chooseSoon(inc, kind, say)
  if inc.auto then return end
  inc.auto = kind
  local function go()
    if Roll.incoming ~= inc or inc.chosen or inc.forced then return end   -- forced: you opened it yourself
    if not Roll.canSwitch(kind, inc) then inc.hidden = nil PEL:Fire("ROLL_POPUP") return end
    Roll:Choose(kind)
    if say then PEL:Print("Auto roll: " .. (kind == "RES" and "Reserve" or kind == "PASS" and "Pass" or Roll.choiceLabel(kind)) .. " on " .. linkOf(inc.itemId) .. ".") end
  end
  if C_Timer and C_Timer.After then C_Timer.After(0.5 + math.random() * 1.5, go) else go() end
end

-- Big text in the middle of my own screen, with the warning sound.
function M.bigText(text)
  if RaidNotice_AddMessage and RaidWarningFrame then
    pcall(RaidNotice_AddMessage, RaidWarningFrame, text, (ChatTypeInfo and ChatTypeInfo["RAID_WARNING"]) or { r = 1, g = 0.28, b = 0 })
    M.play("warning")
  elseif UIErrorsFrame and UIErrorsFrame.AddMessage then
    pcall(UIErrorsFrame.AddMessage, UIErrorsFrame, text, 1, 0.28, 0)
  end
end

-- Big text in the middle of the screen when a roll starts and the master looter
-- can't post a real raid warning.
function M.startWarning(itemId, seconds)
  if not itemId or not M.get("startWarning") then return end
  M.bigText("Roll for " .. linkOf(itemId) .. (seconds and (": " .. seconds .. " seconds") or ""))
end

-- An item I can't use: no window, and I pass so nobody waits for me. Never for
-- something I reserved or listed.
local function checkUsable(inc)
  if inc.chosen or inc.hidden or inc.forced or not M.get("hideUnusable") then return end
  if M.wants(inc.itemId) or not M.cantUse(inc.itemId) then return end
  inc.hidden = true
  chooseSoon(inc, "PASS")
end

function M.onStart(inc)
  local want = M.wants(inc.itemId)
  if want then M.play(M.get("wantSound")) end
  local rule = M.get("autoRoll") and M.rule(inc.itemId)
  if rule and rule.act ~= "ASK" and Roll.canSwitch(rule.act, inc)
      and (rule.act == "PASS" or not M.cantUse(inc.itemId)) then
    inc.hidden = true
    chooseSoon(inc, rule.act, true)
    return
  end
  checkUsable(inc)
  if not inc.hidden and not M.get("rollWindow") then
    inc.hidden = true
    PEL:Print("Loot roll: " .. linkOf(inc.itemId) .. (want and " (you want this one)" or "") .. ". Type /pxl popup to roll.")
  end
end

-- the client may only learn what an item is after the roll started
PEL:On("ITEMINFO", function()
  local inc = Roll.incoming
  if inc then
    local was = inc.hidden
    checkUsable(inc)
    if inc.hidden and not was then PEL:Fire("ROLL_POPUP") end
  end
end)

----------------------------------------------------------------------
-- Sounds
----------------------------------------------------------------------
M.SOUNDS = {
  { value = "none", text = "No sound" },
  { value = "quest", text = "Quest complete", kit = "IG_QUEST_LIST_COMPLETE", id = 878 },
  { value = "ready", text = "Ready check", kit = "READY_CHECK", id = 8960 },
  { value = "warning", text = "Raid warning", kit = "RAID_WARNING", id = 8959 },
  { value = "level", text = "Level up", id = 888 },
  { value = "coins", text = "Coins", kit = "LOOT_WINDOW_COIN_SOUND", id = 120 },
}
function M.play(which)
  for _, s in ipairs(M.SOUNDS) do
    if s.value == which and s.id and PlaySound then
      pcall(PlaySound, (s.kit and SOUNDKIT and SOUNDKIT[s.kit]) or s.id, "Master")
      return true
    end
  end
  return false
end

----------------------------------------------------------------------
-- Drops: the master looter's addon tells the group what's on the corpse
-- (D;itemId,itemId,...) and each raider's addon checks its own list.
----------------------------------------------------------------------
local told, sentDrops = {}, {}
local function now() return (GetTime and GetTime()) or time() end

function M.sendDrops(ids, key)
  if #ids == 0 or (key and sentDrops[key]) then return end
  if key then sentDrops[key] = true end
  for i = 1, #ids, 25 do
    local part = {}
    for j = i, math.min(#ids, i + 24) do part[#part + 1] = ids[j] end
    Roll.send("D;" .. table.concat(part, ","))
  end
end

function M.onDrops(list)
  if not M.get("notifyDrops") then return end
  for id in tostring(list or ""):gmatch("%d+") do
    id = tonumber(id)
    local want = M.wants(id)
    if want and now() - (told[id] or -1000) > 30 then
      told[id] = now()
      local why = "it's on your list"
      if want == "reserved" then
        local wk = math.max(R.weeksFor(PEL.state, PEL:Me(), id), 1)
        why = "you reserved it, " .. wk .. (wk == 1 and " week" or " weeks")
      end
      local text = linkOf(id) .. " dropped: " .. why .. "."
      PEL:Print(text)
      if RaidNotice_AddMessage and RaidWarningFrame then
        pcall(RaidNotice_AddMessage, RaidWarningFrame, text, (ChatTypeInfo and ChatTypeInfo["RAID_WARNING"]) or { r = 1, g = 0.82, b = 0 })
      elseif UIErrorsFrame and UIErrorsFrame.AddMessage then
        pcall(UIErrorsFrame.AddMessage, UIErrorsFrame, text, 1, 0.82, 0)
      end
    end
  end
end
function M.forgetDrops() told, sentDrops = {}, {} end   -- for tests
