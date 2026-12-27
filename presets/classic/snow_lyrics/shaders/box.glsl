// The one part of the screen with words in it
layout(location=0) in vec2 a_quad_pos;
#include "shaders/common.glsl"
out vec2 v_uv;
flat out vec4 v_now;

void main() {
    vec4 r = busy_box(), s9 = stvis_fetch(u_vpass_0, ivec2(9, 0));
    v_uv = mix(r.xy, r.zw, a_quad_pos * 0.5 + 0.5);
    v_now = vec4(s9.x, s9.w, stvis_fetch(u_vpass_0, ivec2(2, 0)).x, stvis_fetch(u_vpass_0, ivec2(0)).x);
    gl_Position = gl_InstanceIndex == 0 ? vec4(v_uv * 2.0 - 1.0, 0.0, 1.0) : vec4(2.0, 2.0, 0.0, 1.0);
}
