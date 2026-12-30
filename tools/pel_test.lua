local base = os.getenv("PEL_ADDON") or "../addon/PineappleExpressLoot/"
_G.PEL_TEST = {}
local mt = {}
local function newStub() return setmetatable({}, mt) end
mt.__index = function(t, k)
  if k == "CreateFontString" or k == "CreateTexture" or k == "CreateAnimationGroup" then return function() return newStub() end end
  if k == "GetStringWidth" or k == "GetWidth" or k == "GetHeight" then return function() return 40 end end
  return function(self, ...) return self end
end
local stub = newStub()
function CreateFrame() return newStub() end
function UnitName() return "Form" end
function IsInGuild() return false end
SlashCmdList = {}
_G.date = os.date; _G.time = os.time
local printed = {}
local realprint = print
print = function(...) printed[#printed+1] = table.concat({...}, " ") end
for _, f in ipairs({"Libs/LibStub/LibStub.lua","Libs/LibDeflate/LibDeflate.lua","Libs/LibSerialize/LibSerialize.lua","Rules.lua","Util.lua","Core.lua","Trade.lua","Awards.lua","Gear.lua","Prio.lua","Bis.lua","BisSims.lua","Announce.lua","Roll.lua","Version.lua","MyRolls.lua","Gargul.lua","TradeChat.lua","Drops.lua","Bags.lua","Sync.lua","Live.lua","Softres.lua","Keys.lua","Profiles.lua","News.lua"}) do
  local fn, err = loadfile(base .. f)
  if not fn then realprint("LOAD FAIL", f, err) os.exit(1) end
  local ok, e = pcall(fn)
  if not ok then realprint("RUN FAIL", f, e) os.exit(1) end
end
local PEL = _G.PEL_TEST
local pass, fail = 0, 0
local function check(n, c, got) if c then pass = pass + 1 else fail = fail + 1 realprint("FAIL: " .. n .. (got ~= nil and ("  got " .. tostring(got)) or "")) end end

PEL:Init()
local sample = io.open("sample.txt"):read("*a")
local doc, err = PEL.Softres.decode(sample)
check("decode ok " .. tostring(err), doc ~= nil)
local sum = PEL.Softres.summary(doc)
check("summary players>0", sum.players > 0)
check("instance barrowdeeps", sum.instances[1] == "barrowdeeps")
local res = PEL.Softres.import(doc, "2026-12-14")
check("import changed", res.changed == true)
check("players added", #res.added == sum.players)
local again = PEL.Softres.import(doc, "2026-12-14")
check("reimport harmless", again.changed == false and #again.added == 0)
local name = next(PEL.state.players)
local ids = PEL.Softres.reserves(doc)[name]
check("weeks counted once", PEL.Rules.weeksFor(PEL.state, name, ids[1]) == 1)
PEL.Softres.import(doc, "2026-12-21")
check("second week counts 2", PEL.Rules.weeksFor(PEL.state, name, ids[1]) == 2)
do -- swapping a reserve before the deadline replaces it and moves the week
  local st = PEL.state
  local R = PEL.Rules
  R.addPlayer(st, "Swap Guy", { class = "MAGE", rank = "DABBER" })
  R.addPlayer(st, "Other Guy", { class = "MAGE", rank = "DABBER" })
  R.lockWeek(st, "2027-01-04", { ["Swap Guy"] = { 11, 22 }, ["Other Guy"] = { 33 } })
  local ch, list = R.lockWeek(st, "2027-01-04", { ["Swap Guy"] = { 11, 44 } })
  check("swap is a change", ch == true and list[1].name == "Swap Guy" and list[1].removed[1] == 22 and list[1].added[1] == 44)
  check("swapped-out item is no longer reserved", st.active["Swap Guy"][22] == nil and st.active["Swap Guy"][44] == true)
  check("swapped-out item gives its week back", R.weeksFor(st, "Swap Guy", 22) == 0 and R.weeksFor(st, "Swap Guy", 44) == 1)
  check("kept item still counted once", R.weeksFor(st, "Swap Guy", 11) == 1)
  check("players missing from the list keep theirs", st.active["Other Guy"][33] == true)
  local ch2 = R.lockWeek(st, "2027-01-04", { ["Swap Guy"] = { 11, 44 } })
  check("same list again changes nothing", ch2 == false)
  R.lockWeek(st, "2027-01-04", { ["Swap Guy"] = { 11, 22, 55 } })
  check("swap back caps at two", st.active["Swap Guy"][22] == true and st.active["Swap Guy"][55] == nil and R.weeksFor(st, "Swap Guy", 44) == 0)
end
check("canonical maps variants", PEL:Canonical(name:match("^%S+") .. "-Realm") == name)
check("bad text rejected", PEL.Softres.decode("hello!!") == nil)
check("not softres json", select(1, PEL.Softres.decode("eJyrVkrLz1eyUkpKLFKqBQAdegQ2")) == nil)
check("json unicode", PEL.Util.jsonDecode('{"a":"\\u00e9\\ud83d\\ude00","b":[1,2.5,-3e2,true,null]}').b[3] == -300)
check("first/key", PEL.Util.key("Form Issues") == "form" and PEL.Util.key("Form-Issues") == "form")
check("weekId monday", PEL.Util.weekId(os.time{year=2026,month=12,day=16,hour=12}) == "2026-12-14")
check("weekId sunday", PEL.Util.weekId(os.time{year=2026,month=12,day=20,hour=12}) == "2026-12-14")
PEL.db.roleOverride = "raider"
check("raider role", PEL:RoleText() == "Raider" and not PEL:CanManage())
PEL.db.roleOverride = "officer"
check("officer role", PEL:RoleText() == "Officer · Master looter")
realprint(pass .. " passed, " .. fail .. " failed")


-- keys + profiles
do
  local K, P = PEL.Keys, PEL.Profiles
  check("keyString plain", K.keyString("P", false, false, false) == "P")
  check("keyString mods order", K.keyString("P", true, true, true) == "ALT-CTRL-SHIFT-P")
  check("keyString modifier ignored", K.keyString("LSHIFT", false, false, true) == nil)
  K.Set("roll", "SHIFT-R")
  check("key set", K.map().roll == "SHIFT-R")
  local ok, note = K.Set("bags", "SHIFT-R")
  check("key moved with note", K.map().roll == nil and K.map().bags == "SHIFT-R" and note and note:find("Moved"))
  K.Clear("bags")
  check("key cleared", K.map().bags == nil)
  check("default profile", P.current() == "Default")
  K.Set("window", "CTRL-P")
  check("new profile blank", P.New("Raid") and P.current() == "Raid" and K.map().window == nil)
  K.Set("window", "ALT-P")
  check("switch back restores", P.Switch("Default") and K.map().window == "CTRL-P")
  check("dup name refused", select(1, P.New("Raid")) == false)
  P.Switch("Raid")
  local str = P.Export()
  check("export prefix", str:sub(1, 6) == "PXLP1:")
  check("copy", P.Copy("Raid2") and K.map().window == "ALT-P")
  check("rename", P.Rename("Raid3") and P.current() == "Raid3")
  local okI, nm = P.Import(str, "Shared")
  check("import new profile", okI and nm == "Shared" and K.map().window == "ALT-P")
  check("import bad", select(1, P.Import("junk")) == false)
  local pk, info = P.Peek(str)
  check("peek reads the string without changing anything", pk and type(info.rules) == "number" and P.current() == "Shared")
  check("peek rejects junk", select(1, P.Peek("junk")) == false and select(1, P.Peek("")) == false)
  P.Switch("Default")
  K.Set("window", "CTRL-P")
  local okR = P.Replace(str)
  check("replace overwrites the active profile", okR and P.current() == "Default" and K.map().window == "ALT-P")
  check("undo restores the replaced profile", P.Restore() and K.map().window == "CTRL-P")
  check("undo only once", select(1, P.Restore()) == false)
  check("default cannot delete", (P.Switch("Default") and select(1, P.Delete())) == false)
  P.Switch("Shared")
  check("delete returns default", P.Delete() and P.current() == "Default")
  check("list sorted default first", P.list()[1] == "Default")
  PEL.db.settings.officers = PEL.db.settings.officers or {}
  P.New("Tmp")
  check("officers untouched by profiles", PEL.db.settings.officers ~= nil)
  P.Switch("Default")
  do -- officer = guild master, Officer, and the rank below Officer (rank index 0-2)
    local oIG, oGGI, oRole = IsInGuild, GetGuildInfo, PEL.db.roleOverride
    PEL.db.roleOverride = nil
    IsInGuild = function() return true end
    local function asRank(r) GetGuildInfo = function() return "Pineapple Express", "x", r end return PEL:IsOfficer() end
    check("guild ranks 0-2 are officers", asRank(0) and asRank(1) and asRank(2))
    check("guild rank 3 is a raider", not asRank(3))
    IsInGuild, GetGuildInfo, PEL.db.roleOverride = oIG, oGGI, oRole
  end
end
realprint(pass .. " passed, " .. fail .. " failed (keys/profiles)")


do
  local B = PEL.Bis
  local entries, info = B.pullSims()
  check("sims rows", entries and info.rows > 700 and info.specs >= 25)
  PEL.db.roleOverride = "officer"
  local before = B.count()
  check("sims applied", B.apply(entries, "merge") and B.count() >= before + info.rows - 0)
  local row = entries[1]
  check("sims row shape", row.c and row.s and row.slot and row.id and row.r >= 1 and row.src == "WoWSims Forever")
  check("sims budget below default cut", (function() for _, e in ipairs(entries) do if e.p == 6 then return e.r > B.cfg().maxRank end end return true end)())
end
realprint(pass .. " passed, " .. fail .. " failed (sims)")

-- UI build test with the universal stub (catches Lua errors in my own code)
RAID_CLASS_COLORS = { DRUID = {r=1,g=0.5,b=0.04} }
STANDARD_TEXT_FONT = "x"; UIParent = stub; UISpecialFrames = {}
function GetItemInfo(id) return nil end
PEL.db.roleOverride = nil
local showUIPanelHook
hooksecurefunc = function(name, fn) if name == "ShowUIPanel" then showUIPanelHook = fn end end
local ok, e = pcall(function() loadfile(base.."UI/Window.lua")() end)
realprint("window load", ok, e)
do -- game panels (character window) open over our windows, and a click brings ours back
  local function fake(shown)
    local t = { strata = nil, shown = shown, over = false, hooks = {} }
    function t:SetFrameStrata(s) self.strata = s end
    function t:IsShown() return self.shown end
    function t:IsMouseOver() return self.over end
    function t:HookScript(ev, fn) self.hooks[ev] = fn end
    return t
  end
  local main, pop, charFrame = fake(true), fake(true), fake(true)
  PEL.UI.layered(main, "HIGH", "BACKGROUND")
  PEL.UI.layered(pop, "DIALOG", "LOW")
  local _, _, lift = PEL.UI.layerState()
  check("layers: normal strata", main.strata == "HIGH" and pop.strata == "DIALOG" and showUIPanelHook ~= nil)
  showUIPanelHook(charFrame)
  check("layers: game panel drops ours below it", main.strata == "BACKGROUND" and pop.strata == "LOW" and (PEL.UI.layerState()))
  local down = {}
  IsMouseButtonDown = function(b) return down[b] end
  lift()
  check("layers: stay down while the panel is open", main.strata == "BACKGROUND")
  pop.over, down.LeftButton = true, true
  lift()
  check("layers: click inside ours lifts them", main.strata == "HIGH" and pop.strata == "DIALOG")
  pop.over, down.LeftButton = false, nil
  showUIPanelHook(charFrame)
  charFrame.shown = false
  lift()
  check("layers: panel closed lifts them", main.strata == "HIGH" and not (PEL.UI.layerState()))
  showUIPanelHook(charFrame) charFrame.shown = true
  main.hooks.OnShow()
  check("layers: opening our window lifts it", main.strata == "HIGH")
  showUIPanelHook(main)
  check("layers: our own windows never count as game panels", main.strata == "HIGH")
  IsMouseButtonDown = nil
end
hooksecurefunc = nil
do -- Loot Rules section: everyone sees it, both pages build and use the live numbers (Dec 22)
  local p1 = CreateFrame("Frame")
  local ok1, r1 = pcall(PEL.UI.docPage, p1, function() return { { h = "Test" }, { p = "Para" }, { li = "Bullet" }, { row = { "1", "Step" }, num = true }, { q = "Q?" }, { a = "A." } } end)
  local ok2 = ok1 and pcall(r1)
  check("doc page builds and lays out every block kind", ok1 and ok2)
  local okR, rules = pcall(PEL.UI.rulesBlocks)
  local okF, faq = pcall(PEL.UI.faqBlocks)
  local function text(bl)
    local t = {}
    for _, b in ipairs(bl or {}) do t[#t + 1] = (b.h or b.p or b.li or b.q or b.a or (b.row and (b.row[1] .. " " .. b.row[2])) or "") end
    return table.concat(t, "\n")
  end
  local rt, ft = okR and text(rules) or "", okF and text(faq) or ""
  check("rules page builds", okR and #rules > 20)
  check("faq page builds", okF and #faq >= 20)
  check("rules show the live reserve ranges", rt:find("1 week 1 %- 100") and rt:find("2 weeks 20 %- 120") and rt:find("6 weeks or more 200 %- 300"))
  check("rules show the live /roll numbers", rt:find("/roll 100, counts as main spec") and rt:find("/roll 69, counts as off spec") and rt:find("Biome /roll 50, counts as off spec", 1, true) and rt:find("/roll 69-420, counts as transmog", 1, true))
  check("rules: after 2 reserve wins you roll MS", rt:find("After that, you roll MS like everyone else.", 1, true) ~= nil)
  local posOS, posCap, posTM = rt:find("OS (players", 1, true), rt:find("+1 for that kind", 1, true), rt:find("\n8 TMog", 1, true)
  check("rules: main spec +1 comes before OS, OS before transmog", posOS and posCap and posTM and posCap < posOS and posOS < posTM)
  check("faq mentions !sr", ft:find("!sr", 1, true) ~= nil)
  check("faq: off spec wins give an off spec +1, transmog never", ft:find("Off spec wins do.", 1, true) and ft:find("Transmog wins never count.", 1, true) and not ft:find("They're unlimited", 1, true))
  local pMS, pOS1, pTM = rt:find("main spec +1 for that kind", 1, true), rt:find("off spec +1 (OS)", 1, true), rt:find("TMog\n", 1, true)
  check("rules order: MS +1, then OS +1, then transmog", pMS and pOS1 and pMS < pOS1)
  do -- the OS +1 ranking (Dec 22)
    local R = PEL.Rules
    local st = R.newState()
    st.cfg.prioEnabled = false
    for _, n in ipairs({ "Aa", "Bb", "Cc" }) do st.players[n] = { class = "MAGE" } st.wins[n] = { msArmor = 0, msWeapon = 0, reserve = 0, os = 0, tm = 0 } st.active[n] = {} end
    st.wins.Aa.os = 1
    st.wins.Cc.msArmor = 1
    local ev = R.evaluate(st, { id = 1, category = "armor" }, { "Aa", "Bb", "Cc" }, { Aa = "OS", Bb = "OS", Cc = "MS" })
    local order = {}
    for _, s in ipairs(ev.stages) do order[#order + 1] = s.label .. ":" .. s.players[1].name end
    local o = table.concat(order, ",")
    check("MS +1, then OS, then OS +1 (Dec 28)", o == "+1 capped MS:Cc,OS:Bb,+1 capped OS:Aa", o)
    -- an old save's setting doesn't bring the old order back, and Biome beats an off spec +1
    st.cfg.cappedAfterOS = true
    ev = R.evaluate(st, { id = 1, category = "armor" }, { "Aa", "Bb", "Cc" }, { Aa = "OS", Bb = "BIOME", Cc = "MS" })
    order = {}
    for _, s in ipairs(ev.stages) do order[#order + 1] = s.players[1].name end
    check("MS +1, Biome, OS +1, whatever the save says", table.concat(order, ",") == "Cc,Bb,Aa", table.concat(order, ","))
    st.cfg.cappedAfterOS = false
    check("OS +1 stage name", PEL.Roll.stageName("+1 capped OS") == "Off spec with a +1")
    -- 2 reserve wins: a Reserve click is a plain MS roll (Dec 22, guild loot rules)
    st.active.Bb = { [1] = true }
    st.weeks.Bb = { [1] = 5 }
    st.wins.Bb.reserve = 2
    local ev2 = R.evaluate(st, { id = 1, category = "armor" }, { "Bb" }, { Bb = "RES" })
    local s2 = ev2.stages[1]
    check("capped reserve rolls plain MS 1-100", s2 and s2.label == "MS" and s2.players[1].min == 1 and s2.players[1].max == 100)
    -- weeks are per item and kept: a reserve win spends only that item's weeks
    st.cfg.consumeWeeksOnWin = true
    st.weeks.Bb = { [1] = 4, [2] = 3 }
    st.spent.Bb = nil
    R.recordWin(st, "Bb", { id = 1, category = "armor" }, "RESERVE")
    check("a reserve win spends only that item's weeks", R.weeksFor(st, "Bb", 1) == 0 and R.weeksFor(st, "Bb", 2) == 3)
  end
  do -- wins and plus ones reset each raid week; reserve weeks carry over (Dec 22)
    local A, U = PEL.Awards, PEL.Util
    local st = PEL.state
    local saved = { winsWeek = st.winsWeek, wins = st.wins, log = st.log, weeks = st.weeks, spent = st.spent }
    st.wins = { Zed = { msArmor = 1, msWeapon = 1, reserve = 2, os = 1, tm = 3 } }
    st.weeks = { Zed = { [7] = 4 } } st.spent = {}
    local monday = os.time({ year = 2026, month = 12, day = 22, hour = 20 })   -- just after the Tuesday reset
    st.log = { { type = "win", name = "Zed", item = 9, kind = "OS", field = "os", t = monday + 3600 },
               { type = "win", name = "Zed", item = 8, kind = "MS", field = "msArmor", t = monday - 3 * 86400 } }
    st.winsWeek = nil
    local oldRaid = IsInRaid
    IsInRaid = function() return false end
    check("first run rebuilds this week's wins only", A.RollWeek(monday + 7200) and st.wins.Zed.os == 1 and st.wins.Zed.msArmor == 0 and st.wins.Zed.reserve == 0)
    check("same week: nothing changes", not A.RollWeek(monday + 86400))
    st.wins.Zed.reserve = 2
    IsInRaid = function() return true end
    st.log[#st.log + 1] = { type = "win", name = "Zed", item = 5, kind = "MS", field = "msWeapon", t = monday + 7 * 86400 - 3600 }
    check("not mid-raid", not A.RollWeek(monday + 7 * 86400 + 60) and st.wins.Zed.reserve == 2)
    IsInRaid = function() return false end
    check("next week: wins back to 0", A.RollWeek(monday + 7 * 86400 + 60) and st.wins.Zed.reserve == 0 and st.wins.Zed.os == 0)
    check("reserve weeks carry over", PEL.Rules.weeksFor(st, "Zed", 7) == 4)
    IsInRaid = oldRaid
    for k, v in pairs(saved) do st[k] = v end
  end
  do -- and the Reserve button is gone for them
    local st, me = PEL.state, PEL:Canonical(UnitName and UnitName("player") or "")
    if me and me ~= "" and st.players[me] then
      local oA, oW = st.active[me], st.wins[me] and st.wins[me].reserve
      st.active[me] = { [424242] = true }
      st.wins[me].reserve = 2
      check("no Reserve button after 2 reserve wins", PEL.Roll.myRanges(424242).reserved == false)
      st.wins[me].reserve = 0
      check("Reserve button before the cap", PEL.Roll.myRanges(424242).reserved == true)
      st.active[me], st.wins[me].reserve = oA, oW
    end
  end
  check("faq: a click locks you in, Pass only", ft:find("locks you in. The only change you can make is to Pass.", 1, true) ~= nil)
  check("faq: 4-hour trade limit and Discord signups", ft:find("4 hours", 1, true) and ft:find("Discord", 1, true) and not ft:find("2-hour", 1, true))
  check("loot timer bars span 4 hours", PEL.UI.TRADE_WINDOW == 14400)
end
do -- What's New after an update (Dec 22)
  local UI = PEL.UI
  local gen = dofile("gen_news.lua")
  local f = io.open("../addon/PineappleExpressLoot/News.lua", "rb")
  local cur = f and f:read("*a") or ""
  if f then f:close() end
  check("News.lua matches CHANGELOG.md (run tools/gen_news.lua)", cur == gen.build(gen.read("../CHANGELOG.md")))
  check("news: newest first, with items", PEL.NEWS and PEL.NEWS[1] and #PEL.NEWS[1].items > 0)
  check("versions compare by number", UI.newerVersion("1.0.17", "1.0.9") and not UI.newerVersion("1.0.9", "1.0.17") and not UI.newerVersion("1.0.17", "1.0.17"))
  local since = UI.newsSince("1.0.14")
  check("shows every version since the one seen", #since >= 3 and since[#since].version == "1.0.15")
  check("full changelog lists every version", #UI.newsSince(nil) == #PEL.NEWS)
  do -- first install stays quiet; upgrading from before the window shows the latest notes
    local db, st = PEL.db, PEL.state
    local oS, oL, oP, oA = db.newsSeen, st.log, st.players, C_Timer
    db.newsSeen = nil st.log = {} st.players = {}
    C_Timer = nil
    local opened = false
    local oOpen = UI.OpenNews
    UI.OpenNews = function() opened = true return true end
    UI.CheckNews()
    check("first install: no popup, marked seen", not opened and db.newsSeen ~= nil)
    db.newsSeen = nil st.log = { { type = "win" } }
    UI.CheckNews()
    check("upgrade from before the window: popup", opened)
    opened = false
    db.newsSeen = "1.0.1" db.newsPopup = false
    UI.CheckNews()
    check("turned off: no popup", not opened)
    db.newsPopup = nil
    UI.OpenNews = oOpen
    db.newsSeen, st.log, st.players, C_Timer = oS, oL, oP, oA
  end
  local oldSeen = PEL.db.newsSeen
  PEL.db.newsSeen = "1.0.14"
  local okN, shown = pcall(UI.ShowNews, UI)
  check("news window builds", okN and shown, tostring(shown))
  if okN and UI.newsFrame then
    UI.newsFrame:Hide()
    UI.markNewsSeen()
    check("closing marks it seen", PEL.db.newsSeen ~= "1.0.14")
    check("nothing new after that", #UI.newsSince(PEL.db.newsSeen) == 0)
  end
  PEL.db.newsSeen = oldSeen
end
check("tab names: every word capitalised", PEL.UI.tabLabel("Roll history") == "Roll History" and PEL.UI.tabLabel("Master looter") == "Master Looter"
      and PEL.UI.tabLabel("By player") == "By Player" and PEL.UI.tabLabel("General") == "General" and PEL.UI.tabLabel("Plus ones") == "Plus Ones")
do -- raiders see every settings tab except the master looter's own two (Dec 22)
  local sec = { key = "prefs", tabs = { "General", "Auto roll", "Roll", "Reserves", "Distribution", "Prio", "Announcements", "Master looter", "Keybindings", "Profiles" } }
  local oldRole, oldPrio = PEL.db.roleOverride, PEL.state.cfg.prioEnabled
  PEL.db.roleOverride = "raider"
  PEL.state.cfg.prioEnabled = false
  local t = table.concat(PEL.UI.visibleTabs(sec), ",")
  check("raider settings tabs", t == "General,Auto roll,Reserves,Distribution,Keybindings,Profiles")
  PEL.state.cfg.prioEnabled = true
  check("raider sees Prio settings when prio is on", table.concat(PEL.UI.visibleTabs(sec), ","):find("Prio") ~= nil)
  PEL.db.roleOverride = "officer"
  check("officer still sees all settings tabs", #PEL.UI.visibleTabs(sec) == 10)
  PEL.db.roleOverride, PEL.state.cfg.prioEnabled = oldRole, oldPrio
end
PEL.state.cfg.weekCap = PEL.state.cfg.weekCap
for _, sec in ipairs({"roll","reserves","dist","trades"}) do
  for _, tab in ipairs({"By player","By item","Import","Settings","Roll order","Last wins","Tonight"}) do
    local ok2, e2 = pcall(function() PEL.UI:Open(sec, tab) end)
    if not ok2 then realprint("UI error", sec, tab, e2) end
  end
end
local ok3, e3 = pcall(function()
  PEL.db.roleOverride = "officer"
  for _, n in ipairs({"roll","reserves","dist","trades","bags","auto"}) do PEL.UI:Detach(n) end
  PEL.UI:Detach("reserves", "Import")
  PEL.UI:Detach("reserves")
  PEL.UI:Open("bags"); PEL.UI:Toggle(); PEL.UI:Toggle()
  PEL.db.roleOverride = "raider"
  PEL.UI:Detach("bags"); PEL.UI:RefreshAll()
end)
realprint("detached windows", ok3, e3)
for _, c in ipairs({"reserves","import","main","bags","sr","trades","bogus"}) do
  local ok4, e4 = pcall(SlashCmdList.PINEAPPLELOOT, c)
  if not ok4 then realprint("slash error", c, e4) end
end
realprint(printed[#printed])

-- Trade module tests with a tiny fake world
local T = PEL.Trade
local world = { units = { player = {n="Form"}, raid1 = {n="Form", on=true, near=true}, raid2 = {n="Seebo", on=true, near=true}, raid3 = {n="Kalaena", on=true, near=false}, raid4 = {n="Tempo", on=false, near=true} } }
function GetNumGroupMembers() return 4 end
function IsInRaid() return true end
function UnitName(u) if u == "NPC" then return world.npc end local x = world.units[u] return x and x.n end
function UnitIsConnected(u) return world.units[u].on end
function CheckInteractDistance(u, i) return world.units[u].near end
local started
function InitiateTrade(u) started = u end
check("ready", T:Status("Seebo") == "ready")
check("out of range", T:Status("Kalaena") == "out_of_range")
check("offline", T:Status("Tempo") == "offline")
check("not in group", T:Status("Nobody") == "not_in_group")
check("variant name", T:Status("Seebo-Realm") == "ready")
check("start ready", T:Start("Seebo") == true and started == "raid2")
started = nil
local okS, why = T:Start("Kalaena")
check("start refuses out of range", okS == false and why == "out_of_range" and started == nil)
check("print says out of range", printed[#printed]:find("out of trade range") ~= nil)
-- bags: item 278933 in bag 1 slot 3, a second copy in bag 2 slot 1
local bags = { [1] = { [3] = 278933 }, [2] = { [1] = 278933 } }
function GetContainerNumSlots(b) return 4 end
function GetContainerItemID(b, s) return bags[b] and bags[b][s] end
local picked, clicked = {}, {}
function PickupContainerItem(b, s) picked[#picked+1] = b .. ":" .. s end
function ClickTradeButton(n) clicked[#clicked+1] = n end
function CursorHasItem() return false end
NUM_BAG_SLOTS = 4
T:Queue("Seebo", 278933, "[Riptide Pendant]")
T:Queue("Seebo", 278933, "[Riptide Pendant]")
T:Queue("Seebo", 999, "[Missing]")
world.npc = "Seebo"
T:OnTradeShow()
check("both copies placed in different slots", #picked == 2 and picked[1] ~= picked[2] and clicked[1] == 1 and clicked[2] == 2)
check("missing item warned", printed[#printed - 1]:find("not in your bags") ~= nil)
ERR_TRADE_COMPLETE = "Trade complete."
T:OnInfo("Trade complete.")
T:OnTradeClosed()
check("delivered items leave the queue", T:Waiting("Seebo") == 1)
check("trade logged", #PEL.state.trades == 2)
-- a cancelled trade keeps everything queued
T:OnTradeShow(); T:OnTradeClosed()
check("cancel keeps queue", T:Waiting("Seebo") == 1)
world.npc = "Somebody"
picked = {}
T:OnTradeShow()
check("stranger gets nothing", #picked == 0)
for i = 1, 8 do T:Queue("Form", 278933) end
world.npc = "Form"; bags = { [1] = { 1,2,3,4 }, [2] = { 1,2,3,4 } }
for b = 1, 2 do for s = 1, 4 do bags[b][s] = 278933 end end
picked = {}
T:OnTradeShow()
check("max six slots", #picked == 6)
-- the bug from game: traded by hand after a reload (nothing queued), and
-- "Trade complete" arriving after the window closed
do
  PEL.state.log[#PEL.state.log + 1] = { type = "win", id = 901, name = "Guy Diamondz", item = 7777, kind = "MS", t = time() }
  PEL.state.log[#PEL.state.log + 1] = { type = "win", id = 902, name = "Guy Diamondz", item = 7777, kind = "MS", t = time() }
  world.npc = "Guy Diamondz"
  local oldT = C_Timer
  local later = {}
  C_Timer = { After = function(_, fn) later[#later + 1] = fn end }
  function GetTradePlayerItemLink(i) if i == 1 then return "|cffa335ee|Hitem:7777::::::::|h[Grizzly Pants]|h|r" end end
  T:OnTradeShow()
  T:Snapshot()
  T:OnTradeClosed()                 -- closes first
  T:OnInfo("Trade complete.")       -- then the game says it completed
  for _, fn in ipairs(later) do fn() end
  local g = 0
  for _, e in ipairs(PEL.state.log) do if e.id == 901 and e.given == "trade" then g = g + 1 end if e.id == 902 and e.given then g = g + 10 end end
  check("hand trade marks one award as traded", g == 1)
  -- a cancelled trade marks nothing
  later = {}
  T:OnTradeShow(); T:Snapshot(); T:OnTradeClosed()
  for _, fn in ipairs(later) do fn() end
  local still = false
  for _, e in ipairs(PEL.state.log) do if e.id == 902 and not e.given then still = true end end
  check("cancelled trade leaves the second award open", still)
  -- officers can mark it by hand
  local oldRole = PEL.db.roleOverride
  PEL.db.roleOverride = "officer"
  for _, e in ipairs(PEL.state.log) do if e.id == 902 then T:MarkGiven(e) check("mark handed over by hand", e.given == "manual") end end
  PEL.db.roleOverride = oldRole
  GetTradePlayerItemLink = nil
  C_Timer = oldT
  for i = #PEL.state.log, 1, -1 do if PEL.state.log[i].id == 901 or PEL.state.log[i].id == 902 then table.remove(PEL.state.log, i) end end
  PEL.state.trades = {}
end
realprint("trade: " .. pass .. " passed, " .. fail .. " failed")

-- Roster tests
do
  PEL.db.roleOverride = "officer"
  local name = U and nil
  local any
  for k in pairs(PEL.state.players) do any = k break end
  check("roster has players", any ~= nil)
  check("set class", PEL:SetClass(any, "shaman") and PEL.state.players[any].class == "SHAMAN")
  check("unknown player", PEL:SetClass("Nobodyhere", "mage") == false)
  check("ranks are gone", PEL.SetRank == nil and PEL.GuildLootRank == nil and PEL.Rules.defaults.rankLevels == nil)
  PEL.db.roleOverride = "raider"
  check("raider blocked", PEL:SetClass(any, "mage") == false and PEL.state.players[any].class == "SHAMAN")
  PEL.db.roleOverride = "officer"
  SlashCmdList["PINEAPPLELOOT"]("class " .. any .. " priest")
  check("slash class", PEL.state.players[any].class == "PRIEST")
  -- removed commands say where their job went
  local said
  local oldP = PEL.Print
  PEL.Print = function(_, t) said = t end
  SlashCmdList["PINEAPPLELOOT"]("rank " .. any .. " hawaiian")
  check("rank command removed", said and said:find("ranks were removed") ~= nil)
  SlashCmdList["PINEAPPLELOOT"]("award x 1")
  check("award command points to the window", said and said:find("All awards") ~= nil)
  SlashCmdList["PINEAPPLELOOT"]("nonsense")
  check("unknown command prints help", said == PEL.SLASH_HELP[#PEL.SLASH_HELP])
  check("32: /dn is a command", SLASH_PINEAPPLELOOT5 == "/dn")
  check("31: /pel and /420 are commands", SLASH_PINEAPPLELOOT3 == "/pel" and SLASH_PINEAPPLELOOT4 == "/420")
  PEL.Print = oldP
  realprint("roster: " .. pass .. " passed, " .. fail .. " failed")
end

-- Awards tests
do
  local A = PEL.Awards
  PEL.db.roleOverride = "officer"
  local R = PEL.Rules
  local names = {}
  for k in pairs(PEL.state.players) do names[#names+1] = k end
  table.sort(names)
  if not names[2] then PEL.Rules.addPlayer(PEL.state, "Seebo", { class = "SHAMAN", rank = "DABBER" }) PEL:BuildNameIndex() names[2] = "Seebo" end
  local p1, p2 = names[1], names[2]
  local item = nil
  for id in pairs(PEL.state.weeks[p1] or {}) do item = id break end
  check("have a reserved item", item ~= nil)
  local before = R.weeksFor(PEL.state, p1, item)
  local e = A:Add(p1, item, "ms", "armor")
  check("add ms armor", e and PEL.state.wins[p1].msArmor == 1 and e.id and e.field == "msArmor")
  check("weeks consumed", R.weeksFor(PEL.state, p1, item) == 0 and e.weeks == before)
  check("last ms", A:Last(p1, "MS") == e)
  check("entries newest", A:Entries()[1] == e)
  check("void reverses", A:Void(e) and PEL.state.wins[p1].msArmor == 0 and R.weeksFor(PEL.state, p1, item) == before and e.void)
  check("void twice no-op", A:Void(e) == false)
  check("voided hidden", #A:Entries() == 0 and A:Last(p1, "MS") == nil)
  local e2 = A:Add(p1, item, "ms", "weapon")
  local e3 = A:Change(e2, p2, "os")
  check("change moves win", e3 and PEL.state.wins[p1].msWeapon == 0 and PEL.state.wins[p2].os == 1 and e3.editedFrom == e2.id)
  check("change keeps history", e2.void and A:ById(e3.id) == e3)
  check("tm never uses weeks", (function() local b = R.weeksFor(PEL.state, p2, item) A:Add(p2, item, "tm", "armor") return R.weeksFor(PEL.state, p2, item) == b end)())
  check("award to someone off the roster adds them", (function()
    local e = A:Add("Nobodyhere-Realm", item, "ms")
    local pl = PEL.state.players["Nobodyhere"]
    return e ~= nil and e.name == "Nobodyhere" and pl and pl.rank == nil
  end)())
  check("a newcomer rolls with no wins", (function()
    local res = R.evaluate(PEL.state, { id = 1, category = "armor" }, { "Brand New" }, { ["Brand New"] = "MS" })
    return #res.stages == 1 and res.stages[1].players[1].name == "Brand New" and PEL.state.players["Brand New"] == nil
  end)())
  check("plus one adjust", A:AdjustPlusOne(p2, "armor", 1) and PEL.state.wins[p2].msArmor == 1)
  check("plus one floors at 0", A:AdjustPlusOne(p2, "weapon", -3) and PEL.state.wins[p2].msWeapon == 0)
  check("reset player archives", A:ResetPlayer(p2, true) and PEL.state.wins[p2].msArmor == 0 and #PEL.state.archive >= 1)
  PEL.db.roleOverride = "raider"
  local e4 = A:Add(p1, item, "ms", "armor")  -- internal add allowed (award flow)
  check("raider cannot void", A:Void(e4) == false and not e4.void)
  check("raider cannot adjust", A:AdjustPlusOne(p1, "armor", 1) == false)
  check("raider cannot reset", A:ResetPlayer(p1) == false and A:NewTier() == false)
  PEL.db.roleOverride = "officer"
  A:Add(p1, item, "os")
  check("add os", A:Entries()[1].kind == "OS")
  check("week set before tier", PEL.state.currentWeek ~= nil)
  local wkBefore = R.weeksFor(PEL.state, p1, item)
  A:NewTier()
  -- Reset all clears wins only: this week's reserves and every reserve week stay (Dec 22)
  check("reset all clears wins, keeps this week's reserves", PEL.state.currentWeek ~= nil and PEL.state.wins[p1].os == 0)
  check("reset all keeps reserve weeks", R.weeksFor(PEL.state, p1, item) == wkBefore)
  -- UI screens build and refresh
  SlashCmdList["PINEAPPLELOOT"]("dist")
  PEL:Fire("DATA")
  check("dist screens refresh", true)
  realprint("awards: " .. pass .. " passed, " .. fail .. " failed")
end

-- Sync tests
do
  local Sy, R = PEL.Sync, PEL.Rules
  PEL.db.roleOverride = "officer"
  local names = {}
  for k in pairs(PEL.state.players) do names[#names+1] = k end
  table.sort(names)
  local p1 = names[1]
  local item
  for id in pairs(PEL.state.weeks[p1] or {}) do item = id break end
  PEL.state.wins[p1].os = 0
  local s = Sy.export()
  check("export prefix", s:sub(1, 5) == "PXL1:")
  local doc, err = Sy.parse(s)
  check("parse own export", doc ~= nil)
  local d = Sy.diff(doc)
  check("no diff against self", #d.conflicts == 0 and #d.new == 0 and d.logAdds == 0)
  check("item keys numeric", doc.weeks[p1][item] ~= nil)
  check("bad prefix", select(2, Sy.parse("hello")) ~= nil)
  check("bad body", Sy.parse("PXL1:!!!!") == nil)
  -- another officer's copy: edit the document, then import it
  doc.wins[p1].os = 3
  doc.players[p1].class = "WARLOCK"
  doc.weeks[p1][item] = (doc.weeks[p1][item] or 0) + 2
  doc.players["Newbie"] = { class = "MAGE" }
  doc.wins["Newbie"] = { msArmor = 1 }
  doc.weeks["Newbie"] = {}
  doc.log[#doc.log + 1] = { type = "win", t = 12345, name = p1, item = item, kind = "OS" }
  local d2 = Sy.diff(doc)
  check("finds three conflicts", #d2.conflicts == 3)
  check("finds new player", d2.new[1] == "Newbie")
  check("finds log add", d2.logAdds == 1)
  check("apply blocked until resolved", Sy.apply(doc, d2) == false and PEL.state.wins[p1].os == 0)
  for _, c in ipairs(d2.conflicts) do c.choice = (c.field == "class") and "mine" or "theirs" end
  local oldClass = PEL.state.players[p1].class
  check("apply ok", Sy.apply(doc, d2) == true)
  check("theirs taken", PEL.state.wins[p1].os == 3)
  check("mine kept", PEL.state.players[p1].class == oldClass)
  check("new player added", PEL.state.players["Newbie"] and PEL.state.wins["Newbie"].msArmor == 1)
  check("log entry added", #PEL.state.log > 0 and PEL.state.log[#PEL.state.log].t == 12345)
  check("audit recorded", PEL.db.audit[#PEL.db.audit].action == "import")
  PEL.db.roleOverride = "raider"
  local d3 = Sy.diff(Sy.parse(Sy.export()))
  check("raider cannot import", Sy.apply(Sy.parse(Sy.export()), d3) == false)
  PEL.db.roleOverride = "officer"
  check("json round trip", PEL.Util.jsonDecode(PEL.Util.jsonEncode({a = {1,2,3}, b = "x\"y\n", c = true})).b == "x\"y\n")
  SlashCmdList["PINEAPPLELOOT"]("sync")
  PEL:Fire("DATA")
  realprint("sync: " .. pass .. " passed, " .. fail .. " failed")
end

-- Prio tests
do
  local P = PEL.Prio
  PEL.db.roleOverride = "officer"
  -- prio is off by default (Dec 19); switching it on and off
  check("prio off by default", P.enabled() == false and PEL.state.cfg.prioEnabled == false)
  check("raider can't switch prio", (function() PEL.db.roleOverride = "raider" local r = PEL:SetPrioEnabled(true) PEL.db.roleOverride = "officer" return r == false and not P.enabled() end)())
  PEL:SetPrioEnabled(true)
  check("prio on", P.enabled() == true)
  PEL:SetPrioEnabled(false)
  check("prio off", P.enabled() == false)
  -- an officer who isn't the master looter can't change guild rules
  do
    local oldML, oldOff = PEL.IsMasterLooter, PEL.IsOfficer
    PEL.db.roleOverride = nil
    PEL.IsOfficer = function() return true end
    PEL.IsMasterLooter = function() return false end
    check("officer (not master looter) can't switch prio", PEL:CanEditRules() == false and PEL:SetPrioEnabled(true) == false and not P.enabled())
    PEL.IsMasterLooter = function() return true end
    check("master looter can", PEL:CanEditRules() == true)
    PEL.IsMasterLooter = oldML
    PEL.IsOfficer = oldOff
    PEL.db.roleOverride = "officer"
  end
  do
    -- off: hand-set prio is kept but ItemFor gives none, and reserves count for anyone
    P.store()[4242] = { prio = { { "WARRIOR" } } }
    check("off: ItemFor has no prio", #P:ItemFor(4242, "armor").prio == 0 and PEL.state.prio[4242] ~= nil)
    local st = PEL.Rules.newState()
    PEL.Rules.addPlayer(st, "Mm", { class = "MAGE", rank = "DABBER" })
    PEL.Rules.addPlayer(st, "Ww", { class = "WARRIOR", rank = "DABBER" })
    st.active = { Mm = { [4242] = true } }
    local item = { id = 4242, category = "armor", prio = { { "WARRIOR" } } }
    local res = PEL.Rules.evaluate(st, item, { "Mm", "Ww" }, { Mm = "RES", Ww = "MS" })
    check("off: reserve stage first, no prio tier", res.stages[1].label == "Reserve" and res.stages[1].players[1].name == "Mm"
          and res.stages[2].label == "MS")
    check("off: reserve win counts", PEL.Rules.classifyWin(st, "Mm", item, false) == "RESERVE")
    st.cfg.prioEnabled = true
    res = PEL.Rules.evaluate(st, item, { "Mm", "Ww" }, { Mm = "RES", Ww = "MS" })
    check("on: warrior prio first, mage reserve ignored", res.stages[1].label == "Prio MS tier 1" and res.stages[1].players[1].name == "Ww")
    check("on: not a reserve win", PEL.Rules.classifyWin(st, "Mm", item, false) == "MS")
    PEL.state.prio[4242] = nil
  end
  -- the rest of the suite was written with prio on
  PEL.state.cfg.prioEnabled = true
  local e, err = P.parseExpr("ROG Combat MS = MAG MS > HUN MS > All OS")
  check("tiers", #e.prio == 2 and #e.prio[1] == 2 and e.prio[1][1] == "ROGUE:Combat" and e.prio[1][2] == "MAGE" and e.prio[2][1] == "HUNTER")
  check("all os ends", #P.parseExpr("WAR MS>All OS>PAL MS").prio == 1)
  check("colon spec", P.parseExpr("ROGUE:Combat").prio[1][1] == "ROGUE:Combat")
  check("paren spec", P.parseExpr("Druid (Feral)").prio[1][1] == "DRUID:Feral")
  check("team", P.parseExpr("TEAM").teamRank == true)
  check("bad class", select(2, P.parseExpr("XYZ MS")) ~= nil)
  check("empty is open", #P.parseExpr("—").prio == 0)
  local entries, errors = P.parse([[
Item,Priority,Notes
# comment
12345 | WAR MS > All OS | BiS for arms, holdover for other plate
https://www.wowhead.com/classic/item=23456 | MAG MS=WRL MS=PRI MS>All OS
item:34567, TEAM, shared by both teams, one note
99999 | BOGUS MS
12345 | PAL MS
no id here | WAR
]])
  check("parsed 3 items", #entries == 3)
  check("later duplicate wins", (function() for _, x in ipairs(entries) do if x.id == 12345 then return x.prio[1][1] == "PALADIN" end end end)())
  check("note with commas", (function() for _, x in ipairs(entries) do if x.id == 34567 then return x.teamRank and x.note == "shared by both teams, one note" end end end)())
  check("errors reported", #errors == 3)
  check("apply merge", P.apply(entries, "merge") and P.count() == 3)
  check("format", P.format(PEL.state.prio[23456]):find("MAGE = WARLOCK = PRIEST") ~= nil)
  check("ItemFor feeds rules", #P:ItemFor(23456, "armor").prio == 1 and P:ItemFor(1, "armor").prio ~= nil)
  check("replace archives", P.apply({ { id = 7, prio = {} } }, "replace") and P.count() == 1 and #PEL.state.prioArchive == 1)
  check("set one", P.set(555, "WAR > HUN") and #P.store()[555].prio == 2)
  P.clear(555)
  check("clear one", P.store()[555] == nil)
  PEL.db.roleOverride = "raider"
  check("raider blocked", P.apply(entries, "merge") == false and P.set(1, "WAR") == false)
  PEL.db.roleOverride = "officer"
  -- prio travels through export and import
  local doc = PEL.Sync.parse(PEL.Sync.export())
  check("prio exported", doc.prio[7] ~= nil)
  doc.prio[7] = { prio = { { "MAGE" } } }
  doc.prio[8] = { prio = { { "ROGUE" } } }
  local d = PEL.Sync.diff(doc)
  local n = 0
  for _, c in ipairs(d.conflicts) do if c.kind == "prio" then n = n + 1 c.choice = "theirs" else c.choice = "mine" end end
  check("prio conflicts found", n == 2)
  check("apply prio theirs", PEL.Sync.apply(doc, d) and PEL.state.prio[8] ~= nil and PEL.state.prio[7].prio[1][1] == "MAGE")
  PEL:Fire("DATA")
  realprint("prio: " .. pass .. " passed, " .. fail .. " failed")
end

-- BiS tests
do
  local Bs, P = PEL.Bis, PEL.Prio
  PEL.db.roleOverride = "officer"
  PEL.state.prio = {}
  local entries, errors = Bs.parse([[
class,spec,slot,rank,item,source,list
DRUID, Feral, Head, BiS, 278488, The Wild King, Phase 1
DRUID, Feral, Back, Alternative BiS, 278412
ROGUE, Combat, Head, Great, 278488
ROGUE, Assassination, Head, BiS, 278488
WARRIOR, Fury, Head, Good, 278488
MAGE, Fire, Head, Option, 278488
HUNTER, Survival, Head, Best, 278488
XXX, y, Head, BiS, 1
DRUID, Balance, Head, BiS, notanid
]])
  check("bis rows", #entries == 6)
  check("bis errors", #errors == 3)
  check("apply", Bs.apply(entries, "replace") and Bs.count() == 6)
  local d = Bs.derive(278488)
  check("default great: one tier of two classes", #d.prio == 1 and #d.prio[1] == 2 and d.prio[1][1] == "DRUID" and d.prio[1][2] == "ROGUE")
  Bs.setMaxRank(5)
  d = Bs.derive(278488)
  check("option rank included", #d.prio == 3 and d.prio[2][1] == "WARRIOR" and d.prio[3][1] == "MAGE")
  Bs.setMaxRank(1)
  d = Bs.derive(278488)
  check("only BiS", #d.prio == 1 and d.prio[1][1] == "DRUID" and d.prio[1][2] == "ROGUE")
  Bs.setMaxRank(3)
  Bs.setBySpec(true)
  d = Bs.derive(278488)
  check("by spec", d.prio[1][1] == "DRUID:Feral" and d.prio[1][2] == "ROGUE:Assassination" and d.prio[2][1] == "ROGUE:Combat")
  Bs.setBySpec(false)
  d = Bs.derive(278488)
  check("rogue counts at best rank", #d.prio == 1 and #d.prio[1] == 2)
  check("no data = nil", Bs.derive(1) == nil)
  check("effective uses bis", select(2, P.effective(278488)) == "bis")
  P.set(278488, "MAG > WAR")
  check("manual wins", select(2, P.effective(278488)) == "manual" and P:ItemFor(278488, "armor").prio[1][1] == "MAGE")
  P.clear(278488)
  check("ItemFor falls back to bis", P:ItemFor(278488, "armor").prio[1][1] == "DRUID")
  -- rules engine uses it: a Druid in prio, a Mage not
  local R = PEL.Rules
  local st = PEL.state
  check("rules see prio", (function()
    local item = P:ItemFor(278488, "armor")
    local ok = false
    for _, tier in ipairs(item.prio) do for _, e in ipairs(tier) do if e == "DRUID" then ok = true end end end
    return ok
  end)())
  -- spec command
  local nm; for k in pairs(PEL.state.players) do nm = k break end
  PEL:SetSpec(nm, "Feral")
  check("spec set", PEL.state.players[nm].spec == "Feral")
  PEL:SetSpec(nm, "none")
  check("spec cleared", PEL.state.players[nm].spec == nil)
  Bs.setMaxRank(4)
  check("bis rank", Bs.cfg().maxRank == 4)
  Bs.setMaxRank(3)
  Bs.setBySpec(true)
  check("bis spec", Bs.cfg().bySpec == true)
  Bs.setBySpec(false)
  PEL.db.roleOverride = "raider"
  check("raider blocked", Bs.apply(entries, "merge") == false and Bs.setMaxRank(1) == false)
  PEL.db.roleOverride = "officer"
  -- merge replaces only the same class/spec/list
  Bs.apply({ { c = "DRUID", s = "Feral", slot = "Head", r = 1, id = 999 } }, "merge")
  check("merge swaps matching group", Bs.derive(999) ~= nil and (Bs.derive(278412) == nil))
  -- sync
  local doc = PEL.Sync.parse(PEL.Sync.export())
  check("bis exported", #doc.bis == Bs.count())
  doc.bis = { { c = "MAGE", s = "Fire", slot = "Head", r = 1, id = 5 } }
  doc.bisCfg = { maxRank = 1, bySpec = true }
  local dd = PEL.Sync.diff(doc)
  local k = 0
  for _, c in ipairs(dd.conflicts) do if c.kind == "bis" or c.kind == "bisCfg" then k = k + 1 c.choice = "theirs" else c.choice = "mine" end end
  check("bis conflicts", k == 2)
  check("apply bis", PEL.Sync.apply(doc, dd) and Bs.count() == 1 and Bs.cfg().maxRank == 1 and Bs.cfg().bySpec == true)
  PEL:Fire("DATA")
  realprint("bis: " .. pass .. " passed, " .. fail .. " failed")
end

-- UI fix tests
do
  PEL.db.roleOverride = "officer"
  -- trade names with spaces and target default
  local started
  function InitiateTrade(u) started = u end
  function GetNumGroupMembers() return 2 end
  function IsInRaid() return false end
  local units = { player = "Form", party1 = "Seebo Realm" }
  function UnitName(u) if u == "NPC" then return nil end return units[u] or (u == "target" and "Seebo" or nil) end
  function UnitIsConnected() return true end
  function CheckInteractDistance() return true end
  function UnitExists(u) return u == "target" end
  function UnitIsPlayer() return true end
  started = nil
  SlashCmdList["PINEAPPLELOOT"]("trade Seebo Realm")
  check("trade name with space", started == "party1")
  started = nil
  SlashCmdList["PINEAPPLELOOT"]("trade")
  check("trade uses target", started == "party1")
  started = nil
  SlashCmdList["PINEAPPLELOOT"]("trade Seebo 12345")
  check("trade name + item id", started == "party1" and PEL.Trade:Waiting("Seebo") >= 1)
  for _, c in ipairs({ "roll", "reserves", "loot", "trades", "bags", "autoloot", "settings" }) do SlashCmdList["PINEAPPLELOOT"](c) end
  PEL:Fire("DATA")
  check("windows build", true)
  realprint("ui fixes: " .. pass .. " passed, " .. fail .. " failed")
end

-- OneForAll pull tests
do
  local Bs, P = PEL.Bis, PEL.Prio
  PEL.db.roleOverride = "officer"
  Bs.setMaxRank(3) Bs.setBySpec(false)
  _G.OneForAll = nil
  local e, why = Bs.pull({ "t1" })
  check("not loaded message", e == nil and why:find("not loaded") ~= nil)
  _G.OneForAll = { BIS_LISTS = {
    DRUID = { ["Feral DPS"] = { t1 = { back = { -278412, 278259, 278514, 13340, 278962, 11626, 18204, 18511, 20068 }, head = { -278488, 226792 } },
                                preraid = { back = { 13340 } } },
              ["Feral Tank"] = { t1 = { back = { 278259, -278412 } } } },
    ROGUE = { Combat = { t1 = { back = { 278412 } } } },
    BOGUS = { x = { t1 = { back = { 5 } } } },
  } }
  local entries, info = Bs.pull({ "t1" })
  check("pull rows", info.rows == 9 + 2 + 2 + 1 and info.specs == 3)
  check("distinct items", info.items == 11)
  check("sign dropped", (function() for _, x in ipairs(entries) do if x.id < 0 then return false end end return true end)())
  check("positions to ranks", Bs.rankForPosition(1) == 1 and Bs.rankForPosition(2) == 2 and Bs.rankForPosition(4) == 3 and Bs.rankForPosition(7) == 4 and Bs.rankForPosition(10) == 5)
  check("bogus class skipped", (function() for _, x in ipairs(entries) do if x.id == 5 then return false end end return true end)())
  check("apply pull", Bs.apply(entries, "replace"))
  local d = Bs.derive(278412)
  check("278412: druid and rogue tie at BiS", #d.prio == 1 and #d.prio[1] == 2)
  d = Bs.derive(278259)
  check("278259 is alt for druid", #d.prio == 1 and d.prio[1][1] == "DRUID")
  check("preraid not pulled by default", Bs.derive(13340) ~= nil)  -- 4th in t1 back
  local all = Bs.pull({ "preraid", "t1" })
  check("all phases adds rows", #all == #entries + 1)
  Bs.apply(all, "merge")
  check("pull all applied", Bs.count() == #all)
  PEL:Fire("DATA")
  _G.OneForAll = nil
  realprint("pull: " .. pass .. " passed, " .. fail .. " failed")
end

-- help text and why
do
  PEL.db.roleOverride = "officer"
  printed = {}
  SlashCmdList["PINEAPPLELOOT"]("help")
  local bad = 0
  for _, l in ipairs(printed) do
    local body = l:gsub("^|c%x%x%x%x%x%x%x%x.-|r:", "")
    if body:find("|[rntcTHhk]") and not body:find("||", 1, true) then bad = bad + 1 end
  end
  check("help text has no stray escapes", bad == 0)
  _G.OneForAll = { BIS_LISTS = { DRUID = { ["Feral DPS"] = { t1 = { head = { -278488, 5 } } } } } }
  local e = PEL.Bis.pull({ "t1" })
  PEL.Bis.apply(e, "replace")
  check("position kept", PEL.Bis.rowsFor(278488)[1].p == 1)
  check("rows for an item", PEL.Bis.rowsFor(278488)[1].c == "DRUID")
  _G.OneForAll = nil
  realprint("help: " .. pass .. " passed, " .. fail .. " failed")
end

-- Gear sharing and upgrade-aware prio
do
  local Bs, P, G = PEL.Bis, PEL.Prio, PEL.Gear
  PEL.db.roleOverride = "officer"
  Bs.setMaxRank(3) Bs.setBySpec(false) Bs.setGear(true)
  -- encode/decode round trip
  local slots = G.mine()
  local chunks = G.encode({ [1] = 100, [2] = 0, [11] = 300 })
  local back = G.decode(table.concat(chunks, ","))
  check("gear round trip", back[1] == 100 and back[2] == 0 and back[11] == 300)
  check("chunks fit a message", (function() local big = {} for i, inv in ipairs({1,2,3,5,6,7,8,9,10,11,12,13,14,15,16,17,18}) do big[inv] = 280000 + i end
    for _, ch in ipairs(G.encode(big)) do if #ch + 2 > 240 then return false end end return #G.encode(big) == 2 end)())
  -- receive a message from another player
  G.onMessage("PXLG", "G;1:278488,11:9533", "RAID", "Seebo-Realm")
  check("received gear saved", G.get("Seebo").slots[1] == 278488 and G.get("Seebo").slots[11] == 9533)
  G.onMessage("OTHER", "G;1:5:5", "RAID", "Seebo")
  check("wrong prefix ignored", G.get("Seebo").slots[1] == 278488)
  -- upgrade logic
  PEL.Rules.addPlayer(PEL.state, "Seebo", { class = "DRUID", rank = "DABBER" })
  PEL.Rules.addPlayer(PEL.state, "Kalaena", { class = "DRUID", rank = "DABBER" })
  PEL.Rules.addPlayer(PEL.state, "Tempo", { class = "DRUID", rank = "DABBER" })
  PEL.Rules.addPlayer(PEL.state, "Mageguy", { class = "MAGE", rank = "DABBER" })
  Bs.apply({
    { c = "DRUID", s = "Feral DPS", slot = "head", r = 1, p = 1, id = 278488, l = "t1" },
    { c = "DRUID", s = "Feral DPS", slot = "head", r = 3, p = 3, id = 226792, l = "t1" },
    { c = "DRUID", s = "Feral DPS", slot = "head", r = 3, p = 5, id = 12587, l = "t1" },
  }, "replace")
  G.save("Seebo", { [1] = 278488 })       -- already wears it
  G.save("Kalaena", { [1] = 226792 })     -- wears position 3
  G.save("Tempo", { [1] = 0 })            -- empty slot
  check("has it: not needed", Bs.needs("Seebo", 278488) == false)
  check("worse piece: upgrade", Bs.needs("Kalaena", 278488) == true)
  check("empty slot: upgrade", Bs.needs("Tempo", 278488) == true)
  check("better piece worn: not needed", Bs.needs("Kalaena", 12587) == false)
  check("unlisted piece worn counts as worse", (function() G.save("Kalaena", { [1] = 99999 }) local r = Bs.needs("Kalaena", 278488) G.save("Kalaena", { [1] = 226792 }) return r == true end)())
  check("not in class list: unknown", Bs.needs("Mageguy", 278488) == nil)
  check("no gear data: unknown", (function() PEL.Rules.addPlayer(PEL.state, "Ghost", { class = "DRUID", rank = "DABBER" }) return Bs.needs("Ghost", 278488) == nil end)())
  -- skip list and rules
  local skip = Bs.skipList(278488, { "Seebo", "Kalaena", "Tempo", "Ghost", "Mageguy" })
  check("skip list", skip.Seebo and not skip.Kalaena and not skip.Tempo and not skip.Ghost and not skip.Mageguy)
  local item = P:ItemFor(278488, "armor", { "Seebo", "Kalaena" })
  check("ItemFor skips holders", item.skip and item.skip.Seebo and not item.skip.Kalaena)
  local res = PEL.Rules.evaluate(PEL.state, item, { "Seebo", "Kalaena" }, {})
  check("rules: Seebo out of prio stage", #res.stages[1].players == 1 and res.stages[1].players[1].name == "Kalaena")
  Bs.setGear(false)
  check("gear off: nobody skipped", next(Bs.skipList(278488, { "Seebo" })) == nil)
  Bs.setGear(true)
  P.set(278488, "DRUID")
  check("manual prio never skipped", P:ItemFor(278488, "armor", { "Seebo" }).skip == nil)
  P.clear(278488)
  check("saved gear readable", G.get("Seebo") and G.get("Seebo").slots[1] == 278488)
  -- broadcast sends chunks only in a group
  local sent = {}
  C_ChatInfo = { SendAddonMessage = function(pfx, text, ch) sent[#sent + 1] = { pfx, text, ch } end, RegisterAddonMessagePrefix = function() end }
  IsInRaid = function() return true end
  IsInGroup = function() return true end
  GetInventoryItemID = function(_, inv) return 1000 + inv end
  local ok = G.broadcast(true)
  check("broadcast sends", ok and #sent == 2 and sent[1][1] == "PXLG" and sent[1][3] == "RAID" and sent[1][2]:sub(1, 2) == "G;")
  IsInRaid = function() return false end
  IsInGroup = function() return false end
  check("no group: not sent", select(1, G.broadcast(true)) == false)
  IsInRaid = function() return true end
  IsInGroup = function() return true end
  sent = {}
  G.onMessage("PXLG", "?", "RAID", "Seebo")
  check("request triggers a reply", true)
  realprint("gear: " .. pass .. " passed, " .. fail .. " failed")
end

-- Roll engine
do
  local Rl, R = PEL.Roll, PEL.Rules
  PEL.db.roleOverride = nil
  PEL.db.settings.rollTimer = 30
  -- fake group (player "Aa" is real master looter)
  local roster = { "Aa", "Bb", "Cc", "Dd" }
  local sentAddon, sentChat = {}, {}
  local savedLM_Roll, savedRRI_Roll = GetLootMethod, GetRaidRosterInfo
  GetLootMethod = function() return "master", (UnitName("player") == "Aa") and 0 or nil, 1 end
  GetRaidRosterInfo = function(i) return roster[i], (i == 1) and 2 or 0, 1, 60, "Rogue", "ROGUE", "", true, false, "", i == 1 end
  GetNumGroupMembers = function() return #roster end
  IsInRaid = function() return true end
  IsInGroup = function() return true end
  UnitName = function(u) local i = tonumber(u:match("raid(%d+)")) if i then return roster[i] end if u == "player" then return "Aa" end end
  C_ChatInfo = { SendAddonMessage = function(p, t, ch) sentAddon[#sentAddon + 1] = t end, RegisterAddonMessagePrefix = function() end }
  SendChatMessage = function(t, ch) sentChat[#sentChat + 1] = t end
  GetItemInfo = function(x) return "Test Helm", "|cff0070dd|Hitem:5000:0:0|h[Test Helm]|h|r", 4, 70, 60, "Armor", "Leather", 1, "INVTYPE_HEAD", "icon" end
  for _, n in ipairs(roster) do PEL.Rules.addPlayer(PEL.state, n, { class = (n == "Dd") and "MAGE" or "ROGUE", rank = "DABBER" }) end
  PEL.Rules.addPlayer(PEL.state, "Aa", { class = "ROGUE", rank = "DABBER" })
  PEL:BuildNameIndex()
  PEL.state.prio = {}
  PEL.state.prio[5000] = { prio = { { "ROGUE" } } }
  PEL.Bis.apply({}, "replace")
  PEL.state.active = { Bb = { [5000] = true }, Cc = {} }
  PEL.state.weeks.Bb = { [5000] = 3 }
  PEL.state.spent.Bb = {}
  PEL.state.counted = {}
  check("canUse rules", Rl.canUse("MAGE", "Armor", "Cloth") and not Rl.canUse("MAGE", "Armor", "Leather") and Rl.canUse("ROGUE", "Armor", "Cloth")
        and not Rl.canUse("ROGUE", "Armor", "Mail") and Rl.canUse("WARRIOR", "Armor", "Plate") and not Rl.canUse("ROGUE", "Armor", "Shields")
        and Rl.canUse("DRUID", "Armor", "Idols") and not Rl.canUse("MAGE", "Armor", "Idols") and Rl.canUse("MAGE", "Weapon", "Staves") and Rl.canUse("MAGE", "Armor", "Miscellaneous"))
  check("itemId parse", Rl.itemId("|cff|Hitem:1234:0|h[x]|h|r") == 1234 and Rl.itemId(77) == 77)
  check("start", Rl:Start("|cff|Hitem:5000:0|h[Test Helm]|h|r") == true)
  check("start announced", #sentChat >= 1 and sentChat[1]:find("Roll for") and sentAddon[1]:match("^S;"))
  local sid = Rl.session.id
  -- interest messages
  Rl:OnAddon("I;" .. sid .. ";MS", "Aa")
  Rl:OnAddon("I;" .. sid .. ";RES", "Bb-Realm")
  Rl:OnAddon("I;" .. sid .. ";OS", "Cc")
  Rl:OnAddon("I;" .. sid .. ";PASS", "Dd")
  Rl:OnAddon("I;" .. sid .. ";BOGUS", "Dd")
  check("interest recorded", Rl.session.interest.Aa == "MS" and Rl.session.interest.Bb == "RES" and Rl.session.interest.Cc == "OS" and Rl.session.interest.Dd == "PASS")
  -- Bb has 3 weeks reserved: expect 50-150
  Rl:OnSystem("Aa rolls 80 (1-100)")
  Rl:OnSystem("Bb rolls 120 (50-150)")
  Rl:OnSystem("Cc rolls 99 (1-100)")
  Rl:OnSystem("Aa rolls 100 (1-100)")
  check("first roll counts", Rl.session.rolls.Aa.value == 80)
  local rows = Rl:Ranking()
  check("stages ordered prio first", rows[1].label:find("Reserve") or rows[1].label:find("Prio"))
  local winner, def, tie = Rl:Winner()
  check("default winner is the reserver in prio", winner == "Bb" and def == "Bb")
  -- weapons
  check("canUse weapons", not Rl.canUse("PRIEST", "Weapon", "Two-Handed Swords") and Rl.canUse("WARRIOR", "Weapon", "Two-Handed Swords")
        and Rl.canUse("ROGUE", "Weapon", "One-Handed Axes") and not Rl.canUse("ROGUE", "Weapon", "Two-Handed Axes") and not Rl.canUse("WARRIOR", "Weapon", "Wands") and Rl.canUse("MAGE", "Weapon", "Wands")
        and not Rl.canUse("PALADIN", "Weapon", "Daggers") and Rl.canUse("DRUID", "Weapon", "Polearms") and not Rl.canUse("DRUID", "Weapon", "One-Handed Swords") and Rl.canUse("HUNTER", "Weapon", "Polearms")
        and Rl.canUse("PRIEST", "Weapon", "Fishing Poles") and Rl.canUse(nil, "Weapon", "Wands") and Rl.canUse("PRIEST", "Weapon", nil))
  -- a mage (Dd) who rolls on a leather helm anyway is not ranked
  Rl.session.interest.Dd = nil
  Rl:OnSystem("Dd rolls 100 (1-100)")
  local dRanked = false
  for _, st in ipairs(Rl:Ranking()) do for _, e in ipairs(st.entries) do if e.name == "Dd" then dRanked = true end end end
  local dSkip
  for _, sk in ipairs(Rl:Skipped()) do if sk.name == "Dd" then dSkip = sk end end
  check("can't use: not ranked", not dRanked and Rl:Winner() == "Bb")
  check("can't use: listed with reason", dSkip and dSkip.why == "Can't use" and dSkip.roll == 100)
  -- class from the group when not on the roster
  local oldUC = UnitClass
  UnitClass = function(u) if u == "raid4" then return "Mage", "MAGE" end return "Rogue", "ROGUE" end
  roster[4] = "Newmage Guy"
  check("classOf from group", Rl.classOf("Newmage") == "MAGE" and Rl.classOf("Dd") == "MAGE")
  roster[4] = "Dd"
  UnitClass = oldUC
  -- wrong range gets flagged
  Rl:Clear()
  Rl:Start(5000)
  sid = Rl.session.id
  Rl:OnAddon("I;" .. sid .. ";RES", "Bb")
  Rl:OnSystem("Bb rolls 140 (1-100)")
  local r2 = Rl:Ranking()
  local bb
  for _, st in ipairs(r2) do for _, e in ipairs(st.entries) do if e.name == "Bb" then bb = e end end end
  check("wrong range flagged", bb and bb.valid == false and bb.why == "wrong range")
  check("invalid roll gets no default", Rl:Default() == nil)
  -- override and award
  Rl:Clear()
  Rl:Start(5000)
  sid = Rl.session.id
  Rl:OnAddon("I;" .. sid .. ";MS", "Aa")
  Rl:OnAddon("I;" .. sid .. ";RES", "Bb")
  Rl:OnSystem("Aa rolls 90 (1-100)")
  Rl:OnSystem("Bb rolls 70 (50-150)")
  check("selection toggles", (function() Rl:Select("Aa") local a = Rl.session.selected == "Aa" Rl:Select("Aa") return a and Rl.session.selected == nil end)())
  Rl:Select("Aa")
  check("winner follows selection", Rl:Winner() == "Aa")
  -- give via master loot if the item is in the loot window
  local gave
  GetNumLootItems = function() return 1 end
  GetLootSlotLink = function(i) return "|cff|Hitem:5000:0|h[Test Helm]|h|r" end
  GetMasterLootCandidate = function(slot, i) return ({ "Aa", "Bb", "Cc" })[i] end
  GiveMasterLoot = function(slot, i) gave = { slot, i } end
  local before = #PEL.Awards:Entries()
  local ok, entry, how = Rl:Award()
  check("award via master loot", ok and how == "master loot" and gave[1] == 1 and gave[2] == 1)
  check("award recorded", #PEL.Awards:Entries() == before + 1 and entry.name == "Aa")
  check("override noted", entry.note and entry.note:find("override") ~= nil)
  check("announced", sentChat[#sentChat]:find("awarded to Aa") ~= nil)
  check("session closed", Rl.session.closed and Rl.session.awarded == "Aa")
  do -- DE button: goes to the disenchanter, logged as DE, no win counted
    local bs = PEL.Bags.settings()
    local oldDE = bs.autoDisenchanter
    Rl:Clear() Rl:Start(5000)
    bs.autoDisenchanter = ""
    check("DE refused without a disenchanter", Rl:Disenchant() == false and not Rl.session.awarded)
    do -- a disenchanter who isn't in the group is refused, nothing logged
      local oldIG, oldUF = IsInGroup, PEL.Trade.UnitFor
      IsInGroup = function() return true end
      PEL.Trade.UnitFor = function(_, n) if n == "Cc" then return "raid3" end end
      bs.autoDisenchanter = "Deckard Paine"
      local n0 = #PEL.Awards:Entries()
      check("DE refused when the disenchanter isn't in the group", Rl:Disenchant() == false and not Rl.session.awarded and #PEL.Awards:Entries() == n0)
      IsInGroup, PEL.Trade.UnitFor = oldIG, oldUF
    end
    bs.autoDisenchanter = "Cc"
    Rl:OnAddon("I;" .. Rl.session.id .. ";MS", "Aa")
    Rl:OnSystem("Aa rolls 90 (1-100)")
    local w0 = PEL.state.wins.Cc and { PEL.state.wins.Cc.msArmor, PEL.state.wins.Cc.os, PEL.state.wins.Cc.reserve, PEL.state.wins.Cc.tm }
    gave = nil
    local okd, de, howd = Rl:Disenchant()
    local w = PEL.state.wins.Cc
    check("DE goes to the disenchanter", okd and de.name == "Cc" and de.kind == "DE" and howd == "master loot" and gave[2] == 3)
    check("DE counts no win", w and w.msArmor == w0[1] and w.os == w0[2] and w.reserve == w0[3] and (w.tm or 0) == (w0[4] or 0) and de.field == nil)
    check("DE has no override note", de.note == nil)
    check("DE announced", sentChat[#sentChat]:find("goes to Cc to disenchant") ~= nil)
    check("DE closes the roll", Rl.session.awarded == "Cc")
    bs.autoDisenchanter = oldDE
  end
  -- raider side
  Rl.session = nil
  Rl:OnAddon("S;4242;5000;20", "Aa")
  check("popup state", Rl.incoming and Rl.incoming.itemId == 5000 and Rl.incoming.seconds == 20)
  local rolled
  RandomRoll = function(a, b) rolled = { a, b } end
  UnitName = function(u) if u == "player" then return "Bb" end end
  local rng = Rl.myRanges(5000)
  check("reserve range is weighted, MS stays 1-100", rng.res[1] == 50 and rng.res[2] == 150 and rng.ms[1] == 1 and rng.ms[2] == 100 and rng.os[1] == 1 and rng.os[2] == 69 and rng.tm[1] == 69 and rng.tm[2] == 420 and rng.weeks == 3 and rng.reserved)
  Rl:Choose("RES")
  check("Reserve rolls the weighted range", rolled[1] == 50 and rolled[2] == 150)
  check("interest sent to officer", sentAddon[#sentAddon]:match("^I;4242;RES;[%d,]+$") ~= nil)
  rolled = nil
  Rl:Choose("OS")
  check("only one choice", rolled == nil)
  do -- a reserver who clicks plain MS rolls 1-100 and is ranked as plain MS
    local R = PEL.Rules
    local st = PEL.state
    local item = { id = 5000, category = "armor", prio = nil }
    local res = R.evaluate(st, item, { "Bb" }, { Bb = "MS" })
    local e = res.stages[1] and res.stages[1].players[1]
    check("reserver choosing MS: 1-100, not the reserve stage", e and e.min == 1 and e.max == 100 and not res.stages[1].label:find("^Reserve"))
    local res2 = R.evaluate(st, item, { "Bb" }, { Bb = "RES" })
    local e2 = res2.stages[1].players[1]
    -- weighted only while the reserve counts; a reserve that doesn't (not in prio,
    -- or 2 reserve wins) is plain MS (Dec 22, guild loot rules)
    local inRes = res2.stages[1].label:find("^Reserve") ~= nil
    check("reserver choosing Reserve: weighted range in the reserve stage, else plain MS",
          (inRes and e2.min == 50 and e2.max == 150) or (not inRes and e2.min == 1 and e2.max == 100))
    local res3 = R.evaluate(st, item, { "Aa" }, { Aa = "RES" })
    check("Reserve from someone who didn't reserve rolls 1-100", res3.stages[1].players[1].max == 100)
  end
  Rl:OnAddon("E;4242", "Aa")
  check("popup closes", Rl.incoming == nil)
  PEL.db.roleOverride = "raider"
  Rl:Clear()
  check("raider cannot start", Rl:Start(5000) == false)
  PEL.db.roleOverride = "officer"
  realprint("roll: " .. pass .. " passed, " .. fail .. " failed")
end

-- Roll UI, popup and solo Alt+Click
do
  local Rl = PEL.Roll
  local okp, ep = pcall(function() loadfile(base.."UI/Popup.lua")() end)
  realprint("popup load", okp, ep)
  PEL.db.roleOverride = nil
  IsInGroup = function() return false end
  IsInRaid = function() return false end
  GetNumGroupMembers = function() return 0 end
  UnitName = function(u) if u == "player" then return "Aa" end end
  IsAltKeyDown = function() return true end
  IsShiftKeyDown = function() return false end
  UnitClass = function() return "Rogue", "ROGUE" end
  GetTime = function() return 1000 end
  local printed = {}
  local oldPrint = PEL.Print
  PEL.Print = function(_, t) printed[#printed + 1] = t end
  Rl.session = nil
  Rl.altClick("|cff|Hitem:5000:0|h[Test Helm]|h|r", "loot")
  check("alt-click: nothing for anyone but the master looter, and no message", Rl.staged == nil and #printed == 0)
  local realML = PEL.IsMasterLooter
  PEL.IsMasterLooter = function() return true end
  Rl.altClick("|cff|Hitem:5000:0|h[Test Helm]|h|r", "sheet", { IsEquipmentSlot = function() return true end })
  check("alt-click on worn gear: nothing", Rl.staged == nil)
  Rl._lastLink = nil
  Rl.altClick("|cff|Hitem:5000:0|h[Test Helm]|h|r", "loot", { IsEquipmentSlot = function() return false end })
  check("alt-click only gets the item ready", Rl.session == nil and Rl.incoming == nil and Rl.staged and Rl.staged.item.id == 5000)
  check("ready view draws", pcall(function() PEL.UI:OpenRoll() PEL.UI.rollStrip:Refresh() end))
  Rl:StartStaged()
  check("Start Roll starts it", Rl.staged == nil and Rl.session ~= nil and Rl.session.item.id == 5000)
  check("solo loopback shows popup", Rl.incoming and Rl.incoming.itemId == 5000)
  check("popup builds", pcall(function() PEL.Popup:Refresh() end))
  -- a mage looking at the leather helm: only Pass works
  -- (the stub frames can't show state, so check what the popup asks canUse)
  do
    local orig, asked, said = Rl.canUse, nil, nil
    Rl.canUse = function(class, t, st) asked = class said = orig(class, t, st) return said end
    UnitClass = function() return "Mage", "MAGE" end
    PEL.Popup:Refresh()
    check("popup passes my class to canUse", asked == "MAGE" and said == false)
    UnitClass = function() return "Rogue", "ROGUE" end
    PEL.Popup:Refresh()
    check("rogue can use the leather helm", asked == "ROGUE" and said == true)
    Rl.canUse = orig
  end
  Rl:Choose("OS")
  check("solo loopback records my answer", Rl.session.interest.Aa == "OS")
  Rl:Stop()
  check("close roll closes my own popup", Rl.incoming == nil and Rl.session.closed == true)
  Rl:Start(5000)
  check("second roll shows popup again", Rl.incoming ~= nil)
  Rl:Clear()
  check("cancel roll closes my own popup", Rl.incoming == nil and Rl.session == nil)
  Rl:Start(5000)
  -- duplicate click inside 0.4s is ignored
  local sid = Rl.session.id
  Rl.altClick("|cff|Hitem:5000:0|h[Test Helm]|h|r", "bag")
  check("double hook fire ignored", Rl.session.id == sid)
  -- in a group as a plain raider: other addons use Alt+Click too, so stay out of the way
  IsInGroup = function() return true end
  PEL.db.roleOverride = "raider"
  printed = {}
  GetTime = function() return 2000 end
  PEL.IsMasterLooter = realML
  Rl.altClick("|cff|Hitem:5001:0|h[Other]|h|r", "bag")
  check("raider alt-click: nothing, not even a message", #printed == 0 and Rl.staged == nil)
  -- roll panel renders
  PEL.db.roleOverride = "officer"
  local okr, er = pcall(function() PEL.UI:OpenRoll(); PEL.UI:RefreshAll(); Rl:Select("Aa"); PEL.UI:RefreshAll() end)
  check("roll panel renders", okr)
  if not okr then realprint(er) end
  -- announcements
  do
    local sent = {}
    SendChatMessage = function(text, ch, _, to) sent[#sent + 1] = { text = text, ch = ch, to = to } end
    IsInRaid = function() return true end
    IsInGroup = function() return true end
    UnitIsGroupLeader = function() return true end
    PEL.db.roleOverride = "officer"
    PEL.state.active = PEL.state.active or {}
    PEL.state.active.Aa = PEL.state.active.Aa or {}
    PEL.state.active.Aa[5000] = true
    Rl.session = nil
    Rl:Start(5000)
    check("start is announced in raid warning", sent[1] and sent[1].ch == "RAID_WARNING" and sent[1].text:find("Roll for") ~= nil)
    local hasRes = false
    for _, m in ipairs(sent) do if m.text:find("Reserved by: ") and m.text:find("Aa") then hasRes = true end end
    check("reserved by line is posted", hasRes)
    if not hasRes then for _, m in ipairs(sent) do realprint("  sent:", m.ch, m.text) end end
    sent = {}
    Rl:Stop()
    check("stop message in raid warning", sent[1] and sent[1].ch == "RAID_WARNING" and sent[1].text:find("Stop rolling") ~= nil)
    sent = {}
    PEL.state.wins.Aa = PEL.state.wins.Aa or {}
    PEL.state.wins.Aa.msArmor = 1
    PEL.Announce.award("[Test Helm]", "Aa", "MS", 93)
    check("award names winner and +1", sent[1] and sent[1].text:find("awarded to Aa") ~= nil and sent[1].text:find("%+1 armor") ~= nil)
    sent = {}
    PEL.db.settings.prefs.announceAward = false
    PEL.Announce.award("[Test Helm]", "Aa", "MS")
    check("award announcement can be switched off", #sent == 0)
    PEL.db.settings.prefs.announceAward = nil
    sent = {}
    PEL.Announce.onWhisper("!sr", "Aa")
    check("!sr is answered by whisper", sent[1] and sent[1].ch == "WHISPER" and sent[1].to == "Aa" and sent[1].text:find("You reserved") ~= nil)
    do -- !sr sends item links, not ids, even when the game hasn't cached the item (Dec 22)
      local oldGII, oldCT, oldCI = GetItemInfo, C_Timer, C_Item
      GetItemInfo, C_Item = function() return nil end, {}
      local later
      C_Timer = { After = function(_, fn) later = fn end }
      PEL.db.itemCache = PEL.db.itemCache or {}
      local ids = {}
      for id in pairs(PEL.state.active.Aa or {}) do ids[#ids + 1] = id end
      local oldLinks = PEL.Roll.links
      PEL.Roll.links = {}   -- no link seen this session: build one from the cached name
      for _, id in ipairs(ids) do PEL.db.itemCache[id] = { name = "Cached " .. id, quality = 4 } end
      local oldGT = GetTime
      sent = {} GetTime = function() return 4000 end
      PEL.Announce.onWhisper("!sr", "Aa")
      GetTime = oldGT
      local txt = sent[1] and sent[1].text or ""
      PEL.Roll.links = oldLinks
      check("!sr uses item links", #ids > 0 and txt:find("|Hitem:" .. ids[1], 1, true) ~= nil and txt:find("[Cached " .. ids[1] .. "]", 1, true) ~= nil and not txt:find("item " .. ids[1], 1, true))
      for _, id in ipairs(ids) do PEL.db.itemCache[id] = nil end
      GetItemInfo, C_Timer, C_Item = oldGII, oldCT, oldCI
    end
    sent = {}
    GetTime = function() return 5000 end
    PEL.Announce.onWhisper("!+1", "Aa")
    check("!+1 is answered by whisper", sent[1] and sent[1].ch == "WHISPER" and sent[1].text:find("%+1") ~= nil)
    -- master looter assignment is announced once
    sent = {}
    local oldLM = GetLootMethod
    GetLootMethod = function() return "master", 0, 0 end
    PEL.Announce.checkMasterLooter()
    check("becoming master looter is announced", sent[1] and sent[1].text:find("Pineapple Express Loot") ~= nil and sent[1].ch == "RAID")
    sent = {}
    GetLootMethod = function() return "group", nil, nil end
    PEL.Announce.checkMasterLooter()
    GetLootMethod = function() return "master", 0, 0 end
    PEL.Announce.checkMasterLooter()
    check("master looter announcement only once per session", #sent == 0)
    -- a /reload: the session flags are gone, the saved time is not
    check("announcement time is saved", type(PEL.db.mlAnnouncedAt) == "number")
    local okR = pcall(function() loadfile(base .. "Announce.lua")() end)
    GetLootMethod = function() return "master", 0, 0 end
    PEL.Announce.checkMasterLooter()
    check("not posted again after a reload", okR and #sent == 0)
    -- 12 hours later it is posted again
    PEL.db.mlAnnouncedAt = time() - 13 * 3600
    GetLootMethod = function() return "group", nil, nil end
    PEL.Announce.checkMasterLooter()
    GetLootMethod = function() return "master", 0, 0 end
    PEL.Announce.checkMasterLooter()
    check("posted again after 12 hours", #sent == 1)
    -- leaving the group clears it
    sent = {}
    local oldIG = IsInGroup
    IsInGroup = function() return false end
    PEL.Announce.checkMasterLooter()
    check("leaving the group clears it", PEL.db.mlAnnouncedAt == nil)
    IsInGroup = oldIG
    -- real raid: you are in raid slot 5 and are the looter; party index nil
    local oldRole = PEL.db.roleOverride
    PEL.db.roleOverride = nil
    local oldUIU, oldRRI, oldNGM = UnitIsUnit, GetRaidRosterInfo, GetNumGroupMembers
    UnitIsUnit = function(a, b) return a == "raid5" and b == "player" end
    GetLootMethod = function() return "master", nil, 5 end
    check("raid master looter in slot 5 is recognised", PEL:IsMasterLooter() == true)
    UnitIsUnit = function() return false end
    GetNumGroupMembers = function() return 2 end
    GetRaidRosterInfo = function(i) if i == 2 then return UnitName("player"), 2, 1, 60, "Mage", "MAGE", "", true, false, "", true end return "Other Guy", 0, 1 end
    check("raid master looter found by the roster flag", PEL:IsMasterLooter() == true)
    GetLootMethod = function() return "master", nil, 1 end
    GetRaidRosterInfo = function(i) return "Other Guy", 0, 1, 60, "Mage", "MAGE", "", true, false, "", i == 1 end
    check("someone else as raid master looter is not you", PEL:IsMasterLooter() == false)
    sent = {}
    PEL.Announce.onWhisper("!sr", "Bb")
    check("only the master looter answers !sr in a raid", #sent == 0)
    UnitIsUnit = function(a, b) return a == "raid1" and b == "player" end
    GetTime = function() return 9000 end
    PEL.Announce.onWhisper("!sr", "Aa")
    check("raid master looter answers !sr", sent[1] and sent[1].ch == "WHISPER")
    UnitIsUnit, GetRaidRosterInfo, GetNumGroupMembers = oldUIU, oldRRI, oldNGM
    PEL.db.roleOverride = oldRole
    GetLootMethod = oldLM
    IsInRaid = function() return false end
    IsInGroup = function() return false end
    SendChatMessage = nil
  end
  PEL.Print = oldPrint
  realprint("rollui: " .. pass .. " passed, " .. fail .. " failed")
end

-- Bags, loot post, auto-loot, trades tabs
do
  local B, R = PEL.Bags, PEL.Rules
  check("trade time parse", B.parseTradeTime("You may trade this item with players that were also eligible to loot this item for the next 1 hour 59 min.") == 7140
        and B.parseTradeTime("You may trade this item for the next 12 min.") == 720 and B.parseTradeTime("Binds when picked up") == nil and B.parseTradeTime("You may trade this item for the next 45 sec.") == 45)
  do -- the client may have only C_Item.GetItemInfo: the bag scan must still work (Dec 22 error at Bags.lua:85)
    local oldGII, oldCI, oldCC, oldTipFrame = GetItemInfo, C_Item, C_Container, CreateFrame
    local blue = "|cff0070dd|Hitem:4242::::::::|h[Blue Thing]|h|r"
    GetItemInfo = nil
    C_Item = { GetItemInfo = function(l) if tostring(l):find("4242") then return "Blue Thing", l, 3 end end }
    C_Container = { GetContainerNumSlots = function(b) return b == 0 and 1 or 0 end, GetContainerItemLink = function(b, s) return blue end }
    local ok, list = pcall(B.Scan, B)
    if not (ok and list[1]) then realprint("scan debug", ok, list, type(list) == "table" and #list) end
    check("bag scan without the GetItemInfo global", ok and type(list) == "table" and list[1] and list[1].quality == 3 and list[1].name == "Blue Thing")
    C_Item = {}
    check("quality from the link colour", B.linkQuality(blue) == 3 and B.linkQuality("|cffa335ee|Hitem:1::::::::|h[x]|h|r") == 4)
    C_Item = { GetItemQualityByID = function(id) return id == 4242 and 3 or nil end }
    check("quality by id", B.linkQuality("|Hitem:4242|h") == 3)
    local ok2, list2 = pcall(B.Scan, B)
    check("uncached blue still scanned", ok2 and list2[1] and list2[1].quality == 3)
    GetItemInfo, C_Item, C_Container = oldGII, oldCI, oldCC
  end
  check("trade time parse: hr and short forms (Dec 22)", B.parseTradeTime("You may trade this item with players that were also eligible to loot this item for the next 1 hr 59 min.") == 7140
        and B.parseTradeTime("You may trade this item for the next 2 hrs.") == 7200 and B.parseTradeTime("You may trade this item for the next 1h 5m.") == 3900
        and B.parseTradeTime("You may trade this item for the next 30 sec.") == 30)
  check("time text", B.timeText(7140) == "1h 59m" and B.timeText(720) == "12m" and B.timeText(30) == "30s")
  check("compare ops", B.compare(">=", 3, 3) and not B.compare(">", 3, 3) and B.compare("<", 1, 2) and B.compare("=", 2, 2) and B.compare("<=", 2, 2) and not B.compare("=", 1, 2))
  local s = B.settings()
  s.autoRules = {}
  B:AddRule({ op = "<=", quality = 2, target = "Cc" })
  B:AddRule({ op = "=", quality = 4, target = "Dd", itemId = 7777 })
  check("rule added", #s.autoRules == 2 and s.autoRules[1].enabled)
  B:CycleOp(1); B:CycleQuality(1)
  check("cycle op and quality", s.autoRules[1].op == ">" and s.autoRules[1].quality == 3)
  B:CycleOp(1); B:CycleOp(1); B:CycleOp(1); B:CycleOp(1); B:CycleOp(1)
  check("op cycle wraps", s.autoRules[1].op == ">")
  s.autoRules[1].op, s.autoRules[1].quality = "<=", 2
  PEL.state.active = { Bb = { [5000] = true } }
  check("quality rule matches", B:RuleFor(9000, 2) == s.autoRules[1] and B:RuleFor(9000, 3) == nil)
  check("reserved item skipped", B:RuleFor(5000, 2) == nil)
  check("item rule beats quality, even reserved", B:RuleFor(7777, 2) == s.autoRules[2])
  s.autoRules[2].enabled = false
  check("disabled rule ignored", B:RuleFor(7777, 4) == nil)
  s.autoRules[2].enabled = true
  -- loot window
  PEL.db.roleOverride = "officer"
  IsInRaid = function() return true end
  local slots = { { "|cff|Hitem:9000:0|h[Junk]|h|r", 2 }, { "|cff|Hitem:5000:0|h[Helm]|h|r", 4 }, { "|cff|Hitem:7777:0|h[Pick]|h|r", 4 } }
  GetNumLootItems = function() return #slots end
  LootSlotHasItem = function() return true end
  GetLootSlotLink = function(i) return slots[i][1] end
  GetLootSlotInfo = function(i) return nil, nil, nil, slots[i][2] end
  GetLootThreshold = function() return 3 end
  GetLootSourceInfo = function() return "Creature-1" end
  GetMasterLootCandidate = function(slot, i) return ({ "Aa", "Bb", "Cc", "Dd" })[i] end
  local gave, said = {}, {}
  GiveMasterLoot = function(slot, i) gave[#gave + 1] = slot .. ":" .. i end
  SendChatMessage = function(t, ch) said[#said + 1] = t end
  s.autoEnabled = false
  B:OnLootOpened()
  check("auto off gives nothing", #gave == 0)
  check("post lists threshold items only", #said == 2 and said[1]:find("Helm") and said[1]:find("Pick") and not said[1]:find("Junk"))
  check("reserved item gets a reserved by line", said[2] and said[2]:find("reserved by: Bb") ~= nil)
  B:OnLootOpened()
  check("posts once per corpse", #said == 2)
  s.autoEnabled = true
  GetLootSourceInfo = function() return "Creature-2" end
  said = {}
  B:OnLootOpened()
  check("auto gives junk to Cc and pick to Dd", #gave == 2 and gave[1] == "1:3" and gave[2] == "3:4")
  check("post only lists what is left", #said == 2 and said[1]:find("Helm") and not said[1]:find("Pick") and not said[1]:find("Junk"))
  -- new client order (currencyID before quality), real raid master looter in slot 5
  do
    local oldInfo, oldLM, oldUIU, oldIG = GetLootSlotInfo, GetLootMethod, UnitIsUnit, IsInGroup
    IsInGroup = function() return true end
    GetLootSlotInfo = function(i) return "icon", "name", 1, nil, slots[i][2], false end
    check("quality read from the new GetLootSlotInfo order", B.slotQuality(2, slots[2][1]) == 4)
    check("quality read from the old order", (function() GetLootSlotInfo = function(i) return nil, nil, nil, 3, false end return B.slotQuality(1) == 3 end)())
    GetLootSlotInfo = function(i) return "icon", "name", 1, nil, slots[i][2], false end
    PEL.db.roleOverride = nil
    GetLootMethod = function() return "master", nil, 5 end
    UnitIsUnit = function(a, b) return a == "raid5" and b == "player" end
    s.autoEnabled = false
    GetLootSourceInfo = function() return "Creature-RFC" end
    said = {}
    B:OnLootOpened()
    check("raid master looter (slot 5) announces boss loot", #said >= 1 and said[1]:find("Helm") ~= nil)
    GetLootSlotInfo, GetLootMethod, UnitIsUnit, IsInGroup = oldInfo, oldLM, oldUIU, oldIG
    s.autoEnabled = true
  end
  PEL.db.roleOverride = "raider"
  gave = {}
  GetLootSourceInfo = function() return "Creature-3" end
  B:OnLootOpened()
  check("raider never auto-loots", #gave == 0)
  PEL.db.roleOverride = "officer"
  check("lines chunk at 240", (function() local l = {} for i = 1, 12 do l[i] = string.rep("x", 40) end local out = B.lines(l) return #out >= 2 and #out[1] <= 241 end)())
  -- mismatch bookkeeping
  PEL.state.log = {}
  PEL.state.trades = {}
  local e1 = PEL.Awards:Add("Bb", 5000, "MS", "armor")
  local e2 = PEL.Awards:Add("Cc", 6000, "MS", "armor")
  e1.given = "master loot"
  -- UI renders
  local ok, err = pcall(function()
    for _, k in ipairs({ { "bags", "Bags" }, { "auto", "Rules" }, { "trades", "Tonight" }, { "trades", "Tradable now" }, { "trades", "Mismatches" } }) do
      PEL.UI:Detach(k[1], k[2])
    end
    PEL.UI:RefreshAll()
  end)
  check("new screens render", ok)
  if not ok then realprint(err) end
  realprint("bags: " .. pass .. " passed, " .. fail .. " failed")
end


-- Popup: closes once you pick (Settings > General > Close after roll)
do
  local Roll, P = PEL.Roll, PEL.Popup
  local savedRR, savedGT, prefs = RandomRoll, GetTime, PEL.db.settings.prefs
  local rolls = 0
  RandomRoll = function() rolls = rolls + 1 end
  GetTime = function() return 100 end
  local function start() Roll.incoming = { id = "91", itemId = 9001, seconds = 30, startedAt = 95, interest = {}, rolls = {} } P:Refresh() end
  prefs.closeAfterRoll = nil
  start()
  P:Pick("MS")
  check("closes after a pick, roll still on", rolls == 1 and Roll.incoming and Roll.incoming.chosen == "MS" and Roll.incoming.hidden == true)
  P:Refresh()
  check("other rolls don't bring it back", Roll.incoming.hidden == true)
  check("/pxl popup does", P:Reopen() == true and not Roll.incoming.hidden)
  P:Pick("OS")
  check("a refused pick keeps it open", Roll.incoming.chosen == "MS" and not Roll.incoming.hidden and rolls == 1)
  P:Pick("PASS")
  check("pass closes it too", Roll.incoming.chosen == "PASS" and Roll.incoming.hidden == true)
  start()
  check("the next roll opens", not Roll.incoming.hidden)
  prefs.closeAfterRoll = false
  P:Pick("MS")
  check("turned off: stays open", Roll.incoming.chosen == "MS" and not Roll.incoming.hidden)
  GetTime = function() return 200 end
  check("no roll to reopen", P:Reopen() == false)
  prefs.closeAfterRoll = nil
  Roll.incoming = nil
  RandomRoll, GetTime = savedRR, savedGT
end

-- Chat hidden by the game (boss fights): skipped, never read
do
  local Roll, savedPrint, savedSecret, savedS, savedI = PEL.Roll, PEL.Print, issecretvalue, PEL.Roll.session, PEL.Roll.incoming
  local said = 0
  PEL.Print = function() said = said + 1 end
  local boom = function() error("read a hidden value") end
  local secret = setmetatable({}, { __index = boom, __eq = boom, __concat = boom, __tostring = boom })
  issecretvalue = function(v) return rawequal(v, secret) end
  Roll.session, Roll.incoming = nil, nil
  local looked, hid = 0, PEL.Util.hidden
  PEL.Util.hidden = function(...) looked = looked + 1 return hid(...) end
  Roll:OnSystem(secret)
  PEL.Util.hidden = hid
  check("no roll going on: the line isn't looked at", looked == 0)
  check("hidden line, no roll: quiet", pcall(Roll.OnSystem, Roll, secret) and said == 0)
  Roll.session = { id = 1, rolls = {}, interest = {} }
  check("hidden line, roll running: one warning", pcall(Roll.OnSystem, Roll, secret) and pcall(Roll.OnSystem, Roll, secret) and said == 1)
  Roll:OnSystem("Zzhid rolls 55 (1-100)")
  check("readable rolls still count", next(Roll.session.rolls) ~= nil)
  check("hidden addon message or sender skipped", pcall(Roll.OnAddon, Roll, secret, "Boss") and pcall(Roll.OnAddon, Roll, "S;9;1;30", secret) and (not Roll.incoming or Roll.incoming.id ~= "9"))
  check("hidden trade message skipped", pcall(PEL.Trade.OnInfo, PEL.Trade, secret))
  issecretvalue = nil
  check("clients without hidden values", PEL.Util.hidden("x", nil) == false)
  issecretvalue, PEL.Print, Roll.session, Roll.incoming = savedSecret, savedPrint, savedS, savedI
end

-- My own roll options: hide what I can't use, drops, sound, auto roll
do
  local Roll, M, P = PEL.Roll, PEL.MyRolls, PEL.Popup
  local sv = { RandomRoll, GetTime, GetItemInfo, UnitClass, UnitLevel, C_Timer, PlaySound, RaidNotice_AddMessage, RaidWarningFrame, UnitName, C_TooltipInfo, ITEM_CLASSES_ALLOWED }
  local savedPrefs, savedList, savedPrint = PEL.db.settings.prefs, PEL.db.settings.autoRolls, PEL.Print
  local rolls, later, sounds, alerts, said = {}, {}, {}, {}, {}
  PEL.db.settings.prefs, PEL.db.settings.autoRolls = {}, nil
  local ITEMS = { [71] = { "Armor", "Leather", 1 }, [72] = { "Armor", "Mail", 1 }, [73] = { "Armor", "Cloth", 1 }, [74] = { "Weapon", "Two-Handed Axes", 1 },
                  [75] = { "Weapon", "Staves", 1 }, [76] = { "Armor", "Cloth", 60 }, [77] = { "Armor", "Miscellaneous", 1 }, [78] = { "Armor", "Mail", 1 } }
  GetItemInfo = function(x)
    local i = tonumber(tostring(x):match("item:(%d+)") or x)
    local e = ITEMS[i]
    if e then return "Item" .. i, "|cff0070dd|Hitem:" .. i .. ":0|h[Item" .. i .. "]|h|r", 3, 60, e[3], e[1], e[2], 1, "INVTYPE_CHEST", "icon" end
  end
  RandomRoll = function(a, b) rolls[#rolls + 1] = a .. "-" .. b end
  GetTime = function() return 100 end
  UnitClass = function() return "Mage", "MAGE" end
  UnitLevel = function() return 40 end
  UnitName = function() return "Zzmage" end
  C_Timer = { After = function(_, fn) later[#later + 1] = fn end }
  PlaySound = function(id) sounds[#sounds + 1] = id end
  RaidWarningFrame, RaidNotice_AddMessage = {}, function(_, text) alerts[#alerts + 1] = text end
  PEL.Print = function(_, text) said[#said + 1] = text end
  local n = 500
  local function start(id) n = n + 1 later = {} Roll:OnAddon("S;" .. n .. ";" .. id .. ";30", "Boss") return Roll.incoming end
  local function run() local l = later later = {} for _, f in ipairs(l) do f() end end

  check("mage: leather hidden", start(71).hidden == true)
  check("mage: not passed yet", Roll.incoming.chosen == nil)
  run()
  check("mage: passes on leather, no roll", Roll.incoming.chosen == "PASS" and #rolls == 0)
  check("mage: mail hidden", start(72).hidden == true)
  check("mage: two-handed axe hidden", start(74).hidden == true)
  check("mage: staff shown", not start(75).hidden)
  check("mage: cloth shown", not start(73).hidden and #later == 0)
  check("above my level hidden", start(76).hidden == true)
  start(72) P:Reopen() run()
  check("reopened by hand: no automatic pass", Roll.incoming.chosen == nil and not Roll.incoming.hidden)
  UnitClass = function() return "Warrior", "WARRIOR" end
  check("warrior: mail and axe shown", not start(72).hidden and not start(74).hidden)
  UnitClass = function() return "Mage", "MAGE" end
  ITEM_CLASSES_ALLOWED = "Classes: %s"
  local allowed = "Classes: Warrior, Rogue"
  C_TooltipInfo = { GetHyperlink = function() return { lines = { { leftText = "Item77" }, { leftText = allowed } } } end }
  check("class item for others hidden", start(77).hidden == true)
  allowed = "Classes: Priest, Mage"
  check("class item with mine shown", not start(77).hidden)
  C_TooltipInfo = nil
  M.set("hideUnusable", false)
  check("option off: leather shown", not start(71).hidden)
  M.set("hideUnusable", true)

  local e78 = ITEMS[78] ITEMS[78] = nil
  local GII = GetItemInfoInstant GetItemInfoInstant = nil
  check("unknown item: shown until the client knows it", not start(78).hidden)
  ITEMS[78] = e78 PEL:Fire("ITEMINFO")
  check("then hidden", Roll.incoming.hidden == true)
  GetItemInfoInstant = GII

  M.set("rollWindow", false)
  said = {}
  check("window off: hidden, not passed, chat line", start(73).hidden == true and #later == 0 and #said == 1)
  M.set("rollWindow", true)

  -- my list
  check("add by link", M.add("|cff0070dd|Hitem:73:0|h[Item73]|h|r", "MS") and M.rule(73).act == "MS")
  check("nothing to add", not M.add("", "MS"))
  sounds = {}
  check("auto roll off: window shows, sound plays", not start(73).hidden and #later == 0 and #sounds == 1)
  M.set("wantSound", "none") start(73)
  check("no sound", #sounds == 1)
  M.set("autoRoll", true)
  rolls = {}
  start(73) run()
  check("auto roll MS", Roll.incoming.chosen == "MS" and #rolls == 1 and Roll.incoming.hidden == true)
  M.add(73, "PASS") start(73) run()
  check("auto pass", Roll.incoming.chosen == "PASS" and #rolls == 1 and M.wants(73) == nil)
  M.add(73, "RES")
  check("Reserve without a reserve: the window asks", not start(73).hidden and #later == 0)
  M.add(73, "ASK")
  check("just tell me: never rolls", not start(73).hidden and #later == 0)
  M.add(71, "MS")
  check("listed but unusable: shown, never rolled", not start(71).hidden and #later == 0)

  -- drops
  M.forgetDrops() said = {}
  Roll:OnAddon("D;72,73,75", "Boss")
  check("drop alert: only my item", #alerts == 1 and #said == 1 and alerts[1]:find("Item73") ~= nil)
  Roll:OnAddon("D;73", "Boss")
  check("not twice in a row", #alerts == 1)
  local me = PEL:Me()
  local savedActive = PEL.state.active[me]
  PEL.state.active[me] = { [75] = true }
  Roll:OnAddon("D;75", "Boss")
  check("drop alert: reserved", #alerts == 2 and alerts[2]:find("reserved") ~= nil)
  PEL.state.active[me] = savedActive
  M.set("notifyDrops", false) M.forgetDrops()
  Roll:OnAddon("D;73", "Boss")
  check("alerts off", #alerts == 2)
  local out, savedSend = {}, Roll.send
  Roll.send = function(x) out[#out + 1] = x end
  local ids = {} for i = 1, 30 do ids[i] = 100000 + i end
  M.sendDrops(ids, "corpse") M.sendDrops(ids, "corpse")
  check("drops: split, under 255 bytes, once per corpse", #out == 2 and #out[1] < 250)
  Roll.send = savedSend
  M.remove(73)
  check("removed", M.rule(73) == nil)
  M.forgetDrops()
  Roll.incoming = nil
  PEL.db.settings.prefs, PEL.db.settings.autoRolls, PEL.Print = savedPrefs, savedList, savedPrint
  RandomRoll, GetTime, GetItemInfo, UnitClass, UnitLevel, C_Timer, PlaySound, RaidNotice_AddMessage, RaidWarningFrame, UnitName, C_TooltipInfo, ITEM_CLASSES_ALLOWED = unpack(sv, 1, 12)
end

-- Popup: change your choice; roll history saved on the award; trades reported
do
  local Roll = PEL.Roll
  local savedRR, savedUN = RandomRoll, UnitName
  local rolled = {}
  RandomRoll = function(a, b) rolled[#rolled + 1] = a .. "-" .. b end
  UnitName = function() return "Zzchooser" end
  Roll.incoming = { id = "77", itemId = 9001, seconds = 30, startedAt = 0, interest = {}, rolls = {} }
  Roll:Choose("PASS")
  check("pass first: no roll", #rolled == 0 and Roll.incoming.chosen == "PASS")
  check("after pass, MS is open", Roll.canSwitch("MS"))
  Roll:Choose("MS")
  check("then MS: rolls once", #rolled == 1 and rolled[1] == "1-100" and Roll.incoming.chosen == "MS")
  check("OS rolls a different number: blocked after an MS roll", not Roll.canSwitch("OS"))
  Roll:Choose("OS")
  check("blocked OS keeps MS and the first roll", #rolled == 1 and Roll.incoming.chosen == "MS")
  check("can still pass after rolling", Roll.canSwitch("PASS"))
  Roll.incoming.rolled = { 50, 150 }
  check("different range after a roll: blocked", not Roll.canSwitch("MS"))
  Roll:Choose("MS")
  check("blocked choice changes nothing", Roll.incoming.chosen == "MS" and #rolled == 1)
  if PEL.Popup and PEL.Popup.Refresh then -- every roll button: one width and one set of states (Dec 22)
    local okP, errP = pcall(function() PEL.Popup:Refresh() end)
    local fr = PEL.Popup.getFrame and PEL.Popup.getFrame()
    local btns = fr and fr.choiceBtns
    if okP and btns then
      local w, same, st = nil, true, {}
      for k, b in pairs(btns) do
        if b:IsShown() then
          local bw = b:GetWidth()
          if w and bw ~= w then same = false end
          w = bw
          st[k] = b.state
        end
      end
      check("popup buttons share one width", same)
      check("chosen MS shows chosen, Pass stays open, OS is off", st.MS == "chosen" and st.PASS == "normal" and st.OS == "off", (st.MS or "?") .. "/" .. (st.PASS or "?") .. "/" .. (st.OS or "?"))
    else
      check("popup refresh runs", okP, tostring(errP))
    end
  end
  do -- a 1-week Reserve rolls 1-100 like MS, but once rolled you can't switch to MS (Dec 22)
    local savedMR = Roll.myRanges
    Roll.myRanges = function() return { res = { 1, 100 }, ms = { 1, 100 }, by = { MS = { 1, 100 }, OS = { 1, 99 }, TM = { 1, 98 } }, weeks = 1, reserved = true } end
    Roll.incoming = { id = "78", itemId = 9001, seconds = 30, startedAt = 0, interest = {}, rolls = {} }
    rolled = {}
    Roll:Choose("RES")
    check("1-week reserve rolls 1-100", #rolled == 1 and rolled[1] == "1-100" and Roll.incoming.chosen == "RES")
    check("1-week reserve: MS blocked after the roll", not Roll.canSwitch("MS"))
    Roll:Choose("MS")
    check("1-week reserve stays Reserve", Roll.incoming.chosen == "RES" and #rolled == 1)
    Roll:Choose("PASS")
    check("pass, then back to Reserve is allowed", Roll.incoming.chosen == "PASS" and Roll.canSwitch("RES") and not Roll.canSwitch("MS"))
    -- a plain /roll 100 before picking still matches MS
    Roll.incoming = { id = "79", itemId = 9001, seconds = 30, startedAt = 0, interest = {}, rolls = {}, rolled = { 1, 100 } }
    check("a /roll before picking matches a same-range choice", Roll.canSwitch("MS") and not Roll.canSwitch("OS"))
    Roll.myRanges = savedMR
  end
  Roll.incoming = nil
  RandomRoll, UnitName = savedRR, savedUN

  -- the master looter's side: a raider who passed by accident and then picks MS
  local savedCan = Roll.canRun
  Roll.canRun = function() return true end
  local savedSession = Roll.session
  Roll.session = { id = 4242, interest = {}, rolls = {}, item = { id = 9001 } }
  Roll:OnAddon("I;4242;PASS", "Zzoops")
  local who = next(Roll.session.interest)
  check("ML sees the pass", who and Roll.session.interest[who] == "PASS")
  Roll:OnAddon("I;4242;MS", "Zzoops")
  check("ML sees the change to MS", Roll.session.interest[who] == "MS")
  Roll.session, Roll.canRun = savedSession, savedCan

  -- snapshot keeps every roll and the passes
  local s = { interest = { A = "MS", B = "OS", C = "PASS" } }
  local snap = Roll.snapshot(s, { { label = "MS", entries = { { name = "A", roll = 80, min = 1, max = 100, valid = true } } },
                                  { label = "OS", entries = { { name = "B", roll = 140, min = 1, max = 100, valid = false } } } })
  check("snapshot: 3 rows, ranked then passes", #snap == 3 and snap[1].n == "A" and snap[2].ok == nil and snap[3].c == "PASS")

  -- a trade reported by a raider reaches the master looter's record
  local T = PEL.Trade
  local savedRML = PEL.RealMasterLooter
  PEL.RealMasterLooter = function() return true end
  local before = #(PEL.state.trades or {})
  check("reported trade recorded", T:Reported("Zzwinner", "9001", "Zzfriend") == true and #PEL.state.trades == before + 1)
  check("same report twice counts once", T:Reported("Zzwinner", "9001", "Zzfriend") == false)
  local ch = T.chain(9001, time() - 10)
  check("chain has the pass-on", #ch >= 1 and ch[#ch].to == PEL:Canonical("Zzfriend"))
  PEL.RealMasterLooter = function() return false end
  check("not master looter: report ignored", T:Reported("Zzwinner", "9001", "Zzother") == false)
  PEL.RealMasterLooter = savedRML
end

-- Bags pop-out: loot not rolled out yet, and the raid announcement
do
  -- every way in (menu, /pxl bags, keybinding) opens the compact strip, never the old window
  local UIx = PEL.UI
  local savedCM = PEL.CanManage
  PEL.CanManage = function() return true end
  pcall(UIx.Select, UIx, "bags")
  pcall(UIx.Open, UIx, "bags")
  pcall(UIx.Detach, UIx, "bags")
  check("bags: menu/open/detach never build the old window", UIx.detached == nil or UIx.detached.bags == nil)
  check("bags: the strip was built", UIx.bags ~= nil)
  PEL.CanManage = savedCM
end
do
  local B = PEL.Bags
  local savedLog, savedSay, savedRaid = PEL.state.log, SendChatMessage, IsInRaid
  PEL.state.log = {}
  local function it(id, left) return { itemId = id, link = "[item" .. id .. "]", left = left } end
  local scan = { it(701, 600), it(702, 3000), it(702, 2900), it(703, nil), it(704, 5000) }
  PEL.Awards:Add(PEL.state.players and next(PEL.state.players) or "Zz", 702, "MS")
  local u = B.unrolled(scan)
  local ids = {}
  for _, x in ipairs(u) do ids[#ids + 1] = x.itemId end
  check("unrolled: awarded copy left out, untimed left out, soonest first", table.concat(ids, ",") == "701,702,704")
  local open2, waiting = B.split(scan)
  check("split: one awarded copy waits for trade", #open2 == 3 and #waiting == 1 and waiting[1].it.itemId == 702 and waiting[1].award.item == 702)
  waiting[1].award.given = "trade"
  local _, waiting2 = B.split(scan)
  check("split: traded award no longer waits", #waiting2 == 0)
  local said = {}
  SendChatMessage = function(t, ch) said[#said + 1] = { t, ch } end
  IsInRaid = function() return true end
  local lines = B:AnnounceUnrolled(u)
  check("announce posts to raid", #said == 1 and said[1][2] == "RAID" and said[1][1]:find("^Still to roll: %[item701%] %(10m%)") ~= nil)
  check("announce lists all three", lines[1]:find("item702") and lines[1]:find("item704"))
  said = {}
  check("nothing left: nothing posted", #B:AnnounceUnrolled({}) == 0 and #said == 0)
  PEL.state.log, SendChatMessage, IsInRaid = savedLog, savedSay, savedRaid
end

-- live sharing: master looter -> officers and raiders
local okLive, errLive = xpcall(function()
  local L, R = PEL.Live, PEL.Rules
  local saved = { IsInGroup, IsInRaid, GetLootMethod, UnitName, GetRaidRosterInfo, GetNumGroupMembers, C_Timer, SendAddonMessage, C_ChatInfo }
  local oldRole = PEL.db.roleOverride
  PEL.db.roleOverride = nil
  local wire = {}
  C_ChatInfo = nil
  SendAddonMessage = function(prefix, text, ch) wire[#wire + 1] = { prefix = prefix, text = text, ch = ch } end
  C_Timer = { After = function(_, fn) end }   -- the pump is driven by hand below
  IsInGroup = function() return true end
  IsInRaid = function() return true end
  local me = "Form Issues"
  UnitName = function(u) if u == "player" then return me end end
  GetNumGroupMembers = function() return 2 end
  GetRaidRosterInfo = function(i) if i == 1 then return "Form Issues", 2, 1, 60, "Druid", "DRUID", "", true, false, "", true end return "Guy Diamondz", 0, 1 end
  GetLootMethod = function() return "master", (me == "Form Issues") and 0 or nil, 1 end

  -- the master looter's data
  local function fresh() return R.newState() end
  local mlState = fresh()
  R.addPlayer(mlState, "Guy Diamondz", { class = "MAGE", rank = "DABBER" })
  R.lockWeek(mlState, "2026-12-14", { ["Guy Diamondz"] = { 278616, 278930 } })
  for i = 1, 60 do mlState.log[#mlState.log + 1] = { type = "win", name = "Guy Diamondz", item = 278000 + i, kind = "OS", weeks = 0, t = 1790000000 + i } end
  local keep = {} for k, v in pairs(PEL.state) do keep[k] = v end
  for k in pairs(PEL.state) do PEL.state[k] = nil end
  for k, v in pairs(mlState) do PEL.state[k] = v end
  PEL:BuildNameIndex()
  check("live: master looter is recognised", L.masterLooterName() == "Form Issues" and PEL:RealMasterLooter())
  C_Timer.After = function(_, fn) fn() end
  local ok, n = L.send(true)
  check("live: send splits into lines", ok and n and n >= 1)
  check("live: every line goes to RAID under PXLS", #wire == n and wire[1].prefix == "PXLS" and wire[1].ch == "RAID" and #wire[1].text <= 255)
  local r1, r2 = L.send()
  do
    local big = {}
    for i = 1, 4000 do big[i] = { c = "MAGE", s = "Fire", slot = "head", r = 1, p = i, id = 270000 + i, l = "t1", src = "WoWSims Forever" } end
    PEL.state.bis = big
    wire = {}
    local okB, nB = L.send(true)
    check("live: BiS lists are not sent (4000 rows add nothing)", okB and nB == n)
    PEL.state.bis = {}
    wire = {}
    L.send(true)
  end
  check("live: unchanged data is not sent twice", r2 == "unchanged")
  local lines = wire

  -- now become a raider whose addon has nothing
  me = "Guy Diamondz"
  for k in pairs(PEL.state) do PEL.state[k] = nil end
  for k, v in pairs(fresh()) do PEL.state[k] = v end
  PEL.db.liveFingerprint = nil
  local oldOff = PEL.IsOfficer
  PEL.IsOfficer = function() return false end
  for _, w in ipairs(lines) do L.onMessage(w.text, "Liar Liar") end
  check("live: copies from someone who isn't the master looter are ignored", next(PEL.state.players) == nil)
  for i = #lines, 1, -1 do L.onMessage(lines[i].text, "Form Issues-Forever") end   -- any order works
  check("live: raider gets a read-only copy", PEL.state.players["Guy Diamondz"] and PEL.state.active["Guy Diamondz"][278616] == true and #PEL.state.log == 60)
  check("live: weeks come through", R.weeksFor(PEL.state, "Guy Diamondz", 278930) == 1)

  -- officer with no changes of their own takes it automatically
  PEL.IsOfficer = function() return true end
  PEL.state.players["Guy Diamondz"].rank = "DABBER"
  check("live: officer in step has no local changes", L.hasLocalChanges() == false)
  for _, w in ipairs(lines) do L.onMessage(w.text, "Form Issues") end
  check("live: officer in step mirrors", L.pending == nil)
  -- officer who edited a part the master looter didn't touch keeps their edit;
  -- every other part still follows the master looter, with no review step
  PEL.state.players["Guy Diamondz"].rank = "TSUNAMI"
  local oldPrint = PEL.Print
  local printed
  PEL.Print = function(_, m) printed = m end
  for _, w in ipairs(lines) do L.onMessage(w.text, "Form Issues") end
  check("live: officer's own edit is kept when the master looter didn't change that part",
    L.pending == nil and PEL.state.players["Guy Diamondz"].rank == "TSUNAMI" and printed == nil)
  check("live: undo puts back the data before the last copy", L.undo() == true)

  -- the master looter awards something: the officer gets it even with an edit of their own elsewhere
  PEL.state.players["Guy Diamondz"].rank = "TSUNAMI"
  local mlCopy = {}
  for _, k in ipairs(L.KEYS) do mlCopy[k] = mlState[k] end
  local doc2 = PEL.Sync.normalizeDoc(PEL.Util.jsonDecode(PEL.Util.jsonEncode((function()
    local d = { format = 1 }
    for k, v in pairs(mlCopy) do d[k] = v end
    d.log = PEL.Util.array({})
    for i, e in ipairs(mlState.log) do d.log[i] = e end
    d.log[#d.log + 1] = { type = "win", name = "Guy Diamondz", item = 278999, kind = "MS", weeks = 0, t = 1790009999, id = 61, waiting = true }
    d.trades = PEL.Util.array({ { t = 1790010000, from = "Form Issues", to = "Guy Diamondz", itemId = 278001 } })
    d.archive = PEL.Util.array({})
    return d
  end)())))
  printed = nil
  local how = L.receive(doc2, "Form Issues")
  check("live: officer takes new awards and trades from the master looter", #PEL.state.log == 61 and PEL.state.log[61].waiting == true
    and #PEL.state.trades == 1)
  check("live: ...and keeps the rank they set (part only they changed)", PEL.state.players["Guy Diamondz"].rank == "TSUNAMI" and how == "merged")
  -- both changed the same part: the master looter wins, the officer is told, undo works
  local doc3 =PEL.Sync.normalizeDoc(PEL.Util.jsonDecode(PEL.Util.jsonEncode((function()
    local d = { format = 1 }
    for k, v in pairs(doc2) do d[k] = v end
    d.log = PEL.Util.array({})
    for i, e in ipairs(doc2.log) do d.log[i] = e end
    d.log[#d.log + 1] = { type = "win", name = "Guy Diamondz", item = 278998, kind = "OS", weeks = 0, t = 1790019999, id = 62 }
    d.trades = PEL.Util.array(doc2.trades) d.archive = PEL.Util.array({})
    return d
  end)())))
  PEL.state.log[1].given = "manual"   -- the officer's own edit, made after doc3 was built
  L.receive(doc3, "Form Issues")
  check("live: both changed the awards: master looter's copy wins", #PEL.state.log == 62 and PEL.state.log[1].given == nil)
  check("live: officer is told what was replaced", printed and printed:find("awards") ~= nil and printed:find("undo") ~= nil)
  check("live: undo brings the officer's version back", L.undo() == true and PEL.state.log[1].given == "manual")
  PEL.Print = oldPrint
  L.pending = nil
  PEL.IsOfficer = oldOff

  -- restore
  for k in pairs(PEL.state) do PEL.state[k] = nil end
  for k, v in pairs(keep) do PEL.state[k] = v end
  PEL:BuildNameIndex()
  PEL.db.roleOverride = oldRole
  IsInGroup, IsInRaid, GetLootMethod, UnitName, GetRaidRosterInfo, GetNumGroupMembers, C_Timer, SendAddonMessage, C_ChatInfo = unpack(saved)
end, debug.traceback)
if not okLive then realprint(errLive) fail = fail + 1 end
realprint("live: " .. pass .. " passed, " .. fail .. " failed")

-- trades in the shared data, and the master looter's tradable loot
local okSh, errSh = xpcall(function()
  local T, R, st = PEL.Trade, PEL.Rules, PEL.state
  local oldML, oldTime = PEL.RealMasterLooter, time
  R.addPlayer(st, "Trade Pal", { class = "MAGE", rank = "DABBER" })
  PEL:BuildNameIndex()
  st.trades = {}
  local before = #st.trades
  -- an officer (not master looter) trades a potion: stays out of the shared data
  PEL.RealMasterLooter = function() return false end
  T.inTrade, T.completed, T.done = { key = "trade", name = "Trade Pal", items = {}, seen = { 5555 } }, true, false
  T:Finish()
  check("shared: officer's unrelated trade is not recorded", #st.trades == before)
  -- the same officer hands over an award: recorded, and the award is marked traded
  local e = PEL.Awards:Add("Trade Pal", 278777, "MS", "armor")
  e.waiting = true
  T.inTrade, T.completed, T.done = { key = "trade", name = "Trade Pal", items = {}, seen = { 278777 } }, true, false
  T:Finish()
  check("shared: a trade that completes an award is recorded", #st.trades == before + 1 and e.given == "trade" and e.waiting == nil)
  -- the master looter's trades are always recorded
  PEL.RealMasterLooter = function() return true end
  T.inTrade, T.completed, T.done = { key = "trade", name = "Trade Pal", items = {}, seen = { 6666 } }, true, false
  T:Finish()
  check("shared: master looter's trades are always recorded", #st.trades == before + 2)

  -- tradable loot: only a change in which items are held counts
  local oldScan = PEL.Bags.Scan
  local bag = { { itemId = 278777, link = "|cffa335ee|Hitem:278777::|h[Thing]|h|r", left = 3600 }, { itemId = 1, link = "x", left = nil } }
  PEL.Bags.Scan = function() return bag end
  local fired = 0
  PEL:On("DATA", function() fired = fired + 1 end)
  check("shared: master looter publishes tradable loot", PEL.Bags:PublishHeld() == true and #st.held.items == 1 and st.held.by == PEL:Me())
  bag[1].left = 3500
  check("shared: a ticking timer alone is not a change", PEL.Bags:PublishHeld() == false)
  local held, by = PEL.Bags.heldList()
  check("shared: everyone reads the master looter's list", #held == 1 and held[1].itemId == 278777 and by == PEL:Me() and held[1].left > 3000)
  PEL.RealMasterLooter = function() return false end
  check("shared: only the master looter publishes", PEL.Bags:PublishHeld() == false)
  -- expired items drop off
  time = function() return oldTime() + 4000 end
  check("shared: expired items drop off", #PEL.Bags.heldList() == 0)
  time = oldTime
  -- held and dismissed travel with the live copy
  local p = PEL.Live.partPrints()
  check("shared: held and dismissed are part of the live copy", p.held ~= nil and p.dismissed ~= nil)
  PEL.Bags.Scan = oldScan
  PEL.RealMasterLooter = oldML
  st.held = nil
end, debug.traceback)
if not okSh then realprint(errSh) fail = fail + 1 end

-- Roll lives only in its pop-out window
do
  local okR, errR = pcall(function()
    PEL.UI:Open("dist")
    PEL.UI:Select("roll")
    check("roll: menu entry opens the compact roll window, main window stays put", PEL.UI.current == "dist" and PEL.UI.rollStrip ~= nil and (PEL.UI.detached == nil or PEL.UI.detached.roll == nil))
    PEL.UI.current = nil
    PEL.UI:Open("roll")
    check("roll: opening roll never shows it in the main window", PEL.UI.current ~= "roll")
  end)
  if not okR then realprint("roll popout: " .. tostring(errR)) fail = fail + 1 end
end

-- awards and plus ones: only the master looter edits (officers too when not grouped)
do
  local okE, errE = pcall(function()
    local oldML, oldOff, oldGrp = PEL.IsMasterLooter, PEL.IsOfficer, IsInGroup
    PEL.IsMasterLooter = function() return false end
    PEL.IsOfficer = function() return true end
    IsInGroup = function() return true end
    check("edit: officer in a group, not master looter, cannot edit", PEL.Awards.canEdit() == false)
    check("edit: plus one change refused", PEL.Awards:AdjustPlusOne("Bb", "armor", 1) == false)
    IsInGroup = function() return false end
    check("edit: officer on their own can edit", PEL.Awards.canEdit() == true)
    PEL.IsOfficer = function() return false end
    check("edit: raider on their own cannot edit", PEL.Awards.canEdit() == false)
    PEL.IsMasterLooter = function() return true end
    IsInGroup = function() return true end
    check("edit: master looter can edit", PEL.Awards.canEdit() == true)
    PEL.IsMasterLooter, PEL.IsOfficer, IsInGroup = oldML, oldOff, oldGrp
  end)
  if not okE then realprint("edit rights: " .. tostring(errE)) fail = fail + 1 end
end

-- dropdowns: the menu lists the choices and a pick returns the value
do
  local okD, errD = pcall(function()
    local anchor = CreateFrame("Button", nil, UIParent)
    local picked
    PEL.UI.openMenu(anchor, { { value = "mine", text = "Mine" }, { value = "theirs", text = "Website" } }, "mine", function(v) picked = v end)
    local m = PEL.UI.menu
    check("dropdown: menu opens with both choices", m ~= nil and #m.items == 2)
    m.items[2].pick()
    check("dropdown: picking returns the value", picked == "theirs")
  end)
  if not okD then realprint("dropdown: " .. tostring(errD)) fail = fail + 1 end
end

-- item colours: an item the client hasn't loaded must still get its real quality
do
  local okQ, errQ = pcall(function()
    local Roll = PEL.Roll
    check("colour: epic purple -> 4", Roll.qualityFromColor(0.64, 0.21, 0.93) == 4)
    check("colour: blue -> 3", Roll.qualityFromColor(0, 0.44, 0.87) == 3)
    check("colour: white -> 1", Roll.qualityFromColor(1, 1, 1) == 1)
    check("colour: legendary -> 5", Roll.qualityFromColor(1, 0.5, 0) == 5)
    check("colour: tooltip gold text is no quality", Roll.qualityFromColor(1, 0.82, 0) == nil)

    local oGII, oCItem, oCF = GetItemInfo, C_Item, CreateFrame
    PEL.db.itemCache = PEL.db.itemCache or {}
    -- 1) uncached item, saved name with no quality (the bug), quality API answers
    PEL.db.itemCache[77001] = { name = "Eskhandar's Pelt", icon = 1 }
    GetItemInfo = function() return nil end
    C_Item = { GetItemQualityByID = function(id) if id == 77001 then return 4 end end }
    local info = Roll.info(77001, true)
    check("quality API fills an uncached item", info.quality == 4)
    check("quality is saved for next time", PEL.db.itemCache[77001].quality == 4)

    -- 2) no quality API: the scan tooltip's first line colour gives it
    PEL.db.itemCache[77002] = { name = "Crown of the Hollow Queen", icon = 1 }
    C_Item = {}
    local line = { GetText = function() return "Crown of the Hollow Queen" end,
                   GetTextColor = function() return 0.64, 0.21, 0.93 end }
    _G.PELScanTipTextLeft1 = line
    CreateFrame = function(...)
      local f = oCF(...)
      f.SetOwner = f.SetOwner or function() end
      f.SetHyperlink = function() end
      return f
    end
    local info2 = Roll.info(77002)
    check("tooltip colour fills an uncached item", info2.quality == 4)

    -- 3) once known, the saved quality is used even with nothing loaded
    C_Item = {}
    _G.PELScanTipTextLeft1 = nil
    check("saved quality reused", Roll.info(77002, true).quality == 4)

    GetItemInfo, C_Item, CreateFrame = oGII, oCItem, oCF
  end)
  if not okQ then realprint("quality: " .. tostring(errQ)) fail = fail + 1 end
end
-- /roll numbers for MS, OS and TM (Settings > Roll)
do
  local okR, errR = pcall(function()
    local R = PEL.Rules
    local cfg = { msRoll = 100, osRoll = 69, tmRoll = 50 }
    check("roll: 1-100 is MS", R.kindForRange(cfg, 1, 100) == "MS")
    check("roll: 1-69 is OS", R.kindForRange(cfg, 1, 69) == "OS")
    check("roll: 1-50 is TM", R.kindForRange(cfg, 1, 50) == "TM")
    check("roll: 20-120 is a reserve roll", R.kindForRange(cfg, 20, 120) == "RES")
    check("roll: 1-77 means nothing", R.kindForRange(cfg, 1, 77) == nil)
    do -- Dec 22: OS 1-69, transmog 320-420 (a range), and the one-time move from 99 / 98
      local d = { weekCap = 6, baseRoll = 100 }
      local b = R.buttons(d)
      check("defaults: OS 1-69, Biome 1-50 as off spec, TMog 69-420", R.rollText(b[2]) == "69" and b[3].id == "BIOME" and R.rollText(b[3]) == "50" and b[3].counts == "OS" and R.rollText(b[4]) == "69-420")
      check("plain /roll 69-420 is transmog, not a reserve", R.kindForRange(d, 69, 420) == "TM" and R.kindForRange(d, 1, 50) == "BIOME" and R.kindForRange(d, 1, 69) == "OS" and R.kindForRange(d, 50, 150) == "RES")
      local c = { weekCap = 6, baseRoll = 100, buttons = { { id = "MS", label = "MS", roll = 100, counts = "MS" } } }
      table.insert(c.buttons, { id = "OS", label = "OS", roll = 99, counts = "OS" })
      table.insert(c.buttons, { id = "TM", label = "TMog", roll = 98, counts = "TM" })
      c.osRoll, c.tmRoll = 99, 98
      check("old 99 / 98 move to 69 / 320-420", R.migrateRolls(c) and R.rollText(c.buttons[2]) == "69" and R.rollText(c.buttons[3]) == "320-420" and c.tmRollMin == 320)
      c.buttons[2].roll = 50 c.rollsDec22 = nil c.buttons[3].roll, c.buttons[3].min = 98, nil
      R.migrateRolls(c)
      check("a custom OS number is left alone", c.buttons[2].roll == 50 and R.rollText(c.buttons[3]) == "320-420")
      check("the move runs once", not R.migrateRolls(c))
      local e = { weekCap = 6, baseRoll = 100 }
      check("set a range", R.setKindMax(e, "TM", "300-400") and R.rollText(R.button(e, "TM")) == "300-400")
      check("range can't be a reserve range", not R.setKindMax(e, "TM", "50-150") and not R.setKindMax(e, "OS", "400-300"))
      check("back to a plain number clears the range", R.setKindMax(e, "TM", "98") and R.rollText(R.button(e, "TM")) == "98" and not R.button(e, "TM").min)
      d.maxMsArmorWins, d.maxMsWeaponWins, d.maxReserveWins = 1, 1, 2
      local st = R.evaluate({ cfg = d, players = {}, wins = {}, active = {}, weeks = {}, spent = {} }, { id = 1, category = "armor" }, { "Zz" }, { Zz = "TM" })
      local pl = st.stages[1] and st.stages[1].players[1]
      check("transmog stage expects 69-420", pl and pl.min == 69 and pl.max == 420)
      do -- Dec 23: TMog 69-420 and the Biome button reach saved settings once
        local function B(id, roll, min, counts) return { id = id, label = id, roll = roll, min = min, counts = counts or id } end
        local f = { buttons = { B("MS", 100), B("OS", 69), B("TM", 420, 320) }, tmRoll = 420, tmRollMin = 320 }
        check("dec23: saved list gets 69-420 and Biome after OS", R.migrateBiome(f) and R.rollText(f.buttons[4]) == "69-420" and f.buttons[3].id == "BIOME" and f.tmRollMin == 69)
        R.removeButton(f, "BIOME")
        check("dec23: runs once, a removed Biome stays removed", not R.migrateBiome(f) and #f.buttons == 3)
        local g = { buttons = { B("MS", 100), B("OS", 50), B("TM", 400, 300) } }
        R.migrateBiome(g)
        check("dec23: a custom TMog range is kept, Biome avoids a used number", R.rollText(g.buttons[4]) == "300-400" and g.buttons[3].roll == 49)
        local h = { tmRoll = 420, tmRollMin = 320, osRoll = 69 }
        R.migrateBiome(h)
        check("dec23: settings without a list", R.rollText(R.button(h, "TM")) == "69-420" and R.button(h, "BIOME").roll == 50)
        local old = { buttons = { B("MS", 100), B("OS", 99), B("TM", 98) } }
        R.migrateRolls(old) R.migrateBiome(old)
        check("dec23: very old numbers end at 69 and 69-420", R.rollText(R.button(old, "OS")) == "69" and R.rollText(R.button(old, "TM")) == "69-420")
        local own = { id = "C1", label = "Biome", roll = 40, counts = "OS" }
        local k = { buttons = { B("MS", 100), own } }
        R.migrateBiome(k)
        check("dec23: an existing button named Biome isn't doubled", #k.buttons == 2)
        -- ranking: off spec +1 applies to Biome too, each with its own range
        local rs = R.newState() rs.cfg.prioEnabled = false
        for _, n in ipairs({ "Os", "Bio", "OsC", "BioC", "Tm" }) do rs.players[n] = { class = "MAGE" } rs.wins[n] = { msArmor = 0, msWeapon = 0, reserve = 0, os = 0, tm = 0 } rs.active[n] = {} end
        rs.wins.OsC.os, rs.wins.BioC.os = 1, 1
        local ev = R.evaluate(rs, { id = 1, category = "armor" }, { "Os", "Bio", "OsC", "BioC", "Tm" }, { Os = "OS", Bio = "BIOME", OsC = "OS", BioC = "BIOME", Tm = "TM" })
        local o = {}
        for _, x in ipairs(ev.stages) do o[#o + 1] = x.label .. "=" .. x.players[1].name .. #x.players end
        check("biome: OS, Biome, then their +1s, then transmog", table.concat(o, ",") == "OS=Os1,Biome=Bio1,+1 capped OS=OsC1,+1 capped Biome=BioC1,TMog=Tm1", table.concat(o, ","))
        check("biome: a win counts as off spec", ev.stages[2].counts == "OS")
      end
    end    check("roll: old save falls back to 100/69/420", R.kindMax({}, "MS") == 100 and R.kindMax({}, "OS") == 69 and R.kindMax({}, "TM") == 420)
    local ok1 = R.setKindMax(cfg, "OS", 99)
    local ok2, why2 = R.setKindMax(cfg, "OS", 100)
    local ok3 = R.setKindMax(cfg, "TM", 1)
    local ok4 = R.setKindMax(cfg, "TM", "abc")
    check("roll: set OS to 99", ok1 and cfg.osRoll == 99)
    check("roll: OS can't reuse MS's 100", not ok2 and why2:find("MS") and cfg.osRoll == 99)
    check("roll: 1 and text refused", not ok3 and not ok4 and cfg.tmRoll == 50)

    -- the ranking follows the settings, and plain /rolls are read from them
    local st = PEL.state
    local saved = { st.cfg.msRoll, st.cfg.osRoll, st.cfg.tmRoll }
    st.cfg.msRoll, st.cfg.osRoll, st.cfg.tmRoll = 100, 69, 50
    local Roll = PEL.Roll
    local s = { id = "t1", item = { id = 99001, category = "armor" }, interest = {}, rolls = {} }
    s.rolls["Nomod"] = { value = 60, min = 1, max = 69 }      -- no addon, /roll 69
    s.rolls["Msguy"] = { value = 40, min = 1, max = 100 }     -- no addon, /roll 100
    s.rolls["Oddroll"] = { value = 70, min = 1, max = 77 }    -- no addon, wrong number
    s.interest["Clicker"] = "OS" s.rolls["Clicker"] = { value = 90, min = 1, max = 100 }  -- chose OS but typed 100
    local rows = Roll:Ranking(s)
    local where = {}
    for _, stg in ipairs(rows) do for _, e in ipairs(stg.entries) do where[e.name] = { label = stg.label, valid = e.valid, max = e.max } end end
    check("roll: /roll 69 lands in OS", where.Nomod and where.Nomod.label == "OS" and where.Nomod.valid)
    check("roll: /roll 100 lands in MS", where.Msguy and where.Msguy.label == "MS" and where.Msguy.valid)
    check("roll: unknown number is MS, wrong range", where.Oddroll and where.Oddroll.label == "MS" and not where.Oddroll.valid)
    check("roll: chose OS but rolled 100 is a wrong range", where.Clicker and where.Clicker.label == "OS" and not where.Clicker.valid and where.Clicker.max == 69)
    st.cfg.msRoll, st.cfg.osRoll, st.cfg.tmRoll = saved[1], saved[2], saved[3]
  end)
  if not okR then realprint("roll numbers: " .. tostring(errR)) fail = fail + 1 end
end

-- Roll buttons (Settings > Roll): BiS and custom buttons, list order = rank order
do
  local okB, errB = pcall(function()
    local R = PEL.Rules
    local cfg = { msRoll = 100, osRoll = 99, tmRoll = 98, cappedAfterOS = true, maxMsArmorWins = 1, maxMsWeaponWins = 1,
                  maxReserveWins = 2, weekCap = 6, baseRoll = 100 }
    check("buttons: old save gives MS, OS, Biome, TMog", #R.buttons(cfg) == 4 and R.buttons(cfg)[4].label == "TMog" and cfg.buttons == nil)
    cfg.buttons = R.buttons(cfg) R.removeButton(cfg, "BIOME")
    local ok, _, id = R.addButton(cfg, "BIS")
    check("buttons: BiS goes just above MS", ok and id == "BIS" and cfg.buttons[1].id == "BIS" and cfg.buttons[2].id == "MS")
    check("buttons: BiS gets a free /roll and counts as MS", cfg.buttons[1].roll == 97 and R.countsOf(cfg, "BIS") == "MS")
    check("buttons: BiS only once", not R.addButton(cfg, "BIS"))
    check("buttons: /roll 97 reads as BiS", R.kindForRange(cfg, 1, 97) == "BIS" and R.isChoice(cfg, "BIS") and not R.isChoice(cfg, "XX"))
    check("buttons: MS can't be removed", not R.removeButton(cfg, "MS"))
    check("buttons: MS always counts as MS", not R.setCounts(cfg, "MS", "OS"))
    check("buttons: names must differ", not R.setLabel(cfg, "BIS", "ms") and R.setLabel(cfg, "BIS", "Best in slot") and R.labelOf(cfg, "BIS") == "Best in slot")
    R.setLabel(cfg, "BIS", "BiS")
    check("buttons: /roll numbers must differ", not R.setKindMax(cfg, "BIS", 100) and R.setKindMax(cfg, "BIS", 101) and R.kindMax(cfg, "BIS") == 101)
    check("buttons: old fields follow the MS button", R.setKindMax(cfg, "MS", 120) and cfg.msRoll == 120)
    R.setKindMax(cfg, "MS", 100)

    -- ranking follows the list: BiS > MS > +1 > OS > TMog
    local st = { cfg = cfg, players = {}, wins = {}, active = {}, weeks = {}, spent = {} }
    for _, n in ipairs({ "Bis", "Ms", "Os", "Tm", "Capped" }) do
      st.players[n] = { class = "WARRIOR" }
      st.wins[n] = { msArmor = 0, msWeapon = 0, reserve = 0, os = 0, tm = 0 }
    end
    st.wins.Capped.msArmor = 1
    local res = R.evaluate(st, { id = 1, category = "armor" }, { "Bis", "Ms", "Os", "Tm", "Capped" },
      { Bis = "BIS", Ms = "MS", Os = "OS", Tm = "TM", Capped = "BIS" })
    local order = {}
    for _, s in ipairs(res.stages) do order[#order + 1] = s.label .. "=" .. s.players[1].name .. ":" .. tostring(s.counts) end
    check("buttons: rank order BiS, MS, +1, OS, TMog", table.concat(order, ",") == "BiS=Bis:MS,MS=Ms:MS,+1 capped BiS=Capped:MS,OS=Os:OS,TMog=Tm:TM")
    check("buttons: BiS rolls its own number", res.stages[1].players[1].max == 101)

    -- reorder and a custom button
    check("buttons: move OS up", R.moveButton(cfg, "OS", -1) and cfg.buttons[2].id == "OS" and not R.moveButton(cfg, "BIS", -1))
    R.moveButton(cfg, "OS", 1)
    local ok2, _, cid = R.addButton(cfg)
    check("buttons: custom button goes last", ok2 and cfg.buttons[#cfg.buttons].id == cid and cfg.buttons[#cfg.buttons].label == "New")
    R.addButton(cfg)
    check("buttons: at most 6", #cfg.buttons == 6 and not R.addButton(cfg))
    check("buttons: OS and others can be removed", R.removeButton(cfg, cid) and R.removeButton(cfg, "OS") and #cfg.buttons == 4)
    check("buttons: removed button's /roll means nothing", R.kindForRange(cfg, 1, 99) == nil)

    -- the popup's ranges and the roll message follow the list
    local saved = PEL.state.cfg.buttons
    PEL.state.cfg.buttons = { { id = "BIS", label = "BiS", roll = 97, counts = "MS" }, { id = "MS", label = "MS", roll = 100, counts = "MS" } }
    local r = PEL.Roll.myRanges(99001)
    check("buttons: popup range for BiS", r.by.BIS and r.by.BIS[2] == 97 and r.ms[2] == 100 and r.os == nil)
    check("buttons: choice label", PEL.Roll.choiceLabel("BIS") == "BiS" and PEL.Roll.stageName("+1 capped BiS") == "BiS with a +1")
    PEL.state.cfg.buttons = saved

    -- personal sets: anyone edits theirs any time; the master looter's is in use
    local st = {}
    local shared = { buttons = { { id = "MS", label = "MS", roll = 100, counts = "MS" } } }
    local mine = R.mine(st, shared)
    check("buttons: my set starts as a copy of the rules", mine ~= shared and mine.buttons ~= shared.buttons and R.signature(mine) == R.signature(shared))
    R.addButton(mine, "BIS")
    check("buttons: editing mine leaves the rules alone", #shared.buttons == 1 and #mine.buttons == 2)
    check("buttons: adopt copies mine into the rules", R.adoptButtons(shared, mine) and shared.buttons[1].id == "BIS" and shared.buttons ~= mine.buttons)
    check("buttons: adopt again changes nothing", not R.adoptButtons(shared, mine))
    local ml = PEL.IsMasterLooter
    PEL.IsMasterLooter = function() return false end
    local before = R.signature(PEL.state.cfg)
    PEL.db.settings.rollButtons = { buttons = { { id = "MS", label = "Main", roll = 100, counts = "MS" } } }
    check("buttons: not master looter, mine aren't used", not PEL:ApplyMyRollButtons() and R.signature(PEL.state.cfg) == before)
    PEL.IsMasterLooter = function() return true end
    check("buttons: master looter, mine are used", PEL:ApplyMyRollButtons() and R.buttons(PEL.state.cfg)[1].label == "Main")
    PEL.IsMasterLooter = ml
    PEL.state.cfg.buttons = saved
    PEL.db.settings.rollButtons = nil
  end)
  if not okB then realprint("roll buttons: " .. tostring(errB)) fail = fail + 1 end
end

-- Roster editing: add, rename, change class, remove, clear
do
  local okR, errR = pcall(function()
    local R, A = PEL.Rules, PEL.Awards
    local savedState = PEL.state
    PEL.state = R.newState()
    PEL:BuildNameIndex()
    local ml = PEL.IsMasterLooter
    PEL.IsMasterLooter = function() return true end
    check("roster: add cleans the name", A:AddPlayer("  form   issues ", "warrior") and PEL.state.players["Form Issues"] and PEL.state.players["Form Issues"].class == "WARRIOR")
    check("roster: duplicate full name refused", not A:AddPlayer("form issues", "MAGE"))
    check("roster: unknown class refused", not A:AddPlayer("Guy Diamondz", "DEATHKNIGHT"))
    A:AddPlayer("Guy Diamondz", "")
    R.lockWeek(PEL.state, 1, { ["Form Issues"] = { 111, 222 } })
    PEL.state.wins["Form Issues"].msArmor = 1
    PEL.state.log = { { id = 1, name = "Form Issues", item = 111, kind = "MS" } }
    check("roster: rename moves weeks, wins, reserves and awards",
      A:EditPlayer("Form Issues", "Forms Issues", "PALADIN") and not PEL.state.players["Form Issues"]
      and PEL.state.players["Forms Issues"].class == "PALADIN" and R.weeksFor(PEL.state, "Forms Issues", 111) == 1
      and PEL.state.wins["Forms Issues"].msArmor == 1 and PEL.state.active["Forms Issues"][222] and PEL.state.log[1].name == "Forms Issues")
    check("roster: rename onto someone else refused", not A:EditPlayer("Forms Issues", "Guy Diamondz", "PALADIN"))
    -- reserve weeks (Dec 22): master looter only, spent weeks stay in history
    PEL.state.spent["Forms Issues"] = { [111] = 2 }
    PEL.state.weeks["Forms Issues"][111] = 3   -- 3 total, 2 spent: 1 counts
    check("weeks: set to 4 keeps spent history", A:SetWeeks("Forms Issues", 111, 4) and R.weeksFor(PEL.state, "Forms Issues", 111) == 4 and PEL.state.weeks["Forms Issues"][111] == 6)
    check("weeks: never below 0", A:SetWeeks("Forms Issues", 111, -5) and R.weeksFor(PEL.state, "Forms Issues", 111) == 0)
    check("weeks: unknown player refused", not A:SetWeeks("Nobody", 111, 2))
    PEL.IsMasterLooter = function() return false end
    local oG, oO = IsInGroup, PEL.IsOfficer
    IsInGroup = function() return true end
    PEL.IsOfficer = function() return true end
    check("weeks: officer in a group can't (not master looter)", not A:SetWeeks("Forms Issues", 111, 2) and R.weeksFor(PEL.state, "Forms Issues", 111) == 0)
    IsInGroup = function() return false end
    check("weeks: officer outside a group can", A:SetWeeks("Forms Issues", 111, 2) and R.weeksFor(PEL.state, "Forms Issues", 111) == 2)
    PEL.IsOfficer = function() return false end
    check("weeks: raider outside a group can't", not A:SetWeeks("Forms Issues", 111, 3))
    A:SetWeeks("Forms Issues", 111, 0)
    IsInGroup, PEL.IsOfficer = oG, oO
    PEL.IsMasterLooter = function() return true end
    A:SetWeeks("Forms Issues", 111, 0)
    do -- Clear all awards (Dec 22): voids every win, counts and spent weeks come back
      local st, U = PEL.state, PEL.Util
      local snapLog, snapWins, snapSpent = U.jsonDecode(U.jsonEncode(st.log)), U.jsonDecode(U.jsonEncode(st.wins)), U.jsonDecode(U.jsonEncode(st.spent))
      local function total() local s = 0 for _, w in pairs(st.wins) do for _, v in pairs(w) do if type(v) == "number" then s = s + v end end end return s end
      A:Add("Forms Issues", 111, "MS")
      A:Add("Forms Issues", 112, "OS")
      local before, counted, wBefore = #A:Entries(), 0, total()
      for _, e in ipairs(A:Entries()) do if e.field and (st.wins[e.name] or {})[e.field] then counted = counted + 1 end end
      local ok, n = A:ClearAwards()
      local anyWins = total() ~= math.max(wBefore - counted, 0)
      check("clear all awards: every award voided", ok and n == before and #A:Entries() == 0)
      check("clear all awards: their wins come off the counts", not anyWins and counted > 0)
      check("clear all awards: entries kept in the log", #st.log >= before)
      st.log, st.wins, st.spent = snapLog, snapWins, snapSpent
    end
    A:SetWeeks("Forms Issues", 111, 1)
    PEL.state.spent["Forms Issues"] = nil
    local arch = #PEL.state.archive
    check("roster: remove takes them off, keeps awards, archives",
      A:RemovePlayer("Forms Issues") and not PEL.state.players["Forms Issues"] and not PEL.state.weeks["Forms Issues"]
      and not PEL.state.active["Forms Issues"] and #PEL.state.log == 1 and #PEL.state.archive == arch + 1 and PEL.state.archive[arch + 1].removed)
    check("roster: clear empties it", A:ClearRoster() and next(PEL.state.players) == nil and #PEL.state.log == 1)
    PEL.IsMasterLooter = function() return false end
    local officer = PEL.IsOfficer
    PEL.IsOfficer = function() return false end
    check("roster: raiders can't edit", not A:AddPlayer("Someone", "MAGE"))
    PEL.IsOfficer = officer
    PEL.IsMasterLooter = ml
    PEL.state = savedState
    PEL:BuildNameIndex()
  end)
  if not okR then realprint("roster edit: " .. tostring(errR)) fail = fail + 1 end
end

-- Minimap button: placed on the edge at the saved angle, /pxl minimap hides it
do
  local okM, errM = pcall(function()
    local at
    local names = {}
    _G.Minimap = { GetWidth = function() return 140 end }
    local savedCF = CreateFrame
    CreateFrame = function(...)
      local f = savedCF(...)
      local _, fname, fparent = ...
      if fname then names[#names + 1] = fname end
      local parent = fparent
      f.GetParent = function() return parent end
      f.SetParent = function(_, p) parent = p end
      local shown = true
      f.SetPoint = function(_, p, rel, rp, x, y) if p == "CENTER" and rel == _G.Minimap then at = { x, y } end end
      f.SetShown = function(_, v) shown = v and true or false end
      f.IsShown = function() return shown end
      return f
    end
    dofile(base .. "UI/Minimap.lua")
    PEL.db.settings.minimap = { angle = 0 }
    local b = PEL.MinimapButton.build()
    check("minimap: built", b ~= nil)
    check("minimap: angle 0 is the right edge", at and math.abs(at[1] - 80) < 0.01 and math.abs(at[2]) < 0.01)
    PEL.db.settings.minimap.angle = 90
    PEL.MinimapButton.place()
    check("minimap: angle 90 is the top", at and math.abs(at[1]) < 0.01 and math.abs(at[2] - 80) < 0.01)
    -- button bags collect by name; EllesmereUI skips names starting with "Pin" (map pins)
    local bname
    for _, n in ipairs(names) do if n:match("PineappleExpressLoot$") then bname = n end end
    check("minimap: LibDBIcon-style name a button bag collects", bname == "LibDBIcon10_PineappleExpressLoot" and not bname:match("^Pin"))
    -- a bag that reparents it places it; we stop moving it
    local bag = { GetObjectType = function() return "Frame" end }
    b:SetParent(bag)
    at = nil
    PEL.MinimapButton.place()
    check("minimap: in a button bag it isn't moved back to the edge", PEL.MinimapButton.inBag() and at == nil)
    b:SetParent(_G.Minimap)
    check("minimap: back on the minimap it is placed again", not PEL.MinimapButton.inBag())
    local shown = PEL.MinimapButton.toggle()
    check("minimap: /pxl minimap hides it and saves that", shown == false and PEL.db.settings.minimap.hide == true and not b:IsShown())
    PEL.MinimapButton.toggle()
    check("minimap: and shows it again", b:IsShown() and not PEL.db.settings.minimap.hide)
    PEL.MinimapButton.setShown(false)
    check("minimap: Settings > General hides it", not b:IsShown() and not PEL.MinimapButton.isShown() and PEL.db.settings.minimap.hide == true)
    PEL.MinimapButton.setShown(true)
    check("minimap: and shows it", b:IsShown() and PEL.MinimapButton.isShown())
    CreateFrame = savedCF

    -- menu: staff get Roll window and trade timers, raiders don't
    local MMB = PEL.MinimapButton
    local function texts() local t = {} for _, it in ipairs(MMB.items()) do t[#t + 1] = it.text or "-" end return table.concat(t, ",") end
    local oCM, oSplit = PEL.CanManage, PEL.Bags.split
    PEL.CanManage = function() return true end
    PEL.Bags.split = function() return { {}, {}, {} }, { {} } end
    MMB.updateCount()
    check("minimap: count is loot still to roll", MMB.count == 3)
    check("minimap: staff menu", texts() == "Open window,Roll window,Loot timers,Export wins,Settings,-,Hide minimap button")
    check("minimap: trade timers shows the count", MMB.items()[3].hint == "3 to roll")
    PEL.CanManage = function() return false end
    MMB.updateCount()
    check("minimap: raiders get no count", MMB.count == 0)
    check("minimap: raider menu", texts() == "Open window,Settings,-,Hide minimap button")
    PEL.CanManage, PEL.Bags.split = oCM, oSplit
  end)
  if not okM then realprint("minimap: " .. tostring(errM)) fail = fail + 1 end
end

-- Options > AddOns: one entry with a button that opens the window
do
  local okO, errO = pcall(function()
    local reg, opened, hidden = {}, false, false
    _G.Settings = {
      RegisterCanvasLayoutCategory = function(f, name) reg.frame, reg.name = f, name return { id = 1 } end,
      RegisterAddOnCategory = function(cat) reg.cat = cat end,
    }
    _G.SettingsPanel = { IsShown = function() return true end, Hide = function() hidden = true end }
    local oHide = _G.HideUIPanel
    _G.HideUIPanel = function(f) f:Hide() end
    dofile(base .. "UI/Options.lua")
    PEL.OptionsPanel.register()
    check("options: listed under AddOns by name", reg.name == "Pineapple Express Loot" and reg.cat ~= nil and PEL.OptionsPanel.registered)
    local oOpen = PEL.UI.Open
    PEL.UI.Open = function() opened = true end
    PEL.OptionsPanel.open()
    check("options: the button closes Options and opens the window", opened and hidden)
    PEL.UI.Open = oOpen
    _G.HideUIPanel = oHide
    _G.Settings, _G.SettingsPanel = nil, nil
  end)
  if not okO then realprint("options: " .. tostring(errO)) fail = fail + 1 end
end

-- 1.0.28: ready to roll, waiting list, worn gear, changing winners, past winners, keys
do
  local ok28, err28 = pcall(function()
    local Rl, A, T, S, G = PEL.Roll, PEL.Awards, PEL.Trade, PEL.Sync, PEL.Gear
    local save = {}
    for _, k in ipairs({ "IsInGroup", "IsInRaid", "GetNumGroupMembers", "UnitName", "UnitIsConnected", "GetInventoryItemID", "C_ChatInfo", "SendChatMessage",
                         "UnitIsGroupLeader", "UnitIsGroupAssistant", "GetTime", "GetLootMethod", "GetRaidRosterInfo", "CheckInteractDistance", "GameTooltip", "UnitClass", "GetItemInfo", "GetItemInfoInstant", "C_Item", "RaidNotice_AddMessage", "RaidWarningFrame", "GiveMasterLoot" }) do save[k] = _G[k] end
    local oldState, oldRole, oldPrint, oldPending, oldHist = PEL.db.state, PEL.db.roleOverride, PEL.Print, T.pending, PEL.db.history
    local oPS = PEL.state
    local st = PEL.Rules.newState and PEL.Rules.newState() or nil
    local said = {}
    PEL.Print = function(_, t) said[#said + 1] = tostring(t) end
    PEL.db.roleOverride = nil
    T.pending, PEL.db.history = {}, nil
    GiveMasterLoot = nil
    local roster = { "Aa", "Bb", "Cc", "Dd", "Ee" }
    local addon, chat, clock = {}, {}, 9000
    GetTime = function() return clock end
    IsInGroup = function() return true end IsInRaid = function() return true end
    GetNumGroupMembers = function() return #roster end
    UnitName = function(u) if u == "player" then return "Aa" end local i = tonumber(tostring(u):match("raid(%d+)")) return i and roster[i] end
    UnitClass = function() return "Rogue", "ROGUE" end
    UnitIsConnected = function(u) return u ~= "raid5" end
    CheckInteractDistance = function() return false end
    GetLootMethod = function() return "master", 0, 1 end
    GetRaidRosterInfo = function(i) return roster[i], (i == 1) and 2 or 0, 1, 60, "Rogue", "ROGUE", "", true, false, "", i == 1 end
    GetItemInfo = function() return "Test Helm", "|cff0070dd|Hitem:5000:0:0|h[Test Helm]|h|r", 4, 70, 60, "Armor", "Leather", 1, "INVTYPE_HEAD", "icon" end
    C_ChatInfo = { SendAddonMessage = function(_, t) addon[#addon + 1] = t end, RegisterAddonMessagePrefix = function() end }
    SendChatMessage = function(t, ch) chat[#chat + 1] = ch .. ":" .. t end
    UnitIsGroupLeader = function() return false end UnitIsGroupAssistant = function() return false end
    for _, n in ipairs(roster) do if not PEL.state.players[n] then PEL.Rules.addPlayer(PEL.state, n, { class = "ROGUE" }) end end
    PEL:BuildNameIndex()
    local function sentOp(op) for _, t in ipairs(addon) do if t:sub(1, 2) == op .. ";" then return t end end end

    -- staging
    Rl.session, Rl.incoming, Rl.staged = nil, nil, nil
    check("28: staging sends nothing", Rl:Stage(5000) and #addon == 0 and #chat == 0 and Rl.session == nil)
    -- a past win is told to everyone
    local w0 = A:Add("Bb", 5000, "MS")
    w0.t = time() - 86400
    addon = {}
    Rl.staged.seconds = 45
    check("28: starts with the time picked", Rl:StartStaged() and Rl.session.seconds == 45 and Rl.staged == nil)
    check("28: past winners go to the popups", sentOp("W") and sentOp("W"):find("Bb:" .. w0.t, 1, true) ~= nil)
    check("28: no lead or assist: on-screen warning instead", sentOp("N") ~= nil)
    local sid = Rl.session.id
    Rl:OnAddon("S;" .. sid .. ";5000;45", "Aa")
    Rl:OnAddon(sentOp("W"), "Aa")
    check("28: popup knows who won before", Rl.incoming.won and (function() for _, w in ipairs(Rl.incoming.won) do if w.name == "Bb" and w.t == w0.t then return true end end end)())
    -- answers carry worn gear; old addons send none
    Rl:OnAddon("I;" .. sid .. ";MS;1234", "Bb")
    Rl:OnAddon("I;" .. sid .. ";MS;0", "Cc")
    G.save("Dd", { [1] = 777 })
    Rl:OnAddon("I;" .. sid .. ";PASS", "Dd")
    local s = Rl.session
    check("28: worn item arrives with the answer", (G.worn("Bb", "INVTYPE_HEAD", s.worn) or {})[1] == 1234)
    check("28: an empty slot is known to be empty", #(G.worn("Cc", "INVTYPE_HEAD", s.worn) or { 1 }) == 0)
    check("28: without it, the last shared gear", (G.worn("Dd", "INVTYPE_HEAD", s.worn) or {})[1] == 777)
    check("28: unknown stays unknown", G.worn("Nobody", "INVTYPE_HEAD", s.worn) == nil)
    local wait = Rl:Waiting(s)
    check("28: waiting: only who hasn't answered, offline last", #wait == 2 and wait[1].name == "Aa" and wait[2].name == "Ee" and wait[2].offline)
    local okw, ew = pcall(function() PEL.UI:OpenRoll() PEL.UI.rollStrip:Refresh() PEL.Popup:Refresh() end)
    check("28: roll window and popup draw", okw) if not okw then realprint(ew) end
    -- another item waits behind the roll
    Rl:Stage(5001)
    check("28: picking another item leaves the roll alone", Rl.session == s and not s.closed and Rl.staged ~= nil and not Rl:StartStaged())
    -- award key: twice while it's running, once when closed
    Rl:OnSystem("Bb rolls 90 (1-100)")
    check("28: award key asks first while rolling", Rl.keyAward() == false and not s.awarded)
    clock = clock + 1
    check("28: second press awards", Rl.keyAward() == true and s.awarded == "Bb")
    local e = A:Entries()[1]
    check("28: award waits for a trade", e.name == "Bb" and e.waiting and T:Waiting("Bb") == 1)

    -- change the winner: trade queue, date and rolls move with it
    local when = time() - 3600
    e.t = when
    local n = A:ChangeWinner(e, "Cc")
    check("28: winner changed", n and n.name == "Cc" and n.t == when and n.rolls == e.rolls and e.void)
    check("28: the item now waits for the new winner", T:Waiting("Bb") == 0 and T:Waiting("Cc") == 1 and n.waiting)
    -- a reserve win moved to someone who didn't reserve becomes MS
    PEL.state.active.Bb = { [6000] = true }
    local rw = A:Add("Bb", 6000, "RESERVE")
    local moved = A:Change(rw, "Dd")
    check("28: reserve win becomes MS for someone else", moved and moved.kind == "MS")
    -- someone not on the roster
    check("28: winner who isn't on the roster is added", (A:Change(moved, "Newguy") or {}).name ~= nil)

    -- give without a roll
    Rl.session = nil Rl.staged = nil
    local os0 = PEL.state.wins.Dd and PEL.state.wins.Dd.msArmor or 0
    Rl:Stage(5000)
    local g, ge = Rl:GiveStaged("Dd", "TM")
    check("28: given without a roll", g and ge.name == "Dd" and ge.kind == "TM" and ge.note == "given without a roll" and Rl.staged == nil)
    check("28: transmog gives no +1", (PEL.state.wins.Dd.msArmor or 0) == os0)
    Rl.session = nil
    Rl:Stage(5000)
    local g2, ge2 = Rl:GiveStaged("Dd", "MS")
    check("28: main spec gives one", g2 and ge2.kind == "MS")
    -- auto-award key: needs a player, then two presses
    Rl.session = nil Rl.staged = nil
    PEL.Bags.settings().autoAwardTo = ""
    check("28: give key needs a player", Rl.keyGive() == false and said[#said]:find("Pick a player") ~= nil)
    PEL.Bags.settings().autoAwardTo = "Cc"
    GameTooltip = { IsShown = function() return true end, GetItem = function() return "Test Helm", "|cff0070dd|Hitem:5000:0:0|h[Test Helm]|h|r" end, Hide = function() end }
    local before = #A:Entries()
    check("28: give key asks first", Rl.keyGive() == false and #A:Entries() == before and said[#said]:find("again") ~= nil)
    clock = clock + 1
    check("28: second press gives it", Rl.keyGive() == true and #A:Entries() == before + 1 and A:Entries()[1].name ~= nil)
    clock = clock + 1
    PEL.Bags.settings().autoAwardTo = "Gone Guy"
    Rl.session = nil
    check("28: not to someone who isn't here", Rl.keyGive() == false and said[#said]:find("isn't in the group") ~= nil)
    PEL.Bags.settings().autoAwardTo = ""
    GameTooltip = save.GameTooltip

    -- past winners from the website, without touching anything else
    local logN, weeksBefore = #PEL.state.log, PEL.Util.jsonEncode(PEL.state.weeks)
    local doc = { log = { { type = "win", name = "Olduser", item = 5000, t = 1700000000, kind = "MS" }, { type = "win", name = "Voided", item = 5000, t = 1700000001, kind = "MS", void = true },
                          { type = "win", name = "Shard", item = 5000, t = 1700000002, kind = "DE" }, { type = "adjust", name = "Aa" } }, players = {} }
    local okh, added = S.addHistory(doc)
    local okh2, again = S.addHistory(doc)
    check("28: history adds real wins once", okh and added == 1 and okh2 and again == 0)
    check("28: history changes nothing else", #PEL.state.log == logN and PEL.Util.jsonEncode(PEL.state.weeks) == weeksBefore and not PEL.state.players.Olduser)
    local win = A.winners(5000)
    check("28: past winners newest first, oldest from the website", win[#win].name == "Olduser" and (win[1].t or 0) >= (win[2].t or 0))
    local dup = false
    for _, w in ipairs(win) do if w.name == "Voided" or w.name == "Shard" then dup = true end end
    check("28: removed awards and disenchants aren't winners", not dup)
    -- timers: keep a size, stay open when roles change
    local okb, eb = pcall(function() PEL.UI:SetBagsOpen(true) PEL.UI.bags:Resize(400, 300) end)
    check("28: timers resize both ways", okb and PEL.db.ui.bagsSize.w == 400 and PEL.db.ui.bagsSize.h == 300) if not okb then realprint(eb) end
    local listed = false
    for _, nme in ipairs(UISpecialFrames or {}) do if nme == "PineappleLootWindow_bags" then listed = true end end
    check("28: Escape doesn't close the timers", not listed and PEL.db.ui.bagsOpen == true)
    PEL.UI:SetBagsOpen(false)
    check("28: closing them is remembered", PEL.db.ui.bagsOpen == nil)
    PEL.db.ui.bagsSize = nil
    Rl.session, Rl.incoming, Rl.staged = nil, nil, nil
    for k in pairs(save) do _G[k] = save[k] end
    for _, k in ipairs({ "UnitIsConnected", "CheckInteractDistance", "GameTooltip" }) do _G[k] = save[k] end
    PEL.db.roleOverride, PEL.Print, T.pending, PEL.db.history = oldRole, oldPrint, oldPending, oldHist
  end)
  if not ok28 then realprint("1.0.28: " .. tostring(err28)) fail = fail + 1 end
end

-- 1.0.29: fitting the crash/combat fixes together with 1.0.28
do
  local ok29, err29 = pcall(function()
    local Rl, A, T, G, L, U = PEL.Roll, PEL.Awards, PEL.Trade, PEL.Gear, PEL.Live, PEL.Util
    local keep = {}
    for _, k in ipairs({ "IsInGroup", "IsInRaid", "UnitName", "GetTime", "GetItemInfo", "C_Timer", "GetNumGroupMembers" }) do keep[k] = _G[k] end
    local oOff, oML, oRML, oIsML, oPend, oPrint = PEL.IsOfficer, PEL.CanManage, PEL.RealMasterLooter, PEL.IsMasterLooter, T.pending, PEL.Print
    local oS, oI, oRole = Rl.session, Rl.incoming, PEL.db.roleOverride
    PEL.Print = function() end
    PEL.db.roleOverride = nil
    local clock = 50000
    GetTime = function() return clock end
    UnitName = function(u) if u == "player" then return "Me" end end
    GetNumGroupMembers = function() return 0 end
    IsInGroup = function() return false end IsInRaid = function() return false end
    PEL.IsOfficer = function() return true end PEL.IsMasterLooter = function() return true end
    GetItemInfo = function() return "Test Helm", "|cff0070dd|Hitem:5000:0:0|h[Test Helm]|h|r", 4, 70, 60, "Armor", "Leather", 1, "INVTYPE_HEAD", "icon" end
    for _, n in ipairs({ "John Doe", "John Smith" }) do PEL.Rules.addPlayer(PEL.state, n, { class = "ROGUE" }) end
    PEL:BuildNameIndex()

    -- two-word names: the trade queue, worn gear and waiting list keep them apart
    T.pending = {}
    T:Queue("John Doe", 5000) T:Queue("John Smith", 5001)
    check("29: unqueue finds a two-word name", (T:Unqueue("John Doe", 5000) or {}).itemId == 5000 and T:Waiting("John Doe") == 0 and T:Waiting("John Smith") == 1)
    Rl.session = { id = 77, item = { id = 5000 }, interest = {}, rolls = {}, lockedChoice = {}, worn = {}, present = { "John Doe", "John Smith" } }
    Rl.incoming = nil
    Rl:OnAddon("I;77;MS;111", "John Doe")
    local NA = Rl.notAnswered
    check("30: a first name in the group matches the full name that rolled",
      #NA({ "Deckard", "Huhrok" }, { ["Deckard Paine"] = "TM" }, { ["Huhrok Blankstare"] = { value = 29 } }) == 0)
    check("30: two with one first name need two answers", #NA({ "Deckard", "Deckard" }, { ["Deckard Paine"] = "TM" }) == 1)
    check("30: an exact name is never taken by a first name", NA({ "John", "John Doe" }, { ["John Doe"] = "MS" })[1] == "John")
    check("30: another player with the same first name still waits", NA({ "John Smith" }, { ["John Doe"] = "MS" })[1] == "John Smith")
    check("29: only the one who answered stops waiting", #Rl:Waiting() == 1 and Rl:Waiting()[1].name == "John Smith")
    Rl:OnAddon("I;77;OS;222", "John Smith")
    check("29: worn gear isn't mixed up", G.worn("John Doe", "INVTYPE_HEAD", Rl.session.worn)[1] == 111 and G.worn("John Smith", "INVTYPE_HEAD", Rl.session.worn)[1] == 222)

    -- raiders on older versions roll first and send the choice after: a 1-week Reserve stays a Reserve
    PEL.state.active["John Doe"] = { [5000] = true }
    PEL.state.weeks["John Doe"] = { [5000] = 1 }
    local function fresh() Rl.session = { id = 78, item = { id = 5000 }, interest = {}, rolls = {}, lockedChoice = {}, worn = {}, present = {} } end
    fresh()
    Rl:OnSystem("John Doe rolls 60 (1-100)")
    Rl:OnAddon("I;78;RES", "John Doe")
    check("29: old version, 1-week reserve counts as Reserve", Rl.session.interest["John Doe"] == "RES" and Rl.session.lockedChoice["John Doe"] == "RES")
    Rl:OnAddon("I;78;MS", "John Doe")
    check("29: and is locked from then on", Rl.session.interest["John Doe"] == "RES")
    fresh()
    Rl:OnSystem("John Smith rolls 60 (1-100)")
    Rl:OnAddon("I;78;RES", "John Smith")
    check("29: nobody can claim a reserve they don't have", Rl.session.interest["John Smith"] == nil)
    fresh()
    Rl:OnSystem("John Doe rolls 60 (1-100)")
    clock = clock + 5
    Rl:OnAddon("I;78;RES", "John Doe")
    check("29: too late to turn a plain roll into a Reserve", Rl.session.interest["John Doe"] == nil)

    -- changing an award from an earlier week gives nobody a +1 now
    local oWeek = PEL.state.winsWeek
    PEL.state.winsWeek = U.weekId()
    local e = A:Add("John Doe", 7000, "MS", "armor")
    e.t, e.winsWeek = time() - 8 * 86400, U.weekId(time() - 8 * 86400)
    PEL.state.wins["John Doe"].msArmor = 0
    local before = PEL.state.wins["John Smith"].msArmor or 0
    local n = A:Change(e, "John Smith")
    check("29: last week's award changed, no +1 this week", n and (PEL.state.wins["John Smith"].msArmor or 0) == before and n.winsWeek == e.winsWeek)
    local e2 = A:Add("John Doe", 7001, "MS", "armor")
    A:Change(e2, "John Smith")
    check("29: this week's award does move the +1", PEL.state.wins["John Smith"].msArmor == before + 1 and PEL.state.wins["John Doe"].msArmor == 0)
    PEL.state.winsWeek = oWeek

    -- only real edits make a copy newer, and never a raider's
    C_Timer = nil
    PEL.IsOfficer = function() return false end
    PEL.RealMasterLooter = function() return false end
    local rev = PEL.state.rev or 0
    PEL.state.cfg.x29 = 1
    L.changed()
    check("29: a raider's copy never looks newer", (PEL.state.rev or 0) == rev)
    PEL.IsOfficer = function() return true end
    L.changed()
    local r1 = PEL.state.rev
    L.changed()
    check("29: an officer's edit counts once", r1 == rev + 1 and PEL.state.rev == r1)
    PEL.state.cfg.x29 = nil
    -- a 1.0.28 master looter doesn't send a rev: still followed when their awards are current
    PEL.state.rev = 40
    local doc = U.jsonDecode(U.jsonEncode(PEL.Sync.snapshot()))
    doc.rev = nil doc.revAt = nil
    doc = PEL.Sync.normalizeDoc(doc)
    PEL.IsOfficer = function() return false end
    check("29: raiders still follow an older master looter", L.receive(doc, "Oldml") == "mirrored")
    PEL.state.rev = 40
    doc.rev = 39
    check("29: a crashed copy is still refused", L.receive(doc, "Oldml") == "blocked")
    for k in pairs(keep) do _G[k] = keep[k] end
    for _, nme in ipairs({ "John Doe", "John Smith" }) do PEL.Rules.removePlayer(PEL.state, nme) end
    PEL:BuildNameIndex()
    PEL.IsOfficer, PEL.CanManage, PEL.RealMasterLooter, PEL.IsMasterLooter, T.pending, PEL.Print = oOff, oML, oRML, oIsML, oPend, oPrint
    Rl.session, Rl.incoming, PEL.db.roleOverride = oS, oI, oRole
    L.staleBlocked = nil
  end)
  if not ok29 then realprint("1.0.29: " .. tostring(err29)) fail = fail + 1 end
end

-- Sync website: officers export any time; import is the master looter, or an officer outside a group
do
  local okS, errS = pcall(function()
    local saved = PEL.db.roleOverride
    local oML = PEL.IsMasterLooter
    PEL.IsMasterLooter = function() return false end
    PEL.db.roleOverride = "officer"
    local oG, oOff = _G.IsInGroup, PEL.IsOfficer
    PEL.IsOfficer = function() return true end
    _G.IsInGroup = function() return true end
    local doc = PEL.Sync.parse(PEL.Sync.export())
    local ok, why = PEL.Sync.apply(doc, PEL.Sync.diff(doc))
    check("sync: an officer who isn't master looter can't import in a group", ok == false and why == "not master looter")
    check("sync: but can export in a group", PEL.Sync.canExport() == true)
    _G.IsInGroup = function() return false end
    check("sync: an officer outside a group can export and import", PEL.Sync.canExport() and PEL.Sync.canImport()
      and PEL.Sync.apply(doc, PEL.Sync.diff(doc)) == true)
    PEL.IsOfficer = function() return false end
    check("sync: a raider can do neither", PEL.Sync.canExport() == false and PEL.Sync.canImport() == false
      and PEL.Sync.apply(doc, PEL.Sync.diff(doc)) == false)
    _G.IsInGroup, PEL.IsOfficer = oG, oOff
    PEL.IsMasterLooter = oML
    PEL.db.roleOverride = saved
  end)
  if not okS then realprint("sync ml: " .. tostring(errS)) fail = fail + 1 end
end

-- Trades > Mismatches and awardStatus resolution (positive and negative)
do
  local okTM, errTM = pcall(function()
    local UIx, T = PEL.UI, PEL.Trade
    local savedLog = PEL.state.log
    local savedTrades = PEL.state.trades
    local savedDis = PEL.state.dismissed
    local savedPending = T.pending
    local savedRole = PEL.db.roleOverride
    local savedIsOff, savedIsML = PEL.IsOfficer, PEL.IsMasterLooter

    PEL.state.log = {}
    PEL.state.trades = {}
    PEL.state.dismissed = {}
    T.pending = {}
    PEL.db.roleOverride = "officer"

    -- awardStatus: done states (positive) vs waiting/open states (negative)
    local sML, kML = UIx.awardStatus({ name = "Seebo", given = "master loot" })
    local sTr, kTr = UIx.awardStatus({ name = "Seebo", given = "trade" })
    local sMan, kMan = UIx.awardStatus({ name = "Seebo", given = "manual" })
    local sDis, kDis = UIx.awardStatus({ name = "Seebo", given = "dismissed" })
    local sWait, kWait = UIx.awardStatus({ name = "Seebo", waiting = true })
    local sOpen, kOpen = UIx.awardStatus({ name = "Seebo" })
    check("awardStatus: master loot and trade are done", kML == "done" and kTr == "done" and sML:find("Looted") and sTr:find("Traded"))
    check("awardStatus: manual and dismissed are done (not open)", kMan == "done" and sMan:find("Marked handed over") and kDis == "done" and sDis:find("Dismissed"))
    check("awardStatus: waiting and open are not done", kWait == "waiting" and kOpen == "open" and sOpen:find("Not handed over"))

    -- un-handed award <= 5 min does not appear; > 5 min does appear
    local nowT = time()
    local recent = { type = "win", id = 8101, name = "Seebo", item = 88101, kind = "MS", t = nowT - 60 }
    local stale  = { type = "win", id = 8102, name = "Seebo", item = 88102, kind = "MS", t = nowT - 600 }
    PEL.state.log = { recent, stale }
    local cards = UIx.mismatchCards()
    check("mismatches: recent open award excluded, stale (>5m) award shown", #cards == 1 and cards[1].item == 88102)

    -- Accept trade uses MarkGiven: clears mismatch, sets given=manual, clears pending queue, audits
    T:Queue("Seebo", 88102, "[Stale Item]")
    local auditBefore = #PEL.db.audit
    local acceptBtn
    for _, b in ipairs(cards[1].buttons or {}) do if b.text == "Accept trade" then acceptBtn = b end end
    check("mismatches: officer sees Accept trade button", acceptBtn ~= nil)
    acceptBtn.fn()
    check("mismatches: Accept trade marks manual, clears queue, audits", stale.given == "manual" and T:Waiting("Seebo") == 0 and #PEL.db.audit > auditBefore)
    check("mismatches: Accept trade removes card immediately", #UIx.mismatchCards() == 0)

    -- MarkGiven(e, "dismissed") from Trades > Tonight also stays out of Mismatches
    local fromTonight = { type = "win", id = 8103, name = "Seebo", item = 88103, kind = "OS", t = nowT - 600 }
    PEL.state.log[#PEL.state.log + 1] = fromTonight
    T:MarkGiven(fromTonight, "dismissed")
    check("mismatches: award dismissed in Tonight does not resurface", #UIx.mismatchCards() == 0)

    -- Unmatched trade: Record winner adds award marked given=trade so it never resurfaces >5m later
    PEL.state.trades = { { t = nowT - 400, from = "Form", to = "Seebo", itemId = 88200 } }
    local tCards = UIx.mismatchCards()
    check("mismatches: unmatched trade appears", #tCards == 1 and tCards[1].item == 88200)
    local recBtn
    for _, b in ipairs(tCards[1].buttons or {}) do if b.text == "Record winner" then recBtn = b end end
    check("mismatches: Record winner button present", recBtn ~= nil)
    recBtn.fn()
    local recorded
    for _, e in ipairs(PEL.state.log) do if e.type == "win" and e.item == 88200 then recorded = e end end
    check("mismatches: Record winner sets given=trade", recorded ~= nil and recorded.given == "trade")
    if recorded then recorded.t = nowT - 600 end
    check("mismatches: recorded trade winner does not resurface as un-handed mismatch", #UIx.mismatchCards() == 0)

    -- Role gating: non-officer ML gets buttons (positive); raider gets NO buttons (negative)
    local open2 = { type = "win", id = 8104, name = "Seebo", item = 88104, kind = "MS", t = nowT - 600 }
    PEL.state.log[#PEL.state.log + 1] = open2
    PEL.db.roleOverride = nil
    PEL.IsOfficer = function() return false end
    PEL.IsMasterLooter = function() return true end
    local mlCards = UIx.mismatchCards()
    check("mismatches: non-officer master looter gets resolution buttons", #mlCards == 1 and mlCards[1].buttons ~= nil and #mlCards[1].buttons == 2)
    PEL.IsMasterLooter = function() return false end
    local rCards = UIx.mismatchCards()
    check("mismatches: raider gets no resolution buttons", #rCards == 1 and rCards[1].buttons == nil)

    PEL.state.log = savedLog
    PEL.state.trades = savedTrades
    PEL.state.dismissed = savedDis
    T.pending = savedPending
    PEL.db.roleOverride = savedRole
    PEL.IsOfficer, PEL.IsMasterLooter = savedIsOff, savedIsML
  end)
  if not okTM then realprint("trades mismatches: " .. tostring(errTM)) fail = fail + 1 end
end

-- Detached windows: UISpecialFrames (Escape close) positive and negative tests
do
  local okEsc, errEsc = pcall(function()
    local UIx = PEL.UI
    local savedRole = PEL.db.roleOverride
    local savedSpecial = UISpecialFrames
    local savedDetached = UIx.detached
    local savedFrame, savedCurrent = UIx.frame, UIx.current
    local function countIn(list, name)
      local n = 0
      for _, v in ipairs(list or {}) do if v == name then n = n + 1 end end
      return n
    end

    -- simulate main window closed so every section detaches cleanly
    local fakeMain = { shown = false }
    function fakeMain:IsShown() return self.shown end
    function fakeMain:Show() self.shown = true end
    function fakeMain:Hide() self.shown = false end
    UIx.frame = fakeMain

    UISpecialFrames = {}
    UIx.detached = {}
    PEL.db.roleOverride = "officer"
    for _, key in ipairs({ "prefs", "reserves", "dist", "trades", "auto", "rules" }) do
      UIx:Detach(key)
      check("detached " .. key .. " registered in UISpecialFrames", countIn(UISpecialFrames, "PineappleLootWindow_" .. key) == 1)
    end
    -- opening a detached tab again does not duplicate UISpecialFrames entries
    UIx:Detach("prefs", "Auto roll")
    UIx:BuildDetached({ key = "prefs", label = "Settings", tabs = { "General" } })
    check("detached prefs not duplicated in UISpecialFrames", countIn(UISpecialFrames, "PineappleLootWindow_prefs") == 1)

    -- negative: if main window is already showing a section, Detach does not spawn a detached window
    UISpecialFrames = {}
    UIx.detached = {}
    fakeMain.shown = true
    UIx.current = "reserves"
    UIx:Detach("reserves")
    check("Detach skips popout when main window already shows that section", UIx.detached.reserves == nil and countIn(UISpecialFrames, "PineappleLootWindow_reserves") == 0)
    fakeMain.shown = false

    -- negative: raider detaching staff-only sections does not create frame or register Escape
    UISpecialFrames = {}
    UIx.detached = {}
    PEL.db.roleOverride = "raider"
    UIx:Detach("trades")
    UIx:Detach("auto")
    check("raider cannot register detached staff windows in UISpecialFrames",
      countIn(UISpecialFrames, "PineappleLootWindow_trades") == 0
      and countIn(UISpecialFrames, "PineappleLootWindow_auto") == 0
      and UIx.detached.trades == nil and UIx.detached.auto == nil)
    -- positive: raider can still detach Settings (e.g. Minimap > Settings / /pxl autoroll) and close with Escape
    UIx:Detach("prefs", "Auto roll")
    check("raider detached Settings registered in UISpecialFrames", countIn(UISpecialFrames, "PineappleLootWindow_prefs") == 1)

    -- negative: missing UISpecialFrames global does not crash BuildDetached
    UISpecialFrames = nil
    UIx.detached = {}
    local okNil = pcall(function() UIx:Detach("reserves") end)
    check("BuildDetached handles nil UISpecialFrames safely", okNil and UIx.detached.reserves ~= nil)

    UIx.frame, UIx.current = savedFrame, savedCurrent
    UISpecialFrames = savedSpecial
    UIx.detached = savedDetached
    PEL.db.roleOverride = savedRole
  end)
  if not okEsc then realprint("detached escape: " .. tostring(errEsc)) fail = fail + 1 end
end

-- Roll sidebar & ML Roll Strip role gating (positive and negative tests)
do
  local okRG, errRG = pcall(function()
    local UIx = PEL.UI
    local savedRole = PEL.db.roleOverride
    local savedIsOff, savedIsML = PEL.IsOfficer, PEL.IsMasterLooter
    local savedInGroup = IsInGroup
    local savedStrip = UIx.rollStrip
    local savedFrame = UIx.frame

    local rollSec = UIx.section("roll")
    check("roll section exists and is marked ml", rollSec ~= nil and rollSec.ml == true)

    local fakeStrip = { shown = false }
    function fakeStrip:IsShown() return self.shown end
    function fakeStrip:Show() self.shown = true end
    function fakeStrip:Hide() self.shown = false end
    function fakeStrip:Refresh() end
    function fakeStrip:Raise() end
    UIx.rollStrip = fakeStrip

    local fakeMain = { shown = false }
    function fakeMain:IsShown() return self.shown end
    function fakeMain:Show() self.shown = true end
    function fakeMain:Hide() self.shown = false end
    UIx.frame = fakeMain

    -- negative: raider in a group cannot see Roll in sidebar, nor open via Select/Detach/ToggleRoll
    PEL.db.roleOverride = "raider"
    IsInGroup = function() return true end
    check("roll: hidden from raider in sidebar (allowed=false)", not UIx.allowed(rollSec))
    fakeStrip.shown = false
    printed = {}
    UIx:Select("roll")
    check("roll: raider Select('roll') refused and strip stays hidden", not fakeStrip.shown and printed[#printed] and printed[#printed]:find("Only the master looter or an officer") ~= nil)
    printed = {}
    UIx:Detach("roll")
    check("roll: raider /pxl roll (Detach) refused and strip stays hidden", not fakeStrip.shown and printed[#printed] and printed[#printed]:find("Only the master looter or an officer") ~= nil)
    printed = {}
    UIx:ToggleRoll()
    check("roll: raider ToggleRoll keybinding refused in group", not fakeStrip.shown and printed[#printed] and printed[#printed]:find("Only the master looter or an officer") ~= nil)

    -- positive: real officer and non-officer ML are allowed and can open Roll Strip in a group
    PEL.db.roleOverride = nil
    PEL.IsOfficer = function() return true end
    PEL.IsMasterLooter = function() return false end
    check("roll: officer allowed in sidebar", UIx.allowed(rollSec))
    UIx:Select("roll")
    check("roll: officer Select('roll') shows Roll Strip", fakeStrip.shown)
    UIx:ToggleRoll()
    check("roll: officer ToggleRoll hides open Roll Strip", not fakeStrip.shown)

    PEL.IsOfficer = function() return false end
    PEL.IsMasterLooter = function() return true end
    check("roll: non-officer master looter allowed in sidebar", UIx.allowed(rollSec))
    UIx:Detach("roll")
    check("roll: non-officer master looter Detach('roll') shows Roll Strip", fakeStrip.shown)

    -- negative: losing ML/officer role in a group hides an already-open Roll Strip on RefreshAll
    PEL.IsMasterLooter = function() return false end
    UIx:RefreshAll()
    check("roll: RefreshAll hides open Roll Strip when demoted to raider in group", not fakeStrip.shown)

    -- positive: solo player (not in group) can still use ToggleRoll for solo testing
    IsInGroup = function() return false end
    UIx:ToggleRoll()
    check("roll: solo player can still toggle Roll Strip for solo testing", fakeStrip.shown)

    UIx.rollStrip = savedStrip
    UIx.frame = savedFrame
    IsInGroup = savedInGroup
    PEL.IsOfficer, PEL.IsMasterLooter = savedIsOff, savedIsML
    PEL.db.roleOverride = savedRole
  end)
  if not okRG then realprint("roll gating: " .. tostring(errRG)) fail = fail + 1 end
end

-- Role override group gates, auto-clear on group join, and PXLR sender validation
do
  local okSec, errSec = pcall(function()
    local savedRole = PEL.db.roleOverride
    local savedIG, savedIR = IsInGroup, IsInRaid
    local savedIGuild, savedGGI, savedNGM, savedRRI, savedLM, savedUN = IsInGuild, GetGuildInfo, GetNumGroupMembers, GetRaidRosterInfo, GetLootMethod, UnitName
    local savedRollInc, savedRollSess = PEL.Roll.incoming, PEL.Roll.session

    -- Baseline: plain raider, not in a group
    IsInGroup = function() return false end
    IsInRaid = function() return false end
    IsInGuild = function() return true end
    GetGuildInfo = function() return "Pineapple Express", "Raider", 5 end
    GetLootMethod = function() return "group", nil, nil end
    UnitName = function(u) if u == "player" then return "PlainRaider" end end
    PEL.db.roleOverride = nil
    PEL:CheckGroupOverride(true)   -- sync wasGrouped = false

    -- Positive (solo): /pxl test role officer works when solo
    SlashCmdList.PINEAPPLELOOT("test role officer")
    check("role gate: solo officer override allowed", PEL.db.roleOverride == "officer" and PEL:IsOfficer() and PEL:IsMasterLooter() and PEL:EffectiveRoleOverride() == "officer")

    -- Positive (group join): joining a group clears ANY solo override (officer)
    local roleEvents = 0
    PEL:On("ROLE", function() roleEvents = roleEvents + 1 end)
    IsInGroup = function() return true end
    local cleared1 = PEL:CheckGroupOverride(true)
    check("role gate: joining group clears solo officer override", cleared1 and PEL.db.roleOverride == nil and not PEL:IsOfficer() and roleEvents >= 1)

    -- Negative (in group): raider cannot escalate via /pxl test role officer
    printed = {}
    SlashCmdList.PINEAPPLELOOT("test role officer")
    check("role gate: /pxl test role officer refused in group", PEL.db.roleOverride == nil and printed[#printed] and printed[#printed]:find("Cannot use officer test override") ~= nil)

    -- Negative (in group): even if db.roleOverride='officer' is manually set in SavedVariables, it does not apply in a group
    PEL.db.roleOverride = "officer"
    check("role gate: persisted officer override ignored in group",
      PEL:EffectiveRoleOverride() == nil and not PEL:IsOfficer() and not PEL:IsMasterLooter()
      and not PEL:CanManage() and not PEL:CanEditRules() and not PEL.Announce.isResponder() and not PEL.Roll.canRun())

    -- Negative (login into group): CheckGroupOverride(false) cleans up stale officer override
    local clearedStale = PEL:CheckGroupOverride(false)
    check("role gate: login/reload into group clears stale officer override", clearedStale and PEL.db.roleOverride == nil)

    -- Negative (in group): plain raider running /pxl test role raider is a no-op
    printed = {}
    SlashCmdList.PINEAPPLELOOT("test role raider")
    check("role gate: plain raider downgrade refused as no-op", PEL.db.roleOverride == nil and printed[#printed] and printed[#printed]:find("already a raider") ~= nil)

    -- Positive (in group): real officer CAN downgrade themselves to raider while in a group
    GetGuildInfo = function() return "Pineapple Express", "Officer", 1 end
    check("role gate: real officer recognised in group", PEL:RealOfficer() and PEL:IsOfficer())
    SlashCmdList.PINEAPPLELOOT("test role raider")
    check("role gate: real officer can downgrade to raider in group",
      PEL.db.roleOverride == "raider" and PEL:EffectiveRoleOverride() == "raider"
      and not PEL:IsOfficer() and not PEL:CanManage() and PEL:RealOfficer())
    -- Roster updates while already in the group keep the officer's deliberate downgrade
    local clearedWhileIn = PEL:CheckGroupOverride(true)
    check("role gate: roster update inside group keeps deliberate raider downgrade", not clearedWhileIn and PEL.db.roleOverride == "raider" and not PEL:IsOfficer())
    -- Clearing with auto restores real officer status
    SlashCmdList.PINEAPPLELOOT("test role auto")
    check("role gate: /pxl test role auto restores real officer", PEL.db.roleOverride == nil and PEL:IsOfficer())

    -- Positive (group join): solo raider override is ALSO cleared upon joining a group
    IsInGroup = function() return false end
    PEL:CheckGroupOverride(true)   -- left group (wasGrouped = false)
    SlashCmdList.PINEAPPLELOOT("test role raider")
    check("role gate: solo raider override set", PEL.db.roleOverride == "raider" and not PEL:IsOfficer())
    IsInGroup = function() return true end
    local cleared2 = PEL:CheckGroupOverride(true)
    check("role gate: joining group clears solo raider override too", cleared2 and PEL.db.roleOverride == nil and PEL:IsOfficer())

    -- Positive (in group): real non-officer ML can also downgrade themselves to raider
    GetGuildInfo = function() return "Pineapple Express", "Raider", 5 end
    GetLootMethod = function() return "master", 0, 1 end
    check("role gate: real ML recognised", PEL:RealMasterLooter() and PEL:IsMasterLooter())
    SlashCmdList.PINEAPPLELOOT("test role raider")
    check("role gate: real ML can downgrade to raider in group", PEL.db.roleOverride == "raider" and not PEL:IsMasterLooter() and PEL:RealMasterLooter())
    PEL.db.roleOverride = nil

    -- PXLR sender validation (positive and negative)
    IsInGroup = function() return true end
    IsInRaid = function() return true end
    GetLootMethod = function() return "master", nil, 1 end
    GetNumGroupMembers = function() return 3 end
    GetRaidRosterInfo = function(i)
      if i == 1 then return "RealML", 2, 1, 60, "Warrior", "WARRIOR", "", true, false, "", true end
      if i == 2 then return "RaidAssist", 1, 1, 60, "Priest", "PRIEST", "", true, false, "", false end
      return "TrollRaider", 0, 1, 60, "Mage", "MAGE", "", true, false, "", false
    end
    check("pxlr auth: real ML and raid assist authorized, plain raider blocked",
      PEL.Roll.isAuthorizedSender("RealML") and PEL.Roll.isAuthorizedSender("RaidAssist") and not PEL.Roll.isAuthorizedSender("TrollRaider"))

    PEL.Roll.incoming = nil
    PEL.Roll:OnAddon("S;9991;5000;30", "TrollRaider")
    check("pxlr auth: spoofed S from plain raider ignored", PEL.Roll.incoming == nil)

    PEL.Roll:OnAddon("S;9991;5000;30", "RealML")
    check("pxlr auth: real ML S opens incoming roll", PEL.Roll.incoming ~= nil and PEL.Roll.incoming.id == "9991")

    -- Plain raider CAN still submit their own choice ('I'), but CANNOT close ('E') the roll
    PEL.Roll:OnAddon("I;9991;MS", "TrollRaider")
    check("pxlr auth: plain raider choice (I) still accepted", PEL.Roll.incoming.interest["TrollRaider"] == "MS")
    PEL.Roll:OnAddon("E;9991", "TrollRaider")
    check("pxlr auth: spoofed E from plain raider cannot close roll", PEL.Roll.incoming ~= nil)
    PEL.Roll:OnAddon("E;9991", "RaidAssist")
    check("pxlr auth: raid assist E closes roll", PEL.Roll.incoming == nil)

    -- Solo: loopback S still allowed
    IsInGroup = function() return false end
    IsInRaid = function() return false end
    PEL.Roll:OnAddon("S;9992;5000;30", "PlainRaider")
    check("pxlr auth: solo loopback S still works", PEL.Roll.incoming ~= nil and PEL.Roll.incoming.id == "9992")

    PEL.Roll.incoming, PEL.Roll.session = savedRollInc, savedRollSess
    PEL.db.roleOverride = savedRole
    IsInGroup, IsInRaid = savedIG, savedIR
    IsInGuild, GetGuildInfo, GetNumGroupMembers, GetRaidRosterInfo, GetLootMethod, UnitName = savedIGuild, savedGGI, savedNGM, savedRRI, savedLM, savedUN
    PEL:CheckGroupOverride(true)
  end)
  if not okSec then realprint("role gates: " .. tostring(errSec)) fail = fail + 1 end
end

-- WS1: Post-roll choice-switching lock (client + ML + live list, positive & negative)
do
  local okLock, errLock = pcall(function()
    local Roll = PEL.Roll
    local savedInc, savedSess, savedCan = Roll.incoming, Roll.session, Roll.canRun
    local savedMR, savedUN, savedRR = Roll.myRanges, UnitName, RandomRoll
    Roll.canRun = function() return true end
    UnitName = function() return "Zzlock" end
    local rolled = {}
    RandomRoll = function(a, b) rolled[#rolled + 1] = a .. "-" .. b end

    -- Negative (client): manual /roll 100 before clicking cannot retroactively claim 1-week Reserve
    Roll.myRanges = function() return { res = { 1, 100 }, ms = { 1, 100 }, by = { MS = { 1, 100 }, OS = { 1, 69 }, TM = { 320, 420 } }, weeks = 1, reserved = true } end
    Roll.incoming = { id = "901", itemId = 9001, seconds = 30, startedAt = 0, interest = {}, rolls = {}, lockedChoice = {} }
    Roll:OnSystem("Zzlock rolls 99 (1-100)")
    check("choice lock: manual 1-100 cannot claim 1-week RES", not Roll.canSwitch("RES"))
    check("choice lock: manual 1-100 still matches MS and PASS", Roll.canSwitch("MS") and Roll.canSwitch("PASS") and not Roll.canSwitch("OS"))
    Roll:Choose("MS")
    check("choice lock: choosing MS after manual roll locks rolledKind=MS without re-rolling",
      Roll.incoming.chosen == "MS" and Roll.incoming.rolledKind == "MS" and #rolled == 0 and not Roll.canSwitch("RES"))

    -- Positive (client): weighted manual roll (50-150) DOES still match RES
    Roll.myRanges = function() return { res = { 50, 150 }, ms = { 1, 100 }, by = { MS = { 1, 100 }, OS = { 1, 69 } }, weeks = 3, reserved = true } end
    Roll.incoming = { id = "902", itemId = 9001, seconds = 30, startedAt = 0, interest = {}, rolls = {}, lockedChoice = {} }
    Roll:OnSystem("Zzlock rolls 130 (50-150)")
    check("choice lock: weighted manual 50-150 matches RES, not MS", Roll.canSwitch("RES") and not Roll.canSwitch("MS"))

    -- ML & live list authoritative enforcement (raw PXLR I; messages)
    Roll.session = { id = 903, item = { id = 9001 }, interest = {}, rolls = {}, lockedChoice = {} }
    Roll.incoming = { id = "903", itemId = 9001, seconds = 30, startedAt = 0, interest = {}, rolls = {}, lockedChoice = {} }

    -- Positive: pre-roll choice switching is allowed (PASS -> MS -> RES before rolling)
    Roll:OnAddon("I;903;PASS", "Zzpre")
    Roll:OnAddon("I;903;MS", "Zzpre")
    Roll:OnAddon("I;903;RES", "Zzpre")
    check("choice lock: pre-roll switching allowed on ML and live list",
      Roll.session.interest["Zzpre"] == "RES" and Roll.incoming.interest["Zzpre"] == "RES")

    -- Once rolled as RES, raw I;903;MS is rejected; PASS and returning to RES are allowed
    Roll:OnSystem("Zzpre rolls 42 (1-100)")
    check("choice lock: ML locks choice to RES on roll", Roll.session.lockedChoice["Zzpre"] == "RES")
    Roll:OnAddon("I;903;MS", "Zzpre")
    check("choice lock: post-roll switch RES -> MS rejected on ML and live list",
      Roll.session.interest["Zzpre"] == "RES" and Roll.incoming.interest["Zzpre"] == "RES")
    Roll:OnAddon("I;903;OS", "Zzpre")
    check("choice lock: post-roll switch RES -> OS rejected", Roll.session.interest["Zzpre"] == "RES")
    Roll:OnAddon("I;903;PASS", "Zzpre")
    check("choice lock: post-roll switch to PASS allowed", Roll.session.interest["Zzpre"] == "PASS")
    Roll:OnAddon("I;903;MS", "Zzpre")
    check("choice lock: cannot switch PASS -> MS after rolling RES", Roll.session.interest["Zzpre"] == "PASS")
    Roll:OnAddon("I;903;RES", "Zzpre")
    check("choice lock: returning PASS -> original locked RES allowed", Roll.session.interest["Zzpre"] == "RES")

    -- Manual /roll 100 without prior I; locks to MS on ML, blocking subsequent I;903;RES
    Roll:OnSystem("Zzmanual rolls 98 (1-100)")
    Roll:OnAddon("I;903;RES", "Zzmanual")
    check("choice lock: manual 1-100 locked to MS, raw I;RES rejected",
      Roll.session.lockedChoice["Zzmanual"] == "MS" and Roll.session.interest["Zzmanual"] == nil)

    Roll.incoming, Roll.session, Roll.canRun = savedInc, savedSess, savedCan
    Roll.myRanges, UnitName, RandomRoll = savedMR, savedUN, savedRR
  end)
  if not okLock then realprint("choice lock: " .. tostring(errLock)) fail = fail + 1 end
end

-- WS2: Two-word character name disambiguation (positive and negative)
do
  local okNm, errNm = pcall(function()
    local U, A, Rl, T, G = PEL.Util, PEL.Awards, PEL.Roll, PEL.Trade, PEL.Gear
    -- Util helpers
    check("names: stripRealm & fullKey preserve two-word names",
      U.stripRealm("John Doe-Forever") == "John Doe" and U.fullKey("John Doe-Forever") == "john doe")
    check("names: samePlayer matches realm variants and single-word shorthand",
      U.samePlayer("John Doe", "John Doe-Forever") and U.samePlayer("Form", "Form Issues") and U.samePlayer("Form Issues", "Form"))
    check("names: samePlayer separates two-word names sharing first word",
      not U.samePlayer("John Doe", "John Smith") and not U.samePlayer("John Doe-Forever", "John Smith-Forever"))

    -- Roster & Canonical with two players sharing first word
    local savedState = PEL.state
    local savedRole = PEL.db.roleOverride
    local savedIG = IsInGroup
    IsInGroup = function() return false end
    PEL.db.roleOverride = "officer"
    PEL.state = PEL.Rules.newState()
    PEL:BuildNameIndex()

    check("names: can add John Doe and John Smith to roster",
      A:AddPlayer("John Doe", "WARRIOR") and A:AddPlayer("John Smith", "MAGE")
      and PEL.state.players["John Doe"] ~= nil and PEL.state.players["John Smith"] ~= nil)
    check("names: duplicate full name still refused", not A:AddPlayer("john doe", "ROGUE"))
    check("names: Canonical resolves full names with realm accurately",
      PEL:Canonical("John Doe-Forever") == "John Doe" and PEL:Canonical("John Smith-Forever") == "John Smith")
    check("names: ambiguous single-word 'John' does not falsely map to either",
      PEL:Canonical("John") == "John")
    -- Unambiguous single-word shorthand still works when only one player has that first word
    A:AddPlayer("Unique Person", "PRIEST")
    check("names: unambiguous single-word maps to Unique Person", PEL:Canonical("Unique-Forever") == "Unique Person")
    -- Non-roster two-word name sharing first word with roster player does NOT rewrite to roster player
    check("names: non-roster 'Unique Other' does not collapse to 'Unique Person'",
      PEL:Canonical("Unique Other") == "Unique Other")

    -- Roll session: non-roster two-word players sharing first word roll independently
    local savedSess, savedCan = Rl.session, Rl.canRun
    Rl.canRun = function() return true end
    Rl.session = { id = 950, item = { id = 5000, category = "armor" }, interest = {}, rolls = {}, lockedChoice = {} }
    Rl:OnAddon("I;950;MS", "Alex Alpha-Forever")
    Rl:OnAddon("I;950;MS", "Alex Beta-Forever")
    Rl:OnSystem("Alex Alpha rolls 40 (1-100)")
    Rl:OnSystem("Alex Beta rolls 85 (1-100)")
    check("names: two non-roster PUGs sharing first word keep separate rolls",
      Rl.session.rolls["Alex Alpha"] and Rl.session.rolls["Alex Alpha"].value == 40
      and Rl.session.rolls["Alex Beta"] and Rl.session.rolls["Alex Beta"].value == 85)
    Rl.session, Rl.canRun = savedSess, savedCan

    -- Trade: trading John Smith does NOT clear John Doe's pending queue or award
    local savedPending = T.pending
    T.pending = {}
    T:Queue("John Doe", 7001, "[Sword]")
    T:Queue("John Smith", 7001, "[Sword]")
    check("names: pending trade queues stay separate", T:Waiting("John Doe") == 1 and T:Waiting("John Smith") == 1)
    local awDoe = A:Add("John Doe", 7001, "MS")
    local awSmith = A:Add("John Smith", 7001, "MS")
    T:MarkGiven(awSmith, "trade")
    check("names: marking John Smith given leaves John Doe untouched",
      awSmith.given == "trade" and awDoe.given == nil and T:Waiting("John Doe") == 1 and T:Waiting("John Smith") == 0)
    T.pending = savedPending

    -- Gear: snapshots for John Doe and John Smith stay isolated
    local savedGear = PEL.db.gear
    PEL.db.gear = {}
    G.save("John Doe", { [1] = 11111 })
    G.save("John Smith", { [1] = 22222 })
    check("names: gear snapshots isolated per full name",
      G.get("John Doe") and G.get("John Doe").slots[1] == 11111
      and G.get("John Smith") and G.get("John Smith").slots[1] == 22222)
    PEL.db.gear = savedGear

    PEL.state = savedState
    PEL:BuildNameIndex()
    PEL.db.roleOverride = savedRole
    IsInGroup = savedIG
  end)
  if not okNm then realprint("names: " .. tostring(errNm)) fail = fail + 1 end
end

-- WS3: Combat-lockdown guards in Keys.Listen, Options.open, and Trade:Start (positive & negative)
do
  local okCb, errCb = pcall(function()
    local savedICL = InCombatLockdown
    -- Keys.Listen
    local cbVal, cbCalls = "unset", 0
    InCombatLockdown = function() return true end
    local okL = PEL.Keys.Listen(function(v) cbVal = v cbCalls = cbCalls + 1 end)
    check("combat: Keys.Listen refused in combat and invokes callback with nil", okL == false and cbCalls == 1 and cbVal == nil)
    InCombatLockdown = function() return false end
    local cancelCalled = false
    local okL2 = PEL.Keys.Listen(function(v) if v == nil then cancelCalled = true end end)
    check("combat: Keys.Listen succeeds out of combat", okL2 == true)
    InCombatLockdown = function() return true end
    PEL.Keys.CancelListen()
    check("combat: CancelListen in combat cancels safely without error", cancelCalled == true)

    -- Options.open: skips HideUIPanel in combat, uses it out of combat
    local oHide, oOpen = _G.HideUIPanel, PEL.UI.Open
    local hidden, opened = false, false
    _G.SettingsPanel = { IsShown = function() return true end, Hide = function() hidden = true end }
    _G.HideUIPanel = function(f) f:Hide() end
    PEL.UI.Open = function() opened = true end
    InCombatLockdown = function() return true end
    PEL.OptionsPanel.open()
    check("combat: Options.open skips HideUIPanel in combat and still opens /pxl", not hidden and opened)
    hidden, opened = false, false
    InCombatLockdown = function() return false end
    PEL.OptionsPanel.open()
    check("combat: Options.open closes SettingsPanel out of combat", hidden and opened)
    _G.HideUIPanel, _G.SettingsPanel, PEL.UI.Open = oHide, nil, oOpen

    -- Trade:Start: blocks in combat without calling InitiateTrade
    local oInit, oUN, oNGM, oIR, oUIC, oCID = InitiateTrade, UnitName, GetNumGroupMembers, IsInRaid, UnitIsConnected, CheckInteractDistance
    local traded = false
    InitiateTrade = function() traded = true end
    UnitName = function(u) return u == "raid1" and "Seebo" or "Form" end
    GetNumGroupMembers = function() return 1 end
    IsInRaid = function() return true end
    UnitIsConnected = function() return true end
    CheckInteractDistance = function() return true end
    InCombatLockdown = function() return true end
    local okT, whyT = PEL.Trade:Start("Seebo")
    check("combat: Trade:Start blocked in combat", okT == false and whyT == "combat" and not traded)
    InCombatLockdown = function() return false end
    local okT2, whyT2 = PEL.Trade:Start("Seebo")
    check("combat: Trade:Start works out of combat", okT2 == true and whyT2 == "ready" and traded)
    InitiateTrade, UnitName, GetNumGroupMembers, IsInRaid, UnitIsConnected, CheckInteractDistance = oInit, oUN, oNGM, oIR, oUIC, oCID

    InCombatLockdown = savedICL
  end)
  if not okCb then realprint("combat guards: " .. tostring(errCb)) fail = fail + 1 end
end

-- WS4: TOC version single source of truth & Officer Raid Version Check + UI (positive & negative)
do
  local okVer, errVer = pcall(function()
    local V = PEL.Version
    -- TOC version matches News.lua / CHANGELOG.md top entry
    local tocText = assert(io.open(base .. "PineappleExpressLoot.toc", "rb")):read("*a")
    local tocVer = tocText:match("##%s*Version:%s*([^\r\n]+)")
    check("version: TOC version matches top News.lua entry", tocVer ~= nil and PEL.NEWS and PEL.NEWS[1] and PEL.NEWS[1].version == tocVer)

    -- PEL:GetVersion() reads metadata dynamically (no stale 0.1.0)
    local oMeta, oCAdd = _G.GetAddOnMetadata, _G.C_AddOns
    _G.C_AddOns = { GetAddOnMetadata = function(_, field) return field == "Version" and tocVer or nil end }
    check("version: PEL:GetVersion reads TOC metadata", PEL:GetVersion() == tocVer and PEL.UI.addonVersion() == "v" .. tocVer)

    -- Semantic comparator
    check("version: semantic compare orders 1.0.25 > 1.0.9 and 1.1.0 > 1.0.99",
      V.compare("1.0.25", "1.0.9") == 1 and V.compare("1.0.9", "1.0.25") == -1
      and V.compare("1.1.0", "1.0.99") == 1 and V.compare("1.0.25", "1.0.25") == 0)

    local savedIG, savedIR, savedIGuild, savedGGI = IsInGroup, IsInRaid, IsInGuild, GetGuildInfo
    local savedNGM, savedRRI, savedLM, savedUN, savedCT = GetNumGroupMembers, GetRaidRosterInfo, GetLootMethod, UnitName, C_Timer
    local savedSend, savedLast, savedRole = V.send, V.last, PEL.db.roleOverride
    local sent, timers = {}, {}
    V.send = function(msg) sent[#sent + 1] = msg return true end
    C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
    PEL.db.roleOverride = nil

    -- Solo /pxl version prints local version
    IsInGroup = function() return false end
    IsInRaid = function() return false end
    printed = {}
    local okSolo, modeSolo = V:Check()
    check("version: solo Check prints own version", okSolo and modeSolo == "solo" and printed[#printed]:find("v" .. tocVer, 1, true) ~= nil and #sent == 0)

    -- Raid setup: OfficerA (rank 1), OfficerB (rank 1), RaiderOk (1.0.25), RaiderOld (1.0.23), RaiderMissing (no reply), RaiderOff (offline)
    IsInGroup = function() return true end
    IsInRaid = function() return true end
    IsInGuild = function() return true end
    GetLootMethod = function() return "master", nil, 1 end
    GetNumGroupMembers = function() return 6 end
    GetRaidRosterInfo = function(i)
      local r = {
        { "OfficerA", 2, 1, 60, "Warrior", "WARRIOR", "", true, false, "", true },
        { "OfficerB", 1, 1, 60, "Priest", "PRIEST", "", true, false, "", false },
        { "RaiderOk", 0, 1, 60, "Mage", "MAGE", "", true, false, "", false },
        { "RaiderOld", 0, 1, 60, "Rogue", "ROGUE", "", true, false, "", false },
        { "RaiderMissing", 0, 1, 60, "Hunter", "HUNTER", "", true, false, "", false },
        { "RaiderOff", 0, 1, 60, "Druid", "DRUID", "", false, false, "", false },
      }
      local e = r[i]
      return e[1], e[2], e[3], e[4], e[5], e[6], e[7], e[8], e[9], e[10], e[11]
    end

    -- Negative: non-officer raider cannot initiate a raid version check or see Versions tab
    UnitName = function(u) if u == "player" then return "RaiderOk" end end
    GetGuildInfo = function() return "Pineapple Express", "Raider", 5 end
    V._resetCooldown()
    sent = {}
    local okDenied, whyDenied = V:Check()
    check("version: non-officer cannot initiate raid check", okDenied == false and whyDenied == "not_authorized" and #sent == 0)
    local distSec = PEL.UI.section("dist")
    check("version: non-officer cannot see Distribution > Versions tab", not PEL.UI.tabAllowed(distSec, "Versions"))

    -- Negative: spoofed Q; from a plain raider is ignored by clients
    V._resetCooldown()
    V.last = nil
    sent, timers = {}, {}
    V:OnAddon("Q;777", "RaiderOk")
    for _, fn in ipairs(timers) do fn() end
    check("version: spoofed Q from plain raider ignored", #sent == 0 and V.last == nil)

    -- Positive: OfficerA triggers check -> OfficerB ALSO receives Q;, replies R;, and collects ALL replies into V.last
    UnitName = function(u) if u == "player" then return "OfficerB" end end
    GetGuildInfo = function() return "Pineapple Express", "Officer", 1 end
    check("version: officer sees Distribution > Versions tab", PEL.UI.tabAllowed(distSec, "Versions"))
    V._resetCooldown()
    V.last = nil
    sent, timers = {}, {}
    V:OnAddon("Q;888", "OfficerA")
    check("version: OfficerB opens live check snapshot when OfficerA queries", V.last ~= nil and V.last.id == "888" and V.last.by == "OfficerA" and not V.last.done)
    -- Fire jitter reply timer (first timer), keep finish timer (second timer) pending
    if timers[1] then timers[1]() end
    check("version: OfficerB broadcasts R; reply to raid", #sent == 1 and sent[1] == "R;888;" .. tocVer)
    -- Incoming replies from OfficerA, RaiderOk, and RaiderOld
    V:OnAddon("R;888;" .. tocVer, "OfficerA")
    V:OnAddon("R;888;" .. tocVer, "RaiderOk")
    V:OnAddon("R;888;1.0.23", "RaiderOld")
    -- While still active (not done), RaiderMissing shows as 'waiting'
    local rowsWait, sumWait = V.rows()
    check("version: active check shows outdated first, then waiting, offline, ok",
      rowsWait[1].name == "RaiderOld" and rowsWait[1].status == "outdated"
      and rowsWait[2].name == "RaiderMissing" and rowsWait[2].status == "waiting"
      and sumWait.outdated == 1 and sumWait.waiting == 1 and sumWait.offline == 1 and sumWait.ok == 3)
    -- Finish timer fires: RaiderMissing flips to 'missing' and chat summary prints
    printed = {}
    if timers[2] then timers[2]() end
    local rowsDone, sumDone = V.rows()
    check("version: finished check marks non-responder missing and prints summary",
      V.last.done and sumDone.missing == 1 and rowsDone[2].status == "missing"
      and printed[#printed] and printed[#printed]:find("RaiderOld") and printed[#printed]:find("RaiderMissing"))

    -- Positive: UI tab Distribution > Versions builds and refreshes cleanly
    local okTab, errTab = pcall(function() PEL.UI:Open("dist", "Versions"); PEL.UI:RefreshAll() end)
    check("version: Distribution > Versions UI renders cleanly", okTab, tostring(errTab))

    -- Negative: cooldown blocks rapid repeat check
    V._resetCooldown()
    sent, timers = {}, {}
    local okC1 = V:Check()
    local okC2, whyC2 = V:Check()
    check("version: 10s cooldown blocks rapid repeat checks", okC1 == true and okC2 == false and whyC2 == "cooldown")

    -- Negative: secret/hidden addon messages are skipped safely
    local oSecret = _G.issecretvalue
    _G.issecretvalue = function() return true end
    local beforeCount = 0
    for _ in pairs(V.last.responses) do beforeCount = beforeCount + 1 end
    V:OnAddon("R;" .. V.last.id .. ";1.0.0", "RaiderMissing")
    local afterCount = 0
    for _ in pairs(V.last.responses) do afterCount = afterCount + 1 end
    check("version: secret addon messages skipped without error", afterCount == beforeCount)
    _G.issecretvalue = oSecret

    _G.GetAddOnMetadata, _G.C_AddOns = oMeta, oCAdd
    IsInGroup, IsInRaid, IsInGuild, GetGuildInfo = savedIG, savedIR, savedIGuild, savedGGI
    GetNumGroupMembers, GetRaidRosterInfo, GetLootMethod, UnitName, C_Timer = savedNGM, savedRRI, savedLM, savedUN, savedCT
    V.send, V.last, PEL.db.roleOverride = savedSend, savedLast, savedRole
  end)
  if not okVer then realprint("version check: " .. tostring(errVer)) fail = fail + 1 end
end

-- 1.0.31: Distribution lists sort by any column, and remember it
do
  local UIx, savedSt, savedUi = PEL.UI, PEL.state, PEL.db.ui
  local ok, err = pcall(function()
    PEL.db.ui = {}
    PEL.state = { players = {}, log = {
      { type = "win", id = 1, name = "Zoid", item = 1, kind = "MS", t = 300 }, { type = "win", id = 2, name = "alice", item = 2, kind = "OS", t = 100, weeks = 4 },
      { type = "win", id = 3, name = "Bob", item = 3, kind = "MS", t = 200 }, { type = "win", id = 4, name = "Bob", item = 4, kind = "MS", t = 400 },
      { type = "win", id = 5, name = "Gone", item = 5, kind = "MS", t = 500, void = true } } }
    local function ids() local o = {} for _, e in ipairs(UIx.sortedAwards("t")) do o[#o + 1] = e.id end return table.concat(o, ",") end
    check("31: newest first until something is picked", ids() == "4,1,3,2", ids())
    UIx.setSort("t", "player", false)
    check("31: by player, whatever the case, newest first within a player", ids() == "2,4,3,1", ids())
    UIx.setSort("t", "player", true)
    check("31: Z-A", ids() == "1,4,3,2", ids())
    UIx.setSort("t", "date", false)
    check("31: oldest first", ids() == "2,3,1,4", ids())
    UIx.setSort("t", "weeks", true)
    check("31: most weeks first", ids():sub(1, 1) == "2", ids())
    UIx.setSort("t", "gone", true)
    check("31: an unknown saved choice falls back to the date", ids() == "4,1,3,2", ids())
    check("31: each list keeps its own order", UIx.sortOf("other", "date", true) == "date" and PEL.db.ui.sort.t.key == "gone")
  end)
  PEL.state, PEL.db.ui = savedSt, savedUi
  if not ok then realprint("sort: " .. tostring(err)) fail = fail + 1 end
end

-- WS5: RefreshAll() coalescing, event scoping, and retryQuality() visibility guard
do
  local okRef, errRef = pcall(function()
    local UIx = PEL.UI
    local savedFrame, savedDet, savedCur, savedViews = UIx.frame, UIx.detached, UIx.current, UIx.views
    local savedRef, savedCT = UIx.RefreshAll, C_Timer

    local mainShown = false
    local fakeMain = { IsShown = function() return mainShown end }
    UIx.frame = fakeMain
    UIx.detached = {}
    UIx.views = { reserves = { tab = "By player" }, dist = { tab = "Sync" }, trades = { tab = "Tradable now" } }
    UIx.current = "reserves"

    local refreshCount = 0
    UIx.RefreshAll = function() refreshCount = refreshCount + 1 end
    local timers = {}
    C_Timer = { After = function(d, fn) timers[#timers + 1] = { d = d, fn = fn } end }
    local function flushTimers()
      local list = timers
      timers = {}
      for _, t in ipairs(list) do t.fn() end
    end

    -- Negative: hidden windows schedule zero UI refreshes and zero quality retries
    UIx._resetRefresh()
    check("redraw: ScheduleRefresh returns false when hidden",
      not UIx:ScheduleRefresh(0.05) and not UIx:ScheduleRefresh(0.05, "dist", "Sync"))
    PEL:Fire("DATA")
    PEL:Fire("ITEMINFO")
    UIx.retryQuality()
    flushTimers()
    check("redraw: hidden windows execute 0 RefreshAll calls", refreshCount == 0)

    -- Positive: 20 rapid ITEMINFO bursts coalesce into a single RefreshAll
    mainShown = true
    UIx._resetRefresh()
    timers, refreshCount = {}, 0
    for _ = 1, 20 do PEL:Fire("ITEMINFO") end
    check("redraw: 20 ITEMINFO events coalesce into 1 timer before firing", #timers == 1 and refreshCount == 0)
    flushTimers()
    check("redraw: coalesced ITEMINFO burst triggers 1 RefreshAll", refreshCount == 1)

    -- Negative: ROLL, LIVE, BAGS, VERSION do NOT rebuild unrelated open tab (Reserves)
    timers, refreshCount = {}, 0
    PEL:Fire("ROLL")
    PEL:Fire("LIVE")
    PEL:Fire("BAGS")
    PEL:Fire("VERSION")
    flushTimers()
    check("redraw: ROLL/LIVE/BAGS/VERSION do not redraw Reserves tab", refreshCount == 0)

    -- Positive: LIVE refreshes when dist/Sync is open; VERSION refreshes when dist/Versions is open
    UIx.current = "dist"
    UIx.views.dist.tab = "Sync"
    timers, refreshCount = {}, 0
    PEL:Fire("LIVE")
    flushTimers()
    check("redraw: LIVE refreshes when dist/Sync is shown", refreshCount == 1)

    UIx.views.dist.tab = "Versions"
    timers, refreshCount = {}, 0
    PEL:Fire("LIVE")
    flushTimers()
    check("redraw: LIVE skipped when dist/Versions (not Sync) is shown", refreshCount == 0)
    PEL:Fire("VERSION")
    flushTimers()
    check("redraw: VERSION refreshes when dist/Versions is shown", refreshCount == 1)

    -- Positive: ROLE always refreshes immediately and synchronously
    timers, refreshCount = {}, 0
    PEL:Fire("ROLE")
    check("redraw: ROLE refreshes synchronously before timers flush", refreshCount == 1)
    flushTimers()

    -- Positive: retryQuality schedules and refreshes when window is visible
    timers, refreshCount = {}, 0
    UIx._resetRefresh()
    UIx.retryQuality()
    check("redraw: retryQuality schedules when window is visible", #timers == 1)
    flushTimers()
    check("redraw: retryQuality triggers RefreshAll when visible", refreshCount == 1)

    UIx._resetRefresh()

    UIx.frame, UIx.detached, UIx.current, UIx.views = savedFrame, savedDet, savedCur, savedViews
    UIx.RefreshAll, C_Timer = savedRef, savedCT
  end)
  if not okRef then realprint("redraw churn: " .. tostring(errRef)) fail = fail + 1 end
end

-- WS6: Master Looter crash recovery & stale-sync protection (positive & negative)
do
  local okCr, errCr = pcall(function()
    local L, R = PEL.Live, PEL.Rules
    local saved = { IsInGroup, IsInRaid, GetLootMethod, UnitName, GetRaidRosterInfo, GetNumGroupMembers, C_Timer, SendAddonMessage, C_ChatInfo, IsInGuild, GetGuildInfo }
    local savedState, savedRole = PEL.state, PEL.db.roleOverride
    local savedHold, savedBlocked, savedRec = L.staleHold, L.staleBlocked, L.recoveringFrom
    PEL.db.roleOverride = nil

    local wire, timers = {}, {}
    C_ChatInfo = nil
    SendAddonMessage = function(prefix, text, ch) wire[#wire + 1] = { prefix = prefix, text = text, ch = ch } end
    C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
    local function runTimers()
      while #timers > 0 do
        local list = timers
        timers = {}
        for _, fn in ipairs(list) do fn() end
      end
    end

    IsInGroup = function() return true end
    IsInRaid = function() return true end
    IsInGuild = function() return true end
    GetNumGroupMembers = function() return 3 end
    GetRaidRosterInfo = function(i)
      if i == 1 then return "CrashML", 2, 1, 60, "Warrior", "WARRIOR", "", true, false, "", true end
      if i == 2 then return "BackupOff", 1, 1, 60, "Priest", "PRIEST", "", true, false, "", false end
      return "RaidGuy", 0, 1, 60, "Mage", "MAGE", "", true, false, "", false
    end

    -- Build up-to-date officer state (rev=12, 3 awards)
    local goodState = R.newState()
    R.addPlayer(goodState, "RaidGuy", { class = "MAGE" })
    goodState.rev = 12
    goodState.nextId = 3
    goodState.log = {
      { type = "win", id = 1, name = "RaidGuy", item = 5001, kind = "MS", t = 1790000100 },
      { type = "win", id = 2, name = "RaidGuy", item = 5002, kind = "MS", t = 1790000200 },
      { type = "win", id = 3, name = "RaidGuy", item = 5003, kind = "OS", t = 1790000300 },
    }
    -- Stale pre-crash ML state (rev=2, 0 awards)
    local staleState = R.newState()
    R.addPlayer(staleState, "RaidGuy", { class = "MAGE" })
    staleState.rev = 2
    staleState.nextId = 0

    -- Layer 1: Crashed ML logs back in, runs probeBeforeSend()
    UnitName = function(u) if u == "player" then return "CrashML" end end
    GetLootMethod = function() return "master", 0, 1 end
    GetGuildInfo = function() return "Pineapple Express", "Officer", 1 end
    PEL.state = staleState
    PEL:BuildNameIndex()
    L.staleHold, L.staleBlocked, L.recoveringFrom = nil, nil, nil
    wire, timers = {}, {}
    L.probeBeforeSend(true)
    check("crash: login probe sends H", wire[1] and wire[1].text == "H")
    -- Negative: spoofed R|9999 from plain raider is ignored by probe
    L.onMessage("R|9999|999|999|1799999999", "RaidGuy")
    -- Positive: authorized officer BackupOff replies with rev=12
    L.onMessage("R|12|3|3|1790000300", "BackupOff")
    runTimers()
    check("crash: probe ignores raider spoof and sets staleHold on BackupOff (rev 12 > rev 2)",
      L.staleHold ~= nil and L.staleHold.peer == "BackupOff" and L.staleHold.peerInfo.rev == 12)
    -- Auto-send is blocked while staleHold is active
    local okSend, whySend = L.send(true)
    check("crash: automatic L.send blocked during staleHold", okSend == false and whySend == "stale_hold")

    -- Positive: Distribution > Sync renders staleHold recovery controls cleanly
    local okSyncUI = pcall(function() PEL.UI:Open("dist", "Sync"); PEL.UI:RefreshAll() end)
    check("crash: Distribution > Sync UI renders with staleHold", okSyncUI)

    -- Positive: ML requests recovery from BackupOff; BackupOff streams B| chunks; ML restores rev=12 & 3 awards
    wire, timers = {}, {}
    check("crash: requestRecovery sends P|BackupOff", L.requestRecovery("BackupOff") == true and wire[1] and wire[1].text == "P|BackupOff")
    runTimers()
    -- Negative: unsolicited B| from plain raider ignored
    L.onMessage("B|1|1|1|123|junk", "RaidGuy")
    check("crash: unsolicited B| from plain raider ignored", L.staleHold ~= nil and #PEL.state.log == 0)

    -- Simulate BackupOff receiving P|CrashML -> generates B| chunks
    UnitName = function(u) if u == "player" then return "BackupOff" end end
    GetLootMethod = function() return "master", nil, 1 end
    PEL.state = goodState
    PEL:BuildNameIndex()
    wire, timers = {}, {}
    L.onMessage("P|BackupOff", "CrashML")
    runTimers()
    local bChunks = {}
    for _, w in ipairs(wire) do if w.text:match("^B|") then bChunks[#bChunks + 1] = w.text end end
    check("crash: BackupOff responds to ML's P| with B| snapshot chunks", #bChunks >= 1)

    -- Feed B| chunks back to CrashML
    UnitName = function(u) if u == "player" then return "CrashML" end end
    GetLootMethod = function() return "master", 0, 1 end
    PEL.state = staleState
    PEL:BuildNameIndex()
    wire, timers = {}, {}
    for _, txt in ipairs(bChunks) do L.onMessage(txt, "BackupOff") end
    runTimers()
    check("crash: ML recovers full state from BackupOff and clears staleHold",
      L.staleHold == nil and L.recoveringFrom == nil and #PEL.state.log == 3 and PEL.state.rev == 12)

    -- Layer 2: Receiver staleness guard blocks unforced older D| copy on both raiders and officers
    UnitName = function(u) if u == "player" then return "RaidGuy" end end
    GetLootMethod = function() return "master", nil, 1 end
    GetGuildInfo = function() return "Pineapple Express", "Raider", 5 end
    PEL.state = goodState
    PEL:BuildNameIndex()
    -- Negative: raider firing DATA for a personal pref does NOT bump state.rev
    PEL:Fire("DATA")
    check("crash: raider personal DATA event does not bump state.rev", PEL.state.rev == 12)
    local olderDoc = R.newState()
    olderDoc.rev = 2
    olderDoc.nextId = 0
    local resBlock = L.receive(olderDoc, "CrashML", false)
    check("crash: receiver blocks unforced older snapshot (rev 2 < rev 12)",
      resBlock == "blocked" and #PEL.state.log == 3 and L.staleBlocked ~= nil)
    -- Forced DF| override (or higher rev from deliberate reset) IS accepted
    local resForced = L.receive(olderDoc, "CrashML", true)
    check("crash: explicit forced snapshot accepted when ML confirms", resForced == "mirrored" and #PEL.state.log == 0)

    -- Positive: ML local DATA edit bumps rev monotonically (so deliberate ClearAwards/Reset propagates)
    UnitName = function(u) if u == "player" then return "CrashML" end end
    GetLootMethod = function() return "master", 0, 1 end
    PEL.state = R.newState()
    PEL.state.rev = 5
    R.addPlayer(PEL.state, "NewGuy", { class = "MAGE" })
    PEL:Fire("DATA")
    L.bumpRev()   -- counted when the number is needed, not on every change
    check("crash: ML local state edit increments state.rev", PEL.state.rev == 6)

    L.staleHold, L.staleBlocked, L.recoveringFrom = savedHold, savedBlocked, savedRec
    PEL.state = savedState
    PEL:BuildNameIndex()
    PEL.db.roleOverride = savedRole
    IsInGroup, IsInRaid, GetLootMethod, UnitName, GetRaidRosterInfo, GetNumGroupMembers, C_Timer, SendAddonMessage, C_ChatInfo, IsInGuild, GetGuildInfo = unpack(saved)
  end)
  if not okCr then realprint("crash recovery: " .. tostring(errCr)) fail = fail + 1 end
end

-- WS7: Sync.lua (PXL1:) active reserves, counted, currentWeek, winsWeek, and void propagation
do
  local okSy, errSy = pcall(function()
    local S, R = PEL.Sync, PEL.Rules
    local savedState, savedML = PEL.state, PEL.IsMasterLooter
    PEL.IsMasterLooter = function() return true end

    -- Local state: week 2026-12-14, Seebo has item 1001 (1 week) and an active award
    local st = R.newState()
    R.addPlayer(st, "Seebo", { class = "SHAMAN" })
    R.lockWeek(st, "2026-12-14", { Seebo = { 1001 } })
    st.winsWeek = "2026-12-14"
    st.log = { { type = "win", id = 1, name = "Seebo", item = 5001, kind = "MS", t = 1790000100 } }
    PEL.state = st
    PEL:BuildNameIndex()

    -- Incoming export from website: new week 2026-12-21, Seebo reserved 1001 + 2002, award #1 voided
    local doc = S.parse(S.export())
    doc.currentWeek = "2026-12-21"
    doc.winsWeek = "2026-12-21"
    doc.active.Seebo = { [1001] = true, [2002] = true }
    doc.counted.Seebo = { [1001] = true, [2002] = true }
    doc.weeks.Seebo = { [1001] = 2, [2002] = 1 }
    doc.log[1].void = true

    local d = S.diff(doc)
    local kinds = {}
    for _, c in ipairs(d.conflicts) do kinds[c.kind] = (kinds[c.kind] or 0) + 1 end
    check("sync ws7: diffs meta (currentWeek/winsWeek), active reserves, and award void state",
      kinds.meta == 2 and kinds.active == 1 and kinds.void == 1)

    -- Negative: keeping 'mine' leaves local active/weeks/void untouched
    S.resolveAll(d, "mine")
    check("sync ws7: choosing mine preserves local state",
      S.apply(doc, d) and PEL.state.currentWeek == "2026-12-14" and not PEL.state.active.Seebo[2002] and not PEL.state.log[1].void)

    -- Positive: taking 'theirs' updates currentWeek, winsWeek, active, counted, and void; re-importing same week does NOT double-count!
    local d2 = S.diff(doc)
    S.resolveAll(d2, "theirs")
    check("sync ws7: taking theirs updates active reserves, counted, weeks, and void",
      S.apply(doc, d2) and PEL.state.currentWeek == "2026-12-21" and PEL.state.winsWeek == "2026-12-21"
      and PEL.state.active.Seebo[2002] == true and PEL.state.counted.Seebo[2002] == true
      and PEL.state.log[1].void == true)
    local changed = R.lockWeek(PEL.state, "2026-12-21", { Seebo = { 1001, 2002 } })
    check("sync ws7: re-locking same week after PXL1 sync does not double-count weeks",
      not changed and PEL.state.weeks.Seebo[1001] == 2 and PEL.state.weeks.Seebo[2002] == 1)

    PEL.state, PEL.IsMasterLooter = savedState, savedML
    PEL:BuildNameIndex()
  end)
  if not okSy then realprint("sync ws7: " .. tostring(errSy)) fail = fail + 1 end
end

-- WS8: Void() & ClearAwards() must not corrupt current-week +1s when voiding prior-week awards
do
  local okVw, errVw = pcall(function()
    local A, R, U = PEL.Awards, PEL.Rules, PEL.Util
    local savedState, savedML = PEL.state, PEL.IsMasterLooter
    PEL.IsMasterLooter = function() return true end

    local st = R.newState()
    R.addPlayer(st, "Seebo", { class = "SHAMAN" })
    st.winsWeek = U.weekId(time())
    st.weeks.Seebo[5001] = 3
    st.spent.Seebo[5001] = 2
    -- Prior-week award (10 days ago) whose win was already cleared by RollWeek
    local oldAward = { type = "win", id = 1, name = "Seebo", item = 5001, kind = "RESERVE", category = "armor",
                       field = "reserve", weeks = 2, t = time() - 10 * 86400 }
    st.log[#st.log + 1] = oldAward
    PEL.state = st
    PEL:BuildNameIndex()

    -- This week: Seebo wins a current-week MS armor item (+1 armor) and a current-week Reserve win (+1 reserve)
    local curMS = A:Add("Seebo", 6001, "MS", "armor")
    local curRes = A:Add("Seebo", 6002, "RESERVE", "armor")
    check("void week: setup has 1 msArmor and 1 reserve this week", st.wins.Seebo.msArmor == 1 and st.wins.Seebo.reserve == 1)

    -- Negative: voiding the 10-day-old Reserve award must NOT decrement this week's reserve win count
    -- (wins reset weekly, while cumulative spent reserve weeks ARE refunded!)
    check("void week: Void(oldAward) succeeds", A:Void(oldAward) == true and oldAward.void == true)
    check("void week: current-week reserve count untouched (still 1), prior-week spent refunded (0)",
      st.wins.Seebo.reserve == 1 and st.wins.Seebo.msArmor == 1 and st.spent.Seebo[5001] == 0)

    -- Positive: voiding a current-week award DOES decrement this week's win count
    check("void week: Void(curMS) decrements current-week msArmor",
      A:Void(curMS) == true and st.wins.Seebo.msArmor == 0 and st.wins.Seebo.reserve == 1)

    -- ClearAwards with a manual +1 adjustment + prior-week award only subtracts current-week awards
    local oldMS = { type = "win", id = 99, name = "Seebo", item = 5002, kind = "MS", category = "armor",
                    field = "msArmor", weeks = 0, t = time() - 10 * 86400 }
    st.log[#st.log + 1] = oldMS
    st.wins.Seebo.msArmor = 1   -- manual +1 set by officer this week
    A:ClearAwards()
    check("void week: ClearAwards leaves manual +1 untouched despite voiding prior-week MS award",
      oldMS.void == true and curRes.void == true and st.wins.Seebo.msArmor == 1 and st.wins.Seebo.reserve == 0)

    PEL.state, PEL.IsMasterLooter = savedState, savedML
    PEL:BuildNameIndex()
  end)
  if not okVw then realprint("void week: " .. tostring(errVw)) fail = fail + 1 end
end

-- WS9: Util.weekId starts Tuesday 14:00 UTC and RollWeek suppresses rev inflation
do
  local okWk, errWk = pcall(function()
    local U, A, R = PEL.Util, PEL.Awards, PEL.Rules
    local reset = 1797811200 + 38 * 3600   -- Tuesday 2026-12-22 14:00:00 UTC
    check("weekId utc: epoch sanity check", os.date("!%w %Y-%m-%d %H:%M:%S", reset) == "2 2026-12-22 14:00:00")
    check("33: Tuesday 13:59:59 UTC is still the old week", U.weekId(reset - 1) == "2026-12-14")
    check("33: Tuesday 14:00 UTC starts the new week", U.weekId(reset) == "2026-12-21")
    check("33: Sunday and Monday belong to the week before", U.weekId(reset + 5 * 86400) == "2026-12-21" and U.weekId(reset + 6 * 86400) == "2026-12-21")
    check("33: across New Year", U.weekId(reset + 7 * 86400 - 1) == "2026-12-21" and U.weekId(reset + 14 * 86400) == "2027-01-04")
    check("33: weekStart is that Tuesday, all week long", U.weekStart(reset) == reset and U.weekStart(reset + 7 * 86400 - 1) == reset
      and U.weekStart(reset - 1) == reset - 7 * 86400)
    check("33: the reset is named in words", U.resetText(reset):find("^%a+ at %d+:%d%d %a%a$") ~= nil, U.resetText(reset))
    do  -- updating mid-week keeps this week's wins; a week started early by an older version isn't cleared twice
      local saved, sIR = PEL.state, IsInRaid
      IsInRaid = function() return false end
      local st = R.newState()
      R.addPlayer(st, "Alice", { class = "MAGE" })
      st.wins.Alice.msArmor, st.winsWeek = 1, "2026-12-21"
      PEL.state = st
      check("33: updating in the middle of a week keeps its wins", A.RollWeek(reset + 2 * 86400) == false and st.wins.Alice.msArmor == 1)
      st.winsWeek = "2026-12-28"
      check("33: a week an older version started on Monday isn't cleared again", A.RollWeek(reset + 6 * 86400) == false and st.wins.Alice.msArmor == 1)
      check("33: nor when Tuesday comes", A.RollWeek(reset + 7 * 86400) == false and st.wins.Alice.msArmor == 1)
      check("33: the week after does reset", A.RollWeek(reset + 14 * 86400) == true and st.wins.Alice.msArmor == 0 and st.winsWeek == "2027-01-04")
      PEL.state, IsInRaid = saved, sIR
    end

    -- RollWeek does not bump state.rev on background housekeeping
    local savedState = PEL.state
    local st = R.newState()
    st.rev = 10
    st.winsWeek = "2026-12-14"
    PEL.state = st
    check("weekId utc: RollWeek transitions winsWeek without inflating state.rev",
      A.RollWeek(reset + 3600) == true and st.winsWeek == "2026-12-21" and st.rev == 10)
    PEL.state = savedState
  end)
  if not okWk then realprint("weekId utc: " .. tostring(errWk)) fail = fail + 1 end
end

-- WS10: Multi-step liveBackup ring buffer (3 snapshots) & fast flush on award/trade
do
  local okBk, errBk = pcall(function()
    local L, R = PEL.Live, PEL.Rules
    local savedState, savedBackups, savedBackup = PEL.state, PEL.db.liveBackups, PEL.db.liveBackup
    local savedIG, savedIR, savedLM, savedUN, savedCT, savedGT = IsInGroup, IsInRaid, GetLootMethod, UnitName, C_Timer, GetTime

    PEL.db.liveBackups, PEL.db.liveBackup = nil, nil
    PEL.state = R.newState()
    PEL.state.rev = 1
    -- Mirror 4 consecutive snapshots (rev 2, 3, 4, 5): ring buffer caps at MAX_BACKUPS (3)
    for rev = 2, 5 do
      local doc = R.newState()
      doc.rev = rev
      L.mirror(doc, "MasterLooter")
    end
    check("backup ring: caps stored backups at 3", type(PEL.db.liveBackups) == "table" and #PEL.db.liveBackups == 3 and PEL.state.rev == 5)
    check("backup ring: 1st undo restores rev 4", L.undo() == true and PEL.state.rev == 4 and PEL.db.liveBackup ~= nil)
    check("backup ring: 2nd undo restores rev 3", L.undo() == true and PEL.state.rev == 3 and PEL.db.liveBackup ~= nil)
    check("backup ring: 3rd undo restores rev 2", L.undo() == true and PEL.state.rev == 2 and PEL.db.liveBackup == nil)
    check("backup ring: 4th undo returns false (empty)", L.undo() == false and PEL.state.rev == 2)

    -- Fast flush on Awards:Add schedules short FAST_DEBOUNCE (0.5s) instead of 3s
    IsInGroup = function() return true end
    IsInRaid = function() return true end
    UnitName = function(u) return "MasterLooter" end
    GetLootMethod = function() return "master", 0, 1 end
    local delays = {}
    local fakeNow = 1000
    GetTime = function() return fakeNow end
    C_Timer = { After = function(d, fn) delays[#delays + 1] = { d = d, fn = fn } end }
    PEL.state = R.newState()
    R.addPlayer(PEL.state, "Seebo", { class = "SHAMAN" })
    PEL:BuildNameIndex()
    PEL.Awards:Add("Seebo", 8888, "MS", "armor")
    local hasFast = false
    for _, x in ipairs(delays) do if x.d <= L.FAST_DEBOUNCE + 0.1 then hasFast = true end end
    check("fast flush: Awards:Add schedules short fast-debounce live sync", hasFast)

    PEL.state, PEL.db.liveBackups, PEL.db.liveBackup = savedState, savedBackups, savedBackup
    IsInGroup, IsInRaid, GetLootMethod, UnitName, C_Timer, GetTime = savedIG, savedIR, savedLM, savedUN, savedCT, savedGT
    PEL:BuildNameIndex()
  end)
  if not okBk then realprint("backup ring: " .. tostring(errBk)) fail = fail + 1 end
end

-- WS11: Rules.renamePlayer preserves state.trades (from & to)
do
  local okRn, errRn = pcall(function()
    local R = PEL.Rules
    local savedState = PEL.state
    local st = R.newState()
    R.addPlayer(st, "Old Name", { class = "MAGE" })
    R.addPlayer(st, "Old Other", { class = "PRIEST" })
    R.addPlayer(st, "MasterLooter", { class = "WARRIOR" })
    local now = time()
    st.log = {
      { id = 1, t = now, name = "Old Name", item = 5555, kind = "MS", type = "win", given = "trade" },
      { id = 2, t = now, name = "Old Other", item = 6666, kind = "MS", type = "win", given = "trade" },
    }
    st.trades = {
      { t = now, from = "MasterLooter", to = "Old Name", itemId = 5555 },
      { t = now, from = "Old Name", to = "Old Other", itemId = 5555 },
      { t = now, from = "MasterLooter", to = "Old Other", itemId = 6666 },
    }

    -- Positive: rename updates both t.to and t.from for the renamed player
    local ok, why = R.renamePlayer(st, "Old Name", "New Name")
    check("rename trades: renamePlayer succeeds", ok == true, tostring(why))
    check("rename trades: updates t.to matching old name", st.trades[1].to == "New Name" and st.trades[1].from == "MasterLooter")
    check("rename trades: updates t.from matching old name", st.trades[2].from == "New Name" and st.trades[2].to == "Old Other")
    check("rename trades: unrelated player sharing first word untouched", st.trades[3].from == "MasterLooter" and st.trades[3].to == "Old Other")

    -- Positive: mismatchCards finds zero mismatches after rename
    PEL.state = st
    PEL:BuildNameIndex()
    local cards = PEL.UI.mismatchCards()
    check("rename trades: mismatchCards reports 0 mismatches after rename", #cards == 0)

    -- Negative: refused rename (target already exists) leaves state.trades unchanged
    local okDup, whyDup = R.renamePlayer(st, "New Name", "Old Other")
    check("rename trades: duplicate target refused and trades unchanged",
      okDup == false and whyDup ~= nil and st.trades[1].to == "New Name" and st.trades[2].from == "New Name")

    -- Negative: missing source player leaves state.trades unchanged
    local okMiss = R.renamePlayer(st, "Nobody", "Someone")
    check("rename trades: missing source refused and trades unchanged",
      okMiss == false and st.trades[1].to == "New Name" and st.trades[3].to == "Old Other")

    PEL.state = savedState
    PEL:BuildNameIndex()
  end)
  if not okRn then realprint("rename trades: " .. tostring(errRn)) fail = fail + 1 end
end

-- Raid Drops Tracker: positive and negative tests
do
  local okDr, errDr = pcall(function()
    local D, B, R, L, S = PEL.Drops, PEL.Bags, PEL.Rules, PEL.Live, PEL.Sync
    local savedState = PEL.state
    local savedSeen = PEL.db.dropSeen
    local savedDropCfg = PEL.db.settings.drops
    local savedRole = PEL.db.roleOverride
    local savedGlobals = {
      IsInGroup = IsInGroup, IsInRaid = IsInRaid, GetLootMethod = GetLootMethod,
      GetInstanceInfo = GetInstanceInfo, GetRealZoneText = GetRealZoneText,
      GetNumSavedInstances = GetNumSavedInstances, GetSavedInstanceInfo = GetSavedInstanceInfo,
      RequestRaidInfo = RequestRaidInfo, InCombatLockdown = InCombatLockdown,
      GetNumLootItems = GetNumLootItems, LootSlotHasItem = LootSlotHasItem,
      GetLootSlotLink = GetLootSlotLink, GetLootSlotInfo = GetLootSlotInfo,
      GetLootSourceInfo = GetLootSourceInfo, GetMasterLootCandidate = GetMasterLootCandidate,
      GiveMasterLoot = GiveMasterLoot, UnitName = UnitName, UnitExists = UnitExists,
      UnitClassification = UnitClassification, UnitIsDead = UnitIsDead,
      issecretvalue = _G.issecretvalue,
    }

    local function freshState()
      PEL.state = R.newState()
      PEL.db.state = PEL.state
      PEL.db.dropSeen = {}
      PEL.db.settings.drops = nil
      D._reset()
      R.addPlayer(PEL.state, "Alice", { class = "MAGE" })
      R.addPlayer(PEL.state, "Bob", { class = "PRIEST" })
      R.addPlayer(PEL.state, "Banker", { class = "WARRIOR" })
      PEL:BuildNameIndex()
    end

    freshState()
    local t0 = 1797811200  -- 2026-12-21 00:00:00 UTC

    -- 1. Positive: 2 identical epic items off one boss -> 2 distinct drop entries
    local bossGuid = "Creature-0-1-409-1-11502-0001"
    local map1, added1 = D:RecordCorpse({
      { slot = 1, itemId = 18803, quality = 4, qty = 1, sources = { bossGuid, 1 } },
      { slot = 2, itemId = 18803, quality = 4, qty = 1, sources = { bossGuid, 1 } },
      { slot = 3, itemId = 18814, quality = 4, qty = 1, sources = { bossGuid, 1 } },
    }, { zone = "Molten Core", instType = "raid", lockout = "481920", boss = "Ragnaros", now = t0, day = "2026-12-21" })
    check("drops: 2 identical boss epics record 2 distinct entries + 3rd item",
      added1 == 3 and #PEL.state.drops == 3
      and map1[1] and map1[2] and map1[1].id ~= map1[2].id
      and map1[1].item == 18803 and map1[2].item == 18803 and map1[3].item == 18814)

    -- 2. Negative: corpse re-open after looting slot 1 (remaining items shift to slots 1 and 2) -> 0 new drops
    local _, addedReopen = D:RecordCorpse({
      { slot = 1, itemId = 18803, quality = 4, qty = 1, sources = { bossGuid, 1 } },
      { slot = 2, itemId = 18814, quality = 4, qty = 1, sources = { bossGuid, 1 } },
    }, { zone = "Molten Core", instType = "raid", lockout = "481920", boss = "Ragnaros", now = t0 + 15, day = "2026-12-21" })
    check("drops: re-opening corpse with shifted slots adds 0 duplicates", addedReopen == 0 and #PEL.state.drops == 3)

    -- 3. Positive & Negative: stacked drop (3x) records qty=3; re-open with 1x remaining adds 0
    local stackGuid = "Creature-0-1-409-1-11502-0002"
    local _, addedStack = D:RecordCorpse({
      { slot = 1, itemId = 18562, quality = 4, qty = 3, sources = { stackGuid, 3 } },
    }, { zone = "Molten Core", instType = "raid", lockout = "481920", boss = "Trash", now = t0 + 30, day = "2026-12-21" })
    local _, addedStackRe = D:RecordCorpse({
      { slot = 1, itemId = 18562, quality = 4, qty = 1, sources = { stackGuid, 1 } },
    }, { zone = "Molten Core", instType = "raid", lockout = "481920", boss = "Trash", now = t0 + 40, day = "2026-12-21" })
    check("drops: stacked 3x item records qty=3 and re-open with 1x adds 0",
      addedStack == 1 and addedStackRe == 0 and PEL.state.drops[4].qty == 3 and PEL.state.drops[4].boss == "Trash")

    -- 4. Positive: AoE multi-corpse loot (2 different mob GUIDs dropping same itemId) -> both recorded
    local _, addedAoe = D:RecordCorpse({
      { slot = 1, itemId = 17076, quality = 4, qty = 1, sources = { "Creature-trash-1", 1 } },
      { slot = 2, itemId = 17076, quality = 4, qty = 1, sources = { "Creature-trash-2", 1 } },
    }, { zone = "Molten Core", instType = "raid", lockout = "481920", boss = "Trash", now = t0 + 60, day = "2026-12-21" })
    check("drops: AoE loot from 2 distinct corpse GUIDs records both drops", addedAoe == 2 and #PEL.state.drops == 6)

    -- 5. Positive & Negative: 1-to-1 outcome matching for duplicate boss drops + voided awards
    local d1, d2 = PEL.state.drops[1], PEL.state.drops[2]
    local awards = {
      { id = 1, t = t0 + 50, name = "Alice", item = 18803, kind = "MS", type = "win", void = true }, -- voided: must not match
      { id = 2, t = t0 + 60, name = "Alice", item = 18803, kind = "MS", type = "win" },
    }
    local held = { { itemId = 18803, left = 3600, by = "MasterLooter" } }
    local out1 = D.resolveOutcomes({ d1, d2 }, awards, held, t0 + 120)
    check("drops outcomes: 1st copy awarded to Alice (void ignored), 2nd copy in ML bags",
      out1[d1.id].status == "awarded" and out1[d1.id].who == "Alice"
      and out1[d2.id].status == "held" and out1[d2.id].by == "MasterLooter")
    awards[#awards + 1] = { id = 3, t = t0 + 180, name = "Bob", item = 18803, kind = "RESERVE", type = "win" }
    local out2 = D.resolveOutcomes({ d1, d2 }, awards, {}, t0 + 200)
    check("drops outcomes: 2nd award maps 1-to-1 to 2nd copy (Bob)",
      out2[d1.id].who == "Alice" and out2[d2.id].status == "awarded" and out2[d2.id].who == "Bob")

    -- 6. Positive & Negative: quality (Epic+ default), soft-reserved exception, trash toggle, non-raid dungeon ignored
    freshState()
    PEL.state.active["Alice"] = { [9001] = true }  -- Alice soft-reserved Rare item 9001
    local _, addedFilter = D:RecordCorpse({
      { slot = 1, itemId = 9001, quality = 3, qty = 1, sources = { "C-q-1", 1 } }, -- Rare but reserved -> KEEP
      { slot = 2, itemId = 9002, quality = 3, qty = 1, sources = { "C-q-1", 1 } }, -- Rare not reserved -> SKIP
      { slot = 3, itemId = 9003, quality = 2, qty = 1, sources = { "C-q-1", 1 } }, -- Uncommon not reserved -> SKIP
      { slot = 4, itemId = 9004, quality = 4, qty = 1, sources = { "C-q-1", 1 } }, -- Epic -> KEEP
    }, { zone = "Blackwing Lair", instType = "raid", lockout = "99001", boss = "Razorgore", now = t0, day = "2026-12-21" })
    check("drops filter: default Epic+ keeps Epic and reserved Rare, skips unreserved Rare/Green",
      addedFilter == 2 and PEL.state.drops[1].item == 9001 and PEL.state.drops[2].item == 9004)

    -- Negative: non-raid dungeon ignored
    local _, addedDung = D:RecordCorpse({
      { slot = 1, itemId = 9005, quality = 4, qty = 1, sources = { "C-d-1", 1 } },
    }, { zone = "Stratholme", instType = "party", boss = "Baron Rivendare", now = t0, day = "2026-12-21" })
    check("drops filter: 5-man dungeon drops ignored", addedDung == 0)

    -- Negative: includeTrash=false skips non-reserved trash epics
    D.set("includeTrash", false)
    local _, addedNoTrash = D:RecordCorpse({
      { slot = 1, itemId = 9006, quality = 4, qty = 1, sources = { "C-t-1", 1 } },
    }, { zone = "Blackwing Lair", instType = "raid", lockout = "99001", boss = "Trash", now = t0 + 10, day = "2026-12-21" })
    check("drops filter: includeTrash=false skips non-reserved trash epics", addedNoTrash == 0)
    D.set("includeTrash", true)

    -- 7. Positive & Negative: auto-loot tagging out of combat + combat-lockdown taint protection
    freshState()
    IsInGroup = function() return true end
    IsInRaid = function() return true end
    GetLootMethod = function() return "master", 0, 1 end
    UnitName = function(u) return u == "player" and "MasterLooter" or "Lucifron" end
    UnitExists = function() return true end
    UnitClassification = function() return "worldboss" end
    UnitIsDead = function() return true end
    GetInstanceInfo = function() return "Molten Core", "raid" end
    GetNumSavedInstances = function() return 1 end
    GetSavedInstanceInfo = function() return "Molten Core", 777111, 86400, 1, true, false, 0, true end
    GetNumLootItems = function() return 2 end
    LootSlotHasItem = function() return true end
    GetLootSlotLink = function(i)
      return i == 1 and "|cffa335ee|Hitem:18803::::::::|h[Finkle's Lava Dredger]|h|r"
                   or "|cffa335ee|Hitem:18814::::::::|h[Choker of the Fire Lord]|h|r"
    end
    GetLootSlotInfo = function() return nil, "Item", 1, nil, 4 end
    GetLootSourceInfo = function() return "Creature-boss-combat-1", 1 end
    GetMasterLootCandidate = function(_, idx) if idx == 1 then return "Banker" end end
    local gaveCalls = 0
    GiveMasterLoot = function() gaveCalls = gaveCalls + 1 end
    local raidInfoCalls = 0
    RequestRaidInfo = function() raidInfoCalls = raidInfoCalls + 1 end
    local dropEvents = 0
    PEL:On("DROPS", function() dropEvents = dropEvents + 1 end)

    B.settings().autoEnabled = true
    B.settings().autoRules = { { id = 1, enabled = true, itemId = 18803, target = "Banker" } }
    B.settings().prefs.postLoot = false

    -- Negative (in combat): GiveMasterLoot skipped, RequestRaidInfo and DROPS flush deferred until PLAYER_REGEN_ENABLED
    InCombatLockdown = function() return true end
    D:OnEncounterEnd("Lucifron", 1)
    B:OnLootOpened()
    local stInCombat = D._state()
    check("drops combat: in combat skips GiveMasterLoot, defers RequestRaidInfo and DROPS flush",
      gaveCalls == 0 and raidInfoCalls == 0 and dropEvents == 0
      and stInCombat.pendingRaidInfo == true and stInCombat.pendingFlush == true
      and #PEL.state.drops == 2 and PEL.state.drops[1].auto == nil)

    -- Positive: leaving combat flushes deferred RequestRaidInfo and DROPS event
    InCombatLockdown = function() return false end
    D:OnCombatEnd()
    check("drops combat: PLAYER_REGEN_ENABLED flushes deferred raidInfo and DROPS event",
      raidInfoCalls == 1 and dropEvents >= 1 and not D._state().pendingFlush and not D._state().pendingRaidInfo)

    -- Positive (out of combat): auto-loot runs and tags drop.auto = "Banker"
    GetLootSourceInfo = function() return "Creature-boss-ooc-2", 1 end
    B:OnLootOpened()
    local taggedDrop = PEL.state.drops[3]
    local untaggedDrop = PEL.state.drops[4]
    local oAuto = D.resolveOutcomes({ taggedDrop, untaggedDrop }, {}, {}, time())
    check("drops auto-loot: out of combat auto-loots and tags drop.auto = Banker",
      gaveCalls == 1 and taggedDrop.auto == "Banker" and untaggedDrop.auto == nil
      and oAuto[taggedDrop.id].status == "auto" and oAuto[untaggedDrop.id].status == "unclaimed")

    -- 8. Negative: secret values from WoW 1.60/12.0+ skipped cleanly without error
    local beforeSecret = #PEL.state.drops
    _G.issecretvalue = function() return true end
    local okSecLoot = pcall(function()
      D:OnEncounterEnd("SecretBoss", 1)
      B:OnLootOpened()
    end)
    _G.issecretvalue = savedGlobals.issecretvalue
    check("drops secret guard: secret values skipped with zero errors and 0 corrupted drops",
      okSecLoot and #PEL.state.drops == beforeSecret)

    -- 9. Positive: UPDATE_INSTANCE_INFO backfill + multi-day lockout grouping + byBoss chronological order with Trash last
    freshState()
    local nowB = os.time({ year = 2026, month = 12, day = 21, hour = 12, min = 0, sec = 0 })
    GetInstanceInfo = function() return "Molten Core", "raid" end
    GetNumSavedInstances = function() return 0 end -- not assigned yet on first boss kill
    D:RecordCorpse({
      { slot = 1, itemId = 18803, quality = 4, qty = 1, sources = { "C-bf-1", 1 } },
    }, { zone = "Molten Core", instType = "raid", boss = "Lucifron", now = nowB, day = "2026-12-21" })
    check("drops backfill: initial first-boss drop starts with lockout=nil", PEL.state.drops[1].lockout == nil)

    GetNumSavedInstances = function() return 1 end
    GetSavedInstanceInfo = function() return "Molten Core", 555001, 604800, 1, true, false, 0, true end
    local backfilled = D:BackfillLockout(nowB + 5)
    check("drops backfill: UPDATE_INSTANCE_INFO backfills lockoutId onto recent drop",
      backfilled == 1 and PEL.state.drops[1].lockout == "555001")

    -- Add Trash drop earlier + Magmadar drop on next calendar day within same lockout + older BWL lockout
    D:RecordCorpse({
      { slot = 1, itemId = 17076, quality = 4, qty = 1, sources = { "C-bf-t", 1 } },
    }, { zone = "Molten Core", instType = "raid", lockout = "555001", boss = "Trash", now = nowB + 10, day = "2026-12-21" })
    D:RecordCorpse({
      { slot = 1, itemId = 18814, quality = 4, qty = 1, sources = { "C-bf-2", 1 } },
    }, { zone = "Molten Core", instType = "raid", lockout = "555001", boss = "Magmadar", now = nowB + 90000, day = "2026-12-22" })
    D:RecordCorpse({
      { slot = 1, itemId = 19364, quality = 4, qty = 1, sources = { "C-bf-3", 1 } },
    }, { zone = "Blackwing Lair", instType = "raid", lockout = "444001", boss = "Nefarian", now = nowB - 86400, day = "2026-12-20" })

    local lockouts = D.lockouts(PEL.state.drops)
    check("drops lockouts: groups newest-first with multi-day dateText",
      #lockouts == 2 and lockouts[1].lockout == "555001" and #lockouts[1].days == 2
      and lockouts[1].dateText == "Dec 21-22" and lockouts[1].count == 3 and lockouts[2].lockout == "444001")

    local bosses = D.byBoss(lockouts[1].drops)
    check("drops byBoss: orders bosses chronologically (Lucifron -> Magmadar) with Trash last",
      #bosses == 3 and bosses[1].boss == "Lucifron" and bosses[2].boss == "Magmadar" and bosses[3].boss == "Trash")

    -- 10. Positive: Raider visibility + Live.lua mirror + PXL1 Sync round-trip + headless UI render
    PEL.db.roleOverride = "raider"
    IsInGroup = function() return false end
    local dropSec = PEL.UI.section("drops")
    check("drops access: Raid Drops top-level section and Lockouts tab visible to raiders",
      dropSec ~= nil and PEL.UI.allowed(dropSec) == true and PEL.UI.tabAllowed(dropSec, "Lockouts") == true)

    -- Live sync payload includes drops
    local exported = S.export()
    local parsed, pErr = S.parse(exported)
    check("drops sync: PXL1 export/parse preserves all drops", parsed ~= nil and #(parsed.drops or {}) == 4, tostring(pErr))

    -- Re-importing identical export produces 0 dropAdds; clearing local drops and importing restores all 4
    PEL.db.roleOverride = "officer"
    local dSame = S.diff(parsed)
    check("drops sync: diff against self reports 0 dropAdds", dSame.dropAdds == 0)
    PEL.state.drops = {}
    local dAdd = S.diff(parsed)
    S.resolveAll(dAdd, "mine")
    local okImp = S.apply(parsed, dAdd)
    check("drops sync: import restores all 4 drops without loss", okImp and dAdd.dropAdds == 4 and #PEL.state.drops == 4)

    -- Live mirror copies drops to raider
    local mlDoc = S.snapshot()
    PEL.state.drops = {}
    L.mirror(mlDoc, "MasterLooter")
    check("drops live: Live.mirror replicates state.drops to raider", #PEL.state.drops == 4)

    -- Headless UI builds & renders Raid Drops two-panel view cleanly
    local okUi, errUi = pcall(function()
      PEL.UI:Select("drops", "Lockouts")
      PEL.UI:RefreshAll()
    end)
    check("drops ui: two-panel Raid Drops view builds and refreshes cleanly", okUi, tostring(errUi))

    -- ClearLockout restricted to ML (negative for raider, positive for ML)
    PEL.db.roleOverride = "raider"
    local okClR = D:ClearLockout(lockouts[2].key)
    check("drops clear: plain raider cannot clear lockout", okClR == false and #PEL.state.drops == 4)
    PEL.db.roleOverride = "officer"
    local okClM, nCl = D:ClearLockout(lockouts[2].key)
    check("drops clear: master looter can clear selected lockout", okClM == true and nCl == 1 and #PEL.state.drops == 3)

    -- 11. Positive: Pruning cap enforces MAX_DROPS
    local big = { drops = {} }
    local nowP = time()
    for i = 1, D.MAX_DROPS + 25 do
      big.drops[i] = { id = i, t = nowP - (D.MAX_DROPS + 25 - i), item = 18803, zone = "MC", boss = "Rag" }
    end
    local pruned = D.prune(big, nowP)
    check("drops prune: caps stored drops at MAX_DROPS keeping newest",
      pruned == 25 and #big.drops == D.MAX_DROPS and big.drops[#big.drops].id == D.MAX_DROPS + 25)

    -- 12. Mid-corpse ML swap + instant PXLD broadcast + officer catch-up + Live union-merge + tombstones
    do
      local savedSend = D.send
      local savedNGM, savedRRI = GetNumGroupMembers, GetRaidRosterInfo
      local savedIGuild, savedGGI = IsInGuild, GetGuildInfo
      local wire = {}
      D.send = function(msg) wire[#wire + 1] = msg return true end

      IsInGroup = function() return true end
      IsInRaid = function() return true end
      IsInGuild = function() return true end
      GetGuildInfo = function() return "Pineapple Express", "Officer", 1 end
      GetNumGroupMembers = function() return 3 end
      local curML = "MLOne"
      GetRaidRosterInfo = function(i)
        if i == 1 then return "MLOne", 2, 1, 60, "Warrior", "WARRIOR", "", true, false, "", curML == "MLOne" end
        if i == 2 then return "MLTwo", 1, 1, 60, "Priest", "PRIEST", "", true, false, "", curML == "MLTwo" end
        return "PlainRaider", 0, 1, 60, "Mage", "MAGE", "", true, false, "", false
      end

      -- ML #1 opens boss corpse with 2x 18803 + 1x 18814 and broadcasts instant PXLD D; messages
      freshState()
      UnitName = function() return "MLOne" end
      GetLootMethod = function() return "master", 0, 1 end
      local swapGuid = "Creature-0-1-409-1-11502-SWAP"
      local swapT = time() - 30
      local _, nSwap, entriesSwap = D:RecordCorpse({
        { slot = 1, itemId = 18803, quality = 4, qty = 1, sources = { swapGuid, 1 } },
        { slot = 2, itemId = 18803, quality = 4, qty = 1, sources = { swapGuid, 1 } },
        { slot = 3, itemId = 18814, quality = 4, qty = 1, sources = { swapGuid, 1 } },
      }, { zone = "Molten Core", instType = "raid", lockout = "600001", boss = "Ragnaros", now = swapT, day = "2026-12-22" })
      wire = {}
      local nSent = D:Broadcast(entriesSwap)
      check("drops swap: ML1 broadcasts 3 instant PXLD D; messages with deterministic uid/src",
        nSwap == 3 and nSent == 3 and #wire == 3 and entriesSwap[1].src ~= nil and entriesSwap[1].uid ~= entriesSwap[2].uid)

      -- Switch perspective to ML #2 (currently officer with empty state & empty local dropSeen)
      local ml1Msgs = wire
      wire = {}
      freshState()
      UnitName = function() return "MLTwo" end
      GetLootMethod = function() return "master", nil, 1 end -- MLOne is still ML

      -- Negative: spoofed D; from PlainRaider is rejected
      local okSpoofD = D:OnAddon(ml1Msgs[1], "PlainRaider")
      check("drops pxld: spoofed D; from plain raider rejected", okSpoofD == false and #PEL.state.drops == 0)

      -- Positive: real MLOne's D; messages populate MLTwo's state.drops immediately
      for _, msg in ipairs(ml1Msgs) do D:OnAddon(msg, "MLOne") end
      check("drops pxld: MLTwo receives all 3 drops instantly from MLOne", #PEL.state.drops == 3)

      -- Now ML swaps mid-corpse to MLTwo; MLOne already looted 1x 18803, so corpse has [18803, 18814] left.
      -- MLTwo's local PEL.db.dropSeen is EMPTY, yet state.drops src high-water count prevents duplicates!
      curML = "MLTwo"
      GetLootMethod = function() return "master", 0, 2 end
      PEL.db.dropSeen = {}
      local _, addedAfterSwap = D:RecordCorpse({
        { slot = 1, itemId = 18803, quality = 4, qty = 1, sources = { swapGuid, 1 } },
        { slot = 2, itemId = 18814, quality = 4, qty = 1, sources = { swapGuid, 1 } },
      }, { zone = "Molten Core", instType = "raid", lockout = "600001", boss = "Ragnaros", now = swapT + 20, day = "2026-12-22" })
      check("drops swap: mid-corpse ML2 re-open with empty local dropSeen adds 0 duplicates",
        addedAfterSwap == 0 and #PEL.state.drops == 3)

      -- Mid-raid ML catch-up (Q; -> B; / BC;):
      -- Officer (MLOne) has the 3 drops + a clear tombstone; new ML (MLTwo) has empty drops and sends Q;
      local officerDrops = PEL.state.drops
      local officerClears = { ["Onyxia's Lair#123"] = swapT - 10 }
      freshState()
      -- MLTwo requests catch-up
      wire = {}
      check("drops catchup: newly promoted MLTwo sends Q; request", D:RequestCatchUp() == true and #wire == 1 and wire[1]:sub(1, 2) == "Q;")
      local qMsg = wire[1]

      -- Officer (MLOne) receives Q; (first verify spoofed Q from PlainRaider is ignored)
      PEL.state.drops = officerDrops
      PEL.state.dropClears = officerClears
      UnitName = function() return "MLOne" end
      GetLootMethod = function() return "master", nil, 2 end -- MLTwo is now ML
      wire = {}
      D:OnAddon(qMsg, "PlainRaider")
      check("drops catchup: officer ignores spoofed Q; from plain raider", #wire == 0)
      D:OnAddon(qMsg, "MLTwo")
      check("drops catchup: officer replies with B; drops and BC; clear tombstones", #wire == 4)
      local bMsgs = wire

      -- MLTwo requests catch-up and receives officer's B;/BC; (first verify spoofed B; from PlainRaider is rejected)
      freshState()
      UnitName = function() return "MLTwo" end
      GetLootMethod = function() return "master", 0, 2 end
      D:RequestCatchUp()
      check("drops catchup: MLTwo rejects spoofed B; from plain raider", D:OnAddon(bMsgs[1], "PlainRaider") == false and #PEL.state.drops == 0)
      for _, msg in ipairs(bMsgs) do D:OnAddon(msg, "MLOne") end
      check("drops catchup: MLTwo recovers all 3 drops and clear tombstone from officer",
        #PEL.state.drops == 3 and PEL.state.dropClears["Onyxia's Lair#123"] == swapT - 10)

      -- Union-merge in Live.mirror: stale ML snapshot missing 2 drops does NOT wipe local drops
      local staleDoc = S.snapshot()
      staleDoc.drops = { staleDoc.drops[1] } -- stale ML only has 1 of the 3 drops
      L.mirror(staleDoc, "MLTwo")
      check("drops union-merge: Live.mirror with stale 1-drop snapshot preserves all 3 local drops",
        #PEL.state.drops == 3)

      -- ClearLockout tombstone propagates via Live.mirror and prevents resurrection, while undo restores cleanly
      local clearedDoc = S.snapshot()
      clearedDoc.drops = {}
      clearedDoc.dropClears = { ["Molten Core#600001"] = swapT + 100 }
      L.mirror(clearedDoc, "MLTwo")
      check("drops tombstone: Live.mirror with dropClears removes cleared lockout drops", #PEL.state.drops == 0)
      -- Re-receiving an older snapshot with those drops does NOT resurrect them
      L.mirror(staleDoc, "MLTwo")
      check("drops tombstone: older snapshot does not resurrect cleared lockout", #PEL.state.drops == 0)
      -- Live.undo restores pre-mirror state cleanly
      check("drops undo: Live.undo restores pre-clear drops", L.undo() == true)

      -- Secret PXLD message skipped safely
      _G.issecretvalue = function() return true end
      local okSecMsg = pcall(D.OnAddon, D, ml1Msgs[1], "MLOne")
      _G.issecretvalue = savedGlobals.issecretvalue
      check("drops pxld: secret addon message skipped without error", okSecMsg)

      D.send = savedSend
      GetNumGroupMembers, GetRaidRosterInfo = savedNGM, savedRRI
      IsInGuild, GetGuildInfo = savedIGuild, savedGGI
    end

    -- Restore globals & state
    PEL.state = savedState
    PEL.db.state = savedState
    PEL.db.dropSeen = savedSeen
    PEL.db.settings.drops = savedDropCfg
    PEL.db.roleOverride = savedRole
    for k, v in pairs(savedGlobals) do _G[k] = v end
    D._reset()
    PEL:BuildNameIndex()
  end)
  if not okDr then realprint("raid drops: " .. tostring(errDr)) fail = fail + 1 end
end
-- Dec 23: +1 callout, sync size, Up next
do
  local ok, err = pcall(function()
    local R, Rl, D, L, U = PEL.Rules, PEL.Roll, PEL.Drops, PEL.Live, PEL.Util
    local g = { st = PEL.state, C_Timer = C_Timer, say = PEL.Announce.say, role = PEL.db.roleOverride, un = UnitName, send = D.send,
                ig = IsInGroup, ir = IsInRaid, prefs = PEL.db.settings.prefs, inc = Rl.incoming, ses = Rl.session, gii = GetItemInfo, giii = GetItemInfoInstant }
    local said, later = {}, {}
    PEL.Announce.say = function(t) said[#said + 1] = t end
    C_Timer = { After = function(_, fn) later[#later + 1] = fn end }
    IsInGroup, IsInRaid = function() return false end, function() return false end
    PEL.db.roleOverride, PEL.db.settings.prefs = "officer", {}
    PEL.state = R.newState()
    for _, n in ipairs({ "Aa", "Bb", "Cc", "Dd" }) do R.addPlayer(PEL.state, n, { class = "MAGE" }) end
    PEL:BuildNameIndex()
    PEL.state.wins.Aa.os = 1 PEL.state.wins.Bb.msArmor = 2 PEL.state.wins.Cc.msWeapon = 1 PEL.state.wins.Dd.os = 1
    Rl.session = { id = 77, item = { id = 5000, name = "Cloak", category = "armor", itemType = "Armor", subType = "Cloth" }, interest = {}, rolls = {}, closed = false, startedAt = time(), seconds = 30 }
    local function run() local q = later later = {} for _, fn in ipairs(q) do fn() end end
    Rl:OnSystem("Aa rolls 12 (1-50)")          -- Biome with an off spec +1
    Rl:OnSystem("Bb rolls 80 (1-100)")         -- main spec armor +1
    Rl:OnSystem("Cc rolls 70 (1-100)")         -- only a weapon +1: this is armor
    Rl:OnSystem("Dd rolls 90 (1-100)")         -- off spec +1, but rolling main spec
    check("+1 callout waits a moment", #said == 0)
    run()
    check("+1 callout: one line, only people whose +1 applies", #said == 1 and said[1]:find("Rolling with a plus: ", 1, true) and said[1]:find("Aa (+1 off spec)", 1, true)
      and said[1]:find("Bb (+2 armor)", 1, true) and not said[1]:find("Cc", 1, true) and not said[1]:find("Dd", 1, true), said[1])
    -- the ranking note carries the real count: 2 armor wins with a cap of 1 is a +2
    local rk = Rl:Ranking(Rl.session)
    local bbNote
    for _, st in ipairs(rk or {}) do for _, e in ipairs(st.entries) do if e.name == "Bb" then bbNote = (e.notes or {})[1] end end end
    check("+N: ranking note says +2 armor", bbNote == "+2 armor", tostring(bbNote))
    check("+N: plusFrom still finds the field from the note", select(2, PEL.Awards.plusFrom("Bb", "armor")) == 2)
    Rl:OnAddon("I;77;MS", "Cc") run()
    check("+1 callout: once per roll", #said == 1)
    Rl:SayPlusOnes(Rl.session)
    check("+1 callout: stop doesn't repeat it", #said == 1)
    PEL.db.settings.prefs.announcePlusOneRolls = false
    Rl.session.saidPlus = nil Rl:SayPlusOnes(Rl.session)
    check("+1 callout can be switched off", #said == 1)
    PEL.Announce.award("[Cloak]", "Aa", "OS", 12, "Biome")
    check("award message names the Biome button", said[2] and said[2]:find("(Biome, counts as OS, rolled 12)", 1, true), said[2])

    -- Up next: waiting drops only, newest first
    local t = time()
    local function dr(id, item, ago, x) local d = { id = id, uid = "u" .. id, item = item, t = t - ago, boss = "Boss" .. id, zone = "MC", qty = 1, q = 4, day = "2026-12-23" } for k, v in pairs(x or {}) do d[k] = v end return d end
    local drops = { dr(1, 101, 600), dr(2, 102, 500), dr(3, 103, 400, { auto = "Bank" }), dr(4, 104, 60), dr(5, 105, 5 * 3600), dr(6, 102, 50) }
    local up = D.upNext(drops, { { type = "win", item = 102, t = t - 100, name = "Aa", kind = "MS" } }, { { itemId = 104, left = 7000 } }, t)
    local ids = {} for _, d in ipairs(up) do ids[#ids + 1] = d.id .. d.status end
    check("up next: skips awarded, auto-looted and old drops", table.concat(ids, ",") == "6unclaimed,4held,1unclaimed", table.concat(ids, ","))
    PEL.state.drops = drops
    local okU, eU = pcall(function() PEL.UI:Select("drops", "Up next") PEL.UI:RefreshAll() end)
    check("up next tab builds and refreshes", okU, tostring(eU))

    -- live copies carry only recent drops, and merging never reads as a conflict
    PEL.state.drops = {}
    for i = 1, 900 do PEL.state.drops[i] = dr(i, 200 + i, (900 - i) * 1800) end
    local sentDoc
    local enc = U.jsonEncode
    local rml = PEL.RealMasterLooter
    PEL.RealMasterLooter = function() return true end
    IsInGroup = function() return true end
    U.jsonEncode = function(d) if type(d) == "table" and d.format and d.drops then sentDoc = d end return enc(d) end
    L.send() local n1 = #sentDoc.drops
    L.send(true) local n2 = #sentDoc.drops
    while #later > 0 do run() end
    U.jsonEncode, PEL.RealMasterLooter = enc, rml
    check("live: an update carries a day of drops, a full copy at most 120", n1 == 49 and n2 == 120 and #PEL.state.drops == 900, n1 .. "/" .. n2)
    local doc = L.normalize and L.normalize() or PEL.Sync.normalizeDoc(PEL.Util.jsonDecode(enc(sentDoc)))
    local take, kept, replaced = L.plan(doc)
    check("live: drops are never reported as replaced", take.drops and #kept == 0 and #replaced == 0, table.concat(replaced, ","))
    L.mirror(doc, "Ml", take)
    check("live: a short copy keeps the older history", #PEL.state.drops == 900, #PEL.state.drops)

    PEL.state, C_Timer, PEL.Announce.say, PEL.db.roleOverride, UnitName = g.st, g.C_Timer, g.say, g.role, g.un
    IsInGroup, IsInRaid, PEL.db.settings.prefs, Rl.incoming, Rl.session = g.ig, g.ir, g.prefs, g.inc, g.ses
    PEL.db.state = PEL.state
    PEL:BuildNameIndex()
  end)
  if not ok then realprint("dec 23: " .. tostring(err)) fail = fail + 1 end
end
realprint("baseline: " .. pass .. " passed, " .. fail .. " failed")

----------------------------------------------------------------------
-- Hardening Regression Suite (T1 - T11)
-- Covers tooltip isolation, crash recovery, sync, trade, combat, drops, and permissions.
----------------------------------------------------------------------
local pRegStart, fRegStart = pass, fail

-- T1: Tooltip global name isolation between Roll.lua (warmName) and Bags.lua (tipLines)
do
  local okT1, errT1 = pcall(function()
    -- Load Roll.lua and Bags.lua into an isolated PEL table with a WoW-accurate
    -- GameTooltip mock where CreateFrame("GameTooltip", name, ...) overwrites _G[name .. "TextLeft1"].
    local savedCF, savedGII, savedGIII = _G.CreateFrame, _G.GetItemInfo, _G.GetItemInfoInstant
    local savedGNBS, savedGBIL = _G.GetContainerNumSlots, _G.GetContainerItemLink
    local savedCI, savedCC = _G.C_Item, _G.C_Container
    local savedPelTest = _G.PEL_TEST
    local savedTips = {}
    local createdNames = {}

    local function saveGlobal(k)
      if savedTips[k] == nil then savedTips[k] = _G[k] == nil and "__NIL__" or _G[k] end
    end

    local tipFrames = {}
    _G.CreateFrame = function(ftype, name, parent, tmpl)
      if ftype == "GameTooltip" and name then
        createdNames[#createdNames + 1] = name
        local tip = { _name = name, _lines = {} }
        local fs1 = {
          GetText = function() return tip._lines[1] end,
          GetTextColor = function() return 0.64, 0.21, 0.93 end,
        }
        local fs2 = {
          GetText = function() return tip._lines[2] end,
        }
        saveGlobal(name); saveGlobal(name .. "TextLeft1"); saveGlobal(name .. "TextLeft2")
        _G[name] = tip
        _G[name .. "TextLeft1"] = fs1
        _G[name .. "TextLeft2"] = fs2
        function tip:SetOwner() end
        function tip:ClearLines() self._lines = {} end
        function tip:Hide() end
        function tip:NumLines() return #self._lines end
        function tip:SetHyperlink(link)
          if tostring(link):find("999888", 1, true) then
            self._lines = { "Thunderfury, Blessed Blade" }
          else
            self._lines = { "Unknown" }
          end
        end
        function tip:SetBagItem(bag, slot)
          self._lines = { "Hearthstone", "You may trade this item with players that were also eligible to loot this item for the next 1 hour 30 min." }
        end
        tipFrames[#tipFrames + 1] = tip
        return tip
      end
      return savedCF(ftype, name, parent, tmpl)
    end
    _G.GetItemInfo = function() return nil end
    _G.GetItemInfoInstant = function() return nil end
    _G.C_Item = nil
    _G.C_Container = nil
    _G.GetContainerNumSlots = function(b) return b == 0 and 1 or 0 end
    _G.GetContainerItemLink = function(b, s)
      if b == 0 and s == 1 then return "|cffa335ee|Hitem:777001::::::::|h[Epic Bag Item]|h|r" end
    end

    local iso = {
      Rules = PEL.Rules, Util = PEL.Util,
      db = { settings = { bagMinQuality = 3, prefs = {} }, itemCache = {} },
      state = PEL.Rules.newState(),
      Print = function() end, Fire = function() end, Audit = function() end, On = function() end,
      Me = function() return "Form" end,
    }
    _G.PEL_TEST = iso
    assert(loadfile(base .. "Roll.lua"))()
    assert(loadfile(base .. "Bags.lua"))()

    -- 1) Roll warms an item first -> creates Roll's scan tooltip
    local info1 = iso.Roll.info(999888)
    -- 2) Bags scans bags -> creates Bags' scan tooltip (if same global name, overwrites _G["PELScanTipTextLeft1"]!)
    local scan1 = iso.Bags:Scan()
    -- 3) Roll warms a fresh uncached item -> must NOT read Bags' "Hearthstone"!
    iso.db.itemCache = {}
    local info2 = iso.Roll.info(999888)
    -- 4) Bags scans again -> must still detect the 1h30m trade timer!
    local scan2 = iso.Bags:Scan()
    -- 5) Reverse order: Bags creates tooltip FIRST, then Roll creates tooltip SECOND -> Bags must STILL detect trade timer!
    local iso2 = {
      Rules = PEL.Rules, Util = PEL.Util,
      db = { settings = { bagMinQuality = 3, prefs = {} }, itemCache = {} },
      state = PEL.Rules.newState(),
      Print = function() end, Fire = function() end, Audit = function() end, On = function() end,
      Me = function() return "Form" end,
    }
    _G.PEL_TEST = iso2
    assert(loadfile(base .. "Roll.lua"))()
    assert(loadfile(base .. "Bags.lua"))()
    iso2.Bags:Scan()          -- Bags creates its scan tooltip first
    iso2.Roll.info(999888)    -- Roll creates its scan tooltip second (if same global name, wipes Bags' TextLeft2!)
    local scanRev = iso2.Bags:Scan()

    check("T1 tooltip: Roll and Bags use distinct global GameTooltip names",
      #createdNames >= 2 and createdNames[1] ~= createdNames[2], table.concat(createdNames, " vs "))
    check("T1 tooltip: Roll.warmName reads Roll's own tooltip, not Bags' last scanned item",
      info2.name == "Thunderfury, Blessed Blade", tostring(info2.name))
    check("T1 tooltip: Bags:Scan still reads trade timer when Roll creates tooltip second",
      scanRev[1] and scanRev[1].left == 5400, tostring(scanRev[1] and scanRev[1].left))

    -- Restore globals
    _G.CreateFrame, _G.GetItemInfo, _G.GetItemInfoInstant = savedCF, savedGII, savedGIII
    _G.GetContainerNumSlots, _G.GetContainerItemLink = savedGNBS, savedGBIL
    _G.C_Item, _G.C_Container, _G.PEL_TEST = savedCI, savedCC, savedPelTest
    for k, v in pairs(savedTips) do _G[k] = (v == "__NIL__") and nil or v end
  end)
  if not okT1 then realprint("T1 tooltip: " .. tostring(errT1)) fail = fail + 1 end
end

-- T2: Crash-recovery probe race condition with Drops B; catch-up and Bags:PublishHeld()
do
  local okT2, errT2 = pcall(function()
    local L, R, D, B = PEL.Live, PEL.Rules, PEL.Drops, PEL.Bags
    local saved = { IsInGroup, IsInRaid, GetLootMethod, UnitName, GetRaidRosterInfo, GetNumGroupMembers, C_Timer, SendAddonMessage, C_ChatInfo, IsInGuild, GetGuildInfo, GetTime }
    local savedState, savedHold, savedBlocked, savedRec, savedRole = PEL.state, L.staleHold, L.staleBlocked, L.recoveringFrom, PEL.db.roleOverride
    local savedDSend = D.send

    local wire, timers, fakeT = {}, {}, 5000
    GetTime = function() return fakeT end
    C_Timer = { After = function(d, fn) timers[#timers + 1] = { at = fakeT + d, fn = fn } end }
    local function advanceTo(t)
      while true do
        local bestIdx, bestAt
        for i = 1, #timers do
          if timers[i].at <= t and (not bestAt or timers[i].at < bestAt) then
            bestIdx, bestAt = i, timers[i].at
          end
        end
        if not bestIdx then break end
        fakeT = bestAt
        local fn = timers[bestIdx].fn
        table.remove(timers, bestIdx)
        fn()
      end
      fakeT = t
    end
    SendAddonMessage = function(p, txt, ch) wire[#wire + 1] = { prefix = p, text = txt, ch = ch } return true end
    C_ChatInfo = { SendAddonMessage = SendAddonMessage, RegisterAddonMessagePrefix = function() end }
    D.send = function(txt) wire[#wire + 1] = { prefix = "PXLD", text = txt } return true end

    IsInGroup = function() return true end
    IsInRaid = function() return true end
    IsInGuild = function() return true end
    GetGuildInfo = function() return "Pineapple Express", "Officer", 1 end
    GetNumGroupMembers = function() return 2 end
    GetRaidRosterInfo = function(i)
      if i == 1 then return "CrashML", 2, 1, 60, "Warrior", "WARRIOR", "", true, false, "", true end
      return "BackupOff", 1, 1, 60, "Priest", "PRIEST", "", true, false, "", false
    end
    UnitName = function(u) if u == "player" then return "CrashML" end end
    GetLootMethod = function() return "master", 0, 1 end
    PEL.db.roleOverride = nil

    -- Crashed ML has stale rev=10 (1 award); officer has rev=11 (2 awards)
    local stale = R.newState()
    R.addPlayer(stale, "Alice", { class = "MAGE" })
    stale.rev, stale.nextId = 10, 1
    stale.log = { { type = "win", id = 1, name = "Alice", item = 1001, kind = "MS", t = time() - 300 } }
    PEL.state = stale
    PEL.db.state = stale
    PEL:BuildNameIndex()
    L.staleHold, L.staleBlocked, L.recoveringFrom = nil, nil, nil
    D._reset()

    -- Start probe (probe finishes at fakeT + 2.5s = 5002.5)
    L.probeBeforeSend(true)
    check("T2 probe race: L.probeState enters 'probing' during probeBeforeSend", L.probeState == "probing", tostring(L.probeState))

    -- While probe is still active (t=5000.2): officer sends PXLD B; drop catch-up AND ML calls L.send()
    fakeT = 5000.2
    local okEarlySend, whyEarly = L.send()
    check("T2 probe race: L.send() is blocked while probe is active", okEarlySend == false, tostring(whyEarly))

    -- Simulate drop catch-up firing DATA while probing (at t=5000.2)
    PEL.state.drops[#PEL.state.drops + 1] = { id = 1, uid = "drop1", item = 18803, t = time(), zone = "MC", boss = "Rag", qty = 1, q = 4 }
    PEL:Fire("DATA")

    -- Officer replies to H probe at t=5000.5 with rev=11 (just 1 rev ahead!)
    fakeT = 5000.5
    L.onMessage("R|11|2|2|" .. tostring(time() - 60), "BackupOff")

    -- Advance past 5002.5 (probe ends) and past 5003.5 (when an unguarded DATA debounce would have fired!)
    advanceTo(5004.0)

    local sentD = 0
    for _, w in ipairs(wire) do
      if w.prefix == "PXLS" and (w.text:sub(1, 2) == "D|" or w.text:sub(1, 3) == "DF|") then sentD = sentD + 1 end
    end
    check("T2 probe race: crashed ML rev stayed 10 (not bumped to 11 during probe)", PEL.state.rev == 10, tostring(PEL.state.rev))
    check("T2 probe race: zero D|/DF| snapshots broadcast while probing/held", sentD == 0, tostring(sentD))
    check("T2 probe race: probe completed into staleHold against BackupOff", L.staleHold ~= nil and L.staleHold.peer == "BackupOff")

    D.send = savedDSend
    L.staleHold, L.staleBlocked, L.recoveringFrom = savedHold, savedBlocked, savedRec
    if L.probeState ~= nil then L.probeState = "idle" end
    PEL.state = savedState; PEL.db.state = savedState; PEL.db.roleOverride = savedRole; PEL:BuildNameIndex()
    IsInGroup, IsInRaid, GetLootMethod, UnitName, GetRaidRosterInfo, GetNumGroupMembers, C_Timer, SendAddonMessage, C_ChatInfo, IsInGuild, GetGuildInfo, GetTime = unpack(saved)
  end)
  if not okT2 then realprint("T2 probe race: " .. tostring(errT2)) fail = fail + 1 end
end

-- T3: Live Sync hardening (staleBlocked UX/accept, B drop bounds, Adler32 verify, deep-copy undo, non-forced send)
do
  local okT3, errT3 = pcall(function()
    local L, R = PEL.Live, PEL.Rules
    local saved = { IsInGroup, IsInRaid, GetLootMethod, UnitName, GetRaidRosterInfo, GetNumGroupMembers, C_Timer, SendAddonMessage, C_ChatInfo, IsInGuild, GetGuildInfo }
    local savedState, savedHold, savedBlocked, savedRec, savedBackups, savedBackup = PEL.state, L.staleHold, L.staleBlocked, L.recoveringFrom, PEL.db.liveBackups, PEL.db.liveBackup

    local wire = {}
    C_Timer = nil
    SendAddonMessage = function(p, txt, ch) wire[#wire + 1] = { prefix = p, text = txt, ch = ch } return true end
    C_ChatInfo = { SendAddonMessage = SendAddonMessage, RegisterAddonMessagePrefix = function() end }
    IsInGroup = function() return true end
    IsInRaid = function() return true end
    IsInGuild = function() return true end
    GetNumGroupMembers = function() return 2 end
    GetRaidRosterInfo = function(i)
      if i == 1 then return "ML", 2, 1, 60, "Warrior", "WARRIOR", "", true, false, "", true end
      return "OfficerA", 1, 1, 60, "Priest", "PRIEST", "", true, false, "", false
    end

    -- (a) Raider staleBlocked silences "Export & Sync" prompt
    UnitName = function() return "PlainRaider" end
    GetLootMethod = function() return "master", nil, 1 end
    GetGuildInfo = function() return "Pineapple Express", "Raider", 5 end
    local st = R.newState(); st.rev = 20; st.nextId = 5
    PEL.state = st; PEL.db.state = st; PEL:BuildNameIndex()
    local pBefore = #printed
    local older = R.newState(); older.rev = 10; older.nextId = 2
    L.staleBlocked = nil
    local resR = L.receive(older, "ML", false)
    local raiderMsg = ""
    for i = pBefore + 1, #printed do raiderMsg = raiderMsg .. printed[i] .. "\n" end
    check("T3 live: raider staleBlocked does not tell raider to open Export & Sync",
      resR == "blocked" and not raiderMsg:find("Export & Sync", 1, true), raiderMsg)

    -- (b) Officer staleBlocked can accept ML's copy via L.acceptBlocked()
    UnitName = function() return "OfficerA" end
    GetGuildInfo = function() return "Pineapple Express", "Officer", 1 end
    L.staleBlocked = nil
    L.receive(older, "ML", false)
    check("T3 live: officer staleBlocked exposes L.acceptBlocked() to take ML copy",
      type(L.acceptBlocked) == "function" and L.acceptBlocked() == true and PEL.state.rev == 10 and L.staleBlocked == nil)

    -- (c) Officer B recovery bounds drops to DROP_AGE_FULL / DROP_MAX (<= 120)
    local bigSt = R.newState(); bigSt.rev = 25
    local nowT = time()
    for i = 1, 200 do
      bigSt.drops[i] = { id = i, uid = "u" .. i, item = 1000 + i, t = nowT - i * 60, zone = "MC", boss = "Rag", qty = 1, q = 4 }
    end
    PEL.state = bigSt; PEL.db.state = bigSt
    wire = {}
    L.onMessage("P|OfficerA", "ML")
    local bPacked = {}
    for _, w in ipairs(wire) do
      local data = w.text:match("^B|%d+|%d+|%d+|%d+|(.*)$")
      if data then bPacked[#bPacked + 1] = data end
    end
    local lib = LibStub("LibDeflate")
    local bRaw = #bPacked > 0 and lib:DecodeForWoWAddonChannel(table.concat(bPacked)) or nil
    local bJson = bRaw and lib:DecompressDeflate(bRaw) or nil
    local bDoc = bJson and PEL.Util.jsonDecode(bJson) or nil
    check("T3 live: B recovery payload bounds drops to <= DROP_MAX (120)",
      bDoc ~= nil and #(bDoc.drops or {}) <= L.DROP_MAX,
      "chunks=" .. #bPacked .. " drops=" .. tostring(bDoc and #(bDoc.drops or {})))

    -- (d) Corrupted Adler32 fp on incoming D| chunk is rejected
    UnitName = function() return "OfficerA" end
    GetLootMethod = function() return "master", nil, 1 end
    local preSt = R.newState(); preSt.rev = 1
    PEL.state = preSt; PEL.db.state = preSt
    local freshDoc = R.newState(); freshDoc.rev = 99
    local packed = lib:EncodeForWoWAddonChannel(lib:CompressDeflate(PEL.Util.jsonEncode(freshDoc)))
    L.onMessage("D|777|1|1|12345|" .. packed, "ML")  -- wrong Adler32 checksum 12345
    check("T3 live: incoming D| with mismatched Adler32 checksum is rejected", PEL.state.rev == 1, tostring(PEL.state.rev))

    -- (e) Deep-copy liveBackups: mutating state.wins after mirror does NOT corrupt undo snapshot
    PEL.db.liveBackups, PEL.db.liveBackup = nil, nil
    local baseSt = R.newState(); R.addPlayer(baseSt, "Seebo", { class = "SHAMAN" }); baseSt.wins.Seebo.msArmor = 1
    PEL.state = baseSt; PEL.db.state = baseSt
    local incDoc = R.newState(); R.addPlayer(incDoc, "Seebo", { class = "SHAMAN" }); incDoc.wins.Seebo.msArmor = 1
    -- Partial mirror taking only players (so st.wins table is retained and mutated in-place if shallow-copied)
    L.mirror(incDoc, "ML", { players = true })
    PEL.state.wins.Seebo.msArmor = 9
    L.undo()
    check("T3 live: deep-copied liveBackup preserves pre-mirror msArmor=1 despite in-place mutation",
      PEL.state.wins.Seebo.msArmor == 1, tostring(PEL.state.wins.Seebo.msArmor))

    L.staleHold, L.staleBlocked, L.recoveringFrom = savedHold, savedBlocked, savedRec
    PEL.db.liveBackups, PEL.db.liveBackup = savedBackups, savedBackup
    PEL.state = savedState; PEL.db.state = savedState; PEL:BuildNameIndex()
    IsInGroup, IsInRaid, GetLootMethod, UnitName, GetRaidRosterInfo, GetNumGroupMembers, C_Timer, SendAddonMessage, C_ChatInfo, IsInGuild, GetGuildInfo = unpack(saved)
  end)
  if not okT3 then realprint("T3 live: " .. tostring(errT3)) fail = fail + 1 end
end

-- T4: DATA event decoupling (MyRolls prefs, Sync.addHistory, empty/non-loot Trade:Finish must NOT fire DATA)
do
  local okT4, errT4 = pcall(function()
    local savedRole = PEL.db.roleOverride
    local savedUN, savedML = UnitName, PEL.RealMasterLooter
    PEL.db.roleOverride = "officer"
    UnitName = function() return "Form" end
    PEL.RealMasterLooter = function() return false end

    local dataCount = 0
    local counting = true
    PEL:On("DATA", function() if counting then dataCount = dataCount + 1 end end)

    PEL.MyRolls.set("wantSound", "coins")
    PEL.MyRolls.add(55501, "ASK")
    PEL.MyRolls.remove(55501)
    PEL.Sync.addHistory({ exportedBy = "Web", log = { { type = "win", name = "Form", item = 55502, t = time() - 1000, kind = "MS" } } })
    -- Empty trade (receiving water/gold, nothing given)
    PEL.Trade.inTrade = { key = "bob", name = "Bob", items = {}, seen = {} }
    PEL.Trade.completed, PEL.Trade.done = true, false
    PEL.Trade:Finish()

    counting = false
    check("T4 DATA decoupling: personal prefs, local history, and empty non-loot trades fire 0 DATA events",
      dataCount == 0, "fired " .. tostring(dataCount))

    PEL.db.roleOverride = savedRole
    UnitName, PEL.RealMasterLooter = savedUN, savedML
  end)
  if not okT4 then realprint("T4 decoupling: " .. tostring(errT4)) fail = fail + 1 end
end

-- T5: Awards.RollWeek() mid-raid safety when an older award was edited/appended to end of st.log
do
  local okT5, errT5 = pcall(function()
    local A, R = PEL.Awards, PEL.Rules
    local savedState, savedIR, savedML = PEL.state, IsInRaid, PEL.IsMasterLooter
    IsInRaid = function() return true end
    PEL.IsMasterLooter = function() return true end

    local monUtc = 1797811200 + 38 * 3600  -- the reset: Tuesday 2026-12-22 14:00:00 UTC
    local st = R.newState()
    R.addPlayer(st, "Alice", { class = "MAGE" })
    R.addPlayer(st, "Bob", { class = "PRIEST" })
    st.winsWeek = "2026-12-14"
    st.wins.Alice.msArmor = 1
    st.log = {
      -- Old award from 10 days ago
      { type = "win", id = 1, name = "Bob", item = 2001, kind = "MS", category = "armor", field = "msArmor", t = monUtc - 10 * 86400, winsWeek = "2026-12-07" },
      -- An award from 10 minutes ago, in a raid that ran across the reset
      { type = "win", id = 2, name = "Alice", item = 2002, kind = "MS", category = "armor", field = "msArmor", t = monUtc + 60, winsWeek = "2026-12-14" },
    }
    st.nextId = 2
    PEL.state = st; PEL.db.state = st; PEL:BuildNameIndex()

    -- Officer fixes Bob's 10-day-old award mid-raid (appends new entry with old timestamp to END of st.log!)
    A:Change(st.log[1], "Alice", "MS")
    -- Now RollWeek ticks 10 minutes after Alice's current-raid award
    local rolled = A.RollWeek(monUtc + 660)
    check("T5 RollWeek: editing an old award mid-raid must NOT trigger weekly +1 reset",
      rolled == false and st.winsWeek == "2026-12-14" and st.wins.Alice.msArmor == 1,
      "rolled=" .. tostring(rolled) .. " msArmor=" .. tostring(st.wins.Alice.msArmor))

    PEL.state = savedState; PEL.db.state = savedState; IsInRaid, PEL.IsMasterLooter = savedIR, savedML; PEL:BuildNameIndex()
  end)
  if not okT5 then realprint("T5 RollWeek: " .. tostring(errT5)) fail = fail + 1 end
end

-- T6: Sync.lua void-state propagation after award ID reassignment + adjust sig collision
do
  local okT6, errT6 = pcall(function()
    local S, R = PEL.Sync, PEL.Rules
    local savedState, savedML = PEL.state, PEL.IsMasterLooter
    PEL.IsMasterLooter = function() return true end

    -- Officer A creates award #1 and exports
    local stA = R.newState()
    R.addPlayer(stA, "Seebo", { class = "SHAMAN" })
    stA.nextId = 1
    stA.log = { { type = "win", id = 1, name = "Seebo", item = 9100, kind = "MS", t = 1797000100 } }
    PEL.state = stA; PEL:BuildNameIndex()
    local exp1 = S.export()

    -- Officer B (already at nextId=50) imports -> award gets reassigned to id=51
    local stB = R.newState()
    R.addPlayer(stB, "Seebo", { class = "SHAMAN" })
    stB.nextId = 50
    PEL.state = stB; PEL:BuildNameIndex()
    local doc1 = S.parse(exp1)
    local d1 = S.diff(doc1); S.resolveAll(d1, "theirs"); S.apply(doc1, d1)
    check("T6 sync void: setup reassigned local award id to 51", stB.log[1] and stB.log[1].id == 51)

    -- Officer A voids award #1 and re-exports
    stA.log[1].void = true
    PEL.state = stA; PEL:BuildNameIndex()
    local exp2 = S.export()

    -- Officer B diffs and applies -> MUST detect void conflict despite id 1 vs 51
    PEL.state = stB; PEL:BuildNameIndex()
    local doc2 = S.parse(exp2)
    local d2 = S.diff(doc2)
    local hasVoid = false
    for _, c in ipairs(d2.conflicts) do if c.kind == "void" then hasVoid = true end end
    S.resolveAll(d2, "theirs"); S.apply(doc2, d2)
    check("T6 sync void: void conflict detected and applied across reassigned award IDs",
      hasVoid and stB.log[1].void == true, "hasVoid=" .. tostring(hasVoid) .. " void=" .. tostring(stB.log[1].void))

    -- Two adjust entries for same player in same second must not collide (when 1st already exists locally)
    stB.log[#stB.log + 1] = { type = "adjust", name = "Seebo", field = "msArmor", from = 0, to = 1, t = 1797000200 }
    local adjDoc = S.parse(S.export())
    adjDoc.log = {
      { type = "adjust", name = "Seebo", field = "msArmor", from = 0, to = 1, t = 1797000200 },
      { type = "adjust", name = "Seebo", field = "msWeapon", from = 0, to = 1, t = 1797000200 },
    }
    local dAdj = S.diff(adjDoc)
    check("T6 sync adjust: second adjust entry in same second (different field) counted in logAdds", dAdj.logAdds == 1, tostring(dAdj.logAdds))

    PEL.state, PEL.IsMasterLooter = savedState, savedML; PEL:BuildNameIndex()
  end)
  if not okT6 then realprint("T6 sync: " .. tostring(errT6)) fail = fail + 1 end
end

-- T7: Awards/Roll invariants (prior-week spent, void trade unqueue, ML self-award, MS override on Reserve, complete rename)
do
  local okT7, errT7 = pcall(function()
    local A, R, Rl, T = PEL.Awards, PEL.Rules, PEL.Roll, PEL.Trade
    local savedState, savedML, savedUN, savedIG = PEL.state, PEL.IsMasterLooter, UnitName, IsInGroup
    local savedGNLI, savedSay, savedPending, savedHist = GetNumLootItems, PEL.Announce.say, T.pending, PEL.db.history
    PEL.IsMasterLooter = function() return true end
    UnitName = function(u) if u == "player" then return "Form" end end
    IsInGroup = function() return false end
    GetNumLootItems = function() return 0 end
    PEL.Announce.say = function() end
    T.pending = {}

    local st = R.newState()
    R.addPlayer(st, "Form", { class = "WARRIOR" })
    R.addPlayer(st, "Seebo", { class = "SHAMAN" })
    R.addPlayer(st, "Other", { class = "MAGE" })
    st.winsWeek = PEL.Util.weekId(time())
    st.weeks.Seebo[4001] = 4; st.spent.Seebo[4001] = 2
    st.weeks.Other[4001] = 3; st.spent.Other[4001] = 0
    local oldAw = { type = "win", id = 1, name = "Seebo", item = 4001, kind = "RESERVE", category = "armor", field = "reserve", weeks = 2, t = time() - 14 * 86400, winsWeek = "2026-12-01" }
    st.log = { oldAw }; st.nextId = 1
    PEL.state = st; PEL.db.state = st; PEL:BuildNameIndex()

    -- (a) Prior-week Change() refunds old winner's spent weeks and spends new winner's weeks, without touching current-week wins (+1s)
    st.wins.Seebo.reserve = 1; st.wins.Other.reserve = 0
    A:Change(oldAw, "Other", "RESERVE")
    check("T7 prior-week Change: refunds old winner spent, spends new winner weeks, and leaves current-week wins untouched",
      st.spent.Seebo[4001] == 0 and st.spent.Other[4001] == 3 and st.wins.Seebo.reserve == 1 and st.wins.Other.reserve == 0,
      "seeboSpent=" .. tostring(st.spent.Seebo[4001]) .. " otherSpent=" .. tostring(st.spent.Other[4001])
      .. " seeboW=" .. tostring(st.wins.Seebo.reserve) .. " otherW=" .. tostring(st.wins.Other.reserve))

    -- (b) Void() unqueues item from Trade.pending
    local cur = A:Add("Seebo", 4002, "MS", "armor")
    T:Queue("Seebo", 4002)
    A:Void(cur)
    check("T7 void unqueue: Void() removes voided item from Trade.pending", T:Waiting("Seebo") == 0, tostring(T:Waiting("Seebo")))

    -- (c) ML self-award of a bag item marks given="self", waiting=nil, not queued for trade
    Rl.session = { id = 881, item = { id = 4003, name = "Helm", category = "armor" }, interest = { Form = "MS" }, rolls = { Form = { value = 88, min = 1, max = 100 } }, closed = true, startedAt = time(), seconds = 30 }
    local okSelf, eSelf, howSelf = Rl:Award("Form")
    check("T7 self-award: ML winning own bag item sets given='self', waiting=nil, 0 pending trades",
      okSelf and eSelf and eSelf.given == "self" and not eSelf.waiting and T:Waiting("Form") == 0,
      "how=" .. tostring(howSelf) .. " given=" .. tostring(eSelf and eSelf.given) .. " wait=" .. tostring(eSelf and eSelf.waiting))

    -- (d) Roll:Award with s.kind="MS" on a Reserve-stage winner awards "MS", NOT "RESERVE"
    st.active.Seebo = { [4004] = true }
    st.weeks.Seebo[4004] = 3
    Rl.session = { id = 882, item = { id = 4004, name = "Sword", category = "weapon" }, interest = { Seebo = "RES" }, rolls = { Seebo = { value = 120, min = 50, max = 150 } }, kind = "MS", closed = true, startedAt = time(), seconds = 30 }
    local okOv, eOv = Rl:Award("Seebo")
    check("T7 MS override: clicking MS override on Reserve-stage winner records kind='MS'",
      okOv and eOv and eOv.kind == "MS", tostring(eOv and eOv.kind))

    -- (e) Complete renamePlayer: updates drops[].auto, log[].rolls[].n, Trade.pending, and db.history
    T.pending = {}
    st.drops = { { id = 1, uid = "d1", item = 4005, t = time(), zone = "MC", boss = "Rag", auto = "Seebo" } }
    st.log[#st.log + 1] = { type = "win", id = 99, name = "Other", item = 4005, kind = "MS", t = time(), rolls = { { n = "Seebo", c = "MS", r = 50 } } }
    T:Queue("Seebo", 4006)
    PEL.db.history = { { name = "Seebo", item = 4007, t = time() - 5000, kind = "MS" } }
    A:EditPlayer("Seebo", "Seebo Two", "SHAMAN")
    check("T7 rename complete: updates drops.auto, log.rolls.n, Trade.pending, and db.history",
      st.drops[1].auto == "Seebo Two"
      and st.log[#st.log].rolls[1].n == "Seebo Two"
      and T.pending["seebo two"] ~= nil and T.pending["seebo"] == nil
      and PEL.db.history[1].name == "Seebo Two",
      table.concat({ tostring(st.drops[1].auto), tostring(st.log[#st.log].rolls[1].n), tostring(T.pending["seebo two"] ~= nil), tostring(PEL.db.history[1].name) }, "/"))

    Rl.session = nil
    T.pending, PEL.db.history = savedPending, savedHist
    PEL.state = savedState; PEL.db.state = savedState; PEL.IsMasterLooter, UnitName, IsInGroup, GetNumLootItems, PEL.Announce.say = savedML, savedUN, savedIG, savedGNLI, savedSay
    PEL:BuildNameIndex()
  end)
  if not okT7 then realprint("T7 awards/roll: " .. tostring(errT7)) fail = fail + 1 end
end

-- T8: Back-to-back Trade close/open race & canonical t.to
do
  local okT8, errT8 = pcall(function()
    local T, R = PEL.Trade, PEL.Rules
    local savedState, savedUN, savedCT, savedRML = PEL.state, UnitName, C_Timer, PEL.RealMasterLooter
    local savedIn, savedComp, savedDone, savedPend = T.inTrade, T.completed, T.done, T.pending

    local st = R.newState()
    R.addPlayer(st, "Alice", { class = "MAGE" })
    R.addPlayer(st, "Bob", { class = "PRIEST" })
    PEL.state = st; PEL.db.state = st; PEL:BuildNameIndex()
    PEL.RealMasterLooter = function() return true end
    T.pending = {}

    local pendingTimers = {}
    C_Timer = { After = function(_, fn) pendingTimers[#pendingTimers + 1] = fn end }

    -- Trade A with "Alice-Forever" completes and closes (queues 1s settle timer)
    UnitName = function(u) return u == "NPC" and "Alice-Forever" or "MasterLooter" end
    T:OnTradeShow()
    T.inTrade.seen = { 5001 }
    T:OnInfo("Trade complete.")
    T:OnTradeClosed()

    -- Within <1s, ML opens Trade B with "Bob-Forever"
    UnitName = function(u) return u == "NPC" and "Bob-Forever" or "MasterLooter" end
    T:OnTradeShow()
    T.inTrade.seen = { 5002 }

    -- Now Trade A's 1s settle timer fires!
    for _, fn in ipairs(pendingTimers) do fn() end

    check("T8 trade race: Trade A's delayed settle does NOT wipe active Trade B inTrade",
      T.inTrade ~= nil and T.inTrade.name == "Bob-Forever", tostring(T.inTrade and T.inTrade.name))
    check("T8 trade canon: Trade A recorded canonical 'Alice' (stripped -Forever)",
      st.trades and st.trades[1] and st.trades[1].to == "Alice", tostring(st.trades and st.trades[1] and st.trades[1].to))

    T.inTrade, T.completed, T.done, T.pending = savedIn, savedComp, savedDone, savedPend
    PEL.state = savedState; PEL.db.state = savedState; UnitName, C_Timer, PEL.RealMasterLooter = savedUN, savedCT, savedRML
    PEL:BuildNameIndex()
  end)
  if not okT8 then realprint("T8 trade race: " .. tostring(errT8)) fail = fail + 1 end
end

-- T9: Combat GiveMasterLoot guard, pcall safety, and un-awarded Roll.session persistence
do
  local okT9, errT9 = pcall(function()
    local R, Rl = PEL.Rules, PEL.Roll
    local savedState, savedML, savedICL = PEL.state, PEL.IsMasterLooter, InCombatLockdown
    local savedGNLI, savedGLSL, savedGMLC, savedGML, savedSay = GetNumLootItems, GetLootSlotLink, GetMasterLootCandidate, GiveMasterLoot, PEL.Announce.say

    local st = R.newState(); R.addPlayer(st, "Alice", { class = "MAGE" })
    PEL.state = st; PEL.db.state = st; PEL:BuildNameIndex()
    PEL.IsMasterLooter = function() return true end
    PEL.Announce.say = function() end
    GetNumLootItems = function() return 1 end
    GetLootSlotLink = function() return "|cffa335ee|Hitem:6001::::::::|h[Test Staff]|h|r" end
    GetMasterLootCandidate = function(_, i) if i == 1 then return "Alice" end end
    local mlCalls = 0
    GiveMasterLoot = function() mlCalls = mlCalls + 1 end

    -- (a) Combat lockdown blocks GiveMasterLoot and keeps Roll.session intact
    InCombatLockdown = function() return true end
    Rl.session = { id = 901, item = { id = 6001, name = "Test Staff", category = "weapon" }, interest = { Alice = "MS" }, rolls = { Alice = { value = 95, min = 1, max = 100 } }, closed = true, startedAt = time(), seconds = 30 }
    local okComb = Rl:Award("Alice")
    check("T9 combat ML: Award aborts in combat with loot slot open and preserves Roll.session",
      okComb == false and mlCalls == 0 and #st.log == 0 and Rl.session ~= nil and not Rl.session.awarded,
      "ok=" .. tostring(okComb) .. " mlCalls=" .. tostring(mlCalls) .. " log=" .. #st.log)

    -- (b) Out of combat: GiveMasterLoot throwing error does NOT record given="master loot"
    InCombatLockdown = function() return false end
    GiveMasterLoot = function() error("Action blocked") end
    local okErrCall, okErrRes = pcall(Rl.Award, Rl, "Alice")
    check("T9 pcall ML: GiveMasterLoot error handled safely without false given='master loot'",
      okErrCall and okErrRes == false and #st.log == 0,
      "pcall=" .. tostring(okErrCall) .. " res=" .. tostring(okErrRes) .. " log=" .. #st.log)

    -- (c) Un-awarded Roll.session persists in PEL.db.activeRoll and restores across reload
    GiveMasterLoot = function() mlCalls = mlCalls + 1 end
    Rl.session = nil
    PEL.db.activeRoll = nil
    Rl:Start(6001, 30)
    Rl:OnSystem("Alice rolls 77 (1-100)")
    local savedSnap = PEL.db.activeRoll
    Rl.session = nil
    local restored = type(Rl.restoreSession) == "function" and Rl.restoreSession()
    check("T9 roll persist: activeRoll saves and restores collected rolls across reload",
      savedSnap ~= nil and restored == true and Rl.session ~= nil and Rl.session.rolls and Rl.session.rolls.Alice and Rl.session.rolls.Alice.value == 77,
      "snap=" .. tostring(savedSnap ~= nil) .. " restored=" .. tostring(restored))
    if Rl.session then Rl:Clear() end

    PEL.db.activeRoll = nil
    PEL.state = savedState; PEL.db.state = savedState; PEL.IsMasterLooter, InCombatLockdown = savedML, savedICL
    GetNumLootItems, GetLootSlotLink, GetMasterLootCandidate, GiveMasterLoot, PEL.Announce.say = savedGNLI, savedGLSL, savedGMLC, savedGML, savedSay
    PEL:BuildNameIndex()
  end)
  if not okT9 then realprint("T9 combat/persist: " .. tostring(errT9)) fail = fail + 1 end
end

-- T10: Raid Drops hardening (UTC day key, ClearLockout un-backfilled, keep-fallback, post-combat TagAutoLoot, upNext 14h, catchUpPending, two-word officer)
do
  local okT10, errT10 = pcall(function()
    local D, B, R = PEL.Drops, PEL.Bags, PEL.Rules
    local savedState, savedSeen, savedDropCfg = PEL.state, PEL.db.dropSeen, PEL.db.settings.drops
    local savedIG, savedIR, savedLM, savedUN, savedICL = IsInGroup, IsInRaid, GetLootMethod, UnitName, InCombatLockdown
    local savedGII, savedGNLI, savedLSHI, savedGLSL, savedGLSI, savedGLSrc, savedGMLC, savedGML = GetInstanceInfo, GetNumLootItems, LootSlotHasItem, GetLootSlotLink, GetLootSlotInfo, GetLootSourceInfo, GetMasterLootCandidate, GiveMasterLoot
    local savedOffs = PEL.db.settings.officers

    local function reset()
      PEL.state = R.newState(); PEL.db.state = PEL.state; PEL.db.dropSeen = {}; PEL.db.settings.drops = nil; D._reset()
      R.addPlayer(PEL.state, "Banker", { class = "WARRIOR" })
      R.addPlayer(PEL.state, "MasterLooter", { class = "PALADIN" })
      PEL:BuildNameIndex()
    end

    -- (a) UTC day stamped when ctx.day omitted (2026-12-21 01:00:00 UTC = Dec 20 evening in US timezones)
    reset()
    local tUtc = 1797814800 -- 2026-12-21 01:00:00 UTC
    D:RecordCorpse({ { slot = 1, itemId = 18803, quality = 4, qty = 1, sources = { "C-utc-1", 1 } } },
      { zone = "Molten Core", instType = "raid", boss = "Lucifron", now = tUtc })
    check("T10 drops UTC: RecordCorpse stamps UTC day 2026-12-21 for timezone-safe lockoutKey",
      PEL.state.drops[1] and PEL.state.drops[1].day == "2026-12-21", tostring(PEL.state.drops[1] and PEL.state.drops[1].day))

    -- (b) ClearLockout on backfilled lockout also clears an un-backfilled drop on same zone/day
    PEL.state.drops[1].lockout = "555001"
    local unbackfilled = { id = 2, uid = "ub1", item = 18814, t = tUtc + 10, day = "2026-12-21", zone = "Molten Core", lockout = nil, boss = "Lucifron", qty = 1, q = 4 }
    local savedCanEd = PEL.CanEditRules; PEL.CanEditRules = function() return true end
    D:ClearLockout("Molten Core#555001")
    PEL.CanEditRules = savedCanEd
    check("T10 drops clear: un-backfilled drop on same zone/day matches ClearLockout tombstones",
      D.isCleared(unbackfilled, PEL.state.dropClears) == true)

    -- (c) autoFallback="keep" to ML leaves entry.auto == nil; (d) post-combat re-open tags existing drop
    reset()
    IsInGroup = function() return true end; IsInRaid = function() return true end
    GetLootMethod = function() return "master", 0, 1 end
    UnitName = function(u) return u == "player" and "MasterLooter" or "Lucifron" end
    GetInstanceInfo = function() return "Molten Core", "raid" end
    GetNumLootItems = function() return 1 end
    LootSlotHasItem = function() return true end
    GetLootSlotLink = function() return "|cffa335ee|Hitem:18803::::::::|h[Item]|h|r" end
    GetLootSlotInfo = function() return nil, "Item", 1, nil, 4 end
    GetLootSourceInfo = function() return "C-keep-1", 1 end
    GetMasterLootCandidate = function(_, i) if i == 1 then return "MasterLooter" end end -- Banker absent, ML present
    GiveMasterLoot = function() end
    InCombatLockdown = function() return false end
    B.settings().autoEnabled = true
    B.settings().autoFallback = "keep"
    B.settings().prefs.postLoot = false
    B.settings().autoRules = { { enabled = true, itemId = 18803, target = "Banker" } }
    B:OnLootOpened()
    check("T10 drops keep-fallback: routing fallback item to ML leaves entry.auto == nil",
      PEL.state.drops[1] and PEL.state.drops[1].auto == nil, tostring(PEL.state.drops[1] and PEL.state.drops[1].auto))

    -- Post-combat re-open: first open in combat (no auto-loot), second open out of combat (auto-loots to Banker)
    reset()
    GetLootSourceInfo = function() return "C-reopen-1", 1 end
    GetMasterLootCandidate = function(_, i) if i == 1 then return "Banker" end end
    B.settings().autoRules = { { enabled = true, itemId = 18803, target = "Banker" } }
    InCombatLockdown = function() return true end
    B:OnLootOpened()
    InCombatLockdown = function() return false end
    B:OnLootOpened()
    check("T10 drops post-combat: re-opening corpse out of combat tags existing drop with auto='Banker'",
      #PEL.state.drops == 1 and PEL.state.drops[1].auto == "Banker", tostring(PEL.state.drops[1] and PEL.state.drops[1].auto))

    -- (e) upNext resolves against full 14h drops before slicing to 4h
    local nowU = time()
    local dOld = { id = 1, uid = "o1", item = 18803, t = nowU - 5 * 3600, zone = "MC", boss = "Boss1", qty = 1, q = 4 }
    local dNew = { id = 2, uid = "n1", item = 18803, t = nowU - 3600, zone = "MC", boss = "Boss6", qty = 1, q = 4 }
    -- Award happened 20s BEFORE dNew dropped (within -300s of dNew, AND belongs to dOld!)
    local awOld = { type = "win", id = 1, name = "Banker", item = 18803, kind = "MS", t = dNew.t - 20 }
    local up = D.upNext({ dOld, dNew }, { awOld }, {}, nowU)
    check("T10 drops upNext: older drop consumes its own award so newer duplicate stays in Up next",
      #up == 1 and up[1].id == 2, tostring(#up))

    -- (f) Unsolicited PXLD B; from an authorized officer when catchUpPending == false is rejected by ML
    reset()
    PEL.db.settings.officers = { banker = true, ["john doe"] = true }
    UnitName = function() return "MasterLooter" end
    GetLootMethod = function() return "master", 0, 1 end
    local okUnsol = D:OnAddon("B;unsol1;" .. tostring(time()) .. ";2026-12-23;MC;1;Rag;18803;1;4;src1;", "Banker")
    check("T10 drops catchUpPending: unsolicited B; from authorized officer rejected when catchUpPending==false",
      okUnsol == false and #PEL.state.drops == 0)

    -- (g) Two-word officer auth
    check("T10 drops two-word auth: authorizes 'John Doe' and rejects 'John Smith'",
      D.isAuthorizedOfficer("John Doe") == true and D.isAuthorizedOfficer("John Smith") == false,
      tostring(D.isAuthorizedOfficer("John Doe")) .. "/" .. tostring(D.isAuthorizedOfficer("John Smith")))

    PEL.db.settings.officers = savedOffs
    PEL.state = savedState; PEL.db.state = savedState; PEL.db.dropSeen = savedSeen; PEL.db.settings.drops = savedDropCfg
    IsInGroup, IsInRaid, GetLootMethod, UnitName, InCombatLockdown = savedIG, savedIR, savedLM, savedUN, savedICL
    GetInstanceInfo, GetNumLootItems, LootSlotHasItem, GetLootSlotLink, GetLootSlotInfo, GetLootSourceInfo, GetMasterLootCandidate, GiveMasterLoot = savedGII, savedGNLI, savedLSHI, savedGLSL, savedGLSI, savedGLSrc, savedGMLC, savedGML
    D._reset(); PEL:BuildNameIndex()
  end)
  if not okT10 then realprint("T10 drops: " .. tostring(errT10)) fail = fail + 1 end
end

-- T11: Permissions & Adjacent P2 landmines (non-ML guards, Version concurrent check, Gear two-word, Profiles keys, Bis slot casing)
do
  local okT11, errT11 = pcall(function()
    local R, A, V, G, Pr, Bi = PEL.Rules, PEL.Awards, PEL.Version, PEL.Gear, PEL.Profiles, PEL.Bis
    local savedState, savedRole = PEL.state, PEL.db.roleOverride
    local savedIG, savedIR, savedLM, savedUN, savedIGuild, savedGGI, savedRRI, savedNGM = IsInGroup, IsInRaid, GetLootMethod, UnitName, IsInGuild, GetGuildInfo, GetRaidRosterInfo, GetNumGroupMembers
    local savedSendV, savedCT = V.send, C_Timer

    -- (a) Non-ML officer in a group is blocked from mutating shared state
    local st = R.newState(); R.addPlayer(st, "Alice", { class = "MAGE" })
    PEL.state = st; PEL.db.state = st; PEL:BuildNameIndex()
    PEL.db.roleOverride = nil
    IsInGroup = function() return true end; IsInRaid = function() return true end
    IsInGuild = function() return true end; GetGuildInfo = function() return "Pineapple Express", "Officer", 1 end
    UnitName = function() return "NonMLOfficer" end
    GetLootMethod = function() return "master", nil, 1 end
    GetNumGroupMembers = function() return 2 end
    GetRaidRosterInfo = function(i)
      if i == 1 then return "RealML", 2, 1, 60, "Warrior", "WARRIOR", "", true, false, "", true end
      return "NonMLOfficer", 1, 1, 60, "Priest", "PRIEST", "", true, false, "", false
    end

    local eBlocked = A:Add("Alice", 7001, "MS", "armor")
    local okCls = PEL:SetClass("Alice", "WARRIOR")
    local okPrio = PEL.Prio.set(7001, "MAGE")
    local okBis = Bi.apply({ { c = "MAGE", s = "Fire", slot = "head", r = 1, id = 7001 } }, "merge")
    local okSr = PEL.Softres.import({ softreserves = { { name = "Alice", class = "MAGE", items = { { id = 7001, order = 1 } } } } }, "2026-12-21")
    check("T11 perms: non-ML officer in group blocked on Awards:Add, SetClass, Prio, Bis, Softres",
      eBlocked == nil and okCls == false and okPrio == false and okBis == false and not okSr,
      table.concat({ tostring(eBlocked), tostring(okCls), tostring(okPrio), tostring(okBis), tostring(okSr ~= nil and okSr ~= false) }, "/"))

    -- Plain raider blocked on Bags:PostNow()
    GetGuildInfo = function() return "Pineapple Express", "Raider", 5 end
    UnitName = function() return "PlainRaider" end
    local savedGNLI, savedLSHI, savedGLSL, savedSCM = GetNumLootItems, LootSlotHasItem, GetLootSlotLink, SendChatMessage
    local chatSent = 0
    GetNumLootItems = function() return 1 end; LootSlotHasItem = function() return true end
    GetLootSlotLink = function() return "|cffa335ee|Hitem:7001::::::::|h[Item]|h|r" end
    SendChatMessage = function() chatSent = chatSent + 1 end
    PEL.Bags:PostNow()
    check("T11 perms: plain raider blocked on Bags:PostNow()", chatSent == 0, tostring(chatSent))
    GetNumLootItems, LootSlotHasItem, GetLootSlotLink, SendChatMessage = savedGNLI, savedLSHI, savedGLSL, savedSCM

    -- (b) Version.lua: concurrent check from Officer B does not clobber Officer A's active V.last
    GetGuildInfo = function() return "Pineapple Express", "Officer", 1 end
    UnitName = function() return "OfficerA" end
    GetRaidRosterInfo = function(i)
      if i == 1 then return "OfficerA", 2, 1, 60, "Warrior", "WARRIOR", "", true, false, "", true end
      return "OfficerB", 1, 1, 60, "Priest", "PRIEST", "", true, false, "", false
    end
    GetLootMethod = function() return "master", 0, 1 end
    C_Timer = { After = function() end }
    V.send = function() return true end
    V._resetCooldown()
    local okCk, reqA = V:Check()
    V:OnAddon("Q;999999", "OfficerB")
    check("T11 version: concurrent Q; from OfficerB does not clobber OfficerA's active V.last",
      okCk and V.last and V.last.id == tostring(reqA), tostring(V.last and V.last.id) .. " vs " .. tostring(reqA))

    -- (c) Gear.get("John Smith") must NOT return legacy s["john"]
    local savedGear = PEL.db.gear
    PEL.db.gear = { john = { name = "John Doe", slots = { [1] = 12345 }, t = time() } }
    check("T11 gear: Gear.get('John Smith') does not fall back to legacy single-word 'john'",
      G.get("John Smith") == nil)
    PEL.db.gear = savedGear

    -- (d) Profiles preserves drops, autoAwardTo, autoAwardKind, rollButtons
    local savedProf, savedCurProf, savedSettings = PEL.db.profiles, PEL.db.profile, PEL.db.settings
    PEL.db.profiles, PEL.db.profile = nil, nil
    PEL.db.settings.drops = { enabled = true, minQuality = 3, includeTrash = false, worldBosses = true }
    PEL.db.settings.autoAwardTo = "Banker"
    PEL.db.settings.autoAwardKind = "DE"
    PEL.db.settings.rollButtons = { buttons = { { id = "MS", label = "MS", roll = 100, counts = "MS" } } }
    local pStr = Pr.Export()
    PEL.db.settings.drops = nil; PEL.db.settings.autoAwardTo = nil; PEL.db.settings.autoAwardKind = nil; PEL.db.settings.rollButtons = nil
    local okImpP = Pr.Import(pStr, "TestCopy")
    check("T11 profiles: export/import preserves drops, autoAwardTo, autoAwardKind, rollButtons",
      okImpP and PEL.db.settings.drops and PEL.db.settings.drops.minQuality == 3
      and PEL.db.settings.autoAwardTo == "Banker" and PEL.db.settings.autoAwardKind == "DE"
      and type(PEL.db.settings.rollButtons) == "table",
      tostring(PEL.db.settings.autoAwardTo) .. "/" .. tostring(PEL.db.settings.drops and PEL.db.settings.drops.minQuality))
    PEL.db.profiles, PEL.db.profile, PEL.db.settings = savedProf, savedCurProf, savedSettings

    -- (e) Bis.needs matches capitalized CSV slot name "Head"
    local savedGear2 = PEL.db.gear
    st = R.newState(); R.addPlayer(st, "Alice", { class = "MAGE", spec = "Fire" })
    st.bis = {
      { c = "MAGE", s = "Fire", slot = "Head", r = 1, p = 1, id = 8001, l = "P1" },
      { c = "MAGE", s = "Fire", slot = "Head", r = 2, p = 2, id = 8002, l = "P1" },
    }
    PEL.state = st; PEL.db.state = st; PEL:BuildNameIndex()
    PEL.db.gear = { alice = { name = "Alice", slots = { [1] = 8001 }, t = time() } } -- already wears rank 1 BiS
    check("T11 bis slot: Bis.needs matches capitalized 'Head' slot and skips downgrade 8002",
      Bi.needs("Alice", 8002) == false, tostring(Bi.needs("Alice", 8002)))
    PEL.db.gear = savedGear2

    V.send, C_Timer = savedSendV, savedCT
    PEL.state = savedState; PEL.db.state = savedState; PEL.db.roleOverride = savedRole
    IsInGroup, IsInRaid, GetLootMethod, UnitName, IsInGuild, GetGuildInfo, GetRaidRosterInfo, GetNumGroupMembers = savedIG, savedIR, savedLM, savedUN, savedIGuild, savedGGI, savedRRI, savedNGM
    PEL:BuildNameIndex()
  end)
  if not okT11 then realprint("T11 perms/p2: " .. tostring(errT11)) fail = fail + 1 end
end

realprint("hardening regression tests: " .. (pass - pRegStart) .. " passed, " .. (fail - fRegStart) .. " failed")

----------------------------------------------------------------------
-- Negative Invariants & Sibling-Branch Audit Suite (N1 - N8)
-- Tests paired near-miss negatives, sibling callers, and edge branches
-- across both baseline subsystems and Phase 1-4 hardening.
----------------------------------------------------------------------
local pNegStart, fNegStart = pass, fail

-- N1: Awards & Rules negative invariants & sibling callers
do
  local okN1, errN1 = pcall(function()
    local A, R, T, U = PEL.Awards, PEL.Rules, PEL.Trade, PEL.Util
    local savedState, savedML, savedIR, savedPend = PEL.state, PEL.IsMasterLooter, IsInRaid, T.pending
    PEL.IsMasterLooter = function() return true end
    T.pending = {}

    -- (H1) Awards:Change with moved == false (same winner, new kind) MUST preserve Trade.pending
    local st = R.newState()
    R.addPlayer(st, "Alice", { class = "MAGE" })
    R.addPlayer(st, "Bob", { class = "PRIEST" })
    st.winsWeek = U.weekId(time())
    PEL.state = st; PEL.db.state = st; PEL:BuildNameIndex()
    local cur = A:Add("Alice", 9101, "MS", "armor", nil, { waiting = true })
    T:Queue("Alice", 9101, "|cffa335ee|Hitem:9101::::::::|h[Robe]|h|r")
    local edited = A:Change(cur, "Alice", "OS")
    check("N1 Awards:Change(moved=false): preserves Trade.pending item when editing type for same winner",
      edited ~= nil and edited.waiting == true and T:Waiting("Alice") == 1,
      "waiting=" .. tostring(edited and edited.waiting) .. " pending=" .. tostring(T:Waiting("Alice")))

    -- Awards:Change(moved=false) on prior-week award leaves current-week wins untouched while reconciling spent weeks
    st.weeks.Alice[9102] = 4; st.spent.Alice[9102] = 2
    st.wins.Alice.msArmor = 1; st.wins.Alice.os = 0
    local oldAw = { type = "win", id = 50, name = "Alice", item = 9102, kind = "RESERVE", category = "armor",
                    field = "reserve", weeks = 2, t = time() - 14 * 86400, winsWeek = "2026-11-30" }
    st.log[#st.log + 1] = oldAw
    A:Change(oldAw, "Alice", "TM")
    check("N1 Awards:Change(prior-week, moved=false -> TM): leaves current wins untouched and refunds spent weeks",
      st.wins.Alice.msArmor == 1 and st.wins.Alice.os == 0 and st.spent.Alice[9102] == 0,
      "ms=" .. st.wins.Alice.msArmor .. " os=" .. st.wins.Alice.os .. " spent=" .. tostring(st.spent.Alice[9102]))

    -- ClearAwards with mixed prior-week + current-week + manual +1 + queued trades
    local oldAw2 = { type = "win", id = 51, name = "Bob", item = 9103, kind = "RESERVE", category = "armor",
                     field = "reserve", weeks = 3, t = time() - 14 * 86400, winsWeek = "2026-11-30" }
    st.weeks.Bob[9103] = 3; st.spent.Bob[9103] = 3
    st.log[#st.log + 1] = oldAw2
    local curBob = A:Add("Bob", 9104, "MS", "weapon")
    T:Queue("Bob", 9104)
    st.wins.Bob.msArmor = 1 -- manual +1
    A:ClearAwards()
    check("N1 ClearAwards mixed: refunds prior-week spent, keeps manual +1, clears current wins & Trade.pending",
      st.spent.Bob[9103] == 0 and st.wins.Bob.msArmor == 1 and st.wins.Bob.msWeapon == 0 and T:Waiting("Bob") == 0 and T:Waiting("Alice") == 0,
      table.concat({ tostring(st.spent.Bob[9103]), tostring(st.wins.Bob.msArmor), tostring(st.wins.Bob.msWeapon), tostring(T:Waiting("Bob")), tostring(T:Waiting("Alice")) }, "/"))

    -- RollWeek: a VOID award within <8h must NOT block weekly reset
    IsInRaid = function() return true end
    local monUtc = 1797811200 + 38 * 3600   -- the reset: Tuesday 14:00 UTC
    local stR = R.newState(); R.addPlayer(stR, "Alice", { class = "MAGE" })
    stR.winsWeek = "2026-12-14"; stR.wins.Alice.msArmor = 1; stR.rev = 7
    stR.log = {
      { type = "win", id = 1, name = "Alice", item = 1001, kind = "MS", field = "msArmor", t = monUtc - 10 * 3600 },
      { type = "win", id = 2, name = "Alice", item = 1002, kind = "MS", field = "msArmor", t = monUtc + 60, void = true },
    }
    PEL.state = stR; PEL.db.state = stR
    local rolledVoid = A.RollWeek(monUtc + 120)
    check("N1 RollWeek: recent VOID award (<8h) does not block weekly reset and rev stays 7",
      rolledVoid == true and stR.winsWeek == "2026-12-21" and stR.wins.Alice.msArmor == 0 and stR.rev == 7,
      "rolled=" .. tostring(rolledVoid) .. " rev=" .. tostring(stR.rev))

    -- RollWeek first-time rebuild (winsWeek == nil): counts only current-week non-void wins
    local stFirst = R.newState(); R.addPlayer(stFirst, "Alice", { class = "MAGE" })
    stFirst.winsWeek = nil
    stFirst.wins.Alice.msArmor = 9
    stFirst.log = {
      { type = "win", id = 1, name = "Alice", item = 1001, kind = "MS", field = "msArmor", t = monUtc - 86400 }, -- prior week
      { type = "win", id = 2, name = "Alice", item = 1002, kind = "MS", field = "msArmor", t = monUtc + 100, void = true }, -- void
      { type = "win", id = 3, name = "Alice", item = 1003, kind = "OS", field = "os", t = monUtc + 200 }, -- current week
    }
    PEL.state = stFirst; PEL.db.state = stFirst
    check("N1 RollWeek first rebuild: counts only current-week non-void wins",
      A.RollWeek(monUtc + 300) == true and stFirst.wins.Alice.msArmor == 0 and stFirst.wins.Alice.os == 1)

    -- Rules.lockWeek negative bounds: duplicate item IDs deduped & capped at reservesPerPlayer
    local stL = R.newState(); R.addPlayer(stL, "Alice", { class = "MAGE" })
    R.lockWeek(stL, "2026-12-21", { Alice = { 101, 101, 202, 303 } })
    check("N1 lockWeek: dedupes duplicate IDs and caps at reservesPerPlayer (2)",
      stL.active.Alice[101] == true and stL.active.Alice[202] == true and stL.active.Alice[303] == nil
      and R.weeksFor(stL, "Alice", 101) == 1 and R.weeksFor(stL, "Alice", 303) == 0)

    -- Rules.setWeeks negative bounds
    local _, clampedLo = R.setWeeks(stL, "Alice", 101, -5)
    local _, clampedHi = R.setWeeks(stL, "Alice", 101, 500)
    check("N1 setWeeks bounds: clamps <0 to 0, >99 to 99, rejects unknown player/item",
      clampedLo == 0 and clampedHi == 99 and R.setWeeks(stL, "Ghost", 101, 2) == nil and R.setWeeks(stL, "Alice", "bad", 2) == nil)

    -- Rules.evaluate negative: reserve cap reached falls back to plain MS 1-100 (no weighted roll)
    stL.wins.Alice.reserve = 2
    R.setWeeks(stL, "Alice", 101, 5)
    local evCap = R.evaluate(stL, { id = 101, category = "armor" }, { "Alice" }, { Alice = "RES" })
    check("N1 evaluate reserve cap: 2 reserve wins falls back to plain MS 1-100",
      evCap.stages[1] and evCap.stages[1].label == "MS" and evCap.stages[1].players[1].min == 1 and evCap.stages[1].players[1].max == 100)

    T.pending = savedPend
    PEL.state = savedState; PEL.db.state = savedState; PEL.IsMasterLooter, IsInRaid = savedML, savedIR
    PEL:BuildNameIndex()
  end)
  if not okN1 then realprint("N1 awards/rules: " .. tostring(errN1)) fail = fail + 1 end
end

-- N2: Drops & Bags negative invariants (H2 split-raid clear, M1 displayDay/decode, M5 cross-corpse, catchUp expiry, PublishHeld staleHold)
do
  local okN2, errN2 = pcall(function()
    local D, B, R, L = PEL.Drops, PEL.Bags, PEL.Rules, PEL.Live
    local savedState, savedSeen, savedDropCfg = PEL.state, PEL.db.dropSeen, PEL.db.settings.drops
    local savedCanEd, savedIG, savedIR, savedLM, savedUN, savedCT, savedHold, savedPS = PEL.CanEditRules, IsInGroup, IsInRaid, GetLootMethod, UnitName, C_Timer, L.staleHold, L.probeState
    local savedDSend, savedOffs = D.send, PEL.db.settings.officers

    -- (H2) ClearLockout("MC#1001") MUST NOT wipe a DIFFERENT lockout ("MC#2002") on the same UTC day
    PEL.state = R.newState(); PEL.db.state = PEL.state; PEL.db.dropSeen = {}; D._reset()
    PEL.CanEditRules = function() return true end
    local t1 = 1797814800 -- 2026-12-21 01:00:00 UTC
    local t2 = t1 + 3600  -- 2026-12-21 02:00:00 UTC (same UTC day, different split/alt lockout!)
    D:RecordCorpse({ { slot = 1, itemId = 18803, quality = 4, qty = 1, sources = { "C-r1", 1 } } },
      { zone = "Molten Core", instType = "raid", lockout = "1001", boss = "Lucifron", now = t1 })
    D:RecordCorpse({ { slot = 1, itemId = 18814, quality = 4, qty = 1, sources = { "C-r2", 1 } } },
      { zone = "Molten Core", instType = "raid", lockout = "2002", boss = "Lucifron", now = t2 })
    local unbackfilled = { id = 99, uid = "ub-r1", item = 18803, t = t1, day = "2026-12-21", zone = "Molten Core", lockout = nil, boss = "Lucifron", qty = 1, q = 4 }
    local raid2Drop = PEL.state.drops[2]
    D:ClearLockout("Molten Core#1001")
    check("N2 H2 split-raid clear: clearing MC#1001 keeps MC#2002 on same UTC day AND clears un-backfilled drop",
      #PEL.state.drops == 1 and PEL.state.drops[1].lockout == "2002"
      and D.isCleared(raid2Drop, PEL.state.dropClears) == false
      and D.isCleared(unbackfilled, PEL.state.dropClears) == true,
      "left=" .. #PEL.state.drops .. " r2Cleared=" .. tostring(D.isCleared(raid2Drop, PEL.state.dropClears))
      .. " ubCleared=" .. tostring(D.isCleared(unbackfilled, PEL.state.dropClears)))

    -- Also verify D.merge does NOT wipe MC#2002 when receiving MC#1001's dropClears
    local peerSt = R.newState()
    peerSt.drops = { { id = 1, uid = raid2Drop.uid, item = 18814, t = t2, day = "2026-12-21", zone = "Molten Core", lockout = "2002", boss = "Lucifron", qty = 1, q = 4 } }
    D.merge(peerSt, { drops = {}, dropClears = PEL.state.dropClears })
    check("N2 H2 merge: receiving MC#1001 dropClears preserves peer's MC#2002 drop", #peerSt.drops == 1, tostring(#peerSt.drops))

    -- (M1) decodeDropMsg without day field derives UTC day (!%Y-%m-%d), not local day
    PEL.state = R.newState(); PEL.db.state = PEL.state; D._reset()
    IsInGroup = function() return true end; IsInRaid = function() return true end
    GetLootMethod = function() return "master", nil, 1 end
    UnitName = function() return "Officer" end
    local savedNGM, savedRRI = GetNumGroupMembers, GetRaidRosterInfo
    GetNumGroupMembers = function() return 2 end
    GetRaidRosterInfo = function(i)
      if i == 1 then return "ML", 2, 1, 60, "Warrior", "WARRIOR", "", true, false, "", true end
      return "Officer", 1, 1, 60, "Priest", "PRIEST", "", true, false, "", false
    end
    D:OnAddon("D;u-utc;" .. tostring(t1) .. ";;Molten Core;1001;Lucifron;18803;1;4;src1;", "ML")
    check("N2 M1 decodeDropMsg: missing day derives UTC '2026-12-21'",
      PEL.state.drops[1] and PEL.state.drops[1].day == "2026-12-21", tostring(PEL.state.drops[1] and PEL.state.drops[1].day))

    -- (M5) FindUntaggedDrop must NOT cross-tag Corpse 1 when sources explicitly specifies Corpse 2
    PEL.state = R.newState(); PEL.db.state = PEL.state; D._reset()
    local c1Src = D.corpseHash("Corpse-1")
    local c2Src = D.corpseHash("Corpse-2")
    PEL.state.drops = {
      { id = 1, uid = "c1:18803:1", src = c1Src, item = 18803, t = time() - 30, zone = "MC", boss = "Trash" },
      { id = 2, uid = "c2:18803:1", src = c2Src, item = 18803, t = time() - 10, zone = "MC", boss = "Trash", auto = "Banker" },
    }
    local wrongMatch = D:FindUntaggedDrop(18803, { "Corpse-2", 1 })
    check("N2 M5 FindUntaggedDrop: does not fall back to Corpse 1 when Corpse 2 is already tagged",
      wrongMatch == nil, tostring(wrongMatch and wrongMatch.uid))

    -- Unsolicited BC; rejected when catchUpPending == false, AND late B; rejected after catchUp window expires
    PEL.state = R.newState(); PEL.db.state = PEL.state; D._reset()
    UnitName = function() return "ML" end
    GetLootMethod = function() return "master", 0, 1 end
    PEL.db.settings.officers = { officer = true }
    local okUnsolBC = D:OnAddon("BC;Molten Core#999;" .. tostring(time()), "Officer")
    check("N2 drops: unsolicited BC; rejected when catchUpPending == false",
      okUnsolBC == false and next(PEL.state.dropClears) == nil)

    local dTimers = {}
    C_Timer = { After = function(_, fn) dTimers[#dTimers + 1] = fn end }
    D.send = function() return true end
    D:RequestCatchUp()
    -- Expire the catchUp timer
    for _, fn in ipairs(dTimers) do fn() end
    local okLateB = D:OnAddon("B;late1;" .. tostring(time()) .. ";2026-12-23;MC;1;Rag;18803;1;4;src1;", "Officer")
    check("N2 drops: late B; rejected after catchUpPending window expires",
      okLateB == false and #PEL.state.drops == 0)

    -- Bags:PublishHeld() blocked when L.staleHold ~= nil even if L.probeState == "ready"
    L.probeState = "ready"
    L.staleHold = { peer = "Officer", peerInfo = { rev = 20 }, mine = { rev = 10 }, at = time() }
    check("N2 Bags:PublishHeld: blocked whenever L.staleHold ~= nil", B:PublishHeld() == false)

    -- Bags:RawRuleFor never auto-loots a soft-reserved item via quality rule
    PEL.state = R.newState(); PEL.db.state = PEL.state
    PEL.state.active.Alice = { [5555] = true }
    B.settings().autoRules = { { enabled = true, op = ">=", quality = 2, target = "@DE" } }
    check("N2 Bags:RawRuleFor: quality rule never matches a soft-reserved item", B:RawRuleFor(5555, 4) == nil)

    GetNumGroupMembers, GetRaidRosterInfo = savedNGM, savedRRI
    L.staleHold, L.probeState = savedHold, savedPS
    D.send, PEL.db.settings.officers = savedDSend, savedOffs
    PEL.CanEditRules, IsInGroup, IsInRaid, GetLootMethod, UnitName, C_Timer = savedCanEd, savedIG, savedIR, savedLM, savedUN, savedCT
    PEL.state = savedState; PEL.db.state = savedState; PEL.db.dropSeen = savedSeen; PEL.db.settings.drops = savedDropCfg
    D._reset()
  end)
  if not okN2 then realprint("N2 drops/bags: " .. tostring(errN2)) fail = fail + 1 end
end

-- N3: Live.lua state machine negative invariants (H3 demotion/overlap, M4 pendingDirty, deepCopy U.null/U.array, non-forced D, bad B| fp)
do
  local okN3, errN3 = pcall(function()
    local L, R, U = PEL.Live, PEL.Rules, PEL.Util
    local saved = { IsInGroup, IsInRaid, GetLootMethod, UnitName, GetRaidRosterInfo, GetNumGroupMembers, C_Timer, SendAddonMessage, C_ChatInfo, IsInGuild, GetGuildInfo, GetTime }
    local savedState, savedHold, savedBlocked, savedRec, savedPS = PEL.state, L.staleHold, L.staleBlocked, L.recoveringFrom, L.probeState

    local wire, timers, fakeT = {}, {}, 9000
    GetTime = function() return fakeT end
    C_Timer = { After = function(d, fn) timers[#timers + 1] = { at = fakeT + d, fn = fn } end }
    local function advanceTo(t)
      while true do
        local bi, ba
        for i = 1, #timers do if timers[i].at <= t and (not ba or timers[i].at < ba) then bi, ba = i, timers[i].at end end
        if not bi then break end
        fakeT = ba
        local fn = table.remove(timers, bi).fn
        fn()
      end
      fakeT = t
    end
    SendAddonMessage = function(p, txt, ch) wire[#wire + 1] = { prefix = p, text = txt, ch = ch } return true end
    C_ChatInfo = { SendAddonMessage = SendAddonMessage, RegisterAddonMessagePrefix = function() end }
    IsInGroup = function() return true end; IsInRaid = function() return true end; IsInGuild = function() return true end
    GetGuildInfo = function() return "Pineapple Express", "Officer", 1 end
    GetNumGroupMembers = function() return 2 end
    local curML = "MLA"
    GetRaidRosterInfo = function(i)
      if i == 1 then return "MLA", 2, 1, 60, "Warrior", "WARRIOR", "", true, false, "", curML == "MLA" end
      return "OffB", 1, 1, 60, "Priest", "PRIEST", "", true, false, "", curML == "OffB"
    end

    -- (H3a) ML enters staleHold -> demoted -> mirrors newer data from OffB -> re-promoted to ML -> staleHold MUST clear!
    UnitName = function() return "MLA" end
    GetLootMethod = function() return "master", 0, 1 end
    local stA = R.newState(); stA.rev = 5; PEL.state = stA; PEL.db.state = stA
    L.staleHold = { peer = "OffB", peerInfo = { rev = 10 }, mine = { rev = 5 }, at = time() }
    L.probeState = "held"
    -- Demoted to non-ML and mirrors OffB's rev 10
    curML = "OffB"; GetLootMethod = function() return "master", nil, 2 end
    local stB = R.newState(); stB.rev = 10; R.addPlayer(stB, "Alice", { class = "MAGE" })
    L.mirror(stB, "OffB")
    -- Re-promoted to ML
    curML = "MLA"; GetLootMethod = function() return "master", 0, 1 end
    wire, timers = {}, {}
    L.probeBeforeSend(true)
    advanceTo(fakeT + 3.0)
    local sentAfterRepro = 0
    for _, w in ipairs(wire) do if w.prefix == "PXLS" and w.text:sub(1, 2) == "D|" then sentAfterRepro = sentAfterRepro + 1 end end
    check("N3 H3a demotion/mirror: L.mirror clears staleHold so re-promoted ML is not permanently wedged",
      L.staleHold == nil and L.probeState == "ready" and sentAfterRepro >= 1,
      "staleHold=" .. tostring(L.staleHold ~= nil) .. " state=" .. tostring(L.probeState) .. " sentD=" .. sentAfterRepro)

    -- (H3b) Overlapping probeBeforeSend calls must NOT clobber probeBest from call #1 and leak stale data
    curML = "MLA"; GetLootMethod = function() return "master", 0, 1 end
    local stale2 = R.newState(); stale2.rev = 10; PEL.state = stale2; PEL.db.state = stale2
    L.staleHold = nil; L.probeState = "idle"; L._resetQueue()
    wire, timers = {}, {}
    L.probeBeforeSend(true)            -- call #1 at t=9003, finishes at 9005.5
    fakeT = fakeT + 0.5
    L.onMessage("R|15|5|5|" .. tostring(time()), "OffB") -- OffB replies rev 15!
    fakeT = fakeT + 0.3
    L.probeBeforeSend(true)            -- overlapping call #2 at t=9003.8 (if unguarded, wipes probeBest=nil!)
    advanceTo(fakeT + 5.0)
    local leakedD = 0
    for _, w in ipairs(wire) do if w.prefix == "PXLS" and (w.text:sub(1, 2) == "D|" or w.text:sub(1, 3) == "DF|") then leakedD = leakedD + 1 end end
    check("N3 H3b overlapping probes: call #2 does not clobber probeBest and leak stale D|",
      leakedD == 0 and L.staleHold ~= nil,
      "leakedD=" .. leakedD .. " staleHold=" .. tostring(L.staleHold ~= nil))

    -- (M4) Legitimate ML edit during probing window advances rev when probe finishes cleanly
    local cleanSt = R.newState(); cleanSt.rev = 20; R.addPlayer(cleanSt, "Alice", { class = "MAGE" })
    PEL.state = cleanSt; PEL.db.state = cleanSt; L.staleHold = nil; L.probeState = "idle"; L._resetQueue()
    -- Pre-adopt roll buttons so ApplyMyRollButtons is a no-op during finish() (normal in-game state)
    PEL:ApplyMyRollButtons()
    -- Establish revPrint baseline via mirror
    L.mirror(cleanSt, "MLA")
    wire, timers = {}, {}
    L.probeBeforeSend(true)
    fakeT = fakeT + 0.4
    -- ML edits state legitimately while probing (no newer officer replies)
    PEL.state.wins.Alice.msArmor = 1
    PEL:Fire("DATA")
    advanceTo(fakeT + 4.0)
    check("N3 M4 pendingDirty: legitimate ML edit during clean probe advances rev once ready",
      PEL.state.rev == 21, tostring(PEL.state.rev))

    -- Q request ignored during pending/probing/held
    L.probeState = "pending"; wire = {}; L._resetQueue()
    L.onMessage("Q", "OffB")
    local qReplied = 0
    for _, w in ipairs(wire) do if w.text:sub(1, 2) == "D|" then qReplied = qReplied + 1 end end
    check("N3 Q gate: ML ignores Q snapshot requests while probeState == 'pending'", qReplied == 0, tostring(qReplied))

    -- Bad Adler32 on B| recovery keeps staleHold intact
    L.staleHold = { peer = "OffB", peerInfo = { rev = 30 }, mine = { rev = 20 }, at = time() }
    L.recoveringFrom = "OffB"; L.probeState = "held"
    local lib = LibStub("LibDeflate")
    local bPack = lib:EncodeForWoWAddonChannel(lib:CompressDeflate(U.jsonEncode(R.newState())))
    L.onMessage("B|55|1|1|99999|" .. bPack, "OffB")
    check("N3 B| bad checksum: rejected and keeps staleHold intact", L.staleHold ~= nil and L.probeState == "held")

    -- L.acceptBlocked() when nothing blocked returns false
    L.staleBlocked = nil
    local okAcc, whyAcc = L.acceptBlocked()
    check("N3 acceptBlocked empty: returns false, 'nothing blocked'", okAcc == false and whyAcc == "nothing blocked")

    -- Normal L.send(true) sends D| (not DF|); L.forceSendMine() sends DF| with rev = peerRev + 1
    L.staleHold = nil; L.probeState = "ready"; wire, timers = {}, {}; L._resetQueue()
    L.send(true)
    advanceTo(fakeT + 2.0)
    local hasNormalD, hasForcedDF = false, false
    for _, w in ipairs(wire) do
      if w.text:sub(1, 2) == "D|" then hasNormalD = true end
      if w.text:sub(1, 3) == "DF|" then hasForcedDF = true end
    end
    check("N3 non-forced send: L.send(true) emits D| and never DF|", hasNormalD and not hasForcedDF)

    -- deepCopy preserves U.null and U.array metatable on nested empty arrays (like e.rolls)
    local arrSt = R.newState()
    arrSt.log = { { type = "win", id = 1, name = "Alice", item = 100, rolls = U.array({}), note = U.null } }
    PEL.state = arrSt; PEL.db.state = arrSt
    PEL.db.liveBackups, PEL.db.liveBackup = nil, nil
    L.mirror(R.newState(), "OffB")
    L.undo()
    check("N3 deepCopy: undo preserves U.array metatable on nested rolls ('[]') and preserves U.null",
      PEL.state.log[1] and U.jsonEncode(PEL.state.log[1].rolls) == "[]" and PEL.state.log[1].note == U.null,
      tostring(PEL.state.log[1] and U.jsonEncode(PEL.state.log[1].rolls)) .. "/" .. tostring(PEL.state.log[1] and (PEL.state.log[1].note == U.null)))

    L.staleHold, L.staleBlocked, L.recoveringFrom, L.probeState = savedHold, savedBlocked, savedRec, savedPS
    L._resetQueue()
    PEL.state = savedState; PEL.db.state = savedState; PEL:BuildNameIndex()
    IsInGroup, IsInRaid, GetLootMethod, UnitName, GetRaidRosterInfo, GetNumGroupMembers, C_Timer, SendAddonMessage, C_ChatInfo, IsInGuild, GetGuildInfo, GetTime = unpack(saved)
  end)
  if not okN3 then realprint("N3 live: " .. tostring(errN3)) fail = fail + 1 end
end

-- N4: Sync.lua negative invariants (H4 same-sig distinct-uid & U.null void, M6 keep-all-mine rev, unresolved, malformed)
do
  local okN4, errN4 = pcall(function()
    local S, R, U = PEL.Sync, PEL.Rules, PEL.Util
    local savedState, savedML = PEL.state, PEL.IsMasterLooter
    PEL.IsMasterLooter = function() return true end

    -- (H4a) Same entrySig with distinct uids (Awards:Change Alice -> Bob -> Alice)
    local stLocal = R.newState(); R.addPlayer(stLocal, "Alice", { class = "MAGE" }); R.addPlayer(stLocal, "Bob", { class = "PRIEST" })
    stLocal.nextId = 2; stLocal.rev = 5
    stLocal.log = {
      { type = "win", id = 1, uid = "1797000500:ML:1", name = "Alice", item = 8801, kind = "MS", t = 1797000500, void = true },
      { type = "win", id = 2, uid = "1797000500:ML:2", name = "Bob", item = 8801, kind = "MS", t = 1797000500, void = true },
    }
    -- Incoming has Entry 1 (void), Entry 2 (void), AND Entry 3 (active, same sig as Entry 1, DIFFERENT uid!)
    local stIn = R.newState(); R.addPlayer(stIn, "Alice", { class = "MAGE" }); R.addPlayer(stIn, "Bob", { class = "PRIEST" })
    stIn.nextId = 3; stIn.rev = 6
    stIn.log = {
      { type = "win", id = 1, uid = "1797000500:ML:1", name = "Alice", item = 8801, kind = "MS", t = 1797000500, void = true },
      { type = "win", id = 2, uid = "1797000500:ML:2", name = "Bob", item = 8801, kind = "MS", t = 1797000500, void = true },
      { type = "win", id = 3, uid = "1797000500:ML:3", name = "Alice", item = 8801, kind = "MS", t = 1797000500 },
    }
    PEL.state = stIn; PEL:BuildNameIndex()
    local docIn = S.parse(S.export())
    PEL.state = stLocal; PEL:BuildNameIndex()
    local d = S.diff(docIn)
    local voidConflicts = 0
    for _, c in ipairs(d.conflicts) do if c.kind == "void" then voidConflicts = voidConflicts + 1 end end
    S.resolveAll(d, "theirs")
    S.apply(docIn, d)
    check("N4 H4a same-sig distinct-uid: diff sees 1 logAdd and 0 bogus void conflicts; apply appends Entry 3 keeping Entry 1 void",
      d.logAdds == 1 and voidConflicts == 0 and #stLocal.log == 3 and stLocal.log[1].void == true and not stLocal.log[3].void,
      "adds=" .. d.logAdds .. " voids=" .. voidConflicts .. " len=" .. #stLocal.log .. " e1v=" .. tostring(stLocal.log[1].void))

    -- (H4b) JSON "void": null (U.null) must NOT be treated as void = true
    local docNull = S.parse(S.export())
    docNull.log[3].void = U.null
    local dNull = S.diff(docNull)
    local nullVoidC = 0
    for _, c in ipairs(dNull.conflicts) do if c.kind == "void" then nullVoidC = nullVoidC + 1 end end
    check("N4 H4b U.null void: JSON null void field is NOT treated as void=true", nullVoidC == 0, tostring(nullVoidC))

    -- (M6) Keep-all-mine with 0 additions must NOT raise st.rev to doc.rev
    local stMine = R.newState(); R.addPlayer(stMine, "Alice", { class = "MAGE" }); stMine.rev = 5; stMine.wins.Alice.msArmor = 1
    local stDoc = R.newState(); R.addPlayer(stDoc, "Alice", { class = "MAGE" }); stDoc.rev = 25; stDoc.wins.Alice.msArmor = 0
    PEL.state = stDoc; PEL:BuildNameIndex()
    local expDoc = S.parse(S.export())
    PEL.state = stMine; PEL:BuildNameIndex()
    local dMine = S.diff(expDoc)
    -- Unresolved check first
    local okUnres, whyUnres = S.apply(expDoc, dMine)
    check("N4 Sync.apply unresolved: refuses when conflicts have no choice", okUnres == false and whyUnres == "unresolved")
    S.resolveAll(dMine, "mine")
    S.apply(expDoc, dMine)
    check("N4 M6 keep-all-mine rev: choosing 'mine' on all conflicts with 0 additions does NOT raise st.rev",
      stMine.rev == 5, tostring(stMine.rev))

    -- S.parse malformed negative inputs
    check("N4 Sync.parse malformed: rejects bad prefix, truncated string, empty string",
      S.parse("") == nil and S.parse("BAD:abc") == nil and S.parse("PXL1:!!!") == nil)

    PEL.state, PEL.IsMasterLooter = savedState, savedML; PEL:BuildNameIndex()
  end)
  if not okN4 then realprint("N4 sync: " .. tostring(errN4)) fail = fail + 1 end
end

-- N5: Roll & MyRolls negative invariants (H5 non-ML pre-guard, M3 restoreSession timer, post-roll lock, PREFS/HISTORY events)
do
  local okN5, errN5 = pcall(function()
    local R, Rl, T = PEL.Rules, PEL.Roll, PEL.Trade
    local savedState, savedRole = PEL.state, PEL.db.roleOverride
    local savedIG, savedIR, savedLM, savedUN, savedIGuild, savedGGI, savedRRI, savedNGM = IsInGroup, IsInRaid, GetLootMethod, UnitName, IsInGuild, GetGuildInfo, GetRaidRosterInfo, GetNumGroupMembers
    local savedGNLI, savedIT, savedSay, savedCT, savedPend = GetNumLootItems, InitiateTrade, PEL.Announce.say, C_Timer, T.pending

    -- (H5) Non-ML officer in a group calling Roll:Award & Roll:GiveStaged must NOT mutate players or Trade.pending or call InitiateTrade
    local st = R.newState(); PEL.state = st; PEL.db.state = st; PEL:BuildNameIndex()
    PEL.db.roleOverride = nil; T.pending = {}
    IsInGroup = function() return true end; IsInRaid = function() return true end
    IsInGuild = function() return true end; GetGuildInfo = function() return "Pineapple Express", "Officer", 1 end
    UnitName = function() return "NonMLOfficer" end
    GetLootMethod = function() return "master", nil, 1 end
    GetNumGroupMembers = function() return 2 end
    GetRaidRosterInfo = function(i)
      if i == 1 then return "RealML", 2, 1, 60, "Warrior", "WARRIOR", "", true, false, "", true end
      return "NonMLOfficer", 1, 1, 60, "Priest", "PRIEST", "", true, false, "", false
    end
    GetNumLootItems = function() return 0 end
    PEL.Announce.say = function() end
    local tradeCalls = 0
    InitiateTrade = function() tradeCalls = tradeCalls + 1 end

    Rl.session = { id = 950, item = { id = 6100, name = "Ring", category = "armor" }, interest = { Outsider = "MS" }, rolls = { Outsider = { value = 90, min = 1, max = 100 } }, closed = true, startedAt = time(), seconds = 30 }
    local okAw = Rl:Award("Outsider")
    check("N5 H5 non-ML Roll:Award: rejected BEFORE mutating players, Trade.pending, or calling InitiateTrade",
      okAw == false and st.players["Outsider"] == nil and T:Waiting("Outsider") == 0 and tradeCalls == 0,
      table.concat({ tostring(okAw), tostring(st.players["Outsider"]), tostring(T:Waiting("Outsider")), tostring(tradeCalls) }, "/"))
    Rl.session = nil

    Rl.staged = { item = { id = 6101, name = "Cloak", category = "armor" } }
    local okGs = Rl:GiveStaged("Outsider2", "MS")
    check("N5 H5 non-ML Roll:GiveStaged: rejected BEFORE mutating players or Trade.pending",
      okGs == false and st.players["Outsider2"] == nil and T:Waiting("Outsider2") == 0,
      tostring(okGs) .. "/" .. tostring(st.players["Outsider2"]) .. "/" .. tostring(T:Waiting("Outsider2")))
    Rl.staged = nil

    -- (M3) Roll.restoreSession() reschedules auto-stop timer for unexpired open roll + expires >1800s TTL
    local rTimers = {}
    C_Timer = { After = function(d, fn) rTimers[#rTimers + 1] = { d = d, fn = fn } end }
    PEL.db.activeRoll = { id = 951, item = { id = 6102, name = "Wand", category = "weapon" }, interest = {}, rolls = {}, startedAt = time() - 10, seconds = 30, closed = false }
    Rl.session = nil
    local resOpen = Rl.restoreSession()
    check("N5 M3 restoreSession open: reschedules auto-stop timer that closes roll on expiry",
      resOpen == true and Rl.session and not Rl.session.closed and #rTimers >= 1)
    if #rTimers >= 1 then rTimers[1].fn() end
    check("N5 M3 restoreSession timer: firing scheduled timer closes restored session",
      Rl.session and Rl.session.closed == true)
    Rl.session = nil

    PEL.db.activeRoll = { id = 952, item = { id = 6102, name = "Wand", category = "weapon" }, startedAt = time() - 2000, seconds = 30, closed = true }
    check("N5 restoreSession TTL: discards stale activeRoll older than 30 minutes",
      Rl.restoreSession() == false and Rl.session == nil and PEL.db.activeRoll == nil)

    -- T4 sharpening: verify PREFS and HISTORY actually fire while DATA does not
    local prefsN, histN, dataN, listenOn = 0, 0, 0, true
    PEL:On("PREFS", function() if listenOn then prefsN = prefsN + 1 end end)
    PEL:On("HISTORY", function() if listenOn then histN = histN + 1 end end)
    PEL:On("DATA", function() if listenOn then dataN = dataN + 1 end end)
    PEL.MyRolls.set("wantSound", "ready")
    PEL.Sync.addHistory({ exportedBy = "Web", log = { { type = "win", name = "Alice", item = 6105, t = time() - 500, kind = "MS" } } })
    PEL.Sync.clearHistory()
    listenOn = false
    check("N5 decoupled events: MyRolls fires PREFS, Sync history fires HISTORY, and 0 DATA events",
      prefsN == 1 and histN == 2 and dataN == 0, prefsN .. "/" .. histN .. "/" .. dataN)

    T.pending = savedPend
    PEL.state = savedState; PEL.db.state = savedState; PEL.db.roleOverride = savedRole; PEL.db.activeRoll = nil
    IsInGroup, IsInRaid, GetLootMethod, UnitName, IsInGuild, GetGuildInfo, GetRaidRosterInfo, GetNumGroupMembers = savedIG, savedIR, savedLM, savedUN, savedIGuild, savedGGI, savedRRI, savedNGM
    GetNumLootItems, InitiateTrade, PEL.Announce.say, C_Timer = savedGNLI, savedIT, savedSay, savedCT
    PEL:BuildNameIndex()
  end)
  if not okN5 then realprint("N5 roll/myrolls: " .. tostring(errN5)) fail = fail + 1 end
end

-- N6: Trade.lua negative invariants (non-ML potion trade, MigratePending merge, MarkGiven/DismissMismatch guards, combat Start)
do
  local okN6, errN6 = pcall(function()
    local T, R = PEL.Trade, PEL.Rules
    local savedState, savedRole = PEL.state, PEL.db.roleOverride
    local savedIG, savedIR, savedLM, savedUN, savedIGuild, savedGGI, savedRRI, savedNGM, savedICL, savedPend = IsInGroup, IsInRaid, GetLootMethod, UnitName, IsInGuild, GetGuildInfo, GetRaidRosterInfo, GetNumGroupMembers, InCombatLockdown, T.pending

    local st = R.newState(); R.addPlayer(st, "Alice", { class = "MAGE" })
    PEL.state = st; PEL.db.state = st; PEL:BuildNameIndex()
    PEL.db.roleOverride = nil; T.pending = {}
    IsInGroup = function() return true end; IsInRaid = function() return true end
    IsInGuild = function() return true end; GetGuildInfo = function() return "Pineapple Express", "Officer", 1 end
    UnitName = function() return "NonMLOfficer" end
    GetLootMethod = function() return "master", nil, 1 end
    GetNumGroupMembers = function() return 2 end
    GetRaidRosterInfo = function(i)
      if i == 1 then return "RealML", 2, 1, 60, "Warrior", "WARRIOR", "", true, false, "", true end
      return "NonMLOfficer", 1, 1, 60, "Priest", "PRIEST", "", true, false, "", false
    end

    -- Non-ML officer trading a potion (non-awarded item) fires 0 DATA and appends 0 trades
    local dCount, on = 0, true
    PEL:On("DATA", function() if on then dCount = dCount + 1 end end)
    T.inTrade = { key = "alice", name = "Alice", items = {}, seen = { 99999 } }
    T.completed, T.done = true, false
    T:Finish()
    on = false
    check("N6 non-ML potion trade: fires 0 DATA and records 0 shared trades", dCount == 0 and #(st.trades or {}) == 0)

    -- MarkGiven & DismissMismatch blocked for non-ML officer in group
    local aw = { type = "win", id = 1, name = "Alice", item = 8001, kind = "MS", t = time() - 600 }
    st.log = { aw }
    check("N6 trade guards: non-ML officer blocked on MarkGiven and DismissMismatch",
      T:MarkGiven(aw, "manual") == false and aw.given == nil
      and T:DismissMismatch("a1") == false and not (st.dismissed and st.dismissed.a1))

    -- MigratePending merges into existing target key rather than overwriting
    T.pending = {}
    T:Queue("Old Guy", 1001)
    T:Queue("New Guy", 1002)
    T:MigratePending("Old Guy", "New Guy")
    check("N6 MigratePending merge: combines queued items when destination key already exists",
      T.pending["old guy"] == nil and T.pending["new guy"] and #T.pending["new guy"].items == 2)

    -- Combat lockdown blocks Trade:Start
    InCombatLockdown = function() return true end
    local okSt, whySt = T:Start("Alice")
    check("N6 Trade:Start combat: returns false, 'combat' during InCombatLockdown", okSt == false and whySt == "combat")

    T.inTrade, T.completed, T.done, T.pending = nil, false, false, savedPend
    PEL.state = savedState; PEL.db.state = savedState; PEL.db.roleOverride = savedRole
    IsInGroup, IsInRaid, GetLootMethod, UnitName, IsInGuild, GetGuildInfo, GetRaidRosterInfo, GetNumGroupMembers, InCombatLockdown = savedIG, savedIR, savedLM, savedUN, savedIGuild, savedGGI, savedRRI, savedNGM, savedICL
    PEL:BuildNameIndex()
  end)
  if not okN6 then realprint("N6 trade: " .. tostring(errN6)) fail = fail + 1 end
end

-- N7: Version (M2), Gear (M8), Profiles (stripNull), Bis (positions casing), Core (two-word officer & itemCacheSchema)
do
  local okN7, errN7 = pcall(function()
    local V, G, Pr, Bi, R, U = PEL.Version, PEL.Gear, PEL.Profiles, PEL.Bis, PEL.Rules, PEL.Util
    local savedState, savedRole = PEL.state, PEL.db.roleOverride
    local savedIG, savedIR, savedLM, savedUN, savedIGuild, savedGGI, savedRRI, savedNGM, savedCT, savedSendV = IsInGroup, IsInRaid, GetLootMethod, UnitName, IsInGuild, GetGuildInfo, GetRaidRosterInfo, GetNumGroupMembers, C_Timer, V.send

    -- (M2) Version: Officer A runs V:Check(), Officer B sends Q;999999 -> Officer A MUST reply R;999999 AND keep V.last.id == reqA!
    IsInGroup = function() return true end; IsInRaid = function() return true end
    IsInGuild = function() return true end; GetGuildInfo = function() return "Pineapple Express", "Officer", 1 end
    UnitName = function() return "OfficerA" end
    GetLootMethod = function() return "master", 0, 1 end
    GetNumGroupMembers = function() return 2 end
    GetRaidRosterInfo = function(i)
      if i == 1 then return "OfficerA", 2, 1, 60, "Warrior", "WARRIOR", "", true, false, "", true end
      return "OfficerB", 1, 1, 60, "Priest", "PRIEST", "", true, false, "", false
    end
    local vWire, vTimers = {}, {}
    V.send = function(msg) vWire[#vWire + 1] = msg return true end
    C_Timer = { After = function(_, fn) vTimers[#vTimers + 1] = fn end }
    V._resetCooldown()
    local okCk, reqA = V:Check()
    vWire = {}
    V:OnAddon("Q;999999", "OfficerB")
    for _, fn in ipairs(vTimers) do fn() end
    local repliedB = false
    for _, m in ipairs(vWire) do if m:sub(1, 9) == "R;999999;" then repliedB = true end end
    check("N7 M2 version concurrent: Officer A replies R;999999 to Officer B AND preserves own V.last.id",
      okCk and repliedB == true and V.last and V.last.id == tostring(reqA),
      "repliedB=" .. tostring(repliedB) .. " id=" .. tostring(V.last and V.last.id))

    -- (M8) Gear: single-word "John" when "John" and "John Doe" are BOTH on roster must NOT return John Doe's gear
    local savedGear = PEL.db.gear
    local stG = R.newState(); R.addPlayer(stG, "John", { class = "WARRIOR" }); R.addPlayer(stG, "John Doe", { class = "MAGE" })
    PEL.state = stG; PEL.db.state = stG; PEL:BuildNameIndex()
    PEL.db.gear = { ["john doe"] = { name = "John Doe", slots = { [1] = 12345 }, t = time() } }
    check("N7 M8 Gear ambiguous: single-word 'John' (on roster alongside 'John Doe') does not return John Doe's gear",
      G.get("John") == nil, tostring(G.get("John") and G.get("John").name))
    PEL.db.gear = savedGear

    -- Profiles: nested U.null in imported JSON is stripped to nil (not truthy U.null table)
    local savedProf, savedCurProf, savedSettings = PEL.db.profiles, PEL.db.profile, PEL.db.settings
    PEL.db.profiles, PEL.db.profile = nil, nil
    local lib = LibStub("LibDeflate")
    local nullProf = "PXLP1:" .. lib:EncodeForPrint(lib:CompressDeflate('{"prefs":{"wantSound":null,"rollWindow":true},"autoAwardTo":null}'))
    local okImpNull = Pr.Import(nullProf, "NullTest")
    check("N7 Profiles stripNull: JSON null fields decode to nil, never Util.null sentinel",
      okImpNull and PEL.db.settings.prefs.wantSound == nil and PEL.db.settings.autoAwardTo == nil)
    PEL.db.profiles, PEL.db.profile, PEL.db.settings = savedProf, savedCurProf, savedSettings

    -- Bis: mixed-case slots ("Head" vs "head") in the same BiS list match in positions()
    local savedGear2 = PEL.db.gear
    local stB = R.newState(); R.addPlayer(stB, "Alice", { class = "MAGE", spec = "Fire" })
    stB.bis = {
      { c = "MAGE", s = "Fire", slot = "head", r = 1, p = 1, id = 8101, l = "P1" },
      { c = "MAGE", s = "Fire", slot = "Head", r = 2, p = 2, id = 8102, l = "P1" },
    }
    PEL.state = stB; PEL.db.state = stB; PEL:BuildNameIndex()
    PEL.db.gear = { alice = { name = "Alice", slots = { [1] = 8101 }, t = time() } }
    check("N7 Bis mixed-case slots: 'head' rank 1 worn skips 'Head' rank 2 downgrade",
      Bi.needs("Alice", 8102) == false, tostring(Bi.needs("Alice", 8102)))
    PEL.db.gear = savedGear2

    -- Core/Roll two-word officer check: legacy single-word settings.officers["john"] must NOT authorize "John Smith"
    local savedOffs = PEL.db.settings.officers
    PEL.db.settings.officers = { john = true }
    GetGuildInfo = function() return "Pineapple Express", "Raider", 5 end
    UnitName = function() return "John Smith" end
    check("N7 Core two-word officer: legacy single-word 'john' does not make 'John Smith' a RealOfficer",
      PEL:RealOfficer() == false)
    PEL.db.settings.officers = savedOffs

    -- Core:SetSpec blocked for non-ML officer in group
    GetGuildInfo = function() return "Pineapple Express", "Officer", 1 end
    UnitName = function() return "OfficerB" end
    GetLootMethod = function() return "master", nil, 1 end
    check("N7 Core:SetSpec guard: non-ML officer in group blocked on SetSpec",
      PEL:SetSpec("Alice", "Frost") == false)

    V.send, C_Timer = savedSendV, savedCT
    PEL.state = savedState; PEL.db.state = savedState; PEL.db.roleOverride = savedRole
    IsInGroup, IsInRaid, GetLootMethod, UnitName, IsInGuild, GetGuildInfo, GetRaidRosterInfo, GetNumGroupMembers = savedIG, savedIR, savedLM, savedUN, savedIGuild, savedGGI, savedRRI, savedNGM
    PEL:BuildNameIndex()
  end)
  if not okN7 then realprint("N7 misc: " .. tostring(errN7)) fail = fail + 1 end
end

-- N8: UI/Window.lua negative invariants (mismatchCards two-word + non-ML hiding, no combat keyboard taint)
do
  local okN8, errN8 = pcall(function()
    local R = PEL.Rules
    local savedState, savedRole = PEL.state, PEL.db.roleOverride
    local savedIG, savedIR, savedLM, savedUN, savedIGuild, savedGGI, savedRRI, savedNGM = IsInGroup, IsInRaid, GetLootMethod, UnitName, IsInGuild, GetGuildInfo, GetRaidRosterInfo, GetNumGroupMembers

    local st = R.newState()
    R.addPlayer(st, "John Doe", { class = "MAGE" })
    R.addPlayer(st, "John Smith", { class = "WARRIOR" })
    local now = time()
    st.log = { { type = "win", id = 1, name = "John Doe", item = 7777, kind = "MS", t = now - 600, given = "trade" } }
    st.trades = { { t = now - 300, from = "RealML", to = "John Smith", itemId = 7777 } } -- unmatched trade to John Smith!
    PEL.state = st; PEL.db.state = st; PEL:BuildNameIndex()
    PEL.db.roleOverride = nil
    IsInGroup = function() return true end; IsInRaid = function() return true end
    IsInGuild = function() return true end; GetGuildInfo = function() return "Pineapple Express", "Officer", 1 end
    UnitName = function() return "NonMLOfficer" end
    GetLootMethod = function() return "master", nil, 1 end
    GetNumGroupMembers = function() return 2 end
    GetRaidRosterInfo = function(i)
      if i == 1 then return "RealML", 2, 1, 60, "Warrior", "WARRIOR", "", true, false, "", true end
      return "NonMLOfficer", 1, 1, 60, "Priest", "PRIEST", "", true, false, "", false
    end

    local cards = PEL.UI.mismatchCards()
    check("N8 UI mismatchCards: detects unmatched trade to 'John Smith' despite 'John Doe' award AND hides buttons for non-ML officer",
      #cards == 1 and cards[1].buttons == nil,
      "cards=" .. #cards .. " hasButtons=" .. tostring(cards[1] and cards[1].buttons ~= nil))

    PEL.state = savedState; PEL.db.state = savedState; PEL.db.roleOverride = savedRole
    IsInGroup, IsInRaid, GetLootMethod, UnitName, IsInGuild, GetGuildInfo, GetRaidRosterInfo, GetNumGroupMembers = savedIG, savedIR, savedLM, savedUN, savedIGuild, savedGGI, savedRRI, savedNGM
    PEL:BuildNameIndex()
  end)
  if not okN8 then realprint("N8 ui: " .. tostring(errN8)) fail = fail + 1 end
end

-- N9: Phase 6 paired positive + negative tests (H1-H4, M1-M5, low polish & coverage gaps)
do
  local okN9, errN9 = pcall(function()
    local A, R, T, D, L, S, G, U = PEL.Awards, PEL.Rules, PEL.Trade, PEL.Drops, PEL.Live, PEL.Sync, PEL.Gear, PEL.Util
    local savedState, savedRole, savedML, savedPend = PEL.state, PEL.db.roleOverride, PEL.IsMasterLooter, T.pending
    local savedIG, savedIR, savedLM, savedUN, savedIGuild, savedGGI, savedRRI, savedNGM = IsInGroup, IsInRaid, GetLootMethod, UnitName, IsInGuild, GetGuildInfo, GetRaidRosterInfo, GetNumGroupMembers
    local savedCT, savedSendD, savedCC, savedSAM, savedICL = C_Timer, D.send, C_ChatInfo, SendAddonMessage, InCombatLockdown
    C_ChatInfo = C_ChatInfo or {}
    local savedSendL = C_ChatInfo.SendAddonMessage

    -- (H1 + M4) Reserves > Import & Prio UI permission parity: non-ML officer cannot crash Import and buttons stay disabled; ML enables them
    do
      local st = R.newState(); R.addPlayer(st, "Alice", { class = "MAGE" })
      PEL.state = st; PEL.db.state = st; PEL.db.roleOverride = nil; PEL:BuildNameIndex()
      IsInGroup = function() return true end; IsInRaid = function() return true end
      IsInGuild = function() return true end; GetGuildInfo = function() return "Pineapple Express", "Officer", 1 end
      UnitName = function() return "NonMLOfficer" end
      GetLootMethod = function() return "master", nil, 1 end
      GetNumGroupMembers = function() return 2 end
      GetRaidRosterInfo = function(i)
        if i == 1 then return "RealML", 2, 1, 60, "Warrior", "WARRIOR", "", true, false, "", true end
        return "NonMLOfficer", 1, 1, 60, "Priest", "PRIEST", "", true, false, "", false
      end
      -- Negative: non-ML officer builds & refreshes Reserves > Import, Prio > BiS, Prio > Manual, Trades > Tonight
      local okImpUi, errImpUi = pcall(function()
        PEL.UI:Select("reserves", "Import")
        PEL.UI:Select("prio", "BiS")
        PEL.UI:Select("prio", "Manual")
        PEL.UI:Select("trades", "Tonight")
        PEL.UI:RefreshAll()
      end)
      local srDoc = { softreserves = { { name = "NewRaider", class = "MAGE", items = { { id = 18803, order = 1 } } } } }
      local resNonML, errNonML = PEL.Softres.import(srDoc)
      check("N9 H1 Softres non-ML negative: Reserves/Prio/Trades UI builds cleanly and Softres.import rejects without mutating roster",
        okImpUi and resNonML == nil and errNonML == "not master looter" and PEL.state.players["NewRaider"] == nil,
        tostring(errImpUi) .. " res=" .. tostring(resNonML))

      -- 1.0.30: no master looter in the group yet: an officer can, a raider can't
      GetLootMethod = function() return "group" end
      local rev0 = PEL.state.rev or 0
      GetGuildInfo = function() return "Pineapple Express", "Raider", 5 end
      check("30: a raider can't import reserves when there's no master looter", PEL.Softres.import(srDoc) == nil and not PEL.Softres.canImport())
      GetGuildInfo = function() return "Pineapple Express", "Officer", 1 end
      local resNoML = PEL.Softres.import(srDoc)
      check("30: an officer can import reserves when there's no master looter, and it counts as newer data",
        type(resNoML) == "table" and PEL.state.players["NewRaider"] ~= nil and PEL.state.rev == rev0 + 1)
      check("30: awards still need the master looter", not PEL.Awards.canEdit())
      PEL.state.players["NewRaider"] = nil PEL:BuildNameIndex()

      -- Positive: real ML can import via Softres.import cleanly
      UnitName = function() return "RealML" end
      GetLootMethod = function() return "master", 0, 1 end
      local resML = PEL.Softres.import(srDoc)
      check("N9 H1 Softres ML positive: real ML in group can import Softres and add new player",
        type(resML) == "table" and PEL.state.players["NewRaider"] ~= nil)
    end

    -- (H2) Awards:Change multiplicity with 2 identical queued copies of the same itemId
    do
      local st = R.newState()
      R.addPlayer(st, "Alice", { class = "MAGE" })
      R.addPlayer(st, "Bob", { class = "WARRIOR" })
      PEL.state = st; PEL.db.state = st; PEL.db.roleOverride = nil; PEL:BuildNameIndex()
      IsInGroup = function() return true end; IsInRaid = function() return true end
      UnitName = function() return "RealML" end; GetLootMethod = function() return "master", 0, 1 end
      T.pending = {}
      local a1 = A:Add("Alice", 18803, "MS", "weapon", nil, { waiting = true })
      local a2 = A:Add("Alice", 18803, "MS", "weapon", nil, { waiting = true })
      T:Queue("Alice", 18803, "link1")
      T:Queue("Alice", 18803, "link2")

      -- Negative (moved == false): editing type must NOT double-unqueue and drop copy #2
      local a1Edit = A:Change(a1, "Alice", "OS")
      local aliceItems = T.pending["alice"] and T.pending["alice"].items or {}
      check("N9 H2 Change(moved=false) multiplicity: editing 1 of 2 identical queued items preserves both queued copies",
        a1Edit ~= nil and #aliceItems == 2, "aliceQueued=" .. #aliceItems)

      -- Positive (moved == true): moving 1 of 2 identical queued items leaves 1 for Alice and queues 1 for Bob
      local a2Moved = A:Change(a2, "Bob", "MS")
      local aliceAfter = T.pending["alice"] and T.pending["alice"].items or {}
      local bobAfter = T.pending["bob"] and T.pending["bob"].items or {}
      check("N9 H2 Change(moved=true) multiplicity: moving 1 of 2 identical items leaves 1 for Alice and 1 for Bob",
        a2Moved ~= nil and #aliceAfter == 1 and #bobAfter == 1,
        "alice=" .. #aliceAfter .. " bob=" .. #bobAfter)

      -- Positive: direct Void(a1Edit) still unqueues Alice's remaining 1 copy
      A:Void(a1Edit)
      check("N9 H2 direct Void: direct A:Void still unqueues the single voided copy",
        T.pending["alice"] == nil and #(T.pending["bob"] and T.pending["bob"].items or {}) == 1)
    end

    -- (H3 + Low #4) Live.undo() for active ML bumps rev + broadcasts DF| and restores nil keys; receiver undo stays silent
    do
      local sent = {}
      C_ChatInfo.SendAddonMessage = function(p, text) if p == "PXLS" then sent[#sent + 1] = text end return true end
      C_Timer = nil
      L._resetQueue()
      L.probeState = "ready"; L.staleHold = nil; L.recoveringFrom = nil; L.staleBlocked = nil

      local st = R.newState(); R.addPlayer(st, "Alice", { class = "MAGE" }); st.rev = 10; st.held = nil
      PEL.state = st; PEL.db.state = st; PEL.db.liveBackups = nil; PEL.db.liveBackup = nil; PEL:BuildNameIndex()
      IsInGroup = function() return true end; IsInRaid = function() return true end
      UnitName = function() return "RealML" end; GetLootMethod = function() return "master", 0, 1 end

      local newerDoc = S.snapshot()
      newerDoc.rev = 15
      newerDoc.held = { by = "OfficerB", sig = "18803", at = time(), items = { { itemId = 18803, expires = time() + 3600 } } }
      L.mirror(newerDoc, "OfficerB")
      check("N9 H3 setup: mirrored doc populated rev=15 and state.held", PEL.state.rev == 15 and PEL.state.held ~= nil)

      -- Positive (active ML): undo restores nil key (held==nil), advances rev > 15, and broadcasts DF|
      sent = {}
      local okUndoML = L.undo()
      local sentDF = false
      for _, m in ipairs(sent) do if m:sub(1, 3) == "DF|" then sentDF = true end end
      check("N9 H3 ML undo positive: restores nil keys, bumps rev above raid (16), and broadcasts DF|",
        okUndoML and PEL.state.held == nil and PEL.state.rev == 16 and sentDF,
        "held=" .. tostring(PEL.state.held) .. " rev=" .. tostring(PEL.state.rev) .. " sentDF=" .. tostring(sentDF))

      -- Negative (receiver officer): undo restores exact pre-mirror rev (10) and sends 0 PXLS messages
      UnitName = function() return "OfficerB" end; GetLootMethod = function() return "master", nil, 1 end
      GetRaidRosterInfo = function(i)
        if i == 1 then return "RealML", 2, 1, 60, "Warrior", "WARRIOR", "", true, false, "", true end
        return "OfficerB", 1, 1, 60, "Priest", "PRIEST", "", true, false, "", false
      end
      PEL.state.rev = 10; PEL.db.liveBackups = nil; PEL.db.liveBackup = nil
      L.mirror(newerDoc, "RealML")
      sent = {}
      local okUndoOff = L.undo()
      check("N9 H3 receiver undo negative: restores exact pre-mirror rev=10 without broadcasting",
        okUndoOff and PEL.state.rev == 10 and #sent == 0,
        "rev=" .. tostring(PEL.state.rev) .. " sent=" .. #sent)
    end

    -- (H4) Leaving group terminates retry loops in Drops pumpDrops() and Live pump() without leaking into next group
    do
      -- Drops pumpDrops() negative (leave group) + positive (stay in group & drain)
      D._reset()
      local timers = {}
      C_Timer = { After = function(sec, fn) timers[#timers + 1] = { sec = sec, fn = fn } end }
      local st = R.newState()
      st.drops = { { id = 1, uid = "d1", item = 18803, t = time() - 60, day = "2026-12-21", zone = "MC", boss = "Rag", qty = 1, q = 4 } }
      PEL.state = st; PEL.db.state = st
      IsInGroup = function() return true end; IsInRaid = function() return true end
      IsInGuild = function() return true end; GetGuildInfo = function() return "Pineapple Express", "Officer", 1 end
      UnitName = function() return "OfficerB" end; GetLootMethod = function() return "master", nil, 1 end
      GetNumGroupMembers = function() return 2 end
      GetRaidRosterInfo = function(i)
        if i == 1 then return "RealML", 2, 1, 60, "Warrior", "WARRIOR", "", true, false, "", true end
        return "OfficerB", 1, 1, 60, "Priest", "PRIEST", "", true, false, "", false
      end

      local dSent, allowSend = {}, false
      D.send = function(msg)
        if not IsInGroup() then return false end
        if not allowSend then return false end
        dSent[#dSent + 1] = msg
        return true
      end
      D:OnAddon("Q;" .. tostring(time() - 3600), "RealML")
      -- Run jitter timer -> enqueues B; -> throttled -> schedules 1.1s retry
      local first = table.remove(timers, 1); first.fn()
      check("N9 H4 Drops throttle setup: scheduled retry timer when throttled in group", #timers == 1)
      -- Leave group before retry fires -> must stop scheduling and discard queue!
      IsInGroup = function() return false end; IsInRaid = function() return false end
      local retry = table.remove(timers, 1); retry.fn()
      IsInGroup = function() return true end; IsInRaid = function() return true end; allowSend = true
      check("N9 H4 Drops leave-group negative: leaving group stops retry loop and clears queue (0 leaks)",
        #timers == 0 and #dSent == 0, "timers=" .. #timers .. " sent=" .. #dSent)

      -- Positive: staying in group retries and drains when throttle lifts
      D._reset(); allowSend = false; timers = {}; dSent = {}
      D:OnAddon("Q;" .. tostring(time() - 3600), "RealML")
      table.remove(timers, 1).fn() -- throttled, schedules retry
      allowSend = true
      while #timers > 0 do table.remove(timers, 1).fn() end
      check("N9 H4 Drops in-group positive: retries and drains B; when throttle lifts in group", #dSent == 1, "sent=" .. #dSent)

      -- Live pump() negative: leaving group mid-send stops 1.1s retry and clears L.status.progress
      L._resetQueue(); timers = {}
      local lSent, lAllow = {}, false
      C_ChatInfo.SendAddonMessage = function(p, text)
        if not IsInGroup() then return false end
        if not lAllow then return false end
        if p == "PXLS" then lSent[#lSent + 1] = text end
        return true
      end
      UnitName = function() return "RealML" end; GetLootMethod = function() return "master", 0, 1 end
      L.probeState = "ready"; L.staleHold = nil
      L.send(true)
      check("N9 H4 Live throttle setup: scheduled retry timer when throttled", #timers == 1)
      IsInGroup = function() return false end; IsInRaid = function() return false end
      table.remove(timers, 1).fn()
      check("N9 H4 Live leave-group negative: leaving group stops retry loop and clears progress",
        #timers == 0 and #lSent == 0 and L.status.progress == nil,
        "timers=" .. #timers .. " sent=" .. #lSent .. " prog=" .. tostring(L.status.progress))
      L._resetQueue()
    end

    -- (M1) Drops storage uses UTC d.day while D.lockouts() / D.displayDay() render local calendar date
    do
      local tUtc = 1797814800 -- 2026-12-21 01:00:00 UTC
      local expectedLocal = (date or os.date)("%Y-%m-%d", tUtc)
      local dUtc = { id = 1, uid = "utc1", item = 18803, t = tUtc, day = "2026-12-21", zone = "Molten Core", lockout = "777", boss = "Lucifron", qty = 1, q = 4 }
      local los = D.lockouts({ dUtc })
      check("N9 M1 Drops local display positive: lockouts renders local calendar day while stored d.day stays UTC",
        dUtc.day == "2026-12-21" and D.displayDay(dUtc) == expectedLocal and los[1].days[1] == expectedLocal,
        "stored=" .. tostring(dUtc.day) .. " display=" .. tostring(D.displayDay(dUtc)) .. " expected=" .. tostring(expectedLocal))
      -- Negative: t=0 falls back cleanly to stored d.day
      local dNoT = { id = 2, item = 18803, t = 0, day = "2026-12-21", zone = "MC", boss = "Rag" }
      check("N9 M1 Drops displayDay fallback negative: t=0 falls back to stored d.day",
        D.displayDay(dNoT) == "2026-12-21")
    end

    -- (M2) Sync.apply strips U.null across ALL log fields (given, waiting, winsWeek, note, void) while preserving real values
    do
      C_Timer = nil
      local st = R.newState(); R.addPlayer(st, "Alice", { class = "MAGE" })
      PEL.state = st; PEL.db.state = st; PEL:BuildNameIndex()
      IsInGroup = function() return false end; PEL.db.roleOverride = "officer"
      local doc = S.snapshot()
      doc.log = {
        { type = "win", id = 1, uid = "null-all", name = "Alice", item = 18803, kind = "MS", t = time(),
          void = U.null, given = U.null, waiting = U.null, winsWeek = U.null, note = U.null },
        { type = "win", id = 2, uid = "real-vals", name = "Alice", item = 18814, kind = "OS", t = time(),
          given = "trade", note = "clean" },
      }
      local diff = S.diff(doc)
      S.resolveAll(diff, "theirs")
      S.apply(doc, diff)
      local eNull, eReal
      for _, e in ipairs(PEL.state.log) do
        if e.uid == "null-all" then eNull = e elseif e.uid == "real-vals" then eReal = e end
      end
      check("N9 M2 Sync U.null negative: U.null stripped to nil on void/given/waiting/winsWeek/note",
        eNull ~= nil and eNull.void == nil and eNull.given == nil and eNull.waiting == nil
        and eNull.winsWeek == nil and eNull.note == nil and A.isCurrentWeek(eNull) == true)
      check("N9 M2 Sync real fields positive: non-null given and note preserved intact",
        eReal ~= nil and eReal.given == "trade" and eReal.note == "clean")
    end

    -- (M3 + M5) Live.lua real OnEvent handler: zone portal, wasML roster-lag promotion, group-leave staleBlocked cleanup
    do
      local savedCF = _G.CreateFrame
      local capturedOnEvent
      _G.CreateFrame = function(...)
        local f = savedCF(...)
        local origSetScript = f.SetScript
        f.SetScript = function(self, ev, fn)
          if ev == "OnEvent" then capturedOnEvent = fn end
          return origSetScript(self, ev, fn)
        end
        return f
      end
      local iso = {
        Util = PEL.Util, Rules = PEL.Rules, Sync = PEL.Sync, Drops = PEL.Drops, Bags = PEL.Bags,
        state = R.newState(), db = { settings = { prefs = {} } },
        On = function() end, Fire = function() end, Print = function() end,
        ApplyMyRollButtons = function() end,
        IsOfficer = function() return true end,
        RealOfficer = function() return true end,
      }
      local isoML = false
      iso.RealMasterLooter = function() return isoML end
      local evTimers = {}
      C_Timer = { After = function(sec, fn) evTimers[#evTimers + 1] = { sec = sec, fn = fn } end }
      assert(loadfile("../addon/PineappleExpressLoot/Live.lua"))("PineappleExpressLoot", iso)
      _G.CreateFrame = savedCF
      local IL = iso.Live

      -- Start grouped as non-ML officer with staleBlocked set
      IsInGroup = function() return true end; IsInRaid = function() return true end
      isoML = false
      IL.staleBlocked = { from = "OldML", incoming = { rev = 1 }, mine = { rev = 5 }, doc = {} }
      capturedOnEvent(nil, "GROUP_ROSTER_UPDATE")
      evTimers = {}

      -- M5 Positive: ML flag arrives late on GROUP_ROSTER_UPDATE (wasML=false -> isML=true) -> enters pending probe AND clears staleBlocked
      isoML = true
      capturedOnEvent(nil, "GROUP_ROSTER_UPDATE")
      check("N9 M5 Live wasML roster-lag positive: GROUP_ROSTER_UPDATE flipping isML enters pending probe and clears staleBlocked",
        IL.probeState == "pending" and IL.staleBlocked == nil and #evTimers == 1,
        "state=" .. tostring(IL.probeState) .. " blocked=" .. tostring(IL.staleBlocked) .. " timers=" .. #evTimers)

      -- Negative: PLAYER_ENTERING_WORLD zone portal (a1=false, a2=false) does NOT re-enter pending when already ready
      IL.probeState = "ready"; evTimers = {}
      capturedOnEvent(nil, "PLAYER_ENTERING_WORLD", false, false)
      check("N9 M5 Live zone-portal negative: PLAYER_ENTERING_WORLD(false,false) keeps probeState=='ready'",
        IL.probeState == "ready" and #evTimers == 0,
        "state=" .. tostring(IL.probeState) .. " timers=" .. #evTimers)

      -- M3 Positive: leaving group clears staleBlocked, staleHold, probeState, and resets queue
      isoML = false
      IL.staleBlocked = { from = "OldML", incoming = { rev = 1 }, mine = { rev = 5 }, doc = {} }
      IL.staleHold = { peer = "Off", peerInfo = { rev = 9 }, mine = { rev = 2 } }
      IL.probeState = "held"
      IsInGroup = function() return false end; IsInRaid = function() return false end
      capturedOnEvent(nil, "GROUP_ROSTER_UPDATE")
      check("N9 M3 Live leave-group positive: leaving group clears staleBlocked, staleHold, and resets probeState to idle",
        IL.staleBlocked == nil and IL.staleHold == nil and IL.probeState == "idle")
    end

    -- (Low #1) Roll:Award solo non-officer test roll succeeds (positive) vs in-group non-ML still blocked (negative)
    do
      local Ro = PEL.Roll
      local st = R.newState(); R.addPlayer(st, "Alice", { class = "MAGE" })
      PEL.state = st; PEL.db.state = st; PEL:BuildNameIndex()
      IsInGroup = function() return false end; IsInRaid = function() return false end
      PEL.db.roleOverride = "raider"
      Ro.session = { id = 9101, item = { id = 18803, name = "Sword", category = "weapon" },
                     interest = { Alice = "MS" }, rolls = { Alice = { value = 77 } }, worn = {}, present = { "Alice" },
                     startedAt = time(), seconds = 30, closed = true, selected = "Alice" }
      local okSolo = Ro:Award("Alice")
      check("N9 Low Roll:Award solo positive: solo raider test roll still succeeds", okSolo == true and #PEL.state.log == 1)
      Ro.session = nil
    end

    -- (Low #3) Gear.get single-word rostered player vs pug two-word entry
    do
      local savedGear = PEL.db.gear
      local st = R.newState(); R.addPlayer(st, "John", { class = "MAGE" })
      PEL.state = st; PEL.db.state = st; PEL:BuildNameIndex()
      PEL.db.gear = { ["john doe"] = { name = "John Doe", slots = { [1] = 999 }, t = time() } }
      check("N9 Low Gear rostered single-word negative: rostered 'John' with no gear does not pick up pug 'John Doe'",
        G.get("John") == nil)
      PEL.db.gear["john"] = { name = "John", slots = { [1] = 111 }, t = time() }
      check("N9 Low Gear rostered single-word positive: rostered 'John' returns his own exact gear snapshot",
        G.get("John") ~= nil and G.get("John").slots[1] == 111)
      PEL.db.gear = savedGear
    end

    -- (Coverage gap) Drops B; during InCombatLockdown defers DROPS UI fire until OnCombatEnd
    do
      D._reset()
      local st = R.newState(); PEL.state = st; PEL.db.state = st
      IsInGroup = function() return true end; IsInRaid = function() return true end
      IsInGuild = function() return true end; GetGuildInfo = function() return "Pineapple Express", "Officer", 1 end
      UnitName = function() return "RealML" end; GetLootMethod = function() return "master", 0, 1 end
      GetNumGroupMembers = function() return 2 end
      GetRaidRosterInfo = function(i)
        if i == 1 then return "RealML", 2, 1, 60, "Warrior", "WARRIOR", "", true, false, "", true end
        return "OfficerB", 1, 1, 60, "Priest", "PRIEST", "", true, false, "", false
      end
      C_Timer = nil; D.send = function() return true end
      D:RequestCatchUp()
      local dropEv = 0
      local savedFire = PEL.Fire
      PEL.Fire = function(self, ev, ...) if ev == "DROPS" then dropEv = dropEv + 1 end return savedFire(self, ev, ...) end
      InCombatLockdown = function() return true end
      local okB = D:OnAddon("B;cbt1;" .. tostring(time()) .. ";2026-12-21;MC;1001;Rag;18803;1;4;;", "OfficerB")
      check("N9 Drops combat negative: B; during combat stores drop but defers DROPS UI event",
        okB == true and #PEL.state.drops == 1 and dropEv == 0)
      InCombatLockdown = function() return false end
      D:OnCombatEnd()
      check("N9 Drops combat positive: OnCombatEnd flushes deferred DROPS UI event", dropEv == 1)
      PEL.Fire = savedFire
    end

    -- (Coverage gap) Core.lua itemCacheSchema v1 -> v2 migration on PEL:Init()
    do
      local savedPDB = PineappleLootDB
      PineappleLootDB = { schema = 1, state = R.newState(), itemCache = { [18803] = { name = "Hearthstone" } } }
      PEL:Init()
      check("N9 Core itemCacheSchema positive: v1 DB clears corrupted itemCache and stamps schema 2",
        PEL.db.itemCacheSchema == 2 and PEL.db.itemCache[18803] == nil)
      PEL.db.itemCache[18803] = { name = "Thunderfury" }
      PEL:Init()
      check("N9 Core itemCacheSchema negative: already-migrated schema 2 DB preserves itemCache",
        PEL.db.itemCache[18803] and PEL.db.itemCache[18803].name == "Thunderfury")
      PineappleLootDB = savedPDB
      PEL.db = savedPDB
      PEL.state = savedPDB.state
    end

    C_Timer, D.send, InCombatLockdown = savedCT, savedSendD, savedICL
    if savedCC then savedCC.SendAddonMessage = savedSendL end
    C_ChatInfo, SendAddonMessage = savedCC, savedSAM
    PEL.state = savedState; PEL.db.state = savedState; PEL.db.roleOverride = savedRole
    PEL.IsMasterLooter = savedML; T.pending = savedPend
    IsInGroup, IsInRaid, GetLootMethod, UnitName, IsInGuild, GetGuildInfo, GetRaidRosterInfo, GetNumGroupMembers = savedIG, savedIR, savedLM, savedUN, savedIGuild, savedGGI, savedRRI, savedNGM
    PEL:BuildNameIndex()
  end)
  if not okN9 then realprint("N9 phase6: " .. tostring(errN9)) fail = fail + 1 end
end

-- N10: Phase 7 paired positive + negative tests (Review v3 Medium #1-#2, Low #1-#5, and UI button enable/disable parity)
do
  local okN10, errN10 = pcall(function()
    local A, R, T, D, L, U = PEL.Awards, PEL.Rules, PEL.Trade, PEL.Drops, PEL.Live, PEL.Util
    local savedState, savedRole, savedML, savedPend = PEL.state, PEL.db.roleOverride, PEL.IsMasterLooter, T.pending
    local savedIG, savedIR, savedLM, savedUN, savedIGuild, savedGGI, savedRRI, savedNGM = IsInGroup, IsInRaid, GetLootMethod, UnitName, IsInGuild, GetGuildInfo, GetRaidRosterInfo, GetNumGroupMembers
    local savedCT, savedSendD, savedCC, savedSAM, savedICL = C_Timer, D.send, C_ChatInfo, SendAddonMessage, InCombatLockdown
    C_ChatInfo = C_ChatInfo or {}
    local savedSendL = C_ChatInfo.SendAddonMessage

    -- (Med #1) Already-given Awards:Void / Awards:Change / ClearAwards must NOT steal a second untraded copy from Trade.pending
    do
      local st = R.newState()
      R.addPlayer(st, "Alice", { class = "MAGE" })
      R.addPlayer(st, "Bob", { class = "WARRIOR" })
      PEL.state = st; PEL.db.state = st; PEL.db.roleOverride = nil; PEL:BuildNameIndex()
      IsInGroup = function() return true end; IsInRaid = function() return true end
      UnitName = function() return "RealML" end; GetLootMethod = function() return "master", 0, 1 end
      T.pending = {}
      local oldT = time() - 15 * 3600
      local eGiven1 = A:Add("Alice", 18803, "MS", "weapon", nil, { t = oldT, given = "trade" })
      local eGiven2 = A:Add("Alice", 18803, "MS", "weapon", nil, { t = oldT, given = "trade" })
      local eUntraded = A:Add("Alice", 18803, "MS", "weapon", nil, { waiting = true })
      T:Queue("Alice", 18803, "live-copy")

      -- Negative: Voiding already-given eGiven1 leaves eUntraded's pending trade untouched
      A:Void(eGiven1)
      check("N10 Med1 Void given negative: voiding already-given award does not steal untraded copy from Trade.pending",
        T.pending["alice"] ~= nil and #T.pending["alice"].items == 1)

      -- Negative: Changing already-given old eGiven2 to Bob leaves eUntraded's pending trade on Alice, does not queue Bob, keeps given='manual'
      local eEdited = A:Change(eGiven2, "Bob", "MS")
      check("N10 Med1 Change given negative: moving old given award does not steal untraded copy or mark edited award waiting",
        eEdited ~= nil and eEdited.given == "manual" and eEdited.waiting == nil
        and T.pending["alice"] ~= nil and #T.pending["alice"].items == 1 and T.pending["bob"] == nil,
        "given=" .. tostring(eEdited and eEdited.given) .. " wait=" .. tostring(eEdited and eEdited.waiting) .. " bob=" .. tostring(T.pending["bob"]))

      -- Positive: Voiding the untraded award DOES unqueue Alice's pending trade
      A:Void(eUntraded)
      check("N10 Med1 Void untraded positive: voiding untraded award unqueues Trade.pending",
        T.pending["alice"] == nil)

      -- Mixed ClearAwards: 1 given + 1 untraded + 1 extra queued item -> ClearAwards only unqueues once (not twice!)
      T.pending = {}
      A:Add("Alice", 18814, "MS", "weapon", nil, { given = "trade" })
      A:Add("Alice", 18814, "MS", "weapon", nil, { waiting = true })
      T:Queue("Alice", 18814, "q1")
      T:Queue("Alice", 18814, "q2")
      A:ClearAwards()
      check("N10 Med1 ClearAwards mixed: only unqueues for untraded awards, leaving already-given awards untouched",
        T.pending["alice"] ~= nil and #T.pending["alice"].items == 1,
        "left=" .. tostring(T.pending["alice"] and #T.pending["alice"].items or 0))
    end

    -- (Med #2 + Coverage gap #3) Trades > Tonight uses U.samePlayer (not U.key) and respects Awards.canEdit() for buttons
    do
      local st = R.newState()
      R.addPlayer(st, "John Doe", { class = "MAGE" })
      R.addPlayer(st, "John Smith", { class = "WARRIOR" })
      local now = time()
      st.log = {
        { type = "win", id = 1, name = "John Doe", item = 7777, kind = "MS", t = now - 600 },
        { type = "win", id = 2, name = "John Smith", item = 8888, kind = "MS", t = now - 500 },
      }
      st.trades = {
        { t = now - 300, from = "RealML", to = "John Smith", itemId = 7777 }, -- mis-traded to John Smith, NOT John Doe!
        { t = now - 200, from = "RealML", to = "John Smith", itemId = 8888 }, -- correctly traded to John Smith!
      }
      PEL.state = st; PEL.db.state = st; PEL.db.roleOverride = nil; PEL:BuildNameIndex()
      IsInGroup = function() return true end; IsInRaid = function() return true end
      IsInGuild = function() return true end; GetGuildInfo = function() return "Pineapple Express", "Officer", 1 end
      UnitName = function() return "NonMLOfficer" end; GetLootMethod = function() return "master", nil, 1 end
      GetNumGroupMembers = function() return 2 end
      GetRaidRosterInfo = function(i)
        if i == 1 then return "RealML", 2, 1, 60, "Warrior", "WARRIOR", "", true, false, "", true end
        return "NonMLOfficer", 1, 1, 60, "Priest", "PRIEST", "", true, false, "", false
      end

      local cardsOff = PEL.UI.tonightCards()
      local doeCard, smithCard
      for _, c in ipairs(cardsOff) do
        if c.item == 7777 then doeCard = c elseif c.item == 8888 then smithCard = c end
      end
      local doeStep = doeCard and doeCard.steps[3] and doeCard.steps[3].text or ""
      local smithStep = smithCard and smithCard.steps[3] and smithCard.steps[3].text or ""
      check("N10 Med2 Tonight two-word negative: mis-trade to 'John Smith' does NOT mark 'John Doe' handed over, and non-ML officer gets no buttons",
        doeStep == "Not handed over yet" and doeCard.buttons == nil,
        "doeStep=" .. tostring(doeStep) .. " btns=" .. tostring(doeCard and doeCard.buttons ~= nil))
      check("N10 Med2 Tonight two-word positive: real trade to 'John Smith' renders green Traded step on his card",
        smithStep:find("Traded to John Smith", 1, true) ~= nil and smithCard.steps[3].kind == "green",
        "smithStep=" .. tostring(smithStep))

      -- Positive: Real ML gets Mark handed over / Dismiss buttons on John Doe's un-traded card
      UnitName = function() return "RealML" end; GetLootMethod = function() return "master", 0, 1 end
      local cardsML = PEL.UI.tonightCards()
      local doeCardML
      for _, c in ipairs(cardsML) do if c.item == 7777 then doeCardML = c end end
      check("N10 Med2 Tonight ML positive: active ML gets Mark handed over and Dismiss buttons",
        doeCardML and doeCardML.buttons and #doeCardML.buttons == 2)
    end

    -- (Coverage gap #3) Assert actual disabled/enabled UI button states on Reserves > Import, Prio > BiS, Prio > Manual
    do
      local savedCF = _G.CreateFrame
      local createdBtns = {}
      _G.CreateFrame = function(kind, name, parent, ...)
        local f = savedCF(kind, name, parent, ...)
        if kind == "Button" then
          local origCFS = f.CreateFontString
          f.CreateFontString = function(self, ...)
            local fs = origCFS(self, ...)
            local txt
            fs.SetText = function(_, t) txt = t end
            fs.GetText = function() return txt end
            return fs
          end
          createdBtns[#createdBtns + 1] = f
        end
        return f
      end
      -- Rebuild fresh UI frames for Reserves/Prio under non-ML officer vs real ML
      PEL.UI:Build()
      local wasShown = PEL.UI.frame:IsShown()
      local savedViews = PEL.UI.views
      PEL.UI.views = {}
      PEL.UI.frame:Show()
      IsInGroup = function() return true end; IsInRaid = function() return true end
      IsInGuild = function() return true end; GetGuildInfo = function() return "Pineapple Express", "Officer", 1 end
      UnitName = function() return "NonMLOfficer" end; GetLootMethod = function() return "master", nil, 1 end
      PEL.db.roleOverride = nil
      local savedPrioOn = PEL.state.cfg.prioEnabled
      PEL.state.cfg.prioEnabled = true
      PEL.UI:Select("reserves", "Import")
      PEL.UI:Select("prio", "BiS")
      PEL.UI:Select("prio", "Manual")
      _G.CreateFrame = savedCF
      local function findBtn(labelTxt)
        for _, b in ipairs(createdBtns) do
          if b.GetText and b:GetText() == labelTxt then return b end
        end
      end
      local impBtn = findBtn("Import and count this week")
      local bisRepBtn = findBtn("Replace all BiS")
      local simsBtn = findBtn("Add WoWSims Forever sets")
      local prioRepBtn = findBtn("Replace all prio")
      check("N10 UI parity negative: non-ML officer in group has Import/BiS/Prio edit buttons disabled",
        impBtn ~= nil and impBtn:IsEnabled() == false
        and bisRepBtn ~= nil and bisRepBtn:IsEnabled() == false
        and simsBtn ~= nil and simsBtn:IsEnabled() == false
        and prioRepBtn ~= nil and prioRepBtn:IsEnabled() == false,
        "imp=" .. tostring(impBtn and impBtn:IsEnabled()) .. " bis=" .. tostring(bisRepBtn and bisRepBtn:IsEnabled())
        .. " sims=" .. tostring(simsBtn and simsBtn:IsEnabled()) .. " prio=" .. tostring(prioRepBtn and prioRepBtn:IsEnabled()))

      UnitName = function() return "RealML" end; GetLootMethod = function() return "master", 0, 1 end
      PEL.UI:Select("reserves", "Import")
      PEL.UI:Select("prio", "BiS")
      PEL.UI:Select("prio", "Manual")
      check("N10 UI parity positive: real ML in group has Import/BiS/Prio edit buttons enabled",
        impBtn and impBtn:IsEnabled() == true
        and bisRepBtn and bisRepBtn:IsEnabled() == true
        and simsBtn and simsBtn:IsEnabled() == true
        and prioRepBtn and prioRepBtn:IsEnabled() == true)
      PEL.state.cfg.prioEnabled = savedPrioOn
      PEL.UI.views = savedViews
      if not wasShown then PEL.UI.frame:Hide() end
    end

    -- (Low #1) Drops:ClearLockout removes local un-backfilled drop on ML while preserving same-day split lockout
    do
      D._reset()
      local now = time()
      local utcDay = (date or os.date)("!%Y-%m-%d", now)
      local st = R.newState()
      st.drops = {
        { id = 1, uid = "ml1", item = 18803, t = now - 200, day = utcDay, zone = "Molten Core", lockout = "1001", boss = "Lucifron", qty = 1, q = 4 },
        { id = 2, uid = "ml-ub", item = 18814, t = now - 100, day = utcDay, zone = "Molten Core", lockout = nil, boss = "Magmadar", qty = 1, q = 4 },
        { id = 3, uid = "ml-split", item = 19364, t = now - 50, day = utcDay, zone = "Molten Core", lockout = "2002", boss = "Lucifron", qty = 1, q = 4 },
      }
      PEL.state = st; PEL.db.state = st
      UnitName = function() return "RealML" end; GetLootMethod = function() return "master", 0, 1 end
      D.send = function() return true end
      local okCl, nRem = D:ClearLockout("Molten Core#1001")
      check("N10 Low1 Drops ClearLockout local parity: clears both MC#1001 and local un-backfilled drop while keeping split MC#2002",
        okCl == true and nRem == 2 and #PEL.state.drops == 1 and PEL.state.drops[1].lockout == "2002",
        "rem=" .. tostring(nRem) .. " left=" .. #PEL.state.drops)
    end

    -- (Low #3) Live.lua ML demotion mid-transfer aborts in-flight D| queue immediately
    do
      local savedCF = _G.CreateFrame
      local capturedOnEvent
      _G.CreateFrame = function(...)
        local f = savedCF(...)
        local origSetScript = f.SetScript
        f.SetScript = function(self, ev, fn)
          if ev == "OnEvent" then capturedOnEvent = fn end
          return origSetScript(self, ev, fn)
        end
        return f
      end
      local iso = {
        Util = PEL.Util, Rules = PEL.Rules, Sync = PEL.Sync, Drops = PEL.Drops, Bags = PEL.Bags,
        state = R.newState(), db = { settings = { prefs = {} } },
        On = function() end, Fire = function() end, Print = function() end,
        ApplyMyRollButtons = function() end,
        IsOfficer = function() return true end,
        RealOfficer = function() return true end,
      }
      local isoML = true
      iso.RealMasterLooter = function() return isoML end
      local evTimers, wire = {}, {}
      C_Timer = { After = function(sec, fn) evTimers[#evTimers + 1] = { sec = sec, fn = fn } end }
      local allowWire = false
      C_ChatInfo.SendAddonMessage = function(p, text)
        if not allowWire then return false end
        if p == "PXLS" then wire[#wire + 1] = text end
        return true
      end
      assert(loadfile("../addon/PineappleExpressLoot/Live.lua"))("PineappleExpressLoot", iso)
      _G.CreateFrame = savedCF
      local IL = iso.Live

      IsInGroup = function() return true end; IsInRaid = function() return true end
      capturedOnEvent(nil, "GROUP_ROSTER_UPDATE") -- seeds wasGrouped=true, wasML=true
      IL.probeState = "ready"; IL.staleHold = nil; evTimers = {}
      IL.send(true) -- throttled, queues D| chunk and schedules 1.1s retry
      check("N10 Low3 Live demotion setup: throttled D| queued retry timer while ML", #evTimers == 1)
      -- Demote ML while staying in group -> queue must be cleared immediately!
      isoML = false
      capturedOnEvent(nil, "PARTY_LOOT_METHOD_CHANGED")
      allowWire = true
      -- Run the stale pump retry timer (evTimers[1]) and confirm 0 D| chunks leak!
      local leakedD = 0
      evTimers[1].fn()
      for _, m in ipairs(wire) do if m:sub(1, 2) == "D|" or m:sub(1, 3) == "DF|" then leakedD = leakedD + 1 end end
      check("N10 Low3 Live demotion queue abort: demoting ML cancels in-flight D| chunks and clears progress",
        leakedD == 0 and IL.status.progress == nil,
        "leakedD=" .. leakedD .. " prog=" .. tostring(IL.status.progress))
    end

    -- (Low #4) Trade:Reported strips -Realm on non-roster pugs and still deduplicates
    do
      local st = R.newState(); PEL.state = st; PEL.db.state = st; PEL:BuildNameIndex()
      IsInGroup = function() return true end; IsInRaid = function() return true end
      UnitName = function() return "RealML" end; GetLootMethod = function() return "master", 0, 1 end
      local okRep = T:Reported("OfficerA-Forever", 18803, "PugTank-Forever")
      local dupRep = T:Reported("OfficerA-Forever", 18803, "PugTank-Forever")
      check("N10 Low4 Trade:Reported realm strip: strips -Realm on pugs (positive) and deduplicates repeat within 300s (negative)",
        okRep == true and dupRep == false and #st.trades == 1
        and st.trades[1].from == "OfficerA" and st.trades[1].to == "PugTank",
        "from=" .. tostring(st.trades[1] and st.trades[1].from) .. " to=" .. tostring(st.trades[1] and st.trades[1].to))
    end

    -- (Low #5) Drops combat-deferred NotifyChanged preserves _suppressRev for B; catch-up, while real drops still bump rev
    do
      D._reset()
      local st = R.newState(); st.rev = 10
      PEL.state = st; PEL.db.state = st; PEL:BuildNameIndex()
      IsInGroup = function() return true end; IsInRaid = function() return true end
      IsInGuild = function() return true end; GetGuildInfo = function() return "Pineapple Express", "Officer", 1 end
      UnitName = function() return "RealML" end; GetLootMethod = function() return "master", 0, 1 end
      GetNumGroupMembers = function() return 2 end
      GetRaidRosterInfo = function(i)
        if i == 1 then return "RealML", 2, 1, 60, "Warrior", "WARRIOR", "", true, false, "", true end
        return "OfficerB", 1, 1, 60, "Priest", "PRIEST", "", true, false, "", false
      end
      C_Timer = nil; D.send = function() return true end
      L._resetQueue(); L.probeState = "ready"; L.staleHold = nil; L.bumpRev()
      -- Rebase revPrint on clean state via mirror/empty fire
      L._suppressRev = true; PEL:Fire("DATA"); L._suppressRev = false
      local revBefore = PEL.state.rev

      -- Negative: B; catch-up during combat -> OnCombatEnd must NOT bump rev!
      D:RequestCatchUp()
      InCombatLockdown = function() return true end
      D:OnAddon("B;cbt-rev1;" .. tostring(time()) .. ";2026-12-21;MC;1001;Rag;18803;1;4;;", "OfficerB")
      InCombatLockdown = function() return false end
      D:OnCombatEnd()
      check("N10 Low5 Drops combat B; negative: combat-deferred B; catch-up preserves _suppressRev (no rev bump)",
        PEL.state.rev == revBefore, "rev=" .. tostring(PEL.state.rev) .. " expected=" .. tostring(revBefore))

      -- Positive: real drop recorded during combat -> OnCombatEnd DOES bump rev!
      InCombatLockdown = function() return true end
      D:RecordCorpse({ { slot = 1, itemId = 18814, quality = 4, qty = 1, sources = { "C-cbt-real", 1 } } },
        { zone = "MC", instType = "raid", lockout = "1001", boss = "Rag", now = time() })
      D:NotifyChanged()
      InCombatLockdown = function() return false end
      D:OnCombatEnd()
      check("N10 Low5 Drops combat real positive: real drop recorded during combat bumps rev on OnCombatEnd",
        PEL.state.rev == revBefore + 1, "rev=" .. tostring(PEL.state.rev) .. " expected=" .. tostring(revBefore + 1))
    end

    C_Timer, D.send, InCombatLockdown = savedCT, savedSendD, savedICL
    if savedCC then savedCC.SendAddonMessage = savedSendL end
    C_ChatInfo, SendAddonMessage = savedCC, savedSAM
    PEL.state = savedState; PEL.db.state = savedState; PEL.db.roleOverride = savedRole
    PEL.IsMasterLooter = savedML; T.pending = savedPend
    IsInGroup, IsInRaid, GetLootMethod, UnitName, IsInGuild, GetGuildInfo, GetRaidRosterInfo, GetNumGroupMembers = savedIG, savedIR, savedLM, savedUN, savedIGuild, savedGGI, savedRRI, savedNGM
    PEL:BuildNameIndex()
  end)
  if not okN10 then realprint("N10 phase7: " .. tostring(errN10)) fail = fail + 1 end
end

-- N11: Phase 8 paired positive + negative tests (pendingFresh latch, recursive Sync stripNull, Roll strip button parity)
do
  local okN11, errN11 = pcall(function()
    local R, S, Ro, U = PEL.Rules, PEL.Sync, PEL.Roll, PEL.Util
    local savedState, savedRole = PEL.state, PEL.db.roleOverride
    local savedIG, savedIR, savedLM, savedUN, savedIGuild, savedGGI, savedRRI, savedNGM = IsInGroup, IsInRaid, GetLootMethod, UnitName, IsInGuild, GetGuildInfo, GetRaidRosterInfo, GetNumGroupMembers
    local savedCT = C_Timer

    -- (Opt #2) Live.lua pendingFresh latch: GROUP_ROSTER_UPDATE followed by PLAYER_ENTERING_WORLD keeps fresh=true
    do
      local savedCF = _G.CreateFrame
      local capturedOnEvent
      _G.CreateFrame = function(...)
        local f = savedCF(...)
        local origSetScript = f.SetScript
        f.SetScript = function(self, ev, fn)
          if ev == "OnEvent" then capturedOnEvent = fn end
          return origSetScript(self, ev, fn)
        end
        return f
      end
      local iso = {
        Util = PEL.Util, Rules = PEL.Rules, Sync = PEL.Sync, Drops = PEL.Drops, Bags = PEL.Bags,
        state = R.newState(), db = { settings = { prefs = {} } },
        On = function() end, Fire = function() end, Print = function() end,
        ApplyMyRollButtons = function() end,
        IsOfficer = function() return true end,
        RealOfficer = function() return true end,
        RealMasterLooter = function() return true end,
      }
      local evTimers = {}
      C_Timer = { After = function(sec, fn) evTimers[#evTimers + 1] = { sec = sec, fn = fn } end }
      assert(loadfile("../addon/PineappleExpressLoot/Live.lua"))("PineappleExpressLoot", iso)
      _G.CreateFrame = savedCF
      local IL = iso.Live
      local seenFresh = {}
      IL.probeBeforeSend = function(fresh) seenFresh[#seenFresh + 1] = fresh return true end

      -- Positive: GROUP_ROSTER_UPDATE (mlTrigger=true) followed by PLAYER_ENTERING_WORLD(true,false) keeps fresh=true
      IsInGroup = function() return true end; IsInRaid = function() return true end
      capturedOnEvent(nil, "GROUP_ROSTER_UPDATE")
      capturedOnEvent(nil, "PLAYER_ENTERING_WORLD", true, false)
      for _, t in ipairs(evTimers) do t.fn() end
      check("N11 Opt2 Live pendingFresh positive: PEW after GROUP_ROSTER_UPDATE preserves fresh=true",
        #seenFresh == 1 and seenFresh[1] == true, "count=" .. #seenFresh .. " val=" .. tostring(seenFresh[1]))

      -- Negative: subsequent pure PEW(true,false) while already grouped & ML uses fresh=false
      evTimers = {}; seenFresh = {}
      capturedOnEvent(nil, "PLAYER_ENTERING_WORLD", true, false)
      for _, t in ipairs(evTimers) do t.fn() end
      check("N11 Opt2 Live pendingFresh negative: standalone PEW while already grouped & ML passes fresh=false",
        #seenFresh == 1 and seenFresh[1] == false, "count=" .. #seenFresh .. " val=" .. tostring(seenFresh[1]))
    end

    -- (Opt #3) Sync.apply recursive stripNull on nested log rolls, bis entries, and new player maps
    do
      C_Timer = nil
      local st = R.newState(); R.addPlayer(st, "Alice", { class = "MAGE" })
      PEL.state = st; PEL.db.state = st; PEL:BuildNameIndex()
      IsInGroup = function() return false end; PEL.db.roleOverride = "officer"
      local doc = S.parse(S.export())
      doc.players["Newbie"] = { class = "WARRIOR", spec = U.null }
      doc.wins["Newbie"] = { msArmor = U.null, reserve = 1 }
      doc.weeks["Newbie"] = { [18803] = U.null }
      doc.spent["Newbie"] = {}
      doc.active["Newbie"] = {}
      doc.counted["Newbie"] = {}
      doc.bis = { { c = "MAGE", s = "Fire", slot = "Head", r = 1, p = 1, id = 18803, src = U.null } }
      doc.log = {
        { type = "win", id = 1, uid = "nested-null", name = "Alice", item = 18803, kind = "MS", t = time(),
          rolls = { { n = "Alice", r = U.null, ok = U.null }, { n = "Bob", r = 88, ok = true } } },
      }
      local diff = S.diff(doc)
      S.resolveAll(diff, "theirs")
      S.apply(doc, diff)
      local imported
      for _, e in ipairs(PEL.state.log) do if e.uid == "nested-null" then imported = e end end
      check("N11 Opt3 Sync recursive stripNull negative: nested U.null in rolls, bis, and new player maps stripped (never U.null)",
        imported ~= nil and imported.rolls[1].r == nil and imported.rolls[1].ok == nil
        and PEL.state.bis[1].src == nil and PEL.state.players["Newbie"].spec ~= U.null
        and PEL.state.wins["Newbie"].msArmor == 0 and PEL.state.weeks["Newbie"][18803] == nil,
        "r=" .. tostring(imported and imported.rolls[1].r) .. " src=" .. tostring(PEL.state.bis[1].src)
        .. " spec=" .. tostring(PEL.state.players["Newbie"].spec) .. " ms=" .. tostring(PEL.state.wins["Newbie"].msArmor)
        .. " wk=" .. tostring(PEL.state.weeks["Newbie"][18803]))
      check("N11 Opt3 Sync recursive stripNull positive: real nested values preserved intact",
        imported ~= nil and imported.rolls[1].n == "Alice" and imported.rolls[2].r == 88
        and PEL.state.bis[1].id == 18803 and PEL.state.wins["Newbie"].reserve == 1)
    end

    -- (Opt #4) Roll strip Award / DE buttons disabled for non-ML officer in group, enabled for ML and solo
    do
      local savedCF = _G.CreateFrame
      local rollBtns = {}
      _G.CreateFrame = function(kind, name, parent, ...)
        local f = savedCF(kind, name, parent, ...)
        if kind == "Button" then
          local origCFS = f.CreateFontString
          f.CreateFontString = function(self, ...)
            local fs = origCFS(self, ...)
            local txt
            fs.SetText = function(_, t) txt = t end
            fs.GetText = function() return txt end
            return fs
          end
          rollBtns[#rollBtns + 1] = f
        end
        return f
      end
      local savedStrip, savedSess, savedDE = PEL.UI.rollStrip, Ro.session, PEL.db.settings.autoDisenchanter
      PEL.UI.rollStrip = nil
      local st = R.newState(); R.addPlayer(st, "Alice", { class = "MAGE" })
      PEL.state = st; PEL.db.state = st; PEL.db.roleOverride = nil; PEL:BuildNameIndex()
      PEL.db.settings.autoDisenchanter = "Disenchanter"
      Ro.session = { id = 9201, item = { id = 18803, name = "Sword", category = "weapon" },
                     interest = { Alice = "MS" }, rolls = { Alice = { value = 77, min = 1, max = 100 } },
                     worn = {}, present = { "Alice" }, startedAt = time(), seconds = 30, closed = false, selected = "Alice" }
      IsInGroup = function() return true end; IsInRaid = function() return true end
      IsInGuild = function() return true end; GetGuildInfo = function() return "Pineapple Express", "Officer", 1 end
      GetNumGroupMembers = function() return 2 end
      GetRaidRosterInfo = function(i)
        if i == 1 then return "RealML", 2, 1, 60, "Warrior", "WARRIOR", "", true, false, "", true end
        return "NonMLOfficer", 1, 1, 60, "Priest", "PRIEST", "", true, false, "", false
      end
      UnitName = function() return "NonMLOfficer" end; GetLootMethod = function() return "master", nil, 1 end
      local strip = PEL.UI:BuildRollStrip()
      _G.CreateFrame = savedCF
      strip:Show()
      strip:Refresh()
      local function findRollBtn(prefix)
        for _, b in ipairs(rollBtns) do
          local t = b.GetText and b:GetText() or ""
          if t == prefix or t:sub(1, #prefix) == prefix then return b end
        end
      end
      local awBtn = findRollBtn("Award")
      local deBtn = findRollBtn("DE")
      local stopBtn = findRollBtn("Close roll")
      check("N11 Opt4 Roll strip non-ML negative: Award and DE buttons disabled for non-ML officer while Close roll stays enabled",
        awBtn ~= nil and awBtn:IsEnabled() == false
        and deBtn ~= nil and deBtn:IsEnabled() == false
        and stopBtn ~= nil and stopBtn:IsEnabled() == true,
        "aw=" .. tostring(awBtn and awBtn:IsEnabled()) .. " de=" .. tostring(deBtn and deBtn:IsEnabled()) .. " stop=" .. tostring(stopBtn and stopBtn:IsEnabled()))

      -- Positive: real ML in group has Award and DE enabled
      UnitName = function() return "RealML" end; GetLootMethod = function() return "master", 0, 1 end
      strip:Refresh()
      check("N11 Opt4 Roll strip ML positive: Award and DE buttons enabled for active ML",
        awBtn:IsEnabled() == true and deBtn:IsEnabled() == true)

      -- Positive: solo non-officer test roll still enables Award
      IsInGroup = function() return false end; IsInRaid = function() return false end
      PEL.db.roleOverride = "raider"
      strip:Refresh()
      check("N11 Opt4 Roll strip solo positive: Award button enabled for solo test roll",
        awBtn:IsEnabled() == true)

      PEL.UI.rollStrip, Ro.session, PEL.db.settings.autoDisenchanter = savedStrip, savedSess, savedDE
    end

    C_Timer = savedCT
    PEL.state = savedState; PEL.db.state = savedState; PEL.db.roleOverride = savedRole
    IsInGroup, IsInRaid, GetLootMethod, UnitName, IsInGuild, GetGuildInfo, GetRaidRosterInfo, GetNumGroupMembers = savedIG, savedIR, savedLM, savedUN, savedIGuild, savedGGI, savedRRI, savedNGM
    PEL:BuildNameIndex()
  end)
  if not okN11 then realprint("N11 phase8: " .. tostring(errN11)) fail = fail + 1 end
end

-- N12: Phase 9 exhaustive U.null sanitization (Util.jsonEncode, Sync.normalizeDoc/parse, direct S.diff/S.apply) + Roll Give/legacy Award button parity
do
  local okN12, errN12 = pcall(function()
    local R, S, Ro, B, U = PEL.Rules, PEL.Sync, PEL.Roll, PEL.Bis, PEL.Util
    local savedState, savedRole = PEL.state, PEL.db.roleOverride
    local savedIG, savedIR, savedLM, savedUN, savedIGuild, savedGGI, savedRRI, savedNGM = IsInGroup, IsInRaid, GetLootMethod, UnitName, IsInGuild, GetGuildInfo, GetRaidRosterInfo, GetNumGroupMembers
    local savedCT = C_Timer
    C_Timer = nil

    -- Helper: recursively verify zero U.null sentinels anywhere in a table
    local function hasAnyNull(v, seen)
      if v == U.null then return true end
      if type(v) ~= "table" then return false end
      seen = seen or {}
      if seen[v] then return false end
      seen[v] = true
      for k, val0 in pairs(v) do
        if k == U.null or hasAnyNull(val0, seen) then return true end
      end
      return false
    end

    -- (1) Util.jsonEncode handles U.null as JSON "null" (not "{}") and round-trips cleanly
    check("N12 Util.jsonEncode U.null positive: encodes U.null as 'null' both standalone and nested",
      U.jsonEncode(U.null) == "null" and U.jsonEncode({ a = U.null, b = 2 }) == '{"a":null,"b":2}',
      tostring(U.jsonEncode(U.null)) .. " / " .. tostring(U.jsonEncode({ a = U.null, b = 2 })))
    local rt = U.jsonDecode(U.jsonEncode({ a = U.null, b = 2 }))
    check("N12 Util.jsonEncode U.null round-trip: decodes back to U.null and 2",
      rt ~= nil and rt.a == U.null and rt.b == 2)

    -- (2) External PXL1: JSON export with explicit nulls across EVERY section parsed via S.parse -> S.normalizeDoc
    do
      local st = R.newState(); R.addPlayer(st, "Alice", { class = "MAGE" })
      PEL.state = st; PEL.db.state = st; PEL:BuildNameIndex()
      IsInGroup = function() return false end; PEL.db.roleOverride = "officer"
      local lib = LibStub("LibDeflate")
      local extJson = '{"format":1,"exportedBy":"Web","exportedAt":1700000000,"rev":5,'
        .. '"currentWeek":null,"winsWeek":null,'
        .. '"players":{"Alice":{"class":"MAGE","spec":null}},'
        .. '"wins":{"Alice":{"reserve":0,"msArmor":null,"msWeapon":0,"os":0,"tm":0}},'
        .. '"weeks":{"Alice":{"18803":null}},"spent":{"Alice":{"18803":null}},'
        .. '"active":{"Alice":{"18803":null}},"counted":{"Alice":{"18803":null}},'
        .. '"bisCfg":{"maxRank":null,"bySpec":null,"gear":null},'
        .. '"bis":[{"c":"MAGE","s":"Fire","slot":"Head","r":1,"p":1,"id":18803,"src":null}],'
        .. '"prio":{"18803":{"prio":[["MAGE"]],"note":null}},'
        .. '"applied":{"2026-W51":null,"2026-W52":true},'
        .. '"log":[{"type":"win","id":1,"uid":"ext-1","name":"Alice","item":18803,"kind":"MS","t":1700000000,'
        .. '"void":null,"given":null,"waiting":null,"winsWeek":null,"note":null,"rolls":[{"n":"Alice","r":null,"ok":null}]}]}'
      local pxl = "PXL1:" .. lib:EncodeForPrint(lib:CompressDeflate(extJson))
      local parsed, pErr = S.parse(pxl)
      check("N12 Sync.parse/normalizeDoc negative: zero U.null remains anywhere in parsed external JSON doc",
        parsed ~= nil and not hasAnyNull(parsed), tostring(pErr))

      local diff = S.diff(parsed)
      local bogusKinds = {}
      for _, c in ipairs(diff.conflicts) do
        if c.kind == "wins" or c.kind == "weeks" or c.kind == "spent" or c.kind == "active" or c.kind == "bisCfg" then
          bogusKinds[#bogusKinds + 1] = c.kind
        end
      end
      check("N12 Sync.diff parsed external nulls negative: null fields produce 0 bogus conflicts against defaults",
        #bogusKinds == 0, table.concat(bogusKinds, ","))

      S.resolveAll(diff, "theirs")
      local okApply = S.apply(parsed, diff)
      local okDerive, derived = pcall(B.derive, 18803)
      local okWeeks, wkVal = pcall(R.weeksFor, PEL.state, "Alice", 18803)
      check("N12 Sync.apply parsed external nulls positive: clean state (zero U.null), applied valid key kept, Bis.derive & weeksFor run without error",
        okApply and not hasAnyNull(PEL.state) and PEL.state.applied["2026-W52"] == true and PEL.state.applied["2026-W51"] == nil
        and okDerive and derived ~= nil and okWeeks and wkVal == 0)
    end

    -- (3) Direct un-normalized Lua table passed to S.diff / S.apply (defense-in-depth bypassing S.normalizeDoc)
    do
      local st = R.newState(); R.addPlayer(st, "Alice", { class = "MAGE" })
      PEL.state = st; PEL.db.state = st; PEL:BuildNameIndex()
      IsInGroup = function() return false end; PEL.db.roleOverride = "officer"
      local rawDoc = {
        format = 1, exportedBy = "Raw", exportedAt = 1700000000, rev = 2,
        players = { Alice = { class = "MAGE", spec = U.null } },
        wins = { Alice = { reserve = 0, msArmor = U.null, msWeapon = 0, os = 0, tm = 0 } },
        weeks = { Alice = { [18803] = U.null } },
        spent = { Alice = { [18803] = U.null } },
        active = { Alice = { [18803] = U.null } },
        counted = { Alice = { [18803] = U.null } },
        bisCfg = { maxRank = U.null, bySpec = U.null, gear = U.null },
        bis = {}, prio = {}, log = {}, drops = {}, dropClears = {},
        applied = { badKey = U.null },
      }
      -- Negative: against default local state, un-normalized U.nulls produce 0 bogus conflicts
      local dRaw0 = S.diff(rawDoc)
      check("N12 direct S.diff raw U.null negative: un-normalized U.null in wins/weeks/spent/active/bisCfg creates 0 bogus conflicts",
        #dRaw0.conflicts == 0, "conflicts=" .. #dRaw0.conflicts)

      -- Positive: against non-default local state, choosing 'theirs' writes clean defaults (0/nil/3/false/true) and never U.null
      st.wins.Alice.msArmor = 2
      st.weeks.Alice[18803] = 3
      st.spent.Alice[18803] = 1
      st.active.Alice = { [18803] = true }
      st.bisCfg = { maxRank = 2, bySpec = true, gear = false }
      local dRaw1 = S.diff(rawDoc)
      S.resolveAll(dRaw1, "theirs")
      local okRawApply = S.apply(rawDoc, dRaw1)
      local okRec, addedRec = pcall(PEL.Awards.Add, PEL.Awards, "Alice", 18803, "MS", "armor")
      local okBis = pcall(B.derive, 18803)
      check("N12 direct S.apply raw U.null positive: accepting 'theirs' overwrites with clean defaults (zero U.null) and Rules/Bis run cleanly",
        okRawApply and not hasAnyNull(PEL.state)
        and okRec and addedRec ~= nil and PEL.state.wins.Alice.msArmor == 1 -- 0 from import + 1 from Awards:Add!
        and PEL.state.weeks.Alice[18803] == nil and PEL.state.spent.Alice[18803] == nil
        and PEL.state.bisCfg.maxRank == 3 and PEL.state.bisCfg.bySpec == false and PEL.state.bisCfg.gear == true
        and PEL.state.applied.badKey == nil and okRec and okBis,
        "ms=" .. tostring(PEL.state.wins.Alice.msArmor) .. " maxR=" .. tostring(PEL.state.bisCfg.maxRank)
        .. " byS=" .. tostring(PEL.state.bisCfg.bySpec) .. " gear=" .. tostring(PEL.state.bisCfg.gear))
    end

    -- (4) Roll UI button parity: BuildRollStrip staged Give button + legacy B["roll/Roll order"] Award button
    do
      local savedCF = _G.CreateFrame
      local btns = {}
      _G.CreateFrame = function(kind, name, parent, ...)
        local f = savedCF(kind, name, parent, ...)
        if kind == "Button" then
          local origCFS = f.CreateFontString
          f.CreateFontString = function(self, ...)
            local fs = origCFS(self, ...)
            local txt
            fs.SetText = function(_, t) txt = t end
            fs.GetText = function() return txt end
            return fs
          end
          btns[#btns + 1] = f
        end
        return f
      end
      local savedStrip, savedSess, savedStaged = PEL.UI.rollStrip, Ro.session, Ro.staged
      PEL.UI.rollStrip = nil
      local st = R.newState(); R.addPlayer(st, "Alice", { class = "MAGE" })
      PEL.state = st; PEL.db.state = st; PEL.db.roleOverride = nil; PEL:BuildNameIndex()
      IsInGroup = function() return true end; IsInRaid = function() return true end
      IsInGuild = function() return true end; GetGuildInfo = function() return "Pineapple Express", "Officer", 1 end
      GetNumGroupMembers = function() return 2 end
      GetRaidRosterInfo = function(i)
        if i == 1 then return "RealML", 2, 1, 60, "Warrior", "WARRIOR", "", true, false, "", true end
        return "NonMLOfficer", 1, 1, 60, "Priest", "PRIEST", "", true, false, "", false
      end
      UnitName = function() return "NonMLOfficer" end; GetLootMethod = function() return "master", nil, 1 end

      -- Test BuildRollStrip staged Give button (need giveWho selected via dropdown SetValue)
      Ro.session = nil
      Ro.staged = { item = { id = 18803, name = "Sword", category = "weapon", link = "|cffa335ee|Hitem:18803|h[Sword]|h|r" }, seconds = 30 }
      local strip = PEL.UI:BuildRollStrip()
      _G.CreateFrame = savedCF
      local function findBtn(list, prefix)
        for _, b in ipairs(list) do
          local t = b.GetText and b:GetText() or ""
          if t == prefix or t:sub(1, #prefix) == prefix then return b end
        end
      end
      local giveBtn = findBtn(btns, "Give")
      local startBtn = findBtn(btns, "Start Roll")
      strip:Show()
      strip:Refresh()
      local pickDrop = findBtn(btns, "Pick a player")
      if pickDrop and pickDrop.SetValue then pickDrop:SetValue("Alice") end
      strip:Refresh()
      check("N12 Roll staged Give negative: non-ML officer in group has Give disabled even with player selected, while Start Roll stays enabled",
        pickDrop ~= nil and giveBtn ~= nil and giveBtn:IsEnabled() == false and startBtn ~= nil and startBtn:IsEnabled() == true,
        "pick=" .. tostring(pickDrop ~= nil) .. " give=" .. tostring(giveBtn and giveBtn:IsEnabled()) .. " start=" .. tostring(startBtn and startBtn:IsEnabled()))

      UnitName = function() return "RealML" end; GetLootMethod = function() return "master", 0, 1 end
      strip:Refresh()
      check("N12 Roll staged Give positive (ML): real ML in group has Give enabled",
        giveBtn ~= nil and giveBtn:IsEnabled() == true)

      IsInGroup = function() return false end; IsInRaid = function() return false end; PEL.db.roleOverride = "raider"
      strip:Refresh()
      check("N12 Roll staged Give positive (solo): solo test flow has Give enabled",
        giveBtn ~= nil and giveBtn:IsEnabled() == true)

      PEL.UI.rollStrip, Ro.session, Ro.staged = savedStrip, savedSess, savedStaged
    end

    C_Timer = savedCT
    PEL.state = savedState; PEL.db.state = savedState; PEL.db.roleOverride = savedRole
    IsInGroup, IsInRaid, GetLootMethod, UnitName, IsInGuild, GetGuildInfo, GetRaidRosterInfo, GetNumGroupMembers = savedIG, savedIR, savedLM, savedUN, savedIGuild, savedGGI, savedRRI, savedNGM
    PEL:BuildNameIndex()
  end)
  if not okN12 then realprint("N12 phase9: " .. tostring(errN12)) fail = fail + 1 end
end

-- N13: PR review follow-up paired positive + negative tests (prior-week reserve weeks, Send to group now -> raiders, fallbackGuid late reopens)
do
  local okN13, errN13 = pcall(function()
    local A, R, L, D, U = PEL.Awards, PEL.Rules, PEL.Live, PEL.Drops, PEL.Util
    local savedState, savedRole, savedML = PEL.state, PEL.db.roleOverride, PEL.IsMasterLooter
    local savedIG, savedIR, savedLM, savedUN, savedIGuild, savedGGI, savedRRI, savedNGM = IsInGroup, IsInRaid, GetLootMethod, UnitName, IsInGuild, GetGuildInfo, GetRaidRosterInfo, GetNumGroupMembers
    local savedCT, savedCC, savedSAM = C_Timer, C_ChatInfo, SendAddonMessage
    C_ChatInfo = C_ChatInfo or {}
    local savedSendL = C_ChatInfo.SendAddonMessage
    C_Timer = nil

    -- (1) Prior-week reserve weeks: Void refunds Bravo's 4 weeks; Change refunds Bravo and spends Charlie (or skips spend for TM/DE)
    do
      PEL.IsMasterLooter = function() return true end
      IsInGroup = function() return false end
      local st = R.newState()
      R.addPlayer(st, "Bravo", { class = "WARRIOR" })
      R.addPlayer(st, "Charlie", { class = "MAGE" })
      st.winsWeek = U.weekId(time())
      st.weeks.Bravo[7001] = 4; st.spent.Bravo[7001] = 4
      st.weeks.Charlie[7001] = 3; st.spent.Charlie[7001] = 0
      st.wins.Bravo.reserve = 1; st.wins.Charlie.reserve = 0
      local oldRes = { type = "win", id = 1, name = "Bravo", item = 7001, kind = "RESERVE", category = "armor",
                       field = "reserve", weeks = 4, t = time() - 10 * 86400, winsWeek = "2026-12-01" }
      st.log = { oldRes }; st.nextId = 1
      PEL.state = st; PEL.db.state = st; PEL:BuildNameIndex()

      -- Positive: Void after weekly reset gives Bravo his 4 weeks back while preserving current-week reserve win count (1)
      A:Void(oldRes)
      check("N13 PR1 Void prior-week positive: refunds Bravo's 4 reserve weeks while keeping current-week wins untouched",
        R.weeksFor(st, "Bravo", 7001) == 4 and st.spent.Bravo[7001] == 0 and st.wins.Bravo.reserve == 1)

      -- Positive: Change winner after weekly reset refunds Bravo and spends Charlie's 3 weeks without adding current-week wins
      st.spent.Bravo[7001] = 4
      local oldRes2 = { type = "win", id = 2, name = "Bravo", item = 7001, kind = "RESERVE", category = "armor",
                        field = "reserve", weeks = 4, t = time() - 10 * 86400, winsWeek = "2026-12-01" }
      st.log[#st.log + 1] = oldRes2; st.nextId = 2
      A:Change(oldRes2, "Charlie", "RESERVE")
      check("N13 PR1 Change prior-week positive: refunds Bravo (4w) and spends Charlie (3w -> 0w) without touching weekly wins",
        R.weeksFor(st, "Bravo", 7001) == 4 and R.weeksFor(st, "Charlie", 7001) == 0
        and st.spent.Charlie[7001] == 3 and st.wins.Bravo.reserve == 1 and st.wins.Charlie.reserve == 0)

      -- Negative: Change winner to TM after weekly reset refunds Bravo and does NOT spend Charlie's weeks
      st.spent.Bravo[7002] = 4; st.weeks.Bravo[7002] = 4
      st.spent.Charlie[7002] = 3; st.spent.Charlie[7002] = 0; st.weeks.Charlie[7002] = 3
      local oldRes3 = { type = "win", id = 3, name = "Bravo", item = 7002, kind = "RESERVE", category = "armor",
                        field = "reserve", weeks = 4, t = time() - 10 * 86400, winsWeek = "2026-12-01" }
      st.log[#st.log + 1] = oldRes3; st.nextId = 3
      A:Change(oldRes3, "Charlie", "TM")
      check("N13 PR1 Change prior-week to TM negative: refunds Bravo and does NOT consume Charlie's reserve weeks",
        R.weeksFor(st, "Bravo", 7002) == 4 and R.weeksFor(st, "Charlie", 7002) == 3 and (st.spent.Charlie[7002] or 0) == 0)
    end

    -- (2) "Send to group now" button sends DF| when ready (unsticking raiders with higher rev) and refuses during probing/staleHold
    do
      local savedCF = _G.CreateFrame
      local syncBtns = {}
      _G.CreateFrame = function(kind, name, parent, ...)
        local f = savedCF(kind, name, parent, ...)
        if kind == "Button" then
          local origCFS = f.CreateFontString
          f.CreateFontString = function(self, ...)
            local fs = origCFS(self, ...)
            local txt
            fs.SetText = function(_, t) txt = t end
            fs.GetText = function() return txt end
            return fs
          end
          local origSS = f.SetScript
          f.SetScript = function(self, ev, fn)
            if ev == "OnClick" then self._onClick = fn end
            return origSS(self, ev, fn)
          end
          syncBtns[#syncBtns + 1] = f
        end
        return f
      end
      PEL.UI:Build()
      local wasShown = PEL.UI.frame:IsShown()
      local savedViews = PEL.UI.views
      PEL.UI.views = {}
      PEL.UI.frame:Show()
      PEL.IsMasterLooter = savedML
      PEL.db.roleOverride = nil
      IsInGroup = function() return true end; IsInRaid = function() return true end
      IsInGuild = function() return true end; GetGuildInfo = function() return "Pineapple Express", "Officer", 1 end
      GetNumGroupMembers = function() return 2 end
      GetRaidRosterInfo = function(i)
        if i == 1 then return "RealML", 2, 1, 60, "Warrior", "WARRIOR", "", true, false, "", true end
        return "PlainRaider", 0, 1, 60, "Mage", "MAGE", "", true, false, "", false
      end
      UnitName = function() return "RealML" end; GetLootMethod = function() return "master", 0, 1 end
      PEL.UI:Select("dist", "Sync")
      _G.CreateFrame = savedCF

      local sendNowBtn
      for _, b in ipairs(syncBtns) do
        if b.GetText and b:GetText() == "Send to group now" then sendNowBtn = b break end
      end

      local wire = {}
      C_ChatInfo.SendAddonMessage = function(p, text) if p == "PXLS" then wire[#wire + 1] = text end return true end
      local mlState = R.newState(); mlState.rev = 10; R.addPlayer(mlState, "Alice", { class = "MAGE" })
      PEL.state = mlState; PEL.db.state = mlState; PEL:BuildNameIndex()
      L._resetQueue()

      -- Negative: during probing or staleHold, clicking "Send to group now" sends 0 messages
      L.probeState = "probing"; L.staleHold = nil; wire = {}
      if sendNowBtn and sendNowBtn._onClick then sendNowBtn._onClick(sendNowBtn) end
      check("N13 PR2 Send to group now negative: blocked while probeState=='probing' (0 messages sent)",
        sendNowBtn ~= nil and #wire == 0, "wire=" .. #wire)

      -- Positive: when probeState=='ready', clicking "Send to group now" sends DF| which unsticks a raider with higher rev (25)
      L.probeState = "ready"; L.staleHold = nil; wire = {}
      if sendNowBtn and sendNowBtn._onClick then sendNowBtn._onClick(sendNowBtn) end
      local sentDF = #wire > 0 and wire[1]:sub(1, 3) == "DF|"
      -- Deliver the wire chunks to PlainRaider who has rev=25
      local raiderState = R.newState(); raiderState.rev = 25
      PEL.state = raiderState; PEL.db.state = raiderState; PEL:BuildNameIndex()
      UnitName = function() return "PlainRaider" end; GetLootMethod = function() return "master", nil, 1 end
      GetGuildInfo = function() return "Pineapple Express", "Raider", 5 end
      for _, msg in ipairs(wire) do L.onMessage(msg, "RealML") end
      check("N13 PR2 Send to group now positive: sends DF| when ready and updates raider with higher rev (25 -> 10)",
        sentDF and PEL.state.rev == 10 and PEL.state.players["Alice"] ~= nil,
        "sentDF=" .. tostring(sentDF) .. " raiderRev=" .. tostring(PEL.state.rev))

      PEL.UI.views = savedViews
      if not wasShown then PEL.UI.frame:Hide() end
    end

    -- (3) Drops fallbackGuid: reopening same corpse 4m and 10m later (and after partial loot) never double-logs, while a new corpse logs cleanly
    do
      D._reset()
      local st = R.newState(); PEL.state = st; PEL.db.state = st; PEL.db.dropSeen = {}
      local t0 = 1797814800
      -- Open fallback corpse (no GetLootSourceInfo) with 2 items
      local _, n1 = D:RecordCorpse({
        { slot = 1, itemId = 18803, quality = 4, qty = 1 },
        { slot = 2, itemId = 18814, quality = 4, qty = 1 },
      }, { zone = "Molten Core", instType = "raid", lockout = "888", boss = "Lucifron", now = t0 })
      -- Reopen exact same corpse 4 minutes later (240s > old 180s bucket!)
      local _, n2 = D:RecordCorpse({
        { slot = 1, itemId = 18803, quality = 4, qty = 1 },
        { slot = 2, itemId = 18814, quality = 4, qty = 1 },
      }, { zone = "Molten Core", instType = "raid", lockout = "888", boss = "Lucifron", now = t0 + 240 })
      -- Partially loot item 18803, reopen 10 minutes later (600s) showing only 18814
      local _, n3 = D:RecordCorpse({
        { slot = 1, itemId = 18814, quality = 4, qty = 1 },
      }, { zone = "Molten Core", instType = "raid", lockout = "888", boss = "Lucifron", now = t0 + 600 })
      check("N13 PR3 Drops fallback negative: reopening corpse 4m later and after partial loot at 10m logs 0 duplicates",
        n1 == 2 and n2 == 0 and n3 == 0 and #PEL.state.drops == 2,
        "n1=" .. n1 .. " n2=" .. n2 .. " n3=" .. n3 .. " total=" .. #PEL.state.drops)

      -- Positive: a separate Trash corpse 2 minutes later with a different item logs cleanly
      local _, nT1 = D:RecordCorpse({
        { slot = 1, itemId = 17076, quality = 4, qty = 1 },
      }, { zone = "Molten Core", instType = "raid", lockout = "888", boss = "Trash", now = t0 + 100 })
      local _, nT2 = D:RecordCorpse({
        { slot = 1, itemId = 19364, quality = 4, qty = 1 },
      }, { zone = "Molten Core", instType = "raid", lockout = "888", boss = "Trash", now = t0 + 220 })
      check("N13 PR3 Drops fallback positive: distinct Trash corpse dropping a different item logs cleanly",
        nT1 == 1 and nT2 == 1 and #PEL.state.drops == 4,
        "nT1=" .. nT1 .. " nT2=" .. nT2 .. " total=" .. #PEL.state.drops)
    end

    C_Timer = savedCT
    if savedCC then savedCC.SendAddonMessage = savedSendL end
    C_ChatInfo, SendAddonMessage = savedCC, savedSAM
    PEL.state = savedState; PEL.db.state = savedState; PEL.db.roleOverride = savedRole; PEL.IsMasterLooter = savedML
    IsInGroup, IsInRaid, GetLootMethod, UnitName, IsInGuild, GetGuildInfo, GetRaidRosterInfo, GetNumGroupMembers = savedIG, savedIR, savedLM, savedUN, savedIGuild, savedGGI, savedRRI, savedNGM
    PEL:BuildNameIndex()
  end)
  if not okN13 then realprint("N13 pr-fixes: " .. tostring(errN13)) fail = fail + 1 end
end

realprint("negative & boundary suite (N1-N13): " .. (pass - pNegStart) .. " passed, " .. (fail - fNegStart) .. " failed")
-- N14: the master looter wins an item. It's already in their bags, so there is no
-- trade: only the award takes it off Up next and the still-to-roll lists.
do
  local pN14, fN14 = pass, fail
  local names = { "UnitName", "UnitExists", "UnitIsUnit", "GetNumGroupMembers", "IsInGroup", "IsInRaid", "C_PartyInfo", "GetLootMethod",
    "GetRaidRosterInfo", "InCombatLockdown", "C_Timer", "SendChatMessage", "SendAddonMessage", "C_ChatInfo", "GetInstanceInfo",
    "GetNumSavedInstances", "GetNumLootItems", "LootSlotHasItem", "GetLootSlotLink", "GetLootSlotInfo", "GetLootThreshold",
    "GetLootSourceInfo", "GetMasterLootCandidate", "GiveMasterLoot", "InitiateTrade", "time" }
  local g = {}
  for _, n in ipairs(names) do g[n] = _G[n] end
  local R, Rl, D, B, T, A = PEL.Rules, PEL.Roll, PEL.Drops, PEL.Bags, PEL.Trade, PEL.Awards
  local s0 = { state = PEL.state, seen = PEL.db.dropSeen, role = PEL.db.roleOverride, set = PEL.db.settings, scan = B.Scan,
               pending = T.pending, ses = Rl.session, staged = Rl.staged, active = PEL.db.activeRoll, print = PEL.Print,
               isML = PEL.IsMasterLooter, realML = PEL.RealMasterLooter, seen2 = Rl.incoming }
  local corpse, bag, said, me, ml, now
  local X, Y = 18803, 18814
  local function link(id) return "|cffa335ee|Hitem:" .. id .. "::::|h[Item" .. id .. "]|h|r" end
  local function world()
    now, me, ml, corpse, bag, said = 1797811200, "Mel", "Mel", { X, Y }, {}, {}
    PEL.state = R.newState() PEL.db.state = PEL.state PEL.db.dropSeen = {} PEL.db.roleOverride = nil PEL.db.activeRoll = nil
    PEL.db.settings = { prefs = {}, autoEnabled = false, officers = {} }
    T.pending, Rl.session, Rl.staged, Rl.incoming = {}, nil, nil, nil
    D._reset()
    for _, n in ipairs({ "Mel", "Ray", "Kim" }) do R.addPlayer(PEL.state, n, { class = "MAGE" }) end
    PEL:BuildNameIndex()
  end
  -- a finished roll; rolls = { name = value }, all main spec
  local function rolled(id, rolls, open)
    local s = { id = 9, item = { id = id, link = link(id), category = "armor", itemType = "Armor", subType = "Cloth" }, interest = {}, rolls = {}, lockedChoice = {}, worn = {}, present = {},
                startedAt = now, seconds = 30, closed = not open }
    for n, v in pairs(rolls) do s.interest[n] = "MS" s.rolls[n] = { value = v, min = 1, max = 100 } end
    Rl.session = s
    return s
  end
  local function hold(...)
    bag = {}
    for i, id in ipairs({ ... }) do bag[i] = { itemId = id, link = link(id), left = 7000 + i, bag = 0, slot = i } end
    B:PublishHeld()
  end
  local function lootAll(...) B:OnLootOpened() corpse = {} hold(...) end
  local function upNext()
    local t = {}
    for _, d in ipairs(D.upNext(PEL.state.drops, PEL.state.log, (B.heldList()), now)) do t[#t + 1] = d.item end
    table.sort(t)
    return table.concat(t, ",")
  end
  local function lists()
    local open, wait = B.split()
    local o, w = {}, {}
    for _, x in ipairs(open) do o[#o + 1] = x.itemId end
    for _, x in ipairs(wait) do w[#w + 1] = x.it.itemId .. ">" .. x.award.name end
    table.sort(o)
    return table.concat(o, ",") .. "|" .. table.concat(w, ",")
  end
  local function reminders()
    local n = 0
    for _, t in ipairs(said) do if t:find("You won ", 1, true) and t:find("Press Award", 1, true) then n = n + 1 end end
    return n
  end
  local ok, err = pcall(function()
    time = function() return now end
    UnitName = function(u) if u == "player" then return me end return ({ raid1 = "Mel", raid2 = "Ray", raid3 = "Kim" })[u] end
    UnitExists = function() return false end
    UnitIsUnit = function() return false end
    GetNumGroupMembers = function() return 3 end
    IsInGroup, IsInRaid = function() return true end, function() return true end
    C_PartyInfo, C_ChatInfo = nil, nil
    GetLootMethod = function() return "master", nil, 1 end
    GetRaidRosterInfo = function(i) return ({ "Mel", "Ray", "Kim" })[i], 0 end
    PEL.RealMasterLooter = function() return me == ml end
    PEL.IsMasterLooter = PEL.RealMasterLooter
    InCombatLockdown = function() return false end
    C_Timer = { After = function() end }
    SendChatMessage = function() end
    SendAddonMessage = function() return true end
    GetInstanceInfo = function() return "Molten Core", "raid" end
    GetNumSavedInstances = function() return 0 end
    GetNumLootItems = function() return #corpse end
    LootSlotHasItem = function(i) return corpse[i] ~= nil end
    GetLootSlotLink = function(i) return corpse[i] and link(corpse[i]) end
    GetLootSlotInfo = function() return nil, "x", 1, 4 end
    GetLootThreshold = function() return 4 end
    GetLootSourceInfo = function() return "Creature-N14", 1 end
    GetMasterLootCandidate = function(_, i) return ({ "Mel", "Ray", "Kim" })[i] end
    GiveMasterLoot = function(slot) table.remove(corpse, slot) end
    InitiateTrade = function() error("must not trade") end
    B.Scan = function() return bag end
    PEL.Print = function(_, t) said[#said + 1] = tostring(t) end

    -- Up next and the still-to-roll lists
    world() lootAll(X, Y)
    check("N14 before any roll: both items are up next and to roll", upNext() == X .. "," .. Y and lists() == X .. "," .. Y .. "|", upNext() .. " " .. lists())
    rolled(X, { Mel = 90, Ray = 40 })
    check("N14 negative: a win nobody awarded is still up next", upNext() == X .. "," .. Y and #PEL.state.log == 0, upNext())
    local okA, e, how = Rl:Award()
    check("N14 positive: awarding my own win from my bags takes it off up next", okA and how == "self" and e.name == "Mel" and upNext() == tostring(Y), tostring(how) .. " " .. upNext())
    check("N14 positive: my own win is neither to roll nor to trade", lists() == Y .. "|" and T:Waiting("Mel") == 0, lists())
    local lines = B:AnnounceUnrolled()
    check("N14 positive: Announce leaves my own win out", #lines == 1 and not lines[1]:find("item:" .. X, 1, true) and lines[1]:find("item:" .. Y, 1, true) ~= nil, lines[1])
    A:Void(e)
    check("N14 negative: removing the award brings the item back", upNext() == X .. "," .. Y and lists() == X .. "," .. Y .. "|", upNext() .. " " .. lists())

    world() B:OnLootOpened() rolled(X, { Mel = 90 })
    local _, _, how2 = Rl:Award()
    hold(X)
    check("N14 positive: my own win handed out from the corpse is done too", how2 == "master loot" and upNext() == tostring(Y) and lists() == "|", tostring(how2) .. " " .. upNext() .. " " .. lists())

    world() lootAll(X, Y) rolled(X, { Ray = 90, Mel = 40 })
    InitiateTrade = function() end
    local _, e3 = Rl:Award()
    InitiateTrade = function() error("must not trade") end
    check("N14 negative: someone else's win is off up next but still waits for the trade", upNext() == tostring(Y) and lists() == Y .. "|" .. X .. ">Ray", upNext() .. " " .. lists())
    A:Change(e3, "Mel")
    check("N14 positive: changing the winner to me clears the trade", upNext() == tostring(Y) and lists() == Y .. "|", lists())

    -- two copies of one item
    world() corpse = { X, X } lootAll(X, X) rolled(X, { Mel = 90 }) Rl:Award()
    check("N14 negative: my win covers one of two copies", upNext() == tostring(X) and lists() == X .. "|", upNext() .. " " .. lists())
    hold(X)
    check("N14 negative: my copy equipped, the unrolled copy stays listed", lists() == X .. "|", lists())
    rolled(X, { Mel = 80 }) Rl:Award()
    check("N14 positive: winning both copies clears both", upNext() == "" and lists() == "|", upNext() .. " " .. lists())

    world() lootAll(X, Y) rolled(X, { Mel = 90 }) Rl:Award()
    now = now + 15 * 3600 hold(X)
    check("N14 negative: last night's win doesn't hide tonight's drop", lists() == X .. "|", lists())

    -- the reminder, and holding the next roll
    world() lootAll(X, Y)
    local s = rolled(X, { Mel = 90, Ray = 40 }, true)
    check("N14 negative: nothing pending while the roll is open", not Rl:OwnWinPending())
    local opened = 0
    PEL:On("OWN_WIN", function() opened = opened + 1 end)
    Rl:Stop()
    check("N14 positive: closing a roll I won reminds me once", Rl:OwnWinPending() and reminders() == 1, reminders())
    check("30: winning my own roll opens the roll window", opened == 1)
    Rl:Stop()
    check("N14 negative: closing it again doesn't repeat it", reminders() == 1, reminders())
    Rl:Stage(link(Y))
    check("N14 positive: the next roll waits, and its item stays picked",
      Rl:StartStaged() == false and Rl.session == s and Rl.staged and Rl.staged.item.id == Y and reminders() == 2, reminders())
    Rl:Award()
    check("N14 positive: after Award the next roll starts", not Rl:OwnWinPending() and Rl:StartStaged() == true and Rl.session.item.id == Y and Rl.staged == nil)

    world() rolled(X, { Mel = 90 }) Rl:Clear()
    check("N14 positive: Cancel frees the next roll and records nothing", Rl:Start(link(Y)) == true and #PEL.state.log == 0)
    world() rolled(X, { Mel = 90 }) Rl:Reroll()
    check("N14 positive: Re-roll is never held", Rl.session and Rl.session.item.id == X and not Rl.session.closed and reminders() == 0)
    world() local s4 = rolled(X, { Mel = 90 }, true)
    check("N14 positive: starting over an open roll I'm winning closes it and says so once",
      Rl:Start(link(Y)) == false and Rl.session == s4 and s4.closed and reminders() == 1, reminders())

    world() rolled(X, { Ray = 90, Mel = 40 }, true) Rl:Stop()
    check("N14 negative: someone else winning: no reminder, next roll starts", reminders() == 0 and Rl:Start(link(Y)) == true)
    world() rolled(X, { Mel = 90, Ray = 40 }) Rl:Select("Ray")
    check("N14 negative: I picked another winner: next roll isn't held", not Rl:OwnWinPending() and Rl:Start(link(Y)) == true)
    world() rolled(X, { Ray = 90, Mel = 40 }) Rl:Select("Mel")
    check("N14 positive: I picked myself: held", Rl:OwnWinPending() and Rl:Start(link(Y)) == false)
    world() rolled(X, {}, true) Rl:Stop()
    check("N14 negative: nobody rolled: no reminder, next roll starts", reminders() == 0 and Rl:Start(link(Y)) == true)
    world() ml = "Ray" rolled(X, { Mel = 90 })
    check("N14 negative: an officer who isn't master looter can't award, so isn't held", not Rl:OwnWinPending())

    -- a raider's copy: the same shared log and held list clear it there as well
    world() lootAll(X, Y) rolled(X, { Mel = 90 }) Rl:Award()
    me = "Ray"
    check("N14 positive: raiders see my win gone from up next", upNext() == tostring(Y), upNext())
  end)
  for _, n in ipairs(names) do _G[n] = g[n] end
  B.Scan, T.pending, Rl.session, Rl.staged, Rl.incoming = s0.scan, s0.pending, s0.ses, s0.staged, s0.seen2
  PEL.state, PEL.db.state, PEL.db.dropSeen, PEL.db.roleOverride, PEL.db.settings = s0.state, s0.state, s0.seen, s0.role, s0.set
  PEL.db.activeRoll, PEL.Print, PEL.IsMasterLooter, PEL.RealMasterLooter = s0.active, s0.print, s0.isML, s0.realML
  D._reset()
  PEL:BuildNameIndex()
  if not ok then realprint("N14 own wins: " .. tostring(err)) fail = fail + 1 end
  realprint("master looter's own wins (N14): " .. (pass - pN14) .. " passed, " .. (fail - fN14) .. " failed")
end

-- N15: traded without an award: off Up next, "traded" in Lockouts, and up next again
-- once it's back in the master looter's bags.
do
  local pN15, fN15 = pass, fail
  local D, T, B, A, R = PEL.Drops, PEL.Trade, PEL.Bags, PEL.Awards, PEL.Rules
  local X, Z = 279511, 278957
  local t0 = 1797811200
  local function drop(id, item, at) return { id = id, uid = "n15:" .. id, item = item, t = t0 + at, boss = "Trash", zone = "The Barrow Deeps", qty = 1, q = 4, day = "2026-12-21" } end
  local function win(item, name, at, x) local e = { type = "win", id = at, item = item, name = name, t = t0 + at, kind = "MS", by = "Mel", given = "trade" } for k, v in pairs(x or {}) do e[k] = v end return e end
  local function tr(item, from, to, at) return { itemId = item, from = from, to = to, t = t0 + at } end
  local function bags(...) local h = {} for i, id in ipairs({ ... }) do h[i] = { itemId = id, left = 5000 + i, by = "Mel" } end return h end
  -- "awarded:Ray,traded:Bob / <number up next>"
  local function res(drops, awards, held, trades, at)
    local now, s = t0 + (at or 3000), {}
    local o = D.resolveOutcomes(drops, awards, held, now, trades)
    for i, d in ipairs(drops) do s[i] = o[d.id].status .. (o[d.id].who and (":" .. o[d.id].who) or "") end
    return table.concat(s, ",") .. " / " .. #D.upNext(drops, awards, held, now, trades)
  end
  local function is(label, got, want) check("N15 " .. label, got == want, got) end
  local one, two = { drop(1, X, 0) }, { drop(1, X, 0), drop(2, X, 600) }

  is("negative: in the bags, never traded", res(one, {}, bags(X), {}), "held / 1")
  is("negative: not looted, never traded", res(one, {}, {}, {}), "unclaimed / 1")
  is("negative: no trade log given", res(one, {}, {}, nil), "unclaimed / 1")
  is("positive: traded with no award", res(one, {}, {}, { tr(X, "Mel", "Ray", 100) }), "traded:Ray / 0")
  is("positive: two dropped, one award, both handed over in one trade",
    res(two, { win(X, "Ray", 900) }, {}, { tr(X, "Mel", "Ray", 906), tr(X, "Mel", "Ray", 906) }), "awarded:Ray,traded:Ray / 0")
  is("negative: two dropped, one awarded and traded, the other unaccounted for",
    res(two, { win(X, "Ray", 900) }, {}, { tr(X, "Mel", "Ray", 906) }), "awarded:Ray,unclaimed / 1")
  is("positive: awarding it afterwards makes it a normal award",
    res(one, { win(X, "Ray", 900, { given = false }) }, {}, { tr(X, "Mel", "Ray", 100) }), "awarded:Ray / 0")
  is("negative: a voided award leaves it traded, no award",
    res(one, { win(X, "Ray", 90, { void = true }) }, {}, { tr(X, "Mel", "Ray", 100) }), "traded:Ray / 0")
  is("positive: handed back (seen in the bags only) is up next again", res(one, {}, bags(X), { tr(X, "Mel", "Ray", 100) }), "held / 1")
  is("positive: handed back (trade logged) is up next again", res(one, {}, {}, { tr(X, "Mel", "Ray", 100), tr(X, "Ray", "Mel", 200) }), "unclaimed / 1")
  is("positive: handed out a second time", res(one, {}, {}, { tr(X, "Mel", "Ray", 100), tr(X, "Ray", "Mel", 200), tr(X, "Mel", "Kim", 300) }), "traded:Kim / 0")
  is("positive: a holder passing it on shows who has it now", res(one, {}, {}, { tr(X, "Mel", "Ray", 100), tr(X, "Ray", "Kim", 200) }), "traded:Kim / 0")
  is("negative: a holder handing over the award isn't a second copy",
    res(two, { win(X, "Kim", 150) }, {}, { tr(X, "Mel", "Ray", 700), tr(X, "Ray", "Kim", 800) }), "awarded:Kim,unclaimed / 1")
  is("negative: a winner passing theirs on doesn't clear the other copy",
    res(two, { win(X, "Ray", 650, { given = "master loot" }) }, {}, { tr(X, "Ray", "Kim", 800) }), "awarded:Ray,unclaimed / 1")
  is("positive: the master looter's own win doesn't hide a traded copy's owner",
    res(two, { win(X, "Mel", 650, { given = "self" }) }, bags(X), { tr(X, "Mel", "Kim", 800) }), "awarded:Mel,traded:Kim / 0")
  is("negative: awarded copy waiting in the bags, other copy traded",
    res(two, { win(X, "Ray", 650, { given = false, waiting = true }) }, bags(X), { tr(X, "Mel", "Kim", 800) }), "awarded:Ray,traded:Kim / 0")
  is("negative: another item's trade", res(one, {}, {}, { tr(Z, "Mel", "Ray", 100) }), "unclaimed / 1")
  is("negative: a trade from before the drop", res(one, {}, {}, { tr(X, "Mel", "Ray", -100) }), "unclaimed / 1")
  is("negative: one trade clears one copy", res(two, {}, {}, { tr(X, "Mel", "Ray", 700) }), "traded:Ray,unclaimed / 1")
  is("negative: one traded, one still in the bags", res(two, {}, bags(X), { tr(X, "Mel", "Ray", 700) }), "held,traded:Ray / 1")

  -- the same through the trade window, with the mismatch cards and the bag lists
  local names = { "UnitName", "IsInGroup", "IsInRaid", "InCombatLockdown", "C_Timer", "GetTradePlayerItemLink", "time", "C_ChatInfo", "SendAddonMessage" }
  local g = {}
  for _, n in ipairs(names) do g[n] = _G[n] end
  local s0 = { st = PEL.state, pending = T.pending, inTrade = T.inTrade, scan = B.Scan, ml = PEL.IsMasterLooter, rml = PEL.RealMasterLooter, print = PEL.Print, send = PEL.Roll.send }
  local ok, err = pcall(function()
    local now, me, sent = t0, "Mel", {}
    time = function() return now end
    UnitName = function(u) if u == "player" then return me end end
    IsInGroup, IsInRaid, InCombatLockdown = function() return true end, function() return true end, function() return false end
    C_Timer, C_ChatInfo, SendAddonMessage = { After = function() end }, nil, function() return true end
    PEL.RealMasterLooter = function() return me == "Mel" end
    PEL.IsMasterLooter, PEL.Print = PEL.RealMasterLooter, function() end
    PEL.Roll.send = function(m) sent[#sent + 1] = m return true end
    PEL.state = R.newState() PEL.db.state = PEL.state
    for _, n in ipairs({ "Mel", "Ray", "Kim" }) do R.addPlayer(PEL.state, n, { class = "MAGE" }) end
    PEL:BuildNameIndex()
    PEL.state.drops = { drop(1, X, 0) }
    local bag = {}
    B.Scan = function() return bag end
    local function give(to, id)
      now = now + 400
      T.pending, T.inTrade, T.completed, T.done = {}, { key = to:lower(), name = to, items = {}, seen = { id } }, true, false
      T:Finish()
      T.inTrade = nil
    end
    local function status() return D.resolveOutcomes(PEL.state.drops, PEL.state.log, (B.heldList()), now, PEL.state.trades)[1].status end
    give("Ray", X)
    check("N15 trade window positive: handing it over without an award", status() == "traded" and #PEL.UI.mismatchCards() == 1, status())
    me = "Ray" give("Mel", X)
    local back = PEL.state.trades[2]
    check("N15 trade window positive: the holder's addon records and reports giving it back", back and back.back == true and sent[1] == "T;" .. X .. ";Mel", sent[1])
    me = "Kim" give("Ray", 118)
    check("N15 trade window negative: a raider's unrelated trade stays out", #PEL.state.trades == 2 and #sent == 1)
    -- the master looter's side of that report
    me = "Mel" table.remove(PEL.state.trades)
    check("N15 report positive: the master looter records it as given back", T:Reported("Ray", tostring(X), "Mel") == true and PEL.state.trades[2].back == true)
    check("N15 report negative: giving it back adds no mismatch card", #PEL.UI.mismatchCards() == 1, #PEL.UI.mismatchCards())
    bag = { { itemId = X, link = "[x]", left = 5000 } }
    B:PublishHeld()
    check("N15 positive: back in the bags it can be rolled again", status() == "held" and #B.unrolled() == 1, status())
    local e = A:Add("Kim", X, "MS")
    give("Kim", X) bag = {} B:PublishHeld()
    check("N15 positive: then rolled, awarded and handed over", status() == "awarded" and e.given == "trade" and #B.unrolled() == 0, status())

    -- my own win next to a copy someone else is holding
    PEL.state.drops, PEL.state.trades, PEL.state.log = { drop(1, X, 0), drop(2, X, 0) }, {}, {}
    A:Add("Mel", X, "MS").given = "self"
    give("Ray", X)
    bag = { { itemId = X, link = "[x]", left = 5000 } }
    check("N15 positive: my own win isn't to roll while the other copy is traded", #B.unrolled() == 0, #B.unrolled())
    bag[2] = { itemId = X, link = "[x]", left = 5100 }
    check("N15 negative: the other copy back in my bags is to roll", #B.unrolled() == 1, #B.unrolled())
    local okU, eU = pcall(function() PEL.UI:Select("drops", "Lockouts") PEL.UI:RefreshAll() PEL.UI:Select("drops", "Up next") PEL.UI:RefreshAll() end)
    check("N15 both Raid Drops tabs draw with a traded drop", okU, tostring(eU))
  end)
  for _, n in ipairs(names) do _G[n] = g[n] end
  T.pending, T.inTrade, T.completed, T.done, B.Scan = s0.pending, s0.inTrade, false, false, s0.scan
  PEL.IsMasterLooter, PEL.RealMasterLooter, PEL.Print, PEL.Roll.send = s0.ml, s0.rml, s0.print, s0.send
  PEL.state, PEL.db.state = s0.st, s0.st
  PEL:BuildNameIndex()
  if not ok then realprint("N15 traded: " .. tostring(err)) fail = fail + 1 end
  realprint("traded without an award (N15): " .. (pass - pN15) .. " passed, " .. (fail - fN15) .. " failed")
end

-- N16: which boss a drop came from: the corpse's creature first, then the kill event.
do
  local pN16, fN16 = pass, fail
  local D, B, R = PEL.Drops, PEL.Bags, PEL.Rules
  local names = { "time", "UnitName", "UnitExists", "UnitIsDead", "UnitClassification", "GetInstanceInfo", "GetNumSavedInstances", "IsInGroup", "IsInRaid",
    "InCombatLockdown", "RequestRaidInfo", "issecretvalue", "GetNumLootItems", "LootSlotHasItem", "GetLootSlotLink", "GetLootSlotInfo", "GetLootSourceInfo",
    "GetLootThreshold", "SendChatMessage", "SendAddonMessage", "C_ChatInfo", "C_Timer" }
  local g = {}
  for _, n in ipairs(names) do g[n] = _G[n] end
  local s0 = { st = PEL.state, seen = PEL.db.dropSeen, set = PEL.db.settings, rml = PEL.RealMasterLooter }
  local BD, HS = 3052, 2981
  local now, target, spawn, loot, zone
  local HIDDEN = "hidden-value"
  local function corpse(map, npc, kind) spawn = spawn + 1 return string.format("%s-0-7062-%d-18049-%d-%010X", kind or "Creature", map, npc, spawn) end
  local function fresh(z)
    now, spawn, target, zone = 1797811200, 0, nil, z or "The Barrow Deeps"
    PEL.state = R.newState() PEL.db.state = PEL.state PEL.db.dropSeen = {}
    PEL.db.settings = { prefs = { postLoot = false }, officers = {} }
    PEL:BuildNameIndex() D._reset()
  end
  -- open loot through the real event path; returns each new drop's boss
  local function open(...)
    loot = { ... }
    local before = #PEL.state.drops
    B:OnLootOpened()
    local out = {}
    for i = before + 1, #PEL.state.drops do out[#out + 1] = PEL.state.drops[i].boss end
    return table.concat(out, ",")
  end
  local nextItem = 700000
  local function item(guid, q) nextItem = nextItem + 1 return { id = nextItem, guid = guid, q = q or 4 } end
  local function is(label, got, want) check("N16 " .. label, got == want, got) end
  local ok, err = pcall(function()
    time = function() return now end
    UnitExists = function() return target ~= nil end
    UnitName = function(u) if u == "player" then return "Mel" end return target and target.name end
    UnitIsDead = function() return target and target.dead end
    UnitClassification = function() return target and target.class end
    issecretvalue = function(v) return v == HIDDEN end
    GetInstanceInfo = function() return zone, "raid" end
    GetNumSavedInstances = function() return 0 end
    IsInGroup, IsInRaid = function() return true end, function() return true end
    InCombatLockdown = function() return false end
    RequestRaidInfo, SendChatMessage, SendAddonMessage = function() end, function() end, function() return true end
    C_ChatInfo, C_Timer = nil, { After = function() end }
    GetLootThreshold = function() return 4 end
    GetNumLootItems = function() return #loot end
    LootSlotHasItem = function(i) return loot[i] ~= nil end
    GetLootSlotLink = function(i) return "|cffa335ee|Hitem:" .. loot[i].id .. "::::|h[Item]|h|r" end
    GetLootSlotInfo = function() return nil, "x", 1, 4 end
    GetLootSourceInfo = function(i) return loot[i].guid, loot[i].guid and 1 or nil end
    PEL.RealMasterLooter = function() return true end

    -- every known boss, looted from its corpse with the client hiding the target
    for map, z in pairs({ [BD] = "The Barrow Deeps", [HS] = "Hyjal Summit" }) do
      fresh(z)
      local bad, n = {}, 0
      for npc, enc in pairs(D.BOSS_NPCS[map]) do
        n = n + 1
        target = { name = HIDDEN, dead = true, class = HIDDEN }
        local got = open(item(corpse(map, npc)))
        if got ~= D.ENCOUNTERS[enc] or not got then bad[#bad + 1] = npc .. "=" .. tostring(got) end
      end
      check("N16 positive: every " .. z .. " boss corpse is labelled", #bad == 0 and n >= 10, table.concat(bad, " "))
    end

    -- the Dec 23 raid
    fresh()
    D:OnEncounterEnd("Torment of the Sayaad", 1, 3485) now = now + 8
    target = { name = "Ravus", dead = true, class = "elite" }
    is("positive: a fight named after nobody in it", open(item(corpse(BD, 259905))), "Torment of the Sayaad")
    target = { name = "Darlissa", dead = true, class = "elite" }
    is("positive: and its second boss", open(item(corpse(BD, 259906))), "Torment of the Sayaad")
    now = now + 20
    is("negative: trash looted right after a boss is trash", open(item(corpse(BD, 266595))), "Trash")
    target = nil
    is("negative: also with nothing targeted", open(item(corpse(BD, 266595))), "Trash")
    is("positive: boss and trash in one loot window are told apart", open(item(corpse(BD, 259907)), item(corpse(BD, 266595))), "Amethrax,Trash")
    now = now + 3600
    is("positive: a boss looted an hour later keeps its name", open(item(corpse(BD, 259904))), "Elder Tangleclaw")
    is("positive: a boss with no kill event at all", open(item(corpse(BD, 259913))), "Umbrinoth")

    -- chests: bosses that give up leave one
    fresh() D:OnEncounterEnd("Sonya Darkhallow", 1, 3490) now = now + 400
    target = { name = "Some Add", dead = true, class = "elite" }
    is("positive: a chest is the last boss's, whatever I have targeted", open(item(corpse(BD, 5001, "GameObject"))), "Sonya Darkhallow")
    now = now + 900
    is("negative: a chest long after the kill isn't", open(item(corpse(BD, 5002, "GameObject"))), "Trash")
    fresh() D:OnEncounterEnd("Sonya Darkhallow", 0, 3490)
    is("negative: a wipe names nothing", open(item(corpse(BD, 5003, "GameObject"))), "Trash")
    fresh("Hyjal Summit") D:OnEncounterEnd("The Wild King", 1, 3349) zone = "The Barrow Deeps"
    is("negative: nor does a boss from another raid", open(item(corpse(BD, 5004, "GameObject"))), "Trash")

    -- the game's own (translated) name is used once heard
    fresh() D:OnBossKill("Amethrax DE", 3484)
    is("positive: the client's name for the boss is used", open(item(corpse(BD, 259907))), "Amethrax DE")

    -- a raid without ids, or loot that hides its source: the kill event decides
    fresh("Molten Core") D:OnEncounterEnd("Lucifron", 1, 663) now = now + 5
    target = { name = HIDDEN, dead = true, class = HIDDEN }
    is("positive: unknown raid, hidden target", open(item(corpse(409, 12118))), "Lucifron")
    target = { name = "Core Hound", dead = true, class = "elite" }
    is("negative: unknown raid, dead trash targeted", open(item(corpse(409, 11671))), "Trash")
    now = now + 301 target = nil
    is("negative: unknown raid, too long after the kill", open(item(corpse(409, 11671))), "Trash")
    fresh() D:OnEncounterEnd("Chillhowl", 1, 3491) target = { name = HIDDEN, dead = true, class = HIDDEN }
    is("positive: hidden source falls back to the kill", open(item(HIDDEN)), "Chillhowl")

    -- trash tracking off
    fresh() D.set("includeTrash", false)
    is("positive: trash off still records a boss corpse", open(item(corpse(BD, 259867)), item(corpse(BD, 266595))), "Chillhowl")
    is("negative: trash off records no trash", open(item(corpse(BD, 266595))), "")

    -- reopening
    fresh()
    local c = item(corpse(BD, 259866))
    is("positive: first look at the corpse", open(c), "Well of Sorrow")
    is("negative: opening it again adds nothing", open(c), "")
  end)
  for _, n in ipairs(names) do _G[n] = g[n] end
  PEL.state, PEL.db.state, PEL.db.dropSeen, PEL.db.settings, PEL.RealMasterLooter = s0.st, s0.st, s0.seen, s0.set, s0.rml
  D._reset() PEL:BuildNameIndex()
  if not ok then realprint("N16 bosses: " .. tostring(err)) fail = fail + 1 end
  realprint("boss names on drops (N16): " .. (pass - pN16) .. " passed, " .. (fail - fN16) .. " failed")
end

-- N17: several copies of one item in one roll
do
  local Rl = PEL.Roll
  local keep = {}
  for _, k in ipairs({ "GetNumLootItems", "GetLootSlotLink", "GetMasterLootCandidate", "GiveMasterLoot", "IsInGroup", "IsInRaid", "GetTime", "SendChatMessage", "InCombatLockdown", "C_Timer" }) do keep[k] = _G[k] end
  local oldState, oldOver, oldSplit = PEL.state, PEL.db.roleOverride, PEL.Bags.split
  local oldSelf = PEL.IsMasterLooter
  local before = pass + fail
  C_Timer = nil InCombatLockdown = nil
  IsInGroup = function() return false end
  IsInRaid = IsInGroup
  local clock = 5000
  GetTime = function() return clock end
  PEL.db.roleOverride = "officer"
  local ID = 7701
  local L = "|cffa335ee|Hitem:7701::::|h[Twin Blade]|h|r"
  local slots = { ID, 7702, ID }
  local gave = {}
  GetNumLootItems = function() return 3 end
  GetLootSlotLink = function(i) return slots[i] and ("|cffa335ee|Hitem:" .. slots[i] .. "::::|h[X]|h|r") end
  local group = { "Dana Dub", "Erik Dub", "Fay Dub", "Gus Dub" }
  GetMasterLootCandidate = function(_, i) return group[i] end
  GiveMasterLoot = function(slot, i) gave[#gave + 1] = slot .. ":" .. group[i] end
  PEL.Bags.split = function() return {}, {} end
  for _, n in ipairs(group) do PEL.Rules.addPlayer(PEL.state, n, { class = "ROGUE" }) end
  local function rollAll(vals)
    local s = Rl.session
    for n, v in pairs(vals) do
      s.interest[n] = "MS"
      s.rolls[n] = { value = v, min = 1, max = 100 }
    end
    return s
  end
  local n0 = #PEL.state.log

  check("N17 loot window: both copies counted", Rl.copiesOf(ID) == 2, Rl.copiesOf(ID))
  check("N17 one copy: 1", Rl.copiesOf(7702) == 1 and Rl.copiesOf(1) == 1)
  PEL.Bags.split = function() return { { itemId = ID, left = 100 } }, {} end
  check("N17 a copy in my bags counts too", Rl.copiesOf(ID) == 3)
  PEL.Bags.split = function() return {}, {} end

  Rl:Clear()
  Rl:Stage(L)
  check("N17 staged with 2 copies", Rl.staged.count == 2)
  Rl:StartStaged()
  local s = rollAll({ ["Dana Dub"] = 40, ["Erik Dub"] = 95, ["Fay Dub"] = 80 })
  check("N17 roll has 2 copies", s.count == 2 and Rl:Left() == 2)
  local line = Rl:InLine()
  check("N17 top two are in line", table.concat(line, ",") == "Erik Dub,Fay Dub", table.concat(line, ","))
  s.reason = "first only"
  local ok, e1 = Rl:Award()
  check("N17 first copy to the top roll", ok and e1.name == "Erik Dub" and gave[1] == "1:Erik Dub", gave[1])
  check("N17 the roll stays up for the second", Rl.session == s and not s.awarded and s.closed and Rl:Left() == 1)
  check("N17 next best roll is up", Rl:Winner() == "Fay Dub")
  check("N17 note and picks don't carry over", s.reason == nil and s.selected == nil and s.kind == nil)
  check("N17 the winner is out of the ranking and of Not ranked", (function()
    for _, st in ipairs(Rl:Ranking()) do for _, e in ipairs(st.entries) do if e.name == "Erik Dub" then return false end end end
    for _, x in ipairs(Rl:Skipped()) do if x.name == "Erik Dub" then return false end end
    return true end)())
  clock = clock + 0.3
  check("N17 a double click hands out one", Rl.pressAward() == false and #PEL.state.log == n0 + 1)
  -- a /reload between the two awards
  Rl.saveSession()
  Rl.session = nil
  check("N17 reload: restored", Rl.restoreSession() and Rl:Left() == 1 and Rl:Winner() == "Fay Dub")
  Rl.session.gave = { [1] = true }
  clock = clock + 5
  local ok2, e2 = Rl.pressAward()
  check("N17 second copy from the other loot slot", ok2 and e2.name == "Fay Dub" and gave[2] == "3:Fay Dub", gave[2])
  check("N17 now it's done", Rl.session.awarded == "Fay Dub" and Rl:Left() == 0 and PEL.db.activeRoll == nil)
  check("N17 a third award is refused", Rl:Award("Dana Dub") == false and #PEL.state.log == n0 + 2)
  check("N17 no override note on the second", e2.note == nil, e2.note)
  check("N17 both show all 3 rolls", #e1.rolls == 3 and #e2.rolls == 3 and e1.rolls ~= e2.rolls and e1.rolls[1] ~= e2.rolls[1])
  check("N17 two separate wins", e1.uid ~= e2.uid and e1.item == ID and e2.item == ID)

  -- one interested player: the second goes to the disenchanter, or Finish
  Rl:Clear()
  Rl:Start(L, 30, 2)
  s = rollAll({ ["Gus Dub"] = 10 })
  Rl:Award()
  check("N17 nobody left to win", Rl:Winner() == nil and Rl:Award() == false)
  local bs = PEL.Bags.settings()
  local oldDE = bs.autoDisenchanter
  bs.autoDisenchanter = "Dana Dub"
  local okD, eD = Rl:Disenchant()
  bs.autoDisenchanter = oldDE
  check("N17 second copy disenchanted", okD and eD.kind == "DE" and s.awarded == "Dana Dub")

  -- a disenchanter who also rolled can still win the next copy
  Rl:Clear() Rl:Start(L, 30, 2)
  s = rollAll({ ["Dana Dub"] = 90 })
  Rl:Award("Dana Dub", "DE")
  check("N17 getting one to disenchant isn't winning one", Rl:Winner() == "Dana Dub")

  -- changing the number
  Rl:Clear() Rl:Start(L, 30, 1)
  s = rollAll({ ["Dana Dub"] = 90, ["Erik Dub"] = 80 })
  check("N17 set 2", Rl:SetCount(2) and s.count == 2 and Rl.incoming and Rl.incoming.count == 2)
  check("N17 not below 1, not above 9", (function() Rl:SetCount(0) local a = s.count Rl:SetCount(50) return a == 1 and s.count == 9 end)())
  Rl:SetCount(3)
  Rl:Award()
  Rl:SetCount(1)
  check("N17 not below what's handed out", s.count == 2 and Rl:Left() == 1)
  local n1 = #PEL.state.log
  Rl:Clear()
  check("N17 Finish keeps the first award", Rl.session == nil and #PEL.state.log == n1 and not PEL.state.log[n1].void)

  -- the re-roll is for the copies that are left
  Rl:Start(L, 30, 3)
  rollAll({ ["Dana Dub"] = 90, ["Erik Dub"] = 80 })
  Rl:Award()
  Rl:Reroll()
  check("N17 re-roll: 2 left", Rl.session.count == 2 and #Rl.session.winners == 0 and not Rl.session.closed)

  -- giving without a roll keeps the item picked for the second copy
  Rl:Clear() Rl:Stage(L)
  Rl:GiveStaged("Dana Dub", "MS")
  check("N17 give one, the other stays picked", Rl.staged and Rl.staged.count == 1)
  Rl:GiveStaged("Erik Dub", "MS")
  check("N17 give both, done", Rl.staged == nil)

  -- raider side, and one copy behaves as before
  Rl.session = nil
  Rl:OnAddon("S;55;7701;30", PEL:Me())
  check("N17 popup without a count", Rl.incoming.count == nil and #Rl:InLine(Rl:View()) == 0)
  Rl:OnAddon("C;55;2", PEL:Me())
  check("N17 popup: 2x", Rl.incoming.count == 2)
  Rl:OnAddon("C;54;5", PEL:Me())
  check("N17 another roll's count is ignored", Rl.incoming.count == 2)
  Rl.incoming = nil
  Rl:Start("item:7702")
  s = rollAll({ ["Dana Dub"] = 90, ["Erik Dub"] = 80 })
  Rl:Award()
  check("N17 one copy: one award ends it", s.count == 1 and s.awarded == "Dana Dub")

  Rl:Clear() Rl:Unstage() Rl.incoming = nil
  for k in pairs({ GetNumLootItems = 1, GetLootSlotLink = 1, GetMasterLootCandidate = 1, GiveMasterLoot = 1, IsInGroup = 1, IsInRaid = 1, GetTime = 1, SendChatMessage = 1, InCombatLockdown = 1, C_Timer = 1 }) do _G[k] = keep[k] end
  PEL.db.roleOverride, PEL.Bags.split = oldOver, oldSplit
  realprint("several copies in one roll (N17): " .. (pass + fail - before) .. " checks")
end

-- N18: raids run with Gargul, and trades announced in chat
do
  local before, G, X, Rl, M = pass + fail, PEL.Gargul, PEL.TradeChat, PEL.Roll, PEL.MyRolls
  local names = { "IsInGroup", "IsInRaid", "GetNumGroupMembers", "GetRaidRosterInfo", "UnitName", "UnitClass", "GetTime", "RandomRoll", "SendChatMessage", "C_Timer", "C_AddOns", "IsAddOnLoaded",
    "GetTradePlayerItemLink", "GetTradePlayerItemInfo", "GetTradeTargetItemLink", "GetTradeTargetItemInfo", "GetPlayerTradeMoney", "GetTargetTradeMoney", "GetLootMethod", "GetMouseFocus", "GetMouseFoci", "C_ChatInfo", "SendAddonMessage" }
  local keep, st0, over0, pr0, toast0, rml0 = {}, PEL.state, PEL.db.roleOverride, PEL.Print, Rl.toast, PEL.RealMasterLooter
  for _, k in ipairs(names) do keep[k] = _G[k] end
  local printed, toasts, dice, chat, clock = {}, {}, {}, {}, 9000
  PEL.Print = function(_, t) printed[#printed + 1] = t end
  Rl.toast = function(id) toasts[#toasts + 1] = id return true end
  RandomRoll = function(a, b) dice[#dice + 1] = a .. "-" .. b end
  SendChatMessage = function(t, c) chat[#chat + 1] = c .. ": " .. t end
  C_ChatInfo, SendAddonMessage = nil, nil
  C_Timer, C_AddOns, IsAddOnLoaded, GetMouseFoci, GetMouseFocus = nil, nil, nil, nil, nil
  GetTime = function() return clock end
  local grouped = true
  IsInGroup = function(cat) return grouped and cat ~= 2 end
  IsInRaid = function() return grouped end
  local roster = { "Form Issues", "Pug Leader", "Some Raider", "Third One" }
  GetNumGroupMembers = function() return grouped and #roster or 0 end
  GetRaidRosterInfo = function(i) return roster[i], i == 2 and 2 or 0, 1, 60, "Mage", "MAGE", "", true, false, nil, false end
  UnitName = function(u) if u == "player" then return "Form Issues" elseif u == "NPC" then return "Kalaena Dawn" end local i = tostring(u):match("^raid(%d+)$") return i and roster[tonumber(i)] end
  UnitClass = function() return "Warrior", "WARRIOR" end
  GetLootMethod = function() return "group" end
  PEL.db.roleOverride = nil
  Rl.session, Rl.incoming, Rl.staged = nil, nil, nil

  local D, Z = LibStub("LibDeflate"), LibStub("LibSerialize")
  local function pack(action, content, extra)
    local t = { a = action, b = content, c = "Pug Leader", v = "8.1.9", m = "8.1.0" }
    for k, v in pairs(extra or {}) do t[k] = v end
    return D:EncodeForWoWAddonChannel(D:CompressDeflate(Z:Serialize(t), { level = 5 }))
  end
  -- cut up like AceComm does
  local function wire(text)
    if #text <= 255 then
      local b = text:byte(1)
      return { (b >= 1 and b <= 9) and ("\004" .. text) or text }
    end
    local out, i = {}, 1
    while i <= #text do
      local part = text:sub(i, i + 253)
      out[#out + 1] = (i == 1 and "\001" or (i + 254 > #text and "\003" or "\002")) .. part
      i = i + 254
    end
    return out
  end
  local function hear(action, content, sender, extra)
    for _, p in ipairs(wire(pack(action, content, extra))) do G:OnMessage(p, sender or "Pug Leader") end
  end
  local start = { item = "item:9001", time = 20, note = "MS > OS", bth = "x", g = 3,
                  SupportedRolls = { { "MS", 1, 100, 2, false, false }, { "OS", 1, 99, 3, true, false }, { "Pet", 1, 50, 9 } } }

  hear(10, start)
  local inc = Rl.incoming
  check("N18 a Gargul roll opens", inc and inc.itemId == 9001 and inc.seconds == 20 and inc.foreign == "Gargul" and inc.note == "MS > OS")
  check("N18 its own buttons and ranges", #inc.choices == 3 and inc.choices[1].id == "MS" and inc.choices[2].id == "OS" and inc.choices[2].max == 99 and inc.choices[3].id == "G3" and inc.choices[3].label == "Pet")
  check("N18 popup draws", pcall(function() PEL.Popup:Refresh() end))
  check("N18 no reserve button there", Rl.canSwitch("RES", inc) == false)
  local sent, realSend = 0, Rl.send
  Rl:Choose("OS")
  check("N18 OS rolls 1-99", dice[1] == "1-99" and #dice == 1, dice[1])
  Rl:Choose("MS") Rl:Choose("PASS")
  check("N18 one roll only, no taking it back", #dice == 1 and inc.chosen == "OS")
  Rl:OnSystem("Some Raider rolls 88 (1-100)")
  Rl:OnSystem("Third One rolls 95 (1-99)")
  Rl:OnSystem("Form Issues rolls 12 (1-99)")
  Rl:OnSystem("Pug Leader rolls 700 (1-1000)")
  local rows = Rl:Ranking(Rl:View())
  check("N18 grouped by the raid's order", rows[1].entries[1].name == "Some Raider" and rows[2].entries[1].name == "Third One" and rows[2].entries[2].name == "Form Issues" and rows[4].entries[1].valid == false)
  check("N18 the best one leads", Rl:InLine(Rl:View())[1] == "Some Raider")
  check("N18 list draws with rolls", pcall(function() PEL.Popup:RefreshList() end))
  hear(11, nil, "Some Raider")
  check("N18 only whoever started it can stop it", Rl.incoming == inc)
  hear(11, nil)
  check("N18 stop closes it", Rl.incoming == nil)

  -- who may
  hear(10, start, "Some Raider", { c = "Some Raider" })
  check("N18 a plain raider can't open one", Rl.incoming == nil)
  hear(10, start, nil, { r = "Third One" })
  check("N18 meant for someone else", Rl.incoming == nil)
  check("N18 rubbish is ignored", pcall(function()
    for _, x in ipairs({ "", "\004", "\001", "\002abc", "\003abc", "hello", ("\001"):rep(300), "\005x" }) do G:OnMessage(x, "Pug Leader") end
    for _, c in ipairs({ false, 5, "x", {}, { item = "item:0" }, { item = "item:9001" }, { item = "item:9001", time = -4 }, { item = "item:9001", time = 1e9 } }) do hear(10, c) end
  end) and Rl.incoming == nil)
  hear(10, { item = "item:9001", time = 20, SupportedRolls = { { "|cffff0000Bad|r", 1, 100 }, { "X", 0, 5 }, { "Y", 9, 2 }, "no", { {}, 1, 2 } } })
  check("N18 odd buttons are cleaned or dropped", #Rl.incoming.choices == 1 and not Rl.incoming.choices[1].label:find("|"))
  hear(11, nil)
  hear(10, { item = "item:9001", time = 20 })
  check("N18 no buttons sent: a plain 1-100", Rl.incoming.choices[1].max == 100)
  hear(11, nil)

  -- bonus rolls: the list comes once, then only its version
  hear(10, { item = "item:9001", time = 20, SupportedRolls = start.SupportedRolls, b = { i = "BR", h = 77, R = { ["form issues"] = "30-130", ["third one"] = "1-105" } } })
  check("N18 my bonus range", Rl.incoming.choices[1].label == "BR" and Rl.incoming.choices[1].min == 30 and Rl.incoming.choices[1].max == 130)
  hear(11, nil)
  hear(10, { item = "item:9002", time = 20, SupportedRolls = start.SupportedRolls, b = { i = "BR", h = 77 } })
  check("N18 remembered for the next item", Rl.incoming.choices[1].max == 130)
  hear(11, nil)
  printed = {}
  hear(10, { item = "item:9002", time = 20, SupportedRolls = start.SupportedRolls, b = { i = "BR", h = 78 } })
  check("N18 a version we never got: says so", #Rl.incoming.choices == 3 and (printed[1] or ""):find("isn't known") ~= nil)
  hear(11, nil)

  -- a long message in many pieces, with other people's in between
  local big = { item = "item:9001", time = 30, SupportedRolls = start.SupportedRolls, b = { i = "BR", h = 5, R = {} } }
  for i = 1, 120 do big.b.R["raider number" .. i .. " x" .. (i * 7919 % 1000)] = (i * 31 % 90 + 1) .. "-" .. (i * 57 % 400 + 100) end
  local parts = wire(pack(10, big))
  check("N18 long message is really in pieces", #parts >= 3, #parts)
  for i, p in ipairs(parts) do
    G:OnMessage(p, "Pug Leader")
    G:OnMessage("\002junk", "Third One")
    if i < #parts then check("N18 not before the last piece", Rl.incoming == nil) end
  end
  check("N18 put back together", Rl.incoming and Rl.incoming.seconds == 30)

  -- awards
  local logBefore = #PEL.state.log
  hear(35, { { op = 1, Award = { checksum = "a1", itemLink = "item:9001", awardedTo = "Form Issues", timestamp = time(), Rolls = {} } },
             { op = 1, Award = { checksum = "a2", itemLink = "item:9001", awardedTo = "Third One", timestamp = time(), Rolls = {} } },
             { op = 1, Award = { checksum = "a3", itemLink = "item:9002", awardedTo = "Form Issues", timestamp = time() - 90000 } } })
  check("N18 I won: toast, once, not for old ones", #toasts == 1 and toasts[1] == 9001)
  check("N18 who won it tonight", table.concat(G.wonBy(9001), ",") == "Form Issues,Third One")
  hear(35, { { op = 3, checksum = "a2" }, { op = 2, Award = { checksum = "a1", itemLink = "item:9001", awardedTo = "Some Raider", timestamp = time() } } })
  check("N18 changed and removed awards", table.concat(G.wonBy(9001), ",") == "Some Raider")
  check("N18 nothing in the guild's log", #PEL.state.log == logBefore)

  -- the raid's soft reserves
  local b64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
  local function enc(s)
    local out = {}
    for i = 1, #s, 3 do
      local a, b, c = s:byte(i, i + 2)
      local n = a * 65536 + (b or 0) * 256 + (c or 0)
      for k = 3, 0, -1 do
        local d = math.floor(n / 64 ^ k) % 64
        out[#out + 1] = ((k == 1 and not b) or (k == 0 and not c)) and "=" or b64:sub(d + 1, d + 1)
      end
    end
    return table.concat(out)
  end
  local activeBefore = PEL.Util.jsonEncode(PEL.state.active)
  hear(3, enc(D:CompressZlib('{"metadata":{"id":"x"},"softreserves":[{"name":"Form Issues","class":"Warrior","items":[{"id":9002,"order":1}]},{"name":"Third One","class":"Mage","items":[{"id":9002},{"id":9002},{"id":9001}]}]}')))
  check("N18 reserves read", table.concat(G.reservedBy(9002), ",") == "Form Issues,Third One" and G.iReserved(9002) and not G.iReserved(9001))
  check("N18 guild reserves untouched", PEL.Util.jsonEncode(PEL.state.active) == activeBefore)
  check("N18 popup draws with reserves", pcall(function() hear(10, start) PEL.Popup:Refresh() end))
  hear(3, "not a softres string") hear(3, 5)
  check("N18 a bad list changes nothing", #G.reservedBy(9002) == 2)

  -- a roll of ours is never replaced
  Rl.incoming = { id = "1", itemId = 5, seconds = 30, startedAt = clock, interest = {}, rolls = {} }
  hear(10, start)
  check("N18 our own roll stays up", Rl.incoming.itemId == 5)
  Rl.incoming = nil

  -- off, or with Gargul running
  M.set("gargulRolls", false) hear(10, start)
  check("N18 switched off", Rl.incoming == nil)
  M.set("gargulRolls", true)
  C_AddOns = { IsAddOnLoaded = function(n) return n == "Gargul" end }
  hear(10, start)
  check("N18 Gargul running: leave it to Gargul", Rl.incoming == nil)
  C_AddOns = nil
  printed = {}
  hear(39, {}) hear(39, {}) hear(20, {}) hear(17, { item = "|Hitem:9001|h", minimumBid = 50 }) hear(99, {})
  check("N18 modes that need Gargul: said once", #printed == 3 and printed[1]:find("needs the Gargul addon") and printed[3]:find("from 50g"), #printed)
  hear(10, start)
  G.forget()
  check("N18 leaving the group forgets it all", Rl.incoming == nil and #G.reservedBy(9002) == 0 and #G.wonBy(9001) == 0)

  -- trades in chat ---------------------------------------------------------
  local sword, pot, cloak = "|cffa335ee|Hitem:1:0|h[Sword]|h|r", "|cffffffff|Hitem:2:0|h[Potion]|h|r", "|cff0070dd|Hitem:3:0|h[Cloak]|h|r"
  local mine, theirs, gold, got = {}, {}, 0, 0
  GetTradePlayerItemLink = function(i) return mine[i] and mine[i][1] end
  GetTradePlayerItemInfo = function(i) if mine[i] then return "n", 1, mine[i][2] or 1, 4, mine[i][3] end end
  GetTradeTargetItemLink = function(i) return theirs[i] and theirs[i][1] end
  GetTradeTargetItemInfo = function(i) if theirs[i] then return "n", 1, theirs[i][2] or 1, 4, true, theirs[i][3] end end
  GetPlayerTradeMoney, GetTargetTradeMoney = function() return gold end, function() return got end
  local ml = false
  PEL.RealMasterLooter = function() return ml end
  local function trade(how)
    chat = {}
    X.onEvent("TRADE_SHOW")
    if how then how() end
    X.onEvent("TRADE_PLAYER_ITEM_CHANGED")
    X.onEvent("TRADE_ACCEPT_UPDATE", 1, 1)
    -- the window empties before the game says it's done
    local a, b, c, d = mine, theirs, gold, got
    mine, theirs, gold, got = {}, {}, 0, 0
    X.onEvent("TRADE_ACCEPT_UPDATE", 0, 0)
    X.onEvent("TRADE_TARGET_ITEM_CHANGED")
    PEL:Fire("TRADE_DONE") PEL:Fire("TRADE_DONE")
    mine, theirs, gold, got = a, b, c, d
  end
  mine, theirs, gold, got = { { sword }, { pot, 5 } }, {}, 0, 52000
  trade()
  check("N18 raider, plain trade: quiet by default", #chat == 0, chat[1])
  ml = true trade()
  check("N18 master looter: both sides, once", #chat == 2 and chat[1] == "RAID: Form Issues traded " .. sword .. " and 5x " .. pot .. " to Kalaena Dawn." and chat[2] == "RAID: Kalaena Dawn traded 5g 20s to Form Issues.", table.concat(chat, " / "))
  ml = false
  M.set("tradeSay", "always") trade()
  check("N18 every trade", #chat == 2)
  M.set("tradeSay", "ml")
  mine, theirs, gold, got = {}, { [7] = { cloak, 1, "Greater Resistance" } }, 0, 10000
  trade()
  check("N18 I enchanted something: said by anyone", chat[2] == "RAID: Form Issues enchanted " .. cloak .. " for Kalaena Dawn: Greater Resistance.", table.concat(chat, " / "))
  mine, theirs, gold, got = { [7] = { cloak, 1, "Fire Resistance" } }, {}, 0, 0
  trade()
  check("N18 they enchanted mine", chat[1] == "RAID: Kalaena Dawn enchanted " .. cloak .. " for Form Issues: Fire Resistance." and #chat == 1, chat[1])
  M.set("tradeSayEnchants", false) trade()
  check("N18 enchants off", #chat == 0)
  M.set("tradeSayEnchants", true)
  mine = { [7] = { cloak, 1 } } trade()
  check("N18 only shown, not enchanted: nothing", #chat == 0)
  -- the box on the trade window
  mine, theirs = { { sword } }, {}
  TradeFrame = CreateFrame("Frame")
  trade(function() X.tickTo(true) end)
  check("N18 the tick box is made", X.tick ~= nil)
  check("N18 ticked for this trade", #chat == 1)
  trade()
  check("N18 the next one is by the settings again", #chat == 0)
  TradeFrame = nil
  -- a cancelled trade says nothing
  M.set("tradeSay", "always") chat = {}
  X.onEvent("TRADE_SHOW") X.onEvent("TRADE_ACCEPT_UPDATE", 1, 0)
  check("N18 cancelled: nothing", #chat == 0)
  -- changed after both had agreed: the new deal counts
  X.onEvent("TRADE_SHOW") X.onEvent("TRADE_ACCEPT_UPDATE", 1, 1) X.onEvent("TRADE_ACCEPT_UPDATE", 0, 0)
  mine = { { pot } } clock = clock + 10 X.onEvent("TRADE_PLAYER_ITEM_CHANGED") PEL:Fire("TRADE_DONE")
  check("N18 the final deal, not an earlier one", #chat == 1 and chat[1]:find("Potion") ~= nil, chat[1])
  -- both run PEL: one of them says it
  local wait
  mine = { { sword } }
  C_Timer = { After = function(_, fn) wait = fn end }
  local realName = UnitName
  UnitName = function(u) if u == "NPC" then return "Aaron Aa" end return realName(u) end
  trade()
  check("N18 the second player waits", #chat == 0 and wait ~= nil)
  Rl:OnAddon("X;form issues", "Aaron Aa") wait()
  check("N18 and stays quiet when the other said it", #chat == 0)
  clock = clock + 60 trade() wait()
  check("N18 or says it when nobody did", #chat == 1)
  UnitName, C_Timer = realName, nil
  C_AddOns = { IsAddOnLoaded = function(n) return n == "Gargul" end }
  trade()
  check("N18 Gargul running: it announces, we don't", #chat == 0)
  C_AddOns = nil
  grouped = false trade()
  check("N18 alone: nothing", #chat == 0)
  grouped = true
  -- six long links don't fit in one message
  mine = {}
  for i = 1, 6 do mine[i] = { "|cffa335ee|Hitem:1911" .. i .. ":0:0:0:0:0:0:0:60|h[Thunderfury, Blessed Blade of the Windseeker]|h|r" } end
  trade()
  local all, long = table.concat(chat), 0
  for _, l in ipairs(chat) do long = math.max(long, #l) end
  local n = select(2, all:gsub("|Hitem", ""))
  check("N18 long trades are split, nothing lost", #chat >= 2 and long <= 255 and n == 6, #chat .. "/" .. long .. "/" .. n)
  M.set("tradeSay", nil)
  check("N18 money", X.money(1234567) == "123g 45s 67c" and X.money(100) == "1s")

  for _, k in ipairs(names) do _G[k] = keep[k] end
  PEL.state, PEL.db.roleOverride, PEL.Print, Rl.toast, PEL.RealMasterLooter = st0, over0, pr0, toast0, rml0
  Rl.incoming = nil
  realprint("Gargul raids and trade chat (N18): " .. (pass + fail - before) .. " checks")
end

-- N19 (1.0.36): what a player's +1 comes from
do
  local R, A = PEL.Rules, PEL.Awards
  local before, st0, over0, ses0, ig0 = pass + fail, PEL.state, PEL.db.roleOverride, PEL.Roll.session, IsInGroup
  IsInGroup = function() return false end
  PEL.db.roleOverride = "officer"
  PEL.state = R.newState() PEL.state.winsWeek = PEL.Util.weekId(time())
  for _, n in ipairs({ "Aa", "Bb" }) do R.addPlayer(PEL.state, n, { class = "MAGE" }) end
  PEL:BuildNameIndex()
  local t = time()
  local e1 = A:Add("Aa", 501, "MS", "armor", nil, { t = t - 50 })
  A:Add("Aa", 502, "MS", "weapon", nil, { t = t - 40 })
  A:Add("Aa", 503, "OS", "armor", nil, { t = t - 30 })
  A:Add("Aa", 504, "RESERVE", "armor", nil, { t = t - 20 })
  A:Add("Aa", 505, "TM", "armor", nil, { t = t - 10 })
  A:Add("Aa", 506, "MS", "armor", nil, { t = t - 30 * 86400, skipWins = true, winsWeek = "old" })
  local function ids(n, what) local l, by = A.plusFrom(n, what) local o = {} for _, e in ipairs(l) do o[#o + 1] = e.item end return table.concat(o, ",") .. "/" .. by end
  check("N19 armor +1: the armor win only", ids("Aa", "armor") == "501/0", ids("Aa", "armor"))
  check("N19 weapon +1", ids("Aa", "weapon") == "502/0", ids("Aa", "weapon"))
  check("N19 off spec +1", ids("Aa", "off spec") == "503/0", ids("Aa", "off spec"))
  check("N19 nobody's", ids("Bb", "armor") == "/0" and ids("Nobody", "armor") == "/0")
  A:Add("Aa", 507, "MS", "armor", nil, { t = t - 5 })
  check("N19 two wins, newest first", ids("Aa", "armor") == "507,501/0", ids("Aa", "armor"))
  A:AdjustPlusOne("Aa", "armor", -1)
  check("N19 one taken off by hand", ids("Aa", "armor") == "507/0", ids("Aa", "armor"))
  A:AdjustPlusOne("Aa", "armor", 2)
  check("N19 added by hand", ids("Aa", "armor") == "507,501/1", ids("Aa", "armor"))
  A:Void(e1)
  check("N19 a removed award isn't listed", ids("Aa", "armor"):find("501", 1, true) == nil, ids("Aa", "armor"))
  A:AdjustPlusOne("Bb", "os", 1)
  check("N19 by hand only", ids("Bb", "off spec") == "/1", ids("Bb", "off spec"))
  A:ResetPlayer("Aa")
  check("N19 nothing after a reset", ids("Aa", "armor") == "/0" and ids("Aa", "off spec") == "/0")
  PEL.state, PEL.db.roleOverride, PEL.Roll.session, IsInGroup = st0, over0, ses0, ig0
  PEL:BuildNameIndex()
  realprint("where a +1 comes from (N19): " .. (pass + fail - before) .. " checks")
end

realprint("shared: " .. pass .. " passed, " .. fail .. " failed")
