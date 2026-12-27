// Golden test: every official preset packs to the committed entries (a sokol-shdc, clang or prelude change shows up
// here), and compile errors land on the author's own file:line. UPDATE_EXPECTED=1 rewrites expected.json.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import fs from 'node:fs';
import { spawnSync } from 'node:child_process';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { unzipSync, zipSync } from '../fflate.mjs';
import { PackError, validateManifest } from '../packer.mjs';
import { nodePacker, readTree, shaderCache } from '../node.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const presetsDir = path.join(here, '..', '..', '..', 'presets');
// a preset folder per engine feature the error and syntax cases edit: update.c and a fullscreen shader
const fixture = path.join(here, 'fixtures', 'wasm_ctx');
/** Every preset as `<pack>/<id>`: presets/<pack>/<id>/manifest.json. */
const presetIds = () => fs.readdirSync(presetsDir).sort().flatMap(pack =>
  fs.statSync(path.join(presetsDir, pack)).isDirectory()
    ? fs.readdirSync(path.join(presetsDir, pack)).sort()
      .filter(id => fs.existsSync(path.join(presetsDir, pack, id, 'manifest.json'))).map(id => `${pack}/${id}`)
    : []);
const expectedPath = path.join(here, 'expected.json');
// a fresh shader cache: every first pack compiles, every second one ("same bytes twice") comes from the cache
const cacheDir = fs.mkdtempSync(path.join(os.tmpdir(), 'stvis_shaders_'));
process.on('exit', () => fs.rmSync(cacheDir, { recursive: true, force: true }));
const packer = await nodePacker({ shaderCache: shaderCache(cacheDir) });
const sha = b => crypto.createHash('sha256').update(b).digest('hex').slice(0, 16);
const enc = new TextEncoder();
const dec = new TextDecoder();
const webgpu = await import('webgpu').catch(() => null);
/** WebGPU's (Dawn's Tint, as in Chrome) compile errors of each WGSL stage of a bundle's entries. */
let gpu = null, device = null; // gpu stays referenced: Dawn crashes the process once it is collected
async function webgpuErrors(entries) {
  if (!device) {
    Object.assign(globalThis, webgpu.globals);
    gpu = webgpu.create([]);
    device = await (await gpu.requestAdapter()).requestDevice();
    device.addEventListener('uncapturederror', e => e.preventDefault());
  }
  const errors = [];
  for (const [p, b] of Object.entries(entries).filter(([q]) => /\.wgsl\.(vert|frag|comp)$/.test(q))) {
    const info = await device.createShaderModule({ code: dec.decode(b) }).getCompilationInfo();
    errors.push(...info.messages.filter(m => m.type === 'error').map(m => `${p}:${m.lineNum}: ${m.message}`));
  }
  return errors;
}
const packedEntries = {};

test('every preset packs to its expected entries, sources in src/', async () => {
  const got = {};
  for (const id of presetIds()) {
    const files = readTree(path.join(presetsDir, id));
    const { zip } = await packer.pack(files);
    const entries = unzipSync(zip);
    packedEntries[id] = entries;
    got[id] = Object.fromEntries(Object.keys(entries).sort().map(n => [n, sha(entries[n])]));
    assert.ok(entries['src/manifest.json'], `${id}: src/manifest.json (Edit starts from it)`);
    for (const [p, b] of Object.entries(files)) {
      if (entries[`src/${p}`]) assert.deepEqual(entries[`src/${p}`], b, `${id}: src/${p}`);
      else assert.deepEqual(entries[p], b, `${id}: ${p} at the root, not again in src/`);
    }
    assert.deepEqual((await packer.pack(files)).zip, zip, `${id}: same bytes twice`);
  }
  if (process.env.UPDATE_EXPECTED) fs.writeFileSync(expectedPath, JSON.stringify(got, null, 1) + '\n');
  assert.deepEqual(got, JSON.parse(fs.readFileSync(expectedPath, 'utf8')));
});

test('every preset compiles in WebGPU', { skip: !webgpu && 'the optional webgpu package is missing' }, async () => {
  for (const [id, entries] of Object.entries(packedEntries)) assert.deepEqual(await webgpuErrors(entries), [], id);
});

