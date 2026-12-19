// The second blur direction, eased into from the last frame: a new track's cover melts in over the old one
#include "shaders/blur.glsl"
in vec2 v_uv;
out vec4 frag_color;

void main() {
    vec3 now = blur_line(v_uv, vec2(0.0, 1.0));
    vec4 old = stvis_sample_target(u_pass_1, v_uv);
    bool fresh = u_frame < 1.0 || !(old.a > 0.5) || !(old.r + old.g + old.b < 1e4);
    float k = fresh ? 1.0 : 1.0 - exp(-clamp(u_dt, 0.001, 0.1) / 0.4);
    if (fresh) old.rgb = now;
    frag_color = vec4(mix(old.rgb, now, k), 1.0);
}
