'use strict';
// Reads and writes the addon's export strings.
//   Addon export:  "PXL1:" + EncodeForPrint(raw deflate(JSON))   (LibDeflate)
//   Softres.it:    base64(zlib(JSON))
const zlib = require('node:zlib');

const ALPHABET = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789()';
const LOOKUP = new Map([...ALPHABET].map((c, i) => [c, i]));
const PREFIX = 'PXL1:';

// LibDeflate's printable encoding: the bytes as one least-significant-bit-first
// stream, cut into 6-bit groups.
function encodeForPrint(buf) {
  let out = '';
  let cache = 0;
  let bits = 0;
  for (const byte of buf) {
    cache |= byte << bits;
    bits += 8;
    while (bits >= 6) {
      out += ALPHABET[cache & 63];
      cache >>>= 6;
      bits -= 6;
    }
  }
  if (bits > 0) out += ALPHABET[cache & 63];
  return out;
}

function decodeForPrint(text) {
  const bytes = [];
  let cache = 0;
  let bits = 0;
  for (const ch of text) {
    const v = LOOKUP.get(ch);
    if (v === undefined) return null;
    cache |= v << bits;
    bits += 6;
    while (bits >= 8) {
      bytes.push(cache & 255);
      cache >>>= 8;
      bits -= 8;
    }
  }
  return Buffer.from(bytes);
}

function decodeExport(text) {
  const t = String(text || '').replace(/\s+/g, '');
  if (!t.startsWith(PREFIX)) throw new Error(`That is not a Pineapple Express Loot export (it should start with ${PREFIX}).`);
  const packed = decodeForPrint(t.slice(PREFIX.length));
  if (!packed) throw new Error('Could not read that string. Was it cut off when you copied it?');
  let json;
  try { json = zlib.inflateRawSync(packed).toString('utf8'); } catch { throw new Error('Could not unpack that string. Was it cut off?'); }
  let doc;
  try { doc = JSON.parse(json); } catch { throw new Error('That export is damaged (the data inside is not valid).'); }
  if (!doc || typeof doc.players !== 'object' || Array.isArray(doc.players)) throw new Error('That export has no players in it.');
  return doc;
}

function encodeExport(doc) {
  const raw = zlib.deflateRawSync(Buffer.from(JSON.stringify(doc), 'utf8'), { level: 9 });
  return PREFIX + encodeForPrint(raw);
}

function decodeSoftres(text) {
  const t = String(text || '').trim();
  if (!t) throw new Error('Paste the Softres.it export first.');
  let json;
  if (t.startsWith('{')) json = t;
  else {
    const raw = Buffer.from(t.replace(/\s+/g, ''), 'base64');
    try { json = zlib.inflateSync(raw).toString('utf8'); }
    catch { throw new Error('That is not a Softres.it export (could not unpack it).'); }
  }
  let doc;
  try { doc = JSON.parse(json); } catch { throw new Error('That Softres.it export is damaged.'); }
  if (!doc || !Array.isArray(doc.softreserves)) throw new Error('No soft reserves in that export.');
  return doc;
}

module.exports = { encodeExport, decodeExport, decodeSoftres, encodeForPrint, decodeForPrint, PREFIX };
