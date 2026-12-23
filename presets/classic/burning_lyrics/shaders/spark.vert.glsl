layout(location=0) in vec2 a_quad_pos;
layout(location=1) in vec4 a_inst_0;
layout(location=2) in vec4 a_inst_1;
#include "shaders/common.glsl"
out vec2 v_q;
flat out mediump vec3 v_c;
void main() {
    float A = aspect(), size = a_inst_0.w, on = a_inst_0.z > 0.0 ? 1.0 : 0.0;
    vec2 v = a_inst_1.xy, d = normalize(v + vec2(0.0, 1.0e-4));
    float len = size * (1.0 + min(length(v) * 4.0, 3.5));
    vec2 o = d * a_quad_pos.y * len * 2.0 + vec2(d.y, -d.x) * a_quad_pos.x * size * 2.0;
    v_q = a_quad_pos;
    float life = a_inst_0.z, flick = 0.65 + 0.35 * sin(u_time * 23.0 + float(gl_InstanceIndex) * 2.1);
    v_c = shown(fire((0.45 + 0.75 * life) * flick, u_palette_accent.rgb, burns(a_inst_1.z)) * smoothstep(0.0, 0.25, life) * (2.0 / 1.5));
    gl_Position = on > 0.5 ? vec4((a_inst_0.xy + o / vec2(A, 1.0)) * 2.0 - 1.0, 0.0, 1.0) : vec4(2.0, 2.0, 0.0, 1.0);
}
