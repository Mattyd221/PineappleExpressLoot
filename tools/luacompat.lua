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

local s = io.open("/tmp/fromnode.pxl"):read("*a")
local doc, err = PEL.Sync.parse(s)
realprint("lua parsed node export:", doc and "ok" or err, doc and doc.players["Web Test"] and doc.players["Web Test"].class)
