-- UI/Minimap.lua: the minimap button (Art/minimap.tga: the pixel-art logo as a round badge).
--   Click: a small menu (window, Roll window and trade timers for staff,
--   settings, hide the button). Right-click: open or close the window.
--   Drag: move it around the minimap. /pxl minimap hides or shows it.
-- Position and hidden state live in PineappleLootDB.settings.minimap.
local _, PEL = ...
PEL = PEL or (_G.PEL_TEST or {})

local MM = {}
PEL.MinimapButton = MM

local ICON = "Interface\\AddOns\\PineappleExpressLoot\\Art\\minimap"   -- round badge, 64x64
local NAME = "PineappleExpressLoot"
local button

-- { minimapPos = degrees, hide }: LibDBIcon's own field names
local function opts()
  local s = PEL.db and PEL.db.settings
  if not s then return { minimapPos = 215 } end
  s.minimap = s.minimap or {}
  local o = s.minimap
  if o.angle then o.minimapPos, o.angle = o.angle, nil end   -- up to 1.0.21
  o.minimapPos = o.minimapPos or 215
  return o
end

-- Place the button on the minimap's edge at the saved angle (degrees, 0 = right).
-- A button bag that took the button (reparented it) places it itself.
local function inBag()
  if not (button and button.GetParent) then return false end
  local p = button:GetParent()
  return type(p) == "table" and p ~= Minimap and type(p.GetObjectType) == "function"
         and p:GetObjectType() == "Frame" and p ~= button
end
MM.inBag = inBag

local function place()
  if not button or not Minimap or inBag() then return end
  local a = math.rad(opts().minimapPos)
  local r = (Minimap:GetWidth() or 140) / 2 + 10
  button:ClearAllPoints()
  button:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end
MM.place = place

-- While dragging: follow the cursor's angle around the minimap centre.
local function follow()
  local mx, my = Minimap:GetCenter()
  local cx, cy = GetCursorPosition()
  local s = Minimap:GetEffectiveScale()
  cx, cy = cx / s, cy / s
  local deg = math.deg(math.atan2(cy - my, cx - mx))
  opts().minimapPos = math.floor(deg % 360 + 0.5)
  place()
end

----------------------------------------------------------------------
-- The menu that opens on click: a small window in the addon's style.
----------------------------------------------------------------------
local menu
local ROW_H, MENU_W = 22, 196

