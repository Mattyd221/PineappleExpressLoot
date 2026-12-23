'use strict';
// Compares an incoming export with the data on the site, the way the addon's
// Sync does: nothing is merged on its own, every difference is a conflict row
// and an officer picks "mine" (keep the site's) or "theirs" (take the export's).
const { newWins } = require('./rules');

const WIN_FIELDS = ['msArmor', 'msWeapon', 'reserve', 'os', 'tm'];
const nz = (v) => (v === null || v === undefined ? undefined : v);

function prioText(entry) { return entry === undefined ? '-' : JSON.stringify(entry); }
function activeText(map) {
  const ids = Object.keys(map || {}).filter((k) => map[k]).map(Number).sort((a, b) => a - b);
  return ids.length ? ids.join(', ') : '-';
}

function diff(current, incoming) {
  const out = { newPlayers: [], conflicts: [], logAdds: 0 };
  let n = 0;
  const add = (c) => out.conflicts.push({ id: `c${n++}`, ...c });
  const conflict = (player, kind, field, mine, theirs, text, extra = {}) => {
    if (mine !== theirs) add({ player, kind, field, mine, theirs, text: `${player} · ${text}`, ...extra });
  };

  for (const wkField of ['currentWeek', 'winsWeek']) {
    const tw = nz(incoming[wkField]);
    const mw = nz(current[wkField]);
    if (tw !== undefined && mw !== tw) conflict('Week', 'meta', wkField, mw || '-', tw, wkField);
  }

  for (const name of Object.keys(incoming.players).sort()) {
    const theirs = incoming.players[name];
    const mine = current.players[name];
    if (!mine) { out.newPlayers.push(name); continue; }
    conflict(name, 'player', 'class', nz(mine.class), nz(theirs.class), 'class');
    const tw = { ...newWins(), ...((incoming.wins || {})[name] || {}) };
    const mw = { ...newWins(), ...(current.wins[name] || {}) };
    for (const f of WIN_FIELDS) conflict(name, 'wins', f, mw[f] || 0, tw[f] || 0, `wins ${f}`);
    for (const m of ['weeks', 'spent']) {
      const mm = current[m][name] || {};
      const tm = (incoming[m] || {})[name] || {};
      const ids = [...new Set([...Object.keys(mm), ...Object.keys(tm)])].sort((a, b) => a - b);
      for (const id of ids) conflict(name, m, id, mm[id] || 0, tm[id] || 0, `${m} item ${id}`);
    }
    const ma = activeText((current.active || {})[name]);
    const ta = activeText((incoming.active || {})[name]);
    if (ma !== ta) {
      conflict(name, 'active', 'active', ma, ta, 'active reserves', {
        entry: { ...((incoming.active || {})[name] || {}) },
        counted: { ...((incoming.counted || {})[name] || {}) },
      });
    }
  }

  const mineP = current.prio || {};
  const theirP = incoming.prio || {};
  for (const id of [...new Set([...Object.keys(mineP), ...Object.keys(theirP)])].sort((a, b) => a - b)) {
    if (prioText(mineP[id]) !== prioText(theirP[id])) {
      add({ player: `item ${id}`, kind: 'prio', field: id, mine: prioText(mineP[id]), theirs: prioText(theirP[id]), entry: theirP[id], text: `prio · item ${id}` });
    }
  }

  const bisSig = (list) => `${(list || []).length} rows #${JSON.stringify(list || []).length}`;
  if (JSON.stringify(current.bis || []) !== JSON.stringify(incoming.bis || [])) {
    add({ player: 'BiS lists', kind: 'bis', field: 'bis', mine: bisSig(current.bis), theirs: bisSig(incoming.bis), entry: incoming.bis || [], text: 'BiS lists (all rows)' });
  }
  if (JSON.stringify(current.bisCfg || {}) !== JSON.stringify(incoming.bisCfg || {})) {
    add({ player: 'BiS settings', kind: 'bisCfg', field: 'bisCfg', mine: JSON.stringify(current.bisCfg || {}), theirs: JSON.stringify(incoming.bisCfg || {}), entry: incoming.bisCfg || {}, text: 'BiS settings' });
  }

  const sig = (e) => [e.t, e.name, e.item, e.kind, e.type].join('|');
  const voidKey = (e) => `${e.id ?? ''}|${sig(e)}`;
  const have = new Set((current.log || []).map(sig));
  const byId = new Map((current.log || []).map((e) => [voidKey(e), e]));
  for (const e of incoming.log || []) {
    if (!have.has(sig(e))) out.logAdds += 1;
    else {
      const vk = voidKey(e);
      const cur = byId.get(vk);
      if (cur && Boolean(cur.void) !== Boolean(e.void)) {
        conflict(String(e.name || 'award'), 'void', vk, cur.void ? 'void' : 'active', e.void ? 'void' : 'active',
          `award ${e.item || ''}`, { voidVal: Boolean(e.void) });
      }
    }
  }
  return out;
}

