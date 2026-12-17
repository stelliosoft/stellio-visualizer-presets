// Dune Sand: up to 1,048,576 sand grains in a world fitted to the photo (pinhole camera 1 unit above a ground
// plane, horizon at photo v = VH). Wind blows towards -X (screen left), over the lit crest into the shaded lee.
// Classes by id fraction (tiers keep the mix because u_count scales):
//   0 plume       grains torn off the main crest, rising as a thin sheet then sinking into the lee   45 %
//   1 saltation   grains hopping and creeping over the lit windward face, settling when the wind drops 25 %
//   2 drift       airborne grains at every depth, wind + turbulence                                   27 %
//   3 near        a few grains flying past the lens (defocused)                                         3 %
struct Grain {
    vec4 pos;   // world X, Y (height), Z (depth), life left (s); life <= 0 = waiting to spawn
    vec4 vel;   // world velocity, w = the look: an integer < 2^24 (exact in a float), see packLook
};
stvis_buffer(0, Grain, grains);

const float VH = 0.73;     // horizon height in photo uv
const float FL = 1.6;      // focal length, photo-height units
const float CAMH = 1.0;    // camera height (1 unit ~ 1.6 m)
const float TAU = 6.2831853;

uint pcg(uint v) {
    uint s = v * 747796405u + 2891336453u;
    uint w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u;
    return (w >> 22u) ^ w;
}
float h01(uint id, uint salt) { return float(pcg(pcg(id) + salt) >> 8u) * (1.0 / 16777216.0); }

// The look the draw reads: class (2 bits), seed (6 bits, 1..63 so a live entry is never 0), opacity (8 bits) and
// display-encoded sunlight (8 bits, 0..2), so the grain vertex shader does no lighting of its own.
uint seedBits(float seed) { return 1u + uint(clamp(seed, 0.0, 1.0) * 62.99); }
float seedOf(uint bits) { return (float(bits) - 0.5) / 63.0; }
float packLook(int cls, float seed, float alpha, float lightEnc) {
    uint a = uint(clamp(alpha, 0.0, 1.0) * 255.0 + 0.5);
    uint l = uint(clamp(lightEnc * 0.5, 0.0, 1.0) * 255.0 + 0.5);
    return float((uint(cls) << 22u) | (seedBits(seed) << 16u) | (a << 8u) | l);
}

// World maths is in the original photo's uv (3264 x 2448, 4:3). The asset is its 2048 x 2048 crop PHOTO_SUB
// (origin, size in original uv): the original's sharpest square around the crest, the sky's top 8 % dropped.
float photoAspect() { return 1.3333333; }
const vec4 PHOTO_SUB = vec4(0.20496, 0.0, 0.68995, 0.91993);

vec3 groundAt(vec2 uv) {
    float z = FL * CAMH / max(VH - uv.y, 0.012);
    return vec3((uv.x - 0.5) * photoAspect() * z / FL, 0.0, z);
}

// The main crest (lit / shade edge), photo uv, from the near end (bottom right) up to the summit
const vec2 C0 = vec2(0.760, -0.02);
const vec2 C1 = vec2(0.700, 0.067);
const vec2 C2 = vec2(0.650, 0.133);
const vec2 C3 = vec2(0.600, 0.217);
const vec2 C4 = vec2(0.550, 0.300);
const vec2 C5 = vec2(0.500, 0.383);
const vec2 C6 = vec2(0.420, 0.448);

vec2 crestPoint(float t) {   // t in [0,1) along C0..C6
    float s = t * 6.0;
    vec2 a = C0, b = C1;
    if (s >= 5.0) { a = C5; b = C6; }
    else if (s >= 4.0) { a = C4; b = C5; }
    else if (s >= 3.0) { a = C3; b = C4; }
    else if (s >= 2.0) { a = C2; b = C3; }
    else if (s >= 1.0) { a = C1; b = C2; }
    return mix(a, b, fract(s));
}
// Crest u at height v (v in [0, 0.448]); right of it is the lit windward face
float crestU(float v) {
    float u = C0.x;
    if (v < C1.y) u = mix(C0.x, C1.x, (v - C0.y) / (C1.y - C0.y));
    else if (v < C2.y) u = mix(C1.x, C2.x, (v - C1.y) / (C2.y - C1.y));
    else if (v < C3.y) u = mix(C2.x, C3.x, (v - C2.y) / (C3.y - C2.y));
    else if (v < C4.y) u = mix(C3.x, C4.x, (v - C3.y) / (C4.y - C3.y));
    else if (v < C5.y) u = mix(C4.x, C5.x, (v - C4.y) / (C5.y - C4.y));
    else u = mix(C5.x, C6.x, clamp((v - C5.y) / (C6.y - C5.y), 0.0, 1.0));
    return u;
}

