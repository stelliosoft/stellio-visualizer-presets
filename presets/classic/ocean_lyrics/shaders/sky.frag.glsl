// The whole dome for reflections: the zenith in the middle, the horizon on the rim
#include "shaders/quad_in.glsl"
vec4 noise_at(vec2 u) { return stvis_sample_target(u_pass_0, (1.0 + fract(u) * 256.0) / 258.0); }
#include "shaders/air.glsl"
void main() {
    unpack();
    vec2 q = (v_uv - 0.5) / 0.48;
    float l = length(q), r = min(l, 1.0), y = 1.0 - r * r;
    frag_color = vec4(sky(vec3(q / max(l, 1e-4) * sqrt(max(1.0 - y * y, 0.0)), y).xzy, 0.0), 1.0);
}
