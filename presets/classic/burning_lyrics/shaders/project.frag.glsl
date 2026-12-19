// The last step, and the air with that pressure taken out (yz)
#include "shaders/press.glsl"
in vec2 v_uv;
out vec4 frag_color;
void main() {
    ivec2 p = ivec2(gl_FragCoord.xy), m = stvis_target_size(u_pass_1) - 1, x = ivec2(1, 0), y = ivec2(0, 1);
    vec2 g = 0.5 * vec2(prs(p + x, m) - prs(p - x, m), prs(p + y, m) - prs(p - y, m));
    frag_color = u_frame < 2.0 ? vec4(0.0) : vec4(relax(p, m), vel(p, m) - g, 1.0);
}
