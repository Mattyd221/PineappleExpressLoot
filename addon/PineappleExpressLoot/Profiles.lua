-- Profiles.lua: personal settings profiles (keybindings, auto-loot rules, display prefs).
-- Loot data, rosters and officer lists are never part of a profile.
local _, PEL = ...
PEL = PEL or (_G.PEL_TEST or {})
local U = PEL.Util
local P = {}
PEL.Profiles = P

local KEYS = { "prefs", "keys", "autoRules", "autoEnabled", "autoFallback", "autoDisenchanter", "autoSeeded", "bagMinQuality", "rollTimer", "autoRolls", "drops", "autoAwardTo", "autoAwardKind", "rollButtons" }
local PREFIX = "PXLP1:"

local function copy(v)
  if type(v) ~= "table" then return v end
  local t = {}
  for k, x in pairs(v) do t[k] = copy(x) end
  return t
end

local function snapshot()
  local out = {}
  for _, k in ipairs(KEYS) do out[k] = copy(PEL.db.settings[k]) end
  return out
end

local function load(profile)
  for _, k in ipairs(KEYS) do PEL.db.settings[k] = copy(profile[k]) end
  PEL.db.settings.prefs = PEL.db.settings.prefs or { highlightMine = true, showWeeks = true }
end

local function ensure()
  local db = PEL.db
  db.profiles = db.profiles or {}
  if not db.profile or not db.profiles[db.profile] then
    db.profile = "Default"
    db.profiles.Default = db.profiles.Default or snapshot()
  end
end

function P.current() ensure() return PEL.db.profile end
function P.list()
  ensure()
  local out = {}
  for name in pairs(PEL.db.profiles) do out[#out + 1] = name end
  table.sort(out, function(a, b)
    if a == "Default" then return true elseif b == "Default" then return false end
    return a:lower() < b:lower()
  end)
  return out
end

local function clean(name)
  name = (name or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if name == "" then return nil, "Type a profile name first." end
  if #name > 24 then return nil, "Keep the name under 25 characters." end
  return name
end

local function save() ensure() PEL.db.profiles[PEL.db.profile] = snapshot() end
P.Save = save

function P.Switch(name)
  ensure()
  if not PEL.db.profiles[name] then return false, "No profile called " .. tostring(name) .. "." end
  if name == PEL.db.profile then return true end
  save()
  PEL.db.profile = name
  load(PEL.db.profiles[name])
  PEL:Fire("PROFILE")
  return true
end

function P.New(name)
  ensure()
  local n, err = clean(name)
  if not n then return false, err end
  if PEL.db.profiles[n] then return false, "A profile called " .. n .. " already exists." end
  save()
  PEL.db.profiles[n] = {}      -- empty: every setting falls back to its default
  PEL.db.profile = n
  load(PEL.db.profiles[n])
  PEL:Fire("PROFILE")
  return true
end

function P.Copy(name)
  ensure()
  local n, err = clean(name)
  if not n then return false, err end
  if PEL.db.profiles[n] then return false, "A profile called " .. n .. " already exists." end
  save()
  PEL.db.profiles[n] = copy(PEL.db.profiles[PEL.db.profile])
  PEL.db.profile = n
  load(PEL.db.profiles[n])
  PEL:Fire("PROFILE")
  return true
end

function P.Rename(name)
  ensure()
  local n, err = clean(name)
  if not n then return false, err end
  local cur = PEL.db.profile
  if cur == "Default" then return false, "The Default profile can't be renamed." end
  if PEL.db.profiles[n] then return false, "A profile called " .. n .. " already exists." end
  save()
  PEL.db.profiles[n] = PEL.db.profiles[cur]
  PEL.db.profiles[cur] = nil
  PEL.db.profile = n
  PEL:Fire("PROFILE")
  return true
end

function P.Delete()
  ensure()
  local cur = PEL.db.profile
  if cur == "Default" then return false, "The Default profile can't be deleted." end
  PEL.db.profiles[cur] = nil
  PEL.db.profile = "Default"
  PEL.db.profiles.Default = PEL.db.profiles.Default or {}
  load(PEL.db.profiles.Default)
  PEL:Fire("PROFILE")
  return true
end

function P.Export()
  save()
  local lib = LibStub("LibDeflate")
  return PREFIX .. lib:EncodeForPrint(lib:CompressDeflate(U.jsonEncode(snapshot())))
end

local function decode(text)
  text = (text or ""):gsub("%s+", "")
  if text == "" then return nil, "Paste a profile string first." end
  if text:sub(1, #PREFIX) ~= PREFIX then return nil, "That is not a profile string (it should start with " .. PREFIX .. ")." end
  local lib = LibStub("LibDeflate")
  local packed = lib:DecodeForPrint(text:sub(#PREFIX + 1))
  local json = packed and lib:DecompressDeflate(packed)
  if not json then return nil, "Could not read that string. Was it cut off?" end
  local doc = U.jsonDecode(json)
  if type(doc) ~= "table" then return nil, "That profile string is damaged." end
  return doc
end

local function stripNull(v)
  if v == U.null then return nil end
  if type(v) ~= "table" then return v end
  local out = {}
  for k, val in pairs(v) do
    local sv = stripNull(val)
    if sv ~= nil then out[k] = sv end
  end
  return out
end

local function fromDoc(doc)
  local prof = {}
  for _, k in ipairs(KEYS) do prof[k] = stripNull(doc[k]) end
  return prof
end

-- What an import would bring in, without changing anything.
function P.Peek(text)
  local doc, err = decode(text)
  if not doc then return false, err end
  local keys = 0
  if type(doc.keys) == "table" then for _ in pairs(doc.keys) do keys = keys + 1 end end
  return true, { rules = type(doc.autoRules) == "table" and #doc.autoRules or 0, keys = keys }
end

-- Imports into a new profile (never overwrites) and switches to it.
function P.Import(text, name)
  ensure()
  local doc, err = decode(text)
  if not doc then return false, err end
  local base = clean(name) or "Imported"
  local n, i = base, 1
  while PEL.db.profiles[n] do i = i + 1 n = base .. " " .. i end
  save()
  local prof = fromDoc(doc)
  PEL.db.profiles[n] = prof
  PEL.db.profile = n
  load(prof)
  PEL:Fire("PROFILE")
  return true, n
end

-- Replaces the active profile with the string. The old settings are kept once in
-- db.profileBackup so a mistake can be undone with P.Restore.
function P.Replace(text)
  ensure()
  local doc, err = decode(text)
  if not doc then return false, err end
  local cur = PEL.db.profile
  PEL.db.profileBackup = { name = cur, data = snapshot(), at = time() }
  local prof = fromDoc(doc)
  PEL.db.profiles[cur] = prof
  load(prof)
  PEL:Fire("PROFILE")
  return true, cur
end

function P.Restore()
  ensure()
  local b = PEL.db.profileBackup
  if not b or not PEL.db.profiles[b.name] then return false, "Nothing to restore." end
  PEL.db.profiles[b.name] = b.data
  if PEL.db.profile == b.name then load(b.data) end
  PEL.db.profileBackup = nil
  PEL:Fire("PROFILE")
  return true, b.name
end

-- Anything that changes settings should call this so the active profile stays current.
PEL:On("KEYS", save)
PEL:On("AUTO", save)
