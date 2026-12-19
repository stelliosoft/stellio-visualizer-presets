in vec2 v_uv;
out vec4 frag_color;

#include "shaders/common.glsl"

// levels: texel i < 48, r = the level 0..1 of a log band from 30 Hz to 16 kHz, quick up, slow down

#define EB_LO_HZ 30.0
#define EB_HI_HZ 16000.0

float eb_bin(float hz) { return clamp(log(hz / 20.0) / log(1000.0), 0.0, 1.0); }

void main() {
    int i = int(gl_FragCoord.x);
    if (i >= EB_POINTS || u_frame < 1.0) { frag_color = vec4(0.0); return; }
    float f0 = EB_LO_HZ * pow(EB_HI_HZ / EB_LO_HZ, float(i) / float(EB_POINTS));
    float f1 = EB_LO_HZ * pow(EB_HI_HZ / EB_LO_HZ, float(i + 1) / float(EB_POINTS));
    float v = 0.0;
    for (int k = 0; k < 4; k++) {
        float hz = f0 * pow(f1 / f0, (float(k) + 0.5) / 4.0);
        v = max(v, stvis_fft(eb_bin(hz), 0.03));
    }
    // the texture holds sqrt(peak * 6): back to dB, +3 dB/oct so the treble stands as tall as the bass
    float peak = v * v / 6.0;
    float db = 20.0 * log(peak + 1e-6) / log(10.0) + 3.0 * log2(sqrt(f0 * f1) / 1000.0);
    float level = u_is_playing > 0.5 ? clamp((db + 57.0) / 42.0, 0.0, 1.0) : 0.0;
    float prev = stvis_fetch(u_pass_0, ivec2(i, 0)).r;
    if (!(prev >= 0.0 && prev <= 1.0)) prev = 0.0;
    float dt = clamp(u_dt, 0.0, 0.1);
    float keep = exp(-dt / (level > prev ? 0.05 : 0.22));
    frag_color = vec4(level + (prev - level) * keep, 0.0, 0.0, 1.0);
}
