// The Browser Studio's own engine (WebGPU) inside Node, over the `webgpu` package (Dawn): no browser, no phone.
import crypto from 'node:crypto';
import fs from 'node:fs';
import { createRequire } from 'node:module';
import os from 'node:os';
import path from 'node:path';
import { unzipSync } from './fflate.mjs';
import { canvasMaker } from './node.mjs';
import { download, step } from './progress.mjs';

export const STUDIO = process.env.STVIS_STUDIO ?? 'https://stellio.ru/visualizer/studio/';
export const RATE = 48000, AHEAD = 0.15 * RATE, WINDOW = 2048 + 1024 + AHEAD;
export let FPS = 60; // frames a second; a draft (preview --fast) draws 30
export const setFps = fps => { FPS = fps; };
const STATE_FLOATS = 64; // more than StvisFrameState has: a field the engine adds reads 0 until this file sets it

export const CACHE = path.join(os.homedir(), '.cache', 'stvis-pack');

/** Writes a file under another name first: a run beside this one never reads half of it. */
export function writeWhole(file, data) {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(`${file}.${process.pid}`, data);
  fs.renameSync(`${file}.${process.pid}`, file);
}

/** The Studio's live engine, asked for again after an hour; offline, the last one. */
async function engineDir(dir) {
  if (dir) return dir;
  const latest = path.join(CACHE, 'engine2', 'latest'), mtime = fs.statSync(latest, { throwIfNoEntry: false })?.mtimeMs ?? 0;
  if (Date.now() - mtime > 3600e3) {
    const end = step(`downloading the Studio's engine from ${STUDIO}`);
    try {
      const text = b => b[0] !== 0x3c; // '<': a web page
      const files = { 'stvis_web.js': text, 'stvis_web.wasm': b => b.readUInt32LE(0) === 0x6d736100, 'palette.js': text, 'text.js': text };
      const extra = `or set STVIS_STUDIO to another copy of the Studio, or pass --engine <folder> holding ${Object.keys(files).join(', ')}`;
      const got = await Promise.all(Object.entries(files).map(async ([f, good]) =>
        [f, await download(STUDIO + f, good, { what: `the Studio's engine (${f})`, extra })]));
      const id = crypto.createHash('sha256').update(Buffer.concat(got.map(([, b]) => b))).digest('hex').slice(0, 12);
      for (const [f, b] of got) writeWhole(path.join(CACHE, 'engine2', id, f), b);
      writeWhole(latest, id);
    } catch (e) {
      if (!mtime) throw e;
      console.error(`warning: the Studio's engine did not update, so this run uses the one from ${new Date(mtime).toISOString().slice(0, 10)}: ${e.message}`);
    } finally {
      end();
    }
  }
  return path.join(CACHE, 'engine2', fs.readFileSync(latest, 'utf8'));
}

/** A canvas as far as the engine's surface needs one: its current texture can be read back. */
function fakeCanvas(width, height) {
  const canvas = { width, height };
  let device, format, texture;
  const context = {
    canvas,
    configure(c) { device = c.device; format = c.format; texture?.destroy(); texture = null; },
    unconfigure() { texture?.destroy(); texture = null; },
    getCurrentTexture() {
      texture ??= device.createTexture({ size: [canvas.width, canvas.height], format,
        usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.COPY_SRC | GPUTextureUsage.TEXTURE_BINDING });
      return texture;
    },
  };
  canvas.getContext = () => context;
  return canvas;
}

// What the preset's frame is timed against: 12 bent texture reads a pixel
const GAUGE = `
@group(0) @binding(0) var t: texture_2d<f32>;
@group(0) @binding(1) var s: sampler;
@vertex fn v(@builtin(vertex_index) i: u32) -> @builtin(position) vec4f {
  return vec4f(vec2f(f32(i & 1u), f32(i >> 1u)) * 4.0 - 1.0, 0.0, 1.0);
}
@fragment fn f(@builtin(position) p: vec4f) -> @location(0) vec4f {
  var u = p.xy / 2340.0;
  var c = vec3f(0.0);
  for (var i = 0; i < 12; i++) {
    u += 0.1 * vec2f(sin(u.y * 3.1 + c.x), cos(u.x * 2.7 + c.y)) * exp(-dot(u, u));
    c += textureSampleLevel(t, s, u, 0.0).rgb * 0.1;
  }
  return vec4f(c, 1.0);
}`;
const GAUGE_MS = 22; // the gauge's frame on a mid phone (Adreno 618), 1080 x 2340, fitted to presets measured there: right within 2 times

