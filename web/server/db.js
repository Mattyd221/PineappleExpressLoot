'use strict';
const { DatabaseSync } = require('node:sqlite');
const fs = require('node:fs');
const path = require('node:path');
const { normalize } = require('./rules');

function open(file) {
  if (file !== ':memory:') fs.mkdirSync(path.dirname(file), { recursive: true });
  const db = new DatabaseSync(file);
  db.exec(`
    PRAGMA journal_mode = WAL;
    CREATE TABLE IF NOT EXISTS kv (key TEXT PRIMARY KEY, value TEXT NOT NULL);
    CREATE TABLE IF NOT EXISTS snapshots (id INTEGER PRIMARY KEY AUTOINCREMENT, at INTEGER NOT NULL, who TEXT, source TEXT, note TEXT, json TEXT NOT NULL);
    CREATE TABLE IF NOT EXISTS pending (id TEXT PRIMARY KEY, at INTEGER NOT NULL, who TEXT, doc TEXT NOT NULL, diff TEXT NOT NULL);
    CREATE TABLE IF NOT EXISTS audit (id INTEGER PRIMARY KEY AUTOINCREMENT, at INTEGER NOT NULL, who TEXT, action TEXT, detail TEXT);
    CREATE TABLE IF NOT EXISTS sessions (id TEXT PRIMARY KEY, user_id TEXT, name TEXT, avatar TEXT, officer INTEGER NOT NULL, expires INTEGER NOT NULL);
  `);
  const q = (sql) => db.prepare(sql);
  const api = {
    raw: db,
    getState() {
      const row = q('SELECT value FROM kv WHERE key = ?').get('state');
      return normalize(row ? JSON.parse(row.value) : {});
    },
    hasData() { return Object.keys(api.getState().players).length > 0; },
    // Saves the state and keeps the previous one as a snapshot (last 40 kept).
    setState(next, who, source, note) {
      const prev = q('SELECT value FROM kv WHERE key = ?').get('state');
      if (prev) {
        q('INSERT INTO snapshots (at, who, source, note, json) VALUES (?, ?, ?, ?, ?)').run(Date.now(), who || null, source || null, note || null, prev.value);
        q('DELETE FROM snapshots WHERE id NOT IN (SELECT id FROM snapshots ORDER BY id DESC LIMIT 40)').run();
      }
      q('INSERT INTO kv (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value').run('state', JSON.stringify(next));
      q('INSERT INTO kv (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value').run('updatedAt', String(Date.now()));
    },
    getKv(key) { const r = q('SELECT value FROM kv WHERE key = ?').get(key); return r ? r.value : null; },
    setKv(key, value) { q('INSERT INTO kv (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value').run(key, String(value)); },
    audit(who, action, detail) { q('INSERT INTO audit (at, who, action, detail) VALUES (?, ?, ?, ?)').run(Date.now(), who || 'system', action, JSON.stringify(detail || {})); },
    auditList(limit = 100) { return q('SELECT at, who, action, detail FROM audit ORDER BY id DESC LIMIT ?').all(limit).map((r) => ({ ...r, detail: JSON.parse(r.detail) })); },
    snapshotList() { return q('SELECT id, at, who, source, note, length(json) AS bytes FROM snapshots ORDER BY id DESC').all(); },
    snapshotGet(id) { const r = q('SELECT json FROM snapshots WHERE id = ?').get(id); return r ? normalize(JSON.parse(r.json)) : null; },
    pendingPut(id, who, doc, diff) {
      q('DELETE FROM pending WHERE at < ?').run(Date.now() - 24 * 3600 * 1000);
      q('INSERT OR REPLACE INTO pending (id, at, who, doc, diff) VALUES (?, ?, ?, ?, ?)').run(id, Date.now(), who, JSON.stringify(doc), JSON.stringify(diff));
    },
    pendingGet(id) { const r = q('SELECT who, doc, diff FROM pending WHERE id = ?').get(id); return r ? { who: r.who, doc: JSON.parse(r.doc), diff: JSON.parse(r.diff) } : null; },
    pendingDrop(id) { q('DELETE FROM pending WHERE id = ?').run(id); },
    sessionPut(s) { q('INSERT OR REPLACE INTO sessions (id, user_id, name, avatar, officer, expires) VALUES (?, ?, ?, ?, ?, ?)').run(s.id, s.userId, s.name, s.avatar || null, s.officer ? 1 : 0, s.expires); },
    sessionGet(id) {
      const r = q('SELECT id, user_id, name, avatar, officer, expires FROM sessions WHERE id = ?').get(id);
      if (!r) return null;
      if (r.expires < Date.now()) { q('DELETE FROM sessions WHERE id = ?').run(id); return null; }
      return { id: r.id, userId: r.user_id, name: r.name, avatar: r.avatar, officer: !!r.officer };
    },
    sessionDrop(id) { q('DELETE FROM sessions WHERE id = ?').run(id); },
  };
  return api;
}

module.exports = { open };
