'use strict';
// Read models for the public pages. Everything is computed from the saved state.
const { weeksFor, rollRange } = require('./rules');

function itemName(state, names, id) {
  return names[id] || (state.items || {})[id] || null;
}

function playerList(state) {
  return Object.keys(state.players).sort((a, b) => a.localeCompare(b)).map((name) => {
    const p = state.players[name];
    return { name, class: p.class || '', spec: p.spec || '', wins: state.wins[name] };
  });
}

function reservesOf(state, names, name) {
  const active = Object.keys(state.active[name] || {}).map(Number);
  return active.map((id) => {
    const weeks = Math.max(weeksFor(state, name, id), 1);
    const [lo, hi] = rollRange(weeks, state.cfg);
    return { id, name: itemName(state, names, id), weeks, range: [lo, hi] };
  });
}

// Every item the raider has ever banked weeks on, not just this week's reserves.
// reservedNow marks the ones they have reserved this week.
function historyOf(state, names, name) {
  const active = state.active[name] || {};
  const ids = new Set([...Object.keys(state.weeks[name] || {}), ...Object.keys(state.spent[name] || {}), ...Object.keys(active)]);
  return [...ids].map(Number).map((id) => {
    const current = weeksFor(state, name, id);
    const weeks = Math.max(current, active[id] ? 1 : 0);
    return {
      id, name: itemName(state, names, id),
      total: (state.weeks[name] || {})[id] || 0,
      spent: (state.spent[name] || {})[id] || 0,
      current, reservedNow: !!active[id],
      range: rollRange(weeks, state.cfg),
    };
  }).sort((a, b) => (b.reservedNow - a.reservedNow) || (b.current - a.current) || a.id - b.id);
}

function awardsList(state, names, filter = {}) {
  let rows = state.log.filter((e) => e.type === 'win').map((e) => ({
    id: e.id, t: e.t || null, player: e.name, item: e.item, itemName: itemName(state, names, e.item),
    kind: e.kind, weeks: e.weeks || 0, note: e.note || '', by: e.by || '', void: !!e.void, imported: !!e.imported,
  }));
  if (filter.player) rows = rows.filter((r) => r.player.toLowerCase() === String(filter.player).toLowerCase());
  if (filter.kind) rows = rows.filter((r) => r.kind === String(filter.kind).toUpperCase());
  if (!filter.includeVoid) rows = rows.filter((r) => !r.void);
  rows.sort((a, b) => (b.t || 0) - (a.t || 0) || (b.id || 0) - (a.id || 0));
  return filter.limit ? rows.slice(0, filter.limit) : rows;
}

function player(state, names, name) {
  const key = Object.keys(state.players).find((n) => n.toLowerCase() === String(name).toLowerCase());
  if (!key) return null;
  const p = state.players[key];
  const w = state.wins[key];
  const cfg = state.cfg;
  return {
    name: key, class: p.class || '', spec: p.spec || '',
    week: state.currentWeek,
    reserves: reservesOf(state, names, key),
    history: historyOf(state, names, key),
    wins: w,
    caps: {
      msArmor: { used: w.msArmor || 0, max: cfg.maxMsArmorWins },
      msWeapon: { used: w.msWeapon || 0, max: cfg.maxMsWeaponWins },
      reserve: { used: w.reserve || 0, max: cfg.maxReserveWins },
    },
    awards: awardsList(state, names, { player: key, limit: 500 }),
  };
}

function byItem(state, names) {
  const map = new Map();
  for (const name of Object.keys(state.active)) {
    for (const id of Object.keys(state.active[name] || {})) {
      const weeks = Math.max(weeksFor(state, name, Number(id)), 1);
      if (!map.has(id)) map.set(id, []);
      map.get(id).push({ player: name, class: (state.players[name] || {}).class || '', weeks, range: rollRange(weeks, state.cfg) });
    }
  }
  return [...map.entries()].map(([id, list]) => ({
    id: Number(id), name: itemName(state, names, id),
    players: list.sort((a, b) => b.weeks - a.weeks || a.player.localeCompare(b.player)),
  })).sort((a, b) => b.players.length - a.players.length || a.id - b.id);
}

function byPlayer(state, names) {
  return Object.keys(state.active)
    .filter((n) => Object.keys(state.active[n] || {}).length)
    .sort((a, b) => a.localeCompare(b))
    .map((name) => ({ name, class: (state.players[name] || {}).class || '', reserves: reservesOf(state, names, name) }));
}

function summary(state, db) {
  const players = Object.keys(state.players);
  const reserved = Object.values(state.active).reduce((n, m) => n + Object.keys(m || {}).length, 0);
  const missing = players.filter((n) => !Object.keys(state.active[n] || {}).length).length;
  const updated = db.getKv('updatedAt');
  return {
    week: state.currentWeek, players: players.length, reserves: reserved, withoutReserves: missing,
    awards: state.log.filter((e) => e.type === 'win' && !e.void).length,
    updatedAt: updated ? Number(updated) : null,
    lastExportBy: db.getKv('lastExportBy'), lastExportAt: db.getKv('lastExportAt') ? Number(db.getKv('lastExportAt')) : null,
  };
}

module.exports = { playerList, player, byItem, byPlayer, awardsList, summary, itemName };
