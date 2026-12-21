// stvis-pack preview: plays music into a preset and turns its motion into a picture and a few lines of text, for an
// agent that sees stills; the clip with sound is for people. Scenes, findings and the sheet's layout are here.
import fs from 'node:fs';
import { createRequire } from 'node:module';
import os from 'node:os';
import path from 'node:path';
import { spawn, spawnSync } from 'node:child_process';
import crypto from 'node:crypto';
import { CACHE, Engine, FPS, RATE, setFps, writeWhole } from './engine.mjs';
import { download, step } from './progress.mjs';
import { Sheet, moved, movedGain, thumb } from './sheet.mjs';

const MUSIC = 10, PAUSE = 10; // seconds: the music, then a pause (--pause long), play, a new track a second later (--play: later); past END (--at) the first one again
let PLAY, NEXT, BACK, END;
export const timeline = (pause, play) => { PLAY = PAUSE + pause; NEXT = PLAY + play; END = NEXT + 1; BACK = NEXT + 10; };
const HEAVY = 32; // ms a frame on a mid phone: twice what it has, as the estimate is right within 2 times
const at = t => Math.round(t * FPS);

// ---- sound ---------------------------------------------------------------------------------------------------------

const REF_CACHE_SEC = 16; // covers default 14.5 s timeline + 1 s lookahead
// The reference track's sound, parts and spectra on disk, by this file's text: an edit here makes new ones.
const REF = path.join(CACHE, `ref-${crypto.createHash('sha1').update(fs.readFileSync(new URL(import.meta.url))).digest('hex').slice(0, 12)}`);
function keepRef(name, data) {
  try {
    for (const f of fs.readdirSync(CACHE)) if (f.startsWith('ref-') && f !== path.basename(REF)) fs.rmSync(path.join(CACHE, f), { recursive: true, force: true });
    writeWhole(path.join(REF, name), data);
  } catch { /* the next run computes it again */ }
}

/** The engine's reference track (stvis_reference.c): 128 BPM; calm to 2.2 s, groove to 4.8, build to 5.6, drop to 8.4. */
function computeReferenceTrack(count) {
  const out = new Float32Array(count), { sin, exp, PI } = Math, beat = 60 / 128, eighth = beat / 2;
  const notes = [261.63, 329.63, 392, 523.25];
  let seed = 1;
  for (let n = 0; n < count; n++) {
    const t = n / RATE, s = t % 10;
    const section = s < 2.2 ? 0.2 + 0.12 * (s / 2.2) : s < 4.8 ? 0.45 + 0.25 * ((s - 2.2) / 2.6)
      : s < 5.6 ? 0.65 + 0.3 * ((s - 4.8) / 0.8) : s < 8.4 ? 0.95 + 0.05 * sin(s * 2)
        : 0.95 + (0.18 - 0.95) * Math.min((s - 8.4) / 1.6, 1);
    const gate = s < 2.1 ? 0.15 : s < 4.8 ? 0.68 : s < 5.6 ? 0.35 : s < 8.4 ? 1 : 0.12;
    const tb = t % beat, te = t % eighth, th = (t + eighth / 2) % eighth;
    const kick = gate * exp(-tb * 9) * sin(2 * PI * (45 * tb + 2.5 * (1 - exp(-tb * 30))));
    const bass = 0.3 * section * (sin(2 * PI * 55 * t) + 0.4 * sin(2 * PI * 110 * t));
    const arp = 0.22 * section * exp(-te * 6) * sin(2 * PI * notes[Math.floor(t / eighth) & 3] * t);
    const pad = 0.08 * section * sin(2 * PI * 1318.5 * t + sin(t * 3));
    seed = (seed * 16807) % 2147483647;
    const hat = 0.18 * (s > 2.2 && s < 8.6 ? 1 : 0.3) * exp(-th * 60) * (seed / 1073741823 - 1);
    out[n] = Math.tanh((kick * 0.9 + bass + arp + pad + hat) * 1.2) * 0.8;
  }
  return out;
}

/** Reference track cached on disk (deterministic) so repeated previews skip 720k trig samples. */
function referenceTrack(count) {
  const file = path.join(REF, 'track.bin'), want = Math.max(count, REF_CACHE_SEC * RATE);
  try {
    const b = fs.readFileSync(file);
    if (b.byteLength >= count * 4 && (b.byteLength & 3) === 0) {
      return new Float32Array(b.buffer, b.byteOffset, count);
    }
  } catch { /* first run */ }
  const full = computeReferenceTrack(want);
  keepRef('track.bin', Buffer.from(full.buffer, full.byteOffset, full.byteLength));
  return count === want ? full : full.subarray(0, count);
}

/** x through a 4th-order low pass (high: high pass) at hz, forward and back, so no sound moves in time. */
function filter(x, hz, high) {
  const w = 2 * Math.PI * hz / RATE, c = Math.cos(w), alpha = Math.sin(w) / Math.SQRT2, k = high ? -1 : 1;
  const b0 = (1 - k * c) / 2 / (1 + alpha), b1 = 2 * k * b0, a1 = -2 * c / (1 + alpha), a2 = (1 - alpha) / (1 + alpha);
  const len = x.length;
  let src = x, dst = new Float32Array(len);
  for (let pass = 0; pass < 4; pass++) {
    if (len > 0) dst[0] = b0 * src[0];
    if (len > 1) dst[1] = b0 * src[1] + b1 * src[0] - a1 * dst[0];
    for (let n = 2; n < len; n++) dst[n] = b0 * (src[n] + src[n - 2]) + b1 * src[n - 1] - a1 * dst[n - 1] - a2 * dst[n - 2];
    dst.reverse();
    const tmp = src;
    src = dst;
    dst = pass === 0 ? new Float32Array(len) : tmp;
  }
  return src;
}

/** Cached loudest 2.8 s cut and low/mid/high filtered bands of the built-in reference track. */
function referenceParts(track) {
  const len = 2.8 * RATE, file = path.join(REF, 'parts.bin');
  const expectedBytes = 4 + 4 * len * 4;
  try {
    const b = fs.readFileSync(file);
    if (b.byteLength === expectedBytes) {
      const from = b.readInt32LE(0);
      const cut = new Float32Array(b.buffer, b.byteOffset + 4, len);
      const low = new Float32Array(b.buffer, b.byteOffset + 4 + len * 4, len);
      const mid = new Float32Array(b.buffer, b.byteOffset + 4 + 2 * len * 4, len);
      const high = new Float32Array(b.buffer, b.byteOffset + 4 + 3 * len * 4, len);
      return { from, cut, low, mid, high };
    }
  } catch { /* first run */ }
  const res = computeParts(track, len);
  try {
    const out = Buffer.allocUnsafe(expectedBytes);
    out.writeInt32LE(res.from, 0);
    Buffer.from(res.cut.buffer, res.cut.byteOffset, len * 4).copy(out, 4);
    Buffer.from(res.low.buffer, res.low.byteOffset, len * 4).copy(out, 4 + len * 4);
    Buffer.from(res.mid.buffer, res.mid.byteOffset, len * 4).copy(out, 4 + 2 * len * 4);
    Buffer.from(res.high.buffer, res.high.byteOffset, len * 4).copy(out, 4 + 3 * len * 4);
    keepRef('parts.bin', out);
  } catch { /* ignore */ }
  return res;
}

function sumSq(x, start = 0, end = x.length) {
  let s = 0;
  for (let i = start; i < end; i++) { const v = x[i]; s += v * v; }
  return s;
}

function computeParts(track, len) {
  // O(N) loudest 2.8 s window scan over 29 quarter-second starts via quarter-second energy blocks.
  const q = RATE / 4, maxEnd = Math.min(track.length, 28 * q + len);
  const prefix = new Float64Array(Math.ceil(maxEnd / q) + 1);
  for (let b = 0; b * q < maxEnd; b++) prefix[b + 1] = prefix[b] + sumSq(track, b * q, Math.min((b + 1) * q, maxEnd));
  const winBlocks = Math.floor(len / q), rem = len - winBlocks * q;
  let from = 0, best = -1;
  for (let i = 0; i < 29; i++) {
    const st = i * q, en = Math.min(st + len, track.length);
    const e = en === st + len && rem === 0 ? prefix[i + winBlocks] - prefix[i] : sumSq(track, st, en);
    if (e > best) { best = e; from = st; }
  }
  const cut = track.slice(from, from + len), low = filter(cut, 250), high = filter(cut, 4000, true), mid = new Float32Array(cut.length);
  for (let i = 0; i < cut.length; i++) mid[i] = cut[i] - low[i] - high[i];
  return { from, cut, low, mid, high };
}

