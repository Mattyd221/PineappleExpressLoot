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
for _, f in ipairs({"Libs/LibStub/LibStub.lua","Libs/LibDeflate/LibDeflate.lua","Rules.lua","Util.lua","Core.lua","Trade.lua","Awards.lua","Gear.lua","Prio.lua","Bis.lua","BisSims.lua","Announce.lua","Roll.lua","MyRolls.lua","Bags.lua","Sync.lua","Softres.lua","Keys.lua","Profiles.lua"}) do
  local fn, err = loadfile(base .. f)
  if not fn then realprint("LOAD FAIL", f, err) os.exit(1) end
  local ok, e = pcall(fn)
  if not ok then realprint("RUN FAIL", f, e) os.exit(1) end
end
local PEL = _G.PEL_TEST
local pass, fail = 0, 0
local function check(n, c) if c then pass = pass + 1 else fail = fail + 1 realprint("FAIL: " .. n) end end

PEL:Init()

local sample = io.open("sample.txt"):read("*a")
local doc = PEL.Softres.decode(sample)
PEL.Softres.import(doc, "2026-12-07")
PEL.Softres.import(doc, "2026-12-14")
local names = {}
for n in pairs(PEL.state.players) do names[#names+1] = n end
table.sort(names)
PEL.state.players[names[1]].rank = "TSUNAMI"
PEL.db.roleOverride = "officer"
local first = names[1]
local ids = PEL.Softres.reserves(doc)[first]
if ids and ids[1] then PEL.Awards:Add(first, ids[1], "MS") end
local s = PEL.Sync.export()
local f = io.open("/tmp/fixture.pxl", "w") f:write(s) f:close()
local snap = PEL.Util.jsonEncode(PEL.Sync.snapshot())
local g = io.open("/tmp/fixture.json", "w") g:write(snap) g:close()
realprint("players", #names, "export bytes", #s)
