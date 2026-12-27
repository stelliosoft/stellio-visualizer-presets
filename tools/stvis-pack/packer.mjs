// stvis-pack core: one packer for the Browser Studio (in a Worker) and the Node CLI (cli.mjs).
// Validates manifest.json, compiles shaders with sokol-shdc (WebAssembly) and update.c with clang + wasm-ld
// (YoWASP, WebAssembly), copies the sources into src/, and writes a deterministic ZIP. The same inputs give the
// same bytes in a browser and in Node.
import { unzipSync, zipSync } from './fflate.mjs';

const RENDER_LANGS = [['glsl300es', 'gles300'], ['metal_macos', 'msl'], ['glsl430', 'gl430'], ['wgsl', 'wgsl'], ['hlsl5', 'hlsl']];
const COMPUTE_LANGS = [['glsl310es', 'gles310'], ['metal_macos', 'msl'], ['glsl430', 'gl430'], ['wgsl', 'wgsl'], ['hlsl5', 'hlsl']];
const SHDC_SUFFIX = { glsl300es: '.glsl', glsl310es: '.glsl', glsl430: '.glsl', metal_macos: '.metal', wgsl: '.wgsl', hlsl5: '.hlsl', spirv_vk: '' };
// Vulkan SPIR-V (binary) compiles on its own: STVIS_SPIRV gives it the top-left target origin, as SOKOL_MSL/SOKOL_WGSL do
const SPIRV_LANGS = [['spirv_vk', 'spirv']];
const SPIRV_DEFINES = ['STVIS_SPIRV'];
const CANONICAL_TEX_SLOTS = { u_audio_tex: 0, u_cover_tex: 1, u_lyrics_tex: 2, u_asset_0: 3, u_asset_1: 4, u_asset_2: 5,
  u_asset_3: 6, u_pass_0: 7, u_pass_1: 8, u_pass_2: 9, u_pass_3: 10, u_track_text_tex: 11, u_text_data: 12 };
const VS_TEX_SLOTS = { u_vpass_0: 0, u_vpass_1: 1, u_vpass_2: 2, u_vpass_3: 3, u_vtext_data: 4, u_vpass_smp: 0 };
const KNOWN_REQUIRES = ['compute'];
const MAX_GPU_ITEMS = 1048576;
const SHARE_MAX_BYTES = 2 * 1024 * 1024;
const SHARE_MAX_UNPACKED = 8 * 1024 * 1024;
const SHARE_MAX_FILES = 256;
const SLUG_RE = /^[a-z0-9_-]{1,64}$/;
const DEFAULT_FULLSCREEN_VS = `
out vec2 v_uv;
void main() {
    vec2 p = vec2((gl_VertexIndex == 1) ? 3.0 : -1.0, (gl_VertexIndex == 2) ? 3.0 : -1.0);
    gl_Position = vec4(p, 0.0, 1.0);
    v_uv = p * 0.5 + 0.5;
}
`;
// The ZIP's fixed entry time (local fields, so any time zone writes the same bytes).
const ZIP_TIME = new Date(2026, 0, 1, 0, 0, 0);

/** What goes into a bundle's `src/`: every file of these types, outside dot folders. */
export const SOURCE_EXTENSIONS = ['glsl', 'c', 'h', 'json', 'md', 'png', 'jpg', 'jpeg', 'webp'];

const enc = new TextEncoder();
const dec = new TextDecoder();
const bytes = v => (typeof v === 'string' ? enc.encode(v) : v);
const text = v => (typeof v === 'string' ? v : dec.decode(v));

/** A compiled call past this likely breaks the app's 25 ms: a mid-range phone interprets at 17 (plain code) to 90 (SIMD) times its time on a fast Mac. */
const SLOW_CALL_MS = 1;

/**
 * A module with a `v128` in a function type or a function's locals, or clang's own `simd128` mark. Any SIMD worth its
 * name has one of them; reading every instruction would find the rest.
 */
export function usesSimd(wasm) {
  const b = bytes(wasm);
  let at = 8;
  const u32 = () => {
    let v = 0;
    for (let shift = 0; ; shift += 7) {
      const byte = b[at++];
      v |= (byte & 0x7f) << shift;
      if (!(byte & 0x80)) return v >>> 0;
    }
  };
  while (at < b.length) {
    const id = b[at++];
    const size = u32();
    const end = at + size;
    if (id === 0 && dec.decode(b.subarray(at, end)).includes('+\x07simd128')) return true;
    if (id === 1) {
      for (let n = u32(); n > 0 && b[at++] === 0x60; n--) {
        for (let list = 0; list < 2; list++) for (let k = u32(); k > 0; k--) if (b[at++] === 0x7b) return true;
      }
    }
    if (id === 10) {
      for (let n = u32(); n > 0; n--) {
        const bodySize = u32();
        const next = at + bodySize;
        for (let groups = u32(); groups > 0; groups--) {
          u32();
          if (b[at++] === 0x7b) return true;
        }
        at = next;
      }
    }
    at = end;
  }
  return false;
}

export function isSourcePath(path) {
  const parts = path.split('/');
  if (parts.some(p => p === '' || p.startsWith('.') || p === '__proto__')) return false;
  const ext = path.slice(path.lastIndexOf('.') + 1).toLowerCase();
  return path.includes('.') && SOURCE_EXTENSIONS.includes(ext);
}

/**
 * A failed pack. `diagnostics`: [{file, line, col, severity, code, message}], `file` relative to the preset folder
 * ("update.c", "shaders/glow.frag.glsl", "manifest.json"); line 0 = the whole file; severity "error", "warning" or
 * "hint".
 */
export class PackError extends Error {
  constructor(code, message, diagnostics = []) {
    super(message);
    this.code = code;
    this.diagnostics = diagnostics.length ? diagnostics : [{ file: '', line: 0, col: 0, severity: 'error', code, message }];
  }
}