/**
 * The passes (indices) a frame nobody looks at may leave out: nothing the next frame reads (a feedback target, a
 * buffer) comes from them. A compute pass always runs.
 */
export function idlePasses({ passes, targets = {} }) {
  const needed = new Set(Object.keys(targets).filter(t => targets[t].feedback)), idle = new Set();
  for (let i = passes.length - 1; i >= 0; i--) {
    const p = passes[i];
    if (!('compute' in p) && !needed.has(p.target)) idle.add(i);
    else for (const r of p.reads ?? []) if (!r.endsWith(':prev')) needed.add(r);
  }
  return idle;
}

const NOTHING = new Proxy({}, { get: () => () => {} }); // a pass encoder that draws nothing
const NOOP_ENC = {
  beginRenderPass: () => NOTHING, beginComputePass: () => NOTHING,
  copyBufferToBuffer() {}, copyBufferToTexture() {}, copyTextureToBuffer() {}, copyTextureToTexture() {},
  clearBuffer() {}, resolveQuerySet() {}, finish: () => ({}),
};

// GPU strided downsample (matches CPU small(e, px, step) bit-for-bit, packed u32 RGBA).
const SMALL_WGSL = `
struct Params { w: u32, h: u32, sw: u32, sh: u32, step: u32, offset: u32, _0: u32, _1: u32 }
@group(0) @binding(0) var src: texture_2d<f32>;
@group(0) @binding(1) var<storage, read_write> out: array<u32>;
@group(0) @binding(2) var<uniform> p: Params;
@compute @workgroup_size(8, 8)
fn main(@builtin(global_invocation_id) gid: vec3u) {
  if (gid.x >= p.sw || gid.y >= p.sh) { return; }
  let c = textureLoad(src, vec2i(i32(gid.x * p.step), i32(gid.y * p.step)), 0);
  let r = u32(round(c.r * 255.0));
  let g = u32(round(c.g * 255.0));
  let b = u32(round(c.b * 255.0));
  out[p.offset + gid.y * p.sw + gid.x] = r | (g << 8u) | (b << 16u) | 0xff000000u;
}`;

// GPU box-average downsample (matches CPU thumb/blocks bit-for-bit; mode 0=store, 1=max trail, 2=min trail).
const BOX_WGSL = `
struct Params { w: u32, h: u32, tw: u32, th: u32, offset: u32, mode: u32, _0: u32, _1: u32 }
@group(0) @binding(0) var src: texture_2d<f32>;
@group(0) @binding(1) var<storage, read_write> out: array<u32>;
@group(0) @binding(2) var<uniform> p: Params;
@compute @workgroup_size(8, 8)
fn main(@builtin(global_invocation_id) gid: vec3u) {
  if (gid.x >= p.tw || gid.y >= p.th) { return; }
  let x0 = (gid.x * p.w) / p.tw;
  let x1 = max(x0 + 1u, ((gid.x + 1u) * p.w) / p.tw);
  let y0 = (gid.y * p.h) / p.th;
  let y1 = max(y0 + 1u, ((gid.y + 1u) * p.h) / p.th);
  var r = 0u; var g = 0u; var b = 0u;
  for (var j = y0; j < y1; j++) {
    for (var i = x0; i < x1; i++) {
      let c = textureLoad(src, vec2i(i32(i), i32(j)), 0);
      r += u32(round(c.r * 255.0));
      g += u32(round(c.g * 255.0));
      b += u32(round(c.b * 255.0));
    }
  }
  let n = (y1 - y0) * (x1 - x0);
  var pr = r / n; var pg = g / n; var pb = b / n;
  let idx = p.offset + gid.y * p.tw + gid.x;
  if (p.mode == 1u) {
    let prev = out[idx];
    pr = max(pr, prev & 255u);
    pg = max(pg, (prev >> 8u) & 255u);
    pb = max(pb, (prev >> 16u) & 255u);
  } else if (p.mode == 2u) {
    let prev = out[idx];
    pr = min(pr, prev & 255u);
    pg = min(pg, (prev >> 8u) & 255u);
    pb = min(pb, (prev >> 16u) & 255u);
  }
  out[idx] = pr | (pg << 8u) | (pb << 16u) | 0xff000000u;
}`;

