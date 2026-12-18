// The Browser Studio's own engine (WebGPU) inside Node, over the `webgpu` package (Dawn): no browser, no phone.
import fs from 'node:fs';
import { createRequire } from 'node:module';
import os from 'node:os';
import path from 'node:path';

const STUDIO = 'https://stellio.ru/visualizer/studio/';
export const FPS = 60, RATE = 48000, AHEAD = 0.15 * RATE, WINDOW = 2048 + 1024 + AHEAD;
const STATE_FLOATS = 40;

/** The Studio's live engine, cached for an hour; offline, the cached one. */
async function engineDir(dir) {
  if (dir) return dir;
  dir = path.join(os.homedir(), '.cache', 'stvis-pack', 'engine');
  fs.mkdirSync(dir, { recursive: true });
  const names = ['stvis_web.js', 'stvis_web.wasm', 'palette.js'], at = path.join(dir, 'fetched');
  const age = Date.now() - (fs.statSync(at, { throwIfNoEntry: false })?.mtimeMs ?? 0);
  if (age < 3600e3) return dir;
  try {
    const files = await Promise.all(names.map(async f => {
      const r = await fetch(STUDIO + f);
      if (!r.ok) throw new Error(`HTTP ${r.status} for ${f}`);
      return Buffer.from(await r.arrayBuffer());
    }));
    names.forEach((f, i) => fs.writeFileSync(path.join(dir, f), files[i]));
    fs.writeFileSync(at, '');
  } catch (e) {
    if (!fs.existsSync(at)) throw new Error(`the Studio's engine could not be downloaded from ${STUDIO}: ${e.message}`);
  }
  return dir;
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
        usage: GPUTextureUsage.RENDER_ATTACHMENT | GPUTextureUsage.COPY_SRC });
      return texture;
    },
  };
  canvas.getContext = () => context;
  return canvas;
}

/** One engine drawing one preset: load, cover, draw a frame of a scene, read it back as RGBA. */
export class Engine {
  static async open(stvis, { width, height, engine, tier = 0 }) {
    const dir = await engineDir(engine);
    let webgpu;
    try { webgpu = await import('webgpu'); } catch { throw new Error('the `webgpu` package is missing: npm install webgpu'); }
    Object.assign(globalThis, webgpu.globals);
    const gpu = globalThis.__dawn = webgpu.create([]); // Dawn crashes once it is collected
    const adapter = await gpu.requestAdapter();
    if (!adapter) throw new Error('no GPU for WebGPU (Linux without one: install a software Vulkan, e.g. mesa-vulkan-drivers)');
    const e = new Engine();
    e.gpuName = adapter.info?.description || adapter.info?.device || adapter.info?.vendor || 'GPU';
    e.device = await adapter.requestDevice();
    e.gpuErrors = new Set();
    e.device.addEventListener('uncapturederror', ev => { ev.preventDefault(); e.gpuErrors.add(ev.error.message); });
    e.canvas = fakeCanvas(width, height);
    globalThis.document ??= { querySelector: () => e.canvas };
    const scope = {};
    new Function('window', 'globalThis', fs.readFileSync(path.join(dir, 'palette.js'), 'utf8'))(scope, scope);
    e.Palette = scope.StvisPalette;
    const factory = createRequire(import.meta.url)(path.join(dir, 'stvis_web.js'));
    e.M = await factory({ preinitializedWebGPUDevice: e.device, printErr: () => {} });
    e.check(e.M.ccall('stvis_web_init', 'number', ['string', 'number', 'number', 'number', 'number'], ['#canvas', width, height, 2, 0]));
    e.M._stvis_web_set_quality_tier(tier);
    e.zip = fs.readFileSync(stvis);
    e.zipAt = e.upload(e.zip);
    e.pcm = e.M._malloc(WINDOW * 4);
    e.state = e.M._malloc(STATE_FLOATS * 4);
    e.size(width, height);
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

  /** The preset from its first frame, with its params ([index, value]). */
  load(params = []) {
    this.check(this.M._stvis_web_load_zip(this.zipAt, this.zip.length, 0));
    for (const [i, v] of params) this.M._stvis_web_set_param(i, v);
  }

  /** cover: { rgba, w, h } or null; the palette follows it as in the app. */
  cover(cover, skin = 'classic') {
    if (cover) {
      const p = this.upload(cover.rgba);
      this.M._stvis_web_set_cover(p, cover.w, cover.h);
      this.M._free(p);
    } else this.M._stvis_web_set_cover(0, 0, 0);
    this.palette = this.Palette.of(cover ? this.Palette.average(cover.rgba, cover.w, cover.h) : null, skin, 0).floats;
  }

  lyrics(rgba, w, h) {
    const p = this.upload(rgba);
    this.M._stvis_web_set_lyrics(p, w, h);
    this.M._free(p);
  }

  /** One frame at s.t seconds (s: the moment's { t, playing, events, reduceMotion, overlay }) over track, mono PCM or null. */
  async draw(s, track) {
    const { M, w, h, pitch, read, device } = this;
    const end = Math.round(s.t * RATE) + AHEAD, win = new Float32Array(WINDOW), from = end - WINDOW;
    if (track && s.playing) win.set(track.subarray(Math.max(0, from), Math.max(0, Math.min(end, track.length))), Math.max(0, -from));
    M.HEAPF32.set(win, this.pcm >> 2);
    M.HEAPF32.set([s.t, 1 / FPS, s.pos ?? s.t, 180, s.playing ? 1 : 0, 1, 0, ...s.events, 0, 0, 1, 1, ...this.palette,
      (s.t / 4) % 1, 1, 2, 0, 0, 1, 1, s.reduceMotion ? 1 : 0, s.overlay ? 1 : 0], this.state >> 2);
    M._stvis_web_set_frame_state(this.state, STATE_FLOATS);
    M._stvis_web_push_pcm(this.pcm, WINDOW, 1, RATE, AHEAD, 1 / FPS, 1);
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
