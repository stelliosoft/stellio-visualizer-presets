// The cover behind a frosted pane with the words on it: packed snow until they are sung, then clear ice with crystals growing
// out of it. A pause melts the frost off the cover. COVER 0: all of it is frozen; a phone pays for code it skips too
#include "shaders/common.glsl"
#include "shaders/thaw.glsl"
in vec2 v_uv;
in vec2 v_cq;
flat in vec4 v_now;
flat in mediump vec3 v_ice;
flat in vec4 v_from;
out mediump vec4 frag_color;

// a square of `covers`: 0 now, 1 before, 2 now, dark and blurred, as the screen shows it
mediump vec4 square(vec2 q, float i) { return stvis_sample_target(u_pass_0, vec2((clamp(q.x, 0.004, 0.996) + i) / 3.0, clamp(q.y, 0.006, 0.994))); }
mediump float shape(vec2 q) { return square(q, 0.0).a * inside(q); }

void main() {
    vec2 uv = v_uv, cq = v_cq, q = uv * vec2(aspect(), 1.0);
    mediump vec4 ink = stvis_sample_target(u_pass_1, uv), air = stvis_sample_target(u_pass_2, uv), pow_ = stvis_sample_target(u_pass_3, uv);
    mediump float w = fwidth(ink.r) * 0.7 + 0.02, words = v_now.y, beat = v_now.z, there = 0.0;
    mediump vec3 c = air.rgb, behind = vec3(0.02, 0.035, 0.06);
    mediump vec4 far = u_has_cover > 0.5 ? square(cq, 2.0) : vec4(0.0);
    mediump float solid = far.a * inside(cq), letter = smoothstep(0.5 - w, 0.5 + w, ink.r) * words, frost = pow_.g * words;
    // the crystals, read only where some can show: at the rims, on the letters and round them
    mediump vec3 fern = vec3(0.5, 0.0, 0.5);
    if (solid > 0.02 && solid < 0.97 || letter > 0.0 || frost > 0.03 || COVER > 0 && v_now.x < 0.997) fern = stvis_sample_image(u_asset_1, q * 2.1 + u_track_seed * 3.0).rgb;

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
        mediump float rim = 1.0 - smoothstep(0.45, 0.97, solid), grown = smoothstep(0.0, 0.30, rim * 1.05 + fern.r * 0.75 - 0.72);
        face += (fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715)))) - 0.5) * 0.008; // against banding
        face += (1.0 - face) * ((face + vec3(0.33, 0.38, 0.44)) * (grown * (0.22 + 0.75 * fern.g) * (0.35 + 0.8 * rim)) + vec3(0.30, 0.34, 0.39) * min(pow_.r, 1.0));
#if COVER
        float cov = v_now.x, swap = min(u_event_times.y, 1.0);
        mediump vec3 rg = vec3(0.5);
        if (cov < 0.997 || swap < 0.999) rg = stvis_sample_image(u_asset_0, cq * 0.9 + u_track_seed * 7.0).rgb;
        mediump float open = cov < 0.997 ? thaw(cq, rg.r * 0.55 + fern.r * 0.45, cov, v_from.xy) : 1.0, fr = smoothstep(0.0, 0.03, open), s = swap < 0.999 ? new_cover(cq, rg.g, swap, v_from.zw) : 1.0;
        mediump vec4 whole = stvis_sample_image(u_cover_tex, clamp(cq, 0.0, 1.0));
        mediump vec3 art = whole.rgb;
        there *= whole.a;
        if (s < 1.0) { // out of the storm: white where the old one goes and the new one is not clear yet
            mediump vec4 was = square(cq, 1.0);
            mediump float now = smoothstep(-0.03, 0.03, s);
            art = mix(was.rgb / max(was.a, 0.004), art, now);
            there = mix(was.a * inside(cq), there, now);
            art = mix(art, vec3(0.80, 0.87, 0.95) * (0.75 + 0.3 * rg.b), 0.92 * (1.0 - smoothstep(0.02, 0.22, abs(s))));
        }
        // wet at the edge of the thaw, a last thread of crystals along it
        art *= mix(0.55 + 0.45 * smoothstep(0.0, 0.16, open), 1.0, smoothstep(0.9, 1.0, cov));
        face = mix(face, art, fr) + vec3(0.42, 0.50, 0.58) * (1.0 - smoothstep(0.0, 0.045, abs(open))) * (0.25 + fern.g) * step(cov, 0.997);
        face *= 1.0 - 0.82 * words * smoothstep(0.02, 0.45, air.a) * fr;
