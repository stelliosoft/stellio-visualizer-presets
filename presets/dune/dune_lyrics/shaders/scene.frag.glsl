// The Namib photo with drifting sand, and the lyric line written in sunlit sand on the foreground slope.
// u_pass_0 = prep (split lyrics), u_pass_1 = halo (their blur), u_pass_2 = state. The photo is asset 0.
#include "shaders/lib.glsl"
in vec2 v_uv;
out vec4 frag_color;

const float FORM_SEC = 0.34;   // the new line gathers from grains, upwind (left) end first
const float BLOW_SEC = 0.42;   // the old line lifts off up and downwind, thinning, out of the new line's way

vec4 prep_at(vec2 luv) {
    if (luv.x < 0.0 || luv.x > 1.0 || luv.y < 0.0 || luv.y > 1.0) return vec4(0.0);
    return stvis_sample_target(u_pass_0, luv);
}

vec4 halo_at(vec2 luv) {
    vec2 e = smoothstep(vec2(-0.08, -0.3), vec2(0.0), luv) * (1.0 - smoothstep(vec2(1.0), vec2(1.08, 1.3), luv));
    return stvis_sample_target(u_pass_1, clamp(luv, vec2(0.0), vec2(1.0))) * e.x * e.y;
}

// How much of the letter at a point of the box is sung: 0 to come, 1 sung, between at the edge passing through the word.
// A song with only its lines timed has every letter sung.
float sung_at(vec2 luv) {
    if (u_lyric_timing < 1.5) return 1.0;
    vec2 uv = lyric_uv(luv, 0);
    vec4 first = stvis_lyric_word(0, 0).rect;
    vec4 second = stvis_lyric_word(0, 1).rect;
    bool rtl = second.z > 0.0 && second.y == first.y && second.x < first.x;
    float sung = 1.0;
    for (int i = 0; i < int(u_lyric_words); i++) {
        vec4 r = stvis_lyric_word(0, i).rect;
        if (uv.x < r.x || uv.x > r.x + r.z || uv.y < r.y || uv.y > r.y + r.w) continue;
        float x = (uv.x - r.x) / r.z;
        float done = float(i) < u_lyric_word ? 1.0 : float(i) > u_lyric_word ? 0.0 : u_lyric_word_progress;
        sung = clamp((done * 1.15 - (rtl ? 1.0 - x : x)) / 0.15, 0.0, 1.0);
    }
    return sung;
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
        // along the foreground slope, which rises to the right
        float sy = uv.y - 0.28 * uv.x * sa;
        vec2 q = vec2(uv.x * sa * 2.2 - flow * 1.1, sy * 160.0);
        q.y += 6.0 * vnoise(vec2(uv.x * sa * 2.5 - flow * 0.3, sy * 9.0));
        float s = vnoise(q) * vnoise(vec2(q.x * 3.7 - flow * 1.6, q.y * 0.45 + 3.1));
        float streak = smoothstep(0.3, 0.62, s);
        float amt = ground * (0.02 + 0.7 * gust) * min(wind, 1.5);
        // blown sand catches the low sun: thin pale wisps over the ground
        col = mix(col, col * 1.35 + vec3(0.035, 0.022, 0.01), streak * amt * sandness * smoothstep(0.02, 0.12, lum));

        // airborne grains skimming the slope: short sand-coloured streaks, more and faster with the bass
        float g = max(2.0, res.x / 360.0);
        vec2 gp = (px + vec2(-flow * res.x * 0.5, -0.28 * px.x)) / vec2(g * 7.0, g);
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
    luv = 0.5 + (luv - 0.5) / (1.0 + 0.04 * glow_amt * voice);   // the letters breathe with the voice
    vec2 tex_px = box.zw / vec2(512.0, 128.0);                 // screen pixels per lyric texel
    vec4 hl = halo_at(luv);
    vec2 bo = vec2(10.0, 6.0) / vec2(128.0, 32.0);
    vec4 wide_h = (halo_at(luv + bo) + halo_at(luv - bo) + halo_at(luv + vec2(bo.x, -bo.y)) + halo_at(luv - vec2(bo.x, -bo.y))) * 0.25;
    float pulse = glow_amt * voice;

    // A soft dusk band under the text, so the light sand never washes the letters out: an ellipse around the box,
    // there while any line is shown, then the shade hugging the letters and their cast shadow.
    vec2 bd = (luv - vec2(0.5, 0.52)) / vec2(0.72, 0.85);
    float band = (1.0 - smoothstep(0.3, 1.0, length(bd))) * stvis_fetch(u_pass_2, ivec2(1, 0)).r;
    col *= 1.0 - 0.36 * band;
    float shade = clamp(hl.r * 1.6 + hl.g * 0.9, 0.0, 1.0) * smoothstep(0.0, 0.2, age);
    float shade_old = clamp(hl.b * 1.4, 0.0, 1.0) * (1.0 - smoothstep(0.0, 0.3, age));
    col *= 1.0 - 0.65 * max(shade, shade_old);
    col *= 1.0 - 0.22 * clamp(max(wide_h.r * 2.5 * smoothstep(0.0, 0.2, age), wide_h.b * 2.5 * (1.0 - smoothstep(0.0, 0.35, age))), 0.0, 1.0);
    vec4 hs = halo_at(luv - vec2(1.4, -2.2) / vec2(512.0, 128.0));   // the low sun casts down-right
    float shadow = max(hs.r * smoothstep(0.05, 0.3, age), hs.b * (1.0 - smoothstep(0.0, 0.2, age)));
    col *= 1.0 - 0.5 * clamp(shadow * 1.6, 0.0, 1.0);
    col += vec3(1.0, 0.5, 0.2) * (hl.r * 0.7 + wide_h.r * 0.5) * pulse * 0.6;   // a warm glow swells with the voice band

    // the grain work runs only near text (halo.a), or anywhere around the box while a line leaves or arrives
    bool moving = age < BLOW_SEC + 0.3;
    if (luv.x > -0.05 && luv.x < 1.6 && luv.y > -0.3 && luv.y < 2.2 && (moving || hl.a > 0.004)) {
        float g = max(2.0, 1.15 * tex_px.x);                    // a grain: about one lyric texel
        vec2 gp = px / g;
        vec2 gc = floor(gp);
        vec2 gf = fract(gp);
        vec3 h = hash32(gc);
        vec2 cl = ((gc + 0.5) * g - box.xy) / box.zw;           // the grain's centre in box uv
        vec2 jitter = (h.xy - 0.5) * 0.5 / vec2(512.0, 128.0);  // grainy letter edges


        // The line that left: grains lift off upwind-first and blow right and up, thinning out.
        float old_a = 0.0;
        float old_next = 0.0;
        float old_warm = 0.0;
        if (age < BLOW_SEC + 0.1) {
            float delay = 0.03 * h.z + 0.12 * clamp(cl.x, 0.0, 1.0);       // letter by letter, upwind end first
            float t = clamp((age - delay) / (BLOW_SEC - 0.15), 0.0, 1.0);
            float e = t * (0.5 + 0.5 * t);
            // grains fan out up and downwind along a rising curl, clearing the text area
            vec2 w = vec2(0.12 + 0.05 * h.x + 0.3 * h.y * e, 0.5 + 0.1 * h.y + 0.9 * h.x * e) * e;
            w.x += 0.04 * sin(9.0 * e + 6.28 * h.z) * e;
            vec4 o = prep_at(cl - w + jitter);
            float alive = 1.0 - smoothstep(0.2, 0.9, t);
            float shape = mix(1.0, grain_dot(gf, 0.8), smoothstep(0.0, 0.08, t));
            float keep = step(hash12(gc + 5.0), 1.0 - smoothstep(0.0, 0.1, t) * (0.45 + 0.5 * t));   // thins as it goes
            old_a = smoothstep(0.3, 0.6, o.b) * alive * shape * keep * (1.0 - 0.55 * smoothstep(0.0, 0.1, age));
            old_warm = smoothstep(0.0, 0.2, t);
            old_next = o.a * (1.0 - smoothstep(0.0, 0.2, age));
        }

        // The sung line: grains gather from upwind, the last ones landing at FORM_SEC.
        float delay = 0.04 * h.z + 0.1 * clamp(cl.x, 0.0, 1.0);
        float t = clamp((age - delay) / (FORM_SEC - 0.14), 0.0, 1.0);
        float e = 1.0 - (1.0 - t) * (1.0 - t) * (1.0 - t);
        vec2 from = vec2(-0.05 - 0.07 * h.y, -0.09 - 0.12 * h.x * h.x);   // lifted off the ground, a little upwind
        float cur_a;
        float cur_warm = 0.0;
        float next_a;
        float relief = 0.0;
        if (t < 1.0) {
            vec4 c = prep_at(cl - from * (1.0 - e) + jitter);
            float shape = mix(grain_dot(gf, 0.95), 1.0, smoothstep(0.75, 1.0, e));
            float keep = step(hash12(gc + 23.0), 0.45 + 0.55 * e);          // a stream thickening as it lands
            cur_a = smoothstep(0.3, 0.6, c.r) * shape * smoothstep(0.0, 0.1, t) * keep;
            cur_warm = 1.0 - smoothstep(0.6, 1.0, e);
            next_a = prep_at(luv).g * smoothstep(0.1, 0.35, age);
        } else {
            vec4 c = prep_at(luv + jitter);
            cur_a = smoothstep(0.34, 0.62, c.r);
            next_a = c.g;
            // heaped sand: lit on the sun side (upper left), shaded on the far side
            vec2 l = vec2(-0.7, 0.7) / vec2(512.0, 128.0);
            if (u_quality < 0.5) relief = prep_at(luv - l).r - prep_at(luv + l).r;
        }

        // Dust off the letters: with the highs, fine grains lift off the letter tops and curl away downwind.
        float drift = 0.0;
        if (wind > 0.0 && u_quality < 1.5) {
            float ph = fract(u_time * (0.6 + 0.5 * h.y) + h.x);
            vec2 dw = vec2(0.04 + 0.14 * h.z, 0.08 + 0.22 * h.y) * ph;
            dw.x += 0.04 * ph * ph * sin(6.0 * h.x + 3.0 * ph);
            // only from a letter's top edge: sand there, none just above
            float d = prep_at(cl - dw).r * (1.0 - prep_at(cl - dw + vec2(0.0, 3.0 / 128.0)).r);
            float take = step(h.z, 0.004 + 0.1 * highs) * min(wind, 1.5);
            float fade = (1.0 - ph) * (1.0 - ph);
            drift = smoothstep(0.3, 0.6, d) * take * fade * grain_dot(gf, 0.8) * smoothstep(FORM_SEC, FORM_SEC + 0.3, age);
        }

        // Sunlit sand letters: warm white, a fine grain in them, a warm glow with the voice.
        float tex = (0.8 + 0.32 * h.x) * (1.0 + 0.35 * relief);
        // glints on the sunlit letter edges, more and brighter with the highs
        float glint = step(0.97 - 0.12 * highs, h.z) * max(relief, 0.0) * (0.6 + 0.4 * sin(u_time * 5.0 + h.x * 40.0)) * (0.5 + 2.0 * highs);
        vec3 sand_hi = vec3(0.98, 0.76, 0.42) * tex;   // sunlit gold sand (#F3D9A4)
        vec3 sand_lo = vec3(0.78, 0.48, 0.26) * tex;
        col = mix(col, sand_hi * 0.95, next_a * 0.9);
        col = mix(col, mix(sand_hi * 1.05, sand_lo, old_warm), old_a);
        // a word to come lies in the dusk, the sung ones stand in the sun; brighter, warmer with the voice
        float sun = cur_a > 0.0 ? sung_at(luv) : 1.0;
        vec3 lit = mix(sand_lo * 0.62, sand_hi * (1.06 + 0.3 * pulse) + vec3(0.25, 0.08, 0.0) * pulse, sun);
        col = mix(col, mix(lit + vec3(1.0, 0.9, 0.7) * glint, sand_lo, cur_warm), cur_a);
        col = mix(col, vec3(1.0, 0.86, 0.6), drift * 0.8);
    }

    // 5) Tone: filmic shoulder, gamma, dither.
    col = col / (1.0 + 0.15 * col);
    col = pow(max(col, vec3(0.0)), vec3(1.0 / 2.2));
    col += (hash12(px + fract(u_time) * 61.0) - 0.5) / 255.0;
    frag_color = vec4(clamp(col, 0.0, 1.0), 1.0);
}
