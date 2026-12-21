in vec2 v_uv;
out vec4 frag_color;

void main() {
    vec4 s = stvis_fetch(u_pass_0, ivec2(0));
    vec2 p = (v_uv - 0.5) * vec2(u_resolution.x / u_resolution.y, 1.0);
    vec3 c = stvis_fetch(u_pass_0, ivec2(1, 0)).rgb * (0.01 + (0.04 + 0.10 * s.z * s.x) * exp(-6.0 * dot(p, p)));
    frag_color = vec4(pow(c, vec3(1.0 / 2.2)), 1.0);
}
