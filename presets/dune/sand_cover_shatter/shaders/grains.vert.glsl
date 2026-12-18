#include "shaders/common.glsl"
layout(location=0) in vec2 a_quad_pos;
layout(location=1) in vec4 a_inst_0;   // pos.xy (cu), vel.xy (cu/s)
layout(location=2) in vec4 a_inst_1;   // sand cover: .x its ripple light
layout(location=3) in vec4 a_inst_2;   // colour, tag, state, seed

out vec3 v_local;    // x along the streak (px from centre), y across (px), z = half streak length (px)
out vec4 v_color;    // premultiplied, display-encoded
out float v_rad;

void main() {
    v_local = vec3(0.0);
    v_rad = 1.0;
    v_color = vec4(0.0);
    gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
    if (a_inst_2.z < 0.5) return;   // home: the composite draws its cell
    bool cover = a_inst_2.z > 3.5 && a_inst_2.z < 4.5;
    vec2 res = u_resolution;
    vec4 box = coverBox(res);
    vec4 d0 = stvis_fetch(u_vpass_0, ivec2(0, 0));
    float seed = a_inst_2.w;
    vec2 p = box.xy + a_inst_0.xy * box.z;
    vec2 vpx = a_inst_0.zw * box.z;
    float speed = length(a_inst_0.zw);

    // one grain covers its cell when it leaves; fewer grains on a low tier are bigger
    float cell = box.z / GF;
    float thin = sqrt(NF / max(u_count, 1.0));
    float r = max(cell * 0.62 * thin * (0.8 + 0.5 * seed * seed), 0.9);
    // the sand cover's grains swell a little on the bass's punch
    if (cover) r *= 1.0 + 0.4 * stvis_fetch(u_vpass_0, ivec2(5, 0)).z;

    // tumbling grains catch the light: a facet flash, more and brighter with the highs
    // in the sand cover each grain keeps its own tone, so the cover reads as sand
    float lively = max(smoothstep(0.0, 0.12, speed), cover ? 0.6 : 0.0);
    float playing = stvis_fetch(u_vpass_0, ivec2(4, 0)).w;
    float spin = sin(seed * 61.0 + u_time * (4.0 + 18.0 * speed));
    float glints = clamp(stvis_param(3), 0.0, 2.0);
    float hs = fract(sin(seed * 913.7 + floor(u_time * 9.0 + seed * 7.0)) * 43758.5);
    float flash = step(1.0 - (0.002 + 0.02 * d0.z) * glints, hs) * lively * playing;
    // each grain its own tone: quartz bright, iron-stained dark
    float tone = mix(1.0, 0.88 + 0.24 * fract(seed * 7.13), lively);
    float light = tone * (1.0 + lively * 0.12 * spin) + flash * 0.7 + (cover ? 0.45 * a_inst_1.x : 0.0);

    vec2 sv = vpx / 200.0;
    float len = length(sv);
    vec2 dir = len > 1e-4 ? sv / len : vec2(1.0, 0.0);
    float halfL = 0.5 * min(len, 6.0);
    float rd = r;
    vec2 q = p + dir * a_quad_pos.x * (halfL + rd + 1.0) + vec2(-dir.y, dir.x) * a_quad_pos.y * (rd + 1.0);
    gl_Position = vec4(q / res * 2.0 - 1.0, 0.0, 1.0);
    v_local = vec3(a_quad_pos.x * (halfL + rd + 1.0), a_quad_pos.y * (rd + 1.0), halfL);
    v_rad = rd;
    vec3 col = unpackColor(a_inst_2.x);
    // sand tone: a little warmth on the cover's colour while it flies, and the flash is the sun's colour
    col = mix(col, col * vec3(1.04, 0.98, 0.88), 0.5 * lively);
    col = min(col * light + flash * vec3(0.2, 0.17, 0.12), vec3(1.0));
    v_color = vec4(col, 1.0);
}
