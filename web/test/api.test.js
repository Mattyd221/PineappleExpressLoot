'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const zlib = require('node:zlib');
const { createApp } = require('../server/index');
const codec = require('../server/codec');

const baseDoc = () => ({
  format: 1, exportedAt: 1790000000, exportedBy: 'Seebo', currentWeek: '2026-12-14',
  cfg: { weekCap: 6, reservesPerPlayer: 2, baseRoll: 100, maxMsArmorWins: 1, maxMsWeaponWins: 1, maxReserveWins: 2 },
  players: { Seebo: { class: 'SHAMAN' }, 'Deckard Pain': { class: 'MAGE' } },
  wins: { Seebo: { msArmor: 1, msWeapon: 0, reserve: 0, os: 0, tm: 0 }, 'Deckard Pain': { msArmor: 0, msWeapon: 0, reserve: 0, os: 1, tm: 0 } },
  weeks: { Seebo: { 278616: 3 }, 'Deckard Pain': { 278930: 1 } },
  spent: { Seebo: {}, 'Deckard Pain': {} },
  active: { Seebo: { 278616: true }, 'Deckard Pain': { 278930: true } },
  counted: { Seebo: { 278616: true }, 'Deckard Pain': { 278930: true } },
  applied: {}, nextId: 1, archive: [], trades: [], prio: {}, bis: [], bisCfg: { maxRank: 3, bySpec: false },
  log: [{ type: 'win', id: 1, t: 1790000100, name: 'Seebo', item: 278616, kind: 'MS', weeks: 2, category: 'armor', field: 'msArmor', by: 'Seebo' }],
  items: { 278616: 'Mask of the Dreadmother' },
});

