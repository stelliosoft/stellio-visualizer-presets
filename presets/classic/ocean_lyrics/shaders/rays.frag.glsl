// Small, for the soft things: sunlight in shafts under the water, up to the cover (r), and where water runs off the lens (g, b)
#include "shaders/quad_in.glsl"
vec4 sea_at(vec2 px) { return stvis_sample_target(u_pass_0, px / SEA); }
vec4 noise_at(vec2 u) { return stvis_sample_target(u_pass_2, (1.0 + fract(u) * 256.0) / 258.0); }
#include "shaders/cover.glsl"
void main() {
    mat3 m = unpack();
    frag_color = vec4(0.0, 0.0, 0.0, 1.0);
    if (CAM.y < LEVEL + 1.2) {
        vec3 d = normalize(m * vec3((v_uv * 2.0 - 1.0) * cam_tan(), 1.0)), sun = normalize(vec3(SUN.x, 0.75, SUN.z));
        vec2 cq; float until; // the shafts end at the cover
        if (cover_hit(CAM, d, cq, until) < 0.5) until = 99.0;
        float jitter = fract(52.9829 * fract(dot(floor(v_uv * u_resolution.xy), vec2(0.06711, 0.00584))));
        for (int i = 0; i < 16; i++) {
            float at = (float(i) + jitter) * 1.1;
            vec3 p = CAM + d * at;
            if (p.y > LEVEL + 1.0 || at > until) break;
            vec2 q = p.xz - sun.xz / sun.y * p.y;
            float j = sea_at(sea_px(q, 0)).z * 0.5 + sea_at(sea_px4(q * 1.7, 1)).x * 1.6 + sea_at(sea_px(q * 0.8, 1)).z * 0.5;
            frag_color.r += smoothstep(0.98, 0.55, j) * exp(-at * 0.11);
        }
    }
    if (FILM > 0.01) {
        float aspect = u_screen_res.x / u_screen_res.y;
        vec2 u = vec2(v_uv.x * aspect * 0.9, v_uv.y * 0.28 + CLOCK * 0.10);
        float a = noise_at(u).r;
        frag_color.gb = vec2((a - noise_at(u + vec2(0.02, 0.0)).r) * 1.2, -0.03 * smoothstep(0.45, 0.7, a));
    }
}