const FFT_N = 2048;
let fftTables = null;
function getFftTables() {
  if (fftTables) return fftTables;
  const hann = new Float32Array(FFT_N), bitrev = new Uint16Array(FFT_N);
  for (let i = 0, j = 0; i < FFT_N; i++) {
    hann[i] = 0.5 - 0.5 * Math.cos(2 * Math.PI * i / FFT_N);
    bitrev[i] = j;
    for (let m = FFT_N >> 1; (j ^= m) < m && m; m >>= 1);
  }
  const stages = [];
  for (let len = 2; len <= FFT_N; len <<= 1) {
    const half = len >> 1, cos = new Float32Array(half), sin = new Float32Array(half);
    for (let k = 0; k < half; k++) { const a = -2 * Math.PI * k / len; cos[k] = Math.cos(a); sin[k] = Math.sin(a); }
    stages.push({ len, half, cos, sin });
  }
  const binLo = new Uint16Array(64), binHi = new Uint16Array(64);
  for (let b = 0; b < 64; b++) {
    const lo = 20 * 1000 ** (b / 64), hi = 20 * 1000 ** ((b + 1) / 64);
    binLo[b] = Math.max(1, Math.floor(lo * FFT_N / RATE));
    binHi[b] = Math.min(FFT_N / 2 - 1, Math.ceil(hi * FFT_N / RATE));
  }
  return (fftTables = { hann, bitrev, stages, binLo, binHi, re: new Float32Array(FFT_N), im: new Float32Array(FFT_N) });
}

/** Magnitudes of 64 log bands, 20 Hz to 20 kHz, of the 2048 samples ending at sample `end`. */
function spectrum(track, end) {
  const { hann, bitrev, stages, binLo, binHi, re, im } = getFftTables(), base = end - FFT_N, lenT = track.length;
  im.fill(0);
  for (let i = 0; i < FFT_N; i++) {
    const idx = base + i;
    re[bitrev[i]] = (idx >= 0 && idx < lenT ? track[idx] : 0) * hann[i];
  }
  for (let s = 0; s < stages.length; s++) {
    const { len, half, cos, sin } = stages[s];
    for (let k = 0; k < half; k++) {
      const c = cos[k], sn = sin[k];
      for (let i = k; i < FFT_N; i += len) {
        const j = i + half, rj = re[j], ij = im[j], x = rj * c - ij * sn, y = rj * sn + ij * c;
        re[j] = re[i] - x;
        im[j] = im[i] - y;
        re[i] += x;
        im[i] += y;
      }
    }
  }
  const out = new Float32Array(64);
  for (let b = 0; b < 64; b++) {
    let m2 = 0;
    for (let i = binLo[b], hi = binHi[b]; i <= hi; i++) {
      const v2 = re[i] * re[i] + im[i] * im[i];
      if (v2 > m2) m2 = v2;
    }
    out[b] = Math.min(1, Math.sqrt(m2) / FFT_N * 4) ** 0.4;
  }
  return out;
}

/** Cached 60 fps spectrum rows for the built-in reference track (30 fps uses every 2nd row). */
function referenceSpectra(track, count, fps) {
  const stride = fps === 30 ? 2 : fps === 60 ? 1 : 0;
  if (!stride) return Array.from({ length: count }, (_, f) => spectrum(track, Math.round((f / fps) * RATE) + 1024));
  const need60 = (count - 1) * stride + 1, cacheCount = Math.max(need60, REF_CACHE_SEC * 60 + 1);
  const file = path.join(REF, 'spec60.bin');
  let flat = null;
  try {
    const b = fs.readFileSync(file);
    if (b.byteLength >= need60 * 64 * 4 && (b.byteLength & 255) === 0) {
      flat = new Float32Array(b.buffer, b.byteOffset, b.byteLength >> 2);
    }
  } catch { /* first run */ }
  if (!flat) {
    const fullTrack = track.length >= cacheCount * 800 + 1024 ? track : referenceTrack(Math.ceil((cacheCount / 60 + 0.1) * RATE));
    flat = new Float32Array(cacheCount * 64);
    for (let f = 0; f < cacheCount; f++) flat.set(spectrum(fullTrack, Math.round((f / 60) * RATE) + 1024), f * 64);
    keepRef('spec60.bin', Buffer.from(flat.buffer, flat.byteOffset, flat.byteLength));
  }
  const rows = new Array(count);
  for (let f = 0; f < count; f++) { const off = f * stride * 64; rows[f] = flat.subarray(off, off + 64); }
  return rows;
}

/** Times where the low end jumps: the beats a viewer expects to see. */
function beats(rows) {
  const low = rows.map(r => r.subarray(6, 20).reduce((s, v) => s + v, 0) / 14), rise = low.map((v, f) => Math.max(0, v - (low[f - 3] ?? v)));
  const least = 0.35 * Math.max(...rise, 0.05), out = [];
  for (let f = 6; f < at(MUSIC) - 15; f++) {
    if (rise[f] >= least && rise[f] >= Math.max(...rise.slice(f - 3, f + 4)) && f - (out.at(-1) ?? -99) > 15) out.push(f);
  }
  return out.map(f => f - 3);
}

let ffmpegChecked = false, ffmpegBin = null;
function getFfmpeg() {
  if (ffmpegChecked) return ffmpegBin;
  ffmpegChecked = true;
  const own = (() => { try { return createRequire(path.join(process.cwd(), 'x.js'))('ffmpeg-static'); } catch { return null; } })();
  return (ffmpegBin = ['ffmpeg', own].find(f => f && !spawnSync(f, ['-version']).error) ?? null);
}

function decode(args, what) {
  const ffmpeg = getFfmpeg();
  if (!ffmpeg) throw new Error(`${what} needs ffmpeg (on the PATH, or npm install ffmpeg-static)`);
  const r = spawnSync(ffmpeg, ['-v', 'error', ...args], { maxBuffer: 1 << 30, timeout: 120e3 });
  if (r.error?.code === 'ETIMEDOUT') throw new Error(`${what}: ffmpeg did not finish reading it in 2 min: is the file whole?`);
  if (r.status !== 0) throw new Error(`${what}: ${r.stderr}`);
  return r.stdout;
}

/** A file, or a free track of the Studio by a part of its title ("fireworks"), downloaded once. */
async function readTrack(name, start, seconds) {
  let file = name;
  if (!fs.existsSync(name)) {
    const site = 'https://stellio.ru', list = JSON.parse(await download(`${site}/visualizer/studio/tracks/manifest.json`, b => b[0] === 0x5b, { what: 'the list of Studio tracks', extra: '--audio <a file of yours> needs no network' }));
    const hit = list.find(t => `${t.id} ${t.title}`.toLowerCase().includes(name.toLowerCase()));
    if (!hit) throw new Error(`--audio ${name}: no such file or Studio track (${list.map(t => `${t.title}: ${t.genre}`).join(', ')})`);
    file = path.join(CACHE, `${hit.id}.mp3`);
    if (!fs.existsSync(file)) {
      const end = step(`downloading the Studio track "${hit.title}"`);
      writeWhole(file, await download(String(new URL(hit.url, site)), b => b[0] !== 0x3c, { what: `the Studio track "${hit.title}"`, extra: '--audio <a file of yours> needs no network' }));
      end();
    }
  }
  const b = decode(['-ss', String(start), ...(seconds ? ['-t', String(seconds)] : []), '-i', file, '-ac', '1', '-ar', String(RATE), '-f', 'f32le', '-'], '--audio');
  if (b.length < 8 * RATE) throw new Error(`--audio ${name}: no sound from ${start} s on`);
  return new Float32Array(b.buffer.slice(b.byteOffset, b.byteOffset + (b.length & ~3)));
}

/** The video's picture at t seconds fitted into w x h on black, RGBA; black past its end. */
function videoFrame(file, t, w, h) {
  const px = decode(['-ss', String(t), '-i', file, '-frames:v', '1', '-vf', `scale=${w}:${h}:force_original_aspect_ratio=decrease,pad=${w}:${h}:(ow-iw)/2:(oh-ih)/2`,
    '-f', 'rawvideo', '-pix_fmt', 'rgba', '-'], '--reference');
  return px.length === w * h * 4 ? px : Buffer.alloc(w * h * 4);
}

// ---- the track -----------------------------------------------------------------------------------------------------

const SONG = { title: 'Paper Lanterns', artist: 'The Quiet Engines', album: 'Night Tram', genre: 'Electronic', number: 3, count: 12, albumTrack: 0, year: 2024, length: 215 };
const NEXT_SONG = { ...SONG, title: 'Slow Golden Street', genre: 'Ambient', number: 4, length: 180 };

/** --lyrics: the made-up song timed by words or by lines, none, or an .lrc file. */
function readSong(name, Text, seconds) {
  if (name === 'none') return null;
  if (name === 'words' || name === 'lines') return Text.sample(name, seconds);
  const song = Text.parseLrc(fs.readFileSync(name, 'utf8'));
  if (!song.lines.length) throw new Error(`--lyrics ${name}: no timed line, so a preset gets no lyrics from it`);
  return song;
}

