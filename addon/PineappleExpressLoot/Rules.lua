local _, PEL = ...
PEL = PEL or (_G.PEL_TEST or {})
-- Rules.lua (generated from lootrules.lua)
-- Pure Lua 5.1 rules engine for the Pineapple loot system.
-- No WoW API calls, so it runs in-game and in a plain interpreter for tests.
--
-- Rules were confirmed by the guild; defaults below are configurable.

local M = {}

M.defaults = {
  weekCap          = 6,
  reservesPerPlayer = 2,
  baseRoll         = 100,
  maxMsArmorWins   = 1,
  maxMsWeaponWins  = 1,
  maxReserveWins   = 2,
  maxOsWins        = 1,     -- Dec 22 (Brenden): an OS win gives an OS +1: behind everyone else on OS
  cappedAfterOS    = false, -- Dec 28 (Brenden): main spec with a +1 goes before off spec. Not read any more;
                            -- kept so raiders on a version before 1.0.37 get the same order from the master looter
  osReservesFirst  = true,  -- confirmed: OS-stage reservers roll (weighted) before plain OS
  consumeWeeksOnWin = true, -- confirmed: a win uses up that item's weeks; the data is kept
  -- Prio switched off (Brenden, Dec 19): no prio stages, and every reserve counts
  -- (still capped at maxReserveWins). Prio lists stay saved; turning this on
  -- brings back "reserves count only in prio" and the prio MS tiers.
  prioEnabled      = false,
  -- What each choice rolls: /roll N gives 1-N. Each must differ, so a plain
  -- /roll from someone without the addon still tells MS, OS and TM apart.
  -- (Brenden: OS /roll 69; transmog /roll 69-420 since Dec 23). A button may roll
  -- a range: min (default 1) to roll.
  msRoll           = 100,
  osRoll           = 69,
  tmRoll           = 420,
  tmRollMin        = 69,
}

----------------------------------------------------------------------
-- Roll buttons (Dec 21). cfg.buttons is the list raiders choose from, in
-- rank order: { id, label, roll = N (/roll N gives 1-N), counts = "MS"|"OS"|"TM" }.
-- Reserve (weighted, only for reservers) always ranks first and Pass is
-- always offered; neither is in the list. "counts" says how a win is
-- recorded and capped: an MS button uses the MS caps, OS reservers go first
-- within an OS button, TM is never capped. The built-in MS button can't be
-- removed: a roll nobody can place falls back to it. Old saves without a
-- list use msRoll / osRoll / tmRoll.
----------------------------------------------------------------------
M.MAX_BUTTONS = 6
local COUNTS = { MS = true, OS = true, TM = true }

-- Biome (Dec 23): an item that's an upgrade in some biomes. Counts as off spec,
-- so a win gives the same off spec +1. Ranks right after OS.
local BIOME_ROLL = 50
local function biomeButton(list)
  local used, n = {}, BIOME_ROLL
  for _, b in ipairs(list) do if not tonumber(b.min) then used[tonumber(b.roll) or 100] = true end end
  while used[n] and n > 2 do n = n - 1 end
  return { id = "BIOME", label = "Biome", roll = n, counts = "OS" }
end

local function builtIn(cfg)
  local list = {
    { id = "MS", label = "MS", roll = tonumber(cfg.msRoll) or 100, min = tonumber(cfg.msRollMin), counts = "MS" },
    { id = "OS", label = "OS", roll = tonumber(cfg.osRoll) or 69, min = tonumber(cfg.osRollMin), counts = "OS" },
    { id = "TM", label = "TMog", roll = tonumber(cfg.tmRoll) or 420,
      min = tonumber(cfg.tmRollMin) or ((cfg.tmRoll == nil) and 69 or nil), counts = "TM" },
  }
  table.insert(list, 3, biomeButton(list))
  return list
end

-- A button's roll range: min (default 1) to roll.
function M.rangeOf(b)
  if not b then return nil end
  local hi = tonumber(b.roll) or 100
  local lo = tonumber(b.min) or 1
  if lo < 1 or lo >= hi then lo = 1 end
  return lo, hi
end

-- What to type: "/roll 69" or "/roll 69-420".
function M.rollText(b)
  local lo, hi = M.rangeOf(b)
  if not lo then return "" end
  return lo == 1 and tostring(hi) or (lo .. "-" .. hi)
end

