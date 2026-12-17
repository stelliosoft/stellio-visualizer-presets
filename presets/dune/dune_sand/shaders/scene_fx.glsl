// Dune Sand's look in the composite pass: low sun off the right edge, warm haze, heat shimmer on the horizon.
const float GROUND_EDGE = 0.03;           // the ground fades in over this much photo v under the horizon
const float LIT_LO = 0.08, LIT_HI = 0.30; // linear luminance of sunlit sand
const float RIPPLE_GAIN = 1.8;
const float RIPPLE_LIT = 0.3;      // the bright crest band stays near smooth
const float RIPPLE_FAR = 24.0;     // ripples fade out by this world depth
const float RIPPLE_RELIEF = 0.05;  // faint standing ripples on the windward slope between swells
const float RIPPLE_WANDER = 0.35;  // phase wander (cycles): uneven spacing, forks
const float RIPPLE_BREAK = 0.6;    // broken crests
const float RIPPLE_TROUGH = 0.5;   // trough darkening relative to crest lift
const float RIPPLE_LOCAL = 0.4;    // how patchy a swell is
const float SAND_TEX = 0.0, SAND_TEX_FREQ = 1.0, SAND_TEX_Z = 1.0;   // the photo has its own grain
const float GLINT_FAR = 12.0;      // glints out to this world depth
const float GLINT_TROUGH = 0.1;    // glints off the faces turned away from the sun
const float SHEET_FAR = 60.0;      // streamers fade out by this world depth
const float DUST_GAIN = 1.0;
const vec3 GLINT_COL = vec3(1.0, 0.80, 0.52);

// Heat shimmer over the far dunes and the horizon
vec2 sceneWarp(vec2 uv) {
    if (u_quality > 1.5) return vec2(0.0);
    float band = exp(-pow((uv.y - (VH - 0.012)) / 0.03, 2.0));
    return band * 0.0004 * vec2(sin(uv.y * 900.0 + u_time * 3.0 + 3.0 * sin(uv.x * 40.0)), 0.4 * sin(uv.x * 300.0 - u_time * 2.0));
}

// Shadows get a cool sky fill that rises a little with the gusts
vec3 sceneShade(vec3 col, float sand, float litMask, float gust) {
    return col + (sand - litMask) * vec3(0.004, 0.006, 0.012) * (1.0 + gust);
}

vec3 sceneLight(vec3 col, vec2 uv, vec2 puv, float gnd, float zw, float air, float gust, float kick, float hiss,
                float shimmer, float glow) {
    // The low sun beyond the right edge: warm glow in the sky and air, swelling with energy
    vec2 sp = vec2((uv.x - 1.18) * PHOTO_ASPECT, uv.y - (VH + 0.06));
    float sg = exp(-length(sp) * 2.2);
    col += vec3(1.0, 0.62, 0.30) * sg * (0.10 + 0.10 * air) * (0.4 + 0.6 * glow);
    // Gusts lift a sand haze over the far dunes: distance fades into a warm veil
    float farK = smoothstep(4.0, 40.0, zw) * gnd + (1.0 - gnd) * smoothstep(0.06, 0.0, uv.y - VH) * 0.6;
    vec3 hazeCol = vec3(0.80, 0.56, 0.36) * (0.55 + 0.25 * air);
    return mix(col, hazeCol, farK * (0.04 + 0.08 * gust));
}

vec3 sceneGrade(vec3 col, float sand) { return col * vec3(1.03, 1.0, 0.96); }
