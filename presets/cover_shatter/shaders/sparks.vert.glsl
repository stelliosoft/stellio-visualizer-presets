layout(location=0) in vec2 a_quad_pos;
layout(location=1) in vec4 a_inst_0; // x, y, z, size
layout(location=2) in vec4 a_inst_1; // r, g, b, a

out vec2 v_uv;
out vec4 v_color;

void main() {
    float aspect = u_resolution.x / max(u_resolution.y, 1.0);
    bool is_cover_box = (u_viewport_rect.z < 0.96 || u_viewport_rect.w < 0.96);

    float scale_x = 1.0;
    float scale_y = 1.0;
    if (!is_cover_box) {
        float ca = clamp(u_cover_aspect, 0.5, 2.0);
        const float box_scale = 0.86;
        if (ca >= aspect) {
            scale_x = box_scale;
            scale_y = box_scale * aspect / ca;
        } else {
            scale_x = box_scale * ca / max(aspect, 0.1);
            scale_y = box_scale;
        }
    }

    const float focal = 2.75;
    const float cam_z = 2.75;
    const float near_p = 0.25;
    const float far_p  = 10.0;

    float z_view = max(0.30, cam_z - a_inst_0.z);
    float sz = a_inst_0.w * focal;
    float x_clip = (a_inst_0.x * focal + a_quad_pos.x * sz) * scale_x;
    float y_clip = (a_inst_0.y * focal + a_quad_pos.y * sz) * scale_y;
    float z_ndc = (z_view - near_p) / (far_p - near_p);
    gl_Position = vec4(x_clip, y_clip, z_ndc * z_view, z_view);

    v_uv = a_quad_pos;
    v_color = a_inst_1;
}
