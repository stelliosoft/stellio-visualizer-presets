// Shared by drive, scene and grains: the photo's camera, the thumper's place in it, its strike timing and the ring.
// Units: metres. Camera at the origin looking down +z (pitched down), y up. Photo pixels: the 1688x3000 crop, y down.

const vec2 PHOTO_PX = vec2(1688.0, 3000.0);
const float PHOTO_ASPECT = 0.5627;
const float FOCAL = 1705.0;               // px: a wide lens from a dune crest, ~83 degrees over the photo's height
const float PITCH = 0.66;                 // rad the camera looks down (~38 degrees; horizon near the top)
const vec2 BASE_PX = vec2(1031.0, 1469.0); // where the stake enters the sand: the rippled slope below the crest
const float BASE_DIST = 17.6;             // m along the ray to it (~97 px per metre there)
const vec3 SUN = vec3(-0.80, 0.78, 0.15); // low from the left, a little behind (shadows fall right)
const vec3 GROUND_N = vec3(0.20, 0.95, -0.25); // the rippled slope falls away to the right and towards the camera

const float FALL = 0.13;      // s: hammer drop, lands on the bass hit
const float LIFT = 0.40;      // the hammer weight's rise (thumper units, x1.3 m)
const float MIN_GAP = 0.8;    // s: never strike faster

// drive texels (rgba32f, 6x1), all from the spectrum (no beat grid):
// 0: (scheduled impact u_time or -1, last impact, previous impact, last strength)
// 1: (previous strength, smoothed gap between strikes, mean sub-bass rise, slow sub-bass peak)
// 2: (strength before previous, impact before previous, smoothed bass level, smoothed highs level)
// 3: (smoothed mids level, smoothed lift height 0..1, recent max rise, unused)
// 4: (slow means of bass, mids, highs)
// 5: (bass, mids, highs 0..1: each against its slow mean, a little of its level)

vec3 sun_dir() { return normalize(SUN); }
vec3 ground_n() { return normalize(GROUND_N); }

// photo pixel -> camera ray direction (world)
vec3 cam_dir(vec2 px) {
    vec3 d = normalize(vec3((px.x - PHOTO_PX.x * 0.5) / FOCAL, -(px.y - PHOTO_PX.y * 0.5) / FOCAL, 1.0));
    float c = cos(PITCH), s = sin(PITCH);
    return vec3(d.x, d.y * c - d.z * s, d.y * s + d.z * c);
}

// world point -> photo pixel
vec2 cam_project(vec3 w) {
    float c = cos(PITCH), s = sin(PITCH);
    vec3 d = vec3(w.x, w.y * c + w.z * s, -w.y * s + w.z * c);
    return vec2(PHOTO_PX.x * 0.5 + d.x / d.z * FOCAL, PHOTO_PX.y * 0.5 - d.y / d.z * FOCAL);
}

vec3 base_pos() { return cam_dir(BASE_PX) * BASE_DIST; }

// screen uv (0..1, bottom-left) <-> photo uv (0..1, bottom-left), cover fit, the thumper kept in view
const float FOCUS_V = 0.47;
vec2 screen_to_photo(vec2 uv, vec2 res) {
    float a = res.x / max(res.y, 1.0);
    if (a < PHOTO_ASPECT) uv.x = 0.5 + (uv.x - 0.5) * a / PHOTO_ASPECT;
    else { float hh = 0.5 * PHOTO_ASPECT / a; uv.y = clamp(FOCUS_V, hh, 1.0 - hh) + (uv.y - 0.5) * 2.0 * hh; }
    return uv;
}
vec2 photo_to_screen(vec2 puv, vec2 res) {
    float a = res.x / max(res.y, 1.0);
    if (a < PHOTO_ASPECT) puv.x = 0.5 + (puv.x - 0.5) * PHOTO_ASPECT / a;
    else { float hh = 0.5 * PHOTO_ASPECT / a; puv.y = 0.5 + (puv.y - clamp(FOCUS_V, hh, 1.0 - hh)) / (2.0 * hh); }
    return puv;
}
vec2 px_to_puv(vec2 px) { return vec2(px.x / PHOTO_PX.x, 1.0 - px.y / PHOTO_PX.y); }
vec2 puv_to_px(vec2 puv) { return vec2(puv.x * PHOTO_PX.x, (1.0 - puv.y) * PHOTO_PX.y); }

