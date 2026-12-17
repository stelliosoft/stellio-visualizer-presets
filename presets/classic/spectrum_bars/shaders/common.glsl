// Shared by levels and bars: how many bars, which frequencies each covers.

#define SB_STATE 64          // the levels texel holding the auto-gain (texels 0..63 are the bars)
#define SB_F_LO 32.0         // the first bar's low edge, Hz
#define SB_F_HI 14000.0      // the last bar's high edge, Hz (lossy files roll off above)

// 32 bars on a portrait screen, 64 on a landscape one.
int sb_bar_count() {
    vec2 s = u_screen_res;
    if (s.x <= 0.0 || s.y <= 0.0) return 32;
    if (s.x > s.y) return 64;
    return 32;
}

// The engine's fft argument (0..1 over 256 log bins, 20 Hz .. 20 kHz) at a frequency.
float sb_fft_x(float hz) {
    return log(hz / 20.0) / log(1000.0);
}

// Bar i's edges as fft arguments.
vec2 sb_bar_span(int i, int n) {
    float l0 = log(SB_F_LO), l1 = log(SB_F_HI);
    float a = exp(mix(l0, l1, float(i) / float(n)));
    float b = exp(mix(l0, l1, float(i + 1) / float(n)));
    return vec2(sb_fft_x(a), sb_fft_x(b));
}

// Bar i's level in dB (relative), with a +4.5 dB/octave tilt about 1 kHz so a typical mix reads level across the bars.
// The engine's bins are sqrt(6 * magnitude): magnitude dB = 40 log10(v) - 15.6.
float sb_bar_db(int i, int n, float t) {
    vec2 sp = sb_bar_span(i, n);
    float v = 0.0;
    for (int k = 0; k < 6; k++) {
        float x = mix(sp.x, sp.y, (float(k) + 0.5) / 6.0);
        v = max(v, stvis_fft(x, t));
    }
    float db = 40.0 * log(max(v, 1e-4)) / log(10.0) - 15.6;
    float fc = exp(mix(log(SB_F_LO), log(SB_F_HI), (float(i) + 0.5) / float(n)));
    return db + 4.5 * log2(fc / 1000.0);
}
