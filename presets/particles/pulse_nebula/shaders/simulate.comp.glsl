// 262k particles in four layers. Layers 0..2 follow an analytic target (time + music) on a damped spring, so
// the simulation is contractive: float differences between GPUs die out instead of growing.
//   0 ring    a torus round a dark core; filaments spiral round its tube; its radius is a circular spectrum
//   1 shell   filaments circling a sphere, radius by spectrum per latitude, torn by curl turbulence
//   2 galaxy  filaments along three spiral arms in the ring plane, thrown outwards as the bass level runs out through them
//   3 sparks  ballistic, reborn on the ring, each thrown as hard as the spectrum is loud at its place
struct Particle {
    vec4 pos;   // xyz, w = brightness (sparks: remaining life, s)
    vec4 vel;   // xyz, w = layer + colour key 0..1
};
stvis_buffer(0, Particle, particles);

const float TAU = 6.2831853;

uint pcg(uint v) {
    uint s = v * 747796405u + 2891336453u;
    uint w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u;
    return (w >> 22u) ^ w;
}
float h01(uint id, uint salt) { return float(pcg(pcg(id) + salt) >> 8u) * (1.0 / 16777216.0); }

// Curl of a sine vector potential: divergence-free swirl, so particles shear into filaments without clumping.
vec3 curl(vec3 p, float t) {
    vec3 c = vec3(1.9 * cos(1.9 * p.y + t * 0.61) - 1.7 * cos(1.7 * p.z - t * 0.47),
                  2.3 * cos(2.3 * p.z + t * 0.53) - 1.5 * cos(1.5 * p.x + t * 0.71),
                  1.3 * cos(1.3 * p.x - t * 0.37) - 2.1 * cos(2.1 * p.y + t * 0.43));
    vec3 q = p * 2.7 + vec3(t * 0.21, -t * 0.17, t * 0.13);
    c += 0.5 * vec3(3.1 * cos(3.1 * q.y) - 2.9 * cos(2.9 * q.z),
                    3.3 * cos(3.3 * q.z) - 2.7 * cos(2.7 * q.x),
                    2.5 * cos(2.5 * q.x) - 3.5 * cos(3.5 * q.y));
    return c;
}

// The bass level heard `ago` s before now, 0..1: the wave that runs out through the galaxy
float low_at(float ago) {
    float s = stvis_fft(0.012, -ago) + stvis_fft(0.022, -ago) + stvis_fft(0.034, -ago) + stvis_fft(0.048, -ago);
    s *= 0.25;
    return s * s;
}

float fft_at(float b01, float ago) { return stvis_fft(0.01 + 0.55 * b01 * b01, -ago); }

// Rodrigues rotation of v round unit axis k
vec3 rot(vec3 v, vec3 k, float a) {
    float c = cos(a), s = sin(a);
    return v * c + cross(k, v) * s + k * dot(k, v) * (1.0 - c);
}

vec3 unit(uint seed, uint salt) {
    float y = h01(seed, salt) * 2.0 - 1.0;
    float a = TAU * h01(seed, salt + 1u);
    float s = sqrt(max(1.0 - y * y, 0.0));
    return vec3(s * cos(a), y, s * sin(a));
}

// Particles come in strands of 128: a strand's particles trace its head's path s * Lt seconds late (and hear
// the spectrum that much earlier), so each strand draws as one continuous filament.
const float KICK = 0.6;   // how much of the bass level the ring and the sparks take

vec3 target(uint id, int layer, float t, out float bright, out float key) {
    uint seed = (id >> 7u) * 4u + uint(layer);
    float s = float(id & 127u) / 127.0;
    float low = stvis_fetch(u_pass_0, ivec2(0, 0)).x * KICK;
    vec3 jit = (vec3(h01(id, 91u), h01(id, 92u), h01(id, 93u)) - 0.5);
    float taper = (1.0 - s) * (1.0 - s * 0.5);
    if (layer == 0) {
        float lt = 0.9 * s;
        float tt = t - lt;
        float a = TAU * h01(seed, 1u) + tt * (0.30 + 0.25 * h01(seed, 2u));
        float b = abs(fract(a * 2.0 / TAU) * 2.0 - 1.0);        // spectrum mirrored twice round the ring
        float lv = stvis_fft(0.05 + 0.45 * b, -lt);
        float R = 0.50 + 0.037 * u_bass + 0.08 * low + 0.20 * lv * lv;
        float tube = (0.015 + 0.07 * pow(h01(seed, 3u), 2.0)) * (1.0 + 1.5 * lv + 1.2 * low);
        float v = TAU * h01(seed, 4u) + tt * (2.2 + 2.0 * h01(seed, 5u)) * (h01(seed, 6u) < 0.5 ? 1.0 : -1.0);
        float rr = R + tube * cos(v);
        float wave = 0.05 * sin(3.0 * a + t * 1.3) * (0.3 + 0.27 * u_energy);
        bright = (0.5 + 0.5 * h01(seed, 7u)) * (0.5 + 1.5 * lv) * taper;
        key = h01(seed, 8u);
        return vec3(cos(a) * rr, tube * sin(v) + wave, sin(a) * rr) + jit * 0.006;
    }
    if (layer == 1) {
        float lt = 1.4 * s;
        float tt = t - lt;
        vec3 k = unit(seed, 11u);
        vec3 b0 = normalize(cross(k, unit(seed, 13u)) + k * (h01(seed, 15u) - 0.5) * 1.6);
        float w = (0.45 + 0.6 * h01(seed, 16u)) * (h01(seed, 17u) < 0.5 ? 1.0 : -1.0);
        float ang = w * tt + 0.4 * sin(1.7 * tt + TAU * h01(seed, 18u));
        vec3 d = rot(b0, k, ang);
        float b = 1.0 - abs(d.y);                                // poles = bass, equator = highs
        float lv = fft_at(b, lt);
        float R = 0.88 + 0.015 * u_low_mid + 0.30 * lv * lv + 0.04 * h01(seed, 19u);
        bright = (0.3 + 0.7 * h01(seed, 20u)) * (0.35 + 1.6 * lv) * taper;
        key = b;
        return d * R + jit * 0.008;
    }
    float lt = 1.6 * s;
    float tt = t - lt;
    float h = h01(seed, 21u);
    float rho = 1.05 + 1.35 * pow(h, 1.3);
    float arm = floor(h01(seed, 22u) * 3.0);
    float g = (h01(seed, 23u) + h01(seed, 24u) + h01(seed, 25u) - 1.5);   // ~gaussian spread off the arm
    float a = arm * (TAU / 3.0) + 2.4 * log(rho) + g * (0.12 + 0.22 * h) + tt * (0.30 + 0.04 * h01(seed, 26u));
    rho *= 1.0 + 0.025 * u_bass + low_at(lt + 0.35 * h) * (0.06 + 0.20 * h) + 0.03 * sin(5.0 * a + tt * 2.0);
    float y = (h01(seed, 27u) - 0.5) * 0.08 * rho + 0.10 * rho * sin(2.0 * a - tt * 0.8) * 0.27 * u_energy;
    bright = (0.35 + 0.65 * h01(seed, 28u)) * (1.0 - 0.5 * h) * taper;
    key = h;
    return vec3(cos(a) * rho, y, sin(a) * rho) + jit * 0.01;
}