// piecewise-linear curve through 8 points (x ascending)
float curve8(float x, vec2 p0, vec2 p1, vec2 p2, vec2 p3, vec2 p4, vec2 p5, vec2 p6, vec2 p7) {
    if (x <= p0.x) return p0.y;
    if (x < p1.x) return mix(p0.y, p1.y, (x - p0.x) / (p1.x - p0.x));
    if (x < p2.x) return mix(p1.y, p2.y, (x - p1.x) / (p2.x - p1.x));
    if (x < p3.x) return mix(p2.y, p3.y, (x - p2.x) / (p3.x - p2.x));
    if (x < p4.x) return mix(p3.y, p4.y, (x - p3.x) / (p4.x - p3.x));
    if (x < p5.x) return mix(p4.y, p5.y, (x - p4.x) / (p5.x - p4.x));
    if (x < p6.x) return mix(p5.y, p6.y, (x - p5.x) / (p6.x - p5.x));
    if (x < p7.x) return mix(p6.y, p7.y, (x - p6.x) / (p7.x - p6.x));
    return p7.y;
}
// The sharp crest between the smooth sunlit face (left) and the rippled slope the thumper stands on (right):
// x of the crest at photo row y. Right of it is the thumper's slope.
float crest_x(float y) {
    if (y < 1356.0)
        return curve8(y, vec2(612.0, 1681.0), vec2(888.0, 1489.0), vec2(995.0, 1277.0), vec2(1080.0, 1064.0),
                      vec2(1165.0, 894.0), vec2(1250.0, 787.0), vec2(1300.0, 735.0), vec2(1356.0, 681.0));
    return curve8(y, vec2(1356.0, 681.0), vec2(1484.0, 596.0), vec2(1633.0, 511.0), vec2(1739.0, 447.0),
                  vec2(1867.0, 383.0), vec2(2000.0, 330.0), vec2(2400.0, 220.0), vec2(3000.0, 120.0));
}
// The sunlit face's top edge against the shaded dunes beyond, where the wind lifts spindrift (photo px)
float sky_y(float x) {
    return curve8(x, vec2(0.0, 1314.0), vec2(213.0, 1170.0), vec2(426.0, 1037.0), vec2(640.0, 905.0),
                  vec2(851.0, 782.0), vec2(1064.0, 670.0), vec2(1277.0, 569.0), vec2(1688.0, 378.0));
}

float hash11(float n) { return fract(sin(n * 127.1) * 43758.5453); }
float hash21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float ease_io(float x) { x = clamp(x, 0.0, 1.0); return x * x * (3.0 - 2.0 * x); }

// Hammer lift 0 (resting on the anvil) .. 1 (cocked), from the drive state, at time t.
// After an impact a small bounce, then a slow eased rise over most of the interval; it holds at the top until the
// next strike is scheduled, then falls under gravity to land exactly at the scheduled time.
float rise_at(float t, float last, float interval) {
    float a = t - last;
    float dur = clamp(interval - 0.40, 0.32, 0.95);
    float r = ease_io((a - 0.16) / dur);
    float bounce = 0.05 * exp(-a * 18.0) * abs(sin(a * 38.0)) * step(0.0, a);
    return max(r, bounce);
}
float hammer_lift(vec4 s0, vec4 s1, float t) {
    float h = rise_at(t, s0.y, s1.y);
    if (s0.x > 0.0) {
        float start = s0.x - FALL;
        if (t >= start) {
            float h0 = rise_at(start, s0.y, s1.y);
            float f = clamp((t - start) / FALL, 0.0, 1.0);
            h = h0 * (1.0 - f * f);
        }
    }
    return h;
}

// Ring front radius (m) at age a (s): fast at first, slowing as it spreads.
float ring_radius(float a) { return 7.5 * (1.0 - exp(-a / 0.55)); }

// Surface height (m) the strikes raise at distance r from the stake: a crest with a trough behind it, fading with age and
// distance. ages/strengths: the last three strikes.
float ring_height_one(float r, float a, float s) {
    if (a < 0.0 || a > 2.2) return 0.0;
    float R = ring_radius(a);
    float w = 0.22 + 0.10 * a;
    float x = (r - R) / w;
    float amp = 0.055 * s * exp(-a / 0.55) / (1.0 + 0.45 * r);
    float prof = exp(-x * x) - 0.55 * exp(-(x + 1.6) * (x + 1.6));
    // the first instant: the sand right at the stake drops a little
    float sink = -0.035 * s * exp(-r * r / 0.08) * exp(-a / 0.25) * smoothstep(0.0, 0.03, a);
    return amp * prof + sink;
}

// total height the strikes and the hum raise at r (m from the stake)
float sand_height(float r, vec4 s0, vec4 s1, vec4 s2, float mids, float t) {
    float h = ring_height_one(r, t - s0.y, s0.w) + ring_height_one(r, t - s0.z, s1.x) + ring_height_one(r, t - s2.y, s2.x);
    // the hum: the mids keep a fine standing ripple trembling round the stake, never a jolt
    h += 0.007 * mids * sin(r * 16.0 - t * 5.0) * exp(-r / 1.3) * smoothstep(0.15, 0.5, r);
    return h * stvis_param(0);
}

// The scene reads the sand's profile from the ring pass: sand_height and its slope at RING_N radii, RING_DR apart
const int RING_N = 4096;
const float RING_DR = 9.0 / 4095.0;
const float RING_E = 0.02;   // m: the slope's half step
const float MINIMAL_FROM = 2.5;   // u_quality past it: the Minimal tier
