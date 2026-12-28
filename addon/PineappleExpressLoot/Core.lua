-- Core.lua: saved data, permissions, audit log, slash command.
local ADDON, PEL = ...
PEL = PEL or (_G.PEL_TEST or {})
_G.PineappleLoot = PEL

PEL.name = "Pineapple Express Loot"
function PEL:GetVersion()
  local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
  local ok, v = pcall(function() return get and get(ADDON or "PineappleExpressLoot", "Version") end)
  if ok and type(v) == "string" and v ~= "" then return v end
  return self.version or "dev"
end
PEL.version = PEL:GetVersion()

local R, U = PEL.Rules, PEL.Util

----------------------------------------------------------------------
-- Tiny event bus so the window can refresh when data changes.
----------------------------------------------------------------------
local listeners = {}
function PEL:On(event, fn)
  listeners[event] = listeners[event] or {}
  table.insert(listeners[event], fn)
end
function PEL:Fire(event, ...)
  for _, fn in ipairs(listeners[event] or {}) do
    local ok, err = pcall(fn, ...)
    if not ok then PEL:Print("error in " .. event .. " handler: " .. tostring(err)) end
  end
end

function PEL:Print(...)
  local parts = {}
  for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
  print("|cffd8b25aPineapple Loot|r: " .. table.concat(parts, " "))
end

----------------------------------------------------------------------
-- Saved data. PineappleLootDB is the source of truth.
----------------------------------------------------------------------
local function newDB()
  return {
    schema = 1,
    state = R.newState(),
    settings = {
      officers = {},               -- extra officers by name key
      prefs = { highlightMine = true, showWeeks = true },
    },
    audit = {},
  }
end

function PEL:Init()
  PineappleLootDB = PineappleLootDB or newDB()
  local db = PineappleLootDB
  db.schema = db.schema or 1
  db.state = db.state or R.newState()
  db.state.drops = db.state.drops or {}
  db.state.nextDropId = db.state.nextDropId or 0
  db.state.dropClears = db.state.dropClears or {}
  db.dropSeen = db.dropSeen or {}
  -- Clear display-only itemCache once to heal entries corrupted by the earlier PELScanTip collision.
  if (db.itemCacheSchema or 0) < 2 then
    db.itemCache = {}
    db.itemCacheSchema = 2
  end
  db.settings = db.settings or newDB().settings
  db.settings.officers = db.settings.officers or {}
  db.settings.officerRankIndex = nil   -- old saved cutoff (was 1); the guild's rule is fixed in code now
  db.settings.prefs = db.settings.prefs or {}
  -- Dec 22: OS /roll 69, TMog /roll 320-420, where the old 99 / 98 are still set
  if db.state.cfg then R.migrateRolls(db.state.cfg) end
  if type(db.settings.rollButtons) == "table" then R.migrateRolls(db.settings.rollButtons) end
  -- Dec 23: TMog /roll 69-420, and the Biome button
  if db.state.cfg then R.migrateBiome(db.state.cfg) db.state.cfg.cappedAfterOS = false end
  if type(db.settings.rollButtons) == "table" then R.migrateBiome(db.settings.rollButtons) end
  db.audit = db.audit or {}
  db.ui = db.ui or {}
  for k, v in pairs(R.defaults) do
    if db.state.cfg[k] == nil then db.state.cfg[k] = v end
  end
  self.db = db
  self.state = db.state
  self.version = self:GetVersion()
  self:BuildNameIndex()
  self:On("DATA", function() self:BuildNameIndex() end)
end

----------------------------------------------------------------------
-- Names
----------------------------------------------------------------------
function PEL:BuildNameIndex()
  self.fullNameIndex = {}
  self.nameIndex = {}
  for name in pairs(self.state.players) do
    self.fullNameIndex[U.fullKey(name)] = name
    local k = U.key(name)
    if self.nameIndex[k] == nil then
      self.nameIndex[k] = name
    elseif self.nameIndex[k] ~= name then
      -- two or more roster players share this first word: single-word lookup is ambiguous
      self.nameIndex[k] = false
    end
  end
