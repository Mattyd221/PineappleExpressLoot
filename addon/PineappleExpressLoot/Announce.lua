-- Announce.lua: everything the master looter says to the raid, and the whisper commands.
--   rollStart   the roll opens: item, time, who reserved it, who has prio
--   countdown   the last few seconds, one line per second
--   plusOneRolls  who is rolling with a +1 for that kind of roll
--   rollEnd     "stop rolling" (raid warning)
--   award       who got the item, with their +1 count
--   dropped     the corpse loot, plus who reserved each item
--   whispers    !sr and !plusone / !po / !+1 answered by whisper
--   softres     "reserves imported, whisper !sr"
--   missing     who has not reserved yet
-- Wording is our own. Every announcement can be switched off in Settings > Master looter.
local _, PEL = ...
PEL = PEL or (_G.PEL_TEST or {})
-- This client may only have C_Item.GetItemInfo (the global was removed); look both up at call time.
local function GetItemInfo(...) local f = _G.GetItemInfo or (C_Item and C_Item.GetItemInfo) if f then return f(...) end end
local U = PEL.Util
local R = PEL.Rules

local A = {}
PEL.Announce = A

A.DEFAULTS = {
  announceStart = true, announceStartInRW = true,
  announceReserved = true, announcePrio = true,
  announceCountdown = true, countdownSeconds = 5,
  announceEnd = true, announcePlusOneRolls = true,
  announceAward = true, announceAwardInRW = false, announceAwardPlusOnes = true, announceGuild = false,
  announceSoftres = true, whisperCommands = true,
  announceMasterLooter = true,
}

function A.pref(key)
  local p = PEL.db and PEL.db.settings and PEL.db.settings.prefs
  local v = p and p[key]
  if v == nil then return A.DEFAULTS[key] end
  return v
end

local function inRaid() return IsInRaid and IsInRaid() end
local function inGroup() return IsInGroup and IsInGroup() end

-- Can we post in raid warning? Needs lead or assist.
local function canWarn()
  if not inRaid() then return false end
  return (UnitIsGroupLeader and UnitIsGroupLeader("player")) or (UnitIsGroupAssistant and UnitIsGroupAssistant("player")) or false
end

-- "alert" goes to raid warning when allowed; "group" is plain raid or party chat.
function A.channel(kind, wantWarning)
  if inRaid() then
    if wantWarning and canWarn() then return "RAID_WARNING" end
    return "RAID"
  end
  if inGroup() then return "PARTY" end
end

-- Say it to the group, or print it locally when we are alone (so solo tests show it).
function A.say(text, wantWarning)
  if not text or text == "" then return end
  local ch = A.channel("group", wantWarning)
  if ch and SendChatMessage then
    SendChatMessage(text, ch)
  else
    PEL:Print(text)
  end
end

