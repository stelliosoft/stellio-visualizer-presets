layout(location=0) in vec2 a_quad_pos;
layout(location=1) in vec4 a_inst_0;   // world pos xyz, life
layout(location=2) in vec4 a_inst_1;   // world vel xyz, look (simulate.comp.glsl packLook)

out vec2 v_q;
out vec3 v_color;

#include "shaders/scene.glsl"
#include "shaders/dune_core.glsl"


// The haze target's height at a 1080x1920 frame (scale 0.125), where the haze was tuned: a puff is sized and weighed
// in these reference pixels, so the haze looks the same at any frame size or quality tier
const float DUST_REF_H = 240.0;

// The plume's fine dust: each crest grain also lays a soft, wide puff into an eighth-res haze target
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
    vec2 uv = projectUV(p, cam);
    vec2 s = (uv - crop.xy) / crop.zw * res;
    float pxPerUnit = res.y / crop.w;
    // target px per reference px (a tall frame shows PHOTO_SUB.w of the photo's height)
    float k = pxPerUnit * PHOTO_SUB.w / DUST_REF_H;
    float age = 1.0 - smoothstep(0.0, 0.6, life);
    float rad = clamp((0.02 + 0.04 * seed) * FL / z * (DUST_REF_H / PHOTO_SUB.w) * (0.6 + 1.0 * age), 0.8, 12.0);
    // puffs smear downwind: stretch along the screen velocity
    vec3 vel = a_inst_1.xyz;
    vec3 pt = p - vel * 0.12;
    vec2 st = (projectUV(pt, cam) - crop.xy) / crop.zw * res;
    vec2 sv = s - st;
    float len = length(sv);
    vec2 dir = len > 1e-4 ? sv / len : vec2(1.0, 0.0);
    float along = rad + 0.5 * len / k;
    // on screen at least 0.8 px across, so a small target still catches every puff
    float radPx = max(rad * k, 0.8);
    float alongPx = max(along * k, 0.8);
    vec2 c = s - dir * 0.5 * len;
    gl_Position = vec4((c + dir * a_quad_pos.x * alongPx + vec2(-dir.y, dir.x) * a_quad_pos.y * radPx) / res * 2.0 - 1.0, 0.0, 1.0);
    // a widened puff spreads the same light: its peak falls by the area it gained
    float spread = rad * along * k * k / (radPx * alongPx);
    rad = sqrt(rad * along);
    float lit = smoothstep(-0.12, 0.01, p.y);
    float fade = smoothstep(0.0, 0.5, life);
    // energy-conserving splat: the haze brightness does not depend on puff size or on the tier's count
    float norm = thin * 131072.0 / max(u_count, 1.0);
    v_color = DUST_TINT * 0.007 / (rad * rad + 2.0) * norm * spread * lit * fade;
}
