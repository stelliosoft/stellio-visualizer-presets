in vec2 v_uv;
out vec4 frag_color;

vec3 aces_tonemap(vec3 x) {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
}

void main() {
    float bloom_strength = stvis_mod(6) * clamp(stvis_param(1), 0.0, 2.0);
    float exposure = stvis_mod(7);

    vec3 scene = stvis_sample_target(u_pass_0, v_uv).rgb;
    vec3 bloom = stvis_sample_target(u_pass_1, v_uv).rgb;
    vec3 hdr = (scene + bloom * bloom_strength) * exposure;
    vec3 ldr = aces_tonemap(hdr);
    ldr = pow(max(ldr, vec3(0.0)), vec3(1.0 / 2.2));
    float n = fract(sin(dot((floor(v_uv * u_resolution) + 0.5), vec2(12.9898, 78.233))) * 43758.5453);
    ldr += (n - 0.5) / 255.0;
    frag_color = vec4(clamp(ldr, 0.0, 1.0), 1.0);
}