-- Join names into lines no longer than 240 characters.
local function lines(prefix, names, sep)
  sep = sep or ", "
  local out, cur = {}, prefix
  for i, n in ipairs(names) do
    local piece = n .. (i < #names and sep or "")
    if #cur + #piece > 240 and cur ~= prefix then
      out[#out + 1] = cur
      cur = ""
    end
    cur = cur .. piece
  end
  out[#out + 1] = cur
  return out
end
A.lines = lines

-- Players who reserved this item this week, most weeks first: { "Zoid (4 wks)", ... }
function A.reservers(itemId)
  local st = PEL.state
  if not st or not st.active then return {} end
  local list = {}
  for name, items in pairs(st.active) do
    if items[itemId] then
      list[#list + 1] = { name = name, weeks = R.weeksFor(st, name, itemId) or 0 }
    end
  end
  table.sort(list, function(a, b)
    if a.weeks ~= b.weeks then return a.weeks > b.weeks end
    return a.name < b.name
  end)
  local out = {}
  for _, e in ipairs(list) do
    out[#out + 1] = e.weeks > 1 and string.format("%s (%d wks)", e.name, e.weeks) or e.name
  end
  return out
end

function A.plusOnes(name)
  local w = PEL.state and PEL.state.wins and PEL.state.wins[name]
  return (w and w.msArmor) or 0, (w and w.msWeapon) or 0, (w and w.os) or 0
end

local function plusText(name)
  local a, w, o = A.plusOnes(name)
  if a + w + o <= 0 then return nil end
  local parts = {}
  if a > 0 then parts[#parts + 1] = "+" .. a .. " armor" end
  if w > 0 then parts[#parts + 1] = "+" .. w .. " weapon" end
  if o > 0 then parts[#parts + 1] = "+" .. o .. " off spec" end
  return table.concat(parts, ", ")
end

----------------------------------------------------------------------
-- Roll start, countdown and end
----------------------------------------------------------------------
function A.rollStart(link, itemId, seconds, category, count)
  if not A.pref("announceStart") then return end
  local R, cfg = PEL.Rules, PEL.state and PEL.state.cfg
  -- one "/roll N Label" per button in Settings > Roll, in rank order
  local parts = {}
  for _, b in ipairs(R.buttons(cfg)) do parts[#parts + 1] = "/roll " .. R.rollText(b) .. " " .. b.label end
  count = count or 1
  if count > 1 then link = count .. "x " .. link end
  A.say(string.format("Roll for %s: you have %d seconds. Use the popup, or %s.", link, seconds,
    table.concat(parts, ", ")), A.pref("announceStartInRW"))
  if count > 1 then A.say(count .. " dropped, one roll: the top " .. count .. " players win one each.") end
  if A.pref("announceReserved") then
    local who = A.reservers(itemId)
    if #who > 0 then
      for _, l in ipairs(lines("Reserved by: ", who)) do A.say(l) end
    end
  end
  if A.pref("announcePrio") and PEL.Prio and PEL.Prio.ItemFor then
    local ok, pi = pcall(PEL.Prio.ItemFor, PEL.Prio, itemId, category, {})
    if ok and pi and pi.prio and pi.prio[1] and #pi.prio[1] > 0 and PEL.Prio.format then
      local okf, txt = pcall(PEL.Prio.format, pi)
      if okf and txt and txt ~= "" then A.say("Prio: " .. txt) end
    end
  end
end

-- One line per second for the last N seconds. `alive()` says whether the roll is still open.
function A.countdown(seconds, alive)
  if not A.pref("announceCountdown") then return end
  local n = tonumber(A.pref("countdownSeconds")) or 5
  if seconds - n <= 2 or not (C_Timer and C_Timer.After) then return end
  for left = n, 1, -1 do
    C_Timer.After(seconds - left, function()
      if alive() then A.say(left .. (left == 1 and " second" or " seconds") .. " to roll") end
    end)
  end
end

-- entries: { { name =, what = "off spec", n = 2 }, ... }  (n: the +N, 1 when missing)
function A.plusOneRolls(entries)
  if #entries == 0 or not A.pref("announcePlusOneRolls") then return end
  local names = {}
  for _, e in ipairs(entries) do
    names[#names + 1] = e.name .. " (+" .. (tonumber(e.n) or 1) .. " " .. e.what .. ")"
  end
  for _, l in ipairs(lines("Rolling with a plus: ", names)) do A.say(l) end
end

function A.rollEnd()
  if not A.pref("announceEnd") then return end
  A.say("Stop rolling!", true)
end

----------------------------------------------------------------------
-- Award
----------------------------------------------------------------------
local function inMyGuild(name)
  if not (IsInGuild and IsInGuild() and GetGuildInfo) then return false end
  local mine = GetGuildInfo("player")
  if not mine then return false end
  local ok, theirs = pcall(GetGuildInfo, name)
  return ok and theirs == mine
end

function A.award(link, name, kind, rollValue, button)
  if not A.pref("announceAward") then return end
  if kind == "DE" then
    A.say(string.format("%s goes to %s to disenchant.", link, name), A.pref("announceAwardInRW"))
    return
  end
  local how = kind == "RESERVE" and "reserve" or (kind or "")
  if button and button ~= how then how = button .. ", counts as " .. how end
  local text = string.format("%s was awarded to %s (%s%s). Congrats!", link, name, how, rollValue and (", rolled " .. rollValue) or "")
  if A.pref("announceAwardPlusOnes") then
    local p = plusText(name)
    if p then text = text .. " " .. name .. " now has " .. p .. "." end
  end
  A.say(text, A.pref("announceAwardInRW"))
  if A.pref("announceGuild") and inGroup() and SendChatMessage and inMyGuild(name) then
    SendChatMessage(text, "GUILD")
  end
end

----------------------------------------------------------------------
-- Dropped loot
----------------------------------------------------------------------
-- items: { { link=, itemId= }, ... }. One "Reserved by" line per reserved item.
function A.reservedLines(items)
  if not A.pref("announceReserved") then return {} end
  local out = {}
  for _, it in ipairs(items) do
    local who = A.reservers(it.itemId)
    if #who > 0 then
      for _, l in ipairs(lines(it.link .. " reserved by: ", who)) do out[#out + 1] = l end
    end
  end
  return out
end

----------------------------------------------------------------------
-- Soft reserve announcements
----------------------------------------------------------------------
local lastImportPost = 0
function A.softresImported()
  if not A.pref("announceSoftres") or not A.pref("whisperCommands") then return end
  if not inGroup() then return end
  local now = (GetTime and GetTime()) or time()
  if lastImportPost > 0 and now - lastImportPost < 300 then return end
  lastImportPost = now
  A.say("Soft reserves are in. Whisper me !sr to check yours.")
end

-- Raiders in the group with no reserve this week.
function A.missing()
  local st = PEL.state
  local group = PEL.Roll and PEL.Roll.group and PEL.Roll.group() or {}
  local out = {}
  for _, name in ipairs(group) do
    local items = st.active and st.active[name]
    if not items or next(items) == nil then out[#out + 1] = name end
  end
  table.sort(out)
  return out
end

function A.postMissing()
  local who = A.missing()
  if #who == 0 then PEL:Print("Everyone in the group has reserved.") return false end
  for _, l in ipairs(lines("Missing soft reserves: ", who)) do A.say(l) end
  return true
end

----------------------------------------------------------------------
-- Whisper commands: !sr, and !plusone / !po / !+1 [name]
----------------------------------------------------------------------
local function whisper(to, text)
  if SendChatMessage then SendChatMessage(text, "WHISPER", nil, to) end
end

-- Only one person answers: the real master looter, or whoever is testing alone.
function A.isResponder()
  if not PEL.db then return false end
  if PEL.EffectiveRoleOverride and PEL:EffectiveRoleOverride() == "officer" then return true end
  if not inGroup() then return PEL:IsOfficer() end
  return PEL:IsMasterLooter()
end

local lastReply = {}
function A.onWhisper(message, sender)
  if not A.pref("whisperCommands") or not message or not sender then return end
  if not A.isResponder() then return end
  local text = message:lower():gsub("^%s+", ""):gsub("%s+$", "")
  local cmd, rest = text:match("^(%S+)%s*(.-)$")
  if not cmd then return end
  local now = (GetTime and GetTime()) or time()
  local who = PEL:Canonical(sender)
  if cmd == "!sr" then
    if lastReply[sender] and now - lastReply[sender] < 3 then return end
    lastReply[sender] = now
    local items = PEL.state.active and PEL.state.active[who]
    local ids = {}
    for id in pairs(items or {}) do ids[#ids + 1] = id end
    table.sort(ids)
    if #ids == 0 then
      whisper(sender, "You have no reserves this week. Check Softres.it or ask an officer.")
      return
    end
    -- item links, not ids: wait up to 3 seconds for the game to load any item
    -- it doesn't know yet, then send whatever we have
    local tries = 0
    local function reply()
      tries = tries + 1
      local names, missing = {}, false
      for _, id in ipairs(ids) do
        local link = PEL.Roll and PEL.Roll.chatLink and PEL.Roll.chatLink(id)
        if not link then missing = true link = "item " .. id end
        local wk = R.weeksFor(PEL.state, who, id) or 0
        names[#names + 1] = link .. (wk > 1 and (" (" .. wk .. " wks)") or "")
      end
      if missing and tries < 4 and C_Timer and C_Timer.After then C_Timer.After(1, reply) return end
      for _, l in ipairs(lines("You reserved: ", names, " ")) do whisper(sender, l) end
    end
    reply()
  elseif cmd == "!plusone" or cmd == "!po" or cmd == "!+1" then
    if lastReply[sender] and now - lastReply[sender] < 3 then return end
    lastReply[sender] = now
    local target = rest ~= "" and PEL:Canonical(rest:sub(1, 1):upper() .. rest:sub(2)) or who
    local p = plusText(target)
    if target == who then
      whisper(sender, p and ("Your +1 count: " .. p .. ".") or "You have no +1s.")
    else
      whisper(sender, p and (target .. "'s +1 count: " .. p .. ".") or (target .. " has no +1s."))
    end
  end
end

----------------------------------------------------------------------
-- Becoming master looter: say so once per session
----------------------------------------------------------------------
-- The real loot role, ignoring the test role override.
local function realMasterLooter() return PEL:RealMasterLooter() end

-- "Already said it" is kept in the saved data, so a /reload or a relog in the
-- same group doesn't post it again. It clears once you're out of any group,
-- and after 12 hours, so the next raid night gets it.
local ANNOUNCE_TTL = 12 * 3600
local wasMasterLooter = false
local function announcedRecently()
  local t = PEL.db and tonumber(PEL.db.mlAnnouncedAt)
  return t ~= nil and (time() - t) < ANNOUNCE_TTL
end
function A.checkMasterLooter()
  local grouped = IsInGroup and IsInGroup()
  if not grouped and PEL.db then PEL.db.mlAnnouncedAt = nil end
  local now = realMasterLooter()
  if now and not wasMasterLooter and not announcedRecently() and A.pref("announceMasterLooter") then
    if PEL.db then PEL.db.mlAnnouncedAt = time() end
    A.say("I'm using Pineapple Express Loot to hand out loot. Reserves and weighted rolls come through the addon. Whisper me !sr to check your reserves.")
  end
  wasMasterLooter = now
end

local f = CreateFrame("Frame")
f:RegisterEvent("CHAT_MSG_WHISPER")
f:RegisterEvent("PARTY_LOOT_METHOD_CHANGED")
f:RegisterEvent("GROUP_ROSTER_UPDATE")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:SetScript("OnEvent", function(_, event, message, sender)
  if event == "PARTY_LOOT_METHOD_CHANGED" or event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
    -- the loot method can lag behind its event, so look a moment later
    if C_Timer and C_Timer.After then C_Timer.After(1.5, function() pcall(A.checkMasterLooter) end) else pcall(A.checkMasterLooter) end
  elseif event == "CHAT_MSG_WHISPER" then
    if PEL.Util.hidden(message, sender) then return end
    local ok, err = pcall(A.onWhisper, message, sender)
    if not ok and PEL.Print then PEL:Print("Whisper command error: " .. tostring(err)) end
  end
end)
