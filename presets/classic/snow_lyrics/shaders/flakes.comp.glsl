// The snow. Three in five fly with the words: into the letters as they gather, off them as the wind takes them, off the sung
// ones on a beat. The rest fall through the whole screen at three depths and more, carried by the same air as the powder
#include "shaders/common.glsl"
#include "shaders/flow.glsl"
struct Flake { vec4 at; vec4 go; }; // at: x, y, light 0..1, size    go: velocity (screen heights a second), life left, how long it lives (0: it falls)
stvis_buffer(0, Flake, flakes);

float rnd(uint a, uint b) { uint v = a * 747796405u + b * 2891336453u + 1u; v = ((v >> ((v >> 28u) + 4u)) ^ v) * 277803737u; v = (v >> 22u) ^ v; v = v * 747796405u + 2891336453u; v = ((v >> ((v >> 28u) + 4u)) ^ v) * 277803737u; return float(((v >> 22u) ^ v) >> 8u) / 16777216.0; }

void main() {
    if (stvis_thread_id >= uint(u_count)) return;
    uint id = stvis_thread_id, salt = uint(u_frame) * 8u;
    Flake s = flakes[id];
    if (id >= 2048u) { flakes[id] = Flake(vec4(0.0), vec4(0.0)); return; } // 2048 at Balanced as at High
    float dt = clamp(u_dt, 0.001, 0.05), A = aspect();
    bool first = u_frame < 2.0;
    if (first) s = Flake(vec4(0.0), vec4(0.0));
    bool on_words = id % 5u < 3u; // mixed, so a low tier's fewer are both kinds
    if (on_words) {
        if (s.go.z <= 0.0) {
            vec4 b = word_box();
            vec2 p = b.xy + b.zw * vec2(rnd(id, salt), rnd(id, salt + 1u));
            vec4 ink = stvis_sample_target(u_pass_1, p);
            float flag = abs(ink.a);
            s.at.z = 0.0;
            if (ink.r > 0.35 && u_is_playing > 0.5) {
                vec2 off = away(stvis_fetch(u_pass_2, ivec2(9, 0)).z);
                float r1 = rnd(id, salt + 2u), r2 = rnd(id, salt + 3u), r3 = rnd(id, salt + 4u), r4 = rnd(id, salt + 5u);
                float beat = u_beat_impulse * u_beat_impulse, size = 0.0009 + 0.0022 * r3 * r3 * r3;
                if (flag > 0.9) { { // one in nine flies close by, large and soft
                    bool close = id % 9u == 0u;
                    s.at = vec4(p, close ? 0.32 : 0.9, close ? mix(0.007, 0.022, r3 * r3) : size * 1.25);
                    s.go = vec4(off * (0.35 + 1.1 * r1) + (vec2(r2, r4) - 0.5) * vec2(0.55, 0.75), 1.0, mix(1.0, 2.6, r3));
                } }
                else if ((flag > 0.05 && flag < 0.15) || flag > 0.55) { // it ends where a letter is
                    vec2 v = off * (0.25 + 0.5 * r1) + (vec2(r2, r4) - 0.5) * 0.5;
                    s.at = vec4(p - to_uv(v) * 0.30, 0.9, size); s.go = vec4(v, 1.0, -0.30);
                } else if (ink.g > 0.0 && ink.g < 65.0 && r1 < (0.02 + 0.8 * beat) * 6.0 * dt) { s.at = vec4(p, 0.8, size); s.go = vec4(off * 0.10 + (vec2(r2, r4) - 0.5) * 0.12, 1.0, mix(0.6, 1.5, r3)); }
            }
        } else {
            if (s.go.w > 0.0) s.go.xy += (stvis_sample_target(u_pass_0, s.at.xy).yz * 1.2 + vec2(0.0, -0.05) - s.go.xy) * (1.0 - exp(-dt * 2.2));
            if (s.go.w > 0.0) s.go.xy += away(stvis_fetch(u_pass_2, ivec2(9, 0)).z) * (2.2 * dt * u_beat_impulse * u_beat_impulse);
            s.at.xy += to_uv(s.go.xy) * dt;
            s.go.z -= dt / abs(s.go.w);
        }
    } else {
        float k = float(id), d = rnd(id, 7u), near = pow(d, 24.0); // few are near
        float m = 0.05 * near + 0.01;
        first = first || s.at.w == 0.0; // a higher tier brings new ones
        if (first) s.at.xy = vec2(rnd(id, 11u), rnd(id, 12u));
        s.at.w = mix(0.0008, 0.0021, d * d) + 0.0042 * near;
        // each feels the air a little way off, or they would all gather in its streams
        vec2 v = stvis_sample_target(u_pass_0, clamp(s.at.xy + 0.30 * (vec2(rnd(id, 15u), rnd(id, 16u)) - 0.5), 0.01, 0.99)).yz;
        float ph = k * 2.4 + mod(u_time, 1000.0) * (0.8 + 0.9 * rnd(id, 13u)), live = stvis_fetch(u_pass_2, ivec2(8, 0)).z * (u_reduce_motion > 0.5 ? 0.5 : 1.0);
        vec2 want = v * (0.45 + 0.9 * d) * live + away(stvis_fetch(u_pass_2, ivec2(9, 0)).z) * (0.55 * (0.3 + 0.7 * d) * max(stvis_fetch(u_pass_2, ivec2(0, 0)).x - 0.35, 0.0) * live) + (vec2(0.022 * sin(ph), 0.0) - vec2(0.0, 0.035 + 0.085 * d)) * live;
        s.go = vec4(first ? want : s.go.xy + (want - s.go.xy) * (1.0 - exp(-dt * 4.0)), 0.0, 0.0);
        s.at.xy += to_uv(s.go.xy) * dt;
        vec2 span = 1.0 + 2.0 * vec2(m / A, m);
        s.at.xy = mod(s.at.xy + vec2(m / A, m), span) - vec2(m / A, m);
        // the bigger the song, the more of them
        float share = stvis_param(2) * (0.45 + 0.50 * stvis_fetch(u_pass_2, ivec2(5, 0)).x), on = step(rnd(id, 14u), share);
        float want_l = on * mix(0.16, 0.70, d * d) * (1.0 - 0.80 * near);
        s.at.z = first ? want_l : s.at.z + (want_l - s.at.z) * (1.0 - exp(-dt / 0.8));
    }
    flakes[id] = s;
}