// choices: { conflictId: 'mine' | 'theirs' }. Returns the merged state (current is not touched).
function apply(current, incoming, d, choices) {
  const unresolved = d.conflicts.filter((c) => !choices[c.id]);
  if (unresolved.length) throw new Error(`${unresolved.length} differences still need an answer.`);
  const st = structuredClone(current);

  for (const name of d.newPlayers) {
    st.players[name] = incoming.players[name];
    st.wins[name] = { ...newWins(), ...((incoming.wins || {})[name] || {}) };
    for (const m of ['weeks', 'spent', 'active', 'counted']) {
      st[m][name] = { ...((incoming[m] || {})[name] || {}) };
    }
  }
  const sig = (e) => [e.t, e.name, e.item, e.kind, e.type].join('|');
  const voidKey = (e) => `${e.id ?? ''}|${sig(e)}`;
  const logByVoidKey = new Map((st.log || []).map((e) => [voidKey(e), e]));
  for (const c of d.conflicts) {
    if (choices[c.id] !== 'theirs') continue;
    if (c.kind === 'meta') st[c.field] = c.theirs;
    else if (c.kind === 'active') {
      st.active = st.active || {};
      st.counted = st.counted || {};
      const act = {};
      const cnt = {};
      for (const [id, on] of Object.entries(c.entry || {})) if (on) act[id] = true;
      for (const [id, on] of Object.entries(c.counted || {})) if (on) cnt[id] = true;
      for (const id of Object.keys(act)) cnt[id] = true;
      st.active[c.player] = act;
      st.counted[c.player] = cnt;
    } else if (c.kind === 'void') {
      const target = logByVoidKey.get(c.field);
      if (target) { if (c.voidVal) target.void = true; else delete target.void; }
    } else if (c.kind === 'bis') st.bis = c.entry;
    else if (c.kind === 'bisCfg') st.bisCfg = c.entry;
    else if (c.kind === 'prio') {
      if (c.entry === undefined) delete st.prio[c.field]; else st.prio[c.field] = c.entry;
    } else if (c.kind === 'player') st.players[c.player][c.field] = c.theirs;
    else if (c.kind === 'wins') st.wins[c.player][c.field] = c.theirs;
    else {
      st[c.kind][c.player] = st[c.kind][c.player] || {};
      if (c.theirs) st[c.kind][c.player][c.field] = c.theirs; else delete st[c.kind][c.player][c.field];
    }
  }

  const have = new Set((st.log || []).map(sig));
  for (const e of incoming.log || []) {
    if (have.has(sig(e))) continue;
    st.nextId = (st.nextId || 0) + 1;
    st.log.push({ ...e, id: e.type === 'win' ? st.nextId : e.id, imported: true });
  }
  st.applied = { ...(st.applied || {}), ...(incoming.applied || {}) };
  // names of items the export knows about
  st.items = { ...(st.items || {}), ...(incoming.items || {}) };
  return st;
}

module.exports = { diff, apply };
