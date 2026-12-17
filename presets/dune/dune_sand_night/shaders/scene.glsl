// Dune Sand Night's scene: the photo, its ground model and light. The passes are Dune Sand's (dune_*.glsl and the
// pass files; composite.frag.glsl adds the sand's full-resolution detail asset); this file and scene_fx.glsl are what
// the photo changes.
//
// The photo (6016 x 3530, uv y up): Great Sand Dunes under a moon, a 30 s exposure, stars in a deep blue sky, rippled
// sand in front. Asset 0 is its crop PHOTO_SUB at 2048 x 2003; asset 3 the sand under the tall crop at full
// resolution (DETAIL_SUB). The ground is a plane under a virtual horizon VH above the dunes' skyline.
// The params the shared passes read: no "Grain size" here (its grains take the moonlit sand's colour, so their size
// showed nothing), held at its default; "Camera drift" is slot 3
#define P_GRAIN 1.0
#define P_DRIFT stvis_param(3)

const float PHOTO_ASPECT = 1.70425;
const vec4 PHOTO_SUB = vec4(0.29987, 0.0, 0.59990, 1.0);
const vec4 DETAIL_SUB = vec4(0.43218, 0.0, 0.34043, 0.58017);
const float VH = 0.50;
const float FL = 1.6;
const float CAMH = 1.0;
const vec2 FOCUS_TALL = vec2(0.60, 0.5);
const vec2 FOCUS_WIDE = vec2(0.60, 0.40);

// Terrain fields baked from the photo by shared/bake/bake.py (assets 1 and 2): the ripples are the photo's own
const vec2 TERRAIN_SIZE = vec2(512.0, 501.0);   // terrain_b
const float PSI_SCALE = 189.8808;   // world units along the contours across terrain_b.rg (16 bit)
const float PHIS_SCALE = 25.6013;   // world units along the wind across terrain_b.b (8 bit)
const float RIPPLE_DRIFT = 0.0;  // the photo's ripples stay where they are

// The dunes' skyline, photo uv, left to right: the plume leaves it
const vec2 CREST[7] = vec2[7](vec2(0.30, 0.288), vec2(0.40, 0.321), vec2(0.50, 0.362), vec2(0.60, 0.380),
                              vec2(0.70, 0.408), vec2(0.80, 0.426), vec2(0.90, 0.451));

// Light: the moon high on the right (world direction, for the grains' forward scatter); a 30 s exposure shows
// moonlight as sunlight, so the grains are the sand's own colour
const vec3 SUN_DIR = vec3(0.80, 0.45, 0.40);
const vec3 GRAIN_TINT = vec3(0.95, 0.84, 0.76);   // display-encoded
const float GRAIN_LIGHT = 1.35;
const float GRAIN_AMBIENT = 0.06;
const float AIR_LIGHT = 1.0;         // moonlight on a grain up in the air
const float LIT_REF = 0.36;          // linear luminance of the moonlit sand: a grain over it gets the full light
const vec3 DUST_TINT = vec3(0.85, 0.62, 0.45);

// The skyline itself, photo v every 0.02 of photo u from 0.30 to 0.90 (traced off the photo)
const float SKYLINE[31] = float[31](0.2880, 0.2934, 0.2984, 0.3031, 0.3111, 0.3207, 0.3321, 0.3441, 0.3485, 0.3570,
    0.3600, 0.3665, 0.3645, 0.3655, 0.3719, 0.3794, 0.3854, 0.3914, 0.4004, 0.4069, 0.4079, 0.4084, 0.4109, 0.4169,
    0.4219, 0.4254, 0.4299, 0.4348, 0.4388, 0.4448, 0.4508);

float ridgeV(float u) {
    float s = clamp((u - 0.30) / 0.60, 0.0, 1.0) * 30.0;
    int i = min(int(s), 29);
    return mix(SKYLINE[i], SKYLINE[i + 1], s - float(i));
}
float groundTop(float u) { return ridgeV(u) + 0.002; }
// The sky sits at the skyline's depth: the drift moves it with the dunes, no seam
float skyDepth(float u) { return FL * CAMH / max(VH - ridgeV(u), 0.02); }

bool inLee(vec2 guv) { return false; }   // the lee is behind the dunes, out of sight
vec2 windwardPoint(float a, float b) {
    float u = mix(0.25, 0.95, b);
    return vec2(u, (ridgeV(u) - 0.006) * sqrt(a));
}
bool overBrink(vec2 guv) { return guv.y > ridgeV(guv.x) + 0.002; }
vec2 driftPoint(float a, float b) {
    float u = 0.25 + 0.75 * a;
    return vec2(u, (ridgeV(u) - 0.004) * pow(b, 0.7));
}

// The grains drawn after the composite: the same moonlight grade as the sand, glints held to a soft sparkle
vec3 grainColor(vec3 albedo, float light) {
    vec3 c = albedo * GRAIN_TINT * (light / (1.0 + 0.35 * max(light - 1.0, 0.0)));
    c = mix(c, vec3(dot(c, vec3(0.2126, 0.7152, 0.0722))), 0.35) * vec3(0.86, 0.91, 1.02) * 0.95;
    return min(c, vec3(1.0));
}
