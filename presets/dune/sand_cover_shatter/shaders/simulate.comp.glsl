#include "shaders/common.glsl"
// One thread per grain; grain i owns cell cellOf(i) of the G x G cover grid (common.glsl). Units: cover units (cu),
// 1 = the cover's width, origin its bottom-left, y up.
struct Grain {
    vec4 a;   // pos.xy (cu), vel.xy (cu/s)
    vec4 b;   // where the return started (cu), the velocity it had then
    vec4 c;   // colour (packColor, display-encoded), flight tag (which event), state 0 home 1 fly 2 return, look seed
};
stvis_buffer(0, Grain, grains);

vec3 sampleCell(vec2 bu, float A) {
    if (u_has_cover < 0.5) return mix(vec3(0.80, 0.64, 0.44), u_palette_primary.rgb, 0.3);
    return stvis_sample_image(u_cover_tex, cropUv(bu, A)).rgb;
}

vec2 hash2(uint id, uint salt) { return vec2(h01(id, salt), h01(id, salt + 101u)); }

// Smooth 2D value noise for the turbulence
float vn(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    uvec2 q = uvec2(ivec2(i) + 4096);
    float a = h01(q.x * 1973u + q.y * 9277u, 3u), b = h01((q.x + 1u) * 1973u + q.y * 9277u, 3u);
    float c = h01(q.x * 1973u + (q.y + 1u) * 9277u, 3u), d = h01((q.x + 1u) * 1973u + (q.y + 1u) * 9277u, 3u);
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}
vec2 curl(vec2 p) {
    float e = 0.05;
    float n1 = vn(p + vec2(0.0, e)), n2 = vn(p - vec2(0.0, e));
    float n3 = vn(p + vec2(e, 0.0)), n4 = vn(p - vec2(e, 0.0));
    return vec2(n1 - n2, n4 - n3) / (2.0 * e);
}