/** One engine drawing one preset: load, cover, draw a frame of a scene, read it back as RGBA. */
export class Engine {
  static async open(stvis, { width, height, engine, tier = 0, zip = null, manifest = null }) {
    const dir = await engineDir(engine);
    let end = step('starting WebGPU', { limit: 60e3, why: 'the GPU does not answer: another program may hold it; retry, or run where a GPU (or a software Vulkan) is' });
    let webgpu;
    try { webgpu = await import('webgpu'); } catch (e) { throw new Error(`the \`webgpu\` package does not load (npm install webgpu): ${e.message}`); }
    Object.assign(globalThis, webgpu.globals);
    const gpu = globalThis.__dawn = webgpu.create(['disable-dawn-features=timestamp_quantization']); // Dawn crashes once it is collected
    const adapter = await gpu.requestAdapter();
    if (!adapter) throw new Error('no GPU for WebGPU (Linux without one: install a software Vulkan, e.g. mesa-vulkan-drivers)');
    const e = new Engine();
    e.gpuName = adapter.info?.description || adapter.info?.device || adapter.info?.vendor || 'GPU';
    e.clocked = adapter.features.has('timestamp-query');
    e.device = await adapter.requestDevice({ requiredFeatures: e.clocked ? ['timestamp-query'] : [] });
    e.gpuErrors = new Set();
    e.device.addEventListener('uncapturederror', ev => { ev.preventDefault(); e.gpuErrors.add(ev.error.message); });
    e.beat = new Int32Array(new SharedArrayBuffer(4)); // frames drawn, for the step that renders
    end();
    end = step(`starting the Studio's engine on ${e.gpuName}`, { limit: 60e3, why: engine ? `is ${dir} the Studio's engine?` : `delete ${dir} and retry` });
    e.canvas = fakeCanvas(width, height);
    globalThis.document ??= { querySelector: () => e.canvas };
    const scope = {};
    for (const f of ['palette.js', 'text.js']) new Function('globalThis', fs.readFileSync(path.join(dir, f), 'utf8'))(scope);
    e.Palette = scope.StvisPalette;
    e.Text = scope.StvisText;
    const factory = createRequire(import.meta.url)(path.join(dir, 'stvis_web.js'));
    e.M = await factory({ preinitializedWebGPUDevice: e.device, printErr: () => {} });
    e.check(e.M.ccall('stvis_web_init', 'number', ['string', 'number', 'number', 'number', 'number'], ['#canvas', width, height, 2, 0]));
    e.M._stvis_web_set_quality_tier(tier);
    e.zip = zip ?? fs.readFileSync(stvis);
    const man = manifest ?? JSON.parse(new TextDecoder().decode(unzipSync(new Uint8Array(e.zip), { filter: f => f.name === 'manifest.json' })['manifest.json']));
    e.idle = idlePasses(man);
    e.zipAt = e.upload(e.zip);
    e.pcm = e.M._malloc(WINDOW * 4);
    e.pcmZeroed = false;
    e.state = e.M._malloc(STATE_FLOATS * 4);
    e.M.HEAPF32.fill(0, e.state >> 2, (e.state >> 2) + STATE_FLOATS);
    e.size(width, height);
    end();
    return e;
  }

  check(rc) {
    if (!rc) return;
    const { M } = this;
    throw Object.assign(new Error(M.UTF8ToString(M._stvis_web_last_error_msg())), { code: M.UTF8ToString(M._stvis_web_last_error_str()) });
  }

  upload(bytes) {
    const p = this.M._malloc(bytes.length);
    this.M.HEAPU8.set(bytes, p);
    return p;
  }

  size(w, h) {
    if (this.w) this.check(this.M._stvis_web_resize(w, h, 2));
    this.w = w;
    this.h = h;
    this.pitch = Math.ceil(w * 4 / 256) * 256;
    this.read?.destroy();
    this.read = this.device.createBuffer({ size: this.pitch * h, usage: GPUBufferUsage.COPY_DST | GPUBufferUsage.MAP_READ });
  }

