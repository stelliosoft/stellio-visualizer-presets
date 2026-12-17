in vec2 v_uv;
out vec4 frag_color;

// u_pass_0 = dust haze (quarter res, linear). The photo is asset 0.
const float VH = 0.73;
const float FL = 1.6;

// World maths is in the original photo's uv (3264 x 2448, 4:3). The asset is its 2048 x 2048 crop PHOTO_SUB
// (origin, size in original uv): the original's sharpest square around the crest, the sky's top 8 % dropped.
float photoAspect() { return 1.3333333; }
const vec4 PHOTO_SUB = vec4(0.20496, 0.0, 0.68995, 0.91993);
vec4 photoCrop() {
    float A = u_resolution.x / max(u_resolution.y, 1.0);
    float P = photoAspect();
    float hv = min(PHOTO_SUB.w, PHOTO_SUB.z * P / A);
    vec2 size = vec2(A * hv / P, hv);
    vec2 focus = vec2(mix(0.55, 0.565, smoothstep(0.6, 1.0, A)), mix(0.47, 0.55, smoothstep(1.8, 4.0, A)));
    vec2 o = clamp(focus - 0.5 * size, PHOTO_SUB.xy, PHOTO_SUB.xy + PHOTO_SUB.zw - size);
    return vec4(o, size);
}
vec3 camPos() {
    float on = stvis_param(4) > 0.5 ? 1.0 : 0.0;
    return vec3(0.018 * sin(u_time * 0.071) * on, 1.0 + 0.010 * sin(u_time * 0.053 + 1.3) * on, 0.0);
}

float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}
float vnoise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = hash12(i), b = hash12(i + vec2(1.0, 0.0)), c = hash12(i + vec2(0.0, 1.0)), d = hash12(i + vec2(1.0, 1.0));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

vec3 tonemap(vec3 c) {
    float m = max(max(c.r, c.g), c.b);
    float k = 0.78;
    float mm = m < k ? m : k + (1.0 - k) * (1.0 - exp(-(m - k) / (1.0 - k)));
    return c * (mm / max(m, 1e-5));
}