async function errorOf(patch) {
  const files = { ...readTree(fixture), ...patch };
  try {
    await packer.pack(files);
  } catch (e) {
    if (e instanceof PackError) return e;
    throw e;
  }
  assert.fail('packed without an error');
}

/** The line after `void main() {`, inside its body. */
function mainBodyLine(src) {
  return new TextDecoder().decode(src).split('\n').findIndex(l => l.startsWith('void main')) + 2;
}

function insertLine(src, lineNo, line) {
  const lines = new TextDecoder().decode(src).split('\n');
  lines.splice(lineNo - 1, 0, line);
  return enc.encode(lines.join('\n'));
}

test('a GLSL error maps to the shader file and line', async () => {
  const f = 'shaders/main.frag.glsl';
  const files = readTree(fixture);
  const line = mainBodyLine(files[f]);
  const e = await errorOf({ [f]: insertLine(files[f], line, '    vec3 oops = vec3(1.0) * undefined_thing;') });
  assert.equal(e.code, 'E_SHADER_COMPILE');
  const d = e.diagnostics.find(x => x.severity === 'error');
  assert.equal(`${d.file}:${d.line}`, `${f}:${line}`);
  assert.match(d.message, /undefined_thing/);
});

test('a compute shader HLSL alone refuses packs without it, with a warning', async () => {
  const f = 'shaders/simulate.comp.glsl';
  const files = readTree(path.join(presetsDir, 'particles', 'pulse_nebula'));
  files[f] = insertLine(files[f], mainBodyLine(files[f]), '    if (gl_NumWorkGroups.x == 99999u) return;');
  const { stage, warnings } = await packer.pack(files);
  assert.ok(stage['shaders/simulate.msl.comp']);
  assert.equal(stage['shaders/simulate.hlsl.comp'], undefined);
  assert.deepEqual(warnings.map(w => w.code), ['W_NO_HLSL']);
});

test('a preset HLSL alone takes past the 256 files of a shared pack packs without it', async () => {
  const files = readTree(fixture);
  const plain = Object.keys((await packer.pack(files)).stage).length;
  for (let i = 0; i < 257 - plain; i++) files[`note${i}.md`] = enc.encode('x');
  const { stage, warnings } = await packer.pack(files);
  assert.equal(Object.keys(stage).length, 255);
  assert.equal(Object.keys(stage).filter(p => p.includes('.hlsl.')).length, 0);
  assert.deepEqual(warnings.map(w => w.code), ['W_NO_HLSL']);
});

test('a C error maps to update.c line and column', async () => {
  const files = readTree(fixture);
  const e = await errorOf({ 'update.c': insertLine(files['update.c'], 8, 'int broken = missing_symbol + ;') });
  assert.equal(e.code, 'E_WASM_ABI');
  const d = e.diagnostics.find(x => x.severity === 'error');
  assert.equal(`${d.file}:${d.line}`, 'update.c:8');
  assert.ok(d.col > 0);
});

test('an export of another signature than stvis_abi.h declares fails at its update.c line', async () => {
  const files = readTree(fixture);
  const src = dec.decode(files['update.c']).replace('void stvis_update(uint32_t p) {', 'void stvis_update(uint32_t p, uint32_t q) {');
  const line = src.split('\n').findIndex(l => l.startsWith('void stvis_update(')) + 1;
  const e = await errorOf({ 'update.c': enc.encode(src) });
  assert.equal(e.code, 'E_WASM_ABI');
  const d = e.diagnostics.find(x => x.severity === 'error');
  assert.equal(`${d.file}:${d.line}`, `update.c:${line}`);
  assert.match(d.message, /conflicting types for 'stvis_update'/);
});

