// The snow. One flake in sixteen comes down on the letters (or paused cover), two in sixteen are crumbs falling off
// leaving letters, dissolving cover, or slipping gently off snow caps; the rest falls calmly through the night.
#include "shaders/common.glsl"
struct Flake { vec4 at; vec4 go; }; // at: x, y, light 0..1, size    go: velocity (screen heights a second), seconds left, of how many
stvis_buffer(0, Flake, flakes);

float rnd(uint a, uint b) { uint v = a * 747796405u + b * 2891336453u + 1u; v = ((v >> ((v >> 28u) + 4u)) ^ v) * 277803737u; v = (v >> 22u) ^ v; v = v * 747796405u + 2891336453u; v = ((v >> ((v >> 28u) + 4u)) ^ v) * 277803737u; return float(((v >> 22u) ^ v) >> 8u) / 16777216.0; }

vec2 air(vec2 q, float t) {
    float s = u_track_seed * 40.0;
    vec2 v = vec2(sin(q.y * 5.1 + t * 0.23 + s) + 0.6 * sin(q.y * 9.7 - q.x * 3.0 + t * 0.31 + s * 1.7),
                  0.7 * sin(q.x * 6.3 + t * 0.19 + s * 2.3) + 0.4 * sin(q.x * 11.0 + q.y * 4.0 - t * 0.27));
    return 0.0085 * v + vec2(side() * (0.014 + 0.010 * sin(t * 0.13 + s)), 0.0);
}

void main() {
    if (stvis_thread_id >= uint(u_count)) return;
    uint id = stvis_thread_id, salt = uint(u_frame) * 16u;
    uint lane = id & 15u;
    uint kind = lane == 0u ? 0u : (lane <= 4u ? 1u : 2u); // 0 settles on letters, 1 falls off letters/cover, 2 ambient
    Flake s = flakes[id];
    float t = mod(u_time, 4096.0);
    vec4 s2 = stvis_fetch(u_pass_2, ivec2(2, 0));
    float rm = u_reduce_motion > 0.5 ? 0.5 : 1.0;
    float live = s2.x * rm;
    float fall_spd = s2.y * rm;
    float dt_amb = clamp(u_dt, 0.001, 0.05) * live;
    float dt_fall = clamp(u_dt, 0.001, 0.05) * fall_spd;
    float A = aspect(), blow = stvis_param(1);
    bool first = u_frame < 2.0;
    if (first) s = Flake(vec4(0.0), vec4(0.0));

    if (kind < 2u) {
        s.go.z -= (kind == 1u ? dt_fall : dt_amb);
        if (s.go.z <= 0.0) {
            s.at.z = 0.0;
            vec4 wb = word_box(), cb = cover_box();
            vec2 blo = min(wb.xy, cb.xy), bsz = max(wb.xy + wb.zw, cb.xy + cb.zw) - blo;
            for (uint k = 0u; k < 6u; k++) {
                vec2 p = blo + bsz * vec2(rnd(id, salt + 2u * k), rnd(id, salt + 2u * k + 1u));
                float r1 = rnd(id, salt + 12u), r2 = rnd(id, salt + 13u), r3 = rnd(id, salt + 14u);
                if (kind == 0u) {
                    vec4 e = stvis_sample_target(u_pass_0, p);
                    if (e.r <= 0.0 || e.g > 0.0 || r3 > stvis_param(0)) continue;
                    float life = 1.8 + 3.4 * r1;
                    s.at = vec4(p + vec2(0.0, 0.5 * e.r), 1.0, 0.0007 + 0.0012 * r2 * r2);
                    s.go = vec4(side() * (0.012 + 0.014 * r3) * blow, -(0.050 + 0.035 * r2), life + 0.35, life + 0.35);
                } else {
                    vec4 l = stvis_sample_target(u_pass_1, p);
                    if (l.r >= 0.16 && l.g <= 0.65) {
                        // Crumbs & flakes streaming from leaving letters or dissolving cover at varied fall speeds
                        float life = 0.85 + 1.25 * r1;
                        s.at = vec4(p, 0.92, 0.0007 + 0.0017 * r2 * r2);
                        s.go = vec4((r3 - 0.5) * 0.095 + side() * 0.032, -0.08 - 0.22 * r2, life, life);
                    } else if (r3 < 0.09) {
                        // Occasional tiny snow grains slipping gently off resting letter snow caps
                        vec4 e = stvis_sample_target(u_pass_0, p);
                        if (e.r <= 0.002 || e.g > 0.0) continue;
                        float life = 0.65 + 0.95 * r1;
                        s.at = vec4(p - vec2(0.0, 0.25 * e.r), 0.65, 0.00045 + 0.00075 * r2 * r2);
                        s.go = vec4((r2 - 0.5) * 0.02 + side() * 0.008, -0.025 - 0.045 * r1, life, life);
                    } else {
                        continue;
                    }
                }
                break;
            }
        } else if (kind == 1u) {
            s.go.xy += (vec2(s.go.x * 0.55 + side() * 0.018 * blow, -0.32) - s.go.xy) * (1.0 - exp(-dt_fall * 2.2));
            s.at.xy += s.go.xy / vec2(A, 1.0) * dt_fall;
        }
    } else {
        // depth: 0 far .. 1 at the glass; few are near, a handful out of focus
        float d = rnd(id, 7u), near = smoothstep(0.991, 1.0, d), r = rnd(id, 8u);
        float m = 0.03;
        if (first || s.at.w == 0.0) { s.at.xy = vec2(rnd(id, 11u), rnd(id, 12u)); s.at.z = 0.0; }
        s.at.w = mix(0.00060, 0.0028, d * d) * (0.8 + 0.5 * r) + 0.0014 * smoothstep(0.86, 0.985, d) + 0.0110 * near * (0.35 + r);
        float turn = 6.2832 * rnd(id, 13u) + t * (0.7 + 0.9 * rnd(id, 15u)), deep = 0.35 + 0.65 * d + 0.7 * near;
        vec2 v = air(s.at.xy * vec2(A, 1.0) + 0.25 * r, t) * blow + vec2(0.0045 * sin(turn), 0.0025 * sin(turn * 1.7));
        v.y -= 0.045 + 0.030 * r;
        s.go = vec4(v * deep, 0.0, 0.0);
        s.at.xy += s.go.xy / vec2(A, 1.0) * dt_amb;
        vec2 e = vec2(m / A, m), span = 1.0 + 2.0 * e;
        s.at.xy = mod(s.at.xy + e, span) - e;
        float share = stvis_param(0) * (0.42 + 0.45 * stvis_fetch(u_pass_2, ivec2(5, 0)).x), on = step(rnd(id, 14u), share);
        float light = on * mix(0.20, 0.85, d) * mix(1.0, 0.075, near) * (0.88 + 0.12 * sin(turn * 1.3));
        s.at.z = first ? light : s.at.z + (light - s.at.z) * (1.0 - exp(-clamp(u_dt, 0.001, 0.05) / 1.2));
    }
    flakes[id] = s;
}