-- What the menu lists. Staff (officers and the master looter) get the Roll
-- window and trade timers; everyone gets the window, settings and hide.
function MM.items()
  local staff = PEL.CanManage and PEL:CanManage()
  local list = {
    { text = "Open window", hint = "/pxl", fn = function() PEL.UI:Toggle() end },
  }
  if staff then
    list[#list + 1] = { text = "Roll window", fn = function() PEL.UI:ToggleRoll() end }
    local n = MM.count or 0
    list[#list + 1] = { text = "Loot timers", hint = n > 0 and (n .. " to roll") or nil, fn = function() PEL.UI:ToggleBags() end }
    list[#list + 1] = { text = "Export wins", fn = function() PEL.UI:OpenExport() end }
  end
  list[#list + 1] = { text = "Settings", fn = function() PEL.UI:Detach("prefs") end }
  list[#list + 1] = { line = true }
  list[#list + 1] = { text = "Hide minimap button", muted = true, fn = function() MM.toggle() end }
  return list
end

function MM.closeMenu()
  if menu then menu:Hide() menu.catcher:Hide() end
end

local function buildMenu()
  local S = PEL.UI.style
  local C = S.C
  local f = CreateFrame("Frame", "PineappleLootMinimapMenu", UIParent)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:SetWidth(MENU_W)
  if f.SetClampedToScreen then f:SetClampedToScreen(true) end
  S.edged(f, C.bg, C.gold)
  S.outline(f, C.gold)
  -- just the list: no header or footer (the tooltip has the name and the hints)
  f.rows = {}
  -- a click anywhere else closes the menu (the badge too, so it toggles)
  local cat = CreateFrame("Button", nil, UIParent)
  cat:SetAllPoints(UIParent)
  cat:SetFrameStrata("FULLSCREEN")
  cat:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  cat:SetScript("OnClick", MM.closeMenu)
  cat:Hide()
  f.catcher = cat
  f:SetScript("OnHide", function(self) self.catcher:Hide() end)
  f:Hide()
  if UISpecialFrames then table.insert(UISpecialFrames, "PineappleLootMinimapMenu") end
  return f
end

local function menuRow(f, i)
  local r = f.rows[i]
  if r then return r end
  local S = PEL.UI.style
  local C = S.C
  r = CreateFrame("Button", nil, f)
  r:SetHeight(ROW_H)
  r.hl = r:CreateTexture(nil, "BACKGROUND")
  r.hl:SetAllPoints()
  S.setColor(r.hl, C.btnHi)
  r.hl:Hide()
  r.text = S.label(r, 12, C.text)
  r.text:SetPoint("LEFT", 12, 0)
  r.hint = S.label(r, 10, C.muted, "RIGHT")
  r.hint:SetPoint("RIGHT", -10, 0)
  r.line = r:CreateTexture(nil, "ARTWORK")
  r.line:SetPoint("LEFT", 8, 0) r.line:SetPoint("RIGHT", -8, 0) r.line:SetHeight(1)
  S.setColor(r.line, C.line)
  r:SetScript("OnEnter", function(self) if self.fn then self.hl:Show() end end)
  r:SetScript("OnLeave", function(self) self.hl:Hide() end)
  r:SetScript("OnClick", function(self) if self.fn then MM.closeMenu() self.fn() end end)
  f.rows[i] = r
  return r
end

function MM.openMenu()
  menu = menu or buildMenu()
  local S = PEL.UI.style
  local C = S.C
  local f = menu
  local y = 3
  local items = MM.items()
  for i, it in ipairs(items) do
    local r = menuRow(f, i)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", 1, -y) r:SetPoint("TOPRIGHT", -1, -y)
    r.fn = it.fn
    if it.line then
      r:SetHeight(9) r.text:SetText("") r.hint:SetText("") r.line:Show()
      y = y + 9
    else
      r:SetHeight(ROW_H) r.line:Hide()
      r.text:SetText(it.text)
      local tc = it.muted and C.muted or C.text
      r.text:SetTextColor(tc[1], tc[2], tc[3])
      r.hint:SetText(it.hint or "")
      y = y + ROW_H
    end
    r.hl:Hide()
    r:Show()
  end
  for i = #items + 1, #f.rows do f.rows[i]:Hide() end
  f:SetHeight(y + 3)
  -- open beside the badge, towards the middle of the screen
  f:ClearAllPoints()
  local bx = button and tonumber((button:GetCenter()))
  local sw = tonumber(UIParent.GetWidth and UIParent:GetWidth()) or 1024
  if bx and bx > sw / 2 then
    f:SetPoint("TOPRIGHT", button, "BOTTOMLEFT", 4, 4)
  else
    f:SetPoint("TOPLEFT", button or UIParent, "BOTTOMRIGHT", -4, 4)
  end
  f.catcher:Show()
  f:Show()
  if GameTooltip then GameTooltip:Hide() end
end

function MM.toggleMenu()
  if menu and menu:IsShown() then MM.closeMenu() else MM.openMenu() end
end

local function tooltip(self)
  if not GameTooltip or (menu and menu:IsShown()) then return end
  GameTooltip:SetOwner(self, "ANCHOR_LEFT")
  GameTooltip:AddLine("Pineapple Express Loot", 0.95, 0.77, 0.3)
  GameTooltip:AddLine("Click: menu", 1, 1, 1)
  GameTooltip:AddLine("Right-click: open the window", 1, 1, 1)
  if not inBag() then GameTooltip:AddLine("Drag: move this button", 0.6, 0.6, 0.6) end
  GameTooltip:Show()
end

local function click(_, which)
  if which == "RightButton" then MM.closeMenu() PEL.UI:Toggle() else MM.toggleMenu() end
end

----------------------------------------------------------------------
-- LibDBIcon: minimap button drawers (Leatrix Plus and others) list the buttons
-- registered with that library, so a button of our own never gets in. If any
-- addon loaded the library (the drawers bring it), the button is made by it;
-- without it we make our own. Both use the same saved table: minimapPos, hide.
----------------------------------------------------------------------
local function library()
  local lib = type(LibStub) == "table" and LibStub("LibDBIcon-1.0", true) or nil
  return lib and lib.Register and lib.GetMinimapButton and lib or nil
end

local function register()
  local lib = library()
  if button or not lib or lib:GetMinimapButton(NAME) then return end
  lib:Register(NAME, {
    type = "launcher",
    icon = ICON,
    -- the library trims 5% off each side: start that much outside, so the rim shows
    iconCoords = { -1 / 18, 19 / 18, -1 / 18, 19 / 18 },
    OnClick = click,
    OnEnter = tooltip,
    OnLeave = function() if GameTooltip then GameTooltip:Hide() end end,
  }, opts())
  local b = lib:GetMinimapButton(NAME)
  if not b then return end
  button, MM.button, MM.viaLibrary = b, b, true
  -- the badge is round with its own rim: hide the library's border and background
  local hl = b.GetHighlightTexture and b:GetHighlightTexture()
  for _, r in ipairs({ b:GetRegions() }) do
    if r ~= b.icon and r ~= hl then r:Hide() end
  end
  b.icon:ClearAllPoints()
  b.icon:SetAllPoints()
  if b.HookScript then b:HookScript("OnDragStart", MM.closeMenu) end
  return b
end

local function setShown(on)
  if not button then return end
  -- the library's Show also moves the button to the minimap: not from a drawer
  if on and MM.viaLibrary and not inBag() then library():Show(NAME)
  else button:SetShown(on and true or false) end
end

function MM.build()
  if button or not Minimap then return button end
  if register() then return button end
  -- LibDBIcon-style name: bags that collect by name (EllesmereUI, MBB, ...) find
  -- it, and EllesmereUI skips names starting with "Pin" as map pins.
  local b = CreateFrame("Button", "LibDBIcon10_" .. NAME, Minimap)
  b:SetSize(32, 32)
  b:SetFrameStrata("MEDIUM")
  b:SetFrameLevel(8)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:RegisterForDrag("LeftButton")
  -- the badge is round with its own gold ring, so no Blizzard border
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetTexture(ICON)
  b.icon:SetAllPoints()
  b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  local hl = b:GetHighlightTexture()
  if hl then hl:ClearAllPoints() hl:SetPoint("TOPLEFT", 1, -1) hl:SetPoint("BOTTOMRIGHT", -1, 1) hl:SetBlendMode("ADD") end
  -- pressed: nudge the badge down a pixel
  b:SetScript("OnMouseDown", function(self) self.icon:SetPoint("TOPLEFT", 1, -1) self.icon:SetPoint("BOTTOMRIGHT", 1, -1) end)
  b:SetScript("OnMouseUp", function(self) self.icon:ClearAllPoints() self.icon:SetAllPoints() end)
  b:SetScript("OnClick", click)
  b:SetScript("OnDragStart", function(self)
    if inBag() then return end
    MM.closeMenu()
    self:LockHighlight()
    self:SetScript("OnUpdate", follow)
    if GameTooltip then GameTooltip:Hide() end
  end)
  b:SetScript("OnDragStop", function(self)
    self:SetScript("OnUpdate", nil)
    self:UnlockHighlight()
  end)
  b:SetScript("OnEnter", tooltip)
  b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  button = b
  MM.button = b
  place()
  b:SetShown(not opts().hide)
  return b
end

----------------------------------------------------------------------
-- Count on the badge: tradable loot in my bags still to roll (the same list
-- as the trade timers window). Staff only; raiders never hold loot to roll.
----------------------------------------------------------------------
function MM.countToRoll()
  if not (PEL.CanManage and PEL:CanManage()) or not (PEL.Bags and PEL.Bags.split) then return 0 end
  local ok, open = pcall(PEL.Bags.split)
  return (ok and type(open) == "table") and #open or 0
end

function MM.updateCount()
  MM.count = MM.countToRoll()
  local b = button
  if not b then return end
  if not MM.dot then
    -- red dot at the top-right of the badge with the number in it
    MM.dot = CreateFrame("Frame", nil, b)
    MM.dot:SetSize(16, 16)
    MM.dot:SetPoint("TOPRIGHT", 3, 3)
    MM.dot:SetFrameLevel((tonumber(b:GetFrameLevel()) or 8) + 2)
    MM.dot.tex = MM.dot:CreateTexture(nil, "ARTWORK")
    MM.dot.tex:SetTexture("Interface\\AddOns\\PineappleExpressLoot\\Art\\dot")
    MM.dot.tex:SetAllPoints()
    MM.dot.text = MM.dot:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    PEL.UI.style.setFont(MM.dot.text, 10, true)
    MM.dot.text:SetPoint("CENTER", 0, 0)
    MM.dot.text:SetTextColor(1, 1, 1)
  end
  local n = MM.count
  MM.dot.text:SetText(n > 9 and "9+" or tostring(n))
  MM.dot:SetShown(n > 0)
end

-- Bags and awards change often; recount at most once a second after a change,
-- and every 30 seconds anyway (trade timers run out).
local pending = false
local function soon()
  if pending then return end
  if not (C_Timer and C_Timer.After) then MM.updateCount() return end
  pending = true
  C_Timer.After(1, function() pending = false MM.updateCount() end)
end
MM.soon = soon
if PEL.On then
  PEL:On("BAGS", soon)
  PEL:On("DATA", soon)
  PEL:On("ROLE", soon)
end

-- Settings > General: show or hide the button (no chat message).
function MM.isShown() return not opts().hide end
function MM.setShown(on)
  local o = opts()
  o.hide = not on
  if not button then MM.build() end
  setShown(on)
  if not on then MM.closeMenu() end
end

-- /pxl minimap: hide or show the button. Returns the new shown state.
function MM.toggle()
  local o = opts()
  o.hide = not o.hide
  if not button then MM.build() end
  setShown(not o.hide)
  PEL:Print(o.hide and "Minimap button hidden. /pxl minimap brings it back." or "Minimap button shown.")
  return not o.hide
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(_, event)
  -- as soon as the library is there, so the button exists before a drawer collects
  if event == "ADDON_LOADED" then
    if not button and PEL.db and PEL.db.settings and Minimap then pcall(register) end
    return
  end
  MM.build()
  MM.updateCount()
  if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(30, MM.updateCount) end
end)
