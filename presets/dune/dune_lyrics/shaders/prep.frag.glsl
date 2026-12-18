// The scene's letters in one texture: r the sung line, g the next one, b the line that left, a the one that was next then.
in vec2 v_uv;
out vec4 frag_color;

void main() {
    frag_color = vec4(stvis_sample_target(u_pass_0, v_uv).rg, stvis_sample_target(u_pass_1, v_uv).rg);
}
