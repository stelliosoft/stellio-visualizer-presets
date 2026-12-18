in vec2 v_uv;
out vec4 frag_color;

void main() {
    float decay = stvis_mod(0);
    float zoom = max(stvis_mod(1), 0.5);
    vec2 centered = (v_uv - 0.5) / zoom + 0.5;
    vec4 c = stvis_sample_target(u_pass_0, centered);
    frag_color = vec4(max(c.rgb, vec3(0.0)) * decay, 1.0);
}
