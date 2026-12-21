layout(location=0) in vec3 a_pos;
layout(location=1) in vec2 a_uv;
layout(location=2) in vec3 a_normal;
layout(location=4) in vec4 a_aux; // birth, steps from the tip, shown
out vec3 v_stem; // across, light, shown

void main() {
    float age = u_time - a_aux.x, width = 0.002 + 0.008 * (1.0 - exp(-age / 6.0)); // it thickens as it ages
    width *= smoothstep(0.0, 12.0, a_aux.y);
    vec2 p = a_pos.xy + a_normal.xy * a_uv.x * width;
    v_stem = vec3(a_uv.x, exp(-age / 1.2), a_aux.z);
    gl_Position = vec4(p.x * 2.0 * u_resolution.y / u_resolution.x, p.y * 2.0 - 1.0, 0.0, 1.0);
}
