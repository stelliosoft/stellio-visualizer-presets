// Dune Sand Night's look in the composite pass: cool starlight on the sand, the Milky Way breathing with the bass,
// stars twinkling with the highs, a faint airglow along the ridge.
const float GROUND_EDGE = 0.004;           // the ridge is a sharp edge against the sky
const float LIT_LO = 0.004, LIT_HI = 0.035; // linear luminance of the starlit sand
const float RIPPLE_GAIN = 3.4;
const float RIPPLE_LIT = 1.0;
const float RIPPLE_FAR = 110.0;
const float RIPPLE_RELIEF = 0.16;  // starlight sharpens the photo's soft ripples: crests up, troughs down
const float RIPPLE_WANDER = 0.0;   // the photo's own ripples: no wander
const float RIPPLE_BREAK = 0.0;
const float RIPPLE_TROUGH = 0.8;
const float RIPPLE_LOCAL = 0.85;   // a swell is a patch of starlit crests drifting downwind, not the whole dune
const float SAND_TEX = 0.35, SAND_TEX_FREQ = 1500.0, SAND_TEX_Z = 25.0;   // grain on the soft long exposure
const float GLINT_FAR = 70.0;
const float GLINT_TROUGH = 0.0;    // glints only on the crests catching the sky
const float SHEET_FAR = 140.0;
const float DUST_GAIN = 0.25;       // thin dust at night, no veil over the ridge
const vec3 GLINT_COL = vec3(0.70, 0.82, 1.0);

vec2 sceneWarp(vec2 uv) { return vec2(0.0); }

vec3 sceneShade(vec3 col, float sand, float litMask, float gust) {
    return col + (sand - litMask) * vec3(0.0015, 0.0025, 0.006) * (1.0 + 0.5 * gust);
}

vec3 sceneLight(vec3 col, vec2 uv, vec2 puv, float gnd, float zw, float air, float gust, float kick, float hiss,
                float shimmer, float glow) {
    float sky = 1.0 - gnd;
    // Stars: the photo's points of light over their surroundings, each twinkling on its own, harder with the highs
    vec2 px = 2.5 / (vec2(1523.0, 2048.0) * PHOTO_SUB.zw);
    vec2 tuv = clamp((puv - PHOTO_SUB.xy) / PHOTO_SUB.zw, vec2(0.0), vec2(1.0));
    vec3 ring = 0.25 * (stvis_sample_image(u_asset_0, tuv + vec2(px.x, 0.0)).rgb + stvis_sample_image(u_asset_0, tuv - vec2(px.x, 0.0)).rgb
                      + stvis_sample_image(u_asset_0, tuv + vec2(0.0, px.y)).rgb + stvis_sample_image(u_asset_0, tuv - vec2(0.0, px.y)).rgb);
    vec3 star = max(col - pow(ring, vec3(2.2)), vec3(0.0));
    float h = hash12(floor(tuv * vec2(1523.0, 2048.0) / 3.0));
    float tw = 0.5 + 0.5 * sin(u_time * (2.0 + 5.0 * h) + h * 40.0);
    col += star * sky * (tw * (0.4 + 1.6 * hiss + 0.8 * shimmer) - 0.25);
    // The Milky Way and the sky glow swell with the bass: the band's diffuse light, not the black between
    float band = max(dot(pow(ring, vec3(2.2)), vec3(0.3, 0.4, 0.3)) - 0.004, 0.0);
    float high = smoothstep(groundTop(uv.x) + 0.08, groundTop(uv.x) + 0.25, uv.y);   // the band, not the low haze
    col += sky * high * band * vec3(0.9, 0.95, 1.2) * (0.6 * gust + 0.3 * air) * (0.5 + 0.5 * glow);
    // A faint airglow along the ridge, barely moving
    float rg = exp(-max(uv.y - groundTop(uv.x), 0.0) / 0.05) * sky;
    col += vec3(0.10, 0.13, 0.22) * 0.03 * rg * (0.8 + 0.2 * air) * (0.4 + 0.6 * glow);
    return col;
}

// Starlight grade: the sand silvery and cool where it catches the light, a little warmth left in the troughs, more
// contrast than the photo's flat long exposure; the night a touch blue
vec3 sceneGrade(vec3 col, float sand) {
    float l = dot(col, vec3(0.2126, 0.7152, 0.0722));
    float t = smoothstep(0.002, 0.03, l);
    vec3 tone = mix(vec3(0.82, 0.83, 0.92), vec3(0.72, 0.90, 1.32), t);
    vec3 s = tone * 0.03 * pow(max(l, 0.0) / 0.03, 1.25) * 3.0;
    s /= 1.0 + 6.0 * max(dot(s, vec3(0.2126, 0.7152, 0.0722)) - 0.06, 0.0);   // no blown-out crest
    return mix(col * vec3(0.92, 0.97, 1.08), s, sand);
}
