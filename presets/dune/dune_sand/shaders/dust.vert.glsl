layout(location=0) in vec2 a_quad_pos;
layout(location=1) in vec4 a_inst_0;   // world pos xyz, life
layout(location=2) in vec4 a_inst_1;   // world vel xyz, look (simulate.comp.glsl packLook)

out vec2 v_q;
out vec3 v_color;

const float VH = 0.73;
const float FL = 1.6;

// World maths is in the original photo's uv (3264 x 2448, 4:3). The asset is its 2048 x 2048 crop PHOTO_SUB
// (origin, size in original uv): the original's sharpest square around the crest, the sky's top 8 % dropped.
float photoAspect() { return 1.3333333; }
const vec4 PHOTO_SUB = vec4(0.20496, 0.0, 0.68995, 0.91993);
vec4 photoCrop() {
    float A = u_resolution.x / max(u_resolution.y, 1.0);
    float P = photoAspect();
    float hv = min(PHOTO_SUB.w, PHOTO_SUB.z * P / A);
    vec2 size = vec2(A * hv / P, hv);
    vec2 focus = vec2(mix(0.55, 0.565, smoothstep(0.6, 1.0, A)), mix(0.47, 0.55, smoothstep(1.8, 4.0, A)));
    vec2 o = clamp(focus - 0.5 * size, PHOTO_SUB.xy, PHOTO_SUB.xy + PHOTO_SUB.zw - size);
    return vec4(o, size);
}
vec3 camPos() {
    float on = stvis_param(4) > 0.5 ? 1.0 : 0.0;
    return vec3(0.018 * sin(u_time * 0.071) * on, 1.0 + 0.010 * sin(u_time * 0.053 + 1.3) * on, 0.0);
}

// The plume's fine dust: each crest grain also lays a soft, wide puff into a quarter-res haze target
void main() {
    vec3 p = a_inst_0.xyz;
    float life = a_inst_0.w;
    uint look = uint(max(a_inst_1.w, 0.0));
    int cls = int(look >> 22u);
    float seed = (float((look >> 16u) & 63u) - 0.5) / 63.0;
    v_q = a_quad_pos;
    v_color = vec3(0.0);
    gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
    if (life <= 0.0 || look < 65536u || cls != 0) return;
    float thin = u_quality > 1.5 ? 2.0 : 1.0;   // low tiers: every other puff, each twice as bright
    if (thin > 1.5 && (gl_InstanceIndex & 1) == 1) return;

    vec3 cam = camPos();
    vec4 crop = photoCrop();
    vec2 res = max(u_resolution, vec2(1.0));
    float z = max(p.z - cam.z, 0.05);
    vec2 uv = vec2(0.5 + FL * (p.x - cam.x) / (z * photoAspect()), VH + FL * (p.y - cam.y) / z);
    vec2 s = (uv - crop.xy) / crop.zw * res;
    float pxPerUnit = res.y / crop.w;
    float age = 1.0 - smoothstep(0.0, 0.6, life);
    float rad = clamp((0.02 + 0.04 * seed) * FL / z * pxPerUnit * (0.6 + 1.0 * age), 0.8, 12.0);
    // puffs smear downwind: stretch along the screen velocity
    vec3 vel = a_inst_1.xyz;
    vec3 pt = p - vel * 0.12;
    float zt = max(pt.z - cam.z, 0.05);
    vec2 st = (vec2(0.5 + FL * (pt.x - cam.x) / (zt * photoAspect()), VH + FL * (pt.y - cam.y) / zt) - crop.xy) / crop.zw * res;
    vec2 sv = s - st;
    float len = length(sv);
    vec2 dir = len > 1e-4 ? sv / len : vec2(1.0, 0.0);
    float along = rad + 0.5 * len;
    vec2 c = s - dir * 0.5 * len;
    gl_Position = vec4((c + dir * a_quad_pos.x * along + vec2(-dir.y, dir.x) * a_quad_pos.y * rad) / res * 2.0 - 1.0, 0.0, 1.0);
    rad = sqrt(rad * along);
    float lit = smoothstep(-0.12, 0.01, p.y);
    float fade = smoothstep(0.0, 0.5, life);
    // energy-conserving splat: the haze brightness does not depend on puff size or on the tier's count
    float norm = thin * 131072.0 / max(u_count, 1.0);
    v_color = vec3(1.0, 0.56, 0.26) * 0.007 / (rad * rad + 2.0) * norm * lit * fade;
}
