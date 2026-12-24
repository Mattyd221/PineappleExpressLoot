-- Bags.lua: the master looter's bags with trade timers, the /raid loot post,
-- and auto-loot rules.
--   Bags:Scan()        list tradable gear in my bags, with time left to trade
--   Bags:PostLoot()    post the open loot window to /raid (once per corpse)
--   Bags.rules         auto-loot rules, applied when the master looter opens loot
local _, PEL = ...
PEL = PEL or (_G.PEL_TEST or {})
-- This client may only have C_Item.GetItemInfo (the global was removed); look both up at call time.
local function GetItemInfo(...) local f = _G.GetItemInfo or (C_Item and C_Item.GetItemInfo) if f then return f(...) end end
local U = PEL.Util

local Bags = {}
PEL.Bags = Bags

Bags.OPS = { "=", ">=", "<=", ">", "<" }
Bags.QUALITY = { [0] = "Poor", "Common", "Uncommon", "Rare", "Epic", "Legendary" }

local function settings()
  local s = PEL.db.settings
  s.autoRules = s.autoRules or {}
  if s.autoEnabled == nil then s.autoEnabled = false end
  s.autoFallback = s.autoFallback or "keep"
  s.bagMinQuality = s.bagMinQuality or 3
  s.autoDisenchanter = s.autoDisenchanter or ""
  -- Guild defaults, seeded once: greens and blues go to the disenchanter,
  -- grey and white go to the master looter. Epics are left for rolls.
  if not s.autoSeeded then
    s.autoSeeded = true
    local r = s.autoRules
    r[#r + 1] = { op = "=", quality = 2, target = "@DE", enabled = true }
    r[#r + 1] = { op = "=", quality = 3, target = "@DE", enabled = true }
    r[#r + 1] = { op = "<=", quality = 1, target = "@ML", enabled = true }
  end
  return s
end
Bags.settings = settings

----------------------------------------------------------------------
-- Bags and trade timers
----------------------------------------------------------------------
-- "...for the next 1 hour 59 min." -> seconds. nil when there is no such line.
function Bags.parseTradeTime(text)
  if not text then return nil end
  local low = text:lower()
  if not (low:find("trade") and low:find("next")) then return nil end
  local tail = low:match("next%s+(.*)") or ""
  -- the client may write "1 hour 59 min", "1 hr 59 min" or "1h 59m"
  local h = tonumber(tail:match("(%d+)%s*h")) or 0
  local m = tonumber(tail:match("(%d+)%s*m")) or 0
  local s = tonumber(tail:match("(%d+)%s*s")) or 0
  if h == 0 and m == 0 and s == 0 then return nil end
  return h * 3600 + m * 60 + s
end

function Bags.timeText(sec)
  if not sec then return "" end
  if sec >= 3600 then return string.format("%dh %02dm", math.floor(sec / 3600), math.floor(sec % 3600 / 60)) end
  if sec >= 60 then return string.format("%dm", math.floor(sec / 60)) end
  return sec .. "s"
end

local scanTip
local function tipLines(bag, slot)
  scanTip = scanTip or CreateFrame("GameTooltip", "PELBagsScanTip", UIParent, "GameTooltipTemplate")
  scanTip:SetOwner(UIParent, "ANCHOR_NONE")
  scanTip:ClearLines()
  scanTip:SetBagItem(bag, slot)
  local out = {}
  for i = 1, (tonumber(scanTip:NumLines()) or 0) do
    local fs = _G["PELBagsScanTipTextLeft" .. i]
    out[#out + 1] = fs and fs:GetText() or ""
  end
  return out
end

-- Quality when the game hasn't loaded the item yet: by id, else the link's colour.
function Bags.linkQuality(link)
  local id = link and tonumber(tostring(link):match("item:(%d+)"))
  if id and C_Item and C_Item.GetItemQualityByID then
    local ok, q = pcall(C_Item.GetItemQualityByID, id)
    if ok and type(q) == "number" then return q end
  end
  local r, g, b = tostring(link or ""):match("|c%x%x(%x%x)(%x%x)(%x%x)")
  if r and PEL.Roll and PEL.Roll.qualityFromColor then
    return PEL.Roll.qualityFromColor(tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255)
  end
end

-- Returns a list of { bag, slot, link, itemId, name, quality, left } sorted: timed first.
function Bags:Scan()
  local numSlots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
  local getLink = (C_Container and C_Container.GetContainerItemLink) or GetContainerItemLink
  local out = {}
  if not (numSlots and getLink) then return out end
  local minQ = settings().bagMinQuality
  local now = GetTime and GetTime() or time()
  for bag = 0, (NUM_BAG_SLOTS or 4) do
    for slot = 1, (numSlots(bag) or 0) do
      local link = getLink(bag, slot)
      if link then
        local name, _, quality = GetItemInfo(link)
        quality = quality or Bags.linkQuality(link)
        if (quality or 0) >= minQ then
          local left
          for _, line in ipairs(tipLines(bag, slot)) do
            left = Bags.parseTradeTime(line)
            if left then break end
          end
          out[#out + 1] = { bag = bag, slot = slot, link = link, itemId = tonumber(link:match("item:(%d+)")),
                            name = name, quality = quality, left = left, scannedAt = now }
        end
      end
    end
  end
  table.sort(out, function(a, b)
    local al, bl = a.left or 1e9, b.left or 1e9
    if al ~= bl then return al < bl end
    return (a.name or "") < (b.name or "")
  end)
  self.last = out
  return out
end

----------------------------------------------------------------------
-- Rules
----------------------------------------------------------------------
function Bags.compare(op, a, b)
  if op == "=" then return a == b end
  if op == ">=" then return a >= b end
  if op == "<=" then return a <= b end
  if op == ">" then return a > b end
  if op == "<" then return a < b end
  return false
end

function Bags:AddRule(rule)
  local rules = settings().autoRules
  rules[#rules + 1] = { op = rule.op or ">=", quality = rule.quality or 2, itemId = rule.itemId, target = rule.target or "", enabled = true }
  PEL:Audit("autoloot_rule_add", { n = #rules })
  PEL:Fire("AUTO")
end
function Bags:RemoveRule(i)
  table.remove(settings().autoRules, i)
  PEL:Fire("AUTO")
end
function Bags:CycleOp(i)
  local r = settings().autoRules[i]
  if not r then return end
  for n, op in ipairs(Bags.OPS) do
    if op == r.op then r.op = Bags.OPS[n % #Bags.OPS + 1] break end
  end
  PEL:Fire("AUTO")
end
function Bags:CycleQuality(i)
  local r = settings().autoRules[i]
  if not r then return end
  r.quality = (r.quality + 1) % 6
  PEL:Fire("AUTO")
end

local function reservedBySomeone(itemId)
  for _, set in pairs(PEL.state.active or {}) do
    if set[itemId] then return true end
  end
  return false
end

-- The rule that applies to a loot slot, or nil. Item rules beat quality rules.
-- "@DE" is the disenchanter named in the settings, "@ML" is whoever holds master loot (me).
local function resolve(r)
  if not r then return nil end
  if r.target:sub(1, 1) ~= "@" then return r end
  local t = r.target
  if t == "@DE" then t = settings().autoDisenchanter or ""
  elseif t == "@ML" then t = (UnitName and UnitName("player")) or "" end
  if t == "" then return nil end
  local out = {}
  for k, v in pairs(r) do out[k] = v end
  out.target = t
  return out
end

function Bags:RuleFor(itemId, quality)
  return resolve(Bags:RawRuleFor(itemId, quality))
end

function Bags:RawRuleFor(itemId, quality)
  local rules = settings().autoRules
  for _, r in ipairs(rules) do
    if r.enabled ~= false and r.itemId and r.itemId == itemId and r.target ~= "" then return r end
  end
  if reservedBySomeone(itemId) then return nil end   -- never auto-loot a reserved item
  for _, r in ipairs(rules) do
    if r.enabled ~= false and not r.itemId and r.target ~= "" and Bags.compare(r.op, quality or 0, r.quality) then return r end
  end
end

----------------------------------------------------------------------
-- The open loot window
----------------------------------------------------------------------
-- Quality of a loot slot. Newer clients put currencyID before quality in
-- GetLootSlotInfo, older ones don't, so read whichever is there, then fall back
-- to the item itself and finally to the link's colour.
function Bags.slotQuality(i, link)
  if GetLootSlotInfo then
    local ok, _, _, _, a4, a5 = pcall(GetLootSlotInfo, i)
    if ok and not (U.hidden and U.hidden(a4, a5)) then
      if type(a5) == "number" then return a5 end
      if type(a4) == "number" and type(a5) ~= "number" and a4 <= 8 and (a5 == nil or type(a5) == "boolean") then
        -- old order: a4 is quality, a5 is "locked"; new order with no currency: a4 nil
        return a4
      end
    end
  end
  if link and not (U.hidden and U.hidden(link)) then
    local q = select(3, GetItemInfo(link)) or Bags.linkQuality(link)
    if q and not (U.hidden and U.hidden(q)) then return q end
  end
  if link and not (U.hidden and U.hidden(link)) and PEL.Roll and PEL.Roll.info then
    local ok, info = pcall(PEL.Roll.info, link, true)
    if ok and info and info.quality then return info.quality end
  end
  return 0
end

local function lootItems()
  local out = {}
  local n = GetNumLootItems and GetNumLootItems() or 0
  if U.hidden and U.hidden(n) then return out end
  for i = 1, n do
    local isItem = (not LootSlotHasItem) or LootSlotHasItem(i)
    if not (U.hidden and U.hidden(isItem)) and isItem then
      local link = GetLootSlotLink and GetLootSlotLink(i)
      if link and not (U.hidden and U.hidden(link)) then
        local qty = 1
        if GetLootSlotInfo then
          local okQ, _, _, qv = pcall(GetLootSlotInfo, i)
          if okQ and not (U.hidden and U.hidden(qv)) and type(qv) == "number" and qv > 0 then qty = qv end
        end
        local sources
        if GetLootSourceInfo then
          local okS, s1, c1, s2, c2, s3, c3, s4, c4 = pcall(GetLootSourceInfo, i)
          if okS and s1 ~= nil then
            sources = { s1, c1, s2, c2, s3, c3, s4, c4 }
          end
        end
        out[#out + 1] = {
          slot = i,
          link = link,
          itemId = tonumber(link:match("item:(%d+)")),
          quality = Bags.slotQuality(i, link),
          qty = qty,
          sources = sources,
        }
      end
    end
  end
  return out
end

local function candidateIndex(slot, name)
  if not GetMasterLootCandidate then return nil end
  for i = 1, 40 do
    local c = GetMasterLootCandidate(slot, i)
    if not c then break end
    if not (U.hidden and U.hidden(c)) and U.samePlayer(c, name) then return i end
  end
end

local function realMasterLooter()
  if PEL.EffectiveRoleOverride and PEL:EffectiveRoleOverride() == "officer" then return true end
  return PEL:RealMasterLooter()
end

local posted = {}
local function sourceKey(items)
  local guid = GetLootSourceInfo and GetLootSourceInfo(1)
  if guid and not (U.hidden and U.hidden(guid)) then return guid end
  local ids = {}
  for _, it in ipairs(items) do ids[#ids + 1] = it.itemId end
  return table.concat(ids, ",")
end

-- links: list of item links. Splits into /raid lines of at most 240 characters.
function Bags.lines(links)
  local lines, cur = {}, "Loot: "
  for _, l in ipairs(links) do
    if #cur + #l + 1 > 240 then lines[#lines + 1] = cur; cur = "" end
    cur = cur .. l .. " "
  end
  lines[#lines + 1] = cur
  return lines
end

function Bags:OnLootOpened()
  if not PEL.db or not realMasterLooter() then return end
  local items = lootItems()
  if #items == 0 then return end
  local s = settings()
  local threshold = GetLootThreshold and GetLootThreshold() or 2
  if s.prefs.postGreens ~= true then threshold = math.max(threshold, 3) end

  -- Record raid drops before auto-loot removes anything from the corpse.
  local slotDrops, dropsAdded, newDrops, dropsTagged = {}, 0, {}, false
  if PEL.Drops and PEL.Drops.RecordCorpse then
    slotDrops, dropsAdded, newDrops = PEL.Drops:RecordCorpse(items)
  end

  -- tell every raider's addon what dropped, for their own reserves and lists
  if PEL.MyRolls then
    local ids = {}
    for _, it in ipairs(items) do
      if it.itemId and ((it.quality or 0) >= 2 or (PEL.Announce and #PEL.Announce.reservers(it.itemId) > 0)) then ids[#ids + 1] = it.itemId end
    end
    PEL.MyRolls.sendDrops(ids, sourceKey(items))
  end

  -- auto-loot first (skipped during combat lockdown to avoid protected action taint),
  -- so the post only lists what is left
  local inCombat = InCombatLockdown and InCombatLockdown()
  local left, given, byTarget, sent = {}, {}, {}, 0
  for _, it in ipairs(items) do
    local rule = (not inCombat) and s.autoEnabled and Bags:RuleFor(it.itemId, it.quality)
    local idx = rule and candidateIndex(it.slot, rule.target)
    local usedKeepFallback = false
    if rule and not idx then
      -- the target can't take it: follow the fallback choice
      local mode = s.autoFallback or "keep"
      if mode == "keep" then
        local me = UnitName and UnitName("player")
        idx = me and candidateIndex(it.slot, me)
        if idx then rule = { target = me } usedKeepFallback = true end
      elseif mode == "ask" then
        PEL:Print("Auto-loot: " .. rule.target .. " can't take " .. it.link .. ". Left on the corpse for you to decide.")
      end
    end
    if rule and idx and GiveMasterLoot then
      local ok = pcall(GiveMasterLoot, it.slot, idx)
      if ok then
        given[#given + 1] = it.link .. " -> " .. rule.target
        sent = sent + 1
        byTarget[rule.target] = (byTarget[rule.target] or 0) + 1
        -- Do not mark fallback "keep" items held by ML as terminal auto-loots (they still need rolling/awarding).
        if not usedKeepFallback and PEL.Drops and PEL.Drops.TagAutoLoot then
          local dropEntry = slotDrops[it.slot]
          if not dropEntry and PEL.Drops.FindUntaggedDrop then
            dropEntry = PEL.Drops:FindUntaggedDrop(it.itemId, it.sources)
          end
          if dropEntry and PEL.Drops:TagAutoLoot(dropEntry, rule.target) then
            dropsTagged = true
            if not slotDrops[it.slot] then newDrops[#newDrops + 1] = dropEntry end
          end
        end
      else left[#left + 1] = it end
    else
      left[#left + 1] = it
    end
  end
  for _, g in ipairs(given) do PEL:Print("Auto-loot: " .. g) end
  if sent > 0 then s.lastRun = { n = sent, by = byTarget, t = time() } end
  if (dropsAdded > 0 or dropsTagged) and PEL.Drops then
    if PEL.Drops.Broadcast and #newDrops > 0 then PEL.Drops:Broadcast(newDrops) end
    if PEL.Drops.NotifyChanged then PEL.Drops:NotifyChanged() end
  end

  if s.prefs.postLoot ~= false and IsInRaid and IsInRaid() then
    local key = sourceKey(items)
    if not posted[key] then
      posted[key] = true
      local links, listed = {}, {}
      for _, it in ipairs(left) do
        -- reserved items are always announced, whatever their quality
        local reserved = PEL.Announce and #PEL.Announce.reservers(it.itemId) > 0
        if it.quality >= threshold or reserved then links[#links + 1] = it.link listed[#listed + 1] = it end
      end
      if #links > 0 then
        local lines = Bags.lines(links)
        for _, extra in ipairs(PEL.Announce and PEL.Announce.reservedLines(listed) or {}) do lines[#lines + 1] = extra end
        for _, line in ipairs(lines) do SendChatMessage(line, "RAID") end
        Bags.lastPost = lines
      end
    end
  end
  PEL:Fire("BAGS")
end

function Bags:PostNow()
  if not (PEL.CanManage and PEL:CanManage()) then
    PEL:Print("Only officers or the master looter can announce loot.")
    return
  end
  local items = lootItems()
  if #items == 0 then PEL:Print("Open a loot window first.") return end
  local threshold = GetLootThreshold and GetLootThreshold() or 2
  if settings().prefs.postGreens ~= true then threshold = math.max(threshold, 3) end
  local links, listed = {}, {}
  for _, it in ipairs(items) do
    local reserved = PEL.Announce and #PEL.Announce.reservers(it.itemId) > 0
    if it.quality >= threshold or reserved then links[#links + 1] = it.link listed[#listed + 1] = it end
  end
  if #links == 0 then PEL:Print("Nothing at or above the loot threshold.") return end
  local lines = Bags.lines(links)
  for _, extra in ipairs(PEL.Announce and PEL.Announce.reservedLines(listed) or {}) do lines[#lines + 1] = extra end
  Bags.lastPost = lines
  for _, line in ipairs(lines) do
    if IsInRaid and IsInRaid() then SendChatMessage(line, "RAID") else PEL:Print(line) end
  end
end

----------------------------------------------------------------------
-- Not rolled out yet: loot in the master looter's bags that still has a trade
-- timer and hasn't been awarded tonight. An award that hasn't been handed over
-- yet (still in the bags) covers one copy of that item.
----------------------------------------------------------------------
-- Splits the tradable loot in my bags: still to roll, and awarded but not
-- traded yet ({ it, award } pairs, oldest award first). What I won myself is in
-- neither list: it stays in my bags with its timer running, but it's done.
function Bags.split(scan)
  scan = scan or Bags:Scan()
  local cutoff = time() - 14 * 3600
  local owed, mine = {}, {}
  local me = PEL:Me() or ""
  local entries = PEL.Awards and PEL.Awards:Entries() or {}
  for i = #entries, 1, -1 do   -- Entries is newest first: hand out to the oldest award first
    local e = entries[i]
    if (e.t or 0) >= cutoff and e.item then
      if U.samePlayer(e.name or "", me) then
        mine[e.item] = (mine[e.item] or 0) + 1
      elseif not e.given then
        owed[e.item] = owed[e.item] or {}
        table.insert(owed[e.item], e)
      end
    end
  end
  local open, awaiting = {}, {}
  for _, it in ipairs(scan) do
    if it.left and it.itemId then
      local q = owed[it.itemId]
      if q and #q > 0 then awaiting[#awaiting + 1] = { it = it, award = table.remove(q, 1) }
      else open[#open + 1] = it end
    end
  end
  table.sort(open, function(a, b) return a.left < b.left end)
  if next(mine) then
    -- My copy may be equipped already, so never hide a copy the drop log says
    -- nobody has been given yet. Of several, mine is the one that dropped first.
    local copies, unawarded = {}, {}
    for _, it in ipairs(open) do copies[it.itemId] = (copies[it.itemId] or 0) + 1 end
    if PEL.Drops and PEL.Drops.upNext then
      local inBags = {}
      for _, it in ipairs(scan) do if it.left and it.itemId then inBags[#inBags + 1] = { itemId = it.itemId, left = it.left, by = me } end end
      for _, d in ipairs(PEL.Drops.upNext(PEL.state.drops, PEL.state.log, inBags, time(), PEL.state.trades)) do
        unawarded[d.item] = (unawarded[d.item] or 0) + d.qty
      end
    end
    local kept = {}
    for _, it in ipairs(open) do
      local id = it.itemId
      if (mine[id] or 0) > 0 and copies[id] > (unawarded[id] or 0) then
        mine[id], copies[id] = mine[id] - 1, copies[id] - 1
      else
        kept[#kept + 1] = it
      end
    end
    open = kept
  end
  table.sort(awaiting, function(a, b) return a.it.left < b.it.left end)
  return open, awaiting
end

function Bags.unrolled(scan)
  return (Bags.split(scan))
end

-- Post the items still to roll, with their trade time, in raid chat
-- (or your own chat when not in a raid). Returns the lines.
function Bags:AnnounceUnrolled(items)
  items = items or Bags.unrolled()
  if #items == 0 then PEL:Print("Nothing left to roll.") return {} end
  local now = GetTime and GetTime() or time()
  local parts = {}
  for _, it in ipairs(items) do
    local left = math.max(0, it.left - (now - (it.scannedAt or now)))
    parts[#parts + 1] = it.link .. " (" .. Bags.timeText(math.floor(left)) .. ")"
  end
  local lines, cur = {}, "Still to roll: "
  for _, p in ipairs(parts) do
    if #cur + #p + 2 > 240 then lines[#lines + 1] = cur cur = "" end
    cur = cur .. p .. "  "
  end
  lines[#lines + 1] = cur
  for _, line in ipairs(lines) do
    if IsInRaid and IsInRaid() and SendChatMessage then SendChatMessage(line, "RAID") else PEL:Print(line) end
  end
  return lines
end

----------------------------------------------------------------------
-- The master looter's tradable loot, shared with the group so officers see it
-- under Trades > Tradable now. Saved as state.held = { by, sig, at, items =
-- { {itemId, link, expires} } }. Only a change in which items are held counts
-- as a change, so ticking timers don't cause a send.
----------------------------------------------------------------------
function Bags:PublishHeld()
  if not PEL.db or not (PEL.RealMasterLooter and PEL:RealMasterLooter()) then return false end
  -- Defer publishing held bags while Live sync is probing or held after crash/ML swap.
  local ps = PEL.Live and PEL.Live.probeState
  if (PEL.Live and PEL.Live.staleHold ~= nil) or ps == "pending" or ps == "probing" or ps == "held" then return false end
  local now = time()
  local items, ids = {}, {}
  for _, it in ipairs(Bags:Scan()) do
    if it.left and it.itemId then
      items[#items + 1] = { itemId = it.itemId, link = it.link, expires = now + math.floor(it.left) }
      ids[#ids + 1] = it.itemId
    end
  end
  table.sort(ids)
  local sig = table.concat(ids, ",")
  local st = PEL.state
  if st.held and st.held.sig == sig and st.held.by == PEL:Me() then return false end
  st.held = { by = PEL:Me(), sig = sig, at = now, items = U.array(items) }
  PEL:Fire("DATA")
  return true
end

-- Held items still tradable, from the shared copy: { itemId, link, left, by }.
function Bags.heldList()
  local h = PEL.state and PEL.state.held
  local out = {}
  if type(h) ~= "table" or type(h.items) ~= "table" then return out, nil end
  local now = time()
  for _, it in ipairs(h.items) do
    local left = (tonumber(it.expires) or 0) - now
    if left > 0 then out[#out + 1] = { itemId = tonumber(it.itemId), link = it.link, left = left, by = h.by } end
  end
  table.sort(out, function(a, b) return a.left < b.left end)
  return out, h.by
end

----------------------------------------------------------------------
-- Events
----------------------------------------------------------------------
local publishQueued = false
local function queuePublish()
  if publishQueued or not (C_Timer and C_Timer.After) then return end
  publishQueued = true
  C_Timer.After(2, function()
    publishQueued = false
    local ok, err = pcall(Bags.PublishHeld, Bags)
    if not ok then PEL:Print("Could not share tradable loot: " .. tostring(err)) end
  end)
end

local f = CreateFrame("Frame")
f:RegisterEvent("LOOT_OPENED")
f:RegisterEvent("BAG_UPDATE_DELAYED")
f:SetScript("OnEvent", function(_, event)
  if event == "LOOT_OPENED" then
    local ok, err = pcall(Bags.OnLootOpened, Bags)
    if not ok then PEL:Print("Loot handling error: " .. tostring(err)) end
  else
    PEL:Fire("BAGS")
    if PEL.db and PEL.RealMasterLooter and PEL:RealMasterLooter() then queuePublish() end
  end
end)
