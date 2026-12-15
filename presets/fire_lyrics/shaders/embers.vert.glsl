layout(location=0) in vec2 a_quad_pos;
layout(location=1) in vec4 a_inst_0; // x, y, size, stretch
layout(location=2) in vec4 a_inst_1; // r, g, b, a

out vec2 v_uv;
out vec4 v_color;
out float v_stretch;

void main() {
    float aspect_inv = u_resolution.y / max(u_resolution.x, 1.0);
    float sz = a_inst_0.z;
    float stretch = clamp(a_inst_0.w, 1.0, 3.2);
    vec2 offset = vec2(a_quad_pos.x * sz * aspect_inv, a_quad_pos.y * sz * stretch);
    gl_Position = vec4(a_inst_0.xy + offset, 0.0, 1.0);
    v_uv = a_quad_pos;
    v_color = a_inst_1;
    v_stretch = stretch;
}
