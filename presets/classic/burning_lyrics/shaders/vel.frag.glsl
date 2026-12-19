// The air: carried by itself, lifted by heat, stirred by turbulence. A real (small) fluid: the flames curl by themselves
#include "shaders/common.glsl"
#include "shaders/flow.glsl"
in vec2 v_uv;
out vec4 frag_color;

vec2 V(vec2 uv) { return stvis_sample_target(u_pass_0, uv).yz; }

void main() {
    if (u_frame < 2.0) { frag_color = vec4(0.0); return; }
    float dt = clamp(u_dt, 0.001, 0.05), still = u_reduce_motion > 0.5 ? 0.4 : 1.0;
    vec2 px = 1.0 / u_resolution, uv = v_uv;
    vec2 v = V(uv - to_uv(V(uv)) * dt) * exp(-dt * 2.2);
    vec4 bass = stvis_fetch(u_pass_2, ivec2(0, 0)), mid = stvis_fetch(u_pass_2, ivec2(2, 0));
    float T = stvis_sample_target(u_pass_1, uv).r;
    // curl, pushed back where the grid loses it
    float cl = (V(uv - vec2(2.0 * px.x, 0.0)).y - V(uv).y), cr = (V(uv).y - V(uv + vec2(2.0 * px.x, 0.0)).y);
    float w = (V(uv + vec2(px.x, 0.0)).y - V(uv - vec2(px.x, 0.0)).y) - (V(uv + vec2(0.0, px.y)).x - V(uv - vec2(0.0, px.y)).x);
    v += 5.0 * dt * w * vec2(0.0, sign(cr - cl) * min(abs(cr - cl) * 4.0, 1.0));
    // eddies that rise with the flames
    float way = stvis_fetch(u_pass_2, ivec2(9, 0)).z, calm = way > 0.5 && way < 1.5 ? 0.3 : way > 2.5 && way < 3.5 ? 0.75 : 1.0;
    vec2 dr = drive(way, uv);
    vec2 q = uv * vec2(aspect(), 1.0);
    float t = mod(u_time, 1000.0);
    vec3 n1 = stvis_sample_image(u_asset_0, q * 1.5 - vec2(0.05, 0.35) * t * sign(dr.y + 0.01)).rgb, n2 = stvis_sample_image(u_asset_0, q * 0.6 + vec2(0.07, -0.16) * t).rgb;
    vec3 n3 = stvis_sample_image(u_asset_0, q * 3.7 - vec2(-0.04, 0.6) * t * sign(dr.y + 0.01)).rgb;
    vec2 stir = (n3.gr - 0.5) * 9.0 + (n1.rg - 0.5) * 7.0 + (n2.rg - 0.5) * 4.0;
    float lean = sin(bass.w * 0.31 + u_track_seed * 40.0) * 0.5 + (u_track_seed - 0.5) * 0.8;
    float hot = min(T, 1.4);
    v += dt * still * hot * (stir * calm * (0.8 + 0.8 * mid.x) + (vec2(lean * calm, 0.0) + dr * (1.7 + 1.0 * bass.x + 1.6 * u_beat_impulse) * (0.7 + 0.8 * stvis_fetch(u_pass_2, ivec2(5, 0)).x)) * mix(0.8, 1.25, stvis_param(1) - 0.5));
    if (way > 2.5) v += dt * dr * 0.22 * (1.0 + 1.5 * bass.x);   // a wind and a whirl move the cold air too
    v = clamp(v, vec2(-1.5), vec2(1.5));
    frag_color = vec4(v, 0.0, 1.0);
}
