// The packer's Node wiring: sokol-shdc from this folder, clang fetched for the first update.c, a preset folder as a file map.
import { spawnSync } from 'node:child_process';
import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { Worker } from 'node:worker_threads';
import { createPacker, isSourcePath, PackError } from './packer.mjs';
import { step } from './progress.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));

const NPM_TIMEOUT = 10 * 60e3;

/** The folder of a pinned npm package few presets need (`why`), installed into ~/.cache/stvis-pack on the first call. */
function fetchedPackage(name, version, why, without) {
  const home = path.join(os.homedir(), '.cache', 'stvis-pack', `${name.split('/').pop()}-${version}`), pkg = path.join(home, 'node_modules', ...name.split('/'));
  if (fs.existsSync(pkg)) return pkg;
  const end = step(`${why}, once, kept in ~/.cache/stvis-pack`), tmp = `${home}.${process.pid}`;
  fs.mkdirSync(tmp, { recursive: true });
  const npm = spawnSync(`npm install --prefix "${tmp}" --no-audit --no-fund --no-save ${name}@${version}`, { shell: true, encoding: 'utf8', timeout: NPM_TIMEOUT });
  try {
    if (npm.error?.code === 'ETIMEDOUT' || npm.signal) {
      throw new PackError('E_NETWORK', `${why}: npm install ${name}@${version} did not finish in ${NPM_TIMEOUT / 60e3} min (${without}): check \`npm ping\` works here (behind a proxy: npm config set proxy), then retry`);
    }
    if (npm.status !== 0) throw new PackError('E_INTERNAL', `${why}: npm could not (${without}): ${npm.stderr.match(/npm error (?!code|A complete).*/g)?.slice(0, 3).join(' ') ?? npm.stderr.trim()}`);
    if (!fs.existsSync(pkg)) fs.renameSync(tmp, home);
  } finally {
    fs.rmSync(tmp, { recursive: true, force: true });
    end();
  }
  return pkg;
}

/** About 100 MB. */
const clangPackage = () => fetchedPackage('@yowasp/clang', '22.0.0-git20695-13', 'update.c needs a C compiler: fetching clang (100 MB)', 'a ready update.wasm needs none');

/** A canvas maker, for drawing a song's words as the Studio does. */
export const canvasMaker = () => createRequire(import.meta.url)(fetchedPackage('@napi-rs/canvas', '1.2.1', 'the preset reads the song\'s words: fetching a canvas to draw them', 'a preset that reads neither "lyrics" nor "track_text" needs none')).createCanvas;

let clang = null;
// The first run fetches clang's resources; a --version run takes the progress callback, so nothing is logged.
async function loadClang() {
  if (!clang) {
    const { runClang } = await import(pathToFileURL(createRequire(path.join(clangPackage(), 'package.json')).resolve('@yowasp/clang')).href);
    await runClang(['clang', '--version'], {}, { stdout: null, stderr: null, fetchProgress: () => {} });
    clang = async (...a) => {
      const end = step('compiling update.c (clang)', { limit: 300e3, why: 'clang hangs on this update.c: simplify it, or retry' });
      try { return await runClang(...a); } finally { end(); }
    };
  }
  return clang;
}

/* time, dt and budget_instances at their StvisWasmContext offsets (stvis_abi.h) */
const TIMER = `const { parentPort, workerData } = require('node:worker_threads');
const time = f => { const t = performance.now(); f(); return performance.now() - t; };
const module = new WebAssembly.Module(workerData.wasm), best = new Array(1 + workerData.frames).fill(Infinity);
try {
  for (let round = 0; round < 4; round++) {
    const { memory, stvis_get_context_ptr, stvis_init, stvis_update } = new WebAssembly.Instance(module).exports;
    const ctx = stvis_get_context_ptr();
    best[0] = Math.min(best[0], time(() => stvis_init(1, ctx)));
    for (let i = 1; i < best.length; i++) {
      const host = new DataView(memory.buffer, ctx);
      host.setFloat32(8, i / 60, true);
      host.setFloat32(12, 1 / 60, true);
      host.setUint32(304, workerData.instances, true);
      best[i] = Math.min(best[i], time(() => stvis_update(ctx)));
    }
  }
  parentPort.postMessage(Math.max(...best));
} catch { parentPort.postMessage(0); }`; // a trap or a wrong interface: the engine's load names it

