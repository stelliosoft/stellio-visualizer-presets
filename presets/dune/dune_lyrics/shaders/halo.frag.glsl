// A soft blur of the split lyrics (quarter size): the shade around letters, their cast shadow and the voice glow.
// rgb: the blurred current line, next line and the line that left; a: "text within reach", any lyric texel in a
// window reaching 40 texels below (the dust lifted off the letters rises that far), 8 above and 36 to each side, so
// the scene skips the grain work elsewhere.
in vec2 v_uv;
out vec4 frag_color;

void main() {
    vec4 s = vec4(0.0);
    for (int j = 0; j < 4; j++) {
        for (int i = 0; i < 4; i++) {
            vec2 o = (vec2(float(i), float(j)) - 1.5) * vec2(3.0 / 512.0, 3.0 / 128.0);
            s += stvis_sample_target(u_pass_0, v_uv + o);
        }
    }
    float reach = 0.0;
    for (int j = -2; j < 11; j++) {
        for (int i = -3; i <= 3; i++) {
            vec4 p = stvis_sample_target(u_pass_0, v_uv + vec2(float(i) * 12.0 / 512.0, -float(j) * 4.0 / 128.0));
            reach = max(reach, max(max(p.r, p.g), p.b));
        }
    }
    frag_color = vec4(s.rgb / 16.0, reach);
}
