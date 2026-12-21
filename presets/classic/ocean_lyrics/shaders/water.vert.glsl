// The sea's surface: a fan of quads from just behind the camera to the horizon, finest where the swells break
#include "shaders/common.glsl"
layout(location=0) in vec2 a_quad_pos;
out vec3 v_rel;   // from the camera, metres
out vec2 v_q;     // where this water lies when the sea is calm
out vec3 v_swell; // a swell's height here, how far it has broken, the white it left
out vec2 v_lean;  // and its own normal: up, away
flat out vec4 v_f0;
flat out vec4 v_f1;
flat out float v_f2;
vec4 strip(vec2 px) { return stvis_sample_target(u_vpass_1, px / vec2(512.0, 3.0)); }
vec3 field(vec2 p, int c) {
    vec2 at = sea_px(p, c) + vec2(0.0, G) - 0.5, i = floor(at), f = at - i;
    vec3 a = stvis_sample_target(u_vpass_0, (i + 0.5) / SEA).xyz, b = stvis_sample_target(u_vpass_0, (i + vec2(1.5, 0.5)) / SEA).xyz;
    vec3 d = stvis_sample_target(u_vpass_0, (i + vec2(0.5, 1.5)) / SEA).xyz, e = stvis_sample_target(u_vpass_0, (i + 1.5) / SEA).xyz;
    return mix(mix(a, b, f.x), mix(d, e, f.x), f.y);
}
vec4 swell(float d) {
    float at = clamp(d / REACH, 0.0, 1.0) * 511.0, i = floor(at);
    return mix(strip(vec2(i + 0.5, 2.5)), strip(vec2(min(i + 1.0, 511.0) + 0.5, 2.5)), at - i);
}
void main() {
    load();
    vec2 t = cam_tan();
    float aspect = u_screen_res.x / u_screen_res.y, cols = floor(sqrt(u_count * clamp(aspect, 0.45, 1.3) * 0.7)), rows = floor(u_count / cols);
    float id = float(gl_InstanceIndex), col = mod(id, cols), row = floor(id / cols);
    vec2 k = (vec2(col, row) + a_quad_pos * 0.5 + 0.5) / vec2(cols, rows);
    float turn = YAW + (k.x * 2.0 - 1.0) * (atan(t.x) * 1.05 + 0.22);
    float r = k.y < 0.24 ? 0.8 * pow(15.0, k.y / 0.24) : k.y < 0.66 ? 12.0 * pow(4.6, (k.y - 0.24) / 0.42) : 55.2 * pow(130.0, (k.y - 0.66) / 0.34);
    vec2 drift = DRIFT;
    vec2 rel = r * vec2(sin(turn), cos(turn)) - 6.0 * vec2(sin(YAW), cos(YAW)), q = CAM.xz - drift + rel;
    vec3 w = vec3(0.0);
    if (r < 3500.0) w = field(q, 0) * smoothstep(3500.0, 500.0, r);
    if (r < 60.0) w += field(q, 1) * exp(-max(r - 8.0, 0.0) / 45.0) * smoothstep(60.0, 35.0, r);
    vec3 p = vec3(rel - drift + w.yz, w.x).xzy;
    v_swell = vec3(0.0);
    v_lean = vec2(1.0, 0.0);
    float bend = 5.0 * sin(q.x * 0.045 + 1.3) + 2.0 * sin(q.x * 0.13) + 0.5 * sin(q.x * 0.41), d = p.z + bend;
    if (d > 2.0 && d < REACH) {
        float part = (0.72 + 0.28 * sin(q.x * 0.083 + q.y * 0.02 + 0.1 * CLOCK)) * smoothstep(0.5, 9.0, p.z); // calm at the lens: final.frag finds the waterline without it
        vec4 s = swell(d) * vec4(part, part, 1.0, part);
        // A swell is a hill; as it breaks its top runs ahead, over its own foot, and falls
        float lean = s.y * s.x * s.x * SWELL * 3.4, leans = 2.0 * s.y * s.x * s.w * SWELL * 3.4;
        v_lean = normalize(vec2(1.0 - leans + 1e-4, 0.28 * leans * s.y - 2.1 * s.w * SWELL));
        p.z -= lean;
        p.y += 2.1 * s.x * SWELL - 0.28 * lean * s.y;
        v_swell = s.xyz;
    }
    p.y -= CAM.y;
    v_rel = p;
    v_q = q;
    v_f0 = vec4(TINT, LEVEL);
    v_f1 = vec4(BIG, CLOCK, GLITTER, SWELL);
    v_f2 = CAM.y;
    vec3 e = p * cam_rot();
    const float far = 12000.0;
    gl_Position = vec4(e.xy / t, (e.z - NEAR) * far / (far - NEAR), e.z);
}
