// Drops torn off the crests: the foam's age says how long ago, so how high each one is now
#include "shaders/common.glsl"
layout(location=0) in vec2 a_quad_pos;
out vec2 v_at;
flat out vec4 v_light;
vec4 strip(vec2 px) { return stvis_sample_target(u_vpass_1, px / vec2(512.0, 3.0)); }
vec4 sea_at(vec2 px) { return stvis_sample_target(u_vpass_0, px / SEA); }
vec3 hash3(float n) { return fract(sin(vec3(n, n + 71.3, n + 139.7)) * vec3(43758.55, 22578.15, 19642.35)); }
void main() {
    load();
    float id = float(gl_InstanceIndex), old = 0.0, throw_ = 1.0;
    vec3 h = hash3(floor(id / 14.0) * 0.731), g = hash3(id * 1.37 + 9.0); // a handful torn off together
    vec2 cell = vec2(56.0, 46.0), q = mod(h.xy * cell + (g.yz - 0.5) * vec2(1.1, 0.5) - CAM.xz, cell) - vec2(28.0, -3.0), w = CAM.xz + q;
    vec3 p = vec3(q.x, 0.0, q.y), wave = sea_at(sea_px(w, 0) + vec2(0.0, G)).xyz;
    float bend = 5.0 * sin(w.x * 0.045 + 1.3) + 2.0 * sin(w.x * 0.13) + 0.5 * sin(w.x * 0.41), d = q.y + bend;
    vec4 s = strip(vec2(clamp(d / REACH, 0.0, 1.0) * 511.0 + 0.5, 2.5));
    float white = sea_at(sea_px(w, 0)).a;
    p.y = wave.x; p.xz += wave.yz;
    if (s.z > 0.25) { old = -0.75 * log(min(s.z * 1.25, 1.0)); throw_ = 1.5; p.y += 2.1 * s.x * SWELL; p.z -= 1.2 * s.y; }
    else if (white > 0.72) old = -3.6 * log(min(white / 0.98, 1.0));
    else old = 9.0;
    float up = (1.2 + 3.2 * g.x * g.x) * throw_, y = up * old - 4.9 * old * old;
    p += vec3((g.y - 0.5) * 2.4, 0.0, -1.5 - 2.0 * g.z) * old + vec3(0.0, y + 0.05, 0.0);
    p.y -= CAM.y;
    vec3 e = p * cam_rot();
    vec2 t = cam_tan();
    float size = mix(0.004, 0.013, g.z * g.z * g.z) * (1.0 + old), px = 2.0 * t.y * max(e.z, 0.1) / u_screen_res.y;
    float shown = old < 1.5 && y > -0.1 && e.z > 1.5 && DIVE < 0.3 ? 1.0 : 0.0;
    float big = clamp(size, px, 2.6 * px);
    vec3 tint = mix(vec3(1.0), TINT, 0.3 * stvis_param(2));
    float to = pow(max(dot(normalize(p), SUN), 0.0), 8.0);
    v_light = vec4((vec3(0.30, 0.26, 0.30) + vec3(2.2, 1.2, 0.6) * to) * tint * GLITTER, 1.0) * shown * min(size * size / (big * big) * 2.0, 1.0) * smoothstep(1.2, 0.2, old) * 0.8;
    v_at = a_quad_pos;
    const float far = 12000.0;
    vec2 at = e.xy + a_quad_pos * big * vec2(0.8, 1.5);
    gl_Position = shown > 0.0 ? vec4(at / t, (e.z - NEAR) * far / (far - NEAR), e.z) : vec4(2.0, 2.0, 2.0, 1.0);
}
