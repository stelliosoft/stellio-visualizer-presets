#!/usr/bin/env node
// Writes the packer for the Browser Studio into <out_dir> (the Studio's packer/): worker.mjs, packer.mjs, fflate.mjs,
// preludes, stvis_abi.h, sokol-shdc and the pinned YoWASP clang with a header
// tar trimmed to the 50 builtin headers a -nostdlib wasm32 build can include. Files over 64 KB are written only as
// brotli `<name>.br` (the site serves them with Content-Encoding: br); --raw writes the plain files as well.
// Brotli output is cached in ~/.cache/stellio-stvis/br/ (quality 11 on the 74 MB clang takes minutes).
import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import zlib from 'node:zlib';
import { fileURLToPath } from 'node:url';
import { clangPackage } from './node.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const args = process.argv.slice(2);
const raw = args.includes('--raw');
const out = path.resolve(args.find(a => !a.startsWith('--')) ?? '');
if (!args.find(a => !a.startsWith('--'))) { console.error('usage: bundle_web.mjs <out_dir> [--raw]'); process.exit(2); }

const clangPkg = clangPackage();
const clangVersion = JSON.parse(fs.readFileSync(path.join(clangPkg, 'package.json'), 'utf8')).version;
const cacheDir = path.join(os.homedir(), '.cache', 'stellio-stvis', 'br');

// What `-nostdlib --target=wasm32` can include: clang's own headers (no libc, no libc++); the full tar is 29.6 MB.
const HEADERS = ['__clang_spirv_builtins.h', '__float_float.h', '__float_header_macro.h', '__float_infinity_nan.h',
  '__stdarg___gnuc_va_list.h', '__stdarg___va_copy.h', '__stdarg_header_macro.h', '__stdarg_va_arg.h', '__stdarg_va_copy.h',
  '__stdarg_va_list.h', '__stddef_header_macro.h', '__stddef_max_align_t.h', '__stddef_null.h', '__stddef_nullptr_t.h',
  '__stddef_offsetof.h', '__stddef_ptrdiff_t.h', '__stddef_rsize_t.h', '__stddef_size_t.h', '__stddef_unreachable.h',
  '__stddef_wchar_t.h', '__stddef_wint_t.h', 'amo.h', 'andes_vector.h', 'arm64intr.h', 'armintr.h', 'builtins.h', 'float.h',
  'hlsl.h', 'inttypes.h', 'iso646.h', 'limits.h', 'mm_malloc.h', 'ptrauth.h', 'sifive_vector.h', 'stdalign.h', 'stdarg.h',
  'stdatomic.h', 'stdbool.h', 'stdckdint.h', 'stdcountof.h', 'stddef.h', 'stddefer.h', 'stdint.h', 'stdnoreturn.h',
  'tgmath.h', 'unwind.h', 'vadefs.h', 'varargs.h', 'wasm_simd128.h', 'yvals_core.h'].map(h => `include/${h}`);
// clang-<version>-<hash>/ is cached for a year: the hash covers the trimmed header list as well as the package
const clangDir = `clang-${clangVersion}-${crypto.createHash('sha256').update(`${clangVersion}\n${HEADERS.join('\n')}`).digest('hex').slice(0, 8)}`;

function untar(buf) {
  const files = {};
  for (let at = 0; at + 512 <= buf.length;) {
    const name = buf.toString('utf8', at, at + 100).replace(/\0.*$/s, '');
    if (!name) break;
    const size = parseInt(buf.toString('utf8', at + 124, at + 136).replace(/\0.*$/s, '').trim() || '0', 8);
    if (buf[at + 156] === 0x30 || buf[at + 156] === 0) files[name] = buf.subarray(at + 512, at + 512 + size);
    at += 512 + Math.ceil(size / 512) * 512;
  }
  return files;
}