  /**
   * What a frame costs: { ms: very roughly on a phone, passes: each pass's share, in the manifest's order }, from the
   * GPU's own clock, so other work here hardly shows. Null where the GPU has no clock or is none. The last moment plays on.
   */
  async cost() {
    const { M, device } = this, [w, h] = [1080, 2340], ROUNDS = 12, MAX_PASS = 40;
    if (!this.clocked) return null;
    this.size(w, h);
    const texture = (tw, th) => device.createTexture({ size: [tw, th], format: 'rgba8unorm', usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.TEXTURE_BINDING });
    const module = device.createShaderModule({ code: GAUGE });
    const pipe = device.createRenderPipeline({ layout: 'auto', vertex: { module }, fragment: { module, targets: [{ format: 'rgba8unorm' }] } });
    const view = texture(w, h).createView(), bind = device.createBindGroup({ layout: pipe.getBindGroupLayout(0), entries: [
      { binding: 0, resource: texture(256, 256).createView() },
      { binding: 1, resource: device.createSampler({ magFilter: 'linear', addressModeU: 'repeat', addressModeV: 'repeat' }) }] });
    const gauge = () => {
      const enc = device.createCommandEncoder(), p = enc.beginRenderPass({ colorAttachments: [{ view, loadOp: 'clear', storeOp: 'store' }] });
      p.setPipeline(pipe);
      p.setBindGroup(0, bind);
      p.draw(3);
      p.end();
      device.queue.submit([enc.finish()]);
    };
    const preset = () => {
      M.HEAPF32[this.state >> 2] += 1 / FPS;
      M._stvis_web_set_frame_state(this.state, STATE_FLOATS);
      this.check(M._stvis_web_render_frame());
    };
    for (let i = 0; i < 4; i++) preset(); // after a new size the engine may leave a frame out
    await device.queue.onSubmittedWorkDone();
    // Isolate each gauge/preset draw with onSubmittedWorkDone (prevents Metal overlapping pass 0 with the prior draw)
    // while batching all timestamp queries into ONE QuerySet and ONE mapAsync readback.
    const maxQueries = Math.min(4096, ROUNDS * (1 + MAX_PASS) * 2);
    const set = device.createQuerySet({ type: 'timestamp', count: maxQueries });
    const out = device.createBuffer({ size: maxQueries * 8, usage: GPUBufferUsage.QUERY_RESOLVE | GPUBufferUsage.COPY_SRC });
    const read = device.createBuffer({ size: maxQueries * 8, usage: GPUBufferUsage.COPY_DST | GPUBufferUsage.MAP_READ });
    const make = device.createCommandEncoder.bind(device);
    let qCursor = 0;
    const records = [];
    const record = async draw => {
      const start = qCursor;
      let n = 0;
      device.createCommandEncoder = desc => {
        const enc = make(desc);
        for (const k of ['beginRenderPass', 'beginComputePass']) {
          const begin = enc[k].bind(enc);
          enc[k] = (pass = {}) => {
            if (n >= MAX_PASS || qCursor + 2 > maxQueries) return begin(pass);
            const b = qCursor;
            qCursor += 2;
            n++;
            return begin({ ...pass, timestampWrites: { querySet: set, beginningOfPassWriteIndex: b, endOfPassWriteIndex: b + 1 } });
          };
        }
        return enc;
      };
      this.beat[0]++;
      try { draw(); } finally { delete device.createCommandEncoder; }
      await device.queue.onSubmittedWorkDone();
      return { start, n };
    };
    for (let i = 0; i < ROUNDS; i++) records.push([await record(gauge), await record(preset)]);
    if (!qCursor) { set.destroy(); out.destroy(); read.destroy(); return null; }
    const enc = make();
    enc.resolveQuerySet(set, 0, qCursor, out, 0);
    enc.copyBufferToBuffer(out, 0, read, 0, qCursor * 8);
    device.queue.submit([enc.finish()]);
    await read.mapAsync(GPUMapMode.READ, 0, qCursor * 8);
    const raw = new BigUint64Array(read.getMappedRange(0, qCursor * 8).slice(0));
    read.unmap();
    set.destroy(); out.destroy(); read.destroy();
    const durations = ({ start, n }) => {
      let end = 0;
      const ms = new Array(n);
      for (let i = 0; i < n; i++) {
        const s = Number(raw[start + i * 2]), e = Number(raw[start + i * 2 + 1]);
        const from = Math.max(s, end);
        end = Math.max(end, e);
        ms[i] = Math.max(0, e - from) / 1e6;
      }
      return ms;
    };
    const rounds = records.map(([g, p]) => [durations(g)[0], durations(p)]);
    const least = list => [...list].sort((a, b) => a - b)[list.length >> 2], its = least(rounds.map(r => r[0]));
    // past the preset's own come the engine's: --reduce-motion's flash limiter
    const passes = rounds.at(-1)[1].slice(0, this.passes.length).map((_, i) => least(rounds.filter(r => i in r[1]).map(r => r[1][i])));
    return its > 12 || !its ? null : { ms: passes.reduce((a, b) => a + b, 0) / its * GAUGE_MS, passes, its };
  }