float vhash(vec2 p) {
    uvec2 q = uvec2(ivec2(floor(p)) + ivec2(4096));
    return float(pcg(q.x * 1973u + pcg(q.y * 9277u)) >> 8u) * (1.0 / 16777216.0);
}
float vnoise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = vhash(i), b = vhash(i + vec2(1.0, 0.0)), c = vhash(i + vec2(0.0, 1.0)), d = vhash(i + vec2(1.0, 1.0));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
// Gust streamers: long bands along the wind, drifting downwind with the music's flow
float streamers(vec3 p) {
    float ph = stvis_mod(0);
    vec2 q = vec2((p.x + ph * 1.6) * 0.55, p.z * 2.2 + 0.35 * sin(p.x * 0.7 + ph * 0.3));
    float n = u_quality > 1.5 ? vnoise(q) : 0.65 * vnoise(q) + 0.35 * vnoise(q * 2.3 + 7.1);
    return smoothstep(0.38, 0.78, n);
}

// Share of the tier's grains simulated and drawn, by u_quality (0 High .. 3 Minimal): the GPU cost per tier
float activeCount() {
    float q = clamp(u_quality, 0.0, 3.0);
    float k = q < 0.5 ? 1.0 : q < 1.5 ? 0.85 : q < 2.5 ? 0.3 : 0.65;
    return floor(u_count * k);
}

vec3 curl(vec3 p, float t) {
    vec3 c = vec3(1.9 * cos(1.9 * p.y + t * 0.61) - 1.7 * cos(1.7 * p.z - t * 0.47),
                  2.3 * cos(2.3 * p.z + t * 0.53) - 1.5 * cos(1.5 * p.x + t * 0.71),
                  1.3 * cos(1.3 * p.x - t * 0.37) - 2.1 * cos(2.1 * p.y + t * 0.43));
    if (u_quality > 1.5) return c;   // low tiers: one octave
    vec3 q = p * 2.7 + vec3(t * 0.21, -t * 0.17, t * 0.13);
    c += 0.5 * vec3(3.1 * cos(3.1 * q.y) - 2.9 * cos(2.9 * q.z),
                    3.3 * cos(3.3 * q.z) - 2.7 * cos(2.7 * q.x),
                    2.5 * cos(2.5 * q.x) - 3.5 * cos(3.5 * q.y));
    return c;
}

// ---- the grain's look, once per grain here instead of per vertex ----
vec3 camPos() {
    float on = stvis_param(4) > 0.5 ? 1.0 : 0.0;
    return vec3(0.018 * sin(u_time * 0.071) * on, 1.0 + 0.010 * sin(u_time * 0.053 + 1.3) * on, 0.0);
}
vec4 photoCrop() {
    float A = u_resolution.x / max(u_resolution.y, 1.0);
    float P = photoAspect();
    float hv = min(PHOTO_SUB.w, PHOTO_SUB.z * P / A);
    vec2 size = vec2(A * hv / P, hv);
    vec2 focus = vec2(mix(0.55, 0.565, smoothstep(0.6, 1.0, A)), mix(0.47, 0.55, smoothstep(1.8, 4.0, A)));
    vec2 o = clamp(focus - 0.5 * size, PHOTO_SUB.xy, PHOTO_SUB.xy + PHOTO_SUB.zw - size);
    return vec4(o, size);
}
const float SHUTTER = 1.0 / 220.0;   // motion blur: a fast shutter keeps grains grains, not scratches
const float STREAK_MAX = 12.0;       // px
const float GRAIN_W = 0.00035;       // grain radius, world units (1 unit ~ 1.6 m): 0.3-1.6 mm, real dune sand
const float A_MIN = 0.10;            // fainter grains are drawn at A_MIN by a stable per-grain coin: an 8-bit
                                     // screen cannot sum thousands of 1-2 % layers without banding into tints

