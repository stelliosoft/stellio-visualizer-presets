// Pictures for an agent that reads stills, not video: frames with their times, what moved between them, the spectrum.
import zlib from 'node:zlib';

// 4x6 glyphs, one hex digit a row (bit 3 = left)
const GLYPHS = Object.fromEntries(('0:699960 1:262270 2:e16870 3:e161e0 4:99f110 5:f8e1e0 6:68e960 7:f12440 8:696960 9:697160 .:000040 -:00e000 +:04e400 '
  + '%:a24a00 /:124800 a:075700 b:897e00 c:078700 d:17970 e:06e700 f:34e440 g:075170 h:8e9900 i:404400 j:202a40 k:8aca00 l:444200 m:0fbb00 n:0e9900 '
  + 'o:069600 p:0e9e80 q:079710 r:0b8800 s:7861e0 t:4e4300 u:099700 v:09a400 w:09bf00 x:096900 y:099710 z:0f2f00').split(' ')
  .map(g => [g.slice(0, 1), g.slice(2).padEnd(6, '0')]));

const CRC = Uint32Array.from({ length: 256 }, (_, n) => { for (let k = 0; k < 8; k++) n = n & 1 ? 0xedb88320 ^ (n >>> 1) : n >>> 1; return n; });
const crc32 = b => { let c = ~0; for (const v of b) c = CRC[(c ^ v) & 255] ^ (c >>> 8); return ~c >>> 0; };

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
    for (let j = y; j < y + h; j++) for (let i = x; i < x + w; i++) this.set(i, j, r, g, b);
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

  png() {
    const { w, h, px } = this, raw = Buffer.alloc((w * 3 + 1) * h);
    for (let y = 0; y < h; y++) px.copy(raw, y * (w * 3 + 1) + 1, y * w * 3, (y + 1) * w * 3);
    const chunk = (type, data) => {
      const b = Buffer.alloc(12 + data.length);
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
    return Buffer.concat([Buffer.from('\x89PNG\r\n\x1a\n', 'latin1'), chunk('IHDR', head),
      chunk('IDAT', zlib.deflateSync(raw, { level: 4 })), chunk('IEND', Buffer.alloc(0))]);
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
