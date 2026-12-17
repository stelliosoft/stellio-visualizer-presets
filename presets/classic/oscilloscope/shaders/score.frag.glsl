// Sweep lock: texel c scores the sweep start cand_start(c) by how well the sweep's shape matches the last frame's
// (normalised cross-correlation over REFN points) plus a small bonus for a rising zero crossing (it decides when nothing matches) of the low-passed signal,
// so successive sweeps land on the same phase and the afterglow stacks into one trace. reads: info:prev, audio.
#include "shaders/common.glsl"
in vec2 v_uv;
out vec4 frag_color;

void main() {
    float c = floor(gl_FragCoord.x);
    float a0 = cand_start(c);
    vec4 inf = stvis_fetch(u_pass_0, ivec2(0, 0));
    float m = inf.y;
    float sxr = 0.0, sxx = 0.0, srr = 0.0;
    for (int k = 0; k < int(REFN); k++) {
        float x = timeline_lp(a0 + (float(k) + 0.5) * SWEEP / REFN) - m;
        float r = stvis_fetch(u_pass_0, ivec2(8 + k, 0)).x;
        sxr += x * r; sxx += x * x; srr += r * r;
    }
    float ncc = srr > 1e-6 ? sxr / sqrt(sxx * srr + 1e-9) : 0.0;
    float l0 = timeline_lp(a0) - m;
    float slope = timeline_lp(a0 + 12.0) - timeline_lp(a0 - 12.0);
    float rms = sqrt(sxx / REFN) + 1e-4;
    float trig = exp(-abs(l0) / (0.15 * rms)) * step(0.0, slope);
    frag_color = vec4(ncc + 0.1 * trig, ncc, 0.0, 1.0);
}
