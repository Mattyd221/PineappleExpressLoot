-- Minimal WoW-UI simulator: real anchor layout, dumps absolute rects for HTML rendering.
local M = dofile("metrics.lua")
local sim = {}
local all = {}
local SW, SH = 1600, 900

local function measure(text, size, bold)
  local t = M[bold and "bold" or "reg"]
  local w = 0
  for i = 1, #text do w = w + (t[text:byte(i)] or 0.55) end
  return w * size
end
-- strip WoW escapes for measuring
local function plain(s)
  s = tostring(s or "")
  s = s:gsub("||", "\1")
  s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|H.-|h", ""):gsub("|h", ""):gsub("|n", "\n")
  return (s:gsub("\1", "|"))
end
sim.plain = plain

local O = {}
-- nothing has keyboard focus in a render (the generic stub would answer "yes")
function O.HasFocus() return false end
O.__index = function(t, k)
  local v = rawget(O, k)
  if v ~= nil then return v end
  if type(k) == "string" and k:match("^[A-Z]") then return function(self, ...) return self end end
  return nil
end

local function new(kind, parent, extra)
  local o = setmetatable({ kind = kind, parent = parent, points = {}, shown = true, kids = {}, regions = {}, scripts = {}, level = 0 }, O)
  if extra then for k, v in pairs(extra) do o[k] = v end end
  all[#all + 1] = o
  return o
end

local UIParent = new("frame", nil, { root = true, fx = 0, fy = 0, fw = SW, fh = SH, w = SW, h = SH, name = "UIParent" })
sim.UIParent = UIParent

function O:SetPoint(p, rel, rp, x, y)
  if type(rel) == "number" then x, y, rel, rp = rel, rp, nil, nil
  elseif type(rel) == "string" then x, y, rp, rel = rp, x, rel, nil end
  if type(rp) == "number" then x, y, rp = rp, x, nil end
  self.points[#self.points + 1] = { p = p, rel = rel, rp = rp or p, x = x or 0, y = y or 0 }
end
function O:ClearAllPoints() self.points = {} end
function O:SetAllPoints(rel)
  self.points = { { p = "TOPLEFT", rel = rel, rp = "TOPLEFT", x = 0, y = 0 }, { p = "BOTTOMRIGHT", rel = rel, rp = "BOTTOMRIGHT", x = 0, y = 0 } }
end
function O:SetSize(w, h) self.w, self.h = w, h end
function O:SetWidth(w) self.w = w end
function O:SetHeight(h) self.h = h end
function O:GetWidth() return (self:rect()).w end
function O:GetHeight() return (self:rect()).h end
function O:Show() self.shown = true end
function O:Hide() self.shown = false end
function O:SetShown(b) self.shown = b and true or false end
function O:IsShown() return self.shown end
function O:IsVisible() return self.shown end
function O:SetScript(n, f) self.scripts[n] = f end
function O:GetScript(n) return self.scripts[n] end
function O:HookScript(n, f) self.scripts[n] = f end
function O:SetParent(p) self.parent = p end
function O:GetParent() return self.parent end
function O:SetFrameLevel(l) self.level = l end
function O:SetFrameStrata(s) self.strata = s end
function O:SetText(t) self.text = t == nil and "" or tostring(t) end
function O:GetText() return self.text or "" end
function O:SetTextColor(r, g, b, a) self.color = { r, g, b, a or 1 } end
function O:SetColorTexture(r, g, b, a) self.color = { r, g, b, a or 1 } end
function O:SetVertexColor(r, g, b, a) self.color = { r, g, b, a or 1 } end
function O:SetTexture(a, b, c, d)
  if type(a) == "number" then self.color = { a, b, c, d or 1 } else self.icon = a end
end
function O:SetFont(path, size) self.size = size self.bold = tostring(path):find("Bold") ~= nil return true end
function O:SetJustifyH(j) self.jh = j end
function O:SetJustifyV(j) self.jv = j end
function O:SetWordWrap(b) self.wrap = b end
function O:SetChecked(b) self.checked = b and true or false end
function O:GetChecked() return self.checked end
function O:SetNumeric() end
function O:SetScrollChild(c) self.scrollChild = c end
function O:GetVerticalScroll() return 0 end
function O:GetVerticalScrollRange() return 0 end
function O:GetStringWidth()
  local t = plain(self.text)
  local w = 0
  for line in (t .. "\n"):gmatch("(.-)\n") do w = math.max(w, measure(line, self.size or 12, self.bold)) end
  return w
end
function O:GetStringHeight() return (self.size or 12) * 1.3 end
function O:Enable() self.disabled = false end
function O:Disable() self.disabled = true end
function O:IsEnabled() return not self.disabled end
function O:CreateTexture(name, layer)
  local t = new("texture", self, { layer = layer or "ARTWORK" })
  self.regions[#self.regions + 1] = t
  return t
end
function O:CreateFontString(name, layer)
  local t = new("fs", self, { layer = layer or "OVERLAY", size = 12, color = { 1, 0.82, 0, 1 }, text = "" })
  self.regions[#self.regions + 1] = t
  return t
end
function O:GetPoint() return "CENTER", UIParent, "CENTER", 0, 0 end

local ANCH = {
  TOPLEFT = { 0, 0 }, TOP = { 0.5, 0 }, TOPRIGHT = { 1, 0 }, LEFT = { 0, 0.5 }, CENTER = { 0.5, 0.5 },
  RIGHT = { 1, 0.5 }, BOTTOMLEFT = { 0, 1 }, BOTTOM = { 0.5, 1 }, BOTTOMRIGHT = { 1, 1 },
}

local function wrapLines(text, size, bold, width)
  local out = {}
  for para in (text .. "\n"):gmatch("(.-)\n") do
    local line = ""
    for word in para:gmatch("%S+") do
      local try = line == "" and word or (line .. " " .. word)
      if line ~= "" and measure(try, size, bold) > width then out[#out + 1] = line line = word else line = try end
    end
    out[#out + 1] = line
  end
  return out
end

function O:rect()
  if self.cache then return self.cache end
  if self.root then self.cache = { x = 0, y = 0, w = self.w, h = self.h } return self.cache end
  local w, h = self.w, self.h
  local pts = self.points
  local hs, vs = {}, {}
  local parentRect = self.parent and self.parent:rect() or { x = 0, y = 0, w = SW, h = SH }
  local function anchorPos(p)
    local rel = p.rel or self.parent or UIParent
    local r = rel:rect()
    local a = ANCH[p.rp] or ANCH.CENTER
    return r.x + r.w * a[1] + p.x, r.y + r.h * a[2] - p.y
  end
  local left, right, top, bottom
  for _, p in ipairs(pts) do
    local ax, ay = anchorPos(p)
    local a = ANCH[p.p] or ANCH.CENTER
    hs[#hs + 1] = { a[1], ax } vs[#vs + 1] = { a[2], ay }
  end
  -- width / height from two-sided anchors
  local function span(list, size)
    local lo, hi, mid
    for _, e in ipairs(list) do
      if e[1] == 0 then lo = e[2] elseif e[1] == 1 then hi = e[2] else mid = e[2] end
    end
    if lo and hi then return lo, hi - lo end
    return lo, size, hi, mid
  end
  local x, y
  local lo, sw, hi, mid = span(hs, w)
  if lo and sw and hi == nil and not (#hs > 1 and false) then
    -- one-sided from left, or two sided
  end
  local lo1, w1 = nil, nil
  do
    local L, R, Mx
    for _, e in ipairs(hs) do if e[1] == 0 then L = e[2] elseif e[1] == 1 then R = e[2] else Mx = e[2] end end
    if L and R then x, w = L, R - L
    else
      if self.kind == "fs" and not w then
        local tw = self:GetStringWidth()
        w = tw
      end
      w = w or 0
      if L then x = L elseif R then x = R - w elseif Mx then x = Mx - w / 2 else x = parentRect.x end
    end
  end
  do
    local T, B, Mx
    for _, e in ipairs(vs) do if e[1] == 0 then T = e[2] elseif e[1] == 1 then B = e[2] else Mx = e[2] end end
    if T and B then y, h = T, B - T
    else
      if self.kind == "fs" and not h then
        local lines = 1
        local t = plain(self.text)
        if self.wrap ~= false and self.w then lines = #wrapLines(t, self.size or 12, self.bold, w)
        else lines = select(2, t:gsub("\n", "")) + 1 end
        h = lines * (self.size or 12) * 1.3
      end
      h = h or 0
      if T then y = T elseif B then y = B - h elseif Mx then y = Mx - h / 2 else y = parentRect.y end
    end
  end
  self.cache = { x = x, y = y, w = w, h = h }
  return self.cache
end

local LAYER = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4, HIGHLIGHT = 5 }
local STRATA = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }

local function visible(o)
  while o do if not o.shown then return false end o = o.parent end
  return true
end

local out
local function emit(o, clip)
  local r = o:rect()
  local e = { k = o.kind, x = r.x, y = r.y, w = r.w, h = r.h, clip = clip }
  if o.kind == "texture" then e.c = o.color e.icon = o.icon
  elseif o.kind == "fs" then
    e.text = plain(o.text) e.raw = o.text e.size = o.size e.c = o.color e.jh = o.jh or "CENTER" e.jv = o.jv or "MIDDLE"
    e.bold = o.bold e.wrap = (o.wrap ~= false) and o.w ~= nil
  end
  out[#out + 1] = e
end
local function walk(f, clip)
  if not f.shown then return end
  local r = f:rect()
  local myclip = clip
  if f.scrollChild ~= nil or f.isScroll then
    local c = { r.x, r.y, r.x + r.w, r.y + r.h }
    if clip then c = { math.max(c[1], clip[1]), math.max(c[2], clip[2]), math.min(c[3], clip[3]), math.min(c[4], clip[4]) } end
    myclip = c
  end
  local regs = {}
  for i, g in ipairs(f.regions) do regs[#regs + 1] = { g, i } end
  table.sort(regs, function(a, b)
    local la, lb = LAYER[a[1].layer] or 3, LAYER[b[1].layer] or 3
    if la ~= lb then return la < lb end
    return a[2] < b[2]
  end)
  for _, g in ipairs(regs) do if g[1].shown then emit(g[1], myclip) end end
  if f.text and f.kind == "frame" and f.text ~= "" and f.isEdit then
    local e = { k = "fs", x = r.x + 6, y = r.y, w = r.w - 12, h = r.h, text = plain(f.text), size = 13, c = { 0.925, 0.91, 0.875, 1 }, jh = "LEFT", jv = "MIDDLE", clip = myclip }
    out[#out + 1] = e
  end
  -- like the game: a child with a higher frame level draws on top
  local kids = {}
  for i, c in ipairs(f.kids) do kids[#kids + 1] = { c, i } end
  table.sort(kids, function(a, b)
    local la, lb = tonumber(a[1].level) or 0, tonumber(b[1].level) or 0
    if la ~= lb then return la < lb end
    return a[2] < b[2]
  end)
  for _, c in ipairs(kids) do walk(c[1], myclip) end
end

function sim.install()
  _G.UIParent = UIParent
  function _G.CreateFrame(ftype, name, parent, tmpl)
    parent = parent or UIParent
    local f = new("frame", parent, { ftype = ftype, strata = "MEDIUM" })
    f.isScroll = ftype == "ScrollFrame"
    f.isEdit = ftype == "EditBox"
    parent.kids[#parent.kids + 1] = f
    if name then _G[name] = f end
    return f
  end
  _G.STANDARD_TEXT_FONT = "Fonts\\x.ttf"
end

function sim.dump(path, crop)
  for _, o in ipairs(all) do o.cache = nil end
  out = {}
  local tops = {}
  for i, f in ipairs(UIParent.kids) do tops[#tops + 1] = { f, i } end
  table.sort(tops, function(a, b)
    local sa, sb = STRATA[a[1].strata or "MEDIUM"] or 3, STRATA[b[1].strata or "MEDIUM"] or 3
    if sa ~= sb then return sa < sb end
    return a[2] < b[2]
  end)
  for _, t in ipairs(tops) do walk(t[1], nil) end
  local function enc(v)
    local tv = type(v)
    if tv == "table" then
      if #v > 0 or next(v) == nil then
        local p = {} for i, x in ipairs(v) do p[i] = enc(x) end return "[" .. table.concat(p, ",") .. "]"
      end
      local p = {}
      for k, x in pairs(v) do p[#p + 1] = string.format("%q:%s", k, enc(x)) end
      return "{" .. table.concat(p, ",") .. "}"
    elseif tv == "string" then return '"' .. v:gsub('[%c"\\]', function(c) return string.format("\\u%04x", c:byte()) end) .. '"'
    elseif tv == "number" then return string.format("%.2f", v)
    else return tostring(v) end
  end
  local fh = io.open(path, "w")
  fh:write(enc({ items = out, crop = crop }))
  fh:close()
end
function sim.reset() for _, o in ipairs(all) do o.cache = nil end end
return sim
