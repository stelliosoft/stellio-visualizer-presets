// --- 3x5 digit font, readouts, grid ----------------------------------------------------------
in vec2 v_uv;
out vec4 frag_color;

// 3x5 glyphs as 15-bit masks, row 0 = top: 0-9, '.', '-', ' '
int glyph_mask(int g) {
    if (g == 0) return 31599; if (g == 1) return 9362; if (g == 2) return 29671; if (g == 3) return 29391;
    if (g == 4) return 23497; if (g == 5) return 31183; if (g == 6) return 31215; if (g == 7) return 29257;
    if (g == 8) return 31727; if (g == 9) return 31695; if (g == 10) return 2; if (g == 11) return 448;
    return 0;
}
// 1.0 inside glyph g drawn in a cell of size (3,5)*px whose bottom-left is at o (pixels)
float glyph(vec2 p, vec2 o, float px, int g) {
    vec2 q = (p - o) / px;
    if (q.x < 0.0 || q.y < 0.0 || q.x >= 3.0 || q.y >= 5.0) return 0.0;
    int col = int(q.x), row = 4 - int(q.y);
    int bit = row * 3 + (2 - col);
    return float((glyph_mask(g) >> bit) & 1);
}
// a number with `dec` decimals (<= 3) and up to 6 integer digits, left-aligned at o; returns coverage
float number(vec2 p, vec2 o, float px, float v, int dec) {
    float c = 0.0;
    float x = o.x;
    if (v < 0.0) { c += glyph(p, vec2(x, o.y), px, 11); x += 4.0 * px; v = -v; }
    float scale = pow(10.0, float(dec));
    float iv = floor(v * scale + 0.5);
    float ip = floor(iv / scale);
    int nd = 1;
    for (int i = 1; i < 7; i++) { if (ip >= pow(10.0, float(i))) nd = i + 1; }
    for (int i = 0; i < 7; i++) {
        if (i >= nd) break;
        float d = mod(floor(ip / pow(10.0, float(nd - 1 - i))), 10.0);
        c += glyph(p, vec2(x, o.y), px, int(d));
        x += 4.0 * px;
    }
    if (dec > 0) {
        c += glyph(p, vec2(x, o.y), px, 10);
        x += 4.0 * px;
        float fp = iv - ip * scale;
        for (int i = 0; i < 3; i++) {
            if (i >= dec) break;
            float d = mod(floor(fp / pow(10.0, float(dec - 1 - i))), 10.0);
            c += glyph(p, vec2(x, o.y), px, int(d));
            x += 4.0 * px;
        }
    }
    return clamp(c, 0.0, 1.0);
}
// a short label: up to 4 glyph codes (use 12 for blank)
float label4(vec2 p, vec2 o, float px, int a, int b, int c, int d) {
    return clamp(glyph(p, o, px, a) + glyph(p, o + vec2(4.0 * px, 0.0), px, b) +
                 glyph(p, o + vec2(8.0 * px, 0.0), px, c) + glyph(p, o + vec2(12.0 * px, 0.0), px, d), 0.0, 1.0);
}
float hline(float y, float at, float w) { return 1.0 - smoothstep(0.0, w, abs(y - at)); }
// FFT bin position (0..1) of a frequency, the core's log mapping 20 Hz..20 kHz (44.1/48 kHz)
float bin_of_hz(float hz) { return log(hz / 20.0) / log(1000.0); }
vec3 band_color(int b) {
    if (b == 0) return vec3(1.0, 0.25, 0.2);
    if (b == 1) return vec3(1.0, 0.8, 0.2);
    if (b == 2) return vec3(0.3, 1.0, 0.4);
    return vec3(0.3, 0.6, 1.0);
}
// ------------------------------------------------------------------------------------------------------------
// WASM context: update.c copies ctx fields to uniforms (u_mod): 0..9 bands[0..9], 10 lookahead_energy, 11 lookahead_bass,
// 12 bpm / 200, 13 beat_impulse, 14 energy, 15 fract(track_pos). One bar each; the shader's own u_energy / u_bpm beside
// for comparison (thin white ticks at bars 14 and 12).
void main() {
    vec2 p = gl_FragCoord.xy;
    float px = max(2.0, floor(u_resolution.x / 200.0));
    int i = int(v_uv.x * 16.0);
    float v = stvis_mod(i);
    float y = (v_uv.y - 0.12) / 0.78 * 1.5;
    vec3 c = vec3(0.0);
    float lx = fract(v_uv.x * 16.0);
    vec3 col = i < 10 ? band_color(i * 4 / 10) : vec3(0.8, 0.5, 1.0);
    if (lx > 0.15 && lx < 0.85 && y >= 0.0 && y <= v) c = col;
    float ref = i == 14 ? u_energy : (i == 12 ? u_bpm / 200.0 : -1.0);
    if (ref >= 0.0 && abs(y - ref) < 0.01) c = vec3(1.0);
    c += vec3(0.25) * hline(y, 1.0, 0.004);
    float t = number(p, vec2(float(i) * u_resolution.x / 16.0 + px, u_resolution.y * 0.02 + float(i % 2) * 7.0 * px), px, v, 2);
    c = mix(c, vec3(1.0), t);
    frag_color = vec4(c, 1.0);
}
