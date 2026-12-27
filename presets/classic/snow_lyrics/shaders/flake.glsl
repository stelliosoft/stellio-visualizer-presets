// A flake. FRONT 0: the far ones, behind the letters; 1: the near ones, and all that belong to the letters
layout(location=0) in vec2 a_quad_pos;
layout(location=1) in vec4 a_inst_0;
layout(location=2) in vec4 a_inst_1;
#include "shaders/common.glsl"
out vec2 v_q;
flat out mediump vec4 v_c;
flat out vec4 v_cell; // where its shape is in the picture; how much of that shape shows; out of focus

float num(float n) { return fract(sin(n * 12.9898 + 4.1) * 43758.5453); }

void main() {
    float A = aspect(), size = a_inst_0.w, light = a_inst_0.z, id = float(gl_InstanceIndex);
    int lane = gl_InstanceIndex & 15;
    int kind = lane == 0 ? 0 : (lane <= 4 ? 1 : 2);
    vec2 at = a_inst_0.xy;
    if (kind == 0) {
        // it comes down to its place on the letter, rests there and is one with the snow
        float left = a_inst_1.z - 0.35, h = max(left, 0.0);
        at += (-a_inst_1.xy * h + vec2(0.006 * sin(h * 2.3 + id) * min(h, 1.0), 0.0)) / vec2(A, 1.0);
        light *= smoothstep(0.0, 0.75 * a_inst_1.w, a_inst_1.w - a_inst_1.z) * smoothstep(-0.35, 0.0, left);
    } else if (kind == 1) light *= smoothstep(0.0, 0.5, a_inst_1.z) * smoothstep(0.0, 0.08, a_inst_1.w - a_inst_1.z);
    bool front = kind < 2 || size > 0.0017;
    vec4 g = stvis_sample_target(u_vpass_0, at);
    if (kind > 1 && FRONT > 0) light *= 1.0 - mix(0.75, 1.0, smoothstep(0.003, 0.005, size)) * smoothstep(0.01, 0.14, g.g); // off the words
    light *= 0.62 + 2.4 * g.r * (0.6 + 0.8 * stvis_fetch(u_vpass_1, ivec2(0)).x); // lit by the words, a little more with the bass
    float turn = num(id) * 6.2832 + (a_inst_1.y < 0.0 ? at.y * 9.0 * (num(id + 3.0) - 0.5) : 0.0);
    vec2 o = a_quad_pos * size * 1.5 * clamp(1.47 * sqrt(A), 0.9, 2.2); // sizes are a phone's: a low wide screen would make dust of them
    float wide = mix(0.75, 1.0, num(id + 5.0)); // none is quite round
    v_q = mat2(cos(turn), sin(turn), -sin(turn), cos(turn)) * a_quad_pos * 1.15 / vec2(wide, 1.0);
    v_c = vec4(shown(vec3(0.62, 0.78, 1.0) * light), 0.0);
    float cell = floor(num(id + 9.0) * 16.0);
    v_cell = vec4(mod(cell, 4.0), floor(cell / 4.0), smoothstep(0.0010, 0.0018, size), smoothstep(0.006, 0.008, size));
    gl_Position = front == (FRONT > 0) && light > 0.004 ? vec4((at + o / vec2(A, 1.0)) * 2.0 - 1.0, 0.0, 1.0) : vec4(2.0, 2.0, 0.0, 1.0);
}
