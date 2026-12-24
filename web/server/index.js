'use strict';
const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { open } = require('./db');
const { makeAuth } = require('./auth');
const codec = require('./codec');
const rules = require('./rules');
const views = require('./views');
const { diff, apply } = require('./diff');
const { makeArmory } = require('./armory');

const PUBLIC = path.join(__dirname, '..', 'public');
const MIME = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8', '.png': 'image/png', '.ttf': 'font/ttf', '.svg': 'image/svg+xml', '.ico': 'image/x-icon' };
const CLASSES = ['DRUID', 'HUNTER', 'MAGE', 'PALADIN', 'PRIEST', 'ROGUE', 'SHAMAN', 'WARLOCK', 'WARRIOR'];
function cleanName(n) {
  const v = String(n || '').trim().replace(/\s+/g, ' ');
  if (!v || v.length > 40) throw new HttpError(400, 'Give the raider a name (up to 40 letters).');
  return v;
}

class HttpError extends Error { constructor(status, message) { super(message); this.status = status; } }

function createApp(env = process.env, deps = {}) {
  const db = open(env.DB_FILE || path.join(__dirname, '..', 'data', 'pineapple.db'));
  const auth = makeAuth(db, env);
  const armory = makeArmory(env, deps.fetch || globalThis.fetch);
  const hits = new Map();
  const limited = (req) => {
    const ip = req.socket.remoteAddress || '';
    const now = Date.now();
    const list = (hits.get(ip) || []).filter((t) => t > now - 60000);
    list.push(now);
    hits.set(ip, list);
    if (hits.size > 5000) hits.clear();
    return list.length > 30;
  };
  const names = () => JSON.parse(db.getKv('itemNames') || '{}');

  const send = (res, status, body, headers = {}) => {
    const isStr = typeof body === 'string' || Buffer.isBuffer(body);
    res.writeHead(status, { 'Content-Type': isStr ? 'text/plain; charset=utf-8' : 'application/json', 'Cache-Control': 'no-store', ...headers });
    res.end(isStr ? body : JSON.stringify(body));
  };

  async function readJson(req) {
    if (!String(req.headers['content-type'] || '').includes('application/json')) throw new HttpError(415, 'Send JSON.');
    const chunks = [];
    let size = 0;
    for await (const c of req) {
      size += c.length;
      if (size > 8 * 1024 * 1024) throw new HttpError(413, 'That is too large.');
      chunks.push(c);
    }
    try { return JSON.parse(Buffer.concat(chunks).toString('utf8') || '{}'); } catch { throw new HttpError(400, 'Bad JSON.'); }
  }

  const needOfficer = (req) => {
    const s = auth.sessionOf(req);
    if (!s) throw new HttpError(401, 'Sign in with Discord first.');
    if (!s.officer) throw new HttpError(403, 'Only officers can do that.');
    return s;
  };

  function previewImport(text, who) {
    const doc = codec.decodeExport(text);
    const incoming = rules.normalize(doc);
    const current = db.getState();
    if (!db.hasData()) {
      return { first: true, players: Object.keys(incoming.players).length, exportedBy: doc.exportedBy || null, exportedAt: doc.exportedAt || null, week: incoming.currentWeek };
    }
    const d = diff(current, incoming);
    const id = crypto.randomBytes(8).toString('hex');
    db.pendingPut(id, who, incoming, d);
    return { first: false, pendingId: id, newPlayers: d.newPlayers, conflicts: d.conflicts, logAdds: d.logAdds, exportedBy: doc.exportedBy || null, exportedAt: doc.exportedAt || null, week: incoming.currentWeek };
  }

  // Softres.it by raid id. Softres can refuse automated requests, so pasting the export stays available.
  async function fetchSoftres(rawId) {
    const id = String(rawId || '').trim().replace(/^.*\//, '');
    if (!/^[a-z0-9]{4,16}$/i.test(id)) throw new HttpError(400, 'A Softres.it raid id is letters and numbers, like tu8jdg.');
    const base = (env.SOFTRES_API || 'https://softres.it/api/raid').replace(/\/$/, '');
    let res;
    try { res = await (deps.fetch || globalThis.fetch)(`${base}/${id}`, { headers: { Accept: 'application/json' }, signal: AbortSignal.timeout(10000) }); } catch { throw new HttpError(502, 'Could not reach Softres.it. Paste the export instead.'); }
    let doc = null;
    try { doc = await res.json(); } catch { /* not json */ }
    if (!res.ok || !doc) throw new HttpError(502, `Softres.it did not give back that raid (${res.status}). Check the id, or paste the export instead.`);
    if (Array.isArray(doc.softreserves)) return doc;
    const list = doc.reserved || doc.reserves || doc.players;
    if (!Array.isArray(list)) throw new HttpError(502, 'Softres.it answered in a shape this site does not know. Paste the export instead.');
    return { softreserves: list.map((p) => ({ name: p.name || p.character, class: p.class, items: (p.items || p.reserved || []).map((i, n) => ({ id: typeof i === 'object' ? (i.id || i.itemId) : i, order: n })) })) };
  }

  const routes = {
    'GET /api/summary': () => views.summary(db.getState(), db),
    'GET /api/players': () => views.playerList(db.getState()),
    'GET /api/player': (req, url) => {
      const p = views.player(db.getState(), names(), url.searchParams.get('name') || '');
      if (!p) throw new HttpError(404, 'No raider with that name.');
      return p;
    },
    'GET /api/reserves/items': () => views.byItem(db.getState(), names()),
    'GET /api/reserves/players': () => views.byPlayer(db.getState(), names()),
    'GET /api/awards': (req, url) => views.awardsList(db.getState(), names(), {
      player: url.searchParams.get('player') || '', kind: url.searchParams.get('kind') || '', limit: Math.min(Number(url.searchParams.get('limit')) || 200, 1000),
    }),
    'GET /api/armory': async (req, url) => {
      if (limited(req)) throw new HttpError(429, 'Slow down a little and try again in a minute.');
      try { return await armory.lookup(url.searchParams.get('name') || ''); } catch (e) { throw new HttpError(e.status || 502, e.message); }
    },
    'GET /api/armory/raw': async (req, url) => {
      needOfficer(req);
      try { return (await armory.lookup(url.searchParams.get('name') || '', { raw: true })).raw; } catch (e) { throw new HttpError(e.status || 502, e.message); }
    },
    'GET /api/me': (req) => {
      const s = auth.sessionOf(req);
      return { signedIn: !!s, name: s && s.name, avatar: s && s.avatar, officer: !!(s && s.officer), signInReady: !!(auth.cfg.clientId || auth.cfg.devLogin), devLogin: auth.cfg.devLogin, armory: armory.ready() };
    },

    // officers
    'POST /api/import/preview': async (req) => {
      const s = needOfficer(req);
      const { text } = await readJson(req);
      try { return previewImport(text, s.name); } catch (e) { throw new HttpError(400, e.message); }
    },
    'POST /api/import/apply': async (req) => {
      const s = needOfficer(req);
      const { text, pendingId, choices, mode } = await readJson(req);
      if (mode === 'first' || mode === 'mirror') {
        let doc;
        try { doc = rules.normalize(codec.decodeExport(text)); } catch (e) { throw new HttpError(400, e.message); }
        db.setState(doc, s.name, mode, mode === 'mirror' ? 'replaced with an addon export' : 'first import');
        db.audit(s.name, `import ${mode}`, { players: Object.keys(doc.players).length, exportedBy: doc.exportedBy });
        return { ok: true, players: Object.keys(doc.players).length };
      }
      const p = db.pendingGet(pendingId);
      if (!p) throw new HttpError(404, 'That import expired. Paste the string again.');
      let merged;
      try { merged = apply(db.getState(), p.doc, p.diff, choices || {}); } catch (e) { throw new HttpError(400, e.message); }
      const taken = Object.values(choices).filter((c) => c === 'theirs').length;
      db.setState(merged, s.name, 'merge', `${p.diff.conflicts.length} differences`);
      db.pendingDrop(pendingId);
      db.audit(s.name, 'import merge', { newPlayers: p.diff.newPlayers.length, taken, kept: p.diff.conflicts.length - taken, logAdds: p.diff.logAdds });
      return { ok: true };
    },
    'POST /api/softres': async (req) => {
      const s = needOfficer(req);
      const { text, week, id } = await readJson(req);
      let doc;
      try { doc = id ? await fetchSoftres(id) : codec.decodeSoftres(text); } catch (e) { throw new HttpError(e.status || 400, e.message); }
      const { reserves, classes } = rules.softresReserves(doc);
      const state = db.getState();
      const added = [];
      for (const name of Object.keys(reserves)) {
        if (!state.players[name]) {
          state.players[name] = { class: classes[name] || '' };
          state.wins[name] = rules.newWins(); state.weeks[name] = {}; state.spent[name] = {};
          added.push(name);
        } else if (classes[name] && !state.players[name].class) state.players[name].class = classes[name];
      }
      const weekId = /^\d{4}-\d{2}-\d{2}$/.test(week || '') && !Number.isNaN(Date.parse(week)) ? rules.mondayOf(new Date(week)) : rules.weekId();
      const changed = rules.lockWeek(state, weekId, reserves);
      db.setState(state, s.name, 'softres', `week ${weekId}`);
      db.audit(s.name, 'softres import', { week: weekId, players: Object.keys(reserves).length, added: added.length, changed });
      return { ok: true, week: weekId, players: Object.keys(reserves).length, added, changed };
    },
    'GET /api/export': (req) => {
      const s = needOfficer(req);
      const state = db.getState();
      const out = { ...state, format: 1, exportedAt: Math.floor(Date.now() / 1000), exportedBy: `web:${s.name}` };
      db.setKv('lastExportBy', s.name); db.setKv('lastExportAt', Date.now());
      return { text: codec.encodeExport(out) };
    },
    'POST /api/player': async (req) => {
      const s = needOfficer(req);
      const { name, newName, class: cls, spec, wins } = await readJson(req);
      const state = db.getState();
      const p = state.players[name];
      if (!p) throw new HttpError(404, 'No raider with that name.');
      const before = { class: p.class, spec: p.spec, name };
      if (cls !== undefined) { const c = String(cls).toUpperCase(); if (c && !CLASSES.includes(c)) throw new HttpError(400, 'That is not a class.'); p.class = c; }
      if (spec !== undefined) p.spec = String(spec).slice(0, 40);
      if (wins) {
        for (const [k, v] of Object.entries(wins)) {
          if (!(k in state.wins[name])) throw new HttpError(400, `Unknown win type ${k}.`);
          const n = Number(v);
          if (!Number.isInteger(n) || n < 0 || n > 99) throw new HttpError(400, 'Win counts are whole numbers from 0 to 99.');
          state.wins[name][k] = n;
        }
      }
      let finalName = name;
      if (newName !== undefined && String(newName).trim() !== name) {
        finalName = cleanName(newName);
        if (Object.keys(state.players).some((n) => n.toLowerCase() === finalName.toLowerCase())) throw new HttpError(409, 'A raider with that name already exists.');
        for (const m of [state.players, state.wins, state.weeks, state.spent, state.active, state.counted, state.prio]) {
          if (m && Object.prototype.hasOwnProperty.call(m, name)) { m[finalName] = m[name]; delete m[name]; }
        }
        for (const e of state.log) if (e.name === name) e.name = finalName;
      }
      db.setState(state, s.name, 'edit', finalName);
      db.audit(s.name, 'edit player', { before, after: { name: finalName, class: p.class, spec: p.spec }, wins: wins || undefined });
      return { ok: true, name: finalName };
    },
    'POST /api/player/add': async (req) => {
      const s = needOfficer(req);
      const { name, class: cls, spec } = await readJson(req);
      const state = db.getState();
      const clean = cleanName(name);
      if (Object.keys(state.players).some((n) => n.toLowerCase() === clean.toLowerCase())) throw new HttpError(409, 'That raider is already on the roster.');
      const c = String(cls || '').toUpperCase();
      if (c && !CLASSES.includes(c)) throw new HttpError(400, 'That is not a class.');
      state.players[clean] = { class: c, spec: String(spec || '').slice(0, 40) };
      state.wins[clean] = rules.newWins(); state.weeks[clean] = {}; state.spent[clean] = {};
      db.setState(state, s.name, 'add', clean);
      db.audit(s.name, 'add player', { name: clean, class: c });
      return { ok: true, name: clean };
    },
    'POST /api/player/remove': async (req) => {
      const s = needOfficer(req);
      const { name } = await readJson(req);
      const state = db.getState();
      if (!state.players[name]) throw new HttpError(404, 'No raider with that name.');
      for (const m of [state.players, state.wins, state.weeks, state.spent, state.active, state.counted, state.prio]) if (m) delete m[name];
      db.setState(state, s.name, 'remove', name);
      db.audit(s.name, 'remove player', { name });
      return { ok: true };
    },
    'POST /api/item': async (req) => {
      const s = needOfficer(req);
      const { id, name } = await readJson(req);
      if (!/^\d+$/.test(String(id))) throw new HttpError(400, 'Item id must be a number.');
      const all = names();
      if (name) all[id] = String(name).slice(0, 80); else delete all[id];
      db.setKv('itemNames', JSON.stringify(all));
      db.audit(s.name, 'item name', { id, name });
      return { ok: true };
    },
    'GET /api/item-ids': (req) => {
      needOfficer(req);
      const state = db.getState();
      const ids = new Set();
      for (const m of [state.active, state.weeks, state.spent]) for (const p of Object.values(m)) for (const id of Object.keys(p || {})) ids.add(id);
      for (const e of state.log) if (e.item) ids.add(String(e.item));
      const own = names();
      return [...ids].sort((a, b) => a - b).map((id) => ({ id: Number(id), name: own[id] || state.items[id] || '' }));
    },
    'GET /api/history': (req) => {
      needOfficer(req);
      return { audit: db.auditList(100), snapshots: db.snapshotList() };
    },
    'POST /api/snapshot/restore': async (req) => {
      const s = needOfficer(req);
      const { id } = await readJson(req);
      const snap = db.snapshotGet(Number(id));
      if (!snap) throw new HttpError(404, 'That snapshot is gone.');
      db.setState(snap, s.name, 'restore', `snapshot ${id}`);
      db.audit(s.name, 'restore snapshot', { id });
      return { ok: true };
    },
  };

  const html = (res, status, title, message) => send(res, status, `<!doctype html><meta charset=utf-8><title>${title}</title><body style="font:16px system-ui;background:#0d0e0d;color:#e6e6e0;padding:40px"><h2>${title}</h2><p>${message}</p><p><a style="color:#e0b43a" href="/">Back to the site</a></p>`, { 'Content-Type': 'text/html; charset=utf-8' });

  async function handler(req, res) {
    const url = new URL(req.url, 'http://x');
    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.setHeader('Referrer-Policy', 'same-origin');
    res.setHeader('X-Frame-Options', 'DENY');
    res.setHeader('Content-Security-Policy', "default-src 'self'; img-src 'self' https://cdn.discordapp.com https://*.worldofwarcraft.com https://*.blizzard.com data:; style-src 'self' 'unsafe-inline'; script-src 'self'; frame-ancestors 'none'; form-action 'self'");
    try {
      if (url.pathname === '/auth/login') {
        if (auth.cfg.devLogin) {
          auth.startSession(res, { userId: 'dev', name: 'Dev Officer', avatar: null, officer: true });
          res.writeHead(302, { Location: '/#/sync', 'Set-Cookie': res.getHeader('Set-Cookie') }); return res.end();
        }
        if (!auth.cfg.clientId) return html(res, 500, 'Sign-in is not set up', 'Set DISCORD_CLIENT_ID, DISCORD_CLIENT_SECRET and BASE_URL, then restart.');
        const target = auth.loginUrl(res);
        res.writeHead(302, { Location: target, 'Set-Cookie': res.getHeader('Set-Cookie') }); return res.end();
      }
      if (url.pathname === '/auth/callback') {
        try {
          const officer = await auth.callback(req, res, url);
          res.writeHead(302, { Location: officer ? '/#/sync' : '/', 'Set-Cookie': res.getHeader('Set-Cookie') }); return res.end();
        } catch (e) { return html(res, 400, 'Could not sign in', e.message); }
      }
      if (url.pathname === '/auth/logout' && req.method === 'POST') {
        auth.endSession(req, res);
        return send(res, 200, { ok: true }, { 'Set-Cookie': res.getHeader('Set-Cookie') });
      }
      const route = routes[`${req.method} ${url.pathname}`];
      if (route) return send(res, 200, await route(req, url));
      if (url.pathname.startsWith('/api/')) throw new HttpError(404, 'Not found.');

      // static files
      let file = path.normalize(path.join(PUBLIC, url.pathname === '/' ? 'index.html' : url.pathname));
      if (!file.startsWith(PUBLIC) || !fs.existsSync(file) || fs.statSync(file).isDirectory()) file = path.join(PUBLIC, 'index.html');
      res.writeHead(200, { 'Content-Type': MIME[path.extname(file)] || 'application/octet-stream', 'Cache-Control': path.extname(file) === '.ttf' ? 'public, max-age=604800' : 'no-cache' });
      fs.createReadStream(file).pipe(res);
    } catch (e) {
      const status = e.status || 500;
      if (status === 500) console.error(e);
      send(res, status, { error: status === 500 ? 'Something went wrong on the server.' : e.message });
    }
  }

  return { server: http.createServer(handler), db };
}

if (require.main === module) {
  const { server } = createApp();
  const port = Number(process.env.PORT) || 3000;
  server.listen(port, () => console.log(`Pineapple Express Loot site listening on :${port}`));
}

module.exports = { createApp };