  /** The preset from its first frame, with its params ([index, value]). */
  load(params = []) {
    this.check(this.M._stvis_web_load_zip(this.zipAt, this.zip.length, 0));
    for (const [i, v] of params) this.M._stvis_web_set_param(i, v);
  }

  /** cover: { rgba, w, h } or null; the palette follows it as in the app, its ground the player's (light: a light screen). */
  cover(cover, light = false) {
    if (cover) {
      const p = this.upload(cover.rgba);
      this.M._stvis_web_set_cover(p, cover.w, cover.h);
      this.M._free(p);
    } else this.M._stvis_web_set_cover(0, 0, 0);
    this.palette = this.Palette.of(cover ? this.Palette.average(cover.rgba, cover.w, cover.h) : null, 'classic', 0).floats;
    if (light) this.palette = [...this.palette.slice(0, 8), 0.9047, 0.9047, 0.9387, 0]; // #F4F4F8, linear, as a light skin's
  }

  /** Uploads each array (null stays 0), calls f with their addresses, frees them. */
  lend(arrays, f) {
    const at = arrays.map(a => (a ? this.upload(new Uint8Array(a.buffer, a.byteOffset, a.byteLength)) : 0));
    f(...at);
    at.forEach(p => p && this.M._free(p));
  }

  /**
   * The track now playing: { title, artist, album, genre, number, count, albumTrack, year, length }; its song
   * (StvisText's, null: no lyrics) and its texts are drawn when the preset reads them.
   */
  track(track, song) {
    const { M, Text } = this, reads = M._stvis_web_reads();
    this.now = track;
    this.seed = Text.seed(track);
    this.lend([Text.names(track)], p => M._stvis_web_set_track_names(p, Text.names(track).length));
    if (reads & 2) {
      const t = Text.trackText(canvasMaker(), track);
      this.lend([t.coverage, t.boxes], (p, b) => M._stvis_web_set_track_text(p, t.width, t.height, b));
    }
    this.song = reads & 1 && song?.lines.length ? song : null;
    this.line = null;
    M._stvis_web_set_lyrics(0, 0, 0, 0, 0);
  }

  /** The line sung at track position pos and the next one, sent when they change. */
  sing(pos) {
    if (!this.song) return;
    const i = this.Text.lineAt(this.song, pos);
    if (i === this.line) return;
    this.line = i;
    const l = this.Text.lyrics(canvasMaker(), this.song, i);
    this.lend([l.sung, l.next, l.data], (a, b, d) => this.M._stvis_web_set_lyrics(a, b, l.width, l.height, d));
  }

  /** Renders a frame, leaving out the idle passes that clear what they draw (one that loads it keeps it for later). */
  renderIdle() {
    const { device } = this, make = device.createCommandEncoder.bind(device);
    let n = 0;
    device.createCommandEncoder = desc => {
      const enc = make(desc);
      for (const k of ['beginRenderPass', 'beginComputePass']) {
        const begin = enc[k].bind(enc);
        enc[k] = (pass = {}) => (this.idle.has(n++) && (pass.colorAttachments ?? []).every(a => !a || a.loadOp === 'clear') ? NOTHING : begin(pass));
      }
      return enc;
    };
    try { this.check(this.M._stvis_web_render_frame()); } finally { delete device.createCommandEncoder; }
  }

