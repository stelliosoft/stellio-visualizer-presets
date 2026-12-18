in vec2 v_uv;
out vec4 frag_color;

void main() {
    vec4 lv = stvis_fetch(u_pass_1, ivec2(3, 0));   // punch, mids, highs, energy
    float bass = 0.31 * stvis_fetch(u_pass_1, ivec2(1, 0)).x;
    float decay = clamp(0.82 - 0.05 * lv.x - 0.04 * lv.w, 0.70, 0.83);
    float zoom = 1.0018 + 0.0038 * bass + 0.0045 * lv.x;
    vec2 centered = (v_uv - 0.5) / zoom + 0.5;
    vec4 c = stvis_sample_target(u_pass_0, centered);
    frag_color = vec4(max(c.rgb, vec3(0.0)) * decay, 1.0);
}
