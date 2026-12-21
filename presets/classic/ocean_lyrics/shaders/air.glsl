// Dusk; needs quad_in.glsl and `vec4 noise_at(vec2 u)`
vec3 dusk(float y, float s) { // the clear sky; y up, s cosine to the sun
    vec3 tint = mix(vec3(1.0), TINT, 0.55 * stvis_param(2));
    vec3 zenith = vec3(0.018, 0.040, 0.105), mid = vec3(0.135, 0.115, 0.19) * mix(vec3(1.0), tint, 0.6), low = vec3(0.62, 0.30, 0.20) * tint;
    vec3 c = mix(mix(low, mid, smoothstep(0.0, 0.22, y)), zenith, smoothstep(0.08, 0.75, y));
    float g = max(s, 0.0), g2 = g * g, g4 = g2 * g2, g14 = g4 * g4 * g4 * g2;
    c *= 0.55 + 0.45 * smoothstep(-0.4, 1.0, s);
    return c + (1.0 + 0.35 * BIG) * (vec3(0.85, 0.36, 0.12) * g14 * 0.22 + vec3(1.6, 0.80, 0.34) * pow(g, 160.0) * 0.5) * mix(vec3(1.0), tint, 0.5);
}
vec3 sky(vec3 d, float disc) {
    float s = dot(d, SUN), y = max(d.y, 0.0);
    vec3 c = dusk(y, s);
    float over = smoothstep(0.005, 0.12, y), cover = 0.0;
    if (over > 0.0) {
        vec2 p = d.xz / (y + 0.10);
        p.x *= 1.0 + 0.5 * y;
        vec2 a = p * vec2(0.055, 0.085) + CLOCK * vec2(0.0005, 0.0003), b = p * vec2(0.17, 0.29) + vec2(CLOCK * 0.0009, 0.0);
        float fine = noise_at(b).r, n = 0.65 * noise_at(a).r + 0.35 * fine;
        float to = 0.65 * noise_at(a + SUN.xz * 0.45 * vec2(0.055, 0.085)).r + 0.35 * fine;
        cover = smoothstep(0.45, 0.62, n) * over;
        float lit = clamp(0.5 + (n - to) * 6.0 + (fine - 0.5) * 0.5, 0.0, 1.0), near = max(s, 0.0);
        near *= near * near; near *= near;
        vec3 tint = mix(vec3(1.0), TINT, 0.5 * stvis_param(2));
        vec3 shade = mix(vec3(0.10, 0.075, 0.14), vec3(0.42, 0.17, 0.14), near), glow = mix(vec3(0.60, 0.30, 0.27), vec3(2.2, 1.0, 0.42), near) * tint;
        c = mix(c, mix(shade, glow, lit * lit), cover * 0.85);
    }
    return c + disc * (1.0 - 0.85 * cover) * vec3(30.0, 15.0, 6.0) * smoothstep(0.99985, 0.99993, s);
}
