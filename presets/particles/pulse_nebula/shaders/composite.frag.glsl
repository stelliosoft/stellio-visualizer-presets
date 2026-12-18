in vec2 v_uv;
out vec4 frag_color;

// Hue-preserving tonemap: scales by the brightest channel, so neon stays neon; only the hottest cores go white
vec3 tonemap(vec3 x) {
    float m = max(max(x.r, x.g), x.b);
    vec3 c = x / (1.0 + m);
    float white = smoothstep(1.5, 6.0, m);
    return mix(c, vec3(m / (1.0 + m)), white * 0.5);
}

void main() {
    vec2 p = (v_uv - 0.5) * (u_resolution / min(u_resolution.x, u_resolution.y));
    float r2 = dot(p, p);
    vec3 scene = stvis_sample_target(u_pass_0, v_uv).rgb;
    vec3 bloom = stvis_sample_target(u_pass_1, v_uv).rgb;
    float glow = clamp(stvis_param(0), 0.3, 2.0);

    vec3 hdr = scene * glow + bloom * glow * (1.4 + 1.0 * 0.6 * stvis_fetch(u_pass_2, ivec2(0, 0)).x);
    vec3 ldr = tonemap(hdr * 1.3);
    ldr *= 1.0 - 0.3 * smoothstep(0.3, 1.4, r2);
    ldr = pow(max(ldr, vec3(0.0)), vec3(1.0 / 2.2));
    float noise = fract(sin(dot(floor(v_uv * u_resolution), vec2(12.9898, 78.233))) * 43758.5453);
    ldr += (noise - 0.5) / 255.0;
    frag_color = vec4(clamp(ldr, 0.0, 1.0), 1.0);
}
