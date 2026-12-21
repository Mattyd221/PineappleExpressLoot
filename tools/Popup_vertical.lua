-- The roll popup every raider sees when an officer or master looter starts a roll.
-- Layout follows the "Raider roll popup" mockup: header with timer, item, prio chips,
-- reserve card, weighted-roll grid, action buttons, and a short info block.
local _, PEL = ...
PEL = PEL or (_G.PEL_TEST or {})
local Roll = PEL.Roll
local R = PEL.Rules
local U = PEL.Util
local S = PEL.UI.style
local C = S.C

local Popup = {}
PEL.Popup = Popup

local W = 380
local PAD = 20
local frame

local QUALITY = {
  [0] = { 0.62, 0.62, 0.62 }, [1] = { 1, 1, 1 }, [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 },
  [4] = { 0.718, 0.424, 0.941 }, [5] = { 1, 0.5, 0 },
}
local function qcolor(q) return QUALITY[q or -1] or C.text end

local function range(lo, hi) return lo .. "\226\128\147" .. hi end   -- en dash

local function build()
  local f = CreateFrame("Frame", "PineappleLootRollPopup", UIParent)
  f:SetSize(W, 600)
  f:SetPoint("CENTER", 0, 120)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:SetMovable(true)
  f:EnableMouse(true)
  f:SetClampedToScreen(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self) self:StartMoving() end)
  f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
  S.edged(f, C.bg, C.outer)

  -- header: LOOT ROLL ........ 0:28 left, then a bar
  f.title = S.label(f, 12, C.muted)
  f.mark = PEL.UI.leaf(f, 14, C.green)
  f.mark:SetPoint("TOPLEFT", PAD, -PAD + 1)
  f.title:SetPoint("LEFT", f.mark, "RIGHT", 6, 0)
  f.title:SetText("Loot roll")
  f.timer = S.label(f, 13, C.gold, "RIGHT")
  f.timer:SetPoint("TOPRIGHT", -PAD, -PAD)
  f.barBg = f:CreateTexture(nil, "ARTWORK")
  f.barBg:SetPoint("TOPLEFT", PAD, -(PAD + 24))
  f.barBg:SetPoint("TOPRIGHT", -PAD, -(PAD + 24))
  f.barBg:SetHeight(6)
  S.setColor(f.barBg, { 0.09, 0.15, 0.115, 1 })
  f.bar = f:CreateTexture(nil, "OVERLAY")
  f.bar:SetPoint("TOPLEFT", f.barBg)
  f.bar:SetHeight(6)
  S.setColor(f.bar, C.gold)

  -- item row
  f.itemRow = CreateFrame("Button", nil, f)
  f.itemRow:SetSize(W - PAD * 2, 56)
  f.iconBorder = f.itemRow:CreateTexture(nil, "BACKGROUND")
  f.iconBorder:SetSize(56, 56)
  f.iconBorder:SetPoint("LEFT")
  f.iconBg = f.itemRow:CreateTexture(nil, "BORDER")
  f.iconBg:SetSize(52, 52)
  f.iconBg:SetPoint("CENTER", f.iconBorder)
  S.setColor(f.iconBg, { 0.098, 0.102, 0.098, 1 })
  f.icon = f.itemRow:CreateTexture(nil, "ARTWORK")
  f.icon:SetSize(44, 44)
  f.icon:SetPoint("CENTER", f.iconBorder)
  if f.icon.SetTexCoord then f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
  f.name = S.label(f.itemRow, 18, C.text)
  f.name:SetPoint("TOPLEFT", f.iconBorder, "TOPRIGHT", 14, -6)
  f.name:SetPoint("RIGHT")
  f.name:SetWordWrap(false)
  f.sub = S.label(f.itemRow, 13, C.muted)
  f.sub:SetPoint("TOPLEFT", f.name, "BOTTOMLEFT", 0, -4)
  f.sub:SetPoint("RIGHT")
  f.sub:SetWordWrap(false)
  f.itemRow:SetScript("OnEnter", function(self)
    if f.link and GameTooltip then
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetHyperlink(f.link)
      GameTooltip:Show()
    end
  end)
  f.itemRow:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  f.itemRow:SetScript("OnClick", function()
    if f.link and IsShiftKeyDown and IsShiftKeyDown() and ChatEdit_InsertLink then ChatEdit_InsertLink(f.link) end
  end)

  -- prio chips (pool)
  f.prioLabel = S.label(f, 12, C.muted)
  f.prioLabel:SetText("Prio")
  f.chips = {}

  -- reserve card
  f.card = S.box(f, C.goldBg, C.gold)
  f.card:SetSize(W - PAD * 2, 60)
  f.cardTop = S.label(f.card, 11, C.gold)
  f.cardTop:SetPoint("TOPLEFT", 16, -14)
  f.cardTop:SetText("YOU RESERVED THIS")
  f.cardSub = S.label(f.card, 14, C.text)
  f.cardSub:SetPoint("TOPLEFT", 16, -32)
  f.cardRange = S.label(f.card, 26, C.gold, "RIGHT")
  f.cardRange:SetPoint("RIGHT", -16, 0)

  -- class can't use the item
  f.cant = S.box(f, { 0.12, 0.07, 0.075, 1 }, C.redEdge)
  f.cant:SetSize(W - PAD * 2, 52)
  f.cantTitle = S.label(f.cant, 13, C.red)
  f.cantTitle:SetPoint("TOPLEFT", 16, -10)
  f.cantSub = S.label(f.cant, 12, C.muted)
  f.cantSub:SetPoint("TOPLEFT", 16, -28)
  f.cantSub:SetText("Roll buttons are off for this item.")

  -- weighted grid
  f.gridTitle = S.label(f, 12, C.muted)
  f.gridTitle:SetText("Weighted roll by weeks reserved")
  f.gridYours = S.label(f, 12, C.muted, "RIGHT")
  f.grid = {}
  for n = 1, 6 do
    local b = CreateFrame("Button", nil, f)
    b:SetSize(math.floor((W - PAD * 2 - 16) / 3), 48)
    b.edge, b.fillTex = S.edged(b, C.card, C.cardEdge)
    b.top = S.label(b, 11, { 0.50, 0.52, 0.50 }, "CENTER")
    b.top:SetPoint("TOP", 0, -8)
    b.bot = S.label(b, 14, { 0.50, 0.52, 0.50 }, "CENTER")
    b.bot:SetPoint("BOTTOM", 0, 8)
    b.n = n
    b:SetScript("OnClick", function(self) if self.mine then Roll:Choose("MS") end end)
    f.grid[n] = b
  end
  f.gridNote = S.label(f, 12, C.muted)
  f.gridNote:SetWidth(W - PAD * 2)
  f.gridNote:SetWordWrap(true)
  f.gridNote:SetText("Only your own week count is unlocked, so a wrong range can't be rolled by mistake.")

  -- action buttons
  local half = math.floor((W - PAD * 2 - 10) / 2)
  local function act(kind, text)
    local b = S.button(f, text, half, 44, function() Roll:Choose(kind) end)
    f[kind] = b
    return b
  end
  act("MS", "MS") ; act("OS", "OS") ; act("TM", "Transmog") ; act("PASS", "Pass")

  -- info block
  f.info = {}
  for i = 1, 2 do
    local l = S.label(f, 13, C.muted)
    local v = S.label(f, 13, C.text, "RIGHT")
    v:SetWordWrap(false)
    f.info[i] = { l = l, v = v }
  end
  f.footer = S.label(f, 12, C.muted)
  f.footer:SetWidth(W - PAD * 2)
  f.footer:SetWordWrap(true)

  f:SetScript("OnUpdate", function(self)
    local inc = Roll.incoming
    if not inc then return end
    local left = inc.seconds - ((GetTime and GetTime() or time()) - inc.startedAt)
    if left <= 0 then
      if not inc.chosen then Roll:Choose("PASS") end
      Roll.incoming = nil
      self:Hide()
      return
    end
    self.timer:SetText(string.format("%d:%02d left", math.floor(math.ceil(left) / 60), math.ceil(left) % 60))
    local frac = math.max(0, math.min(1, left / inc.seconds))
    self.bar:SetWidth(math.max(1, (W - PAD * 2) * frac))
  end)
  f:Hide()
  return f
