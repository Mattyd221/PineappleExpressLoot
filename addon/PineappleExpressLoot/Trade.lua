-- Trade.lua: hand awarded loot to its winner.
--   Start(name)  opens a trade with the winner, or tells you why it can't.
--   When a trade window opens with a player who has awards waiting, the items
--   are placed in it for you. Both parts only act on awards you queued.
-- Trade must be started from a click or typed command, so the Award and Trade
-- buttons call Start themselves rather than waiting for a timer.
local _, PEL = ...
PEL = PEL or (_G.PEL_TEST or {})
local U = PEL.Util

local T = { pending = {}, inTrade = nil, completed = false }
PEL.Trade = T

local MAX_TRADE_SLOTS = 6   -- the seventh slot is never traded

local function numBagSlots(bag)
  local fn = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
  return fn and fn(bag) or 0
end
local function bagItemId(bag, slot)
  local fn = (C_Container and C_Container.GetContainerItemID) or GetContainerItemID
  return fn and fn(bag, slot)
end
local function pickup(bag, slot)
  local fn = (C_Container and C_Container.PickupContainerItem) or PickupContainerItem
  if fn then fn(bag, slot) end
end

----------------------------------------------------------------------
-- Queue
----------------------------------------------------------------------
local function pendingEntry(self, name)
  local fk = U.fullKey(name)
  if self.pending[fk] then return self.pending[fk], fk end
  for k, e in pairs(self.pending) do
    if U.samePlayer(e.name, name) then return e, k end
  end
end

