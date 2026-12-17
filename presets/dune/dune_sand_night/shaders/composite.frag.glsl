in vec2 v_uv;
out vec4 frag_color;

// Dune Sand presets: the photo, the sand's surface reacting to the music, the dust haze. u_pass_0 = dust haze
// (quarter res, linear), u_pass_1 = drive. The scene's look (sun, sky, grade) is in shaders/scene_fx.glsl.
#include "shaders/scene.glsl"
#include "shaders/dune_core.glsl"
#include "shaders/dune_terrain.glsl"
#include "shaders/scene_fx.glsl"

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
    float P = PHOTO_ASPECT;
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
    bool cheap = u_quality > 1.5;   // low tiers: one noise octave, no fine streaks, no glitter

    vec2 uv = crop.xy + v_uv * crop.zw;          // photo uv of this pixel

    // Parallax: the ground under a drifting camera, nearer ground slides more; the sky at its own depth
    float below = VH - uv.y;
    float gnd = smoothstep(0.0, GROUND_EDGE, groundTop(uv.x) - uv.y);
    float zg = mix(skyDepth(uv.x), FL * CAMH / max(below, 0.02), gnd);
    vec2 puv = uv + vec2(FL * cam.x / (zg * P), FL * (cam.y - CAMH) / zg);
    puv += sceneWarp(uv);

    vec3 photo = stvis_sample_image(u_asset_0, clamp((puv - PHOTO_SUB.xy) / PHOTO_SUB.zw, vec2(0.0), vec2(1.0))).rgb;
    // Dune Sand Night: the sand under the tall crop from the full-resolution detail asset, eased in from its edges
    vec2 duv = (puv - DETAIL_SUB.xy) / DETAIL_SUB.zw;
    float dw = smoothstep(0.0, 0.03, duv.x) * smoothstep(1.0, 0.97, duv.x) * smoothstep(1.0, 0.97, duv.y);
    if (dw > 0.0) photo = mix(photo, stvis_sample_image(u_asset_3, clamp(duv, vec2(0.0), vec2(1.0))).rgb, dw);
    vec3 col = pow(max(photo, vec3(0.0)), vec3(2.2));

    // The ground under this pixel: the plane's depth, the photo's sand and its baked surface
    float zw = FL * CAMH / max(below, 0.004);
    float lum = dot(col, vec3(0.2126, 0.7152, 0.0722));
    Terrain ter = terrainAt(puv);
    float sand = ter.sand * gnd;
    float litMask = smoothstep(LIT_LO, LIT_HI, lum) * sand;

    col *= 1.0 + litMask * 0.04 * gust;   // the beat moves grains, never the light
    col = sceneShade(col, sand, litMask, gust);

    // Blowing-sand sheet: streamers racing over the dune's surface in the gusts, along the wind as it follows the
    // slopes (the baked along-wind / along-contour coordinates), thicker on the lit sand
    vec2 sc = streamCoord(puv);
    vec2 sq = vec2((sc.x + flow * 1.6) * 0.55, sc.y * 2.2 + 0.35 * sin(sc.x * 0.7 + flow * 0.3));
    float st = smoothstep(0.38, 0.78, cheap ? vnoise(sq) : 0.65 * vnoise(sq) + 0.35 * vnoise(sq * 2.3 + 7.1));
    float fine = cheap ? 0.6 : vnoise(vec2((sc.x + flow * 3.0) * 1.5, sc.y * 14.0));
    float sheet = st * (0.25 + 0.75 * fine) * sand * smoothstep(SHEET_FAR, 3.0, zw);
    float sheetAmt = (0.02 + 0.12 * gust + 0.03 * kick) * (0.4 + 0.6 * litMask);
    col *= 1.0 + clamp(sheet * sheetAmt, 0.0, 0.5) * (2.0 * litMask - 0.15);

    // A bass swell's ripples (as the grains' hop in simulate.comp.glsl): the windward sand the grains just left shows its
    // ripples, crests catching the light on their lit flank, troughs darker, fading with the swell. They run along
    // the dune's contours and creep downwind with the mids.
    // a slow wander of the phase along the contours and of the strength: uneven spacing, broken and forked crests
    float wander = vnoise(sc * vec2(0.35, 0.9)) - 0.5;
    vec2 rp = rippleAt(ter, stvis_fetch(u_pass_1, ivec2(2, 0)).b * RIPPLE_DRIFT + RIPPLE_WANDER * wander);
    rp *= 1.0 - RIPPLE_BREAK * smoothstep(0.35, 0.75, vnoise(sc * vec2(0.6, 2.2) + 3.7));
    float m = length(ter.rip);
    // an asymmetric ripple: a long gentle stoss, a short steep lee; its slope towards the light lights it
    float sn = rp.y, cs = rp.x;
    float slope = sn + 0.45 * (2.0 * sn * cs) / max(m, 1e-3);           // ~ -dh/dphase
    float shade = ter.sunward * slope + 0.35 * cs;
    shade = max(shade, RIPPLE_TROUGH * shade);   // the troughs stay lighter than the crests are bright: low-sun relief
    // finer and fainter up the slope and into the distance; on the lit band per the scene
    float ripFade = smoothstep(RIPPLE_FAR, 0.2 * RIPPLE_FAR, zw) * mix(1.0, RIPPLE_LIT, litMask);
    // the swell lands in patches drifting with the wind, most of the field unchanged at any moment
    float patchy = smoothstep(0.38, 0.68, vnoise(sc * vec2(0.10, 0.22) - vec2(flow * 0.9, 0.0) + 11.0));
    float ripAmt = kick * (0.10 + 0.20 * bassNow) * RIPPLE_GAIN * mix(1.0, 2.0 * patchy, RIPPLE_LOCAL);
    col *= 1.0 + sand * ripFade * (ripAmt + RIPPLE_RELIEF) * shade;   // the swell's flash on a standing relief
    // a fine sand texture, perspective-scaled (coarser near, finer far), for a soft photo
    if (SAND_TEX > 0.0 && !cheap) {
        vec2 tq = puv * vec2(P, 1.0) * SAND_TEX_FREQ * zw / SAND_TEX_Z;
        float tx = 0.35 * vnoise(tq) + 0.25 * vnoise(tq * 2.1 + 5.3) + 0.4 * hash12(floor(tq * 2.0)) - 0.5;
        col *= 1.0 + SAND_TEX * tx * sand;
    }

    // Glitter on the lit sand: sparse pixels that twinkle, more with the treble
    if (!cheap) {
        vec2 gp = floor(v_uv * res / 2.0);
        float gh = hash12(gp + 17.0);
        float tw = fract(gh * 13.7 + u_time * (0.25 + gh * 0.6));
        // quartz glints on the ripple faces turned to the light, held a few frames, more of them with the highs
        float spark = step(0.994 - 0.004 * min(hiss, 1.0), gh) * pow(tw, 12.0) * litMask
                    * smoothstep(GLINT_FAR, 0.3 * GLINT_FAR, zw) * mix(GLINT_TROUGH, 1.0, smoothstep(-0.2, 0.8, shade));
        col += GLINT_COL * spark * (0.4 + 3.0 * hiss + 1.5 * shimmer);
    }

    col = sceneLight(col, uv, puv, gnd, zw, air, gust, kick, hiss, shimmer, glow);

    // Fine dust off the crest (quarter-res splats), lit by the scene's light
    vec3 dust = stvis_sample_target(u_pass_0, v_uv).rgb;
    col += dust * DUST_GAIN * (0.45 + 0.6 * glow) * (1.0 + 0.4 * kick);

    // Grade, soft shoulder, vignette, film grain
    col = sceneGrade(col, sand);
    vec2 vp = (v_uv - 0.5) * vec2(res.x / res.y, 1.0);
    col *= 1.0 - 0.22 * smoothstep(0.35, 1.1, length(vp));
    vec3 ldr = pow(tonemap(col), vec3(1.0 / 2.2));
    float n = hash12(floor(v_uv * res) + fract(u_time * 37.0) * 311.0);
    ldr += (n - 0.5) * (1.6 / 255.0);
    frag_color = vec4(clamp(ldr, 0.0, 1.0), 1.0);
}
