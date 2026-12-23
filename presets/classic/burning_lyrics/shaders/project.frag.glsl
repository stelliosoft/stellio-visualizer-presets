// Two steps towards the pressure that keeps the air from piling up (x), and the air with that pressure taken out (yz)
#include "shaders/press.glsl"
in vec2 v_uv;
out vec4 frag_color;
void main() {
    if (u_frame < 2.0) { frag_color = vec4(0.0); return; }
    ivec2 p = ivec2(gl_FragCoord.xy), m = stvis_target_size(u_pass_1) - 1, x = ivec2(1, 0), y = ivec2(0, 1);
    float r = relax(p + x, m), l = relax(p - x, m), u = relax(p + y, m), d = relax(p - y, m);
    float div = 0.5 * (vel(p + x, m).x - vel(p - x, m).x + vel(p + y, m).y - vel(p - y, m).y);
    frag_color = vec4((r + l + u + d - div) * 0.25, vel(p, m) - 0.5 * vec2(r - l, u - d), 1.0);
}