const fail = (code, message, file = 'manifest.json') => {
  throw new PackError(code, message, [{ file, line: 0, col: 0, severity: 'error', code, message }]);
};

/** `file:line:col: severity: message [CODE]`, the one diagnostics line format of the CLI and the Studio. */
export function formatDiagnostic(d) {
  return `${d.file || 'preset'}:${d.line}:${d.col}: ${d.severity}: ${d.message}${d.code ? ` [${d.code}]` : ''}`;
}

function parseManifest(raw) {
  if (raw === undefined) fail('E_MANIFEST_SCHEMA', 'Missing manifest.json');
  const src = text(raw);
  try {
    return JSON.parse(src);
  } catch (e) {
    // V8: "... in JSON at position 120 (line 6 column 5)"; older ones give only the position.
    let line = 0, col = 0;
    const lc = /line (\d+) column (\d+)/.exec(e.message);
    const pos = /position (\d+)/.exec(e.message);
    if (lc) { line = +lc[1]; col = +lc[2]; } else if (pos) {
      const before = src.slice(0, +pos[1]).split('\n');
      line = before.length; col = before[before.length - 1].length + 1;
    }
    const message = `Invalid JSON in manifest.json: ${e.message.replace(/ \(line \d+ column \d+\)$/, '')}`;
    throw new PackError('E_MANIFEST_SCHEMA', message, [{ file: 'manifest.json', line, col, severity: 'error', code: 'E_MANIFEST_SCHEMA', message }]);
  }
}

/** `blend`: the Blend settings the preset brings, each optional. */
const BLEND_FIELDS = {
  album_art: [v => ['visualize', 'hide', 'elements'].includes(v), '"visualize", "hide" or "elements"'],
  above: [v => typeof v === 'boolean', 'true or false'],
  elements_opacity: [v => typeof v === 'number' && v >= 0 && v <= 1, 'a number from 0 to 1'],
  overlay_opacity: [v => typeof v === 'number' && v >= 0 && v <= 1, 'a number from 0 to 1'],
};
function validateBlend(blend) {
  const S = 'E_MANIFEST_SCHEMA';
  if (blend === null || typeof blend !== 'object' || Array.isArray(blend)) fail(S, "'blend' must be an object");
  for (const [key, v] of Object.entries(blend)) {
    const field = Object.hasOwn(BLEND_FIELDS, key) ? BLEND_FIELDS[key] : fail(S, `Unknown 'blend' setting '${key}'`);
    if (!field[0](v)) fail(S, `'blend.${key}' must be ${field[1]}`);
  }
}