#endif
        c = mix(c, face, there);
        // snow has settled on its upper edge
        if (cq.y > 0.45 && cq.x > 0.0 && cq.x < 1.0 && far.a > 0.02 && far.a < 0.97) {
            mediump float x2 = 2.0 * cq.x - 1.0, thick = 0.085 * smoothstep(0.5, 14.0, u_event_times.y) * (1.0 - x2 * x2 * x2 * x2) * (0.25 + 1.1 * stvis_sample_image(u_asset_0, vec2(cq.x * 0.55 + u_track_seed * 5.0, 0.37)).r);
            mediump float over = 1.0 - shape(cq + vec2(0.0, thick * 0.55)), on = shape(cq - vec2(0.0, thick * 0.45));
            mediump float cap = over * on, lay = 0.62 + 0.38 * (1.0 - shape(cq + vec2(0.0, thick * 0.1))) - 0.14 * fern.b;
            c = mix(c, shown((vec3(0.46, 0.54, 0.66) + face * 0.10) * lay * lay * mix(1.0, 0.45, words)), smoothstep(0.15, 0.85, cap) * step(0.004, thick));
        }
    }

    // crystals out of the sung letters over whatever is round them
    if (frost > 0.03 && letter < 1.0) {
        mediump float grown = smoothstep(0.0, 0.22, frost + fern.r * 0.85 - 0.92) * (1.0 - letter);
        c = 1.0 - (1.0 - c) * (1.0 - shown(v_ice * grown * (0.015 + 0.55 * fern.g * fern.g + 0.12 * fern.g) * (0.25 + 0.9 * frost) * (0.9 + 1.5 * beat)));
    }
    if (letter > 0.0) {
        float a = ink.g;
        vec2 e = vec2(0.0035) / vec2(aspect(), 1.0);
        mediump vec2 up = vec2(stvis_sample_target(u_pass_2, uv + vec2(e.x, 0.0)).a - air.a, stvis_sample_target(u_pass_2, uv + vec2(0.0, e.y)).a - air.a);
        mediump float lit = clamp(0.62 + dot(up, vec2(1.5, -2.6)), 0.0, 1.4), rim = 1.0 - smoothstep(0.55, 1.0, air.a), lum = min(ink.b, 1.0);
        bool title = a > 40.0;
        mediump vec3 ch = vec3(0.34, 0.39, 0.46) * mix(lum, lum * lum, 0.45) * (0.50 + 0.65 * fern.b) * (0.35 + 0.9 * lit); // packed snow
#if COVER
        ch += vec3(0.30, 0.34, 0.40) * lum * smoothstep(0.0, 0.3, v_now.x); // whiter over a cover that lies free
#endif
        if (a > 65.0) ch = vec3(0.26, 0.30, 0.36) * lum;
        else {
            mediump float cold = title ? 1.0 : smoothstep(-0.95, -0.15, a), old = title ? 1.0 : smoothstep(0.0, 0.9, a);
            mediump vec3 now = (v_ice * 0.35 + 0.65) * (1.55 + 0.5 * fern.g); // being sung: the one clean light
            // sung: clear ice, what is behind it shows, white veins in it, its edges catch the light
            mediump float live = title ? 0.25 + frost * 0.9 : 0.55 + 0.9 * exp(-a / 1.3) + 0.85 * beat;
            mediump vec3 ice_ = behind * 0.9 + v_ice * (0.26 + 0.22 * lit * lit + 0.55 * fern.g + 0.50 * rim) * live + vec3(0.30) * smoothstep(0.75, 1.2, lit) * live;
            ice_ += vec3(1.3) * smoothstep(0.93, 1.0, sin(6.2832 * (fern.b + 0.45 * mod(u_time, 1000.0)))) * step(0.72, fract(fern.b * 7.3)) * v_now.w * v_now.w; // facets that catch it, each once in 2 s
            ch = mix(ch, mix(now, ice_ * (title ? lum : 1.0), old), cold);
        }
        c = mix(c, shown(ch), letter);
    }
    frag_color = vec4(c, 1.0);
}
