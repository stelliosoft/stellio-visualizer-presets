// The one part of the screen with words and cover in it; what is the same for all of it is worked out here
#include "shaders/common.glsl"
out vec2 v_uv;
out vec2 v_cq;
flat out vec4 v_now;    // how far the cover is free, the words over it, the colour (`burns`)
flat out vec4 v_hot;    // the word being sung; w: a light cover lies here: it needs no shade, the words are dark on it
flat out vec3 v_front;  // fire along the paper's edge, the new cover's, in and round the letters
flat out vec3 v_swap;
flat out vec3 v_ember;
flat out vec3 v_edge;
flat out vec3 v_rim;
flat out vec4 v_from;  // `reveal_way`

vec3 tiny(vec2 q) { return stvis_sample_target(u_vpass_0, vec2(q.x * 0.5, q.y)).rgb; }

void main() {
    vec4 r = busy_box();
    v_uv = mix(r.xy, r.zw, a_quad_pos * 0.5 + 0.5);
    v_cq = cover_uv(v_uv);
    float cov = stvis_fetch(u_vpass_0, ivec2(0)).a + stvis_fetch(u_vpass_0, ivec2(1, 0)).a / 255.0, kind = floor(stvis_fetch(u_vpass_0, ivec2(2, 0)).a * 2.0 + 0.5);
    vec2 k = burns(kind);
    vec3 acc = u_palette_accent.rgb, l = tiny(vec2(0.2, 0.3)) + tiny(vec2(0.8, 0.3)) + tiny(vec2(0.5)) + tiny(vec2(0.2, 0.7)) + tiny(vec2(0.8, 0.7));
    v_now = vec4(cov, words_over(cov), k);
    v_hot = vec4(mix(vec3(1.9, 1.65, 1.30), vec3(1.5) + 0.5 * acc, k.y), smoothstep(0.50, 0.62, dot(l, vec3(0.30, 0.59, 0.11)) / 5.0));
    v_front = fire(1.15, acc, k);
    v_swap = fire(1.1, acc, k);
    v_ember = stvis_param(0) > 1.5 && stvis_param(0) < 2.5 ? vec3(-1.0) : fire(0.30, acc, k); // below 0: letters of embers, the cover does not show in them
    v_edge = fire(1.2, acc, k);
    v_rim = fire(1.25, acc, k);
    v_from = reveal_way();
    gl_Position = gl_InstanceIndex == 0 && (cov > 0.0) == (COVER > 0) ? vec4(v_uv * 2.0 - 1.0, 0.0, 1.0) : vec4(2.0, 2.0, 0.0, 1.0);
}
