// Trace table: column c of the sweep -> (lo, hi) of the timeline over the column's span, DC removed, averaged over
// ~50 ms of locked sweeps (a scope's Average mode): the periodic part holds still, shape changes morph instead of
// jumping. reads: trace:prev, info, audio.
#include "shaders/common.glsl"
in vec2 v_uv;
out vec4 frag_color;

void main() {
    vec4 inf = stvis_fetch(u_pass_1, ivec2(0, 0));
    vec4 st = stvis_fetch(u_pass_1, ivec2(4, 0));
    float s = SWEEP / TABLE;
    float a = inf.x + (floor(gl_FragCoord.x) ) * s;
    // a [1 4 6 4 1] smoothing (~6 kHz) so the treble draws as a fine clean ripple, not hash
    float t0 = timeline_declip(a - 2.0), t1 = timeline_declip(a - 1.0), t2 = timeline_declip(a);
    float t3 = timeline_declip(a + 1.0), t4 = timeline_declip(a + 2.0), t5 = timeline_declip(a + 3.0);
    float v0 = (t0 + 4.0 * t1 + 6.0 * t2 + 4.0 * t3 + t4) / 16.0;
    float v1 = mix(v0, (t1 + 4.0 * t2 + 6.0 * t3 + 4.0 * t4 + t5) / 16.0, s);
    float v2 = 0.5 * (v0 + v1);
    float lo = min(v0, min(v1, v2)) - inf.y;
    float hi = max(v0, max(v1, v2)) - inf.y;
    vec2 prev = stvis_fetch(u_pass_0, ivec2(int(gl_FragCoord.x), 0)).xy;
    float k = st.w > 0.5 ? 1.0 - exp(-clamp(u_dt, 0.0, 0.1) / 0.05) : 1.0;
    vec2 e = mix(prev, vec2(lo, hi), k);
    frag_color = vec4(min(e.x, e.y), max(e.x, e.y), 0.0, 1.0);
}
