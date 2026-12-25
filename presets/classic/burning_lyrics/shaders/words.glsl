// The sheet of black paper where the cover is under it: sung words burn letter-shaped holes to it, a pause burns it away.
// COVER 0: playing, only the words are open. A phone pays for code it skips too (a quarter of the frame on an Adreno 618)
#include "shaders/common.glsl"
#include "shaders/reveal.glsl"
in vec2 v_uv;
in vec2 v_cq;
flat in mediump vec4 v_now;
flat in mediump vec4 v_hot;
flat in mediump vec3 v_front;
flat in mediump vec3 v_swap;
flat in mediump vec3 v_ember;
flat in mediump vec3 v_edge;
flat in mediump vec3 v_rim;
flat in vec4 v_from;
out mediump vec4 frag_color;

mediump vec3 art(vec2 q) { return stvis_sample_image(u_cover_tex, 1.0 - abs(1.0 - mod(q, 2.0))).rgb; } // mirrored past its rims

void main() {
    vec2 uv = v_uv, cq = v_cq;
    mediump vec4 paper = stvis_sample_target(u_pass_2, uv), fl = stvis_sample_target(u_pass_3, uv), ink = stvis_sample_target(u_pass_1, uv);
    #if COVER
    float cov = v_now.x; mediump float words = v_now.y;
#else
    const float cov = 0.0, words = 1.0;
#endif
    mediump float soft = paper.a, letter = 0.0;
    float swap = min(u_event_times.y, 1.0); mediump float beat = u_beat_impulse * u_beat_impulse;
    mediump vec3 ch = vec3(0.0), front = vec3(0.0);
    vec2 k = v_now.zw;
    mediump vec3 acc = u_palette_accent.rgb, c = paper.rgb * (1.0 - fl.a * (0.309 + 0.21 * fl.a)), flame = fl.rgb;

    mediump vec3 face = vec3(0.0); // the cover as it shows here
    mediump float free = 0.0;
#if COVER
    vec2 in_ = min(cq, 1.0 - cq);
    if (cov > 0.001 && min(in_.x, in_.y) > 0.0) {
        bool busy = cov < 0.997 || swap < 0.999;
        // paused it is the cover and nothing else; of two covers only the one that shows here is read
        mediump float shape = stvis_sample_image(u_cover_tex, cq).a; // a round cover has clear corners: paper there
        mediump vec3 rg = busy ? rag(cq) : vec3(0.0), pic = vec3(0.0);
        mediump float open = busy ? off_paper(cq, rg, cov, v_from.xy) : 1.0, fr = smoothstep(0.0, 0.006, open);
        if (fr > 0.0) {
            mediump float s = swap < 0.999 ? new_cover(cq, rg, swap, v_from.zw) : 1.0, now = smoothstep(0.0, 0.006, s);
            if (now > 0.0) pic = art(cq) * now;
            mediump vec4 was = now < 1.0 ? stvis_sample_target(u_pass_0, vec2(0.5 + 0.5 * clamp(cq.x, 0.003, 0.997), cq.y)) : vec4(0.0);
            shape = mix(was.a, shape, now);
            if (now < 1.0) pic += was.rgb / max(was.a, 0.004) * (1.0 - 0.9 * smoothstep(-0.10, -0.005, s)) * (1.0 - now); // browns and blackens before it goes
            front = v_swap * smoothstep(0.012, 0.0, abs(s)) * fr;
        }
        if (cov < 0.997) {
            pic *= mix(smoothstep(0.0, 0.10, open) * 0.85 + 0.15, 1.0, smoothstep(0.9, 1.0, cov));
            front += v_front * smoothstep(0.012, 0.0, abs(open));
        }
        free = fr * shape;
        front *= shape;
        face = pic;
    }
    mediump float light = v_hot.w * free;
#else
    const float light = 0.0;
#endif
    mediump float w = fwidth(ink.r) * 0.7 + 0.02;
    if (front.r + front.g + front.b > 0.0) flame = shown(light_of(flame) + front);
    if (words > 0.0 && (ink.r > 0.0 || (ink.g > 0.0 && soft > 0.02))) {
        letter = smoothstep(0.5 - w, 0.5 + w, ink.r) * words;
        mediump float a = ink.g;
        if (a > 0.0 && a < 65.0) c *= pow(1.0 - 0.7 * smoothstep(0.02, 0.5, soft) * (1.0 - letter) * clamp(a * 3.0, 0.0, 1.0), 1.0 / 2.2); // scorched round it
        bool title = a > 40.0;
#if COVER
        if (!title) face *= 1.0 - 0.75 * smoothstep(0.02, 0.45, ink.r) * words * (1.0 - light) * step(0.0001, free);
#endif
        if (letter > 0.0) {
            mediump vec3 lit = light_of(flame);
            mediump float lum = min(ink.b, 1.0), n = stvis_sample_image(u_asset_0, uv * vec2(aspect(), 1.0) * 3.1).r;
            mediump float sung = smoothstep(-0.95, -0.15, a), dim = 1.0 - 0.97 * letter; // the flames pass behind the words
            if (a > 65.0) ch = vec3(0.30, 0.28, 0.26) * lum + lit * 0.2;
            else {
                ch = vec3(0.34, 0.32, 0.30) * lum * lum * (0.62 + 0.6 * n) + lit * 0.2; // not sung yet: pale print
#if COVER
                // over the cover: brighter, or on a light cover printed dark, as ink would be
                ch = mix(ch * (1.0 + 0.8 * smoothstep(0.0, 0.5, cov)), vec3(0.016, 0.014, 0.016), light);
#endif
                ch = mix(ch, v_hot.rgb, sung); // being sung: the one clean light
            }
            if (a > 0.0 && a < 65.0) { // sung: eaten through to the cover, or to embers
                mediump float rim = letter * (1.0 - smoothstep(0.55, 1.0, soft));
                mediump float cut = title ? lum : smoothstep(0.0, 0.10, a - 0.06 - 0.45 * n); // unevenly
                mediump float edge = title ? 0.0 : smoothstep(0.0, 0.05, a) * (1.0 - smoothstep(0.05, 0.5, a - 0.45 * n));
                mediump float live = (title ? 0.55 : 0.35 + 0.65 * exp(-a / 1.5)) + 0.35 * beat;
                mediump vec3 behind;
                if (v_ember.x < 0.0) behind = vec3(1.00, 0.30, 0.055) * (0.30 + 0.75 * exp(-a / 1.2) + 0.25 * beat) * (0.45 + 1.1 * n);
                else behind = pow(art(cq), vec3(2.2)) * u_has_cover * 1.7 + 0.03 + v_ember * (0.25 + 0.9 * exp(-a / 0.8));
                mediump vec3 burnt = behind + fire(0.95 * live + 0.15, acc, k) * rim + v_rim * edge;
                burnt = mix(burnt, vec3(0.02, 0.014, 0.012) + fire(0.75 * live + 0.1, acc, k) * rim, light); // charred
                ch = mix(ch * 0.6 + v_edge * edge * (1.0 - 0.7 * light), burnt, cut);
                dim = 1.0 - letter * (0.60 + 0.3 * light);
            }
#if COVER
            if (!title && free > 0.0) { // on the cover a sung word is the strongest thing: solid white, or black on a light one
                ch = mix(ch, mix(vec3(4.0), vec3(0.004), light), sung * free);
                dim = mix(dim, 1.0 - letter, sung * free);
                letter *= 1.0 - 0.42 * (1.0 - sung) * free;
            }
#endif
            ch = shown(ch);
            flame = shown(lit * dim);
        }
    }
    c = mix(c, face * (1.0 - 0.50 * fl.a * (1.0 - light)), free);
    c = mix(c, ch, letter);
    frag_color = vec4(1.0 - (1.0 - c) * (1.0 - flame), 1.0);
}
