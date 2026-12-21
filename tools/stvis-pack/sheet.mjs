// Pictures for an agent that reads stills, not video: frames with their times, what moved between them, the spectrum.
import zlib from 'node:zlib';

// 4x6 glyphs, one hex digit a row (bit 3 = left)
const GLYPHS = Object.fromEntries(('0:699960 1:262270 2:e16870 3:e161e0 4:99f110 5:f8e1e0 6:68e960 7:f12440 8:696960 9:697160 .:000040 -:00e000 +:04e400 '
  + '%:a24a00 /:124800 a:075700 b:897e00 c:078700 d:17970 e:06e700 f:34e440 g:075170 h:8e9900 i:404400 j:202a40 k:8aca00 l:444200 m:0fbb00 n:0e9900 '
  + 'o:069600 p:0e9e80 q:079710 r:0b8800 s:7861e0 t:4e4300 u:099700 v:09a400 w:09bf00 x:096900 y:099710 z:0f2f00').split(' ')
  .map(g => [g.slice(0, 1), g.slice(2).padEnd(6, '0')]));

const CRC = !zlib.crc32 && Uint32Array.from({ length: 256 }, (_, n) => { for (let k = 0; k < 8; k++) n = n & 1 ? 0xedb88320 ^ (n >>> 1) : n >>> 1; return n; });
const crc32 = zlib.crc32
  ? b => zlib.crc32(b) >>> 0
  : b => { let c = ~0; for (const v of b) c = CRC[(c ^ v) & 255] ^ (c >>> 8); return ~c >>> 0; };

const ADLER_MOD = 65521;
function adlerCombine(a1, a2, len2) {
  const rem = len2 % ADLER_MOD;
  let sum1 = a1 & 0xffff, sum2 = (rem * sum1) % ADLER_MOD;
  sum1 += (a2 & 0xffff) + ADLER_MOD - 1;
  sum2 += ((a1 >>> 16) & 0xffff) + ((a2 >>> 16) & 0xffff) + ADLER_MOD - rem;
  if (sum1 >= ADLER_MOD) sum1 -= ADLER_MOD;
  if (sum1 >= ADLER_MOD) sum1 -= ADLER_MOD;
  if (sum2 >= (ADLER_MOD << 1)) sum2 -= (ADLER_MOD << 1);
  if (sum2 >= ADLER_MOD) sum2 -= ADLER_MOD;
  return ((sum2 << 16) | sum1) >>> 0;
}

/** 4-way parallel zlib level-1 deflate across libuv worker threads; produces a standard single RFC-1950 zlib stream. */
async function deflateParallel(raw, chunks = 4) {
  if (raw.length < 256 * 1024) return new Promise((ok, no) => zlib.deflate(raw, { level: 1 }, (e, b) => (e ? no(e) : ok(b))));
  const step = Math.ceil(raw.length / chunks), slices = [];
  for (let i = 0; i < chunks; i++) {
    const a = i * step, b = Math.min(raw.length, (i + 1) * step);
    if (a < b) slices.push(raw.subarray(a, b));
  }
  const parts = await Promise.all(slices.map((sl, idx) => new Promise((resolve, reject) => {
    const isLast = idx === slices.length - 1, d = zlib.createDeflate({ level: 1 }), bufs = [];
    let bodyLen = 0;
    d.on('data', c => bufs.push(c));
    d.on('error', reject);
    d.on('end', () => {
      const out = Buffer.concat(bufs);
      resolve({
        body: isLast ? out.subarray(2, out.length - 4) : out.subarray(2, bodyLen),
        adler: out.readUInt32BE(out.length - 4),
        len: sl.length,
      });
    });
    if (isLast) d.end(sl);
    else {
      d.write(sl);
      d.flush(zlib.constants.Z_SYNC_FLUSH, () => {
        bodyLen = bufs.reduce((s, b) => s + b.length, 0);
        d.end();
      });
    }
  })));
  let adler = parts[0].adler;
  for (let i = 1; i < parts.length; i++) adler = adlerCombine(adler, parts[i].adler, parts[i].len);
  const hdr = Buffer.from([0x78, 0x01]), trl = Buffer.allocUnsafe(4);
  trl.writeUInt32BE(adler, 0);
  return Buffer.concat([hdr, ...parts.map(p => p.body), trl]);
}

function wrapPng(w, h, idat) {
  const chunk = (type, data) => {
    const b = Buffer.allocUnsafe(12 + data.length);
    b.writeUInt32BE(data.length, 0);
    b.write(type, 4, 'latin1');
    data.copy(b, 8);
    b.writeUInt32BE(crc32(b.subarray(4, 8 + data.length)), 8 + data.length);
    return b;
  };
  const head = Buffer.alloc(13);
  head.writeUInt32BE(w, 0);
  head.writeUInt32BE(h, 4);
  head.set([8, 2], 8);
  return Buffer.concat([Buffer.from('\x89PNG\r\n\x1a\n', 'latin1'), chunk('IHDR', head), chunk('IDAT', idat), chunk('IEND', Buffer.alloc(0))]);
}

