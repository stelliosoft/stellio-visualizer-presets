// stvis-pack share: publishes one .stvis as a .stvispack on stellio.ru, as the Browser Studio's "Publish & get link"
// does (its buildPack and powSolution; server stellio-backend StvisShareRoute): a page link anyone opens, 14 days.
import crypto from 'node:crypto';
import { unzipSync, zipSync } from './fflate.mjs';
import { NET_TIMEOUT, request, step, within } from './progress.mjs';

export const SHARE_API = process.env.STVIS_SHARE_API || 'https://stellio.ru/api/visualizer/share';
const HEADERS = { 'User-Agent': 'stvis-pack' };

export class ShareError extends Error {}

/** The Studio's packFileName: the preset's name as a pack entry. */
function packFileName(name) {
  return `${(name.toLowerCase().replace(/[^a-z0-9]+/g, '_').replace(/^_+|_+$/g, '') || 'preset').slice(0, 48)}.stvis`;
}

/** The Studio's buildPack for one preset: a STORE zip of pack.json {format, name, version, author?} and the .stvis. */
export function buildPack(stvis, { title, author } = {}) {
  let manifest;
  try {
    manifest = JSON.parse(new TextDecoder().decode(unzipSync(stvis, { filter: f => f.name === 'manifest.json' })['manifest.json']));
  } catch {
    throw new ShareError('not a .stvis file (no manifest.json inside)');
  }
  const meta = { format: 'stvispack/1', name: (title || manifest.name || manifest.id || 'Stellio pack').trim(), version: '1.0.0' };
  if ((author ?? manifest.author ?? '').trim()) meta.author = (author ?? manifest.author).trim();
  const pack = zipSync({ 'pack.json': new TextEncoder().encode(JSON.stringify(meta)), [packFileName(manifest.name || manifest.id || '')]: stvis }, { level: 0 });
  return { pack, meta };
}

/** The ALTCHA v1 answer to [c] (`StvisPow`): the number n whose SHA-256 of salt + n is the challenge. */
export function solve(c) {
  for (let n = 0; n <= c.maxnumber; n++) {
    if (crypto.createHash('sha256').update(c.salt + n).digest('hex') === c.challenge) {
      return Buffer.from(JSON.stringify({ algorithm: c.algorithm, challenge: c.challenge, number: n, salt: c.salt, signature: c.signature })).toString('base64');
    }
  }
  throw new ShareError('the server check could not be solved');
}

const mb = n => `${(n / 1024 / 1024).toFixed(n < 1024 * 1024 ? 2 : 1)} MB`;

/** Publishes [stvis]'s bytes; the server's answer {url, download, deep_link, expires_at, ttl_days, ...}. */
export async function share(stvis, opts = {}, api = SHARE_API) {
  const { pack } = buildPack(stvis, opts);
  for (let attempt = 0; ; attempt++) { // a 403: the challenge expired or the server restarted, as in the Studio
    const r0 = await request(api, { headers: HEADERS, cache: 'no-store' }, { what: 'the sharing settings', extra: 'or give the person the .stvis file' });
    if (!r0.ok && r0.status !== 503) throw new ShareError(`stellio.ru answered HTTP ${r0.status}: try again later`);
    const cfg = r0.ok ? await within(r0.json(), NET_TIMEOUT, `the sharing settings from ${api} stopped coming: retry`, r0.abort) : null;
    if (!cfg?.enabled || !cfg.altcha) throw new ShareError('sharing is off on stellio.ru right now: give the person the .stvis file instead');
    if (stvis.length > cfg.max_preset_bytes) throw new ShareError(`too big: the preset is ${mb(stvis.length)}, a shared one may be ${mb(cfg.max_preset_bytes)}`);
    if (pack.length > cfg.max_bytes) throw new ShareError(`too big: the pack is ${mb(pack.length)}, at most ${mb(cfg.max_bytes)}`);
    const end = step(`uploading ${mb(pack.length)} to ${new URL(api).host}`);
    const r = await request(`${api}?altcha=${encodeURIComponent(solve(cfg.altcha))}`, { method: 'POST', headers: HEADERS, body: pack },
      { what: 'the upload', extra: 'or give the person the .stvis file', timeout: 120e3 + pack.length / 20 }).finally(end); // 120 s and 50 KB/s up
    const body = await within(r.text(), NET_TIMEOUT, 'the answer to the upload stopped coming: retry', r.abort);
    let j = {};
    try { j = JSON.parse(body); } catch { /* not JSON: its status speaks */ }
    if (r.status === 403 && attempt === 0) continue;
    if (r.ok && j.result === 'ok') return j;
    if (r.status === 429) {
      const s = +r.headers.get('retry-after');
      throw new ShareError(`rate limit (${j.detail ?? 'too many uploads'}): try again${s ? ` in ${Math.ceil(s / 60)} min` : ' later'}`);
    }
    if (r.status === 413) throw new ShareError(`too big: ${j.detail ?? `over ${mb(cfg.max_bytes)}`}`);
    if (r.status === 503) throw new ShareError('sharing is off on stellio.ru right now: give the person the .stvis file instead');
    throw new ShareError(`not published: ${j.detail ?? `HTTP ${r.status}`}`);
  }
}
