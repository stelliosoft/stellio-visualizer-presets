// Scope geometry, the stitched timeline and the beam, shared by every pass.
// Units: one graticule division. Timeline: sample offsets a <= 0 from now at a nominal 48 kHz. Row j of the audio
// ring (t = -j / 120 s) holds the 256 samples ending at a = -400 j; the 144 between rows are filled by a Hermite
// through the neighbours' edges, so a 25 ms sweep shows whole bass cycles with the mids riding on them.

const float HOP = 400.0;
const float SWEEP = 1200.0;      // samples per sweep (25 ms)
const float SEARCH = 640.0;      // trigger search span before the sweep
const float TABLE = 1024.0;      // columns of the trace table
const float CANDS = 80.0;        // sweep starts tried by the lock, 8 samples apart over SEARCH
const float REFN = 32.0;         // points of the reference shape the lock matches


float cand_start(float c) {
    return -(SWEEP + SEARCH) + c * 8.0;
}
const float ROW_DT = 1.0 / 120.0;

// (division size in screen px, half-width in divisions, half-height in divisions)
vec3 scope_frame() {
    vec2 s = max(u_screen_res, vec2(1.0));
    float d = min(0.11 * s.x, 0.095 * s.y);
    return vec3(d, floor(0.47 * s.x / d), floor(0.47 * s.y / d));
}

vec2 scope_pos(vec2 uv, vec3 fr) {
    return (uv - 0.5) * max(u_screen_res, vec2(1.0)) / fr.x;
}

// One pixel of the current target, in divisions.
float scope_px(vec3 fr) {
    return (max(u_screen_res.x, 1.0) / max(u_resolution.x, 1.0)) / fr.x;
}

// Vertical size of the AGC peak, in divisions.
float scope_amp(vec3 fr) {
    return min(7.5, fr.z * 0.82);
}

// Soft knee (algebraic sigmoid, gentler than tanh), so loud peaks curve over instead of hitting a rail.
float scope_knee(float y, float amp) {
    float k = amp * 1.1;
    return y * inversesqrt(1.0 + (y / k) * (y / k));
}

float row_sample(float i, float j) {
    return stvis_pcm(clamp(i, 0.0, 255.0) / 255.0, -j * ROW_DT);
}

// The timeline at offset a (<= 0).
float timeline(float a) {
    float b = -a;
    float j = floor(b / HOP);
    float r = b - j * HOP;
    if (r <= 255.0) return row_sample(255.0 - r, j);
    // gap: from row j+1's newest sample (b = (j+1) HOP) forward to row j's oldest (b = j HOP + 255)
    float L = HOP - 255.0;
    float s = (HOP - r) / L;                       // 0 at row j+1's end, 1 at row j's start
    float p0 = row_sample(255.0, j + 1.0);
    float p1 = row_sample(0.0, j);
    // tangents limited, so a transient at a gap's edge cannot throw a tall overshoot across the gap
    float m0 = clamp((p0 - row_sample(247.0, j + 1.0)) / 8.0 * L, -0.8, 0.8);
    float m1 = clamp((row_sample(8.0, j) - p1) / 8.0 * L, -0.8, 0.8);
    float s2 = s * s, s3 = s2 * s;
    float v = (2.0 * s3 - 3.0 * s2 + 1.0) * p0 + (s3 - 2.0 * s2 + s) * m0 + (-2.0 * s3 + 3.0 * s2) * p1 + (s3 - s2) * m1;
    float lim = 1.25 * max(max(abs(p0), abs(p1)), 0.1);
    return clamp(v, -min(lim, 0.92), min(lim, 0.92));
}

// A low-passed timeline value (16-sample window, ~3 kHz), for the lock's shape match.
float timeline_lp(float a) {
    return 0.25 * (timeline(a - 6.0) + timeline(a - 2.0) + timeline(a + 2.0) + timeline(a + 6.0));
}

