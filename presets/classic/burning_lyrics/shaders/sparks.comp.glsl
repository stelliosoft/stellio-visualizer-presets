// Sparks: torn off whatever burns, carried by the same air as the flames
#include "shaders/common.glsl"
#include "shaders/flow.glsl"
struct Spark { vec4 at; vec4 go; }; // at: x, y, life 1..0, size    go: velocity (screen heights a second), colour key, how long it lives
stvis_buffer(0, Spark, sparks);

float rnd(uint a, uint b) { uint v = a * 747796405u + b * 2891336453u + 1u; v = ((v >> ((v >> 28u) + 4u)) ^ v) * 277803737u; v = (v >> 22u) ^ v; v = v * 747796405u + 2891336453u; v = ((v >> ((v >> 28u) + 4u)) ^ v) * 277803737u; return float(((v >> 22u) ^ v) >> 8u) / 16777216.0; }

void main() {
    if (stvis_thread_id >= uint(u_count)) return;
    uint id = stvis_thread_id, f = uint(u_frame);
    Spark s = sparks[id];
    float dt = clamp(u_dt, 0.001, 0.05);
    vec4 high = stvis_fetch(u_pass_2, ivec2(3, 0)), s8 = stvis_fetch(u_pass_2, ivec2(8, 0)), kind = stvis_fetch(u_pass_2, ivec2(7, 0));
    float way = stvis_fetch(u_pass_2, ivec2(9, 0)).z;
    if (u_frame < 2.0) s = Spark(vec4(0.0), vec4(0.0));
    if (id >= 1024u) { sparks[id] = Spark(vec4(0.0), vec4(0.0)); return; } // 1024 at Balanced as at High
    if (s.at.z <= 0.0) {
        uint salt = f * 8u;
        vec2 p = vec2(rnd(id, salt), rnd(id, salt + 1u));
        float hot = stvis_sample_target(u_pass_3, p).r;
        vec4 ink = stvis_sample_target(u_pass_1, p);
        float young = ink.r > 0.4 && ink.g > 0.0 && ink.g < 1.2 ? 1.0 : 0.0;
        float chance = (smoothstep(0.35, 1.0, hot) * (0.02 + 1.8 * high.x * high.x + 0.5 * u_beat_impulse) + young * (0.10 + 0.6 * high.x * high.x) + step(0.75, abs(ink.a)) * ink.r * 0.6) * 5.0 * dt * stvis_param(2);
        if (rnd(id, salt + 2u) < chance) {
            float big = rnd(id, salt + 3u);
            s.at = vec4(p, 1.0, 0.0009 + 0.0034 * big * big * big * big);
            s.go = vec4((rnd(id, salt + 4u) - 0.5) * 0.35, (0.10 + 0.35 * rnd(id, salt + 5u)) * sign(drive(way, p).y + 0.01), kind.x, mix(0.5, 2.0, rnd(id, salt + 6u)));
        }
    } else {
        if (kind.x < 0.5) s.go.z = 0.0;
        vec2 v = stvis_sample_target(u_pass_0, s.at.xy).yz;
        float ph = float(id) * 2.4 + u_time * 7.0;
        s.go.xy += (v * 1.1 + vec2(0.06 * sin(ph), 0.05 * cos(ph * 0.7)) + drive(way, s.at.xy) * (way > 1.5 && way < 2.5 ? 0.28 : 0.10) - s.go.xy) * (1.0 - exp(-dt * 3.0));
        s.at.xy += to_uv(s.go.xy) * dt;
        s.at.z -= dt / s.go.w * mix(2.0, 1.0, s8.z);
        if (abs(s.at.y - 0.5) > 0.55 || abs(s.at.x - 0.5) > 0.55) s.at.z = 0.0;
    }
    sparks[id] = s;
}
