layout(location=0) in vec2 a_quad_pos;
layout(location=1) in vec4 a_inst_0; // x, y, size, birth
layout(location=2) in vec4 a_inst_1; // the stem's direction, a random number, the side times the size left
out vec2 v_leaf;
out vec2 v_light; // fresh, hue

void main() {
    float age = max(u_time - a_inst_0.w, 0.0), open = 1.0 - exp(-age * 7.0) * cos(age * 14.0); // it springs open
    vec2 d = a_inst_1.xy, out_ = normalize(d * sign(a_inst_1.w) * 0.7 + vec2(-d.y, d.x)); // away from the stem, a bit forward
    float sway = 0.12 * sin(u_time * 1.3 + a_inst_1.z * 40.0);
    out_ = normalize(out_ + sway * vec2(-out_.y, out_.x));
    vec2 q = vec2(a_quad_pos.x * 0.5 + 0.5, a_quad_pos.y * 0.5) * a_inst_0.z * abs(a_inst_1.w) * open;
    vec2 p = a_inst_0.xy + out_ * q.x + vec2(-out_.y, out_.x) * q.y;
    v_leaf = a_quad_pos;
    v_light = vec2(exp(-age / 0.5), a_inst_1.z);
    gl_Position = vec4(p.x * 2.0 * u_resolution.y / u_resolution.x, p.y * 2.0 - 1.0, 0.0, 1.0);
}
