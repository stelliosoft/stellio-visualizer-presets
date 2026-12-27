// Memory between frames, one texel per part of the spectrum (low, low mid, high mid, high):
//   x the light's push, quick up and slow down   y its long average   z the peak (auto gain)   w a travelled phase
// Texels 4..7: the accent, its darker shade, the accent, grey; eased, so a new track never snaps to its own.
//   w of 4 how much it plays, 0 paused .. 1: after a pause the sound is back at full at once, the picture eases in
// Texels 8..11: x how big the song is now in this part, 0 calm .. 1 full (the pushes above are made even, so they can't tell)   y its level   z its peak.
//   One for each light: a single one from the whole spectrum would move all four together
in vec2 v_uv;
out vec4 frag_color;

float band(float lo, float hi) {
    float s = 0.0;
    for (int i = 0; i < 8; i++) s += stvis_fft(mix(lo, hi, (float(i) + 0.5) / 8.0), 0.03);
    return s / 8.0;
}

void main() {
    int i = int(gl_FragCoord.x);
    vec4 p = u_frame < 1.0 ? vec4(0.0) : stvis_fetch(u_pass_0, ivec2(i, 0));
    float dt = clamp(u_dt, 0.001, 0.05);
    // 0.1 of the spectrum is one octave from 20 Hz: 40-160 Hz, 160-800, 800 Hz-4 kHz, 4-14 kHz
    int part = i % 4;
    float lo = part == 0 ? 0.10 : part == 1 ? 0.30 : part == 2 ? 0.53 : 0.77;
    float hi = part == 0 ? 0.30 : part == 1 ? 0.53 : part == 2 ? 0.77 : 0.95;
    float plays = u_frame < 1.0 ? u_is_playing : mix(stvis_fetch(u_pass_0, ivec2(4, 0)).w, u_is_playing, 1.0 - exp(-dt / 0.4));
    float level = band(lo, hi) * plays;
    if (i > 7) {
        float start = part == 0 ? 0.36 : part == 1 ? 0.22 : part == 2 ? 0.12 : 0.06; // a calm start stays calm, a quiet song gets its own peak in half a minute
        float peak = u_frame < 1.0 ? start : max(max(p.y, p.z * exp(-dt / 30.0)), 0.03);
        float loud = mix(p.y, level, 1.0 - exp(-dt / 0.8));
        frag_color = vec4(mix(p.x, smoothstep(0.55, 1.0, loud / peak), 1.0 - exp(-dt / 0.5)), loud, peak, 1.0);
        return;
    }
    if (i > 3) {
        vec3 goal = i == 5 ? u_palette_secondary.rgb : i < 7 ? u_palette_accent.rgb : vec3(0.4);
        frag_color = vec4(u_frame < 1.0 ? goal : mix(p.rgb, goal, 1.0 - exp(-dt / 0.5)), plays);
        return;
    }
    float peak = max(max(level, p.z * exp(-dt / 8.0)), 0.03);
    float now = level / peak;
    float mean = mix(p.y, now, 1.0 - exp(-dt / 1.2));
    float want = clamp(0.45 * now + 1.6 * max(now - mean, 0.0), 0.0, 1.4); // the level, and more for what is new
    float push = mix(p.x, want, 1.0 - exp(-dt / (want > p.x ? 0.035 : 0.30)));
    frag_color = vec4(push, mean, peak, mod(p.w + dt * (0.10 * u_is_playing + 0.5 * mean), 628.318));
}
