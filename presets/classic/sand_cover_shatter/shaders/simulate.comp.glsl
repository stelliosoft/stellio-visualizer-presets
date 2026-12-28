#include "shaders/common.glsl"
// One thread per grain; grain i owns cell cellOf(i) of the G x G cover grid (common.glsl). Units: cover units (cu),
// 1 = the cover's width, origin its bottom-left, y up.
struct Grain {
    vec4 a;   // pos.xy (cu), vel.xy (cu/s)
    vec4 b;   // where the return or the gathering started (cu), the velocity it had then; sand cover: how far its band lights it
    vec4 c;   // colour (packColor, display-encoded), tag (which play or pause), state 0 home 1 fly 2 return 4 sand
              // cover 5 gathering, look seed
};
stvis_buffer(0, Grain, grains);

vec3 sampleCell(vec2 bu, float A) {
    if (u_has_cover < 0.5) return mix(vec3(0.80, 0.64, 0.44), u_palette_accent.rgb, 0.3);
    return stvis_sample_image(u_cover_tex, cropUv(bu, A)).rgb;
}

const float CARRY = 0.55;   // how far a held level carries the sand: the rest of the room is the hits'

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
    vec4 big = stvis_fetch(u_pass_0, ivec2(2, 0));
    vec4 gat = stvis_fetch(u_pass_0, ivec2(3, 0));
    vec4 c4 = stvis_fetch(u_pass_0, ivec2(4, 0));
    float form = stvis_fetch(u_pass_0, ivec2(5, 0)).w;
    Grain g = grains[i];
    if (u_has_cover > 0.5 && stvis_sample_image(u_cover_tex, cropUv(bu, A)).a < 0.5) { // a round cover's clear corner: no grain
        if (g.c.z != 0.0) { g.c.z = 0.0; grains[i] = g; }
        return;
    }
    Flight f = flightOf(cell, big, gat, form);
    if (f.kind < 0.5) {
        // home: the composite draws its cell; write only on landing (the buffer is 12 MB a frame to rewrite)
        if (g.c.z != 0.0) { g.a = vec4(home, 0.0, 0.0); g.c.z = 0.0; grains[i] = g; }
        return;
    }
    float dt = clamp(u_dt, 0.001, 0.05);
    vec2 centre = vec2(0.5, 0.5 / A);
    vec2 r = home - centre;
    float rl = max(length(r), 1e-3);
    vec2 dir = r / rl;
    if (f.kind > 4.5) {
        // gathering after a pause: from wherever it is, out on a breath and drawn in, to land at rest on its cell
        float gtag = 2.0 + 2.0 * c4.y;
        if (g.c.y != gtag) {
            if (g.c.z < 0.5) g.a = vec4(home, 0.0, 0.0);
            g.b = g.a;
            g.c.y = gtag;
        }
        float dur = f.tl.z;
        float s = clamp(f.t / dur, 0.0, 1.0);
        vec2 v0 = g.b.zw;
        float vl = length(v0);
        if (vl > 2.0) v0 *= 2.0 / vl;
        vec2 p0 = g.b.xy, m0 = v0 * dur * 0.5;
        float s2 = s * s, s3 = s2 * s;
        vec2 p = (2.0 * s3 - 3.0 * s2 + 1.0) * p0 + (s3 - 2.0 * s2 + s) * m0 + (-2.0 * s3 + 3.0 * s2) * home;
        vec2 dp = ((6.0 * s2 - 6.0 * s) * p0 + (3.0 * s2 - 4.0 * s + 1.0) * m0 + (-6.0 * s2 + 6.0 * s) * home) / dur;
        float q = h01(i, 61u);
        vec2 loose = (dir * (0.008 + 0.05 * q * q) + vec2(-dir.y, dir.x) * 0.025 * (h01(i, 63u) - 0.3)) * smoothstep(0.0, 0.2, rl);
        p += loose * sin(PI * s);
        dp += loose * PI * cos(PI * s) / dur;
        g.a = vec4(p, dp);
        g.c.z = 5.0;
        grains[i] = g;
        return;
    }
    if (f.kind > 3.5) {
        // the sand cover while playing: each grain hears one band, the lows round the bottom of the cover, the highs
        // round its top (both sides alike, a few neighbours mixed in). Two things move it: the band's hit throws it at
        // once, its place set and not pushed there, so the throw is on the frame the hit is heard, and each grain falls
        // back at its own pace on its own curve; the band's level carries it slowly: the lows roll their grains outwards,
        // the mids carry theirs round eddies, the highs' hop.
        float q1 = h01(i, 51u), q2 = h01(i, 53u), q3 = h01(i, 57u);
        float th = atan(abs(r.x), -r.y) / PI;
        float band = clamp(mix(0.42, th, smoothstep(0.02, 0.20, rl)) + (q3 - 0.5) * 0.16, 0.0, 1.0);
        int bi = int(band * float(BANDS - 1) + 0.5);
        vec4 own = stvis_fetch(u_pass_0, ivec2(bi, 1)), loud = stvis_fetch(u_pass_0, ivec2(5, 0));
        // how big the song is now against its own loudest, and a little how loud it is at all: a lone guitar is no drum kit
        float open = mix(0.2, 1.0, smoothstep(0.35, 0.95, loud.y / max(loud.z, 1e-3))) * pow(clamp(loud.x / 1.1, 0.1, 1.0), 0.42);
        float low = 1.0 - smoothstep(0.22, 0.42, band), high = smoothstep(0.60, 0.80, band), mid = 1.0 - low - high;
        float lvl = own.x * open, hit = max(stvis_fetch(u_pass_0, ivec2(bi, 2)).x, (1.0 - smoothstep(0.28, 0.48, band)) * stvis_fetch(u_pass_0, ivec2(6, 0)).x) * open;
        float phase = own.z, turn = c4.z;
        float far = q1 * q1 * q1;   // most grains keep the picture, the rest fly
        float out0 = smoothstep(0.0, 0.5, rl);
        // lows: pushed outwards, in swells that roll on for as long as the band sounds
        float bend = sin(home.x * 8.0 - turn * 0.5) + 0.6 * sin(home.x * 17.0 + turn * 0.35 + 2.0);   // no round front
        vec2 off = dir * low * out0 * (0.036 + 0.014 * bend + 0.028 * sin(rl * 20.0 + 1.8 * bend - d0.w) + 0.16 * far * far);
        // mids: neighbours carried together round broad eddies, some far, drawn out into strands
        vec2 e = home * 6.5;
        vec2 eddy = vec2(sin(e.y + turn) + 0.6 * sin(e.x * 1.7 - turn * 1.3), cos(e.x - turn * 0.9) + 0.6 * cos(e.y * 1.6 + turn));
        off += mid * (0.030 + 0.080 * far) * eddy;
        // highs: hops, each grain at its own time
        float hop = fract(phase * (0.45 + 0.4 * q2) + q3 * 17.0);
        off += high * (0.006 + 0.24 * far * q1) * vec2((q2 - 0.5) * 1.4 * hop, 4.0 * hop * (1.0 - hop));
        // along the rim a third of the grains stream out, as far as their band is loud: the spectrum round the cover
        vec2 ar = abs(r) * vec2(1.0, A);
        float rim = smoothstep(0.36, 0.5, max(ar.x, ar.y));
        float run = fract(phase * 0.22 + q2 * 7.0);
        // (a band's lately held level keeps them streaming between its notes)
        off = off * lvl + dir * rim * step(0.66, q3) * run * (0.35 + 0.65 * q1) * (0.15 * lvl + 0.14 * open * sqrt(min(own.w * 2.0, 1.0)));
        float k = clamp(stvis_param(1), 0.0, 2.0) * f.t;
        off *= k * mix(CARRY, 0.75, mid);
        // the throw: most grains go together, in the same swells and eddies, so the picture bends like a dune; a few, others
        // each time, fly far and every way
        uint draw = uint(u_time * 3.0 + h01(i, 59u)) * 16u;   // each at its own moment: all at once twitched off the music
        float t1 = h01(i, 200u + draw), t2 = h01(i, 201u + draw);
        float fly = t1 * t1 * t1, ca = (h01(i, 202u + draw) - 0.5) * 2.2;
        vec2 flown = dir * out0 * fly * fly * (0.36 * low + 0.26 * mid) + mid * 0.09 * fly * eddy
                   + vec2(0.0, high * smoothstep(0.05, 0.42, rl) * 0.24 * fly * t2);
        vec2 toss = dir * low * out0 * (0.042 + 0.018 * bend + 0.030 * sin(rl * 20.0 + 1.8 * bend - d0.w))
                  + mid * ((0.009 + 0.019 * out0) * eddy + 0.026 * out0 * dir)
                  + vec2(0.0, high * smoothstep(0.05, 0.42, rl) * (0.014 + 0.008 * bend))
                  + flown * cos(ca) + vec2(-flown.y, flown.x) * sin(ca);
        toss *= hit * k;
        bool on = g.c.z == 4.0;
        vec4 last = on ? g.b : vec4(0.0);
        // the farther out, the longer the way back, and the more it curls
        float ll = length(last.yz), loose = smoothstep(0.05, 0.14, ll);
        float fall = exp(-dt / (mix(0.19, 0.12, high) + 0.45 * q2 * loose));
        float wa = (q1 - 0.5) * 8.0 * loose * dt;
        vec2 thrown = (last.yz * cos(wa) + vec2(-last.z, last.y) * sin(wa)) * fall;
        if (dot(toss, toss) > dot(thrown, thrown)) thrown = mix(thrown, toss, 1.0 - exp(-dt / 0.010));   // most of it in one frame
        float glow = max(hit, last.w * fall);
        // carried: eased to its place; thrown: there now. b.yz keeps the throw, b.w its light
        if (g.c.z < 0.5) g.a = vec4(home, 0.0, 0.0);
        vec2 was = g.a.xy, carried = was - last.yz, to = mix(carried, home + off, 1.0 - exp(-dt / 0.09));
        g.a = vec4(to + thrown, (to - carried + 0.15 * (thrown - last.yz)) / dt);   // short streaks: loose sand, no bristles
        g.b = vec4((0.7 * lvl + 0.35 * glow) * f.t * (1.0 + 0.5 * high), thrown, glow);
        g.c = vec4(packColor(sampleCell(bu, A)), -1.0, 4.0, h01(i, 23u));
        grains[i] = g;
        return;
    }
    float tag = 1.0 + 2.0 * c4.x;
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
        float sp = 0.2 * f.strength * (0.6 + 1.6 * r2.y) * (1.3 - 0.6 * min(dist * 1.4, 1.0));   // a small burst
        dir = normalize(dir + vec2(0.0, 0.5));
        // a grain already off its cell (still gathering) goes on from where it is
        bool off = g.c.z > 0.5;
        g.a = vec4(off ? g.a.xy : home, dir * sp + (off ? g.a.zw : vec2(0.0)));
        g.b = g.a;
        g.c = vec4(packColor(col), tag, 1.0, h01(i, 23u));
    }
    float since = f.t - f.tl.x;   // seconds since this grain's release
    float toBack = f.tl.y - f.tl.x;
    float dur = f.tl.z - f.tl.y;
    if (since < toBack) {
        // flight: gravity against the air's drag, the wind (more with the highs), eddies the mids stir up; the sand
        // falls to a heap on the cover's bottom edge
        vec2 p = g.a.xy, v = g.a.zw;
        float wind = clamp(stvis_param(2), 0.0, 2.0);
        float mids = d0.y, highs = d0.z;
        vec2 acc = vec2(0.0, -1.05);
        acc += vec2(0.18 + 0.3 * highs, 0.0) * wind;
        vec2 r = p - centre;
        float rl = max(length(r), 0.05);
        acc += vec2(-r.y, r.x) / rl * (0.08 + 0.5 * mids) * exp(-rl * 1.5);
        acc += curl(p * 3.2 + vec2(c4.z * 0.8, u_time * 0.09)) * (0.2 + 0.9 * mids);
        v += (acc - v * 1.1) * dt;
        p += v * dt;
        // the heap: each grain rests at its own depth under a dune-shaped profile, so they pile, not flatten
        float hx = (p.x - 0.5) / 0.42;
        float restY = 0.15 / A * exp(-hx * hx) * h01(i, 41u) + 0.002;
        if (p.y < restY) {
            p.y = restY;
            v.y = abs(v.y) * 0.12;
            v.x *= exp(-12.0 * dt);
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
