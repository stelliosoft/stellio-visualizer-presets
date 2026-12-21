// The sky, only where no water is; alpha is the distance
#include "shaders/quad_in.glsl"
vec4 noise_at(vec2 u) { return stvis_sample_target(u_pass_0, (1.0 + fract(u) * 256.0) / 258.0); }
#include "shaders/air.glsl"
void main() {
    mat3 m = unpack();
    frag_color = vec4(sky(normalize(m * vec3((v_uv * 2.0 - 1.0) * cam_tan(), 1.0)), 1.0), 6000.0);
}
