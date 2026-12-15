in vec2 v_uv;
out vec4 frag_color;

vec3 aces_tonemap(vec3 x) {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
}

void main() {
    float bloom_strength = stvis_mod(12);
    float exposure = stvis_mod(13);

    vec3 scene = stvis_sample_target(u_pass_0, v_uv).rgb;
    vec3 bloom = stvis_sample_target(u_pass_1, v_uv).rgb;
    vec2 q = v_uv - 0.5;
    float vig = 1.0 - dot(q, q) * 0.42;
    vec3 hdr = (scene + bloom * bloom_strength) * exposure * vig;
    vec3 ldr = aces_tonemap(hdr);
    ldr = pow(max(ldr, vec3(0.0)), vec3(1.0 / 2.2));
    frag_color = vec4(clamp(ldr, 0.0, 1.0), 1.0);
}
