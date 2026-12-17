// The Namib photo with drifting sand, and the lyric line written in sunlit sand on the foreground slope.
// u_pass_0 = prep (split lyrics), u_pass_1 = halo (their blur), u_pass_2 = state. The photo is asset 0.
#include "shaders/lib.glsl"
in vec2 v_uv;
out vec4 frag_color;

const float FORM_SEC = 0.55;   // the new line gathers from grains, upwind (left) end first
const float BLOW_SEC = 0.75;   // the old line shears off grain by grain, upwind end first, and streams downwind

vec4 prep_at(vec2 luv) {
    if (luv.x < 0.0 || luv.x > 1.0 || luv.y < 0.0 || luv.y > 1.0) return vec4(0.0);
    return stvis_sample_target(u_pass_0, luv);
}

vec4 halo_at(vec2 luv) {
    vec2 e = smoothstep(vec2(-0.08, -0.3), vec2(0.0), luv) * (1.0 - smoothstep(vec2(1.0), vec2(1.08, 1.3), luv));
    return stvis_sample_target(u_pass_1, clamp(luv, vec2(0.0), vec2(1.0))) * e.x * e.y;
}

// A round grain inside its cell: 1 at the centre, 0 at the rim.
float grain_dot(vec2 f, float r) {
    return 1.0 - smoothstep(r * 0.55, r, length(f - 0.5));
}

