#include "shaders/common.glsl"
in vec2 v_q;
flat in vec4 v_s;
out vec4 frag_color;
void main() {
    float d = dot(v_q, v_q), life = v_s.x;
    float flick = 0.65 + 0.35 * sin(u_time * 23.0 + v_s.z * 2.1);
    float a = (exp(-d * 9.0) + 0.16 * exp(-d * 2.5)) * smoothstep(1.0, 0.6, d);
    vec3 c = fire((0.45 + 0.75 * life) * flick, u_palette_accent.rgb, burns(v_s.y)) * smoothstep(0.0, 0.25, life);
    frag_color = vec4(pow(1.0 - exp(-c * 2.0), vec3(1.0 / 2.2)) * a, 0.0);
}
