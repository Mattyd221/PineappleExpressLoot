-- The roll popup every raider sees when an officer or master looter starts a roll.
-- A wide, short strip: item, your reserve, then MS / OS / Transmog / Pass.
local _, PEL = ...
PEL = PEL or (_G.PEL_TEST or {})
-- This client may only have C_Item.GetItemInfo (the global was removed); look both up at call time.
local function GetItemInfo(...) local f = _G.GetItemInfo or (C_Item and C_Item.GetItemInfo) if f then return f(...) end end
local Roll = PEL.Roll
local R = PEL.Rules
local U = PEL.Util
local S = PEL.UI.style
local C = S.C

local Popup = {}
PEL.Popup = Popup

local W = 648
local PAD = 12
local STRIP_Y, STRIP_H = 30, 40
local ITEM_W, CARD_W, BTN_W = 222, 110, 64
local ROW_H, STAGE_H, MAX_ROWS = 18, 16, 12
local COLS = { num = 12, player = 30, choice = 182, roll = 338, wear = 420 }
local frame

local QUALITY = {
  [0] = { 0.62, 0.62, 0.62 }, [1] = { 1, 1, 1 }, [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 },
  [4] = { 0.718, 0.424, 0.941 }, [5] = { 1, 0.5, 0 },
}
local function qcolor(q) return QUALITY[q or -1] or C.text end
local function byte(v) return math.floor(v * 255 + 0.5) end
local function qhex(q) local c = qcolor(q) return string.format("|cff%02x%02x%02x", byte(c[1]), byte(c[2]), byte(c[3])) end

local function range(lo, hi) return lo .. "\226\128\147" .. hi end   -- en dash

local function classHex(name)
  local p = PEL.state.players[name]
  local key = p and p.class and p.class:upper()
  local c = key and RAID_CLASS_COLORS and RAID_CLASS_COLORS[key]
  if c then return string.format("|cff%02x%02x%02x", byte(c.r), byte(c.g), byte(c.b)) end
  return S.hex(C.text)
end

