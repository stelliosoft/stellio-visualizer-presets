// The sand's profile: per texel i, sand_height and its slope at r = i * RING_DR, so the scene reads two texels a
// pixel instead of evaluating the strikes five times (on the S22 at Minimal, 16 ms a frame instead of 42).
in vec2 v_uv;
out vec4 frag_color;
#include "shaders/common.glsl"

void main() {
    vec4 s0 = stvis_fetch(u_pass_0, ivec2(0, 0));
    vec4 s1 = stvis_fetch(u_pass_0, ivec2(1, 0));
    vec4 s2 = stvis_fetch(u_pass_0, ivec2(2, 0));
    float mids = stvis_fetch(u_pass_0, ivec2(5, 0)).y;
    float t = u_time;
    float r = floor(gl_FragCoord.x) * RING_DR;
    float h = sand_height(r, s0, s1, s2, mids, t);
    float dh = (sand_height(r + RING_E, s0, s1, s2, mids, t) - sand_height(max(r - RING_E, 0.0), s0, s1, s2, mids, t))
             / (2.0 * RING_E);
    frag_color = vec4(h, dh, 0.0, 1.0);
}
