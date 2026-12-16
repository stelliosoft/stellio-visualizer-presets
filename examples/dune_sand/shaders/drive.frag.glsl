in vec2 v_uv;
out vec4 frag_color;

// Two texels of music drive, kept across frames (drive:prev):
// texel 0  r gust   bass level over its own slow peak (auto-gain), attack 80 ms / release 0.7 s
//          g kick   the host's beat impulse, held with a 0.3 s decay
//          b peak   slow peak of the bass level, for the auto-gain
//          a hiss   treble level (glints), attack fast / release 0.25 s
// texel 1  r onset  the beat impulse's strength on the one frame it jumps (each kick), else 0
//          g shimmer  energy over its own slow peak, smoothed 0.12 s
//          b bass   bass level over its peak, smoothed 0.1 s: the ripple bands' strength
//          a the beat impulse of this frame, to find the next jump
void main() {
    vec4 prev = clamp(stvis_fetch(u_pass_0, ivec2(0, 0)), vec4(0.0), vec4(4.0));
    vec4 prev1 = clamp(stvis_fetch(u_pass_0, ivec2(1, 0)), vec4(0.0), vec4(4.0));
    vec4 prev2 = clamp(stvis_fetch(u_pass_0, ivec2(2, 0)), vec4(0.0), vec4(4.0));
    if (u_frame < 1.0) { prev = vec4(0.0, 0.0, 0.25, 0.0); prev1 = vec4(0.0); prev2 = vec4(0.0); }
    float dt = clamp(u_dt, 0.001, 0.05);
    float on = clamp(u_is_playing, 0.0, 1.0);
    float ahead = 0.03;   // a few frames of look-ahead cover the render latency

    float lvl = 0.0;
    for (int b = 0; b < 5; b++) lvl += stvis_fft(0.015 + 0.02 * float(b), ahead);
    lvl *= 0.2;
    float peak = max(lvl, max(prev.b * exp(-dt / 6.0), 0.12));
    float target = pow(clamp(lvl / peak, 0.0, 1.0), 1.6);
    float k = target > prev.r ? 1.0 - exp(-dt / 0.08) : 1.0 - exp(-dt / 0.7);
    float gust = mix(prev.r, target, k);

    float imp = clamp(u_beat_impulse, 0.0, 1.0);
    float kick = max(clamp(imp * 1.6, 0.0, 1.0), prev.g * exp(-dt / 0.3));

    float hi = 0.0;
    for (int b = 0; b < 4; b++) hi += stvis_fft(0.70 + 0.07 * float(b), ahead);
    hi = clamp(hi * 0.25 * 4.0, 0.0, 1.5);
    float hk = hi > prev.a ? 1.0 - exp(-dt / 0.02) : 1.0 - exp(-dt / 0.25);
    float hiss = mix(prev.a, hi, hk);

    // texel 2: r slow bass level (0.15 s), g seconds since the last onset
    // An onset is the host's beat impulse jumping, or the bass jumping 35 % over its slow level: every kick hits
    float slow = mix(prev2.r, lvl, 1.0 - exp(-dt / 0.15));
    float since = prev2.g + dt;
    bool hostHit = imp > 0.2 && imp > prev1.a + 0.05;
    bool bassHit = lvl > prev2.r * 1.35 + 0.02 && lvl > 0.35 * peak;
    float onset = 0.0;
    if ((hostHit || bassHit) && since > 0.22) {
        onset = hostHit ? clamp(0.5 + imp, 0.0, 1.0) : clamp(0.4 + lvl / peak, 0.0, 1.0);
        since = 0.0;
    }
    float shimmer = mix(prev1.g, clamp(u_energy, 0.0, 1.5), 1.0 - exp(-dt / 0.12));
    float bass = mix(prev1.b, pow(clamp(lvl / peak, 0.0, 1.0), 2.0), 1.0 - exp(-dt / 0.1));

    kick = max(kick, onset);
    vec4 o = gl_FragCoord.x < 1.0 ? vec4(gust * on, kick * on, peak, hiss * on)
           : gl_FragCoord.x < 2.0 ? vec4(onset * on, shimmer * on, bass * on, imp)
                                  : vec4(slow, min(since, 4.0), 0.0, 0.0);
    if (!(o.x < 10.0 && o.y < 10.0 && o.z < 10.0 && o.w < 10.0)) o = gl_FragCoord.x < 1.0 ? vec4(0.0, 0.0, 0.25, 0.0) : vec4(0.0);  // texel 2 too
    frag_color = o;
}