// A ustar whose directory names have no trailing slash (what YoWASP's unpacker expects).
function tar(entries) {
  const header = (name, size, type) => {
    const h = Buffer.alloc(512);
    h.write(name, 0); h.write('0000644\0', 100); h.write('0000000\0', 108); h.write('0000000\0', 116);
    h.write(size.toString(8).padStart(11, '0') + '\0', 124); h.write('00000000000\0', 136);
    h.write('        ', 148); h.write(type, 156); h.write('ustar\0' + '00', 257);
    let sum = 0;
    for (const b of h) sum += b;
    h.write(sum.toString(8).padStart(6, '0') + '\0 ', 148);
    return h;
  };
  const blocks = [header('include', 0, '5')];
  for (const [n, data] of entries) blocks.push(header(n, data.length, '0'), data, Buffer.alloc((512 - data.length % 512) % 512));
  blocks.push(Buffer.alloc(1024));
  return Buffer.concat(blocks);
}

function brotli(data) {
  const key = crypto.createHash('sha256').update(data).digest('hex');
  const cached = path.join(cacheDir, `${key}.br`);
  if (fs.existsSync(cached)) return fs.readFileSync(cached);
  const br = zlib.brotliCompressSync(data, { params: {
    [zlib.constants.BROTLI_PARAM_QUALITY]: 11, [zlib.constants.BROTLI_PARAM_LGWIN]: 24,
    [zlib.constants.BROTLI_PARAM_SIZE_HINT]: data.length } });
  fs.mkdirSync(cacheDir, { recursive: true });
  fs.writeFileSync(cached, br);
  return br;
}

function put(rel, data) {
  const dst = path.join(out, rel);
  fs.mkdirSync(path.dirname(dst), { recursive: true });
  if (data.length > 65536) fs.writeFileSync(`${dst}.br`, brotli(data));
  if (data.length <= 65536 || raw) fs.writeFileSync(dst, data);
}

fs.rmSync(out, { recursive: true, force: true });
for (const f of ['packer.mjs', 'worker.mjs', 'fflate.mjs', 'sokol-shdc/sokol-shdc.mjs', 'sokol-shdc/sokol-shdc.wasm',
  'include/stvis_abi.h', ...['common', 'vert', 'frag', 'comp'].map(s => `prelude/stvis_prelude.${s}.glsl`)]) {
  put(f, fs.readFileSync(path.join(here, f)));
}
const gen = path.join(clangPkg, 'gen');
for (const f of fs.readdirSync(gen).filter(f => f.endsWith('.wasm') || f === 'bundle.js')) {
  put(`${clangDir}/${f}`, fs.readFileSync(path.join(gen, f)));
}
const full = untar(fs.readFileSync(path.join(gen, 'llvm-resources.tar')));
put(`${clangDir}/llvm-resources.tar`, tar(HEADERS.map(h => {
  if (!full[h]) throw new Error(`${h} is not in @yowasp/clang ${clangVersion}'s llvm-resources.tar`);
  return [h, full[h]];
})));
// The first run fetches clang's resources; a --version run takes the progress callback, so nothing is logged.
const compilerMB = (fs.readdirSync(path.join(out, clangDir)).filter(f => !raw || f.endsWith('.br') || !fs.existsSync(path.join(out, clangDir, `${f}.br`)))
  .reduce((n, f) => n + fs.statSync(path.join(out, clangDir, f)).size, 0) / 1048576).toFixed(1);
put('clang.mjs', Buffer.from(`export const compilerMB = ${compilerMB};
export async function load() {
  const { runClang } = await import('./${clangDir}/bundle.js');
  await runClang(['clang', '--version'], {}, { stdout: null, stderr: null, fetchProgress: () => {} });
  return runClang;
}
`));
let total = 0;
for (const f of fs.readdirSync(out, { recursive: true })) {
  const p = path.join(out, f);
  if (fs.statSync(p).isFile() && !(raw && fs.existsSync(`${p}.br`))) total += fs.statSync(p).size;
}
console.log(`packer for the Studio in ${out}: ${(total / 1048576).toFixed(1)} MB on the wire, clang ${clangVersion}`);