export class Sheet {
  constructor(w, h, bg = 24) {
    this.w = w;
    this.h = h;
    this.px = Buffer.alloc(w * h * 3, bg);
  }

  set(x, y, r, g, b) {
    if (x < 0 || y < 0 || x >= this.w || y >= this.h) return;
    const i = (y * this.w + x) * 3;
    this.px[i] = r;
    this.px[i + 1] = g;
    this.px[i + 2] = b;
  }

  rect(x, y, w, h, [r, g, b]) {
    const x0 = Math.max(0, x), x1 = Math.min(this.w, x + w), y0 = Math.max(0, y), y1 = Math.min(this.h, y + h);
    if (x0 >= x1 || y0 >= y1) return;
    const px = this.px, stride = this.w * 3;
    for (let j = y0; j < y1; j++) {
      let o = j * stride + x0 * 3;
      const end = j * stride + x1 * 3;
      for (; o < end; o += 3) { px[o] = r; px[o + 1] = g; px[o + 2] = b; }
    }
  }

  text(x, y, s, color = [235, 235, 235], k = 2) {
    for (const ch of s.toLowerCase()) {
      const g = GLYPHS[ch];
      if (g) [...g].forEach((d, j) => { for (let i = 0; i < 4; i++) if (parseInt(d, 16) >> (3 - i) & 1) this.rect(x + i * k, y + j * k, k, k, color); });
      x += 5 * k;
    }
    return x;
  }

  /** A thumbnail { w, h, rgb } at (x, y). */
  image(x, y, t) {
    for (let j = 0; j < t.h; j++) t.rgb.copy(this.px, ((y + j) * this.w + x) * 3, j * t.w * 3, (j + 1) * t.w * 3);
  }

  _rawScanlines() {
    const { w, h, px } = this, rowBytes = w * 3, raw = Buffer.allocUnsafe((rowBytes + 1) * h);
    for (let y = 0; y < h; y++) {
      const dst = y * (rowBytes + 1);
      raw[dst] = 0;
      px.copy(raw, dst + 1, y * rowBytes, (y + 1) * rowBytes);
    }
    return raw;
  }

  png() {
    return wrapPng(this.w, this.h, zlib.deflateSync(this._rawScanlines(), { level: 1 }));
  }

  async pngAsync() {
    return wrapPng(this.w, this.h, await deflateParallel(this._rawScanlines()));
  }
}

/** RGBA frame to a tw-wide thumbnail, box averaged. */
export function thumb(frame, w, h, tw) {
  const th = Math.max(1, Math.round(h * tw / w)), rgb = Buffer.alloc(tw * th * 3);
  for (let y = 0; y < th; y++) {
    const y0 = Math.floor(y * h / th), y1 = Math.max(y0 + 1, Math.floor((y + 1) * h / th));
    for (let x = 0; x < tw; x++) {
      const x0 = Math.floor(x * w / tw), x1 = Math.max(x0 + 1, Math.floor((x + 1) * w / tw));
      let r = 0, g = 0, b = 0;
      for (let j = y0; j < y1; j++) for (let i = x0; i < x1; i++) {
        const a = (j * w + i) * 4;
        r += frame[a];
        g += frame[a + 1];
        b += frame[a + 2];
      }
      const n = (y1 - y0) * (x1 - x0), o = (y * tw + x) * 3;
      rgb[o] = r / n;
      rgb[o + 1] = g / n;
      rgb[o + 2] = b / n;
    }
  }
  return { w: tw, h: th, rgb };
}

/** What differs between two thumbnails: the second one in dim grey, brighter parts orange, darker parts blue. */
export function moved(a, b, gain) {
  const rgb = Buffer.alloc(b.rgb.length);
  for (let i = 0; i < rgb.length; i += 3) {
    const d = (b.rgb[i] + b.rgb[i + 1] + b.rgb[i + 2] - a.rgb[i] - a.rgb[i + 1] - a.rgb[i + 2]) / 3;
    const grey = (b.rgb[i] + b.rgb[i + 1] + b.rgb[i + 2]) / 12, k = Math.min(1, Math.abs(d) * gain / 255);
    const c = d > 0 ? [255, 150, 30] : [40, 140, 255];
    for (let j = 0; j < 3; j++) rgb[i + j] = grey * (1 - k) + c[j] * k;
  }
  return { w: b.w, h: b.h, rgb };
}

/** The gain at which the strongest change of a row of thumbnails shows in full colour (at least 10 of 255 does). */
export function movedGain(images) {
  let max = 10;
  images.slice(1).forEach((b, k) => { for (let i = 0; i < b.rgb.length; i++) max = Math.max(max, Math.abs(b.rgb[i] - images[k].rgb[i])); });
  return 255 / max;
}