void main() {
    uint i = stvis_thread_id;
    if (float(i) >= u_count) return;
    uint cid = cellOf(i);
    uvec2 cell = uvec2(cid % G, cid / G);
    vec4 box = coverBox(u_resolution);
    float A = box.z / max(box.w, 1.0);
    vec2 bu = (vec2(cell) + 0.5) / GF;
    vec2 home = vec2(bu.x, bu.y / A);

    vec4 d0 = stvis_fetch(u_pass_0, ivec2(0, 0));
    vec4 d1 = stvis_fetch(u_pass_0, ivec2(1, 0));
    vec4 big = stvis_fetch(u_pass_0, ivec2(2, 0));
    vec4 gust = stvis_fetch(u_pass_0, ivec2(3, 0));
    vec4 c4 = stvis_fetch(u_pass_0, ivec2(4, 0));
    Grain g = grains[i];
    Flight f = flightOf(cell, big, gust, max(d1.w, 0.85 * d0.y));
    if (f.kind < 0.5) {
        // home: the composite draws its cell; write only on landing (the buffer is 12 MB a frame to rewrite)
        if (g.c.z != 0.0) { g.a = vec4(home, 0.0, 0.0); g.c.z = 0.0; grains[i] = g; }
        return;
    }
    float dt = clamp(u_dt, 0.001, 0.05);
    vec2 centre = vec2(0.5, 0.5 / A);
    if (f.kind > 2.5) {
        // shiver: lifted off the edge by the bass, a hair outwards and up the wind, trembling with the highs
        if (g.c.z != 3.0) g.c = vec4(packColor(sampleCell(bu, A)), 0.0, 3.0, h01(i, 23u));
        vec2 n = home - centre;
        n = abs(n.x) > abs(n.y) * A ? vec2(sign(n.x), 0.0) : vec2(0.0, sign(n.y));
        vec2 r2 = hash2(i, 31u);
        float ph = u_time * (9.0 + 8.0 * r2.x) + r2.y * 6.283;
        vec2 jit = vec2(sin(ph), cos(ph * 1.3)) * 0.0025 * (0.3 + d0.z);
        vec2 off = (n * (0.004 + 0.022 * r2.y) + vec2(0.006, 0.01) * r2.x) * f.t;
        g.a = vec4(home + off + jit * f.t, off);
        grains[i] = g;
        return;
    }
    float tag = f.kind + 2.0 * (f.kind < 1.5 ? c4.x : c4.y);
    vec2 epi = vec2(f.epi.x, f.epi.y / A);
    if (g.c.y != tag || g.c.z < 0.5) {
        // released: leaves its cell with the cover's colour there, thrown away from the epicentre
        vec3 col = sampleCell(bu, A);
        vec2 r2 = hash2(i, 17u);
        vec2 away = home - epi;
        float dist = length(away);
        vec2 dir = dist > 1e-4 ? away / dist : vec2(0.0, 1.0);
        float ang = (r2.x - 0.5) * 1.3;
        dir = vec2(dir.x * cos(ang) - dir.y * sin(ang), dir.x * sin(ang) + dir.y * cos(ang));
        float sp;
        if (f.kind < 1.5) {
            sp = f.strength * (0.6 + 1.6 * r2.y) * (1.3 - 0.6 * min(dist * 1.4, 1.0));
            dir = normalize(dir + vec2(0.0, 0.5));
        } else {
            // a gust lifts sand off the edge, outwards and up the wind
            dir = normalize(vec2(0.55, 1.0) + 0.7 * vec2(r2.x - 0.5, r2.y - 0.5) - 0.4 * (home - centre));
            sp = f.strength * (0.1 + 0.25 * r2.y);
        }
        // a grain already off its cell (a gust, the shiver) goes on from where it is
        bool off = g.c.z > 0.5;
        g.a = vec4(off ? g.a.xy : home, dir * sp + (off && g.c.z < 2.5 ? g.a.zw : vec2(0.0)));
        g.b = g.a;
        g.c = vec4(packColor(col), tag, 1.0, h01(i, 23u));
    }
    float since = f.t - f.tl.x;   // seconds since this grain's release
    float toBack = f.tl.y - f.tl.x;
    float dur = f.tl.z - f.tl.y;
    if (since < toBack) {
        // flight: gravity against the air's drag, the wind (more with the highs), eddies the mids stir up; a big
        // shatter's sand falls to a heap on the cover's bottom edge, a gust's hangs in the air
        vec2 p = g.a.xy, v = g.a.zw;
        float wind = clamp(stvis_param(2), 0.0, 2.0);
        float mids = d0.y, highs = d0.z;
        bool isBig = f.kind < 1.5;
        float k = isBig ? 1.0 : 0.75;
        vec2 acc = vec2(0.0, -1.05 * k);
        acc += vec2(0.18 + 0.3 * highs, 0.0) * wind * k;
        vec2 r = p - centre;
        float rl = max(length(r), 0.05);
        acc += vec2(-r.y, r.x) / rl * (0.08 + 0.5 * mids) * k * exp(-rl * 1.5);
        acc += curl(p * 3.2 + vec2(c4.z * 0.8, u_time * 0.09)) * (0.2 + 0.9 * mids) * k;
        v += (acc - v * 1.1) * dt;
        p += v * dt;
        if (isBig) {
            // the heap: each grain rests at its own depth under a dune-shaped profile, so they pile, not flatten
            float hx = (p.x - 0.5) / 0.42;
            float restY = 0.15 / A * exp(-hx * hx) * h01(i, 41u) + 0.002;
            if (p.y < restY) {
                p.y = restY;
                v.y = abs(v.y) * 0.12;
                v.x *= exp(-12.0 * dt);
            }
        }
        g.a = vec4(p, v);
        g.b = g.a;
        g.c.z = 1.0;
    } else {
        // the return: a cubic from where it was, leaving along its velocity, to land at rest exactly on its cell
        float s = clamp((since - toBack) / max(dur, 1e-3), 0.0, 1.0);
        vec2 p0 = g.b.xy, m0 = g.b.zw * dur * 0.8;
        float s2 = s * s, s3 = s2 * s;
        vec2 p = (2.0 * s3 - 3.0 * s2 + 1.0) * p0 + (s3 - 2.0 * s2 + s) * m0 + (-2.0 * s3 + 3.0 * s2) * home;
        vec2 dp = ((6.0 * s2 - 6.0 * s) * p0 + (3.0 * s2 - 4.0 * s + 1.0) * m0 + (-6.0 * s2 + 6.0 * s) * home) / max(dur, 1e-3);
        g.a = vec4(p, dp);
        g.c.z = 2.0;
    }
    grains[i] = g;
}