test('a SIMD update.wasm packs with a warning naming the Stellio that refuses it; a plain one packs without', async () => {
  const files = readTree(fixture);
  const simd = '\n#include <wasm_simd128.h>\n__attribute__((target("simd128"))) float lanes(const float *p) {\n' +
    '  v128_t v = wasm_f32x4_mul(wasm_v128_load(p), wasm_v128_load(p + 4));\n  return wasm_f32x4_extract_lane(v, 0) + wasm_f32x4_extract_lane(v, 3);\n}\n';
  const { warnings } = await packer.pack({ ...files, 'update.c': enc.encode(dec.decode(files['update.c']).replace('void stvis_update(', `${simd}void stvis_update(`)
    .replace(/(void stvis_update\(uint32_t p\) \{)/, '$1 static float g[8]; g[0] = lanes(g);')) });
  assert.deepEqual(warnings.map(w => [w.code, w.message]), [['W_WASM_SIMD', 'uses SIMD: Stellio 7.10.0 and older refuse this preset']]);
  assert.deepEqual((await packer.pack(files)).warnings, []);
});

test('a module whose call is too slow for a phone, or never ends, packs with a warning', async () => {
  const files = readTree(fixture);
  const updating = loop => ({ ...files, 'update.c': enc.encode(dec.decode(files['update.c'])
    .replace(/(void stvis_update\(uint32_t p\) \{)/, `$1 static volatile float s; ${loop}`)) });
  for (const [loop, says] of [['for (int i = 0; i < 2000000; i++) s += 1.0f;', /^a call takes [\d.]+ ms compiled, here;/], ['for (;;) s += 1.0f;', /^its calls do not end in 5 s;/]]) {
    const { warnings } = await packer.pack(updating(loop));
    assert.deepEqual(warnings.map(w => w.code), ['W_WASM_SLOW']);
    assert.match(warnings[0].message, says);
  }
});

test('the C compiler loads only for C source that no ready bundle holds built', async () => {
  let asked = 0;
  const p = await nodePacker({ loadClang: async () => { asked++; throw new Error('no compiler'); } });
  const files = readTree(fixture), { zip } = await packer.pack(files);
  const shaderOnly = Object.fromEntries(Object.entries(files).filter(([f]) => f !== 'update.c'));
  await p.pack({ ...shaderOnly, 'manifest.json': enc.encode(JSON.stringify({ ...JSON.parse(dec.decode(files['manifest.json'])), wasm: undefined })) });
  const again = await p.pack(files, { ready: zip });
  assert.deepEqual([asked, sha(again.zip)], [0, sha(zip)]);
  await assert.rejects(p.pack({ ...files, 'update.c': enc.encode(`${dec.decode(files['update.c'])}\n// edited\n`) }, { ready: zip }), /no compiler/);
});

test('pasted Shadertoy code gets hints', async () => {
  const toy = 'void mainImage(out vec4 fragColor, in vec2 fragCoord) {\n  fragColor = vec4(sin(iTime), 0.0, 0.0, 1.0);\n}\n';
  const e = await errorOf({ 'shaders/main.frag.glsl': toy });
  const hints = e.diagnostics.filter(d => d.severity === 'hint').map(d => d.message).join('\n');
  assert.match(hints, /mainImage/);
  assert.match(hints, /u_time/);
});

test('invalid manifest JSON points at its line', async () => {
  const e = await errorOf({ 'manifest.json': '{\n  "format": "stvis/1",\n  "id": "x"\n  "name": "y"\n}\n' });
  assert.equal(e.code, 'E_MANIFEST_SCHEMA');
  assert.equal(e.diagnostics[0].line, 4);
});

test('a manifest field of the wrong type is a schema error, not a crash', async () => {
  const m = JSON.parse(fs.readFileSync(path.join(fixture, 'manifest.json'), 'utf8'));
  const e = await errorOf({ 'manifest.json': JSON.stringify({ ...m, passes: [1] }) });
  assert.equal(e.code, 'E_MANIFEST_SCHEMA');
});

test("'blend' takes the player's Blend settings only, each of its type", async () => {
  const m = JSON.parse(fs.readFileSync(path.join(fixture, 'manifest.json'), 'utf8'));
  const files = readTree(fixture);
  const ok = { album_art: 'elements', above: true, elements_opacity: 1, overlay_opacity: 0 };
  validateManifest({ ...m, blend: ok }, files);
  for (const blend of [[], { album_art: 'Elements' }, { above: 1 }, { elements_opacity: 65 }, { opacity: 1 }]) {
    assert.throws(() => validateManifest({ ...m, blend }, files), { code: 'E_MANIFEST_SCHEMA' }, JSON.stringify(blend));
  }
});

test("a color setting's default is #RRGGBB or absent", async () => {
  const m = JSON.parse(fs.readFileSync(path.join(fixture, 'manifest.json'), 'utf8'));
  const files = readTree(fixture);
  const tint = (color) => ({ ...m, params: { tint: { type: 'color', ...color } } });
  validateManifest(tint({ default: '#40c0FF' }), files);
  validateManifest(tint({}), files);
  for (const bad of ['#FFF', '40C0FF', '#40C0FF80', '#40C0GG', null, 5]) {
    assert.throws(() => validateManifest(tint({ default: bad }), files), { code: 'E_MANIFEST_SCHEMA' }, String(bad));
  }
});

test('a WebP asset is refused, naming the asset and what to use', async () => {
  const m = JSON.parse(fs.readFileSync(path.join(fixture, 'manifest.json'), 'utf8'));
  m.assets = [{ slot: 0, path: 'assets/cockpit.webp' }];
  const webp = enc.encode('RIFF\x1a\0\0\0WEBPVP8 ');
  const e = await errorOf({ 'manifest.json': JSON.stringify(m), 'assets/cockpit.webp': webp });
  assert.equal(e.code, 'E_MANIFEST_SCHEMA');
  assert.equal(e.message, 'Asset assets/cockpit.webp: WebP is not supported: save it as PNG or JPEG');
  assert.equal(e.diagnostics[0].file, 'assets/cockpit.webp');
});

test('an int shift amount packs for WGSL (Tint wants u32), the other targets too', async () => {
  const f = 'shaders/main.frag.glsl';
  const files = readTree(fixture);
  // two ints shifted inside an if / else if: the shape that made Tint keep the signed amount
  const shift = '    { int c = int(v_uv.x * 64.0); if (c < 20) { frag_color.r += float((int(u_time) >> c) & 1); } else if (c == 21) { frag_color.g += 1.0; } }';
  const src = new TextDecoder().decode(files[f]).replace(/\n}\s*$/, `\n${shift}\n}\n`);
  const { stage } = await packer.pack({ ...files, [f]: enc.encode(src) });
  assert.match(new TextDecoder().decode(stage['shaders/main.wgsl.frag']), />> \w+\)/);
});