function T:Queue(winner, itemId, link)
  local key = U.fullKey(winner)
  local e = self.pending[key] or { name = winner, items = {} }
  e.items[#e.items + 1] = { itemId = tonumber(itemId), link = link }
  self.pending[key] = e
  PEL:Fire("TRADE")
end

-- Take one queued item off a player's list. Returns it, or nil.
function T:Unqueue(name, itemId)
  local e, key = pendingEntry(self, name or "")
  if not e then return nil end
  for i, it in ipairs(e.items) do
    if it.itemId == tonumber(itemId) then
      table.remove(e.items, i)
      if #e.items == 0 then self.pending[key] = nil end
      PEL:Fire("TRADE")
      return it
    end
  end
end

function T:Waiting(name)
  local e = pendingEntry(self, name)
  return e and #e.items or 0
end

-- Move queued items when a player is renamed on the roster.
function T:MigratePending(oldName, newName)
  local e, oldKey = pendingEntry(self, oldName or "")
  if not e then return false end
  local newKey = U.fullKey(newName or "")
  if newKey == "" then return false end
  self.pending[oldKey] = nil
  local dst = self.pending[newKey]
  if dst then
    for _, it in ipairs(e.items) do dst.items[#dst.items + 1] = it end
  else
    e.name = newName
    self.pending[newKey] = e
  end
  PEL:Fire("TRADE")
  return true
end

-- Dismiss a mismatch card (same edit rule as awards: ML in group, or officer solo).
function T:DismissMismatch(key)
  if not (PEL.Awards and PEL.Awards.canEdit and PEL.Awards.canEdit()) then
    PEL:Print("Only the master looter, or an officer outside a group, can dismiss mismatches.")
    return false
  end
  local st = PEL.state
  st.dismissed = st.dismissed or {}
  st.dismissed[key] = true
  PEL:Audit("mismatch_dismiss", { key = key })
  PEL:Fire("DATA")
  return true
end

----------------------------------------------------------------------
-- Who can I trade right now?
----------------------------------------------------------------------
function T:UnitFor(name)
  if UnitName and U.samePlayer(UnitName("player") or "", name) then return "player" end
  local n = GetNumGroupMembers and GetNumGroupMembers() or 0
  local raid = IsInRaid and IsInRaid()
  for i = 1, n do
    local unit = (raid and "raid" or "party") .. i
    local uname = UnitName and UnitName(unit)
    if uname and U.samePlayer(uname, name) then return unit end
  end
  return nil
end

-- "ready", "out_of_range", "offline", "not_in_group" or "self"
function T:Status(name)
  local unit = self:UnitFor(name)
  if not unit then return "not_in_group" end
  if unit == "player" then return "self", unit end
  if UnitIsConnected and not UnitIsConnected(unit) then return "offline", unit end
  -- Interact distance 2 is the trade distance.
  if CheckInteractDistance and not CheckInteractDistance(unit, 2) then return "out_of_range", unit end
  return "ready", unit
end

local MESSAGES = {
  out_of_range = "%s is out of trade range. Move closer and press Trade again.",
  offline      = "%s is offline.",
  not_in_group = "%s is not in your group.",
  self         = "%s is you: nothing to trade.",
}

function T:Start(name)
  if InCombatLockdown and InCombatLockdown() then
    PEL:Print("Can't open a trade during combat.")
    return false, "combat"
  end
  local status, unit = self:Status(name)
  if status ~= "ready" then
    PEL:Print(string.format(MESSAGES[status] or "%s can't be traded with right now.", name))
    return false, status
  end
  local ok, err = pcall(InitiateTrade, unit)
  if not ok then
    PEL:Print("Could not open a trade with " .. name .. ": " .. tostring(err))
    return false, "blocked"
  end
  return true, "ready"
end

-- Queue an award and try to start the trade in one go (call from the Award button).
function T:Award(winner, itemId, link)
  self:Queue(winner, itemId, link)
  return self:Start(winner)
end

----------------------------------------------------------------------
-- Fill the trade window
----------------------------------------------------------------------
function T:FindInBags(itemId, used)
  for bag = 0, (NUM_BAG_SLOTS or 4) do
    for slot = 1, numBagSlots(bag) do
      if bagItemId(bag, slot) == itemId and not used[bag .. ":" .. slot] then
        return bag, slot
      end
    end
  end
end

function T:OnTradeShow()
  -- If a previous trade finished just before this one opened (before its 1s close
  -- timer settled), finalize it synchronously so nothing is lost.
  if self.inTrade and self.completed and not self.done then
    self:Finish()
  end
  self.completed = false
  self.inTrade = nil
  self.done = false
  local partner = UnitName and UnitName("NPC")
  if not partner or U.hidden(partner) then return end
  -- every trade is watched, even one the addon didn't fill, so a manual
  -- hand-over still marks the award as traded
  self.inTrade = { key = U.fullKey(partner), name = partner, items = {}, seen = {} }
  local e = pendingEntry(self, partner)
  if not e or #e.items == 0 then return end

  local used, placed, slotNo = {}, {}, 0
  for _, item in ipairs(e.items) do
    local label = item.link or ("item " .. tostring(item.itemId))
    if slotNo >= MAX_TRADE_SLOTS then
      PEL:Print("Trade window is full; the rest of " .. partner .. "'s items go in the next trade.")
      break
    end
    local bag, slot = self:FindInBags(item.itemId, used)
    if bag then
      used[bag .. ":" .. slot] = true
      slotNo = slotNo + 1
      pickup(bag, slot)
      if ClickTradeButton then ClickTradeButton(slotNo) end
      if CursorHasItem and CursorHasItem() then ClearCursor() end
      placed[#placed + 1] = item
    else
      PEL:Print(label .. " for " .. partner .. " is not in your bags.")
    end
  end
  self.inTrade.items = placed
  if #placed > 0 then
    PEL:Print("Placed " .. #placed .. " item" .. (#placed == 1 and "" or "s") .. " in the trade with " .. partner .. ". Check it, then accept.")
  end
end

-- What I'm giving right now, read from the trade window itself.
function T:Snapshot()
  local t = self.inTrade
  if not t then return end
  local ids = {}
  for i = 1, MAX_TRADE_SLOTS do
    local link = GetTradePlayerItemLink and GetTradePlayerItemLink(i)
    local id = link and tonumber(link:match("item:(%d+)"))
    if id then ids[#ids + 1] = id end
  end
  t.seen = ids
end

local function isComplete(message)
  if U.hidden(message) or not message then return false end
  if ERR_TRADE_COMPLETE and message == ERR_TRADE_COMPLETE then return true end
  return type(message) == "string" and message:lower():find("trade complete") ~= nil
end

function T:OnInfo(message)
  if isComplete(message) then
    self.completed = true
    self:Finish()
  end
end

-- Record a finished trade: every item I gave counts, whether the addon placed it
-- or not. Runs once per trade, whichever of the close and "Trade complete" comes first.
function T:Finish()
  local t = self.inTrade
  if not t or self.done or not self.completed then return end
  self.done = true
  local given = {}
  for _, id in ipairs(t.seen or {}) do given[#given + 1] = id end
  if #given == 0 then for _, it in ipairs(t.items or {}) do given[#given + 1] = it.itemId end end
  local e, pkey = pendingEntry(self, t.name)
  local st = PEL.db and PEL.db.state
  local marked, recorded = 0, 0
  -- Only loot hand-overs go in the shared data: everything the master looter
  -- trades, and anyone's trade of a queued or awarded item. An officer trading a
  -- potion stays out of it (it would also show up as a mismatch for everyone).
  local ml = PEL.RealMasterLooter and PEL:RealMasterLooter()
  for _, id in ipairs(given) do
    local queued = false
    if e then
      for i, it in ipairs(e.items) do
        if it.itemId == id then table.remove(e.items, i) queued = true break end
      end
    end
    if st then
      -- the oldest award of this item to this player that isn't handed over yet
      local matched = queued
      for _, w in ipairs(st.log or {}) do
        if w.type == "win" and not w.void and not w.given and U.samePlayer(w.name or w.player or "", t.name)
           and (w.item == id or w.itemId == id) then
          w.given = "trade"
          w.waiting = nil
          marked = marked + 1
          matched = true
          break
        end
      end
      -- loot awarded tonight to anyone counts too, so a winner passing their
      -- item on to someone else is seen
      -- and so does giving back (or passing on) loot I was only handed to hold
      local handed = not ml and T.handedTo(PEL:Me(), id)
      local loot = matched or handed or T.awardedTonight(id)
      if ml or loot then
        local canonTo = PEL:Canonical(U.stripRealm(t.name))
        st.trades = st.trades or {}
        table.insert(st.trades, { t = time(), from = PEL:Me(), to = canonTo, itemId = id,
          back = (handed and U.samePlayer(handed.from or "", canonTo)) or nil })
        recorded = recorded + 1
        -- the master looter keeps the shared record: tell them
        if not ml and PEL.Roll and PEL.Roll.send then PEL.Roll.send("T;" .. id .. ";" .. canonTo) end
      end
    end
  end
  if e and #e.items == 0 and pkey then self.pending[pkey] = nil end
  if marked > 0 or recorded > 0 then
    PEL:Audit("trade_complete", { to = t.name, items = #given, marked = marked })
    if marked > 0 then PEL:Print("Trade with " .. t.name .. " complete. Marked " .. marked .. " award" .. (marked == 1 and "" or "s") .. " as handed over.") end
    PEL:Fire("TRADE")
    PEL:Fire("DATA")
    if PEL.Live and PEL.Live.flushSoon then PEL.Live.flushSoon() end
  end
end

function T:OnTradeClosed()
  -- "Trade complete" can arrive just after the window closes, so wait a moment.
  -- Capture the closed trade reference so a rapid back-to-back trade isn't wiped.
  local closed = self.inTrade
  local function settle()
    if T.inTrade ~= closed then return end
    T:Finish()
    if T.inTrade == closed then
      T.inTrade, T.completed, T.done = nil, false, false
    end
  end
  if C_Timer and C_Timer.After then C_Timer.After(1, settle) else settle() end
end

-- Was this item awarded to anyone in the last 14 hours?
function T.awardedTonight(itemId)
  local cutoff = time() - 14 * 3600
  for _, w in ipairs((PEL.state and PEL.state.log) or {}) do
    if w.type == "win" and not w.void and (w.t or 0) >= cutoff and (w.item == itemId or w.itemId == itemId) then return w end
  end
end

-- The latest trade in the last 14 hours that gave this item to this player.
function T.handedTo(name, itemId)
  local cutoff, trades = time() - 14 * 3600, (PEL.state and PEL.state.trades) or {}
  for i = #trades, 1, -1 do
    local x = trades[i]
    if x.itemId == itemId and (x.t or 0) >= cutoff and U.samePlayer(x.to or "", name or "") then return x end
  end
end

-- Another addon user reports a trade of loot ("T;itemId;to"). Only the master
-- looter records it; live sharing then passes it to everyone.
function T:Reported(from, itemId, to)
  itemId = tonumber(itemId)
  if not (itemId and from and to and to ~= "") then return false end
  if not (PEL.RealMasterLooter and PEL:RealMasterLooter()) then return false end
  if U.samePlayer(from, PEL:Me() or "") then return false end
  local st = PEL.state
  st.trades = st.trades or {}
  local now = time()
  for _, x in ipairs(st.trades) do
    if x.itemId == itemId and U.samePlayer(x.from or "", from) and U.samePlayer(x.to or "", to) and now - (x.t or 0) < 300 then return false end
  end
  local handed = T.handedTo(from, itemId)
  table.insert(st.trades, { t = now, from = PEL:Canonical(U.stripRealm(from)), to = PEL:Canonical(U.stripRealm(to)), itemId = itemId, reported = true,
    back = (handed and U.samePlayer(handed.from or "", to)) or nil })
  -- someone else handing an award to its winner (an officer holding loot) counts as handed over
  for _, w in ipairs(st.log or {}) do
    if w.type == "win" and not w.void and not w.given and w.item == itemId and U.samePlayer(w.name or "", to) then
      w.given = "trade" w.waiting = nil break
    end
  end
  PEL:Fire("TRADE")
  PEL:Fire("DATA")
  if PEL.Live and PEL.Live.flushSoon then PEL.Live.flushSoon() end
  return true
end

-- Every recorded trade of this item since `since`, oldest first.
function T.chain(itemId, since)
  local out = {}
  for _, x in ipairs((PEL.state and PEL.state.trades) or {}) do
    if x.itemId == itemId and (x.t or 0) >= (since or 0) then out[#out + 1] = x end
  end
  table.sort(out, function(a, b) return (a.t or 0) < (b.t or 0) end)
  return out
end

-- An officer marks an award as handed over by hand (traded outside the addon, etc.).
function T:MarkGiven(entry, how)
  if not (PEL.Awards and PEL.Awards.canEdit and PEL.Awards.canEdit()) then
    PEL:Print("Only the master looter, or an officer outside a group, can do that.")
    return false
  end
  entry.given = how or "manual"
  entry.waiting = nil
  local e, pkey = pendingEntry(self, entry.name or "")
  if e then
    for i, it in ipairs(e.items) do if it.itemId == entry.item then table.remove(e.items, i) break end end
    if #e.items == 0 and pkey then self.pending[pkey] = nil end
  end
  PEL:Audit("award_given", { player = entry.name, item = entry.item, how = entry.given })
  PEL:Fire("TRADE")
  PEL:Fire("DATA")
  return true
end

----------------------------------------------------------------------
-- Events
----------------------------------------------------------------------
local f = CreateFrame("Frame")
f:RegisterEvent("TRADE_SHOW")
f:RegisterEvent("TRADE_CLOSED")
f:RegisterEvent("UI_INFO_MESSAGE")
f:RegisterEvent("TRADE_PLAYER_ITEM_CHANGED")
f:RegisterEvent("TRADE_ACCEPT_UPDATE")
f:SetScript("OnEvent", function(_, event, a1, a2)
  if event == "TRADE_PLAYER_ITEM_CHANGED" or event == "TRADE_ACCEPT_UPDATE" then
    pcall(T.Snapshot, T)
    return
  end
  if event == "TRADE_SHOW" then
    local ok, err = pcall(T.OnTradeShow, T)
    if not ok then PEL:Print("trade fill error: " .. tostring(err)) end
  elseif event == "TRADE_CLOSED" then
    T:OnTradeClosed()
  elseif event == "UI_INFO_MESSAGE" then
    T:OnInfo(a2 or a1)
  end
end)
