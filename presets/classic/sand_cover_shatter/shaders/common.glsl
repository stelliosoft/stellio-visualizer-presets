// Sand Cover Shatter: what every pass shares.
//
// Paused, the cover is whole. Play shatters it into sand once; while the music plays the sand holds the cover's
// shape and its grains move with the spectrum, each with its own band; a pause gathers the sand back into the cover.
//
// The cover is a G x G grid of cells, one sand grain each (G * G = 262,144: 2 x 2 grains per texel of the host's
// 256 px cover). While a cell's grain is home the composite draws the cover itself there, centre-cropped into
// u_cover_rect exactly as the player draws it; from the grain's release in the shatter until it lands home after a
// pause the grains pass draws it, and the composite leaves its cell empty. Both read the same timeline (below), so cover and sand never overlap.
//
// Units: "cover units" (cu), 1 = the cover's width in px, origin at the cover's bottom-left, y up. A box of aspect
// A = w / h spans x 0..1, y 0..1 / A.
//
// drive (48 x 2, rgba32f), from the play state and the spectrum: drive.frag.glsl. field (48 x 32): field.frag.glsl.

const uint G = 512u;
const uint N = 262144u;
const float GF = 512.0;
const float NF = 262144.0;
const float D_RETURN = 0.55;    // seconds a grain of the play shatter takes to fly home
const float PI = 3.14159265;
const int BANDS = 48;             // 35 Hz .. 11 kHz, low to high
const float FIELD_R = 0.75;       // the field's last row, cu from the cover's centre
const float WAVE_ROWS_S = 44.0;   // of its 32 rows: about 1 cu a second

uint pcg(uint v) {
    uint s = v * 747796405u + 2891336453u;
    uint w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u;
    return (w >> 22u) ^ w;
}
float h01(uint id, uint salt) { return float(pcg(pcg(id) + salt) >> 8u) * (1.0 / 16777216.0); }

// A bijection of 0..N-1: the tier's first u_count grains are spread over the whole cover, not its bottom rows.
uint cellOf(uint i) {
    uint x = i & (N - 1u);
    x ^= x >> 9u;
    x = (x * 0x2C1B3C6Du) & (N - 1u);
    x ^= x >> 7u;
    x = (x * 0x297A2D39u) & (N - 1u);
    x ^= x >> 11u;
    return x;
}

// The cover in the surface, px, bottom-left origin (x, y, w, h). An old host's row 24 (0 or stray): the whole surface.
vec4 coverBox(vec2 res) {
    vec4 r = u_cover_rect;
    if (!(r.z > 0.0 && r.z <= 8.0 && r.w > 0.0 && r.w <= 8.0)) r = vec4(0.0, 0.0, 1.0, 1.0);
    return vec4(r.x * res.x, (1.0 - r.y - r.w) * res.y, r.z * res.x, r.w * res.y);
}

// Cover texture uv (bottom-left) of a box uv: centre-cropped like the player's picture
vec2 cropUv(vec2 b, float boxAspect) {
    float ca = u_cover_aspect > 0.01 ? u_cover_aspect : 1.0;
    vec2 uv = b;
    if (boxAspect > ca) uv.y = 0.5 + (b.y - 0.5) * (ca / boxAspect);
    else uv.x = 0.5 + (b.x - 0.5) * (boxAspect / ca);
    return uv;
}

// A cell's flight in the play shatter, seconds after it: released at .x, starts home at .y, lands at .z
vec3 bigTimeline(uvec2 cell, float strength, vec2 epi) {
    vec2 c = (vec2(cell) + 0.5) / GF;
    uint id = cell.y * G + cell.x;
    float h = h01(id, 7u);
    float release = length(c - epi) * mix(0.3, 0.08, strength) + 0.03 * h;
    // sand pours back bottom-up, a ragged front
    float back = mix(0.2, 0.3, strength) + 0.12 * c.y + 0.05 * h + 0.03 * h01(id, 9u);
    return vec3(release, back, back + D_RETURN);
}
float bigEnd(float strength) { return mix(0.2, 0.3, strength) + 0.12 + 0.08 + D_RETURN + 0.05; }

// A pause gathers the sand home: a cell's grain lands at gatherLand s after it, the centre first, the edges last
const float GATHER_END = 1.32;
float gatherLand(uvec2 cell) {
    vec2 c = (vec2(cell) + 0.5) / GF;
    float h = h01(cell.y * G + cell.x, 19u);
    return 0.45 + 0.35 * h + 0.5 * min(length(c - 0.5) * 1.41, 1.0);
}
const float FORM_IN = 0.6;      // seconds the motion takes to grow on a grain that has just landed in a shatter
const float FORM_WAIT = 0.4;    // opened while playing: seconds the cover stays whole before the sand forms

// Where a cell's grain is: .kind 0 home (the composite draws the cover there), 1 the play shatter (.t seconds since
// play, .tl its timeline: released at .x, starts home at .y, lands at .z), 4 the sand cover moving with the spectrum while playing
// (.t its motion weight 0..1), 5 gathering home after a pause (.t seconds since the pause, lands at .tl.z).
// big, gat: drive texels 2 and 3; formed: texel 5's .w (drive.frag.glsl).
struct Flight { float kind; float t; vec3 tl; float strength; vec2 epi; };
Flight flightOf(uvec2 cell, vec4 big, vec4 gat, float formed) {
    Flight f;
    f.kind = 0.0; f.t = 0.0; f.tl = vec3(0.0); f.strength = big.y; f.epi = big.zw;
    if (gat.w > 0.5) {
        f.kind = 4.0; f.t = 1.0;
        if (big.x > 998.0) {
            // no shatter since the preset opened: the sand forms in place
            if (formed < 0.0) f.kind = 0.0;
            f.t = clamp(formed / FORM_IN, 0.0, 1.0);
        } else if (big.x < bigEnd(big.y) + FORM_IN) {
            vec3 tl = bigTimeline(cell, big.y, big.zw);
            if (big.x < tl.x) { f.kind = 0.0; return f; }
            if (big.x < tl.z) { f.kind = 1.0; f.t = big.x; f.tl = tl; return f; }
            f.t = clamp((big.x - tl.z) / FORM_IN, 0.0, 1.0);
        }
        return f;
    }
    if (gat.x < GATHER_END) {
        // a cell the shatter had not yet released when the pause came stayed home
        bool released = gat.y >= bigTimeline(cell, big.y, big.zw).x;
        float land = gatherLand(cell);
        if (released && gat.x < land) { f.kind = 5.0; f.t = gat.x; f.tl = vec3(0.0, 0.0, land); }
    }
    return f;
}

vec3 unpackColor(float p) {
    uint u = uint(max(p, 0.0));
    return vec3(float((u >> 16u) & 255u), float((u >> 8u) & 255u), float(u & 255u)) * (1.0 / 255.0);
}
float packColor(vec3 c) {
    uvec3 q = uvec3(clamp(c, 0.0, 1.0) * 255.0 + 0.5);
    return float((q.x << 16u) | (q.y << 8u) | q.z);
}
