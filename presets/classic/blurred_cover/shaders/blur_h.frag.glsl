#include "shaders/blur.glsl"
in vec2 v_uv;
out vec4 frag_color;

void main() {
    frag_color = vec4(blur_line(v_uv, vec2(1.0, 0.0)), 1.0);
}
