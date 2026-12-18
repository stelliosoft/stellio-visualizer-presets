#include "shaders/common.glsl"
// Dust: fine powder the wind takes off the cover's edges while playing, more with the highs; a cloud of it in the
// play shatter.
struct Mote {
    vec4 a;   // pos.xy (cu), vel.xy (cu/s)
    vec4 b;   // life left (s), life (s), seed, 0
};
stvis_buffer(0, Mote, motes);

void main() {
    uint i = stvis_thread_id;
    if (float(i) >= u_count) return;
    vec4 box = coverBox(u_resolution);
    float A = box.z / max(box.w, 1.0);
    vec4 d0 = stvis_fetch(u_pass_0, ivec2(0, 0));
    vec4 big = stvis_fetch(u_pass_0, ivec2(2, 0));
    float dt = clamp(u_dt, 0.001, 0.05);
    float wind = clamp(stvis_param(2), 0.0, 2.0);
    Mote m = motes[i];
    m.b.x -= dt;
    if (m.b.x <= 0.0) {
        // respawn odds per second: the highs lift dust off the edges; the play shatter throws a cloud
        uint salt = uint(u_frame) * 7919u;
        float shatter = big.x < 1.2 ? 1.0 - big.x / 1.2 : 0.0;
        float rate = (0.15 + 1.2 * d0.z * d0.z) * clamp(u_is_playing, 0.0, 1.0) + 25.0 * shatter;
        if (h01(i, salt) > rate * dt * 0.12) { m.b.x = 0.0; m.b.y = 1.0; motes[i] = m; return; }
        float s = h01(i, salt + 1u);
        vec2 p;
        if (shatter > 0.0 && h01(i, salt + 2u) < 0.8) {
            p = vec2(h01(i, salt + 3u), h01(i, salt + 4u) / A);
        } else {
            // a point on the top or the lee (right) edge, where the wind takes the powder off
            float e = h01(i, salt + 3u);
            float t = h01(i, salt + 4u);
            // a cover filling the surface (Cover placement) sheds it from just inside its top and lee edges
            bool full = box.y + box.w > u_resolution.y - 2.0;
            float inset = full ? (0.004 + 0.05 * h01(i, salt + 9u)) : -0.004;
            p = e < 0.65 ? vec2(t, (1.0 - inset) / A) : vec2(1.0 - inset, t / A);
        }
        vec2 v = vec2(0.05 + 0.1 * s, 0.03 + 0.06 * h01(i, salt + 5u)) * (0.6 + wind);
        if (shatter > 0.0) v += (vec2(h01(i, salt + 6u), h01(i, salt + 7u)) - 0.5) * 0.6 * shatter;
        float life = 1.5 + 2.5 * h01(i, salt + 8u);
        m.a = vec4(p, v);
        m.b = vec4(life, life, s, 0.0);
    } else {
        vec2 p = m.a.xy, v = m.a.zw;
        float ph = m.b.z * 6.283 + u_time * (0.7 + m.b.z);
        vec2 acc = vec2(0.12 * wind * (0.5 + d0.z), 0.015) + 0.08 * vec2(sin(ph), cos(ph * 1.3)) * (0.5 + d0.y);
        v += (acc - v * 0.9) * dt;
        p += v * dt;
        m.a = vec4(p, v);
    }
    motes[i] = m;
}