-- A compact strip (item, your reserve, the four choices) with the live roll
-- list underneath, ordered the way the loot is decided.
local function build()
  local f = CreateFrame("Frame", "PineappleLootRollPopup", UIParent)
  f:SetSize(W, 100)
  f:SetPoint("TOP", 0, -140)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:SetMovable(true)
  f:EnableMouse(true)
  f:SetClampedToScreen(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self) self:StartMoving() end)
  f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
  S.edged(f, C.bg, C.outer)
  S.outline(f, C.outer)
  if PEL.UI.applyScale then PEL.UI.applyScale(f, "popup") end
  if PEL.UI.scaleGrip then PEL.UI.scaleGrip(f, "popup") end

  -- header: leaf, "Loot roll", prio, time left
  f.mark = PEL.UI.leaf(f, 11, C.green)
  f.mark:SetPoint("TOPLEFT", PAD, -9)
  f.title = S.label(f, 11, C.muted)
  f.title:SetPoint("LEFT", f.mark, "RIGHT", 5, 0)
  f.title:SetText("Loot Roll")
  f.prio = S.label(f, 11, C.muted)
  f.prio:SetPoint("LEFT", f.title, "RIGHT", 12, 0)
  f.prio:SetWidth(440)
  f.prio:SetWordWrap(false)
  -- close: hides this roll's popup without passing (the next roll opens it again)
  f.close = CreateFrame("Button", nil, f)
  f.close:SetSize(22, 22)
  f.close:SetPoint("TOPRIGHT", -6, -3)
  f.close.x = S.label(f.close, 16, C.muted, "CENTER")
  f.close.x:SetAllPoints()
  f.close.x:SetText("x")
  f.close:SetScript("OnClick", function() Popup:Close() end)
  -- same hover as every other window's x: red square, white x
  f.close.hl = f.close:CreateTexture(nil, "BACKGROUND")
  f.close.hl:SetAllPoints()
  S.setColor(f.close.hl, { 0.62, 0.16, 0.13, 1 })
  f.close.hl:Hide()
  f.close:SetScript("OnEnter", function(self) self.hl:Show() self.x:SetTextColor(1, 1, 1) end)
  f.close:SetScript("OnLeave", function(self) self.hl:Hide() self.x:SetTextColor(C.muted[1], C.muted[2], C.muted[3]) end)
  f.timer = S.label(f, 11, C.gold, "RIGHT")
  f.timer:SetPoint("TOPRIGHT", -34, -9)

  f.barBg = f:CreateTexture(nil, "ARTWORK")
  f.barBg:SetPoint("BOTTOMLEFT", 1, 1)
  f.barBg:SetPoint("BOTTOMRIGHT", -1, 1)
  f.barBg:SetHeight(3)
  S.setColor(f.barBg, { 0.09, 0.15, 0.115, 1 })
  f.bar = f:CreateTexture(nil, "OVERLAY")
  f.bar:SetPoint("BOTTOMLEFT", 1, 1)
  f.bar:SetHeight(3)
  -- green, so the countdown never reads as part of the gold border
  S.setColor(f.bar, C.green)

  -- item
  f.itemRow = CreateFrame("Button", nil, f)
  f.itemRow:SetSize(ITEM_W, STRIP_H)
  f.itemRow:SetPoint("TOPLEFT", PAD, -STRIP_Y)
  f.iconBorder = f.itemRow:CreateTexture(nil, "BACKGROUND")
  f.iconBorder:SetSize(STRIP_H, STRIP_H)
  f.iconBorder:SetPoint("LEFT")
  f.iconBg = f.itemRow:CreateTexture(nil, "BORDER")
  f.iconBg:SetSize(STRIP_H - 4, STRIP_H - 4)
  f.iconBg:SetPoint("CENTER", f.iconBorder)
  S.setColor(f.iconBg, { 0.098, 0.102, 0.098, 1 })
  f.icon = f.itemRow:CreateTexture(nil, "ARTWORK")
  f.icon:SetSize(STRIP_H - 8, STRIP_H - 8)
  f.icon:SetPoint("CENTER", f.iconBorder)
  if f.icon.SetTexCoord then f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
  f.name = S.label(f.itemRow, 13, C.text)
  f.name:SetPoint("TOPLEFT", f.iconBorder, "TOPRIGHT", 9, -3)
  f.name:SetPoint("RIGHT")
  f.name:SetWordWrap(false)
  f.sub = S.label(f.itemRow, 11, C.muted)
  f.sub:SetPoint("TOPLEFT", f.name, "BOTTOMLEFT", 0, -4)
  f.sub:SetPoint("RIGHT")
  f.sub:SetWordWrap(false)
  f.itemRow:SetScript("OnEnter", function(self)
    if f.link and GameTooltip then
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
      GameTooltip:SetHyperlink(f.link)
      GameTooltip:Show()
    end
  end)
  f.itemRow:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  f.itemRow:SetScript("OnClick", function()
    if f.link and IsShiftKeyDown and IsShiftKeyDown() and ChatEdit_InsertLink then ChatEdit_InsertLink(f.link) end
  end)

  -- can't use (takes the reserve button's place)
  f.cant = S.box(f, { 0.12, 0.07, 0.075, 1 }, C.redEdge)
  f.cant:SetSize(CARD_W, STRIP_H)
  f.cant.top = S.label(f.cant, 12, C.red)
  S.setFont(f.cant.top, 12, true)
  f.cant.top:SetPoint("CENTER", 0, 7)
  f.cant.top:SetText("Can't Use")
  f.cant.val = S.label(f.cant, 10, C.muted)
  f.cant.val:SetPoint("CENTER", 0, -8)
  f.cant.val:SetText("Pass Only")

  -- Reserve (only for a player who reserved it), the buttons from Settings > Roll
  -- (made when first needed), Pass
  -- Every choice is the same kind of button (Dec 22): same size, fonts, hover,
  -- press and chosen look. States, painted in one place:
  --   main     gold fill (Reserve if you have one, else MS) until you choose
  --   chosen   gold edge, gold name and range on a dark gold fill: what you picked
  --   off      can't pick it now: dim name and range, no hover
  --   normal   dark, lighter on hover, darker while pressed
  f.act = function(kind, text)
    if f.choiceBtns[kind] then return f.choiceBtns[kind] end
    local b = CreateFrame("Button", nil, f)
    b:SetSize(BTN_W, STRIP_H)
    b.edge, b.fillTex = S.edged(b, C.btn, C.edge)
    b.text = S.label(b, 12, C.text, "CENTER")
    S.setFont(b.text, 12, true)
    b.text:SetPoint("CENTER", 0, 7)
    b.sub = S.label(b, 10, C.muted, "CENTER")
    S.setFont(b.sub, 10, false)
    b.sub:SetPoint("CENTER", 0, -8)
    b.kind = kind
    function b:Paint()
      local fill, edge, tc, sc = C.btn, C.edge, C.text, C.muted
      if self.state == "main" then
        fill, edge, tc, sc = C.gold, C.gold, C.onGold, C.onGold
        if self.hover then fill = { 0.94, 0.80, 0.36 } end
        if self.down then fill = { 0.72, 0.60, 0.24 } end
      elseif self.state == "chosen" then
        fill, edge, tc, sc = { 0.16, 0.14, 0.08, 1 }, C.gold, C.gold, C.gold
      elseif self.state == "off" then
        tc, sc = { 0.38, 0.45, 0.41 }, { 0.30, 0.35, 0.32 }
      else
        if self.hover then fill = C.btnHi end
        if self.down then fill = { 0.07, 0.075, 0.07, 1 } end
      end
      S.setColor(self.fillTex, fill)
      S.setColor(self.edge, edge)
      self.text:SetTextColor(tc[1], tc[2], tc[3])
      self.sub:SetTextColor(sc[1], sc[2], sc[3])
      self.text:SetText(self.label or "")
      -- a button with no range underneath (Pass) centres its name
      local hasSub = (self.sub:GetText() or "") ~= ""
      self.text:ClearAllPoints() self.text:SetPoint("CENTER", 0, hasSub and 7 or 0)
    end
    function b:SetState(st)
      self.state = st
      if st == "off" or st == "chosen" then self.hover, self.down = false, false end
      self:Paint()
    end
    local function live(self) return self.state == "normal" or self.state == "main" end
    b:SetScript("OnEnter", function(self) if live(self) then self.hover = true self:Paint() end end)
    b:SetScript("OnLeave", function(self) self.hover, self.down = false, false self:Paint() end)
    b:SetScript("OnMouseDown", function(self) if live(self) then self.down = true self:Paint() end end)
    b:SetScript("OnMouseUp", function(self) self.down = false self:Paint() end)
    b:SetScript("OnClick", function(self) if live(self) then Popup:Pick(kind) end end)
    b.label = text
    b.state = "normal"
    b:Paint()
    f[kind] = b
    f.choiceBtns[kind] = b
    return b
  end
  f.choiceBtns = {}
  f.act("RES", "Reserve")
  f.act("PASS", "Pass")

  -- live roll list
  local ly = STRIP_Y + STRIP_H + 10
  f.rule = f:CreateTexture(nil, "ARTWORK")
  f.rule:SetPoint("TOPLEFT", 1, -ly)
  f.rule:SetPoint("TOPRIGHT", -1, -ly)
  f.rule:SetHeight(1)
  S.setColor(f.rule, C.line)
  f.listTitle = S.label(f, 10, C.muted)
  f.listTitle:SetPoint("TOPLEFT", PAD, -(ly + 8))
  f.listTitle:SetText("ROLLS")
  f.listCount = S.label(f, 10, C.muted, "RIGHT")
  f.listCount:SetPoint("TOPRIGHT", -PAD, -(ly + 8))
  f.headY = ly + 24
  f.heads = {}
  for _, h in ipairs({ { "#", COLS.num }, { "Player", COLS.player }, { "Choice", COLS.choice }, { "Roll", COLS.roll, "RIGHT", 70 }, { "Wearing", COLS.wear } }) do
    local l = S.label(f, 10, C.muted, h[3])
    if h[3] then l:SetWidth(h[4]) end
    l:SetPoint("TOPLEFT", h[2], -f.headY)
    l:SetText(h[1])
    f.heads[#f.heads + 1] = l
  end
  f.rows = {}
  f.footer = S.label(f, 10, C.muted)
  f.footer:SetWidth(W - PAD * 2)
  f.footer:SetWordWrap(false)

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
    self.bar:SetWidth(math.max(1, (W - 2) * math.max(0, math.min(1, left / inc.seconds))))
  end)
  -- however it closes (x or Escape), it stays closed until the next roll
  -- (set after the first Hide, which would otherwise count as a close)
  f:Hide()
  f:SetScript("OnHide", function() if Roll.incoming then Roll.incoming.hidden = true end end)
  if UISpecialFrames then table.insert(UISpecialFrames, "PineappleLootRollPopup") end
  return f