async function boot(extraEnv = {}, deps = {}) {
  const { server } = createApp({ DB_FILE: ':memory:', DEV_LOGIN: '1', BASE_URL: 'http://localhost', ...extraEnv }, deps);
  await new Promise((r) => server.listen(0, r));
  const base = `http://127.0.0.1:${server.address().port}`;
  let cookie = '';
  const call = async (path, body, opts = {}) => {
    const res = await fetch(base + path, {
      method: body === undefined ? 'GET' : 'POST', redirect: 'manual',
      headers: { ...(body !== undefined ? { 'Content-Type': 'application/json' } : {}), ...(opts.anon ? {} : { Cookie: cookie }) },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    let data = null;
    try { data = await res.clone().json(); } catch { /* none */ }
    return { status: res.status, data, res };
  };
  const login = async () => {
    const r = await fetch(base + '/auth/login', { redirect: 'manual' });
    cookie = r.headers.getSetCookie().map((c) => c.split(';')[0]).filter((c) => c.startsWith('pxl_session=') && c.length > 14)[0] || '';
  };
  return { server, call, login };
}

test('codec round-trips and rejects junk', () => {
  const d = baseDoc();
  assert.deepEqual(codec.decodeExport(codec.encodeExport(d)).players, d.players);
  assert.throws(() => codec.decodeExport('nope'), /should start with PXL1/);
  assert.throws(() => codec.decodeExport('PXL1:!!!'), /cut off/);
  const sr = Buffer.from(zlib.deflateSync(JSON.stringify({ softreserves: [] }))).toString('base64');
  assert.deepEqual(codec.decodeSoftres(sr).softreserves, []);
  assert.throws(() => codec.decodeSoftres('###'), /not a Softres/);
});

test('real addon export decodes', { skip: !require('node:fs').existsSync('/tmp/fixture.pxl') }, () => {
  const d = codec.decodeExport(require('node:fs').readFileSync('/tmp/fixture.pxl', 'utf8'));
  assert.ok(Object.keys(d.players).length >= 1);
});

test('public pages are open, changes need an officer', async () => {
  const { server, call } = await boot();
  assert.equal((await call('/api/summary', undefined, { anon: true })).status, 200);
  assert.equal((await call('/api/export', undefined, { anon: true })).status, 401);
  assert.equal((await call('/api/import/preview', { text: 'x' }, { anon: true })).status, 401);
  assert.equal((await call('/api/player', { name: 'x', class: 'MAGE' }, { anon: true })).status, 401);
  const noJson = await fetch(`http://127.0.0.1:${server.address().port}/api/softres`, { method: 'POST', headers: { 'Content-Type': 'text/plain' }, body: '{}' });
  assert.equal(noJson.status, 401);
  server.close();
});

test('first import, public lookups, merge with conflicts, export back', async () => {
  const { server, call, login } = await boot();
  await login();
  const me = (await call('/api/me')).data;
  assert.ok(me.signedIn && me.officer);

  const text = codec.encodeExport(baseDoc());
  const pv = (await call('/api/import/preview', { text })).data;
  assert.equal(pv.first, true);
  assert.equal(pv.players, 2);
  assert.equal((await call('/api/import/apply', { mode: 'first', text })).status, 200);

  const sum = (await call('/api/summary', undefined, { anon: true })).data;
  assert.equal(sum.players, 2);
  assert.equal(sum.reserves, 2);
  const p = (await call('/api/player?name=seebo', undefined, { anon: true })).data;
  assert.equal(p.name, 'Seebo');
  assert.deepEqual(p.reserves[0].range, [50, 150]);          // 3 weeks
  assert.equal(p.caps.msArmor.used, 1);
  assert.equal(p.reserves[0].name, 'Mask of the Dreadmother');
  assert.equal((await call('/api/player?name=Deckard%20Pain', undefined, { anon: true })).data.name, 'Deckard Pain');
  assert.equal((await call('/api/player?name=nobody', undefined, { anon: true })).status, 404);
  const items = (await call('/api/reserves/items', undefined, { anon: true })).data;
  assert.equal(items.length, 2);
  assert.equal((await call('/api/awards', undefined, { anon: true })).data.length, 1);

  // a second export that disagrees
  const next = baseDoc();
  next.players.Seebo.class = 'PALADIN';
  next.weeks.Seebo[278616] = 4;
  next.players.Newbie = { class: 'ROGUE' };
  next.wins.Newbie = { msArmor: 0, msWeapon: 0, reserve: 0, os: 0, tm: 0 };
  next.log.push({ type: 'win', t: 1790000500, name: 'Deckard Pain', item: 278930, kind: 'OS', weeks: 1 });
  const pv2 = (await call('/api/import/preview', { text: codec.encodeExport(next) })).data;
  assert.equal(pv2.first, false);
  assert.deepEqual(pv2.newPlayers, ['Newbie']);
  assert.equal(pv2.conflicts.length, 2);
  assert.equal(pv2.logAdds, 1);

  const early = await call('/api/import/apply', { pendingId: pv2.pendingId, choices: {} });
  assert.equal(early.status, 400);                              // nothing is applied until every row has an answer
  const cls = pv2.conflicts.find((c) => c.field === 'class');
  const weeks = pv2.conflicts.find((c) => c.kind === 'weeks');
  const done = await call('/api/import/apply', { pendingId: pv2.pendingId, choices: { [cls.id]: 'theirs', [weeks.id]: 'mine' } });
  assert.equal(done.status, 200);
  const after = (await call('/api/player?name=Seebo', undefined, { anon: true })).data;
  assert.equal(after.class, 'PALADIN');                          // taken from the export
  assert.equal(after.reserves[0].weeks, 3);                      // kept on the site
  assert.equal((await call('/api/players', undefined, { anon: true })).data.length, 3);
  assert.equal((await call('/api/awards', undefined, { anon: true })).data.length, 2);

  const exp = (await call('/api/export')).data.text;
  const back = codec.decodeExport(exp);
  assert.equal(back.players.Seebo.class, 'PALADIN');
  assert.ok(back.exportedBy.startsWith('web:'));

  const hist = (await call('/api/history')).data;
  assert.ok(hist.snapshots.length >= 1 && hist.audit.length >= 2);
  const restore = await call('/api/snapshot/restore', { id: hist.snapshots[0].id });
  assert.equal(restore.status, 200);
  server.close();
});

test('mirror replaces everything and keeps a snapshot', async () => {
  const { server, call, login } = await boot();
  await login();
  await call('/api/import/apply', { mode: 'first', text: codec.encodeExport(baseDoc()) });
  const small = baseDoc();
  delete small.players['Deckard Pain'];
  await call('/api/import/apply', { mode: 'mirror', text: codec.encodeExport(small) });
  assert.equal((await call('/api/players')).data.length, 1);
  const snap = (await call('/api/history')).data.snapshots[0];
  await call('/api/snapshot/restore', { id: snap.id });
  assert.equal((await call('/api/players')).data.length, 2);
  server.close();
});

test('softres import counts a week once and respects the two-reserve limit', async () => {
  const { server, call, login } = await boot();
  await login();
  const sr = (items) => Buffer.from(zlib.deflateSync(JSON.stringify({ softreserves: [{ name: 'Form Issues', class: 'Druid', items }] }))).toString('base64');
  const three = sr([{ id: 1, order: 1 }, { id: 2, order: 2 }, { id: 3, order: 3 }]);
  const r1 = (await call('/api/softres', { text: three, week: '2026-12-14' })).data;
  assert.deepEqual(r1.added, ['Form Issues']);
  assert.equal(r1.changed, true);
  const r2 = (await call('/api/softres', { text: three, week: '2026-12-14' })).data;
  assert.equal(r2.changed, false);
  const p = (await call('/api/player?name=Form%20Issues', undefined, { anon: true })).data;
  assert.equal(p.reserves.length, 2);                            // the third is over the limit
  assert.equal(p.class, 'DRUID');
  assert.equal(p.reserves[0].weeks, 1);
  const r3 = (await call('/api/softres', { text: three, week: '2026-12-21' })).data;
  assert.equal(r3.changed, true);
  assert.equal((await call('/api/player?name=Form%20Issues', undefined, { anon: true })).data.reserves[0].weeks, 2);
  assert.equal((await call('/api/softres', { text: 'junk' })).status, 400);
  server.close();
});

test('manage: class and item names', async () => {
  const { server, call, login } = await boot();
  await login();
  await call('/api/import/apply', { mode: 'first', text: codec.encodeExport(baseDoc()) });
  assert.equal((await call('/api/player', { name: 'Deckard Pain', class: 'priest' })).status, 200);
  assert.equal((await call('/api/player', { name: 'Deckard Pain', class: 'king' })).status, 400);
  assert.equal((await call('/api/player', { name: 'Ghost', class: 'mage' })).status, 404);
  assert.equal((await call('/api/players')).data.find((x) => x.name === 'Deckard Pain').class, 'PRIEST');
  assert.equal((await call('/api/players')).data.find((x) => x.name === 'Deckard Pain').rank, undefined);
  await call('/api/item', { id: 278930, name: 'Green Hat' });
  assert.equal((await call('/api/player?name=Deckard%20Pain')).data.reserves[0].name, 'Green Hat');
  assert.equal((await call('/api/item', { id: 'abc', name: 'x' })).status, 400);
  server.close();
});

test('static pages are served', async () => {
  const { server } = await boot();
  const base = `http://127.0.0.1:${server.address().port}`;
  const idx = await fetch(base + '/');
  assert.equal(idx.status, 200);
  assert.match(await idx.text(), /Pineapple Express Loot/);
  assert.equal((await fetch(base + '/app.js')).status, 200);
  assert.equal((await fetch(base + '/../package.json')).status, 200);   // falls back to the app, never a file outside public
  const trav = await fetch(base + '/..%2f..%2fetc%2fpasswd');
  assert.doesNotMatch(await trav.text(), /root:/);
  server.close();
});

test('raider page lists every reserve with weeks, current week flagged, and past loot is public', async () => {
  const { server, call, login } = await boot();
  await login();
  const doc = baseDoc();
  doc.weeks.Seebo[111] = 3; doc.weeks.Seebo[222] = 2; doc.spent.Seebo[222] = 1;
  await call('/api/import/apply', { mode: 'first', text: codec.encodeExport(doc) });
  const p = (await call('/api/player?name=Seebo', undefined, { anon: true })).data;
  const byId = Object.fromEntries(p.history.map((r) => [r.id, r]));
  assert.equal(byId[278616].reservedNow, true);
  assert.equal(byId[111].reservedNow, false);
  assert.equal(byId[111].current, 3);
  assert.deepEqual(byId[111].range, [50, 150]);
  assert.equal(byId[222].current, 1);
  assert.equal(p.history[0].id, 278616, 'this week first');
  assert.equal(p.awards.length, 1);
  assert.equal((await call('/api/awards?player=Seebo', undefined, { anon: true })).data.length, 1);
  server.close();
});

test('roster: add, edit every field, rename, remove; anonymous is read-only', async () => {
  const { server, call, login } = await boot();
  await login();
  await call('/api/import/apply', { mode: 'first', text: codec.encodeExport(baseDoc()) });
  assert.equal((await call('/api/player/add', { name: 'Newt Gold', class: 'rogue' })).status, 200);
  assert.equal((await call('/api/player/add', { name: 'newt gold' })).status, 409);
  assert.equal((await call('/api/player/add', { name: 'X Y', class: 'bard' })).status, 400);
  assert.equal((await call('/api/player', { name: 'Newt Gold', spec: 'Combat', wins: { os: 2 } })).status, 200);
  assert.equal((await call('/api/player', { name: 'Newt Gold', wins: { os: -1 } })).status, 400);
  assert.equal((await call('/api/player', { name: 'Newt Gold', wins: { bogus: 1 } })).status, 400);
  let n = (await call('/api/players')).data.find((x) => x.name === 'Newt Gold');
  assert.deepEqual([n.class, n.spec, n.wins.os], ['ROGUE', 'Combat', 2]);
  // rename keeps weeks, wins and the loot log together
  assert.equal((await call('/api/player', { name: 'Seebo', newName: 'Seebo Prime' })).status, 200);
  const sp = (await call('/api/player?name=Seebo%20Prime', undefined, { anon: true })).data;
  assert.equal(sp.awards.length, 1);
  assert.equal(sp.history.find((r) => r.id === 278616).current, 3);
  assert.equal((await call('/api/player?name=Seebo', undefined, { anon: true })).status, 404);
  assert.equal((await call('/api/player', { name: 'Deckard Pain', newName: 'seebo prime' })).status, 409);
  assert.equal((await call('/api/player/remove', { name: 'Newt Gold' })).status, 200);
  assert.equal((await call('/api/player/remove', { name: 'Newt Gold' })).status, 404);
  for (const path of ['/api/player/add', '/api/player/remove', '/api/player']) assert.equal((await call(path, { name: 'Deckard Pain', class: 'MAGE' }, { anon: true })).status, 401);
  server.close();
});

test('softres import by raid id (fetched server side) and by paste', async () => {
  const seen = [];
  const fakeFetch = async (url) => {
    seen.push(String(url));
    if (!String(url).includes('abc123')) return { ok: false, status: 404, json: async () => { throw new Error('no'); } };
    return { ok: true, status: 200, json: async () => ({ softreserves: [{ name: 'Form Issues', class: 'Mage', items: [{ id: 278616, order: 0 }] }] }) };
  };
  const { server, call, login } = await boot({ SOFTRES_API: 'https://softres.example/api/raid' }, { fetch: fakeFetch });
  await login();
  const r = (await call('/api/softres', { id: 'https://softres.it/raid/abc123', week: '2026-12-14' }));
  assert.equal(r.status, 200);
  assert.deepEqual(r.data.added, ['Form Issues']);
  assert.ok(seen[0].endsWith('/abc123'));
  assert.equal((await call('/api/softres', { id: 'nope99' })).status, 502);
  assert.equal((await call('/api/softres', { id: '../x' })).status, 400);
  const p = (await call('/api/player?name=Form%20Issues', undefined, { anon: true })).data;
  assert.equal(p.reserves[0].id, 278616);
  server.close();
});

test('armory: needs credentials, validates names, reads Battle.net, caches, officer-only raw', async () => {
  const calls = [];
  const fakeFetch = async (url, opts = {}) => {
    const u = String(url); calls.push(u);
    const json = (data, status = 200) => ({ ok: status === 200, status, json: async () => data });
    if (u.startsWith('https://oauth.battle.net/token')) return json({ access_token: 'tok', expires_in: 3600 });
    if (!/Bearer tok/.test(opts.headers && opts.headers.Authorization)) return json({}, 401);
    if (u.includes('/character/deckard-pain/equipment')) return json({ equipped_items: [{ slot: { type: 'HEAD' }, item: { id: 5 }, name: 'Crown of Tests', quality: { type: 'EPIC' }, level: { value: 70 }, enchantments: [{ display_string: 'Enchanted: Arcanum' }] }] });
    if (u.includes('/character/deckard-pain/character-media')) return json({ assets: [{ key: 'main-raw', value: 'https://render.worldofwarcraft.com/forever-us/character/x.png' }] });
    if (u.includes('/character/deckard-pain/appearance') || u.includes('/character/deckard-pain/statistics')) return json({}, 404);
    if (u.includes('/character/deckard-pain?')) return u.includes('forever-us') ? json({ name: 'Deckard', surname: 'Pain', level: 70, race: { name: 'Orc' }, character_class: { name: 'Hunter' }, faction: { name: 'Horde' }, equipped_item_level: 80, guild: { name: 'Pineapple Express' } }) : json({}, 404);
    return json({}, 404);
  };
  let boots = await boot({}, { fetch: fakeFetch });
  assert.equal((await boots.call('/api/armory?name=Deckard%20Pain', undefined, { anon: true })).status, 503);
  boots.server.close();

  boots = await boot({ BNET_CLIENT_ID: 'id', BNET_CLIENT_SECRET: 'secret', ARMORY_REGION: 'eu' }, { fetch: fakeFetch });
  const { call, login, server } = boots;
  assert.equal((await call('/api/armory?name=Solo', undefined, { anon: true })).status, 400);
  assert.equal((await call('/api/me', undefined, { anon: true })).data.armory, true);
  const r = await call('/api/armory?name=Deckard%20Pain', undefined, { anon: true });
  assert.equal(r.status, 200);
  assert.equal(r.data.region, 'us', 'falls back to the other region');
  assert.equal(r.data.class, 'Hunter');
  assert.equal(r.data.guild, 'Pineapple Express');
  assert.equal(r.data.items.HEAD.name, 'Crown of Tests');
  assert.deepEqual(r.data.items.HEAD.enchants, ['Enchanted: Arcanum']);
  assert.match(r.data.render, /render\.worldofwarcraft\.com/);
  const before = calls.length;
  await call('/api/armory?name=deckard%20pain', undefined, { anon: true });
  assert.equal(calls.length, before, 'second lookup comes from the cache');
  assert.equal((await call('/api/armory?name=Nobody%20Here', undefined, { anon: true })).status, 404);
  assert.equal((await call('/api/armory/raw?name=Deckard%20Pain', undefined, { anon: true })).status, 401);
  await login();
  assert.ok((await call('/api/armory/raw?name=Deckard%20Pain')).data.profile);
  server.close();
});

test('diff/apply syncs currentWeek, winsWeek, active reserves (+ counted), and award void status', () => {
  const diff = require('../server/diff');
  const cur = baseDoc();
  cur.winsWeek = '2026-12-14';
  const inc = structuredClone(cur);
  inc.currentWeek = '2026-12-21';
  inc.winsWeek = '2026-12-21';
  inc.active.Seebo = { 278616: true, 999999: true };
  inc.counted.Seebo = { 278616: true, 999999: true };
  inc.log[0].void = true;

  const d = diff.diff(cur, inc);
  const kinds = Object.fromEntries(['meta', 'active', 'void'].map((k) => [k, d.conflicts.filter((c) => c.kind === k).length]));
  assert.equal(kinds.meta, 2);
  assert.equal(kinds.active, 1);
  assert.equal(kinds.void, 1);

  const keepMine = diff.apply(cur, inc, d, Object.fromEntries(d.conflicts.map((c) => [c.id, 'mine'])));
  assert.equal(keepMine.currentWeek, '2026-12-14');
  assert.equal(keepMine.active.Seebo[999999], undefined);
  assert.equal(Boolean(keepMine.log[0].void), false);

  const takeTheirs = diff.apply(cur, inc, d, Object.fromEntries(d.conflicts.map((c) => [c.id, 'theirs'])));
  assert.equal(takeTheirs.currentWeek, '2026-12-21');
  assert.equal(takeTheirs.winsWeek, '2026-12-21');
  assert.equal(takeTheirs.active.Seebo[999999], true);
  assert.equal(takeTheirs.counted.Seebo[999999], true);
  assert.equal(takeTheirs.log[0].void, true);
});

test('the raid week starts Tuesday 14:00 UTC', () => {
  const rules = require('../server/rules.js');
  assert.equal(rules.weekId(new Date('2026-12-22T13:59:59Z')), '2026-12-14');
  assert.equal(rules.weekId(new Date('2026-12-22T14:00:00Z')), '2026-12-21');
  assert.equal(rules.weekId(new Date('2026-12-28T12:00:00Z')), '2026-12-21');
  assert.equal(rules.mondayOf(new Date('2026-12-22')), '2026-12-21', 'a picked Tuesday is the same week as its Monday');
  assert.equal(rules.mondayOf(new Date('2026-12-21')), '2026-12-21');
});
