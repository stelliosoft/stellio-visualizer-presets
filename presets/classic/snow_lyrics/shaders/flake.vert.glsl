layout(location=0) in vec2 a_quad_pos;
layout(location=1) in vec4 a_inst_0;
layout(location=2) in vec4 a_inst_1;
#include "shaders/common.glsl"
out vec2 v_q;
flat out mediump vec4 v_c; // w: how soft
void main() {
    float A = aspect(), size = a_inst_0.w, light = a_inst_0.z;
    vec2 v = a_inst_1.xy, d = length(v) > 1.0e-4 ? normalize(v) : vec2(0.0, 1.0);
    if (a_inst_1.w != 0.0) light *= a_inst_1.w < 0.0 ? 1.0 - smoothstep(0.7, 1.0, a_inst_1.z) : smoothstep(0.0, 0.35, a_inst_1.z);
    vec4 g = stvis_sample_target(u_vpass_0, a_inst_0.xy);
    if (a_inst_1.w == 0.0) light *= 1.0 - 0.85 * smoothstep(0.02, 0.25, g.a); // they keep off the words
    vec2 o = d * a_quad_pos.y * size * (1.6 + min(length(v) * 2.4, 1.6)) + vec2(d.y, -d.x) * a_quad_pos.x * size * 1.6;
    v_q = a_quad_pos;
    v_c = vec4(shown((vec3(0.40, 0.50, 0.64) * (0.9 + 0.8 * u_beat_impulse * u_beat_impulse) + g.rgb * 1.8) * light), smoothstep(0.003, 0.009, size));
    gl_Position = light > 0.004 ? vec4((a_inst_0.xy + o / vec2(A, 1.0)) * 2.0 - 1.0, 0.0, 1.0) : vec4(2.0, 2.0, 0.0, 1.0);
}
