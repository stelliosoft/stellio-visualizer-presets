in vec2 v_uv;
out vec4 frag_color;

vec3 aces_tonemap(vec3 x) {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
}

void main() {
    vec3 scene = stvis_sample_target(u_pass_0, v_uv).rgb;
    vec3 bloom = stvis_sample_target(u_pass_1, v_uv).rgb;

    float bloom_strength = stvis_mod(2);
    float exposure = stvis_mod(3);

    // Subtle cinematic edge vignette (keeps bottom firebed & center lyrics bright)
    vec2 vc = v_uv - vec2(0.5, 0.44);
    float vig = clamp(1.0 - dot(vc, vc) * 0.48, 0.55, 1.0);

    vec3 hdr = (scene + bloom * bloom_strength) * exposure * vig;
    vec3 ldr = aces_tonemap(max(hdr, vec3(0.0)));
    ldr = pow(max(ldr, vec3(0.0)), vec3(1.0 / 2.2));

    // 1-LSB dither to prevent gradient banding
    float n = fract(sin(dot((floor(v_uv * u_resolution) + 0.5), vec2(12.9898, 78.233))) * 43758.5453);
    ldr += (n - 0.5) / 255.0;
    frag_color = vec4(clamp(ldr, 0.0, 1.0), 1.0);
}