/** The slowest call of a ready module in ms, compiled, each call at its best of 4 runs; Infinity when they don't end in 5 s. */
export function slowestCallMs(wasm, instances) {
  return new Promise(resolve => {
    const worker = new Worker(TIMER, { eval: true, execArgv: [], workerData: { wasm, instances, frames: 30 } });
    const done = ms => { clearTimeout(limit); worker.terminate(); resolve(ms); };
    const limit = setTimeout(done, 5000, Infinity);
    worker.once('message', done).once('error', () => done(0));
  });
}

const SHDC_WASM = path.join(here, 'sokol-shdc', 'sokol-shdc.wasm');

/** SHA-256 of sokol-shdc.wasm, memoised in dir/.shdc-version.json by (size, mtimeMs) so cached builds skip hashing 6 MB. */
function shdcVersion(dir) {
  const st = fs.statSync(SHDC_WASM), meta = path.join(dir, '.shdc-version.json');
  try {
    const kept = JSON.parse(fs.readFileSync(meta, 'utf8'));
    if (kept.size === st.size && kept.mtimeMs === st.mtimeMs && typeof kept.sha256 === 'string') return Buffer.from(kept.sha256, 'hex');
  } catch { /* first run or corrupt */ }
  const hash = crypto.createHash('sha256').update(fs.readFileSync(SHDC_WASM)).digest();
  try {
    const tmp = `${meta}.${process.pid}`;
    fs.writeFileSync(tmp, JSON.stringify({ size: st.size, mtimeMs: st.mtimeMs, sha256: hash.toString('hex') }));
    fs.renameSync(tmp, meta);
  } catch { /* ignore */ }
  return hash;
}

/**
 * sokol-shdc's output by its input and this sokol-shdc, one JSON file each in `dir`; a file unused for 30 days goes.
 * hits and misses count the runs.
 */
export function shaderCache(dir) {
  fs.mkdirSync(dir, { recursive: true });
  const version = shdcVersion(dir), file = key => path.join(dir, `${crypto.createHash('sha256').update(version).update(key).digest('hex').slice(0, 40)}.json`);
  // Prune at most once a day instead of stat'ing every cached shader on every build.
  const stamp = path.join(dir, '.pruned');
  if (Date.now() - (fs.statSync(stamp, { throwIfNoEntry: false })?.mtimeMs ?? 0) > 864e5) {
    for (const f of fs.readdirSync(dir)) {
      if (f.startsWith('.')) continue;
      if (Date.now() - (fs.statSync(path.join(dir, f), { throwIfNoEntry: false })?.mtimeMs ?? Infinity) > 30 * 864e5) fs.rmSync(path.join(dir, f), { force: true });
    }
    try { fs.writeFileSync(stamp, ''); } catch { /* ignore */ }
  }
  return {
    hits: 0,
    misses: 0,
    get(key) {
      let kept;
      const p = file(key);
      try { // none, half of one, or one another run just pruned
        kept = JSON.parse(fs.readFileSync(p, 'utf8'));
        fs.utimesSync(p, new Date(), new Date());
      } catch { this.misses++; return undefined; }
      this.hits++;
      return Object.fromEntries(Object.entries(kept).map(([f, v]) => [f, typeof v === 'string' ? v : new Uint8Array(Buffer.from(v.bytes, 'base64'))]));
    },
    set(key, files) {
      const p = file(key), tmp = `${p}.${process.pid}`;
      fs.writeFileSync(tmp, JSON.stringify(Object.fromEntries(Object.entries(files).map(([f, v]) => [f, typeof v === 'string' ? v : { bytes: Buffer.from(v).toString('base64') }]))));
      fs.renameSync(tmp, p);
    },
  };
}

