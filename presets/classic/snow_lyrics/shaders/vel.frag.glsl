// The air: carried by itself, driven by the song's wind, which gusts with the bass and the beat, and stirred by eddies the
// mids feed. A real (small) fluid: flakes and powder curl in it by themselves
#include "shaders/common.glsl"
#include "shaders/flow.glsl"
in vec2 v_uv;
flat in vec4 v_push;
flat in float v_turn;
out vec4 frag_color;

vec2 V(vec2 uv) { return stvis_sample_target(u_pass_0, uv).yz; }

void main() {
    if (u_frame < 2.0) { frag_color = vec4(0.0); return; }
    float dt = clamp(u_dt, 0.001, 0.05), still = (u_reduce_motion > 0.5 ? 0.35 : 1.0) * stvis_param(1);
    vec2 px = 1.0 / u_resolution, uv = v_uv, here = V(uv), v = V(uv - to_uv(here) * dt);
    // curl, pushed back where the grid loses it
    float cl = V(uv - vec2(2.0 * px.x, 0.0)).y - here.y, cr = here.y - V(uv + vec2(2.0 * px.x, 0.0)).y;
    float w = (V(uv + vec2(px.x, 0.0)).y - V(uv - vec2(px.x, 0.0)).y) - (V(uv + vec2(0.0, px.y)).x - V(uv - vec2(0.0, px.y)).x);
    v += 2.0 * dt * w * vec2(0.0, sign(cr - cl) * min(abs(cr - cl) * 4.0, 1.0));
    vec2 q = uv * vec2(aspect(), 1.0), blow = wind(v_push.w, uv);
    float t = mod(u_time, 1000.0), live = u_is_playing;
    // gusts are not even over the screen: they pass through it as fronts
    vec3 n1 = stvis_sample_image(u_asset_0, q * 0.55 - blow * 0.8 * t).rgb, n2 = stvis_sample_image(u_asset_0, q * 1.7 - blow * 1.3 * t + vec2(0.02, 0.05) * t).rgb;
    float gust = (0.45 + 0.5 * v_push.z + 0.9 * v_push.x + 1.1 * u_beat_impulse * (0.4 + 0.6 * v_push.z)) * (0.35 + 1.3 * n1.b);
    vec2 want = blow * gust + ((n1.rg - 0.5) * 0.55 + (n2.rg - 0.5) * 0.95) * (0.25 + 0.9 * v_push.y);
    want += vec2(0.05 * sin(v_turn * 0.31 + u_track_seed * 40.0), 0.0);
    v += (want * still * live - v) * (1.0 - exp(-dt * 3.0));
    frag_color = vec4(clamp(v, vec2(-1.5), vec2(1.5)), 0.0, 1.0);
}
