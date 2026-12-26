// The night at two fifths of the size: a dark sky with haze in it, the drift, the powder, all lit by the words and the cover.
// a: how near a letter is, for `words`
#include "shaders/common.glsl"
#include "shaders/drift.glsl"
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
    vec3 tint = mix(vec3(0.62, 0.80, 1.0), v_song.rgb, 0.35);
    vec3 c = mix(vec3(0.0050, 0.0095, 0.0210), vec3(0.0010, 0.0020, 0.0060), smoothstep(0.0, 0.85, uv.y)) * (0.6 + 0.4 * tint);
    c += tint * haze * (0.0016 + 0.0070 * big) * (1.2 - 0.7 * uv.y) + g.rgb * (0.05 + 0.24 * haze);
    // two drifts, the far one dimmer: light from the upper left, and from whatever glows
    for (int i = 1; i >= 0; i--) {
        float far = float(i), h = crest(q.x, far), e = 0.035, slope = (crest(q.x + e, far) - crest(q.x - e, far)) / (2.0 * e);
        float in_ = smoothstep(-0.0022, 0.0022, h - uv.y), deep = clamp((h - uv.y) / 0.12, 0.0, 1.0);
        vec3 s = (vec3(0.55, 0.78, 1.0) * mix(vec3(1.0), tint, 0.3) * (0.014 + 0.085 * clamp(0.5 + slope * 1.6, 0.0, 1.0) * (0.75 + 0.5 * m.r)) * mix(1.0, 0.55, far) + g.rgb * 0.45) * mix(1.0, 0.30, smoothstep(0.0, 1.0, deep));
        c = mix(c, s, in_);
    }
    c = mix(c, tint * 0.20 + g.rgb * 0.75, clamp(p * p * 0.75 + p * 0.10, 0.0, 0.85) * (0.45 + 0.8 * m.b));
    vec2 r = vec2(0.0045) / vec2(aspect(), 1.0);
    float soft = 0.0;
    if (max(abs(v_near.x), abs(v_near.y)) < 1.02) soft = 0.25 * (stvis_sample_target(u_pass_2, uv + r * vec2(1.0, 0.4)).r + stvis_sample_target(u_pass_2, uv + r * vec2(-0.4, 1.0)).r
        + stvis_sample_target(u_pass_2, uv + r * vec2(-1.0, -0.4)).r + stvis_sample_target(u_pass_2, uv + r * vec2(0.4, -1.0)).r);
    float grain = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715)))) - 0.5;
    frag_color = vec4(shown(c) + grain * 0.010, soft); // the grain hides any banding
}