// x: opacity (with A_MIN applied), y: sunlight, display-encoded (0..2); 0 opacity = not drawn
vec2 grainLook(uint id, int cls, float seed, vec3 p, vec3 vel, float life, float hissIn) {
    vec3 cam = camPos();
    vec4 crop = photoCrop();
    vec2 res = max(u_resolution, vec2(1.0));
    float pxPerUnit = res.y / crop.w;
    float z = max(p.z - cam.z, 0.05);
    vec2 uvH = vec2(0.5 + FL * (p.x - cam.x) / (z * photoAspect()), VH + FL * (p.y - cam.y) / z);
    vec3 pt = p - vel * SHUTTER * (0.3 + 0.7 * fract(seed * 7.13));   // each grain its own streak length (as grains.vert.glsl)
    float zt = max(pt.z - cam.z, 0.05);
    vec2 uvT = vec2(0.5 + FL * (pt.x - cam.x) / (zt * photoAspect()), VH + FL * (pt.y - cam.y) / zt);
    vec2 sH = (uvH - crop.xy) / crop.zw * res;
    vec2 sT = (uvT - crop.xy) / crop.zw * res;
    if (sH.x < -60.0 || sH.x > res.x + 60.0 || sH.y < -60.0 || sH.y > res.y + 60.0) return vec2(0.0);

    float gsz = clamp(stvis_param(3), 0.5, 2.0);
    float r = GRAIN_W * (0.6 + 2.2 * seed * seed * seed) * gsz * FL / z * pxPerUnit;
    float coc = cls == 3 ? min(2.5 * (res.y / 960.0) * max(1.6 / z - 1.0, 0.0), 3.5) : 0.0;
    float rd = max(max(r, coc), 0.6);
    float cover = min((r * r) / (rd * rd), 1.0);
    float halfL = 0.5 * min(length(sH - sT), STREAK_MAX);
    float streakK = rd / (rd + halfL);

    // light: low sun off the right edge, the main dune's lee in shade near the ground
    float glow = clamp(stvis_param(2), 0.0, 2.0);
    float hiss = clamp(hissIn, 0.0, 1.5);
    float k = h01(id, 3u);
    float groundV = VH - FL * cam.y / z;
    float inLee = (uvH.x < crestU(groundV) && groundV < 0.452) ? 1.0 : 0.0;
    float hgt = p.y;
    float lit = cls == 0 ? smoothstep(-0.12, 0.01, hgt) : mix(1.0, smoothstep(0.06, 0.30, hgt), inLee);
    if (cls == 1) lit = mix(1.0, smoothstep(0.04, 0.20, hgt), inLee);
    if (cls == 3) lit = mix(1.0, 0.12, inLee);
    vec3 vd = normalize(vec3(p.x - cam.x, p.y - cam.y, z));
    float phase = 1.0 + 2.2 * pow(max(dot(vd, normalize(vec3(0.95, 0.12, 0.35))), 0.0), 6.0);
    float tw = fract(h01(id, 5u) + u_time * (0.7 + 2.0 * h01(id, 6u)));
    float glint = (k < 0.18 && cls != 3) ? pow(tw, 40.0) * (0.8 + 4.0 * hiss) : 0.0;
    float light = (0.8 + 0.4 * h01(id, 4u)) * (1.45 * lit * phase * (0.85 + 0.35 * glow) + 0.06) + 1.45 * glint * lit;
    if (cls == 1) light *= 1.0 + 0.8 * smoothstep(0.0, 0.04, hgt);   // a hopping grain catches the sun over the slope

    float speed = length(vel);
    float a = 0.6;
    if (cls == 0) {
        a = seed < 0.7 ? 0.55 * clamp(life / 0.55, 0.0, 1.0) : 0.10 * clamp(life / 1.2, 0.0, 1.0);
        a *= smoothstep(-0.18, -0.01, hgt);
    }
    if (cls == 1) a = 0.50 * smoothstep(0.05, 0.4, speed);
    if (cls == 2) a = 0.25 * smoothstep(0.1, 0.7, speed);
    if (cls == 3) a = 0.50;
    a *= smoothstep(0.0, 0.25, life);
    a *= 1.0 - smoothstep(18.0, 60.0, z);
    a *= sqrt(clamp(393216.0 / max(activeCount(), 1.0), 1.0, 8.0));   // lower tiers draw fewer grains: each one counts more
    a = clamp(a * cover * streakK, 0.0, 1.0);
    if (a < A_MIN) a = A_MIN * clamp((a / A_MIN - h01(id, 13u)) / 0.15 + 0.5, 0.0, 1.0);
    if (a < 1.0 / 255.0) return vec2(0.0);
    // the vertex shader multiplies the encoded albedo by this; a soft shoulder instead of a tonemap
    float enc = pow(light, 1.0 / 2.2);
    return vec2(a, enc / (1.0 + 0.12 * max(enc - 1.0, 0.0)));
}

