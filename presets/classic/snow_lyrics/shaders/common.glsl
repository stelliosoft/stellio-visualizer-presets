// Places every pass agrees on. All places are in v_uv (0,0 bottom left)

float aspect() { return u_screen_res.x / u_screen_res.y; }

// Where the cover would lie: the player's own place for it, or the middle of a screen that shows none. (x, y, w, h)
vec4 cover_box() {
    vec4 r = u_cover_rect;
    if (r.z > 0.99 && r.w > 0.99) {
        float a = aspect(), w = min(0.84, 0.80 / a);
        return vec4(0.5 - 0.5 * w, (a < 1.0 ? 0.55 : 0.5) - 0.5 * w * a, w, w * a);
    }
    return vec4(r.x, 1.0 - r.y - r.w, r.z, r.w);
}

// Where the words lie: in the cover's place, clear of its rims; a wide screen without one gives them more room
vec4 word_box() {
    vec4 b = cover_box();
    if (u_cover_rect.z > 0.99 && aspect() > 1.2) { float w = min(0.9, 1.35 / aspect()); b.x = 0.5 - 0.5 * w; b.z = w; }
    else b = vec4(b.xy + 0.05 * b.zw, 0.9 * b.zw);
    return b;
}

// The part of the screen that can hold a word, the cover, the snow on them or what falls off them: left, bottom, right, top
vec4 busy_box() {
    vec4 wb = word_box(), cb = cover_box();
    vec2 lo = min(wb.xy, cb.xy), hi = max(wb.xy + wb.zw, cb.xy + cb.zw);
    return clamp(vec4(lo - vec2(0.04, 0.38), hi + vec2(0.04, 0.08)), 0.0, 1.0);
}

// Light as the screen shows it
mediump vec3 shown(vec3 c) { vec3 l = 1.0 - exp(-c * 1.5); return pow(l, vec3(1.0 / 2.2)); } // l full precision: half steps show as rings in the dark

float side() { return u_track_seed > 0.5 ? 1.0 : -1.0; }
