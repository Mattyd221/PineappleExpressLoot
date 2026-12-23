-- UI/Options.lua: an entry in the game's Options > AddOns list. It only holds a
-- button that opens the addon's own window (/pxl); every setting lives there.
local _, PEL = ...
PEL = PEL or (_G.PEL_TEST or {})

local O = {}
PEL.OptionsPanel = O

-- Close the game's options first, so the two windows don't stack.
-- HideUIPanel is protected during combat lockdown, so skip it in combat.
function O.open()
  if not (InCombatLockdown and InCombatLockdown()) then
    if SettingsPanel and SettingsPanel.IsShown and SettingsPanel:IsShown() then
      if HideUIPanel then HideUIPanel(SettingsPanel) else SettingsPanel:Hide() end
    elseif InterfaceOptionsFrame and InterfaceOptionsFrame.IsShown and InterfaceOptionsFrame:IsShown() then
      if HideUIPanel then HideUIPanel(InterfaceOptionsFrame) else InterfaceOptionsFrame:Hide() end
    end
  end
  if PEL.UI and PEL.UI.Open then PEL.UI:Open() end
end

function O.build()
  if O.frame then return O.frame end
  local f = CreateFrame("Frame", "PineappleLootOptionsPanel")
  f.name = "Pineapple Express Loot"
  local logo = f:CreateTexture(nil, "ARTWORK")
  logo:SetTexture("Interface\\AddOns\\PineappleExpressLoot\\Art\\logo")
  logo:SetSize(48, 48)
  logo:SetPoint("TOPLEFT", 16, -16)
  local title = f:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 10, -6)
  title:SetText("Pineapple Express Loot")
  local sub = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
  local v = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata("PineappleExpressLoot", "Version")
          or (GetAddOnMetadata and GetAddOnMetadata("PineappleExpressLoot", "Version"))
  sub:SetText((v and ("Version " .. v .. ". ") or "") .. "All settings are in the addon's own window.")
  local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  b:SetSize(200, 26)
  b:SetPoint("TOPLEFT", logo, "BOTTOMLEFT", 0, -16)
  b:SetText("Open Pineapple Express Loot")
  b:SetScript("OnClick", O.open)
  local hint = f:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  hint:SetPoint("LEFT", b, "RIGHT", 10, 0)
  hint:SetText("or type /pxl")
  O.frame = f
  return f
end

-- Register with the game's options: the Settings API on newer clients, the
-- old Interface Options list otherwise.
function O.register()
  if O.registered then return end
  local f = O.build()
  if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
    local cat = Settings.RegisterCanvasLayoutCategory(f, f.name)
    Settings.RegisterAddOnCategory(cat)
    O.category = cat
  elseif InterfaceOptions_AddCategory then
    InterfaceOptions_AddCategory(f)
  else
    return
  end
  O.registered = true
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function() pcall(O.register) end)
