#include "shaders/accent.glsl"
in vec2 v_uv;
out vec4 frag_color;

vec3 aces_tonemap(vec3 x) {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
}

void main() {
    float aspect_inv = u_resolution.y / max(u_resolution.x, 1.0);
    vec2 p = (v_uv - 0.5) * vec2(1.0, aspect_inv);
    float r2 = dot(p, p);
    vec4 lv = stvis_fetch(u_pass_2, ivec2(3, 0));   // punch, mids, highs, energy
    vec4 tone = stvis_fetch(u_pass_2, ivec2(2, 0));
    // the glow behind: deep blue, or the accent's darkest shade at the same light
    vec3 bg_col = vec3(0.004, 0.009, 0.022) + vec3(0.006, 0.008, 0.018) * lv.xyw;
    vec3 dark = accent_shade(tone.rgb, 0.0);
    dark *= 0.008 / (dot(dark, vec3(0.2126, 0.7152, 0.0722)) + 0.01);
    bg_col = mix(bg_col, dark, stvis_param(1) < 0.5 ? tone.a : 0.0);
    vec3 bg = bg_col * exp(-r2 * 1.9);

    vec3 scene = stvis_sample_target(u_pass_0, v_uv).rgb;
    vec3 bloom = stvis_sample_target(u_pass_1, v_uv).rgb;
    /* Glow intensity scales the particles' own light too: their bloom alone barely passes its threshold */
    float glow = clamp(stvis_param(0), 0.3, 2.0);
    float bloom_strength = (0.42 + 0.24 * lv.w + 0.20 * lv.x) * glow;
    float exposure = (0.92 + 0.14 * lv.x) * (0.15 + 0.85 * smoothstep(0.0, 1.0, u_transition));

    vec3 hdr = (bg + scene * glow + bloom * bloom_strength) * exposure;
    vec3 ldr = aces_tonemap(hdr);
    ldr = pow(max(ldr, vec3(0.0)), vec3(1.0 / 2.2));
    float n = fract(sin(dot((floor(v_uv * u_resolution) + 0.5), vec2(12.9898, 78.233))) * 43758.5453);
    ldr += (n - 0.5) / 255.0;
    frag_color = vec4(clamp(ldr, 0.0, 1.0), 1.0);
}
