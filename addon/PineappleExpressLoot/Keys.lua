-- Keys.lua: keybindings set from inside the addon (click "Not set", press a key).
-- Bindings are override bindings that click hidden buttons, so they never touch
-- the game's own Key Bindings screen and travel with the active profile.
local _, PEL = ...
PEL = PEL or (_G.PEL_TEST or {})
local K = {}
PEL.Keys = K

K.ACTIONS = {
  { id = "window",   group = "Windows", label = "Pineapple Express Loot window", run = function() PEL.UI:Toggle() end },
  { id = "roll",     group = "Windows", label = "Roll",          run = function() PEL.UI:ToggleRoll() end },
  { id = "reserves", group = "Windows", label = "Reserves",      run = function() PEL.UI:Open("reserves") end },
  { id = "prio",     group = "Windows", label = "Prio",          run = function() PEL.UI:Open("prio") end },
  { id = "dist",     group = "Windows", label = "Distribution",  run = function() PEL.UI:Open("dist") end },
  { id = "trades",   group = "Windows", label = "Trades",        run = function() PEL.UI:Open("trades") end },
  { id = "bags",     group = "Windows", label = "Loot timers",   run = function() PEL.UI:Detach("bags") end },
  { id = "auto",     group = "Windows", label = "Auto-loot",     run = function() PEL.UI:Open("auto") end },
  { id = "startRoll", group = "Roll", label = "Start the roll for the item in the roll window", run = function() if PEL.Roll.staged then PEL.Roll:StartStaged() else PEL:Print("Alt+Click an item first.") end end },
  { id = "award",     group = "Roll", label = "Award to the winner", run = function() PEL.Roll.keyAward() end },
  { id = "give",      group = "Roll", label = "Auto-award to your chosen player", run = function() PEL.Roll.keyGive() end },
  { id = "closeRoll", group = "Roll", label = "Close the current roll", run = function() if PEL.Roll.session then PEL.Roll:Stop() end end },
  { id = "reroll",    group = "Roll", label = "Re-roll the current item", run = function() if PEL.Roll.session then PEL.Roll:Reroll() end end },
  { id = "announce",  group = "Roll", label = "Announce open items to /raid", run = function() PEL.Bags:PostNow() end },
}
local byId = {}
for _, a in ipairs(K.ACTIONS) do byId[a.id] = a end
K.byId = byId

local MODIFIER = { LSHIFT = 1, RSHIFT = 1, LCTRL = 1, RCTRL = 1, LALT = 1, RALT = 1, LMETA = 1, RMETA = 1 }

-- "A" with Shift held -> "SHIFT-A". nil for a lone modifier, "ESCAPE" is returned as is.
function K.keyString(key, alt, ctrl, shift)
  if not key or MODIFIER[key] then return nil end
  if key == "ESCAPE" then return "ESCAPE" end
  local s = ""
  if alt then s = s .. "ALT-" end
  if ctrl then s = s .. "CTRL-" end
  if shift then s = s .. "SHIFT-" end
  return s .. key
end

local function map()
  local s = PEL.db.settings
  s.keys = s.keys or {}
  return s.keys
end
K.map = map

-- Which other action already uses this key?
function K.owner(key, exceptId)
  for id, k in pairs(map()) do
    if k == key and id ~= exceptId then return id end
  end
end

function K.Set(id, key)
  if not byId[id] then return false end
  local note
  local other = K.owner(key, id)
  if other then
    map()[other] = nil
    note = "Moved from " .. byId[other].label
  elseif GetBindingAction then
    local ok, act = pcall(GetBindingAction, key)
    if ok and act and act ~= "" and not tostring(act):find("^CLICK PXLKey") then note = "Replaces the game's " .. tostring(act) .. " binding" end
  end
  map()[id] = key
  K.Apply()
  PEL:Fire("KEYS")
  return true, note
end

function K.Clear(id)
  map()[id] = nil
  K.Apply()
  PEL:Fire("KEYS")
end

local owner, buttons = nil, {}
local pending = false
function K.Apply()
  if not (SetOverrideBindingClick and ClearOverrideBindings and CreateFrame) then return end
  if InCombatLockdown and InCombatLockdown() then pending = true return end
  owner = owner or CreateFrame("Frame", "PXLKeyOwner", UIParent)
  ClearOverrideBindings(owner)
  for id, key in pairs(map()) do
    local a = byId[id]
    if a and key and key ~= "" then
      if not buttons[id] then
        local b = CreateFrame("Button", "PXLKey_" .. id, UIParent)
        b:SetScript("OnClick", function() local ok, e = pcall(a.run) if not ok then PEL:Print("key error: " .. tostring(e)) end end)
        buttons[id] = b
      end
      SetOverrideBindingClick(owner, false, key, "PXLKey_" .. id)
    end
  end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_REGEN_DISABLED" then
    K.CancelListen()
  elseif event == "PLAYER_LOGIN" or pending then
    pending = false
    K.Apply()
  end
end)
PEL:On("PROFILE", function() K.Apply() end)

-- Listen for the next key press. cb(keyString) is called once; ESC cancels with nil.
-- Guarded against combat lockdown so SetPropagateKeyboardInput is never called in combat.
local catcher, activeCb
function K.Listen(cb)
  if InCombatLockdown and InCombatLockdown() then
    PEL:Print("Can't change keybindings during combat.")
    if cb then cb(nil) end
    return false
  end
  catcher = catcher or CreateFrame("Frame", nil, UIParent)
  catcher:SetAllPoints(UIParent)
  catcher:SetFrameStrata("TOOLTIP")
  catcher:EnableKeyboard(true)
  if catcher.SetPropagateKeyboardInput then pcall(catcher.SetPropagateKeyboardInput, catcher, false) end
  activeCb = cb
  catcher:SetScript("OnKeyDown", function(self, key)
    local s = K.keyString(key, IsAltKeyDown and IsAltKeyDown(), IsControlKeyDown and IsControlKeyDown(), IsShiftKeyDown and IsShiftKeyDown())
    if not s then return end
    local fn = activeCb
    activeCb = nil
    K.CancelListen()
    if fn then fn(s ~= "ESCAPE" and s or nil) end
  end)
  catcher:Show()
  return true
end
function K.CancelListen()
  local fn = activeCb
  activeCb = nil
  if catcher then
    catcher:Hide()
    if not (InCombatLockdown and InCombatLockdown()) then
      catcher:EnableKeyboard(false)
      if catcher.SetPropagateKeyboardInput then pcall(catcher.SetPropagateKeyboardInput, catcher, true) end
    end
  end
  if fn then fn(nil) end
end