// The timeline with runs the host clamped at +-1 (loud masters clip for 100-300 samples on a kick) redrawn as the
// Hermite arc through the run's edges and slopes, what the waveform did past full scale, so no flat rails show.
float timeline_declip(float a) {
    const float CL = 0.93;
    float v = timeline(a);
    if (abs(v) < CL) return v;
    float a0 = floor(a), a1 = ceil(a);
    bool ok0 = false, ok1 = false;
    for (int k = 0; k < 96; k++) { a0 -= 4.0; if (abs(timeline(a0)) < CL) { ok0 = true; break; } }
    for (int k = 0; k < 96; k++) { a1 += 4.0; if (a1 > 1600.0) break; if (abs(timeline(a1)) < CL) { ok1 = true; break; } }
    if (!ok0 || !ok1) return v;
    // exact edges (the last sample under CL before the run, the first after), the same for every column
    if (abs(timeline(a0 + 2.0)) < CL) a0 += 2.0;
    if (abs(timeline(a0 + 1.0)) < CL) a0 += 1.0;
    if (abs(timeline(a1 - 2.0)) < CL) a1 -= 2.0;
    if (abs(timeline(a1 - 1.0)) < CL) a1 -= 1.0;
    float L = max(a1 - a0, 1.0);
    float p0 = timeline(a0), p1 = timeline(a1);
    float m0 = (p0 - timeline(a0 - 3.0)) / 3.0 * L;
    float m1 = (timeline(a1 + 3.0) - p1) / 3.0 * L;
    float t = clamp((a - a0) / L, 0.0, 1.0);
    float t2 = t * t, t3 = t2 * t;
    float h = (2.0 * t3 - 3.0 * t2 + 1.0) * p0 + (t3 - 2.0 * t2 + t) * m0 + (-2.0 * t3 + 3.0 * t2) * p1 + (t3 - t2) * m1;
    return v > 0.0 ? clamp(h, v, 1.8) : clamp(h, -1.8, v);
}

// P31 phosphor green, cooled toward mint by the spectral centroid (0 low .. 1 bright): bass-heavy sweeps pure green,
// hats and air mint.
vec3 scope_tint(float c) {
    return mix(vec3(0.16, 1.00, 0.40), vec3(0.20, 1.00, 0.74), smoothstep(0.25, 0.75, c));
}

// Beam intensity at P from the trace table (texture `tab`: lo, hi per column, PCM units minus DC), line half-width w:
// seven taps across the stroke, each a Gaussian of its horizontal offset and its vertical distance to that column's
// span, so steep strokes antialias like flat ones; a pixel outside the 9-column neighbourhood span is skipped. The analog dwell (1 / beam speed) dims steep strokes a little.
#define SCOPE_BEAM(tab, P, px, nx, gain, amp, w, outv) { \
    float u_ = ((P).x + (nx)) / (2.0 * (nx)); \
    outv = 0.0; \
    if (u_ > -0.01 && u_ < 1.01) { \
        float edge_ = clamp(((nx) - abs((P).x)) / max((px), 1e-4) + 0.5, 0.0, 1.0); \
        float hw_ = 1.5 * (w) + 0.5 * (px); \
        vec4 c_ = stvis_sample_target(tab, vec2(clamp(u_, 0.0, 1.0), 0.5)); \
        float best_ = 0.0; \
        float mA_ = 0.0, mB_ = 0.0; \
        bool near_ = (P).y > scope_knee(c_.b * (gain), amp) - 3.0 * (w) && (P).y < scope_knee(c_.a * (gain), amp) + 3.0 * (w); \
        for (int k_ = -3; k_ <= 3; k_++) { \
            if (!near_) break; \
            float o_ = float(k_) * hw_ / 3.0; \
            vec2 e_ = stvis_sample_target(tab, vec2(clamp(u_ + o_ / (2.0 * (nx)), 0.0, 1.0), 0.5)).xy; \
            float lo_ = scope_knee(e_.x * (gain), amp); \
            float hi_ = scope_knee(e_.y * (gain), amp); \
            if (k_ == -3) mA_ = 0.5 * (lo_ + hi_); \
            if (k_ == 3) mB_ = 0.5 * (lo_ + hi_); \
            float d_ = max(max(lo_ - (P).y, (P).y - hi_), 0.0); \
            float q_ = (o_ * o_ + d_ * d_) / max((w) * (w), 1e-8); \
            best_ = max(best_, exp(-q_)); \
        } \
        float sl_ = abs(mB_ - mA_) / (2.0 * hw_); \
        outv = best_ * mix(1.0, inversesqrt(1.0 + sl_ * sl_), 0.6) * edge_; \
    } \
}