end

-- Map any spelling of a character name onto the name used in saved data.
function PEL:Canonical(name)
  if not name then return nil end
  local fk = U.fullKey(name)
  if self.fullNameIndex and self.fullNameIndex[fk] then return self.fullNameIndex[fk] end
  -- single-word shorthand ("Form" / "Form-Realm") maps only if unambiguous
  if fk ~= "" and not fk:find(" ", 1, true) then
    local hit = self.nameIndex and self.nameIndex[U.key(name)]
    if hit then return hit end
  end
  return name
end

function PEL:Me()
  local n = UnitName and UnitName("player") or "Unknown"
  return self:Canonical(n)
end

function PEL:Audit(action, detail)
  local log = self.db.audit
  log[#log + 1] = { t = time(), by = self:Me(), action = action, detail = detail }
  if #log > 2000 then table.remove(log, 1) end
end

----------------------------------------------------------------------
-- Roles. Officer = guild rank at or above the setting, or named by an officer.
-- Master looter = you are the master looter of the group.
-- /pl role officer|raider|auto overrides both for testing the raider view.
----------------------------------------------------------------------
-- Guild ranks that count as officer: guild master (0), Officer (1) and the
-- rank below Officer (2). Brenden, Dec 22.
PEL.OFFICER_MAX_RANK = 2
function PEL:RealOfficer()
  local me = UnitName and UnitName("player") or ""
  local offs = self.db and self.db.settings and self.db.settings.officers
  if offs then
    local fk = U.fullKey(me)
    if offs[fk] or (not fk:find(" ", 1, true) and offs[U.key(me)]) then return true end
  end
  if IsInGuild and IsInGuild() and GetGuildInfo then
    local _, _, rankIndex = GetGuildInfo("player")
    if rankIndex and rankIndex <= PEL.OFFICER_MAX_RANK then return true end
  end
  return false
end

-- Test role override rules:
--   - "officer" (escalation) never applies while in a group/raid.
--   - "raider" (downgrade) applies solo, or in a group when a real officer/ML previews the raider view.
function PEL:EffectiveRoleOverride()
  local o = self.db and self.db.roleOverride
  if not o then return nil end
  local grouped = IsInGroup and IsInGroup()
  if o == "officer" and grouped then return nil end
  if o == "raider" and grouped and not (self:RealOfficer() or self:RealMasterLooter()) then return nil end
  return o
end

function PEL:IsOfficer()
  local o = self:EffectiveRoleOverride()
  if o == "officer" then return true end
  if o == "raider" then return false end
  return self:RealOfficer()
end

local MASTER = 2   -- Enum.LootMethod.MasterLooter
function PEL:IsMasterLooter()
  local o = self:EffectiveRoleOverride()
  if o == "officer" then return true end
  if o == "raider" then return false end
  local fn = (C_PartyInfo and C_PartyInfo.GetLootMethod) or GetLootMethod
  if not fn then return false end
  return PEL:RealMasterLooter()
end

-- True when you are the group's master looter, ignoring the test override.
-- In a raid, raidIndex is the looter's raid slot (1-40), never 0, so check
-- the slot, the roster's isML flag, and the party index (0 means you).
function PEL:RealMasterLooter()
  local fn = (C_PartyInfo and C_PartyInfo.GetLootMethod) or GetLootMethod
  if not fn or not (IsInGroup and IsInGroup()) then return false end
  local method, partyIndex, raidIndex = fn()
  if method ~= "master" and method ~= MASTER then return false end
  if partyIndex == 0 then return true end
  if IsInRaid and IsInRaid() then
    if raidIndex and raidIndex > 0 and UnitIsUnit and UnitIsUnit("raid" .. raidIndex, "player") then return true end
    if GetRaidRosterInfo and GetNumGroupMembers then
      local me = UnitName and UnitName("player")
      for i = 1, GetNumGroupMembers() do
        local name, _, _, _, _, _, _, _, _, _, isML = GetRaidRosterInfo(i)
        if isML and name and me and (name == me or U.samePlayer(name, me)) then return true end
      end
    end
  end
  return false
end

-- Is master loot on at all in this group, whoever has it?
function PEL:GroupHasMasterLooter()
  local fn = (C_PartyInfo and C_PartyInfo.GetLootMethod) or GetLootMethod
  if not fn or not (IsInGroup and IsInGroup()) then return false end
  local method = fn()
  return method == "master" or method == MASTER
end

function PEL:CanManage()
  return self:IsOfficer() or self:IsMasterLooter()
end

-- Guild loot rules (Settings > Roll, Reserves, Distribution, Prio): the master
-- looter only, officers included only when they are the master looter (Dec 19).
function PEL:CanEditRules()
  return self:IsMasterLooter() and true or false
end

-- Roll buttons are personal (Settings > Roll, editable any time); the master
-- looter's set is the one in use. Copies mine into the shared rules when I'm
-- master looter. Returns true if the rules changed.
function PEL:ApplyMyRollButtons()
  if not (self.db and self.db.settings and self.state and self.state.cfg) then return false end
  if not self:IsMasterLooter() then return false end
  local R = self.Rules
  if R.adoptButtons(self.state.cfg, R.mine(self.db.settings, self.state.cfg)) then
    self:Audit("setting", { key = "buttons", value = R.signature(self.state.cfg) })
    self:Fire("DATA")
    return true
  end
  return false
end

function PEL:RoleText()
  local o, m = self:IsOfficer(), self:IsMasterLooter()
  if o and m then return "Officer · Master looter" end
  if o then return "Officer" end
  if m then return "Master looter" end
  return "Raider"
end

-- Clear any test role override when joining a group/raid (or an officer
-- override that was persisted across a reload into a group).
local wasGrouped = false
function PEL:CheckGroupOverride(onJoinOnly)
  local grouped = (IsInGroup and IsInGroup()) and true or false
  local joined = grouped and not wasGrouped
  wasGrouped = grouped
  if not (self.db and self.db.roleOverride) then return false end
  if joined or (not onJoinOnly and grouped and self.db.roleOverride == "officer") then
    self.db.roleOverride = nil
    self:Print("Joined a group: cleared test role override.")
    self:Fire("ROLE")
    return true
  end
  return false
end

----------------------------------------------------------------------
-- Events and slash command
----------------------------------------------------------------------
local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("GROUP_ROSTER_UPDATE")
frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
frame:SetScript("OnEvent", function(_, event, arg1)
  if event == "ADDON_LOADED" and arg1 == ADDON then
    PEL:Init()
  elseif event == "PLAYER_LOGIN" then
    PEL:CheckGroupOverride(false)
    PEL:Print("loaded. Type /pxl to open.")
    -- wins and plus ones start over each raid week (checked now and every minute)
    if PEL.Awards and PEL.Awards.RollWeek then
      PEL.Awards.RollWeek()
      if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(60, function() PEL.Awards.RollWeek() end) end
    end
    -- after an update: what changed (once per new version)
    if PEL.UI and PEL.UI.CheckNews then pcall(PEL.UI.CheckNews) end
  elseif event == "PLAYER_ENTERING_WORLD" then
    if PEL.db then PEL:CheckGroupOverride(false) end
  elseif event == "GROUP_ROSTER_UPDATE" then
    if PEL.db then PEL:CheckGroupOverride(true) end
  elseif event == "GET_ITEM_INFO_RECEIVED" then
    PEL:Fire("ITEMINFO")
  end
end)

-- Prio on or off (master looter). Off: every reserve counts, no prio stages; the lists stay saved.
function PEL:SetPrioEnabled(on)
  if not self:CanEditRules() then self:Print("Only the master looter can turn prio on or off.") return false end
  on = on and true or false
  local old = self.state.cfg.prioEnabled and true or false
  self.state.cfg.prioEnabled = on
  if old ~= on then self:Audit("prio_enabled", { from = old, to = on }) end
  self:Print(on and "Prio is on: reserves count only for players in prio, and prio stages are back."
                 or "Prio is off: every reserve counts and there are no prio stages. Your prio lists are kept.")
  self:Fire("DATA")
  return true
end
-- "Form Issues Beast Mastery" -> "Form Issues", "Beast Mastery": the longest start that is a known player.
function PEL:SplitPlayerArg(text)
  local words = {}
  for w in (text or ""):gmatch("%S+") do words[#words + 1] = w end
  for i = #words - 1, 1, -1 do
    local name = table.concat(words, " ", 1, i)
    if self.state.players[self:Canonical(name)] then return name, table.concat(words, " ", i + 1) end
  end
  if #words >= 2 then return words[1], table.concat(words, " ", 2) end
end

function PEL:SetSpec(name, spec)
  if not (self.Awards and self.Awards.canEdit and self.Awards.canEdit()) then
    self:Print("Only the master looter, or an officer outside a group, can change specs.")
    return false
  end
  local canon = self:Canonical(name)
  local pl = self.state.players[canon]
  if not pl then self:Print(name .. " is not on the roster.") return false end
  local old = pl.spec
  pl.spec = (spec and spec ~= "" and spec:lower() ~= "none") and spec or nil
  self:Audit("spec", { player = canon, from = old, to = pl.spec })
  self:Fire("DATA")
  return true
end
function PEL:SetClass(name, class)
  if not (self.Awards and self.Awards.canEdit and self.Awards.canEdit()) then
    self:Print("Only the master looter, or an officer outside a group, can change classes.")
    return false
  end
  local canon = self:Canonical(name)
  local pl = self.state.players[canon]
  if not pl then self:Print(name .. " is not on the roster.") return false end
  local old = pl.class
  pl.class = (class or ""):upper()
  self:Audit("class", { player = canon, from = old, to = pl.class })
  self:Fire("DATA")
  return true
end

-- /pxl commands. Almost everything lives in the window; these are the few
-- jobs it can't do. A removed command says where its job went.
local SECTION_ALIASES = {
  roll = "roll", reserves = "reserves", sr = "reserves", loot = "dist", dist = "dist", distribution = "dist",
  trades = "trades", bags = "bags", timers = "bags", autoloot = "auto", auto = "auto", settings = "prefs", prefs = "prefs",
}
local MOVED = {
  award = "Distribution > All awards", void = "Distribution > All awards",
  plus = "Distribution > Plus ones", reset = "Distribution > Plus ones",
  live = "Distribution > Export & Sync",
  import = "Reserves > Import", roster = "Reserves > Roster",
  prio = "Settings > Roll > Use prio", bis = "the Prio section (shown while prio is on)",
  scale = "the grip in the corner of each window",
  who = "the role badge at the top of the window",
}
local REMOVED = {
  rank = "Loot ranks were removed: everyone rolls the same.", ranks = "Loot ranks were removed: everyone rolls the same.",
  spec = "Specs only mattered for BiS prio, which is off.", gear = "That debugging command was removed.",
}
local HELP = {
  "/pxl   open or close the window (/pel, /pl, /420 and /dn work too)",
  "/pxl roll || reserves || loot || trades || timers || autoloot || settings   open that section in its own window",
  "/pxl class <player> <class>   officers: fix a player's class",
  "/pxl missing   post in raid who hasn't reserved yet",
  "/pxl export   copy wins, reserve weeks and roster for the website (officers)",
  "/pxl minimap   hide or show the minimap button",
  "/pxl popup   show the current roll's window again after it closed",
  "/pxl autoroll   your auto roll list",
  "/pxl news   what changed in the latest updates",
  "/pxl version   show your version (officers in a group: check raid versions)",
  "/pxl trade [player]   open a trade with your target or a player",
}
PEL.SLASH_HELP = HELP

SLASH_PINEAPPLELOOT1 = "/pxl"
SLASH_PINEAPPLELOOT2 = "/pl"
SLASH_PINEAPPLELOOT3 = "/pel"
SLASH_PINEAPPLELOOT4 = "/420"
SLASH_PINEAPPLELOOT5 = "/dn"
SlashCmdList["PINEAPPLELOOT"] = function(msg)
  local cmd, rest = (msg or ""):match("^(%S*)%s*(.-)$")
  cmd = cmd:lower()
  if not PEL.db then PEL:Print("not ready yet") return end
  if cmd == "" then
    PEL.UI:Toggle()
  elseif SECTION_ALIASES[cmd] then
    PEL.UI:Detach(SECTION_ALIASES[cmd])
  elseif cmd == "class" then
    local who, cl = rest:match("^(.-)%s+(%S+)$")
    if who then PEL:SetClass(who, cl) else PEL:Print("/pxl class <player> <class>   e.g. /pxl class Seebo shaman") end
  elseif cmd == "minimap" then
    PEL.MinimapButton.toggle()
  elseif cmd == "export" or cmd == "sync" then
    PEL.UI:OpenExport()
  elseif cmd == "popup" then
    PEL.Popup:Reopen()
  elseif cmd == "autoroll" then
    PEL.UI:Detach("prefs", "Auto roll")
  elseif cmd == "news" or cmd == "whatsnew" then
    if not (PEL.UI and PEL.UI:ShowNews(true)) then PEL:Print("No update notes found.") end
  elseif cmd == "version" or cmd == "ver" or cmd == "versions" then
    if PEL.Version then
      local ok, mode = PEL.Version:Check()
      if ok and mode ~= "solo" and PEL.UI and PEL.UI.Open then PEL.UI:Open("dist", "Versions") end
    else
      PEL:Print("Pineapple Express Loot v" .. tostring(PEL:GetVersion()) .. ".")
    end
  elseif cmd == "missing" then
    PEL.Announce.postMissing()
  elseif cmd == "trade" then
    -- /pxl trade                  trade with your target
    -- /pxl trade <name> [itemId]  names may contain spaces; an item id is placed in the window
    local who, id = rest:match("^(.-)%s+(%d+)$")
    if not who then who, id = rest, "" end
    who = who:gsub("^%s+", ""):gsub("%s+$", "")
    if who == "" and UnitExists and UnitExists("target") and UnitIsPlayer("target") then who = UnitName("target") end
    if who == "" then
      PEL:Print("/pxl trade [player]   target a player or give a name")
    else
      if id ~= "" then PEL.Trade:Queue(PEL:Canonical(who), tonumber(id)) end
      PEL.Trade:Start(PEL:Canonical(who))
    end
  elseif cmd == "test" then
    -- for testing only, not in the help: /pxl test role officer|raider|auto, /pxl test toast [itemId]
    local sub, val = rest:match("^(%S*)%s*(.-)$")
    sub, val = sub:lower(), val:lower()
    if sub == "role" then
      local grouped = IsInGroup and IsInGroup()
      if val == "officer" and grouped then
        PEL:Print("Cannot use officer test override while in a group.")
        return
      elseif val == "raider" and grouped and not (PEL:RealOfficer() or PEL:RealMasterLooter()) then
        PEL:Print("You are already a raider.")
        return
      end
      PEL.db.roleOverride = (val == "officer" or val == "raider") and val or nil
      PEL:Print("role is now", PEL:RoleText(), PEL.db.roleOverride and "(test override; /pxl test role auto to clear)" or "")
      PEL:Fire("ROLE")
    elseif sub == "toast" then
      local ok = PEL.Roll.toast(tonumber(val) or 278936, nil, true)
      PEL:Print("Loot toast " .. (ok and "sent" or "did not show") .. ": " .. tostring(PEL.Roll.toastResult))
    else
      PEL:Print("/pxl test role officer||raider||auto   /pxl test toast [itemId]")
    end
  elseif MOVED[cmd] then
    PEL:Print("That's in the window now: " .. MOVED[cmd] .. ".")
  elseif REMOVED[cmd] then
    PEL:Print(REMOVED[cmd])
  else
    for _, line in ipairs(HELP) do PEL:Print(line) end
  end
end
