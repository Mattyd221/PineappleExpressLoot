'use strict';
// A raid week is stored under its Monday but starts on Tuesday: show the Tuesday.
function weekDay(id) {
  const t = Date.parse(id);
  return Number.isNaN(t) ? id : new Date(t + 86400000).toISOString().slice(0, 10);
}

const CLASS_COLOR = { DRUID: '#ff7d0a', HUNTER: '#abd473', MAGE: '#69ccf0', PALADIN: '#f58cba', PRIEST: '#ffffff', ROGUE: '#fff569', SHAMAN: '#0070de', WARLOCK: '#9482c9', WARRIOR: '#c79c6e' };
const QUALITY = { POOR: '#9d9d9d', COMMON: '#ffffff', UNCOMMON: '#1eff00', RARE: '#0070dd', EPIC: '#a335ee', LEGENDARY: '#ff8000', ARTIFACT: '#e6cc80' };
const SLOT_LABEL = { HEAD: 'Head', NECK: 'Neck', SHOULDER: 'Shoulders', BACK: 'Back', CHEST: 'Chest', SHIRT: 'Shirt', TABARD: 'Tabard', WRIST: 'Wrists', HANDS: 'Hands', WAIST: 'Waist', LEGS: 'Legs', FEET: 'Feet', FINGER_1: 'Ring', FINGER_2: 'Ring', TRINKET_1: 'Trinket', TRINKET_2: 'Trinket', MAIN_HAND: 'Main hand', OFF_HAND: 'Off hand', RANGED: 'Ranged' };
const KIND_LABEL = { MS: 'Main spec', OS: 'Off spec', TM: 'Transmog', RESERVE: 'Reserve' };
const CLASSES = Object.keys(CLASS_COLOR);

const $ = (sel) => document.querySelector(sel);
function h(tag, attrs, ...kids) {
  const el = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs || {})) {
    if (v === false || v === null || v === undefined) continue;
    if (k === 'class') el.className = v;
    else if (k.startsWith('on')) el.addEventListener(k.slice(2), v);
    else if (k === 'value') el.value = v;
    else el.setAttribute(k, v === true ? '' : v);
  }
  for (const kid of kids.flat()) {
    if (kid === null || kid === undefined || kid === false) continue;
    el.append(kid.nodeType ? kid : document.createTextNode(String(kid)));
  }
  return el;
}

