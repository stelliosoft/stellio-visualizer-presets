// The cover behind a frosted pane with the words on it: packed snow until they are sung, then
// clear ice (its crystals: `ice`). A pause melts the frost off the cover. COVER 0: all of it is frozen; a phone pays for code it skips too
#include "shaders/common.glsl"
#include "shaders/thaw.glsl"
in vec2 v_uv;
in vec2 v_cq;
flat in vec4 v_now;
flat in mediump vec3 v_ice;
flat in vec2 v_from;
out mediump vec4 frag_color;

// a square of `covers`: 0 now, 1 before, 2 now, dark and blurred, as the screen shows it
mediump vec4 square(vec2 q, float i) { return stvis_sample_target(u_pass_0, vec2((clamp(q.x, 0.004, 0.996) + i) / 3.0, clamp(q.y, 0.006, 0.994))); }
mediump float shape(vec2 q) { return square(q, 0.0).a * inside(q); }

void main() {
    vec2 uv = v_uv, cq = v_cq, q = uv * vec2(aspect(), 1.0);
    mediump vec4 ink = stvis_sample_target(u_pass_1, uv), air = stvis_sample_target(u_pass_2, uv);
    mediump float w = fwidth(ink.r) * 0.7 + 0.02, words = v_now.y, beat = v_now.z, there = 0.0;
    mediump vec3 c = air.rgb, behind = vec3(0.02, 0.035, 0.06);
    mediump vec4 far = u_has_cover > 0.5 ? square(cq, 2.0) : vec4(0.0);
    mediump float solid = far.a * inside(cq), letter = smoothstep(0.5 - w, 0.5 + w, ink.r) * words;
    float swap = min(u_event_times.y / 1.35, 1.0);
    mediump float loose = clamp((swap - 0.46) / 0.54, 0.0, 1.0);
    // the crystals, read only where some can show: on the letters, on a cover that melts or changes
    mediump vec3 fern = vec3(0.5, 0.0, 0.5);
    if (letter > 0.0 || COVER > 0 && (v_now.x < 0.997 || swap < 1.0)) fern = stvis_sample_image(u_asset_1, q * 2.1 + u_track_seed * 3.0 + vec2(0.0, COVER > 0 ? loose * loose * 0.7 : 0.0)).rgb;

    // the pane
    if (u_has_cover > 0.5) {
        mediump vec3 face = far.rgb;
        behind += face * face * 1.5;
#if COVER
        there = inside(cq);
#else
        there = inside(cq);
        if (there > 0.0 && far.a < 0.97) there = square(cq, 0.0).a;
#endif
        face += (fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715)))) - 0.5) * 0.008; // against banding
        face += (1.0 - face) * air.rgb * 0.85;
#if COVER
        float cov = v_now.x;
        mediump vec3 rg = vec3(0.5);
        if (cov < 0.997) rg = stvis_sample_image(u_asset_0, cq * 0.9 + u_track_seed * 7.0).rgb;
        mediump float open = cov < 0.997 ? thaw(cq, rg.r * 0.55 + fern.r * 0.45, cov, v_from) : 1.0, fr = smoothstep(0.0, 0.03, open);
        mediump vec4 whole = stvis_sample_image(u_cover_tex, clamp(cq, 0.0, 1.0));
        mediump vec3 art = whole.rgb;
        there *= whole.a;
        if (swap < 1.0) { // the old cover freezes over, cracks, and its shards drop off the new one
            mediump vec4 was = square(cq, 1.0);
            mediump vec2 rim = min(cq, 1.0 - cq);
            mediump float grown = smoothstep(0.0, 0.16, swap * 3.4 - 0.15 - (1.0 - fern.r) * 0.75 - min(rim.x, rim.y) * 1.3), gone = 1.0 - smoothstep(0.0, 0.12, fern.b - loose * 1.15 + 0.12);
            mediump float crack = (1.0 - smoothstep(0.02, 0.22, fern.b)) * smoothstep(0.36, 0.46, swap) * (1.0 - smoothstep(0.1, 0.7, loose));
            mediump vec3 shard = mix(was.rgb / max(was.a, 0.004), vec3(0.05, 0.20, 0.44) + vec3(0.70, 0.92, 1.0) * fern.g + vec3(0.16, 0.24, 0.32) * fern.b, 0.80 * grown);
            shard = shard + (1.0 - shard) * vec3(0.80, 0.95, 1.0) * max(crack, 0.45 * (1.0 - smoothstep(0.05, 0.16, abs(fern.b - loose * 1.15 + 0.06))) * smoothstep(0.0, 0.1, loose));
            gone *= step(0.001, loose);
            art = mix(shard, art, gone);
            there = mix(was.a * inside(cq), there, gone);
        }
        // wet at the edge of the thaw, a last thread of crystals along it
        art *= mix(0.55 + 0.45 * smoothstep(0.0, 0.16, open), 1.0, smoothstep(0.9, 1.0, cov));
        face = mix(face, art, fr) + vec3(0.45, 0.80, 1.0) * (1.0 - smoothstep(0.0, 0.06, abs(open))) * (0.3 + 1.2 * fern.g) * step(cov, 0.997);
        face *= 1.0 - 0.82 * words * smoothstep(0.02, 0.45, air.a) * fr;
