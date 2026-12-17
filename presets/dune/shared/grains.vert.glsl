layout(location=0) in vec2 a_quad_pos;
layout(location=1) in vec4 a_inst_0;   // world pos xyz, life
layout(location=2) in vec4 a_inst_1;   // world vel xyz, look (simulate.comp.glsl packLook)

out vec3 v_local;    // x along the streak (px from centre), y across (px), z = half streak length (px)
out vec4 v_color;    // premultiplied, display-encoded
out float v_rad;     // grain radius (px)

// The compute pass lit the grain and set its opacity; here only its place, size, streak and colour.
#include "shaders/scene.glsl"
#include "shaders/dune_core.glsl"
const float SHUTTER = 1.0 / 220.0;   // as simulate.comp.glsl
const float STREAK_MAX = 12.0;
const float GRAIN_W = 0.00035;       // as simulate.comp.glsl


// Albedos, display-encoded: quartz pale gold, iron-stained orange, deep orange, dark lithic grains
vec3 albedo(uint id) {
    uint h = id * 2654435761u;
    h ^= h >> 15u;
    h *= 2246822519u;
    h ^= h >> 13u;
    float k = float(h >> 8u) * (1.0 / 16777216.0);
    if (k < 0.18) return vec3(0.99, 0.92, 0.78);
    if (k < 0.30) return vec3(0.58, 0.48, 0.40);
    if (k < 0.62) return vec3(0.93, 0.72, 0.50);
    return vec3(0.96, 0.78, 0.58);
}

void main() {
    v_local = vec3(0.0);
    v_rad = 1.0;
    v_color = vec4(0.0);
    gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
    uint look = uint(max(a_inst_1.w, 0.0));
    float alpha = float((look >> 8u) & 255u) * (1.0 / 255.0);
    if (a_inst_0.w <= 0.0 || alpha <= 0.0) return;
    int cls = int(look >> 22u);
    float seed = (float((look >> 16u) & 63u) - 0.5) / 63.0;
    float light = float(look & 255u) * (2.0 / 255.0);

    vec3 p = a_inst_0.xyz;
    vec3 cam = camPos();
    vec4 crop = photoCrop();
    vec2 res = max(u_resolution, vec2(1.0));
    float z = max(p.z - cam.z, 0.05);
    vec2 uvH = projectUV(p, cam);
    vec3 pt = p - a_inst_1.xyz * SHUTTER * (0.3 + 0.7 * fract(seed * 7.13));   // as simulate.comp.glsl
    vec2 uvT = projectUV(pt, cam);
    vec2 sH = (uvH - crop.xy) / crop.zw * res;
    vec2 sT = (uvT - crop.xy) / crop.zw * res;

    float gsz = clamp(stvis_param(3), 0.5, 2.0);
    float r = GRAIN_W * (0.6 + 2.2 * seed * seed * seed) * gsz * FL / z * (res.y / crop.w);
    float coc = cls == 3 ? min(2.5 * (res.y / 960.0) * max(1.6 / z - 1.0, 0.0), 3.5) : 0.0;
    float rd = max(max(r, coc), 0.6);

    vec2 sv = sH - sT;
    float len = length(sv);
    vec2 dir = len > 1e-4 ? sv / len : vec2(1.0, 0.0);
    float halfL = 0.5 * min(len, STREAK_MAX);
    vec2 c = sH - dir * halfL;
    vec2 q = c + dir * a_quad_pos.x * (halfL + rd + 1.0) + vec2(-dir.y, dir.x) * a_quad_pos.y * (rd + 1.0);
    gl_Position = vec4(q / res * 2.0 - 1.0, 0.0, 1.0);
    v_local = vec3(a_quad_pos.x * (halfL + rd + 1.0), a_quad_pos.y * (rd + 1.0), halfL);
    v_rad = rd;
    vec3 gc = grainColor(albedo(uint(gl_InstanceIndex)), light);
    v_color = vec4(gc * alpha, alpha);
}