void main() {
    vec2 res = max(u_resolution, vec2(1.0));
    vec4 crop = photoCrop();
    vec3 cam = camPos();
    float P = photoAspect();
    float playing = clamp(u_is_playing, 0.0, 1.0);
    vec4 drive = stvis_fetch(u_pass_1, ivec2(0, 0));
    float gust = clamp(drive.r, 0.0, 1.0);
    float flow = stvis_mod(0);
    float kick = clamp(drive.g, 0.0, 1.0);
    float air = clamp(stvis_mod(1) * 4.0, 0.0, 1.0) * playing;
    float hiss = clamp(drive.a, 0.0, 1.5);
    vec4 beat = stvis_fetch(u_pass_1, ivec2(1, 0));
    float shimmer = clamp(beat.g, 0.0, 1.5);
    float bassNow = clamp(beat.b, 0.0, 1.0);
    float glow = clamp(stvis_param(2), 0.0, 2.0);

    vec2 uv = crop.xy + v_uv * crop.zw;          // photo uv of this pixel

    // Parallax: the ground under a drifting camera; nearer ground slides more. Sky stays.
    float below = VH - uv.y;
    float zg = FL / max(below, 0.02);
    float gnd = smoothstep(0.0, 0.03, below);
    vec2 puv = uv;
    puv.x += gnd * FL * cam.x / (zg * P);
    puv.y += gnd * FL * (cam.y - 1.0) / zg;
    // Heat shimmer over the far dunes and the horizon
    float band = exp(-pow((uv.y - (VH - 0.012)) / 0.03, 2.0));
    if (u_quality < 1.5) puv += band * 0.0011 * vec2(sin(uv.y * 900.0 + u_time * 7.0 + 3.0 * sin(uv.x * 40.0)), 0.4 * sin(uv.x * 300.0 - u_time * 5.0));

    vec3 photo = stvis_sample_image(u_asset_0, clamp((puv - PHOTO_SUB.xy) / PHOTO_SUB.zw, vec2(0.0), vec2(1.0))).rgb;
    vec3 col = pow(max(photo, vec3(0.0)), vec3(2.2));

    // World point on the ground plane for this pixel
    float zw = FL / max(below, 0.004);
    vec3 wp = vec3((uv.x - 0.5) * P * zw / FL, 0.0, zw);
    float lum = dot(col, vec3(0.2126, 0.7152, 0.0722));
    float litMask = smoothstep(0.08, 0.30, lum) * gnd;            // sunlit sand

    // Sunlight breathes with the bass; shadows get a cool sky fill
    col *= 1.0 + litMask * 0.04 * gust;   // the beat moves grains, never the light
    col += (1.0 - litMask) * gnd * vec3(0.004, 0.006, 0.012) * (1.0 + gust);

    // Blowing-sand sheet: streamers racing over the ground in the gusts, thicker near the lit crest
    vec2 sq = vec2((wp.x + flow * 1.6) * 0.55, wp.z * 2.2 + 0.35 * sin(wp.x * 0.7 + flow * 0.3));
    bool cheap = u_quality > 1.5;   // low tiers: one noise octave, no fine streaks, no glitter
    float st = smoothstep(0.38, 0.78, cheap ? vnoise(sq) : 0.65 * vnoise(sq) + 0.35 * vnoise(sq * 2.3 + 7.1));
    float fine = cheap ? 0.6 : vnoise(vec2((wp.x + flow * 3.0) * 6.0, wp.z * 14.0));
    float sheet = st * (0.25 + 0.75 * fine) * gnd * smoothstep(60.0, 3.0, zw);
    float sheetAmt = (0.02 + 0.08 * gust + 0.03 * kick) * (0.4 + 0.6 * litMask);
    // lit sand gets brighter where grains catch the sun; shade stays shade
    col *= 1.0 + clamp(sheet * sheetAmt, 0.0, 0.5) * (2.0 * litMask - 0.15);

    // The kick's ripple bands on the lit near sand (as the grains' hop in simulate.comp.glsl): the surface the
    // grains just left flashes darker in the troughs, lighter on the crests, fading with the kick
    float rip = 0.5 + 0.5 * sin(wp.x * (6.2831853 / 0.12) + wp.z * 0.9 + flow * 2.5);
    col *= 1.0 + litMask * smoothstep(9.0, 1.5, zw) * kick * (0.10 + 0.20 * bassNow) * (rip * rip - 0.4);

    // Quartz glitter on the lit sand: sparse pixels that twinkle, more with the treble
    if (!cheap) {
        vec2 gp = floor(v_uv * res / 2.0);
        float gh = hash12(gp + 17.0);
        float tw = fract(gh * 13.7 + u_time * (0.4 + gh * 1.7));
        float spark = step(0.992, gh) * pow(tw, 30.0) * litMask * smoothstep(8.0, 2.5, zw);
        col += vec3(1.0, 0.86, 0.62) * spark * (0.25 + 1.5 * hiss + 1.2 * shimmer);
    }

    // The low sun beyond the right edge: warm glow in the sky and air, swelling with energy
    vec2 sp = vec2((uv.x - 1.18) * P, uv.y - (VH + 0.06));
    float sg = exp(-length(sp) * 2.2);
    col += vec3(1.0, 0.62, 0.30) * sg * (0.10 + 0.10 * air) * (0.4 + 0.6 * glow);

    // Gusts lift a sand haze over the far dunes: distance fades into a warm veil
    float farK = smoothstep(4.0, 40.0, zw) * gnd + (1.0 - gnd) * smoothstep(0.06, 0.0, uv.y - VH) * 0.6;
    vec3 hazeCol = vec3(0.80, 0.56, 0.36) * (0.55 + 0.25 * air);
    col = mix(col, hazeCol, farK * (0.04 + 0.08 * gust));

    // Fine dust off the crest (quarter-res splats), lit by the sun
    vec3 dust = stvis_sample_target(u_pass_0, v_uv).rgb;
    col += dust * (0.45 + 0.6 * glow) * (1.0 + 0.4 * kick);

    // Grade: a touch of warmth, soft shoulder, vignette, film grain
    col *= vec3(1.03, 1.0, 0.96);
    vec2 vp = (v_uv - 0.5) * vec2(res.x / res.y, 1.0);
    col *= 1.0 - 0.22 * smoothstep(0.35, 1.1, length(vp));
    vec3 ldr = pow(tonemap(col), vec3(1.0 / 2.2));
    float n = hash12(floor(v_uv * res) + fract(u_time * 37.0) * 311.0);
    ldr += (n - 0.5) * (1.6 / 255.0);
    frag_color = vec4(clamp(ldr, 0.0, 1.0), 1.0);
}
