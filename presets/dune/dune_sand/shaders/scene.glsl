// Dune Sand's scene: the photo, its ground model and light. The passes are shared (dune_*.glsl, every Dune Sand
// preset); this file and scene_fx.glsl are what a new photo changes.
//
// World maths is in the original photo's uv (3264 x 2448, 4:3, y up). The asset is its 2048 x 2048 crop PHOTO_SUB
// (origin, size in original uv): the original's sharpest square around the crest, the sky's top 8 % dropped.
// A pinhole camera CAMH above a ground plane, horizon at photo v = VH.
// The params the shared passes read: "Grain size" (slot 3) and "Camera drift" (slot 4)
#define P_GRAIN stvis_param(3)
#define P_DRIFT stvis_param(4)

const float PHOTO_ASPECT = 1.3333333;
const vec4 PHOTO_SUB = vec4(0.20496, 0.0, 0.68995, 0.91993);
const float VH = 0.73;
const float FL = 1.6;
const float CAMH = 1.0;
// photoCrop's focus (photo uv) for tall and for wide screens
const vec2 FOCUS_TALL = vec2(0.55, 0.47);
const vec2 FOCUS_WIDE = vec2(0.565, 0.55);

// Terrain fields baked from the photo by tools/bake.py (assets 1 and 2)
const vec2 TERRAIN_SIZE = vec2(512.0, 512.0);
const float PSI_SCALE = 55.4370;    // world units along the contours across terrain_b.rg (16 bit)
const float PHIS_SCALE = 15.8397;   // world units along the wind across terrain_b.b (8 bit)
const float RIPPLE_DRIFT = 1.0;     // ripple cycles per cycle of the mids' creep (an integer: the creep wraps)

// The main crest (lit / shade edge), photo uv, from the near end (bottom right) up to the summit: the plume leaves it
const vec2 CREST[7] = vec2[7](vec2(0.760, -0.02), vec2(0.700, 0.067), vec2(0.650, 0.133), vec2(0.600, 0.217),
                              vec2(0.550, 0.300), vec2(0.500, 0.383), vec2(0.420, 0.448));
const float CREST_TOP = 0.448;

// Light: the low sun off the right edge (world direction, for the grains' forward scatter), its tint on the grains
const vec3 SUN_DIR = vec3(0.95, 0.12, 0.35);
const vec3 GRAIN_TINT = vec3(1.0, 0.80, 0.60);   // display-encoded
const float GRAIN_LIGHT = 1.45;
const float GRAIN_AMBIENT = 0.06;
const float AIR_LIGHT = 1.0;         // light on a grain up in the air (the low sun)
const float LIT_REF = 0.18;          // linear luminance of the sunlit crest: a grain over it gets the full light
const vec3 DUST_TINT = vec3(1.0, 0.56, 0.26);

// The top of the ground at photo column u (the horizon here; a ridge line on a closer photo)
float groundTop(float u) { return VH; }
// World depth of the sky behind column u, for the camera drift's parallax (far: the sky stays)
float skyDepth(float u) { return 1e4; }

float crestU(float v) {   // crest u at height v; right of it is the lit windward face
    float u = CREST[0].x;
    for (int i = 0; i < 6; i++) {
        if (v >= CREST[i].y) u = mix(CREST[i].x, CREST[i + 1].x, clamp((v - CREST[i].y) / (CREST[i + 1].y - CREST[i].y), 0.0, 1.0));
    }
    return u;
}
// The main dune's lee (shaded slip face) at ground point uv: grains there are in shade
bool inLee(vec2 guv) { return guv.x < crestU(guv.y) && guv.y < CREST_TOP + 0.004; }
// Saltation spawn: a ground point on the windward face from two uniform numbers
vec2 windwardPoint(float a, float b) {
    float v = a * 0.43;
    return vec2(mix(crestU(v) + 0.005, 1.05, b), v);
}
// A saltating grain past the brink falls into the lee: it ends there
bool overBrink(vec2 guv) { return guv.y < CREST_TOP + 0.004 && guv.x < crestU(guv.y) - 0.004; }

// The grain's colour from its albedo and light (display-encoded): shade grains stay brown sand, never olive
vec3 grainColor(vec3 albedo, float light) {
    vec3 gc = min(albedo * GRAIN_TINT * light, vec3(1.0));
    gc.g = min(gc.g, 0.86 * gc.r); gc.b = min(gc.b, 0.80 * gc.g);
    return gc;
}
// Drift spawn: a ground point anywhere on the near and mid field from two uniform numbers
vec2 driftPoint(float a, float b) { return vec2(-0.05 + 1.15 * a, pow(b, 0.9) * 0.60); }
