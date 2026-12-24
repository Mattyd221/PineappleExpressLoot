-- Sync.lua: export the addon's data as a string (for the website) and import one
-- (from the website or another officer). Nothing is merged automatically: every
-- difference becomes a conflict row and an officer picks mine or theirs.
-- String format: "PXL1:" + EncodeForPrint(CompressDeflate(JSON)).
local _, PEL = ...
PEL = PEL or (_G.PEL_TEST or {})
local R, U = PEL.Rules, PEL.Util

local S = {}
PEL.Sync = S

local PREFIX = "PXL1:"
local WIN_FIELDS = { "msArmor", "msWeapon", "reserve", "os", "tm" }
local ITEM_MAPS = { "weeks", "spent", "active", "counted" }  -- name -> itemId -> value

----------------------------------------------------------------------
-- Export
----------------------------------------------------------------------
-- Names of the items in the data, so the website can show them. Only names the
-- game has already told us are included.
local function itemNames()
  local out, st = {}, PEL.state
  local ids = {}
  for _, m in ipairs({ st.active, st.weeks, st.spent }) do
    for _, per in pairs(m or {}) do for id in pairs(per) do ids[tonumber(id) or id] = true end end
  end
  for _, e in ipairs(st.log or {}) do if e.item then ids[e.item] = true end end
  for _, e in ipairs(st.drops or {}) do if e.item then ids[e.item] = true end end
  for id in pairs(st.prio or {}) do ids[tonumber(id) or id] = true end
  if PEL.Roll and PEL.Roll.info then
    for id in pairs(ids) do
      local ok, info = pcall(PEL.Roll.info, id, true)
      if ok and info and info.name then out[tostring(id)] = info.name end
    end
  end
  return out
end

-- Exporting changes nothing, so any officer can, in a group or not. Importing
-- follows the awards rule: the master looter, or an officer outside a group.
function S.canExport() return PEL:CanManage() and true or false end
function S.canImport() return PEL.Awards.canEdit() end

function S.snapshot()
  local st = PEL.state
  if PEL.Bis and PEL.Bis.cfg then PEL.Bis.cfg() end   -- fill defaults first so copies compare equal
  return {
    items = itemNames(),
    format = 1,
    rev = tonumber(st.rev) or 0,
    revAt = tonumber(st.revAt) or 0,
    exportedAt = time(),
    exportedBy = PEL:Me(),
    cfg = st.cfg,
    currentWeek = st.currentWeek,
    winsWeek = st.winsWeek,
    players = st.players,
    wins = st.wins,
    weeks = st.weeks,
    spent = st.spent,
    active = st.active,
    counted = st.counted,
    applied = st.applied or {},
    nextId = st.nextId or 0,
    nextDropId = st.nextDropId or 0,
    log = U.array(st.log),
    archive = U.array(st.archive),
    trades = U.array(st.trades or {}),
    drops = U.array(st.drops or {}),
    dropClears = st.dropClears or {},
    prio = st.prio or {},
    bis = U.array(st.bis or {}),
    bisCfg = st.bisCfg or { maxRank = 3, bySpec = false },
  }
end

function S.export()
  local json = U.jsonEncode(S.snapshot())
  local lib = LibStub("LibDeflate")
  return PREFIX .. lib:EncodeForPrint(lib:CompressDeflate(json))
end

----------------------------------------------------------------------
-- Import: parse, diff, apply
----------------------------------------------------------------------
local function numericKeys(t)
  local out = {}
  for name, items in pairs(t or {}) do
    out[name] = {}
    if type(items) == "table" then
      for k, v in pairs(items) do out[name][tonumber(k) or k] = v end
    end
  end
  return out
end

