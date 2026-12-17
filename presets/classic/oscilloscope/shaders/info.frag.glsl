// texel 0: sweep start a0 (the best-scored lock candidate), DC mean, peak deviation, its shape match (-1..1); texel 4: state (last row, level
// scale, centroid, init); texel 6: held peak, smoothed RMS; texel 5: rows new this frame; texels 8..39: the sweep's low-passed shape, the next lock's
// reference. reads: info:prev, score, audio.
#include "shaders/common.glsl"
in vec2 v_uv;
out vec4 frag_color;

// argmax of the scores, refined by a parabola through its neighbours
float best_start(out float match) {
    float bs = -1e9, bc = 0.5 * CANDS;
    match = 0.0;
    for (int c = 0; c < int(CANDS); c++) {
        vec4 v = stvis_fetch(u_pass_1, ivec2(c, 0));
        if (v.x > bs) { bs = v.x; bc = float(c); match = v.y; }
    }
    float off = 0.0;
    if (bc > 0.5 && bc < CANDS - 1.5) {
        float l = stvis_fetch(u_pass_1, ivec2(int(bc) - 1, 0)).x;
        float r = stvis_fetch(u_pass_1, ivec2(int(bc) + 1, 0)).x;
        float den = l - 2.0 * bs + r;
        if (den < -1e-5) off = clamp(0.5 * (l - r) / den, -0.5, 0.5);
    }
    return cand_start(bc + off);
}

void main() {
    int ix = int(gl_FragCoord.x);
    vec4 st = stvis_fetch(u_pass_0, ivec2(4, 0));
    float total = max(u_audio_ring.y, 1.0);
    float now_row = u_audio_ring.x;
    bool init = st.w > 0.5;
    float dt = clamp(u_dt, 0.0, 0.1);

    if (ix == 0 || ix == 4 || ix == 6) {
        // DC and peak over the rows the sweep and its search span cover (rows 0..4), every 2nd sample
        float m = 0.0;
        for (int j = 0; j < 5; j++)
            for (int i = 0; i < 256; i += 4) m += row_sample(float(i) + 0.5, float(j));
        m /= 320.0;
        float pk = 0.0, e2 = 0.0;
        for (int j = 0; j < 5; j++)
            for (int i = 0; i < 256; i += 2) { float d = row_sample(float(i), float(j)) - m; pk = max(pk, abs(d)); e2 += d * d; }
        float rms = sqrt(e2 / 640.0);
        // level: the peak held (instant rise, 0.7 s fall) and the RMS (0.25 s rise, 0.8 s fall); the scale follows the
        // larger of 1.6 x RMS and 0.36 x peak, so normal passages fill ~70% of the height and peaks ride the soft knee
        vec4 lv = stvis_fetch(u_pass_0, ivec2(6, 0));
        float ph = (!init || lv.x <= 0.0) ? pk : (pk > lv.x ? pk : lv.x * exp(-dt / 0.7));
        float rs = (!init || lv.y <= 0.0) ? rms : mix(lv.y, rms, 1.0 - exp(-dt / (rms > lv.y ? 0.25 : 0.8)));
        if (ix == 0) {
            float match;
            float a0 = best_start(match);
            frag_color = vec4(a0, m, pk, match);
        } else if (ix == 6) {
            frag_color = vec4(ph, rs, 0.0, 1.0);
        } else {
            float g = max(max(1.6 * rs, 0.36 * ph), 0.02);
            float num = 0.0, den = 1e-6;
            for (int b = 0; b < 256; b += 4) {
                float a = stvis_fft(float(b) / 255.0, 0.0);
                float pw = a * a;
                num += pw * float(b) / 255.0;
                den += pw;
            }
            float c = num / den;
            float cs = init ? mix(st.z, c, 1.0 - exp(-dt / 0.12)) : c;
            frag_color = vec4(now_row, g, cs, 1.0);
        }
    } else if (ix >= 8 && ix < 8 + int(REFN)) {
        float m = stvis_fetch(u_pass_0, ivec2(0, 0)).y;
        float match;
        float a0 = best_start(match);
        frag_color = vec4(timeline_lp(a0 + (float(ix - 8) + 0.5) * SWEEP / REFN) - m, 0.0, 0.0, 1.0);
    } else if (ix == 5) {
        float n_new = init ? mod(now_row - st.x + total, total) : 1.0;
        frag_color = vec4(n_new, 0.0, 0.0, 1.0);
    } else {
        frag_color = vec4(0.0);
    }
}
