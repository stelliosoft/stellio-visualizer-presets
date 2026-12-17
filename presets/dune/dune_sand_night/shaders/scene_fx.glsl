// Dune Sand Night's look in the composite pass: moonlit sand as the 30 s exposure caught it, stars twinkling with the
// highs, the sky's glow breathing with the bass. The grade stays light: the photo is the night.
const float GROUND_EDGE = 0.004;           // the skyline is a sharp edge against the sky
const float LIT_LO = 0.08, LIT_HI = 0.30;  // linear luminance of the moonlit sand
const float RIPPLE_GAIN = 4.5;
const float RIPPLE_LIT = 1.0;      // the photo's ripples are on the lit sand
const float RIPPLE_FAR = 6.0;      // ripples fade out by this world depth
const float RIPPLE_RELIEF = 0.05;  // the standing relief of the photo's ripples between swells
const float RIPPLE_WANDER = 0.0;   // the photo's own ripples: no wander
const float RIPPLE_BREAK = 0.0;
const float RIPPLE_TROUGH = 0.5;   // trough darkening relative to crest lift
const float RIPPLE_LOCAL = 0.4;    // how patchy a swell is
const float SAND_TEX = 0.0, SAND_TEX_FREQ = 1.0, SAND_TEX_Z = 1.0;   // the photo has its own grain
const float GLINT_FAR = 5.0;       // glints out to this world depth
const float GLINT_TROUGH = 0.1;    // glints off the faces turned away from the moon
const float SHEET_FAR = 7.0;       // streamers fade out by this world depth
const float DUST_GAIN = 0.6;
const vec3 GLINT_COL = vec3(0.92, 0.94, 1.0);

vec2 sceneWarp(vec2 uv) { return vec2(0.0); }

// Shadows get the blue sky's fill, rising a little with the gusts
vec3 sceneShade(vec3 col, float sand, float litMask, float gust) {
    return col + (sand - litMask) * vec3(0.002, 0.004, 0.010) * (1.0 + gust);
}

vec3 sceneLight(vec3 col, vec2 uv, vec2 puv, float gnd, float zw, float air, float gust, float kick, float hiss,
                float shimmer, float glow) {
    float sky = 1.0 - gnd;
    // Stars: the photo's points of light over their surroundings, each twinkling on its own, harder with the highs
    vec2 px = 2.5 / (vec2(2048.0, 2003.0) * PHOTO_SUB.zw);
    vec2 tuv = clamp((puv - PHOTO_SUB.xy) / PHOTO_SUB.zw, vec2(0.0), vec2(1.0));
    vec3 ring = 0.25 * (stvis_sample_image(u_asset_0, tuv + vec2(px.x, 0.0)).rgb + stvis_sample_image(u_asset_0, tuv - vec2(px.x, 0.0)).rgb
                      + stvis_sample_image(u_asset_0, tuv + vec2(0.0, px.y)).rgb + stvis_sample_image(u_asset_0, tuv - vec2(0.0, px.y)).rgb);
    vec3 star = max(col - pow(ring, vec3(2.2)), vec3(0.0));
    float h = hash12(floor(tuv * vec2(2048.0, 2003.0) / 3.0));
    float tw = 0.5 + 0.5 * sin(u_time * (2.0 + 5.0 * h) + h * 40.0);
    col += star * sky * (tw * (0.4 + 1.6 * hiss + 0.8 * shimmer) - 0.25);
    // The sky's glow over the skyline swells a little with the bass
    float rg = exp(-max(uv.y - groundTop(uv.x), 0.0) / 0.12) * sky;
    col += vec3(0.03, 0.06, 0.14) * 0.06 * rg * (0.6 * gust + 0.3 * air) * (0.5 + 0.5 * glow);
    // Gusts lift a faint moonlit haze over the far dunes
    float farK = smoothstep(5.0, 20.0, zw) * gnd;
    return mix(col, vec3(0.42, 0.33, 0.28) * (0.6 + 0.2 * air), farK * (0.03 + 0.06 * gust));
}

// Moonlight's grade: the long exposure's sand a little less saturated, cooler and dimmer, as the eye sees moonlight
vec3 sceneGrade(vec3 col, float sand) {
    vec3 g = mix(col, vec3(dot(col, vec3(0.2126, 0.7152, 0.0722))), 0.35) * vec3(0.86, 0.91, 1.02) * 0.82;
    return mix(col * vec3(0.90, 0.93, 1.0), g, sand);
}
