// How the paper leaves the cover: from a place of its own in each song outwards, ragged; and back from the rims inwards.
// Below 0 not reached yet, above 0 how far past the front (about 1 = the whole way)
vec2 cover_uv(vec2 uv) { vec4 b = cover_box(); return (uv - b.xy) / b.zw; }
float inside(vec2 q) { vec2 d = min(q, 1.0 - q); return step(0.0, min(d.x, d.y)); }
vec3 rag(vec2 q) { vec3 a = stvis_sample_image(u_asset_0, q * 0.45 + u_track_seed * 7.0).rgb, b = stvis_sample_image(u_asset_0, q * 1.7 + u_track_seed * 3.0).rgb; return a * 0.7 + b * 0.3; }
float off_paper(vec2 q, vec3 n, float front) {
    vec2 at = vec2(0.5) + 0.35 * (vec2(hash(u_track_seed * 91.0), hash(u_track_seed * 57.0)) - 0.5);
    float f = 0.62 * length(q - at) / 0.95 + 0.38 * n.r;
    return front * 1.12 - 0.06 - f;
}
float new_cover(vec2 q, vec3 n, float front) { return front * 1.12 - 0.06 - (0.62 * clamp(dot(q - 0.5, vec2(sin(u_track_seed * 37.0), cos(u_track_seed * 37.0))) * 0.75 + 0.5, 0.0, 1.0) + 0.38 * n.g); }
