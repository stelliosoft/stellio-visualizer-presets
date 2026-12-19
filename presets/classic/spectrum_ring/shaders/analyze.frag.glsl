#include "shaders/ring_common.glsl"
#include "shaders/accent.glsl"
in vec2 v_uv;
out vec4 frag_color;

// Bar i's edge on the log axis: warped so the low bars are wider (an FFT bin there spans several plain log bars)
float bar_x(float i) { return mix(F_LO, F_HI, pow(i / float(BARS), 0.8)); }

// One bar's raw spectrum level: the loudest of its log bins, tilted up toward the highs (music falls ~4 dB per octave)
float bar_raw(int i) {
    float x0 = bar_x(float(i)), x1 = bar_x(float(i + 1));
    float v = 0.0;
    for (int k = 0; k < 4; k++) v = max(v, stvis_fft(mix(x0, x1, (float(k) + 0.5) / 4.0), 0.0));
    float oct = (0.5 * (x0 + x1)) * 9.97;   // octaves above 20 Hz
    // +3.6 dB/oct overall, +2 dB/oct more above 2 kHz (hats, cymbals); the level is a sqrt magnitude, so 0.1 here is 0.6 dB
    return v * exp2(oct * 0.30 + max(oct - 6.64, 0.0) * 0.17);
}

void main() {
    int i = int(gl_FragCoord.x);
    float dt = clamp(u_dt, 0.001, 0.05);
    if (i > BARS) {
        vec4 accent = accent_ease(stvis_fetch(u_pass_0, ivec2(BARS + 1, 0)), dt, u_frame < 1.0);
        if (i > BARS + 1) accent.rgb = accent_shade(accent.rgb, i == BARS + 2 ? 0.10 : 0.75);
        frag_color = accent;
        return;
    }
    vec4 g = stvis_fetch(u_pass_0, ivec2(BARS, 0));
    if (!(g.r >= 0.0 && g.r < 100.0)) g = vec4(0.0);
    if (i >= BARS) {
        float m = 0.0;
        for (int k = 0; k < BARS; k++) m = max(m, stvis_fetch(u_pass_0, ivec2(k, 0)).b);
        float peak = max(max(m, g.r * exp(-dt / 6.0)), 0.08);
        float lowEnd = 0.0;
        for (int k = 0; k < 8; k++) lowEnd += stvis_fetch(u_pass_0, ivec2(k, 0)).r;
        lowEnd /= 8.0;
        float all = 0.0;
        for (int k = 0; k < BARS; k += 4) all += stvis_fetch(u_pass_0, ivec2(k, 0)).r;
        all /= float(BARS / 4);
        vec4 o = vec4(peak, mix(g.g, lowEnd, 1.0 - exp(-dt / 0.12)), mix(g.b, all, 1.0 - exp(-dt / 0.25)), 0.0);
        if (!(o.r < 100.0 && o.g < 100.0 && o.b < 100.0)) o = vec4(0.08, 0.0, 0.0, 0.0);
        frag_color = o;
        return;
    }
    vec4 p = stvis_fetch(u_pass_0, ivec2(i, 0));
    if (!(p.r >= 0.0 && p.r < 100.0 && p.g < 100.0 && p.a < 100.0)) p = vec4(0.0);
    // light smoothing across neighbours, stronger at the lows: each bar keeps its own height, the outline stays a curve
    float sw = mix(0.16, 0.05, float(i) / float(BARS));
    float raw = bar_raw(i) * (1.0 - 2.0 * sw) + (bar_raw(max(i - 1, 0)) + bar_raw(min(i + 1, BARS - 1))) * sw;
    float own = max(raw, p.b * exp(-dt / 5.0));
    // gain from the global peak and the bar's own, about evenly: quiet bands lift, a loud band keeps its lead
    float n = raw / max(pow(max(own, 0.004), 0.45) * pow(max(g.r, 0.08), 0.55), 0.02);
    // each halving of the sqrt level is 12 dB of magnitude
    float target = clamp(1.0 + log2(max(n, 1e-4)) / 2.9, 0.0, 1.0);   // 35 dB shown
    target = 0.97 * pow(target, 1.15);   // quiet bands sink to the base; a bar touches the top only on its loudest
    target *= smoothstep(0.0005, 0.004, raw);   // silence draws nothing
    float lvl = p.r;
    if (target > lvl) lvl = mix(lvl, target, 1.0 - exp(-dt / 0.018));
    else lvl = max(target, lvl - dt * (0.7 + 1.8 * lvl));   // smooth, faster from the top
    float cap = p.g, since = p.a + dt;
    if (lvl >= cap) { cap = lvl; since = 0.0; }
    else if (since > 0.3) cap = max(lvl, cap - dt * 10.0 * (since - 0.3));   // hold 0.3 s, then fall with gravity
    cap = min(cap, lvl + 0.09);   // the cap never floats far from its bar
    frag_color = vec4(lvl, cap, own, min(since, 10.0));
}
