'use strict';
// Discord sign-in. Anyone can read the public pages; only officers can change data.
// An officer is a Discord user whose id is in OFFICER_DISCORD_IDS, or who has one of
// OFFICER_ROLE_IDS in the guild DISCORD_GUILD_ID.
const crypto = require('node:crypto');

const DISCORD = 'https://discord.com/api/v10';
const SESSION_DAYS = 14;

function list(v) { return String(v || '').split(',').map((s) => s.trim()).filter(Boolean); }

function makeAuth(db, env) {
  const cfg = {
    clientId: env.DISCORD_CLIENT_ID,
    clientSecret: env.DISCORD_CLIENT_SECRET,
    baseUrl: String(env.BASE_URL || '').replace(/\/$/, ''),
    guildId: env.DISCORD_GUILD_ID || '',
    officerIds: list(env.OFFICER_DISCORD_IDS),
    officerRoles: list(env.OFFICER_ROLE_IDS),
    devLogin: env.DEV_LOGIN === '1',
    secure: String(env.BASE_URL || '').startsWith('https://'),
  };

  const cookieOpts = (maxAge) => `Path=/; HttpOnly; SameSite=Lax;${cfg.secure ? ' Secure;' : ''} Max-Age=${maxAge}`;
  const parseCookies = (req) => Object.fromEntries(String(req.headers.cookie || '').split(';').map((c) => c.trim().split('=')).filter((p) => p[0]).map(([k, ...v]) => [k, decodeURIComponent(v.join('='))]));

  function sessionOf(req) {
    const id = parseCookies(req).pxl_session;
    return id ? db.sessionGet(id) : null;
  }

  function startSession(res, user) {
    const id = crypto.randomBytes(32).toString('hex');
    db.sessionPut({ id, userId: user.userId, name: user.name, avatar: user.avatar, officer: user.officer, expires: Date.now() + SESSION_DAYS * 86400000 });
    res.setHeader('Set-Cookie', [`pxl_session=${id}; ${cookieOpts(SESSION_DAYS * 86400)}`, `pxl_state=; ${cookieOpts(0)}`]);
  }

  function endSession(req, res) {
    const id = parseCookies(req).pxl_session;
    if (id) db.sessionDrop(id);
    res.setHeader('Set-Cookie', `pxl_session=; ${cookieOpts(0)}`);
  }

  function loginUrl(res) {
    const state = crypto.randomBytes(16).toString('hex');
    res.setHeader('Set-Cookie', `pxl_state=${state}; ${cookieOpts(600)}`);
    const q = new URLSearchParams({
      client_id: cfg.clientId, redirect_uri: `${cfg.baseUrl}/auth/callback`, response_type: 'code',
      scope: cfg.guildId ? 'identify guilds.members.read' : 'identify', state, prompt: 'none',
    });
    return `${DISCORD}/oauth2/authorize?${q}`;
  }

  async function callback(req, res, url) {
    const code = url.searchParams.get('code');
    const state = url.searchParams.get('state');
    if (!code || !state || state !== parseCookies(req).pxl_state) throw new Error('Sign-in expired. Try again.');
    const tokenRes = await fetch(`${DISCORD}/oauth2/token`, {
      method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({ client_id: cfg.clientId, client_secret: cfg.clientSecret, grant_type: 'authorization_code', code, redirect_uri: `${cfg.baseUrl}/auth/callback` }),
    });
    if (!tokenRes.ok) throw new Error('Discord did not accept the sign-in.');
    const { access_token: token } = await tokenRes.json();
    const auth = { Authorization: `Bearer ${token}` };
    const me = await (await fetch(`${DISCORD}/users/@me`, { headers: auth })).json();
    let roles = [];
    if (cfg.guildId) {
      const m = await fetch(`${DISCORD}/users/@me/guilds/${cfg.guildId}/member`, { headers: auth });
      if (m.ok) roles = (await m.json()).roles || [];
    }
    const officer = cfg.officerIds.includes(me.id) || roles.some((r) => cfg.officerRoles.includes(r));
    startSession(res, {
      userId: me.id, name: me.global_name || me.username, officer,
      avatar: me.avatar ? `https://cdn.discordapp.com/avatars/${me.id}/${me.avatar}.png?size=64` : null,
    });
    return officer;
  }

  return { cfg, sessionOf, startSession, endSession, loginUrl, callback };
}

module.exports = { makeAuth };