test('#include splices a file from the preset folder; an error in it maps to that file and line', async () => {
  const f = 'shaders/main.frag.glsl';
  const files = readTree(fixture);
  const lib = enc.encode('// shared\nfloat lib_gain() { return 1.0; }\n');
  const withInclude = enc.encode(`#include "shaders/lib/gain.glsl"\n${new TextDecoder().decode(files[f])}`);
  const { stage } = await packer.pack({ ...files, [f]: withInclude, 'shaders/lib/gain.glsl': lib });
  assert.deepEqual(stage['src/shaders/lib/gain.glsl'], lib);

  const broken = enc.encode('// shared\nfloat lib_gain() { return undefined_thing; }\n');
  const e = await errorOf({ [f]: withInclude, 'shaders/lib/gain.glsl': broken });
  const d = e.diagnostics.find(x => x.severity === 'error');
  assert.equal(`${d.file}:${d.line}`, 'shaders/lib/gain.glsl:2');

  const missing = await errorOf({ [f]: enc.encode(`\n#include "gain.glsl"\n`) });
  assert.equal(`${missing.diagnostics[0].file}:${missing.diagnostics[0].line}`, `${f}:2`);
});

test('the last frame row, the track text and the words\' data sit where the engine binds them', async () => {
  const f = 'shaders/main.frag.glsl';
  const files = readTree(fixture);
  const src = new TextDecoder().decode(files[f]).replace(/\n}\s*$/, `
    frag_color.rg += u_year * stvis_sample_image(u_track_text_tex, stvis_lyric_word(0, 1).rect.xy).r;\n}\n`);
  const { stage } = await packer.pack({ ...files, [f]: enc.encode(src) });
  const out = ext => new TextDecoder().decode(stage[`shaders/main.${ext}.frag`]);
  assert.match(out('gles300'), /stvis_fs_frame\[27\]/);
  assert.match(out('gles300'), /stvis_fs_frame\[26\]/);
  assert.match(out('wgsl'), /array<vec4f, 27u>/);
  assert.match(out('msl'), /u_track_text_tex \[\[texture\(11\)\]\]/);
  assert.match(out('msl'), /u_text_data \[\[texture\(12\)\]\]/);
});

