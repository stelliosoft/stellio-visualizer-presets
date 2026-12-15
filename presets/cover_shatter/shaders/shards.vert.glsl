layout(location=0) in vec3 a_pos;
layout(location=1) in vec2 a_uv;
layout(location=2) in vec3 a_normal;
layout(location=3) in vec4 a_color; // barycentric xyz
layout(location=4) in vec4 a_aux;   // glow, shatter, 0, 0

out vec2 v_uv;
out vec3 v_normal;
out vec3 v_world_pos;
out vec3 v_bary;
out float v_glow;
out float v_shatter;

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

    float z_view = max(0.30, cam_z - a_pos.z);
    float x_clip = a_pos.x * focal * scale_x;
    float y_clip = a_pos.y * focal * scale_y;
    // Clip-space z in [0, w] (valid in Metal/Vulkan [0, 1] and OpenGL/GLES3 [-1, 1] without clipping)
    float z_ndc = (z_view - near_p) / (far_p - near_p);
    gl_Position = vec4(x_clip, y_clip, z_ndc * z_view, z_view);

    v_uv = a_uv;
    v_normal = normalize(a_normal);
    v_world_pos = a_pos;
    v_bary = a_color.xyz;
    v_glow = a_aux.x;
    v_shatter = a_aux.y;
}
