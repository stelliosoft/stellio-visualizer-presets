// The night at a quarter of the size: a dark sky with haze in it, the powder, all lit by the words and the cover.
// a: how near a letter is, for `words`
#include "shaders/common.glsl"
in vec2 v_uv;
in vec2 v_near;
flat in vec4 v_song;
flat in vec2 v_drift;
out vec4 frag_color;

void main() {
    vec2 uv = v_uv, q = uv * vec2(aspect(), 1.0);
    vec4 g = stvis_sample_target(u_pass_0, uv);
    float p = stvis_sample_target(u_pass_1, uv).r, big = v_song.w;
    vec3 n = stvis_sample_image(u_asset_0, q * 0.62 + v_drift).rgb, m = stvis_sample_image(u_asset_0, q * 1.45 + v_drift * 2.3 + n.rg * 0.12).rgb;
    float haze = smoothstep(0.25, 0.85, n.r * 0.6 + m.g * 0.4);
    vec3 tint = mix(vec3(0.36, 0.66, 1.0), v_song.rgb, 0.25);
    vec3 c = mix(vec3(0.0010, 0.0060, 0.0260), vec3(0.0002, 0.0010, 0.0075), smoothstep(0.0, 0.85, uv.y)) * (0.6 + 0.4 * tint);
    c += tint * haze * (0.0006 + 0.0050 * big) * (1.2 - 0.7 * uv.y) + g.rgb * vec3(0.30, 0.66, 1.15) * (0.05 + 0.30 * haze);
    c = mix(c, tint * 0.34 + g.rgb * 1.1, clamp(p * p * 0.75 + p * 0.10, 0.0, 0.85) * (0.45 + 0.8 * m.b));
    vec2 r = vec2(0.0045) / vec2(aspect(), 1.0);
    float soft = 0.0;
    if (max(abs(v_near.x), abs(v_near.y)) < 1.02) soft = 0.25 * (stvis_sample_target(u_pass_2, uv + r * vec2(1.0, 0.4)).r + stvis_sample_target(u_pass_2, uv + r * vec2(-0.4, 1.0)).r
        + stvis_sample_target(u_pass_2, uv + r * vec2(-1.0, -0.4)).r + stvis_sample_target(u_pass_2, uv + r * vec2(0.4, -1.0)).r);
    float grain = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715)))) - 0.5;
    frag_color = vec4(shown(c) + grain * 0.010, soft); // the grain hides any banding
}