#endif
        // the frozen pane has no edge of its own: it is lost in the night
#if COVER
        c = mix(c, face, there * mix(smoothstep(0.55, 1.0, solid) * 0.8, 1.0, max(fr, step(swap, 0.999))));
#else
        c = mix(c, face, there * smoothstep(0.55, 1.0, solid) * 0.8);
#endif
        // snow has settled on its upper edge
        if (cq.y > 0.45 && cq.x > 0.0 && cq.x < 1.0 && far.a > 0.02 && (far.a < 0.97 || cq.y > 0.86)) {
            mediump float x2 = 2.0 * cq.x - 1.0;
            mediump vec3 n = stvis_sample_image(u_asset_0, vec2(cq.x * 0.42 + u_track_seed * 5.0, 0.37)).rgb;
            mediump float thick = 0.12 * smoothstep(0.5, 14.0, u_event_times.y) * (1.0 - x2 * x2 * x2 * x2) * (0.45 + 0.9 * n.r);
            mediump float over = 1.0 - shape(cq + vec2(0.0, thick * (0.16 + 0.62 * smoothstep(0.30, 0.80, n.g)))), on = shape(cq - vec2(0.0, thick * 0.42));
            // white on top; it sags over the edge, lower here than there, and thins out into blue icicles
            mediump float sag = 0.14 + 0.09 * sin(cq.x * 15.0 + u_track_seed * 40.0) + 0.05 * sin(cq.x * 37.0), hang = 0.0;
            mediump float grain = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
            for (int i = 0; i < 5; i++) hang += 0.2 * shape(cq + vec2(0.0, thick * (sag + 0.065 * (float(i) + grain))));
            mediump float lay = 1.0 - 0.95 * hang;
            c = mix(c, mix(vec3(0.26, 0.44, 0.70), vec3(0.90, 0.97, 1.0), lay) * mix(1.0, 0.92, words), smoothstep(0.3, 0.7, over * on) * (1.0 - 0.7 * hang) * smoothstep(0.004, 0.02, thick));
        }
    }

    if (letter > 0.0) {
        float a = ink.g;
        vec2 e = vec2(0.0035) / vec2(aspect(), 1.0);
        mediump vec2 up = vec2(stvis_sample_target(u_pass_2, uv + vec2(e.x, 0.0)).a - air.a, stvis_sample_target(u_pass_2, uv + vec2(0.0, e.y)).a - air.a);
        mediump float lit = clamp(0.62 + dot(up, vec2(1.5, -2.6)), 0.0, 1.4), rim = 1.0 - smoothstep(0.55, 1.0, air.a), lum = min(ink.b, 1.0);
        bool title = a > 40.0;
        mediump vec3 ch = vec3(0.40, 0.50, 0.62) * mix(lum, lum * lum, 0.25) * (0.50 + 0.65 * fern.b) * (0.35 + 0.9 * lit); // packed snow
#if COVER
        ch += vec3(0.30, 0.34, 0.40) * lum * smoothstep(0.0, 0.3, v_now.x); // whiter over a cover that lies free
#endif
        if (a > 65.0) ch = vec3(0.26, 0.30, 0.36) * lum;
        else {
            mediump float cold = title ? 1.0 : smoothstep(-0.95, -0.15, a), old = title ? 1.0 : smoothstep(0.0, 0.9, a);
            mediump vec3 now = (v_ice * 0.35 + 0.65) * (1.55 + 0.5 * fern.g); // being sung: the one clean light
            // sung: clear ice, what is behind it shows, white veins in it, its edges catch the light
            mediump float live = title ? 0.8 : 0.55 + 0.9 * exp(-a / 1.3) + 0.85 * beat;
            mediump vec3 ice_ = behind * 0.9 + (v_ice * 0.6 + 0.4) * (0.52 + 0.30 * lit * lit + 0.45 * fern.g + 0.60 * rim) * live + vec3(0.30) * smoothstep(0.75, 1.2, lit) * live;
            ice_ += vec3(1.3) * smoothstep(0.93, 1.0, sin(6.2832 * (fern.b + 0.45 * mod(u_time, 1000.0)))) * step(0.72, fract(fern.b * 7.3)) * v_now.w * v_now.w; // facets that catch it, each once in 2 s
            ch = mix(ch, mix(now, ice_ * (title ? lum : 1.0), old), cold);
        }
        c = mix(c, shown(ch), letter);
    }
    frag_color = vec4(c, 1.0);
}