/** The manifest checks: schema, references, pass graph, assets. */
export function validateManifest(m, files) {
  const S = 'E_MANIFEST_SCHEMA';
  if (m === null || typeof m !== 'object' || Array.isArray(m)) fail(S, 'manifest.json root must be an object');
  if (m.format !== 'stvis/1') fail('E_FORMAT_VERSION', `Unsupported format '${m.format}' (expected 'stvis/1')`);
  if (typeof m.id !== 'string' || !SLUG_RE.test(m.id)) fail(S, `Invalid preset id '${m.id ?? ''}'`);
  for (const req of ['name', 'author', 'version']) {
    if (typeof m[req] !== 'string' || !m[req]) fail(S, `Missing required string field '${req}'`);
  }
  if (![undefined, true, false].includes(m.transparent)) fail(S, "'transparent' must be true or false");
  if (m.blend !== undefined) validateBlend(m.blend);
  if (!Array.isArray(m.inputs)) fail(S, "Missing required array 'inputs'");
  if (m.wasm !== undefined && m.wasm !== null) {
    if (typeof m.wasm !== 'object' || Array.isArray(m.wasm)) fail(S, "'wasm' must be an object");
    const wpath = m.wasm.path ?? 'update.wasm';
    if (typeof wpath !== 'string' || !/^[A-Za-z0-9_-]+(\/[A-Za-z0-9_-]+)*\.wasm$/.test(wpath) || /^(src|shaders|assets)\//.test(wpath)) {
      fail(S, `Invalid wasm path '${wpath}': a .wasm file outside src/, shaders/ and assets/`);
    }
  }
  for (const [key, p] of Object.entries(m.params ?? {})) {
    if (p?.type === 'color' && p.default !== undefined && !/^#[0-9A-Fa-f]{6}$/.test(p.default)) {
      fail(S, `Param '${key}': a color's default must be "#RRGGBB"`);
    }
  }
  const assets = m.assets ?? [];
  if (assets.length > 4) fail(S, 'Maximum 4 assets allowed');
  const seenSlots = new Set();
  for (const a of assets) {
    const slot = a.slot;
    if (!Number.isInteger(slot) || slot < 0 || slot > 3 || seenSlots.has(slot)) fail(S, `Invalid or duplicate asset slot ${slot}`);
    seenSlots.add(slot);
    const ap = a.path ?? '';
    if (typeof ap !== 'string' || !ap.startsWith('assets/') || ap.includes('..')) fail(S, `Invalid asset path '${ap}'`);
    if (!(ap in files)) fail(S, `Asset file not found: ${ap}`);
    // the runtimes decode PNG and JPEG only (stb_image on every host)
    const b = bytes(files[ap]);
    const png = b[0] === 0x89 && b[1] === 0x50 && b[2] === 0x4e && b[3] === 0x47;
    const jpeg = b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff;
    if (!png && !jpeg) {
      const webp = String.fromCharCode(...b.subarray(8, 12)) === 'WEBP';
      fail(S, `Asset ${ap}: ${webp ? 'WebP is not supported' : 'not a PNG or JPEG image'}: save it as PNG or JPEG`, ap);
    }
  }
  const targets = m.targets ?? {};
  if (Object.keys(targets).length > 16) fail(S, 'Maximum 16 targets allowed');
  const requires = m.requires ?? [];
  if (!Array.isArray(requires) || requires.some(r => !KNOWN_REQUIRES.includes(r))) {
    fail(S, `'requires' must list only ['${KNOWN_REQUIRES.join("', '")}']`);
  }
  const buffers = m.buffers ?? {};
  if (typeof buffers !== 'object' || Array.isArray(buffers) || Object.keys(buffers).length > 8) {
    fail(S, "'buffers' must be an object of up to 8 buffers");
  }
  for (const [bname, b] of Object.entries(buffers)) {
    if (!SLUG_RE.test(bname) || typeof b !== 'object' || b === null || Array.isArray(b)) fail(S, `Invalid buffer '${bname}'`);
    if (!Number.isInteger(b.count) || b.count < 1 || b.count > MAX_GPU_ITEMS || ![16, 32, 48, 64].includes(b.stride)) {
      fail(S, `Buffer '${bname}' needs 'count' 1..${MAX_GPU_ITEMS} and 'stride' 16, 32, 48 or 64`);
    }
  }
  const passes = m.passes ?? [];
  if (!Array.isArray(passes) || passes.length === 0 || passes.length > 16) fail(S, "'passes' must contain 1..16 passes");
  const last = passes[passes.length - 1];
  if ('compute' in last || last.target !== 'screen') fail(S, "Final pass must target 'screen'");
  const usesCompute = Object.keys(buffers).length > 0 || passes.some(p => 'compute' in p);
  if (usesCompute && !requires.includes('compute')) fail(S, 'Compute passes and buffers need "requires": ["compute"]');

  // The render pass graph (edges other than :prev) must be acyclic.
  const adj = Object.fromEntries(Object.keys(targets).map(t => [t, new Set()]));
  for (const p of passes) {
    if ('compute' in p) {
      if (typeof p.compute !== 'string' || !SLUG_RE.test(p.compute)) fail(S, `Pass '${p.id}' has invalid compute shader name`);
      if (!Number.isInteger(p.threads) || p.threads < 1 || p.threads > MAX_GPU_ITEMS) {
        fail(S, `Compute pass '${p.id}' needs 'threads' 1..${MAX_GPU_ITEMS}`);
      }
      for (const b of p.buffers ?? []) {
        if (!(b in buffers)) fail(S, `Pass '${p.id}' binds unknown buffer '${b}'`);
        if (p.threads > (buffers[b].count ?? 0)) {
          fail(S, `Compute pass '${p.id}' runs ${p.threads} threads over buffer '${b}' of ${buffers[b].count}`);
        }
      }
      continue;
    }
    if (p.instance_buffer !== undefined && p.instance_buffer !== null && !(p.instance_buffer in buffers)) {
      fail(S, `Pass '${p.id}' instance_buffer names no buffer`);
    }
    const shd = p.shader ?? '';
    if (typeof shd !== 'string' || !SLUG_RE.test(shd)) fail(S, `Pass '${p.id}' has invalid shader name '${shd}'`);
    const tgt = p.target;
    if (tgt !== 'screen' && !(tgt in targets)) fail(S, `Pass '${p.id}' references unknown target '${tgt}'`);
    if (p.depth_test && (tgt === 'screen' || !targets[tgt].depth)) fail(S, `Pass '${p.id}' uses depth_test without depth:true target`);
    for (const r of p.reads ?? []) {
      if (['audio', 'cover', 'lyrics', 'track_text'].includes(r) || r.startsWith('asset:')) continue;
      const isPrev = r.endsWith(':prev');
      const tname = isPrev ? r.slice(0, -5) : r;
      if (!(tname in targets)) fail(S, `Pass '${p.id}' reads unknown target '${tname}'`);
      if (isPrev && !targets[tname].feedback) fail(S, `Pass '${p.id}' reads '${r}' but target has feedback:false`);
      if (!isPrev && tgt !== 'screen') {
        if (tname === tgt) fail(S, `Pass '${p.id}' reads and writes '${tgt}' without :prev`);
        adj[tname].add(tgt);
      }
    }
  }
  const color = Object.fromEntries(Object.keys(targets).map(t => [t, 0]));
  const dfs = u => {
    color[u] = 1;
    for (const v of adj[u]) if (color[v] === 1 || (color[v] === 0 && dfs(v))) return true;
    color[u] = 2;
    return false;
  };
  for (const t of Object.keys(targets)) if (color[t] === 0 && dfs(t)) fail(S, 'Cycle detected in render pass DAG');
  return m;
}

