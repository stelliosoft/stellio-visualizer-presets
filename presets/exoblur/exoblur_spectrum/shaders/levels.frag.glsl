in vec2 v_uv;
out vec4 frag_color;

#include "shaders/common.glsl"

// levels: texel i < n, r = band i's level 0..1 as SpectrumAnalyzer.analyze gives it. Its input was BASS's 2048-point
// FFT at the track's rate (44.1 kHz taken here: the frame block has no sample rate), a band the mean power of its
// FFT bins; here each bin's magnitude is read back from the audio texture's log bins.

#define EB_BIN_HZ (44100.0 / 2048.0)
#define EB_TOP_HZ 20000.0
#define EB_AUD_GAIN 6.0         // stvis_audio.c AUD_GAIN: a texel holds sqrt(peak * 6)
#define EB_ROW_HZ 120.0
#define EB_FALL 0.15351828      // 1 - exp(-(1 / 120) / 0.050): stvis_audio.c's fall per row (AUD_FFT_TAU)
#define EB_ATTACK 0.64708167    // 1 - exp(-(1 / 120) / 0.008): its rise (AUD_ATTACK_TAU)
#define EB_AHEAD 6.0            // rows: BASS's window starts at what is heard and ends 2048 samples (5.6 rows) later

// SpectrumAnalyzer fillEdges: half the bands linear from 20 Hz (at least one FFT bin each), the rest log to the top.
float eb_edge(int i, int n) {
    int hb = n / 2;
    float st = hb == 0 ? 0.0 : min(max(1000.0 / float(hb), EB_BIN_HZ), (EB_TOP_HZ - 20.0) / float(n));
    if (i <= hb) return 20.0 + float(i) * st;
    if (i >= n) return EB_TOP_HZ;
    float from = 20.0 + float(hb) * st;
    return from * pow(EB_TOP_HZ / from, float(i - hb) / float(n - hb));
}

// A log bin's raw row value at row offset EB_AHEAD, its one-row smoothing undone (x_r = x_{r-1} + (t - x_{r-1}) a)
float eb_raw(int j) {
    float b = float(j) / 255.0;
    float x0 = stvis_fft(b, (EB_AHEAD - 1.0) / EB_ROW_HZ);
    float x1 = stvis_fft(b, EB_AHEAD / EB_ROW_HZ);
    return max(x0 + (x1 - x0) / (x1 > x0 ? EB_ATTACK : EB_FALL), 0.0);
}

// The FFT power at f Hz: the log bins either side of f, power interpolated
float eb_power_at(float f) {
    float u = 256.0 * log(f / 20.0) / log(EB_TOP_HZ / 20.0) - 0.5;
    u = clamp(u, 0.0, 255.0);
    int j0 = int(floor(u));
    int j1 = min(j0 + 1, 255);
    float t = u - float(j0);
    float m0 = eb_raw(j0), m1 = eb_raw(j1);
    m0 = m0 * m0 / EB_AUD_GAIN;
    m1 = m1 * m1 / EB_AUD_GAIN;
    return mix(m0 * m0, m1 * m1, t);
}

void main() {
    int i = int(gl_FragCoord.x);
    EbBars bars = eb_bars();
    int n = bars.n;
    if (i >= n || u_frame < 1.0) { frag_color = vec4(0.0); return; }

    float level = 0.0;
    if (u_is_playing > 0.5) {
        float e0 = eb_edge(i, n), e1 = eb_edge(i + 1, n);
        int lo = clamp(int(ceil(e0 / EB_BIN_HZ)), 1, 1023);
        int hi = max(clamp(int(ceil(e1 / EB_BIN_HZ)), 1, 1024), lo + 1);
        float power = 0.0;
        for (int k = lo; k < hi; k++) power += eb_power_at(float(k) * EB_BIN_HZ);
        power /= float(hi - lo);
        float centre = sqrt(e0 * e1);
        float octave = log2(centre / 1000.0);
        // tilt 3 dB/oct from the middle edge (SpectrumConfig.tiltDbPerOctave), then the fitted read-back bias:
        // the log bins hold a peak over their half bins, BASS a plain bin
        float db = 10.0 * log(power + 1e-12) / log(10.0) + 3.0 * log2(centre / eb_edge(n / 2, n))
            - 1.408 - 0.512 * min(octave, 0.0) - 1.098 * max(octave, 0.0);
        // sensitivity 0.5: gain 7.5 dB, range 42.5 dB; the bass bands (to 90 Hz) gain 2.25 dB, range 37 dB
        bool bass = i == 0 || e1 <= 90.0;
        float top = bass ? -18.75 : -24.0;
        float span = bass ? 37.0 : 42.5;
        level = clamp((db - top + span) / span, 0.0, 1.0);
    }
    float prev = stvis_fetch(u_pass_0, ivec2(i, 0)).r;
    if (!(prev >= 0.0 && prev <= 1.0)) prev = 0.0;
    float keep = exp(-clamp(u_dt, 0.0, 0.1) / 0.047);   // rise and fall 0.047 s
    frag_color = vec4(level + (prev - level) * keep, 0.0, 0.0, 1.0);
}
