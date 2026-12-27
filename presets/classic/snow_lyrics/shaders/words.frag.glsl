// The letters and the snow on them, over the flakes that fall behind
#include "shaders/common.glsl"
in vec2 v_uv;
flat in vec4 v_now;
out mediump vec4 frag_color;

void main() {
    vec4 ink = stvis_sample_target(u_pass_1, v_uv), gone = stvis_sample_target(u_pass_3, v_uv);
    vec2 o = vec2(0.0028 / aspect(), 0.0028);
    vec2 h = 0.6 / vec2(stvis_target_size(u_pass_2)), slant = vec2(h.x, -h.y);
    mediump float cap = 0.25 * (stvis_sample_target(u_pass_2, v_uv + h).r + stvis_sample_target(u_pass_2, v_uv - h).r + stvis_sample_target(u_pass_2, v_uv + slant).r + stvis_sample_target(u_pass_2, v_uv - slant).r), w = fwidth(ink.r) * 0.7 + 0.02;
    mediump float letter = smoothstep(0.5 - w, 0.5 + w, ink.r), k = 1.0 / max(ink.r, 0.01), light = ink.b * k;
    mediump float a = letter * ink.g * k;
    // to come: dim blue; being sung: white; sung: pale ice
    mediump vec3 c = mix(vec3(0.42, 0.53, 0.70), vec3(0.60, 0.76, 0.95), min(light, 1.0));
    c = mix(c, vec3(0.97, 0.99, 1.0), clamp(light - 1.0, 0.0, 1.0));
    a = max(a, gone.b * 0.9);
    if (ink.r < 0.02) c = vec3(0.60, 0.76, 0.95);
    mediump vec4 r = vec4(c * a, a);
    if (gone.r > 0.0) { // the lumps go to grains as they fall, thinner than the words
        mediump float grains = smoothstep(0.35, 0.65, stvis_sample_image(u_asset_0, (v_uv + vec2(0.0, 0.10 * gone.g)) * vec2(aspect(), 1.0) * 11.0).g), apart = smoothstep(0.03, 0.25, gone.g);
        mediump float dust = smoothstep(0.0, 0.9, gone.r) * mix(0.95, 0.75 * grains, apart);
        r = mix(r, vec4(vec3(0.80, 0.89, 1.0), 1.0), dust * (1.0 - 0.6 * a));
    }
    if (cap > 0.0 || a > 0.0) {
        mediump float up = 0.30 * stvis_sample_target(u_pass_2, v_uv + o * vec2(-0.5, 0.7)).r + 0.28 * stvis_sample_target(u_pass_2, v_uv + o * vec2(0.4, 1.3)).r + 0.24 * stvis_sample_target(u_pass_2, v_uv + o * vec2(-0.3, 1.9)).r + 0.18 * stvis_sample_target(u_pass_2, v_uv + o * vec2(0.2, 2.6)).r, low = stvis_sample_target(u_pass_2, v_uv - o * vec2(-0.6, 1.0)).r;
        r.rgb *= 1.0 - vec3(0.34, 0.26, 0.16) * up * (1.0 - cap); // its shadow on the letter
        mediump float lit = clamp(0.88 + 0.24 * (low - up), 0.0, 1.0);
        mediump float grain = stvis_sample_image(u_asset_0, v_uv * vec2(aspect(), 1.0) * 14.0).b;
        mediump vec3 snow = mix(vec3(0.60, 0.74, 0.95), vec3(0.985, 0.995, 1.0), clamp(lit + 0.16 * (grain - 0.5), 0.0, 1.0));
        r = mix(r, vec4(snow, 1.0), smoothstep(0.25, 0.75, cap));
    }
    frag_color = r;
}