void main() {
    uint id = stvis_thread_id;
    if (float(id) >= u_count) return;
    Particle p = particles[id];
    float dt = clamp(u_dt, 1.0 / 240.0, 1.0 / 30.0);
    float chaos = clamp(stvis_param(2), 0.0, 2.5);
    float t = u_time;
    float f = (float(id) + 0.5) / max(u_count, 1.0);
    int layer = f < 0.30 ? 0 : (f < 0.56 ? 1 : (f < 0.86 ? 2 : 3));

    if (layer == 3) {
        float life = p.pos.w - dt;
        vec3 v = p.vel.xyz;
        vec3 x = p.pos.xyz;
        if (life <= 0.0 || u_frame < 1.0) {
            uint seed = id * 7u + uint(u_frame);
            float a = TAU * h01(seed, 31u);
            float lv = stvis_fft(0.05 + 0.45 * abs(fract(a * 2.0 / TAU) * 2.0 - 1.0), 0.0);   // the ring's level there
            float low = stvis_fetch(u_pass_0, ivec2(0, 0)).x * KICK;
            float R = 0.50 + 0.043 * u_bass + 0.10 * low;
            vec3 radial = vec3(cos(a), 0.0, sin(a));
            vec3 dir = normalize(radial + vec3(0.0, (h01(seed, 32u) - 0.5) * 1.4, 0.0));
            float speed = (0.15 + 2.2 * lv * lv * lv + 0.8 * low * low + 0.058 * u_bass * u_bass)
                        * (0.35 + 0.65 * h01(seed, 33u));
            x = radial * R;
            v = dir * speed;
            life = 0.5 + 1.3 * h01(seed, 34u);
            if (u_frame < 1.0) life *= h01(id, 35u);
        }
        v *= exp(-1.1 * dt);
        v += curl(x * 1.2, t) * (0.10 + 0.135 * u_energy) * chaos * dt;
        x += v * dt;
        particles[id] = Particle(vec4(x, life), vec4(v, 3.0 + h01(id, 36u) * 0.999));
        return;
    }

    float bright, key, b0, k0;
    vec3 T = target(id, layer, t, bright, key);
    vec3 Tp = target(id, layer, t - dt, b0, k0);
    vec3 vT = (T - Tp) / dt;

    if (u_frame < 1.0) {
        p.pos.xyz = T;
        p.vel.xyz = vT;
    }
    vec3 x = p.pos.xyz;
    vec3 v = p.vel.xyz;
    float K = layer == 0 ? 70.0 : (layer == 1 ? 30.0 : 16.0);
    float C = 1.6 * sqrt(K);

    vec3 acc = K * (T - x) - C * (v - vT);
    float turb = (layer == 0 ? 0.25 : (layer == 1 ? 1.0 : 0.6)) * (0.15 + 0.30 * u_energy) * chaos;
    acc += curl(x * 1.3, t) * turb * (layer == 1 ? 2.0 : 1.0);
    float r = max(length(x), 1e-4);
    // a few strands fly far, each pushed by its own band
    uint strand = (id >> 7u) * 4u + uint(layer);
    float own = fft_at(h01(strand, 43u), 0.0);
    acc += (x / r) * own * own * (layer == 0 ? 3.0 : 8.0) * pow(h01(strand, 41u), 3.0);

    v += acc * dt;
    x += v * dt;
    particles[id] = Particle(vec4(x, clamp(bright, 0.0, 2.5)), vec4(v, float(layer) + clamp(key, 0.0, 0.999)));
}
