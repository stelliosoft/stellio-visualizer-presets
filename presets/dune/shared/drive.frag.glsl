in vec2 v_uv;
out vec4 frag_color;

// Dune Sand presets: the music's drive, from parts of the spectrum only (no beat grid), kept across frames (drive:prev)
// texel 0  r gust    bass over its own slow peak (auto-gain), attack 80 ms / release 0.7 s: the wind
//          g kick    a bass swell's strength (positive bass flux over the peak), held with a 0.3 s decay
//          b peak    slow peak of the bass, for the auto-gain
//          a hiss    treble level (glints, dust off the crests), attack fast / release 0.25 s
// texel 1  r onset   a bass swell's strength on the one frame it starts, else 0: the grains' hop
//          g shimmer energy, smoothed 0.12 s
//          b bass    bass over its peak, smoothed 0.1 s: the ripple bands' contrast
//          a flux    running mean of the bass flux (0.6 s)
// texel 2  r slow    bass level smoothed 0.15 s
//          g since   seconds since the last swell
//          b creep   the ripples' travel in cycles, wrapping at 1 (rgba16f keeps small steps below 1): the mids
//                    over their own peak move it
//          a midpk   slow peak of the mids
void main() {
    vec4 prev = clamp(stvis_fetch(u_pass_0, ivec2(0, 0)), vec4(0.0), vec4(64.0));
    vec4 prev1 = clamp(stvis_fetch(u_pass_0, ivec2(1, 0)), vec4(0.0), vec4(64.0));
    vec4 prev2 = clamp(stvis_fetch(u_pass_0, ivec2(2, 0)), vec4(0.0), vec4(64.0));
    if (u_frame < 1.0) { prev = vec4(0.0, 0.0, 0.25, 0.0); prev1 = vec4(0.0); prev2 = vec4(0.0, 0.0, 0.0, 0.1); }
    float dt = clamp(u_dt, 0.001, 0.05);
    float on = clamp(u_is_playing, 0.0, 1.0);
    float ahead = 0.03;   // a few frames of look-ahead cover the render latency

    // bass (sub-bass and kick drum range)
    float lvl = 0.0;
    for (int b = 0; b < 5; b++) lvl += stvis_fft(0.015 + 0.02 * float(b), ahead);
    lvl *= 0.2;
    float peak = max(lvl, max(prev.b * exp(-dt / 6.0), 0.12));
    float target = pow(clamp(lvl / peak, 0.0, 1.0), 1.6);
    float k = target > prev.r ? 1.0 - exp(-dt / 0.08) : 1.0 - exp(-dt / 0.7);
    float gust = mix(prev.r, target, k);

    // treble
    float hi = 0.0;
    for (int b = 0; b < 4; b++) hi += stvis_fft(0.70 + 0.07 * float(b), ahead);
    hi = clamp(hi * 0.25 * 4.0, 0.0, 1.5);
    float hk = hi > prev.a ? 1.0 - exp(-dt / 0.02) : 1.0 - exp(-dt / 0.25);
    float hiss = mix(prev.a, hi, hk);

    // A swell: the bass's spectral flux (its rise over the last 50 ms, summed over the bass bins) jumps over its own
    // running mean, at most every 0.2 s; its strength is how far over
    float flux = 0.0;
    for (int b = 0; b < 5; b++) {
        float f = 0.015 + 0.02 * float(b);
        flux += max(stvis_fft(f, ahead) - stvis_fft(f, ahead - 0.05), 0.0);
    }
    flux *= 0.2 / peak;
    float fluxMean = mix(prev1.a, flux, 1.0 - exp(-dt / 0.6));
    float slow = mix(prev2.r, lvl, 1.0 - exp(-dt / 0.15));
    float since = prev2.g + dt;
    float onset = 0.0;
    if (flux > 1.8 * fluxMean + 0.04 && lvl > 0.3 * peak && since > 0.2) {
        onset = clamp(0.3 + 0.5 * lvl / peak + 1.2 * (flux - fluxMean), 0.0, 1.0);
        since = 0.0;
    }
    float kick = max(onset, prev.g * exp(-dt / 0.3));
    float shimmer = mix(prev1.g, clamp(u_energy, 0.0, 1.5), 1.0 - exp(-dt / 0.12));
    float bass = mix(prev1.b, pow(clamp(lvl / peak, 0.0, 1.0), 2.0), 1.0 - exp(-dt / 0.1));

    // mids (voice, synths, guitars): over their own slow peak, they push the ripples along
    float mid = 0.0;
    for (int b = 0; b < 4; b++) mid += stvis_fft(0.12 + 0.07 * float(b), ahead);
    mid *= 0.25;
    float midpk = max(mid, max(prev2.a * exp(-dt / 6.0), 0.06));
    float creep = fract(prev2.b + dt * on * (0.05 + 0.9 * pow(clamp(mid / midpk, 0.0, 1.0), 2.0)));

    vec4 o = gl_FragCoord.x < 1.0 ? vec4(gust * on, kick * on, peak, hiss * on)
           : gl_FragCoord.x < 2.0 ? vec4(onset * on, shimmer * on, bass * on, fluxMean)
                                  : vec4(slow, min(since, 4.0), creep, midpk);
    if (!(o.x < 100.0 && o.y < 100.0 && o.z < 100.0 && o.w < 100.0)) o = gl_FragCoord.x < 1.0 ? vec4(0.0, 0.0, 0.25, 0.0) : vec4(0.0);
    frag_color = o;
}
