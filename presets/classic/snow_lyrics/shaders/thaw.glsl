// How the frost leaves the cover: from a place of its own in each song outwards, the thickest crystals last; and grows back
// from the rims inwards. Below 0 not reached yet, above 0 how far past the front (about 1 = the whole way)
mediump float thaw(vec2 q, mediump float crystal, mediump float front, vec2 from) {
    mediump vec2 d = q - from;
    return front * 1.14 - 0.07 - (0.6526 * length(d) + 0.38 * crystal);
}
float inside(vec2 q) { vec2 d = min(q, 1.0 - q); return step(0.0, min(d.x, d.y)); }
