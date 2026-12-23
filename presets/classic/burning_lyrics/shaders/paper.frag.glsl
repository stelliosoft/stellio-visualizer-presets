// The sheet of black crumpled paper at half size: its folds catch the light from where it burns, nothing else lights it.
// a: how near a letter is, for `words`
#include "shaders/common.glsl"
in vec2 v_uv;
in vec2 v_near;
out vec4 frag_color;

void main() {
    vec2 uv = v_uv, q = uv * vec2(aspect(), 1.0);
    vec4 g = stvis_sample_target(u_pass_0, uv), h = stvis_sample_target(u_pass_1, uv);
    vec3 pap = stvis_sample_image(u_asset_1, q * 0.95).rgb, L = vec3(0.333);
    float e = 0.03, air = stvis_sample_image(u_asset_0, q * 3.1).b;
    vec2 dir = vec2(dot(stvis_sample_target(u_pass_0, uv + vec2(e, 0.0)).rgb - stvis_sample_target(u_pass_0, uv - vec2(e, 0.0)).rgb, L),
                    dot(stvis_sample_target(u_pass_0, uv + vec2(0.0, e * 0.6)).rgb - stvis_sample_target(u_pass_0, uv - vec2(0.0, e * 0.6)).rgb, L));
    dir /= length(dir) + 0.012;
    vec2 nrm = pap.rg * 2.0 - 1.0;
    float fold = pow(max(0.44 + 2.5 * dot(nrm, dir), 0.03), 1.6) * (0.4 + 1.2 * pap.b);
    vec3 c = vec3(0.0017, 0.0016, 0.0020) * (0.4 + 1.2 * pap.b) * max(1.0 + 1.1 * (nrm.x * 0.5 + nrm.y), 0.1) + g.rgb * fold * 0.23;
    c = mix(c, vec3(0.018, 0.016, 0.015) + g.rgb * 0.10, clamp(h.g * smoothstep(0.35, 0.65, air + h.g * 0.35 - 0.1), 0.0, 1.0)); // flying ash
    c += g.rgb * 0.10;
    vec2 r = vec2(0.0045) / vec2(aspect(), 1.0);
    float soft = 0.0;
    if (max(abs(v_near.x), abs(v_near.y)) < 1.02) soft = 0.25 * (stvis_sample_target(u_pass_2, uv + r * vec2(1.0, 0.4)).r + stvis_sample_target(u_pass_2, uv + r * vec2(-0.4, 1.0)).r
        + stvis_sample_target(u_pass_2, uv + r * vec2(-1.0, -0.4)).r + stvis_sample_target(u_pass_2, uv + r * vec2(0.4, -1.0)).r);
    frag_color = vec4(shown(c), soft);
}