// ---- covers --------------------------------------------------------------------------------------------------------

const COVERS = { // sky top, sky bottom, sun, near hills
  color: [[40, 60, 140], [250, 150, 90], [255, 230, 160], [60, 30, 70]],
  next: [[10, 90, 100], [120, 220, 170], [250, 250, 210], [10, 50, 60]],
  dark: [[4, 4, 10], [30, 14, 26], [120, 40, 40], [2, 2, 4]],
  light: [[250, 250, 252], [255, 236, 225], [255, 255, 255], [225, 228, 240]],
};

const coverMemo = new Map();

/** A simple landscape in the named colours, or a picture file cropped to a square. */
function readCover(name) {
  if (name === 'none') return null;
  const n = 512;
  if (!Object.hasOwn(COVERS, name)) {
    return { w: n, h: n, rgba: decode(['-i', name, '-vf', `scale=${n}:${n}:force_original_aspect_ratio=increase,crop=${n}:${n}`, '-frames:v', '1',
      '-f', 'rawvideo', '-pix_fmt', 'rgba', '-'], '--cover') };
  }
  const hit = coverMemo.get(name);
  if (hit) return hit;
  const [top, low, sun, hill] = COVERS[name], rgba = new Uint8Array(n * n * 4);
  const ridge = new Float64Array(n), far = new Float64Array(n), dx2 = new Float64Array(n);
  for (let x = 0; x < n; x++) {
    const u = x / n, dx = u - 0.68;
    ridge[x] = 0.66 + 0.06 * Math.sin(u * 7) + 0.03 * Math.sin(u * 19 + 1);
    far[x] = 0.55 + 0.05 * Math.sin(u * 5 + 2);
    dx2[x] = dx * dx;
  }
  const t0 = top[0], t1 = top[1], t2 = top[2], d0 = low[0] - t0, d1 = low[1] - t1, d2 = low[2] - t2;
  const s0 = sun[0], s1 = sun[1], s2 = sun[2], h0 = hill[0], h1 = hill[1], h2 = hill[2];
  for (let y = 0; y < n; y++) {
    const v = y / n, dy = v - 0.36, dy2 = dy * dy, kv = v * 1.5 < 1 ? v * 1.5 : 1;
    const sky0 = t0 + d0 * kv, sky1 = t1 + d1 * kv, sky2 = t2 + d2 * kv;
    const ds0 = s0 - sky0, ds1 = s1 - sky1, ds2 = s2 - sky2;
    let o = y * n * 4;
    for (let x = 0; x < n; x++, o += 4) {
      const d = Math.sqrt(dx2[x] + dy2);
      const sd = (0.13 - d) * 60;
      let s = (sd > 0 ? (sd < 1 ? sd : 1) : 0) + 0.35 * Math.exp(-d * 5);
      if (s > 1) s = 1;
      const f = v > ridge[x] ? 1 : v > far[x] ? 0.55 : 0;
      const lit0 = sky0 + ds0 * s, lit1 = sky1 + ds1 * s, lit2 = sky2 + ds2 * s;
      rgba[o] = lit0 + (h0 - lit0) * f;
      rgba[o + 1] = lit1 + (h1 - lit1) * f;
      rgba[o + 2] = lit2 + (h2 - lit2) * f;
      rgba[o + 3] = 255;
    }
  }
  const out = { w: n, h: n, rgba };
  coverMemo.set(name, out);
  return out;
}

/** The cover's place on the sample screen: x, y, side. */
function coverAt(w, h) {
  const side = Math.round(Math.min(0.72 * Math.min(w, h), h * 0.48));
  return [(w - side) >> 1, Math.round(h * 0.12), side];
}

/** A playing screen to lay a transparent preset over: ground, the cover (null: none), title, artist, seek bar, buttons. */
function playerScreen(w, h, light, cover) {
  const s = new Sheet(w, h, 0), ink = light ? [20, 20, 26] : [240, 240, 245], dim = light ? [120, 120, 130] : [150, 150, 165];
  s.rect(0, 0, w, h, light ? [244, 244, 248] : [18, 18, 28]);
  const u = Math.min(w, h) / 100, at = (x, y, ww, hh, c) => s.rect(Math.round(w / 2 + x * u), Math.round(h * y), Math.round(ww * u), Math.round(hh * u), c);
  const [x0, y0, side] = coverAt(w, h), k = Math.max(1, Math.round(u));
  if (cover) s.image(x0, y0, thumb(cover.rgba, cover.w, cover.h, side));
  else s.rect(x0, y0, side, side, light ? [225, 225, 232] : [34, 34, 48]);
  s.text(Math.round(w / 2 - 10 * 2.5 * k), Math.round(h * 0.66), 'Song title', ink, k);
  s.text(Math.round(w / 2 - 11 * 2.5 * k * 0.7), Math.round(h * 0.71), 'Artist name', dim, Math.max(1, Math.round(k * 0.7)));
  at(-40, 0.78, 80, 1, dim);
  for (const x of [-25, -5, 15]) at(x, 0.85, 10, 10, ink);
  return s.px;
}

/** A frame's premultiplied colour over the screen, in place. */
function layOver(frame, screen) {
  for (let i = 0, j = 0; i < frame.length; i += 4, j += 3) {
    const k = 1 - frame[i + 3] / 255;
    for (let c = 0; c < 3; c++) frame[i + c] = Math.min(255, frame[i + c] + screen[j + c] * k);
  }
}

// ---- what the frames say ---------------------------------------------------------------------------------------------

/** Every 4th pixel each way, RGB: enough to compare frames. */
function small({ w, h }, frame, step) {
  const sw = Math.ceil(w / step), sh = Math.ceil(h / step), px = new Uint8Array(sw * sh * 3);
  let n = 0;
  for (let y = 0; y < h; y += step) for (let x = 0; x < w; x += step) for (let c = 0; c < 3; c++) px[n++] = frame[(y * w + x) * 4 + c];
  return { w: sw, h: sh, px };
}

/** A frame as 24 blocks across, their mean colours: particles that only took other places in two runs look the same. */
function blocks(px, w, h) {
  const t = thumb(px, w, h, 24);
  return { w: t.w, h: t.h, px: t.rgb };
}

const luma = (px, i) => 0.2126 * px[i] + 0.7152 * px[i + 1] + 0.0722 * px[i + 2];

