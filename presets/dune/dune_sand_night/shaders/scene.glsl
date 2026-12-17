// Dune Sand Night's scene: the photo, its ground model and light. The passes are shared with Dune Sand
// (dune_*.glsl and the pass files); this file and scene_fx.glsl are what the photo changes.
//
// The photo (2677 x 3600, here 1523 x 2048; uv y up): a rippled dune slope rising to the right under the Milky Way.
// Its ground is a plane under a virtual horizon VH above the ridge, so the ripples and grains shrink towards it.
const float PHOTO_ASPECT = 0.74365;
const vec4 PHOTO_SUB = vec4(0.0, 0.0, 1.0, 1.0);
const float VH = 0.50;
const float FL = 1.6;
const float CAMH = 1.0;
const vec2 FOCUS_TALL = vec2(0.56, 0.5);
const vec2 FOCUS_WIDE = vec2(0.5, 0.30);

// Terrain fields baked from the photo by tools/bake.py (assets 1 and 2): the ripples are the photo's own
const vec2 TERRAIN_SIZE = vec2(381.0, 512.0);   // terrain_b
const float PSI_SCALE = 137.2583;   // world units along the contours across terrain_b.rg (16 bit)
const float PHIS_SCALE = 20.3662;   // world units along the wind across terrain_b.b (8 bit)
const float RIPPLE_DRIFT = 0.0;     // the photo's ripples stay where they are

// The ridge against the sky, photo uv, left (near) to right (far): the plume leaves it
const vec2 CREST[7] = vec2[7](vec2(0.0, 0.211), vec2(0.17, 0.258), vec2(0.33, 0.302), vec2(0.5, 0.339),
                              vec2(0.67, 0.366), vec2(0.83, 0.400), vec2(1.0, 0.420));

// Light: starlight and sky glow from high on the left (world direction, for the grains' forward scatter)
const vec3 SUN_DIR = vec3(-0.55, 0.65, 0.55);
const vec3 GRAIN_TINT = vec3(0.70, 0.80, 1.0);   // display-encoded
const float GRAIN_LIGHT = 0.95;
const float GRAIN_AMBIENT = 0.10;
const float AIR_LIGHT = 0.30;        // starlight on a grain up in the air: as dim as the lit sand
const float LIT_REF = 0.035;         // linear luminance of the best-lit sand: a grain over it gets the full light
const vec3 DUST_TINT = vec3(0.10, 0.13, 0.22);

float ridgeV(float u) {
    float s = clamp(u, 0.0, 1.0) * 6.0;
    int i = min(int(s), 5);
    return mix(CREST[i].y, CREST[i + 1].y, s - float(i));
}
float groundTop(float u) { return ridgeV(u) + 0.003; }   // just over the photo's crest edge
// The sky sits at the ridge's depth: the drift moves it with the ridge, no seam
float skyDepth(float u) { return FL * CAMH / max(VH - ridgeV(u), 0.02); }

bool inLee(vec2 guv) { return false; }   // the lee is behind the ridge, out of sight
vec2 windwardPoint(float a, float b) {
    float u = mix(-0.05, 1.05, b);
    return vec2(u, (ridgeV(u) - 0.008) * sqrt(a));
}
bool overBrink(vec2 guv) { return guv.y > ridgeV(guv.x) + 0.002; }
vec2 driftPoint(float a, float b) {
    float u = -0.05 + 1.15 * a;
    return vec2(u, (ridgeV(u) - 0.004) * pow(b, 0.7));
}

// Grains under starlight: their sand colour half washed out, cool
vec3 grainColor(vec3 albedo, float light) {
    vec3 a = mix(albedo, vec3(dot(albedo, vec3(0.3, 0.55, 0.15))), 0.55);
    return min(a * GRAIN_TINT * light, vec3(1.0));
}