-- One-time move to the Dec 22 numbers (OS 69, TMog 320-420), only where the
-- old defaults (OS 99, TMog 98) are still in place. Returns true if changed.
function M.migrateRolls(cfg)
  if type(cfg) ~= "table" or cfg.rollsDec22 then return false end
  cfg.rollsDec22 = true
  local changed = false
  local function free(n, except)
    for _, b in ipairs(M.buttons(cfg)) do
      if b.id ~= except and (tonumber(b.roll) == n) then return false end
    end
    return true
  end
  if type(cfg.buttons) == "table" and cfg.buttons[1] then
    for _, b in ipairs(cfg.buttons) do
      if b.id == "OS" and tonumber(b.roll) == 99 and not b.min and free(69, "OS") then b.roll = 69 changed = true end
      if b.id == "TM" and tonumber(b.roll) == 98 and not b.min and free(420, "TM") then b.roll, b.min = 420, 320 changed = true end
    end
  end
  if cfg.osRoll == 99 then cfg.osRoll = 69 changed = true end
  if cfg.tmRoll == 98 then cfg.tmRoll, cfg.tmRollMin = 420, 320 changed = true end
  return changed
end

-- One-time move to the Dec 23 set: TMog 320-420 becomes 69-420 (only where
-- 320-420 is still set), and saved button lists get Biome after their last
-- off spec button. Someone who removes Biome later doesn't get it back.
function M.migrateBiome(cfg)
  if type(cfg) ~= "table" or cfg.rollsDec23 then return false end
  cfg.rollsDec23 = true
  local changed = false
  local list = type(cfg.buttons) == "table" and cfg.buttons[1] and cfg.buttons or nil
  local taken = false
  for _, b in ipairs(list or {}) do
    if b.id ~= "TM" and tonumber(b.min) == 69 and tonumber(b.roll) == 420 then taken = true end
  end
  if not taken then
    for _, b in ipairs(list or {}) do
      if b.id == "TM" and tonumber(b.roll) == 420 and tonumber(b.min) == 320 then b.min = 69 changed = true end
    end
    if tonumber(cfg.tmRoll) == 420 and tonumber(cfg.tmRollMin) == 320 then cfg.tmRollMin = 69 changed = true end
  end
  if list and #list < M.MAX_BUTTONS then
    local has, at = false, nil
    for i, b in ipairs(list) do
      if b.id == "BIOME" or tostring(b.label):lower() == "biome" then has = true end
      if (b.counts or "MS") ~= "TM" and (b.counts == "OS" or not at) then at = i end
    end
    if not has then table.insert(list, (at or #list) + 1, biomeButton(list)) changed = true end
  end
  return changed
end

function M.buttons(cfg)
  cfg = cfg or M.defaults
  if type(cfg.buttons) == "table" and cfg.buttons[1] then return cfg.buttons end
  return builtIn(cfg)
end

-- Turn the default list into a saved one before changing it.
local function own(cfg)
  if type(cfg.buttons) ~= "table" or not cfg.buttons[1] then cfg.buttons = builtIn(cfg) end
  return cfg.buttons
end

-- Everyone keeps their own roll buttons (PineappleLootDB.settings.rollButtons,
-- a small cfg-shaped table) and can change them any time. The shared rules
-- (state.cfg) always carry the master looter's: theirs are copied in when they
-- are master looter, and everyone else follows that copy.
local ROLL_KEYS = { "msRoll", "osRoll", "tmRoll", "msRollMin", "osRollMin", "tmRollMin", "rollsDec22", "rollsDec23" }
local function copyButtons(list)
  local out = {}
  for i, b in ipairs(list or {}) do
    out[i] = { id = b.id, label = b.label, roll = b.roll, min = b.min, counts = b.counts }
  end
  return out
end

function M.signature(cfg)
  local parts = {}
  for _, b in ipairs(M.buttons(cfg)) do
    parts[#parts + 1] = tostring(b.id) .. ":" .. tostring(b.label) .. ":" .. M.rollText(b) .. ":" .. tostring(b.counts or "MS")
  end
  return table.concat(parts, ",")
end

-- The player's own set; made from the shared rules the first time.
function M.mine(settings, shared)
  if type(settings.rollButtons) ~= "table" then
    local src = shared or M.defaults
    local t = { buttons = copyButtons(M.buttons(src)) }
    for _, k in ipairs(ROLL_KEYS) do t[k] = src[k] end
    settings.rollButtons = t
  end
  return settings.rollButtons
end

-- Copy a set of buttons into the shared rules. True if anything changed.
function M.adoptButtons(dst, src)
  if M.signature(dst) == M.signature(src) then return false end
  dst.buttons = copyButtons(M.buttons(src))
  for _, k in ipairs(ROLL_KEYS) do if src[k] ~= nil then dst[k] = src[k] end end
  return true
end

function M.button(cfg, id)
  for i, b in ipairs(M.buttons(cfg)) do if b.id == id then return b, i end end
end

-- What a choice counts as: "MS", "OS" or "TM" (unknown choices count as MS).
function M.countsOf(cfg, id)
  local b = M.button(cfg, id)
  return (b and COUNTS[b.counts] and b.counts) or "MS"
end

function M.labelOf(cfg, id)
  if id == "RES" then return "Reserve" end
  if id == "PASS" then return "Pass" end
  local b = M.button(cfg, id)
  return (b and b.label) or tostring(id)
end

-- A valid choice in a roll message: Reserve, Pass or a button in the list.
function M.isChoice(cfg, id)
  return id == "RES" or id == "PASS" or (M.button(cfg, id) ~= nil)
end

-- Top of the 1-N roll for a button (old saves fall back to the defaults).
function M.kindMax(cfg, kind)
  local b = M.button(cfg, kind)
  if b then return tonumber(b.roll) or 100 end
  cfg = cfg or M.defaults
  local key = (kind == "OS" and "osRoll") or (kind == "TM" and "tmRoll") or "msRoll"
  return tonumber(cfg[key]) or M.defaults[key]
end

-- What a plain /roll means: a range matching a button gives that button
-- (1-N or a set range like 69-420); any other range starting above 1 can
-- only be a weighted reserve roll. Else nil.
function M.kindForRange(cfg, lo, hi)
  if not (lo and hi) then return nil end
  for _, b in ipairs(M.buttons(cfg)) do
    local blo, bhi = M.rangeOf(b)
    if lo == blo and hi == bhi then return b.id end
  end
  if lo > 1 then return "RES" end
  return nil
end

-- Change a button's roll: n is "69" (1-69) or "69-420". Returns ok, reason.
-- A range must not be any reserve range, or a plain /roll would be misread.
function M.setKindMax(cfg, kind, n)
  local text = tostring(n or ""):gsub("%s", "")
  local lo, hi = text:match("^(%d+)%-(%d+)$")
  if lo then lo, hi = tonumber(lo), tonumber(hi) else lo, hi = 1, tonumber(text) end
  if not hi or hi ~= math.floor(hi) or hi < 2 or hi > 10000 or lo < 1 or lo >= hi then
    return false, "Use a whole number from 2 to 10000, or a range like 69-420."
  end
  if not M.button(cfg, kind) then return false, "No such button." end
  local show = lo == 1 and tostring(hi) or (lo .. "-" .. hi)
  for _, b in ipairs(M.buttons(cfg)) do
    local blo, bhi = M.rangeOf(b)
    if b.id ~= kind and blo == lo and bhi == hi then return false, "/roll " .. show .. " is already used for " .. b.label .. "." end
  end
  if lo > 1 then
    for w = 1, (tonumber(cfg.weekCap) or 6) do
      local rlo, rhi = M.rollRange(w, cfg)
      if rlo == lo and rhi == hi then return false, show .. " is the " .. w .. "-week reserve range." end
    end
  end
  local b = M.button({ buttons = own(cfg) }, kind)
  b.roll, b.min = hi, (lo > 1) and lo or nil
  local key = (kind == "MS" and "msRoll") or (kind == "OS" and "osRoll") or (kind == "TM" and "tmRoll")
  if key then cfg[key], cfg[key .. "Min"] = hi, (lo > 1) and lo or nil end
  return true
end

-- Rename a button: 1-12 characters, not used by another button.
function M.setLabel(cfg, id, text)
  text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if text == "" or #text > 12 or text:find("[|;]") then return false, "Use 1 to 12 characters." end
  if not M.button(cfg, id) then return false, "No such button." end
  for _, b in ipairs(M.buttons(cfg)) do
    if b.id ~= id and b.label:lower() == text:lower() then return false, text .. " is already a button." end
  end
  M.button({ buttons = own(cfg) }, id).label = text
  return true
end

-- What a win on this button counts as. The built-in MS button stays MS.
function M.setCounts(cfg, id, counts)
  if not COUNTS[counts] then return false, "Use MS, OS or TMog." end
  if id == "MS" and counts ~= "MS" then return false, "The MS button always counts as MS." end
  if not M.button(cfg, id) then return false, "No such button." end
  M.button({ buttons = own(cfg) }, id).counts = counts
  return true
end

-- Move a button up (-1) or down (+1). The list order is the rank order.
function M.moveButton(cfg, id, dir)
  local list = own(cfg)
  local _, i = M.button(cfg, id)
  local j = i and (i + dir)
  if not i or j < 1 or j > #list then return false, "Can't move it further." end
  list[i], list[j] = list[j], list[i]
  return true
end

-- A free /roll number: counts down from the lowest one in use.
local function freeRoll(cfg)
  local used, low = {}, 100
  for _, b in ipairs(M.buttons(cfg)) do
    local n = tonumber(b.roll) or 100
    used[n] = true
    if n < low and b.id ~= "BIOME" then low = n end
  end
  local n = low - 1
  while n >= 2 and used[n] do n = n - 1 end
  if n < 2 then n = 101 while used[n] do n = n + 1 end end
  return n
end

-- Add a button. preset "BIS" adds BiS (counts as MS) just above the MS
-- button; anything else adds a new button at the bottom. Returns ok, reason, id.
function M.addButton(cfg, preset)
  local list = own(cfg)
  if #list >= M.MAX_BUTTONS then return false, "Up to " .. M.MAX_BUTTONS .. " buttons." end
  if preset == "BIS" then
    if M.button(cfg, "BIS") then return false, "BiS is already a button." end
    local _, at = M.button(cfg, "MS")
    table.insert(list, at or 1, { id = "BIS", label = "BiS", roll = freeRoll(cfg), counts = "MS" })
    return true, nil, "BIS"
  end
  local n = 1
  while M.button(cfg, "C" .. n) do n = n + 1 end
  local label, k = "New", 1
  while true do
    local taken = false
    for _, b in ipairs(list) do if b.label:lower() == label:lower() then taken = true end end
    if not taken then break end
    k = k + 1
    label = "New " .. k
  end
  list[#list + 1] = { id = "C" .. n, label = label, roll = freeRoll(cfg), counts = "MS" }
  return true, nil, "C" .. n
end

function M.removeButton(cfg, id)
  if id == "MS" then return false, "The MS button can't be removed." end
  local list = own(cfg)
  local _, i = M.button(cfg, id)
  if not i then return false, "No such button." end
  table.remove(list, i)
  return true
end

----------------------------------------------------------------------
-- Item category: Armor (all armor, jewelry, shields, held-in-off-hand, relics)
-- versus Weapon/Trinket (damage weapons, ranged, trinkets).
----------------------------------------------------------------------
local CATEGORY = {}
local armor = { "HEAD", "NECK", "SHOULDER", "CHEST", "ROBE", "WAIST", "LEGS",
                "FEET", "WRIST", "HAND", "FINGER", "CLOAK", "SHIELD", "HOLDABLE", "RELIC" }
local weapon = { "WEAPON", "2HWEAPON", "WEAPONMAINHAND", "WEAPONOFFHAND",
                 "RANGED", "RANGEDRIGHT", "THROWN", "TRINKET" }
for _, v in ipairs(armor)  do CATEGORY["INVTYPE_" .. v] = "armor"  end
for _, v in ipairs(weapon) do CATEGORY["INVTYPE_" .. v] = "weapon" end

function M.categoryOf(equipLoc) return CATEGORY[equipLoc] end

----------------------------------------------------------------------
-- Weighted roll: bonus = 5n(n+1) - 10 for n weeks (n capped), which
-- reproduces 1-100, 20-120, 50-150, 90-190, 140-240, 200-300.
----------------------------------------------------------------------
function M.rollRange(weeks, cfg)
  cfg = cfg or M.defaults
  local n = math.min(math.max(weeks or 0, 0), cfg.weekCap)
  if n <= 1 then return 1, cfg.baseRoll end
  local bonus = 5 * n * (n + 1) - 10
  return math.max(1, bonus), cfg.baseRoll + bonus
end

----------------------------------------------------------------------
-- State
-- players[name] = { class="WARRIOR", spec="Arms" }  (an old saved "rank" field is ignored)
-- weeks[name][itemId]  = total weeks that item was locked as a reserve (never reduced)
-- spent[name][itemId]  = weeks already used up by a win or reset; effective = weeks - spent
-- active[name][itemId] = true if reserved for the current raid week
-- wins[name] = { msArmor=0, msWeapon=0, reserve=0 }
----------------------------------------------------------------------
local function newWins()
  return { msArmor = 0, msWeapon = 0, reserve = 0, os = 0, tm = 0 }
end

function M.newState(overrides)
  local cfg = {}
  for k, v in pairs(M.defaults) do cfg[k] = v end
  if overrides then for k, v in pairs(overrides) do cfg[k] = v end end
  return { cfg = cfg, players = {}, weeks = {}, active = {}, wins = {}, counted = {}, currentWeek = nil,
           spent = {}, archive = {}, log = {}, drops = {}, nextDropId = 0, dropClears = {} }
end

function M.addPlayer(state, name, info)
  state.players[name] = info
  state.wins[name]    = state.wins[name]  or newWins()
  state.weeks[name]   = state.weeks[name] or {}
  state.spent[name]   = state.spent[name] or {}
end

-- Weeks that currently count for a player's reserve on an item.
function M.weeksFor(state, name, itemId)
  local total = (state.weeks[name] and state.weeks[name][itemId]) or 0
  local spent = (state.spent[name] and state.spent[name][itemId]) or 0
  return math.max(total - spent, 0)
end

-- Set how many weeks count for a player's item (what weeksFor returns), 0-99.
-- Spent weeks stay in the history: the total becomes spent + n.
-- Returns the old and new count, or nil and why.
function M.setWeeks(state, name, itemId, n)
  n = tonumber(n)
  itemId = tonumber(itemId)
  if not (name and state.players[name]) then return nil, "Unknown player." end
  if not itemId then return nil, "Unknown item." end
  if not n then return nil, "Enter a number." end
  n = math.max(0, math.min(99, math.floor(n)))
  local old = M.weeksFor(state, name, itemId)
  local spent = (state.spent[name] and state.spent[name][itemId]) or 0
  state.weeks[name] = state.weeks[name] or {}
  local total = spent + n
  state.weeks[name][itemId] = (total > 0) and total or nil
  return old, n
end

-- Lock reserves for a raid week. reserves[name] = { itemId, itemId }.
-- A player in the list gets this week's reserves replaced by the list (so a swap
-- before the deadline sticks); players not in the list keep what they had, so a
-- second signup in the same week adds to the first. An item dropped this week
-- gives back the week it was counted; each player/item counts at most once a week.
-- Returns changed (bool) and a list of { name, added = {ids}, removed = {ids} }.
function M.lockWeek(state, weekId, reserves)
  if state.currentWeek ~= weekId then
    state.active, state.counted, state.currentWeek = {}, {}, weekId
  end
  local cap = state.cfg.reservesPerPlayer or 2
  local changes = {}
  local names = {}
  for name in pairs(reserves) do names[#names + 1] = name end
  table.sort(names)
  for _, name in ipairs(names) do
    local items = reserves[name]
    local old = state.active[name] or {}
    state.counted[name] = state.counted[name] or {}
    state.weeks[name] = state.weeks[name] or {}
    local want, n = {}, 0
    for _, id in ipairs(items) do
      if not want[id] and n < cap then want[id] = true n = n + 1 end
    end
    local added, removed = {}, {}
    for id in pairs(old) do
      if not want[id] then
        removed[#removed + 1] = id
        if state.counted[name][id] then
          state.counted[name][id] = nil
          local w = (state.weeks[name][id] or 0) - 1
          state.weeks[name][id] = (w > 0) and w or nil
        end
      end
    end
    for id in pairs(want) do
      if not old[id] then added[#added + 1] = id end
      if not state.counted[name][id] then
        state.counted[name][id] = true
        state.weeks[name][id] = (state.weeks[name][id] or 0) + 1
      end
    end
    state.active[name] = want
    if #added > 0 or #removed > 0 then
      table.sort(added) table.sort(removed)
      changes[#changes + 1] = { name = name, added = added, removed = removed }
    end
  end
  return #changes > 0, changes
end

-- kind: "RESERVE", "MS", "OS" or "TM" (transmog: counted, never capped, never uses weeks). A win uses up that item's weeks but never
-- deletes them: the total stays in weeks[][] and the win is logged with the
-- weeks it consumed. opts.skipWins = true records a prior-week fix without touching current-week wins (while still spending reserve weeks).
function M.recordWin(state, name, item, kind, note, opts)
  opts = opts or {}
  local w = state.wins[name]
  local used = M.weeksFor(state, name, item.id)
  if not opts.skipWins then
    if kind == "RESERVE" then
      w.reserve = w.reserve + 1
    elseif kind == "MS" then
      local field = (item.category == "armor") and "msArmor" or "msWeapon"
      w[field] = w[field] + 1
    elseif kind == "OS" then
      w.os = (w.os or 0) + 1
    elseif kind == "TM" then
      w.tm = (w.tm or 0) + 1
    end
  end
  if state.cfg.consumeWeeksOnWin and used > 0 and kind ~= "TM" and kind ~= "DE" then
    state.spent[name] = state.spent[name] or {}
    state.spent[name][item.id] = (state.spent[name][item.id] or 0) + used
  end
  state.log[#state.log + 1] = { type = "win", name = name, item = item.id,
                                kind = kind, weeks = used, note = note }
end

-- Officer-controlled reset. names = list of players, or nil for everyone.
-- opts = { wins = true, weeks = true, label = "Tier 16 start" }.
-- Nothing is deleted: each player's wins and effective weeks are archived first,
-- wins are zeroed, and weeks are marked used (the full totals stay in weeks[][]).
function M.reset(state, names, opts)
  opts = opts or { wins = true, weeks = true }
  local targets = names
  if not targets then
    targets = {}
    for n in pairs(state.players) do targets[#targets + 1] = n end
  end
  for _, name in ipairs(targets) do
    if state.players[name] then
      local snap = { name = name, label = opts.label, wins = {}, weeks = {} }
      for k, v in pairs(state.wins[name]) do snap.wins[k] = v end
      for id in pairs(state.weeks[name] or {}) do snap.weeks[id] = M.weeksFor(state, name, id) end
      state.archive[#state.archive + 1] = snap
      if opts.wins then state.wins[name] = newWins() end
      if opts.weeks then
        state.spent[name] = state.spent[name] or {}
        for id, total in pairs(state.weeks[name] or {}) do state.spent[name][id] = total end
      end
    end
  end
end

-- Roster editing (Dec 21). Removing a player (left the guild) takes them off
-- the roster with their weeks, wins and this week's reserves; a snapshot goes
-- to the archive first and their awards stay in the log.
local PER_PLAYER = { "players", "wins", "weeks", "spent", "active", "counted" }

function M.removePlayer(state, name, label)
  if not state.players[name] then return false end
  local snap = { name = name, label = label or "Removed", removed = true,
                 class = state.players[name].class, wins = {}, weeks = {} }
  for k, v in pairs(state.wins[name] or {}) do snap.wins[k] = v end
  for id in pairs(state.weeks[name] or {}) do snap.weeks[id] = M.weeksFor(state, name, id) end
  state.archive[#state.archive + 1] = snap
  for _, k in ipairs(PER_PLAYER) do if state[k] then state[k][name] = nil end end
  return true
end

-- Rename a player (a character rename, a typo from an import): everything
-- they have moves with them, awards and trade records included. Refused if the new name is taken.
function M.renamePlayer(state, old, new)
  if not state.players[old] then return false, "not on the roster" end
  if old == new then return true end
  if state.players[new] then return false, new .. " is already on the roster" end
  for _, k in ipairs(PER_PLAYER) do
    if state[k] then state[k][new], state[k][old] = state[k][old], nil end
  end
  for _, e in ipairs(state.log or {}) do
    if e.name == old then e.name = new end
    if type(e.rolls) == "table" then
      for _, r in ipairs(e.rolls) do if r.n == old then r.n = new end end
    end
  end
  for _, t in ipairs(state.trades or {}) do
    if t.from == old then t.from = new end
    if t.to == old then t.to = new end
  end
  for _, d in ipairs(state.drops or {}) do
    if d.auto == old then d.auto = new end
  end
  return true
end

-- Convenience: reset everyone and clear the current week's locks.
function M.newTier(state, opts)
  state.active, state.counted, state.currentWeek = {}, {}, nil
  M.reset(state, nil, opts)
end

----------------------------------------------------------------------
-- Prio matching. item.prio = { {"ROGUE:Combat", "MAGE"}, {"HUNTER"} }
-- Each inner list is one prio tier (equal priority); earlier tiers win.
-- Loot ranks (Tsunami, Hawaiian, Dabber, Stoner/trial) were removed on Dec 19:
-- everyone rolls the same. An old "Team Rank" prio entry gives nobody prio.
----------------------------------------------------------------------
local function matches(p, entry)
  local class, spec = entry:match("^([^:]+):?(.*)$")
  if class:upper() ~= (p.class or ""):upper() then return false end
  if spec ~= "" and spec:lower() ~= (p.spec or ""):lower() then return false end
  return true
end

-- item.skip[name] = true removes a player from prio for this item (for example, they
-- already wear something as good). They can still roll MS or OS.
local function prioTier(cfg, item, p, name)
  if name and item.skip and item.skip[name] then return nil end
  for i, tier in ipairs(item.prio or {}) do
    for _, entry in ipairs(tier) do
      if matches(p, entry) then return i end
    end
  end
  return nil
end

----------------------------------------------------------------------
-- Applying Gargul awards. Gargul records who won what; the addon applies those
-- wins to its own weeks and caps data.
----------------------------------------------------------------------
-- rollType is "MS", "OS" or "TM" (true counts as OS, false as MS). A MS win is a
-- RESERVE win if it came off an active, in-prio reserve under the reserve-win cap.
function M.classifyWin(state, name, item, rollType)
  if rollType == "TM" then return "TM" end
  if rollType == "OS" or rollType == true then return "OS" end
  local p = state.players[name]
  local reserved = state.active[name] and state.active[name][item.id]
  if p and reserved and (not state.cfg.prioEnabled or prioTier(state.cfg, item, p, name))
     and state.wins[name].reserve < state.cfg.maxReserveWins then
    return "RESERVE"
  end
  return "MS"
end

-- Apply one award. awardId (Gargul's CSV "id" column) makes re-imports harmless.
-- Returns the win kind, or nil plus a reason if it was skipped.
function M.applyAward(state, awardId, name, item, offspec, note)
  if not state.wins[name] then return nil, "unknown player" end
  state.applied = state.applied or {}
  if awardId and state.applied[awardId] then return nil, "duplicate" end
  local kind = M.classifyWin(state, name, item, offspec)
  M.recordWin(state, name, item, kind, note)
  if awardId then state.applied[awardId] = true end
  return kind
end

----------------------------------------------------------------------
-- Evaluate a dropped item. present = { names }; interest[name] = "RES"|"MS"|"OS"|"TM"|"PASS".
-- Returns stages in roll order. Everyone in a stage rolls together; the next
-- stage only gets the item if everyone in earlier stages passes.
----------------------------------------------------------------------
function M.evaluate(state, item, present, interest)
  local cfg = state.cfg
  interest = interest or {}
  local capField = (item.category == "armor") and "msArmor" or "msWeapon"
  local capMax   = (item.category == "armor") and cfg.maxMsArmorWins or cfg.maxMsWeaponWins
  local stages, byKey = {}, {}
  -- each button ranks at 300 + 10 * its place in the list. A main spec +1 player
  -- waits behind every MS button, ahead of off spec.
  local buttons = M.buttons(cfg)
  local lastMS, lastNonTM = 1, 1
  for i, b in ipairs(buttons) do
    if (b.counts or "MS") == "MS" then lastMS = i end
    if b.counts ~= "TM" then lastNonTM = i end
  end
  local capBase = 300 + 10 * lastMS + 5
  -- an off spec +1 player rolls after everyone else who rolls off spec, on any off
  -- spec button (OS, Biome)
  local osCapBase = 300 + 10 * lastNonTM + 6
  local osCapMax = tonumber(cfg.maxOsWins) or 1

  local function add(key, label, entry, counts)
    local s = byKey[key]
    if not s then
      s = { key = key, label = label, players = {}, counts = counts }
      byKey[key] = s
      stages[#stages + 1] = s
    end
    s.players[#s.players + 1] = entry
  end

  for _, name in ipairs(present) do
    -- someone not on the roster (never reserved) rolls with no wins
    local p = state.players[name] or { guest = true }
    local want = interest[name] or "MS"
    if want ~= "PASS" then
      local w        = state.wins[name] or newWins()
      -- with prio off nobody has a prio tier, and every reserve may use the reserve stage
      local prioOn   = cfg.prioEnabled
      local tier     = prioOn and prioTier(cfg, item, p, name) or nil
      local reserved = state.active[name] and state.active[name][item.id]
      local weeks    = math.max(M.weeksFor(state, name, item.id), 1)
      local capped   = w[capField] >= capMax
      -- "RES" is the Reserve button: the weighted roll. Plain MS is always 1-100.
      local useReserve = (want == "RES") and reserved
      local reserveAllowed = (not prioOn) or tier
      local reserveOK = useReserve and reserveAllowed and w.reserve < cfg.maxReserveWins
      local notes = {}

      if useReserve and not reserveAllowed then notes[#notes + 1] = "reserve ignored (not in prio)" end
      if useReserve and reserveAllowed and not reserveOK then notes[#notes + 1] = "reserve cap reached" end

      -- the button they chose; Reserve that can't use the reserve stage, or an
      -- unknown choice, rolls with the MS button
      local b, bi = M.button(cfg, want)
      if not b or want == "RES" then b, bi = M.button(cfg, "MS") end
      if not b then b, bi = { id = "MS", label = "MS", roll = 100, counts = "MS" }, 1 end
      local counts = b.counts or "MS"
      local blo, bhi = M.rangeOf(b)
      local key = 300 + 10 * bi

      if reserveOK then
        local lo, hi = M.rollRange(weeks, cfg)
        add(100, prioOn and "Reserve (in prio)" or "Reserve",
            { name = name, min = lo, max = hi, weeks = weeks, notes = notes })
      elseif counts == "TM" then
        -- transmog has no cap and never uses weeks
        add(key, b.label, { name = name, min = blo, max = bhi, notes = notes }, "TM")
      elseif counts == "OS" and osCapMax > 0 and (w.os or 0) >= osCapMax then
        notes[#notes + 1] = "+" .. ((w.os or 0) - osCapMax + 1) .. " off spec"
        -- a stage per button: OS and Biome roll different ranges, so they can't share one
        add(math.max(osCapBase, capBase + 1) + bi * 0.001, "+1 capped " .. b.label, { name = name, min = blo, max = bhi, notes = notes }, "OS")
      elseif counts == "OS" then
        if reserved and cfg.osReservesFirst then
          -- reserving only moves them ahead of plain OS on the same button
          add(key, b.label .. " reserve",
              { name = name, min = blo, max = bhi, weeks = weeks, notes = notes }, "OS")
        else
          add(key + 1, b.label, { name = name, min = blo, max = bhi, notes = notes }, "OS")
        end
      else
        -- MS buttons roll 1-N. A Reserve that can't use the reserve stage (2 reserve
        -- wins already, or not in prio) is a plain MS roll: the weighted range only
        -- counts while the reserve does (Brenden, Dec 22, guild loot rules).
        local mlo, mhi = blo, bhi
        if capped then
          notes[#notes + 1] = "+" .. (w[capField] - capMax + 1) .. " " .. item.category
          add(capBase + (tier or 9) * 0.1 + bi * 0.001, "+1 capped " .. b.label,
              { name = name, min = mlo, max = mhi, notes = notes }, "MS")
        elseif tier then
          add(200 + tier + bi * 0.01, "Prio " .. b.label .. " tier " .. tier,
              { name = name, min = mlo, max = mhi, notes = notes }, "MS")
        else
          add(key, b.label, { name = name, min = mlo, max = mhi, notes = notes }, "MS")
        end
      end
    end
  end

  table.sort(stages, function(a, b) return a.key < b.key end)
  return { item = item, stages = stages }
end

-- Check a roll against what the player should have rolled. result comes from
-- evaluate; min/max come from the system roll message ("X rolls N (min-max)").
-- openStage (optional) is the stage officers have opened for rolling.
-- Returns ok, expectedMin, expectedMax, reason.
function M.validateRoll(result, name, min, max, openStage)
  for i, stage in ipairs(result.stages) do
    for _, e in ipairs(stage.players) do
      if e.name == name then
        if openStage and i > openStage then return false, e.min, e.max, "rolled out of turn" end
        if min ~= e.min or max ~= e.max then return false, e.min, e.max, "wrong range" end
        return true, e.min, e.max
      end
    end
  end
  return false, nil, nil, "not eligible"
end

function M.format(result)
  local out = { ("%s [%s]"):format(result.item.name or result.item.id, result.item.category) }
  for i, s in ipairs(result.stages) do
    local names = {}
    for _, e in ipairs(s.players) do
      local n = ("%s %d-%d"):format(e.name, e.min, e.max)
      if #e.notes > 0 then n = n .. " (" .. table.concat(e.notes, ", ") .. ")" end
      names[#names + 1] = n
    end
    out[#out + 1] = ("  %d. %s: %s"):format(i, s.label, table.concat(names, "; "))
  end
  return table.concat(out, "\n")
end

PEL.Rules = M