// Tiny self-contained WASM SIMD128 kernel for 4-pixel-wide RGBA compare & luma/dark scans (~20x faster than JS).
const simdKernel = (() => {
  try {
    const uleb = v => { const o = []; do { let b = v & 0x7f; v >>>= 7; if (v) b |= 0x80; o.push(b); } while (v); return o; };
    const sec = (id, body) => [id, ...uleb(body.length), ...body];
    const simd = op => [0xfd, ...uleb(op)];
    // cmp(a, b, endA): mem32[0] = sum(max(|dR|,|dG|,|dB|)), mem32[1] = count(d > 5)
    const bodyCmp = [
      1, 7, 0x7b, // locals 3..9: vsum, vseen, vd, maskFF, c5, va, vb
      0x41, ...uleb(255), ...simd(0x11), 0x21, 6,
      0x41, 5, ...simd(0x11), 0x21, 7,
      0x02, 0x40,
        0x03, 0x40,
          0x20, 0, 0x20, 2, 0x4f, 0x0d, 1,
          0x20, 0, ...simd(0x00), 0x02, 0x00, 0x21, 8,
          0x20, 1, ...simd(0x00), 0x02, 0x00, 0x21, 9,
          0x20, 8, 0x20, 9, ...simd(0x79),
          0x20, 8, 0x20, 9, ...simd(0x77),
          ...simd(0x71), 0x21, 5,
          0x20, 5, 0x20, 6, ...simd(0x4e),
          0x20, 5, 0x41, 8, ...simd(0xac), 0x20, 6, ...simd(0x4e),
          ...simd(0xb9),
          0x20, 5, 0x41, 16, ...simd(0xac), 0x20, 6, ...simd(0x4e),
          ...simd(0xb9), 0x22, 5,
          0x20, 3, ...simd(0xae), 0x21, 3,
          0x20, 4, 0x20, 5, 0x20, 7, ...simd(0x3c), ...simd(0xb1), 0x21, 4, // i32x4.gt_u = 0x3c
          0x20, 0, 0x41, 16, 0x6a, 0x21, 0,
          0x20, 1, 0x41, 16, 0x6a, 0x21, 1,
          0x0c, 0,
        0x0b,
      0x0b,
      ...[3, 4].flatMap((loc, idx) => [
        0x41, idx * 4,
        0x20, loc, ...simd(0x1b), 0, 0x20, loc, ...simd(0x1b), 1, 0x6a,
        0x20, loc, ...simd(0x1b), 2, 0x6a, 0x20, loc, ...simd(0x1b), 3, 0x6a,
        0x36, 0x02, 0x00,
      ]),
      0x0b,
    ];
    // luma(p, endP): mem32[0..2] = sum(R,G,B), mem32[3] = count(2126*R + 7152*G + 722*B < 80000)
    const bodyLuma = [
      1, 13, 0x7b,
      0x41, ...uleb(255), ...simd(0x11), 0x21, 6,
      0x41, ...uleb(2126), ...simd(0x11), 0x21, 7,
      0x41, ...uleb(7152), ...simd(0x11), 0x21, 8,
      0x41, ...uleb(722), ...simd(0x11), 0x21, 9,
      0x41, ...uleb(80000), ...simd(0x11), 0x21, 10,
      0x02, 0x40,
        0x03, 0x40,
          0x20, 0, 0x20, 1, 0x4f, 0x0d, 1,
          0x20, 0, ...simd(0x00), 0x02, 0x00, 0x21, 11,
          0x20, 11, 0x20, 6, ...simd(0x4e), 0x22, 12,
          0x20, 2, ...simd(0xae), 0x21, 2,
          0x20, 11, 0x41, 8, ...simd(0xac), 0x20, 6, ...simd(0x4e), 0x22, 13,
          0x20, 3, ...simd(0xae), 0x21, 3,
          0x20, 11, 0x41, 16, ...simd(0xac), 0x20, 6, ...simd(0x4e), 0x22, 14,
          0x20, 4, ...simd(0xae), 0x21, 4,
          0x20, 5,
          0x20, 12, 0x20, 7, ...simd(0xb5),
          0x20, 13, 0x20, 8, ...simd(0xb5), ...simd(0xae),
          0x20, 14, 0x20, 9, ...simd(0xb5), ...simd(0xae),
          0x20, 10, ...simd(0x3a), ...simd(0xb1), 0x21, 5, // i32x4.lt_u = 0x3a
          0x20, 0, 0x41, 16, 0x6a, 0x21, 0,
          0x0c, 0,
        0x0b,
      0x0b,
      ...[2, 3, 4, 5].flatMap((loc, idx) => [
        0x41, idx * 4,
        0x20, loc, ...simd(0x1b), 0, 0x20, loc, ...simd(0x1b), 1, 0x6a,
        0x20, loc, ...simd(0x1b), 2, 0x6a, 0x20, loc, ...simd(0x1b), 3, 0x6a,
        0x36, 0x02, 0x00,
      ]),
      0x0b,
    ];
    const wasm = new Uint8Array([
      0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00,
      ...sec(1, [2, 0x60, 3, 0x7f, 0x7f, 0x7f, 0, 0x60, 2, 0x7f, 0x7f, 0]),
      ...sec(3, [2, 0, 1]),
      ...sec(5, [1, 0x00, 16]),
      ...sec(7, [3, 3, 0x6d, 0x65, 0x6d, 0x02, 0, 3, 0x63, 0x6d, 0x70, 0x00, 0, 4, 0x6c, 0x75, 0x6d, 0x61, 0x00, 1]),
      ...sec(10, [2, ...uleb(bodyCmp.length), ...bodyCmp, ...uleb(bodyLuma.length), ...bodyLuma]),
    ]);
    const exp = new WebAssembly.Instance(new WebAssembly.Module(wasm)).exports;
    let mem8 = new Uint8Array(exp.mem.buffer), mem32 = new Int32Array(exp.mem.buffer);
    const ensure = need => {
      if (need <= mem8.byteLength) return;
      exp.mem.grow(Math.ceil((need - mem8.byteLength) / 65536));
      mem8 = new Uint8Array(exp.mem.buffer);
      mem32 = new Int32Array(exp.mem.buffer);
    };
    return {
      compareRGBA(ap, bp, n) {
        const bytes = n * 4, simdBytes = bytes & ~15, offA = 64, offB = 64 + ((bytes + 15) & ~15);
        ensure(offB + bytes + 16);
        mem8.set(ap.subarray(0, bytes), offA);
        mem8.set(bp.subarray(0, bytes), offB);
        exp.cmp(offA, offB, offA + simdBytes);
        let sum = mem32[0], seen = mem32[1];
        for (let i = simdBytes; i < bytes; i += 4) {
          const d = Math.max(Math.abs(ap[i] - bp[i]), Math.abs(ap[i + 1] - bp[i + 1]), Math.abs(ap[i + 2] - bp[i + 2]));
          sum += d;
          if (d > 5) seen++;
        }
        return { change: sum / n / 2.55, share: seen / n * 100 };
      },
      lumaDarkRGBA(px, n) {
        const bytes = n * 4, simdBytes = bytes & ~15, off = 64;
        ensure(off + bytes + 16);
        mem8.set(px.subarray(0, bytes), off);
        exp.luma(off, off + simdBytes);
        let sR = mem32[0], sG = mem32[1], sB = mem32[2], dk = mem32[3];
        for (let i = simdBytes; i < bytes; i += 4) {
          const r = px[i], g = px[i + 1], b = px[i + 2];
          sR += r; sG += g; sB += b;
          if (2126 * r + 7152 * g + 722 * b < 80000) dk++;
        }
        return { bright: (0.2126 * sR + 0.7152 * sG + 0.0722 * sB) / n / 2.55, dark: dk / n * 100 };
      },
    };
  } catch { return null; }
})();

/** a to b: the mean change, 0..100, and the share of the picture that visibly changes. */
function compare(a, b) {
  const n = a.w * a.h, stride = a.stride ?? 3, ap = a.px, bp = b.px;
  if (stride === 4 && simdKernel && n >= 16) return simdKernel.compareRGBA(ap, bp, n);
  const end = n * stride;
  let sum = 0, seen = 0;
  for (let i = 0; i < end; i += stride) {
    const d = Math.max(Math.abs(ap[i] - bp[i]), Math.abs(ap[i + 1] - bp[i + 1]), Math.abs(ap[i + 2] - bp[i + 2]));
    sum += d;
    if (d > 5) seen++;
  }
  return { change: sum / n / 2.55, share: seen / n * 100 };
}

const mean = cs => ({ change: cs.reduce((s, c) => s + c.change, 0) / cs.length, share: cs.reduce((s, c) => s + c.share, 0) / cs.length });
/** The largest change within 0.27 s of frame f, and when it comes. */
function most(frames, f) {
  let best = { change: 0, share: 0, after: 0 };
  for (let k = 2; k <= 16; k += 2) { const x = compare(frames[f], frames[f + k]); if (x.change > best.change) best = { ...x, after: k / FPS }; }
  return best;
}

/** How much each pixel differs between two runs, all frames together. */
function where(a, b) {
  const map = new Float32Array(a[0].w * a[0].h), stride = a[0].stride ?? 3;
  a.forEach((s, f) => {
    const ap = s.px, bp = b[f].px;
    for (let i = 0, o = 0; i < map.length; i++, o += stride) {
      map[i] += Math.abs(luma(ap, o) - luma(bp, o));
    }
  });
  return map;
}

/** How alike two such maps are: 0 apart, 1 the same places. */
function alike(a, b) {
  let ab = 0, aa = 0, bb = 0;
  for (let i = 0; i < a.length; i++) { ab += a[i] * b[i]; aa += a[i] * a[i]; bb += b[i] * b[i]; }
  return ab / Math.sqrt(aa * bb || 1);
}

/** The three maps as one picture: bass red, mids green, highs blue, each to its own strongest place. */
function partsMap(maps, { w, h }, tw, th) {
  const rgb = Buffer.alloc(tw * th * 3), top = maps.map(m => m.reduce((a, v) => Math.max(a, v), 1));
  for (let y = 0; y < th; y++) for (let x = 0; x < tw; x++) {
    const i = Math.floor(y * h / th) * w + Math.floor(x * w / tw);
    maps.forEach((m, c) => { rgb[(y * tw + x) * 3 + c] = 255 * Math.sqrt(m[i] / top[c]); });
  }
  return { w: tw, h: th, rgb };
}

/** How much of the screen a transparent frame covers, and how much of it shows over black and over white (0..100). */
function cover100(px) {
  let alpha = 0, dark = 0, light = 0, n = 0;
  for (let i = 0; i < px.length; i += 16, n++) {
    const a = px[i + 3], g = (px[i] + px[i + 1] + px[i + 2]) / 3;
    alpha += a;
    dark += g;
    light += Math.max(0, a - g);
  }
  return { alpha: alpha / n / 2.55, dark: dark / n / 2.55, light: light / n / 2.55 };
}

const median = a => [...a].sort((x, y) => x - y)[a.length >> 1] ?? 0;
const pct = v => `${v < 10 ? v.toFixed(1) : Math.round(v)}%`;
const effect = c => (c.change < 0.05 ? 'nothing visible' : `changes by ${c.change.toFixed(1)} (of 100)`
  + (c.share < 1 ? '' : `, ${pct(c.share)} of it visibly`));

