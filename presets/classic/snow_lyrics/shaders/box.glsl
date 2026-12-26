// The one part of the screen with words and cover in it; what is the same for all of it is worked out here
#include "shaders/common.glsl"
out vec2 v_uv;
out vec2 v_cq;
flat out vec4 v_now;   // how far the cover is free, the words over it, the beat, the highs' glitter
flat out vec3 v_ice;
flat out vec4 v_from;  // `reveal_way`

void main() {
    vec4 r = busy_box();
    v_uv = mix(r.xy, r.zw, a_quad_pos * 0.5 + 0.5);
    v_cq = cover_uv(v_uv);
    float cov = stvis_fetch(u_vpass_0, ivec2(0)).a + stvis_fetch(u_vpass_0, ivec2(1, 0)).a / 255.0, way = floor(stvis_fetch(u_vpass_0, ivec2(3, 0)).a * 5.0 + 0.5);
    v_now = vec4(cov, words_over(cov), u_beat_impulse * u_beat_impulse, u_treble * u_is_playing);
    v_ice = ice(u_palette_accent.rgb, floor(stvis_fetch(u_vpass_0, ivec2(2, 0)).a + 0.5));
    v_from = reveal_way(way);
    gl_Position = gl_InstanceIndex == 0 && (cov > 0.0) == (COVER > 0) ? vec4(v_uv * 2.0 - 1.0, 0.0, 1.0) : vec4(2.0, 2.0, 0.0, 1.0);
}
