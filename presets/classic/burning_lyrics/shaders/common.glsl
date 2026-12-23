// Places and colours every pass agrees on. All places are in v_uv (0,0 bottom left)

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

// Where the words lie: on the cover; a wide screen without one gives them more room
vec4 word_box() {
    vec4 b = cover_box();
    if (u_cover_rect.z > 0.99 && aspect() > 1.2) { float w = min(0.9, 1.35 / aspect()); b.x = 0.5 - 0.5 * w; b.z = w; }
    return b;
}

// The part of the screen that can hold a word or the cover: left, bottom, right, top
vec4 busy_box() {
    vec4 a = cover_box(), b = word_box();
    return clamp(vec4(min(a.xy, b.xy) - 0.02, max(a.xy + a.zw, b.xy + b.zw) + 0.02), 0.0, 1.0);
}

// Light as the screen shows it. The paper and the flames are kept this way, so most of the screen needs no powers
mediump vec3 shown(vec3 c) { vec3 l = 1.0 - exp(-c * 1.5); return pow(l, vec3(1.0 / 2.2)); } // l full precision: half steps show as rings in the dark
mediump vec3 light_of(mediump vec3 c) { return -log(max(1.0 - pow(c, vec3(2.2)), 0.003)) / 1.5; }

// Playing, the words lie over the cover too; paused they go with the paper. cov: how far the cover is free
float words_over(float cov) {
    return mix(1.0 - smoothstep(0.3, 0.9, cov), 1.0, u_is_playing > 0.5 ? smoothstep(0.2, 0.55, u_event_times.x) : 0.0);
}

// How this song burns: where its flames are driven, for a point at v_uv. 0 rising, 1 gas (tall, silky), 2 falling like
// molten drops, 3 a wind, 4 a whirl round the words
vec2 drive(float way, vec2 uv) {
    float side = u_track_seed > 0.5 ? 1.0 : -1.0;
    if (way < 0.5) return vec2(0.0, 1.0);
    if (way < 1.5) return vec2(0.0, 1.45);
    if (way < 2.5) return vec2(0.0, -1.0);
    if (way < 3.5) return vec2(3.2 * side, 0.55);
    vec4 b = cover_box();
    vec2 d = (uv - b.xy - 0.5 * b.zw) * vec2(aspect(), 1.0);
    return normalize(d + 1.0e-3).yx * vec2(side, -side) * 3.0 - d * 3.0;
}

// Fire by its heat, linear light. a: the colour it burns in, k: how much of that colour in
// its cool tips (x) and in its hot heart (y)
mediump vec2 burns(mediump float kind) { return vec2(min(kind, 1.0), kind > 0.5 && kind < 1.5 ? 1.0 : 0.0); } // 0 real fire, 1 the accent, 2 a real heart with accent tips

mediump vec3 fire(mediump float t, mediump vec3 a, mediump vec2 tips) {
    t = max(t, 0.0);
    mediump float k = mix(tips.x, tips.y, smoothstep(0.42, 0.80, t));
    a = a / max(max(a.r, max(a.g, a.b)), 0.02);
    a = clamp(mix(vec3(dot(a, vec3(0.333))), a, 1.45), 0.0, 1.0); // fire has no pastels; a grey cover burns silver
    mediump vec3 deep = mix(vec3(1.0, 0.060, 0.004), a * a * 0.85 + a * 0.15, k);
    mediump vec3 mid  = mix(vec3(1.0, 0.27, 0.022), a, k);
    mediump vec3 core = mix(vec3(1.0, 0.66, 0.24), mix(a, vec3(1.0), 0.28), k);
    mediump float t2 = t * t;
    return deep * t * (0.15 + 1.1 * t) + mid * t2 * t * 0.9 + core * t2 * t2 * t * 0.45;
}

// This song's place where the paper opens (xy), and the way its cover takes over the old one (zw)
vec4 reveal_way() { return vec4(vec2(0.5) + 0.35 * (vec2(hash(u_track_seed * 91.0), hash(u_track_seed * 57.0)) - 0.5), sin(u_track_seed * 37.0), cos(u_track_seed * 37.0)); }
