// The screen around `words`, in four strips: under it, over it, left and right of it
layout(location=0) in vec2 a_quad_pos;
#include "shaders/common.glsl"
out vec2 v_uv;

void main() {
    vec4 r = busy_box();
    float low = min(0.11 * clamp((word_box().y - 0.01) / 0.20, 0.25, 1.0), r.y); // the drift hides what is lower
    int i = gl_InstanceIndex;
    vec4 s = i == 0 ? vec4(0.0, low, 1.0, r.y) : i == 1 ? vec4(0.0, r.w, 1.0, 1.0) : i == 2 ? vec4(0.0, r.y, r.x, r.w) : i == 3 ? vec4(r.z, r.y, 1.0, r.w) : vec4(0.0);
    v_uv = mix(s.xy, s.zw, a_quad_pos * 0.5 + 0.5);
    gl_Position = vec4(v_uv * 2.0 - 1.0, 0.0, 1.0);
}
