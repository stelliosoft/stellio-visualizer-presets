// The busy box for `words`, reading cover/word state from `covers` row 257 (u_vpass_0)
layout(location=0) in vec2 a_quad_pos;
#include "shaders/common.glsl"
out vec2 v_uv;
flat out vec4 v_cov;  // cov_alpha, dissolve, cov_snow, mode
flat out vec4 v_cov2; // word_vis, swap_t, prev_has_cover, prev_dissolve

void main() {
    vec4 r = busy_box();
    v_uv = mix(r.xy, r.zw, a_quad_pos * 0.5 + 0.5);
    v_cov = stvis_fetch(u_vpass_0, ivec2(0, 257));
    v_cov2 = stvis_fetch(u_vpass_0, ivec2(1, 257));
    gl_Position = gl_InstanceIndex == 0 ? vec4(v_uv * 2.0 - 1.0, 0.0, 1.0) : vec4(2.0, 2.0, 0.0, 1.0);
}
