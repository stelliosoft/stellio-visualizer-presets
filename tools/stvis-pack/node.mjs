// The packer's Node wiring: sokol-shdc from this folder, clang fetched for the first update.c, a preset folder as a file map.
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { createPacker, isSourcePath, PackError } from './packer.mjs';
import SokolShdc from './sokol-shdc/sokol-shdc.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));

const CLANG = '22.0.0-git20695-13';

/** The folder of the pinned @yowasp/clang, installed into ~/.cache/stvis-pack on the first call (about 100 MB). */
export function clangPackage() {
  const home = path.join(os.homedir(), '.cache', 'stvis-pack', `clang-${CLANG}`), pkg = path.join(home, 'node_modules', '@yowasp', 'clang');
  if (fs.existsSync(pkg)) return pkg;
  console.error('update.c needs a C compiler: fetching clang once (100 MB), kept in ~/.cache/stvis-pack');
  const tmp = `${home}.${process.pid}`;
  fs.mkdirSync(tmp, { recursive: true });
  const npm = spawnSync(`npm install --prefix "${tmp}" --no-audit --no-fund --no-save @yowasp/clang@${CLANG}`, { shell: true, encoding: 'utf8' });
  try {
    if (npm.status !== 0) throw new PackError('E_INTERNAL', `update.c needs clang and npm could not fetch it (a ready update.wasm needs none): ${npm.stderr.match(/npm error (?!code|A complete).*/g)?.slice(0, 3).join(' ') ?? npm.stderr.trim()}`);
    if (!fs.existsSync(pkg)) fs.renameSync(tmp, home);
  } finally {
    fs.rmSync(tmp, { recursive: true, force: true });
  }
  return pkg;
}

let clang = null;
// The first run fetches clang's resources; a --version run takes the progress callback, so nothing is logged.
async function loadClang() {
  if (!clang) {
    const { runClang } = await import(pathToFileURL(createRequire(path.join(clangPackage(), 'package.json')).resolve('@yowasp/clang')).href);
    await runClang(['clang', '--version'], {}, { stdout: null, stderr: null, fetchProgress: () => {} });
    clang = runClang;
  }
  return clang;
}

export async function nodePacker(deps = {}) {
  const shdcModule = await WebAssembly.compile(fs.readFileSync(path.join(here, 'sokol-shdc', 'sokol-shdc.wasm')));
  const rd = f => fs.readFileSync(path.join(here, f), 'utf8');
  return createPacker({
    shdcFactory: SokolShdc,
    shdcModule,
    loadClang,
    prelude: Object.fromEntries(['common', 'vert', 'frag', 'comp'].map(s => [s, rd(`prelude/stvis_prelude.${s}.glsl`)])),
    abiHeader: rd('include/stvis_abi.h'),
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