const SRGB_LIN = Float32Array.from({ length: 256 }, (_, i) => { const v = i / 255; return v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4; });

/** White or black text over the picture: the contrast 95% of a region reaches. */
function textContrast(s, from, to) {
  const stride = s.stride ?? 3, px = s.px, start = Math.floor(from * s.h) * s.w, stop = Math.floor(to * s.h) * s.w;
  const ls = new Float32Array(stop - start);
  for (let p = start, k = 0; p < stop; p++, k++) {
    const i = p * stride;
    ls[k] = 0.2126 * SRGB_LIN[px[i]] + 0.7152 * SRGB_LIN[px[i + 1]] + 0.0722 * SRGB_LIN[px[i + 2]];
  }
  ls.sort();
  return { white: 1.05 / (ls[Math.floor(ls.length * 0.95)] + 0.05), black: (ls[Math.floor(ls.length * 0.05)] + 0.05) / 0.05 };
}

// ---- the run -----------------------------------------------------------------------------------------------------------

/**
 * Renders the preset over music and returns the lines to print; writes <out>_sheet.png and <out>_clip.mp4.
 * o.times: only these seconds, larger, with no clip and no findings; with o.song, seconds of the whole song ([]: 8 over it).
 */
export async function preview(stvis, out, o) {
  timeline(o.pause, o.play);
  setFps(o.fast ? 30 : 60);
  const over = o.transparent && o.over !== 'none';
  const till = Math.max(END, ...(o.times ?? []));
  const built = o.song && !o.audio && referenceTrack(MUSIC * RATE); // the built-in 10 s, round and round
  const track = built ? Float32Array.from({ length: (o.track?.length || SONG.length) * RATE }, (_, i) => built[i % built.length])
    : o.audio ? await readTrack(o.audio, o.song ? 0 : o.start ?? 0, o.song ? 0 : till + 1) : referenceTrack((till + 1) * RATE);
  const length = track.length / RATE;
  if (o.song) {
    if (!o.times.length) o.times = [0.02, 0.1, 0.25, 0.4, 0.55, 0.7, 0.85, 0.99].map(k => Math.floor(k * length));
    if (o.times.some(t => t >= length)) throw new Error(`--at: this song ends at ${Math.floor(length)} s`);
  }
  const rowCount = o.song ? at(Math.max(...o.times)) + 1 : at(till) + 1;
  const rows = !o.audio && !o.song
    ? referenceSpectra(track, rowCount, FPS)
    : Array.from({ length: rowCount }, (_, f) => spectrum(track, Math.round((f / FPS) * RATE) + 1024)); // before the engine: its watchdog counts frames
  const cover = readCover(o.cover ?? 'color'), e = await Engine.open(stvis, o), lines = [], whole = [];
  e.passes = o.passes;
  e.tier = o.tier;
  const total = FPS / 2 + (o.times ? at(Math.max(...o.times)) : at(END) - 1) + (o.times || o.fast ? 0 : 6 * 3 * FPS + (o.tier ? 0 : 2.5 * FPS + 24));
  step(`rendering ${o.width}x${o.height} on ${e.gpuName}`, { count: e.beat, total: Math.round(total), stall: 20e3, // until the process ends
    why: 'no frame came: a loop that never ends, in update.c or a shader, or ffmpeg stopped taking the clip' });
  const [x0, y0, side] = coverAt(o.width, o.height), light = over && o.over === 'light';
  const track1 = { ...SONG, ...o.track, ...(o.song && { length }) }, song = readSong(o.lyrics ?? 'words', e.Text, o.song ? length : 60);
  const pos = t => (o.song || t < PAUSE ? t : t < PLAY ? PAUSE : t < NEXT ? t - (PLAY - PAUSE) : t - (t < BACK ? NEXT : BACK));
  const scene = t => ({ t, pos: pos(t), reduceMotion: o.reduceMotion, overlay: over, coverRect: over ? [x0 / o.width, y0 / o.height, side / o.width, side / o.height] : undefined, playing: o.song || t < PAUSE || t >= PLAY,
    events: o.song ? [t + 10, t, 999, 999] : [t < PAUSE ? t + 10 : t < PLAY ? t - PAUSE : t - PLAY, t < NEXT ? t : t - (t < BACK ? NEXT : BACK), 999, 999] });
  let loadedOnce = false, coverTrackDirty = true;
  const begin = async () => { // half a second of silence first: the last run's sound must not ring into this one
    if (!loadedOnce) {
      e.cover(cover, light);
      e.load(o.set);
      e.track(track1, song);
      loadedOnce = true;
      coverTrackDirty = false;
    } else if (coverTrackDirty) {
      e.cover(cover, light);
      e.track(track1, song);
      coverTrackDirty = false;
    }
    // Silence-drain only needs the CPU/WASM audio analyzer; GPU state is immediately reset by e.load() below.
    for (let f = 0; f < FPS / 2; f++) e.drawNoop(scene(f / FPS), null);
    e.load(o.set);
  };

  const tw = o.times ? Math.min(270, Math.floor(1568 / Math.min(8, o.times.length)) - 4) : 192;
  let parts, alone;
  // What each part of the spectrum does: the same 2.5 s of the track, then without it (half size: only compared)
  if (!o.times && !o.fast) {
    e.size(o.width >> 1, o.height >> 1);
    const len = 2.8 * RATE;
    const { from, cut, low, mid, high } = !o.audio ? referenceParts(track) : computeParts(track, len);
    const all = sumSq(cut);
    if (!all) throw new Error('this stretch of the track is silent');
    const sub = (a, b) => { const out = new Float32Array(a.length); for (let i = 0; i < a.length; i++) out[i] = a[i] - b[i]; return out; };
    const tracks = [cut, cut, null, sub(cut, low), sub(cut, mid), sub(cut, high)];
    let runs, still;
    if (!over) {
      // GPU-downsampled + batched readback path: Run 0 warms up the audio analyzer with zero GPU work;
      // Runs 1..5 batch all 40 block-averages into 1 mapAsync overlapped with the next run.
      runs = new Array(tracks.length);
      still = new Array(2.5 * FPS);
      const pendingRuns = [];
      for (let ri = 0; ri < tracks.length; ri++) {
        const t = tracks[ri];
        await begin();
        if (ri === 0) {
          for (let f = 0; f < 2.5 * FPS; f++) e.drawNoop({ ...scene(f / FPS), playing: true }, t);
          runs[0] = [];
          continue;
        }
        const box = e.createBoxBatch(24, 40);
        let boxCount = 0;
        if (!t) {
          const sm = e.createSmallStream(2, 40);
          let stillIdx = FPS / 2;
          const onStillBatch = (mapped, count, sw, sh, frameBytes) => {
            for (let k = 0; k < count; k++) {
              const copy = new Uint8Array(frameBytes);
              copy.set(mapped.subarray(k * frameBytes, (k + 1) * frameBytes));
              still[stillIdx++] = { w: sw, h: sh, px: copy, stride: 4 };
            }
          };
          for (let f = 0; f < 2.5 * FPS; f++) {
            const need = f >= FPS / 2;
            if (!need) { e.renderOnly({ ...scene(f / FPS), playing: true }, null, true); continue; }
            const cmds = [];
            e.renderOnly({ ...scene(f / FPS), playing: true }, null, false, cmds);
            const enc = e.device.createCommandEncoder();
            sm.encode(enc);
            if (f % 3 === 0) box.encode(enc, boxCount++, 0);
            await sm.submit(enc, onStillBatch, cmds);
          }
          await sm.finish(onStillBatch);
        } else {
          for (let f = 0; f < 2.5 * FPS; f++) {
            const need = f >= FPS / 2 && f % 3 === 0;
            if (!need) { e.renderOnly({ ...scene(f / FPS), playing: true }, t, true); continue; }
            const cmds = [];
            e.renderOnly({ ...scene(f / FPS), playing: true }, t, false, cmds);
            const enc = e.device.createCommandEncoder();
            box.encode(enc, boxCount++, 0);
            cmds.push(enc.finish());
            e.device.queue.submit(cmds);
          }
        }
        const handle = box.submitCopy(boxCount);
        pendingRuns.push({ ri, promise: box.finishRGBA(handle, boxCount) });
      }
      for (const p of pendingRuns) runs[p.ri] = await p.promise;
    } else {
      runs = [];
      still = [];
      const half = playerScreen(e.w, e.h, light, cover);
      for (let ri = 0; ri < tracks.length; ri++) {
        const t = tracks[ri], frames = [];
        await begin();
        if (ri === 0) {
          for (let f = 0; f < 2.5 * FPS; f++) e.drawNoop({ ...scene(f / FPS), playing: true }, t);
          runs.push(frames);
          continue;
        }
        for (let f = 0; f < 2.5 * FPS; f++) {
          const px = await e.draw({ ...scene(f / FPS), playing: true }, t, (!t && f >= FPS / 2) || (f >= FPS / 2 && f % 3 === 0));
          if (f >= FPS / 2 && f % 3 === 0) frames.push(blocks(px, e.w, e.h));
          if (!t) {
            if (px) {
              layOver(px, half);
              still.push(small(e, px, 2));
            } else still.push(null);
          }
        }
        runs.push(frames);
      }
    }
    const [, full, ...less] = runs, maps = less.slice(1).map(x => where(full, x));
    const loss = less.map(x => mean(full.map((s, f) => compare(s, x[f]))).change);
    const part = [low, mid, high].map((x, i) => (sumSq(x) < all * 1e-4 ? 'not in this track' : loss[i + 1].toFixed(1)));
    alone = median(still.slice(FPS / 2, -17).map((_, f) => most(still, f + FPS / 2).change));
    lines.push(`with no sound, in 1 s: ${effect(compare(still[FPS], still[2 * FPS]))}`);
    lines.push(`what the sound changes (of 100, by areas, not fine detail; ${(from / RATE).toFixed(1)} to ${(from / RATE + 2.5).toFixed(1)} s): all of it ${loss[0].toFixed(1)}; the bass (under 250 Hz) ${part[0]}, the mids ${part[1]}, the highs (over 4 kHz) ${part[2]}`);
    const seen = [0, 1, 2].filter(i => loss[i + 1] >= 0.2), pairs = seen.flatMap((i, n) => seen.slice(n + 1).map(j => alike(maps[i], maps[j])));
    if (pairs.length && alone <= 0.5) { // in a picture that moves by itself every sound shifts everything: no telling whose place is whose
      const same = pairs.reduce((a, b) => a + b) / pairs.length, names = seen.map(i => ['bass', 'mids', 'highs'][i]).join(', ');
      lines.push(`${names} show in ${same > 0.9 ? 'THE SAME places: they look like one sound, give each its own' : same > 0.5 ? 'partly the same places' : 'places of their own'} (${same.toFixed(2)} alike; "who moves what" in the sheet)`);
    }
    parts = partsMap(maps.map((m, i) => (seen.includes(i) ? m : m.fill(0))), full[0], tw, Math.max(1, Math.round(o.height * tw / o.width)));
    e.size(o.width, o.height);
  }

  // The track, then a pause, play and a new track with another cover
  const found = o.times || o.fast ? [] : beats(rows), strongest = found.filter(f => f > 60).sort((a, b) => rise(b) - rise(a))[0] ?? at(6);
  function rise(f) { return rows[f + 4].subarray(6, 20).reduce((s, v) => s + v, 0) - rows[f - 2].subarray(6, 20).reduce((s, v) => s + v, 0); }
  const tops = o.times ?? [...(o.audio ? [1, 3, 5, 7, 9] : [1, 3.2, 5.2, 6.8, 9.6]), PLAY - 0.2, NEXT + 0.15, NEXT + 0.9];
  const names = o.times ? [] : [...(o.audio ? ['', '', '', '', ''] : ['calm', 'groove', 'build', 'drop', 'settle']), 'paused', 'new track', ''];
  const burst = o.times || o.fast ? [] : Array.from({ length: 8 }, (_, i) => strongest + i * 3);
  const last = o.times ? at(Math.max(...o.times)) : at(END) - 1;
  // pause and resume, frame by frame where it matters: the last playing frame, into the pause, the first frames back
  const turns = o.times ? [] : [['playing', at(PAUSE) - 1], ...[0.2, 0.5, 1, 2].filter(d => PAUSE + d < PLAY).map((d, i) => [`${i ? '' : 'pause '}+${d}s`, at(PAUSE + d)]),
    ['resume', at(PLAY)], ['+0.5s', at(PLAY + 0.5)]];
  const clip = !o.times && o.clip && getFfmpeg() ? startClip(`${out}_clip.mp4`, track, o) : null;
  const thumbs = new Map(), frames = [], change = [], bare = [], own = [], wholes = [];
  let last4, screen = over && playerScreen(o.width, o.height, light, cover), trail = null;
  let preBright = null, preDark = null;
  await begin();
  const useGpuCapture = !over && !clip && !(o.times?.length <= 4);
  if (useGpuCapture) {
    // Pipelined GPU small-frame + batched thumbnail/trail capture: ~16x less readback bandwidth & zero per-frame GPU stalls.
    const shotOrder = [...new Set([...tops.map(at), ...burst, ...turns.map(([, g]) => g)])].sort((a, b) => a - b);
    const shotSlot = new Map(shotOrder.map((f, i) => [f, i]));
    const needTrail = !o.times && alone > 1;
    const trailSlot = needTrail ? shotOrder.length : -1;
    const shotBox = e.createBoxBatch(tw, shotOrder.length + (needTrail ? 1 : 0));
    const sm = e.createSmallStream(4, o.fast ? 64 : 32);
    const capturedQueue = [];
    let qHead = 0;
    if (!o.times) { preBright = new Float64Array(last + 1); preDark = new Float64Array(last + 1); }
    for (let f = 0; f <= last; f++) change.push(0);
    const onSmallBatch = (mapped, count, sw, sh, frameBytes) => {
      const nPx = sw * sh;
      for (let k = 0; k < count; k++) {
        const f = capturedQueue[qHead++];
        const copy = new Uint8Array(frameBytes);
        copy.set(mapped.subarray(k * frameBytes, (k + 1) * frameBytes));
        const s = { w: sw, h: sh, px: copy, stride: 4 };
        change[f] = last4 ? compare(last4, s).change : 0;
        last4 = s;
        if (!o.times) {
          frames[f] = s;
          if (simdKernel) {
            const ld = simdKernel.lumaDarkRGBA(copy, nPx);
            preBright[f] = ld.bright;
            preDark[f] = ld.dark;
          } else {
            let v = 0, dk = 0;
            for (let i = 0; i < frameBytes; i += 4) {
              const y = 0.2126 * copy[i] + 0.7152 * copy[i + 1] + 0.0722 * copy[i + 2];
              v += y;
              if (y < 8) dk++;
            }
            preBright[f] = v / nPx / 2.55;
            preDark[f] = dk / nPx * 100;
          }
        }
      }
    };
    const nextCover = cover ? readCover('next') : null;
    for (let f = 0; f <= last; f++) {
      if ((f === at(NEXT) || f === at(BACK)) && !o.song) {
        const back = f === at(BACK);
        if (cover) e.cover(back ? cover : nextCover, light);
        e.track(back ? track1 : NEXT_SONG, song);
        coverTrackDirty = true;
      }
      const needShot = shotSlot.has(f);
      const look = !o.times || f % at(0.1) === 0 || needShot;
      if (!look) {
        e.renderOnly(scene(f / FPS), track, true);
        continue;
      }
      const cmds = [];
      e.renderOnly(scene(f / FPS), track, false, cmds);
      const enc = e.device.createCommandEncoder();
      sm.encode(enc);
      capturedQueue.push(f);
      if (needShot) shotBox.encode(enc, shotSlot.get(f), 0);
      if (needTrail && f >= strongest && f <= strongest + FPS) {
        shotBox.encode(enc, trailSlot, f === strongest ? 0 : light ? 2 : 1);
      }
      await sm.submit(enc, onSmallBatch, cmds);
    }
    const [shotImgs] = await Promise.all([
      shotBox.finishRGB(shotOrder.length + (needTrail ? 1 : 0)),
      sm.finish(onSmallBatch),
    ]);
    shotOrder.forEach((f, i) => thumbs.set(f, shotImgs[i]));
    if (needTrail) trail = shotImgs[trailSlot];
  } else {
    for (let f = 0; f <= last; f++) {
      if ((f === at(NEXT) || f === at(BACK)) && !o.song) {
        const back = f === at(BACK);
        if (cover) e.cover(back ? cover : readCover('next'), light);
        e.track(back ? track1 : NEXT_SONG, song);
        coverTrackDirty = true;
      }
      if (f === at(BACK) + 1 && !o.song && over) screen = playerScreen(o.width, o.height, light, cover);
      if (f === at(NEXT) + 1 && !o.song && cover && over) screen = playerScreen(o.width, o.height, light, readCover('next')); // a frame late: the first one shows the preset's own jump
      // only some moments (--at, --song): the shots, and a look every 0.1 s for the picture's change under the spectrum
      const px = await e.draw(scene(f / FPS), track, !o.times || f % at(0.1) === 0 || tops.some(t => at(t) === f));
      if (!px) {
        change.push(0);
        continue;
      }
      if (over) {
        if (!o.times) own.push(cover100(px));
        if (f % 30 === 0 && !o.times) bare.push(own.at(-1));
        layOver(px, screen);
      }
      if (!o.times && alone > 1 && f >= strongest && f <= strongest + FPS) { // what moves by itself: its paths
        const t = thumb(px, e.w, e.h, tw);
        trail = trail ? { ...t, rgb: t.rgb.map((v, i) => (light ? Math.min : Math.max)(v, trail.rgb[i])) } : t;
      }
      const s = small(e, px, 4);
      change.push(last4 ? compare(last4, s).change : 0);
      last4 = s;
      if (!o.times) frames.push(s);
      if (tops.some(t => at(t) === f) || burst.includes(f) || turns.some(([, g]) => g === f)) thumbs.set(f, thumb(px, e.w, e.h, tw));
      if (o.times?.length <= 4 && tops.some(t => at(t) === f)) { // few enough to look at whole, for a detail
        const s = new Sheet(e.w, e.h), file = `${out}_${+(f / FPS).toFixed(2)}s.png`;
        wholes.push(thumb(px, e.w, e.h, e.w));
        s.image(0, 0, wholes.at(-1));
        fs.writeFileSync(file, s.png());
        whole.push(file);
      }
      if (clip && !clip.failed && !clip.stdin.write(px)) await Promise.race([new Promise(r => clip.stdin.once('drain', r)), clip.done]);
    }
  }
  if (clip) {
    clip.stdin.end();
    const end = step('finishing the clip (ffmpeg)', { limit: 120e3, why: 'ffmpeg hangs: retry without --clip' });
    if (await clip.done !== 0) throw new Error('ffmpeg failed, its words are above');
    end();
  }

  // Compose the contact sheet and start parallel PNG compression BEFORE cost() so PNG encode overlaps with GPU timing!
  const same = JSON.stringify([o.src, tops, tw, o.width, o.height, o.audio, o.start, o.cover, o.track, o.lyrics, o.set, o.tier, o.over, o.reduceMotion, o.pause, o.play]);
  for (const f of fs.readdirSync(os.tmpdir())) { // about 1 MB each
    if (f.startsWith('stvis-preview-') && Date.now() - (fs.statSync(path.join(os.tmpdir(), f), { throwIfNoEntry: false })?.mtimeMs ?? Infinity) > 2 * 864e5) fs.rmSync(path.join(os.tmpdir(), f), { force: true });
  }
  const key = crypto.createHash('sha1').update(same).digest('hex').slice(0, 12), memo = path.join(os.tmpdir(), `stvis-preview-${key}.json`);
  let before = null;
  if (!o.times) {
    try { before = JSON.parse(fs.readFileSync(memo, 'utf8')); } catch { /* the first run */ }
    const hash = crypto.createHash('sha1').update(e.zip).digest('hex');
    const now = { hash, thumbs: tops.map(t => thumbs.get(at(t))).map(t => ({ ...t, rgb: t.rgb.toString('base64') })) };
    const lastMemo = !before ? null : before.hash === hash ? before.last : { thumbs: before.thumbs }; // run again unchanged: still the edit before
    fs.writeFileSync(memo, JSON.stringify({ ...now, last: lastMemo }));
    before = lastMemo?.thumbs.map(t => ({ ...t, rgb: Buffer.from(t.rgb, 'base64') }));
  }

  const th = thumbs.values().next().value.h, cols = Math.min(8, tops.length), line = th + 18;
  const groups = []; // rows of { label, image }
  const top = tops.map((t, i) => ({ label: `${+t.toFixed(2)}s ${names[i] ?? ''}`, image: thumbs.get(at(t)) }));
  const refs = o.reference && new Map(tops.map(t => [t, videoFrame(o.reference, t, e.w, e.h)]));
  for (let i = 0; i < top.length; i += cols) {
    groups.push(top.slice(i, i + cols));
    if (refs) groups.push(tops.slice(i, i + cols).map(t => ({ label: `reference ${+t.toFixed(2)}s`, image: thumb(refs.get(t), e.w, e.h, tw) })));
  }
  if (refs && whole.length) { // the whole frames: the reference left of the preset's
    whole.forEach((file, i) => {
      const s = new Sheet(2 * e.w + 8, e.h);
      s.image(0, 0, thumb(refs.get(tops[i]), e.w, e.h, e.w));
      s.image(e.w + 8, 0, wholes[i]);
      fs.writeFileSync(file, s.png());
    });
  }
  if (turns.length) groups.push(turns.map(([label, f]) => ({ label, image: thumbs.get(f) })));
  if (before) groups.push(before.map((image, i) => ({ label: `before ${+tops[i].toFixed(2)}s`, image })));
  const gain = movedGain((o.times ? tops.map(at) : burst).map(f => thumbs.get(f)));
  if (o.times) {
    for (let i = 0; i < top.length; i += cols) groups.push(top.slice(i, i + cols).map(({ image }, j) => (i + j ? { label: 'moved', image: moved(top[i + j - 1].image, image, gain) } : null)));
  } else if (burst.length) {
    groups.push(burst.map((f, i) => ({ label: `${(f / FPS).toFixed(2)}s ${i ? '' : 'beat'}`, image: thumbs.get(f) })));
    groups.push(burst.map((f, i) => (i ? { label: 'moved', image: moved(thumbs.get(burst[i - 1]), thumbs.get(f), gain) } : trail ? { label: 'paths in 1 s', image: trail } : { label: 'who moves what', image: parts })));
  }
  const width = Math.max(cols * (tw + 4) - 4, 780), sheet = new Sheet(width, groups.length * line + 150);
  groups.forEach((g, r) => g.forEach((c, i) => {
    if (!c) return;
    sheet.text(i * (tw + 4) + 2, r * line + 3, c.label);
    sheet.image(i * (tw + 4), r * line + 17, c.image);
  }));
  strip(sheet, groups.length * line + 4, rows.slice(0, last + 1), change, o.times ? tops : [...tops, strongest / FPS]);
  const sheetPngPromise = sheet.pngAsync();

  if (!o.times && change[1] > 4 && change[1] > 3 * change[2]) lines.push(`START: the first frame is ${change[1].toFixed(1)} (of 100) off the next one, a blink when the preset opens: start its state where it settles`);
  if (bare.length) {
    const m = k => median(bare.map(b => b[k]));
    lines.push(`above the player (${o.over ?? 'dark'} screen here): covers ${pct(m('alpha'))} of it; adds ${m('dark').toFixed(1)} of 100 to a black screen, takes ${m('light').toFixed(1)} from a white one (0: not seen there)`);
  }
  let cost = null;
  if (!o.times && !o.tier && !o.fast) { // timed while it plays, 2 s in
    await begin();
    for (let f = 0; f < 2 * FPS; f++) e.renderOnly(scene(f / FPS), track, true);
    cost = await e.cost();
  }
  if (o.fast) lines.push('DRAFT (--fast): 30 fps at a small size, no beat, sound-part, jump or cost findings; run without --fast before you share');
  if (!o.times) findings(lines, { alone, cov: own, calm: !o.audio, frames, change, rows, found, cover, engine: e, cost, fast: o.fast, preBright, preDark });

  fs.writeFileSync(`${out}_sheet.png`, await sheetPngPromise);
  return { lines, whole, sheet: `${out}_sheet.png`, clip: clip ? `${out}_clip.mp4` : null, before: !!before };
}

