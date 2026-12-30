-- UI/Window.lua: the /pl window. One window, a section menu on the left,
-- tabs along the top, and a Settings tab at the end of every section.
local _, PEL = ...
PEL = PEL or (_G.PEL_TEST or {})
-- This client may only have C_Item.GetItemInfo (the global was removed); look both up at call time.
local function GetItemInfo(...) local f = _G.GetItemInfo or (C_Item and C_Item.GetItemInfo) if f then return f(...) end end
local R, U = PEL.Rules, PEL.Util

local UI = {}
PEL.UI = UI

local C = {
  bg    = { 0.051, 0.055, 0.051, 0.98 },   -- #070b09 near-black green
  btn   = { 0.098, 0.102, 0.098, 1 },        -- #0f1812
  btnHi = { 0.141, 0.145, 0.141, 1 },        -- #17261d
  edge  = { 0.180, 0.188, 0.180, 1 },        -- #1f3328 (buttons, inputs)
  outer = { 0.878, 0.706, 0.227, 1 },        -- pineapple gold #e0b43a: outer window border only
  panel = { 0.051, 0.055, 0.051, 1 },
  title = { 0.063, 0.106, 0.078, 1 },        -- #101b14 title bar (kept lighter than the body)
  footer = { 0.020, 0.035, 0.027, 1 },
  side  = { 0.051, 0.055, 0.051, 1 },        -- #050907
  line  = { 0.125, 0.130, 0.125, 1 },        -- #152219
  card  = { 0.094, 0.098, 0.094, 1 },        -- #0b110d
  cardEdge = { 0.094, 0.098, 0.094, 1 },
  rowLine  = { 0.098, 0.102, 0.098, 1 },
  well  = { 0.031, 0.031, 0.031, 1 },        -- paste boxes
  goldBg   = { 0.110, 0.102, 0.047, 1 },
  goldEdge = { 0.290, 0.235, 0.086, 1 },
  redEdge  = { 0.290, 0.150, 0.150, 1 },
  onGold   = { 0.098, 0.075, 0.016, 1 },
  text  = { 0.894, 0.933, 0.906 },           -- #e4eee7
  muted = { 0.553, 0.627, 0.588 },           -- #8da096
  gold  = { 0.878, 0.706, 0.227 },           -- #e0b43a
  green = { 0.373, 0.769, 0.435 },           -- #5fc46f leaf
  red   = { 0.953, 0.627, 0.627 },           -- #f3a0a0
  bar   = { 0.051, 0.094, 0.067, 1 },        -- #113322 title and bottom bars
  barText = { 0.70, 0.78, 0.73 },
}

local function setColor(tex, c)
  if tex.SetColorTexture then tex:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
  else tex:SetTexture(c[1], c[2], c[3], c[4] or 1) end
end

local function fill(frame, c, layer)
  local t = frame:CreateTexture(nil, layer or "BACKGROUND")
  t:SetAllPoints()
  setColor(t, c)
  return t
end

-- Plus Jakarta Sans, shipped with the addon. Falls back to the client font.
local FONT_REG = "Interface\\AddOns\\PineappleExpressLoot\\Fonts\\Jakarta-Medium.ttf"
local FONT_BOLD = "Interface\\AddOns\\PineappleExpressLoot\\Fonts\\Jakarta-Bold.ttf"
local function setFont(fs, size, bold)
  local ok = fs:SetFont(bold and FONT_BOLD or FONT_REG, size, "")
  if ok == false then fs:SetFont("Fonts\\ARIALN.TTF", size, "") end
  if fs.SetShadowOffset then fs:SetShadowOffset(0, 0) end
end
UI.setFont = setFont

-- The pot leaf mark (Art/leaf.tga is white on clear, so it takes any colour).
local LEAF = "Interface\\AddOns\\PineappleExpressLoot\\Art\\leaf"
local function leaf(parent, size, c)
  local t = parent:CreateTexture(nil, "OVERLAY")
  t:SetSize(size, size)
  t:SetTexture(LEAF)
  c = c or C.green
  t:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
  return t
end
UI.leaf = leaf

local function label(parent, size, c, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  setFont(fs, size or 13, (size or 13) >= 15)
  c = c or C.text
  fs:SetTextColor(c[1], c[2], c[3])
  fs:SetJustifyH(justify or "LEFT")
  return fs
end

-- Width of a string, tolerant of the test stub.
local function textWidth(fs, text)
  local n = fs.GetStringWidth and fs:GetStringWidth()
  if type(n) == "number" and n > 0 then return n end
  return #(text or "") * 7
end

-- Flat button like the mockups: dark with a thin edge, gold fill when primary.
local function edged(frame, fillColor, edgeColor)
  local e = frame:CreateTexture(nil, "BACKGROUND")
  e:SetAllPoints()
  setColor(e, edgeColor)
  local f = frame:CreateTexture(nil, "BORDER")
  f:SetPoint("TOPLEFT", 1, -1)
  f:SetPoint("BOTTOMRIGHT", -1, 1)
  setColor(f, fillColor)
  return e, f
end

-- Game panels (character, spellbook, talents, ...) open in the MEDIUM layer,
-- below our windows. When one opens, our windows drop below it (main window to
-- BACKGROUND, the others to LOW, so they still keep their order among
-- themselves). They come back up when that panel closes or when you click
-- inside them. The raider roll popup is not in here: it always stays on top.
local LAYERED = setmetatable({}, { __mode = "k" })   -- frame -> { up = strata, down = strata }
local lowered, sinkers = false, {}
local function setLayer(down)
  lowered = down
  for f, l in pairs(LAYERED) do
    if f.SetFrameStrata then f:SetFrameStrata(down and l.down or l.up) end
  end
end
local function liftCheck()
  if not lowered then return end
  local open = false
  for p in pairs(sinkers) do
    if p.IsShown and p:IsShown() then open = true else sinkers[p] = nil end
  end
  if not open then setLayer(false) return end
  if IsMouseButtonDown and (IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton")) then
    for f in pairs(LAYERED) do
      if f:IsShown() and f.IsMouseOver and f:IsMouseOver() then setLayer(false) return end
    end
  end
end
local layerDriver
local function layered(f, up, down)
  LAYERED[f] = { up = up, down = down }
  f:SetFrameStrata(lowered and down or up)
  -- a window you just opened goes on top again
  if f.HookScript then f:HookScript("OnShow", function() if lowered then setLayer(false) end end) end
  if layerDriver or not CreateFrame then return end
  layerDriver = CreateFrame("Frame")
  layerDriver:SetScript("OnUpdate", liftCheck)
  if hooksecurefunc then
    pcall(hooksecurefunc, "ShowUIPanel", function(p)
      if type(p) ~= "table" then return end
      for g in pairs(LAYERED) do if g == p then return end end
      sinkers[p] = true
      setLayer(true)
    end)
  end
end
UI.layered = layered
UI.layerState = function() return lowered, sinkers, liftCheck end

-- A window's outer border, drawn above everything inside it. The edge from
-- edged() sits in the window's own background, so a title bar or sidebar
-- that fills the window covers it; this one can't be covered.
local OUTLINES = setmetatable({}, { __mode = "k" })   -- frame -> its border (kept off the frame table)
local function fitOutline(f) local o = OUTLINES[f] if o then o.fit() end end
local function outline(frame, color)
  local o = CreateFrame("Frame", nil, frame)
  o:SetAllPoints()
  o:SetFrameLevel((tonumber(frame:GetFrameLevel()) or 0) + 100)
  if o.EnableMouse then o:EnableMouse(false) end
  local function line(p1, p2, w, h)
    local t = o:CreateTexture(nil, "OVERLAY")
    t:SetPoint(p1) t:SetPoint(p2)
    if w then t:SetWidth(w) else t:SetHeight(h) end
    setColor(t, color)
    return t
  end
  o.top = line("TOPLEFT", "TOPRIGHT", nil, 1)
  o.bottom = line("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
  o.left = line("TOPLEFT", "BOTTOMLEFT", 1)
  o.right = line("TOPRIGHT", "BOTTOMRIGHT", 1)
  -- A scaled-down window can make a 1-unit line thinner than one screen pixel,
  -- and the game then drops it. Keep each side at least one real pixel wide.
  function o.fit()
    local px = 1
    local _, ph = nil, nil
    if GetPhysicalScreenSize then _, ph = GetPhysicalScreenSize() end
    local es = tonumber(frame.GetEffectiveScale and frame:GetEffectiveScale())
    ph = tonumber(ph)
    if ph and ph > 0 and es and es > 0 then
      local onePixel = 768 / ph / es            -- one screen pixel, in this window's units
      px = math.max(1, math.floor(1 / onePixel + 0.5)) * onePixel
    end
    o.top:SetHeight(px) o.bottom:SetHeight(px)
    o.left:SetWidth(px) o.right:SetWidth(px)
    return px
  end
  o.fit()
  if frame.HookScript then
    frame:HookScript("OnShow", function() o.fit() end)
    frame:HookScript("OnSizeChanged", function() o.fit() end)
  end
  OUTLINES[frame] = o
  return o
end

local function button(parent, text, w, h, onClick, primary)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, h)
  b.edge, b.fillTex = edged(b, primary and C.gold or C.btn, primary and C.gold or C.edge)
  b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  setFont(b.text, 13, true)
  b.text:SetPoint("CENTER", 0, 0)
  b.primary, b.isEnabled = primary, true
  b.minW = w
  function b:SetText(t)
    self.text:SetText(t)
    local tw = textWidth(self.text, t)
    self:SetWidth(math.max(self.minW, math.floor(tw + 28)))
  end
  function b:GetText() return self.text:GetText() end
  local function paint(self, hover)
    local fillC = self.primary and C.gold or C.btn
    if hover and self.isEnabled then fillC = self.primary and { 0.94, 0.80, 0.36 } or C.btnHi end
    setColor(self.fillTex, fillC)
    local tc = not self.isEnabled and { 0.38, 0.45, 0.41 } or (self.primary and C.onGold or C.text)
    local edgeC = self.primary and C.gold or C.edge
    if self.isEnabled and not self.primary then
      if self.tone == "danger" then tc = C.red edgeC = C.redEdge
      elseif self.tone == "active" then tc = C.gold edgeC = C.gold end
    end
    setColor(self.edge, edgeC)
    self.text:SetTextColor(tc[1], tc[2], tc[3])
    if not self.isEnabled then setColor(self.fillTex, self.primary and { 0.33, 0.29, 0.14 } or C.btn) end
  end
  function b:Enable() self.isEnabled = true self:EnableMouse(true) paint(self) end
  function b:Disable() self.isEnabled = false self:EnableMouse(false) paint(self) end
  function b:IsEnabled() return self.isEnabled end
  b:SetScript("OnEnter", function(self) paint(self, true) end)
  b:SetScript("OnLeave", function(self) paint(self) end)
  b:SetText(text)
  paint(b)
  if onClick then b:SetScript("OnClick", function(self, ...) if self.isEnabled then onClick(self, ...) end end) end
  return b
end

local function byte(v) return math.floor(v * 255 + 0.5) end
local function hex(c) return string.format("|cff%02x%02x%02x", byte(c[1]), byte(c[2]), byte(c[3])) end

local function classColor(class)
  local key = class and class:upper():gsub("%s", "")
  local c = key and RAID_CLASS_COLORS and RAID_CLASS_COLORS[key]
  if c then return string.format("|cff%02x%02x%02x", byte(c.r), byte(c.g), byte(c.b)) end
  return "|cffffffff"
end

-- Tab names on screen: every word capitalised ("Roll history" -> "Roll History").
-- Brenden, Dec 22. The internal tab keys stay as they are.
function UI.tabLabel(tab)
  if tab == "Sync" then return "Export & Sync" end
  return (tostring(tab or ""):gsub("^%l", string.upper):gsub("(%s)(%l)", function(s, c) return s .. c:upper() end))
end

local function itemName(id, noRequest)
  local info = PEL.Roll and PEL.Roll.info and PEL.Roll.info(id, noRequest)
  if info and info.name then return info.name end
  return "Item " .. tostring(id)
end

local function activeItems(name)
  local out = {}
  for id in pairs(PEL.state.active[name] or {}) do out[#out + 1] = id end
  table.sort(out)
  return out
end

local function weeksText(name, id)
  local w = R.weeksFor(PEL.state, name, id)
  if PEL.db.settings.prefs.showWeeks == false then return "" end
  return "  " .. hex(C.gold) .. w .. (w == 1 and " wk" or " wks") .. "|r"
end

local function reserveText(name, id)
  if not id then return hex(C.muted) .. "—|r" end
  return itemName(id) .. weeksText(name, id)
end

----------------------------------------------------------------------
-- A simple scrolling list. cols = { {title, x, width}, ... }
----------------------------------------------------------------------
-- A paste box you can see and click. Multi-line edit boxes need an explicit height,
-- a background to click on, and a height that grows with the text.
local function multiline(parent, x, y, width, height, hintText)
  local holder = CreateFrame("Frame", nil, parent)
  holder:SetPoint("TOPLEFT", x, -y)
  holder:SetSize(width, height)
  fill(holder, C.well)
  holder:EnableMouse(true)

  -- Border: grey at rest, gold while the box has focus.
  local edges = {}
  local function edge(p1, p2, w1, h1)
    local t = holder:CreateTexture(nil, "BORDER")
    t:SetPoint(p1)
    t:SetPoint(p2)
    if w1 then t:SetWidth(w1) end
    if h1 then t:SetHeight(h1) end
    edges[#edges + 1] = t
    return t
  end
  edge("TOPLEFT", "TOPRIGHT", nil, 2)
  edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 2)
  edge("TOPLEFT", "BOTTOMLEFT", 2, nil)
  edge("TOPRIGHT", "BOTTOMRIGHT", 2, nil)
  local function setBorder(c) for _, t in ipairs(edges) do setColor(t, c) end end
  setBorder(C.edge)

  local sf = CreateFrame("ScrollFrame", nil, holder, "UIPanelScrollFrameTemplate")
  sf:SetPoint("TOPLEFT", 6, -6)
  sf:SetPoint("BOTTOMRIGHT", -28, 6)
  local eb = CreateFrame("EditBox", nil, sf)
  eb:SetMultiLine(true)
  eb:SetFont(FONT_REG, 13, "")
  eb:SetWidth(width - 42)
  eb:SetHeight(height - 12)
  eb:SetAutoFocus(false)
  eb:SetMaxLetters(0)
  eb:EnableMouse(true)
  eb:SetTextInsets(2, 2, 2, 2)

  -- Hint while empty and idle; a blinking caret while empty and focused.
  local hint = label(holder, 13, C.muted)
  hint:SetPoint("TOPLEFT", 12, -10)
  hint:SetText(hintText or "Click here, then press Ctrl+V to paste")
  local caret = label(holder, 16, C.gold)
  caret:SetPoint("TOPLEFT", 11, -8)
  caret:SetText("||")
  caret:Hide()

  local focused, clock, on = false, 0, true
  local function refresh()
    local empty = (eb:GetText() or "") == ""
    if focused then setBorder(C.gold) else setBorder(C.edge) end
    if empty and not focused then hint:Show() else hint:Hide() end
    if not (empty and focused) then caret:Hide() end
  end
  holder:SetScript("OnUpdate", function(_, elapsed)
    if not focused or (eb:GetText() or "") ~= "" then return end
    clock = clock + (type(elapsed) == "number" and elapsed or 0)
    if clock >= 0.5 then
      clock = 0
      on = not on
    end
    if on then caret:Show() else caret:Hide() end
  end)
  eb:SetScript("OnEditFocusGained", function() focused, clock, on = true, 0, true refresh() end)
  eb:SetScript("OnEditFocusLost", function() focused = false refresh() end)
  eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  eb:SetScript("OnTextChanged", function(self)
    local text = self:GetText() or ""
    local _, newlines = text:gsub("\n", "")
    local lines = math.floor(#text / 70) + newlines + 2
    self:SetHeight(math.max(height - 12, lines * 15))
    refresh()
  end)
  sf:SetScrollChild(eb)
  holder:SetScript("OnMouseDown", function() eb:SetFocus() end)
  sf:EnableMouse(true)
  sf:SetScript("OnMouseDown", function() eb:SetFocus() end)
  refresh()
  return eb
end

-- A bordered box.
local function box(parent, fillC, edgeC)
  local f = CreateFrame("Frame", nil, parent)
  f.edge, f.fillTex = edged(f, fillC or C.card, edgeC or C.cardEdge)
  return f
end

local function hline(parent, c, y)
  local t = parent:CreateTexture(nil, "ARTWORK")
  t:SetPoint("TOPLEFT", 0, y or 0)
  t:SetPoint("TOPRIGHT", 0, y or 0)
  t:SetHeight(1)
  setColor(t, c or C.rowLine)
  return t
end

-- Small rounded-look label chip: chip(parent, "Officers", fg, bg, width)
local CHIP = {
  green = { fg = { 0.45, 0.85, 0.52 }, bg = { 0.090, 0.188, 0.114, 1 } },
  gray  = { fg = { 0.553, 0.627, 0.588 }, bg = { 0.114, 0.118, 0.114, 1 } },
  gold  = { fg = { 0.878, 0.706, 0.227 }, bg = { 0.133, 0.118, 0.043, 1 } },
  red   = { fg = { 0.953, 0.627, 0.627 }, bg = { 0.165, 0.086, 0.094, 1 } },
  item  = { fg = { 0.74, 0.80, 0.77 }, bg = { 0.114, 0.118, 0.114, 1 } },
  dark  = { fg = { 0.894, 0.933, 0.906 }, bg = { 0.122, 0.126, 0.122, 1 } },
  ms    = { fg = { 0.45, 0.85, 0.52 }, bg = { 0.082, 0.180, 0.106, 1 } },
  os    = { fg = { 0.74, 0.80, 0.77 }, bg = { 0.114, 0.118, 0.114, 1 } },
  tm    = { fg = { 0.553, 0.627, 0.588 }, bg = { 0.094, 0.098, 0.094, 1 } },
  reserve = { fg = { 0.878, 0.706, 0.227 }, bg = { 0.157, 0.133, 0.047, 1 } },
}
local function chip(parent, text, kind, width)
  local f = CreateFrame("Frame", nil, parent)
  f.bgTex = fill(f, CHIP.gray.bg)
  f.text = label(f, 11, CHIP.gray.fg, "CENTER")
  f.text:SetPoint("CENTER", 0, 0)
  f.fixedW = width or false
  function f:Set(t, k, maxW)
    local s = type(k) == "table" and k or CHIP[k or "gray"] or CHIP.gray
    setColor(self.bgTex, s.bg)
    self.text:SetTextColor(s.fg[1], s.fg[2], s.fg[3])
    self.text:SetText(t or "")
    local wd = self.fixedW or (textWidth(self.text, t) + 20)
    if maxW and wd > maxW then wd = maxW self.text:SetWidth(maxW - 12) self.text:SetWordWrap(false) end
    self:SetSize(wd, 22)
  end
  f:Set(text, kind)
  return f
end

-- Gold on/off switch.
-- Close x for every window: a red square behind a white x on hover.
local CLOSE_HOVER = { 0.62, 0.16, 0.13, 1 }
local function hoverClose(close)
  close.hl = close:CreateTexture(nil, "BACKGROUND")
  close.hl:SetAllPoints()
  setColor(close.hl, CLOSE_HOVER)
  close.hl:Hide()
  close:SetScript("OnEnter", function(self) self.hl:Show() self.x:SetTextColor(1, 1, 1) end)
  close:SetScript("OnLeave", function(self) self.hl:Hide() self.x:SetTextColor(C.muted[1], C.muted[2], C.muted[3]) end)
  return close
end
UI.hoverClose = hoverClose

local function toggle(parent, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(38, 22)
  b.track = b:CreateTexture(nil, "BACKGROUND")
  b.track:SetAllPoints()
  b.knob = b:CreateTexture(nil, "ARTWORK")
  b.knob:SetSize(16, 16)
  b.checked = false
  function b:SetChecked(v)
    self.checked = v and true or false
    setColor(self.track, self.checked and C.gold or { 0.20, 0.21, 0.20, 1 })
    setColor(self.knob, self.checked and C.onGold or C.muted)
    self.knob:ClearAllPoints()
    self.knob:SetPoint(self.checked and "RIGHT" or "LEFT", self.checked and -3 or 3, 0)
  end
  function b:GetChecked() return self.checked end
  b:SetScript("OnClick", function(self)
    if not self:IsEnabled() then return end
    self:SetChecked(not self.checked)
    if onClick then onClick(self) end
  end)
  b.isEnabled = true
  function b:IsEnabled() return self.isEnabled end
  function b:Enable() self.isEnabled = true self:SetAlpha(1) end
  function b:Disable() self.isEnabled = false self:SetAlpha(0.45) end
  b:SetChecked(false)
  return b
end

----------------------------------------------------------------------
-- Dropdowns. Anything you pick from a set of values is a dropdown: a button
-- showing the current choice with a small arrow; clicking it opens the list of
-- choices under it. One shared menu; clicking anywhere else closes it.
-- options: { { value = v, text = "Shown" }, ... }
----------------------------------------------------------------------
local menu
local function closeMenu()
  if menu then menu:Hide() menu.catcher:Hide() menu.owner = nil end
end
local function openMenu(anchor, options, current, onPick)
  if menu and menu:IsShown() and menu.owner == anchor then closeMenu() return end
  if not menu then
    menu = CreateFrame("Frame", "PineappleLootMenu", UIParent)
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    if menu.SetClampedToScreen then menu:SetClampedToScreen(true) end
    edged(menu, C.bg, C.gold)
    outline(menu, C.gold)
    menu.items = {}
    -- an invisible layer over the screen: a click outside the menu closes it
    local cat = CreateFrame("Button", nil, UIParent)
    cat:SetAllPoints(UIParent)
    cat:SetFrameStrata("FULLSCREEN")
    cat:SetScript("OnClick", closeMenu)
    cat:Hide()
    menu.catcher = cat
    menu.hint = label(menu, 10, C.muted, "CENTER")
    menu.hint:SetPoint("BOTTOMLEFT", 0, 5) menu.hint:SetPoint("BOTTOMRIGHT", 0, 5)
    menu:EnableMouseWheel(true)
    menu:SetScript("OnMouseWheel", function(self, delta) if self.scrollBy then self.scrollBy(delta > 0 and -3 or 3) end end)
    UI.menu = menu
    if UISpecialFrames then table.insert(UISpecialFrames, "PineappleLootMenu") end
  end
  -- match the scale of the window the dropdown sits in
  local es, us = tonumber(anchor.GetEffectiveScale and anchor:GetEffectiveScale()), tonumber(UIParent.GetEffectiveScale and UIParent:GetEffectiveScale())
  if es and us and us > 0 then menu:SetScale(es / us) end
  local ROW_H = 24
  local w = tonumber(anchor:GetWidth()) or 120
  for i, o in ipairs(options) do
    local it = menu.items[i]
    if not it then
      it = CreateFrame("Button", nil, menu)
      it:SetHeight(ROW_H)
      it.hl = it:CreateTexture(nil, "BACKGROUND")
      it.hl:SetAllPoints()
      setColor(it.hl, C.btnHi)
      it.hl:Hide()
      it.text = label(it, 13, C.text)
      it.text:SetPoint("LEFT", 10, 0)
      it:SetScript("OnEnter", function(self) self.hl:Show() end)
      it:SetScript("OnLeave", function(self) self.hl:Hide() end)
      menu.items[i] = it
    end
    local on = (o.value == current)
    it.text:SetText(o.text)
    local tc = on and C.gold or C.text
    it.text:SetTextColor(tc[1], tc[2], tc[3])
    w = math.max(w, math.floor(textWidth(it.text, o.text) + 30))
    it.pick = function() closeMenu() onPick(o.value) end
    it:SetScript("OnClick", it.pick)
    if on then menu.at = i end
  end
  -- more than MENU_MAX choices: the mouse wheel scrolls the list
  local MENU_MAX = 16
  local n, vis = #options, math.min(#options, MENU_MAX)
  local first = 0
  local function place()
    for i, it in ipairs(menu.items) do
      it.hl:Hide()
      if i <= n and i > first and i <= first + vis then
        it:ClearAllPoints()
        it:SetPoint("TOPLEFT", 1, -1 - (i - first - 1) * ROW_H)
        it:SetPoint("TOPRIGHT", -1, -1 - (i - first - 1) * ROW_H)
        it:Show()
      else it:Hide() end
    end
    menu.hint:SetText(n > vis and ("Scroll for more (" .. (first + 1) .. "-" .. (first + vis) .. " of " .. n .. ")") or "")
  end
  menu.scrollBy = n > vis and function(d) first = math.max(0, math.min(n - vis, first + d)) place() end or nil
  if menu.at and menu.at > vis then first = math.min(n - vis, menu.at - 3) end
  menu.at = nil
  place()
  menu:SetSize(n > vis and math.max(w, 190) or w, vis * ROW_H + 2 + (n > vis and 20 or 0))
  menu:ClearAllPoints()
  menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
  menu.owner = anchor
  menu.catcher:Show()
  menu:Show()
end

-- Make a button look like a dropdown: text on the left, a small arrow on the right.
function UI.dropArrow(b)
  b.text:ClearAllPoints()
  b.text:SetPoint("LEFT", 10, 0)
  b.text:SetPoint("RIGHT", -22, 0)
  b.text:SetJustifyH("LEFT")
  -- a small down-pointing triangle drawn from 1px lines
  for i = 0, 3 do
    local t = b:CreateTexture(nil, "OVERLAY")
    t:SetSize(7 - i * 2, 1)
    t:SetPoint("CENTER", b, "RIGHT", -12, 2 - i)
    setColor(t, C.muted)
  end
  function b:SetText(t)
    self.text:SetText(t)
    self:SetWidth(math.max(self.minW, math.floor(textWidth(self.text, t) + 40)))
  end
end
UI.openMenu, UI.closeMenu = openMenu, closeMenu

-- getOptions() returns the choices (called each time it opens, so they can change);
-- onPick(value) is called with the chosen value. dd:SetValue(v) shows a value.
local function dropdown(parent, w, h, getOptions, onPick)
  local dd
  dd = button(parent, "", w, h, function(self)
    openMenu(self, getOptions(), self.value, function(v)
      self:SetValue(v)
      if onPick then onPick(v) end
    end)
  end)
  UI.dropArrow(dd)
  function dd:SetValue(v)
    self.value = v
    for _, o in ipairs(getOptions()) do
      if o.value == v then self:SetText(o.text) return end
    end
    self:SetText(v == nil and "" or tostring(v))
  end
  function dd:GetValue() return self.value end
  return dd
end


local QUALITY_RGB = {
  [0] = { 0.62, 0.62, 0.62 }, [1] = { 1, 1, 1 }, [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 },
  [4] = { 0.718, 0.424, 0.941 }, [5] = { 1, 0.5, 0 },
}
-- The item's real quality: the client, then the link's colour, then what was
-- saved the last time the client knew it. Unknown stays neutral (never
-- guessed as epic: a blue shown purple is worse than a plain name).
local function qualityOf(id)
  if not id then return nil end
  local q
  if GetItemInfo then q = select(3, GetItemInfo(id)) end
  if q == nil and PEL.Roll and PEL.Roll.info then
    local info = PEL.Roll.info((PEL.Roll.links and type(id) == "number" and PEL.Roll.links[id]) or id, true)
    q = info and info.quality
  end
  if q == nil and PEL.Roll and PEL.Roll.info then
    -- still unknown: ask the client for it (tooltip scan + load request), then redraw soon
    local info = PEL.Roll.info(id)
    q = info and info.quality
    if q == nil then UI.retryQuality() end
  end
  return q
end
-- Redraw once a second (up to 15 times) while some item colour is still unknown.
-- Skips background timers when no addon window is shown.
local qualityTries, qualityPending = 0, false
function UI.retryQuality()
  if qualityPending or qualityTries >= 15 or not (C_Timer and C_Timer.After) then return end
  if UI.HasVisibleWindow and not UI:HasVisibleWindow() then return end
  qualityPending = true
  qualityTries = qualityTries + 1
  C_Timer.After(1, function()
    qualityPending = false
    if UI.RefreshAll and (not UI.HasVisibleWindow or UI:HasVisibleWindow()) then UI:RefreshAll() end
  end)
end
function UI.resetQualityRetry() qualityTries = 0 qualityPending = false end
local function qualityColor(id)
  return QUALITY_RGB[qualityOf(id) or -1] or C.text
end
local function itemLabel(id)
  local info = id and PEL.Roll and PEL.Roll.info and PEL.Roll.info(id)
  local name = (info and info.name) or ("Item " .. tostring(id))
  return hex(qualityColor(id)) .. name .. "|r"
end
local function itemTexture(id)
  local info = id and PEL.Roll and PEL.Roll.info and PEL.Roll.info(id)
  return (info and info.icon) or "Interface\\Icons\\INV_Misc_QuestionMark"
end
-- Item tooltip on hover. Takes an item id or an item link.
local function showItemTip(owner, ref, anchor)
  if not ref or not GameTooltip then return end
  local link = type(ref) == "string" and ref:find("|H", 1, true) and ref or ("item:" .. tostring(ref))
  GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
  local ok = pcall(GameTooltip.SetHyperlink, GameTooltip, link)
  if ok then GameTooltip:Show() else GameTooltip:Hide() end
end
local function hideTip() if GameTooltip then GameTooltip:Hide() end end
UI.showItemTip = showItemTip

-- A square item icon with a quality-coloured edge.
local function iconBox(parent, size)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(size, size)
  f.edge = f:CreateTexture(nil, "BACKGROUND")
  f.edge:SetAllPoints()
  f.inner = f:CreateTexture(nil, "BORDER")
  f.inner:SetPoint("TOPLEFT", 2, -2)
  f.inner:SetPoint("BOTTOMRIGHT", -2, 2)
  setColor(f.inner, { 0.098, 0.102, 0.098, 1 })
  f.tex = f:CreateTexture(nil, "ARTWORK")
  f.tex:SetPoint("TOPLEFT", 3, -3)
  f.tex:SetPoint("BOTTOMRIGHT", -3, 3)
  if f.tex.SetTexCoord then f.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
  f:EnableMouse(true)
  f:SetScript("OnEnter", function(self) showItemTip(self, self.itemRef) end)
  f:SetScript("OnLeave", hideTip)
  function f:SetItem(id)
    self.itemRef = id
    local c = qualityColor(id)
    setColor(self.edge, { c[1], c[2], c[3], 1 })
    self.tex:SetTexture(itemTexture(id))
  end
  return f
end

-- A table in a bordered card, like the mockups.
--   cols  = { {title, x, width, justify}, ... }
--   row   = { cell1, cell2, ..., stage=true, selected=true, item=itemId, btn={ key={text,fn} } }
--   cell  = "text", or { chip="kind", text="..." }, or { chips={ {text=,kind=}, ... }, text="after" }
--   opts  = { width=, rowH=, icon=true (icon at left, uses row.item), buttons={ {key,x,w,right} } }
local function plainText(s)
  return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

-- Sorting: the choice for each list is kept in db.ui.sort[list] = { key, desc }.
function UI.sortOf(name, key, desc)
  local s = PEL.db and PEL.db.ui and PEL.db.ui.sort and PEL.db.ui.sort[name]
  if type(s) == "table" and s.key then return s.key, s.desc and true or false end
  return key, desc
end
-- No key: back to the order the list opens with.
function UI.setSort(name, key, desc)
  PEL.db.ui = PEL.db.ui or {}
  PEL.db.ui.sort = PEL.db.ui.sort or {}
  PEL.db.ui.sort[name] = key and { key = key, desc = desc and true or false } or nil
  PEL:Fire("SORT", name)
end
-- Sort by value(x); equal values keep the order they came in, and nil goes last both ways.
function UI.sortBy(items, value, desc)
  local v, at = {}, {}
  for i, x in ipairs(items) do v[x], at[x] = value(x), i end
  table.sort(items, function(a, b)
    if v[a] ~= v[b] then
      if v[a] == nil or v[b] == nil then return v[b] == nil end
      if desc then return v[a] > v[b] end
      return v[a] < v[b]
    end
    return at[a] < at[b]
  end)
  return items
end
local function newList(parent, cols, bottom, opts)
  opts = opts or {}
  -- compact: every list is about a quarter shorter per row than its screen asked for
  local rowH = math.max(22, math.floor((opts.rowH or 44) * 0.72 + 0.5))
  local ICON = math.max(16, math.min(28, rowH - 8))
  local ICON_OFF = ICON + 8
  local list = {}
  local totalW = 0
  for _, col in ipairs(cols) do totalW = math.max(totalW, col[2] + col[3]) end
  local card = box(parent, C.card, C.cardEdge)
  card:SetPoint("TOPLEFT", 0, 0)
  if opts.width then
    card:SetPoint("BOTTOMLEFT", 0, bottom or 0)
    card:SetWidth(opts.width)
  else
    card:SetPoint("BOTTOMRIGHT", 0, bottom or 0)
  end
  list.card = card
  for _, col in ipairs(cols) do
    local h = label(card, 11, C.muted, col[4])
    h:SetPoint("TOPLEFT", card, "TOPLEFT", col[2] + 16, -8)
    h:SetWidth(col[3])
    h:SetWordWrap(false)
    setFont(h, 11, true)
    h:SetText(col[1])
    list.heads = list.heads or {}
    list.heads[#list.heads + 1] = { text = h, col = col }
  end
  -- Column headings that sort: keys[i] = { key, first click is descending }. The one in
  -- use is gold with a small arrow; clicking it again turns the order around.
  -- list:Order(items, value) puts the page's items in that order: value(item, key).
  function list:Sortable(name, keys, key0, desc0)
    local hasDefault = false
    for i in ipairs(cols) do if keys[i] and keys[i][1] == key0 then hasDefault = true end end
    function self:Order(items, value)
      self.paintSort()
      local key, desc = UI.sortOf(name, key0, desc0)
      local known
      for i in ipairs(cols) do if keys[i] and keys[i][1] == key then known = true end end
      if known then UI.sortBy(items, function(x) return value(x, key) end, desc) end
      return items
    end
    self.paintSort = function()
      local key, desc = UI.sortOf(name, key0, desc0)
      for i, hd in ipairs(self.heads) do
        if hd.btn then
          local on = keys[i][1] == key
          local c = on and C.gold or C.muted
          hd.text:SetTextColor(c[1], c[2], c[3])
          for k, t in ipairs(hd.arrow) do
            t:SetShown(on)
            t:SetWidth(desc and (9 - k * 2) or (k * 2 - 1))   -- points down for Z-A and newest first
          end
        end
      end
    end
    for i, hd in ipairs(self.heads) do
      if keys[i] then
        local w = math.min(hd.col[3], math.floor(textWidth(hd.text, hd.col[1]) + 18))
        local b = CreateFrame("Button", nil, card)
        b:SetHeight(24)
        b:SetWidth(w)
        if hd.col[4] == "CENTER" then b:SetPoint("TOP", hd.text, "TOP", 0, 7) else b:SetPoint("TOPLEFT", hd.text, "TOPLEFT", 0, 7) end
        hd.btn, hd.arrow = b, {}
        for k = 1, 4 do
          local t = b:CreateTexture(nil, "ARTWORK")
          t:SetPoint("CENTER", b, "RIGHT", -5, 3 - k)
          t:SetHeight(1)
          setColor(t, C.gold)
          hd.arrow[k] = t
        end
        b:SetScript("OnEnter", function() hd.text:SetTextColor(C.text[1], C.text[2], C.text[3]) end)
        b:SetScript("OnLeave", function() list.paintSort() end)
        b:SetScript("OnClick", function()
          local key, desc = UI.sortOf(name, key0, desc0)
          local first = keys[i][2] and true or false
          if key ~= keys[i][1] then key, desc = keys[i][1], first
          elseif desc == first or hasDefault then desc = not desc
          else key = nil end   -- third click: the list's own order, which no heading stands for
          UI.setSort(name, key, desc)
          list.paintSort()
        end)
      end
    end
    self.paintSort()
  end
  local hdrLine = card:CreateTexture(nil, "ARTWORK")
  hdrLine:SetPoint("TOPLEFT", 1, -25)
  hdrLine:SetPoint("TOPRIGHT", -1, -25)
  hdrLine:SetHeight(1)
  setColor(hdrLine, C.rowLine)
  local sf = CreateFrame("ScrollFrame", nil, card)
  sf:SetPoint("TOPLEFT", 1, -26)
  sf:SetPoint("BOTTOMRIGHT", -1, 1)
  sf:EnableMouseWheel(true)
  sf:SetScript("OnMouseWheel", function(self, delta)
    local cur, max = self:GetVerticalScroll(), self:GetVerticalScrollRange()
    if type(cur) ~= "number" or type(max) ~= "number" then return end
    self:SetVerticalScroll(math.max(0, math.min(max, cur - delta * rowH * 2)))
  end)
  local child = CreateFrame("Frame", nil, sf)
  child:SetSize(totalW + 40, 10)
  sf:SetScrollChild(child)
  local pool = {}
  list.onClick = nil
  local MAXCH = 8
  local function make(i)
    local r = {}
    local hit = CreateFrame("Button", nil, child)
    hit:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -((i - 1) * rowH))
    hit:SetPoint("TOPRIGHT", sf, "TOPRIGHT", 0, -((i - 1) * rowH))
    hit:SetHeight(rowH)
    r.bg = hit:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    r.bar = hit:CreateTexture(nil, "ARTWORK")
    r.bar:SetPoint("TOPLEFT")
    r.bar:SetPoint("BOTTOMLEFT")
    r.bar:SetWidth(3)
    r.line = hit:CreateTexture(nil, "ARTWORK")
    r.line:SetPoint("TOPLEFT")
    r.line:SetPoint("TOPRIGHT")
    r.line:SetHeight(1)
    setColor(r.line, C.rowLine)
    hit:SetScript("OnClick", function() if list.onClick then list.onClick(i, list.rowsData and list.rowsData[i]) end end)
    hit:SetScript("OnEnter", function(self)
      if r.kind == "row" and list.onClick then setColor(r.bg, { 0.110, 0.114, 0.110, 1 }) end
      if r.itemRef then showItemTip(self, r.itemRef, opts.tipAnchor) end
    end)
    hit:SetScript("OnLeave", function() setColor(r.bg, r.base or { 0, 0, 0, 0 }) hideTip() end)
    r.hit = hit
    if opts.icon then
      r.icon = iconBox(hit, ICON)
      r.icon:SetPoint("LEFT", 16, 0)
    end
    r.btns = {}
    for _, spec in ipairs(opts.buttons or {}) do
      local b
      b = button(hit, "", spec.w, math.min(24, rowH - 4), function()
        local d = r.cur and r.cur[spec.key]
        if d and d.fn then d.fn(b) end
      end, spec.primary)
      if spec.dropdown and UI.dropArrow then UI.dropArrow(b) end
      if spec.right then b:SetPoint("RIGHT", hit, "RIGHT", spec.x, 0) else b:SetPoint("LEFT", hit, "LEFT", spec.x + 16, 0) end
      r.btns[spec.key] = b
    end
    for c, col in ipairs(cols) do
      local fs = label(hit, 12, C.text, col[4])
      setFont(fs, col[5] == "big" and 14 or 12, true)
      local off = (opts.icon and c == 1) and ICON_OFF or 0
      fs:SetPoint("LEFT", hit, "LEFT", col[2] + 16 + off, 0)
      fs:SetWidth(col[3] - off)
      fs:SetWordWrap(false)
      r[c] = fs
      r["chips" .. c] = {}
    end
    return r
  end
  local function chipsFor(r, c)
    local pool2 = r["chips" .. c]
    return pool2
  end
  function list:Set(rows)
    for i, row in ipairs(rows) do
      pool[i] = pool[i] or make(i)
      local r = pool[i]
      r.kind = row.stage and "stage" or "row"
      r.base = row.stage and { 0.094, 0.098, 0.094, 1 } or (row.selected and C.goldBg or { 0, 0, 0, 0 })
      setColor(r.bg, r.base)
      setColor(r.bar, row.selected and C.gold or { 0, 0, 0, 0 })
      setColor(r.line, i == 1 and { 0, 0, 0, 0 } or C.rowLine)
      r.itemRef = row.item
      if r.icon then if row.item then r.icon:SetItem(row.item) r.icon:Show() else r.icon:Hide() end end
      if #row == 1 and not row.stage then r[1]:SetWidth(math.max(totalW, 600)) end
      for c, col in ipairs(cols) do
        local cell = row[c]
        local fs = r[c]
        local cp = chipsFor(r, c)
        for _, ch in ipairs(cp) do ch:Hide() end
        local textOut = ""
        local used = 0
        r.res = r.res or {}
        if r.res[c] then r.res[c].box:Hide() end
        if type(cell) == "table" and cell.res then
          local rb = r.res[c]
          if not rb then
            rb = {}
            rb.box = box(r.hit, C.rowLine, C.rowLine)
            rb.name = label(rb.box, 13, QUALITY_RGB and { 0.718, 0.424, 0.941 } or C.text)
            setFont(rb.name, 13, true)
            rb.name:SetPoint("LEFT", 10, 0)
            rb.name:SetJustifyV("MIDDLE")
            rb.wk = label(rb.box, 12, C.gold, "RIGHT")
            setFont(rb.wk, 12, true)
            rb.wk:SetPoint("RIGHT", -10, 0)
            -- the reserve box covers the row, so it carries its own tooltip and click
            rb.box:EnableMouse(true)
            rb.box:SetScript("OnEnter", function(self) showItemTip(self, self.itemRef) end)
            rb.box:SetScript("OnLeave", hideTip)
            rb.box:SetScript("OnMouseUp", function(self)
              if list.onItemClick and self.itemRef then list.onItemClick(self.itemRef)
              elseif list.onClick then list.onClick(i, list.rowsData and list.rowsData[i]) end
            end)
            r.res[c] = rb
          end
          rb.box.itemRef = cell.res
          rb.box:ClearAllPoints()
          rb.box:SetPoint("LEFT", r.hit, "LEFT", col[2] + 8, 0)
          rb.box:SetSize(col[3] - 4, rowH - 8)
          rb.name:SetWidth(col[3] - 4 - 64)
          rb.name:SetWordWrap(true)
          rb.name:SetText(itemLabel(cell.res))
          rb.wk:SetText(cell.weeks and (cell.weeks .. (cell.weeks == 1 and " wk" or " wks")) or "")
          rb.box:Show()
          textOut = ""
        elseif type(cell) == "table" and cell.tag then
          textOut = cell.text or ""
          cp[1] = cp[1] or chip(r.hit, "", "green")
          cp[1]:Set(cell.tag, "green")
          cp[1]:ClearAllPoints()
          cp[1]:SetPoint("LEFT", r.hit, "LEFT", col[2] + 16 + textWidth(fs, plainText(textOut)) + 8, 0)
          cp[1]:Show()
          fs:ClearAllPoints()
          fs:SetPoint("LEFT", r.hit, "LEFT", col[2] + 16, 0)
          fs:SetWidth(col[3])
        elseif type(cell) == "table" then
          local list2 = cell.chips or (cell.chip and { { text = cell.text, kind = cell.chip } }) or {}
          local x = col[2] + 16
          for k, spec in ipairs(list2) do
            if k > MAXCH then break end
            cp[k] = cp[k] or chip(r.hit, "", "gray")
            local ch = cp[k]
            ch:Set(spec.text, spec.kind, (col[2] + col[3] - x))
            ch:ClearAllPoints()
            ch:SetPoint("LEFT", r.hit, "LEFT", x, 0)
            ch:Show()
            x = x + ch:GetWidth() + 6
          end
          used = x - (col[2] + 16)
          if cell.chips and cell.text then textOut = cell.text end
          if cell.chip and not cell.chips then textOut = "" end
          fs:ClearAllPoints()
          fs:SetPoint("LEFT", r.hit, "LEFT", col[2] + 16 + used, 0)
          fs:SetWidth(math.max(10, col[3] - used))
        else
          textOut = cell or ""
          fs:ClearAllPoints()
          fs:SetPoint("LEFT", r.hit, "LEFT", col[2] + 16 + ((opts.icon and c == 1) and ICON_OFF or 0), 0)
          fs:SetWidth(col[3] - ((opts.icon and c == 1) and ICON_OFF or 0))
        end
        fs:SetJustifyH(col[4] or "LEFT")   -- a reused row may have been a group header
        if row.stage and c == 1 then
          -- capitals for the words only, not for a colour code around them
          local code, words = tostring(textOut):match("^(|c%x%x%x%x%x%x%x%x)(.-)|r$")
          textOut = (code or hex(C.muted)) .. string.upper(words or textOut) .. "|r"
        end
        if row.stage and c == #cols then
          fs:ClearAllPoints()
          fs:SetPoint("RIGHT", r.hit, "RIGHT", -16, 0)
          fs:SetWidth(160)
          fs:SetJustifyH("RIGHT")
          textOut = row.stageRight and (hex(C.gold) .. string.upper(row.stageRight) .. "|r") or ""
        end
        fs:SetText(textOut)
        fs:Show()
      end
      if row.stage then r[1]:SetWidth(totalW) end
      if #row == 1 and not row.stage then r[1]:SetWidth(math.max(totalW, 600)) end
      r.cur = row.btn
      for key, b in pairs(r.btns) do
        local d = row.btn and row.btn[key]
        if d then b.minW = d.w or b.minW b:SetText(d.text) b:Show() else b:Hide() end
      end
      r.hit:Show()
    end
    for i = #rows + 1, #pool do
      for c = 1, #cols do pool[i][c]:Hide() for _, ch in ipairs(pool[i]["chips" .. c]) do ch:Hide() end end
      pool[i].hit:Hide()
    end
    child:SetHeight(math.max(#rows * rowH + 4, 10))
  end
  return list
end


-- A scrolling stack of cards: item name, a chain of step chips, a note and buttons.
--   card = { item=id, right={text,kind}, steps={ {text,kind}, ... }, note="", buttons={ {text,fn,ghost,danger} }, bad=true }
local function cardList(parent, bottom)
  local CW = 840
  local sf = CreateFrame("ScrollFrame", nil, parent)
  sf:SetPoint("TOPLEFT", 0, 0)
  sf:SetPoint("BOTTOMRIGHT", 0, bottom or 0)
  sf:EnableMouseWheel(true)
  sf:SetScript("OnMouseWheel", function(self, delta)
    local cur, max = self:GetVerticalScroll(), self:GetVerticalScrollRange()
    if type(cur) ~= "number" or type(max) ~= "number" then return end
    self:SetVerticalScroll(math.max(0, math.min(max, cur - delta * 60)))
  end)
  local child = CreateFrame("Frame", nil, sf)
  child:SetSize(CW, 10)
  sf:SetScrollChild(child)
  local pool = {}
  local list = {}
  local function make()
    local c = box(child, C.card, C.cardEdge)
    c:EnableMouse(true)
    c:SetScript("OnEnter", function(self) showItemTip(self, self.itemRef) end)
    c:SetScript("OnLeave", hideTip)
    c.icon = iconBox(c, 22)
    c.icon:SetPoint("TOPLEFT", 10, -7)
    c.title = label(c, 13, C.text)
    c.title:SetPoint("TOPLEFT", 40, -11)
    c.title:SetWidth(520)
    c.title:SetWordWrap(false)
    c.right = chip(c, "", "gold")
    c.right:SetPoint("TOPRIGHT", -10, -7)
    c.steps, c.arrows = {}, {}
    for i = 1, 4 do
      c.steps[i] = chip(c, "", "dark")
      c.arrows[i] = label(c, 11, C.muted, "CENTER")
      c.arrows[i]:SetText("->")
    end
    c.note = label(c, 11, C.muted)
    c.note:SetWidth(700)
    c.note:SetWordWrap(true)
    c.note:SetJustifyV("TOP")
    c.btns = {}
    for i = 1, 3 do
      c.btns[i] = button(c, "", 80, 24, nil)
    end
    return c
  end
  function list:Set(cards)
    local y = 0
    local sw = sf:GetWidth()
    if type(sw) == "number" and sw > 200 then CW = math.floor(sw) end
    child:SetWidth(CW)
    for i, spec in ipairs(cards) do
      pool[i] = pool[i] or make()
      local c = pool[i]
      c:ClearAllPoints()
      c:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y)
      c:SetSize(CW, 100)
      c.title:SetText(spec.item and itemLabel(spec.item) or (spec.title or ""))
      c.itemRef = spec.item
      if spec.item then c.icon:SetItem(spec.item) c.icon:Show() else c.icon:Hide() end
      if spec.right then c.right:Set(spec.right.text, spec.right.kind) c.right:Show() else c.right:Hide() end
      local x = 10
      for k = 1, 4 do
        local s = spec.steps and spec.steps[k]
        local ch, ar = c.steps[k], c.arrows[k]
        if s then
          ch:Set(s.text, s.kind, CW - 20 - (x - 10))
          ch:ClearAllPoints()
          ch:SetPoint("TOPLEFT", x, -34)
          ch:Show()
          x = x + ch:GetWidth() + 6
          if spec.steps[k + 1] then
            ar:ClearAllPoints()
            ar:SetPoint("TOPLEFT", x, -38)
            ar:SetWidth(16)
            ar:Show()
            x = x + 20
          else ar:Hide() end
        else ch:Hide() ar:Hide() end
      end
      local ny = 62
      if spec.note and spec.note ~= "" then
        c.note:ClearAllPoints()
        c.note:SetPoint("TOPLEFT", 10, -ny)
        c.note:SetText(spec.note)
        c.note:Show()
        ny = ny + 16
      else c.note:Hide() end
      local bx = 10
      for k = 1, 3 do
        local b = c.btns[k]
        local bs = spec.buttons and spec.buttons[k]
        if bs then
          b.minW = 80
          b:SetText(bs.text)
          b:ClearAllPoints()
          b:SetPoint("TOPLEFT", bx, -(ny + 2))
          b:SetScript("OnClick", function() if bs.fn then bs.fn() end end)
          local col = bs.danger and C.red or (bs.ghost and C.muted or C.text)
          b.text:SetTextColor(col[1], col[2], col[3])
          b:Show()
          bx = bx + b:GetWidth() + 8
        else b:Hide() end
      end
      local h = ny + ((spec.buttons and #spec.buttons > 0) and 30 or 0) + 4
      c:SetHeight(h)
      setColor(c.edge, spec.bad and C.redEdge or C.line)
      c:Show()
      y = y + h + 6
    end
    for i = #cards + 1, #pool do pool[i]:Hide() end
    child:SetHeight(math.max(y, 10))
  end
  return list
end

local function placeholder(parent, title, text)
  local t = label(parent, 16, C.text)
  t:SetPoint("TOPLEFT", 0, -6)
  t:SetText(title)
  local d = label(parent, 13, C.muted)
  d:SetPoint("TOPLEFT", 0, -34)
  d:SetWidth(640)
  d:SetWordWrap(true)
  d:SetText(text)
  return function() end
end

----------------------------------------------------------------------
-- Settings tab: guild rules (officers only) and personal preferences.
----------------------------------------------------------------------
-- One-line text box.
local function inputBox(parent, w, text)
  local eb = CreateFrame("EditBox", nil, parent)
  eb:SetSize(w, 24)
  edged(eb, C.well, C.edge)
  eb:SetAutoFocus(false)
  eb:SetFont(FONT_REG, 13, "")
  eb:SetTextInsets(8, 8, 0, 0)
  eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  eb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  if text then eb:SetText(text) end
  return eb
end

local function buildSettings(parent, defs)
  local rows = {}
  local y = 0
  local ROW = 40

  -- info banner, as in the Settings mockups (only on pages with guild rules)
  if (defs.rules and #defs.rules > 0) or defs.buttons then
    local bn = box(parent, C.goldBg, C.goldEdge)
    bn:SetPoint("TOPLEFT", 0, 0)
    bn:SetPoint("TOPRIGHT", 0, 0)
    bn:SetHeight(26)
    local t = label(bn, 11, C.gold)
    t:SetPoint("LEFT", 10, 0)
    t:SetText("Only the master looter changes guild rules. Every change is logged and goes to the group automatically.")
    y = 34
  end

  local function heading(text)
    local h = label(parent, 11, C.muted)
    h:SetPoint("TOPLEFT", 2, -y)
    h:SetText(string.upper(text))
    y = y + 16
    return h
  end

  local function card(count)
    local c = box(parent, C.card, C.cardEdge)
    c:SetPoint("TOPLEFT", 0, -y)
    c:SetPoint("TOPRIGHT", 0, -y)
    c:SetHeight(count * ROW + 2)
    y = y + count * ROW + 2 + 10
    return c
  end

  local function addRow(c, idx, def, kind)
    local row = { def = def, kind = kind }
    local top = -(1 + (idx - 1) * ROW)
    if idx > 1 then
      local l = hline(c, C.rowLine, top)
    end
    local holder = CreateFrame("Frame", nil, c)
    holder:SetPoint("TOPLEFT", 0, top)
    holder:SetPoint("TOPRIGHT", 0, top)
    holder:SetHeight(ROW)
    row.name = label(holder, 12, C.text)
    row.name:SetPoint("TOPLEFT", 12, -6)
    row.name:SetText(def.label)
    row.desc = label(holder, 11, C.muted)
    row.desc:SetPoint("TOPLEFT", 12, -22)
    row.desc:SetText(def.desc or "")
    row.tag = chip(holder, "", "gray", 104)
    row.tag:SetPoint("RIGHT", -10, 0)
    if kind == "rule" and def.bool then
      -- an on/off guild rule (master looter only); def.set(on) applies it
      row.check = toggle(holder, function(self)
        if not PEL:CanEditRules() then return end
        def.set(self:GetChecked() and true or false)
      end)
      row.check:SetPoint("RIGHT", -120, 0)
    elseif kind == "rule" then
      row.plus = button(holder, "+", 24, 22, function()
        if not PEL:CanEditRules() then return end
        local cfg = PEL.state.cfg
        cfg[def.key] = math.min(def.max, (cfg[def.key] or def.min) + 1)
        PEL:Audit("setting", { key = def.key, value = cfg[def.key] })
        PEL:Fire("DATA")
      end)
      row.plus:SetPoint("RIGHT", -120, 0)
      row.value = label(holder, 14, C.text, "CENTER")
      row.value:SetPoint("RIGHT", -150, 0)
      row.value:SetWidth(30)
      row.minus = button(holder, "-", 24, 22, function()
        if not PEL:CanEditRules() then return end
        local cfg = PEL.state.cfg
        cfg[def.key] = math.max(def.min, (cfg[def.key] or def.min) - 1)
        PEL:Audit("setting", { key = def.key, value = cfg[def.key] })
        PEL:Fire("DATA")
      end)
      row.minus:SetPoint("RIGHT", -182, 0)
    else
      row.check = toggle(holder, function(self)
        local on = self:GetChecked() and true or false
        if def.set then def.set(on) else PEL.db.settings.prefs[def.key] = on end
        PEL:Fire("PREFS")
      end)
      row.check:SetPoint("RIGHT", -120, 0)
    end
    rows[#rows + 1] = row
  end

  if defs.rules and #defs.rules > 0 then
    heading("Guild rules")
    local c = card(#defs.rules)
    for i, d in ipairs(defs.rules) do addRow(c, i, d, "rule") end
  end
  if defs.prefs and #defs.prefs > 0 then
    heading("Your preferences")
    local c = card(#defs.prefs)
    for i, d in ipairs(defs.prefs) do addRow(c, i, d, "pref") end
  end
  if not (defs.rules and #defs.rules > 0) and not (defs.prefs and #defs.prefs > 0) then
    local note = box(parent, C.goldBg, C.goldEdge)
    note:SetPoint("TOPLEFT", 0, 0)
    note:SetPoint("TOPRIGHT", 0, 0)
    note:SetHeight(46)
    local d = label(note, 13, C.gold)
    d:SetPoint("TOPLEFT", 14, -14)
    d:SetPoint("RIGHT", -14, 0)
    d:SetWordWrap(true)
    d:SetText(defs.note or "No settings here yet.")
  end

  -- Roll buttons (Dec 21): what raiders choose from, top to bottom in rank
  -- order. Everyone keeps their own set and changes it any time; the master
  -- looter's set is the one in use (PEL:ApplyMyRollButtons). Last on the page
  -- because the card grows with the list.
  local btn
  if defs.buttons then
    btn = { rows = {} }
    heading("Roll buttons")
    local note = label(parent, 11, C.muted)
    note:SetPoint("TOPLEFT", 2, -y)
    note:SetText("What raiders choose from. Only the master looter changes them. Top to bottom is rank order.")
    y = y + 18
    local BROW = 32
    local card = box(parent, C.card, C.cardEdge)
    card:SetPoint("TOPLEFT", 0, -y)
    card:SetPoint("TOPRIGHT", 0, -y)
    btn.card, btn.BROW = card, BROW
    local function mine() return R.mine(PEL.db.settings, PEL.state.cfg) end
    local function edit(fn, ...)
      -- master looter only (Brenden, Dec 22), like the other guild rules
      if not PEL:CanEditRules() then if btn.refresh then btn.refresh() end return end
      local ok, why = fn(mine(), ...)
      if ok then
        -- in use straight away while I'm master looter
        if not PEL:ApplyMyRollButtons() then PEL:Fire("DATA") end
      elseif why then
        PEL:Print(why)
      end
      if btn.refresh then btn.refresh() end
    end
    local COUNTS_OPTS = { { value = "MS", text = "MS" }, { value = "OS", text = "OS" }, { value = "TM", text = "TMog" } }
    for i = 1, R.MAX_BUTTONS do
      local r = CreateFrame("Frame", nil, card)
      r:SetPoint("TOPLEFT", 0, -(1 + (i - 1) * BROW))
      r:SetPoint("TOPRIGHT", 0, -(1 + (i - 1) * BROW))
      r:SetHeight(BROW)
      if i > 1 then hline(r, C.rowLine, 0) end
      r.num = label(r, 12, C.muted)
      r.num:SetPoint("LEFT", 12, 0)
      r.num:SetText(tostring(i))
      r.name = inputBox(r, 110)
      r.name:SetHeight(22)
      r.name:SetPoint("LEFT", 32, 0)
      r.name:SetScript("OnEscapePressed", function(self) self:ClearFocus() btn.refresh() end)
      r.name:SetScript("OnEnterPressed", function(self) self:ClearFocus() edit(R.setLabel, r.id, self:GetText()) end)
      r.prefix = label(r, 12, C.muted)
      r.prefix:SetPoint("LEFT", r.name, "RIGHT", 16, 0)
      r.prefix:SetText("/roll")
      r.roll = inputBox(r, 76)   -- "69" or a range like "69-420"
      r.roll:SetHeight(22)
      r.roll:SetJustifyH("CENTER")
      r.roll:SetPoint("LEFT", r.prefix, "RIGHT", 6, 0)
      r.roll:SetScript("OnEscapePressed", function(self) self:ClearFocus() btn.refresh() end)
      r.roll:SetScript("OnEnterPressed", function(self) self:ClearFocus() edit(R.setKindMax, r.id, self:GetText()) end)
      r.cl = label(r, 12, C.muted)
      r.cl:SetPoint("LEFT", r.roll, "RIGHT", 16, 0)
      r.cl:SetText("Counts as")
      r.counts = dropdown(r, 80, 22, function() return COUNTS_OPTS end, function(v) edit(R.setCounts, r.id, v) end)
      r.counts:SetPoint("LEFT", r.cl, "RIGHT", 6, 0)
      r.del = button(r, "Remove", 62, 22, function() edit(R.removeButton, r.id) end)
      r.del:SetPoint("RIGHT", -10, 0)
      r.down = button(r, "Down", 46, 22, function() edit(R.moveButton, r.id, 1) end)
      r.down:SetPoint("RIGHT", r.del, "LEFT", -6, 0)
      r.up = button(r, "Up", 36, 22, function() edit(R.moveButton, r.id, -1) end)
      r.up:SetPoint("RIGHT", r.down, "LEFT", -4, 0)
      btn.rows[i] = r
    end
    btn.foot = CreateFrame("Frame", nil, card)
    btn.foot:SetHeight(34)
    btn.foot:SetPoint("LEFT") btn.foot:SetPoint("RIGHT")
    btn.footLine = hline(btn.foot, C.rowLine, 0)
    btn.addBis = button(btn.foot, "+ Add BiS", 84, 22, function() edit(R.addButton, "BIS") end)
    btn.addBis:SetPoint("LEFT", 32, 0)
    btn.addNew = button(btn.foot, "+ Add button", 100, 22, function() edit(R.addButton) end)
    btn.tag = chip(btn.foot, "", "gray", 104)
    btn.tag:SetPoint("RIGHT", -10, 0)
    btn.hint = label(btn.foot, 11, C.muted)
    btn.hint:SetPoint("LEFT", btn.addNew, "RIGHT", 12, 0)

    btn.refresh = function()
      -- the master looter edits their own set (which is the one in use);
      -- everyone else sees the set in use, locked
      local canEdit = PEL:CanEditRules()
      local cfg = canEdit and mine() or PEL.state.cfg
      local list = R.buttons(cfg)
      local function on(w, yes) if yes then w:Enable() else w:Disable() end end
      for i, r in ipairs(btn.rows) do
        local b = list[i]
        if b then
          r.id = b.id
          if not r.name:HasFocus() then r.name:SetText(b.label) end
          if not r.roll:HasFocus() then r.roll:SetText(R.rollText(b)) end
          r.counts:SetValue(b.counts or "MS")
          if r.name.EnableMouse then r.name:EnableMouse(canEdit) r.roll:EnableMouse(canEdit) end
          if not canEdit then r.name:ClearFocus() r.roll:ClearFocus() end
          local tc = canEdit and C.text or C.muted
          if r.name.SetTextColor then r.name:SetTextColor(tc[1], tc[2], tc[3]) r.roll:SetTextColor(tc[1], tc[2], tc[3]) end
          -- the built-in MS button always counts as MS and can't be removed
          on(r.counts, canEdit and b.id ~= "MS")
          on(r.up, canEdit and i > 1)
          on(r.down, canEdit and i < #list)
          r.del:SetShown(b.id ~= "MS")
          on(r.del, canEdit)
          r:Show()
        else
          r.id = nil
          r:Hide()
        end
      end
      btn.foot:ClearAllPoints()
      btn.foot:SetPoint("TOPLEFT", 0, -(1 + #list * btn.BROW))
      btn.foot:SetPoint("TOPRIGHT", 0, -(1 + #list * btn.BROW))
      card:SetHeight(#list * btn.BROW + 2 + 34)
      local full = #list >= R.MAX_BUTTONS
      local hasBis = R.button(cfg, "BIS") ~= nil
      btn.addBis:SetShown(not hasBis)
      btn.addNew:ClearAllPoints()
      if hasBis then btn.addNew:SetPoint("LEFT", 32, 0) else btn.addNew:SetPoint("LEFT", btn.addBis, "RIGHT", 6, 0) end
      on(btn.addBis, canEdit and not full)
      on(btn.addNew, canEdit and not full)
      btn.addBis:SetShown(canEdit and not hasBis)
      btn.addNew:SetShown(canEdit)
      btn.hint:SetText(not canEdit and "" or full and ("Up to " .. R.MAX_BUTTONS .. " buttons.") or "Type a name, a number or a range like 69-420, then press Enter.")
      btn.tag:Set("Master looter", canEdit and "green" or "red")
    end
  end

  return function()
    if btn then btn.refresh() end
    -- guild rules: only the master looter changes them; everyone else sees them locked
    local canEdit = PEL:CanEditRules()
    for _, row in ipairs(rows) do
      if row.kind == "rule" and row.def.bool then
        row.check:SetChecked(PEL.state.cfg[row.def.key] and true or false)
        if canEdit then row.check:Enable() row.tag:Set("Master looter", "green")
        else row.check:Disable() row.tag:Set("Master looter", "red") end
      elseif row.kind == "rule" then
        row.value:SetText(tostring(PEL.state.cfg[row.def.key] or "?"))
        if canEdit then
          row.minus:Enable(); row.plus:Enable()
          row.tag:Set("Master looter", "green")
        else
          row.minus:Disable(); row.plus:Disable()
          row.tag:Set("Master looter", "red")
        end
      else
        if row.def.get then row.check:SetChecked(row.def.get() and true or false)
        else row.check:SetChecked(PEL.db.settings.prefs[row.def.key] ~= false) end
        row.tag:Set(row.def.staff and "Officers & ML" or "Everyone", "gray")
      end
    end
  end
end

----------------------------------------------------------------------
-- Tab builders. Each takes a parent frame and returns a refresh function.
----------------------------------------------------------------------


-- A button that asks for a second click before doing something big.
-- confirmText: what the button says while it waits for the second click
local function confirmButton(parent, text, w, h, onConfirm, confirmText)
  local b
  local armed = false
  b = button(parent, text, w, h, function()
    if not armed then
      armed = true
      b:SetText(confirmText or "Click again to confirm")
      if C_Timer and C_Timer.After then
        C_Timer.After(5, function() armed = false b:SetText(text) end)
      end
      return
    end
    armed = false
    b:SetText(text)
    onConfirm()
  end)
  return b
end

local function dateText(t) return t and date("%b %d", t) or "—" end
local function kindText(k)
  return ({ RESERVE = "Reserve", MS = "MS", OS = "OS", TM = "TM", DE = "Disenchant" })[k] or tostring(k)
end

local AWARD_VALUE = {
  item = function(e) return itemName(e.item):lower() end,
  player = function(e) return tostring(e.name or ""):lower() end,
  kind = function(e) return kindText(e.kind):lower() end,
  weeks = function(e) return tonumber(e.weeks) or 0 end,
  date = function(e) return tonumber(e.t) or 0 end,
}
-- Awards in the order picked for that list (newest first until something is picked).
function UI.sortedAwards(name)
  local key, desc = UI.sortOf(name, "date", true)
  return UI.sortBy(PEL.Awards:Entries(), AWARD_VALUE[key] or AWARD_VALUE.date, desc)
end
-- Everyone an item can go to: the group first, then the rest of the roster.
function UI.playerOptions(current)
  local out, seen = {}, {}
  local function add(n, note)
    if not n or n == "" or seen[U.fullKey(n)] then return end
    seen[U.fullKey(n)] = true
    local pl = PEL.state.players[n]
    out[#out + 1] = { value = n, text = classColor((pl and pl.class) or PEL.Roll.classOf(n)) .. n .. "|r" .. (note and ("  " .. hex(C.muted) .. note .. "|r") or "") }
  end
  local grouped = IsInGroup and IsInGroup()
  local g = grouped and PEL.Roll.group() or {}
  table.sort(g)
  for _, n in ipairs(g) do add(n) end
  local rest = {}
  for n in pairs(PEL.state.players) do rest[#rest + 1] = n end
  table.sort(rest)
  for _, n in ipairs(rest) do add(n, grouped and "not in group" or nil) end
  if current then add(current) end
  return out
end

-- Open the player list under `anchor` and move an award to whoever is picked.
function UI.pickWinner(anchor, e)
  if not (e and PEL.Awards.canEdit()) then return end
  openMenu(anchor, UI.playerOptions(e.name), e.name, function(v)
    if v ~= e.name then PEL.Awards:ChangeWinner(e, v) PEL:Fire("AWARDS") end
  end)
end

-- What a player wears where an item goes: coloured names, and the item ids.
function UI.wearing(name, equipLoc, worn)
  local G = PEL.Gear
  if not (G and G.slotsFor(equipLoc)) then return hex(C.muted) .. "\226\128\148|r" end
  local ids = G.worn(name, equipLoc, worn)
  if not ids then return hex(C.muted) .. "Gear unknown|r" end
  if #ids == 0 then return hex(C.muted) .. "Nothing in this slot|r" end
  local parts = {}
  for _, id in ipairs(ids) do
    local n, _, q
    if GetItemInfo then n, _, q = GetItemInfo(id) end
    if not n then local info = PEL.Roll.info(id) n, q = info.name, info.quality end
    parts[#parts + 1] = hex(QUALITY_RGB[q or -1] or C.text) .. (n or ("item " .. id)) .. "|r"
  end
  return table.concat(parts, ", "), ids
end

-- Tooltip for worn items: the second ring or trinket beside the first.
function UI.wornTip(owner, ids)
  if not ids or not ids[1] or not GameTooltip then return end
  GameTooltip:SetOwner(owner, "ANCHOR_BOTTOMRIGHT")
  if pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. ids[1]) then GameTooltip:Show() end
  local second = ids[2] and _G.ShoppingTooltip1
  if second then
    second:SetOwner(GameTooltip, "ANCHOR_NONE")
    second:ClearAllPoints()
    second:SetPoint("TOPLEFT", GameTooltip, "TOPRIGHT", 4, 0)
    if pcall(second.SetHyperlink, second, "item:" .. ids[2]) then second:Show() end
  end
end
function UI.wornTipHide()
  if GameTooltip then GameTooltip:Hide() end
  if _G.ShoppingTooltip1 then _G.ShoppingTooltip1:Hide() end
end

-- Past winners of an item, mine plus any the master looter sent with the roll.
function UI.wonList(itemId, extra)
  local out, seen = {}, {}
  for _, src in ipairs({ PEL.Awards.winners(itemId), extra or {} }) do
    for _, w in ipairs(src) do
      local k = U.fullKey(w.name) .. "|" .. tostring(w.t or 0)
      if not seen[k] then seen[k] = true out[#out + 1] = w end
    end
  end
  table.sort(out, function(a, b) return (a.t or 0) > (b.t or 0) end)
  return out
end
-- "Kalaena (Dec 15), Zoid (Nov 30) +2 more". Nil: nobody has won it.
function UI.wonText(list, max)
  if not list or #list == 0 then return nil end
  local parts = {}
  for i = 1, math.min(#list, max or 3) do
    local w = list[i]
    local pl = PEL.state.players[w.name]
    local when = (w.t and w.t > 0) and date(time() - w.t > 300 * 86400 and "%b %d %Y" or "%b %d", w.t) or nil
    parts[#parts + 1] = classColor(pl and pl.class) .. w.name .. "|r" .. (when and (hex(C.muted) .. " (" .. when .. ")|r") or "")
  end
  return table.concat(parts, ", ") .. (#list > #parts and (hex(C.muted) .. " +" .. (#list - #parts) .. " more|r") or "")
end

local function titleCase(s) return s and (s:sub(1, 1) .. s:sub(2):lower()) or "—" end

-- A card behind the paste-and-buttons area at the top of a panel, so it matches the table cards.
local function backing(p, height)
  local t = p:CreateTexture(nil, "BACKGROUND")
  t:SetPoint("TOPLEFT", 0, 0)
  t:SetPoint("TOPRIGHT", 0, 0)
  t:SetHeight(height)
  setColor(t, C.card)
  return t
end

local B = {}

B["reserves/By player"] = function(p)
  local RIGHT_W = 260
  local holder = CreateFrame("Frame", nil, p)
  holder:SetPoint("TOPLEFT", 0, 0)
  holder:SetPoint("BOTTOMRIGHT", -(RIGHT_W + 16), 0)
  local list = newList(holder, { { "Player", 0, 130 }, { "Reserve 1", 130, 175 }, { "Reserve 2", 305, 180 } }, 0, { rowH = 64 })
  list:Sortable("byplayer", { { "name" }, { "1" }, { "2" } }, "name")
  local data = {}

  -- right: stacks
  local stacks = box(p, C.card, C.cardEdge)
  stacks:SetPoint("TOPRIGHT", 0, 0)
  stacks:SetSize(RIGHT_W, 190)
  local st = label(stacks, 12, C.muted)
  st:SetPoint("TOPLEFT", 18, -16)
  st:SetText("MOST RESERVED")
  local lines = {}
  for i = 1, 6 do
    local b = CreateFrame("Button", nil, stacks)
    b:SetSize(RIGHT_W - 36, 24)
    b:SetPoint("TOPLEFT", 18, -38 - (i - 1) * 24)
    b.name = label(b, 13, C.text)
    b.name:SetPoint("LEFT", 0, 0)
    b.name:SetWidth(170)
    b.name:SetWordWrap(false)
    b.count = label(b, 13, C.text, "RIGHT")
    b.count:SetPoint("RIGHT", 0, 0)
    lines[i] = b
  end

  -- right: tooltip
  local tip = box(p, C.well, C.edge)
  tip:SetPoint("TOPRIGHT", stacks, "BOTTOMRIGHT", 0, -12)
  tip:SetSize(RIGHT_W, 220)
  local tt = label(tip, 11, C.muted)
  tt:SetPoint("TOPLEFT", 14, -14)
  tt:SetText("TOOLTIP ON HOVER")
  local tname = label(tip, 15, C.text)
  tname:SetPoint("TOPLEFT", 14, -34)
  tname:SetWidth(RIGHT_W - 28)
  tname:SetWordWrap(false)
  local tsub = label(tip, 12, C.muted)
  tsub:SetPoint("TOPLEFT", 14, -58)
  local tlines = {}
  for i = 1, 7 do
    local l = label(tip, 12, C.text)
    l:SetPoint("TOPLEFT", 14, -80 - (i - 1) * 18)
    l:SetWidth(120)
    l:SetWordWrap(false)
    local r2 = label(tip, 12, C.gold, "RIGHT")
    r2:SetPoint("TOPRIGHT", -14, -80 - (i - 1) * 18)
    tlines[i] = { l = l, r = r2 }
  end
  local chosen

  local function showTip(id)
    chosen = id
    if not id then
      tname:SetText(hex(C.muted) .. "Pick an item|r") tsub:SetText("")
      for _, t in ipairs(tlines) do t.l:SetText("") t.r:SetText("") end
      return
    end
    tname:SetText(itemLabel(id))
    local names = {}
    for name, items in pairs(PEL.state.active) do if items[id] then names[#names + 1] = name end end
    table.sort(names, function(a, b)
      local wa, wb = R.weeksFor(PEL.state, a, id), R.weeksFor(PEL.state, b, id)
      if wa ~= wb then return wa > wb end
      return a < b
    end)
    tsub:SetText("Reserved by " .. #names .. " \194\183 most weeks first")
    for i, t in ipairs(tlines) do
      local n = names[i]
      if n then
        local wk = R.weeksFor(PEL.state, n, id)
        local lo, hi = R.rollRange(wk, PEL.state.cfg)
        t.l:SetText(classColor(PEL.state.players[n] and PEL.state.players[n].class) .. n .. "|r")
        t.r:SetText(wk .. (wk == 1 and " wk" or " wks") .. " \194\183 " .. lo .. "\226\128\147" .. hi)
      else
        t.l:SetText("") t.r:SetText("")
      end
    end
  end

  list.onClick = function(i)
    local d = data[i]
    if d and d.first then showTip(d.first) end
  end
  list.onItemClick = function(id) showTip(id) end
  for _, b in ipairs(lines) do
    b:SetScript("OnClick", function(self) if self.id then showTip(self.id) end end)
    b:SetScript("OnEnter", function(self) if self.id then showItemTip(self, self.id) end end)
    b:SetScript("OnLeave", hideTip)
  end
  -- the item name in the side panel shows the game tooltip too
  local tnameHit = CreateFrame("Frame", nil, tip)
  tnameHit:SetPoint("TOPLEFT", 14, -30)
  tnameHit:SetSize(RIGHT_W - 28, 24)
  tnameHit:EnableMouse(true)
  tnameHit:SetScript("OnEnter", function(self) if chosen then showItemTip(self, chosen) end end)
  tnameHit:SetScript("OnLeave", hideTip)

  return function()
    local rows, d = {}, {}
    local counts = {}
    local names = list:Order(U.sortedKeys(PEL.state.players), function(n, key)
      if key == "name" then return n:lower() end
      local id = activeItems(n)[tonumber(key)]
      return id and itemName(id):lower() or nil
    end)
    for _, name in ipairs(names) do
      local pl = PEL.state.players[name]
      local ids = activeItems(name)
      local me = PEL.db.settings.prefs.highlightMine ~= false and PEL:Canonical(UnitName("player")) == name
      local function chipFor(id)
        if not id then return hex(C.muted) .. "\226\128\148|r" end
        counts[id] = (counts[id] or 0) + 1
        local wk = R.weeksFor(PEL.state, name, id)
        return { res = id, weeks = PEL.db.settings.prefs.showWeeks ~= false and wk or nil }
      end
      rows[#rows + 1] = {
        (me and hex(C.gold) .. "> |r" or "") .. classColor(pl.class) .. name .. "|r", chipFor(ids[1]), chipFor(ids[2]),
      }
      d[#d + 1] = { first = ids[1] }
    end
    if #rows == 0 then rows[1] = { hex(C.muted) .. "No reserves yet. Import a Softres.it string on the Import tab.|r" } end
    data = d
    list:Set(rows)
    -- stacks, most reserved first
    local ids = {}
    for id in pairs(counts) do ids[#ids + 1] = id end
    table.sort(ids, function(a, b) if counts[a] ~= counts[b] then return counts[a] > counts[b] end return a < b end)
    for i, b in ipairs(lines) do
      local id = ids[i]
      b.id = id
      if id then
        b.name:SetText(itemLabel(id))
        b.count:SetText(counts[id] .. (counts[id] == 1 and " reserve" or " reserves"))
        b:Show()
      else
        b:Hide()
      end
    end
    if not chosen or not counts[chosen] then showTip(ids[1]) else showTip(chosen) end
  end
end

-- One row per player: what they've won, newest first, each item with its tooltip.
-- Read-only for everyone; awards are edited on All awards, plus ones on Plus ones.
B["dist/Last wins"] = function(p)
  local ROW_H, NAME_W, PILL_W, PILLS = 52, 150, 192, 3
  local card = box(p, C.card, C.cardEdge)
  card:SetPoint("TOPLEFT", 0, 0)
  card:SetPoint("BOTTOMRIGHT", 0, 0)
  local hName = label(card, 12, C.muted)
  hName:SetPoint("TOPLEFT", 16, -13)
  setFont(hName, 12, true)
  hName:SetText("Player")
  local hWon = label(card, 12, C.muted)
  hWon:SetPoint("TOPLEFT", NAME_W + 16, -13)
  setFont(hWon, 12, true)
  hWon:SetText("Won (newest first)")
  -- players by name, or whoever won something most recently on top
  local sortBtns = {}
  for i, o in ipairs({ { "date", "Newest win", 92 }, { "name", "Name", 60 } }) do
    local b = button(card, o[2], o[3], 20, function() UI.setSort("lastwins", o[1], o[1] == "date") end)
    setFont(b.text, 11, true)
    if i == 1 then b:SetPoint("TOPRIGHT", -12, -8) else b:SetPoint("RIGHT", sortBtns.date, "LEFT", -6, 0) end
    sortBtns[o[1]] = b
  end
  local sl = label(card, 12, C.muted)
  sl:SetPoint("RIGHT", sortBtns.name, "LEFT", -10, 0)
  sl:SetText("Sort by")
  hline(card, C.rowLine, -37)
  local sf = CreateFrame("ScrollFrame", nil, card)
  sf:SetPoint("TOPLEFT", 1, -26)
  sf:SetPoint("BOTTOMRIGHT", -1, 1)
  sf:EnableMouseWheel(true)
  sf:SetScript("OnMouseWheel", function(self, delta)
    local cur, max = self:GetVerticalScroll(), self:GetVerticalScrollRange()
    if type(cur) ~= "number" or type(max) ~= "number" then return end
    self:SetVerticalScroll(math.max(0, math.min(max, cur - delta * ROW_H * 2)))
  end)
  local child = CreateFrame("Frame", nil, sf)
  child:SetSize(NAME_W + PILLS * PILL_W + 140, 10)
  sf:SetScrollChild(child)
  local empty = label(card, 13, C.muted)
  empty:SetPoint("TOPLEFT", 16, -54)
  empty:SetText("No wins yet. Awards show up here.")

  local KIND_HEX = { RESERVE = C.gold, MS = C.green, OS = { 0.61, 0.76, 0.90 }, TM = { 0.78, 0.61, 0.90 } }
  local pool = {}
  local function makeRow(i)
    local r = CreateFrame("Frame", nil, child)
    r:SetPoint("TOPLEFT", 0, -((i - 1) * ROW_H))
    r:SetPoint("TOPRIGHT", sf, "TOPRIGHT", 0, -((i - 1) * ROW_H))
    r:SetHeight(ROW_H)
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    setColor(r.bg, { 0, 0, 0, 0 })
    r.line = r:CreateTexture(nil, "ARTWORK")
    r.line:SetPoint("TOPLEFT") r.line:SetPoint("TOPRIGHT") r.line:SetHeight(1)
    setColor(r.line, i == 1 and { 0, 0, 0, 0 } or C.rowLine)
    r.name = label(r, 13, C.text)
    setFont(r.name, 13, true)
    r.name:SetPoint("TOPLEFT", 16, -10)
    r.name:SetWidth(NAME_W - 20)
    r.name:SetWordWrap(false)
    r.sub = label(r, 11, C.muted)
    r.sub:SetPoint("TOPLEFT", 16, -28)
    r.sub:SetWidth(NAME_W - 20)
    r.sub:SetWordWrap(false)
    r.more = label(r, 12, C.muted)
    r.more:SetPoint("LEFT", NAME_W + 16 + PILLS * PILL_W, 0)
    r.pills = {}
    for k = 1, PILLS do
      local pl = CreateFrame("Frame", nil, r)
      pl:SetSize(PILL_W - 10, ROW_H - 12)
      pl:SetPoint("LEFT", NAME_W + 16 + (k - 1) * PILL_W, 0)
      pl:EnableMouse(true)
      pl.icon = iconBox(pl, 30)
      pl.icon:SetPoint("LEFT", 0, 0)
      pl.name = label(pl, 13, C.text)
      pl.name:SetPoint("TOPLEFT", 38, -3)
      pl.name:SetWidth(PILL_W - 52)
      pl.name:SetWordWrap(false)
      pl.meta = label(pl, 11, C.muted)
      pl.meta:SetPoint("TOPLEFT", 38, -21)
      pl.meta:SetWidth(PILL_W - 52)
      pl.meta:SetWordWrap(false)
      pl:SetScript("OnEnter", function(self) if self.item then showItemTip(self, self.item) end end)
      pl:SetScript("OnLeave", hideTip)
      r.pills[k] = pl
    end
    return r
  end

  return function()
    -- every non-void award, grouped by player, newest first (Entries is newest first)
    local byPlayer, order = {}, {}
    for _, e in ipairs(PEL.Awards:Entries()) do
      if not byPlayer[e.name] then byPlayer[e.name] = {} order[#order + 1] = e.name end
      table.insert(byPlayer[e.name], e)
    end
    table.sort(order)
    local by = UI.sortOf("lastwins", "name", false)
    if by == "date" then UI.sortBy(order, function(n) return byPlayer[n][1].t or 0 end, true) end
    for k, b in pairs(sortBtns) do b.tone = (k == by) and "active" or nil b:Enable() end
    for i, name in ipairs(order) do
      local r = pool[i] or makeRow(i)
      pool[i] = r
      local pl = PEL.state.players[name]
      r.name:SetText(classColor(pl and pl.class) .. name .. "|r")
      local list = byPlayer[name]
      r.sub:SetText(#list == 1 and "1 item" or (#list .. " items"))
      for k, pill in ipairs(r.pills) do
        local e = list[k]
        if e then
          pill.item = e.item
          pill.icon:SetItem(e.item)
          pill.name:SetText(itemLabel(e.item))
          pill.meta:SetText(hex(KIND_HEX[e.kind] or C.muted) .. kindText(e.kind) .. "|r  " .. dateText(e.t))
          pill:Show()
        else
          pill.item = nil
          pill:Hide()
        end
      end
      r.more:SetText(#list > PILLS and ("+" .. (#list - PILLS) .. " more") or "")
      r:Show()
    end
    for i = #order + 1, #pool do pool[i]:Hide() end
    child:SetHeight(math.max(#order * ROW_H + 4, 10))
    empty:SetShown(#order == 0)
  end
end

-- Every roll made on an awarded item: pick an award on the left, its rolls show
-- on the right in the order the loot went. Read only, for everyone.
B["dist/Roll history"] = function(p)
  local CH = { RES = hex(C.gold) .. "Reserve|r", MS = hex(C.green) .. "MS|r", OS = "|cff9cc3e6OS|r", TM = "|cffc79be6Transmog|r", PASS = hex(C.muted) .. "Pass|r" }
  -- any other button (BiS or one added in Settings > Roll): its name, coloured by what it counts as
  local function choiceHex(id)
    local counts = R.countsOf(PEL.state.cfg, id)
    local text = R.button(PEL.state.cfg, id) and R.labelOf(PEL.state.cfg, id) or tostring(id)
    if counts == "OS" then return "|cff9cc3e6" .. text .. "|r" end
    if counts == "TM" then return "|cffc79be6" .. text .. "|r" end
    return hex(C.green) .. text .. "|r"
  end
  local left = CreateFrame("Frame", nil, p)
  left:SetPoint("TOPLEFT", 0, 0)
  left:SetPoint("BOTTOMLEFT", 0, 34)
  left:SetWidth(410)
  -- Winner moved left and Date widened: in game the date was cut off (Dec 22)
  local awards = newList(left, { { "Item", 0, 175 }, { "Winner", 180, 120 }, { "Date", 310, 80 } }, 0, { rowH = 44, icon = true })
  awards:Sortable("rollhistory", { { "item" }, { "player" }, { "date", true } }, "date", true)
  local right = CreateFrame("Frame", nil, p)
  right:SetPoint("TOPLEFT", left, "TOPRIGHT", 12, 0)
  right:SetPoint("BOTTOMRIGHT", 0, 34)
  local rolls = newList(right, { { "#", 0, 24 }, { "Player", 28, 130 }, { "Choice", 162, 100 }, { "Roll", 266, 100 } }, 0, { rowH = 30 })
  local foot = label(p, 12, C.muted)
  foot:SetPoint("BOTTOMLEFT", 0, 6)
  foot:SetText("Rolls are kept from now on; older awards have none. A red roll was out of range and didn't count.")
  local selected, shown = nil, {}
  awards.onClick = function(i) if shown[i] then selected = shown[i].id PEL:Fire("AWARDS") end end

  local function refresh()
    shown = {}
    awards.paintSort()
    local rows = {}
    for _, e in ipairs(UI.sortedAwards("rollhistory")) do
      if type(e.rolls) == "table" and #e.rolls > 0 then
        shown[#shown + 1] = e
        if selected == nil then selected = e.id end
        local pl = PEL.state.players[e.name]
        rows[#rows + 1] = { itemLabel(e.item), classColor(pl and pl.class) .. e.name .. "|r", date and date("%b %d", e.t or 0) or "",
                            item = e.item, selected = (e.id == selected) }
      end
    end
    if #rows == 0 then rows[1] = { hex(C.muted) .. "No roll history yet.|r" } end
    awards:Set(rows)
    local cur
    for _, e in ipairs(shown) do if e.id == selected then cur = e end end
    local out, n, lastStage = {}, 0, nil
    for _, r in ipairs(cur and cur.rolls or {}) do
      if r.c ~= "PASS" and r.s and r.s ~= lastStage then
        out[#out + 1] = { stage = true, "", hex({ 0.66, 0.58, 0.33 }) .. PEL.Roll.stageName(r.s) .. "|r" }
        lastStage = r.s
      elseif r.c == "PASS" and lastStage ~= "PASS" then
        out[#out + 1] = { stage = true, "", hex(C.muted) .. "Passed|r" }
        lastStage = "PASS"
      end
      local pl = PEL.state.players[r.n]
      local won = cur and r.n == cur.name
      local rollText = ""
      if r.r then
        local col = won and C.gold or (r.ok and C.text or C.red)
        rollText = hex(col) .. r.r .. "|r " .. hex(C.muted) .. (r.lo or "?") .. "-" .. (r.hi or "?") .. "|r"
      elseif r.c ~= "PASS" then rollText = hex(C.muted) .. "no roll|r" end
      if r.c ~= "PASS" then n = n + 1 end
      out[#out + 1] = { r.c ~= "PASS" and tostring(n) or "", classColor(pl and pl.class) .. r.n .. "|r" .. (won and (hex(C.gold) .. "  won|r") or ""),
                        CH[r.c] or choiceHex(r.c), rollText, selected = won }
    end
    if #out == 0 then out[1] = { "", hex(C.muted) .. "Pick an award.|r" } end
    rolls:Set(out)
  end
  PEL:On("AWARDS", refresh)
  return refresh
end

B["dist/All awards"] = function(p)
  local filter = "All"
  local editing, adding   -- the award being edited, or true when adding
  local holder = CreateFrame("Frame", nil, p)
  local list = newList(holder, { { "Item", 62, 250 }, { "Player", 320, 130 }, { "Type", 450, 90 }, { "Weeks used", 540, 90 }, { "Date", 640, 80 } }, 0,
    { rowH = 52, icon = true, buttons = { { key = "edit", x = -16, w = 56, right = true }, { key = "who", x = 316, w = 126, dropdown = true } } })
  -- Totals: one row per player, a column per win type (the full list is under each type)
  local SUM_KINDS = { { "RESERVE", "Reserve" }, { "MS", "MS" }, { "OS", "OS" }, { "TM", "TM" }, { "DE", "DE" } }
  local sumCols = { { "Player", 0, 200 } }
  for i, k in ipairs(SUM_KINDS) do sumCols[#sumCols + 1] = { k[2], 220 + (i - 1) * 90, 70, "CENTER" } end
  sumCols[#sumCols + 1] = { "Total", 220 + #SUM_KINDS * 90, 70, "CENTER" }
  local sumList = newList(holder, sumCols, 0, { rowH = 40 })
  list:Sortable("awards", { { "item" }, { "player" }, { "kind" }, { "weeks", true }, { "date", true } }, "date", true)
  local sumKeys = { { "name" } }
  for _, k in ipairs(SUM_KINDS) do sumKeys[#sumKeys + 1] = { k[1], true } end
  sumKeys[#sumKeys + 1] = { "total", true }
  sumList:Sortable("totals", sumKeys, "total", true)

  -- filter chips
  local fl = label(p, 13, C.muted)
  fl:SetPoint("TOPLEFT", 0, -8)
  fl:SetText("Filter")
  local chips, prev = {}, nil
  for _, name in ipairs({ "All", "Reserve", "MS", "OS", "TM", "DE", "Totals" }) do
    local b = button(p, name, name == "Reserve" and 70 or name == "Totals" and 66 or 46, 26, function() filter = name PEL:Fire("AWARDS") end)
    if prev then b:SetPoint("LEFT", prev, "RIGHT", 6, 0) else b:SetPoint("LEFT", fl, "RIGHT", 12, 0) end
    chips[name] = b
    prev = b
  end
  local addBtn = button(p, "Add award", 100, 26, function() adding = true editing = nil PEL:Fire("AWARDS") end)
  addBtn:SetPoint("TOPRIGHT", 0, -2)
  -- Clear all (Dec 22): voids every award, same rule as Add award
  local clearAll = confirmButton(p, "Clear all...", 110, 26, function()
    local ok, n = PEL.Awards:ClearAwards()
    if ok then PEL:Print("Cleared " .. n .. (n == 1 and " award." or " awards.")) end
    editing, adding = nil, nil
    PEL:Fire("AWARDS")
  end)
  clearAll:SetPoint("RIGHT", addBtn, "LEFT", -8, 0)
  local exportBtn = button(p, "Export", 76, 26, function() UI:OpenExport() end)
  exportBtn:SetPoint("RIGHT", clearAll, "LEFT", -8, 0)
  clearAll.text:SetTextColor(C.red[1], C.red[2], C.red[3])

  local foot = label(p, 12, C.muted)
  foot:SetText("Click a column heading to sort. To change who won something, click the winner's name. Winning a reserve uses up its weeks. Every edit is logged.")

  -- editing card
  local card = box(p, C.bg, C.outer)
  card:SetPoint("BOTTOMLEFT", 0, 0)
  card:SetPoint("BOTTOMRIGHT", 0, 0)
  card:SetHeight(150)
  local ct = label(card, 12, C.muted)
  ct:SetPoint("TOPLEFT", 18, -14)
  local cn = label(card, 12, C.muted, "RIGHT")
  cn:SetPoint("TOPRIGHT", -18, -14)
  cn:SetText("Changes are logged and go to the group automatically")
  local function field(x, w, cap)
    local l = label(card, 12, C.muted)
    l:SetPoint("TOPLEFT", x, -38)
    l:SetText(cap)
    local box2 = inputBox(card, w)
    box2:SetPoint("TOPLEFT", x, -56)
    return box2
  end
  local pl0 = label(card, 12, C.muted)
  pl0:SetPoint("TOPLEFT", 18, -38)
  pl0:SetText("Winner")
  local fWho = dropdown(card, 130, 24, function() return UI.playerOptions(editing and editing.name) end)
  fWho:SetPoint("TOPLEFT", 18, -56)
  local fItem = field(190, 120, "Item ID")
  local kindBtn = dropdown(card, 100, 24, function()
    local o = {}
    for _, k in ipairs(PEL.Awards.KINDS) do o[#o + 1] = { value = k, text = kindText(k) } end
    return o
  end)
  kindBtn:SetValue("MS")
  local kl = label(card, 12, C.muted)
  kl:SetPoint("TOPLEFT", 322, -38)
  kl:SetText("Type")
  kindBtn:SetPoint("TOPLEFT", 322, -56)
  local dl = label(card, 12, C.muted)
  dl:SetPoint("TOPLEFT", 430, -38)
  dl:SetText("Date")
  local dateTxt = label(card, 13, C.text)
  dateTxt:SetPoint("TOPLEFT", 430, -62)
  local save = button(card, "Save", 90, 34, function()
    if not PEL.Awards.canEdit() then return end
    if adding then
      local id = tonumber(fItem:GetText())
      if not id then PEL:Print("Enter an item id.") return end
      if not fWho:GetValue() then PEL:Print("Pick a player.") return end
      local e, err = PEL.Awards:Add(fWho:GetValue(), id, kindBtn:GetValue())
      if not e then PEL:Print("Could not add: " .. tostring(err)) return end
    elseif editing then
      PEL.Awards:Change(editing, fWho:GetValue() or editing.name, kindBtn:GetValue())
    end
    editing, adding = nil, nil
    PEL:Fire("AWARDS")
  end, true)
  save:SetPoint("BOTTOMLEFT", 18, 16)
  local cancel = button(card, "Cancel", 90, 34, function() editing, adding = nil, nil PEL:Fire("AWARDS") end)
  cancel:SetPoint("LEFT", save, "RIGHT", 8, 0)
  local void = confirmButton(card, "Remove award", 150, 34, function()
    if editing then PEL.Awards:Void(editing) end
    editing, adding = nil, nil
    PEL:Fire("AWARDS")
  end)
  void:SetPoint("BOTTOMRIGHT", -18, 16)
  void.text:SetTextColor(C.red[1], C.red[2], C.red[3])

  local shownFor

  return function()
    if PEL.UI.pendingEdit then editing = PEL.UI.pendingEdit adding = nil PEL.UI.pendingEdit = nil end
    -- everyone reads this page; only the master looter adds, edits or removes
    local officer = PEL.Awards.canEdit()
    local soloEdit = officer and not (IsInGroup and IsInGroup())
    cn:SetText(soloEdit and (hex(C.gold) .. "Editing solo — export (PXL1:) in Export & Sync to share with the guild|r")
      or "Changes are logged and go to the group automatically")
    if not officer then editing, adding = nil, nil end
    local open = officer and (editing or adding)
    -- layout depends on whether the card is showing
    holder:ClearAllPoints()
    holder:SetPoint("TOPLEFT", 0, -40)
    holder:SetPoint("BOTTOMRIGHT", 0, open and 166 or 34)
    foot:ClearAllPoints()
    foot:SetPoint("BOTTOMLEFT", 0, open and 166 - 24 or 6)
    if open then card:Show() foot:Hide() else card:Hide() foot:Show() end
    for name, b in pairs(chips) do
      b.primary = (name == filter)
      setColor(b.fillTex, b.primary and C.gold or C.btn)
      setColor(b.edge, b.primary and C.gold or C.edge)
      local c = b.primary and C.onGold or C.text
      b.text:SetTextColor(c[1], c[2], c[3])
    end
    if officer then addBtn:Show() addBtn:Enable() else addBtn:Hide() end
    local canClear = officer and #PEL.Awards:Entries() > 0
    clearAll:SetShown(canClear)
    exportBtn:SetShown(PEL.Sync.canExport())
    exportBtn:ClearAllPoints()
    if canClear then exportBtn:SetPoint("RIGHT", clearAll, "LEFT", -8, 0)
    elseif officer then exportBtn:SetPoint("RIGHT", addBtn, "LEFT", -8, 0)
    else exportBtn:SetPoint("TOPRIGHT", 0, -2) end
    -- fill the card only when it opens, so an update arriving mid-edit keeps your choices
    local target = open and (adding and "add" or editing) or nil
    if open and target ~= shownFor then
      if adding then
        ct:SetText("ADD AWARD")
        void:Hide()
        dateTxt:SetText("Today")
        kindBtn:SetValue("MS")
        fWho:SetValue(nil)
      else
        ct:SetText("EDITING AWARD")
        void:Show()
        fWho:SetValue(editing.name)
        fItem:SetText(tostring(editing.item or ""))
        kindBtn:SetValue(editing.kind or "MS")
        dateTxt:SetText(dateText(editing.t))
      end
    end
    shownFor = target
    if not open then closeMenu() end
    if filter == "Totals" then
      list.card:Hide() sumList.card:Show()
      local by, names = {}, {}
      for _, e in ipairs(PEL.Awards:Entries()) do
        local t = by[e.name]
        if not t then t = { total = 0 } by[e.name] = t names[#names + 1] = e.name end
        t[e.kind] = (t[e.kind] or 0) + 1
        t.total = t.total + 1
      end
      sumList.paintSort()
      table.sort(names)
      local skey, sdesc = UI.sortOf("totals", "total", true)
      UI.sortBy(names, function(n) if skey == "name" then return n:lower() end return by[n][skey] or 0 end, sdesc)
      local srows = {}
      for _, n in ipairs(names) do
        local pl = PEL.state.players[n]
        local row = { classColor(pl and pl.class) .. n .. "|r" }
        for _, k in ipairs(SUM_KINDS) do
          local c = by[n][k[1]] or 0
          row[#row + 1] = c > 0 and tostring(c) or (hex(C.muted) .. "\226\128\148|r")
        end
        row[#row + 1] = hex(C.gold) .. by[n].total .. "|r"
        srows[#srows + 1] = row
      end
      if #srows == 0 then srows[1] = { hex(C.muted) .. "No awards yet.|r" } end
      sumList:Set(srows)
      return
    end
    list.card:Show() sumList.card:Hide()
    list.paintSort()
    local rows = {}
    for _, e in ipairs(UI.sortedAwards("awards")) do
      local kindOk = filter == "All" or (filter == "Reserve" and e.kind == "RESERVE") or (filter == e.kind)
      if kindOk then
        local pl = PEL.state.players[e.name]
        local ck = ({ RESERVE = "reserve", MS = "ms", OS = "os", TM = "tm" })[e.kind] or "gray"
        local row = { itemLabel(e.item), classColor(pl and pl.class) .. e.name .. "|r",
                      { chip = ck, text = kindText(e.kind) },
                      (e.weeks or 0) > 0 and (e.weeks .. " wks") or hex(C.muted) .. "\226\128\148|r", dateText(e.t), item = e.item }
        if officer then
          -- the winner is a dropdown: pick someone else and it's done
          row[2] = ""
          row.btn = { edit = { text = "Edit", fn = function() editing = e adding = nil PEL:Fire("AWARDS") end },
                      who = { text = classColor(pl and pl.class) .. e.name .. "|r", fn = function(btn) UI.pickWinner(btn, e) end } }
        end
        rows[#rows + 1] = row
      end
    end
    if #rows == 0 then rows[1] = { hex(C.muted) .. "No awards yet.|r" } end
    list:Set(rows)
  end
end

B["dist/Plus ones"] = function(p)
  local holder = CreateFrame("Frame", nil, p)
  holder:SetPoint("TOPLEFT", 0, 0)
  holder:SetPoint("BOTTOMRIGHT", 0, 96)
  local list = newList(holder, { { "Player", 0, 180 }, { "+1 armor", 200, 120 }, { "", 232, 40, "CENTER" }, { "+1 weapon", 370, 120 }, { "", 402, 40, "CENTER" },
                                { "+1 off spec", 540, 120 }, { "", 572, 40, "CENTER" } }, 0,
    { rowH = 50, buttons = {
      { key = "am", x = 200, w = 32 }, { key = "ap", x = 272, w = 32 },
      { key = "wm", x = 370, w = 32 }, { key = "wp", x = 442, w = 32 },
      { key = "om", x = 540, w = 32 }, { key = "op", x = 612, w = 32 },
      { key = "rs", x = -16, w = 110, right = true } } })
  list:Sortable("plusones", { { "name" }, { "armor", true }, nil, { "weapon", true }, nil, { "os", true } }, "name")
  -- After a - or + the rows stay where they are until you sort again or come back to
  -- this page, so a second click can't land on somebody else.
  local frozen
  PEL:On("SORT", function(name) if name == "plusones" then frozen = nil end end)
  holder:SetScript("OnShow", function() frozen = nil end)
  local reset = box(p, C.bg, C.redEdge)
  reset:SetPoint("BOTTOMLEFT", 0, 0)
  reset:SetPoint("BOTTOMRIGHT", 0, 0)
  reset:SetHeight(80)
  local rt = label(reset, 14, C.text)
  rt:SetPoint("TOPLEFT", 18, -14)
  rt:SetText("Reset Everyone's Wins")
  local rd = label(reset, 12, C.muted)
  rd:SetPoint("TOPLEFT", 18, -36)
  rd:SetWidth(470)
  rd:SetWordWrap(true)
  rd:SetJustifyV("TOP")
  rd:SetText("Wins and plus ones also reset by themselves every " .. U.resetText() .. ". This clears them now. Reserve weeks are never touched. Only the master looter can do this.")
  local nt = confirmButton(reset, "Reset all...", 150, 40, function() PEL.Awards:NewTier() end)
  nt:SetPoint("RIGHT", -18, 0)
  nt.text:SetTextColor(C.red[1], C.red[2], C.red[3])

  return function()
    -- everyone reads this page; only the master looter changes plus ones or resets
    local officer = PEL.Awards.canEdit()
    holder:ClearAllPoints()
    holder:SetPoint("TOPLEFT", 0, 0)
    holder:SetPoint("BOTTOMRIGHT", 0, officer and 96 or 0)
    reset:SetShown(officer)
    local rows = {}
    local FIELD = { armor = "msArmor", weapon = "msWeapon", os = "os" }
    local names = U.sortedKeys(PEL.state.players)
    if frozen then
      list.paintSort()
      UI.sortBy(names, function(n) return frozen[n] end)
    else
      list:Order(names, function(n, key)
        if key == "name" then return n:lower() end
        return (PEL.state.wins[n] or {})[FIELD[key]] or 0
      end)
    end
    for _, name in ipairs(names) do
      local pl, w0 = PEL.state.players[name], PEL.state.wins[name] or {}
      local function adj(field, d)
        return function()
          if not frozen then frozen = {} for i, n in ipairs(names) do frozen[n] = i end end
          PEL.Awards:AdjustPlusOne(name, field, d)
        end
      end
      local a, wp, os = w0.msArmor or 0, w0.msWeapon or 0, w0.os or 0
      local function num(n) return (n > 0 and hex(C.gold) or "") .. n .. (n > 0 and "|r" or "") end
      local row = { classColor(pl.class) .. name .. "|r", "", num(a), "", num(wp), "", num(os) }
      if officer then
        row.btn = {
          am = { text = "-", fn = adj("armor", -1) }, ap = { text = "+", fn = adj("armor", 1) },
          wm = { text = "-", fn = adj("weapon", -1) }, wp = { text = "+", fn = adj("weapon", 1) },
          om = { text = "-", fn = adj("os", -1) }, op = { text = "+", fn = adj("os", 1) },
          rs = { text = "Reset", fn = function() PEL.Awards:ResetPlayer(name, false) end },
        }
      end
      rows[#rows + 1] = row
    end
    if #rows == 0 then rows[1] = { hex(C.muted) .. "No players yet.|r" } end
    list:Set(rows)
    if officer then nt:Enable() else nt:Disable() end
  end
end

-- Sync has two jobs:
--   GROUP    live sharing: the master looter's data goes to everyone in the group
--   WEBSITE  the PXL1 export string for the website, and bringing website edits back in
B["dist/Sync"] = function(p)
  local back = backing(p, 322)
  p = (function(o) local f = CreateFrame("Frame", nil, o) f:SetPoint("TOPLEFT", 14, -14) f:SetPoint("BOTTOMRIGHT", -14, 0) return f end)(p)
  -- website controls live in their own frames: export for officers and the master
  -- looter; import (imp) for the master looter, or an officer outside a group
  local web = CreateFrame("Frame", nil, p)
  web:SetAllPoints()
  local imp = CreateFrame("Frame", nil, web)
  imp:SetAllPoints()

  -- GROUP ------------------------------------------------------------
  -- below the export for those who have it, at the top for everyone else
  local outer = p
  p = CreateFrame("Frame", nil, outer)
  p:SetSize(700, 90)
  local h0 = label(p, 12, C.gold)
  h0:SetPoint("TOPLEFT", 0, 0)
  h0:SetText("GROUP")
  local live = label(p, 13, C.text)
  live:SetPoint("TOPLEFT", 0, -20)
  live:SetWidth(650)
  live:SetJustifyH("LEFT")
  live:SetWordWrap(true)
  local groupNote = label(p, 12, C.muted)
  local sendBtn = button(p, "Send to group now", 140, 24, function()
    local ps = PEL.Live and PEL.Live.probeState
    if (PEL.Live and PEL.Live.staleHold) or ps == "pending" or ps == "probing" or ps == "held" then
      groupNote:SetText(hex(C.gold) .. "Live sync is paused while checking officer data.|r")
      return
    end
    -- Pressing it is an explicit ML decision: overrides Layer 2 so raiders (who can't open
    -- Export & Sync) and stuck officers always take the ML's copy (officers can Undo).
    local ok = PEL.Live.send(true, { overrideStale = true })
    if ok then
      groupNote:SetText("Sending to the group...")
    else
      groupNote:SetText(hex(C.red) .. "Only the master looter in a group can send.|r")
    end
  end)
  sendBtn:SetPoint("TOPLEFT", 0, -44)
  local askBtn = button(p, "Ask for latest", 120, 24, function()
    PEL.Live.ask()
    groupNote:SetText("Asked the master looter for the latest data.")
  end)
  askBtn:SetPoint("TOPLEFT", 0, -44)
  local acceptBtn = button(p, "Accept ML's copy", 140, 24, function()
    if PEL.Live.acceptBlocked and PEL.Live.acceptBlocked() then
      groupNote:SetText("Accepted the master looter's copy.")
    end
  end, true)
  acceptBtn:SetPoint("LEFT", askBtn, "RIGHT", 8, 0)
  acceptBtn:Hide()
  local undoBtn = button(p, "Undo last update", 130, 24, function()
    if PEL.Live.undo() then groupNote:SetText("Put back your data from before the last update.") end
  end)
  local recoverBtn = button(p, "Recover from officer", 160, 24, function()
    local hold = PEL.Live.staleHold
    if hold and PEL.Live.requestRecovery(hold.peer) then
      groupNote:SetText("Requesting recovery copy from " .. tostring(hold.peer) .. "...")
    end
  end, true)
  recoverBtn:SetPoint("TOPLEFT", 0, -44)
  recoverBtn:Hide()
  local forceBtn = confirmButton(p, "Send mine anyway", 145, 24, function()
    if PEL.Live.forceSendMine() then groupNote:SetText("Sending your copy to the group...") end
  end, "Click again to overwrite raid")
  forceBtn:SetPoint("LEFT", recoverBtn, "RIGHT", 8, 0)
  forceBtn:Hide()
  groupNote:SetPoint("TOPLEFT", 0, -74)
  groupNote:SetWidth(650)

  -- WEBSITE ----------------------------------------------------------
  local h1 = label(web, 12, C.gold)
  h1:SetPoint("TOPLEFT", 0, 0)
  h1:SetText("EXPORT WINS, RESERVE WEEKS AND ROSTER")
  local h1b = label(web, 12, C.muted)
  h1b:SetPoint("TOPLEFT", 0, -18)
  h1b:SetText("Everything on record, past raids included. Copy it into the website's Sync page.")
  local exportBox = multiline(web, 0, 36, 650, 44, "Press Make export string")
  local exportNote = label(web, 12, C.muted)
  local exportBtn = button(web, "Make export string", 150, 24, function(self)
    local s = PEL.Sync.export()
    exportBox:SetText(s)
    exportBox:HighlightText()
    exportBox:SetFocus()
    local n = #PEL.Awards:Entries()
    exportNote:SetText(hex(C.green) .. "Ready|r, with " .. n .. (n == 1 and " award" or " awards") .. ". Press Ctrl+C to copy.")
  end, true)
  exportBtn:SetPoint("TOPLEFT", 0, -84)
  exportNote:SetPoint("LEFT", exportBtn, "RIGHT", 10, 0)
  exportNote:SetWidth(480)

  local impOff = label(web, 12, C.muted)
  impOff:SetPoint("TOPLEFT", 0, -222)
  impOff:SetWidth(650)
  impOff:SetText("Import: while you're in a group, only the master looter can bring website changes in.")

  local h2 = label(imp, 12, C.muted)
  h2:SetPoint("TOPLEFT", 0, -222)
  h2:SetText("Import: paste a string from the website to bring its changes in.")
  local importBox = multiline(imp, 0, 240, 650, 44)
  local check = button(imp, "Check", 80, 24, nil)
  check:SetPoint("TOPLEFT", 0, -288)
  local result = label(imp, 13, C.text)
  result:SetPoint("LEFT", check, "RIGHT", 10, 0)
  result:SetWordWrap(true)
  result:SetWidth(360)
  -- past winners without touching anything else
  local histBtn = button(imp, "Add past winners only", 160, 24, function()
    local d, err = PEL.Sync.parse(importBox:GetText() or "")
    if not d then result:SetText(hex(C.red) .. tostring(err) .. "|r") return end
    local ok, n = PEL.Sync.addHistory(d)
    if ok then result:SetText(hex(C.green) .. n .. " past wins added.|r Rolls now show who won an item before.") end
  end)
  histBtn:SetPoint("TOPRIGHT", imp, "TOPLEFT", 650, -288)
  histBtn:HookScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Add past winners only")
    GameTooltip:AddLine("Remembers who won what, so a roll can show \"Won before\". Weeks, +1s and the roster stay as they are.", 0.7, 0.7, 0.7, true)
    local c = PEL.Sync.historyCount()
    if c > 0 then GameTooltip:AddLine(c .. " past wins saved. Shift+Right-click to forget them.", 0.95, 0.77, 0.3, true) end
    GameTooltip:Show()
  end)
  histBtn:HookScript("OnLeave", hideTip)
  histBtn:SetScript("OnMouseUp", function(_, btn)
    if btn == "RightButton" and IsShiftKeyDown and IsShiftKeyDown() and PEL.Sync.historyCount() > 0 then
      PEL.Sync.clearHistory()
      result:SetText("Past wins from the website forgotten.")
    end
  end)

  local box = CreateFrame("Frame", nil, imp)
  box:SetPoint("TOPLEFT", -14, -320)
  box:SetPoint("BOTTOMRIGHT", 14, 0)
  local list = newList(box, { { "Difference", 0, 330 }, { "Mine", 330, 100 }, { "Website", 430, 100 }, { "Use", 530, 120 } }, 34,
    { buttons = { { key = "use", x = 530, w = 130, dropdown = true } } })
  local USE = { { value = "mine", text = "Mine" }, { value = "theirs", text = "Website" } }
  local keepAll = button(box, "Keep all mine", 110, 24, nil)
  keepAll:SetPoint("BOTTOMLEFT", 0, 4)
  local takeAll = button(box, "Take all website", 120, 24, nil)
  takeAll:SetPoint("LEFT", keepAll, "RIGHT", 6, 0)
  local apply = button(box, "Apply import", 120, 24, nil)
  apply:SetPoint("LEFT", takeAll, "RIGHT", 16, 0)

  local doc, diff
  local canImport = PEL.Sync.canImport
  local function render()
    local rows = {}
    if diff then
      for _, c in ipairs(diff.conflicts) do
        local use = c.choice == "theirs" and "Website" or c.choice == "mine" and "Mine" or (hex(C.red) .. "Choose|r")
        local itemRef = (c.kind == "weeks" or c.kind == "spent" or c.kind == "prio") and tonumber(c.field) or nil
        local row = { c.text, tostring(c.mine == nil and "—" or c.mine), tostring(c.theirs == nil and "—" or c.theirs), "", item = itemRef }
        if canImport() then
          row.btn = { use = { text = use, fn = function(btn)
            UI.openMenu(btn, USE, c.choice, function(v) c.choice = v render() end)
          end } }
        else
          row[4] = use
        end
        rows[#rows + 1] = row
      end
      if #rows == 0 then rows[1] = { hex(C.green) .. "No differences in existing players.|r" } end
    end
    list:Set(rows)
    local open = diff and canImport()
    for _, b in ipairs({ keepAll, takeAll }) do if open and #diff.conflicts > 0 then b:Enable() else b:Disable() end end
    if open and PEL.Sync.unresolved(diff) == 0 then apply:Enable() else apply:Disable() end
  end
  keepAll:SetScript("OnClick", function() PEL.Sync.resolveAll(diff, "mine") render() end)
  takeAll:SetScript("OnClick", function() PEL.Sync.resolveAll(diff, "theirs") render() end)
  check:SetScript("OnClick", function()
    if not canImport() then return end
    doc, diff = nil, nil
    local d, err = PEL.Sync.parse(importBox:GetText() or "")
    if not d then result:SetText(hex(C.red) .. tostring(err) .. "|r") render() return end
    doc, diff = d, PEL.Sync.diff(d)
    result:SetText(string.format("From %s, %s. %d new players, %d differences to decide, %d history entries to add.",
      tostring(d.exportedBy or "unknown"), d.exportedAt and date("%b %d %H:%M", d.exportedAt) or "unknown time",
      #diff.new, #diff.conflicts, diff.logAdds))
    render()
  end)
  apply:SetScript("OnClick", function()
    if not (doc and diff) or not canImport() then return end
    local ok, why = PEL.Sync.apply(doc, diff)
    if ok then
      result:SetText(hex(C.green) .. "Imported. Your choices are in the audit log" .. (PEL:RealMasterLooter()
        and ", and the group gets them in a few seconds.|r" or ".|r"))
      doc, diff = nil, nil
      render()
    else
      result:SetText(hex(C.red) .. "Not applied: " .. tostring(why) .. "|r")
    end
  end)

  return function()
    local st = PEL.Live.status
    local grouped = IsInGroup and IsInGroup()
    local ml = PEL:RealMasterLooter()
    local hold = ml and PEL.Live.staleHold
    local blocked = (not ml) and PEL.Live.staleBlocked
    local t = function(x) return x and date("%H:%M", x) or "" end
    sendBtn:SetShown(ml and not hold)
    askBtn:SetShown(not ml)
    acceptBtn:SetShown(blocked and blocked.doc and PEL:IsOfficer() and true or false)
    recoverBtn:SetShown(hold and true or false)
    forceBtn:SetShown(hold and true or false)
    if hold then recoverBtn:SetText("Recover from " .. tostring(hold.peer)) end
    local hasUndo = PEL.db and PEL.db.liveBackup and PEL:CanManage() and not hold
    undoBtn:ClearAllPoints()
    local undoAnchor = (ml and sendBtn) or ((blocked and blocked.doc and PEL:IsOfficer()) and acceptBtn) or askBtn
    undoBtn:SetPoint("LEFT", undoAnchor, "RIGHT", 8, 0)
    undoBtn:SetShown(hasUndo and true or false)
    if hold then
      live:SetText(hex(C.red) .. "Sharing is paused:|r " .. tostring(hold.peer) .. " has newer loot data ("
        .. tostring(hold.peerInfo.logCount) .. " entries, you have " .. tostring(hold.mine.logCount) .. ").")
    elseif ml then
      live:SetText(hex(C.green) .. "You're the master looter.|r Everyone in the group gets your loot data automatically. "
        .. (st.progress and ("Sending " .. st.progress .. "...") or st.sent and ("Last sent at " .. t(st.sent) .. ".") or "Changes go out a few seconds after you make them."))
    elseif blocked then
      live:SetText(hex(C.gold) .. "Protected local data:|r ignored an older copy from " .. tostring(blocked.from)
        .. " (their rev " .. tostring(blocked.incoming.rev) .. " vs your rev " .. tostring(blocked.mine.rev) .. ").")
    elseif not grouped and PEL:IsOfficer() then
      live:SetText(hex(C.gold) .. "Editing solo:|r changes stay on this computer until you export (PXL1:) above or lead the next raid as master looter.")
    elseif st.got then
      live:SetText(hex(C.green) .. "Up to date|r with " .. tostring(st.gotFrom) .. " as of " .. t(st.got) .. ". Updates arrive automatically.")
    else
      live:SetText("Updates arrive automatically from the master looter while you're in their group.")
    end
    local can = canImport()
    local exp = PEL.Sync.canExport()
    web:SetShown(exp)
    p:ClearAllPoints()
    p:SetPoint("TOPLEFT", 0, exp and -120 or 0)
    imp:SetShown(can)
    impOff:SetShown(not can)
    back:SetHeight(can and 322 or PEL.Sync.canExport() and 256 or 104)
    if can then
      check:Enable()
      if not diff then
        result:SetText(hex(C.muted) .. "Nothing changes until you press Apply.|r")
        h2:SetText("Import: paste a string from the website to bring its changes in." .. (ml and "" or " In a raid, the master looter's data replaces yours."))
      end
    else
      check:Disable()
    end
    render()
  end
end

-- Distribution > Versions: officer raid version check table (live waiting/outdated/ok status).
B["dist/Versions"] = function(p)
  local V = PEL.Version
  backing(p, 58)
  local top = CreateFrame("Frame", nil, p)
  top:SetPoint("TOPLEFT", 14, -12)
  top:SetPoint("TOPRIGHT", -14, -12)
  top:SetHeight(44)
  local checkBtn = button(top, "Check raid versions", 150, 24, function()
    if V then V:Check() end
  end, true)
  checkBtn:SetPoint("TOPLEFT", 0, 0)
  local summary = label(top, 12, C.muted)
  summary:SetPoint("LEFT", checkBtn, "RIGHT", 12, 0)
  summary:SetPoint("RIGHT", 0, 0)
  summary:SetWordWrap(false)
  local sub = label(top, 11, C.muted)
  sub:SetPoint("TOPLEFT", 0, -28)
  sub:SetPoint("RIGHT", 0, 0)
  sub:SetWordWrap(false)
  sub:SetText("All officers and the master looter receive every reply automatically, regardless of which officer runs the check.")

  local holder = CreateFrame("Frame", nil, p)
  holder:SetPoint("TOPLEFT", 0, -68)
  holder:SetPoint("BOTTOMRIGHT", 0, 0)
  local list = newList(holder, { { "Player", 0, 220 }, { "Version", 220, 140 }, { "Status", 360, 260 } }, 0)
  list:Sortable("versions", { { "name" }, { "version", true }, { "status" } }, "status")

  local STATUS_META = {
    ok       = { text = "Up to date",  chip = "green", col = C.green },
    outdated = { text = "Outdated",    chip = "red",   col = C.red },
    waiting  = { text = "Waiting...",  chip = "gold",  col = C.gold },
    missing  = { text = "No response (no addon or older version)", chip = "gray", col = C.muted },
    offline  = { text = "Offline",     chip = "gray",  col = C.muted },
  }

  return function()
    local grouped = IsInGroup and IsInGroup()
    local can = V and V.canCheck()
    local snap = V and V.last
    local checking = snap and not snap.done
    if grouped and can and not checking then checkBtn:Enable() else checkBtn:Disable() end
    checkBtn:SetText(checking and "Checking..." or "Check raid versions")

    if not snap then
      summary:SetText("Your version: v" .. tostring(PEL:GetVersion()) .. (grouped and "" or " · Join a party or raid to check everyone."))
      list:Set({ { hex(C.muted) .. "No version check run yet. Click 'Check raid versions' or type /pxl version in a group.|r" } })
      return
    end
    local rows, sum = V.rows(snap)
    local when = sum.startedAt and date and date("%H:%M", sum.startedAt) or ""
    local parts = { "Last check " .. when .. " by " .. tostring(sum.by or "?"), "Latest: v" .. tostring(sum.latest) }
    parts[#parts + 1] = sum.ok .. " up to date"
    if sum.outdated > 0 then parts[#parts + 1] = hex(C.red) .. sum.outdated .. " outdated|r" end
    if sum.waiting > 0 then parts[#parts + 1] = hex(C.gold) .. sum.waiting .. " waiting|r" end
    if sum.missing > 0 then parts[#parts + 1] = sum.missing .. " no response" end
    if sum.offline > 0 then parts[#parts + 1] = sum.offline .. " offline" end
    summary:SetText(table.concat(parts, "  \194\183  "))

    local place = {}   -- they come in status order: outdated first
    for i, r in ipairs(rows) do place[r] = place[rows[i - 1]] and rows[i - 1].status == r.status and place[rows[i - 1]] or i end
    list:Order(rows, function(r, key)
      if key == "name" then return tostring(r.name or ""):lower() end
      if key == "status" then return place[r] end
      if not r.version then return nil end
      local a, b, c = r.version:match("^(%d+)%.?(%d*)%.?(%d*)")
      return (tonumber(a) or 0) * 1e6 + (tonumber(b) or 0) * 1e3 + (tonumber(c) or 0)
    end)
    local out = {}
    for _, r in ipairs(rows) do
      local meta = STATUS_META[r.status] or STATUS_META.missing
      local vChip = r.version and { chip = meta.chip, text = "v" .. r.version } or { chip = "gray", text = "—" }
      out[#out + 1] = { classColor(r.class) .. r.name .. "|r", vChip, hex(meta.col) .. meta.text .. "|r" }
    end
    if #out == 0 then out[1] = { hex(C.muted) .. "No players in check.|r" } end
    list:Set(out)
  end
end

B["prio/BiS"] = function(p)
  backing(p, 230)
  p = (function(o) local f = CreateFrame("Frame", nil, o) f:SetPoint("TOPLEFT", 14, -14) f:SetPoint("BOTTOMRIGHT", -14, 0) return f end)(p)
  local intro = label(p, 13, C.muted)
  intro:SetPoint("TOPLEFT", 0, 0)
  intro:SetWidth(660)
  intro:SetWordWrap(true)
  intro:SetText("Pull BiS lists from OneForAll, or paste rows:  class, spec, slot, rank, itemId, source, list.  Prio you set by hand always wins over BiS.")

  local eb = multiline(p, 0, 36, 650, 80)

  local check = button(p, "Check", 70, 24, nil)
  check:SetPoint("TOPLEFT", 0, -124)
  local add = button(p, "Import (add or update)", 160, 24, nil)
  add:SetPoint("LEFT", check, "RIGHT", 6, 0)
  local replace = button(p, "Replace all BiS", 130, 24, nil)
  replace:SetPoint("LEFT", add, "RIGHT", 6, 0)
  local pull = button(p, "Pull from OneForAll (tier 1)", 210, 24, nil)
  pull:SetPoint("TOPLEFT", 0, -154)
  local pullAll = button(p, "Pull pre-raid + tier 1", 170, 24, nil)
  pullAll:SetPoint("LEFT", pull, "RIGHT", 6, 0)
  local pullSims = button(p, "Add WoWSims Forever sets", 190, 24, nil)
  pullSims:SetPoint("LEFT", pullAll, "RIGHT", 6, 0)
  local result = label(p, 13, C.text)
  result:SetPoint("TOPLEFT", 0, -184)
  result:SetWidth(660)
  result:SetWordWrap(true)

  local box = CreateFrame("Frame", nil, p)
  box:SetPoint("TOPLEFT", -14, -226)
  box:SetPoint("BOTTOMRIGHT", 14, 0)
  local list = newList(box, { { "Item", 0, 230 }, { "Prio from BiS lists", 230, 330 }, { "Used", 560, 100 } })

  local function doPull(phases)
    local entries, info = PEL.Bis.pull(phases)
    if not entries then result:SetText(hex(C.red) .. tostring(info) .. "|r") return end
    if PEL.Bis.apply(entries, "merge") then
      result:SetText(string.format("%sPulled %d rows for %d specs (%d different items) from OneForAll.|r", hex(C.green), info.rows, info.specs, info.items))
    end
  end
  pullSims:SetScript("OnClick", function()
    if not (PEL.Awards and PEL.Awards.canEdit and PEL.Awards.canEdit()) then
      result:SetText(hex(C.red) .. "Only the master looter, or an officer outside a group, can import BiS lists.|r")
      return
    end
    local ok, err = pcall(function()
      local entries, info = PEL.Bis.pullSims()
      if not entries then result:SetText(hex(C.red) .. tostring(info) .. "|r") return end
      if PEL.Bis.apply(entries, "merge") then
        result:SetText(string.format("%sAdded %d rows for %d spec lists (%d items) from WoWSims Forever.|r", hex(C.green), info.rows, info.specs, info.items))
      end
    end)
    if not ok then result:SetText(hex(C.red) .. "Import failed: " .. tostring(err) .. "|r") end
  end)
  pull:SetScript("OnClick", function() doPull({ "t1" }) end)
  pullAll:SetScript("OnClick", function() doPull({ "preraid", "t1" }) end)

  local parsed
  local function doCheck()
    local entries, errors = PEL.Bis.parse(eb:GetText() or "")
    parsed = entries
    local msg = string.format("%s%d rows read.|r", hex(C.green), #entries)
    if #errors > 0 then msg = msg .. "  " .. hex(C.red) .. #errors .. " problems:|r " .. table.concat(errors, "; ", 1, math.min(#errors, 3)) end
    result:SetText(msg)
  end
  check:SetScript("OnClick", doCheck)
  add:SetScript("OnClick", function()
    doCheck()
    if parsed and #parsed > 0 and PEL.Bis.apply(parsed, "merge") then result:SetText(hex(C.green) .. "Imported " .. #parsed .. " rows.|r") end
  end)
  local armed = false
  replace:SetScript("OnClick", function()
    if not armed then
      armed = true
      replace:SetText("Click again")
      if C_Timer and C_Timer.After then C_Timer.After(5, function() armed = false replace:SetText("Replace all BiS") end) end
      return
    end
    armed = false
    replace:SetText("Replace all BiS")
    doCheck()
    if parsed and #parsed > 0 and PEL.Bis.apply(parsed, "replace") then result:SetText(hex(C.green) .. "Replaced all BiS data. The old data is archived.|r") end
  end)

  return function()
    local canEdit = PEL.Awards and PEL.Awards.canEdit and PEL.Awards.canEdit()
    for _, b in ipairs({ check, add, replace, pull, pullAll, pullSims }) do if canEdit then b:Enable() else b:Disable() end end
    if not canEdit and not parsed then result:SetText(hex(C.red) .. "Locked \194\183 Master looter (or officer solo) only|r  Everyone can read the derived prio below.") end
    -- Cap the list: building and querying hundreds of rows at once froze the client.
    local rows, all = {}, PEL.Bis.items()
    local CAP = 120
    for i = 1, math.min(#all, CAP) do
      local id = all[i]
      local _, src = PEL.Prio.effective(id)
      rows[#rows + 1] = { itemName(id, i > 40), PEL.Prio.format(PEL.Bis.derive(id)), src == "manual" and (hex(C.gold) .. "Hand-set wins|r") or "BiS", item = id }
    end
    if #all > CAP then rows[#rows + 1] = { hex(C.muted) .. string.format("+ %d more items. Use /pxl bis why <item> to look one up.|r", #all - CAP) } end
    if #rows == 0 then rows[1] = { hex(C.muted) .. "No BiS data yet. Pull a list above to get started.|r" } end
    list:Set(rows)
  end
end

B["prio/Manual"] = function(p)
  backing(p, 218)
  p = (function(o) local f = CreateFrame("Frame", nil, o) f:SetPoint("TOPLEFT", 14, -14) f:SetPoint("BOTTOMRIGHT", -14, 0) return f end)(p)
  local intro = label(p, 13, C.muted)
  intro:SetPoint("TOPLEFT", 0, 0)
  intro:SetWidth(660)
  intro:SetWordWrap(true)
  intro:SetText("One item per line:  itemId | ROG Combat MS = MAG MS > HUN MS > All OS | note.   Use TEAM for Team Rank items.")

  local eb = multiline(p, 0, 36, 650, 90)

  local check = button(p, "Check", 80, 24, nil)
  check:SetPoint("TOPLEFT", 0, -134)
  local add = button(p, "Import (add or update)", 170, 24, nil)
  add:SetPoint("LEFT", check, "RIGHT", 8, 0)
  local replace = confirmButton(p, "Replace all prio", 170, 24, function() end)
  replace:SetPoint("LEFT", add, "RIGHT", 8, 0)
  local result = label(p, 13, C.text)
  result:SetPoint("TOPLEFT", 0, -164)
  result:SetWidth(660)
  result:SetWordWrap(true)

  local box = CreateFrame("Frame", nil, p)
  box:SetPoint("TOPLEFT", -14, -214)
  box:SetPoint("BOTTOMRIGHT", 14, 0)
  local list = newList(box, { { "Item", 0, 240 }, { "Priority", 240, 420 } })
  list:Sortable("prio", { { "item" } }, "id")

  local parsed
  local function doCheck()
    local entries, errors = PEL.Prio.parse(eb:GetText() or "")
    parsed = entries
    local msg = string.format("%s%d items read.|r", hex(C.green), #entries)
    if #errors > 0 then
      msg = msg .. "  " .. hex(C.red) .. #errors .. " problems:|r " .. table.concat(errors, "; ", 1, math.min(#errors, 3))
    end
    result:SetText(msg)
  end
  check:SetScript("OnClick", doCheck)
  add:SetScript("OnClick", function()
    doCheck()
    if parsed and #parsed > 0 and PEL.Prio.apply(parsed, "merge") then
      result:SetText(hex(C.green) .. "Imported " .. #parsed .. " items.|r")
    end
  end)
  replace:SetScript("OnClick", function()
    doCheck()
    if parsed and #parsed > 0 and PEL.Prio.apply(parsed, "replace") then
      result:SetText(hex(C.green) .. "Replaced all prio with " .. #parsed .. " items. The old list is archived.|r")
    end
  end)
  -- confirmButton fires onConfirm; point it at the same action
  replace:SetScript("OnClick", nil)
  local armed = false
  replace:SetScript("OnClick", function()
    if not armed then
      armed = true
      replace:SetText("Click again to confirm")
      if C_Timer and C_Timer.After then C_Timer.After(5, function() armed = false replace:SetText("Replace all prio") end) end
      return
    end
    armed = false
    replace:SetText("Replace all prio")
    doCheck()
    if parsed and #parsed > 0 and PEL.Prio.apply(parsed, "replace") then
      result:SetText(hex(C.green) .. "Replaced all prio with " .. #parsed .. " items. The old list is archived.|r")
    end
  end)

  return function()
    local canEdit = PEL.Awards and PEL.Awards.canEdit and PEL.Awards.canEdit()
    for _, b in ipairs({ check, add, replace }) do if canEdit then b:Enable() else b:Disable() end end
    if not canEdit and not parsed then
      result:SetText(hex(C.red) .. "Locked \194\183 Master looter (or officer solo) only|r  Everyone can read the prio below.")
    end
    local rows = {}
    local ids = {}
    for id in pairs(PEL.Prio.store()) do ids[#ids + 1] = id end
    table.sort(ids)
    list:Order(ids, function(id) return itemName(id):lower() end)
    for _, id in ipairs(ids) do rows[#rows + 1] = { itemName(id), PEL.Prio.format(PEL.state.prio[id]), item = id } end
    if #rows == 0 then rows[1] = { hex(C.muted) .. "No prio loaded yet.|r" } end
    list:Set(rows)
  end
end

----------------------------------------------------------------------
-- Loot Rules and FAQ (Dec 22): a reading page for everyone. Blocks:
-- { h = heading } { p = paragraph } { li = bullet } { row = { left, right } }
-- { q = question } { a = answer }. Numbers come from the live guild rules, so
-- the page stays right when the master looter changes them. Text wraps to the
-- window and scrolls; it scales with the window like everything else.
----------------------------------------------------------------------
local function docPage(p, getBlocks)
  local sf = CreateFrame("ScrollFrame", nil, p)
  sf:SetPoint("TOPLEFT", 0, 0)
  sf:SetPoint("BOTTOMRIGHT", 0, 0)
  local child = CreateFrame("Frame", nil, sf)
  child:SetSize(760, 10)
  sf:SetScrollChild(child)
  local placeThumb
  sf:EnableMouseWheel(true)
  sf:SetScript("OnMouseWheel", function(self, delta)
    local cur, max = self:GetVerticalScroll(), self:GetVerticalScrollRange()
    if type(cur) ~= "number" or type(max) ~= "number" then return end
    self:SetVerticalScroll(math.max(0, math.min(max, cur - delta * 48)))
    if placeThumb then placeThumb() end
  end)
  local texts, lines, blocks = {}, {}, {}
  local function fs(i)
    local f = texts[i]
    if not f then
      f = child:CreateFontString(nil, "OVERLAY", "GameFontNormal")
      f:SetJustifyH("LEFT")
      if f.SetJustifyV then f:SetJustifyV("TOP") end
      f:SetWordWrap(true)
      if f.SetSpacing then f:SetSpacing(3) end
      texts[i] = f
    end
    f:ClearAllPoints()
    f:Show()
    return f
  end
  local function line(i)
    local t = lines[i]
    if not t then t = child:CreateTexture(nil, "ARTWORK") t:SetHeight(1) lines[i] = t end
    t:ClearAllPoints()
    t:Show()
    return t
  end
  -- wrapped height: the larger of what the client reports and an estimate from
  -- the unwrapped width, so a stale or one-line answer never overlaps the next block
  local function height(f, fallback, width, size)
    local h = tonumber(f:GetStringHeight()) or 0
    local full = tonumber(f.GetUnboundedStringWidth and f:GetUnboundedStringWidth()) or tonumber(f:GetStringWidth()) or 0
    if width and width > 0 and full > 0 then
      local n = math.ceil(full / width)
      h = math.max(h, n * (size or 12) * 1.2 + (n - 1) * 3)
    end
    return h > 0 and h or fallback
  end
  -- slim scroll bar on the right, only when the page is taller than the view.
  -- A 12 px wide frame takes the mouse: drag the thumb, or click the track to
  -- jump there and keep dragging; the wheel works over it too.
  local bar = CreateFrame("Frame", nil, p)
  bar:SetPoint("TOPRIGHT", sf, "TOPRIGHT", 0, 0)
  bar:SetPoint("BOTTOMRIGHT", sf, "BOTTOMRIGHT", 0, 0)
  bar:SetWidth(12)
  if bar.SetFrameLevel then bar:SetFrameLevel((tonumber(sf:GetFrameLevel()) or 1) + 5) end
  bar:EnableMouse(true)
  bar:EnableMouseWheel(true)
  local track = bar:CreateTexture(nil, "ARTWORK")
  track:SetPoint("TOPRIGHT", 0, 0) track:SetPoint("BOTTOMRIGHT", 0, 0) track:SetWidth(3)
  setColor(track, { 1, 1, 1, 0.05 })
  local thumb = bar:CreateTexture(nil, "OVERLAY")
  thumb:SetWidth(3)
  local THUMB, THUMB_HOT = { 0.66, 0.58, 0.33, 0.7 }, { 0.78, 0.65, 0.35, 1 }
  setColor(thumb, THUMB)
  local thumbH, thumbY = 0, 0
  placeThumb = function()
    local viewH, fullH = tonumber(sf:GetHeight()) or 0, tonumber(child:GetHeight()) or 0
    local cur = tonumber(sf:GetVerticalScroll()) or 0
    if viewH <= 0 or fullH <= viewH + 1 then bar:Hide() return end
    bar:Show()
    local th = math.max(24, viewH * viewH / fullH)
    local y = (viewH - th) * math.max(0, math.min(1, cur / (fullH - viewH)))
    thumbH, thumbY = th, y
    thumb:ClearAllPoints()
    thumb:SetPoint("TOPRIGHT", bar, "TOPRIGHT", 0, -y)
    thumb:SetHeight(th)
  end
  -- cursor distance from the top of the bar, in the bar's units
  local function cursorY()
    local _, cy = GetCursorPosition()
    local s = tonumber(bar:GetEffectiveScale()) or 1
    return (tonumber(bar:GetTop()) or 0) - (tonumber(cy) or 0) / s
  end
  local function scrollToThumb(y)
    local viewH = tonumber(sf:GetHeight()) or 0
    local range = tonumber(sf:GetVerticalScrollRange()) or 0
    local room = viewH - thumbH
    if room <= 0 or range <= 0 then return end
    sf:SetVerticalScroll(range * math.max(0, math.min(1, y / room)))
    placeThumb()
  end
  local function hot(on)
    setColor(thumb, on and THUMB_HOT or THUMB)
    thumb:SetWidth(on and 5 or 3)
    track:SetWidth(on and 5 or 3)
  end
  bar:SetScript("OnEnter", function() hot(true) end)
  bar:SetScript("OnLeave", function(self) if not self.grab then hot(false) end end)
  bar:SetScript("OnMouseWheel", function(_, delta)
    local f = sf:GetScript("OnMouseWheel")
    if f then f(sf, delta) end
  end)
  bar:SetScript("OnMouseDown", function(self, btn)
    if btn ~= "LeftButton" or not GetCursorPosition then return end
    local y = cursorY()
    -- on the thumb: keep the grab point; on the track: centre the thumb there
    self.grab = (y >= thumbY and y <= thumbY + thumbH) and (y - thumbY) or (thumbH / 2)
    scrollToThumb(y - self.grab)
    self:SetScript("OnUpdate", function(s2)
      if not s2.grab then return end
      if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
        s2.grab = nil s2:SetScript("OnUpdate", nil)
        if not (s2.IsMouseOver and s2:IsMouseOver()) then hot(false) end
        return
      end
      scrollToThumb(cursorY() - s2.grab)
    end)
  end)
  bar:SetScript("OnMouseUp", function(self)
    self.grab = nil
    self:SetScript("OnUpdate", nil)
    if not (self.IsMouseOver and self:IsMouseOver()) then hot(false) end
  end)
  sf:SetScript("OnVerticalScroll", function() placeThumb() end)
  local function relayout()
    local w = tonumber(sf:GetWidth()) or 0
    if w < 200 then w = 780 end
    local textW = math.min(w - 24, 780)   -- room for the scroll bar; a comfortable line length when wide
    child:SetWidth(w)
    local y, nt, nl = 2, 0, 0
    local prev
    local function put(text, x, width, size, bold, color)
      nt = nt + 1
      local f = fs(nt)
      setFont(f, size, bold)
      f:SetTextColor(color[1], color[2], color[3])
      f:SetWidth(width)
      f:SetText(text)
      f:SetPoint("TOPLEFT", x, -y)
      return f, height(f, size + 4, width, size)
    end
    for i, b in ipairs(blocks) do
      -- a paragraph or question straight after a table of rows gets a little air
      if prev == "row" and not b.row then y = y + 6 end
      if b.h then
        if i > 1 then y = y + 18 end
        local _, h = put(string.upper(b.h), 0, textW, 12, true, C.gold)
        nl = nl + 1
        local t = line(nl)
        t:SetPoint("TOPLEFT", 0, -(y + h + 5)) t:SetWidth(textW)
        setColor(t, { 0.66, 0.58, 0.33, 0.45 })
        y = y + h + 13
        prev = "h"
      elseif b.p then
        local _, h = put(b.p, 0, textW, 12, false, C.text)
        y = y + h + 9
        prev = "p"
      elseif b.li then
        put("\226\128\162", 8, 12, 12, true, C.gold)
        local _, h = put(b.li, 24, textW - 24, 12, false, C.text)
        y = y + h + 6
        prev = "li"
      elseif b.row then
        -- b.num: a numbered step (narrow first column); otherwise a name and its meaning
        local lx, lw = 8, b.num and 22 or 110
        local rx = lx + lw + 8
        local _, lh = put(b.row[1], lx, lw, 12, b.num and true or false, b.num and C.gold or C.muted)
        local _, rh = put(b.row[2], rx, textW - rx, 12, false, C.text)
        y = y + math.max(lh, rh) + 5
        prev = "row"
      elseif b.q then
        if i > 1 then y = y + 8 end
        local _, h = put(b.q, 0, textW, 13, true, C.gold)
        y = y + h + 4
        prev = "q"
      elseif b.a then
        local _, h = put(b.a, 0, textW, 12, false, C.text)
        y = y + h + 8
        prev = "a"
      end
    end
    for i = nt + 1, #texts do texts[i]:Hide() end
    for i = nl + 1, #lines do lines[i]:Hide() end
    child:SetHeight(y + 12)
    placeThumb()
  end
  sf:SetScript("OnSizeChanged", function() relayout() end)
  return function()
    blocks = getBlocks()
    relayout()
  end
end
UI.docPage = docPage

-- The guild's loot rules, written from the live settings.
local function rulesBlocks()
  local cfg = PEL.state.cfg
  local prioOn = PEL.Prio and PEL.Prio.enabled()
  local list = R.buttons(cfg)
  local o = {}
  local function add(t) o[#o + 1] = t end
  add({ h = "How loot works" })
  add({ p = "Pineapple Express uses master loot. When the master looter starts a roll, a window pops up for everyone with the addon. Pick a button and the addon rolls the right number for you. Your first roll is the one that counts." })
  add({ h = "Roll order" })
  add({ p = "Everyone in a group rolls together. The next group only gets the item if nobody in the groups above wants it." })
  local n = 0
  local function step(t) n = n + 1 add({ row = { tostring(n), t }, num = true }) end
  step("Reserve, for players who reserved the item (weighted roll)")
  if prioOn then step("Prio classes for the item (main spec)") end
  -- main spec +1 players come right after the last MS button, off spec +1 players
  -- after the last off spec button (the same places Rules.evaluate puts them)
  local lastMS, lastNonTM = 1, 1
  for i, b in ipairs(list) do
    if (b.counts or "MS") == "MS" then lastMS = i end
    if b.counts ~= "TM" then lastNonTM = i end
  end
  for i, b in ipairs(list) do
    step(b.label .. ((b.counts == "OS" and cfg.osReservesFirst) and " (players who reserved it roll first)" or ""))
    if i == lastMS then step("Players with a main spec +1 for that kind of item") end
    if i == lastNonTM then
      for _, o2 in ipairs(list) do
        if o2.counts == "OS" then step("Players with an off spec +1 (" .. o2.label .. ")") end
      end
    end
  end
  add({ h = "Roll buttons" })
  add({ row = { "Reserve", "Only shown if you reserved the item. Rolls your weighted range." } })
  for _, b in ipairs(list) do
    local what = (b.counts == "OS" and "off spec") or (b.counts == "TM" and "transmog") or "main spec"
    add({ row = { b.label, "/roll " .. R.rollText(b) .. ", counts as " .. what } })
  end
  add({ row = { "Pass", "Not interested. You can pass at any time." } })
  add({ p = "No addon? Type the /roll number for your choice in chat. A reserve roll uses your weighted range, for example /roll 20-120." })
  add({ h = "Soft reserves" })
  add({ li = "Reserve up to " .. (cfg.reservesPerPlayer or 2) .. " items each week on Softres.it, using the link posted with the raid signups in Discord. The deadline is 11:45 PM on raid night." })
  add({ li = "You may only reserve items from bosses your team has killed." })
  add({ li = "Every raid week you reserve an item adds one week to it, up to " .. (cfg.weekCap or 6) .. " weeks. Keep reserving as normal with both reserves." })
  add({ li = "Your reserve and its weeks only count if you have the item reserved this week. Swap away and you can't roll Reserve on the old item." })
  add({ li = "Weeks are saved on every item you have ever reserved: if you swap back to an old reserve later, it keeps building from where you left off." })
  add({ li = "After you win a reserve, you can swap to any reserve you want the following week. Your other reserves keep their weeks." })
  add({ li = "Alternates may only reserve in 1 raid signup per week." })
  add({ li = "Whisper the master looter !sr to see your reserves and weeks." })
  add({ h = "Reserve roll ranges" })
  for w = 1, (cfg.weekCap or 6) do
    local lo, hi = R.rollRange(w, cfg)
    add({ row = { w .. (w == 1 and " week" or " weeks") .. (w == (cfg.weekCap or 6) and " or more" or ""), lo .. " - " .. hi } })
  end
  add({ li = "Winning an item with Reserve uses up that item's weeks. They stay in the history." })
  add({ li = "You can win " .. (cfg.maxReserveWins or 2) .. " items with Reserve each raid week. After that, you roll MS like everyone else." })
  add({ li = "Clicking MS on an item you reserved is a normal 1-" .. R.kindMax(cfg, "MS") .. " roll and counts as an MS win, not a reserve win." })
  if prioOn then add({ li = "Prio is on: a reserve only counts if your class has prio for the item." }) end
  add({ h = "Plus ones (+1)" })
  add({ li = "You can win " .. (cfg.maxMsArmorWins or 1) .. " main spec armor item and " .. (cfg.maxMsWeaponWins or 1) .. " main spec weapon or trinket before you get a +1 in that group. Armor means all armor plus shields, off-hands, relics, idols and librams." })
  add({ li = "With a main spec +1 you still roll, but you wait behind everyone else who rolls main spec for that kind of item. You still go before off spec." })
  add({ li = "After " .. (cfg.maxOsWins or 1) .. " off spec win you get an off spec +1. You still roll off spec, but after everyone else who rolls off spec. Your main spec rolls aren't affected." })
  if R.button(cfg, "BIOME") and R.countsOf(cfg, "BIOME") == "OS" then
    add({ li = R.labelOf(cfg, "BIOME") .. " is for an item that's an upgrade in certain biomes. It counts as off spec: a win gives you the off spec +1." })
  end
  add({ li = "Transmog wins are unlimited and never give a +1." })
  add({ li = "Wins and plus ones count for the raid week you're in. They reset every " .. U.resetText() .. " (your time). Reserve weeks carry over." })
  add({ li = "Whisper the master looter !plusone to see yours." })
  add({ h = "Other rules" })
  add({ li = "If you can't use an item (wrong armor type or a weapon your class can't use), your roll isn't counted." })
  add({ li = "Items nobody needs can go to the guild's disenchanter. That never counts as a win." })
  add({ li = "Every award is logged. You can see them under Distribution." })
  add({ li = "Only the master looter can change these rules." })
  return o
end

local function faqBlocks()
  local cfg = PEL.state.cfg
  local o = {}
  local function qa(q, a) o[#o + 1] = { q = q } o[#o + 1] = { a = a } end
  qa("How do I reserve an item?", "Use the Softres.it link posted with the raid signups in Discord, before 11:45 PM on raid night. You can reserve " .. (cfg.reservesPerPlayer or 2) .. " items.")
  qa("How do I check my reserves and weeks?", "Whisper the master looter !sr. You can also open Reserves > By Player in the addon.")
  qa("Why do I have a Reserve button and an MS button?", "Reserve rolls your weighted range and counts as a reserve win. MS is a normal roll and counts as a main spec win. Use Reserve on the item you reserved.")
  qa("What happens to my weeks when I win?", "Winning with Reserve uses up that item's weeks, so you start again from 1 if you reserve it later. Your history isn't deleted. Weeks on every other item you've reserved are kept, and the following week you can swap to any reserve you want.")
  qa("Why a weighted roll?", "Each week you reserve an item raises your roll range, so loyalty pays off, but there is still some luck. Nobody is locked out just because someone else reserved first, and the " .. (cfg.weekCap or 6) .. "-week cap lets newer raiders catch up.")
  qa("I missed the 11:45 PM deadline. What now?", "Reserves lock at 11:45 PM on raid night so there are no last-minute surprises. Officers ping anyone without a reserve before they close. If you miss it, reserve next week.")
  qa("Can I reserve an off spec item?", "Yes, your reserve is yours to use. Main spec rolls go first; off spec reserves are rolled with off spec.")
  qa("I've won 2 items with Reserve. What now?", "That's the limit. The Reserve button no longer shows for you, and you roll MS like everyone else for the rest of the week. It resets next raid week, and your reserve weeks are kept.")
  qa("I'm an alternate. Can I reserve?", "Yes, if an officer has marked you as a raid-ready alternate. Your weeks build for when you raid. You may only reserve in 1 raid signup per week.")
  qa("I skipped a raid. Do I lose my weeks?", "No. Weeks stay until you win the item with Reserve.")
  qa("I clicked the wrong button. What now?", "You can't switch. Clicking a button rolls for you and locks you in. The only change you can make is to Pass.")
  qa("I don't have the addon. Can I still roll?", "Yes. Type the /roll number for your choice in chat, for example /roll " .. R.kindMax(cfg, "MS") .. " for MS. For a reserve, roll your weighted range. Installing the addon is easier.")
  qa("What is a +1?", "After " .. (cfg.maxMsArmorWins or 1) .. " main spec armor win or " .. (cfg.maxMsWeaponWins or 1) .. " main spec weapon or trinket win, you get a +1 for that kind of item. With a +1 you roll after everyone else on main spec, and before off spec.")
  qa("Do off spec or transmog wins count?", "Off spec wins do. After " .. (cfg.maxOsWins or 1) .. " off spec win you get an off spec +1 and roll off spec after everyone else. It doesn't affect your main spec rolls. Transmog wins never count.")
  qa("When do plus ones reset?", "Every " .. U.resetText() .. ", your time. Wins and plus ones only count for the week you're in. Your reserve weeks carry over.")
  qa("Why does my roll say \"Can't use\"?", "The item is armor or a weapon your class can't use, so the roll isn't counted.")
  qa("What if two people roll the same number?", "The master looter settles it with a re-roll between the tied players.")
  qa("I won an item but didn't get it.", "If it wasn't handed to you from the loot window, the master looter trades it to you. Loot can only be traded for 4 hours after it drops, so stay nearby or whisper the master looter.")
  qa("Where can I see who won what?", "Distribution > Last Wins, All Awards and Roll History.")
  qa("Where can I see what dropped during a raid?", "Raid Drops > Lockouts: pick a raid on the left to see its drops by boss on the right.")
  qa("What's about to be rolled?", "Raid Drops > Up next lists drops nobody has yet. Click one to copy its name or Wowhead link, so you can sim it before the roll.")
  qa("Who decides the rules?", "The officers. Only the master looter can change them in the addon, and every change is logged.")
  qa("I have an idea to improve this.", "Talk to an officer. Bring evidence, and be willing to hear them out too.")
  return o
end

UI.rulesBlocks, UI.faqBlocks = rulesBlocks, faqBlocks
B["rules/Loot rules"] = function(p) return docPage(p, rulesBlocks) end
B["rules/FAQ"] = function(p) return docPage(p, faqBlocks) end

-- Raid Drops: two-panel master-detail view for all raiders.
-- Left panel lists raid lockouts (instance, lockout ID, date, drop count);
-- right panel shows every tracked drop for that lockout broken out by boss.
B["drops/Lockouts"] = function(p)
  local Drops = PEL.Drops
  local left = CreateFrame("Frame", nil, p)
  left:SetPoint("TOPLEFT", 0, 0)
  left:SetPoint("BOTTOMLEFT", 0, 30)
  left:SetWidth(280)
  local lockoutList = newList(left, {
    { "Raid / Lockout", 0, 152 },
    { "Date", 156, 72 },
    { "#", 230, 22, "RIGHT" },
  }, 0, { rowH = 42 })

  local right = CreateFrame("Frame", nil, p)
  right:SetPoint("TOPLEFT", left, "TOPRIGHT", 12, 0)
  right:SetPoint("BOTTOMRIGHT", 0, 30)

  local topBar = CreateFrame("Frame", nil, right)
  topBar:SetPoint("TOPLEFT", 0, 0)
  topBar:SetPoint("TOPRIGHT", 0, 0)
  topBar:SetHeight(30)

  local title = label(topBar, 13, C.text)
  setFont(title, 13, true)
  title:SetPoint("LEFT", 0, 0)
  title:SetWidth(235)
  title:SetWordWrap(false)

  local selectedKey = nil
  local selectedDay = "ALL"
  local shownLockouts = {}
  local searchText = ""

  local refresh

  local dayDrop = dropdown(topBar, 98, 24, function()
    local opts = { { value = "ALL", text = "All days" } }
    local cur
    for _, lo in ipairs(shownLockouts) do if lo.key == selectedKey then cur = lo break end end
    for _, day in ipairs(cur and cur.days or {}) do
      opts[#opts + 1] = { value = day, text = Drops.formatDay(day) }
    end
    return opts
  end, function(v)
    selectedDay = v or "ALL"
    if refresh then refresh() end
  end)
  dayDrop:SetValue("ALL")
  dayDrop:Hide()

  local search = inputBox(topBar, 132)
  search:SetPoint("RIGHT", 0, 0)
  local searchHint = label(search, 12, C.muted)
  searchHint:SetPoint("LEFT", 8, 0)
  searchHint:SetText("Search...")
  search:SetScript("OnTextChanged", function(self)
    local raw = self:GetText() or ""
    if raw == "" then searchHint:Show() else searchHint:Hide() end
    searchText = raw:lower():gsub("^%s+", ""):gsub("%s+$", "")
    if refresh then refresh() end
  end)
  dayDrop:SetPoint("RIGHT", search, "LEFT", -8, 0)

  local clearBtn = confirmButton(p, "Clear lockout...", 112, 24, function()
    if not selectedKey or not Drops then return end
    local ok, n = Drops:ClearLockout(selectedKey)
    if ok then
      PEL:Print("Cleared " .. n .. (n == 1 and " raid drop." or " raid drops."))
      selectedKey = nil
      selectedDay = "ALL"
    end
  end)
  clearBtn:SetPoint("BOTTOMRIGHT", 0, 2)
  clearBtn.text:SetTextColor(C.red[1], C.red[2], C.red[3])

  local lootHolder = CreateFrame("Frame", nil, right)
  lootHolder:SetPoint("TOPLEFT", 0, -34)
  lootHolder:SetPoint("BOTTOMRIGHT", 0, 0)
  local lootList = newList(lootHolder, {
    { "Item", 0, 265 },
    { "Status / Winner", 272, 200 },
  }, 0, { rowH = 40, icon = true, tipAnchor = "ANCHOR_CURSOR" })

  local foot = label(p, 12, C.muted)
  foot:SetPoint("BOTTOMLEFT", 0, 6)
  foot:SetText("Recorded automatically when the master looter opens raid loot and synced live to the raid.")

  lockoutList.onClick = function(i)
    local lo = shownLockouts[i]
    if lo then
      selectedKey = lo.key
      selectedDay = "ALL"
      dayDrop:SetValue("ALL")
      if refresh then refresh() end
    end
  end

  local function formatOutcome(o)
    if not o then return hex(C.muted) .. "Not awarded|r" end
    if o.status == "awarded" then
      local pl = PEL.state and PEL.state.players and PEL.state.players[o.who]
      return classColor(pl and pl.class) .. tostring(o.who) .. "|r  " .. hex(C.muted) .. kindText(o.kind) .. "|r"
    elseif o.status == "auto" then
      return hex(C.muted) .. "Auto-looted to " .. tostring(o.who) .. "|r"
    elseif o.status == "held" then
      local tText = (PEL.Bags and PEL.Bags.timeText) and PEL.Bags.timeText(math.floor(o.left or 0)) or ""
      return hex(C.gold) .. "In ML bags" .. (tText ~= "" and (" (" .. tText .. ")") or "") .. "|r"
    elseif o.status == "traded" then
      return hex(C.gold) .. "Traded to " .. tostring(o.who) .. "|r  " .. hex(C.muted) .. "no award|r"
    end
    return hex(C.muted) .. "Not awarded|r"
  end

  local function matchesSearch(d, o)
    if searchText == "" then return true end
    local boss = tostring(d.boss or "Trash"):lower()
    if boss:find(searchText, 1, true) then return true end
    local who = o and o.who and tostring(o.who):lower() or ""
    if who ~= "" and who:find(searchText, 1, true) then return true end
    local itemTxt = tostring(itemLabel(d.item) or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):lower()
    if itemTxt:find(searchText, 1, true) then return true end
    if tostring(d.item or ""):find(searchText, 1, true) then return true end
    return false
  end

  refresh = function()
    if not Drops then return end
    shownLockouts = Drops.lockouts(PEL.state and PEL.state.drops or {})
    local loRows = {}
    local cur = nil
    for _, lo in ipairs(shownLockouts) do
      if selectedKey == lo.key then cur = lo end
    end
    if not cur and shownLockouts[1] then
      cur = shownLockouts[1]
      selectedKey = cur.key
      selectedDay = "ALL"
    end
    for _, lo in ipairs(shownLockouts) do
      local nameCell = lo.zone .. (lo.lockout and (" " .. hex(C.muted) .. "#" .. lo.lockout .. "|r") or "")
      loRows[#loRows + 1] = {
        nameCell,
        hex(C.muted) .. (lo.dateText or "") .. "|r",
        tostring(lo.count),
        selected = (cur and lo.key == cur.key) or false,
      }
    end
    if #loRows == 0 then
      loRows[1] = { hex(C.muted) .. "No raid drops yet.|r" }
    end
    lockoutList:Set(loRows)

    local canClear = PEL:CanEditRules() and cur ~= nil
    if canClear then clearBtn:Show() else clearBtn:Hide() end

    if not cur then
      title:SetText(hex(C.muted) .. "Select a raid lockout|r")
      dayDrop:Hide()
      lootList:Set({ { hex(C.muted) .. "Epic+ and reserved raid drops will appear here automatically.|r" } })
      foot:SetText("Recorded automatically when the master looter opens raid loot and synced live to the raid.")
      return
    end

    local multiDay = #(cur.days or {}) > 1
    if multiDay then
      dayDrop:SetValue(selectedDay)
      dayDrop:Show()
    else
      selectedDay = "ALL"
      dayDrop:Hide()
    end

    title:SetText(cur.zone .. (cur.lockout and (" " .. hex(C.muted) .. "#" .. cur.lockout .. "|r") or ""))

    local held = PEL.Bags and PEL.Bags.heldList and PEL.Bags.heldList() or {}
    local awards = PEL.state and PEL.state.log or {}
    local outcomes = Drops.resolveOutcomes(cur.drops, awards, held, time(), PEL.state and PEL.state.trades)

    local filtered = {}
    local nAw, nAuto, nHeld, nTr, nUn = 0, 0, 0, 0, 0
    for _, d in ipairs(cur.drops) do
      if selectedDay == "ALL" or Drops.displayDay(d) == selectedDay then
        local o = outcomes[d.id or d]
        if matchesSearch(d, o) then
          filtered[#filtered + 1] = d
          if o and o.status == "awarded" then nAw = nAw + 1
          elseif o and o.status == "auto" then nAuto = nAuto + 1
          elseif o and o.status == "held" then nHeld = nHeld + 1
          elseif o and o.status == "traded" then nTr = nTr + 1
          else nUn = nUn + 1 end
        end
      end
    end

    local bossGroups = Drops.byBoss(filtered)
    local rows = {}
    for _, grp in ipairs(bossGroups) do
      rows[#rows + 1] = {
        stage = true,
        hex({ 0.85, 0.72, 0.38 }) .. grp.boss .. "|r",
        stageRight = #grp.drops .. (#grp.drops == 1 and " drop" or " drops"),
      }
      for _, d in ipairs(grp.drops) do
        local o = outcomes[d.id or d]
        local qtyTxt = (d.qty and d.qty > 1) and (" " .. hex(C.muted) .. "x" .. d.qty .. "|r") or ""
        rows[#rows + 1] = {
          itemLabel(d.item) .. qtyTxt,
          formatOutcome(o),
          item = d.item,
        }
      end
    end
    if #rows == 0 then
      rows[1] = { hex(C.muted) .. "No drops match the current filter.|r" }
    end
    lootList:Set(rows)

    local parts = { #filtered .. (#filtered == 1 and " drop" or " drops") }
    if nAw > 0 then parts[#parts + 1] = nAw .. " awarded" end
    if nAuto > 0 then parts[#parts + 1] = nAuto .. " auto-looted" end
    if nHeld > 0 then parts[#parts + 1] = nHeld .. " in bags" end
    if nTr > 0 then parts[#parts + 1] = nTr .. " traded, no award" end
    if nUn > 0 then parts[#parts + 1] = nUn .. " unclaimed" end
    foot:SetText(table.concat(parts, " \194\183 "))
  end

  PEL:On("DROPS", function() if UI.frame and UI.frame:IsShown() and not (InCombatLockdown and InCombatLockdown()) then refresh() end end)
  PEL:On("AWARDS", function() if UI.frame and UI.frame:IsShown() and not (InCombatLockdown and InCombatLockdown()) then refresh() end end)
  return refresh
end

-- Raid Drops > Up next (Dec 23): what dropped and hasn't been given out, so
-- raiders can look an item up or sim it before it's rolled. Click a row for its
-- name and Wowhead link to copy; Shift+Click links it in chat.
B["drops/Up next"] = function(p)
  local Drops = PEL.Drops
  local holder = CreateFrame("Frame", nil, p)
  holder:SetPoint("TOPLEFT", 0, 0)
  holder:SetPoint("BOTTOMRIGHT", 0, 66)
  local list = newList(holder, { { "Item", 0, 270 }, { "From", 282, 130 }, { "Slot", 420, 90 }, { "Your reserve", 516, 90 }, { "Where", 612, 150 } }, 0,
    { rowH = 40, icon = true, tipAnchor = "ANCHOR_CURSOR" })
  list:Sortable("upnext", { { "item" }, { "boss" }, { "slot" }, { "weeks", true }, { "left" } }, "newest")
  local shown, picked, copyName, copyLink = {}, nil, "", ""

  -- read-only boxes: typing puts the text back, a click selects it all
  local function copyBox(w, get)
    local eb = inputBox(p, w)
    eb:SetScript("OnTextChanged", function(self, byUser)
      if byUser then self:SetText(get()) self:HighlightText() end
    end)
    eb:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    eb:SetScript("OnMouseUp", function(self) self:SetFocus() self:HighlightText() end)
    return eb
  end
  local l1 = label(p, 12, C.muted)
  l1:SetPoint("BOTTOMLEFT", 0, 36)
  l1:SetText("Name")
  local nameBox = copyBox(230, function() return copyName end)
  nameBox:SetPoint("BOTTOMLEFT", 42, 31)
  local l2 = label(p, 12, C.muted)
  l2:SetPoint("BOTTOMLEFT", 288, 36)
  l2:SetText("Wowhead")
  local linkBox = copyBox(330, function() return copyLink end)
  linkBox:SetPoint("BOTTOMLEFT", 348, 31)
  local foot = label(p, 12, C.muted)
  foot:SetPoint("BOTTOMLEFT", 0, 6)

  local function refresh()
    if not Drops then return end
    local st = PEL.state or {}
    local held = PEL.Bags and PEL.Bags.heldList and PEL.Bags.heldList() or {}
    shown = Drops.upNext(st.drops, st.log, held, time(), st.trades)
    local mine = st.active and st.active[PEL:Me()] or {}
    list:Order(shown, function(d, key)
      if key == "item" then return itemName(d.item, true):lower() end
      if key == "boss" then return tostring(d.boss or "Trash"):lower() end
      if key == "weeks" then return mine[d.item] and math.max(PEL.Rules.weeksFor(st, PEL:Me(), d.item), 1) or nil end
      if key == "left" then return d.status == "held" and (d.left or 0) or nil end
      local loc = PEL.Roll.info(d.item, true).equipLoc
      return loc and loc ~= "" and tostring(_G[loc] or loc):lower() or nil
    end)
    local rows, still = {}, false
    for _, d in ipairs(shown) do
      if picked == d.item then still = true end
    end
    if not still then picked = shown[1] and shown[1].item or nil end
    for _, d in ipairs(shown) do
      local info = PEL.Roll.info(d.item, true)
      local slot = info.equipLoc and info.equipLoc ~= "" and _G[info.equipLoc] or ""
      local tText = PEL.Bags and PEL.Bags.timeText and PEL.Bags.timeText(math.floor(d.left or 0)) or ""
      local wk = mine[d.item] and math.max(PEL.Rules.weeksFor(st, PEL:Me(), d.item), 1)
      rows[#rows + 1] = {
        itemLabel(d.item) .. (d.qty > 1 and (" " .. hex(C.muted) .. "x" .. d.qty .. "|r") or ""),
        hex(C.muted) .. tostring(d.boss or "Trash") .. "|r",
        hex(C.muted) .. tostring(slot) .. "|r",
        wk and (hex(C.gold) .. wk .. (wk == 1 and " week" or " weeks") .. "|r") or "",
        d.status == "held" and (hex(C.gold) .. "Master looter, " .. tText .. "|r") or (hex(C.muted) .. "Not picked up yet|r"),
        item = d.item, selected = picked == d.item,
      }
    end
    if #rows == 0 then rows[1] = { hex(C.muted) .. "Nothing waiting. Raid drops show up here until someone gets them.|r" } end
    list:Set(rows)
    copyName, copyLink = "", ""
    if picked then
      copyName = PEL.Roll.info(picked, true).name or ("Item " .. picked)
      copyLink = "https://www.wowhead.com/forever/item=" .. picked
    end
    if not nameBox:HasFocus() or nameBox:GetText() ~= copyName then nameBox:SetText(copyName) end
    if not linkBox:HasFocus() or linkBox:GetText() ~= copyLink then linkBox:SetText(copyLink) end
    foot:SetText(#shown == 0 and "" or "Click an item, then a box below and press Ctrl+C to look it up or sim it. Shift+Click links it in chat.")
  end
  list.onClick = function(i)
    local d = shown[i]
    if not d then return end
    if IsShiftKeyDown and IsShiftKeyDown() and ChatEdit_InsertLink then
      local link = PEL.Roll.chatLink(d.item)
      if link then ChatEdit_InsertLink(link) end
      return
    end
    picked = d.item
    refresh()
  end
  local function live() if UI.frame and UI.frame:IsShown() and not (InCombatLockdown and InCombatLockdown()) then refresh() end end
  PEL:On("DROPS", live)
  PEL:On("AWARDS", live)
  return refresh
end

-- Roster (Dec 21): add, rename, change class and remove players (someone who
-- left the guild), or clear everyone. Master looter, or an officer outside a
-- group (Awards.canEdit); everyone else reads it.
B["reserves/Roster"] = function(p)
  local Aw = PEL.Awards
  local editing, adding   -- the player's name being edited, or true when adding
  local holder = CreateFrame("Frame", nil, p)
  local list = newList(holder, { { "Player", 0, 220 }, { "Class", 220, 140 }, { "Reserves", 360, 90 } }, 0,
    { buttons = { { key = "edit", x = -16, w = 56, right = true } } })
  list:Sortable("roster", { { "name" }, { "class" }, { "count", true } }, "name")
  local count = label(p, 12, C.muted)
  count:SetPoint("TOPLEFT", 0, -10)
  local addBtn = button(p, "Add player", 100, 26, function() adding = true editing = nil PEL:Fire("DATA") end)
  addBtn:SetPoint("TOPRIGHT", 0, -2)
  local clear = confirmButton(p, "Clear roster...", 130, 26, function()
    Aw:ClearRoster()
    editing, adding = nil, nil
  end)
  clear:SetPoint("RIGHT", addBtn, "LEFT", -8, 0)
  clear.text:SetTextColor(C.red[1], C.red[2], C.red[3])

  -- the edit card
  local card = box(p, C.bg, C.outer)
  card:SetPoint("BOTTOMLEFT", 0, 0)
  card:SetPoint("BOTTOMRIGHT", 0, 0)
  card:SetHeight(128)
  local ct = label(card, 12, C.muted)
  ct:SetPoint("TOPLEFT", 18, -14)
  local cn = label(card, 12, C.muted, "RIGHT")
  cn:SetPoint("TOPRIGHT", -18, -14)
  local nl = label(card, 12, C.muted)
  nl:SetPoint("TOPLEFT", 18, -38)
  nl:SetText("Name")
  local fName = inputBox(card, 180)
  fName:SetPoint("TOPLEFT", 18, -56)
  local cl = label(card, 12, C.muted)
  cl:SetPoint("TOPLEFT", 214, -38)
  cl:SetText("Class")
  local fClass = dropdown(card, 120, 24, function()
    local o = { { value = "", text = "Unknown" } }
    for _, c in ipairs(Aw.CLASSES) do o[#o + 1] = { value = c, text = c:sub(1, 1) .. c:sub(2):lower() } end
    return o
  end)
  fClass:SetPoint("TOPLEFT", 214, -56)
  local function done(ok, why)
    if ok then editing, adding = nil, nil PEL:Fire("DATA")
    elseif why then PEL:Print(why) end
  end
  local save = button(card, "Save", 90, 30, function()
    if adding then done(Aw:AddPlayer(fName:GetText(), fClass:GetValue()))
    elseif editing then done(Aw:EditPlayer(editing, fName:GetText(), fClass:GetValue())) end
  end, true)
  save:SetPoint("BOTTOMLEFT", 18, 14)
  local cancel = button(card, "Cancel", 90, 30, function() editing, adding = nil, nil PEL:Fire("DATA") end)
  cancel:SetPoint("LEFT", save, "RIGHT", 8, 0)
  local remove = confirmButton(card, "Remove player", 140, 30, function()
    if editing then done(Aw:RemovePlayer(editing)) end
  end)
  remove:SetPoint("BOTTOMRIGHT", -18, 14)
  remove.text:SetTextColor(C.red[1], C.red[2], C.red[3])
  fName:SetScript("OnEnterPressed", function(self) self:ClearFocus() save:Click() end)
  fName:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

  -- Reserve weeks (Dec 22): whoever can edit awards (Aw.canEdit). This week's reserves first,
  -- then older items that still have weeks. Each - / + saves straight away.
  local WK_MAX, WK_ROW = 6, 26
  local wkHead = label(card, 12, C.muted)
  wkHead:SetPoint("TOPLEFT", 18, -92)
  wkHead:SetText("Reserve weeks")
  local wkNote = label(card, 11, C.muted)
  wkNote:SetPoint("LEFT", wkHead, "RIGHT", 10, 0)
  wkNote:SetText("Saved as you click. Weeks already used by a win stay in history.")
  local wkRows = {}
  for i = 1, WK_MAX do
    local r = CreateFrame("Frame", nil, card)
    r:SetHeight(WK_ROW)
    r:SetPoint("TOPLEFT", 18, -(110 + (i - 1) * WK_ROW))
    r:SetPoint("RIGHT", -18, 0)
    r.name = label(r, 12, C.text)
    r.name:SetPoint("LEFT", 0, 0)
    r.name:SetWidth(300)
    r.name:SetWordWrap(false)
    r.tag = label(r, 11, C.muted)
    r.tag:SetPoint("LEFT", 310, 0)
    r.minus = button(r, "-", 24, 20, function() if r.id then Aw:SetWeeks(editing, r.id, R.weeksFor(PEL.state, editing, r.id) - 1) end end)
    r.minus:SetPoint("LEFT", 400, 0)
    r.value = label(r, 13, C.text, "CENTER")
    r.value:SetPoint("LEFT", r.minus, "RIGHT", 4, 0)
    r.value:SetWidth(30)
    r.plus = button(r, "+", 24, 20, function() if r.id then Aw:SetWeeks(editing, r.id, R.weeksFor(PEL.state, editing, r.id) + 1) end end)
    r.plus:SetPoint("LEFT", r.value, "RIGHT", 4, 0)
    r.range = label(r, 11, C.muted)
    r.range:SetPoint("LEFT", r.plus, "RIGHT", 12, 0)
    r:Hide()
    wkRows[i] = r
  end
  local function weekItems(name)
    local out, seen = {}, {}
    for _, id in ipairs(activeItems(name)) do out[#out + 1] = { id = id, now = true } seen[id] = true end
    local older = {}
    for id in pairs(PEL.state.weeks[name] or {}) do
      if not seen[id] and R.weeksFor(PEL.state, name, id) > 0 then older[#older + 1] = id end
    end
    table.sort(older)
    for _, id in ipairs(older) do out[#out + 1] = { id = id } end
    return out
  end
  local shownFor

  return function()
    if PEL.UI.pendingRosterEdit then editing = PEL.UI.pendingRosterEdit adding = nil PEL.UI.pendingRosterEdit = nil end
    local can = Aw.canEdit()
    if not can then editing, adding = nil, nil end
    if editing and not PEL.state.players[editing] then editing = nil end
    local open = can and (editing or adding)
    -- weeks rows: while editing a player (open already needs Aw.canEdit)
    local wk = (open and editing) and weekItems(editing) or {}
    local showWk = open and editing
    wkHead:SetShown(showWk and true or false) wkNote:SetShown(showWk and true or false)
    local nWk = math.min(#wk, WK_MAX)
    for i, r in ipairs(wkRows) do
      local it = wk[i]
      if it and showWk then
        r.id = it.id
        r.name:SetText(itemLabel(it.id))
        r.tag:SetText(it.now and (hex(C.green) .. "this week|r") or "older")
        local n = R.weeksFor(PEL.state, editing, it.id)
        r.value:SetText(tostring(n))
        local lo, hi = R.rollRange(math.max(n, 1), PEL.state.cfg)
        r.range:SetText(n > 0 and ("rolls " .. lo .. "-" .. hi) or "")
        if n > 0 then r.minus:Enable() else r.minus:Disable() end
        r:Show()
      else
        r.id = nil
        r:Hide()
      end
    end
    local cardH = 128 + (showWk and (34 + math.max(nWk, 1) * WK_ROW) or 0)
    if showWk and nWk == 0 then wkNote:SetText("No reserves with weeks.") elseif showWk then wkNote:SetText("Saved as you click. Weeks already used by a win stay in history.") end
    card:SetHeight(cardH)
    holder:ClearAllPoints()
    holder:SetPoint("TOPLEFT", 0, -36)
    holder:SetPoint("BOTTOMRIGHT", 0, open and (cardH + 12) or 0)
    card:SetShown(open and true or false)
    addBtn:SetShown(can)
    clear:SetShown(can)
    -- fill the card only when it opens, so an update arriving mid-edit keeps your typing
    local target = open and (adding and "+add" or editing) or nil
    if open and target ~= shownFor then
      if adding then
        ct:SetText("ADD PLAYER")
        cn:SetText("Softres imports add players too")
        fName:SetText("")
        fClass:SetValue("")
        remove:Hide()
      else
        local pl = PEL.state.players[editing]
        ct:SetText("EDITING " .. editing:upper())
        cn:SetText("Removing keeps their awards; weeks and +1s go to the reset history")
        fName:SetText(editing)
        fClass:SetValue(pl and pl.class or "")
        remove:Show()
      end
    end
    shownFor = target
    if not open then closeMenu() end
    local rows, n = {}, 0
    local names = list:Order(U.sortedKeys(PEL.state.players), function(nm, key)
      if key == "name" then return nm:lower() end
      if key == "count" then return #activeItems(nm) end
      local c = PEL.state.players[nm].class
      return c and c ~= "" and c:lower() or nil
    end)
    for _, name in ipairs(names) do
      local pl = PEL.state.players[name]
      n = n + 1
      local row = {
        classColor(pl.class) .. name .. "|r",
        (pl.class and pl.class ~= "") and (pl.class:sub(1, 1) .. pl.class:sub(2):lower()) or hex(C.red) .. "Unknown|r",
        tostring(#activeItems(name)),
        selected = (editing == name) or nil,
      }
      if can then row.btn = { edit = { text = "Edit", fn = function() editing = name adding = nil PEL:Fire("DATA") end } } end
      rows[#rows + 1] = row
    end
    count:SetText(n .. (n == 1 and " player" or " players"))
    if #rows == 0 then rows[1] = { hex(C.muted) .. "No players yet. Import a Softres.it string, or add one.|r" } end
    list:Set(rows)
  end
end

B["reserves/By item"] = function(p)
  local holder = CreateFrame("Frame", nil, p)
  holder:SetPoint("TOPLEFT", 0, 0)
  holder:SetPoint("BOTTOMRIGHT", 0, 34)
  local list = newList(holder, { { "Item", 0, 270 }, { "Reserves", 270, 70 }, { "Reserved by (most weeks first)", 340, 440 } }, 0,
    { rowH = 70, icon = true })
  list:Sortable("byitem", { { "item" }, { "count", true } }, "count", true)
  local note = label(p, 12, C.muted)
  note:SetPoint("BOTTOMLEFT", 0, 6)
  note:SetText("Click an item to see its prio classes and who would roll first.")
  return function()
    note:SetShown(PEL.Prio.enabled())
    local byItem = {}
    for name, items in pairs(PEL.state.active) do
      for id in pairs(items) do
        byItem[id] = byItem[id] or {}
        table.insert(byItem[id], name)
      end
    end
    local ids = {}
    for id in pairs(byItem) do ids[#ids + 1] = id end
    table.sort(ids, function(a, b)
      if #byItem[a] ~= #byItem[b] then return #byItem[a] > #byItem[b] end
      return a < b
    end)
    list:Order(ids, function(id, key) return key == "item" and itemName(id):lower() or #byItem[id] end)
    local rows = {}
    for _, id in ipairs(ids) do
      local names = byItem[id]
      table.sort(names, function(a, b)
        local wa, wb = R.weeksFor(PEL.state, a, id), R.weeksFor(PEL.state, b, id)
        if wa ~= wb then return wa > wb end
        return a < b
      end)
      local chips = {}
      for _, n in ipairs(names) do
        local pl = PEL.state.players[n]
        chips[#chips + 1] = { kind = "dark", text = classColor(pl and pl.class) .. n .. "|r  " .. hex(C.gold) .. R.weeksFor(PEL.state, n, id) .. "|r" }
      end
      rows[#rows + 1] = { itemLabel(id), "          " .. #names, { chips = chips }, item = id }
    end
    if #rows == 0 then rows[1] = { hex(C.muted) .. "No reserves yet.|r" } end
    list:Set(rows)
  end
end

B["reserves/Import"] = function(p)
  local RIGHT_W = 330
  local left = box(p, C.card, C.cardEdge)
  left:SetPoint("TOPLEFT", 0, 0)
  left:SetPoint("BOTTOMRIGHT", -(RIGHT_W + 16), 0)
  local h1 = label(left, 12, C.muted)
  h1:SetPoint("TOPLEFT", 18, -16)
  h1:SetText("1 \194\183 PASTE THE SOFTRES.IT EXPORT")
  local eb = multiline(left, 18, 42, 400, 380)

  -- right: what was found
  local found = box(p, C.card, C.cardEdge)
  found:SetPoint("TOPRIGHT", 0, 0)
  found:SetSize(RIGHT_W, 150)
  local h2 = label(found, 12, C.muted)
  h2:SetPoint("TOPLEFT", 18, -16)
  h2:SetText("2 \194\183 WHAT WAS FOUND")
  local rowsF = {}
  for i, name in ipairs({ "Instance", "Raiders", "Reserves", "Counts for raid week" }) do
    local l = label(found, 13, C.muted)
    l:SetPoint("TOPLEFT", 18, -36 - (i - 1) * 20)
    l:SetText(name)
    local v = label(found, 13, C.text, "RIGHT")
    v:SetPoint("TOPRIGHT", -18, -36 - (i - 1) * 20)
    v:SetWidth(180)
    v:SetWordWrap(false)
    rowsF[i] = v
  end
  local foundNote = label(found, 12, C.green)
  foundNote:SetPoint("TOPLEFT", 18, -118)
  foundNote:SetWidth(RIGHT_W - 36)
  foundNote:SetWordWrap(true)
  foundNote:SetJustifyV("TOP")

  -- right: needs a look
  local look = box(p, C.bg, C.goldEdge)
  look:SetPoint("TOPRIGHT", found, "BOTTOMRIGHT", 0, -8)
  look:SetSize(RIGHT_W, 110)
  local h3 = label(look, 12, C.gold)
  h3:SetPoint("TOPLEFT", 18, -16)
  h3:SetText("NEEDS A LOOK")
  local lookText = label(look, 13, C.text)
  lookText:SetPoint("TOPLEFT", 18, -38)
  lookText:SetWidth(RIGHT_W - 36)
  lookText:SetWordWrap(true)
  lookText:SetJustifyV("TOP")

  local result = label(p, 13, C.text)
  local current
  local go, cancel

  local function doCheck()
    current = nil
    local doc, err = PEL.Softres.decode(eb:GetText() or "")
    if not doc then
      for _, v in ipairs(rowsF) do v:SetText("") end
      foundNote:SetTextColor(C.red[1], C.red[2], C.red[3])
      foundNote:SetText("Could not read that: " .. tostring(err))
      lookText:SetText("")
      return
    end
    local sm = PEL.Softres.summary(doc)
    current = doc
    rowsF[1]:SetText(#sm.instances > 0 and table.concat(sm.instances, ", ") or "unknown")
    rowsF[2]:SetText(tostring(sm.players))
    rowsF[3]:SetText(tostring(sm.reserves))
    rowsF[4]:SetText(hex(C.gold) .. "Week of " .. date("%b %d", U.weekStart()) .. "|r")
    foundNote:SetTextColor(C.green[1], C.green[2], C.green[3])
    foundNote:SetText("Weeks added: " .. sm.reserves .. ". Importing the same week twice never counts it twice.")
    local reserves, classes = PEL.Softres.reserves(doc)
    local looks = {}
    for name in pairs(reserves) do
      local canon = PEL:Canonical(name)
      local pl = PEL.state.players[canon]
      if not pl then looks[#looks + 1] = name .. " is not in the roster yet. They will be added." end
    end
    table.sort(looks)
    lookText:SetText(#looks > 0 and table.concat(looks, "\n") or hex(C.muted) .. "Nothing to flag.|r")
  end

  local check = button(p, "Check", 100, 26, doCheck)
  check:SetPoint("TOPLEFT", look, "BOTTOMLEFT", 0, -12)
  go = button(p, "Import and count this week", RIGHT_W, 32, function()
    if not PEL.Softres.canImport() then
      foundNote:SetText(hex(C.red) .. "Only the master looter can import, or an officer while the group has none.|r")
      return
    end
    -- always read what's in the box now (Dec 22): it used to reuse the export
    -- from the last Check, so a newly pasted one said "No changes" until Cancel
    doCheck()
    if not current then return end
    local res, err = PEL.Softres.import(current)
    if not res then
      foundNote:SetText(hex(C.red) .. tostring(err or "Only the master looter can import, or an officer while the group has none.") .. "|r")
      return
    end
    if res.changed and PEL.Announce then PEL.Announce.softresImported() end
    foundNote:SetTextColor(C.green[1], C.green[2], C.green[3])
    local msg = res.changed and string.format("Imported. %d raiders' reserves changed%s.", #res.changes,
      #res.swapped > 0 and (" (swapped: " .. table.concat(res.swapped, ", ") .. ")") or "") or "No changes: these reserves were already in."
    if #res.added > 0 then msg = msg .. " New players added: " .. table.concat(res.added, ", ") end
    foundNote:SetText(msg)
  end, true)
  go:SetPoint("TOPRIGHT", look, "BOTTOMRIGHT", 0, -10)
  cancel = button(p, "Cancel", RIGHT_W, 26, function()
    eb:SetText("")
    current = nil
    for _, v in ipairs(rowsF) do v:SetText("") end
    foundNote:SetText("")
    lookText:SetText("")
  end)
  cancel:SetPoint("TOPRIGHT", go, "BOTTOMRIGHT", 0, -6)
  check:ClearAllPoints()
  check:SetPoint("BOTTOMLEFT", left, "BOTTOMLEFT", 12, 10)

  return function()
    if PEL.Softres.canImport() then go:Enable() else go:Disable() foundNote:SetText(hex(C.red) .. "Only the master looter can import, or an officer while the group has none.|r") end
  end
end

local RULE_DEFS = {
  reserves = {
    rules = {
      { key = "reservesPerPlayer", label = "Reserves per player", desc = "Soft reserves each raider can hold", min = 1, max = 4 },
      { key = "weekCap", label = "Weeks cap", desc = "Most weeks that add to the weighted roll", min = 2, max = 10 },
    },
    prefs = {
      { key = "highlightMine", label = "Highlight my reserves", desc = "Gold marker on your own row" },
      { key = "showWeeks", label = "Show weeks", desc = "Show weeks reserved beside each item" },
    },
  },
  roll = {
    rules = {
      { key = "prioEnabled", bool = true, label = "Use prio",
        desc = "Off: every reserve counts and there are no prio stages. On: reserves count only in prio.",
        set = function(on) PEL:SetPrioEnabled(on) end },
    },
    buttons = true,
    prefs = { { key = "altClickRoll", staff = true, label = "Alt+Click opens a roll", desc = "When you're master looter: Alt+Click an item, then press Start Roll" } } },
    auto = { note = "Rules are on the Rules tab. Reserved items are never auto-looted unless a rule names that exact item." },
  trades = { note = "Trades are read from this character. Each raider's addon logs the trades they make." },
  prio = { note = "BiS settings (how far down the lists count, by class or by spec) are on the BiS tab. Officers change them there." },
  dist = {
    rules = {
      { key = "maxMsArmorWins", label = "MS armor wins", desc = "Main spec armor wins before a +1 applies", min = 1, max = 3 },
      { key = "maxMsWeaponWins", label = "MS weapon or trinket wins", desc = "Main spec weapon or trinket wins before a +1", min = 1, max = 3 },
      { key = "maxReserveWins", label = "Reserve wins", desc = "Items a raider can win with reserves", min = 1, max = 4 },
      { key = "maxOsWins", label = "OS wins", desc = "Off spec wins before an off spec +1", min = 1, max = 3 },
    },
  },
}


----------------------------------------------------------------------
-- Bags, auto-loot rules, trades
----------------------------------------------------------------------
local function throttled(p, seconds, fn)
  local acc = 0
  p:SetScript("OnUpdate", function(_, dt)
    acc = acc + (dt or 0)
    if acc >= seconds then acc = 0 if p:IsShown() then fn() end end
  end)
end

local function tonight()
  -- awards from the last 14 hours
  local cutoff = time() - 14 * 3600
  local out = {}
  for _, e in ipairs(PEL.Awards:Entries()) do
    if (e.t or 0) >= cutoff then out[#out + 1] = e end
  end
  return out
end

local function awardStatus(e)
  if e.given == "master loot" then return hex(C.green) .. "Looted directly|r", "done" end
  if e.given == "trade" then return hex(C.green) .. "Traded|r", "done" end
  if e.given == "manual" then return hex(C.green) .. "Marked handed over|r", "done" end
  if e.given == "dismissed" then return hex(C.muted) .. "Dismissed|r", "done" end
  if e.given then return hex(C.green) .. "Given (" .. tostring(e.given) .. ")|r", "done" end
  if e.waiting or PEL.Trade:Waiting(e.name) > 0 then return hex(C.gold) .. "Waiting for trade|r", "waiting" end
  return hex(C.red) .. "Not handed over|r", "open"
end
UI.awardStatus = awardStatus

B["bags/Bags"] = function(p)
  -- A small pop-out: loot in the master looter's bags that can still be traded.
  -- On top, what is still to roll (with a Roll button and "Announce to raid");
  -- below, what is awarded but not traded yet (with the winner and a Trade button).
  local Bags = PEL.Bags
  local holder = CreateFrame("Frame", nil, p)
  holder:SetPoint("TOPLEFT", 0, 0)
  holder:SetPoint("BOTTOMRIGHT", 0, 44)
  local list = newList(holder, { { "Item", 0, 190 }, { "Winner", 190, 90 }, { "Time left", 280, 70 } }, 0,
    { rowH = 40, icon = true, buttons = { { key = "act", x = -8, w = 56, right = true } } })
  local announce = button(p, "Announce to raid", 150, 28, function() Bags:AnnounceUnrolled() end, true)
  announce:SetPoint("BOTTOMLEFT", 0, 6)
  local count = label(p, 12, C.muted)
  count:SetPoint("LEFT", announce, "RIGHT", 12, 0)

  local scanned, open, awaiting = 0, {}, {}
  local function refresh()
    if not PEL:CanManage() then
      list:Set({ { hex(C.muted) .. "Master looter only.|r" } })
      announce:Disable()
      return
    end
    local now = GetTime and GetTime() or time()
    if scanned == 0 or now - scanned > 20 then open, awaiting = Bags.split() scanned = now end
    local function timeCell(it)
      local left = math.max(0, it.left - (now - (it.scannedAt or now)))
      local ck = left < 900 and "red" or (left < 3600 and "gold" or "green")
      return left, { chip = ck, text = Bags.timeText(math.floor(left)) }
    end
    local out, nOpen, nWait = {}, 0, 0
    for _, it in ipairs(open) do
      local left, cell = timeCell(it)
      if left > 0 then
        nOpen = nOpen + 1
        out[#out + 1] = { it.link, hex(C.muted) .. "-|r", cell, item = it.itemId,
          btn = { act = { text = "Roll", fn = function() if PEL.Roll:Stage(it.link) then PEL.UI:OpenRoll() end end } } }
      end
    end
    if #out == 0 then out[1] = { hex(C.muted) .. "Nothing left to roll.|r" } end
    local waitRows = {}
    for _, w in ipairs(awaiting) do
      local it, e = w.it, w.award
      local left, cell = timeCell(it)
      if left > 0 then
        nWait = nWait + 1
        local pl = PEL.state.players[e.name]
        waitRows[#waitRows + 1] = { it.link, classColor(pl and pl.class) .. e.name .. "|r", cell, item = it.itemId,
          btn = { act = { text = "Trade", fn = function()
            PEL.Trade:Award(e.name, it.itemId, it.link)
            if not e.waiting and PEL.Awards and PEL.Awards.canEdit and PEL.Awards.canEdit() then e.waiting = true PEL:Fire("DATA") end
          end } } }
      end
    end
    if #waitRows > 0 then
      out[#out + 1] = { stage = true, "Awarded, not traded yet" }
      for _, r in ipairs(waitRows) do out[#out + 1] = r end
    end
    count:SetText(nOpen .. " to roll \194\183 " .. nWait .. " to trade")
    if nOpen == 0 then announce:Disable() else announce:Enable() end
    list:Set(out)
  end
  throttled(p, 5, refresh)
  PEL:On("BAGS", function() scanned = 0 end)
  PEL:On("DATA", function() scanned = 0 end)
  return refresh
end

B["auto/Rules"] = function(p)
  local Bags = PEL.Bags
  local MAXROWS = 8
  local ROW = 46

  local banner = label(p, 12, C.muted)
  banner:SetPoint("TOPLEFT", 0, -6)
  banner:SetText("Greens and blues go to the disenchanter (@DE), grey and white to you (@ML). Epics are rolled. Reserved items are always skipped.")

  local card = box(p, C.card, C.cardEdge)
  card:SetPoint("TOPLEFT", 0, -42)
  card:SetPoint("TOPRIGHT", -296, -42)
  card:SetHeight(MAXROWS * ROW + 38)
  local function head(text, x)
    local h = label(card, 12, C.muted)
    h:SetPoint("TOPLEFT", x, -11)
    h:SetText(text)
  end
  head("ON", 16) head("QUALITY IS", 76) head("OR ITEM ID", 262) head("GIVE TO", 342)

  local rowsUI = {}
  for i = 1, MAXROWS do
    local r = {}
    local top = -(34 + (i - 1) * ROW)
    r.holder = CreateFrame("Frame", nil, card)
    r.holder:SetPoint("TOPLEFT", 0, top)
    r.holder:SetPoint("TOPRIGHT", 0, top)
    r.holder:SetHeight(ROW)
    hline(r.holder, C.rowLine, 0)
    r.on = toggle(r.holder, function(self)
      local rule = Bags.settings().autoRules[i]
      if rule then rule.enabled = self:GetChecked() and true or false end
    end)
    r.on:SetPoint("LEFT", 16, 0)
    local function setRule(field, v)
      local rule = Bags.settings().autoRules[i]
      if rule and PEL:CanManage() then rule[field] = v PEL:Fire("AUTO") end
    end
    r.op = dropdown(r.holder, 56, 28, function()
      local o = {}
      for _, op in ipairs(Bags.OPS) do o[#o + 1] = { value = op, text = op } end
      return o
    end, function(v) setRule("op", v) end)
    r.op:SetPoint("LEFT", 76, 0)
    r.qual = dropdown(r.holder, 116, 28, function()
      local o = {}
      for q = 0, 5 do o[#o + 1] = { value = q, text = Bags.QUALITY[q] or tostring(q) } end
      return o
    end, function(v) setRule("quality", v) end)
    r.qual:SetPoint("LEFT", r.op, "RIGHT", 4, 0)
    r.item = inputBox(r.holder, 70)
    r.item:SetPoint("LEFT", 262, 0)
    r.item:SetNumeric(true)
    r.item:SetScript("OnEnterPressed", function(self)
      local rule = Bags.settings().autoRules[i]
      if rule then rule.itemId = tonumber(self:GetText()) end
      self:ClearFocus()
      PEL:Fire("AUTO")
    end)
    r.del = button(r.holder, "X", 28, 28, function() Bags:RemoveRule(i) end)
    r.del:SetPoint("RIGHT", -16, 0)
    -- names have two words, so this box takes all the room up to the X button
    r.to = inputBox(r.holder, 150)
    r.to:ClearAllPoints()
    r.to:SetPoint("LEFT", 342, 0)
    r.to:SetPoint("RIGHT", r.del, "LEFT", -8, 0)
    r.to:SetScript("OnEnterPressed", function(self)
      local rule = Bags.settings().autoRules[i]
      if rule then rule.target = PEL:Canonical(self:GetText()) end
      self:ClearFocus()
      PEL:Fire("AUTO")
    end)
    rowsUI[i] = r
  end
  local empty = label(card, 13, C.muted)
  empty:SetPoint("TOPLEFT", 16, -50)
  empty:SetText("No rules yet. Add one below.")

  local add = button(p, "Add rule", 110, 34, function()
    if #Bags.settings().autoRules < MAXROWS then Bags:AddRule({ op = ">=", quality = 2 }) end
  end, true)
  add:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -14)
  local master = button(p, "", 170, 34, function()
    local s = Bags.settings()
    s.autoEnabled = not s.autoEnabled
    PEL:Fire("AUTO")
  end)
  master:SetPoint("LEFT", add, "RIGHT", 10, 0)
  local state = chip(p, "", "gray")
  state:SetPoint("LEFT", master, "RIGHT", 12, 0)

  local lr = box(p, C.card, C.cardEdge)
  lr:SetPoint("TOPLEFT", card, "TOPRIGHT", 16, 0)
  lr:SetSize(280, 190)
  local lt = label(lr, 11, C.muted)
  lt:SetPoint("TOPLEFT", 16, -14)
  lt:SetText("LAST RUN")
  local lbody = label(lr, 12, C.text)
  lbody:SetPoint("TOPLEFT", 16, -36)
  lbody:SetWidth(248)
  lbody:SetWordWrap(true)
  lbody:SetJustifyV("TOP")

  PEL:On("AUTO", function() if p:IsShown() then PEL.UI:RefreshAll() end end)

  return function()
    local s = Bags.settings()
    if s.lastRun then
      local parts = {}
      for who, n in pairs(s.lastRun.by) do parts[#parts + 1] = n .. " to " .. who end
      table.sort(parts)
      lbody:SetText(s.lastRun.n .. " item" .. (s.lastRun.n == 1 and "" or "s") .. " handed out " .. dateText(s.lastRun.t) .. "\n" .. table.concat(parts, "\n"))
    else
      lbody:SetText(hex(C.muted) .. "No auto-loot has run yet.|r")
    end
    empty:SetShown(#s.autoRules == 0)
    for i, r in ipairs(rowsUI) do
      local rule = s.autoRules[i]
      if rule then r.holder:Show() else r.holder:Hide() end
      if rule then
        r.on:SetChecked(rule.enabled ~= false)
        r.op:SetValue(rule.op)
        r.qual:SetValue(rule.quality)
        r.item:SetText(rule.itemId and tostring(rule.itemId) or "")
        r.to:SetText(rule.target or "")
      end
    end
    master:SetText(s.autoEnabled and "Turn auto-loot off" or "Turn auto-loot on")
    state:Set(s.autoEnabled and "ON" or "OFF", s.autoEnabled and "green" or "gray")
    if PEL:CanManage() then add:Enable() master:Enable() else add:Disable() master:Disable() end
  end
end

function UI.tonightCards()
  local cards = {}
  for _, e in ipairs(tonight()) do
    local status = awardStatus(e)
    local steps = {
      { text = "Dropped", kind = "dark" },
      { text = "Awarded to " .. e.name .. " \194\183 " .. kindText(e.kind), kind = (e.kind == "MS" and "ms") or (e.kind == "OS" and "os") or (e.kind == "TM" and "tm") or "reserve" },
    }
    local bad = false
    -- every trade of this item that involves the winner: the hand-over, then
    -- anything they passed it on to
    local chain = {}
    for _, x in ipairs(PEL.Trade.chain(e.item, (e.t or 0) - 60)) do
      if U.samePlayer(x.to or "", e.name) or U.samePlayer(x.from or "", e.name) then chain[#chain + 1] = x end
    end
    for _, x in ipairs(chain) do
      local toWinner = U.samePlayer(x.to or "", e.name)
      local passed = (not toWinner) and U.samePlayer(x.from or "", e.name)
      steps[#steps + 1] = {
        text = (passed and ("Passed on to " .. tostring(x.to)) or ("Traded to " .. tostring(x.to)))
               .. ((not passed and x.from and x.from ~= PEL:Me()) and (" by " .. x.from) or "")
               .. " \194\183 " .. (date and date("%H:%M", x.t or 0) or ""),
        kind = toWinner and "green" or "gold" }
    end
    if #chain > 0 then
      -- shown above
    elseif e.given == "trade" then
      steps[#steps + 1] = { text = "Traded to " .. e.name, kind = "green" }
    elseif e.given then
      steps[#steps + 1] = { text = (e.given == "manual" and "Marked handed over") or (e.given == "dismissed" and "Dismissed") or ("Given (" .. tostring(e.given) .. ")"), kind = "green" }
    else
      steps[#steps + 1] = { text = "Not handed over yet", kind = (time() - (e.t or 0)) > 300 and "red" or "gray" }
      bad = (time() - (e.t or 0)) > 300
    end
    local card = { item = e.item, steps = steps, note = tostring(status or ""), bad = bad,
                   right = { text = (date and date("%H:%M", e.t or 0) or ""), kind = "gray" } }
    if not e.given and PEL.Awards and PEL.Awards.canEdit and PEL.Awards.canEdit() then
      card.buttons = { { text = "Mark handed over", fn = function() PEL.Trade:MarkGiven(e, "manual") end } }
      if bad then card.buttons[2] = { text = "Dismiss", ghost = true, fn = function() PEL.Trade:MarkGiven(e, "dismissed") end } end
    end
    cards[#cards + 1] = card
  end
  if #cards == 0 then cards[1] = { title = hex(C.muted) .. "No awards in the last 14 hours.|r" } end
  return cards
end

B["trades/Tonight"] = function(p)
  local list = cardList(p, 0)
  return function()
    list:Set(UI.tonightCards())
  end
end

B["trades/Tradable now"] = function(p)
  local holder = CreateFrame("Frame", nil, p)
  holder:SetPoint("TOPLEFT", 0, 0)
  holder:SetPoint("BOTTOMRIGHT", 0, 44)
  local list = newList(holder, { { "Item", 0, 270 }, { "Held by", 270, 130 }, { "Awarded to", 400, 170 }, { "Trade time left", 580, 140 } }, 0, { rowH = 52, icon = true })
  list:Sortable("tradable", { { "item" }, nil, { "who" }, { "left" } }, "bags")
  local note = label(p, 12, C.muted)
  note:SetPoint("BOTTOMLEFT", 0, 6)
  note:SetWidth(760)
  note:SetWordWrap(true)
  note:SetText("Only items that can still be traded to raid members. When the timer hits zero the item drops off this list and stays in the history.")
  local function refresh()
    if not PEL.Bags then return end
    local rows = {}
    local me = PEL:Me() or ""
    -- the master looter reads their own bags; everyone else sees the copy the
    -- master looter shares (their own bags aren't the raid's loot)
    local source
    if PEL:RealMasterLooter() then
      source = PEL.Bags:Scan()
    else
      local held, by = PEL.Bags.heldList()
      if by then source, me = held, by else source = PEL.Bags:Scan() end
    end
    for _, it in ipairs(source) do
      if it.left then
        local who, winner = hex(C.muted) .. "Not awarded|r", nil
        for _, e in ipairs(tonight()) do
          if e.item == it.itemId then winner = e.name who = classColor(PEL.state.players[e.name] and PEL.state.players[e.name].class) .. e.name .. "|r" .. (e.given and ("  " .. hex(C.muted) .. "traded|r") or "") break end
        end
        local ck = it.left < 900 and "red" or (it.left < 3600 and "gold" or "green")
        rows[#rows + 1] = { it.link or itemLabel(it.itemId), me, who, { chip = ck, text = PEL.Bags.timeText(math.floor(it.left)) .. " left" }, item = it.link or it.itemId,
                            by = { item = itemName(it.itemId):lower(), who = winner and winner:lower() or nil, left = it.left } }
      end
    end
    list:Order(rows, function(row, key) return row.by[key] end)
    if #rows == 0 then rows[1] = { hex(C.muted) .. "Nothing in your bags has a trade timer.|r" } end
    list:Set(rows)
  end
  throttled(p, 15, refresh)
  return refresh
end

local function dismissedStore()
  local st = PEL.state
  if type(st.dismissed) ~= "table" then st.dismissed = {} end
  if type(PEL.db.dismissed) == "table" then
    for k, v in pairs(PEL.db.dismissed) do st.dismissed[k] = v end
    PEL.db.dismissed = nil
  end
  return st.dismissed
end

local function mismatchCards()
  local cards = {}
  -- dismissals live in the shared data so the master looter's choices reach everyone
  local dis = dismissedStore()
  local aw = tonight()
  local canEdit = PEL.Awards and PEL.Awards.canEdit and PEL.Awards.canEdit()
  for _, e in ipairs(aw) do
    local _, kind = awardStatus(e)
    local key = "a" .. tostring(e.id)
    if kind == "open" and (time() - (e.t or 0)) > 300 and not dis[key] then
      local c = { item = e.item, bad = true, right = { text = "Needs a look", kind = "red" },
        steps = { { text = "Dropped", kind = "dark" }, { text = "Awarded to " .. e.name .. " \194\183 " .. kindText(e.kind), kind = "ms" }, { text = "Never handed over", kind = "red" } },
        note = "The award was logged but no trade or master loot was seen." }
      if canEdit then
        c.buttons = { { text = "Accept trade", fn = function() PEL.Trade:MarkGiven(e, "manual") end },
                      { text = "Dismiss", ghost = true, fn = function() PEL.Trade:DismissMismatch(key) end } }
      end
      cards[#cards + 1] = c
    end
  end
  local cutoff = time() - 14 * 3600
  for _, t in ipairs(PEL.state.trades or {}) do
    local key = "t" .. tostring(t.t) .. ":" .. tostring(t.itemId)
    if (t.t or 0) >= cutoff and not dis[key] and not t.back then   -- given back: nothing to award
      -- matched: it went to the winner, or the winner passed it on (shown on Tonight)
      local matched
      for _, e in ipairs(aw) do
        if e.item == t.itemId and (U.samePlayer(e.name, t.to or "") or U.samePlayer(e.name, t.from or "")) then matched = true break end
      end
      if not matched then
        local c = { item = t.itemId, bad = true, right = { text = "Needs a look", kind = "gold" },
          steps = { { text = "Traded to " .. tostring(t.to), kind = "green" }, { text = "No matching award", kind = "red" } },
          note = "A trade happened for an item nobody was awarded." }
        if canEdit then
          c.buttons = { { text = "Record winner", fn = function()
                            local added = PEL.Awards:Add(t.to, t.itemId, "MS")
                            if added then PEL.Trade:MarkGiven(added, "trade") end
                          end },
                        { text = "Disenchanted", ghost = true, fn = function() PEL.Trade:DismissMismatch(key) end },
                        { text = "Dismiss", ghost = true, fn = function() PEL.Trade:DismissMismatch(key) end } }
        end
        cards[#cards + 1] = c
      end
    end
  end
  return cards
end
UI.mismatchCards = mismatchCards

B["trades/Mismatches"] = function(p)
  local holder = CreateFrame("Frame", nil, p)
  holder:SetPoint("TOPLEFT", 0, 0)
  holder:SetPoint("BOTTOMRIGHT", 0, 44)
  local list = cardList(holder, 0)
  local note = label(p, 12, C.muted)
  note:SetPoint("BOTTOMLEFT", 0, 6)
  note:SetWidth(760)
  note:SetWordWrap(true)
  note:SetText("Mismatches appear when only one side reports a trade, or an award is never handed over. Nothing changes until an officer decides.")
  return function()
    local cards = mismatchCards()
    if #cards == 0 then cards[1] = { title = hex(C.green) .. "Everything matches.|r" } end
    list:Set(cards)
  end
end

-- "Copies  - 2 +": how many of the item this roll hands out. w:Update(session, can).
local function copiesControl(parent)
  local Roll = PEL.Roll
  local w = CreateFrame("Frame", nil, parent)
  w:SetSize(150, 20)
  local plus = button(w, "+", 20, 20, function() local s = Roll.session if s then Roll:SetCount((s.count or 1) + 1) end end)
  plus:SetPoint("RIGHT", 0, 0)
  local n = label(w, 12, C.text, "CENTER")
  n:SetPoint("RIGHT", plus, "LEFT", -2, 0) n:SetWidth(18)
  local minus = button(w, "-", 20, 20, function() local s = Roll.session if s then Roll:SetCount((s.count or 1) - 1) end end)
  minus:SetPoint("RIGHT", n, "LEFT", -2, 0)
  local l = label(w, 10, C.muted, "RIGHT")
  l:SetPoint("RIGHT", minus, "LEFT", -6, 0)
  l:SetText("COPIES")
  for _, b in ipairs({ plus, minus }) do
    b:HookScript("OnEnter", function(self)
      if not GameTooltip then return end
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText("Copies in this roll")
      GameTooltip:AddLine("Two dropped? Set 2: one roll, and the top 2 players win one each. Award goes to the next player after each copy.", 0.7, 0.7, 0.7, true)
      GameTooltip:Show()
    end)
    b:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  end
  function w:Update(s, can)
    local c, on = s and s.count or 1, s and can and not s.awarded and not s.direct
    n:SetText(c)
    n:SetTextColor(unpack(c > 1 and C.gold or C.text))
    if on and c < Roll.MAX_COPIES then plus:Enable() else plus:Disable() end
    if on and c > #(s.winners or {}) + 1 then minus:Enable() else minus:Disable() end
  end
  return w
end
-- "WINNER", or "WINNER, COPY 2 OF 3"
local function winnerCaption(s)
  if not s or (s.count or 1) < 2 then return "WINNER" end
  return "WINNER, COPY " .. math.min(s.count, #(s.winners or {}) + (s.awarded and 0 or 1)) .. " OF " .. s.count
end
-- "Awarded to Ann, Bob"
local function winnerNames(s)
  local t = {}
  for _, w in ipairs(s.winners or {}) do t[#t + 1] = w.name end
  return #t > 0 and table.concat(t, ", ") or s.awarded or ""
end

B["roll/Roll order"] = function(p)
  local Roll = PEL.Roll
  local QC = { [0] = { 0.62, 0.62, 0.62 }, [1] = { 1, 1, 1 }, [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 }, [4] = { 0.718, 0.424, 0.941 }, [5] = { 1, 0.5, 0 } }
  local RIGHT_W = 248

  -- header: icon, name, sub on the left; responded count and status chip on the right
  local iconEdge = p:CreateTexture(nil, "BACKGROUND")
  iconEdge:SetSize(48, 48)
  iconEdge:SetPoint("TOPLEFT", 0, 0)
  local iconBg = p:CreateTexture(nil, "BORDER")
  iconBg:SetSize(44, 44)
  iconBg:SetPoint("CENTER", iconEdge)
  setColor(iconBg, { 0.098, 0.102, 0.098, 1 })
  local icon = p:CreateTexture(nil, "ARTWORK")
  icon:SetSize(38, 38)
  icon:SetPoint("CENTER", iconEdge)
  if icon.SetTexCoord then icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
  local tipHit = CreateFrame("Frame", nil, p)
  tipHit:SetPoint("TOPLEFT", 0, 0)
  tipHit:SetSize(420, 48)
  tipHit:EnableMouse(true)
  tipHit:SetScript("OnEnter", function(self) showItemTip(self, self.ref) end)
  tipHit:SetScript("OnLeave", hideTip)
  local head = label(p, 20, C.text)
  head:SetPoint("TOPLEFT", 62, -2)
  head:SetWidth(380)
  head:SetWordWrap(false)
  local sub = label(p, 13, C.muted)
  sub:SetPoint("TOPLEFT", 62, -28)
  sub:SetWidth(380)
  sub:SetWordWrap(false)
  local status = chip(p, "", "gold")
  status:SetPoint("TOPRIGHT", 0, -8)
  local responded = label(p, 13, C.muted, "RIGHT")
  responded:SetPoint("RIGHT", status, "LEFT", -12, 0)

  -- left: ranking card
  local box0 = CreateFrame("Frame", nil, p)
  box0:SetPoint("TOPLEFT", 0, -60)
  box0:SetPoint("BOTTOMRIGHT", -(RIGHT_W + 16), 0)
  local list = newList(box0, { { "Player \194\183 click to pick the winner", 0, 190 }, { "Range", 190, 80 }, { "Rolled", 270, 56, nil, "big" }, { "Check", 330, 110 } }, 0, { rowH = 32 })
  local data = {}

  -- right: one compact card. Winner, award, kind, note, then the roll controls.
  local IN = RIGHT_W - 28
  local right = box(p, C.card, C.cardEdge)
  right:SetPoint("TOPRIGHT", 0, -60)
  right:SetSize(RIGHT_W, 300)
  local selLabel = label(right, 11, C.muted)
  selLabel:SetPoint("TOPLEFT", 14, -12)
  selLabel:SetText("WINNER")
  local copies = copiesControl(right)
  copies:SetPoint("TOPRIGHT", -14, -8)
  local selName = label(right, 18, C.text)
  selName:SetPoint("TOPLEFT", 14, -28)
  selName:SetWidth(IN)
  selName:SetWordWrap(false)
  -- shown only when the officer overrides the roll order
  local note = CreateFrame("Frame", nil, right)
  note:SetPoint("TOPLEFT", 14, -52)
  note:SetSize(IN, 28)
  local noteText = label(note, 11, C.gold)
  noteText:SetPoint("TOPLEFT", 0, 0)
  noteText:SetWidth(IN)
  noteText:SetWordWrap(true)
  noteText:SetJustifyV("TOP")
  local award = button(right, "Award", IN, 36, function() Roll.pressAward() end, true)
  award:SetPoint("TOPLEFT", 14, -84)
  local third = math.floor((IN - 12) / 3)
  local kinds = {}
  for i, k in ipairs({ "MS", "OS", "TM" }) do
    local b = button(right, k, third, 26, function() Roll:SetKind(k) end)
    b:SetPoint("TOPLEFT", 14 + (i - 1) * (third + 6), -126)
    kinds[k] = b
  end
  local explain = label(right, 11, C.muted)
  explain:SetPoint("TOPLEFT", 14, -158)
  explain:SetWidth(IN)
  explain:SetWordWrap(true)
  explain:SetJustifyV("TOP")
  local reason = inputBox(right, IN)
  reason:SetPoint("TOPLEFT", 14, -190)
  reason:SetScript("OnTextChanged", function(self)
    if Roll.session then Roll.session.reason = self:GetText() Roll.saveSession() end
  end)
  local back = button(right, "Back to suggested winner", IN, 22, function()
    if Roll.session then Roll.session.selected = nil Roll.saveSession() PEL:Fire("ROLL") end
  end)
  back:SetPoint("TOPLEFT", 14, -220)
  -- roll controls, one row along the bottom of the card
  hline(right, C.line, -250)
  local rr = button(right, "Re-roll", third, 26, function() Roll:Reroll() end)
  rr:SetPoint("TOPLEFT", 14, -260)
  local closeB = button(right, "Close", third, 26, function() Roll:Stop() end)
  closeB:SetPoint("TOPLEFT", 14 + third + 6, -260)
  local cancelB = button(right, "Cancel", third, 26, function() Roll:Clear() end)
  cancelB:SetPoint("TOPLEFT", 14 + 2 * (third + 6), -260)
  cancelB.tone = "danger"

  list.onClick = function(i)
    local d = data[i]
    if d and d.name then Roll:Select(d.name) end
  end

  local function timeLeft(s)
    if s.closed then return nil end
    local left = s.seconds - ((s.startedAtT and GetTime and GetTime() or time()) - (s.startedAtT or s.startedAt))
    if left < 0 then left = 0 end
    left = math.ceil(left)
    return string.format("%d:%02d", math.floor(left / 60), left % 60)
  end

  local function setKinds(active, enabled)
    for k, b in pairs(kinds) do
      b.tone = (k == active) and "active" or nil
      if enabled then b:Enable() else b:Disable() end
    end
  end

  local function refresh()
    local s = Roll.session
    local can = Roll.canRun()
    if not s then
      setColor(iconEdge, C.line)
      tipHit.ref = nil
      icon:SetTexture(nil)
      head:SetText(hex(C.muted) .. "No roll running|r")
      head:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
      sub:SetText("Alt+Click an item in your bags or loot window.")
      status:Hide()
      responded:SetText("")
      list:Set({ { hex(C.muted) .. "Nothing here. Keep it mellow.|r" } })
      data = {}
      selName:SetText(hex(C.muted) .. "Nobody|r")
      selLabel:SetText("WINNER") copies:Update(nil) cancelB:SetText("Cancel")
      note:Hide()
      award:SetText("Award")
      closeB:Show() cancelB:Show()
      award:Disable(); closeB:Disable(); cancelB:Disable(); rr:Disable(); back:Hide()
      setKinds(nil, false)
      explain:SetText("")
      return
    end
    status:Show()
    local item = Roll.info(s.item.link or s.item.id)
    local qc = QC[item.quality or -1] or C.text
    tipHit.ref = s.item.link or s.item.id
    setColor(iconEdge, qc)
    icon:SetTexture(item.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    head:SetText(((s.count or 1) > 1 and (s.count .. "x ") or "") .. (item.name or ("Item " .. s.item.id)))
    head:SetTextColor(qc[1], qc[2], qc[3])
    local slot = item.equipLoc and item.equipLoc ~= "" and _G[item.equipLoc] or nil
    local armor = (item.category == "weapon" and "Weapon") or (item.category == "trinket" and "Trinket") or "Armor"
    local parts = {}
    for _, x in ipairs({ slot, armor }) do if x and x ~= "" then parts[#parts + 1] = x end end
    local okp, pi = pcall(PEL.Prio.ItemFor, PEL.Prio, s.item.id, item.category, {})
    local pr = okp and pi and pi.prio and pi.prio[1]
    if pr and #pr > 0 then
      local t = {}
      for _, tok in ipairs(pr) do t[#t + 1] = (tok:gsub(":", " ")):gsub("(%a)(%a*)", function(c, d2) return c:upper() .. d2:lower() end) .. " MS" end
      parts[#parts + 1] = "Prio: " .. table.concat(t, ", ")
    end
    sub:SetText(table.concat(parts, "  \194\183  "))
    local answered, rolled = 0, 0
    for _ in pairs(s.interest) do answered = answered + 1 end
    for _ in pairs(s.rolls) do rolled = rolled + 1 end
    local total = 0
    for _ in pairs(s.present or {}) do total = total + 1 end
    total = math.max(total, answered)
    responded:SetText(total > 0 and (answered .. " of " .. total .. " responded") or (answered .. " responded \194\183 " .. rolled .. " rolled"))
    local won = s.winners or {}
    if s.awarded then status:Set("Awarded to " .. winnerNames(s), "green")
    elseif #won > 0 then status:Set(#won .. " of " .. s.count .. " awarded", "gold")
    elseif s.closed then status:Set("Closed", "gray")
    else status:Set("Rolling \194\183 " .. (timeLeft(s) or ""), "gold") end

    local ranking = Roll:Ranking() or {}
    local winner, def = Roll:Winner()
    local _, inLine = Roll:InLine(s, ranking)
    local rows, d = {}, {}
    if #won > 0 then
      rows[1], d[1] = { "Awarded", stage = true }, {}
      for _, w in ipairs(won) do
        local pl = PEL.state.players[w.name]
        rows[#rows + 1] = { classColor(pl and pl.class) .. w.name .. "|r", w.min and (w.min .. "\226\128\147" .. w.max) or "-", w.roll and tostring(w.roll) or "-",
                            hex(C.green) .. (w.kind == "DE" and "Disenchant" or "Won") .. "|r" }
        d[#d + 1] = {}
      end
    end
    for si, stage in ipairs(ranking) do
      rows[#rows + 1] = { si .. " \194\183 " .. stage.label, stage = true, stageRight = (si == (function() for k, st in ipairs(ranking) do for _, en in ipairs(st.entries) do if en.name == winner then return k end end end end)()) and winner and "winner so far" or nil }
      d[#d + 1] = {}
      for _, e in ipairs(stage.entries) do
        local pl = PEL.state.players[e.name]
        local wk = (e.weeks and e.weeks > 0) and (" " .. hex(C.muted) .. e.weeks .. " wks|r") or ""
        local sug = (e.name == def and not s.selected) and "Suggested" or nil
        local rollText = e.roll and tostring(e.roll) or hex(C.muted) .. "waiting|r"
        local check = hex(C.muted) .. "-|r"
        if e.roll and e.valid then check = hex(C.green) .. "OK|r"
        elseif e.roll then check = hex(C.red) .. (e.why or "Invalid") .. "|r" end
        local rng = e.min .. "\226\128\147" .. e.max
        if e.max ~= 100 or e.min ~= 1 then rng = hex(C.gold) .. rng .. "|r" end
        rows[#rows + 1] = { sug and { text = classColor(pl and pl.class) .. e.name .. "|r" .. wk, tag = sug } or (classColor(pl and pl.class) .. e.name .. "|r" .. wk), rng, rollText, check, selected = (e.name == winner or inLine[e.name] or false) }
        d[#d + 1] = { name = e.name }
      end
    end
    local skipped = Roll:Skipped()
    if #skipped > 0 then
      rows[#rows + 1] = { "Not ranked", stage = true }
      d[#d + 1] = {}
      for _, e in ipairs(skipped) do
        rows[#rows + 1] = { e.name .. (e.kind and (" " .. hex(C.muted) .. e.kind .. "|r") or ""), "-", e.roll and tostring(e.roll) or "-", hex(C.red) .. e.why .. "|r" }
        d[#d + 1] = {}
      end
    end
    if #rows == 0 then rows[1] = { hex(C.muted) .. "Waiting for answers and rolls...|r" } d[1] = {} end
    data = d
    list:Set(rows)

    local pl = winner and PEL.state.players[winner]
    selName:SetText(winner and (classColor(pl and pl.class) .. winner .. "|r") or hex(C.muted) .. (#won > 0 and "Nobody else|r" or "Nobody yet|r"))
    selLabel:SetText(winnerCaption(s))
    copies:Update(s, can)
    -- some copies are handed out: this keeps those awards and ends the roll
    cancelB:SetText(#won > 0 and "Finish" or "Cancel")
    cancelB.tone = #won == 0 and "danger" or nil
    if Roll:OwnWinPending() then
      noteText:SetText("YOU WON THIS! Press Award to record it. The next roll waits until you do.")
      note:Show() back:SetShown(s.selected and def and s.selected ~= def and true or false)
    elseif s.selected and def and s.selected ~= def then
      noteText:SetText("Not the top of the roll order. " .. def .. " ranks first, and you are overriding that.")
      note:Show() back:Show()
    else
      note:Hide() back:Hide()
    end
    local kindLabel = s.kind or "default"
    local canAward = can and (not (IsInGroup and IsInGroup()) or (PEL.Awards and PEL.Awards.canEdit and PEL.Awards.canEdit()))
    award:SetText(winner and ("Award to " .. winner .. (s.kind and (" as " .. s.kind) or "")) or "Award")
    if canAward and winner and not s.awarded then award:Enable() else award:Disable() end
    setKinds(s.kind, can and not s.awarded)
    explain:SetText(s.kind and ("Counts as " .. s.kind .. ". The override and your name are logged.") or "Kind follows the stage the winner is in. Pick MS, OS or TM to override.")
    -- once awarded there is nothing left to close or cancel
    if s.awarded then closeB:Hide() cancelB:Hide() else closeB:Show() cancelB:Show() end
    if can and not s.closed then closeB:Enable() else closeB:Disable() end
    if can then cancelB:Enable() rr:Enable() else cancelB:Disable() rr:Disable() end
  end
  throttled(p, 1, refresh)
  return refresh
end

----------------------------------------------------------------------
-- Settings > Keybindings: click "Not set", press a key. X clears it.
----------------------------------------------------------------------
----------------------------------------------------------------------
-- Settings: every setting lives here, grouped by area.
----------------------------------------------------------------------
-- Cards of rows, each row a label, a description and one control on the right.
-- group = { title=, rows={ { label=, desc=, make=function(holder) return refreshFn end } } }
local function customSettings(parent, groups, opts)
  local sf = CreateFrame("ScrollFrame", nil, parent)
  sf:SetAllPoints()
  sf:EnableMouseWheel(true)
  sf:SetScript("OnMouseWheel", function(self, delta)
    local cur, max = self:GetVerticalScroll(), self:GetVerticalScrollRange()
    if type(cur) ~= "number" or type(max) ~= "number" then return end
    self:SetVerticalScroll(math.max(0, math.min(max, cur - delta * 60)))
  end)
  local child = CreateFrame("Frame", nil, sf)
  local sw = sf:GetWidth()
  child:SetSize((type(sw) == "number" and sw > 200) and sw or 800, 10)
  sf:SetScrollChild(child)
  local y, refreshers = 0, {}
  local ROW = 40
  if opts and opts.banner then
    local bn = box(child, C.goldBg, C.goldEdge)
    bn:SetPoint("TOPLEFT", 0, 0)
    bn:SetPoint("TOPRIGHT", 0, 0)
    bn:SetHeight(26)
    local t = label(bn, 11, C.gold)
    t:SetPoint("LEFT", 10, 0)
    t:SetText(opts.banner)
    y = 34
  end
  for _, g0 in ipairs(groups) do
    -- rows marked needsPrio are left out while prio is off (they return after a /reload)
    local g = { title = g0.title, rows = {} }
    for _, r in ipairs(g0.rows) do
      if not r.needsPrio or (PEL.Prio and PEL.Prio.enabled()) then g.rows[#g.rows + 1] = r end
    end
    local h = label(child, 11, C.muted)
    h:SetPoint("TOPLEFT", 2, -y)
    h:SetText(string.upper(g.title))
    y = y + 16
    local c = box(child, C.card, C.cardEdge)
    c:SetPoint("TOPLEFT", 0, -y)
    c:SetPoint("TOPRIGHT", 0, -y)
    c:SetHeight(#g.rows * ROW + 2)
    y = y + #g.rows * ROW + 2 + 10
    for i, r in ipairs(g.rows) do
      local top = -(1 + (i - 1) * ROW)
      if i > 1 then hline(c, C.rowLine, top) end
      local holder = CreateFrame("Frame", nil, c)
      holder:SetPoint("TOPLEFT", 0, top)
      holder:SetPoint("TOPRIGHT", 0, top)
      holder:SetHeight(ROW)
      local n = label(holder, 12, C.text)
      n:SetPoint("TOPLEFT", 12, -6)
      n:SetText(r.label)
      local d = label(holder, 11, C.muted)
      d:SetPoint("TOPLEFT", 12, -22)
      d:SetText(r.desc or "")
      local fn = r.make(holder)
      if fn then refreshers[#refreshers + 1] = fn end
    end
  end
  child:SetHeight(y + 8)
  return function() for _, fn in ipairs(refreshers) do fn() end end
end

-- Settings > General: personal, for everyone.
B["prefs/General"] = function(p)
  local M = PEL.MyRolls
  local function onoff(get, set)
    return function(h)
      local t = toggle(h, function(self) set(self:GetChecked() and true or false) end)
      t:SetPoint("RIGHT", -16, 0)
      return function() t:SetChecked(get() and true or false) end
    end
  end
  local function mine(key) return onoff(function() return M.get(key) end, function(on) M.set(key, on) end) end
  return customSettings(p, {
    { title = "Roll window", rows = {
      { label = "Show the roll window", desc = "Opens when a roll starts. Off: a chat line instead, and /pxl popup opens it.", make = mine("rollWindow") },
      { label = "Close after roll", desc = "The window closes once you pick. /pxl popup brings it back.", make = mine("closeAfterRoll") },
      { label = "Show it for items I can't use", desc = "Armor, weapons, class items or levels you can't use. Off: no window, and you pass automatically.",
        make = onoff(function() return not M.get("hideUnusable") end, function(on) M.set("hideUnusable", not on) end) },
      { label = "Big text when a roll starts", desc = "In the middle of the screen, when the master looter can't post a raid warning", make = mine("startWarning") },
      { label = "Show everyone's rolls", desc = "The live list under the buttons. Off: a small window with only the buttons.", make = mine("showRolls") },
    } },
    { title = "Items you want", rows = {
      { label = "Tell me when one drops", desc = "Chat message and on-screen alert for items you reserved or listed in Auto Roll", make = mine("notifyDrops") },
      { label = "Sound when one is rolled", desc = "Plays when a roll starts for an item you reserved or listed", make = function(h)
          local dd = dropdown(h, 150, 22, function() return M.SOUNDS end, function(v) M.set("wantSound", v) M.play(v) end)
          dd:SetPoint("RIGHT", -16, 0)
          return function() dd:SetValue(M.get("wantSound")) end
        end },
    } },
    { title = "Auto roll", rows = {
      { label = "Roll for me", desc = "Rolls or passes on its own for the items on your list", make = mine("autoRoll") },
      { label = "Your list", desc = "Pick the items, and what to do for each", make = function(h)
          local b = button(h, "Manage list...", 120, 24, function() UI:Detach("prefs", "Auto roll") end)
          b:SetPoint("RIGHT", -16, 0)
        end },
    } },
    { title = "Raids run with Gargul", rows = {
      { label = "Show Gargul rolls", desc = "In a pug whose master looter uses Gargul: its rolls open in this addon's window. Off while you run Gargul yourself.", make = mine("gargulRolls") },
    } },
    { title = "Trades in chat", rows = {
      { label = "Announce my trades", desc = "In raid or party chat: who traded what to whom. The trade window has a tick box for just one trade.", make = function(h)
          local dd = dropdown(h, 190, 22, function() return { { value = "ml", text = "When I'm master looter" }, { value = "always", text = "Every trade" }, { value = "never", text = "Never" } } end,
            function(v) M.set("tradeSay", v) end)
          dd:SetPoint("RIGHT", -16, 0)
          return function() dd:SetValue(M.get("tradeSay")) end
        end },
      { label = "Always announce enchants", desc = "Also when you're not master looter: who enchanted what, and for whom", make = mine("tradeSayEnchants") },
    } },
    { title = "Minimap", rows = {
      { label = "Show minimap button", desc = "The round badge on the minimap edge. /pxl minimap does the same.",
        make = onoff(function() return PEL.MinimapButton and PEL.MinimapButton.isShown() end,
                     function(on) if PEL.MinimapButton then PEL.MinimapButton.setShown(on) end end) },
    } },
  })
end

-- Settings > Auto Roll: the items you want (or never want), and what to do.
B["prefs/Auto roll"] = function(p)
  local M = PEL.MyRolls
  local ROWS, ROW = 9, 38
  local offset = 0
  local on = toggle(p, function(self) M.set("autoRoll", self:GetChecked() and true or false) end)
  on:SetPoint("TOPLEFT", 2, -4)
  local t = label(p, 13, C.text)
  t:SetPoint("LEFT", on, "RIGHT", 10, 0)
  local note = label(p, 11, C.muted)
  note:SetPoint("TOPLEFT", 2, -32)
  note:SetText("Items here also count as ones you want: you hear about them when they drop or are rolled. Pass items stay quiet.")

  -- add: type an id, shift-click a link, or drop the item on the box
  local box1 = inputBox(p, 300)
  box1:SetPoint("TOPLEFT", 0, -54)
  local act = dropdown(p, 130, 24, function() return M.actions() end)
  act:SetPoint("LEFT", box1, "RIGHT", 8, 0)
  act:SetValue("ASK")
  local function addNow()
    if M.add(box1:GetText(), act:GetValue() or "ASK") then box1:SetText("") box1:ClearFocus()
    else PEL:Print("Shift-click an item, drop it on the box, or type its item ID.") end
  end
  local add = button(p, "Add", 70, 24, addNow, true)
  add:SetPoint("LEFT", act, "RIGHT", 8, 0)
  box1:SetScript("OnEnterPressed", addNow)
  local hint = label(p, 11, C.muted)
  hint:SetPoint("LEFT", add, "RIGHT", 12, 0)
  hint:SetText("Shift-click, drop, or type an item ID")
  local function drop()
    local kind, id = nil, nil
    if GetCursorInfo then kind, id = GetCursorInfo() end
    if kind == "item" and id then
      if ClearCursor then ClearCursor() end
      M.add(id, act:GetValue() or "ASK")
    end
  end
  box1:SetScript("OnReceiveDrag", drop)
  box1:SetScript("OnMouseUp", drop)
  local function insert(link)
    if link and box1:IsVisible() and box1:HasFocus() then box1:SetText(link) end
  end
  if hooksecurefunc then
    if type(ChatEdit_InsertLink) == "function" then hooksecurefunc("ChatEdit_InsertLink", insert)
    elseif ChatFrameUtil and ChatFrameUtil.InsertLink then hooksecurefunc(ChatFrameUtil, "InsertLink", insert) end
  end

  local card = box(p, C.card, C.cardEdge)
  card:SetPoint("TOPLEFT", 0, -90)
  card:SetPoint("TOPRIGHT", 0, -90)
  card:SetHeight(ROWS * ROW + 2)
  card:EnableMouseWheel(true)
  local rows, refresh = {}, nil
  for i = 1, ROWS do
    local r = CreateFrame("Button", nil, card)
    r:SetPoint("TOPLEFT", 0, -(1 + (i - 1) * ROW))
    r:SetPoint("TOPRIGHT", 0, -(1 + (i - 1) * ROW))
    r:SetHeight(ROW)
    if i > 1 then hline(r, C.rowLine, 0) end
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(24, 24)
    r.icon:SetPoint("LEFT", 12, 0)
    if r.icon.SetTexCoord then r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
    r.name = label(r, 13, C.text)
    r.name:SetPoint("LEFT", 46, 0)
    r.del = button(r, "Remove", 70, 22, function() M.remove(r.item) end)
    r.del:SetPoint("RIGHT", -12, 0)
    r.act = dropdown(r, 130, 22, function() return M.actions() end, function(v) M.add(r.item, v) end)
    r.act:SetPoint("RIGHT", r.del, "LEFT", -8, 0)
    r:SetScript("OnEnter", function(self)
      if self.item and GameTooltip then GameTooltip:SetOwner(self, "ANCHOR_CURSOR") GameTooltip:SetHyperlink("item:" .. self.item) GameTooltip:Show() end
    end)
    r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    rows[i] = r
  end
  local empty = label(card, 13, C.muted)
  empty:SetPoint("TOPLEFT", 14, -14)
  empty:SetText("No items yet. Add one above.")
  local count = label(p, 11, C.muted)
  count:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 2, -6)
  card:SetScript("OnMouseWheel", function(_, d)
    offset = math.max(0, math.min(#M.items() - ROWS, offset - d))
    refresh()
  end)
  refresh = function()
    local list = M.items()
    offset = math.max(0, math.min(offset, #list - ROWS))
    on:SetChecked(M.get("autoRoll"))
    t:SetText(M.get("autoRoll") and "Auto roll is on" or "Auto roll is off: your list only tells you about items")
    empty:SetShown(#list == 0)
    for i, r in ipairs(rows) do
      local e = list[i + offset]
      r:SetShown(e ~= nil)
      r.item = e and e.item
      if e then
        local info = PEL.Roll.info(e.item)
        local q = QUALITY_RGB[info.quality or -1] or C.text
        r.icon:SetTexture(info.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        r.name:SetText(info.name or ("Item " .. e.item))
        r.name:SetTextColor(q[1], q[2], q[3])
        r.act:SetValue(e.act)
      end
    end
    count:SetText(#list > ROWS and ((offset + 1) .. "-" .. math.min(#list, offset + ROWS) .. " of " .. #list .. ", scroll for more") or "")
  end
  return refresh
end
B["prefs/Roll"] = function(p) return buildSettings(p, RULE_DEFS.roll) end
B["prefs/Reserves"] = function(p) return buildSettings(p, RULE_DEFS.reserves) end
B["prefs/Distribution"] = function(p) return buildSettings(p, RULE_DEFS.dist) end

B["prefs/Prio"] = function(p)
  local Bis = PEL.Bis
  local function pick(holder, getOptions, onPick)
    local b = dropdown(holder, 190, 30, getOptions, onPick)
    b:SetPoint("RIGHT", -16, 0)
    return b
  end
  return customSettings(p, { { title = "BiS lists", rows = {
    { label = "Count down to", desc = "How far down a class's BiS list still counts for prio", make = function(h)
        local b = pick(h, function()
          local o = {}
          for r = 1, 5 do o[#o + 1] = { value = r, text = Bis.RANK_LABEL[r] } end
          return o
        end, function(v) Bis.setMaxRank(v) end)
        return function() b:SetValue(Bis.cfg().maxRank) if PEL:CanEditRules() then b:Enable() else b:Disable() end end
      end },
    { label = "Match by", desc = "Use the whole class or the player's spec", make = function(h)
        local b = pick(h, function() return { { value = false, text = "Class" }, { value = true, text = "Spec" } } end,
          function(v) Bis.setBySpec(v) end)
        return function() b:SetValue(Bis.cfg().bySpec and true or false) if PEL:CanEditRules() then b:Enable() else b:Disable() end end
      end },
    { label = "Skip raiders who wear better", desc = "Drop a raider from prio when their gear already beats the item", make = function(h)
        local t = toggle(h, function(self) Bis.setGear(self:GetChecked()) end)
        t:SetPoint("RIGHT", -16, 0)
        return function() t:SetChecked(Bis.cfg().gear ~= false) if PEL:CanEditRules() then t:Enable() else t:Disable() end end
      end },
  } } })
end

local function masterLooterGroups()
  local Bags = PEL.Bags
  -- mlOnly: only the master looter may change it; everyone else sees it locked
  local function pref(key, default, mlOnly)
    local function may() if mlOnly then return PEL:CanEditRules() end return PEL:CanManage() end
    return function(h)
      local t = toggle(h, function(self)
        if may() then PEL.db.settings.prefs[key] = self:GetChecked() and true or false end
      end)
      t:SetPoint("RIGHT", -16, 0)
      return function()
        local v = PEL.db.settings.prefs[key]
        if v == nil then v = default end
        t:SetChecked(v and true or false)
        if mlOnly then if may() then t:Enable() else t:Disable() end end
      end
    end
  end
  local D = PEL.Announce.DEFAULTS
  return {
    { title = "Raid announcements", rows = {
      { label = "Announce when I become master looter", desc = "Once per raid, in raid or party chat", make = pref("announceMasterLooter", D.announceMasterLooter) },
      { label = "Announce when a roll starts", desc = "Item, time to roll and who reserved it", make = pref("announceStart", D.announceStart) },
      { label = "Raid warning when a roll starts", desc = "Without lead or assist, everyone's addon shows it on screen instead", make = pref("announceStartInRW", D.announceStartInRW) },
      { label = "Show who reserved the item", desc = "Reserved by, most weeks first", make = pref("announceReserved", D.announceReserved) },
      { label = "Show prio for the item", desc = "Which classes have prio, from BiS or hand-set lists", make = pref("announcePrio", D.announcePrio), needsPrio = true },
      { label = "Countdown in chat", desc = "5 seconds to roll, 4, 3, 2, 1", make = pref("announceCountdown", D.announceCountdown) },
      { label = "Say who is rolling with a +1", desc = "In raid chat as they roll: main spec +1 for that kind of item, or off spec +1", make = pref("announcePlusOneRolls", D.announcePlusOneRolls) },
      { label = "Stop message when the roll ends", desc = "Stop rolling, in raid warning", make = pref("announceEnd", D.announceEnd) },
    } },
    { title = "Award announcements", rows = {
      { label = "Announce awards", desc = "Item, winner and roll type", make = pref("announceAward", D.announceAward) },
      { label = "Include the winner's +1 count", desc = "Added to the award message when it is above zero", make = pref("announceAwardPlusOnes", D.announceAwardPlusOnes) },
      { label = "Award in raid warning", desc = "Needs raid lead or assist", make = pref("announceAwardInRW", D.announceAwardInRW) },
      { label = "Also tell guild chat", desc = "Only when the winner is in your guild", make = pref("announceGuild", D.announceGuild) },
    } },
    { title = "Whispers and soft reserves", rows = {
      { label = "Answer !sr and !plusone by whisper", desc = "Master looter only. Also !po and !+1", make = pref("whisperCommands", D.whisperCommands) },
      { label = "Announce when reserves are imported", desc = "Tells the raid to whisper !sr to check theirs", make = pref("announceSoftres", D.announceSoftres) },
    } },
    { title = "Loot posting", rows = {
      { label = "Post loot to /raid", desc = "Once per corpse, as master looter", make = pref("postLoot", true) },
      { label = "Include greens and below", desc = "Also list uncommon items in the post", make = pref("postGreens", false) },
    } },
    { title = "Auto-loot", rows = {
      { label = "If the target can't take the item", desc = "Keep it, ask each time, or leave it on the corpse", make = function(h)
          -- a choice from a set is always a dropdown
          local OPTS = { { value = "keep", text = "Keep it" }, { value = "ask", text = "Ask me" }, { value = "leave", text = "Leave it" } }
          local dd = dropdown(h, 120, 22, function() return OPTS end, function(v)
            Bags.settings().autoFallback = v
            PEL:Fire("AUTO")
          end)
          dd:SetPoint("RIGHT", -16, 0)
          return function() dd:SetValue(Bags.settings().autoFallback or "keep") end
        end },
      { label = "Disenchanter", desc = "Gets @DE auto-loot and the Roll window's DE button", make = function(h)
          local eb = inputBox(h, 190)
          eb:SetPoint("RIGHT", -16, 0)
          -- saved on Enter and when the box loses focus, so clearing it and
          -- clicking away really clears it (it used to need Enter)
          local function save(self)
            local txt = (self:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
            local v = txt ~= "" and PEL:Canonical(txt) or ""
            if v == (Bags.settings().autoDisenchanter or "") then return end
            Bags.settings().autoDisenchanter = v
            PEL:Print(v ~= "" and ("Disenchanter set to " .. v .. ".") or "Disenchanter cleared.")
            PEL:Fire("AUTO")
          end
          eb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
          eb:SetScript("OnEditFocusLost", save)
          return function()
            if not eb:HasFocus() then eb:SetText(Bags.settings().autoDisenchanter or "") end
          end
        end },
    } },
    { title = "Auto-award", rows = {
      { label = "Auto-award to", desc = "Who the \"Auto-award\" key gives items to. Set the key in Settings > Keybindings.", make = function(h)
          local function opts()
            local o = { { value = "", text = "Nobody" } }
            local cur = Bags.settings().autoAwardTo
            for _, x in ipairs(UI.playerOptions(cur ~= "" and cur or nil)) do o[#o + 1] = x end
            return o
          end
          local dd = dropdown(h, 170, 22, opts, function(v) Bags.settings().autoAwardTo = v PEL:Fire("AUTO") end)
          dd:SetPoint("RIGHT", -16, 0)
          return function() dd:SetValue(Bags.settings().autoAwardTo or "") end
        end },
      { label = "Counts as", desc = "Transmog and disenchant never give a +1", make = function(h)
          local OPTS = { { value = "TM", text = "Transmog" }, { value = "DE", text = "Disenchant" }, { value = "OS", text = "Off spec" }, { value = "MS", text = "Main spec" } }
          local dd = dropdown(h, 120, 22, function() return OPTS end, function(v) Bags.settings().autoAwardKind = v end)
          dd:SetPoint("RIGHT", -16, 0)
          return function() dd:SetValue(Bags.settings().autoAwardKind or "TM") end
        end },
    } },
    { title = "Raid drop tracking", rows = {
      { label = "Track raid drops", desc = "Record dropped items when you open raid loot as master looter", make = function(h)
          local t = toggle(h, function(self)
            if PEL.Drops then PEL.Drops.set("enabled", self:GetChecked() and true or false) end
          end)
          t:SetPoint("RIGHT", -16, 0)
          return function() t:SetChecked(PEL.Drops and PEL.Drops.settings().enabled ~= false) end
        end },
      { label = "Minimum drop quality", desc = "Soft-reserved items are always tracked regardless of quality", make = function(h)
          local OPTS = {
            { value = 4, text = "Epic (Purple)" },
            { value = 3, text = "Rare (Blue)" },
            { value = 2, text = "Uncommon (Green)" },
          }
          local dd = dropdown(h, 145, 22, function() return OPTS end, function(v)
            if PEL.Drops then PEL.Drops.set("minQuality", tonumber(v) or 4) end
          end)
          dd:SetPoint("RIGHT", -16, 0)
          return function() dd:SetValue(PEL.Drops and PEL.Drops.settings().minQuality or 4) end
        end },
      { label = "Include raid trash", desc = "Also record qualifying drops from raid trash mobs", make = function(h)
          local t = toggle(h, function(self)
            if PEL.Drops then PEL.Drops.set("includeTrash", self:GetChecked() and true or false) end
          end)
          t:SetPoint("RIGHT", -16, 0)
          return function() t:SetChecked(PEL.Drops and PEL.Drops.settings().includeTrash ~= false) end
        end },
    } },
  }
end

B["prefs/Announcements"] = function(p)
  local g = masterLooterGroups()
  return customSettings(p, { g[1], g[2], g[3] })
end

B["prefs/Master looter"] = function(p)
  local g = masterLooterGroups()
  return customSettings(p, { g[4], g[5], g[6], g[7] }, { banner = "Used when you're master looter. Set them any time; they only change your own addon." })
end

B["prefs/Keybindings"] = function(p)
  local K = PEL.Keys
  local ROW = 28
  local rows = {}
  local listening
  local y = 0
  local msg = label(p, 12, C.muted)
  msg:SetPoint("BOTTOMLEFT", 0, 4)
  msg:SetWidth(760)
  msg:SetWordWrap(true)
  msg:SetText("Click a key box, then press the key or combination you want. Esc cancels. Keys work anywhere in the game.")

  local lastGroup
  local groups = {}
  for _, a in ipairs(K.ACTIONS) do
    groups[a.group] = groups[a.group] or {}
    table.insert(groups[a.group], a)
  end
  local rollParts = {}   -- the Roll tools heading and card: master looter only (Dec 22)
  local function refresh()
    local ml = PEL:IsMasterLooter()
    for _, w in ipairs(rollParts) do w:SetShown(ml and true or false) end
    for _, r in ipairs(rows) do
      local key = K.map()[r.a.id]
      if listening == r.a.id then r.key:SetText("Press a key...") r.key.tone = "active"
      else r.key:SetText(key or "Not set") r.key.tone = key and nil or nil end
      r.key.text:SetTextColor((key and C.text or C.muted)[1], (key and C.text or C.muted)[2], (key and C.text or C.muted)[3])
      if listening == r.a.id then r.key.text:SetTextColor(C.gold[1], C.gold[2], C.gold[3]) end
      if key then r.clear:Show() else r.clear:Hide() end
    end
  end
  for _, g in ipairs({ "Windows", "Roll" }) do
    local h = label(p, 11, C.muted)
    h:SetPoint("TOPLEFT", 2, -y)
    h:SetText(string.upper(g == "Roll" and "Roll tools" or g))
    y = y + 16
    local list = groups[g]
    local card = box(p, C.card, C.cardEdge)
    card:SetPoint("TOPLEFT", 0, -y)
    card:SetPoint("TOPRIGHT", 0, -y)
    card:SetHeight(#list * ROW + 2)
    if g == "Roll" then rollParts[1], rollParts[2] = h, card end
    for i, a in ipairs(list) do
      local top = -(1 + (i - 1) * ROW)
      if i > 1 then hline(card, C.rowLine, top) end
      local l = label(card, 12, C.text)
      setFont(l, 12, true)
      l:SetPoint("TOPLEFT", 12, top - 8)
      l:SetText(a.label)
      local r = { a = a }
      r.key = button(card, "", 150, 22, function(self)
        if listening == a.id then K.CancelListen() listening = nil refresh() return end
        listening = a.id
        refresh()
        K.Listen(function(s)
          listening = nil
          if s then
            local _, note = K.Set(a.id, s)
            msg:SetText(note and (a.label .. ": " .. s .. ". " .. note .. ".") or (a.label .. " is now " .. s .. "."))
          else
            msg:SetText("Cancelled.")
          end
          refresh()
        end)
      end)
      r.key.minW = 150
      r.key:SetPoint("TOPRIGHT", -36, top - 3)
      r.clear = button(card, "x", 24, 22, function() K.Clear(a.id) msg:SetText(a.label .. " cleared.") refresh() end)
      r.clear:SetPoint("TOPRIGHT", -6, top - 3)
      rows[#rows + 1] = r
    end
    y = y + #list * ROW + 2 + 10
  end
  PEL:On("PROFILE", function() if p:IsShown() then refresh() end end)
  PEL:On("ROLE", function() if p:IsShown() then refresh() end end)
  UI.keyRollParts = rollParts
  return refresh
end

----------------------------------------------------------------------
-- Settings > Profiles
----------------------------------------------------------------------
B["prefs/Profiles"] = function(p)
  local P = PEL.Profiles
  local function card(top, h, title)
    local c = box(p, C.card, C.cardEdge)
    c:SetPoint("TOPLEFT", 0, -top)
    c:SetPoint("TOPRIGHT", 0, -top)
    c:SetHeight(h)
    local t = label(c, 14, C.text)
    setFont(t, 14, true)
    t:SetPoint("TOPLEFT", 16, -14)
    t:SetText(title)
    hline(c, C.rowLine, -38)
    return c
  end
  local msg = label(p, 12, C.muted)
  msg:SetPoint("BOTTOMLEFT", 0, 4)
  msg:SetWidth(760)
  msg:SetWordWrap(true)

  -- active profile chips
  local c1 = card(0, 100, "Profile")
  local note1 = label(c1, 12, C.muted)
  note1:SetPoint("TOPLEFT", 16, -86)
  note1:SetText("A profile holds your keybindings, auto-loot rules and display options. Loot data and rosters are shared.")
  local chips = {}
  local function layoutChips()
    local x = 16
    for i, name in ipairs(P.list()) do
      local b = chips[i]
      if not b then
        b = button(c1, "", 90, 28, nil)
        chips[i] = b
      end
      b.minW = 80
      b:SetText(name)
      b:SetScript("OnClick", function() local ok, e = P.Switch(name) msg:SetText(ok and ("Switched to " .. name .. ".") or e) end)
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", x, -48)
      b:Show()
      b.tone = (name == P.current()) and "active" or nil
      b.isEnabled = true
      b:Enable()
      x = x + b:GetWidth() + 6
    end
    for i = #P.list() + 1, #chips do chips[i]:Hide() end
  end

  -- manage
  local c2 = card(112, 100, "Manage")
  local nameBox = inputBox(c2, 220)
  nameBox:SetPoint("TOPLEFT", 16, -50)
  local function act(fn)
    return function()
      local ok, e = fn(nameBox:GetText())
      msg:SetText(ok and "Done." or e)
      if ok then nameBox:SetText("") end
    end
  end
  local bNew = button(c2, "New", 70, 28, act(function(n) return P.New(n) end))
  bNew:SetPoint("LEFT", nameBox, "RIGHT", 10, 0)
  local bCopy = button(c2, "Copy", 70, 28, act(function(n) return P.Copy(n) end))
  bCopy:SetPoint("LEFT", bNew, "RIGHT", 6, 0)
  local bRen = button(c2, "Rename", 80, 28, act(function(n) return P.Rename(n) end))
  bRen:SetPoint("LEFT", bCopy, "RIGHT", 6, 0)
  local bDel = confirmButton(c2, "Delete", 80, 28, function()
    local ok, e = P.Delete()
    msg:SetText(ok and "Profile deleted." or e)
  end)
  bDel:SetPoint("LEFT", bRen, "RIGHT", 6, 0)
  bDel.tone = "danger"
  local hint = label(c2, 12, C.muted)
  hint:SetPoint("TOPLEFT", 16, -86)
  hint:SetText("Type a name, then New (blank defaults), Copy (of this profile) or Rename.")

  -- share: one mode at a time, so it is always clear what the box is for
  local c3 = card(224, 268, "Share")
  local mode = "export"
  local bModeExp = button(c3, "Export", 100, 28, function() end)
  bModeExp:SetPoint("TOPLEFT", 16, -48)
  local bModeImp = button(c3, "Import", 100, 28, function() end)
  bModeImp:SetPoint("LEFT", bModeExp, "RIGHT", 6, 0)
  local caption = label(c3, 12, C.muted)
  caption:SetPoint("LEFT", bModeImp, "RIGHT", 16, 0)
  local eb = multiline(c3, 16, 88, 640, 84)

  -- export hint
  local hintExp = label(c3, 12, C.muted)
  hintExp:SetPoint("TOPLEFT", 16, -180)
  hintExp:SetText("Click in the box, press Ctrl+A then Ctrl+C. Send it to anyone; they paste it under Import.")

  -- import controls
  local imp = CreateFrame("Frame", nil, c3)
  imp:SetPoint("TOPLEFT", 0, -176)
  imp:SetPoint("BOTTOMRIGHT", 0, 0)
  local bReview = button(imp, "Review", 90, 28, function()
    local ok, info = P.Peek(eb:GetText())
    if ok then
      msg:SetText(("This string holds %d auto-loot rules and %d keybindings. Choose how to bring it in."):format(info.rules, info.keys))
    else
      msg:SetText(info)
    end
  end, true)
  bReview:SetPoint("TOPLEFT", 16, 0)
  local nameLbl = label(imp, 12, C.muted)
  nameLbl:SetPoint("LEFT", bReview, "RIGHT", 18, 0)
  nameLbl:SetText("New profile name")
  local impName = inputBox(imp, 150)
  impName:SetPoint("LEFT", nameLbl, "RIGHT", 8, 0)
  impName:SetText("Imported")
  local bNewImp = button(imp, "Import as new profile", 170, 30, function()
    local ok, e = P.Import(eb:GetText(), impName:GetText())
    msg:SetText(ok and ("Imported as " .. e .. " and switched to it. Your other profiles are untouched.") or e)
    if ok then eb:SetText("") end
  end)
  bNewImp:SetPoint("TOPLEFT", 16, -40)
  local bRepl
  bRepl = confirmButton(imp, "Replace current profile", 190, 30, function()
    local cur = P.current()
    local ok, e = P.Replace(eb:GetText())
    msg:SetText(ok and ("Replaced " .. e .. " with the imported settings. Use Undo to bring the old ones back.") or e)
    if ok then eb:SetText("") end
  end)
  bRepl:SetPoint("LEFT", bNewImp, "RIGHT", 8, 0)
  bRepl.tone = "danger"
  local bUndo = button(imp, "Undo last replace", 140, 30, function()
    local ok, e = P.Restore()
    msg:SetText(ok and ("Restored " .. e .. " to how it was before the import.") or e)
  end)
  bUndo:SetPoint("LEFT", bRepl, "RIGHT", 8, 0)
  local replNote = label(imp, 12, C.muted)
  replNote:SetPoint("TOPLEFT", 16, -78)

  local function setMode(m)
    mode = m
    bModeExp.tone = (m == "export") and "active" or nil
    bModeImp.tone = (m == "import") and "active" or nil
    bModeExp.isEnabled = true bModeExp:Enable()
    bModeImp.isEnabled = true bModeImp:Enable()
    if m == "export" then
      caption:SetText("Copy this to share your profile \"" .. P.current() .. "\".")
      eb:SetText(P.Export())
      hintExp:Show()
      imp:Hide()
    else
      caption:SetText("Paste a profile string below. Nothing changes until you pick a button.")
      eb:SetText("")
      hintExp:Hide()
      imp:Show()
      replNote:SetText("Replace overwrites \"" .. P.current() .. "\"" .. (P.current() == "Default" and " (your Default profile)" or "") .. ". It asks you to click twice.")
    end
  end
  bModeExp:SetScript("OnClick", function() setMode("export") msg:SetText("Export string ready.") end)
  bModeImp:SetScript("OnClick", function() setMode("import") msg:SetText("") end)
  setMode(UI.startProfileMode or "export")

  PEL:On("PROFILE", function() if p:IsShown() then PEL.UI:RefreshAll() end end)
  return function()
    layoutChips()
    local cur = P.current()
    if cur == "Default" then bRen:Disable() bDel:Disable() else bRen:Enable() bDel:Enable() end
    if mode == "export" and not eb:HasFocus() then setMode("export") end
  end
end

UI.style = { C = C, button = button, label = label, box = box, chip = chip, edged = edged, outline = outline, fill = fill, setColor = setColor, hex = hex, setFont = setFont }
local SECTIONS = {
  -- popout: never drawn inside the main window; its menu entry opens its own window
  { key = "roll", label = "Roll", ml = true, popout = true, tabs = { "Roll order" } },
  { key = "reserves", label = "Reserves", tabs = { "By player", "By item", "Roster", "Import" } },
  -- needsPrio: hidden while prio is off (Settings > Roll > Use prio, or /pxl prio on)
  { key = "prio", label = "Prio", officer = true, needsPrio = true, tabs = { "BiS", "Manual" } },
  { key = "dist", label = "Distribution", tabs = { "Last wins", "All awards", "Roll history", "Plus ones", "Sync", "Versions" } },
  { key = "drops", label = "Raid Drops", tabs = { "Up next", "Lockouts" } },
  -- everyone: the guild's loot rules and common questions (Dec 22)
  { key = "rules", label = "Loot Rules", tabs = { "Loot rules", "FAQ" } },
  { key = "trades", label = "Trades", ml = true, tabs = { "Tonight", "Tradable now", "Mismatches" } },
  { key = "bags", label = "Loot timers", ml = true, popout = true, tabs = { "Bags" } },
  { key = "auto", label = "Auto-loot", ml = true, tabs = { "Rules" } },
  { key = "prefs", label = "Settings", tabs = { "General", "Auto roll", "Roll", "Reserves", "Distribution", "Prio", "Announcements", "Master looter", "Keybindings", "Profiles" } },
}
local byKey = {}
for _, s in ipairs(SECTIONS) do byKey[s.key] = s end

local COMING = {
    ["dist/Last wins"] = "Last MS, OS and TM win for each player.",
  ["dist/All awards"] = "Every award, editable, with filters.",
  ["dist/Plus ones"] = "Plus ones per player for this raid week, with per-player and everyone resets.",
}

----------------------------------------------------------------------
-- A section view: a tab bar plus one panel per tab. The main window and
-- every detached window each build their own, so they work independently.
----------------------------------------------------------------------
local GROUP_OF = { roll = "LOOT", reserves = "LOOT", prio = "LOOT", dist = "LOOT", drops = "LOOT", rules = "LOOT", trades = "LOOT", bags = "MASTER LOOTER", auto = "MASTER LOOTER", prefs = "SETTINGS" }

-- A screen that fails to build or refresh says so once in chat, instead of
-- taking the rest of the window down with it.
local reported = {}
local function reportError(where, err)
  local msg = where .. ": " .. tostring(err)
  if reported[msg] then return end
  reported[msg] = true
  if PEL and PEL.Print then PEL:Print("screen error in " .. msg) end
end

-- opts.compact: a pop-out window. Its title bar already names the section, so a
-- one-tab section skips the heading and the screen starts at the top.
local function newSectionView(parent, sec, opts)
  local view = { sec = sec, tab = sec.tabs[1], panels = {}, refreshers = {}, buttons = {} }
  local single = #sec.tabs == 1
  local bare = single and opts and opts.compact
  local bar = CreateFrame("Frame", nil, parent)
  bar:SetPoint("TOPLEFT", 12, -4)
  bar:SetPoint("TOPRIGHT", -12, -4)
  bar:SetHeight(single and 1 or 28)
  bar:Hide()
  view.bar = bar
  view.kicker = label(bar, 11, C.gold)
  setFont(view.kicker, 11, true)
  view.kicker:SetPoint("TOPLEFT", 0, 0)
  view.kicker:SetText(GROUP_OF[sec.key] or "LOOT")
  view.kicker:Hide()   -- compact: the sidebar and title bar already say where you are
  view.title = label(bar, 22, C.text)
  view.title:SetPoint("TOPLEFT", 0, -16)
  view.title:SetText(sec.label)
  view.title:Hide()

  -- underlined text tabs, one thin rule under the whole row
  if not single then
    local rule = bar:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("BOTTOMLEFT", 0, 0)
    rule:SetPoint("BOTTOMRIGHT", 0, 0)
    rule:SetHeight(1)
    setColor(rule, C.line)
    local x = 0
    for _, tab in ipairs(sec.tabs) do
      local tb = CreateFrame("Button", nil, bar)
      local probe = label(bar, 12, C.text)
      setFont(probe, 12, true)
      probe:SetText(UI.tabLabel(tab))
      local tw = math.floor(textWidth(probe, UI.tabLabel(tab)) + 22)
      probe:Hide()
      tb:SetSize(tw, 26)
      tb:SetPoint("BOTTOMLEFT", x, 0)
      x = x + tw
      tb.bgTex = tb:CreateTexture(nil, "ARTWORK")
      tb.bgTex:SetPoint("BOTTOMLEFT", 6, 0)
      tb.bgTex:SetPoint("BOTTOMRIGHT", -6, 0)
      tb.bgTex:SetHeight(2)
      setColor(tb.bgTex, { 0, 0, 0, 0 })
      tb.text = label(tb, 12, C.muted, "CENTER")
      setFont(tb.text, 12, true)
      tb.text:SetPoint("CENTER", 0, 1)
      tb.text:SetText(UI.tabLabel(tab))
      tb:SetScript("OnClick", function() view.tab = tab; view:Refresh() end)
      tb:SetScript("OnEnter", function(self) if view.tab ~= tab then self.text:SetTextColor(C.text[1], C.text[2], C.text[3]) end end)
      tb:SetScript("OnLeave", function(self) if view.tab ~= tab then self.text:SetTextColor(C.muted[1], C.muted[2], C.muted[3]) end end)
      view.buttons[tab] = tb
    end
  end

  function view:Panel(tab)
    local key = sec.key .. "/" .. tab
    if self.panels[tab] then return self.panels[tab], self.refreshers[tab] end
    local p = CreateFrame("Frame", nil, parent)
    p:SetPoint("TOPLEFT", 12, (bare or single) and -10 or -40)
    p:SetPoint("BOTTOMRIGHT", -12, 12)
    p:Hide()
    local refresh
    if B[key] then
      refresh = B[key](p)
    else
      refresh = placeholder(p, tab, (COMING[key] or "") .. "\n\nThis screen is built in a later step.")
    end
    self.panels[tab], self.refreshers[tab] = p, refresh
    return p, refresh
  end

  function view:Refresh()
    if bare then bar:Hide() else bar:Show() end
    -- only the tabs this role may see, laid out left to right
    local vis = UI.visibleTabs and UI.visibleTabs(sec) or sec.tabs
    local okTab = false
    for _, t in ipairs(vis) do if t == self.tab then okTab = true end end
    if not okTab then self.tab = vis[1] or sec.tabs[1] end
    if not single then
      local x = 0
      local shown = {}
      for _, t in ipairs(vis) do shown[t] = true end
      for _, t in ipairs(sec.tabs) do
        local tb = self.buttons[t]
        if tb then
          if shown[t] then tb:ClearAllPoints() tb:SetPoint("BOTTOMLEFT", x, 0) x = x + tb:GetWidth() tb:Show() else tb:Hide() end
        end
      end
    end
    for tab, tb in pairs(self.buttons) do
      local on = (tab == self.tab)
      setColor(tb.bgTex, on and C.gold or { 0, 0, 0, 0 })
      local c = on and C.text or C.muted
      tb.text:SetTextColor(c[1], c[2], c[3])
    end
    for _, p in pairs(self.panels) do p:Hide() end
    local okp, panel, refresh = pcall(self.Panel, self, self.tab)
    if not okp then reportError("building " .. sec.key .. "/" .. tostring(self.tab), panel) return end
    panel:Show()
    if refresh then
      local ok, err = pcall(refresh)
      if not ok then reportError(sec.key .. "/" .. tostring(self.tab), err) end
    end
  end

  function view:Show() self:Refresh() end

  function view:Hide()
    bar:Hide()
    for _, p in pairs(self.panels) do p:Hide() end
  end

  return view
end

-- The addon's version from the TOC, e.g. "v1.0.7" (nil if the game won't say).
local function addonVersion()
  local v = PEL.GetVersion and PEL:GetVersion()
  if type(v) == "string" and v ~= "" and v ~= "dev" then return "v" .. v end
end
UI.addonVersion = addonVersion

local function titleBar(frame, text, withVersion)
  local title = CreateFrame("Frame", nil, frame)
  title:SetPoint("TOPLEFT")
  title:SetPoint("TOPRIGHT")
  title:SetHeight(28)
  fill(title, C.bar)
  hline(title, C.line, -27)
  local mark = leaf(title, 14, C.green)
  mark:SetPoint("LEFT", 8, 0)
  local tt = label(title, 13, C.text)
  tt:SetPoint("LEFT", mark, "RIGHT", 6, 0)
  tt:SetText(text)
  local after = tt
  -- the version, small and muted right after the title (main window only)
  local ver = withVersion and addonVersion()
  if ver then
    local vt = label(title, 10, C.muted)
    vt:SetPoint("BOTTOMLEFT", tt, "BOTTOMRIGHT", 6, 0)
    vt:SetText(ver)
    after = vt
  end
  local rolePill = chip(title, "", "gold")
  rolePill:SetPoint("LEFT", after, "RIGHT", 10, 0)
  local close = CreateFrame("Button", nil, title)
  close:SetSize(20, 20)
  close:SetPoint("RIGHT", -4, 0)
  close.x = label(close, 15, C.muted, "CENTER")
  close.x:SetAllPoints()
  close.x:SetText("x")
  close:SetScript("OnClick", function() frame:Hide() end)
  hoverClose(close)
  local week = label(title, 11, C.barText, "RIGHT")
  week:SetPoint("RIGHT", close, "LEFT", -8, 0)
  week:SetText(date and date("Week of %b %d", PEL.Util.weekStart()) or "")
  -- the guild tagline, only where there's room for it
  if (tonumber(frame:GetWidth()) or 0) >= 700 then
    local tag = label(title, 11, C.muted, "RIGHT")
    tag:SetPoint("RIGHT", week, "LEFT", -18, 0)
    tag:SetText("it's always 4:20 somewhere")
  end
  -- a wrapper so existing code can keep calling role:SetText(...)
  local role = { SetText = function(_, t) rolePill:Set(t, "gold") end }
  return role
end

----------------------------------------------------------------------
-- What's New (Dec 22, like GearSwapper+): after an update, a small window
-- lists the changes in every version since the one this account last saw
-- (PEL.NEWS, generated from CHANGELOG.md by tools/gen_news.lua). Shown once,
-- out of combat; "Got It" or the x marks it seen. /pxl news opens it again.
----------------------------------------------------------------------
local function versionParts(v)
  local out = {}
  for n in tostring(v or ""):gmatch("%d+") do out[#out + 1] = tonumber(n) end
  return out
end
-- true when version a is newer than b ("1.0.17" > "1.0.9")
function UI.newerVersion(a, b)
  local x, y = versionParts(a), versionParts(b)
  for i = 1, math.max(#x, #y) do
    local p, q = x[i] or 0, y[i] or 0
    if p ~= q then return p > q end
  end
  return false
end

-- Versions newer than `since`, newest first (every version when since is nil).
function UI.newsSince(since)
  local out = {}
  for _, n in ipairs(PEL.NEWS or {}) do
    if since == nil or UI.newerVersion(n.version, since) then out[#out + 1] = n end
  end
  return out
end

local function currentVersion()
  local v = addonVersion()
  return v and v:gsub("^v", "") or (PEL.NEWS and PEL.NEWS[1] and PEL.NEWS[1].version)
end

function UI.markNewsSeen()
  if PEL.db then PEL.db.newsSeen = currentVersion() end
end

-- Laid out like GearSwapper+'s (Brenden approved that one), in our colours:
-- header with the logo, "WHAT'S NEW", a big gold title and old -> new version;
-- the notes scroll; footer with "Show after updates", Full Changelog / Only
-- New, and Got It.
local NEWS_W, NEWS_HEAD, NEWS_FOOT, NEWS_BODY = 580, 100, 52, 330
local TITLE_FONT = "Fonts\\MORPHEUS.TTF"

local function newsPill(parent, text, on)
  local p = CreateFrame("Frame", nil, parent)
  edged(p, on and { 0.17, 0.15, 0.08, 1 } or C.bg, on and C.gold or C.edge)
  p.text = label(p, 11, on and C.gold or C.muted, "CENTER")
  setFont(p.text, 11, on)
  p.text:SetPoint("CENTER")
  p.text:SetText(text)
  p:SetSize(math.floor(textWidth(p.text, text) + 16), 18)
  return p
end

local function buildNews()
  local f = CreateFrame("Frame", "PineappleLootNews", UIParent)
  f:SetSize(NEWS_W, NEWS_HEAD + NEWS_BODY + NEWS_FOOT)
  f:SetPoint("CENTER", 0, 40)
  f:SetFrameStrata("DIALOG")
  if f.SetToplevel then f:SetToplevel(true) end
  f:SetMovable(true) f:EnableMouse(true) f:SetClampedToScreen(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(s) s:StartMoving() end)
  f:SetScript("OnDragStop", function(s) s:StopMovingOrSizing() end)
  edged(f, C.bg, C.outer)
  outline(f, C.outer)
  if UI.applyScale then UI.applyScale(f, "news") end

  -- header: a soft green-to-dark gradient, the logo, kicker, title, versions
  local head = CreateFrame("Frame", nil, f)
  head:SetPoint("TOPLEFT", 1, -1)
  head:SetPoint("TOPRIGHT", -1, -1)
  head:SetHeight(NEWS_HEAD)
  local grad = head:CreateTexture(nil, "BACKGROUND")
  grad:SetAllPoints()
  setColor(grad, { 0.075, 0.13, 0.085, 1 })
  if grad.SetGradient and CreateColor then
    pcall(grad.SetGradient, grad, "VERTICAL", CreateColor(0.055, 0.065, 0.055, 1), CreateColor(0.09, 0.16, 0.10, 1))
  end
  hline(head, C.line, -(NEWS_HEAD - 1))
  local logo = head:CreateTexture(nil, "ARTWORK")
  logo:SetTexture("Interface\\AddOns\\PineappleExpressLoot\\Art\\logo")
  logo:SetSize(64, 64)
  logo:SetPoint("LEFT", 20, 0)
  local kicker = label(head, 10, C.green)
  setFont(kicker, 10, true)
  kicker:SetPoint("TOPLEFT", logo, "TOPRIGHT", 16, -2)
  kicker:SetText("WHAT'S NEW")
  local title = head:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  if title:SetFont(TITLE_FONT, 22, "") == false then setFont(title, 20, true) end
  title:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
  title:SetJustifyH("LEFT")
  if title.SetShadowOffset then title:SetShadowOffset(1, -1) title:SetShadowColor(0, 0, 0, 1) end
  title:SetPoint("TOPLEFT", kicker, "BOTTOMLEFT", 0, -4)
  title:SetText("Pineapple Express Loot Updated")
  f.verRow = CreateFrame("Frame", nil, head)
  f.verRow:SetSize(420, 20)
  f.verRow:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
  f.rowKids = {}
  local close = CreateFrame("Button", nil, head)
  close:SetSize(22, 22)
  close:SetPoint("TOPRIGHT", -8, -8)
  close.x = label(close, 15, C.muted, "CENTER")
  close.x:SetAllPoints()
  close.x:SetText("x")
  close:SetScript("OnClick", function() f:Hide() end)
  hoverClose(close)

  -- body: the notes, scrolling
  local body = CreateFrame("Frame", nil, f)
  body:SetPoint("TOPLEFT", 20, -(NEWS_HEAD + 14))
  body:SetPoint("BOTTOMRIGHT", -14, NEWS_FOOT + 8)
  f.refresh = docPage(body, function() return f.blocks or {} end)

  -- footer
  local foot = CreateFrame("Frame", nil, f)
  foot:SetPoint("BOTTOMLEFT", 1, 1)
  foot:SetPoint("BOTTOMRIGHT", -1, 1)
  foot:SetHeight(NEWS_FOOT)
  fill(foot, C.bar)
  hline(foot, C.line, 0)
  -- the same on/off switch as Settings
  f.showBox = toggle(foot, function(self) if PEL.db then PEL.db.newsPopup = self:GetChecked() and true or false end end)
  f.showBox:SetPoint("LEFT", 20, 0)
  local sbText = label(foot, 12, C.muted)
  sbText:SetPoint("LEFT", f.showBox, "RIGHT", 8, 0)
  sbText:SetText("Show after updates")
  local got = button(foot, "Got It", 90, 28, function() f:Hide() end, true)
  got:SetPoint("RIGHT", -20, 0)
  f.allBtn = button(foot, "Full Changelog", 124, 28, function()
    UI:OpenNews(f.since, not f.showingAll)
  end, false)
  f.allBtn:SetPoint("RIGHT", got, "LEFT", -10, 0)

  -- however it closes, these notes count as seen
  f:SetScript("OnHide", function() UI.markNewsSeen() end)
  if UISpecialFrames then table.insert(UISpecialFrames, "PineappleLootNews") end
  f:Hide()
  return f
end

-- since: the version last seen (nil = none); all: every version
function UI:OpenNews(since, all)
  local f = self.newsFrame or buildNews()
  self.newsFrame = f
  local cur = currentVersion() or "?"
  local newer = since and UI.newsSince(since) or {}
  local list = (all or not since or #newer == 0) and UI.newsSince(nil) or newer
  if #list == 0 then return false end
  f.since, f.showingAll = since, (all or not since) and true or false
  -- old -> new, and how many updates
  for _, k in ipairs(f.rowKids) do k:Hide() end
  f.rowKids = {}
  local x = 0
  local function add(w, gap)
    f.rowKids[#f.rowKids + 1] = w
    w:ClearAllPoints() w:SetPoint("LEFT", f.verRow, "LEFT", x, 0)
    x = x + (tonumber(w:GetWidth()) or 40) + (gap or 8)
  end
  if since then
    add(newsPill(f.verRow, "v" .. since, false))
    local arrow = label(f.verRow, 13, C.green, "CENTER")
    arrow:SetText("\226\134\146")
    arrow:SetWidth(16)
    add(arrow)
  end
  add(newsPill(f.verRow, "v" .. cur, true), 10)
  if since then
    local note = label(f.verRow, 12, C.muted)
    note:SetWidth(240)
    note:SetText(#newer == 1 and "1 update since you last played" or (#newer .. " updates since you last played"))
    add(note)
  end
  -- the notes: one heading per version, its changes as bullets
  local blocks = {}
  for i, n in ipairs(list) do
    local latest = (i == 1 and not UI.newerVersion(cur, n.version) and not UI.newerVersion(n.version, cur))
    blocks[#blocks + 1] = { h = "Version " .. n.version .. ((n.date and n.date ~= "") and ("  \194\183  " .. n.date) or "")
                                .. (latest and "  \194\183  Latest" or "") }
    for _, it in ipairs(n.items) do blocks[#blocks + 1] = { li = it } end
  end
  f.blocks = blocks
  f.allBtn:SetText((f.showingAll and since) and "Only New" or "Full Changelog")
  if since and #newer > 0 then f.allBtn:Show() else f.allBtn:Hide() end
  f.showBox:SetChecked(not (PEL.db and PEL.db.newsPopup == false))
  f:Show()
  if f.Raise then f:Raise() end
  f.refresh()
  return true
end

-- /pxl news: what changed since the last version seen, else the full list
function UI:ShowNews(all)
  local seen = PEL.db and PEL.db.newsSeen
  local cur = currentVersion()
  if all or not seen or not (cur and UI.newerVersion(cur, seen)) then return self:OpenNews(nil, true) end
  return self:OpenNews(seen)
end

-- At login: show it once if this account saw an older version. Never on a
-- first install; someone upgrading from before this window existed (they
-- already have loot data) sees this version's notes.
function UI.CheckNews()
  local db = PEL.db
  if not db then return end
  local cur = currentVersion()
  if not cur then return end
  local seen = db.newsSeen
  if not seen then
    local st = PEL.state
    local hasData = st and ((st.log and #st.log > 0) or next(st.players or {}) ~= nil)
    local prev = PEL.NEWS and PEL.NEWS[2]
    if not (hasData and prev) then db.newsSeen = cur return end
    seen = prev.version
  end
  if not UI.newerVersion(cur, seen) then return end
  if db.newsPopup == false then db.newsSeen = cur return end
  local function try()
    if InCombatLockdown and InCombatLockdown() then
      if C_Timer and C_Timer.After then C_Timer.After(5, try) end
      return
    end
    UI:OpenNews(seen)
  end
  if C_Timer and C_Timer.After then C_Timer.After(4, try) else try() end
end

local function makeMovable(f, saveKey)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    if saveKey and PEL.db then
      local point, _, rel, x, y = self:GetPoint()
      PEL.db.ui[saveKey] = { point = point, rel = rel, x = x, y = y }
    end
  end)
end

----------------------------------------------------------------------
-- Scale grip: a handle in the bottom-right corner. Dragging it makes the whole
-- window bigger or smaller (the layout scales with it, so nothing reflows);
-- right-click puts it back to normal size. Saved per window in db.ui.scale.
----------------------------------------------------------------------
local SCALE_MIN, SCALE_MAX = 0.5, 1.3
local function savedScale(key)
  local s = PEL.db and PEL.db.ui and PEL.db.ui.scale and PEL.db.ui.scale[key]
  return tonumber(s)
end
local function saveScale(key, s)
  if not (PEL.db and PEL.db.ui) then return end
  PEL.db.ui.scale = PEL.db.ui.scale or {}
  PEL.db.ui.scale[key] = s
end
-- keep the top-left corner where it is while the scale changes
local function setScaleKeepCorner(f, ns)
  local s, left, top = tonumber(f:GetScale()) or 1, tonumber(f:GetLeft()), tonumber(f:GetTop())
  if not (left and top) then f:SetScale(ns) fitOutline(f) return end
  f:SetScale(ns)
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * s / ns, top * s / ns)
  fitOutline(f)
end
local function scaleGrip(f, key)
  local g = CreateFrame("Button", nil, f)
  g:SetSize(20, 20)
  g:SetPoint("BOTTOMRIGHT", -2, 2)
  if g.SetFrameLevel and f.GetFrameLevel then g:SetFrameLevel((tonumber(f:GetFrameLevel()) or 1) + 20) end
  -- six dots in a corner triangle
  g.dots = {}
  for _, d in ipairs({ { 14, 4 }, { 9, 9 }, { 14, 9 }, { 4, 14 }, { 9, 14 }, { 14, 14 } }) do
    local t = g:CreateTexture(nil, "OVERLAY")
    t:SetSize(3, 3)
    t:SetPoint("TOPLEFT", d[1], -d[2])
    setColor(t, C.muted)
    g.dots[#g.dots + 1] = t
  end
  local function tint(c) for _, t in ipairs(g.dots) do setColor(t, c) end end
  g:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  g:SetScript("OnEnter", function(self)
    tint(C.gold)
    if GameTooltip then
      GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
      GameTooltip:SetText("Drag to make the window bigger or smaller")
      GameTooltip:AddLine("Right-click: normal size", 1, 1, 1)
      GameTooltip:Show()
    end
  end)
  g:SetScript("OnLeave", function() tint(C.muted) hideTip() end)
  g:SetScript("OnMouseDown", function(self, btn)
    if btn ~= "LeftButton" or not GetCursorPosition then return end
    local s, left, top = tonumber(f:GetScale()) or 1, tonumber(f:GetLeft()), tonumber(f:GetTop())
    if not (left and top) then return end
    -- work in the parent's units, where the frame's size is size * scale
    local pe = (tonumber(f:GetEffectiveScale()) or s) / s
    local cx = GetCursorPosition() / pe
    local startDist = math.max(cx - left * s, 40)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    self.drag = { s = s, left = left * s, top = top * s, dist = startDist, pe = pe }
    self:SetScript("OnUpdate", function()
      local d = self.drag
      if not d then return end
      local x = GetCursorPosition() / d.pe
      local ns = d.s * (x - d.left) / d.dist
      ns = math.max(SCALE_MIN, math.min(SCALE_MAX, ns))
      f:SetScale(ns)
      f:ClearAllPoints()
      f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", d.left / ns, d.top / ns)
    end)
  end)
  g:SetScript("OnMouseUp", function(self, btn)
    if btn == "RightButton" then
      setScaleKeepCorner(f, 1)
    end
    self:SetScript("OnUpdate", nil)
    self.drag = nil
    saveScale(key, tonumber(f:GetScale()) or 1)
    if PEL.db and PEL.db.ui and tonumber(f:GetLeft()) then
      PEL.db.ui[key] = { point = "TOPLEFT", rel = "BOTTOMLEFT", x = f:GetLeft(), y = f:GetTop() }
    end
  end)
  f.scaleGrip = g
  return g
end
-- Apply a saved scale before the saved position (positions are in scaled units).
local function applyScale(f, key)
  local s = savedScale(key)
  if s and s >= SCALE_MIN and s <= SCALE_MAX then f:SetScale(s) end
  fitOutline(f)
end
UI.scaleGrip, UI.applyScale, UI.setScaleKeepCorner = scaleGrip, applyScale, setScaleKeepCorner

-- /pxl scale <n>: every window at once (0.5 to 1.3)
function UI:SetAllScales(n)
  n = math.max(SCALE_MIN, math.min(SCALE_MAX, n))
  if self.frame then setScaleKeepCorner(self.frame, n) saveScale("main", n) end
  for k, d in pairs(self.detached or {}) do setScaleKeepCorner(d.frame, n) saveScale(k, n) end
  local pop = _G.PineappleLootRollPopup
  if pop then setScaleKeepCorner(pop, n) end
  saveScale("popup", n)
  return n
end

----------------------------------------------------------------------
-- Main window
----------------------------------------------------------------------
-- Bottom bar: "< previous" link on the left, Close on the right.
local function footer(frame, left, onLeft)
  local bar = CreateFrame("Frame", nil, frame)
  bar:SetPoint("BOTTOMLEFT", 0, 0)
  bar:SetPoint("BOTTOMRIGHT", 0, 0)
  bar:SetHeight(48)
  fill(bar, C.bar)
  hline(bar, C.line, 0)
  if left then
    local l = CreateFrame("Button", nil, bar)
    l:SetSize(220, 48)
    l:SetPoint("LEFT", 24, 0)
    l.text = label(l, 13, C.muted)
    l.text:SetPoint("LEFT", 0, 0)
    l.text:SetText("<  " .. left)
    l:SetScript("OnClick", onLeft)
  end
  local c = button(bar, "Close", 110, 30, function() frame:Hide() end)
  c:SetPoint("RIGHT", -24, 0)
  if not left then
    local lf = leaf(bar, 14, C.green)
    lf:SetPoint("LEFT", 24, 0)
    -- the tagline stops short of the Close button; small pop-outs show just the leaf
    local narrow = (tonumber(frame:GetWidth()) or 900) < 560
    if not narrow then
      local tag = label(bar, 12, C.barText)
      tag:SetPoint("LEFT", 46, 0)
      tag:SetPoint("RIGHT", c, "LEFT", -12, 0)
      tag:SetWordWrap(false)
      tag:SetJustifyH("LEFT")
      tag:SetText("Pineapple Express Loot  -  it's always 4:20 somewhere")
    end
  end
  return bar
end

function UI:Build()
  if self.frame then return end
  local f = CreateFrame("Frame", "PineappleLootWindow", UIParent)
  self.frame = f
  f:SetSize(980, 560)
  layered(f, "HIGH", "BACKGROUND")
  if f.SetToplevel then f:SetToplevel(true) end
  applyScale(f, "main")
  local saved = PEL.db and PEL.db.ui and PEL.db.ui.main
  if saved then f:SetPoint(saved.point, UIParent, saved.rel, saved.x, saved.y) else f:SetPoint("CENTER") end
  makeMovable(f, "main")
  edged(f, C.bg, C.outer)
  outline(f, C.outer)
  if UISpecialFrames then table.insert(UISpecialFrames, "PineappleLootWindow") end
  -- Rely on UISpecialFrames for Escape closing (avoids calling protected SetPropagateKeyboardInput in combat).
  f:HookScript("OnShow", function() UI.resetQualityRetry() end)

  self.role = titleBar(f, "Pineapple Express Loot", true)

  local side = CreateFrame("Frame", nil, f)
  side:SetPoint("TOPLEFT", 0, -28)
  side:SetPoint("BOTTOMLEFT", 0, 0)
  side:SetWidth(150)
  fill(side, C.side)
  local sep = side:CreateTexture(nil, "ARTWORK")
  sep:SetPoint("TOPRIGHT")
  sep:SetPoint("BOTTOMRIGHT")
  sep:SetWidth(1)
  setColor(sep, C.line)

  self.nav = {}
  local ny, lastGroup = 10, nil
  for i, sec in ipairs(SECTIONS) do
    local g = GROUP_OF[sec.key]
    if g ~= lastGroup then
      if lastGroup then ny = ny + 6 end
      lastGroup = g
      local h = label(side, 10, C.gold)
      setFont(h, 10, true)
      h:SetPoint("TOPLEFT", 12, -ny)
      h:SetText(g)
      local ln = side:CreateTexture(nil, "ARTWORK")
      ln:SetPoint("TOPLEFT", 12 + textWidth(h, g) + 8, -(ny + 5))
      ln:SetPoint("TOPRIGHT", -10, -(ny + 5))
      ln:SetHeight(1)
      setColor(ln, C.line)
      self.navHeads = self.navHeads or {}
      self.navHeads[g] = { h = h, ln = ln, w = textWidth(h, g) }
      ny = ny + 18
    end
    local b = CreateFrame("Button", nil, side)
    b:SetSize(138, 24)
    b:SetPoint("TOPLEFT", 6, -ny)
    ny = ny + 26
    if sec.key == "dist" or sec.key == "trades" or sec.key == "prio" then end
    b.bg = fill(b, C.side)
    b.bar = b:CreateTexture(nil, "ARTWORK")
    b.bar:SetPoint("TOPLEFT")
    b.bar:SetPoint("BOTTOMLEFT")
    b.bar:SetWidth(3)
    setColor(b.bar, { 0, 0, 0, 0 })
    b.text = label(b, 12, C.muted)
    setFont(b.text, 12, true)
    b.text:SetPoint("LEFT", 10, 0)
    b.text:SetText(sec.label)
    b.pill = chip(b, "", "gray")
    b.pill:SetPoint("RIGHT", -4, 0)
    b.pill:Hide()
    b:SetScript("OnClick", function() UI:Select(sec.key) end)
    self.nav[sec.key] = b
  end
  ny = ny + 6
  self.side = side

  local content = CreateFrame("Frame", nil, f)
  content:SetPoint("TOPLEFT", 150, -28)
  content:SetPoint("BOTTOMRIGHT")
  self.content = content
  scaleGrip(f, "main")

  self.views, self.detached = {}, {}

  PEL:On("DATA", function() UI:ScheduleRefresh(0.05) end)
  PEL:On("PREFS", function() UI:ScheduleRefresh(0.05) end)
  PEL:On("HISTORY", function() UI:ScheduleRefresh(0.05, "dist", "Sync") end)
  PEL:On("AWARDS", function() UI:ScheduleRefresh(0.05, "dist") end)
  PEL:On("SORT", function() UI:ScheduleRefresh(0.01) end)
  PEL:On("ITEMINFO", function() UI:ScheduleRefresh(0.15) end)
  PEL:On("ROLE", function() UI:RefreshAll() end)
  PEL:On("ROLL", function() UI:UpdateRollPill() end)
  PEL:On("BAGS", function()
    if UI:IsTabVisible("trades", "Tradable now") or UI:IsTabVisible("drops", "Up next") then UI:ScheduleRefresh(0.05) end
  end)
  PEL:On("DROPS", function() if not (InCombatLockdown and InCombatLockdown()) then UI:ScheduleRefresh(0.05, "drops") end end)
  PEL:On("TRADE", function() UI:ScheduleRefresh(0.05, "trades") end)
  PEL:On("LIVE", function() UI:ScheduleRefresh(0.05, "dist", "Sync") end)
  PEL:On("VERSION", function() UI:ScheduleRefresh(0.05, "dist", "Versions") end)
  f:Hide()
end

function UI:HasVisibleWindow()
  if self.frame and self.frame:IsShown() then return true end
  for _, d in pairs(self.detached or {}) do
    if d.frame and d.frame:IsShown() then return true end
  end
  return false
end

function UI:IsTabVisible(secKey, tabName)
  if self.frame and self.frame:IsShown() and self.current == secKey then
    local v = self.views and self.views[secKey]
    if not tabName or (v and v.tab == tabName) then return true end
  end
  local d = self.detached and self.detached[secKey]
  if d and d.frame and d.frame:IsShown() then
    if not tabName or (d.view and d.view.tab == tabName) then return true end
  end
  return false
end

local refreshQueued = false
function UI._resetRefresh() refreshQueued = false qualityPending = false qualityTries = 0 end
function UI:ScheduleRefresh(delay, secKey, tabName)
  if secKey then
    if not self:IsTabVisible(secKey, tabName) then return false end
  elseif not self:HasVisibleWindow() then
    return false
  end
  if not (C_Timer and C_Timer.After) then
    self:RefreshAll()
    return true
  end
  if refreshQueued then return true end
  refreshQueued = true
  C_Timer.After(delay or 0.05, function()
    refreshQueued = false
    if UI:HasVisibleWindow() then UI:RefreshAll() end
  end)
  return true
end

function UI:UpdateRollPill()
  if not (self.frame and self.frame:IsShown() and self.nav and self.nav.roll) then return end
  local b = self.nav.roll
  if not allowed(byKey.roll) then return end
  if PEL.Roll and PEL.Roll.session and not PEL.Roll.session.closed then
    b.pill:Set("Live", "red") b.pill:Show()
  else
    b.pill:Hide()
  end
end

-- Who sees what. Raiders see reserves, weeks and wins; everything that runs or
-- changes the loot system is for officers and the master looter ("staff").
-- Sections flagged ml need staff; officer needs an officer. Tabs are listed here.
local TAB_ACCESS = {
  ["reserves/Roster"] = "staff", ["reserves/Import"] = "staff",
  ["dist/Sync"] = "staff", ["dist/Versions"] = "staff",
  -- everyone sees the guild rule tabs (read only unless master looter) and
  -- their own profiles; Announcements and Master looter only do anything
  -- while you're master looter, and becoming master looter shows them
  ["prefs/Prio"] = "prio",
  -- Roll settings: officers and the master looter see them, only the master looter changes them (Dec 22)
  ["prefs/Roll"] = "staff",
  ["prefs/Announcements"] = "staff", ["prefs/Master looter"] = "staff",
}
local function prioOn() return PEL.Prio and PEL.Prio.enabled() end
local function can(need)
  if need == "officer" then return PEL:IsOfficer() end
  if need == "staffPrio" then return PEL:CanManage() and prioOn() end
  if need == "prio" then return prioOn() and true or false end
  if need == "staff" then return PEL:CanManage() end
  return true
end
local function allowed(sec)
  if sec.needsPrio and not prioOn() then return false end
  if sec.officer and not PEL:IsOfficer() then return false end
  if sec.ml and not PEL:CanManage() then return false end
  return true
end
local function tabAllowed(sec, tab) return can(TAB_ACCESS[sec.key .. "/" .. tab]) end
local function visibleTabs(sec)
  local out = {}
  for _, t in ipairs(sec.tabs) do if tabAllowed(sec, t) then out[#out + 1] = t end end
  return out
end
UI.allowed, UI.tabAllowed, UI.visibleTabs, UI.TAB_ACCESS = allowed, tabAllowed, visibleTabs, TAB_ACCESS
UI.section = function(k) return byKey[k] end

local function managed(sec)
  if not allowed(sec) then
    if sec.needsPrio and not prioOn() then PEL:Print("Prio is off. Officers can turn it on in Settings > Roll.") return false end
    PEL:Print((sec.officer and "Only officers can open " or "Only the master looter or an officer can open ") .. sec.label .. ".")
    return false
  end
  return true
end

local function roleBadgeText()
  local text = PEL:RoleText()
  if not (IsInGroup and IsInGroup()) and PEL:IsOfficer() then
    return text .. " \194\183 Solo (export PXL1: to share)"
  end
  return text
end

function UI:Select(secKey, tabName)
  self:Build()
  local sec = byKey[secKey]
  if not sec or not managed(sec) then return end
  if secKey == "roll" then
    self:ShowRoll()
    if self.frame and self.frame:IsShown() and not self.current then self.current = "reserves" self:RefreshAll() end
    return
  end
  if secKey == "bags" then
    -- the compact trade-timer strip, never the old section window
    self:SetBagsOpen(true)
    if self.frame and self.frame:IsShown() and not self.current then self.current = "reserves" self:RefreshAll() end
    return
  end
  if sec.popout then
    -- shown in its own window only; the main window stays on what it was showing
    local d = self.detached[secKey] or self:BuildDetached(sec)
    if tabName then d.view.tab = tabName end
    d.frame:Show()
    if d.frame.Raise then d.frame:Raise() end
    d.role:SetText(roleBadgeText())
    d.view:Refresh()
    if self.frame and self.frame:IsShown() and not self.current then self.current = "reserves" self:RefreshAll() end
    return
  end
  self.current = secKey
  local view = self.views[secKey]
  if not view then
    view = newSectionView(self.content, sec)
    self.views[secKey] = view
  end
  if tabName then
    if not tabAllowed(sec, tabName) then PEL:Print("Only officers or the master looter can open " .. sec.label .. " > " .. tabName .. ".") else view.tab = tabName end
  end
  self:RefreshAll()
end

function UI:RefreshAll()
  if not self.frame then return end
  if self.frame:IsShown() then
    self.role:SetText(roleBadgeText())
    -- lay the side menu out again: sections this role can't use are not shown at all
    do
      local ny, lastGroup = 10, nil
      for _, head in pairs(self.navHeads or {}) do head.h:Hide() head.ln:Hide() end
      for _, sec in ipairs(SECTIONS) do
        local b = self.nav[sec.key]
        if allowed(sec) then
          local g = GROUP_OF[sec.key]
          if g ~= lastGroup then
            if lastGroup then ny = ny + 6 end
            lastGroup = g
            local head = self.navHeads and self.navHeads[g]
            if head then
              head.h:ClearAllPoints() head.h:SetPoint("TOPLEFT", 18, -ny) head.h:Show()
              head.ln:ClearAllPoints()
              head.ln:SetPoint("TOPLEFT", 18 + head.w + 10, -(ny + 6))
              head.ln:SetPoint("TOPRIGHT", -14, -(ny + 6))
              head.ln:Show()
            end
            ny = ny + 24
          end
          b:ClearAllPoints() b:SetPoint("TOPLEFT", 10, -ny) b:Show()
          ny = ny + 38
        else
          b:Hide()
        end
      end
    end
    for _, sec in ipairs(SECTIONS) do
      local locked = not allowed(sec)
      local b = self.nav[sec.key]
      local on = (self.current == sec.key)
      setColor(b.bg, on and C.goldBg or C.side)
      setColor(b.bar, on and C.gold or { 0, 0, 0, 0 })
      local c = on and C.text or (locked and { 0.42, 0.45, 0.5 } or C.muted)
      b.text:SetTextColor(c[1], c[2], c[3])
      if locked then b.pill:Set("Locked", "gray") b.pill:Show()
      elseif sec.key == "roll" and PEL.Roll and PEL.Roll.session and not PEL.Roll.session.closed then b.pill:Set("Live", "red") b.pill:Show()
      else b.pill:Hide() end
    end
    if self.current and byKey[self.current] and (byKey[self.current].popout or not allowed(byKey[self.current])) then self.current = "reserves" end
    -- hide everything else first, so one screen failing can never leave
    -- another screen drawn on top of it
    for key, view in pairs(self.views) do
      if key ~= self.current then view:Hide() end
    end
    local cur = self.views[self.current]
    if cur then cur:Show() end
  end
  for _, d in pairs(self.detached) do
    if d.frame:IsShown() then
      if not allowed(d.sec) then
        d.frame:Hide()
      else
        d.role:SetText(roleBadgeText())
        d.view:Refresh()
      end
    end
  end
  if self.rollStrip and self.rollStrip:IsShown() and not allowed(byKey.roll) and not (PEL.Roll and PEL.Roll.canRun()) then
    self.rollStrip:Hide()
  end
  -- the timers window stays open until you close it: master looter changes and slow
  -- guild data used to hide it mid-raid (it says "Master looter only." meanwhile)
end

function UI:Open(secKey, tab)
  self:Build()
  self.frame:Show()
  local sec = byKey[secKey or ""]
  if sec and sec.popout then
    -- the main window opens on its own page; the pop-out opens beside it
    if not self.current then self:Select("reserves") end
    self:Select(secKey, tab)
    return
  end
  self:Select(secKey or self.current or "reserves", tab)
end

function UI:Toggle()
  self:Build()
  if self.frame:IsShown() then
    self.frame:Hide()
  else
    self:Open()
  end
end

----------------------------------------------------------------------
-- Detached windows: /pxl <section> opens that section on its own, so it
-- can stay open during a raid. Running the command again closes it.
----------------------------------------------------------------------
local detachedCount = 0
-- pop-out sizes: the roll window only needs room for the ranking and one panel
local DETACHED_SIZE = { roll = { 780, 520 }, bags = { 480, 420 } }
function UI:BuildDetached(sec)
  detachedCount = detachedCount + 1
  local frameName = "PineappleLootWindow_" .. sec.key
  local f = CreateFrame("Frame", frameName, UIParent)
  local size = DETACHED_SIZE[sec.key] or { 830, 560 }
  f:SetSize(size[1], size[2])
  layered(f, "DIALOG", "LOW") -- its own layer, so the main window never draws through it
  if f.SetToplevel then f:SetToplevel(true) end
  applyScale(f, sec.key)
  local saved = PEL.db and PEL.db.ui and PEL.db.ui[sec.key]
  if saved then
    f:SetPoint(saved.point, UIParent, saved.rel, saved.x, saved.y)
  else
    f:SetPoint("CENTER", 36 * detachedCount, -36 * detachedCount)
  end
  makeMovable(f, sec.key)
  edged(f, C.bg, C.outer)
  outline(f, C.outer)
  -- every detached window closes with Escape (never cancels a roll, only hides it)
  if UISpecialFrames then
    local seen = false
    for _, n in ipairs(UISpecialFrames) do
      if n == frameName then seen = true break end
    end
    if not seen then table.insert(UISpecialFrames, frameName) end
  end
  local role = titleBar(f, sec.label)
  local content = CreateFrame("Frame", nil, f)
  content:SetPoint("TOPLEFT", 0, -28)
  content:SetPoint("BOTTOMRIGHT")
  scaleGrip(f, sec.key)
  local d = { frame = f, sec = sec, role = role, view = newSectionView(content, sec, { compact = true }) }
  self.detached[sec.key] = d
  return d
end

----------------------------------------------------------------------
-- Bags: a compact strip of trade timers (the idea of Gargul's "Trade
-- expiration timers", our own build). One thin row per tradable item in the
-- master looter's bags: icon, name, a bar that shrinks as the 4-hour trade
-- window runs out (Brenden, Dec 22: Forever gives 4 hours), time left. Extras: awarded items show their winner and
-- trade on click; items still to roll start a roll on click; Announce posts
-- what is left to roll; bars go gold under 1h, red under 15m.
----------------------------------------------------------------------
local STRIP_W, STRIP_ROW, STRIP_MAX = 330, 20, 14
local function clockText(sec)
  sec = math.max(0, math.floor(sec))
  local h, m, s = math.floor(sec / 3600), math.floor(sec % 3600 / 60), sec % 60
  if h > 0 then return string.format("%d:%02d:%02d", h, m, s) end
  return string.format("%d:%02d", m, s)
end
UI.clockText = clockText

local TRADE_WINDOW = 4 * 3600   -- a full bar; longer times still show full
UI.TRADE_WINDOW = TRADE_WINDOW

function UI:BuildBags()
  local f = CreateFrame("Frame", "PineappleLootWindow_bags", UIParent)
  f:SetSize(STRIP_W, 60)
  layered(f, "DIALOG", "LOW")
  local saved = PEL.db and PEL.db.ui and PEL.db.ui.bags
  if saved then f:SetPoint(saved.point, UIParent, saved.rel, saved.x, saved.y) else f:SetPoint("CENTER", 300, 120) end
  makeMovable(f, "bags")
  edged(f, { 0.06, 0.065, 0.06, 0.92 }, C.outer)
  outline(f, C.outer)
  applyScale(f, "bags")
  -- not in UISpecialFrames: the game closes those with Escape and whenever it
  -- clears its panels, which shut this window all the time
  local MIN_W, MIN_H, MAX_W, MAX_H = 220, 86, 900, 900
  local function size() return PEL.db and PEL.db.ui and PEL.db.ui.bagsSize end
  if size() then f:SetSize(size().w, size().h) end

  -- header: leaf, title, Announce, close
  local mark = leaf(f, 12, C.green)
  mark:SetPoint("TOPLEFT", 6, -5)
  local title = label(f, 12, C.text)
  title:SetPoint("LEFT", mark, "RIGHT", 5, 0)
  title:SetText("Loot timers")
  local close = CreateFrame("Button", nil, f)
  close:SetSize(18, 18)
  close:SetPoint("TOPRIGHT", -3, -2)
  close.x = label(close, 14, C.muted, "CENTER")
  close.x:SetAllPoints()
  close.x:SetText("x")
  close:SetScript("OnClick", function() UI:SetBagsOpen(false) end)
  hoverClose(close)
  local announce = button(f, "Announce", 72, 18, function() PEL.Bags:AnnounceUnrolled() end)
  setFont(announce.text, 11, true)
  announce:SetPoint("RIGHT", close, "LEFT", -4, 0)
  f.announce = announce

  f.rows = {}
  local function rowAt(i)
    local r = f.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, f)
    r:SetHeight(STRIP_ROW)
    r:SetPoint("TOPLEFT", 2, -(22 + (i - 1) * (STRIP_ROW + 1)))
    r:SetPoint("TOPRIGHT", -2, -(22 + (i - 1) * (STRIP_ROW + 1)))
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    setColor(r.bg, { 0.10, 0.10, 0.10, 0.9 })
    r.bar = r:CreateTexture(nil, "BORDER")
    r.bar:SetPoint("TOPLEFT", STRIP_ROW, 0)
    r.bar:SetPoint("BOTTOMLEFT", STRIP_ROW, 0)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(STRIP_ROW, STRIP_ROW)
    r.icon:SetPoint("LEFT")
    if r.icon.SetTexCoord then r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
    r.name = label(r, 12, C.text)
    r.name:SetPoint("LEFT", STRIP_ROW + 4, 0)
    r.name:SetPoint("RIGHT", -64, 0)
    r.name:SetWordWrap(false)
    r.time = label(r, 12, C.text, "RIGHT")
    r.time:SetPoint("RIGHT", -4, 0)
    r.time:SetWidth(60)
    r:SetScript("OnEnter", function(self)
      if not (GameTooltip and self.data) then return end
      showItemTip(self, self.data.link or self.data.itemId)
      local hint = self.data.winner and ("Click: trade to " .. self.data.winner) or "Click: open a roll"
      GameTooltip:AddLine(" ")
      GameTooltip:AddLine(hint, 0.95, 0.77, 0.3)
      if self.data.award and PEL.Awards.canEdit() then GameTooltip:AddLine("Right-click: change the winner", 0.95, 0.77, 0.3) end
      GameTooltip:AddLine("Shift-click: link in chat", 0.6, 0.6, 0.6)
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", hideTip)
    r:SetScript("OnClick", function(self, btn)
      local d = self.data
      if not d then return end
      if btn == "RightButton" then if d.award then UI.pickWinner(self, d.award) end return end
      if IsShiftKeyDown and IsShiftKeyDown() and ChatEdit_InsertLink then ChatEdit_InsertLink(d.link) return end
      if d.award then
        PEL.Trade:Award(d.winner, d.itemId, d.link)
        if not d.award.waiting and PEL.Awards and PEL.Awards.canEdit and PEL.Awards.canEdit() then d.award.waiting = true PEL:Fire("DATA") end
      else
        if PEL.Roll:Stage(d.link) then PEL.UI:OpenRoll() end
      end
    end)
    f.rows[i] = r
    return r
  end
  f.sep = label(f, 10, C.muted)
  f.foot = label(f, 10, C.muted)

  -- scrolling: the wheel moves through the list; a thin bar on the right shows where
  local first, hiddenRows = 0, 0
  f:EnableMouseWheel(true)
  f:SetScript("OnMouseWheel", function(self, delta)
    first = math.max(0, math.min(hiddenRows, first + (delta > 0 and -2 or 2)))
    self:Refresh()
  end)
  local track = f:CreateTexture(nil, "ARTWORK")
  track:SetWidth(4) setColor(track, { 0.13, 0.14, 0.13, 1 })
  local thumb = f:CreateTexture(nil, "OVERLAY")
  thumb:SetWidth(4) setColor(thumb, C.muted)

  -- corner grip: drag for any width and height, right-click to size itself again
  local grip = CreateFrame("Button", nil, f)
  grip:SetSize(18, 18)
  grip:SetPoint("BOTTOMRIGHT", -1, 1)
  if grip.SetFrameLevel and f.GetFrameLevel then grip:SetFrameLevel((tonumber(f:GetFrameLevel()) or 1) + 20) end
  local dots = {}
  for _, d in ipairs({ { 12, 3 }, { 8, 7 }, { 12, 7 }, { 4, 11 }, { 8, 11 }, { 12, 11 } }) do
    local t = grip:CreateTexture(nil, "OVERLAY")
    t:SetSize(2, 2) t:SetPoint("TOPLEFT", d[1], -d[2]) setColor(t, C.muted)
    dots[#dots + 1] = t
  end
  local function tint(c) for _, t in ipairs(dots) do setColor(t, c) end end
  grip:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  grip:SetScript("OnEnter", function(self)
    tint(C.gold)
    if GameTooltip then
      GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
      GameTooltip:SetText("Drag to change the width and height")
      GameTooltip:AddLine("Mouse wheel: scroll the list", 1, 1, 1)
      GameTooltip:AddLine("Right-click: size it automatically", 1, 1, 1)
      GameTooltip:Show()
    end
  end)
  grip:SetScript("OnLeave", function() tint(C.muted) hideTip() end)
  local function savePlace()
    if PEL.db and PEL.db.ui and tonumber(f:GetLeft()) then
      PEL.db.ui.bags = { point = "TOPLEFT", rel = "BOTTOMLEFT", x = f:GetLeft(), y = f:GetTop() }
    end
  end
  -- resizing grows from the top-left corner, wherever the window was anchored
  local function pin()
    local l, t = tonumber(f:GetLeft()), tonumber(f:GetTop())
    if not (l and t) then return false end
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
    return true
  end
  function f:Resize(w, h)
    PEL.db.ui.bagsSize = { w = math.max(MIN_W, math.min(MAX_W, math.floor(w))), h = math.max(MIN_H, math.min(MAX_H, math.floor(h))) }
    self:SetSize(PEL.db.ui.bagsSize.w, PEL.db.ui.bagsSize.h)
    fitOutline(self)
    self:Refresh()
  end
  grip:SetScript("OnMouseDown", function(self, btn)
    if btn ~= "LeftButton" or not GetCursorPosition or not pin() then return end
    local es = tonumber(f:GetEffectiveScale()) or 1
    local x0, y0 = GetCursorPosition()
    local w0, h0 = f:GetWidth(), f:GetHeight()
    self:SetScript("OnUpdate", function()
      local x, y = GetCursorPosition()
      f:Resize(w0 + (x - x0) / es, h0 + (y0 - y) / es)
    end)
  end)
  grip:SetScript("OnMouseUp", function(self, btn)
    self:SetScript("OnUpdate", nil)
    if btn == "RightButton" then
      setScaleKeepCorner(f, 1) saveScale("bags", 1)
      pin()
      PEL.db.ui.bagsSize = nil
      first = 0
      f:SetWidth(STRIP_W)
      f:Refresh()
      fitOutline(f)
    end
    savePlace()
  end)
  f.grip = grip

  local scanned, open, awaiting = 0, {}, {}
  function f:Refresh()
    if not PEL:CanManage() then
      for _, r in ipairs(self.rows) do r:Hide() end
      self.sep:Hide()
      self.foot:ClearAllPoints() self.foot:SetPoint("TOPLEFT", 8, -26)
      self.foot:SetText("Master looter only.")
      track:Hide() thumb:Hide()
      if not size() then self:SetHeight(44) end
      self.announce:Disable()
      return
    end
    local now = GetTime and GetTime() or time()
    if scanned == 0 or now - scanned > 20 then open, awaiting = PEL.Bags.split() scanned = now end
    -- what's left to show, with a caption line before the awarded items
    local list, nOpen, nWait = {}, 0, 0
    local function leftOf(it) return math.max(0, it.left - (now - (it.scannedAt or now))) end
    for _, it in ipairs(open) do if leftOf(it) > 0 then nOpen = nOpen + 1 list[#list + 1] = { it = it } end end
    for _, w in ipairs(awaiting) do
      if leftOf(w.it) > 0 then
        nWait = nWait + 1
        if nWait == 1 then list[#list + 1] = { sep = true } end
        list[#list + 1] = { it = w.it, award = w.award }
      end
    end
    local fixed = size()
    local room = fixed and math.max(1, math.floor((fixed.h - 22 - 20) / (STRIP_ROW + 1))) or STRIP_MAX
    hiddenRows = math.max(0, #list - room)
    first = math.max(0, math.min(hiddenRows, first))
    local inset = hiddenRows > 0 and -9 or -2
    local y, shown = 22, 0
    for _, r in ipairs(self.rows) do r:Hide() end
    self.sep:Hide()
    for i, e in ipairs(list) do
      local it = e.it
      local left = it and leftOf(it) or 0
      if i > first and i <= first + room then
        do
          if e.sep then
            self.sep:ClearAllPoints()
            self.sep:SetPoint("TOPLEFT", 8, -(y + 4))
            self.sep:SetText("AWARDED, NOT TRADED YET")
            self.sep:Show()
            y = y + STRIP_ROW + 1
          else
          shown = shown + 1
          local r = rowAt(shown)
          r:ClearAllPoints()
          r:SetPoint("TOPLEFT", 2, -y)
          r:SetPoint("TOPRIGHT", inset, -y)
          local pl = e.award and PEL.state.players[e.award.name]
          r.data = { link = it.link, itemId = it.itemId, award = e.award, winner = e.award and e.award.name }
          r.icon:SetTexture(itemTexture(it.itemId))
          local nameText = it.link or itemLabel(it.itemId)
          if e.award then nameText = nameText .. "  " .. classColor(pl and pl.class) .. e.award.name .. "|r" end
          r.name:SetText(nameText)
          local col = left < 900 and { 0.42, 0.11, 0.10, 0.9 } or (left < 3600 and { 0.36, 0.28, 0.07, 0.9 } or { 0.10, 0.32, 0.12, 0.9 })
          if e.award then col = { col[1] * 0.6, col[2] * 0.6, col[3] * 0.6, 0.7 } end
          setColor(r.bar, col)
          local full = (tonumber(self:GetWidth()) or STRIP_W) - 2 + inset - STRIP_ROW
          r.bar:SetWidth(math.max(1, full * math.min(1, left / TRADE_WINDOW)))
          r.time:SetText(clockText(left))
          r:Show()
          y = y + STRIP_ROW + 1
          end
        end
      end
    end
    if hiddenRows > 0 then
      local h = room * (STRIP_ROW + 1) - 1
      track:ClearAllPoints() track:SetPoint("TOPRIGHT", -3, -22) track:SetHeight(h) track:Show()
      local th = math.max(14, h * room / #list)
      thumb:ClearAllPoints() thumb:SetPoint("TOPRIGHT", -3, -(22 + (h - th) * first / hiddenRows)) thumb:SetHeight(th) thumb:Show()
    else track:Hide() thumb:Hide() end
    self.foot:ClearAllPoints()
    if fixed then self.foot:SetPoint("BOTTOMLEFT", 8, 6) else self.foot:SetPoint("TOPLEFT", 8, -(y + 4)) end
    if nOpen + nWait == 0 then
      self.foot:SetText("Nothing in your bags with a trade timer.")
    else
      self.foot:SetText(nOpen .. " to roll \194\183 " .. nWait .. " to trade" .. (hiddenRows > 0 and " \194\183 scroll for more" or ""))
    end
    if not fixed then self:SetHeight(y + 22) end
    if nOpen > 0 then self.announce:Enable() else self.announce:Disable() end
  end
  -- the clock ticks every second; the bags are read again every 20 seconds
  local acc = 0
  f:SetScript("OnUpdate", function(self, el)
    acc = acc + (el or 0)
    if acc >= 1 then acc = 0 self:Refresh() end
  end)
  f:SetScript("OnShow", function(self) scanned = 0 self:Refresh() end)
  PEL:On("BAGS", function() scanned = 0 if f:IsShown() then f:Refresh() end end)
  PEL:On("DATA", function() scanned = 0 end)
  f:Hide()   -- new frames start shown; the toggle decides
  self.bags = f
  return f
end

-- Open or close the timers. It stays as you left it, through /reload and logging in.
function UI:SetBagsOpen(on)
  local f = self.bags or self:BuildBags()
  if PEL.db and PEL.db.ui then PEL.db.ui.bagsOpen = on and true or nil end
  if on then f:Show() if f.Raise then f:Raise() end f:Refresh() else f:Hide() end
end
do
  local ev = CreateFrame("Frame")
  ev:RegisterEvent("PLAYER_LOGIN")
  ev:SetScript("OnEvent", function()
    if not (C_Timer and C_Timer.After) then return end
    -- the group's loot method and guild rank aren't known the moment you log in
    for _, wait in ipairs({ 2, 8 }) do
      C_Timer.After(wait, function()
        if PEL.db and PEL.db.ui and PEL.db.ui.bagsOpen and PEL:CanManage() and not (UI.bags and UI.bags:IsShown()) then UI:SetBagsOpen(true) end
      end)
    end
  end)
end

----------------------------------------------------------------------
-- Roll (master looter): the same compact style as Trade timers. Item header
-- with a shrinking time bar, the roll order in thin rows (click a player to
-- pick the winner), then winner, Award, MS/OS/TM override, a note, and
-- Re-roll / Close roll / Cancel. Everything the old Roll window did.
----------------------------------------------------------------------
local RS_W, RS_ROW, RS_MAX = 580, 18, 20
local RS_COLS = { name = 8, range = 206, roll = 262, check = 306, wear = 392 }

function UI:BuildRollStrip()
  local Roll = PEL.Roll
  local f = CreateFrame("Frame", "PineappleLootWindow_roll", UIParent)
  f:SetSize(RS_W, 120)
  layered(f, "DIALOG", "LOW")
  local saved = PEL.db and PEL.db.ui and PEL.db.ui.roll
  if saved then f:SetPoint(saved.point, UIParent, saved.rel, saved.x, saved.y) else f:SetPoint("CENTER", -260, 80) end
  makeMovable(f, "roll")
  edged(f, { 0.06, 0.065, 0.06, 0.94 }, C.outer)
  outline(f, C.outer)
  applyScale(f, "roll")
  scaleGrip(f, "roll")
  if UISpecialFrames then table.insert(UISpecialFrames, "PineappleLootWindow_roll") end

  -- title line
  local mark = leaf(f, 12, C.green)
  mark:SetPoint("TOPLEFT", 6, -5)
  local title = label(f, 12, C.text)
  title:SetPoint("LEFT", mark, "RIGHT", 5, 0)
  title:SetText("Roll")
  local close = CreateFrame("Button", nil, f)
  close:SetSize(18, 18)
  close:SetPoint("TOPRIGHT", -3, -2)
  close.x = label(close, 14, C.muted, "CENTER")
  close.x:SetAllPoints()
  close.x:SetText("x")
  close:SetScript("OnClick", function() f:Hide() end)
  hoverClose(close)
  local status = label(f, 12, C.gold, "RIGHT")
  status:SetPoint("RIGHT", close, "LEFT", -6, 0)

  -- item: icon, name, slot / type / prio / answers; hover for the tooltip
  local item = CreateFrame("Frame", nil, f)
  item:SetPoint("TOPLEFT", 6, -22)
  item:SetPoint("TOPRIGHT", -6, -22)
  item:SetHeight(32)
  item:EnableMouse(true)
  item:SetScript("OnEnter", function(self) if self.ref then showItemTip(self, self.ref) end end)
  item:SetScript("OnLeave", hideTip)
  local ib = iconBox(item, 32)
  ib:SetPoint("LEFT")
  ib:EnableMouse(false)
  local iname = label(item, 13, C.text)
  iname:SetPoint("TOPLEFT", 38, -1)
  iname:SetPoint("RIGHT")
  iname:SetWordWrap(false)
  local isub = label(item, 11, C.muted)
  isub:SetPoint("TOPLEFT", 38, -18)
  isub:SetPoint("RIGHT")
  isub:SetWordWrap(false)
  local barBg = f:CreateTexture(nil, "ARTWORK")
  barBg:SetPoint("TOPLEFT", 1, -57) barBg:SetPoint("TOPRIGHT", -1, -57) barBg:SetHeight(3)
  setColor(barBg, { 0.09, 0.15, 0.115, 1 })
  local bar = f:CreateTexture(nil, "OVERLAY")
  bar:SetPoint("TOPLEFT", 1, -57) bar:SetHeight(3)
  -- green, so the countdown never reads as part of the gold border
  setColor(bar, C.green)
  -- The bar follows the exact time left every frame (smooth, like the raider
  -- popup); the clock text and the roll list redraw twice a second.
  local function moveBar(s)
    if not s or s.closed or s.awarded then return end
    local exact = s.seconds - ((s.startedAtT and GetTime and GetTime() or time()) - (s.startedAtT or s.startedAt))
    bar:SetWidth(math.max(1, (RS_W - 2) * math.max(0, math.min(1, exact / math.max(1, s.seconds)))))
  end

  -- column heads
  local heads = {}
  for _, h in ipairs({ { "Player \194\183 click to pick", RS_COLS.name }, { "Range", RS_COLS.range }, { "Roll", RS_COLS.roll }, { "Check", RS_COLS.check }, { "Wearing", RS_COLS.wear } }) do
    local l = label(f, 10, C.muted)
    l:SetPoint("TOPLEFT", h[2], -64)
    l:SetText(h[1])
    l.x = h[2]
    heads[#heads + 1] = l
  end
  -- "Won before" under the item; hover for the whole list
  local hist = CreateFrame("Frame", nil, f)
  hist:SetPoint("TOPLEFT", 8, -62) hist:SetPoint("TOPRIGHT", -8, -62) hist:SetHeight(16)
  hist:EnableMouse(true)
  hist.text = label(hist, 11, C.text)
  hist.text:SetPoint("LEFT") hist.text:SetPoint("RIGHT") hist.text:SetWordWrap(false)
  hist:SetScript("OnEnter", function(self)
    if not (GameTooltip and self.list and #self.list > 0) then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
    GameTooltip:SetText("Won before")
    for i, w in ipairs(self.list) do
      if i > 25 then GameTooltip:AddLine("+" .. (#self.list - 25) .. " more", 0.6, 0.6, 0.6) break end
      GameTooltip:AddDoubleLine(w.name, ((w.t or 0) > 0 and date("%b %d %Y", w.t) or "") .. (w.kind and ("  " .. kindText(w.kind)) or ""), 1, 1, 1, 0.7, 0.7, 0.7)
    end
    GameTooltip:Show()
  end)
  hist:SetScript("OnLeave", hideTip)
  local function setHist(itemId)
    hist.list = UI.wonList(itemId)
    local t = UI.wonText(hist.list, 4)
    hist.text:SetText(hex(C.gold) .. "Won before|r  " .. (t or (hex(C.muted) .. "nobody on record|r")))
    hist:Show()
    return hist.list
  end

  -- "+1 from [item]" under a player whose +1 counts on this roll: the wins that gave
  -- it to them this week. Nil when they have none.
  local function plusOf(e)
    for _, note in ipairs(e.notes or {}) do
      local n, what = note:match("^%+(%d+) (.+)$")
      if what then
        local from, byHand = PEL.Awards.plusFrom(e.name, what)
        return { name = e.name, what = what, n = tonumber(n) or 1, from = from, byHand = byHand }
      end
    end
  end
  local function plusText(p)
    local t = {}
    for _, a in ipairs(p.from) do
      t[#t + 1] = itemLabel(a.item) .. hex(C.muted) .. " (" .. kindText(a.kind) .. (a.t and (", " .. date("%b %d", a.t)) or "") .. ")|r"
    end
    if p.byHand > 0 then t[#t + 1] = hex(C.muted) .. (p.byHand > 1 and (p.byHand .. " ") or "") .. "added by hand|r" end
    return hex(C.red) .. "+" .. (p.n or 1) .. " from|r  " .. table.concat(t, ", ")
  end
  local function plusTip(owner, p)
    if not GameTooltip then return end
    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOMLEFT")
    GameTooltip:SetText(p.name .. "'s +" .. (p.n or 1) .. " (" .. p.what .. ")")
    for _, a in ipairs(p.from) do
      GameTooltip:AddDoubleLine(itemLabel(a.item), kindText(a.kind) .. (a.t and date("  %a %b %d, %H:%M", a.t) or ""), 1, 1, 1, 0.7, 0.7, 0.7)
    end
    if p.byHand > 0 then GameTooltip:AddLine(p.byHand .. " added by hand, with no award behind it", 0.7, 0.7, 0.7, true) end
    GameTooltip:Show()
  end

  local rows = {}
  local NAME_W = RS_COLS.range - RS_COLS.name - 6
  local function rowAt(i)
    local r = rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, f)
    r:SetHeight(RS_ROW)
    r.bg = r:CreateTexture(nil, "BACKGROUND") r.bg:SetAllPoints()
    r.mark = r:CreateTexture(nil, "ARTWORK") r.mark:SetPoint("TOPLEFT") r.mark:SetPoint("BOTTOMLEFT") r.mark:SetWidth(2)
    r.name = label(r, 12, C.text) r.name:SetPoint("LEFT", RS_COLS.name - 2, 0) r.name:SetWidth(NAME_W) r.name:SetWordWrap(false)
    r.from = label(r, 11, C.muted) r.from:SetPoint("LEFT", RS_COLS.name + 10, 1) r.from:SetWidth(RS_W - RS_COLS.name - 24) r.from:SetWordWrap(false)
    r.range = label(r, 11, C.muted) r.range:SetPoint("LEFT", RS_COLS.range - 2, 0) r.range:SetWidth(54)
    r.roll = label(r, 12, C.text, "RIGHT") r.roll:SetPoint("LEFT", RS_COLS.roll - 2, 0) r.roll:SetWidth(32)
    r.check = label(r, 11, C.muted) r.check:SetPoint("LEFT", RS_COLS.check - 2, 0) r.check:SetWidth(RS_COLS.wear - RS_COLS.check - 6) r.check:SetWordWrap(false)
    r.wear = label(r, 11, C.muted) r.wear:SetPoint("LEFT", RS_COLS.wear - 2, 0) r.wear:SetWidth(RS_W - RS_COLS.wear - 8) r.wear:SetWordWrap(false)
    -- underline and player count for a group heading (hidden on player rows)
    r.under = r:CreateTexture(nil, "ARTWORK")
    r.under:SetPoint("BOTTOMLEFT", RS_COLS.name - 2, 0) r.under:SetPoint("BOTTOMRIGHT", -6, 0) r.under:SetHeight(1)
    setColor(r.under, { 0.66, 0.58, 0.33, 0.45 })
    r.under:Hide()
    r.count = label(r, 10, C.muted, "RIGHT") r.count:SetPoint("RIGHT", -6, 1)
    r:SetScript("OnClick", function(self) if self.pick then Roll:Select(self.pick) end end)
    r:SetScript("OnEnter", function(self)
      if self.pick then setColor(self.bg, { 0.12, 0.125, 0.12, 1 }) end
      if self.plus then plusTip(self, self.plus) end
    end)
    r:SetScript("OnLeave", function(self)
      setColor(self.bg, self.base or { 0, 0, 0, 0 })
      if self.plus then hideTip() end
    end)
    -- hovering what they wear shows it; clicking there still picks the player
    r.wearHit = CreateFrame("Button", nil, r)
    r.wearHit:SetPoint("TOPLEFT", RS_COLS.wear - 2, 0) r.wearHit:SetPoint("BOTTOMRIGHT", -4, 0)
    r.wearHit:SetScript("OnEnter", function(self) UI.wornTip(self, self.ids) end)
    r.wearHit:SetScript("OnLeave", UI.wornTipHide)
    r.wearHit:SetScript("OnClick", function() if r.pick then Roll:Select(r.pick) end end)
    rows[i] = r
    return r
  end
  local more = label(f, 10, C.muted)
  -- everyone who hasn't answered yet, under the rolls
  local waitText = label(f, 11, C.text)
  waitText:SetWidth(RS_W - 20)
  waitText:SetWordWrap(true)
  if waitText.SetSpacing then waitText:SetSpacing(2) end
  -- height of a wrapped line of text (the wider of the client's answer and a count)
  local function wrapH(fs, w)
    local h, tw = fs.GetStringHeight and fs:GetStringHeight(), textWidth(fs, plainText(fs:GetText() or ""))
    return math.max(type(h) == "number" and h or 0, math.ceil(tw * 1.04 / w) * 15)
  end

  -- READY TO ROLL: an item picked with Alt+Click, before anything is announced
  local ready = CreateFrame("Frame", nil, f)
  ready:SetPoint("LEFT", 6, 0) ready:SetPoint("RIGHT", -6, 0)
  ready:SetHeight(120)
  local rres = label(ready, 11, C.text)
  rres:SetPoint("TOPLEFT", 2, 0) rres:SetWidth(RS_W - 20) rres:SetWordWrap(true)
  local rbox = CreateFrame("Frame", nil, ready)
  rbox:SetHeight(96)
  local startB = button(rbox, "Start Roll", 190, 30, function() Roll:StartStaged() end, true)
  startB:SetPoint("TOPLEFT", 0, 0)
  local tl = label(rbox, 11, C.muted)
  tl:SetPoint("LEFT", startB, "RIGHT", 14, 0)
  tl:SetText("Time")
  local TIMES = {}
  for _, n in ipairs({ 10, 15, 20, 30, 45, 60, 90, 120 }) do TIMES[#TIMES + 1] = { value = n, text = n .. " sec" } end
  local timeB = dropdown(rbox, 84, 24, function() return TIMES end, function(v) if Roll.staged then Roll.staged.seconds = v end end)
  timeB:SetPoint("LEFT", tl, "RIGHT", 8, 0)
  local cl = label(rbox, 11, C.muted)
  cl:SetPoint("LEFT", timeB, "RIGHT", 12, 0)
  cl:SetText("Copies")
  local COPIES = {}
  for n = 1, Roll.MAX_COPIES do COPIES[n] = { value = n, text = tostring(n) } end
  local countB = dropdown(rbox, 50, 24, function() return COPIES end, function(v) if Roll.staged then Roll.staged.count = v f:Refresh() end end)
  countB:SetPoint("LEFT", cl, "RIGHT", 8, 0)
  local rcancel = button(rbox, "Cancel", 84, 24, function() Roll:Unstage() end)
  rcancel:SetPoint("TOPRIGHT", 0, -3)
  rcancel.tone = "danger"
  setFont(rcancel.text, 11, true)
  local rline = rbox:CreateTexture(nil, "ARTWORK")
  rline:SetPoint("TOPLEFT", -5, -40) rline:SetPoint("TOPRIGHT", 5, -40) rline:SetHeight(1)
  setColor(rline, C.line)
  local gl = label(rbox, 10, C.muted)
  gl:SetPoint("TOPLEFT", 2, -48)
  gl:SetText("OR GIVE IT TO SOMEONE WITHOUT A ROLL")
  local giveWho = dropdown(rbox, 180, 24, function() return UI.playerOptions() end, function() f:Refresh() end)
  giveWho:SetPoint("TOPLEFT", 0, -64)
  local GKINDS = { { value = "MS", text = "Main spec" }, { value = "OS", text = "Off spec" }, { value = "TM", text = "Transmog" }, { value = "DE", text = "Disenchant" } }
  local giveKind = dropdown(rbox, 110, 24, function() return GKINDS end)
  giveKind:SetValue("MS")
  giveKind:SetPoint("LEFT", giveWho, "RIGHT", 6, 0)
  local giveB = confirmButton(rbox, "Give", 84, 24, function()
    if giveWho:GetValue() then Roll:GiveStaged(giveWho:GetValue(), giveKind:GetValue()) end
  end)
  giveB:SetPoint("LEFT", giveKind, "RIGHT", 6, 0)
  local readyFor
  -- "NEXT" line while a roll is still going on
  local nextRow = CreateFrame("Frame", nil, f)
  nextRow:SetPoint("LEFT", 6, 0) nextRow:SetPoint("RIGHT", -6, 0) nextRow:SetHeight(20)
  local nextT = label(nextRow, 11, C.text)
  nextT:SetPoint("LEFT", 2, 0) nextT:SetPoint("RIGHT", -70, 0) nextT:SetWordWrap(false)
  local nextX = button(nextRow, "Remove", 60, 18, function() Roll:Unstage() end)
  setFont(nextX.text, 10, true)
  nextX:SetPoint("RIGHT", 0, 0)

  -- footer: winner, award + kind, note, roll controls
  local foot = CreateFrame("Frame", nil, f)
  foot:SetPoint("LEFT", 6, 0) foot:SetPoint("RIGHT", -6, 0)
  foot:SetHeight(104)
  local fline = foot:CreateTexture(nil, "ARTWORK")
  fline:SetPoint("TOPLEFT", -5, 0) fline:SetPoint("TOPRIGHT", 5, 0) fline:SetHeight(1)
  setColor(fline, C.line)
  -- I hand out the loot and I won: nothing to trade, so Award is easy to forget
  local own = CreateFrame("Frame", nil, f)
  own:SetHeight(30)
  local ownBg = own:CreateTexture(nil, "BACKGROUND")
  ownBg:SetAllPoints()
  setColor(ownBg, C.gold)
  local ownT = label(own, 13, C.onGold, "CENTER")
  ownT:SetPoint("LEFT", 6, 0) ownT:SetPoint("RIGHT", -6, 0) ownT:SetWordWrap(false)
  setFont(ownT, 13, true)
  ownT:SetText("YOU WON THIS! Press Award to record it.")
  own:Hide()
  local wl = label(foot, 10, C.muted)
  wl:SetPoint("TOPLEFT", 2, -8)
  wl:SetText("WINNER")
  local wname = label(foot, 13, C.text)
  wname:SetPoint("LEFT", wl, "RIGHT", 8, 0)
  local wnote = label(foot, 10, C.gold)
  wnote:SetPoint("LEFT", wname, "RIGHT", 8, 0)
  wnote:SetPoint("RIGHT", -58, 0)
  wnote:SetWordWrap(false)
  local undo = button(foot, "Undo pick", 54, 18, function() if Roll.session then Roll.session.selected = nil Roll.saveSession() PEL:Fire("ROLL") end end)
  setFont(undo.text, 10, true)
  undo:SetPoint("TOPRIGHT", 0, -4)
  local award = button(foot, "Award", RS_W - 12 - 4 * 44 - 4, 26, function() Roll.pressAward() end, true)
  award:SetPoint("TOPLEFT", 0, -26)
  local kinds = {}
  for i, k in ipairs({ "MS", "OS", "TM" }) do
    local b = button(foot, k, 36, 26, function() Roll:SetKind(k) end)
    b:SetPoint("TOPLEFT", award, "TOPRIGHT", 4 + (i - 1) * 44, 0)
    kinds[k] = b
  end
  -- DE: one click gives it to the disenchanter (@DE, Settings > Master looter)
  local deB = button(foot, "DE", 36, 26, function() Roll:Disenchant() end)
  deB:SetPoint("TOPLEFT", award, "TOPRIGHT", 4 + 3 * 44, 0)
  deB:HookScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    local de = Roll.disenchanter()
    GameTooltip:SetText(de and ("Give to " .. de .. " to disenchant") or "Disenchant")
    GameTooltip:AddLine(de and "Logged as DE. No win, no +1." or "Set a disenchanter in Settings > Master looter.", 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
  end)
  deB:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  local nl = label(foot, 10, C.muted)
  nl:SetPoint("TOPLEFT", 2, -62)
  nl:SetText("NOTE")
  local reason = inputBox(foot, RS_W - 12 - 40 - 160)
  reason:SetHeight(20)
  reason:SetPoint("TOPLEFT", 40, -57)
  reason:SetScript("OnTextChanged", function(self) if Roll.session then Roll.session.reason = self:GetText() Roll.saveSession() end end)
  local copies = copiesControl(foot)
  copies:SetPoint("TOPRIGHT", 0, -57)
  local third = math.floor((RS_W - 12 - 8) / 3)
  local rr = button(foot, "Re-roll", third, 20, function() Roll:Reroll() end)
  rr:SetPoint("TOPLEFT", 0, -82)
  local stop = button(foot, "Close roll", third, 20, function() Roll:Stop() end)
  stop:SetPoint("LEFT", rr, "RIGHT", 4, 0)
  local cancel = button(foot, "Cancel", third, 20, function() Roll:Clear() end)
  cancel:SetPoint("LEFT", stop, "RIGHT", 4, 0)
  cancel.tone = "danger"
  for _, b in ipairs({ undo, rr, stop, cancel }) do setFont(b.text, 11, true) end

  local lastSession, lastCopy
  function f:Refresh()
    local s = Roll.session
    local can = Roll.canRun()
    for _, r in ipairs(rows) do r:Hide() end
    more:Hide() waitText:Hide() ready:Hide() nextRow:Hide() hist:Hide() own:Hide()
    local st = Roll.staged
    if not s and st then
      -- an item is picked: show it with Start Roll
      for _, h in ipairs(heads) do h:Hide() end
      foot:Hide() bar:Hide() barBg:Hide()
      local info = Roll.info(st.item.link or st.item.id)
      item.ref = st.item.link or st.item.id
      ib:SetItem(st.item.id)
      local qc = QUALITY_RGB[info.quality or -1] or C.text
      iname:SetText(info.name or ("Item " .. st.item.id))
      iname:SetTextColor(qc[1], qc[2], qc[3])
      local slotName = info.equipLoc and info.equipLoc ~= "" and _G[info.equipLoc] or nil
      isub:SetText((slotName and (slotName .. " \194\183 ") or "") .. "Nothing is announced until you press Start Roll")
      status:SetText("Ready")
      setHist(st.item.id)
      local who = PEL.Announce.reservers(st.item.id)
      rres:SetText(hex(C.gold) .. "Reserved by|r  " .. (#who > 0 and table.concat(who, ", ") or (hex(C.muted) .. "nobody|r")))
      local rh = wrapH(rres, RS_W - 20)
      if readyFor ~= st then
        readyFor = st
        timeB:SetValue(st.seconds or PEL.db.settings.rollTimer or 30)
        giveWho:SetValue(nil) giveWho:SetText("Pick a player")
        giveKind:SetValue("MS")
      end
      local copiesNow = st.count or 1
      countB:SetValue(copiesNow)
      startB:SetText(copiesNow > 1 and ("Start Roll for " .. copiesNow) or "Start Roll")
      if copiesNow > 1 then iname:SetText(copiesNow .. "x " .. (info.name or ("Item " .. st.item.id))) end
      ready:ClearAllPoints()
      ready:SetPoint("TOPLEFT", 6, -82) ready:SetPoint("TOPRIGHT", -6, -82)
      rbox:ClearAllPoints()
      rbox:SetPoint("TOPLEFT", 0, -(rh + 10)) rbox:SetPoint("TOPRIGHT", 0, -(rh + 10))
      if can then startB:Enable() else startB:Disable() end
      local canAward = can and (not (IsInGroup and IsInGroup()) or (PEL.Awards and PEL.Awards.canEdit and PEL.Awards.canEdit()))
      if canAward and giveWho:GetValue() then giveB:Enable() else giveB:Disable() end
      ready:Show()
      self:SetHeight(82 + rh + 10 + 98)
      return
    end
    if not s then
      ib:SetItem(nil) ib.tex:SetTexture(nil) setColor(ib.edge, C.line)
      item.ref = nil
      iname:SetText(hex(C.muted) .. "No roll running|r")
      isub:SetText("Alt+Click an item in your bags or loot window to get it ready.")
      status:SetText("")
      bar:Hide() barBg:Hide()
      for _, h in ipairs(heads) do h:Hide() end
      foot:Hide()
      self:SetHeight(62)
      return
    end
    for _, h in ipairs(heads) do h:Show() end
    foot:Show()
    local won = s.winners or {}
    if lastSession ~= s or lastCopy ~= #won then lastSession, lastCopy = s, #won reason:SetText(s.reason or "") end

    -- item
    local info = Roll.info(s.item.link or s.item.id)
    item.ref = s.item.link or s.item.id
    ib:SetItem(s.item.id)
    local qc = QUALITY_RGB[info.quality or -1] or C.text
    iname:SetText(((s.count or 1) > 1 and (s.count .. "x ") or "") .. (info.name or ("Item " .. s.item.id)))
    iname:SetTextColor(qc[1], qc[2], qc[3])
    local slot = info.equipLoc and info.equipLoc ~= "" and _G[info.equipLoc] or nil
    local kindName = (info.category == "weapon" and "Weapon") or (info.category == "trinket" and "Trinket") or "Armor"
    local parts = {}
    for _, x in ipairs({ slot, kindName }) do if x and x ~= "" then parts[#parts + 1] = x end end
    local okp, pi = pcall(PEL.Prio.ItemFor, PEL.Prio, s.item.id, info.category, {})
    local pr = okp and pi and pi.prio and pi.prio[1]
    if pr and #pr > 0 then
      local t = {}
      for _, tok in ipairs(pr) do t[#t + 1] = (tok:gsub(":", " ")):gsub("(%a)(%a*)", function(c1, d2) return c1:upper() .. d2:lower() end) .. " MS" end
      parts[#parts + 1] = hex(C.gold) .. "Prio|r " .. table.concat(t, ", ")
    end
    local answered, total = 0, 0
    for _ in pairs(s.interest) do answered = answered + 1 end
    for _ in pairs(s.present or {}) do total = total + 1 end
    total = math.max(total, answered)
    parts[#parts + 1] = answered .. (total > 0 and ("/" .. total) or "") .. " answered"
    isub:SetText(table.concat(parts, " \194\183 "))

    -- status and time bar
    local left
    if not s.closed then
      left = s.seconds - ((s.startedAtT and GetTime and GetTime() or time()) - (s.startedAtT or s.startedAt))
      left = math.max(0, math.ceil(left))
    end
    if s.awarded then status:SetText(hex(C.green) .. "Awarded|r") bar:Hide() barBg:Hide()
    elseif #won > 0 then status:SetText(hex(C.gold) .. #won .. " of " .. s.count .. " awarded|r") bar:Hide() barBg:Hide()
    elseif s.closed then status:SetText(hex(C.muted) .. "Closed|r") bar:Hide() barBg:Hide()
    else
      status:SetText(string.format("%d:%02d", math.floor(left / 60), left % 60))
      bar:Show() barBg:Show()
      moveBar(s)
    end

    -- the roll order
    local ranking = Roll:Ranking() or {}
    local winner, def = Roll:Winner()
    local _, inLine = Roll:InLine(s, ranking)
    local lines = {}
    if #won > 0 and not s.direct then
      lines[1] = { stage = "Awarded", count = #won }
      for _, w in ipairs(won) do lines[#lines + 1] = { won = w } end
    end
    for _, stage in ipairs(ranking) do
      if #stage.entries > 0 then
        lines[#lines + 1] = { stage = Roll.stageName(stage.label), count = #stage.entries }
        for _, e in ipairs(stage.entries) do
          lines[#lines + 1] = { e = e }
          local p = plusOf(e)
          if p then lines[#lines + 1] = { plus = p, e = e } end
        end
      end
    end
    local skipped = Roll:Skipped()
    if #skipped > 0 then
      lines[#lines + 1] = { stage = "Not ranked", count = #skipped, muted = true }
      for _, e in ipairs(skipped) do lines[#lines + 1] = { skip = e } end
    end
    local before, wonBy = setHist(s.item.id), {}
    for _, w in ipairs(before) do wonBy[U.fullKey(w.name)] = true end
    for _, h in ipairs(heads) do h:ClearAllPoints() h:SetPoint("TOPLEFT", h.x, -80) end
    local equipLoc = info.equipLoc
    local y, shown, hidden, used = 96, 0, 0, 0   -- used counts the +1 lines too, shown doesn't
    if #lines == 0 then lines[1] = { empty = true } end
    for _, ln in ipairs(lines) do
      if ln.plus and hidden > 0 then   -- its player isn't shown either
      elseif not ln.plus and shown >= RS_MAX then hidden = hidden + ((ln.e or ln.skip or ln.won) and 1 or 0)
      else
        if not ln.plus then shown = shown + 1 end
        used = used + 1
        local r = rowAt(used)
        -- a gap above every group heading but the first
        if ln.stage and shown > 1 then y = y + 6 end
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 1, -y) r:SetPoint("TOPRIGHT", -1, -y)
        r.pick, r.base, r.plus = nil, { 0, 0, 0, 0 }, ln.plus
        setColor(r.mark, { 0, 0, 0, 0 })
        r.from:SetText(ln.plus and plusText(ln.plus) or "")
        r.range:SetText("") r.roll:SetText("") r.check:SetText("") r.wear:SetText("")
        r.wearHit.ids = nil r.wearHit:Hide()
        r.under:SetShown(ln.stage and true or false)
        r.count:SetText(ln.stage and ln.count and (ln.count .. (ln.count == 1 and " player" or " players")) or "")
        if ln.empty then
          r.name:SetText(hex(C.muted) .. "Waiting for answers and rolls...|r")
        elseif ln.plus then
          r.name:SetText("")
        elseif ln.stage then
          r.name:SetText(hex(ln.muted and C.muted or C.gold) .. string.upper(ln.stage) .. "|r")
        elseif ln.won then
          local w = ln.won
          r.name:SetText(classColor((PEL.state.players[w.name] or {}).class) .. w.name .. "|r")
          r.range:SetText(w.min and (w.min .. "-" .. w.max) or "")
          r.roll:SetText(w.roll and tostring(w.roll) or "")
          r.check:SetText(hex(C.green) .. (w.kind == "DE" and "Disenchant" or "Won") .. "|r")
        elseif ln.skip then
          local e = ln.skip
          r.name:SetText(hex(C.muted) .. e.name .. (e.kind and (" " .. e.kind) or "") .. "|r")
          r.roll:SetText(e.roll and (hex(C.muted) .. e.roll .. "|r") or "")
          r.check:SetText(hex(C.red) .. (e.why or "") .. "|r")
          if e.why ~= "Passed" then
            local wt, ids = UI.wearing(e.name, equipLoc, s.worn)
            r.wear:SetText(wt) r.wearHit.ids = ids r.wearHit:Show()
          end
        else
          local e = ln.e
          local pl = PEL.state.players[e.name]
          local wk = (e.weeks and e.weeks > 0) and (" " .. hex(C.muted) .. e.weeks .. "w|r") or ""
          local tag = (s.selected and e.name == def and s.selected ~= def) and (" " .. hex(C.gold) .. "suggested|r") or ""
          if wonBy[U.fullKey(e.name)] then tag = tag .. " " .. hex(C.red) .. "won before|r" end
          local wt, ids = UI.wearing(e.name, equipLoc, s.worn)
          if not ids and PEL.Gear.slotsFor(equipLoc) and not PEL.Gear.worn(e.name, equipLoc, s.worn) then PEL.Gear.want(e.name) end
          r.wear:SetText(wt) r.wearHit.ids = ids r.wearHit:Show()
          r.name:SetText(classColor(pl and pl.class) .. e.name .. "|r" .. wk .. tag)
          local rng = e.min .. "-" .. e.max
          r.range:SetText((e.max ~= 100 or e.min ~= 1) and (hex(C.gold) .. rng .. "|r") or rng)
          r.roll:SetText(e.roll and tostring(e.roll) or (hex(C.muted) .. "...|r"))
          if e.roll and e.valid then r.check:SetText(hex(C.green) .. "OK|r")
          elseif e.roll then r.check:SetText(hex(C.red) .. (e.why or "Invalid") .. "|r")
          else r.check:SetText(hex(C.muted) .. "waiting|r") end
        end
        -- a player and their +1 line are picked and marked together
        if ln.e then
          r.pick = can and not s.awarded and ln.e.name or nil
          if ln.e.name == winner then r.base = C.goldBg setColor(r.mark, C.gold)
          elseif inLine[ln.e.name] then r.base = { C.goldBg[1], C.goldBg[2], C.goldBg[3], 0.5 } setColor(r.mark, C.gold) end
        end
        setColor(r.bg, r.base)
        r:Show()
        y = y + RS_ROW + 1
      end
    end
    if hidden > 0 then
      more:ClearAllPoints() more:SetPoint("TOPLEFT", 8, -(y + 2))
      more:SetText("+" .. hidden .. " more")
      more:Show()
      y = y + 14
    end

    -- who still has to answer
    local waiting = Roll:Waiting(s)
    if #waiting > 0 and not s.awarded and not s.direct then
      local names = {}
      for _, w in ipairs(waiting) do
        names[#names + 1] = w.offline and (hex(C.muted) .. w.name .. " (offline)|r") or (classColor(Roll.classOf(w.name)) .. w.name .. "|r")
      end
      waitText:SetText(hex(C.gold) .. (s.closed and "DIDN'T ROLL" or "WAITING TO ROLL") .. " (" .. #waiting .. ")|r  " .. table.concat(names, ", "))
      waitText:ClearAllPoints()
      waitText:SetPoint("TOPLEFT", 8, -(y + 6))
      waitText:Show()
      y = y + 6 + wrapH(waitText, RS_W - 20)
    end
    if st then
      nextT:SetText(hex(C.gold) .. "NEXT|r  " .. (st.item.link or itemLabel(st.item.id)))
      nextRow:ClearAllPoints()
      nextRow:SetPoint("TOPLEFT", 6, -(y + 4)) nextRow:SetPoint("TOPRIGHT", -6, -(y + 4))
      nextRow:Show()
      y = y + 24
    end

    if Roll:OwnWinPending() then
      own:ClearAllPoints()
      own:SetPoint("TOPLEFT", 1, -(y + 6)) own:SetPoint("TOPRIGHT", -1, -(y + 6))
      own:Show()
      y = y + 32
    end

    -- footer
    foot:ClearAllPoints()
    foot:SetPoint("TOPLEFT", 6, -(y + 6)) foot:SetPoint("TOPRIGHT", -6, -(y + 6))
    local pl = winner and PEL.state.players[winner]
    wname:SetText(winner and (classColor(pl and pl.class) .. winner .. "|r") or (hex(C.muted) .. (#won > 0 and "Nobody else|r" or "Nobody yet|r")))
    wl:SetText(winnerCaption(s))
    copies:Update(s, can)
    -- some copies are handed out: this keeps those awards and ends the roll
    cancel:SetText(#won > 0 and "Finish" or "Cancel")
    cancel.tone = #won == 0 and "danger" or nil
    if s.selected and def and s.selected ~= def then
      wnote:SetText("override: " .. def .. " ranks first") undo:Show()
    else
      wnote:SetText(s.kind and ("counts as " .. s.kind .. ", logged") or "") undo:Hide()
    end
    local canAward = can and (not (IsInGroup and IsInGroup()) or (PEL.Awards and PEL.Awards.canEdit and PEL.Awards.canEdit()))
    award:SetText(winner and ("Award to " .. winner .. (s.kind and (" as " .. s.kind) or "")) or "Award")
    if canAward and winner and not s.awarded then award:Enable() else award:Disable() end
    for k, b in pairs(kinds) do
      b.tone = (k == s.kind) and "active" or nil
      if can and not s.awarded then b:Enable() else b:Disable() end
    end
    if canAward and not s.awarded and Roll.disenchanter() then deB:Enable() else deB:Disable() end
    if can and not s.closed and not s.awarded then stop:Enable() else stop:Disable() end
    if can and not s.awarded then cancel:Enable() rr:Enable() else cancel:Disable() rr:Disable() end
    self:SetHeight(y + 6 + 104 + 4)
  end

  local acc = 0
  f:SetScript("OnUpdate", function(self, el)
    moveBar(Roll.session)
    acc = acc + (el or 0)
    if acc >= 0.5 then acc = 0 self:Refresh() end
  end)
  f:SetScript("OnShow", function(self) self:Refresh() end)
  PEL:On("ROLL", function() if f:IsShown() then f:Refresh() end end)
  PEL:On("GEAR", function() if f:IsShown() then f:Refresh() end end)
  PEL:On("HISTORY", function() if f:IsShown() then f:Refresh() end end)
  PEL:On("ITEMINFO", function() if f:IsShown() then f:Refresh() end end)
  f:Hide()
  self.rollStrip = f
  return f
end

function UI:ShowRoll()
  local f = self.rollStrip or self:BuildRollStrip()
  f:Show()
  if f.Raise then f:Raise() end
  f:Refresh()
end

PEL:On("OWN_WIN", function() UI:ShowRoll() end)

function UI:ToggleBags()
  local f = self.bags or self:BuildBags()
  self:SetBagsOpen(not f:IsShown())
end

-- The Roll keybinding: opens the roll window, or closes it when it's open.
function UI:ToggleRoll()
  local f = self.rollStrip
  if f and f:IsShown() then f:Hide() return end
  if not allowed(byKey.roll) and not (PEL.Roll and PEL.Roll.canRun()) then
    PEL:Print("Only the master looter or an officer can open Roll.")
    return
  end
  self:ShowRoll()
end

-- Distribution > Export & Sync, from anywhere.
function UI:OpenExport()
  if not PEL.Sync.canExport() then PEL:Print("Only officers and the master looter can export.") return end
  self:Open("dist", "Sync")
end

function UI:OpenRoll()
  self:ShowRoll()
end
function UI:Detach(secKey, tab)
  self:Build()
  local sec = byKey[secKey]
  if not sec or not managed(sec) then return end
  -- Bags is its own compact trade-timer strip, not a section window
  if secKey == "bags" then return self:ToggleBags() end
  -- Roll is its own compact window too: opening with a tab shows it, otherwise toggles
  if secKey == "roll" then if tab then return self:ShowRoll() end return self:ToggleRoll() end
  -- the main window is already showing this section: no popout needed
  if self.frame and self.frame:IsShown() and self.current == secKey then
    if tab then self:Select(secKey, tab) end
    return
  end
  local d = self.detached[secKey]
  if d and d.frame:IsShown() and not tab then
    d.frame:Hide()
    return
  end
  d = d or self:BuildDetached(sec)
  if tab then d.view.tab = tab end
  d.frame:Show()
  d.role:SetText(roleBadgeText())
  d.view:Refresh()
end