void main() {
    uint id = stvis_thread_id;
    if (float(id) >= u_count) return;
    Grain g = grains[id];
    // Low tiers simulate only the first part of the tier's grains (each drawn grain then counts more, see
    // grainLook); the rest go invisible once and stay idle
    float activeN = activeCount();
    if (float(id) >= activeN) {
        if ((uint(max(g.vel.w, 0.0)) & 0xFF00u) != 0u) grains[id].vel.w = 0.0;
        return;
    }
    float dt = clamp(u_dt, 1.0 / 240.0, 1.0 / 30.0);
    float t = u_time;
    float f = (float(id) + 0.5) / max(activeN, 1.0);
    int cls = 2;
    if (f < 0.45) cls = 0;
    else if (f < 0.70) cls = 1;
    else if (f < 0.97) cls = 2;
    else cls = 3;

    float playing = clamp(u_is_playing, 0.0, 1.0);
    vec4 drive = stvis_fetch(u_pass_0, ivec2(0, 0));
    float gust = clamp(drive.r, 0.0, 1.0);
    float kick = clamp(drive.g, 0.0, 1.0);
    vec4 beat = stvis_fetch(u_pass_0, ivec2(1, 0));
    float onset = clamp(beat.r, 0.0, 1.0);   // > 0 on the one frame of each kick
    float bassNow = clamp(beat.b, 0.0, 1.0);
    float windP = clamp(stvis_param(0), 0.2, 2.0);
    float density = clamp(stvis_param(1), 0.1, 1.0);
    // Wind speed (units/s): a calm breeze when paused, gusting with the bass, a shove on each kick
    float U = windP * (0.35 + 0.95 * gust + 0.5 * kick + 0.3 * clamp(stvis_mod(1) * 4.0, 0.0, 1.0) * playing);

    uint frame = uint(u_frame);
    uint pk = uint(max(g.vel.w, 0.0));
    float seed = seedOf((pk >> 16u) & 63u);
    int storedCls = int(pk >> 22u);
    bool fresh = u_frame < 1.0 || pk < 65536u || storedCls != cls;
    float life = fresh ? -h01(id, 7u) * 3.0 : g.pos.w;
    vec3 x = g.pos.xyz;
    vec3 v = g.vel.xyz;
    if (fresh) { x = vec3(0.0); v = vec3(0.0); }

    // ---- waiting: spawn with a rate that follows the wind ----
    if (life <= 0.0) {
        float rate;
        if (cls == 0) rate = (0.12 + 1.6 * gust + 14.0 * kick * kick) * density;
        else if (cls == 1) rate = 1.5 * density;
        else if (cls == 2) rate = (0.35 + 0.9 * gust) * density;
        else rate = (0.15 + 0.8 * gust + 2.0 * kick) * density;
        life += dt;   // negative life counts the wait up to 0
        bool go = h01(id ^ (frame * 2654435761u), 11u) < rate * dt || (fresh && h01(id, 12u) < 0.35 * density);
        if (!go) {
            grains[id] = Grain(vec4(x, min(life, -1e-3)), vec4(v, packLook(cls, seed, 0.0, 0.0)));
            return;
        }
        uint s = id * 9781u + frame * 6271u;
        seed = seedOf(seedBits(h01(s, 1u)));
        if (cls == 0) {
            // most of the plume leaves the upper crest; the near end (fast, huge on screen) emits less
            // tongues: of 3 candidate points on the crest take the one in the strongest travelling gust
            float tb = 0.0, nb = -1.0;
            for (uint k = 0u; k < 3u; k++) {
                float tk = pow(h01(s, 60u + k), 0.6);
                float nk = vnoise(vec2(tk * 14.0 - stvis_mod(0) * 2.2, 3.7)) + 0.25 * h01(s, 70u + k);
                if (nk > nb) { nb = nk; tb = tk; }
            }
            vec2 uv = crestPoint(tb);
            x = groundAt(uv);
            x.x += 0.02 * (h01(s, 4u) - 0.3);
            x.y = 0.004 + 0.02 * h01(s, 5u);
            float burst = 1.0 + 2.0 * kick;
            v = vec3(-U * (0.25 + 0.45 * h01(s, 6u)) * burst,
                     (0.25 + 0.65 * h01(s, 7u)) * (0.35 + 0.45 * U) * burst,
                     (h01(s, 8u) - 0.5) * 0.25 * U);
            life = seed < 0.7 ? 0.25 + 0.5 * h01(s, 9u) : 0.6 + 1.0 * h01(s, 9u);
        } else if (cls == 1) {
            float vv = h01(s, 2u) * 0.43;
            float cu = crestU(vv);
            vec2 uv = vec2(mix(cu + 0.005, 1.05, h01(s, 3u)), vv);
            x = groundAt(uv);
            v = vec3(0.0);
            life = 2.0 + 5.0 * h01(s, 4u);
        } else if (cls == 2) {
            // born inside a gust streamer: best of 4 tries
            float best = -1.0;
            for (uint k = 0u; k < 4u; k++) {
                vec2 uvk = vec2(-0.05 + 1.15 * h01(s, 30u + k), pow(h01(s, 40u + k), 0.9) * 0.60);
                vec3 xk = groundAt(uvk);
                float sk = streamers(xk) + 0.15 * h01(s, 50u + k);
                if (sk > best) { best = sk; x = xk; }
            }
            x.y = min(x.z * 0.018 * (-log(max(h01(s, 4u), 1e-3))), 0.6) + 0.004;
            v = vec3(-U * 0.8, 0.0, 0.0);
            life = 2.5 + 5.5 * h01(s, 5u);
        } else {
            float z = 0.35 + 1.4 * h01(s, 2u);
            float half_w = 0.5 * photoAspect() * z / FL;
            x = vec3(mix(-half_w, half_w * 1.4, h01(s, 3u)), 0.04 + 0.45 * h01(s, 4u) * h01(s, 4u), z);
            v = vec3(-U * (0.9 + 0.5 * h01(s, 5u)), (h01(s, 6u) - 0.5) * 0.3, 0.0);
            life = 1.0 + 2.5 * h01(s, 7u);
        }
        grains[id] = Grain(vec4(x, life), vec4(v, packLook(cls, seed, 0.0, 0.0)));
        return;
    }

    // ---- alive ----
    life -= dt;
    vec3 wind = vec3(-U, 0.0, -0.08 * U);
    float local = streamers(x);
    vec3 turb = curl(x * vec3(1.1, 2.4, 1.1) + vec3(t * 0.4 * U, 0.0, 0.0), t);

    if (cls == 0) {
        bool heavy = seed < 0.7;
        float drag = heavy ? 1.6 : 4.0;
        float grav = heavy ? 4.5 : 0.6;
        vec3 w = wind * (0.8 + 0.5 * local);
        w.y += (heavy ? 0.25 : 0.10) * U * exp(-max(x.y, 0.0) * 6.0);     // updraft off the crest
        w.y -= 0.18 * U;                                  // lee downdraft
        vec3 acc = (w - v) * drag + vec3(0.0, -grav, 0.0) + turb * U * (heavy ? 0.08 : 0.15);
        v += acc * dt;
        x += v * dt;
        if (x.y < (heavy ? -0.16 : -0.45)) life = min(life, 0.0);   // landed on the slip face
    } else if (cls == 1) {
        float shear = U * (0.35 + 0.9 * local);
        if (x.y <= 0.0) {
            x.y = 0.0;
            float lift = clamp(shear - 0.55, 0.0, 3.0);
            // Sand on a speaker: each kick throws the resting grains up, hardest along ripple bands across the
            // wind (~12 cm apart, drifting downwind with the music) whose contrast follows the bass
            float ripple = 0.5 + 0.5 * sin(x.x * (TAU / 0.12) + x.z * 0.9 + stvis_mod(0) * 2.5);
            float band = mix(0.55, ripple * ripple, 0.35 + 0.65 * bassNow);
            if (onset > 0.0 && h01(id ^ (frame * 1597334677u), 24u) < 0.92) {
                float r = h01(id ^ (frame * 3266489917u), 25u);
                float hop = onset * (0.45 + 1.1 * band) * (0.8 + 0.4 * r);
                v = vec3(-0.25 * U * r, hop * 1.5, (r - 0.5) * 0.25 * hop);
            } else if (h01(id ^ (frame * 2246822519u), 21u) < lift * 2.5 * dt) {
                float r = h01(id ^ (frame * 3266489917u), 22u);
                v = vec3(-shear * (0.5 + 0.5 * r), (0.35 + 0.9 * r) * sqrt(shear) * (1.0 + 0.6 * kick), (r - 0.5) * 0.2);
            } else {
                v *= exp(-dt * 10.0);   // creeping, then settled
                v.y = 0.0;
            }
        } else {
            vec3 acc = (wind * (0.7 + 0.6 * local) - v) * vec3(1.6, 0.0, 1.6) + vec3(0.0, -9.0, 0.0);
            v += acc * dt;
        }
        x += v * dt;
        vec2 guv = vec2(0.5 + FL * x.x / (x.z * photoAspect()), VH - FL * CAMH / x.z);
        if (guv.y < 0.452 && guv.x < crestU(guv.y) - 0.004) life = min(life, 0.12);   // over the brink
        if (x.y < 0.0) {            // landing: rebound or splash a little, else settle
            x.y = 0.0;
            if (-v.y > 0.6 && h01(id ^ frame, 23u) < 0.55) { v.y = -v.y * 0.55; v.xz *= 0.75; }
            else { v.y = 0.0; v.xz *= 0.35; }
        }
    } else {
        float drag = cls == 3 ? 3.0 : 2.4;
        vec3 w = wind * (0.85 + 0.5 * local) + turb * U * vec3(0.08, 0.05, 0.03);
        vec3 acc = (w - v) * drag + vec3(0.0, cls == 3 ? -0.3 : -0.18, 0.0);
        acc.y -= max(x.y - 0.08 * x.z * (0.3 + seed), 0.0) * 3.0;   // no drifting up into the sky
        v += acc * dt;
        x += v * dt;
        if (x.y < 0.0) { x.y = 0.0; v.y = abs(v.y) * 0.3; }
    }

    // Off the photo (left) or behind the camera: done
    float half_w = 0.5 * photoAspect() * max(x.z, 0.05) / FL;
    if (x.x < -half_w * 1.25 || x.z < 0.2 || x.z > 400.0) life = min(life, 0.0);
    if (life <= 0.0) life = -1e-3;
    // keep NaN out of the buffer
    if (!(abs(x.x) < 1e6 && abs(x.y) < 1e6 && abs(x.z) < 1e6)) { x = vec3(0.0); v = vec3(0.0); life = -1e-3; }
    vec2 look = life > 0.0 ? grainLook(id, cls, seed, x, v, life, drive.a) : vec2(0.0);
    grains[id] = Grain(vec4(x, life), vec4(v, packLook(cls, seed, look.x, look.y)));
}
