// Places, weather and colours every pass agrees on. All places are in v_uv (0,0 bottom left)

float aspect() { return u_screen_res.x / u_screen_res.y; }

float hash(float n) { return fract(sin(n * 12.9898 + 4.1) * 43758.5453); }

// Where the cover lies: the player's own place for it, or the middle of a screen that shows none. (x, y, w, h)
vec4 cover_box() {
    vec4 r = u_cover_rect;
    if (r.z > 0.99 && r.w > 0.99) {
        float a = aspect(), w = min(0.84, 0.80 / a);
        return vec4(0.5 - 0.5 * w, (a < 1.0 ? 0.55 : 0.5) - 0.5 * w * a, w, w * a);
    }
    return vec4(r.x, 1.0 - r.y - r.w, r.z, r.w);
}

// v_uv as a place on the cover: 0..1 across it
vec2 cover_uv(vec2 uv) { vec4 b = cover_box(); return (uv - b.xy) / b.zw; }

// Where the words lie: on the cover, clear of its rims; a wide screen without one gives them more room
vec4 word_box() {
    vec4 b = cover_box();
    if (u_cover_rect.z > 0.99 && aspect() > 1.2) { float w = min(0.9, 1.35 / aspect()); b.x = 0.5 - 0.5 * w; b.z = w; }
    else b = vec4(b.xy + 0.05 * b.zw, 0.9 * b.zw);
    return b;
}

// The part of the screen that can hold a word or the cover: left, bottom, right, top
vec4 busy_box() {
    vec4 a = cover_box(), b = word_box();
    return clamp(vec4(min(a.xy, b.xy) - 0.02, max(a.xy + a.zw * vec2(1.0, 1.06), b.xy + b.zw) + 0.02), 0.0, 1.0);
}

// Light as the screen shows it
mediump vec3 shown(vec3 c) { vec3 l = 1.0 - exp(-c * 1.5); return pow(l, vec3(1.0 / 2.2)); } // l full precision: half steps show as rings in the dark

// Playing, the words lie over the cover too; paused they go. cov: how far the cover is free of frost
float words_over(float cov) {
    return mix(1.0 - smoothstep(0.3, 0.9, cov), 1.0, u_is_playing > 0.5 ? smoothstep(0.2, 0.55, u_event_times.x) : 0.0);
}

float side() { return u_track_seed > 0.5 ? 1.0 : -1.0; }

// The song's wind at v_uv, in screen heights a second: 0 a quiet snowfall, 1 a side wind, 2 a blizzard, 3 a whirl round the
// cover, 4 an updraft
vec2 wind(float way, vec2 uv) {
    if (way < 0.5) return vec2(0.10 * side(), -0.02);
    if (way < 1.5) return vec2(0.38 * side(), 0.03);
    if (way < 2.5) return vec2(0.62 * side(), -0.20);
    if (way > 3.5) return vec2(0.08 * side(), 0.30);
    vec4 b = cover_box();
    vec2 d = (uv - b.xy - 0.5 * b.zw) * vec2(aspect(), 1.0);
    return (d / max(length(d), 1.0e-3)).yx * vec2(side(), -side()) * 0.45 - d * 0.35;
}

// The way words are carried off
vec2 away(float way) {
    vec2 d = way < 0.5 ? vec2(0.8, 0.45) : way < 1.5 ? vec2(1.0, 0.12) : way < 2.5 ? vec2(1.0, -0.28) : way < 3.5 ? vec2(0.8, 0.6) : vec2(0.25, 1.0);
    return normalize(d) * vec2(side(), 1.0);
}

// The ice's own light: clear, or the cover's colour (never paler than a tint)
mediump vec3 ice(mediump vec3 accent, mediump float kind) {
    mediump vec3 a = accent / max(max(accent.r, max(accent.g, accent.b)), 0.02);
    return mix(vec3(0.50, 0.76, 1.0), clamp(mix(vec3(dot(a, vec3(0.333))), a, 1.2), 0.0, 1.0) * 0.85 + 0.15, kind);
}

// This song's place where the frost begins to melt (xy), and the way its cover comes out of the storm (zw)
vec4 reveal_way(float way) { return vec4(vec2(0.5) + 0.35 * (vec2(hash(u_track_seed * 91.0), hash(u_track_seed * 57.0)) - 0.5), way > 2.5 && way < 3.5 ? vec2(sin(u_track_seed * 37.0), cos(u_track_seed * 37.0)) : away(way)); }
