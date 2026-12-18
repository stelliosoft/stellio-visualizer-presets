#include "shaders/accent.glsl"
in vec2 v_uv;
out vec4 frag_color;

// The spectrum and the turning, kept across frames (drive:prev), no beat input. Row 0:
//   0  seconds of movement (slower while paused), colour drift, turn about y, turn about z
//   1  bass level (50 ms up, 0.3 s down), breath and its speed (a spring on the bass), tilt about x
//   2  the cover's accent, eased over a track change (accent.glsl)
//   3  punch (the bass level squared), mids, highs, energy
// Row 1: 16 bands low to high: level, its own peak (8 s release)
// Row 2: the punch over the last second, 60 texels a second, newest first
const float TAU = 6.28318531;

void main() {
    ivec2 c = ivec2(gl_FragCoord.xy);
    bool first = u_frame < 1.0;
    float dt = clamp(u_dt, 0.001, 0.05);
    float playing = clamp(u_is_playing, 0.0, 1.0);
    vec4 prev = first ? vec4(0.0) : stvis_fetch(u_pass_0, c);
    if (!(abs(prev.x) + abs(prev.y) + abs(prev.z) + abs(prev.w) < 1e6)) prev = vec4(0.0);
    vec4 s1 = first ? vec4(0.0) : stvis_fetch(u_pass_0, ivec2(1, 0));

    float bass = clamp(s1.x, 0.0, 1.0), lows = clamp(u_bass, 0.0, 1.0) * playing;
    bass = mix(bass, lows, clamp(dt / (lows > bass ? 0.05 : 0.30), 0.0, 1.0));
    float punch = 0.6 * bass * bass;
    // the levels, over their own peaks, brought to the range this look is tuned on
    float mid = (0.105 * u_low_mid + 0.039 * u_high_mid) * playing;
    float treble = 0.078 * u_treble * playing, energy = 0.27 * u_energy * playing;

    if (c.y == 1) {
        if (c.x > 15) { frag_color = vec4(0.0); return; }
        float raw = 0.0;
        for (int k = 0; k < 4; k++) raw += 0.25 * stvis_fft((float(c.x) + (float(k) + 0.5) / 4.0) / 16.0, 0.0);
        float peak = max(max(raw, prev.y * exp(-dt / 8.0)), 0.04);
        float size = c.x < 8 ? mix(0.40, 0.17, smoothstep(2.0, 7.5, float(c.x))) : 0.10;   // the bass bands move most
        frag_color = vec4(raw / peak * size * playing, peak, 0.0, 0.0);
        return;
    }
    if (c.y == 2) {
        float from = float(c.x) - dt * 60.0;
        float v = punch;
        if (from > 0.0 && !first) {
            int i = int(from);
            v = mix(stvis_fetch(u_pass_0, ivec2(i, 2)).x, stvis_fetch(u_pass_0, ivec2(i + 1, 2)).x, from - float(i));
        }
        frag_color = vec4(v, 0.0, 0.0, 0.0);
        return;
    }
    if (c.x == 0) {
        float spin = clamp(stvis_param(2), 0.0, 2.5), pace = 0.22 + 0.78 * playing;
        frag_color = vec4(prev.x + dt * pace,
                          fract(prev.y + (0.035 + energy * 0.065 + punch * 0.08) * dt),
                          mod(prev.z + (0.28 + energy * 0.65 + punch * 0.4) * dt * pace * spin, TAU),
                          mod(prev.w + (0.09 + mid * 0.18) * dt * pace * spin, TAU));
    } else if (c.x == 1) {
        float vel = prev.z + ((0.279 * u_bass * playing + 0.4 * punch - prev.y) * 140.0 - prev.z * 14.0) * dt;
        float t = stvis_fetch(u_pass_0, ivec2(0, 0)).x;
        frag_color = vec4(bass, prev.y + vel * dt, vel, 0.26 + 0.22 * sin((first ? 0.0 : t) * 0.43) + mid * 0.14);
    } else if (c.x == 2) {
        frag_color = accent_ease(prev, dt, first);
    } else {
        frag_color = c.x == 3 ? vec4(punch, mid, treble, energy) : vec4(0.0);
    }
}