end

-- One reusable line of the roll list.
local function rowAt(f, i)
  local r = f.rows[i]
  if r then return r end
  r = CreateFrame("Frame", nil, f)
  r:SetSize(W - 2, ROW_H)
  r.bg = r:CreateTexture(nil, "BACKGROUND")
  r.bg:SetAllPoints()
  r.mark = r:CreateTexture(nil, "ARTWORK")
  r.mark:SetPoint("TOPLEFT") r.mark:SetPoint("BOTTOMLEFT") r.mark:SetWidth(2)
  -- underline under a group heading (hidden on player rows)
  r.under = r:CreateTexture(nil, "ARTWORK")
  r.under:SetPoint("BOTTOMLEFT", COLS.num - 1, 1) r.under:SetPoint("BOTTOMRIGHT", -PAD, 1) r.under:SetHeight(1)
  S.setColor(r.under, { 0.66, 0.58, 0.33, 0.45 })
  r.under:Hide()
  r.count = S.label(r, 10, C.muted, "RIGHT")
  r.count:SetPoint("RIGHT", -PAD, 1)
  r.num = S.label(r, 11, C.muted)
  r.num:SetPoint("LEFT", COLS.num - 1, 0)
  r.player = S.label(r, 12, C.text)
  r.player:SetPoint("LEFT", COLS.player - 1, 0) r.player:SetWidth(COLS.choice - COLS.player - 6) r.player:SetWordWrap(false)
  r.choice = S.label(r, 11, C.text)
  r.choice:SetPoint("LEFT", COLS.choice - 1, 0) r.choice:SetWidth(COLS.roll - COLS.choice - 6) r.choice:SetWordWrap(false)
  r.roll = S.label(r, 12, C.text, "RIGHT")
  r.roll:SetPoint("LEFT", COLS.roll - 1, 0) r.roll:SetWidth(70)
  r.wear = S.label(r, 11, C.muted)
  r.wear:SetPoint("LEFT", COLS.wear - 1, 0) r.wear:SetWidth(W - COLS.wear - PAD) r.wear:SetWordWrap(false)
  -- hovering what they wear shows its tooltip (a second ring or trinket beside it)
  r.wearHit = CreateFrame("Frame", nil, r)
  r.wearHit:SetPoint("TOPLEFT", COLS.wear - 1, 0)
  r.wearHit:SetPoint("BOTTOMRIGHT", -PAD, 0)
  r.wearHit:EnableMouse(true)
  r.wearHit:SetScript("OnEnter", function(self)
    local ids = self.ids
    if not ids or not ids[1] or not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
    if pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. ids[1]) then GameTooltip:Show() end
    local second = ids[2] and _G.ShoppingTooltip1
    if second then
      second:SetOwner(GameTooltip, "ANCHOR_NONE")
      second:ClearAllPoints()
      second:SetPoint("TOPLEFT", GameTooltip, "TOPRIGHT", 4, 0)
      if pcall(second.SetHyperlink, second, "item:" .. ids[2]) then second:Show() end
    end
  end)
  r.wearHit:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
    if _G.ShoppingTooltip1 then _G.ShoppingTooltip1:Hide() end
  end)
  f.rows[i] = r
  return r
