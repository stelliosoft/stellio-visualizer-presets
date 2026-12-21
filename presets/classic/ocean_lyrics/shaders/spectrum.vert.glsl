// Drawn on the first frames only: the target keeps it
layout(location=0) in vec2 a_quad_pos;
out vec2 v_uv;
void main() {
    v_uv = a_quad_pos * 0.5 + 0.5;
    gl_Position = u_frame < 4.0 ? vec4(a_quad_pos, 0.0, 1.0) : vec4(2.0, 2.0, 0.0, 1.0);
}
