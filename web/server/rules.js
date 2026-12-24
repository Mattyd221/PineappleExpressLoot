'use strict';
// The addon's loot maths, ported so the site shows the same numbers.

const DEFAULT_CFG = { weekCap: 6, reservesPerPlayer: 2, baseRoll: 100, maxMsArmorWins: 1, maxMsWeaponWins: 1, maxReserveWins: 2 };

function weeksFor(state, name, itemId) {
  const total = (state.weeks[name] || {})[itemId] || 0;
  const spent = (state.spent[name] || {})[itemId] || 0;
  return Math.max(total - spent, 0);
}

// Weighted roll: bonus = 5n(n+1) - 10, n capped (1-100 up to 200-300).
function rollRange(weeks, cfg = DEFAULT_CFG) {
  const n = Math.min(Math.max(weeks || 0, 0), cfg.weekCap || 6);
  const base = cfg.baseRoll || 100;
  if (n <= 1) return [1, base];
  const bonus = 5 * n * (n + 1) - 10;
  return [Math.max(1, bonus), base + bonus];
}

function newWins() { return { msArmor: 0, msWeapon: 0, reserve: 0, os: 0, tm: 0 }; }

// Fills in anything missing so the rest of the code can rely on the shape.
function normalize(doc) {
  const s = doc || {};
  s.cfg = { ...DEFAULT_CFG, ...(s.cfg || {}) };
  for (const k of ['players', 'wins', 'weeks', 'spent', 'active', 'counted', 'applied', 'prio', 'items']) s[k] = s[k] || {};
  for (const k of ['log', 'archive', 'trades', 'bis']) s[k] = Array.isArray(s[k]) ? s[k] : [];
  s.bisCfg = s.bisCfg || { maxRank: 3, bySpec: false };
  s.nextId = s.nextId || 0;
  s.currentWeek = s.currentWeek || null;
  for (const name of Object.keys(s.players)) {
    s.wins[name] = { ...newWins(), ...(s.wins[name] || {}) };
    s.weeks[name] = s.weeks[name] || {};
    s.spent[name] = s.spent[name] || {};
  }
  return s;
}

// The raid week starts Tuesday 14:00 UTC. Its id is the Monday of that calendar week as
// YYYY-MM-DD, the same id the addon uses (Util.lua, U.weekId).
const WEEK_START_MS = (24 + 14) * 3600 * 1000;
function weekId(date = new Date()) {
  return mondayOf(new Date(date.getTime() - WEEK_START_MS));
}

// Monday (UTC) of the calendar week a date falls in.
function mondayOf(date) {
  const d = new Date(Date.UTC(date.getUTCFullYear(), date.getUTCMonth(), date.getUTCDate()));
  const back = (d.getUTCDay() + 6) % 7;
  d.setUTCDate(d.getUTCDate() - back);
  return d.toISOString().slice(0, 10);
}

// Same behaviour as the addon: a player has at most reservesPerPlayer reserves a
// week, and each player/item pair counts once per week no matter how often it is imported.
function lockWeek(state, week, reserves) {
  if (state.currentWeek !== week) {
    state.active = {};
    state.counted = {};
    state.currentWeek = week;
  }
  let changed = false;
  for (const [name, items] of Object.entries(reserves)) {
    state.active[name] = state.active[name] || {};
    state.counted[name] = state.counted[name] || {};
    let slots = Object.keys(state.active[name]).length;
    for (const id of items) {
      if (!state.active[name][id] && slots < (state.cfg.reservesPerPlayer || 2)) {
        state.active[name][id] = true;
        slots += 1;
      }
      if (state.active[name][id] && !state.counted[name][id]) {
        state.counted[name][id] = true;
        state.weeks[name] = state.weeks[name] || {};
        state.weeks[name][id] = (state.weeks[name][id] || 0) + 1;
        changed = true;
      }
    }
  }
  return changed;
}

// Softres.it -> { reserves: {name: [ids]}, classes: {name: CLASS} }
function softresReserves(doc) {
  const reserves = {};
  const classes = {};
  for (const p of doc.softreserves || []) {
    if (!p.name) continue;
    const items = [...(p.items || [])].sort((a, b) => (a.order || 0) - (b.order || 0));
    reserves[p.name] = items.map((i) => Number(i.id)).filter((n) => Number.isFinite(n));
    classes[p.name] = String(p.class || '').toUpperCase();
  }
  return { reserves, classes };
}

module.exports = { DEFAULT_CFG, weeksFor, rollRange, normalize, weekId, mondayOf, lockWeek, softresReserves, newWins };
