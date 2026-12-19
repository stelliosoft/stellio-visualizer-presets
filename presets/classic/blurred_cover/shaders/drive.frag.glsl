// State kept across frames (drive:prev):
//   row 0, texel 0..5  one band each, low to high: spring position, spring speed, running mean, peak (auto-gain)
//   row 1, texel 0..5  the band's usual swing round its mean; the rest unused
//   row 0, texel 6     flow phase, loudness (0..1, slow), playing eased (0..1), exposure (0: not measured yet)
//   row 0, texel 7     the beat: spring position, spring speed, envelope, seconds since the last one
//   row 0, texel 8     the sway: position (-1..1), speed, the side it goes to, unused
in vec2 v_uv;
out vec4 frag_color;

const float AHEAD = 0.07;   // the springs lag by about this much, so they listen that far ahead

float band(float lo, float hi) {
    float s = 0.0;
    for (int i = 0; i < 8; i++) s += max(stvis_fft(mix(lo, hi, (float(i) + 0.5) / 8.0), AHEAD), 0.0);
    return s / 8.0;
}

// semi-implicit, 4 steps a frame: stable at any frame rate
vec2 spring(vec2 s, float want, float w, float damp, float dt) {
    float h = dt / 4.0;
    for (int i = 0; i < 4; i++) {
        s.y += h * (w * w * (want - s.x) - 2.0 * damp * w * s.y);
        s.x += h * s.y;
    }
    return s;
}

void main() {
    int x = int(gl_FragCoord.x);
    int y = int(gl_FragCoord.y);
    vec4 p = stvis_fetch(u_pass_0, ivec2(x, y));
    if (u_frame < 1.0 || !(abs(p.x) + abs(p.y) + abs(p.z) + abs(p.w) < 1e6)) p = vec4(0.0);
    float dt = clamp(u_dt, 0.001, 0.05);
    float on = clamp(u_is_playing, 0.0, 1.0);

    // a beat is taken as it comes into the look-ahead, so the swell crests on the drum, not after it
    vec4 b = stvis_fetch(u_pass_0, ivec2(7, 0));
    bool soon = u_beat_confidence > 0.95 && u_beat_ahead >= 0.0 && u_beat_ahead <= 0.06;
    bool hit = on > 0.5 && b.w > 0.2 && (soon || u_beat_impulse > 0.9);

    if (y == 1) {
        vec4 q = stvis_fetch(u_pass_0, ivec2(min(x, 5), 0));
        float n = stvis_fetch(u_pass_0, ivec2(min(x, 5), 1)).y;
        frag_color = vec4(0.0);
        if (x > 5) return;
        // .y: this frame's level over its peak, .x: its usual distance from the mean
        float lv = 0.0;
        if (x == 0) lv = band(0.04, 0.16);
        else if (x == 1) lv = band(0.16, 0.30);
        else if (x == 2) lv = band(0.30, 0.45);
        else if (x == 3) lv = band(0.45, 0.60);
        else if (x == 4) lv = band(0.60, 0.75);
        else lv = band(0.75, 0.92);
        n = clamp(lv / max(max(lv, q.w), 0.02), 0.0, 1.0) * on;
        frag_color = vec4(mix(p.x, abs(n - q.z), 1.0 - exp(-dt / 2.0)), n, 0.0, 0.0);
        return;
    }
    if (x == 8) {
        float side = p.z == 0.0 ? 1.0 : p.z;
        if (hit) side = -side;
        vec2 s = spring(p.xy, side * on * step(b.w, 1.6), 5.0, 0.9, dt);
        frag_color = vec4(clamp(s.x, -1.5, 1.5), s.y, side, 0.0);
        return;
    }
    if (x == 7) {
        float env = p.z * exp(-dt / 0.15);
        if (hit) env = 0.65 + 0.35 * clamp(u_bass, 0.0, 1.0);
        vec2 s = spring(p.xy, env * 1.5, 22.0, 0.85, dt);
        frag_color = vec4(clamp(s.x, -0.5, 1.5), clamp(s.y, -60.0, 60.0), env, hit ? 0.0 : min(p.w + dt, 99.0));
        return;
    }
    if (x == 6) {
        float e = 0.0;
        for (int i = 0; i < 6; i++) e += clamp(stvis_fetch(u_pass_0, ivec2(i, 0)).z, 0.0, 1.0) / 6.0;
        float loud = mix(p.y, e, 1.0 - exp(-dt / 0.5));
        float playing = mix(p.z, on, 1.0 - exp(-dt / 0.6));
        // the slow stir runs on with the loudness and takes a step with every beat
        float phase = p.x + dt * (0.20 + 0.45 * loud + 0.9 * clamp(b.x, 0.0, 1.0)) * playing;
        // exposure: the cover's bright parts (a power mean) come down to a level white text reads on
        float m = 0.0;
        for (int i = 0; i < 25; i++) {
            vec2 at = (vec2(float(i % 5), float(i / 5)) + 0.5) / 5.0;
            // the first frame has no blurred cover to look at yet
            vec3 c = u_frame < 1.0 ? pow(max(stvis_sample_image(u_cover_tex, at).rgb, vec3(0.0)), vec3(2.2)) : stvis_sample_target(u_pass_1, at).rgb;
            float l = max(dot(c, vec3(0.2126, 0.7152, 0.0722)), 0.0);
            m += l * l * l * l / 25.0;
        }
        m = sqrt(sqrt(m));
        float ex = min(1.0, 0.19 / max(m, 0.01));
        if (p.w > 0.0 && u_frame > 3.0) ex = mix(p.w, ex, 1.0 - exp(-dt / 0.5));
        frag_color = vec4(mod(phase, 628.3185307), loud, playing, ex);
        return;
    }

    vec2 st = stvis_fetch(u_pass_0, ivec2(x, 1)).xy;
    float lo = 0.04;            // log bins: 0.1 is one octave from 20 Hz
    float hi = 0.16;
    if (x == 1) { lo = 0.16; hi = 0.30; }
    else if (x == 2) { lo = 0.30; hi = 0.45; }
    else if (x == 3) { lo = 0.45; hi = 0.60; }
    else if (x == 4) { lo = 0.60; hi = 0.75; }
    else if (x == 5) { lo = 0.75; hi = 0.92; }
    float level = band(lo, hi);
    // leaks from a much louder band don't count as this band's sound
    float top = 0.0;
    for (int i = 0; i < 6; i++) top = max(top, stvis_fetch(u_pass_0, ivec2(i, 0)).w);
    float peak = max(level, max(p.w * exp(-dt / 6.0), max(0.02, 0.06 * top)));
    float norm = clamp(level / peak, 0.0, 1.0) * on;
    float mean = mix(p.z, norm, 1.0 - exp(-dt / 1.2));
    // every band is measured against its own usual swing, so a dense mix moves as much as a sparse one
    float rel = clamp((norm - mean) / max(1.6 * st.x, 0.10), -1.0, 1.4);
    float want = 0.30 * norm + 0.75 * max(rel, 0.0);

    float rise = smoothstep(-0.10, 0.02, want - p.x);
    vec2 s = spring(p.xy, want, mix(9.0, 18.0, rise) + float(x), mix(0.85, 0.6, rise), dt);
    frag_color = vec4(clamp(s.x, -0.5, 1.6), clamp(s.y, -60.0, 60.0), mean, peak);
}
