// How the paper leaves the cover: from a place of its own in each song outwards, ragged; and back from the rims inwards.
// Below 0 not reached yet, above 0 how far past the front (about 1 = the whole way)
float inside(vec2 q) { vec2 d = min(q, 1.0 - q); return step(0.0, min(d.x, d.y)); }
mediump vec3 rag(vec2 q) { mediump vec3 a = stvis_sample_image(u_asset_0, q * 0.45 + u_track_seed * 7.0).rgb, b = stvis_sample_image(u_asset_0, q * 1.7 + u_track_seed * 3.0).rgb; return a * 0.7 + b * 0.3; }
mediump float off_paper(vec2 q, mediump vec3 n, mediump float front, vec2 from) {
    mediump vec2 d = q - from;
    return front * 1.12 - 0.06 - (0.6526 * length(d) + 0.38 * n.r);
}
mediump float new_cover(vec2 q, mediump vec3 n, mediump float front, vec2 dir) { mediump float d = dot(q - 0.5, dir); return front * 1.12 - 0.06 - (0.62 * clamp(d * 0.75 + 0.5, 0.0, 1.0) + 0.38 * n.g); }
