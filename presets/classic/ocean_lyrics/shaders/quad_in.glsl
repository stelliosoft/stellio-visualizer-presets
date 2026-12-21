in vec2 v_uv;
flat in vec4 v_c0;
flat in vec4 v_c1;
flat in vec4 v_c2;
flat in vec4 v_c3;
flat in vec4 v_c4;
flat in vec4 v_c5;
flat in vec4 v_c6;
flat in vec4 v_c7;
flat in vec4 v_c8;
out vec4 frag_color;
vec4 strip(vec2 px) { return vec4(0.0); }
#include "shaders/common.glsl"
mat3 unpack() {
    CAM = vec3(v_c0.w, v_c1.w, v_c2.w); TINT = v_c3.rgb; LEVEL = v_c3.w; BIG = v_c4.x; CLOCK = v_c4.y; DIVE = v_c4.z; FILM = v_c4.w; SHOWN = v_c5;
    return mat3(v_c0.xyz, v_c1.xyz, v_c2.xyz);
}