  /** Writes PCM window and frame state directly into WASM heap without per-frame JS array allocations. */
  pushFrameInput(s, track) {
    const { M } = this, heap = M.HEAPF32, pcmOff = this.pcm >> 2;
    if (track && s.playing) {
      const end = Math.round(s.t * RATE) + AHEAD, from = end - WINDOW;
      const srcStart = from > 0 ? from : 0, srcEnd = end < track.length ? (end > 0 ? end : 0) : track.length;
      const dstStart = from < 0 ? -from : 0, copyLen = srcEnd > srcStart ? srcEnd - srcStart : 0;
      if (dstStart > 0) heap.fill(0, pcmOff, pcmOff + Math.min(dstStart, WINDOW));
      if (copyLen > 0) heap.set(track.subarray(srcStart, srcEnd), pcmOff + dstStart);
      if (dstStart + copyLen < WINDOW) heap.fill(0, pcmOff + dstStart + copyLen, pcmOff + WINDOW);
      this.pcmZeroed = false;
    } else if (!this.pcmZeroed) {
      heap.fill(0, pcmOff, pcmOff + WINDOW);
      this.pcmZeroed = true;
    }
    this.sing(s.pos);
    const n = this.now, st = this.state >> 2, ev = s.events, pal = this.palette, cr = s.coverRect;
    heap[st] = s.t;
    heap[st + 1] = 1 / FPS;
    heap[st + 2] = s.pos;
    heap[st + 3] = n.length;
    heap[st + 4] = s.playing ? 1 : 0;
    heap[st + 5] = 1;
    heap[st + 6] = 0;
    heap[st + 7] = ev[0]; heap[st + 8] = ev[1]; heap[st + 9] = ev[2]; heap[st + 10] = ev[3];
    heap[st + 11] = 0; heap[st + 12] = 0; heap[st + 13] = 1; heap[st + 14] = 1;
    for (let i = 0; i < 12; i++) heap[st + 15 + i] = pal[i];
    heap[st + 27] = 2;
    if (cr) { heap[st + 28] = cr[0]; heap[st + 29] = cr[1]; heap[st + 30] = cr[2]; heap[st + 31] = cr[3]; }
    else { heap[st + 28] = 0; heap[st + 29] = 0; heap[st + 30] = 1; heap[st + 31] = 1; }
    heap[st + 32] = s.reduceMotion ? 1 : 0;
    heap[st + 33] = s.overlay ? 1 : 0;
    heap[st + 34] = 0;
    heap[st + 35] = n.number;
    heap[st + 36] = n.count;
    heap[st + 37] = n.albumTrack;
    heap[st + 38] = n.year;
    heap[st + 39] = this.seed;
    M._stvis_web_set_frame_state(this.state, STATE_FLOATS);
    M._stvis_web_push_pcm(this.pcm, WINDOW, 1, RATE, AHEAD, 1 / FPS, 1);
  }

  /** Advances the engine's CPU/WASM audio analyzer and frame state without submitting any GPU work. */
  drawNoop(s, track) {
    const { device } = this;
    this.pushFrameInput(s, track);
    this.beat[0]++;
    device.createCommandEncoder = () => NOOP_ENC;
    device.queue.submit = () => {};
    try { this.check(this.M._stvis_web_render_frame()); } finally {
      delete device.createCommandEncoder;
      delete device.queue.submit;
    }
  }

  /** Renders one frame on the GPU without readback; optional `cmdsOut` collects command buffers to fuse with capture submits. */
  renderOnly(s, track, idle = false, cmdsOut = null) {
    this.pushFrameInput(s, track);
    this.beat[0]++;
    if (idle) this.renderIdle();
    else if (cmdsOut) {
      const q = this.device.queue;
      q.submit = list => { for (const c of list) cmdsOut.push(c); };
      try { this.check(this.M._stvis_web_render_frame()); } finally { delete q.submit; }
    } else this.check(this.M._stvis_web_render_frame());
    if (this.gpuErrors.size) throw Object.assign(new Error(`WebGPU: ${[...this.gpuErrors].join('; ')}`), { code: 'E_SHADER_COMPILE' });
  }

  /** Lazily builds GPU compute pipelines for strided small-frame and box-averaged thumbnail capture. */
  ensureCapturePipelines() {
    if (this._cap) return this._cap;
    const { device } = this;
    const layout = device.createBindGroupLayout({
      entries: [
        { binding: 0, visibility: GPUShaderStage.COMPUTE, texture: { sampleType: 'unfilterable-float' } },
        { binding: 1, visibility: GPUShaderStage.COMPUTE, buffer: { type: 'storage' } },
        { binding: 2, visibility: GPUShaderStage.COMPUTE, buffer: { type: 'uniform', hasDynamicOffset: true } },
      ],
    });
    const pipeLayout = device.createPipelineLayout({ bindGroupLayouts: [layout] });
    const smallPipe = device.createComputePipeline({ layout: pipeLayout, compute: { module: device.createShaderModule({ code: SMALL_WGSL }), entryPoint: 'main' } });
    const boxPipe = device.createComputePipeline({ layout: pipeLayout, compute: { module: device.createShaderModule({ code: BOX_WGSL }), entryPoint: 'main' } });
    return (this._cap = { layout, smallPipe, boxPipe });
  }

