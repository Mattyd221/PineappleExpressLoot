-- Softres.lua: decode and import a Softres.it export string.
-- Format (confirmed in game): base64 -> zlib -> JSON with metadata and softreserves.
local _, PEL = ...
PEL = PEL or (_G.PEL_TEST or {})
local R, U = PEL.Rules, PEL.Util

local S = {}
PEL.Softres = S

function S.decode(text)
  local raw, err = U.b64decode(text)
  if not raw then return nil, err end
  local lib = LibStub("LibDeflate")
  local json = lib:DecompressZlib(raw)
  if not json then return nil, "not a Softres.it export (could not decompress)" end
  local doc, jerr = U.jsonDecode(json)
  if not doc then return nil, jerr end
  if type(doc.softreserves) ~= "table" then return nil, "no softreserves in this export" end
  return doc
end

-- One reserve list per player: reserves[name] = { itemId, ... } in the order they were picked.
function S.reserves(doc)
  local out, classes = {}, {}
  for _, p in ipairs(doc.softreserves or {}) do
    local items = {}
    for _, it in ipairs(p.items or {}) do items[#items + 1] = it end
    table.sort(items, function(a, b) return (a.order or 0) < (b.order or 0) end)
    local ids = {}
    for _, it in ipairs(items) do
      local id = tonumber(it.id)
      if id then ids[#ids + 1] = id end
    end
    if p.name and p.name ~= "" then
      out[p.name] = ids
      classes[p.name] = (p.class or ""):upper()
    end
  end
  return out, classes
end

function S.summary(doc)
  local reserves = S.reserves(doc)
  local players, count = 0, 0
  for _, ids in pairs(reserves) do
    players = players + 1
    count = count + #ids
  end
  local meta = doc.metadata or {}
  local instances = {}
  for _, i in ipairs(meta.instances or {}) do instances[#instances + 1] = tostring(i) end
  return { players = players, reserves = count, instances = instances, locked = meta.lockedAt ~= nil and meta.lockedAt ~= U.null }
end

-- The master looter imports in a group. While the group has no master looter yet, an
-- officer can, so reserves are ready before loot is set up. Outside a group: officers.
function S.canImport()
  if PEL.Awards and PEL.Awards.canEdit and PEL.Awards.canEdit() then return true end
  return ((IsInGroup and IsInGroup()) and PEL:IsOfficer() and not PEL:GroupHasMasterLooter()) and true or false
end

-- Add new players to the roster and count the reserves for the current raid week.
-- Returns result table, or nil and an error. Importing the same week twice is harmless.
function S.import(doc, weekId)
  local grouped = IsInGroup and IsInGroup()
  if grouped and not S.canImport() then
    PEL:Print("Only the master looter can import soft reserves. If the group has none, an officer can.")
    return nil, "not master looter"
  end
  local state = PEL.state
  local reserves, classes = S.reserves(doc)
  local added = {}
  local mapped = {}
  for name, ids in pairs(reserves) do
    local canon = PEL:Canonical(name)
    if not state.players[canon] then
      R.addPlayer(state, canon, { class = classes[name] })
      added[#added + 1] = canon
    elseif (classes[name] or "") ~= "" and (state.players[canon].class or "") == "" then
      state.players[canon].class = classes[name]
    end
    mapped[canon] = ids
  end
  PEL:BuildNameIndex()
  if not weekId then
    weekId = U.weekId()
    -- the coming week, if a version before 1.0.33 already started it (see A.RollWeek)
    local coming = U.weekId(time() + 7 * 86400)
    if state.currentWeek == coming then weekId = coming end
  end
  local changed, changes = R.lockWeek(state, weekId, mapped)
  table.sort(added)
  local swapped = {}
  for _, c in ipairs(changes) do
    if #c.removed > 0 then swapped[#swapped + 1] = c.name end
  end
  PEL:Audit("softres_import", { week = weekId, players = #added, changed = changed, swapped = swapped })
  PEL:Fire("DATA")
  if grouped and not PEL:GroupHasMasterLooter() then
    -- nobody shares yet: count this as a change, so whoever becomes master looter with
    -- older data is told about this copy instead of overwriting it
    if changed or #added > 0 then
      state.rev = (tonumber(state.rev) or 0) + 1
      state.revAt = time()
    end
    PEL:Print("Reserves imported on this computer only. The raid gets them once you're set as master looter.")
  end
  return { week = weekId, changed = changed, added = added, changes = changes, swapped = swapped }
end
