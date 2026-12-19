// Memory between frames.
// Texels 0..2 (bass, mids, highs): x a soft swell, y its long average, z its peak (auto gain)
// Texel 4: x how big the song is now, 0 calm .. 1 full (the bands are made even, so they can't tell), y loudness, z its peak
// Texel 3, distances travelled, so a change of speed never makes a jump: x fall, y wind, z sway; w motion, 0 at rest
in vec2 v_uv;
out vec4 frag_color;

float band(float lo, float hi) {
    float s = 0.0;
    for (int i = 0; i < 8; i++) s += stvis_fft(mix(lo, hi, (float(i) + 0.5) / 8.0), 0.13);
    return s / 8.0;
}

void main() {
    int i = int(gl_FragCoord.x);
    vec4 p = u_frame < 1.0 ? vec4(0.0) : stvis_fetch(u_pass_0, ivec2(i, 0));
    float dt = clamp(u_dt, 0.001, 0.05);
    if (i < 3) {
        float lo = i == 0 ? 0.08 : i == 1 ? 0.34 : 0.74;
        float hi = i == 0 ? 0.28 : i == 1 ? 0.62 : 0.95;
        float level = band(lo, hi) * u_is_playing;
        float peak = max(max(level, p.z * exp(-dt / 10.0)), 0.03);
        float now = level / peak, mean = mix(p.y, now, 1.0 - exp(-dt / 1.5));
        float want = clamp(0.35 * now + 1.5 * max(now - mean, 0.0), 0.0, 1.2); // the level, and more for what is new
        float up = i == 2 ? 0.07 : 0.16, down = i == 0 ? 0.80 : i == 1 ? 0.6 : 0.4;
        frag_color = vec4(mix(p.x, want, 1.0 - exp(-dt / (want > p.x ? up : down))), mean, peak, 0.0);
        return;
    }
    if (i == 4) {
        float level = band(0.0, 1.0), peak = u_frame < 1.0 ? 0.16 : max(max(p.y, p.z * exp(-dt / 30.0)), 0.04); // a calm start stays calm
        float loud = u_is_playing > 0.5 ? mix(p.y, level, 1.0 - exp(-dt / 0.8)) : p.y;
        float goal = u_is_playing > 0.5 ? smoothstep(0.5, 1.0, loud / peak) : p.x; // a pause keeps the snow as it is
        frag_color = vec4(mix(p.x, goal, 1.0 - exp(-dt / 0.7)), loud, peak, 1.0);
        return;
    }
    float bass = u_frame < 1.0 ? 0.0 : stvis_fetch(u_pass_0, ivec2(0, 0)).x * stvis_param(3);
    float mids = u_frame < 1.0 ? 0.0 : stvis_fetch(u_pass_0, ivec2(1, 0)).x * stvis_param(3);
    float big = u_frame < 1.0 ? 0.0 : mix(0.4, stvis_fetch(u_pass_0, ivec2(4, 0)).x, min(stvis_param(3), 1.0));
    float goal = u_is_playing * (u_reduce_motion > 0.5 ? 0.45 : 1.0);
    float move = u_frame < 1.0 ? goal : mix(p.w, goal, 1.0 - exp(-dt / 0.7));
    float t = u_event_times.y, gust = t < 8.0 && u_time > t + 0.5 ? t * t * exp(-2.2 * t) * 2.2 : 0.0; // a new track: one long breath of wind, but not as the preset opens
    float wind = (0.008 + 0.022 * big + 0.060 * bass * (0.5 + 0.7 * big) + 0.45 * gust) * stvis_param(2);
    frag_color = vec4(p.x + dt * move * (0.76 + 0.48 * big), p.y + dt * move * wind, p.z + dt * move * (0.6 + 0.5 * big + 0.6 * mids), move);
}