void main() {
    vec2 res = u_resolution;
    vec2 px = v_uv * res;                      // bottom-left origin on every backend
    vec2 uv = v_uv;
    float wind = stvis_param(0);
    float glow_amt = stvis_param(1);
    vec4 st = stvis_fetch(u_pass_2, ivec2(0, 0));
    float age = st.r;
    float voice = st.g;   // vocal band: the sung line glows and breathes
    float gust = st.b;    // bass: sand drift
    float highs = st.a;   // highs: fine dust off the letters, glints
    float flow = stvis_mod(0) * wind;

    // 1) Photo, aspect-filled: the 3:4 portrait crop on a tall screen, the whole 4:3 frame on a wide one.
    float sa = res.x / max(res.y, 1.0);
    bool wide = sa > 1.0;
    float pa = wide ? u_asset_aspect.y : u_asset_aspect.x;
    pa = pa > 0.0 ? pa : (wide ? 4.0 / 3.0 : 0.75);
    vec2 puv = uv;
    if (sa < pa) puv.x = 0.5 + (uv.x - 0.5) * sa / pa;
    else puv.y = 0.42 + (uv.y - 0.42) * pa / sa;
    puv = clamp(puv, vec2(0.0), vec2(1.0));
    vec3 col = wide ? stvis_sample_image(u_asset_1, puv).rgb : stvis_sample_image(u_asset_0, puv).rgb;
    col = pow(col, vec3(2.2));
    float lum = dot(col, vec3(0.2126, 0.7152, 0.0722));

    // 2) The sunlit sand warms a little with the voice; the sky stays.
    float sandness = smoothstep(0.05, 0.25, col.r - col.b);
    col *= 1.0 + 0.08 * glow_amt * voice * sandness * smoothstep(0.03, 0.4, lum);

    // 3) Wind drift: low sand streamers sweeping the ground left to right, stronger with the bass.
    float ground = 1.0 - smoothstep(0.46, 0.6, puv.y);
    if (ground > 0.0 && wind > 0.0) {
        vec2 q = vec2(uv.x * sa * 1.6 - flow * 0.9, uv.y * 110.0);
        q.y += 5.0 * vnoise(vec2(uv.x * sa * 2.0 - flow * 0.25, uv.y * 7.0));
        float s = vnoise(q) * vnoise(vec2(q.x * 3.1 - flow * 1.4, q.y * 0.5 + 3.1));
        float streak = smoothstep(0.26, 0.6, s);
        float amt = ground * (0.03 + 0.95 * gust) * min(wind, 1.5);
        // blown sand catches the low sun: a lighter, paler sheet over the ground
        col = mix(col, col * 1.45 + vec3(0.04, 0.025, 0.012), streak * amt * sandness * smoothstep(0.02, 0.12, lum));

        // airborne grains skimming the slope: short sand-coloured streaks, more and faster with the bass
        float g = max(2.0, res.x / 360.0);
        vec2 gp = (px + vec2(-flow * res.x * 0.5, 0.0)) / vec2(g * 7.0, g);
        vec2 gc = floor(gp);
        vec3 h = hash32(gc);
        float density = 0.004 + 0.03 * gust;
        vec2 f = fract(gp) - vec2(0.5);
        float capsule = (1.0 - smoothstep(0.25, 0.5, abs(f.x) + 0.1 * h.y)) * (1.0 - smoothstep(0.12, 0.3, abs(f.y)));
        float lit = step(h.x, density) * capsule * (0.35 + 0.65 * h.z);
        col = mix(col, vec3(1.0, 0.72, 0.48) * (0.5 + 0.7 * lum), clamp(lit * ground * sandness * (0.15 + 0.35 * gust) * min(wind, 1.5), 0.0, 1.0));
    }

    // 4) The lyric box.
    vec4 box = lyric_box(res, stvis_param(2));
    vec2 luv = (px - box.xy) / box.zw;
    luv = 0.5 + (luv - 0.5) / (1.0 + 0.035 * glow_amt * voice);   // the letters breathe with the voice
    vec2 tex_px = box.zw / vec2(512.0, 128.0);                 // screen pixels per lyric texel
    if (luv.x > -0.05 && luv.x < 1.6 && luv.y > -0.3 && luv.y < 2.2) {
        float g = max(2.0, 1.15 * tex_px.x);                    // a grain: about one lyric texel
        vec2 gp = px / g;
        vec2 gc = floor(gp);
        vec2 gf = fract(gp);
        vec3 h = hash32(gc);
        vec2 cl = ((gc + 0.5) * g - box.xy) / box.zw;           // the grain's centre in box uv
        vec2 jitter = (h.xy - 0.5) * 0.9 / vec2(512.0, 128.0);  // grainy letter edges

        vec4 hl = halo_at(luv);
        vec4 hs = halo_at(luv - vec2(1.4, -2.2) / vec2(512.0, 128.0));   // the low sun casts down-right

        // The line that left: grains lift off upwind-first and blow right and up, thinning out.
        float old_a = 0.0;
        float old_next = 0.0;
        float old_warm = 0.0;
        if (age < BLOW_SEC + 0.3) {
            float delay = 0.05 * h.z + 0.4 * clamp(cl.x, 0.0, 1.0);        // letter by letter, upwind end first
            float t = clamp((age - delay) / (BLOW_SEC - 0.4), 0.0, 1.0);
            float e = t * (0.35 + 0.65 * t);                               // picked up slowly, then flying
            // the letter slides off whole at first, then its grains fan out along a rising curl
            vec2 w = vec2(0.2 + 0.04 * h.x + 0.35 * h.y * e, 0.16 + 0.04 * h.y + 0.75 * h.x * e) * e;
            w.y += 0.05 * sin(9.0 * e + 6.28 * h.z) * e;
            vec4 o = prep_at(cl - w + jitter);
            float alive = 1.0 - smoothstep(0.25, 1.0, t);
            float shape = mix(1.0, grain_dot(gf, 0.8), smoothstep(0.0, 0.1, t));
            float keep = step(hash12(gc + 5.0), 1.0 - smoothstep(0.0, 0.15, t) * (0.35 + 0.55 * t));   // thins as it goes
            old_a = smoothstep(0.3, 0.6, o.b) * alive * shape * keep;
            old_warm = smoothstep(0.0, 0.25, t);
            old_next = o.a * (1.0 - smoothstep(0.0, 0.35, age));
        }

        // The sung line: grains gather from upwind, the last ones landing at FORM_SEC.
        float delay = 0.06 * h.z + 0.2 * clamp(cl.x, 0.0, 1.0);
        float t = clamp((age - delay) / (FORM_SEC - 0.26), 0.0, 1.0);
        float e = 1.0 - (1.0 - t) * (1.0 - t) * (1.0 - t);
        vec2 from = vec2(-0.08 - 0.12 * h.y, -0.22 - 0.3 * h.x * h.x);   // lifted off the ground, a little upwind
        float cur_a;
        float cur_warm = 0.0;
        float next_a;
        float relief = 0.0;
        if (t < 1.0) {
            vec4 c = prep_at(cl - from * (1.0 - e) + jitter);
            float shape = mix(grain_dot(gf, 0.95), 1.0, smoothstep(0.75, 1.0, e));
            float keep = step(hash12(gc + 23.0), 0.3 + 0.7 * e * e);        // a thin stream thickening as it lands
            cur_a = smoothstep(0.3, 0.6, c.r) * shape * smoothstep(0.0, 0.15, t) * keep;
            cur_warm = 1.0 - smoothstep(0.6, 1.0, e);
            next_a = prep_at(luv).g * smoothstep(0.15, 0.6, age);
        } else {
            vec4 c = prep_at(luv + jitter);
            cur_a = smoothstep(0.34, 0.62, c.r);
            next_a = c.g;
            // heaped sand: lit on the sun side (upper left), shaded on the far side
            vec2 l = vec2(-0.7, 0.7) / vec2(512.0, 128.0);
            relief = prep_at(luv - l).r - prep_at(luv + l).r;
        }

        // Dust off the letters: with the highs, fine grains lift off the letter tops and curl away downwind.
        float drift = 0.0;
        if (wind > 0.0) {
            float ph = fract(u_time * (0.7 + 0.5 * h.y) + h.x);
            vec2 dw = vec2(0.03 + 0.12 * h.z, 0.12 + 0.3 * h.y) * ph;
            dw.x += 0.04 * ph * ph * sin(6.0 * h.x + 3.0 * ph);
            float d = prep_at(cl - dw).r;
            float take = step(h.z, 0.03 + 0.8 * highs) * min(wind, 1.5);
            drift = smoothstep(0.3, 0.6, d) * take * (1.0 - ph * ph) * grain_dot(gf, 0.85) * smoothstep(FORM_SEC, FORM_SEC + 0.3, age);
        }

        // Shade the sand under the text (local contrast), then the cast shadow.
        float shade = clamp(hl.r * 1.4 + hl.g * 0.6, 0.0, 1.0) * smoothstep(0.0, 0.25, age);
        float shade_old = clamp(hl.b * 1.4, 0.0, 1.0) * (1.0 - smoothstep(0.0, 0.45, age));
        col *= 1.0 - 0.6 * max(shade, shade_old);
        vec2 bo = vec2(10.0, 6.0) / vec2(128.0, 32.0);
        vec4 wide_h = (halo_at(luv + bo) + halo_at(luv - bo) + halo_at(luv + vec2(bo.x, -bo.y)) + halo_at(luv - vec2(bo.x, -bo.y))) * 0.25;
        col *= 1.0 - 0.3 * clamp(max(wide_h.r * 2.5 * smoothstep(0.0, 0.3, age), wide_h.b * 2.5 * (1.0 - smoothstep(0.0, 0.5, age))), 0.0, 1.0);
        float shadow = max(hs.r * smoothstep(0.1, 0.4, age), hs.b * (1.0 - smoothstep(0.0, 0.3, age)));
        col *= 1.0 - 0.5 * clamp(shadow * 1.6, 0.0, 1.0);

        // Sunlit sand letters: warm white, a fine grain in them, a warm glow with the voice.
        float tex = (0.8 + 0.32 * h.x) * (1.0 + 0.35 * relief);
        float glint = step(0.993 - 0.035 * highs, h.z) * (0.6 + 0.4 * sin(u_time * 5.0 + h.x * 40.0)) * (0.3 + 1.2 * highs);
        vec3 sand_hi = vec3(0.98, 0.76, 0.42) * tex;   // sunlit gold sand (#F3D9A4)
        vec3 sand_lo = vec3(0.78, 0.48, 0.26) * tex;
        float pulse = glow_amt * voice;
        col += vec3(1.0, 0.5, 0.2) * (hl.r * 0.9 + wide_h.r * 1.2) * pulse;   // the warm glow swells with the voice band
        col = mix(col, sand_lo * 0.9, next_a * 0.55);
        col = mix(col, mix(sand_hi * 1.05, sand_lo, old_warm), old_a);
        col = mix(col, mix(sand_hi * (0.85 + 0.45 * pulse) + vec3(1.0, 0.9, 0.7) * glint, sand_lo, cur_warm), cur_a);
        col = mix(col, vec3(1.0, 0.86, 0.6) * 1.2, drift);
    }

    // 5) Tone: filmic shoulder, gamma, dither.
    col = col / (1.0 + 0.15 * col);
    col = pow(max(col, vec3(0.0)), vec3(1.0 / 2.2));
    col += (hash12(px + fract(u_time) * 61.0) - 0.5) / 255.0;
    frag_color = vec4(clamp(col, 0.0, 1.0), 1.0);
}
