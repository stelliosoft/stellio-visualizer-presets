#include "shaders/common.glsl"
layout(location=0) in vec2 a_quad_pos;
layout(location=1) in vec4 a_inst_0;   // pos.xy (cu), vel.xy
layout(location=2) in vec4 a_inst_1;   // life left, life, seed

out vec2 v_q;
out vec4 v_color;

void main() {
    v_q = a_quad_pos;
    v_color = vec4(0.0);
    gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
    if (a_inst_1.x <= 0.0) return;
    vec4 box = coverBox(u_resolution);
    vec4 d0 = stvis_fetch(u_vpass_0, ivec2(0, 0));
    vec2 p = box.xy + a_inst_0.xy * box.z;
    float k = a_inst_1.x / max(a_inst_1.y, 0.01);
    float fade = sin(3.14159 * k);
    float r = max(u_dpi, 1.0) * (0.8 + 1.6 * a_inst_1.z);
    gl_Position = vec4((p + a_quad_pos * r) / u_resolution * 2.0 - 1.0, 0.0, 1.0);
    float a = fade * (0.10 + 0.25 * d0.z) * (0.6 + 0.8 * fract(a_inst_1.z * 37.0));
    // over the assembled cover the powder is faint: the cover stays readable
    vec2 b = (p - box.xy) / box.zw;
    vec4 big = stvis_fetch(u_vpass_0, ivec2(2, 0));
    if (all(greaterThan(b, vec2(0.0))) && all(lessThan(b, vec2(1.0))) && big.x > 6.0) a *= 0.55;
    // paused: no dust in the air
    a *= stvis_fetch(u_vpass_0, ivec2(4, 0)).w;
    v_color = vec4(mix(vec3(1.0, 0.86, 0.64), (u_palette_accent.rgb * min(2.1, 0.88 / max(max(max(u_palette_accent.r, u_palette_accent.g), u_palette_accent.b), 1e-3)) + 0.12), 0.7) * a, 0.0);
}
