// One quad over the whole target; what the state holds is read here once, not at each pixel
#include "shaders/common.glsl"
layout(location=0) in vec2 a_quad_pos;
out vec2 v_uv;
flat out vec4 v_c0;
flat out vec4 v_c1;
flat out vec4 v_c2;
flat out vec4 v_c3;
flat out vec4 v_c4;
flat out vec4 v_c5;
flat out vec4 v_c6; // the cover: its right, up and facing, with where its middle is
flat out vec4 v_c7;
flat out vec4 v_c8;
vec4 strip(vec2 px) { return stvis_sample_target(STRIP, px / vec2(512.0, 3.0)); }
void main() {
    load();
    load_more();
    mat3 m = cam_rot();
    v_c0 = vec4(m[0], CAM.x); v_c1 = vec4(m[1], CAM.y); v_c2 = vec4(m[2], CAM.z);
    v_c3 = vec4(TINT, LEVEL); v_c4 = vec4(BIG, CLOCK, DIVE, FILM); v_c5 = SHOWN;
    mat3 r = rot(REST_TURN.x, REST_TURN.y, REST_TURN.z); // the cover hangs square ahead of where the camera comes to rest
    vec3 o = REST + r[2] * COVER_AWAY;
    v_c6 = vec4(r[0], o.x); v_c7 = vec4(r[1], o.y); v_c8 = vec4(r[2], o.z);
    v_uv = a_quad_pos * 0.5 + 0.5;
    gl_Position = vec4(a_quad_pos, DEPTH, 1.0);
}
