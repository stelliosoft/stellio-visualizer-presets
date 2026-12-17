// Sand grains the strikes throw: each sits on the slope until a ring front reaches it, hops, and settles back.
// No buffer: a grain's whole flight is a function of the last strike times (drive), so nothing drifts or twitches.
layout(location=0) in vec2 a_quad_pos;
out vec2 v_local;   // px from the grain centre
out vec4 v_color;   // premultiplied
out float v_rad;
#include "shaders/common.glsl"


void main() {
    v_local = vec2(0.0); v_color = vec4(0.0); v_rad = 1.0;
    gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
    vec4 s0 = stvis_fetch(u_vpass_0, ivec2(0, 0));
    vec4 s1 = stvis_fetch(u_vpass_0, ivec2(1, 0));
    vec4 s2 = stvis_fetch(u_vpass_0, ivec2(2, 0));
    float t = u_time;
    float id = float(gl_InstanceIndex);
    float h1 = hash11(id * 1.37 + 0.11), h2 = hash11(id * 2.71 + 3.3), h3 = hash11(id * 0.917 + 7.7);
    float r = 0.12 + 3.4 * pow(h1, 1.7);
    float th = h2 * 6.2831853;
    vec3 N = ground_n();
    vec3 T1 = normalize(cross(N, vec3(0.0, 0.0, 1.0)));
    vec3 T2 = cross(T1, N);
    vec3 dir = cos(th) * T1 + sin(th) * T2;
    vec3 B = base_pos();

    float sand = stvis_param(0);
    float highs = stvis_fetch(u_vpass_0, ivec2(5, 0)).z;
    float y = 0.0, slide = 0.0, alpha = 0.0;
    for (int k = 0; k < 2; k++) {
        float tk = k == 0 ? s0.y : s0.z;
        float sk = k == 0 ? s0.w : s1.x;
        float arrive = tk - 0.55 * log(max(1.0 - r / 7.5, 0.02));
        float tau = t - arrive;
        float v0 = sk * sand * (0.25 + 1.3 * exp(-r / 0.5)) * (0.45 + 0.9 * h3);
        float T = 2.0 * v0 / 9.8;
        if (tau > 0.0 && tau < T + 0.25) {
            float tf = min(tau, T);
            y = max(y, v0 * tf - 4.9 * tf * tf);
            slide = max(slide, 0.35 * v0 * tf);
            alpha = max(alpha, tau < T ? 1.0 : 1.0 - (tau - T) / 0.25);
        }
    }
    if (alpha <= 0.0) return;
    vec3 w = B + dir * (r + slide) + vec3(0.0, y, 0.0);
    vec2 px = cam_project(w);
    if (px.x < crest_x(px.y) + 0.5) return;   // off the thumper's slope
    vec2 suv = photo_to_screen(px_to_puv(px), u_resolution);
    vec2 res = max(u_resolution, vec2(1.0));
    // a grain is far below a pixel at 58 m: draw it as a faint 1 px glint, brighter with the highs
    float rad = 0.75;
    vec2 q = suv * res + a_quad_pos * (rad + 1.0);
    v_local = a_quad_pos * (rad + 1.0);
    v_rad = rad;
    float lit = 0.75 + 0.5 * hash11(id * 5.3);
    vec3 c = vec3(0.95, 0.68, 0.36) * lit;
    float a = alpha * (0.14 + 0.16 * clamp(highs, 0.0, 1.0)) * smoothstep(0.0, 0.01, y + 0.002);
    v_color = vec4(c * a, a);
    gl_Position = vec4(q / res * 2.0 - 1.0, 0.0, 1.0);
}
