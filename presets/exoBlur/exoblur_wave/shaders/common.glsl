// ExoBlur's ink and ground, shared with ExoBlur Spectrum: black at 30 % over clear (u_overlay 1), or over
// a pastel ground from the cover's palette (u_overlay 0).

#define EB_INK 0.30196078   // 0x4D000000: black at 77/255
#define EB_POINTS 48

vec3 eb_srgb(vec3 lin) { return pow(clamp(lin, 0.0, 1.0), vec3(1.0 / 2.2)); }
// a quarter lighter, the hue kept: never past the top channel's 1
vec3 eb_bright(vec3 c) { return c * min(1.25, 1.0 / max(max(c.r, max(c.g, c.b)), 1e-3)); }

vec3 eb_ground(vec2 uv) {
    float aspect = u_resolution.x / max(u_resolution.y, 1.0);
    vec2 p = vec2(uv.x * aspect, uv.y);
    float t = u_time * (u_reduce_motion > 0.5 ? 0.02 : 0.06);
    vec3 a = mix(eb_srgb(u_palette_primary.rgb), vec3(1.0), 0.55);
    vec3 b = mix(eb_bright(eb_srgb(u_palette_accent.rgb)), vec3(1.0), 0.62);
    vec3 c = mix(eb_srgb(u_palette_secondary.rgb), vec3(1.0), 0.50);
    vec2 ca = vec2(aspect * (0.25 + 0.18 * sin(t * 1.3)), 0.75 + 0.25 * cos(t * 0.9));
    vec2 cb = vec2(aspect * (0.75 + 0.18 * cos(t * 1.1)), 0.30 + 0.25 * sin(t * 0.7));
    float wa = exp(-dot(p - ca, p - ca) / (0.35 * aspect + 0.4));
    float wb = exp(-dot(p - cb, p - cb) / (0.35 * aspect + 0.4));
    return (a * wa + b * wb + c * 0.35) / (wa + wb + 0.35);
}

vec4 eb_out(vec2 uv, float cov) {
    float a = EB_INK * clamp(cov, 0.0, 1.0);
    if (u_overlay > 0.5) return vec4(0.0, 0.0, 0.0, a);
    return vec4(eb_ground(uv) * (1.0 - a), 1.0);
}