/** The spectrum (low at the bottom) and under it how much the picture changes at each frame, over the same seconds. */
function strip(sheet, y, rows, change, marks) {
  const W = sheet.w, n = rows.length, max = Math.max(1, change.slice(1).sort((a, b) => b - a)[3] ?? 0);
  const px = sheet.px, stride = W * 3;
  const x = t => Math.floor(t * FPS / n * W);
  for (let i = 0; i < W; i++) {
    const f0 = Math.floor(i * n / W), f1 = Math.min(change.length - 1, Math.floor((i + 1) * n / W));
    const r = rows[f0];
    for (let j = 0; j < 64; j++) {
      const rv = r[j], o = (y + 63 - j) * stride + i * 3;
      px[o] = rv * 255; px[o + 1] = rv * rv * 190; px[o + 2] = 60 * (1 - rv);
    }
    let c = 0;
    for (let f = f0; f <= f1; f++) if (change[f] > c) c = change[f];
    const bar = Math.min(50, Math.round(c / max * 50));
    for (let b = 0; b < bar; b++) {
      const o = (y + 118 - bar + b) * stride + i * 3;
      px[o] = 110; px[o + 1] = 200; px[o + 2] = 255;
    }
  }
  marks.forEach(t => sheet.rect(x(t), y, 1, 118, [120, 255, 120]));
  for (let s = 0; s < n / FPS; s += Math.ceil(n / FPS / 14)) sheet.text(x(s) + 2, y + 124, `${s}s`);
  sheet.text(4, y + 2, 'spectrum', [255, 255, 255], 1);
  sheet.text(4, y + 68, 'picture change', [255, 255, 255], 1);
}

