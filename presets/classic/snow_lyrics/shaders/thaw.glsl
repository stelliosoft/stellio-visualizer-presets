// How the frost leaves the cover: from a place of its own in each song outwards, the thickest crystals last; and grows back
// from the rims inwards. Below 0 not reached yet, above 0 how far past the front (about 1 = the whole way)
mediump float thaw(vec2 q, mediump float crystal, mediump float front, vec2 from) {
    mediump vec2 d = q - from;
    return front * 1.14 - 0.07 - (0.6526 * length(d) + 0.38 * crystal);
}
mediump float new_cover(vec2 q, mediump float n, mediump float front, vec2 dir) { return front * 1.14 - 0.07 - (0.62 * clamp(dot(q - 0.5, dir) * 0.75 + 0.5, 0.0, 1.0) + 0.38 * n); }
float inside(vec2 q) { vec2 d = min(q, 1.0 - q); return step(0.0, min(d.x, d.y)); }