end

-- What a player wears where this item goes: their own gear for you, shared gear
-- (from players running the addon) for everyone else.
local function wearing(name, equipLoc)
  local inv = Roll.EQUIP_TO_INV and Roll.EQUIP_TO_INV[equipLoc or ""]
  if not inv then return S.hex(C.muted) .. "\226\128\148|r" end
  local ids = {}
  if U.samePlayer(name, UnitName and UnitName("player") or "") then
    for _, slot in ipairs({ inv, (inv == 11 or inv == 13) and inv + 1 or nil }) do
      local id = GetInventoryItemID and GetInventoryItemID("player", slot)
      if not id and GetInventoryItemLink then
        local l = GetInventoryItemLink("player", slot)
        id = l and tonumber(l:match("item:(%d+)"))
      end
      if id then ids[#ids + 1] = id end
    end
  else
    local g = PEL.Gear and PEL.Gear.get(name)
    if not g then return S.hex(C.muted) .. "Gear unknown (no addon)|r" end
    for _, slot in ipairs({ inv, (inv == 11 or inv == 13) and inv + 1 or nil }) do
      local id = g.slots[slot]
      if id and id ~= 0 then ids[#ids + 1] = id end
    end
  end
  if #ids == 0 then return S.hex(C.muted) .. "Nothing in this slot|r" end
  local parts = {}
  for _, id in ipairs(ids) do
    local n, _, q
    if GetItemInfo then n, _, q = GetItemInfo(id) end
    if not n then local info = Roll.info(id) n, q = info.name, info.quality end
    parts[#parts + 1] = qhex(q) .. (n or ("item " .. id)) .. "|r"
  end
  return table.concat(parts, ", "), ids
end
Popup.wearing = wearing

local stageName = function(label) return Roll.stageName(label) end
Popup.stageName = stageName

-- Wider when the buttons need more room than 648 px.
function Popup.setWidth(w)
  if not frame or w == W then return end
  W = w
  frame:SetWidth(W)
  frame.footer:SetWidth(W - PAD * 2)
end

local function choiceText(e, kind, itemId)
  local out
  if (e.label and e.label:find("^Reserve")) or kind == "RES" then
    local wk = math.max(PEL.Rules.weeksFor(PEL.state, e.name, itemId), 1)
    out = S.hex(C.gold) .. "Reserve \194\183 " .. wk .. " wk" .. (wk == 1 and "" or "s") .. "|r"
  else
    -- colour by what the button counts as; text is its name from Settings > Roll
    local counts = R.countsOf(PEL.state.cfg, kind)
    local text = Roll.choiceLabel(R.button(PEL.state.cfg, kind) and kind or "MS")
    if counts == "OS" then out = "|cff9cc3e6" .. text .. "|r"
    elseif counts == "TM" then out = "|cffc79be6" .. text .. "|r"
    else out = S.hex(C.green) .. text .. "|r" end
  end
  for _, n in ipairs(e.notes or {}) do
    if n:find("^%+1") then out = out .. "  " .. S.hex(C.red) .. n .. "|r" end
  end
  return out
end

local function lastWin(itemId)
  for i = #PEL.state.log, 1, -1 do
    local e = PEL.state.log[i]
    if e.type == "win" and not e.void and e.item == itemId then
      return e.name .. (e.kind and (" (" .. e.kind .. ")") or "")
    end
  end
end

function Popup.getFrame() return frame end

function Popup:Close()
  if Roll.incoming then Roll.incoming.hidden = true end
  if frame then frame:Hide() end
end

-- A click on Reserve, MS, OS, Transmog or Pass. The window then goes away, even
-- though others are still rolling (Settings > General > Close after roll).
function Popup:Pick(kind)
  local inc = Roll.incoming
  Roll:Choose(kind)
  if inc and inc.chosen == kind and (not PEL.MyRolls or PEL.MyRolls.get("closeAfterRoll")) then Popup:Close() end
end

-- /pxl popup: the current roll's window again, to watch the rolls or to pass.
function Popup:Reopen()
  local inc = Roll.incoming
  local left = inc and inc.seconds - ((GetTime and GetTime() or time()) - inc.startedAt) or 0
  if left <= 0 then PEL:Print("No roll is going on.") return false end
  inc.hidden, inc.forced = nil, true     -- asked for: stays open, usable or not
  Popup:Refresh()
  return true
end

function Popup:Refresh()
  local inc = Roll.incoming
  if not inc or inc.hidden then if frame then frame:Hide() end return end
  frame = frame or build()
  local f = frame
  local item = Roll.info((Roll.links and Roll.links[inc.itemId]) or inc.itemId)
  f.link = item.link or ("item:" .. inc.itemId)

  -- item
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
  -- what you wear there, on the header line, so you can compare before choosing
  local wornText = ""
  if item.equipLoc and item.equipLoc ~= "" and Roll.EQUIP_TO_INV[item.equipLoc] then
    wornText = S.hex(C.muted) .. "You wear|r  " .. wearing(PEL:Me() or (UnitName and UnitName("player")) or "", item.equipLoc)
  end

  -- prio on the header line
  local tiers
  do
    local ok, it = pcall(PEL.Prio.ItemFor, PEL.Prio, inc.itemId, item.category, {})
    tiers = ok and it and it.prio or nil
  end
  local labels = {}
  for _, tier in ipairs(tiers or {}) do
    for _, token in ipairs(tier) do
      labels[#labels + 1] = ((token:gsub(":", " ")):gsub("(%a)(%a*)", function(a, b) return a:upper() .. b:lower() end)) .. " MS"
    end
  end
  local prioText = #labels > 0 and (S.hex(C.gold) .. "Prio|r  " .. table.concat(labels, ", ") .. ", then all OS") or ""
  f.prio:SetText(wornText .. ((wornText ~= "" and prioText ~= "") and "   " or "") .. prioText)

  -- buttons: Reserve shows only when you reserved this item, then MS / OS / TMog / Pass
  local r = Roll.myRanges(inc.itemId)
  -- (not "UnitClass and UnitClass(...)": an and-expression keeps only the first value)
  local class
  if UnitClass then class = select(2, UnitClass("player")) end
  local usable = Roll.canUse(class, item.itemType, item.subType)
    and not (PEL.MyRolls and PEL.MyRolls.classLocked(inc.itemId))
  local x = PAD + ITEM_W + 8
  f.cant:Hide() f.RES:Hide()
  -- what to show, left to right: Reserve (if reserved), the buttons from
  -- Settings > Roll in rank order, then Pass. Name on top, range underneath.
  local order = {}
  if usable and r.reserved then
    f.RES.label = "Reserve"
    f.RES.sub:SetText(range(r.res[1], r.res[2]) .. "  \194\183  " .. r.weeks .. " wk" .. (r.weeks == 1 and "" or "s"))
    order[#order + 1] = f.RES
  end
  for _, def in ipairs(R.buttons(PEL.state.cfg)) do
    local b = f.act(def.id, def.label)
    b.label = def.label
    b.sub:SetText(range(R.rangeOf(def)))
    order[#order + 1] = b
  end
  f.PASS.label = "Pass"
  f.PASS.sub:SetText("")
  order[#order + 1] = f.PASS
  -- one width for every button: the widest name or range, at least BTN_W
  local bw = BTN_W
  for _, b in ipairs(order) do
    b.text:SetText(b.label)
    local tw = math.max(tonumber(b.text:GetStringWidth()) or 0, tonumber(b.sub:GetStringWidth()) or 0)
    bw = math.max(bw, math.floor(tw + 26))
  end
  if not usable then
    f.cant:ClearAllPoints() f.cant:SetPoint("TOPLEFT", x, -STRIP_Y) f.cant:Show()
    x = x + CARD_W + 6
  end
  local shown = {}
  for _, b in ipairs(order) do
    b:SetWidth(bw)
    b:ClearAllPoints() b:SetPoint("TOPLEFT", x, -STRIP_Y) b:Show()
    shown[b] = true
    x = x + bw + 6
  end
  for _, b in pairs(f.choiceBtns) do if not shown[b] then b:Hide() end end
  -- wider when the buttons need it
  Popup.setWidth(math.max(648, x - 6 + PAD))
  -- The main action is gold until you choose: Reserve when you have one,
  -- otherwise MS. Once you pick, that button shows a tick and the rest go
  -- dim except Pass (and, after passing, the choice you rolled with).
  local main = (r.reserved and usable) and "RES" or "MS"
  for _, b in ipairs(order) do
    local k = b.kind
    local ok = (usable or k == "PASS") and Roll.canSwitch(k, inc)
    if inc.chosen == k then b:SetState("chosen")
    elseif not ok then b:SetState("off")
    elseif k == main and not inc.chosen then b:SetState("main")
    else b:SetState("normal") end
  end

  Popup:RefreshList()
  f:Show()
end

-- The live list: every roll so far, in the order the loot would go.
function Popup:RefreshList()
  local f, inc = frame, Roll.incoming
  if not f or not inc then return end
  -- Settings > General > Show everyone's rolls: off leaves only the buttons
  local list = not PEL.MyRolls or PEL.MyRolls.get("showRolls")
  for _, w in ipairs({ f.rule, f.listTitle, f.listCount, f.footer }) do w:SetShown(list) end
  for _, h in ipairs(f.heads) do h:SetShown(list) end
  if not list then
    for _, r in ipairs(f.rows) do r:Hide() end
    f:SetHeight(STRIP_Y + STRIP_H + PAD + 2)
    Popup.paintTime(f, inc)
    return
  end
  local view = Roll:View()
  local item = Roll.info((Roll.links and Roll.links[inc.itemId]) or inc.itemId)
  local ranking = Roll:Ranking(view) or {}
  local me = PEL:Me()
  local lines, rolled, n = {}, 0, 0
  for _, stage in ipairs(ranking) do
    if #stage.entries > 0 then
      lines[#lines + 1] = { stage = stage.label, count = #stage.entries }
      for _, e in ipairs(stage.entries) do
        n = n + 1
        if e.roll then rolled = rolled + 1 end
        lines[#lines + 1] = { e = e, n = n }
      end
    end
  end
  -- leader: best valid roll in the first stage with one
  local leader
  for _, stage in ipairs(ranking) do
    for _, e in ipairs(stage.entries) do if e.roll and e.valid then leader = e.name break end end
    if leader then break end
  end

  local y = f.headY + 16
  local shown, hidden = 0, 0
  for _, r in ipairs(f.rows) do r:Hide() end
  local idx = 0
  for _, line in ipairs(lines) do
    if shown >= MAX_ROWS then hidden = hidden + (line.e and 1 or 0)
    else
      idx = idx + 1
      local row = rowAt(f, idx)
      row:SetWidth(W - 2) row.wear:SetWidth(W - COLS.wear - PAD)
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", 1, -y)
      if line.stage then
        -- group heading: gap above (not the first), gold name, count, underline
        if idx > 1 then
          y = y + 6
          row:ClearAllPoints() row:SetPoint("TOPLEFT", 1, -y)
        end
        row:SetHeight(STAGE_H + 2)
        S.setColor(row.bg, { 0, 0, 0, 0 }) S.setColor(row.mark, { 0, 0, 0, 0 })
        row.num:SetText("") row.choice:SetText("") row.roll:SetText("") row.wear:SetText("")
        row.wearHit.ids = nil
        row.player:SetText(S.hex(C.gold) .. string.upper(stageName(line.stage)) .. "|r")
        row.player:SetPoint("LEFT", COLS.num - 1, 1)
        row.count:SetText(line.count .. (line.count == 1 and " player" or " players"))
        row.under:Show()
        y = y + STAGE_H + 4
      else
        local e = line.e
        row:SetHeight(ROW_H)
        row.under:Hide() row.count:SetText("")
        row.player:SetPoint("LEFT", COLS.player - 1, 0)
        local lead, mine = e.name == leader, U.samePlayer(e.name, me or "")
        S.setColor(row.bg, lead and C.goldBg or (mine and { 0.07, 0.10, 0.08, 1 }) or { 0, 0, 0, 0 })
        S.setColor(row.mark, lead and C.gold or { 0, 0, 0, 0 })
        row.num:SetText(line.n)
        row.player:SetText(classHex(e.name) .. e.name .. "|r" .. (mine and (S.hex(C.muted) .. "  you|r") or ""))
        row.choice:SetText(choiceText(e, view.interest[e.name] or "MS", inc.itemId))
        if e.roll then
          local vc = (lead and S.hex(C.gold)) or (e.valid and S.hex(C.text)) or S.hex(C.red)
          row.roll:SetText(vc .. e.roll .. "|r " .. S.hex(C.muted) .. range(e.min, e.max) .. "|r")
        else
          row.roll:SetText(S.hex(C.muted) .. "rolling...|r")
        end
        local wtext, wids = wearing(e.name, item.equipLoc)
        row.wear:SetText(wtext)
        row.wearHit.ids = wids
        y = y + ROW_H
      end
      row:Show()
      shown = shown + 1
    end
  end
  if n == 0 then
    local row = rowAt(f, 1)
    row:ClearAllPoints() row:SetPoint("TOPLEFT", 1, -y) row:SetHeight(ROW_H)
    S.setColor(row.bg, { 0, 0, 0, 0 }) S.setColor(row.mark, { 0, 0, 0, 0 })
    row.num:SetText("") row.choice:SetText("") row.roll:SetText("") row.wear:SetText("")
    row.wearHit.ids = nil
    row.under:Hide() row.count:SetText("")
    row.player:SetPoint("LEFT", COLS.player - 1, 0)
    row.player:SetText(S.hex(C.muted) .. "No rolls yet.|r")
    row:Show()
    y = y + ROW_H
  end

  -- passed and not answered
  local passed, answered = {}, {}
  for name, k in pairs(view.interest) do
    answered[U.fullKey(name)] = true
    if k == "PASS" then passed[#passed + 1] = name end
  end
  for name in pairs(view.rolls) do answered[U.fullKey(name)] = true end
  local waiting = {}
  for _, name in ipairs(Roll.group()) do
    if not answered[U.fullKey(name)] then waiting[#waiting + 1] = name end
  end
  table.sort(passed) table.sort(waiting)
  f.listCount:SetText(rolled .. " rolled \194\183 " .. #passed .. " passed \194\183 " .. #waiting .. " not answered")
  local foot = {}
  if hidden > 0 then foot[#foot + 1] = "+" .. hidden .. " more" end
  if #passed > 0 then foot[#foot + 1] = "Passed: " .. S.hex(C.text) .. table.concat(passed, ", ") .. "|r" end
  -- rolled anyway, but their class can't use it: not ranked
  local cant = {}
  for _, sk in ipairs(Roll:Skipped(view)) do if sk.why == "Can't use" then cant[#cant + 1] = sk.name end end
  if #cant > 0 then foot[#foot + 1] = "Can't use: " .. S.hex(C.text) .. table.concat(cant, ", ") .. "|r" end
  if #waiting > 0 then foot[#foot + 1] = "Not answered: " .. S.hex(C.text) .. table.concat(waiting, ", ") .. "|r" end
  foot[#foot + 1] = "Last won: " .. S.hex(C.text) .. (lastWin(inc.itemId) or "nobody") .. "|r"
  f.footer:ClearAllPoints()
  f.footer:SetPoint("TOPLEFT", PAD, -(y + 6))
  f.footer:SetText(table.concat(foot, "  \194\183  "))
  f:SetHeight(y + 6 + 14 + 10)

  Popup.paintTime(f, inc)
end

-- time left right away, before the first frame update
function Popup.paintTime(f, inc)
  local left = math.max(0, inc.seconds - ((GetTime and GetTime() or time()) - inc.startedAt))
  f.timer:SetText(string.format("%d:%02d left", math.floor(math.ceil(left) / 60), math.ceil(left) % 60))
  f.bar:SetWidth(math.max(1, (W - 2) * math.max(0, math.min(1, left / inc.seconds))))
end

PEL:On("ROLL_POPUP", function() Popup:Refresh() end)
PEL:On("ROLL_LIST", function() if frame and frame:IsShown() then Popup:RefreshList() end end)
PEL:On("GEAR", function() if frame and frame:IsShown() then Popup:RefreshList() end end)
PEL:On("ITEMINFO", function() if Roll.incoming then Popup:Refresh() end end)
