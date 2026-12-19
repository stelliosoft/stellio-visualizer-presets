// One step towards the pressure that keeps the air from piling up
#include "shaders/press.glsl"
in vec2 v_uv;
out vec4 frag_color;
void main() {
    ivec2 p = ivec2(gl_FragCoord.xy), m = stvis_target_size(u_pass_1) - 1;
    frag_color = vec4(u_frame < 2.0 ? 0.0 : relax(p, m), 0.0, 0.0, 1.0);
}