test('a GLSL name WGSL reserves (target, match) packs renamed and compiles in WebGPU', async () => {
  const f = 'shaders/main.frag.glsl';
  const files = readTree(fixture);
  const fn = 'float match(float target) { float type = target * 0.5; return type; }\nvoid main() {';
  const src = dec.decode(files[f]).replace('void main() {', fn).replace(/\n}\s*$/, '\n    frag_color.r += match(u_time) * 0.001;\n}\n');
  const { stage } = await packer.pack({ ...files, [f]: enc.encode(src) });
  const wgsl = dec.decode(stage['shaders/main.wgsl.frag']);
  assert.match(wgsl, /w_target/);
  assert.doesNotMatch(wgsl, /\b(target|match|type)\b/);
  assert.equal(dec.decode(stage[`src/${f}`]), src, 'src/ keeps the names as written');
  if (webgpu) assert.deepEqual(await webgpuErrors(stage), []);
});

test('--verify names the GLSL line of a word WebGPU refuses, before the headless run', { skip: !webgpu && 'the optional webgpu package is missing' }, async () => {
  const f = 'shaders/main.frag.glsl';
  const files = readTree(fixture);
  const { stage } = await packer.pack(files);
  // a bundle from a packer before the renaming: Tint kept the GLSL name
  const src = dec.decode(files[f]).replace('void main() {', 'void main() {\n    float target = 1.0;');
  const wgsl = dec.decode(stage['shaders/main.wgsl.frag']).replace(/fn main_1\(\) \{/, 'fn main_1() {\n  var target : f32 = 1.0f;');
  assert.match(wgsl, /var target/);
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'stvis_wgsl_'));
  const bad = path.join(tmp, 'bad.stvis');
  fs.writeFileSync(bad, zipSync({ ...stage, 'shaders/main.wgsl.frag': enc.encode(wgsl), [`src/${f}`]: enc.encode(src) }));
  const r = spawnSync(process.execPath, [path.join(here, '..', 'cli.mjs'), 'verify', bad, '--headless', '/nonexistent'], { encoding: 'utf8' });
  fs.rmSync(tmp, { recursive: true, force: true });
  assert.equal(r.status, 1);
  const line = src.split('\n').findIndex(l => /float target/.test(l)) + 1;
  assert.match(r.stderr, new RegExp(`${f}:${line}:0: error: 'target' is a WGSL \\(WebGPU\\) reserved word: rename it`));
});

test('the shader cache gives the compiled bytes back and recompiles only an edited program', async () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'stvis_cache_test_')), cache = shaderCache(dir), p = await nodePacker({ shaderCache: cache });
  try {
    const files = readTree(path.join(presetsDir, 'classic', 'spectrum_bars')), programs = new Set(JSON.parse(dec.decode(files['manifest.json'])).passes.map(x => x.shader)).size;
    const first = await p.pack(files);
    assert.deepEqual({ hits: cache.hits, misses: cache.misses }, { hits: 0, misses: 2 * programs }); // each program twice: the render languages, then SPIR-V
    assert.deepEqual((await p.pack(files)).stage, first.stage);
    assert.deepEqual({ hits: cache.hits, misses: cache.misses }, { hits: 2 * programs, misses: 2 * programs });
    const frag = Object.keys(files).find(f => /^shaders\/.*\.frag\.glsl$/.test(f));
    const edited = await p.pack({ ...files, [frag]: enc.encode(`${dec.decode(files[frag])}\n// an edit\n`) });
    assert.equal(cache.misses, 2 * programs + 2);
    assert.notDeepEqual(edited.stage[`src/${frag}`], first.stage[`src/${frag}`]);
  } finally { fs.rmSync(dir, { recursive: true, force: true }); }
});
