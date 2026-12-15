layout(location=0) in vec2 a_quad_pos; // [-1, 1]^2
layout(location=1) in vec4 a_inst_0;   // x0, y0, x1, y1
layout(location=2) in vec4 a_inst_1;   // width, r, g, b

out vec2 v_uv;
out vec3 v_col;

void main() {
    float aspect = u_resolution.x / max(u_resolution.y, 1.0);
    vec2 p0 = a_inst_0.xy;
    vec2 p1 = a_inst_0.zw;
    vec2 dir = p1 - p0;
    vec2 dir_a = vec2(dir.x * aspect, dir.y);
    float len = length(dir_a);
    vec2 perp_a = (len > 1e-5) ? vec2(-dir_a.y, dir_a.x) / len : vec2(0.0, 1.0);
    vec2 perp = vec2(perp_a.x / max(aspect, 0.1), perp_a.y);

    float t_along = a_quad_pos.x * 0.5 + 0.5;
    float across = a_quad_pos.y;
    vec2 pos = mix(p0, p1, t_along) + perp * (across * a_inst_1.x * 2.0);
    gl_Position = vec4(pos, 0.0, 1.0);
    v_uv = vec2(t_along, across);
    v_col = a_inst_1.yzw;
}