function startClip(file, track, o) {
  const sound = path.join(os.tmpdir(), `stvis_${process.pid}.f32`), heard = track.slice(0, END * RATE);
  heard.fill(0, PAUSE * RATE, PLAY * RATE);
  fs.writeFileSync(sound, Buffer.from(heard.buffer));
  const p = spawn(getFfmpeg(), ['-v', 'error', '-y', '-f', 'rawvideo', '-pix_fmt', 'rgba', '-s', `${o.width}x${o.height}`, '-r', String(FPS), '-i', '-',
    '-f', 'f32le', '-ar', String(RATE), '-ac', '1', '-i', sound, '-vf', 'pad=ceil(iw/2)*2:ceil(ih/2)*2', '-c:v', 'libx264', '-preset', 'veryfast',
    '-crf', '18', '-pix_fmt', 'yuv420p', '-c:a', 'aac', '-shortest', file], { stdio: ['pipe', 'inherit', 'inherit'] });
  p.stdin.on('error', () => { p.failed = true; });
  p.done = new Promise(r => { p.on('error', () => r(1)); p.on('close', r); }).finally(() => fs.rmSync(sound, { force: true }));
  return p;
}

function findings(lines, { alone, cov, calm, frames, change, rows, found, cover, engine, cost, fast, preBright, preDark }) {
  const bright = preBright ? Array.from(preBright) : frames.map(s => {
    const stride = s.stride ?? 3, px = s.px;
    let v = 0;
    for (let i = 0; i < px.length; i += stride) v += luma(px, i);
    return v / (s.w * s.h) / 2.55;
  });
  const own = cov.length ? cov.map(l => l.dark) : bright; // the preset's own light, without the sample screen
  if (found.length) {
    const mid = (list, k) => median(list.map(x => x[k])), c = found.map(f => most(frames, f));
    lines.push(`each beat (${found.length} found, the middle one): ${effect({ change: mid(c, 'change'), share: mid(c, 'share') })}, most ${mid(c, 'after').toFixed(2)} s after it; with no sound, in the same time: ${alone.toFixed(1)}`);
    if (alone > mid(c, 'change') * 0.8) {
      const up = found.map(f => Math.max(...own.slice(f, f + 17)) / Math.max(own[f], 0.01) * 100 - 100);
      lines.push(`it moves by itself as much as on a beat, so the light tells more: ${Math.round(median(up))}% more light on a beat (under 5: the light does not show it; 10 to 40: gentle)`);
    }
  }
  if (calm) {
    const part = (a, from, to) => a.slice(at(from), at(to)).reduce((s, v) => s + v, 0) / at(to - from), more = a => Math.round(part(a, 6, 8.2) / Math.max(part(a, 1, 2.2), 0.01) * 100 - 100);
    const [lit, moves] = [more(own), more(change)], sign = v => `${v < 0 ? '' : '+'}${v}%`;
    lines.push(`the loud part against the calm start: light ${sign(lit)}, movement ${sign(moves)}${Math.max(Math.abs(lit), moves) < 15 ? ': THE SONG GETS BIG AND THE PICTURE DOES NOT' : ''}`);
  }
  pauseLines(lines, frames, change);
  lines.push(`new track${cover ? ' and cover' : ''}: ${effect(compare(frames[at(NEXT) - 1], frames[at(NEXT)]))} in its first frame (${change[at(NEXT) - 1].toFixed(1)} in the frame before)`);
  // a jump: far over the frames around it while the sound stays even
  const flux = rows.map((r, f) => (f ? r.reduce((s, v, i) => s + Math.abs(v - rows[f - 1][i]), 0) : 0)), even = median(flux);
  const near = f => [at(PAUSE), at(PLAY), at(NEXT)].some(b => f >= b - 1 && f < b + 12) || Math.max(...flux.slice(Math.max(0, f - 6), f + 4)) > 1.5 * even;
  const jumps = change.map((c, f) => (f > 30 && c > 2 && c > 8 * median(change.slice(f - 12, f + 13)) && !near(f) ? f : 0)).filter(Boolean);
  if (jumps.length && !fast) lines.push(`JUMPS with nothing in the sound to explain them at ${jumps.slice(0, 8).map(f => `${(f / FPS).toFixed(2)} s`).join(', ')}`);
  // flashes: the whole picture up and down by 10 or more
  let flashes = 0, from = bright[0], dir = 0;
  const times = [];
  bright.forEach((v, f) => { if (Math.abs(v - from) >= 10 && Math.sign(v - from) !== dir) { dir = Math.sign(v - from); from = v; times.push(f); } else if (Math.sign(v - from) === dir) from = v; });
  times.forEach((f, i) => { flashes = Math.max(flashes, times.filter((g, j) => j >= i && g < f + FPS).length / 2); });
  if (flashes > 3) lines.push(`FLASHES: ${flashes} a second (3 is the safe limit)`);
  if (!cov.length) { // over the player both would speak of the sample screen
    const mid = frames[at(6)], dark = preDark ? Array.from(preDark) : frames.map(s => {
      const stride = s.stride ?? 3, px = s.px;
      let n = 0;
      for (let i = 0; i < px.length; i += stride) n += luma(px, i) < 8;
      return n / (s.w * s.h) * 100;
    });
    lines.push(`brightness ${Math.round(median(bright))} of 100; ${pct(median(dark))} of the picture is black`);
    const c = [[0, 0.33], [0.33, 0.67], [0.67, 1]].map(([a, b]) => textContrast(mid, a, b));
    lines.push(`text over it, contrast (4.5 reads well): white ${c.map(x => x.white.toFixed(1)).join(' / ')}, black ${c.map(x => x.black.toFixed(1)).join(' / ')} (top / middle / bottom)`);
  }
  const stats = engine.M._malloc(15 * 8);
  engine.M._stvis_web_get_stats(stats);
  if (!cost) lines.push(`cost: not measured (${fast ? 'not in a draft' : engine.tier ? 'only without --tier' : 'this GPU has no clock to read, or is a program'})`);
  else {
    const all = cost.passes.reduce((a, b) => a + b, 0), by = cost.passes.map((v, i) => [engine.passes[i], Math.round(v / all * 100)]).filter(p => p[1] >= 5).sort((a, b) => b[1] - a[1]);
    lines.push(`${cost.ms > HEAVY ? 'TOO HEAVY FOR A PHONE, the app will draw it smaller and blurrier' : 'cost'}: about ${Math.round(cost.ms)} ms of GPU a frame on a mid phone at full size (right within 2 times, so a change of a few ms may be none; it has 16, at 60 fps 8): ${by.map(p => `${p[0]} ${p[1]}%`).join(', ')}`);
  }
  lines.push(`${(engine.M.HEAPF64[(stats >> 3) + 2] / 1048576).toFixed(1)} MB of 64 MB GPU memory at ${engine.w} x ${engine.h} (drawn here by ${engine.gpuName})`);
}