  /**
   * Double-buffered GPU strided-downsample stream: captures `batchSize` frames into a GPU buffer, then copies and maps
   * asynchronously while the GPU renders the next batch into the other buffer (zero per-frame stalls).
   */
  createSmallStream(step, batchSize = 32) {
    const { device, w, h } = this, { layout, smallPipe } = this.ensureCapturePipelines();
    const sw = Math.ceil(w / step), sh = Math.ceil(h / step), pxCount = sw * sh, frameBytes = pxCount * 4;
    const bufBytes = frameBytes * batchSize;
    const tex = this.canvas.getContext().getCurrentTexture(), texView = tex.createView();
    const ubo = device.createBuffer({ size: batchSize * 256, usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST });
    const udata = new Uint32Array(batchSize * 64);
    for (let i = 0; i < batchSize; i++) {
      const o = i * 64;
      udata[o] = w; udata[o + 1] = h; udata[o + 2] = sw; udata[o + 3] = sh; udata[o + 4] = step; udata[o + 5] = i * pxCount;
    }
    device.queue.writeBuffer(ubo, 0, udata);
    const slots = [0, 1].map(() => {
      const gpu = device.createBuffer({ size: bufBytes, usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_SRC });
      const read = device.createBuffer({ size: bufBytes, usage: GPUBufferUsage.COPY_DST | GPUBufferUsage.MAP_READ });
      const bg = device.createBindGroup({ layout, entries: [
        { binding: 0, resource: texView },
        { binding: 1, resource: { buffer: gpu } },
        { binding: 2, resource: { buffer: ubo, size: 32 } },
      ] });
      return { gpu, read, bg };
    });
    const gx = Math.ceil(sw / 8), gy = Math.ceil(sh / 8);
    let cur = 0, inSlot = 0, pending = null;
    const drain = async onBatch => {
      if (!pending) return;
      const { slot, count, promise } = pending;
      pending = null;
      await promise;
      const mapped = new Uint8Array(slot.read.getMappedRange(0, count * frameBytes));
      onBatch(mapped, count, sw, sh, frameBytes);
      slot.read.unmap();
    };
    const flushSlot = async (enc, onBatch, extraCmds = null) => {
      if (!inSlot) return;
      await drain(onBatch);
      const slot = slots[cur], count = inSlot;
      enc.copyBufferToBuffer(slot.gpu, 0, slot.read, 0, count * frameBytes);
      const fin = enc.finish();
      device.queue.submit(extraCmds ? [...extraCmds, fin] : [fin]);
      pending = { slot, count, promise: slot.read.mapAsync(GPUMapMode.READ, 0, count * frameBytes) };
      cur ^= 1;
      inSlot = 0;
    };
    return {
      sw, sh, frameBytes,
      encode(enc) {
        const pass = enc.beginComputePass();
        pass.setPipeline(smallPipe);
        pass.setBindGroup(0, slots[cur].bg, [inSlot * 256]);
        pass.dispatchWorkgroups(gx, gy);
        pass.end();
        inSlot++;
      },
      async submit(enc, onBatch, extraCmds = null) {
        if (inSlot >= batchSize) await flushSlot(enc, onBatch, extraCmds);
        else {
          const fin = enc.finish();
          device.queue.submit(extraCmds ? [...extraCmds, fin] : [fin]);
        }
      },
      async finish(onBatch) {
        if (inSlot) await flushSlot(device.createCommandEncoder(), onBatch);
        await drain(onBatch);
        ubo.destroy();
        for (const s of slots) { s.gpu.destroy(); s.read.destroy(); }
      },
    };
  }