// Shadertoy and GLSL 1.x idioms that chatbots write: a hint next to the compiler's terse error.
const SHADER_HINTS = [
  [/^\s*#version\b/m, 'remove #version: the packer adds it (sources are GLSL 450 bodies)'],
  [/\bmainImage\s*\(/, "Shadertoy's mainImage() is never called: write `out vec4 frag_color; void main() { ... frag_color = ...; }` and use v_uv or gl_FragCoord.xy"],
  [/\biTime\b/, 'iTime is u_time'],
  [/\biResolution\b/, 'iResolution is u_resolution (vec2)'],
  [/\biMouse\b/, 'there is no mouse input: drive motion from u_time and the audio (u_energy, u_bass, stvis_fft)'],
  [/\biChannel\d\b/, 'iChannelN does not exist: read audio with stvis_fft(bin, 0.0) / stvis_pcm(x, 0.0), images with stvis_sample_image(u_asset_0, uv), earlier passes with stvis_sample_target(u_pass_0, uv)'],
  [/\bgl_FragColor\b/, 'gl_FragColor is GLSL 1.x: declare `out vec4 frag_color;` and write it'],
  [/\btexture2D\s*\(/, 'texture2D() is GLSL 1.x: use stvis_sample_image(u_asset_0, uv) or stvis_sample_target(u_pass_0, uv)'],
  [/^\s*uniform\s+(float|int|vec[234]|sampler2D)\b/m, 'declare no uniforms: the prelude defines u_time, u_resolution, u_energy and the rest; preset params are stvis_param(0..15)'],
  [/^\s*precision\s+\w+\s+float\s*;/m, 'drop the precision line: the prelude sets it'],
];

function shaderHints(file, src) {
  return SHADER_HINTS.filter(([re]) => re.test(src)).map(([, message]) => ({ file, line: 0, col: 0, severity: 'hint', code: '', message }));
}

const INCLUDE_RE = /^[ \t]*#[ \t]*include[ \t]+"([^"]*)"[ \t]*(\/\/.*)?$/;

/**
 * A shader file's lines with each `#include "path"` (from the preset folder) spliced in, every file once per shader,
 * and `map`: the [file, line] each output line came from.
 */
function expandIncludes(file, files, seen = new Set([file])) {
  const lines = [], map = [];
  text(files[file]).split('\n').forEach((ln, i) => {
    const inc = INCLUDE_RE.exec(ln)?.[1];
    if (inc === undefined || seen.has(inc)) {
      lines.push(inc === undefined ? ln : '');
      map.push([file, i + 1]);
      return;
    }
    if (!inc.endsWith('.glsl') || !isSourcePath(inc) || !(inc in files)) {
      const message = `#include "${inc}" not found: a .glsl file named by its path from the preset folder`
        + ` (e.g. #include "shaders/common.glsl")`;
      throw new PackError('E_SHADER_COMPILE', message, [{ file, line: i + 1, col: 0, severity: 'error', code: 'E_SHADER_COMPILE', message }]);
    }
    seen.add(inc);
    const sub = expandIncludes(inc, files, seen);
    lines.push(...sub.lines);
    map.push(...sub.map);
  });
  return { lines, map };
}

/** The packer's lines (null in the map) and the user's ({lines, map}) as one source and its line map (index = line - 1). */
function assemble(pieces) {
  const lines = [], map = [];
  for (const p of pieces) {
    const own = typeof p === 'string' ? { lines: p.split('\n'), map: [] } : p;
    lines.push(...own.lines);
    for (let i = 0; i < own.lines.length; i++) map.push(own.map[i] ?? null);
  }
  return { src: lines.join('\n'), map };
}

/*
 * WGSL shifts only by a u32 and Tint's SPIR-V reader sometimes keeps GLSL's signed shift amount (`i >> j` of two ints
 * in a branchy main: "no matching overload for 'operator >> (i32, i32)'"). The fix an author would write by hand: every
 * shift amount through stvis_shamt(), which makes it unsigned at the same width. Used only when that error happens, so a
 * shader that compiles keeps its exact output.
 */
const SHAMT_FNS = 'uint stvis_shamt(int x) { return uint(x); } uint stvis_shamt(uint x) { return x; } '
  + [2, 3, 4].map(n => `uvec${n} stvis_shamt(ivec${n} x) { return uvec${n}(x); } uvec${n} stvis_shamt(uvec${n} x) { return x; }`).join(' ');
const SHIFT_TOKENS = /\/\/[^\n]*|\/\*[\s\S]*?\*\/|^[ \t]*#[^\n]*|\s+|\w+|>>=|<<=|>>|<<|&&|\|\||[<>=!+\-*/%&|^]=|\+\+|--|[\s\S]/gm;
const SHIFT_STOP = new Set(['<', '>', '<=', '>=', '==', '!=', '&', '^', '|', '&&', '||', '?', ':', '=', '+=', '-=', '*=', '/=',
  '%=', '&=', '|=', '^=', '>>', '<<', '>>=', '<<=', ',', ';', '{', '}']);
const ASSIGN_STOP = new Set([',', ';', '{', '}']);

/** `a >> b` and `a >>= b` (and `<<`) as `a >> stvis_shamt(b)`; inserts only, so lines keep their numbers. */
function unsignedShifts(src) {
  const toks = src.match(SHIFT_TOKENS) ?? [];
  const blank = t => /^\s/.test(t) || t.startsWith('//') || t.startsWith('/*') || /^[ \t]*#/.test(t);
  const pre = new Map(), post = new Map();
  toks.forEach((t, i) => {
    if (!['>>', '<<', '>>=', '<<='].includes(t)) return;
    const stop = t.endsWith('=') ? ASSIGN_STOP : SHIFT_STOP;
    let first = -1, last = -1, depth = 0;
    for (let j = i + 1; j < toks.length; j++) {
      const u = toks[j];
      if (blank(u)) continue;
      if (u === '(' || u === '[') depth++;
      else if (u === ')' || u === ']') { if (depth-- === 0) break; }
      else if (depth === 0 && stop.has(u)) break;
      if (first < 0) first = j;
      last = j;
    }
    if (first < 0) return;
    pre.set(first, (pre.get(first) ?? '') + 'stvis_shamt(');
    post.set(last, (post.get(last) ?? '') + ')');
  });
  return toks.map((t, i) => (pre.get(i) ?? '') + t + (post.get(i) ?? '')).join('');
}

function withUnsignedShifts(pieces) {
  return pieces.flatMap(p => (typeof p === 'string' ? [p] : [SHAMT_FNS, { lines: unsignedShifts(p.lines.join('\n')).split('\n'), map: p.map }]));
}

/*
 * WGSL's keywords and reserved words (WGSL spec, "Keyword and reserved word" lists) that GLSL lets a shader name a
 * variable, function, parameter or field. Tint keeps a GLSL name as it is, so WebGPU refused the shader
 * ('target' is a reserved keyword). Words GLSL reserves itself (layout, highp, common, ...) and its builtin mod() are
 * not here.
 */
const WGSL_ONLY_RESERVED = `NULL Self abstract alias alignas alignof as asm_fragment async auto await become catch co_await
  co_return co_yield column_major compile compile_fragment concept const_assert const_cast consteval constexpr constinit
  continuing crate debugger decltype delete demote demote_to_helper diagnostic dynamic_cast enable explicit export extends
  fallthrough final finally fn friend from fxgroup get groupshared impl implements import instanceof let loop macro
  macro_rules match meta module move mut mutable new nil noexcept nointerpolation non_coherent noncoherent null nullptr of
  operator override package packoffset pass pixelfragment premerge priv protected pub ref regardless register
  reinterpret_cast require requires self set snorm static_assert static_cast std super target thread_local throw trait try
  type typeid typename typeof unless unorm unsafe unsized use var virtual wgsl where with yield`.split(/\s+/);
const WGSL_RESERVED_RE = new RegExp(`\\b(${WGSL_ONLY_RESERVED.join('|')})\\b`, 'g');
export const WGSL_RENAME_PREFIX = 'w_';

/** A GLSL line with each WGSL-reserved name prefixed w_ (target → w_target); directives and layout(...) kept. */
function wgslSafeLine(ln) {
  if (/^\s*#\s*(version|extension|pragma|line)\b/.test(ln)) return ln;
  return ln.split(/(layout\s*\([^)]*\))/).map((part, i) => (i % 2 ? part : part.replace(WGSL_RESERVED_RE, `${WGSL_RENAME_PREFIX}$1`))).join('');
}

/** The user's lines of a shader made WGSL-safe, every target alike so the outputs keep one set of names. */
function withWgslSafeNames(pieces) {
  return pieces.map(p => (typeof p === 'string' ? p : { lines: p.lines.map(wgslSafeLine), map: p.map }));
}

function normalizeMslSlots(code, slots) {
  code = code.replace(/(texture2d<[^>]+>\s+)(\w+)\s+\[\[texture\((\d+)\)\]\]/g, (m, p, n) => (n in slots ? `${p}${n} [[texture(${slots[n]})]]` : m));
  return code.replace(/(sampler\s+)(\w+)\s+\[\[sampler\((\d+)\)\]\]/g, (m, p, n) => {
    const s = n in slots ? slots[n] : slots[n.endsWith('_smp') ? n.slice(0, -4) : n];
    return s !== undefined ? `${p}${n} [[sampler(${s})]]` : m;
  });
}

/** sokol-shdc numbers HLSL's textures t0, t1... in the order of use, so the names give the slots, as in Metal. */
function normalizeHlslSlots(code, slots) {
  return code.replace(/^((?:Texture2D<\w+>|SamplerState) )(\w+) : register\(([ts])\d+\);/gm, (m, p, n, r) => {
    const s = n in slots ? slots[n] : r === 's' ? slots[n.replace(/_smp$/, '')] : undefined;
    return s !== undefined ? `${p}${n} : register(${r}${s});` : m;
  });
}

const noHlsl = (shd, file) => ({ file, line: 0, col: 0, severity: 'warning', code: 'W_NO_HLSL',
  message: `the preset does not draw on Windows: '${shd}' has no DirectX form` });

/** Whether stellio.ru takes the preset in a shared pack (the server's `StvisPack`). */
const shareable = (zip, stage) => zip.length <= SHARE_MAX_BYTES && Object.keys(stage).length <= SHARE_MAX_FILES &&
  Object.values(stage).reduce((sum, b) => sum + b.length, 0) <= SHARE_MAX_UNPACKED;

/** A nested {dir: {file: bytes}} tree of [paths] for the clang virtual file system. */
function tree(files, paths) {
  const root = Object.create(null);
  for (const p of paths) {
    const parts = p.split('/');
    let dir = root;
    for (const d of parts.slice(0, -1)) dir = dir[d] ??= Object.create(null);
    dir[parts[parts.length - 1]] = bytes(files[p]);
  }
  return root;
}

/** A ZIP of {path: bytes} in path order, deflate level 6, fixed entry times. */
export function zipStage(stage) {
  return zipSync(Object.fromEntries(Object.keys(stage).sort().map(k => [k, [stage[k], { level: 6, mtime: ZIP_TIME }]])));
}

/**
 * deps: {
 *   shdcFactory: the emscripten factory of sokol-shdc.mjs, shdcModule: its compiled WebAssembly.Module; or
 *   runShdcBatch: async jobs [{name, src, args}] → [{ok, files | log}] (the CLI's worker threads, each bounded in time),
 *   loadClang: async () => runClang (YoWASP; called only for a preset with update.c),
 *   prelude: {common, vert, frag, comp} GLSL text, abiHeader: stvis_abi.h text,
 *   shaderCache: optional {get(key) → files | undefined, set(key, files)}: a sokol-shdc run's output by its whole input
 *     (the source with its includes and the prelude, the languages, the defines); the compiler's version is the cache's }
 */
export function createPacker(deps) {
  const preludes = Object.fromEntries(['vert', 'frag', 'comp'].map(s => [s, deps.prelude[s].replace('// @stvis_common', deps.prelude.common)]));

  // One sokol-shdc instance for every shader (a fresh one per call costs ~70 MB until GC); dropped after a crash.
  let shdc = null, seq = 0;
  const shdcLog = { out: '', err: '' };
  async function runShdcSingle({ name, src, args }) {
    if (!shdc) {
      const { shdcFactory, shdcModule } = deps;
      shdc = await shdcFactory({
        instantiateWasm: (imports, ok) => { WebAssembly.instantiate(shdcModule, imports).then(i => ok(i, shdcModule)); return {}; },
        print: s => { shdcLog.out += s + '\n'; },
        printErr: s => { shdcLog.err += s + '\n'; },
      });
    }
    shdcLog.out = shdcLog.err = '';
    const dir = `/w${seq++}`;
    shdc.FS.mkdir(dir);
    shdc.FS.writeFile(`${dir}/${name}.glsl`, src);
    let code;
    // emscripten's exit() under Node also sets process.exitCode: a failed shader must not fail the CLI process.
    const proc = globalThis.process, exitCode = proc?.exitCode;
    try {
      code = shdc.callMain(['-i', `${dir}/${name}.glsl`, '-o', `${dir}/${name}`, ...args]);
    } catch (e) {
      code = e?.status ?? 1;
      shdc = null;
    } finally {
      if (proc) proc.exitCode = exitCode;
    }
    const out = {};
    if (shdc) {
      for (const f of shdc.FS.readdir(dir)) {
        if (f === '.' || f === '..') continue;
        if (f.startsWith(`${name}_prog_`)) {
          out[f] = shdc.FS.readFile(`${dir}/${f}`, f.includes('_spirv_vk_') ? {} : { encoding: 'utf8' });
        }
        shdc.FS.unlink(`${dir}/${f}`);
      }
      shdc.FS.rmdir(dir);
    }
    if (code !== 0) return { ok: false, log: (shdcLog.err + shdcLog.out).replaceAll(`${dir}/`, '') };
    return { ok: true, files: out };
  }

  async function runJobs(jobs) {
    if (deps.runShdcBatch) return deps.runShdcBatch(jobs);
    const out = [];
    for (const j of jobs) out.push(await runShdcSingle(j));
    return out;
  }

  // "<path>:<line>:<col>: error: msg" in the combined file → the user's file and line.
  function shaderDiagnostics(log, map, fallbackFile) {
    const diags = [];
    for (const m of log.matchAll(/^(.*?):(\d+):(\d+)?:?\s*(error|warning):\s*(.*)$/gm)) {
      const at = map[+m[2] - 1];
      const d = { severity: m[4], code: 'E_SHADER_COMPILE', message: m[5].trim() };
      if (at) {
        diags.push({ file: at[0], line: at[1], col: m[3] ? +m[3] : 0, ...d });
        continue;
      }
      // Tint (the WGSL translation) repeats "error:" and points at no line of the source
      const wgsl = /^error:\s*/.test(d.message);
      d.message = d.message.replace(/^error:\s*/, '');
      const why = wgsl ? 'in the WGSL (WebGPU) translation, which is stricter than GLSL'
        : /don't match inputs of fs/.test(d.message) ? "a fragment shader's `in` list must be its vertex shader's `out` list, in the same order (the default vertex shader writes `out vec2 v_uv`: declare `in vec2 v_uv;`)"
          : 'in the stvis prelude: a name of yours clashes with a prelude name such as u_time or frag_color?';
      diags.push({ file: fallbackFile, line: 0, col: 0, ...d, message: `${d.message} (${why})` });
    }
    if (!diags.some(d => d.severity === 'error')) {
      diags.push({ file: fallbackFile, line: 0, col: 0, severity: 'error', code: 'E_SHADER_COMPILE', message: log.trim().split('\n').slice(-3).join(' ') || 'sokol-shdc failed' });
    }
    return diags;
  }

  async function compileBatch(specs, files) {
    const items = specs.map(({ name, userPieces, langs, defines = [] }) => {
      const pieces = withWgslSafeNames(userPieces);
      const { src, map } = assemble(pieces);
      const args = ['-l', langs.map(l => l[0]).join(':'), '-f', 'bare', ...(defines.length ? [`--defines=${defines.join(':')}`] : [])];
      const key = deps.shaderCache && JSON.stringify([name, src, args]);
      const kept = key && deps.shaderCache.get(key);
      return { name, pieces, src, map, args, key, res: kept ? { ok: true, files: kept } : null, cached: !!kept };
    });
    const misses = items.filter(it => !it.res);
    const attempt = async (misses) => {
      // Longest jobs first (multi-target render langs & larger shaders) so the worker pool finishes evenly.
      const order = misses.map((it, i) => ({ it, i, w: it.src.length * (it.args[1].includes(':') ? 1.5 : 1) }))
        .sort((a, b) => b.w - a.w);
      const ran = await runJobs(order.map(({ it: { name, src, args } }) => ({ name, src, args })));
      order.forEach(({ it }, i) => { it.res = ran[i]; });
      const retries = misses.filter(it => !it.res.ok && /no matching overload for 'operator (>>|<<) /.test(it.res.log));
      if (retries.length) {
        const retryAssembled = retries.map(it => assemble(withUnsignedShifts(it.pieces)));
        const retried = await runJobs(retries.map((it, i) => ({ name: it.name, src: retryAssembled[i].src, args: it.args })));
        retries.forEach((it, i) => {
          if (retried[i].ok) {
            it.res = retried[i];
            it.map = retryAssembled[i].map;
          }
        });
      }
    };
    if (misses.length) {
      await attempt(misses);
      // SPIRV-Cross refuses some code for HLSL alone (gl_NumWorkGroups): the preset packs without it
      const without = misses.filter(it => !it.res.ok && it.args[1].endsWith(':hlsl5'));
      for (const it of without) it.args = ['-l', it.args[1].replace(':hlsl5', ''), ...it.args.slice(2)];
      if (without.length) await attempt(without);
      for (const it of misses) if (it.res.ok && it.key) deps.shaderCache.set(it.key, it.res.files);
    }
    for (const it of items) {
      if (it.res.ok) continue;
      const userFiles = [...new Set(it.map.filter(Boolean).map(([f]) => f))];
      const own = it.pieces.filter(p => typeof p !== 'string');
      const diags = shaderDiagnostics(it.res.log, it.map, own[own.length - 1].map[0][0]);
      for (const f of userFiles) diags.push(...shaderHints(f, text(files[f])));
      throw new PackError('E_SHADER_COMPILE', `sokol-shdc failed for '${it.name}':\n${it.res.log}`, diags);
    }
    return items.map(it => it.res.files);
  }

  function renderPieces(vsFile, fsFile, files) {
    const vs = vsFile ? expandIncludes(vsFile, files) : { lines: DEFAULT_FULLSCREEN_VS.split('\n'), map: [] };
    return ['@vs vs', preludes.vert, vs, '@end', '', '@fs fs', preludes.frag, expandIncludes(fsFile, files), '@end', '',
      '@program prog vs fs', ''];
  }

  /** The C and header files of a preset folder that clang reads. */
  const cFiles = files => Object.keys(files).filter(p => /\.(c|h)$/i.test(p) && isSourcePath(p) && !p.startsWith('include/')).sort();

  /** The update.wasm of a bundle whose src/ holds the same C source, on its word as the players take it; null: another, or none. */
  function readyWasm(files, bundle) {
    let entries;
    try {
      entries = unzipSync(bundle, { filter: f => /^update\.wasm$|^src\/.*\.(c|h)$/i.test(f.name) && f.originalSize < 4e6 });
    } catch { return null; } // not a zip
    const src = Object.fromEntries(Object.entries(entries).filter(([p]) => p.startsWith('src/')).map(([p, b]) => [p.slice(4), b]));
    const text = f => JSON.stringify(cFiles(f).map(p => [p, dec.decode(bytes(f[p]))]));
    return entries['update.wasm'] && text(src) === text(files) ? entries['update.wasm'] : null;
  }

  async function compileWasm(files) {
    const runClang = await deps.loadClang();
    let stderr = '';
    const fsTree = tree(files, cFiles(files));
    fsTree.include = { 'stvis_abi.h': bytes(deps.abiHeader) };
    let out = null;
    try {
      out = await runClang(['clang', '--target=wasm32', '-O3', '-nostdlib', '-Iinclude', '-Wl,--no-entry',
        '-Wl,--export=stvis_get_context_ptr', '-Wl,--export=stvis_init', '-Wl,--export=stvis_update',
        '-fno-color-diagnostics', '-o', 'update.wasm', 'update.c'], fsTree,
      { stderr: b => { if (b) stderr += dec.decode(b); }, stdout: null, fetchProgress: () => {} });
    } catch (e) {
      out = null;
      if (!stderr) stderr = String(e?.message ?? e);
    }
    const diags = [...stderr.matchAll(/^([^\s:][^:\n]*):(\d+):(\d+): (fatal error|error|warning): (.*)$/gm)]
      .map(m => ({ file: m[1], line: +m[2], col: +m[3], severity: m[4] === 'warning' ? 'warning' : 'error', code: 'E_WASM_ABI', message: m[5] }));
    const wasm = out?.['update.wasm'];
    if (!wasm) {
      if (!diags.some(d => d.severity === 'error')) {
        const msg = stderr.trim().split('\n').filter(Boolean).slice(-2).join(' ') || 'clang failed';
        diags.push({ file: 'update.c', line: 0, col: 0, severity: 'error', code: 'E_WASM_ABI', message: msg });
      }
      throw new PackError('E_WASM_ABI', `wasm32 compile failed:\n${stderr}`, diags);
    }
    return { wasm, warnings: diags };
  }

  /**
   * Packs a preset folder: files = {relative path: string | Uint8Array} (manifest.json, update.c, shaders/...,
   * assets/...; other files are fine). extra = more root entries (e.g. preview.webp),
   * ready = a .stvis whose update.wasm serves while its C source is this one's. Throws PackError.
   * Returns {zip, stage, warnings, timings}.
   */
  async function pack(files, { extra = {}, ready = null } = {}) {
    const timings = {};
    const parsed = parseManifest(files['manifest.json']);
    let manifest;
    try {
      manifest = validateManifest(parsed, files);
    } catch (e) {
      // a pasted manifest of the wrong shape (passes: [1], assets: {}) fails as a schema error, not a crash
      if (e instanceof TypeError) fail('E_MANIFEST_SCHEMA', `manifest.json has a field of the wrong type: ${e.message}`);
      throw e;
    }
    let stage = { 'manifest.json': bytes(files['manifest.json']) };
    for (const a of manifest.assets ?? []) stage[a.path] = bytes(files[a.path]);
    const warnings = [];

    let t0 = performance.now();
    if (manifest.wasm) {
      const wpath = manifest.wasm.path ?? 'update.wasm';
      if ('update.c' in files) {
        const built = ready && readyWasm(files, ready);
        const r = built ? { wasm: built, warnings: [] } : await compileWasm(files);
        stage[wpath] = r.wasm;
        warnings.push(...r.warnings);
      } else if (wpath in files) {
        stage[wpath] = bytes(files[wpath]);
      } else {
        fail('E_WASM_ABI', `Manifest declares wasm '${wpath}' but neither update.c nor prebuilt wasm exists`);
      }
    }
    const wasmOut = manifest.wasm && stage[manifest.wasm.path ?? 'update.wasm'];
    if (wasmOut && usesSimd(wasmOut)) {
      const after = /STVIS_WASM_SIMD_AFTER\s+"([0-9.]+)"/.exec(dec.decode(bytes(deps.abiHeader)))[1];
      warnings.push({ file: manifest.wasm.path ?? 'update.wasm', line: 0, col: 0, severity: 'warning', code: 'W_WASM_SIMD',
        message: `uses SIMD: Stellio ${after} and older refuse this preset` });
    }
    if (wasmOut && deps.slowestCallMs) {
      const ms = await deps.slowestCallMs(wasmOut, manifest.wasm.max_instances ?? 0);
      if (ms > SLOW_CALL_MS) {
        warnings.push({ file: manifest.wasm.path ?? 'update.wasm', line: 0, col: 0, severity: 'warning', code: 'W_WASM_SLOW',
          message: `${ms === Infinity ? 'its calls do not end in 5 s' : `a call takes ${ms.toFixed(1)} ms compiled, here`}; the app interprets it, up to 90 times slower ` +
            'on a phone, and stops a preset whose call takes over 25 ms: move the heavy maths into a shader' });
      }
    }
    timings.wasmMs = performance.now() - t0;

    t0 = performance.now();
    const passes = manifest.passes;
    const renderSpecs = [], computeSpecs = [], batch = [];
    for (const shd of [...new Set(passes.filter(p => !('compute' in p)).map(p => p.shader))].sort()) {
      let fsFile = `shaders/${shd}.frag.glsl`;
      if (!(fsFile in files)) {
        fsFile = `shaders/${shd}.glsl`;
        if (!(fsFile in files)) fail('E_SHADER_COMPILE', `Missing fragment shader shaders/${shd}.frag.glsl`, `shaders/${shd}.frag.glsl`);
      }
      const vsFile = `shaders/${shd}.vert.glsl` in files ? `shaders/${shd}.vert.glsl` : null;
      const pieces = renderPieces(vsFile, fsFile, files);
      const idx = batch.length;
      batch.push({ name: shd, userPieces: pieces, langs: RENDER_LANGS },
        { name: shd, userPieces: pieces, langs: SPIRV_LANGS, defines: SPIRV_DEFINES });
      renderSpecs.push({ shd, fsFile, idx });
    }
    for (const shd of [...new Set(passes.filter(p => 'compute' in p).map(p => p.compute))].sort()) {
      const csFile = `shaders/${shd}.comp.glsl`;
      if (!(csFile in files)) fail('E_SHADER_COMPILE', `Missing compute shader ${csFile}`, csFile);
      const pieces = ['@cs cs', preludes.comp, expandIncludes(csFile, files), '@end', '', '@program prog cs', ''];
      const idx = batch.length;
      batch.push({ name: shd, userPieces: pieces, langs: COMPUTE_LANGS },
        { name: shd, userPieces: pieces, langs: SPIRV_LANGS, defines: SPIRV_DEFINES });
      computeSpecs.push({ shd, csFile, idx });
    }
    const compiled = await compileBatch(batch, files);
    for (const { shd, fsFile, idx } of renderSpecs) {
      const out = { ...compiled[idx], ...compiled[idx + 1] };
      for (const [lang, ext] of [...RENDER_LANGS, ...SPIRV_LANGS]) {
        for (const [stg, outStg] of [['vertex', 'vert'], ['fragment', 'frag']]) {
          let code = out[`${shd}_prog_${lang}_${stg}${SHDC_SUFFIX[lang]}`];
          if (lang === 'hlsl5' && code === undefined) {
            if (stg === 'vertex') warnings.push(noHlsl(shd, fsFile));
            continue;
          }
          if (lang === 'metal_macos') code = normalizeMslSlots(code, stg === 'vertex' ? VS_TEX_SLOTS : CANONICAL_TEX_SLOTS);
          if (lang === 'hlsl5') code = normalizeHlslSlots(code, stg === 'vertex' ? VS_TEX_SLOTS : CANONICAL_TEX_SLOTS);
          if (code === undefined) fail('E_SHADER_COMPILE', `sokol-shdc wrote no ${lang} ${stg} shader for ${shd}`, fsFile);
          stage[`shaders/${shd}.${ext}.${outStg}`] = typeof code === 'string' ? enc.encode(code) : code;
        }
      }
    }
    for (const { shd, csFile, idx } of computeSpecs) {
      const out = { ...compiled[idx], ...compiled[idx + 1] };
      for (const [lang, ext] of [...COMPUTE_LANGS, ...SPIRV_LANGS]) {
        let code = out[`${shd}_prog_${lang}_compute${SHDC_SUFFIX[lang]}`];
        if (lang === 'hlsl5' && code === undefined) {
          warnings.push(noHlsl(shd, csFile));
          continue;
        }
        if (lang === 'metal_macos') code = normalizeMslSlots(code, CANONICAL_TEX_SLOTS);
        if (lang === 'hlsl5') code = normalizeHlslSlots(code, CANONICAL_TEX_SLOTS);
        if (code === undefined) fail('E_SHADER_COMPILE', `sokol-shdc wrote no ${lang} compute shader for ${shd}`, csFile);
        stage[`shaders/${shd}.${ext}.comp`] = typeof code === 'string' ? enc.encode(code) : code;
      }
    }
    timings.shadersMs = performance.now() - t0;

    /* an asset shipped as is (assets/dune.jpg) is not copied again: it would count twice toward the share limit;
     * The Studio's Edit takes it from the bundle's root. src/manifest.json always ships: Edit and `unzip 'src/*'` start from it */
    const assets = new Set((manifest.assets ?? []).map(a => a.path));
    for (const p of Object.keys(files).filter(isSourcePath)) {
      if (!assets.has(p)) stage[`src/${p}`] = bytes(files[p]);
    }
    // the author's own thumbnail; without one, --verify draws it (a preset of words: over the test lyrics' grey blocks)
    if (files['preview.webp']) stage['preview.webp'] = bytes(files['preview.webp']);
    Object.assign(stage, extra);

    t0 = performance.now();
    let zip = zipStage(stage);
    if (!shareable(zip, stage)) {
      // HLSL alone never takes a preset past what the site accepts
      const bare = Object.fromEntries(Object.entries(stage).filter(([p]) => !/^shaders\/.*\.hlsl\./.test(p)));
      const bareZip = zipStage(bare);
      if (shareable(bareZip, bare)) {
        [zip, stage] = [bareZip, bare];
        warnings.push({ file: '', line: 0, col: 0, severity: 'warning', code: 'W_NO_HLSL',
          message: 'the preset does not draw on Windows: with DirectX shaders it is too big to share' });
      }
    }
    timings.zipMs = performance.now() - t0;
    if (zip.length > SHARE_MAX_BYTES) {
      warnings.push({ file: '', line: 0, col: 0, severity: 'warning', code: 'W_PACK_SIZE',
        message: `${(zip.length / 1048576).toFixed(1)} MB: over the 2 MB a shared pack allows per preset (smaller assets?)` });
    }
    return { zip, stage, manifest, warnings, timings };
  }

  return { pack };
}