end

local function lastWin(itemId)
  for i = #PEL.state.log, 1, -1 do
    local e = PEL.state.log[i]
    if e.type == "win" and not e.void and e.item == itemId then
      return e.name .. " " .. (date and date("%b %d", e.t or 0) or "") .. " " .. (e.kind or "")
    end
  end
end

local function itemName(link)
  local n = GetItemInfo and GetItemInfo(link)
  return n or link
end

function Popup:Refresh()
  local inc = Roll.incoming
  if not inc then if frame then frame:Hide() end return end
  frame = frame or build()
  local f = frame
  local item = Roll.info((Roll.links and Roll.links[inc.itemId]) or inc.itemId)
  f.link = item.link or ("item:" .. inc.itemId)

  -- item row
  local qc = qcolor(item.quality)
  S.setColor(f.iconBorder, qc)
  f.icon:SetTexture(item.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
  f.name:SetText(item.name or "Loading item...")
  f.name:SetTextColor(qc[1], qc[2], qc[3])
  local slot = item.equipLoc and item.equipLoc ~= "" and _G[item.equipLoc] or nil
  local armor = item.itemType == "Armor" and (item.subType or "Armor") or item.itemType
  local parts = {}
  for _, p in ipairs({ slot, armor }) do if p and p ~= "" then parts[#parts + 1] = p end end
  f.sub:SetText(table.concat(parts, " \194\183 "))

  local r = Roll.myRanges(inc.itemId)
  local _, class = UnitClass and UnitClass("player")
  local usable = Roll.canUse(class, item.itemType, item.subType)
  local y = PAD + 42
  local function place(w, h, gap)
    w:ClearAllPoints()
    w:SetPoint("TOPLEFT", PAD, -y)
    y = y + h + (gap or 16)
  end
  place(f.itemRow, 56)

  -- prio chips
  for _, c in ipairs(f.chips) do c:Hide() end
  local tiers
  do
    local ok, it = pcall(PEL.Prio.ItemFor, PEL.Prio, inc.itemId, item.category, {})
    tiers = ok and it and it.prio or nil
  end
  local labels = {}
  for _, tier in ipairs(tiers or {}) do
    for _, token in ipairs(tier) do
      labels[#labels + 1] = { text = (token:gsub(":", " ")):gsub("(%a)(%a*)", function(a, b) return a:upper() .. b:lower() end) .. " MS", kind = "green" }
    end
  end
  if #labels > 0 then
    labels[#labels + 1] = { text = "then All OS", kind = "gray" }
    f.prioLabel:ClearAllPoints()
    f.prioLabel:SetPoint("TOPLEFT", PAD, -(y + 3))
    f.prioLabel:Show()
    local x = PAD + 34
    local row = 0
    for i, l in ipairs(labels) do
      local c = f.chips[i] or S.chip(f, "", "gray")
      f.chips[i] = c
      c:Set(l.text, l.kind)
      if x + c:GetWidth() > W - PAD then x = PAD + 34 row = row + 1 end
      c:ClearAllPoints()
      c:SetPoint("TOPLEFT", x, -(y + row * 26))
      c:Show()
      x = x + c:GetWidth() + 8
    end
    y = y + (row + 1) * 26 + 10
  else
    f.prioLabel:Hide()
  end

  -- reserve card + grid (the grid is always shown, as in the mockup)
  if r.reserved then
    f.card:Show()
    place(f.card, 60)
    f.cardSub:SetText(r.weeks .. " week" .. (r.weeks == 1 and "" or "s") .. " \194\183 you are in prio")
    f.cardRange:SetText(range(r.ms[1], r.ms[2]))
  else
    f.card:Hide()
  end
  if not usable then
    f.cant:Show()
    place(f.cant, 52)
    f.cantTitle:SetText("Your class can't use this item")
  else
    f.cant:Hide()
  end
  f.gridTitle:Show(); f.gridYours:Show()
  f.gridTitle:ClearAllPoints()
  f.gridTitle:SetPoint("TOPLEFT", PAD, -y)
  f.gridYours:ClearAllPoints()
  f.gridYours:SetPoint("TOPRIGHT", -PAD, -y)
  f.gridYours:SetText(r.reserved and ("Yours: " .. r.weeks .. " week" .. (r.weeks == 1 and "" or "s")) or "No reserve")
  y = y + 20
  local cap = PEL.state.cfg.weekCap or 6
  local colW = math.floor((W - PAD * 2 - 16) / 3)
  for n = 1, 6 do
    local b = f.grid[n]
    local lo, hi = R.rollRange(n, PEL.state.cfg)
    local mine = r.reserved and ((math.min(r.weeks, cap) == n) or (n == 6 and r.weeks >= 6))
    b.mine = mine
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", PAD + ((n - 1) % 3) * (colW + 8), -(y + math.floor((n - 1) / 3) * 56))
    b.top:SetText(n == 6 and "6+ weeks" or (n .. " week" .. (n == 1 and "" or "s")) .. (mine and " \194\183 yours" or ""))
    b.bot:SetText(range(lo, hi))
    if mine then
      S.setColor(b.edge, C.gold) S.setColor(b.fillTex, C.gold)
      b.top:SetTextColor(0.10, 0.08, 0.02) b.bot:SetTextColor(0.10, 0.08, 0.02)
    else
      S.setColor(b.edge, C.cardEdge) S.setColor(b.fillTex, C.card)
      b.top:SetTextColor(0.435, 0.463, 0.518) b.bot:SetTextColor(0.435, 0.463, 0.518)
    end
    b:Show()
  end
  y = y + 112 + 10
  if r.reserved then
    f.gridNote:Show()
    f.gridNote:ClearAllPoints()
    f.gridNote:SetPoint("TOPLEFT", PAD, -y)
    y = y + 34
  else
    f.gridNote:Hide()
  end

  -- actions
  local half = math.floor((W - PAD * 2 - 10) / 2)
  f.MS:SetText("MS \194\183 " .. range(r.ms[1], r.ms[2]))
  f.OS:SetText("OS \194\183 " .. range(r.os[1], r.os[2]))
  f.TM:SetText("Transmog \194\183 " .. range(r.tm[1], r.tm[2]))
  f.PASS:SetText("Pass")
  local function at(b, col, rowN)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", PAD + col * (half + 10), -(y + rowN * 54))
  end
  at(f.MS, 0, 0); at(f.OS, 1, 0); at(f.TM, 0, 1); at(f.PASS, 1, 1)
  y = y + 108 + 10
  local off = inc.chosen ~= nil
  for _, k in ipairs({ "MS", "OS", "TM", "PASS" }) do
    if off or (not usable and k ~= "PASS") then f[k]:Disable() else f[k]:Enable() end
  end

  -- info
  local worn = Roll.wornLinks(item.equipLoc)
  local names = {}
  for _, l in ipairs(worn) do names[#names + 1] = itemName(l) end
  local rows = {
    { "You wear", #names > 0 and table.concat(names, ", ") or "Nothing in this slot" },
    { "Already won", lastWin(inc.itemId) or "Nobody yet" },
  }
  for i, row in ipairs(rows) do
    local I = f.info[i]
    I.l:ClearAllPoints(); I.l:SetPoint("TOPLEFT", PAD, -y)
    I.l:SetText(row[1])
    I.v:ClearAllPoints(); I.v:SetPoint("TOPRIGHT", -PAD, -y); I.v:SetWidth(240)
    I.v:SetText(row[2])
    y = y + 22
  end
  y = y + 6
  f.footer:ClearAllPoints()
  f.footer:SetPoint("TOPLEFT", PAD, -y)
  if not usable then f.footer:SetText("Your class cannot use this item. You can only pass.")
  elseif inc.chosen then f.footer:SetText("You chose " .. inc.chosen .. ".")
  else f.footer:SetText("Choose one. Passing happens automatically when time runs out.") end
  y = y + 20 + PAD
  f:SetHeight(y)
  f:Show()
end

PEL:On("ROLL_POPUP", function() Popup:Refresh() end)
PEL:On("ITEMINFO", function() if Roll.incoming then Popup:Refresh() end end)
