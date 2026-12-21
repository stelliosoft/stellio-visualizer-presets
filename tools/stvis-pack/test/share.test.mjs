// `stvis-pack share` against a stand-in for stellio.ru's /api/visualizer/share: the Studio's pack, a solved challenge,
// the link printed; a rate limit said as one.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import fs from 'node:fs';
import http from 'node:http';
import os from 'node:os';
import path from 'node:path';
import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import { fileURLToPath } from 'node:url';
import { unzipSync, zipSync } from '../fflate.mjs';

const cli = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'cli.mjs');

test('share publishes the Studio pack with a solved challenge and prints the link', async () => {
  const salt = 'abc?expires=9999999999', challenge = crypto.createHash('sha256').update(`${salt}4242`).digest('hex');
  let posts = 0, got;
  const server = http.createServer(async (req, res) => {
    const json = (status, body, headers = {}) => { res.writeHead(status, { 'Content-Type': 'application/json', ...headers }); res.end(JSON.stringify(body)); };
    if (req.method === 'GET') return json(200, { enabled: true, max_bytes: 10485760, max_preset_bytes: 2097152, max_presets: 32, ttl_days: 14, altcha: { algorithm: 'SHA-256', challenge, maxnumber: 400000, salt, signature: 'sig' } });
    const chunks = [];
    for await (const c of req) chunks.push(c);
    if (++posts > 1) return json(429, { result: 'refused', detail: 'uploads: 20 an hour' }, { 'Retry-After': '1800' });
    got = { altcha: JSON.parse(Buffer.from(new URL(req.url, 'http://x').searchParams.get('altcha'), 'base64')), entries: unzipSync(new Uint8Array(Buffer.concat(chunks))) };
    json(200, { result: 'ok', id: 'abcdefghij', url: 'https://stellio.ru/v/abcdefghij', download: 'https://stellio.ru/v/abcdefghij.stvispack', deep_link: 'stellio://visualizer/import?u=x', name: 'Glow Test', author: 'Ann', presets: ['Glow Test'], size: 1, expires_at: '2027-01-04T10:00:00Z', ttl_days: 14 });
  });
  await new Promise(r => server.listen(0, '127.0.0.1', r));
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'stvis_share_test_')), stvis = path.join(dir, 'glow.stvis');
  fs.writeFileSync(stvis, zipSync({ 'manifest.json': new TextEncoder().encode(JSON.stringify({ format: 'stvis/1', id: 'glow_test', name: 'Glow Test', author: 'Ann' })) }));
  const run = () => promisify(execFile)(process.execPath, [cli, 'share', stvis], { env: { ...process.env, STVIS_SHARE_API: `http://127.0.0.1:${server.address().port}/api/visualizer/share` } });
  try {
    const { stdout } = await run();
    assert.match(stdout, /https:\/\/stellio\.ru\/v\/abcdefghij/);
    assert.match(stdout, /Expires 2027-01-04/);
    assert.deepEqual({ number: got.altcha.number, signature: got.altcha.signature }, { number: 4242, signature: 'sig' });
    assert.deepEqual(JSON.parse(new TextDecoder().decode(got.entries['pack.json'])), { format: 'stvispack/1', name: 'Glow Test', version: '1.0.0', author: 'Ann' });
    assert.deepEqual(got.entries['glow_test.stvis'], new Uint8Array(fs.readFileSync(stvis)));
    await assert.rejects(run(), e => e.code === 1 && /rate limit .*20 an hour.*30 min/.test(e.stderr));
  } finally {
    server.close();
    fs.rmSync(dir, { recursive: true, force: true });
  }
});
