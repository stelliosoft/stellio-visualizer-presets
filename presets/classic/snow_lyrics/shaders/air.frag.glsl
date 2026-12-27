// The night, small: near black, a deep cold blue round the words (or paused cover), and their light in the falling snow
#include "shaders/common.glsl"
in vec2 v_uv;
out vec4 frag_color;
void main() {
    vec4 b = word_box(), cb = cover_box();
    vec2 d = (v_uv - b.xy - 0.5 * b.zw) * vec2(aspect(), 1.0);
    d.x /= max(aspect(), 1.0);
    float far = length(d * vec2(1.0, 0.85)), g = stvis_sample_target(u_pass_0, v_uv).r;
    float breath = 0.60 + 0.95 * stvis_fetch(u_pass_1, ivec2(0, 0)).x;
    float cov_a = stvis_fetch(u_pass_1, ivec2(3, 0)).x;
    // Gentle cold moonlight halo behind the paused cover (own cold blue only, no cover accent)
    vec2 dc = (v_uv - cb.xy - 0.5 * cb.zw) / max(cb.zw, vec2(0.01));
    float cov_halo = exp(-dot(dc, dc) * 1.9) * cov_a * 0.22;
    vec3 c = mix(vec3(0.0014, 0.0050, 0.0170), vec3(0.0003, 0.0009, 0.0036), smoothstep(0.0, 0.72, far));
    c += vec3(0.16, 0.36, 0.72) * (g * 0.25 * breath + cov_halo * 0.20);
    frag_color = vec4(shown(c), 1.0);
}
