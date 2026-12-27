local screen = arg[1] or "reserves/By player"
local sim = dofile("sim.lua")
sim.install()
local base = os.getenv("PEL_ADDON") or "../addon/PineappleExpressLoot/"
_G.PEL_TEST = {}
function UnitName() return "Form" end
local TOC_VERSION = "1.0.8"
do -- the real TOC version
  local f = io.open((os.getenv("PEL_ADDON") or "../addon/PineappleExpressLoot/") .. "PineappleExpressLoot.toc", "rb")
  if f then TOC_VERSION = f:read("*a"):match("## Version:%s*(%S+)") or TOC_VERSION f:close() end
end
function GetAddOnMetadata(_, k) if k == "Version" then return TOC_VERSION end end
function UnitClass() return "Druid", "DRUID" end
function IsInGuild() return false end
function IsInRaid() return false end
function GetNumGroupMembers() return 0 end
SlashCmdList = {}
RAID_CLASS_COLORS = { DRUID = {r=1,g=0.49,b=0.04}, MAGE={r=.25,g=.78,b=.92}, WARRIOR={r=.78,g=.61,b=.43}, PALADIN={r=.96,g=.55,b=.73}, HUNTER={r=.67,g=.83,b=.45}, ROGUE={r=1,g=.96,b=.41}, PRIEST={r=1,g=1,b=1}, SHAMAN={r=0,g=.44,b=.87}, WARLOCK={r=.53,g=.53,b=.93} }
_G.date = os.date; _G.time = os.time
local realprint = print
print = function(...) io.stderr:write(table.concat({...}, " "), "\n") end
for _, f in ipairs({"Libs/LibStub/LibStub.lua","Libs/LibDeflate/LibDeflate.lua","Libs/LibSerialize/LibSerialize.lua","Rules.lua","Util.lua","Core.lua","Trade.lua","Awards.lua","Gear.lua","Prio.lua","Bis.lua","BisSims.lua","Announce.lua","Roll.lua","MyRolls.lua","Gargul.lua","TradeChat.lua","Drops.lua","Bags.lua","Sync.lua","Live.lua","Version.lua","Softres.lua","Keys.lua","Profiles.lua","News.lua"}) do
  local fn, err = loadfile(base .. f)
  if not fn then realprint("LOAD FAIL", f, err) os.exit(1) end
  local ok, e = pcall(fn)
  if not ok then realprint("RUN FAIL", f, e) os.exit(1) end
end
local PEL = _G.PEL_TEST
PEL:Init()
local roster = { {"Form Issues","DRUID","TSUNAMI"}, {"Kalaena","MAGE","HAWAIIAN"}, {"Zoid","ROGUE","TSUNAMI"}, {"Tempo","HUNTER","DABBER"}, {"Siid","PRIEST","STONER"}, {"Seebo","WARRIOR","HAWAIIAN"}, {"Moonie","DRUID","TSUNAMI"}, {"Rhea","PALADIN","DABBER"}, {"Gorn","SHAMAN","TSUNAMI"} }
local IDS = { 9001, 9002, 9003, 9004, 9005 }
local res = {
  ["Form Issues"] = { 9001, 9005 }, Kalaena = { 9001, 9003 }, Zoid = { 9002, 9004 }, Tempo = { 9001 }, Siid = { 9003 }, Seebo = { 9003, 9005 },
}
local wkIds = { "2026-11-23", "2026-11-30", "2026-12-07", "2026-12-14" }
for _, r in ipairs(roster) do
  PEL.Rules.addPlayer(PEL.state, r[1], { class = r[2], rank = r[3] })
end
for wi, wk in ipairs(wkIds) do
  local t = {}
  for n, items in pairs(res) do
    if wi > (({["Form Issues"]=1, Kalaena=2, Zoid=0, Tempo=3, Siid=2, Seebo=1})[n] or 0) then t[n] = items end
  end
  PEL.Rules.lockWeek(PEL.state, wk, t)
