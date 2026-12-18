in vec2 v_uv;
out vec4 frag_color;

vec3 aces_tonemap(vec3 x) {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
}

void main() {
    float aspect_inv = u_resolution.y / max(u_resolution.x, 1.0);
    vec2 p = (v_uv - 0.5) * vec2(1.0, aspect_inv);
    float r2 = dot(p, p);
    vec3 bg_col = vec3(stvis_mod(4), stvis_mod(5), stvis_mod(6));
    vec3 bg = bg_col * exp(-r2 * 1.9);

    vec3 scene = stvis_sample_target(u_pass_0, v_uv).rgb;
    vec3 bloom = stvis_sample_target(u_pass_1, v_uv).rgb;
    /* Glow intensity scales the particles' own light too: their bloom alone barely passes its threshold */
    float glow = clamp(stvis_param(0), 0.3, 2.0);
    float bloom_strength = stvis_mod(2) * glow;
    float exposure = stvis_mod(3);

    vec3 hdr = (bg + scene * glow + bloom * bloom_strength) * exposure;
    vec3 ldr = aces_tonemap(hdr);
    ldr = pow(max(ldr, vec3(0.0)), vec3(1.0 / 2.2));
    float n = fract(sin(dot((floor(v_uv * u_resolution) + 0.5), vec2(12.9898, 78.233))) * 43758.5453);
    ldr += (n - 0.5) / 255.0;
    frag_color = vec4(clamp(ldr, 0.0, 1.0), 1.0);
}