let shdcLoaded = null;
function loadShdc() {
  return (shdcLoaded ??= Promise.all([
    import('./sokol-shdc/sokol-shdc.mjs').then(m => m.default),
    WebAssembly.compile(fs.readFileSync(SHDC_WASM)),
  ]).then(([shdcFactory, shdcModule]) => ({ shdcFactory, shdcModule })));
}

let shdcModulePromise = null;
const loadShdcModule = () => (shdcModulePromise ??= WebAssembly.compile(fs.readFileSync(SHDC_WASM)));

const SHDC_WORKER = new URL('./shdc_worker.mjs', import.meta.url);
const MAX_SHDC_WORKERS = Math.min(Math.max(1, os.availableParallelism?.() ?? os.cpus().length), 6);
const shdcPool = [];

/** Compiles a batch of cache-missed sokol-shdc jobs in parallel across worker threads (reused within the process). */
async function runShdcBatch(jobs) {
  if (!jobs.length) return [];
  const shdcModule = await loadShdcModule();
  const want = Math.min(jobs.length, MAX_SHDC_WORKERS);
  while (shdcPool.length < want) {
    const w = new Worker(SHDC_WORKER, { workerData: { shdcModule }, execArgv: [] });
    const slot = { w, busy: false, pending: null };
    w.on('message', msg => {
      const cb = slot.pending;
      slot.pending = null;
      slot.busy = false;
      w.unref();
      cb?.(msg);
    });
    w.on('error', err => {
      const idx = shdcPool.indexOf(slot);
      if (idx >= 0) shdcPool.splice(idx, 1);
      const cb = slot.pending;
      slot.pending = null;
      slot.busy = false;
      w.unref();
      cb?.({ ok: false, log: err?.message ?? String(err) });
    });
    w.unref();
    shdcPool.push(slot);
  }
  const results = new Array(jobs.length);
  let next = 0, done = 0;
  return new Promise(resolve => {
    const feed = slot => {
      if (next >= jobs.length) return;
      const i = next++;
      slot.busy = true;
      slot.w.ref();
      slot.pending = res => {
        results[i] = res;
        if (++done === jobs.length) resolve(results);
        else feed(slot);
      };
      slot.w.postMessage({ id: i, ...jobs[i] });
    };
    for (const slot of shdcPool) {
      if (!slot.busy && next < jobs.length) feed(slot);
    }
  });
}

/** The packer as the CLI runs it; deps replace its parts (shaderCache: null compiles every shader). */
export async function nodePacker(deps = {}) {
  const rd = f => fs.readFileSync(path.join(here, f), 'utf8');
  return createPacker({
    loadShdc,
    runShdcBatch,
    loadClang,
    slowestCallMs,
    prelude: Object.fromEntries(['common', 'vert', 'frag', 'comp'].map(s => [s, rd(`prelude/stvis_prelude.${s}.glsl`)])),
    abiHeader: rd('include/stvis_abi.h'),
    shaderCache: 'shaderCache' in deps ? deps.shaderCache : shaderCache(path.join(os.homedir(), '.cache', 'stvis-pack', 'shaders')),
    ...deps,
  });
}

/** Every file of a preset folder by its `/`-separated relative path; dot folders and built `.stvis` files skipped. */
export function readTree(dir) {
  const files = {};
  for (const rel of fs.readdirSync(dir, { recursive: true })) {
    const p = rel.split(path.sep).join('/');
    if (p.split('/').includes('node_modules') || !(isSourcePath(p) || (p.endsWith('.wasm') && isSourcePath(`${p}.c`)))) continue;
    const abs = path.join(dir, rel);
    try {
      if (fs.statSync(abs).isFile()) files[p] = new Uint8Array(fs.readFileSync(abs));
    } catch (e) {
      if (e.code !== 'ENOENT') throw e; // an editor's temp file, gone between the listing and the read
    }
  }
  return files;
}
