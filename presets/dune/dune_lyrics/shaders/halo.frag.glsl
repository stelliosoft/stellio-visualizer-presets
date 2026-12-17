// A soft blur of the split lyrics (quarter size): the shade around letters, their cast shadow and the voice glow.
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
    frag_color = s / 16.0;
}
