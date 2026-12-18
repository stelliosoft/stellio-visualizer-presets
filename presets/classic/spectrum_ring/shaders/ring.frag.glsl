#include "shaders/ring_common.glsl"
in vec2 v_uv;
out vec4 frag_color;

const float PI = 3.14159265;

vec3 own_color(float f) {   // f 0 lows .. 1 highs
    vec3 a = vec3(1.00, 0.24, 0.43);
    vec3 b = vec3(0.64, 0.35, 1.00);
    vec3 c = vec3(0.23, 0.84, 1.00);
    vec3 col = f < 0.5 ? mix(a, b, f * 2.0) : mix(b, c, f * 2.0 - 1.0);
    return pow(col, vec3(2.2));
}

// The bar's colour: the cover's accent, darker at the lows and lighter at the highs; the ring's own without a cover.
vec3 bar_color(float f, vec4 low, vec4 high) { return mix(own_color(f), mix(low.rgb, high.rgb, f), low.a); }

// Distances (px) from p to bar i and to its peak cap; p in px from the centre. The bar widens a little outward.
vec2 bar_dist(vec2 p, int i, float side, float r0, float len, float hw, out float lvl) {
    vec4 s = stvis_fetch(u_pass_0, ivec2(clamp(i, 0, BARS - 1), 0));
    lvl = s.r;
    float ang = (float(i) + 0.5) / float(BARS) * PI * side;   // 0 at the top, + clockwise
    vec2 dir = vec2(sin(ang), cos(ang));
    float u = dot(p, dir);
    float w = dot(p, vec2(dir.y, -dir.x));
    float top = r0 + max(s.r * len, 0.0);
    float uc = clamp(u, r0, top);
    float hwu = hw * (1.0 + 0.6 * (uc - r0) / len);
    float db = length(vec2(w, u - uc)) - hwu;
    // the cap: a solid flat block across the bar, a small gap past the tip of its peak
    float cr = r0 + s.g * len + hw + 4.5;
    float hwc = hw * (1.0 + 0.6 * s.g);
    vec2 q = abs(vec2(w, u - cr)) - vec2(hwc - 0.6, 2.4);
    float dc = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.6;
    if (s.g < 0.07) dc = 1e4;   // no stray caps on a silent bar
    return vec2(db, dc);
}

void main() {
    vec2 res = u_resolution;
    vec2 p = (v_uv - 0.5) * res;
    float md = min(res.x, res.y);
    vec4 g = stvis_fetch(u_pass_0, ivec2(BARS, 0));
    float breath = 1.0 + 0.03 * clamp(g.g, 0.0, 1.0);   // the low end's level swells the ring a little
    float r0 = md * 0.18 * breath;
    float len = md * 0.30;
    float r = length(p);
    float a = atan(p.x, p.y);              // 0 at the top
    float side = a < 0.0 ? -1.0 : 1.0;
    int i = int(floor(abs(a) / PI * float(BARS)));   // mirrored: the same bar left and right
    float hw = PI * r0 / float(BARS) * 0.32;

    vec4 low = stvis_fetch(u_pass_0, ivec2(BARS + 2, 0));
    vec4 high = stvis_fetch(u_pass_0, ivec2(BARS + 3, 0));
    vec3 col = mix(vec3(0.004, 0.005, 0.009), vec3(0.005), low.a);
    col += mix(vec3(0.012, 0.008, 0.022), low.rgb * 0.06, low.a) * (0.4 + clamp(g.b, 0.0, 1.0)) * exp(-r * r / (md * md * 0.12));

    float glowR = md * 0.010;
    bool nb = u_quality < 2.0;   // neighbours' glow and caps: High and Balanced
    for (int k = -1; k <= 1; k++) {
        if (k != 0 && !nb) continue;
        int j = i + k;
        if (j < 0 || j >= BARS) continue;
        float lvl;
        vec2 d = bar_dist(p, j, side, r0, len, hw, lvl);
        vec3 bc = bar_color((float(j) + 0.5) / float(BARS), low, high);
        float body = clamp(0.5 - d.x, 0.0, 1.0);
        float cap = clamp(0.5 - d.y, 0.0, 1.0);
        col += bc * body * (0.6 + 0.8 * lvl) * 1.5;
        col = mix(col, bc * 1.7, cap);   // the bar's own colour, brighter
        col += bc * exp(-max(d.x, 0.0) / glowR) * 0.03 * (0.3 + lvl);
    }

    col = col / (1.0 + col * 0.35);   // soft shoulder
    frag_color = vec4(pow(max(col, vec3(0.0)), vec3(1.0 / 2.2)), 1.0);
}
