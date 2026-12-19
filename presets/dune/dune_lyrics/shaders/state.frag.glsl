// Three texels kept across frames. Music reaches the preset as three parts of the spectrum, each over its own slow
// peak (auto-gain), never the beat:
// texel 0  r  seconds since the line last changed (a new line, a blank line, lyrics gone)
//          g  voice: the vocal band (300 Hz - 3 kHz), attack 60 ms, release 0.5 s: the letters glow and breathe
//          b  bass (20 - 150 Hz), attack 0.1 s, release 0.9 s: the sand drift under the text
//          a  highs (4 - 14 kHz), attack 30 ms, release 0.3 s: fine dust lifting off the letters, glints
// texel 1  r  a line is shown: 0..1, in over 0.15 s, out over 0.4 s (the dusk band under the text)
//          gba the three bands' slow peaks (g voice, b bass, a highs)
// texel 2  rgb the line shown, to see that it changed: when it starts (-1: none) wrapped twice, small enough for half
//             floats, and whose track's
in vec2 v_uv;
out vec4 frag_color;

float band(float lo, float hi) {
    float s = 0.0;
    for (int i = 0; i < 6; i++) s += stvis_fft(mix(lo, hi, (float(i) + 0.5) / 6.0), 0.0);
    return s / 6.0;
}

float follow(float prev, float goal, float dt, float attack, float release) {
    return mix(prev, goal, 1.0 - exp(-dt / (goal > prev ? attack : release)));
}

void main() {
    vec4 p0 = stvis_fetch(u_pass_0, ivec2(0, 0));
    vec4 p1 = stvis_fetch(u_pass_0, ivec2(1, 0));
    if (u_frame < 1.0 || !(p0.r < 1000.0 && p0.g < 10.0 && p0.b < 10.0 && p0.a < 10.0)) p0 = vec4(99.0, 0.0, 0.0, 0.0);
    if (u_frame < 1.0 || !(p1.r < 10.0 && p1.g < 10.0 && p1.b < 10.0 && p1.a < 10.0)) p1 = vec4(0.0, 0.1, 0.15, 0.05);
    float dt = clamp(u_dt, 0.001, 0.05);

    float start = stvis_lyric_word(0, 0).start;
    vec3 line = vec3(u_has_lyrics > 0.5 ? vec2(mod(start, 7.3), mod(start, 11.1)) : vec2(-1.0), u_track_seed);
    bool changed = u_frame > 0.0 && any(greaterThan(abs(line - stvis_fetch(u_pass_0, ivec2(2, 0)).rgb), vec3(0.02, 0.02, 0.002)));
    float shown = follow(p1.r, u_has_lyrics, dt, 0.15, 0.4);
    float age = changed ? 0.0 : min(p0.r + dt, 99.0);

    // log bins: x = log(f / 20 Hz) / log(1000)
    float on = clamp(u_is_playing, 0.0, 1.0);
    vec3 lvl = vec3(band(0.39, 0.72), band(0.01, 0.29), band(0.77, 0.95)) * on;
    vec3 peak = max(lvl, max(p1.gba * exp(-dt / 5.0), vec3(0.06, 0.12, 0.03)));
    vec3 rel = clamp(lvl / peak, 0.0, 1.0);
    // spread the band's usual range (about 40-95 % of its peak) over 0..1, so loud and quiet parts read apart
    rel = smoothstep(vec3(0.3, 0.35, 0.25), vec3(0.95), rel);
    vec3 goal = vec3(pow(rel.x, 1.2), pow(rel.y, 1.4), pow(rel.z, 1.2));

    float voice = follow(p0.g, goal.x, dt, 0.06, 0.5);
    float bass = follow(p0.b, goal.y, dt, 0.1, 0.9);
    float highs = follow(p0.a, goal.z, dt, 0.03, 0.3);

    frag_color = gl_FragCoord.x < 1.0 ? vec4(age, voice, bass, highs)
        : gl_FragCoord.x < 2.0 ? vec4(shown, peak) : vec4(line, 0.0);
}
