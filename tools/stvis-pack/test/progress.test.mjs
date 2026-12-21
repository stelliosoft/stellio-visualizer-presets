// What a stalled network or a long step looks like from outside (VLA-1176: the tool hung with no word): a time limit,
// one retry, an error naming the URL and what to do, a heartbeat while the main thread is blocked, exit 1.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import http from 'node:http';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { download, request, within } from '../progress.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));

/** A stand-in server: handle(req, res, n) with n the request's number from 1; its base URL. */
async function serve(handle) {
  let n = 0;
  const server = http.createServer((req, res) => handle(req, res, ++n));
  await new Promise(r => server.listen(0, '127.0.0.1', r));
  return { url: `http://127.0.0.1:${server.address().port}/`, count: () => n, close: () => { server.closeAllConnections(); server.close(); } };
}

const any = () => true;

test('a server that never answers: tried twice, then an error naming the URL and the time limit', async () => {
  const s = await serve(() => {});
  try {
    await assert.rejects(request(`${s.url}x`, {}, { what: 'the thing', timeout: 200 }),
      e => e.code === 'E_NETWORK' && e.message.includes(`${s.url}x`) && /no answer in 0\.2 s, tried twice/.test(e.message) && /no network to 127\.0\.0\.1/.test(e.message));
    assert.equal(s.count(), 2);
  } finally { s.close(); }
});

test('an answer whose body stalls is dropped at its time limit, so nothing keeps the run alive', async () => {
  let dropped;
  const s = await serve((req, res) => { res.writeHead(200); res.write('{'); dropped = new Promise(r => req.socket.on('close', r)); });
  try {
    const r = await request(s.url, {}, { what: 'the settings' });
    await assert.rejects(within(r.text(), 200, 'the settings stopped coming', r.abort), /the settings stopped coming/);
    await dropped;
  } finally { s.close(); }
});

test('a download that stops halfway is tried again; the second stop fails, saying how far it got', async () => {
  const s = await serve((_req, res) => { res.writeHead(200, { 'content-length': 2 << 20 }); res.write(Buffer.alloc(1 << 20)); });
  try {
    await assert.rejects(download(s.url, any, { what: 'the file', timeout: 300 }), e => e.code === 'E_NETWORK' && /stopped at 1\.0 MB, nothing for 0\.3 s, tried twice/.test(e.message));
    assert.equal(s.count(), 2);
  } finally { s.close(); }
});

test('a 5xx is tried once more and the second answer kept', async () => {
  const s = await serve((_req, res, n) => (n === 1 ? res.writeHead(503).end() : res.end('engine')));
  try {
    assert.equal(String(await download(s.url, any, { timeout: 5000 })), 'engine');
  } finally { s.close(); }
});

test('a 404 or a web page instead of the file is not tried again, and says to update the tool', async () => {
  const s = await serve((req, res) => (req.url === '/gone' ? res.writeHead(404).end() : res.end('<html>login</html>')));
  try {
    await assert.rejects(download(`${s.url}gone`, any), e => /HTTP 404: the address may have moved: update stvis-pack/.test(e.message));
    await assert.rejects(download(`${s.url}page`, b => b[0] !== 0x3c, { extra: 'or pass --engine' }), e => /not the file asked for.*; or pass --engine$/.test(e.message));
    assert.equal(s.count(), 2);
  } finally { s.close(); }
});

test('a step says it is still going while the main thread is blocked', () => {
  const code = `const { step } = await import(${JSON.stringify(pathToFileURL(path.join(here, '..', 'progress.mjs')).href)});
    const frames = new Int32Array(new SharedArrayBuffer(4)); frames[0] = 42;
    step('rendering', { count: frames, total: 84, every: 300 }); Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 1500);`;
  const r = spawnSync(process.execPath, ['--input-type=module', '-e', code], { encoding: 'utf8' });
  assert.equal(r.status, 0, r.stderr);
  assert.match(r.stderr, /^\[\d+\.\ds\] rendering\.\.\.\n\[\d+\.\ds\] still rendering, \d s in, frame 42 of about 84, about \d s left\n/);
});

test('a step stuck past its limit ends the run, naming the step, how long and why', () => {
  const code = `const { step } = await import(${JSON.stringify(pathToFileURL(path.join(here, '..', 'progress.mjs')).href)});
    step('starting WebGPU', { limit: 500, why: 'the GPU does not answer' }); Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 10000);`;
  const t0 = Date.now(), r = spawnSync(process.execPath, ['--input-type=module', '-e', code], { encoding: 'utf8' });
  assert.ok(Date.now() - t0 < 5000);
  assert.equal(r.signal, 'SIGKILL');
  assert.match(r.stderr, /ERROR \[E_TIMEOUT\] starting WebGPU: not done in 0\.5 s, \d s in: the GPU does not answer\n/);
});

test('preview with no network to the Studio and no engine cached exits 1 with what to do, not a hang', async () => {
  const s = await serve(() => {}), port = new URL(s.url).port;
  s.close(); // a port that refuses
  const home = fs.mkdtempSync(path.join(os.tmpdir(), 'stvis_home_'));
  try {
    const r = spawnSync(process.execPath, [path.join(here, '..', 'cli.mjs'), 'preview', path.join(here, '..', '..', '..', 'presets', 'classic', 'oscilloscope'), '-o', path.join(home, 'out')],
      { encoding: 'utf8', timeout: 60e3, env: { ...process.env, HOME: home, USERPROFILE: home, STVIS_STUDIO: `http://127.0.0.1:${port}/` } });
    assert.equal(r.status, 1, r.stderr);
    assert.match(r.stderr, new RegExp(`ERROR \\[E_NETWORK\\] the Studio's engine \\(stvis_web\\.js\\) did not come from http://127\\.0\\.0\\.1:${port}/stvis_web\\.js \\(ECONNREFUSED.*tried twice\\).*--engine <folder>`));
  } finally { fs.rmSync(home, { recursive: true, force: true }); }
});
