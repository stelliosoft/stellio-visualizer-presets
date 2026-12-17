in vec2 v_uv;
out vec4 frag_color;

#include "shaders/common.glsl"

// levels: one texel per bar, kept across frames (levels:prev).
// texel i < 64  r bar height 0..1 (rises at once, falls smoothly)
//               g peak-hold cap height 0..1
//               b seconds since the cap was last pushed up (it holds, then falls with gravity)
//               a the bar's own slow level, dB (4 s): half of its gap to the bars' mean is evened out, so a mix
//                 thin in the mids still moves the middle bars
// texel 64      r auto-gain: the loudest evened bar's dB, held and released 4 dB/s
//               g the mean of the bars' slow levels
#define SB_RANGE 34.0      // dB shown from the floor to the top
#define SB_EVEN 0.3        // share of a bar's slow gap to the mean that is evened out
#define SB_HOLD 0.30       // s a cap rests before it falls
#define SB_GRAVITY 10.0    // cap fall acceleration, heights/s^2

bool sb_sane(float x) { return x > -200.0 && x < 100.0; }

void main() {
    int i = int(gl_FragCoord.x);
    int n = sb_bar_count();
    float dt = clamp(u_dt, 0.001, 0.05);
    float ahead = 0.05;   // look-ahead: the 43 ms FFT window lags an onset, and a frame or two of render latency
    bool first = u_frame < 1.0;
    vec4 st = stvis_fetch(u_pass_0, ivec2(SB_STATE, 0));
    float agc = st.r, mall = st.g;
    if (first || !sb_sane(agc) || !sb_sane(mall)) { agc = -22.0; mall = -40.0; }

    if (i >= SB_STATE) {
        float loud = -120.0, sum = 0.0;
        for (int b = 0; b < 64; b++) {
            if (b >= n) break;
            float raw = sb_bar_db(b, n, ahead);
            float m = stvis_fetch(u_pass_0, ivec2(b, 0)).a;
            if (first || !sb_sane(m)) m = raw;
            sum += m;
            loud = max(loud, raw - SB_EVEN * (m - mall));
        }
        agc = max(max(loud, agc - 4.0 * dt), -46.0);
        frag_color = vec4(agc, sum / float(n), 0.0, 1.0);
        return;
    }
    if (i >= n) { frag_color = vec4(0.0); return; }

    vec4 prev = stvis_fetch(u_pass_0, ivec2(i, 0));
    float raw = sb_bar_db(i, n, ahead);
    if (first || !(prev.r < 4.0 && prev.g < 4.0 && prev.b < 100.0 && sb_sane(prev.a))) prev = vec4(0.0, 0.0, 0.0, raw);
    prev.rgb = max(prev.rgb, vec3(0.0));

    float mean = mix(prev.a, max(raw, -90.0), 1.0 - exp(-dt / 4.0));
    float target = clamp((raw - SB_EVEN * (prev.a - mall) - (agc - SB_RANGE)) / SB_RANGE, 0.0, 1.0);
    // soft knee: the loudest hits reach ~90 % of the height, the top row lights only on the rarest peaks
    if (target > 0.75) target = 0.75 + 0.25 * (1.0 - exp(-(target - 0.75) / 0.25));
    target *= step(0.5, u_is_playing);

    float h = prev.r;
    if (target > h) h = target;
    else h = max(target, h - dt * (0.30 + 1.7 * h));

    float peak = prev.g, age = prev.b + dt;
    if (h >= peak) { peak = h; age = 0.0; }
    else if (age > SB_HOLD) peak = max(h, peak - dt * SB_GRAVITY * (age - SB_HOLD));

    frag_color = vec4(h, peak, min(age, 10.0), mean);
}
