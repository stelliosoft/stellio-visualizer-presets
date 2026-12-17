// Splits each lyric texture into its sung line (bold, alpha up to 1) and its next line (dimmed to 0.55 by the host):
//   r  current line, sung      g  current texture's next line (0..1)
//   b  the line that left       a  the left texture's next line
in vec2 v_uv;
out vec4 frag_color;

vec2 split(vec2 uv, bool held) {
    vec2 t = vec2(1.0 / 512.0, 1.0 / 128.0);
    float a0 = held ? stvis_sample_target(u_pass_1, uv).a : stvis_sample_target(u_pass_0, uv).a;
    float m = a0;
    for (int i = 1; i <= 2; i++) {
        vec2 dx = vec2(t.x * float(i), 0.0);
        vec2 dy = vec2(0.0, t.y * float(i));
        if (held) {
            m = max(m, max(stvis_sample_target(u_pass_1, uv + dx).a, stvis_sample_target(u_pass_1, uv - dx).a));
            m = max(m, max(stvis_sample_target(u_pass_1, uv + dy).a, stvis_sample_target(u_pass_1, uv - dy).a));
        } else {
            m = max(m, max(stvis_sample_target(u_pass_0, uv + dx).a, stvis_sample_target(u_pass_0, uv - dx).a));
            m = max(m, max(stvis_sample_target(u_pass_0, uv + dy).a, stvis_sample_target(u_pass_0, uv - dy).a));
        }
    }
    float sung = smoothstep(0.62, 0.78, m);
    return vec2(a0 * sung, clamp(a0 * (1.0 - sung) / 0.55, 0.0, 1.0));
}

void main() {
    frag_color = vec4(split(v_uv, false), split(v_uv, true));
}
