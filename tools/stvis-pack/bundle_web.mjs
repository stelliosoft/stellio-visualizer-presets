#!/usr/bin/env node
// Writes the packer for the Browser Studio into <out_dir> (the Studio's packer/): worker.mjs, packer.mjs, fflate.mjs,
// the preludes and sokol-shdc. A file over 64 KB is written only as brotli `<name>.br` (the site serves it with
// Content-Encoding: br); --raw writes the plain file as well.
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const args = process.argv.slice(2), raw = args.includes('--raw'), to = args.find(a => !a.startsWith('--'));
if (!to) { console.error('usage: bundle_web.mjs <out_dir> [--raw]'); process.exit(2); }

fs.rmSync(to, { recursive: true, force: true });
let wire = 0;
for (const f of ['packer.mjs', 'worker.mjs', 'fflate.mjs', 'sokol-shdc/sokol-shdc.mjs', 'sokol-shdc/sokol-shdc.wasm',
  ...['common', 'vert', 'frag', 'comp'].map(s => `prelude/stvis_prelude.${s}.glsl`)]) {
  const data = fs.readFileSync(path.join(here, f)), dst = path.join(to, f), big = data.length > 65536;
  const sent = big ? zlib.brotliCompressSync(data, { params: { [zlib.constants.BROTLI_PARAM_LGWIN]: 24, [zlib.constants.BROTLI_PARAM_SIZE_HINT]: data.length } }) : data;
  fs.mkdirSync(path.dirname(dst), { recursive: true });
  if (big) fs.writeFileSync(`${dst}.br`, sent);
  if (!big || raw) fs.writeFileSync(dst, data);
  wire += sent.length;
}
console.log(`packer for the Studio in ${to}: ${(wire / 1048576).toFixed(1)} MB on the wire`);
