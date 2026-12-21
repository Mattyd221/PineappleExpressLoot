'use strict';
// Character lookups for WoW Forever through the Battle.net profile API.
// Forever characters have no realm: they are addressed as {name}-{surname}
// in the profile-forever-{region} namespace.

const TTL = 10 * 60 * 1000;
const SLOTS = ['HEAD', 'NECK', 'SHOULDER', 'BACK', 'CHEST', 'SHIRT', 'TABARD', 'WRIST', 'HANDS', 'WAIST', 'LEGS', 'FEET', 'FINGER_1', 'FINGER_2', 'TRINKET_1', 'TRINKET_2', 'MAIN_HAND', 'OFF_HAND', 'RANGED'];

class ArmoryError extends Error { constructor(status, message) { super(message); this.status = status; } }

const slugOf = (name) => String(name || '').trim().toLowerCase().replace(/\s+/g, '-');
const text = (v) => (v && typeof v === 'object' ? (v.name || v.en_US || '') : v || '');

function makeArmory(env = process.env, fetchImpl = globalThis.fetch) {
  const cfg = {
    id: env.BNET_CLIENT_ID || '', secret: env.BNET_CLIENT_SECRET || '',
    region: String(env.ARMORY_REGION || 'us').toLowerCase(),
  };
  const regions = [cfg.region, ...['us', 'eu'].filter((r) => r !== cfg.region)];
  const cache = new Map();
  let token = null;

  const ready = () => !!(cfg.id && cfg.secret);

  async function getToken() {
    if (token && token.expires > Date.now() + 60000) return token.value;
    const res = await fetchImpl('https://oauth.battle.net/token', {
      method: 'POST',
      headers: { Authorization: `Basic ${Buffer.from(`${cfg.id}:${cfg.secret}`).toString('base64')}`, 'Content-Type': 'application/x-www-form-urlencoded' },
      body: 'grant_type=client_credentials',
    });
    if (!res.ok) throw new ArmoryError(502, 'Battle.net refused the armory credentials. Check BNET_CLIENT_ID and BNET_CLIENT_SECRET.');
    const j = await res.json();
    token = { value: j.access_token, expires: Date.now() + (j.expires_in || 3600) * 1000 };
    return token.value;
  }

  async function get(region, slug, suffix = '') {
    const url = `https://${region}.api.blizzard.com/profile/wow/character/${encodeURIComponent(slug)}${suffix}?namespace=profile-forever-${region}&locale=en_US`;
    const res = await fetchImpl(url, { headers: { Authorization: `Bearer ${await getToken()}` } });
    if (res.status === 404) return null;
    if (res.status === 429) throw new ArmoryError(429, 'Battle.net is rate limiting the armory. Try again in a minute.');
    if (!res.ok) throw new ArmoryError(502, `Battle.net answered ${res.status}.`);
    return res.json();
  }

  // The extras are nice to have: a missing one never fails the lookup.
  const soft = (p) => p.catch(() => null);

  function shape(region, profile, equipment, media, appearance, statistics) {
    const items = {};
    for (const it of (equipment && equipment.equipped_items) || []) {
      const slot = String((it.slot && it.slot.type) || '').toUpperCase();
      if (!slot) continue;
      items[slot] = {
        slot, id: it.item && it.item.id, name: text(it.name),
        quality: String((it.quality && it.quality.type) || '').toUpperCase(),
        level: it.level && it.level.value, type: text(it.inventory_type) || text(it.item_subclass),
        enchants: (it.enchantments || []).map((e) => text(e.display_string)).filter(Boolean),
        transmog: it.transmog ? text(it.transmog.item) || text(it.transmog.display_string) : '',
        durability: it.durability ? it.durability.value : null,
      };
    }
    const assets = {};
    for (const a of (media && media.assets) || []) assets[a.key] = a.value;
    return {
      name: text(profile.name), surname: profile.surname || '', region,
      level: profile.level || null, race: text(profile.race), class: text(profile.character_class),
      gender: text(profile.gender), faction: text(profile.faction),
      guild: profile.guild ? text(profile.guild) : '', itemLevel: profile.equipped_item_level || profile.average_item_level || null,
      lastLogin: profile.last_login_timestamp || null,
      items, slots: SLOTS.filter((s) => items[s]),
      render: assets['main-raw'] || assets['main-sd-raw'] || '', avatar: assets.avatar || assets['avatar-sd'] || '',
      hasAppearance: !!appearance, hasStatistics: !!statistics,
    };
  }

  async function lookup(name, { raw = false } = {}) {
    if (!ready()) throw new ArmoryError(503, 'The armory is not set up on this server yet. An officer needs to add Battle.net API credentials.');
    const slug = slugOf(name);
    if (!/^[^\s-]+-[^\s]+$/.test(slug)) throw new ArmoryError(400, 'Forever characters have a first name and a surname, like "Deckard Pain".');
    const hit = cache.get(slug);
    if (hit && hit.at > Date.now() - TTL && (!raw || hit.raw)) return raw ? hit : hit.value;

    for (const region of regions) {
      const profile = await get(region, slug);
      if (!profile) continue;
      const [equipment, media, appearance, statistics] = await Promise.all([
        soft(get(region, slug, '/equipment')), soft(get(region, slug, '/character-media')),
        soft(get(region, slug, '/appearance')), soft(get(region, slug, '/statistics')),
      ]);
      const value = shape(region, profile, equipment, media, appearance, statistics);
      const entry = { at: Date.now(), value, raw: { profile, equipment, media, appearance, statistics } };
      cache.set(slug, entry);
      return raw ? entry : value;
    }
    throw new ArmoryError(404, 'No character by that name. Battle.net lists characters from level 10, after their first logout.');
  }

  return { ready, lookup, slugOf, ArmoryError };
}

module.exports = { makeArmory, ArmoryError, slugOf, SLOTS };