end
PEL:Fire("DATA")
-- fake item cache
local NAMES = { "Riptide Pendant", "Chillhowl's Dominion", "Beads of Ogre Might", "Gravebloom Cloak", "Ashfang Mantle", "Hollow Oath Ring", "Stormbound Greaves", "Cinder Wraps" }
local idl = IDS
local info = {}
local NM = { [9001]="Riptide Pendant", [9002]="Chillhowl's Dominion", [9003]="Amethrax's Coil", [9004]="Twin Fang Mantle", [9005]="Well of Sorrow Band" }
for k, id in ipairs(idl) do info[id] = { name = NM[id], q = 4 } end
function GetItemInfo(x)
  local id = tonumber(x) or tonumber(tostring(x):match("item:(%d+)"))
  local d = info[id]
  if not d then return nil end
  return d.name, "|cffa335ee|Hitem:"..id.."::::::::|h["..d.name.."]|h|r", d.q, 60, 0, "Armor", "Leather", 1, "INVTYPE_NECK", "Interface\\Icons\\x"
end
function GetItemInfoInstant(id) local d = info[tonumber(id)] if d then return id, "Armor", "Leather", "INVTYPE_NECK", "icon" end end
-- awards
local some = {}
for _, r in ipairs(roster) do some[#some+1] = r[1] end
for k = 1, 8 do
  local id = idl[(k % #idl) + 1]
  pcall(PEL.Awards.Add, PEL.Awards, some[k], id, ({"MS","OS","TM","RESERVE"})[(k % 4) + 1])
end
-- a few players with several wins, on different nights
for k, who in ipairs({ "Kalaena", "Kalaena", "Kalaena", "Kalaena", "Zoid", "Zoid", "Seebo" }) do
  local e = PEL.Awards:Add(who, idl[(k % #idl) + 1], ({ "MS", "OS", "RESERVE", "TM" })[(k % 4) + 1])
  if e then e.t = time() - k * 7 * 86400 end
end
PEL.db.roleOverride = "officer"
dofile(base .. "UI/Window.lua")
if screen:match("^popup") then dofile(base .. "UI/Popup.lua") end
PEL.db.roleOverride = "officer"
INVTYPE_NECK = "Neck"
-- any screen + "@list:key" or "@list:-key": opened with that list sorted (- = descending)
do
  local plain, list, neg, key = screen:match("^(.-)@(%w+):(%-?)(%w+)$")
  if plain then
    screen = plain
    PEL.db.ui = PEL.db.ui or {}
    PEL.db.ui.sort = { [list] = { key = key, desc = neg == "-" } }
  end
end
local sec, tab = screen:match("^(.-)/(.+)$")
if sec == "syncml" then
  IsInGroup = function() return true end
  IsInRaid = function() return true end
  GetLootMethod = function() return "master", 0, 1 end
  PEL.Live.status.sent = time() - 120
  sec, tab = "dist", "Sync"
elseif sec == "syncpending" then
  PEL.Live.pending = { doc = PEL.Sync.snapshot(), from = "Form Issues", at = time() - 60 }
  sec, tab = "dist", "Sync"
elseif sec == "raider" then
  sec, tab = "reserves", "By player"
elseif sec == "raiderdist" then
  sec, tab = "dist", "All awards"
elseif sec == "raiderset" then
  sec, tab = "prefs", (tab ~= "x" and tab) or "Keybindings"
end
-- news/x: the What's New window after updating from 1.0.15
if sec == "news" then
  PEL.db.newsSeen = "1.0.15"
  PEL.UI:ShowNews()
  sec = nil
end
-- minimenu/x: the minimap button's menu (master looter, 3 items still to roll).
-- The badge itself is a texture the sim can't draw; the mockup pastes it on.
if sec == "minimenu" then
  _G.Minimap = CreateFrame("Frame", "Minimap", UIParent)
  Minimap:SetSize(140, 140)
  Minimap:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 760, -120)
  local mm = Minimap:CreateTexture(nil, "BACKGROUND")
  mm:SetAllPoints() mm:SetColorTexture(0.29, 0.38, 0.23, 1)
  dofile(base .. "UI/Minimap.lua")
  PEL.Bags.split = function() return { {}, {}, {} }, {} end
  PEL.MinimapButton.build()
  PEL.MinimapButton.updateCount()
  PEL.MinimapButton.openMenu()
  sec = nil
end
-- rollbtn/x: Settings > Roll with BiS and one custom button added
if sec == "rollbtn" or sec == "rollbtnoff" then
  PEL.Rules.addButton(PEL.state.cfg, "BIS")
  -- my own set has one more button than the master looter's set in use
  local mine = PEL.Rules.mine(PEL.db.settings, PEL.state.cfg)
  PEL.Rules.addButton(mine)
  sec, tab = "prefs", "Roll"
end
-- prefs/General: the minimap module loaded so its toggle reads the real state
if sec == "prefs" and tab == "General" then
  _G.Minimap = CreateFrame("Frame", "Minimap", UIParent)
  Minimap:SetSize(140, 140)
  dofile(base .. "UI/Minimap.lua")
  PEL.MinimapButton.build()
end
-- autoroll/x: a filled auto roll list. popup/small: the popup without the live rolls
if sec == "autoroll" then
  PEL.db.settings.autoRolls = {}
  for i, a in ipairs({ "PASS", "ASK", "TM", "OS", "MS", "RES" }) do if idl[i] then PEL.MyRolls.add(idl[i], a) end end
  PEL.db.settings.prefs.autoRoll = true
  sec, tab = "prefs", "Auto roll"
end
if screen == "popup/small" then PEL.db.settings.prefs.showRolls = false end
-- rosteredit/x: Reserves > Roster with the edit card open on one player
if sec == "rosteredit" then
  PEL.UI.pendingRosterEdit = "Kalaena"
  sec, tab = "reserves", "Roster"
end
if sec == "profimport" then PEL.UI.startProfileMode = "import" sec, tab = "prefs", "Profiles" end
if screen:match("^popup") then
  local id = idl[1]
  local G = PEL.Gear
  local gear = { Kalaena = 9003, Seebo = 9004, Gorn = 9005, Rhea = 9002 }
  for n, gid in pairs(gear) do G.save(n, { [2] = gid }) end
  G.save("Tempo", { [2] = 0 })
  GetInventoryItemID = function(u, slot) if slot == 2 then return 9002 end end
  GetNumGroupMembers = function() return 12 end
  IsInRaid = function() return true end
  local grp = { "Form Issues", "Kalaena", "Seebo", "Tempo", "Gorn", "Rhea", "Siid", "Moonie", "Zoid", "Rhea Alt", "Pip Pineapple", "Mochi Pup" }
  UnitName = function(u) local i = u and tonumber(u:match("raid(%d+)")) if i then return grp[i] end return "Form" end
  PEL.state.wins.Gorn = PEL.state.wins.Gorn or {}
  PEL.state.wins.Gorn.msArmor = 1
  local live = screen ~= "popup/empty"
  PEL.Roll.incoming = { id = 1, itemId = id, seconds = 30, startedAt = time() - 13, interest = {}, rolls = {},
                        chosen = (screen == "popup/raider") and nil or "RES" }
  if screen == "popup/cant" then
    -- a mage looking at a leather item: only Pass works
    UnitName = function(u) local i = u and tonumber(u:match("raid(%d+)")) if i then return grp[i] end return "Kalaena" end
    UnitClass = function() return "Mage", "MAGE" end
    PEL.Roll.incoming.chosen = nil
  end
  if screen == "popup/raider" then UnitName = function(u) local i = u and tonumber(u:match("raid(%d+)")) if i then return grp[i] end return "Seebo" end PEL.Roll.incoming.chosen = nil end
  if screen == "popup/two" then PEL.Roll.incoming.count = 2 end
  -- passed first, no roll yet: every other choice is still open
  if screen == "popup/passed" then PEL.Roll.incoming.chosen = "PASS" end
  -- BiS button added in Settings > Roll: the popup widens to fit
  if screen == "popup/bis" then PEL.Rules.addButton(PEL.state.cfg, "BIS") PEL.Roll.incoming.chosen = nil end
  if live then
    local I, Rr = PEL.Roll.incoming.interest, PEL.Roll.incoming.rolls
    I["Form Issues"] = "RES" Rr["Form Issues"] = { value = 131, min = 50, max = 150 }
    I.Kalaena = "RES" Rr.Kalaena = { value = 98, min = 20, max = 120 }
    I.Seebo = "MS" Rr.Seebo = { value = 77, min = 1, max = 100 }
    I.Tempo = "MS"
    I.Gorn = "MS" Rr.Gorn = { value = 92, min = 1, max = 100 }
    I.Rhea = "OS" Rr.Rhea = { value = 64, min = 1, max = 100 }
    I.Siid = "TM" Rr.Siid = { value = 41, min = 1, max = 100 }
    I.Moonie = "PASS" I.Zoid = "PASS"
    if screen == "popup/raider" then I.Seebo = nil Rr.Seebo = nil end
    if screen == "popup/tmog" then   -- three-digit transmog rolls, and a group that gives first names only
      for k in pairs(I) do I[k] = nil end for k in pairs(Rr) do Rr[k] = nil end
      PEL.Roll.incoming.chosen = "MS"
      grp = { "Form Issues", "Half", "Huhrok", "Deckard", "Uncle", "Muraki", "Oryhara", "Lemoni", "Zan Mongo", "Tempo" }
      GetNumGroupMembers = function() return #grp end
      I["Form Issues"] = "MS" Rr["Form Issues"] = { value = 99, min = 1, max = 100 }
      I["Half One"] = "OS" Rr["Half One"] = { value = 50, min = 1, max = 69 }
      I["Huhrok Blankstare"] = "OS" Rr["Huhrok Blankstare"] = { value = 29, min = 1, max = 69 }
      I["Deckard Paine"] = "TM" Rr["Deckard Paine"] = { value = 316, min = 69, max = 420 }
      I["Uncle Saki"] = "TM" Rr["Uncle Saki"] = { value = 113, min = 69, max = 420 }
      I.Tempo = "TM"
      I["Muraki Din"] = "PASS" I["Oryhara Druid"] = "PASS"
    end
    if screen == "popup/passed" then I["Form Issues"] = "PASS" Rr["Form Issues"] = nil end
    if screen == "popup/bis" then
      I["Form Issues"] = nil Rr["Form Issues"] = nil
      I.Tempo = "BIS" Rr.Tempo = { value = 88, min = 1, max = 97 }
      I.Gorn = "BIS" Rr.Gorn = { value = 92, min = 1, max = 97 }
      Rr.Rhea = { value = 64, min = 1, max = 99 } Rr.Siid = { value = 41, min = 1, max = 98 }
    end
  end
  if screen == "popup/gargul" or screen == "popup/gargulnew" then   -- a pug whose master looter runs Gargul
    local id = PEL.Roll.incoming.itemId
    PEL.Roll.incoming = nil
    PEL.Gargul.start({ item = "item:" .. id, time = 30, note = "MS over OS", SupportedRolls = { { "MS", 1, 100, 2 }, { "OS", 1, 99, 3 }, { "TMog", 1, 98, 4 } } }, "Pug Leader")
    PEL.Gargul.reserves = { [id] = { "Kalaena", "Zoid" } }
    local inc = PEL.Roll.incoming
    if screen == "popup/gargul" then
      inc.rolls = { Kalaena = { value = 88, min = 1, max = 100 }, Seebo = { value = 41, min = 1, max = 100 }, ["Form Issues"] = { value = 97, min = 1, max = 99 }, Rhea = { value = 12, min = 1, max = 99 } }
      inc.chosen, inc.rolled, inc.rolledKind = "OS", { 1, 99 }, "OS"
    end
  end
  PEL:Fire("ROLL_POPUP")
elseif sec == "ready" or sec == "rollfull" then
  -- 1.0.28: the item picked with Alt+Click, and a full roll with worn gear and who's left
  local grp = { "Form Issues", "Kalaena", "Seebo", "Tempo", "Gorn", "Rhea", "Siid", "Moonie", "Zoid", "Guy", "Pip", "Mochi", "Dabber", "Mossy", "Haze", "Ember" }
  GetNumGroupMembers = function() return #grp end
  IsInRaid = function() return true end IsInGroup = function() return true end
  GetLootMethod = function() return "master", 0, 1 end
  PEL.RealOfficer = function() return true end
  UnitName = function(u) local i = u and tonumber(tostring(u):match("raid(%d+)")) if i then return grp[i] end return "Form" end
  UnitIsConnected = function(u) return u ~= "raid16" end
  local id = idl[1]
  local link = "|cffa335ee|Hitem:"..id.."::::::::|h["..(NM[id] or "Item").."]|h|r"
  PEL.db.history = { { name = "Kalaena", item = id, t = time() - 8 * 86400, kind = "MS" }, { name = "Zoid", item = id, t = time() - 23 * 86400, kind = "RESERVE" }, { name = "Mossy", item = id, t = time() - 40 * 86400, kind = "OS" } }
  PEL.state.log = {}
  if sec == "ready" then
    PEL.Roll:Stage(link)
    if tab == "two" then PEL.Roll.staged.count = 2 end   -- the boss dropped two
    PEL.UI:OpenRoll()
    if tab == "menu" then local st = PEL.UI.rollStrip PEL.UI.openMenu(st, PEL.UI.playerOptions(), nil, function() end) end
  else
    PEL.Roll:Start(link)
    local s = PEL.Roll.session
    local W = { Kalaena = { 9003 }, Seebo = { 9004 }, Gorn = { 9005 }, Rhea = { 9002 }, Tempo = {} }
    for n, w in pairs(W) do s.worn[PEL.Util.key(n)] = w end
    for n, k in pairs({ Kalaena = "MS", Seebo = "MS", Tempo = "MS", Gorn = "MS", Rhea = "OS", Siid = "TM", Moonie = "PASS" }) do s.interest[n] = k end
    for n, v in pairs({ Kalaena = 88, Seebo = 77, Gorn = 92 }) do s.rolls[n] = { value = v, min = 1, max = 100 } end
    s.rolls.Rhea = { value = 64, min = 1, max = 69 } s.rolls.Siid = { value = 241, min = 69, max = 420 }
    PEL.Bags.settings().autoDisenchanter = "Guy"
    if tab == "next" then PEL.Roll:Stage("|cffa335ee|Hitem:"..idl[2].."::::::::|h["..(NM[idl[2]] or "Item").."]|h|r") end
    if tab == "mine" then   -- the master looter wins his own roll
      s.interest["Form Issues"] = "MS" s.rolls["Form Issues"] = { value = 99, min = 1, max = 100 }
      PEL.Roll:Stop()
    end
    if tab == "plus" then   -- three people with a +1: a win, two wins (one by hand), an off spec win
      local wk = PEL.state.winsWeek
      local function won(n, it, kind, ago) PEL.state.wins[n] = { msArmor = 0, msWeapon = 0, reserve = 0, os = 0, tm = 0 }
        PEL.Awards:Add(n, it, kind, "armor", nil, { t = time() - ago, winsWeek = wk }) end
      won("Kalaena", 9004, "MS", 3600) won("Tempo", 9005, "MS", 5400) won("Rhea", 9002, "OS", 7200)
      PEL.state.wins.Tempo.msArmor = 2
      s.interest.Kalaena = "MS" s.rolls.Tempo = { value = 41, min = 1, max = 100 }
    end
    -- two copies: two / twowon (first handed out)
    if tab:match("^two") then PEL.Roll:SetCount(2) end
    if tab == "twowon" then PEL.Trade.Award = function() end PEL.Roll:Stop() PEL.Roll:Award() end
    PEL.UI:OpenRoll()
    if tab == "page" then
      s.interest["Form Issues"] = "MS" s.rolls["Form Issues"] = { value = 99, min = 1, max = 100 }
      PEL.Roll:Stop() PEL.UI.rollStrip:Hide() PEL.UI:Select("roll", "Roll order")
    end
  end
elseif sec == "recover" or sec == "versions" then
  -- 1.0.29: live sync paused after a crash; a finished raid version check
  IsInGroup = function() return true end
  PEL.RealMasterLooter = function() return true end
  PEL.RealOfficer = function() return true end
  if sec == "recover" then
    PEL.Live.staleHold = { peer = "Kalaena", peerInfo = { rev = 214, logCount = 96 }, mine = { rev = 180, logCount = 71 }, at = time() }
    PEL.UI:Open("dist", "Sync")
  else
    PEL.version = "1.0.30"
    local ro, re = {}, {}
    for i, r in ipairs(roster) do
      ro[i] = { name = r[1], class = PEL.state.players[r[1]] and PEL.state.players[r[1]].class, online = i ~= 5 }
      if i ~= 3 and i ~= 5 then re[PEL.Util.fullKey(r[1])] = { name = r[1], version = (i == 2 or i == 7) and "1.0.27" or "1.0.30" } end
    end
    PEL.Version.last = { id = "1", by = "Form Issues", startedAt = time(), done = true, roster = ro, responses = re }
    PEL.UI:Open("dist", "Versions")
  end
elseif sec == "timers" then
  local function it(i, left) local id = idl[(i - 1) % #idl + 1] return { itemId = id, link = "|cffa335ee|Hitem:" .. id .. "::::::::|h[" .. (NM[id] or "Item") .. "]|h|r", left = left } end
  PEL.state.log = {}
  PEL.Awards:Add("Zoid", idl[2], "MS") PEL.Awards:Add("Seebo", idl[3], "MS")
  local many = {}
  for i = 1, 17 do many[i] = it(i, 14000 - i * 760) end
  PEL.Bags.split = function() local w = {} for i, e in ipairs(PEL.Awards:Entries()) do w[i] = { it = it(i, 9000), award = e } end return many, w end
  if tab == "big" then PEL.db.ui.bagsSize = { w = 470, h = 330 } end
  PEL.UI:SetBagsOpen(true)
elseif sec == "rollsession" or sec == "rollpop" then
  local link = "|cffa335ee|Hitem:"..idl[1].."::::::::|h[Riptide Pendant]|h|r"
  PEL.Roll:Start(link)
  local s = PEL.Roll.session
  local names = some
  for k = 1, 6 do s.interest[names[k]] = ({"MS","MS","OS","MS","TM","OS"})[k] end
  for k = 1, 5 do s.rolls[names[k]] = { value = 40 + k * 13 + (k==1 and 40 or 0), min = (k==1 and 50) or (k==2 and 20) or 1, max = (k==1 and 150) or (k==2 and 120) or 100 } end
  PEL.Bags.settings().autoDisenchanter = "Guy"
  if sec == "rollpop" then PEL.UI:Detach("roll", "Roll order") else PEL.UI:Open("roll", "Roll order") end
elseif sec == "bagpop" then
  -- the Bags pop-out: four items with trade timers, one already awarded
  local function it(id, left) return { itemId = id, link = "|cffa335ee|Hitem:" .. id .. "::::::::|h[" .. NM[id] .. "]|h|r", left = left } end
  PEL.Bags.Scan = function() return { it(9001, 7020), it(9002, 3300), it(9003, 640), it(9004, 5100) } end
  PEL.state.log = {}
  PEL.Awards:Add("Zoid", 9004, "MS")
  PEL.UI:Detach("bags")
elseif sec == "rollhist" or sec == "tradechain" then
  -- one roll run to the end and awarded, so the history has something to show
  local link = "|cff0070dd|Hitem:"..idl[1].."::::::::|h[" .. (NM[idl[1]] or "Item") .. "]|h|r"
  PEL.Roll:Start(link)
  local s = PEL.Roll.session
  local names = some
  for k = 1, 6 do s.interest[names[k]] = ({"MS","MS","OS","MS","TM","PASS"})[k] end
  for k = 1, 5 do s.rolls[names[k]] = { value = 30 + k * 11, min = 1, max = 100 } end
  local _, entry = PEL.Roll:Award()
  PEL.Roll.session = nil
  if sec == "tradechain" then
    local w = entry.name
    local now = time()
    PEL.state.trades = { { t = now + 30, from = PEL:Me(), to = w, itemId = entry.item },
                         { t = now + 120, from = w, to = names[6], itemId = entry.item, reported = true } }
    entry.given = "trade"
    PEL.UI:Open("trades", "Tonight")
  else
    PEL.UI:Open("dist", "Roll history")
  end
elseif sec == "drops" then
  -- Raid Drops with a few bosses down: some given out, some waiting
  local t, D = time(), {}
  local function d(boss, k, ago) local n = #D + 1 D[n] = { id = n, uid = "u" .. n, item = idl[(k - 1) % #idl + 1], t = t - ago, day = os.date("%Y-%m-%d"), zone = "Molten Core", lockout = "481920", boss = boss, qty = 1, q = 4 } end
  PEL.state.log = {}
  d("Lucifron", 1, 5400) d("Lucifron", 2, 5400) d("Magmadar", 3, 3600) d("Magmadar", 4, 3600) d("Gehennas", 5, 240) d("Gehennas", 6, 240)
  local e = PEL.Awards:Add("Zoid", D[1].item, "MS") if e then e.t = t - 5000 end
  PEL.state.drops, PEL.state.nextDropId = D, #D
  local items = {}
  for _, i in ipairs({ 2, 3, 4 }) do items[#items + 1] = { itemId = D[i].item, expires = D[i].t + 7200 + 3600 } end
  PEL.state.held = { by = "Form", items = items }
  PEL.state.active[PEL:Me()] = { [D[5].item] = true }
  PEL.state.weeks[PEL:Me()] = { [D[5].item] = 3 }
  PEL.UI:Open("drops", tab)
elseif sec == "rollidle" then
  -- the Roll pop-out with no roll running
  PEL.UI:Detach("roll", "Roll order")
elseif sec == "awardedit" then
  -- All awards with the edit card open and its Type dropdown open
  local drops = {}
  local orig = PEL.UI.dropArrow
  PEL.UI.dropArrow = function(b) drops[#drops + 1] = b return orig(b) end
  PEL.UI:Open("dist", "All awards")
  PEL.UI.pendingEdit = PEL.Awards:Entries()[1]
  PEL:Fire("DATA")
  pcall(function() PEL.UI:RefreshAll() end)
  local dd = drops[#drops]
  if dd then dd:GetScript("OnClick")(dd) end
  PEL.UI.dropArrow = orig
elseif sec == "autodrop" then
  -- Auto-loot rules with the quality dropdown open
  local drops = {}
  local orig = PEL.UI.dropArrow
  PEL.UI.dropArrow = function(b) drops[#drops + 1] = b return orig(b) end
  PEL.Bags:AddRule({ op = ">=", quality = 2, target = "@DE" })
  PEL.Bags:AddRule({ op = "=", quality = 0, target = "@ML" })
  PEL.UI:Open("auto", "Rules")
  PEL:Fire("DATA")
  pcall(function() PEL.UI:RefreshAll() end)
  local dd = drops[2]
  if dd then dd:GetScript("OnClick")(dd) end
  PEL.UI.dropArrow = orig
elseif sec then
  PEL.UI:Open(sec, tab)
end
if screen:match("^raider") then PEL.db.roleOverride = "raider" end
-- syncoff/x: Sync as an officer who isn't master looter in a group (export only); syncoffsolo/x: outside a group
-- mloff/x: Settings > Master looter as an officer who isn't master looter (locked)
if screen:match("^syncoff") or screen:match("^mloff") then
  PEL.IsMasterLooter = function() return false end
  PEL.RealMasterLooter = function() return false end
  if screen:match("^syncoff") then
    local solo = screen:match("^syncoffsolo") and true or false
    _G.IsInGroup = function() return not solo end
    PEL.db.roleOverride = nil
    PEL.IsOfficer = function() return true end
  end
  if screen:match("^syncoff") then PEL.UI:Select("dist") PEL.UI.views.dist.tab = "Sync"
  else PEL.UI:Select("prefs") PEL.UI.views.prefs.tab = "Master looter" end
end
-- rollbtnoff/x: Settings > Roll as an officer who isn't master looter
if screen:match("^rollbtnoff") then PEL.IsMasterLooter = function() return false end PEL.RealMasterLooter = function() return false end end
PEL:Fire("DATA")
pcall(function() PEL.UI:RefreshAll() end)
sim.dump("/tmp/scr.json")