/**
 * The pause and the resume: a jump into either (far over a playing frame's change), a freeze at once, how long the
 * picture takes to come to rest and what still moves at the end of the pause.
 */
export function pauseLines(lines, frames, change) {
  const p = at(PAUSE), q = at(PLAY), playing = median(change.slice(p - FPS / 2, p));
  // the sound alone may change a frame as much as any playing frame changed
  const most = Math.max(0, ...change.slice(FPS / 2, p)), jump = c => c > Math.max(1.5, 4 * playing, most);
  const was = `a playing frame changes by ${playing.toFixed(1)}`;
  lines.push(`pause: its first frame changes by ${change[p].toFixed(1)} (${was})${jump(change[p]) ? ': A JUMP INTO THE PAUSE, ease into it' : ''}`);
  const rest = f => compare(frames[f], frames[Math.min(f + at(0.25), q - 1)]).change < 0.1; // still for a quarter second
  let settled = q - 1;
  while (settled > p && rest(settled - 1)) settled--;
  const held = compare(frames[p - 1], frames[q - 1]).change;
  if (playing > 0.3 && settled - p < at(0.3)) {
    lines.push(`after the pause: FROZE AT ONCE, at rest ${((settled - p) / FPS).toFixed(2)} s in, ${held < 1 ? 'holding the last playing picture' : `${held.toFixed(1)} off the last playing picture`} (a warning: fine when the preset means to hold its last frame; else ease into a paused look)`);
  } else {
    const end = compare(frames[q - FPS / 2], frames[q - 1]);
    lines.push(`after the pause: ${rest(q - 1 - at(0.25)) ? `at rest ${((settled - p) / FPS).toFixed(2)} s in` : end.share < 1 ? `still drifting after ${PLAY - PAUSE} s, unseen` : `STILL MOVING after ${PLAY - PAUSE} s`}; ${effect(end)} in its last 0.5 s`);
  }
  lines.push(`resume: its first frame changes by ${change[q].toFixed(1)}${jump(change[q]) ? `, more than any playing frame (${most.toFixed(1)}): A JUMP OUT OF THE PAUSE (a warning: the sound comes back at full at once; ease out of it unless the hit is meant)` : ''}`);
}
