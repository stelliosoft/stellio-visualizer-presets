#include "shaders/common.glsl"
out vec2 v_uv;
out vec2 v_near; // both within 1: where a word can be

void main() {
    v_uv = vec2((gl_VertexIndex << 1) & 2, gl_VertexIndex & 2);
    vec4 r = busy_box();
    v_near = (v_uv * 2.0 - r.xy - r.zw) / (r.zw - r.xy);
    gl_Position = vec4(v_uv * 2.0 - 1.0, 0.0, 1.0);
}
