// The packer's Node wiring: sokol-shdc and clang from this folder and node_modules, a preset folder as a file map.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { createPacker } from './packer.mjs';
import SokolShdc from './sokol-shdc/sokol-shdc.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));

let clang = null;
// The first run fetches clang's resources; a --version run takes the progress callback, so nothing is logged.
async function loadClang() {
  if (!clang) {
    const { runClang } = await import('@yowasp/clang');
    await runClang(['clang', '--version'], {}, { stdout: null, stderr: null, fetchProgress: () => {} });
    clang = runClang;
  }
  return clang;
}

export async function nodePacker() {
  const shdcModule = await WebAssembly.compile(fs.readFileSync(path.join(here, 'sokol-shdc', 'sokol-shdc.wasm')));
  const rd = f => fs.readFileSync(path.join(here, f), 'utf8');
  return createPacker({
    shdcFactory: SokolShdc,
    shdcModule,
    loadClang,
    prelude: Object.fromEntries(['common', 'vert', 'frag', 'comp'].map(s => [s, rd(`prelude/stvis_prelude.${s}.glsl`)])),
    abiHeader: rd('include/stvis_abi.h'),
  });
}

/** Every file of a preset folder by its `/`-separated relative path; dot folders and built `.stvis` files skipped. */
export function readTree(dir) {
  const files = {};
  for (const rel of fs.readdirSync(dir, { recursive: true })) {
    const p = rel.split(path.sep).join('/');
    if (p.split('/').some(s => s.startsWith('.')) || p.endsWith('.stvis') || p.startsWith('node_modules/')) continue;
    const abs = path.join(dir, rel);
    if (fs.statSync(abs).isFile()) files[p] = new Uint8Array(fs.readFileSync(abs));
  }
  return files;
}