async function api(path, body) {
  const res = await fetch(path, body === undefined ? {} : { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
  let data = null;
  try { data = await res.json(); } catch { /* not json */ }
  if (!res.ok) throw new Error((data && data.error) || 'Something went wrong.');
  return data;
}

const state = { me: { signedIn: false, officer: false } };
const itemLabel = (id, name) => h('span', { class: 'item' }, name || `Item ${id}`);
const classSpan = (name, cls) => h('span', { style: `color:${CLASS_COLOR[cls] || 'inherit'};font-weight:700` }, name);
const dateText = (t) => (t ? new Date(t * 1000).toLocaleDateString(undefined, { month: 'short', day: 'numeric' }) : '-');
const when = (ms) => (ms ? new Date(ms).toLocaleString(undefined, { month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' }) : 'never');
function head(kicker, title, sub) {
  return [h('div', { class: 'kicker' }, kicker), h('h1', {}, title), sub ? h('p', { class: 'sub' }, sub) : h('p', { class: 'sub' })];
}
const note = (text, kind) => h('div', { class: `msg ${kind || ''}`, role: kind === 'err' ? 'alert' : 'status' }, text);
const armoryLink = (name) => h('a', { href: `#/armory/${encodeURIComponent(name)}`, class: 'muted', title: 'Open in the Armory' }, 'Armory');
const playerLink = (name, cls) => h('a', { href: `#/player/${encodeURIComponent(name)}` }, classSpan(name, cls));

// ---------- pages ----------
async function pageHome(view) {
  const [sum, players, rsv] = await Promise.all([api('/api/summary'), api('/api/players'), api('/api/reserves/players')]);
  const reservedBy = new Map(rsv.map((r) => [r.name, r.reserves.length]));
  const list = h('div', { class: 'card' });
  const input = h('input', { class: 'search', type: 'search', placeholder: 'Type a raider name', 'aria-label': 'Look up a raider', autocomplete: 'off' });
  const render = () => {
    const q = input.value.trim().toLowerCase();
    const hits = players.filter((p) => !q || p.name.toLowerCase().includes(q));
    list.replaceChildren(hits.length
      ? h('table', {}, h('thead', {}, h('tr', {}, h('th', {}, 'Raider'), h('th', {}, 'Class'), h('th', { class: 'num' }, 'Reserves this week'), h('th', { class: 'num' }, 'Wins'), h('th', {}))),
        h('tbody', {}, hits.map((p) => {
          const w = p.wins || {};
          const total = (w.msArmor || 0) + (w.msWeapon || 0) + (w.reserve || 0) + (w.os || 0) + (w.tm || 0);
          return h('tr', {}, h('td', {}, playerLink(p.name, p.class)), h('td', { class: 'muted' }, p.class ? p.class[0] + p.class.slice(1).toLowerCase() : '-'),
            h('td', { class: 'num' }, reservedBy.get(p.name) || 0), h('td', { class: 'num' }, total), h('td', { class: 'num' }, armoryLink(p.name)));
        })))
      : h('div', { class: 'empty' }, players.length ? 'No raider by that name.' : 'No data yet. An officer needs to import the addon export.'));
  };
  input.addEventListener('input', render);
  render();
  view.append(
    ...head('LOOT', 'Raiders', 'Pick a raider to see their reserves, weeks and every item they have won.'),
    h('div', { class: 'grid' },
      h('div', { class: 'card stat' }, h('b', {}, sum.players), h('span', {}, 'raiders on the roster')),
      h('div', { class: 'card stat' }, h('b', {}, sum.reserves), h('span', {}, sum.week ? `reserves for the week of ${weekDay(sum.week)}` : 'reserves this week')),
      h('div', { class: 'card stat' }, h('b', {}, sum.withoutReserves), h('span', {}, 'raiders with no reserves yet')),
      h('div', { class: 'card stat' }, h('b', {}, sum.awards), h('span', {}, 'awards recorded'))),
    h('div', { class: 'row' }, input),
    list,
    h('p', { class: 'muted' }, `Last updated ${when(sum.updatedAt)}.`));
}

async function pagePlayer(view, name) {
  let p;
  try { p = await api(`/api/player?name=${encodeURIComponent(name)}`); } catch (e) { view.append(...head('LOOT', 'Raider not found', e.message)); return; }
  const cap = (label, c) => h('div', { class: `cap ${c.used >= c.max ? 'full' : ''}` },
    h('span', { style: 'width:160px' }, label),
    h('span', { class: 'pips', 'aria-hidden': 'true' }, Array.from({ length: Math.max(c.max, c.used) }, (_, i) => h('i', { class: `pip ${i < c.used ? 'used' : ''}` }))),
    h('span', { class: 'muted' }, `${c.used} of ${c.max}`, c.used >= c.max ? ' - capped' : ''));
  const now = p.history.filter((r) => r.reservedNow);
  view.append(
    ...head('RAIDER', p.name, null),
    h('div', { class: 'row' }, p.class ? h('span', { class: 'chip' }, classSpan(p.class[0] + p.class.slice(1).toLowerCase(), p.class)) : null, p.spec ? h('span', { class: 'chip muted' }, p.spec) : null,
      h('a', { class: 'btn', href: `#/armory/${encodeURIComponent(p.name)}` }, 'Open in the Armory')),
    h('div', { class: 'card now' }, h('h3', {}, p.week ? `Reserved for the week of ${weekDay(p.week)}` : 'Reserved this week'),
      now.length ? h('table', {}, h('thead', {}, h('tr', {}, h('th', {}, 'Item'), h('th', { class: 'num' }, 'Weeks'), h('th', { class: 'num' }, 'Roll range'))),
        h('tbody', {}, now.map((r) => h('tr', {}, h('td', {}, itemLabel(r.id, r.name)), h('td', { class: 'num' }, Math.max(r.current, 1)), h('td', { class: 'num range' }, `${r.range[0]}-${r.range[1]}`)))))
        : h('div', { class: 'empty' }, 'No reserves this week. Reserves close at 11:45 PM on raid night.')),
    h('div', { class: 'card' }, h('h3', {}, 'Weeks on every reserve'),
      p.history.length ? h('table', {}, h('thead', {}, h('tr', {}, h('th', {}, 'Item'), h('th', {}), h('th', { class: 'num' }, 'Weeks now'), h('th', { class: 'num' }, 'Roll range'), h('th', { class: 'num' }, 'Weeks used by wins'))),
        h('tbody', {}, p.history.map((r) => h('tr', { class: r.reservedNow ? 'now' : '' }, h('td', {}, itemLabel(r.id, r.name)),
          h('td', {}, r.reservedNow ? h('span', { class: 'chip gold' }, 'This week') : null), h('td', { class: 'num' }, r.current), h('td', { class: 'num range' }, `${r.range[0]}-${r.range[1]}`), h('td', { class: 'num muted' }, r.spent)))))
        : h('div', { class: 'empty' }, 'No weeks banked yet.'),
      h('p', { class: 'muted', style: 'margin:14px 0 0' }, 'Weeks keep counting on an item even in weeks you do not reserve it. Winning it spends them.')),
    h('div', { class: 'card' }, h('h3', {}, 'Win caps'),
      cap('Main spec armor', p.caps.msArmor), cap('Main spec weapon', p.caps.msWeapon), cap('Reserve wins', p.caps.reserve),
      h('p', { class: 'muted' }, `Off spec wins ${p.wins.os || 0}, transmog wins ${p.wins.tm || 0}. Off spec and transmog are never capped.`)),
    h('div', { class: 'card' }, h('h3', {}, `Loot won (${p.awards.length})`),
      p.awards.length ? h('table', {}, h('thead', {}, h('tr', {}, h('th', {}, 'Item'), h('th', {}, 'Type'), h('th', { class: 'num' }, 'Weeks used'), h('th', { class: 'num' }, 'Date'))),
        h('tbody', {}, p.awards.map((a) => h('tr', {}, h('td', {}, itemLabel(a.item, a.itemName)), h('td', {}, h('span', { class: `chip ${a.kind === 'RESERVE' ? 'gold' : ''}` }, KIND_LABEL[a.kind] || a.kind)), h('td', { class: 'num' }, a.weeks), h('td', { class: 'num muted' }, dateText(a.t))))))
        : h('div', { class: 'empty' }, 'No wins recorded.')));
}

async function pageReserves(view) {
  const mode = new URLSearchParams(location.hash.split('?')[1] || '').get('by') || 'item';
  const seg = h('div', { class: 'seg' },
    h('button', { class: mode === 'item' ? 'on' : '', onclick: () => { location.hash = '#/reserves?by=item'; } }, 'By item'),
    h('button', { class: mode === 'player' ? 'on' : '', onclick: () => { location.hash = '#/reserves?by=player'; } }, 'By raider'));
  view.append(...head('LOOT', 'Reserves', 'This week\'s soft reserves. Most weeks first.'), seg);
  if (mode === 'item') {
    const items = await api('/api/reserves/items');
    view.append(items.length ? h('div', { class: 'card' }, h('table', {}, h('thead', {}, h('tr', {}, h('th', {}, 'Item'), h('th', { class: 'num' }, 'Reserved by'), h('th', {}, 'Raiders (weeks, roll)'))),
      h('tbody', {}, items.map((it) => h('tr', {}, h('td', {}, itemLabel(it.id, it.name)), h('td', { class: 'num' }, it.players.length),
        h('td', {}, it.players.map((p) => h('span', { style: 'margin-right:14px;white-space:nowrap' }, playerLink(p.player, p.class), h('span', { class: 'muted' }, ` ${p.weeks} wk `), h('span', { class: 'range' }, `${p.range[0]}-${p.range[1]}`))))))))) : h('div', { class: 'empty' }, 'Nobody has reserved anything yet.'));
  } else {
    const rows = await api('/api/reserves/players');
    view.append(rows.length ? h('div', { class: 'card' }, h('table', {}, h('thead', {}, h('tr', {}, h('th', {}, 'Raider'), h('th', {}, 'Reserves'))),
      h('tbody', {}, rows.map((r) => h('tr', {}, h('td', {}, playerLink(r.name, r.class)),
        h('td', {}, r.reserves.map((x) => h('span', { style: 'margin-right:16px;white-space:nowrap' }, itemLabel(x.id, x.name), h('span', { class: 'muted' }, ` ${x.weeks} wk `), h('span', { class: 'range' }, `${x.range[0]}-${x.range[1]}`))))))))) : h('div', { class: 'empty' }, 'Nobody has reserved anything yet.'));
  }
}

async function pageAwards(view) {
  const q = new URLSearchParams(location.hash.split('?')[1] || '');
  const player = q.get('player') || '';
  const kind = q.get('kind') || '';
  const rows = await api(`/api/awards?player=${encodeURIComponent(player)}&kind=${encodeURIComponent(kind)}&limit=300`);
  const go = () => { location.hash = `#/awards?player=${encodeURIComponent(pi.value.trim())}&kind=${ks.value}`; };
  const pi = h('input', { type: 'search', placeholder: 'Filter by raider', value: player, 'aria-label': 'Filter by raider', onchange: go });
  const ks = h('select', { 'aria-label': 'Filter by type', onchange: go }, h('option', { value: '' }, 'All types'), ...Object.entries(KIND_LABEL).map(([k, v]) => h('option', { value: k, selected: k === kind }, v)));
  view.append(...head('LOOT', 'Loot history', 'Everything handed out to anyone on the roster, newest first.'), h('div', { class: 'row' }, pi, ks),
    h('div', { class: 'card' }, rows.length ? h('table', {}, h('thead', {}, h('tr', {}, h('th', {}, 'Item'), h('th', {}, 'Raider'), h('th', {}, 'Type'), h('th', { class: 'num' }, 'Weeks used'), h('th', { class: 'num' }, 'Date'))),
      h('tbody', {}, rows.map((a) => h('tr', {}, h('td', {}, itemLabel(a.item, a.itemName)), h('td', {}, playerLink(a.player, '')), h('td', {}, h('span', { class: `chip ${a.kind === 'RESERVE' ? 'gold' : ''}` }, KIND_LABEL[a.kind] || a.kind)), h('td', { class: 'num' }, a.weeks), h('td', { class: 'num muted' }, dateText(a.t)))))) : h('div', { class: 'empty' }, 'No awards match.')));
}


// ---------- armory ----------
const LEFT = ['HEAD', 'NECK', 'SHOULDER', 'BACK', 'CHEST', 'SHIRT', 'TABARD', 'WRIST'];
const RIGHT = ['HANDS', 'WAIST', 'LEGS', 'FEET', 'FINGER_1', 'FINGER_2', 'TRINKET_1', 'TRINKET_2'];
const WEAPONS = ['MAIN_HAND', 'OFF_HAND', 'RANGED'];

function slotCell(c, slot) {
  const it = c.items[slot];
  if (!it) return h('div', { class: 'slot empty-slot' }, h('span', { class: 'slot-name' }, SLOT_LABEL[slot]), h('span', { class: 'muted' }, 'Empty'));
  const color = QUALITY[it.quality] || 'var(--text)';
  return h('div', { class: 'slot', style: `border-left-color:${color}` },
    h('span', { class: 'slot-name' }, SLOT_LABEL[slot], it.level ? ` · ${it.level}` : ''),
    h('b', { style: `color:${color}` }, it.name || `Item ${it.id}`),
    it.enchants.length ? h('span', { class: 'enchant' }, it.enchants.join(', ')) : null,
    it.transmog ? h('span', { class: 'muted' }, `Looks like ${it.transmog}`) : null);
}

async function pageArmory(view, name) {
  const input = h('input', { class: 'search', type: 'search', placeholder: 'First name and surname, like Deckard Pain', 'aria-label': 'Character name', value: name || '', autocomplete: 'off' });
  const go = () => { const v = input.value.trim(); if (v) location.hash = `#/armory/${encodeURIComponent(v)}`; };
  input.addEventListener('keydown', (e) => { if (e.key === 'Enter') go(); });
  view.append(...head('ARMORY', 'Armory', 'Look up any WoW Forever character: gear, enchants and the character render, read from Battle.net.'),
    h('div', { class: 'row' }, input, h('button', { class: 'primary', onclick: go }, 'Look up')));
  const out = h('div');
  view.append(out);
  if (!name) { out.append(h('div', { class: 'empty' }, 'Type a character name, or open a raider from the Raiders page.')); return; }
  out.append(h('p', { class: 'muted' }, 'Looking up...'));
  let c;
  try { c = await api(`/api/armory?name=${encodeURIComponent(name)}`); } catch (e) { out.replaceChildren(note(e.message, 'err')); return; }
  const full = `${c.name} ${c.surname}`.trim();
  const equipped = c.slots.length;
  const render = c.render
    ? h('img', { class: 'render', src: c.render, alt: `${full} wearing their equipped gear`, onerror: (e) => { e.target.replaceWith(h('div', { class: 'empty' }, 'The render is not ready yet. Battle.net can take a while after a new login.')); } })
    : h('div', { class: 'empty' }, 'No render from Battle.net yet.');
  const known = (state.known || []).find((n) => n.toLowerCase() === full.toLowerCase());
  out.replaceChildren(
    h('div', { class: 'card' },
      h('div', { class: 'armory-head' },
        h('div', {}, h('h2', {}, full), h('p', { class: 'muted', style: 'margin:4px 0 0' }, [c.level ? `Level ${c.level}` : '', c.race, c.class, c.faction].filter(Boolean).join(' ')), c.guild ? h('p', { class: 'muted', style: 'margin:2px 0 0' }, `Guild: ${c.guild}`) : null),
        h('div', { class: 'row', style: 'margin:0' }, c.itemLevel ? h('span', { class: 'chip gold' }, `Item level ${c.itemLevel}`) : null, h('span', { class: 'chip' }, `${equipped} items equipped`), h('span', { class: 'chip muted' }, c.region.toUpperCase()),
          known ? h('a', { class: 'btn', href: `#/player/${encodeURIComponent(known)}` }, 'Loot profile') : null))),
    h('div', { class: 'paperdoll' },
      h('div', { class: 'col' }, LEFT.map((s) => slotCell(c, s))),
      h('div', { class: 'center' }, render),
      h('div', { class: 'col' }, RIGHT.map((s) => slotCell(c, s)))),
    h('div', { class: 'weapons' }, WEAPONS.map((s) => slotCell(c, s))),
    h('p', { class: 'muted' }, c.lastLogin ? `Gear as of their last logout.` : 'Gear as of their last logout. Lookups are cached for 10 minutes.'));
  if (state.me.officer) {
    const raw = h('pre', { class: 'raw' }, 'Loading...');
    const det = h('details', { class: 'card' }, h('summary', {}, 'Officers: raw Battle.net response'), raw);
    det.addEventListener('toggle', async () => { if (det.open && raw.textContent === 'Loading...') { try { raw.textContent = JSON.stringify(await api(`/api/armory/raw?name=${encodeURIComponent(name)}`), null, 2); } catch (e) { raw.textContent = e.message; } } });
    out.append(det);
  }
}

// ---------- officer pages ----------
function gate(view, what) {
  if (!state.me.signedIn) { view.append(...head('OFFICERS', what, null), h('div', { class: 'card' }, h('p', {}, 'Sign in with Discord to continue.'), h('a', { class: 'btn primary', href: '/auth/login' }, 'Sign in with Discord'))); return false; }
  if (!state.me.officer) { view.append(...head('OFFICERS', what, null), note('Your Discord account is not an officer account. Ask an officer to add you.', 'err')); return false; }
  return true;
}

async function pageRoster(view) {
  if (!gate(view, 'Roster')) return;
  const [players, items] = await Promise.all([api('/api/players'), api('/api/item-ids')]);
  view.append(...head('OFFICERS', 'Roster', 'Bring raiders in from Softres.it, then fix any field by hand. Changes save as soon as you leave a field.'));
  const msg = h('div');
  const say = (text, kind) => msg.replaceChildren(note(text, kind));
  const reload = () => route();

  // Softres.it import (by raid id, or paste the export)
  const idBox = h('input', { placeholder: 'Raid id, like tu8jdg', 'aria-label': 'Softres.it raid id', style: 'width:200px' });
  const sbox = h('textarea', { 'aria-label': 'Softres.it export', placeholder: 'Or paste the Softres.it export here', style: 'min-height:70px' });
  const weekBox = h('input', { type: 'date', 'aria-label': 'Raid week', title: 'Any day of that week, Monday to Sunday. Leave empty for this week. A new raid week starts Tuesday at 14:00 UTC.' });
  const sout = h('div');
  const runSoftres = async () => {
    sout.replaceChildren();
    const body = idBox.value.trim() ? { id: idBox.value.trim() } : { text: sbox.value };
    if (weekBox.value) body.week = weekBox.value;
    try {
      const r = await api('/api/softres', body);
      sout.append(note(`Reserves for the week of ${weekDay(r.week)}: ${r.players} raiders${r.added.length ? `, ${r.added.length} added to the roster (${r.added.join(', ')})` : ''}. ${r.changed ? 'Weeks were counted.' : 'Nothing new to count (already imported).'}`, 'ok'));
      sbox.value = ''; idBox.value = '';
      setTimeout(reload, 1800);
    } catch (e) { sout.append(note(e.message, 'err')); }
  };
  view.append(h('div', { class: 'card' }, h('h3', {}, 'Import from Softres.it'),
    h('div', { class: 'row', style: 'margin-top:0' }, idBox, h('label', { class: 'muted' }, 'Week of ', weekBox)), sbox,
    h('div', { class: 'row' }, h('button', { class: 'primary', onclick: runSoftres }, 'Import reserves'), h('span', { class: 'muted' }, 'New names join the roster. Importing the same list twice counts once.')), sout));

  // add a raider
  const nName = h('input', { placeholder: 'First name and surname', 'aria-label': 'New raider name' });
  const nClass = h('select', { 'aria-label': 'New raider class' }, h('option', { value: '' }, 'Class'), CLASSES.map((c) => h('option', { value: c }, c[0] + c.slice(1).toLowerCase())));
  view.append(msg, h('div', { class: 'card' }, h('h3', {}, 'Add a raider'), h('div', { class: 'row', style: 'margin:0' }, nName, nClass,
    h('button', { class: 'primary', onclick: async () => { try { const r = await api('/api/player/add', { name: nName.value, class: nClass.value }); say(`Added ${r.name}.`, 'ok'); reload(); } catch (e) { say(e.message, 'err'); } } }, 'Add raider'))));

  // edit every field
  const save = async (p, body, label) => { try { const r = await api('/api/player', { name: p.name, ...body }); say(`Saved ${label || r.name}.`, 'ok'); if (body.newName) reload(); } catch (e) { say(e.message, 'err'); } };
  const winCell = (p, key) => h('td', { class: 'num' }, h('input', { type: 'number', min: 0, max: 99, value: (p.wins || {})[key] || 0, 'aria-label': `${key} wins for ${p.name}`, style: 'width:54px;padding:6px 8px', onchange: (e) => save(p, { wins: { [key]: e.target.value } }, p.name) }));
  view.append(h('div', { class: 'card' }, h('h3', {}, `Raiders (${players.length})`), players.length ? h('table', { class: 'edit' }, h('thead', {}, h('tr', {}, h('th', {}, 'Name'), h('th', {}, 'Class'), h('th', {}, 'Spec'), h('th', { class: 'num' }, 'MS armor'), h('th', { class: 'num' }, 'MS weapon'), h('th', { class: 'num' }, 'Reserve'), h('th', { class: 'num' }, 'OS'), h('th', { class: 'num' }, 'TM'), h('th', {}))),
    h('tbody', {}, players.map((p) => h('tr', {},
      h('td', {}, h('input', { value: p.name, 'aria-label': `Name for ${p.name}`, style: `width:150px;color:${CLASS_COLOR[p.class] || 'inherit'};font-weight:700`, onchange: (e) => { const v = e.target.value.trim(); if (v && v !== p.name) save(p, { newName: v }); } })),
      h('td', {}, h('select', { 'aria-label': `Class for ${p.name}`, onchange: (e) => save(p, { class: e.target.value }, p.name) }, h('option', { value: '' }, '-'), CLASSES.map((c) => h('option', { value: c, selected: c === p.class }, c[0] + c.slice(1).toLowerCase())))),
      h('td', {}, h('input', { value: p.spec || '', 'aria-label': `Spec for ${p.name}`, placeholder: '-', style: 'width:105px', onchange: (e) => save(p, { spec: e.target.value }, p.name) })),
      winCell(p, 'msArmor'), winCell(p, 'msWeapon'), winCell(p, 'reserve'), winCell(p, 'os'), winCell(p, 'tm'),
      h('td', {}, h('button', { class: 'danger', onclick: async () => { if (!window.confirm(`Remove ${p.name} from the roster? Their weeks and win counts go with them. A snapshot is kept so you can go back.`)) return; try { await api('/api/player/remove', { name: p.name }); say(`Removed ${p.name}.`, 'ok'); reload(); } catch (e) { say(e.message, 'err'); } } }, 'Remove')))))) : h('div', { class: 'empty' }, 'No raiders yet. Import from Softres.it above.')));

  // item names
  view.append(h('div', { class: 'card' }, h('h3', {}, 'Item names'), items.length ? h('table', {}, h('thead', {}, h('tr', {}, h('th', {}, 'Item id'), h('th', {}, 'Name'))),
    h('tbody', {}, items.map((it) => h('tr', {}, h('td', { class: 'muted' }, it.id), h('td', {}, h('input', { value: it.name, 'aria-label': `Name for item ${it.id}`, placeholder: 'Type the name', onchange: async (e) => { try { await api('/api/item', { id: it.id, name: e.target.value.trim() }); say(`Saved item ${it.id}.`, 'ok'); } catch (x) { say(x.message, 'err'); } } })))))) : h('div', { class: 'empty' }, 'No items yet.')));
}

async function pageSync(view) {
  if (!gate(view, 'Sync')) return;
  view.append(...head('OFFICERS', 'Sync', 'The addon is the source of truth. Bring its data in here, or send this site\'s data back to the addon.'));

  // 1) addon export in
  const box = h('textarea', { 'aria-label': 'Addon export string', placeholder: 'Paste the export from /pxl export (starts with PXL1:)' });
  const out = h('div');
  const card = h('div', { class: 'card' }, h('h3', {}, 'Import an addon export'), box,
    h('div', { class: 'row' }, h('button', { class: 'primary', onclick: preview }, 'Review'), h('span', { class: 'muted' }, 'Nothing changes until you confirm.')), out);
  async function preview() {
    out.replaceChildren();
    try {
      const r = await api('/api/import/preview', { text: box.value });
      if (r.first) {
        out.append(note(`This site has no data yet. The export has ${r.players} raiders${r.exportedBy ? ` and came from ${r.exportedBy}` : ''}.`),
          h('button', { class: 'primary', onclick: () => commit({ mode: 'first', text: box.value }) }, 'Import it'));
        return;
      }
      const choices = {};
      const picks = new Map();
      const total = r.conflicts.length;
      const status = h('span', { class: 'muted' });
      const confirm = h('button', { class: 'primary', onclick: () => commit({ pendingId: r.pendingId, choices }) }, 'Apply');
      const update = () => { const left = total - Object.keys(choices).length; status.textContent = left ? `${left} still need an answer` : 'All answered'; confirm.disabled = left > 0; };
      const choose = (id, val) => { choices[id] = val; for (const [v, b] of picks.get(id)) b.classList.toggle('pick', v === val); update(); };
      const setAll = (val) => r.conflicts.forEach((c) => choose(c.id, val));
      out.append(note(`${r.newPlayers.length} new raiders, ${total} differences, ${r.logAdds} award entries to add${r.exportedBy ? `. Exported by ${r.exportedBy}` : ''}.`));
      if (r.newPlayers.length) out.append(h('p', { class: 'muted' }, `New: ${r.newPlayers.join(', ')}`));
      if (total) {
        out.append(h('div', { class: 'row' }, h('button', { onclick: () => setAll('theirs') }, 'Take all from the export'), h('button', { onclick: () => setAll('mine') }, 'Keep all on the site'), status),
          h('table', { class: 'diff' }, h('thead', {}, h('tr', {}, h('th', {}, 'What'), h('th', {}, 'On the site'), h('th', {}, 'In the export'), h('th', {}, 'Use'))),
            h('tbody', {}, r.conflicts.map((c) => {
              const m = new Map();
              const mk = (val, label) => { const b = h('button', { onclick: () => choose(c.id, val) }, label); m.set(val, b); return b; };
              const cell = h('div', { class: 'choice' }, mk('mine', 'Site'), mk('theirs', 'Export'));
              picks.set(c.id, m);
              return h('tr', {}, h('td', {}, c.text), h('td', {}, String(c.mine)), h('td', {}, String(c.theirs)), h('td', {}, cell));
            }))));
      }
      out.append(h('div', { class: 'row' }, confirm,
        h('button', { class: 'danger', onclick: () => { if (confirm_('Replace everything on the site with this export? Anything not in the export is lost (a backup snapshot is kept).')) commit({ mode: 'mirror', text: box.value }); } }, 'Replace everything instead')));
      update();
    } catch (e) { out.append(note(e.message, 'err')); }
  }
  const confirm_ = (m) => window.confirm(m);
  async function commit(body) {
    try { await api('/api/import/apply', body); out.replaceChildren(note('Done. The site now shows the new data.', 'ok')); box.value = ''; }
    catch (e) { out.replaceChildren(note(e.message, 'err')); }
  }
  view.append(card);

  // 2) export out
  const ebox = h('textarea', { 'aria-label': 'Export string for the addon', readonly: true, placeholder: 'Press Create to make a string for the addon' });
  view.append(h('div', { class: 'card' }, h('h3', {}, 'Send the site\'s data to the addon'), ebox,
    h('div', { class: 'row' }, h('button', { onclick: async () => { try { const r = await api('/api/export'); ebox.value = r.text; ebox.select(); } catch (e) { ebox.value = ''; ebox.placeholder = e.message; } } }, 'Create string'),
      h('span', { class: 'muted' }, 'In the addon: /pxl export, paste it in the Import box and review the differences. Or press Add past winners only.'))));
}

async function pageHistory(view) {
  if (!gate(view, 'History')) return;
  const hist = await api('/api/history');
  view.append(...head('OFFICERS', 'History', 'Every change made on the site, and snapshots you can go back to.'));
  const msg = h('div');
  view.append(msg,
    h('div', { class: 'card' }, h('h3', {}, 'Snapshots'), hist.snapshots.length ? h('table', {}, h('thead', {}, h('tr', {}, h('th', {}, 'Saved'), h('th', {}, 'Before'), h('th', {}, 'By'), h('th', {}))),
      h('tbody', {}, hist.snapshots.map((s) => h('tr', {}, h('td', {}, when(s.at)), h('td', { class: 'muted' }, `${s.source || ''} ${s.note || ''}`), h('td', {}, s.who || ''),
        h('td', {}, h('button', { onclick: async () => { if (!window.confirm('Go back to how the site looked before this change?')) return; try { await api('/api/snapshot/restore', { id: s.id }); msg.replaceChildren(note('Restored.', 'ok')); } catch (e) { msg.replaceChildren(note(e.message, 'err')); } } }, 'Go back to this'))))))
      : h('div', { class: 'empty' }, 'No snapshots yet. One is saved before every change.')),
    h('div', { class: 'card' }, h('h3', {}, 'Changes'), hist.audit.length ? h('table', {}, h('thead', {}, h('tr', {}, h('th', {}, 'When'), h('th', {}, 'Who'), h('th', {}, 'What'))),
      h('tbody', {}, hist.audit.map((a) => h('tr', {}, h('td', { class: 'muted' }, when(a.at)), h('td', {}, a.who), h('td', {}, a.action, h('span', { class: 'muted' }, ` ${Object.entries(a.detail).map(([k, v]) => `${k}: ${typeof v === 'object' ? JSON.stringify(v) : v}`).join(', ')}`))))))
      : h('div', { class: 'empty' }, 'Nothing yet.')));
}

// ---------- shell ----------
const PAGES = {
  '': pageHome, player: pagePlayer, reserves: pageReserves, awards: pageAwards, armory: pageArmory,
  roster: pageRoster, manage: pageRoster, sync: pageSync, history: pageHistory,
};

function renderNav(route) {
  const link = (href, label, key) => h('a', { href, class: route === key || (key === 'roster' && route === 'manage') || (key === '' && route === 'player') ? 'on' : '' }, label);
  const nav = $('#nav');
  nav.replaceChildren(link('#/', 'Raiders', ''), link('#/reserves', 'Reserves', 'reserves'), link('#/awards', 'Loot history', 'awards'), link('#/armory', 'Armory', 'armory'));
  if (state.me.officer) nav.append(h('span', { class: 'sep', 'aria-hidden': 'true' }), link('#/roster', 'Roster', 'roster'), link('#/sync', 'Sync', 'sync'), link('#/history', 'History', 'history'));
}

function renderAccount() {
  const a = $('#account');
  const me = state.me;
  if (me.signedIn) {
    a.replaceChildren(...[me.avatar ? h('img', { class: 'avatar', src: me.avatar, alt: '' }) : null, h('span', {}, me.name), me.officer ? h('span', { class: 'chip gold', style: 'margin-left:8px' }, 'Officer') : null,
      h('button', { style: 'margin-left:12px', onclick: async () => { await api('/auth/logout', {}); state.me = { signedIn: false, officer: false }; renderAccount(); route(); } }, 'Sign out')].filter(Boolean));
  } else if (me.signInReady) a.replaceChildren(h('a', { class: 'btn', href: '/auth/login' }, 'Officer sign in'));
  else a.replaceChildren();
}

async function route() {
  const hash = location.hash.replace(/^#\/?/, '').split('?')[0];
  const [key, ...rest] = hash.split('/');
  const view = $('#view');
  view.replaceChildren();
  renderNav(key);
  const page = PAGES[key] || pageHome;
  try { await page(view, decodeURIComponent(rest.join('/'))); } catch (e) { view.replaceChildren(note(e.message, 'err')); }
  window.scrollTo(0, 0);
}

(async function start() {
  try { state.me = await api('/api/me'); } catch { /* public pages still work */ }
  try { state.known = (await api('/api/players')).map((p) => p.name); } catch { /* ignore */ }
  try { const s = await api('/api/summary'); const w = $('#week'); if (w) w.textContent = s.week ? `Week of ${weekDay(s.week)}` : ''; } catch { /* ignore */ }
  renderAccount();
  window.addEventListener('hashchange', route);
  route();
})();