function S.parse(text)
  text = (text or ""):gsub("%s+", "")
  if text:sub(1, #PREFIX) ~= PREFIX then return nil, "not a Pineapple export (should start with " .. PREFIX .. ")" end
  local lib = LibStub("LibDeflate")
  local packed = lib:DecodeForPrint(text:sub(#PREFIX + 1))
  if not packed then return nil, "could not decode the string (was it cut off?)" end
  local json = lib:DecompressDeflate(packed)
  if not json then return nil, "could not decompress the string" end
  local doc, err = U.jsonDecode(json)
  if not doc then return nil, err end
  return S.normalizeDoc(doc)
end

local function stripNull(v, seen)
  if v == U.null then return nil end
  if type(v) ~= "table" then return v end
  seen = seen or {}
  if seen[v] then return v end
  seen[v] = true
  for k, val0 in pairs(v) do
    if val0 == U.null then
      v[k] = nil
    elseif type(val0) == "table" then
      stripNull(val0, seen)
    end
  end
  return v
end

-- Shared by the import box and live updates: fixes key types and strips JSON nulls.
function S.normalizeDoc(doc)
  if type(doc) ~= "table" or type(doc.players) ~= "table" then return nil, "no players in this export" end
  stripNull(doc)
  for _, m in ipairs(ITEM_MAPS) do doc[m] = numericKeys(doc[m]) end
  doc.wins = doc.wins or {}
  local pr = {}
  for k, v in pairs(doc.prio or {}) do pr[tonumber(k) or k] = v end
  doc.prio = pr
  for _, k in ipairs({ "log", "archive", "trades", "drops", "bis" }) do if type(doc[k]) ~= "table" then doc[k] = {} end end
  if type(doc.dropClears) ~= "table" then doc.dropClears = {} end
  return doc
end

local function val(v) if v == nil or v == U.null then return nil end return v end

local function label(player, path) return player .. " · " .. path end

-- Format a player's active reserve set as sorted item ids ("101, 202" or "—").
local function activeText(map)
  local ids = {}
  for id, on in pairs(map or {}) do if val(on) then ids[#ids + 1] = tonumber(id) or id end end
  table.sort(ids)
  if #ids == 0 then return "—" end
  local out = {}
  for i, id in ipairs(ids) do out[i] = tostring(id) end
  return table.concat(out, ", ")
end

-- Compare the document with local data. Returns { new = {names}, conflicts = {...}, logAdds = n, dropAdds = n }.
function S.diff(doc)
  local st = PEL.state
  local d = { new = {}, conflicts = {}, logAdds = 0, dropAdds = 0, exportedAt = doc.exportedAt, exportedBy = doc.exportedBy }
  local function conflict(player, kind, field, mine, theirs, text, extra)
    if mine ~= theirs then
      local c = { player = player, kind = kind, field = field, mine = mine, theirs = theirs,
                  text = label(player, text), choice = nil }
      if extra then for k, v in pairs(extra) do c[k] = v end end
      d.conflicts[#d.conflicts + 1] = c
    end
  end
  for _, wkField in ipairs({ "currentWeek", "winsWeek" }) do
    local tw = val(doc[wkField])
    local mw = val(st[wkField])
    if tw ~= nil and mw ~= tw then
      conflict("Week", "meta", wkField, mw or "—", tw, wkField)
    end
  end
  for _, name in ipairs(U.sortedKeys(doc.players)) do
    local theirs = doc.players[name]
    local mine = st.players[name]
    if not mine then
      d.new[#d.new + 1] = name
    else
      conflict(name, "player", "class", mine.class, val(theirs.class), "class")
      local tw, mw = doc.wins[name] or {}, st.wins[name] or {}
      for _, f in ipairs(WIN_FIELDS) do
        conflict(name, "wins", f, val(mw[f]) or 0, val(tw[f]) or 0, "wins " .. f)
      end
      for _, m in ipairs({ "weeks", "spent" }) do
        local mm, tm = (st[m][name] or {}), (doc[m][name] or {})
        local seen = {}
        for id in pairs(mm) do seen[id] = true end
        for id in pairs(tm) do seen[id] = true end
        local ids = {}
        for id in pairs(seen) do ids[#ids + 1] = id end
        table.sort(ids)
        for _, id in ipairs(ids) do
          conflict(name, m, id, val(mm[id]) or 0, val(tm[id]) or 0, m .. " item " .. id)
        end
      end
      local ma, ta = activeText(st.active and st.active[name]), activeText(doc.active and doc.active[name])
      if ma ~= ta then
        conflict(name, "active", "active", ma, ta, "active reserves", {
          entry = doc.active and doc.active[name] or {},
          counted = doc.counted and doc.counted[name] or {},
        })
      end
    end
  end
  -- Prio per item
  do
    local mineP, theirP = st.prio or {}, doc.prio or {}
    local ids, seen = {}, {}
    for id in pairs(mineP) do seen[id] = true end
    for id in pairs(theirP) do seen[id] = true end
    for id in pairs(seen) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
      local m = mineP[id] and PEL.Prio.format(mineP[id]) or "—"
      local t = theirP[id] and PEL.Prio.format(theirP[id]) or "—"
      if m ~= t then
        d.conflicts[#d.conflicts + 1] = { player = "item " .. id, kind = "prio", field = id, mine = m, theirs = t,
                                          entry = theirP[id], text = "prio · item " .. id }
      end
    end
  end
  -- BiS lists and their settings: compared as a whole
  do
    local function sig(list)
      local sum = 0
      for _, e in ipairs(list or {}) do sum = (sum + (e.id or 0) * (e.r or 1) + #(e.c or "") * 7 + #(e.s or "") * 13) % 1000000007 end
      return #(list or {}) .. " rows #" .. sum
    end
    local m, t = sig(st.bis), sig(doc.bis)
    if m ~= t then
      d.conflicts[#d.conflicts + 1] = { player = "BiS lists", kind = "bis", field = "bis", mine = m, theirs = t,
                                        entry = doc.bis or {}, text = "BiS lists (all rows)" }
    end
    local mc, tc = PEL.Bis.cfg(), doc.bisCfg or {}
    local normTc = { maxRank = val(tc.maxRank) or 3, bySpec = val(tc.bySpec) and true or false, gear = val(tc.gear) ~= false }
    local function cs(c) return "rank<=" .. tostring(c.maxRank) .. (c.bySpec and " by spec" or " by class") .. (c.gear == false and ", gear off" or ", gear on") end
    if cs(mc) ~= cs(normTc) then
      d.conflicts[#d.conflicts + 1] = { player = "BiS settings", kind = "bisCfg", field = "bisCfg", mine = cs(mc),
                                        theirs = cs(normTc), entry = normTc, text = "BiS settings" }
    end
  end
  -- Log entries missing here (matched by stable uid when present, else content signature
  -- without cross-matching distinct uids) + void state diffs (independent of local id).
  local function hasUid(e) return type(e.uid) == "string" and e.uid ~= "" end
  local function isVoid(e) return val(e and e.void) and true or false end
  local function entrySig(e)
    if e.type == "adjust" then
      return table.concat({ tostring(e.t), tostring(e.name), tostring(e.field), tostring(e.from), tostring(e.to), "adjust" }, "|")
    end
    return table.concat({ tostring(e.t), tostring(e.name), tostring(e.item), tostring(e.kind), tostring(e.type) }, "|")
  end
  local byUid, bySig, used, matched = {}, {}, {}, {}
  for _, e in ipairs(st.log) do
    if hasUid(e) then byUid[e.uid] = e end
    local k = entrySig(e)
    bySig[k] = bySig[k] or {}
    bySig[k][#bySig[k] + 1] = e
  end
  local incLog = doc.log or {}
  for i, e in ipairs(incLog) do
    if hasUid(e) and byUid[e.uid] and not used[byUid[e.uid]] then
      matched[i] = byUid[e.uid]
      used[byUid[e.uid]] = true
    end
  end
  for i, e in ipairs(incLog) do
    if not matched[i] then
      local list = bySig[entrySig(e)]
      if list then
        for _, cand in ipairs(list) do
          if not used[cand] and (not hasUid(e) or not hasUid(cand)) then
            matched[i] = cand
            used[cand] = true
            break
          end
        end
      end
    end
  end
  for i, e in ipairs(incLog) do
    local cur = matched[i]
    if not cur then
      d.logAdds = d.logAdds + 1
    else
      local mv, tv = isVoid(cur), isVoid(e)
      if mv ~= tv then
        local k = entrySig(e)
        local vk = hasUid(e) and e.uid or (tostring(cur.id or "") .. "|" .. k)
        conflict(tostring(e.name or "award"), "void", vk, mv and "void" or "active", tv and "void" or "active",
          "award " .. tostring(e.item or ""), { entry = cur, voidVal = tv })
      end
    end
  end
  local haveDrop = {}
  local uidOf = (PEL.Drops and PEL.Drops.uidOf) or function(x)
    return table.concat({ tostring(x.id or ""), tostring(x.t), tostring(x.zone), tostring(x.boss), tostring(x.item), tostring(x.qty or 1) }, "|")
  end
  local isCleared = (PEL.Drops and PEL.Drops.isCleared) or function() return false end
  local clears = {}
  for k, ts in pairs(st.dropClears or {}) do if type(ts) == "number" then clears[k] = ts end end
  for k, ts in pairs(doc.dropClears or {}) do if type(ts) == "number" then clears[k] = math.max(clears[k] or 0, ts) end end
  for _, x in ipairs(st.drops or {}) do haveDrop[uidOf(x)] = true end
  for _, x in ipairs(doc.drops or {}) do
    if not haveDrop[uidOf(x)] and not isCleared(x, clears) then d.dropAdds = d.dropAdds + 1 end
  end
  return d
end

function S.resolveAll(d, choice)
  for _, c in ipairs(d.conflicts) do c.choice = choice end
end

-- Past winners only: remember who won what from a website export, for "won before"
-- on a roll. Nothing else changes: no roster, weeks, wins or +1s. Kept on this
-- computer (not in the shared data), so a long history never slows raid sharing.
function S.addHistory(doc)
  if not S.canExport() then return false, "officers only" end
  PEL.db.history = PEL.db.history or {}
  local have, added = {}, 0
  local function sig(e) return U.fullKey(e.name or "") .. "|" .. tostring(e.item) .. "|" .. tostring(e.t) end
  for _, e in ipairs(PEL.db.history) do have[sig(e)] = true end
  for _, e in ipairs(PEL.state.log or {}) do if e.type == "win" then have[sig(e)] = true end end
  for _, e in ipairs(doc.log or {}) do
    if e.type == "win" and not val(e.void) and e.kind ~= "DE" and type(e.name) == "string" and tonumber(e.item) and not have[sig(e)] then
      have[sig(e)] = true
      added = added + 1
      PEL.db.history[#PEL.db.history + 1] = { name = e.name, item = tonumber(e.item), t = tonumber(e.t), kind = e.kind }
    end
  end
  PEL:Audit("history_add", { from = doc.exportedBy, added = added })
  PEL:Fire("HISTORY")
  return true, added
end
function S.clearHistory() PEL.db.history = nil PEL:Fire("HISTORY") end
function S.historyCount() return #((PEL.db and PEL.db.history) or {}) end

function S.unresolved(d)
  local n = 0
  for _, c in ipairs(d.conflicts) do if not c.choice then n = n + 1 end end
  return n
end

-- Apply an import. Requires every conflict to have a choice. New players and
-- unseen log entries are added; conflicts follow the officer's choices.
function S.apply(doc, d)
  if not S.canImport() then PEL:Print("Only the master looter, or an officer outside a group, can import data.") return false, "not master looter" end
  if S.unresolved(d) > 0 then return false, "unresolved" end
  local st = PEL.state
  for _, name in ipairs(d.new) do
    local p = doc.players[name]
    R.addPlayer(st, name, { class = val(p.class), spec = val(p.spec) })
    for k, v in pairs(doc.wins[name] or {}) do if v ~= U.null then st.wins[name][k] = v end end
    for _, m in ipairs(ITEM_MAPS) do
      st[m][name] = st[m][name] or {}
      for id, v in pairs(doc[m][name] or {}) do if v ~= U.null then st[m][name][id] = v end end
    end
  end
  local taken = 0
  for _, c in ipairs(d.conflicts) do
    if c.choice == "theirs" then
      taken = taken + 1
      if c.kind == "meta" then
        st[c.field] = c.theirs
      elseif c.kind == "active" then
        st.active = st.active or {}
        st.counted = st.counted or {}
        local act, cnt = {}, {}
        for id, on in pairs(c.entry or {}) do if on and on ~= U.null then act[id] = true end end
        for id, on in pairs(c.counted or {}) do if on and on ~= U.null then cnt[id] = true end end
        for id in pairs(act) do cnt[id] = true end
        st.active[c.player] = act
        st.counted[c.player] = cnt
      elseif c.kind == "void" then
        if c.entry then c.entry.void = c.voidVal and true or nil end
      elseif c.kind == "bis" then
        st.bis = stripNull(c.entry)
      elseif c.kind == "bisCfg" then
        st.bisCfg = { maxRank = val(c.entry.maxRank) or 3, bySpec = val(c.entry.bySpec) and true or false, gear = val(c.entry.gear) ~= false }
      elseif c.kind == "prio" then
        st.prio = st.prio or {}
        st.prio[c.field] = stripNull(c.entry)
      elseif c.kind == "player" then
        st.players[c.player][c.field] = val(c.theirs)
      elseif c.kind == "wins" then
        st.wins[c.player][c.field] = val(c.theirs) or 0
      else
        st[c.kind][c.player] = st[c.kind][c.player] or {}
        local tv = val(c.theirs)
        st[c.kind][c.player][c.field] = (tv and tv ~= 0) and tv or nil
      end
    end
  end
  local function hasUid(e) return type(e.uid) == "string" and e.uid ~= "" end
  local function entrySig(e)
    if e.type == "adjust" then
      return table.concat({ tostring(e.t), tostring(e.name), tostring(e.field), tostring(e.from), tostring(e.to), "adjust" }, "|")
    end
    return table.concat({ tostring(e.t), tostring(e.name), tostring(e.item), tostring(e.kind), tostring(e.type) }, "|")
  end
  local byUid, bySig, used, matched = {}, {}, {}, {}
  for _, e in ipairs(st.log) do
    if hasUid(e) then byUid[e.uid] = e end
    local k = entrySig(e)
    bySig[k] = bySig[k] or {}
    bySig[k][#bySig[k] + 1] = e
  end
  local incLog = doc.log or {}
  for i, e in ipairs(incLog) do
    if hasUid(e) and byUid[e.uid] and not used[byUid[e.uid]] then
      matched[i] = byUid[e.uid]
      used[byUid[e.uid]] = true
    end
  end
  for i, e in ipairs(incLog) do
    if not matched[i] then
      local list = bySig[entrySig(e)]
      if list then
        for _, cand in ipairs(list) do
          if not used[cand] and (not hasUid(e) or not hasUid(cand)) then
            matched[i] = cand
            used[cand] = true
            break
          end
        end
      end
    end
  end
  local logAdded = 0
  for i, e in ipairs(incLog) do
    if not matched[i] then
      st.nextId = (st.nextId or 0) + 1
      e.id = e.type == "win" and st.nextId or e.id
      stripNull(e)
      e.imported = true
      st.log[#st.log + 1] = e
      logAdded = logAdded + 1
    end
  end
  local dropAdded = 0
  if PEL.Drops and PEL.Drops.merge then
    dropAdded = PEL.Drops.merge(st, doc) or 0
  else
    st.drops = st.drops or {}
  end
  local appliedAdded = 0
  st.applied = st.applied or {}
  for k, v in pairs(doc.applied or {}) do
    if v ~= U.null and st.applied[k] ~= v then st.applied[k] = v appliedAdded = appliedAdded + 1 end
  end
  local didChange = (taken > 0 or #d.new > 0 or logAdded > 0 or dropAdded > 0 or appliedAdded > 0)
  if didChange and tonumber(doc.rev) and tonumber(doc.rev) > (tonumber(st.rev) or 0) then
    st.rev = tonumber(doc.rev)
  end
  PEL:Audit("import", { from = doc.exportedBy, at = doc.exportedAt, newPlayers = #d.new, taken = taken, kept = #d.conflicts - taken, log = d.logAdds, drops = d.dropAdds })
  if didChange then PEL:Fire("DATA") end
  return true
end
