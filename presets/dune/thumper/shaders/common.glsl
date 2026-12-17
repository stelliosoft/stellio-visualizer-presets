// Shared by drive, scene and grains: the photo's camera, the thumper's place in it, its strike timing and the ring.
// Units: metres. Camera at the origin looking down +z (pitched down), y up. Photo pixels: the 1620x2880 crop, y down.

const vec2 PHOTO_PX = vec2(1620.0, 2880.0);
const float PHOTO_ASPECT = 0.5625;
const float FOCAL = 3956.0;               // px: a 40 degree vertical field of view over the photo's height
const float PITCH = 0.0855;               // rad the camera looks down (horizon ~340 px above the centre)
const vec2 BASE_PX = vec2(668.0, 1497.0); // where the stake enters the sand
const float BASE_DIST = 58.0;             // m along the ray to it
const vec3 SUN = vec3(0.808, 0.375, -0.455) / 1.0; // from the right, low, a little towards the camera (shadows go left)
const vec3 GROUND_N = vec3(-0.06, 0.975, -0.215);  // the slope faces the camera (~13 degrees) and leans a little left

const float FALL = 0.13;      // s: hammer drop, lands on the bass hit
const float LIFT = 0.62;      // m the hammer rises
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

// The near dune's crest in front of the thumper: pixels below it (larger y) are that dune, nothing behind shows.
// the near dune's lit top edge, where the wind lifts spindrift (photo px)
float edge_y(float x) { return x < 900.0 ? mix(1733.0, 1537.0, x / 900.0) : mix(1537.0, 1510.0, (x - 900.0) / 720.0); }

float crest_y(float x) {
    float t = clamp((x - 200.0) / 1300.0, 0.0, 1.0);
    return mix(1600.0, 1517.0, t) - 22.0 * sin(t * 3.14159);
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