  /**
   * Batched GPU box-average capture (for 24px `blocks`, 192px `thumb`, and 192px accumulated `trail`):
   * encodes into a single GPU buffer and reads back all slots in one `mapAsync`.
   */
  createBoxBatch(tw, maxSlots) {
    const { device, w, h } = this, { layout, boxPipe } = this.ensureCapturePipelines();
    const th = Math.max(1, Math.round(h * tw / w)), pxCount = tw * th, frameBytes = pxCount * 4;
    const bufBytes = Math.max(4, frameBytes * maxSlots);
    const tex = this.canvas.getContext().getCurrentTexture(), texView = tex.createView();
    // 3 modes (0=store, 1=max, 2=min) × maxSlots, 256-byte aligned uniform entries
    const uCount = Math.max(1, maxSlots * 3);
    const ubo = device.createBuffer({ size: uCount * 256, usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST });
    const udata = new Uint32Array(uCount * 64);
    for (let s = 0; s < maxSlots; s++) {
      for (let m = 0; m < 3; m++) {
        const o = (s * 3 + m) * 64;
        udata[o] = w; udata[o + 1] = h; udata[o + 2] = tw; udata[o + 3] = th; udata[o + 4] = s * pxCount; udata[o + 5] = m;
      }
    }
    device.queue.writeBuffer(ubo, 0, udata);
    const gpu = device.createBuffer({ size: bufBytes, usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_SRC });
    const read = device.createBuffer({ size: bufBytes, usage: GPUBufferUsage.COPY_DST | GPUBufferUsage.MAP_READ });
    const bg = device.createBindGroup({ layout, entries: [
      { binding: 0, resource: texView },
      { binding: 1, resource: { buffer: gpu } },
      { binding: 2, resource: { buffer: ubo, size: 32 } },
    ] });
    const gx = Math.ceil(tw / 8), gy = Math.ceil(th / 8);
    return {
      tw, th,
      encode(enc, slotIndex, mode = 0) {
        const pass = enc.beginComputePass();
        pass.setPipeline(boxPipe);
        pass.setBindGroup(0, bg, [(slotIndex * 3 + mode) * 256]);
        pass.dispatchWorkgroups(gx, gy);
        pass.end();
      },
      submitCopy(count) {
        if (!count) return null;
        const bytes = count * frameBytes;
        const enc = device.createCommandEncoder();
        enc.copyBufferToBuffer(gpu, 0, read, 0, bytes);
        device.queue.submit([enc.finish()]);
        return { bytes, promise: read.mapAsync(GPUMapMode.READ, 0, bytes) };
      },
      async finishRGBA(handle, count) {
        try {
          if (!handle || !count) return [];
          await handle.promise;
          const mapped = new Uint8Array(read.getMappedRange(0, handle.bytes)), out = new Array(count);
          for (let i = 0; i < count; i++) {
            const copy = new Uint8Array(frameBytes);
            copy.set(mapped.subarray(i * frameBytes, (i + 1) * frameBytes));
            out[i] = { w: tw, h: th, px: copy, stride: 4 };
          }
          read.unmap();
          return out;
        } finally {
          ubo.destroy(); gpu.destroy(); read.destroy();
        }
      },
      async finishRGB(count) {
        try {
          if (!count) return [];
          const handle = this.submitCopy(count);
          await handle.promise;
          const mapped = new Uint8Array(read.getMappedRange(0, handle.bytes)), out = new Array(count);
          for (let i = 0; i < count; i++) {
            const src = mapped.subarray(i * frameBytes, (i + 1) * frameBytes);
            const rgb = Buffer.allocUnsafe(pxCount * 3);
            for (let s = 0, d = 0; s < frameBytes; s += 4, d += 3) {
              rgb[d] = src[s]; rgb[d + 1] = src[s + 1]; rgb[d + 2] = src[s + 2];
            }
            out[i] = { w: tw, h: th, rgb };
          }
          read.unmap();
          return out;
        } finally {
          ubo.destroy(); gpu.destroy(); read.destroy();
        }
      },
    };
  }

  /**
   * One frame at s.t seconds, s.pos of its track (s: the moment's { t, pos, playing, events, reduceMotion, overlay,
   * coverRect }) over track, mono PCM or null; as RGBA, or (look false) not read back, drawn only as far as later frames need.
   */
  async draw(s, track, look = true) {
    const { M, w, h, pitch, read, device } = this;
    this.pushFrameInput(s, track);
    this.beat[0]++;
    if (!look) {
      this.renderIdle();
      if (this.gpuErrors.size) throw Object.assign(new Error(`WebGPU: ${[...this.gpuErrors].join('; ')}`), { code: 'E_SHADER_COMPILE' });
      return null;
    }
    this.check(M._stvis_web_render_frame());
    const enc = device.createCommandEncoder();
    enc.copyTextureToBuffer({ texture: this.canvas.getContext().getCurrentTexture() }, { buffer: read, bytesPerRow: pitch }, [w, h]);
    device.queue.submit([enc.finish()]);
    await read.mapAsync(GPUMapMode.READ);
    const px = new Uint8Array(read.getMappedRange()), frame = Buffer.allocUnsafe(w * h * 4);
    for (let y = 0; y < h; y++) frame.set(px.subarray(y * pitch, y * pitch + w * 4), y * w * 4);
    read.unmap();
    if (this.gpuErrors.size) throw Object.assign(new Error(`WebGPU: ${[...this.gpuErrors].join('; ')}`), { code: 'E_SHADER_COMPILE' });
    return frame;
  }
}
