// Shared helpers: hashes, value noise, the lyric box on screen.

float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

vec3 hash32(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    p3 += dot(p3, p3.yxz + 33.33);
    return fract((p3.xxy + p3.yzz) * p3.zyx);
}

float vnoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    float a = hash12(i);
    float b = hash12(i + vec2(1.0, 0.0));
    float c = hash12(i + vec2(0.0, 1.0));
    float d = hash12(i + vec2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// The lyric box on screen, 512 x 128 units, in pixels: xy = bottom-left corner, zw = size.
vec4 lyric_box(vec2 res, float width_scale) {
    // a line's picture has 12 of 512 units empty each side: the text spans 92 % of the screen's width at most
    float bw = min(0.96 * res.x, 1.15 * res.y) * width_scale;
    float bh = bw * 0.25;
    float cy = res.y * (res.y > res.x ? 0.34 : 0.33);
    return vec4(0.5 * res.x - 0.5 * bw, cy - 0.5 * bh, bw, bh);
}

// The box holds the sung line and, smaller, the next one under it, both centred. Where a point of the box (0..1) lies
// in u_lyrics_tex, whose width is the box's 512 units: line 0 sung, 1 next; outside that line's text: (-1, -1).
vec2 lyric_uv(vec2 box_uv, int line) {
    vec4 s = stvis_lyric_line(0);
    vec4 n = stvis_lyric_line(1);
    float gap = n.w > 0.0 ? 8.0 / 128.0 : 0.0;
    float top = 0.5 + 0.5 * (s.w + gap + 0.77 * n.w);
    vec4 r = line == 0 ? s : n;
    float k = line == 0 ? 1.0 : 0.77;
    vec2 uv = vec2(0.5 + (box_uv.x - 0.5) / k, r.y + r.w - (top - box_uv.y - (line == 0 ? 0.0 : s.w + gap)) / k);
    return uv.y >= r.y && uv.y <= r.y + r.w ? uv : vec2(-1.0);
}
