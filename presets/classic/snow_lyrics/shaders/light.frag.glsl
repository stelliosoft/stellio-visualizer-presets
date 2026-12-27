// What gives light, shrunk for the blur in `glow`: r the letters by how they shine and the snow on them, g where words are
in vec2 v_uv;
out vec4 frag_color;
void main() {
    vec2 px = 1.0 / u_resolution;
    float lit = 0.0, near = 0.0;
    for (int i = 0; i < 8; i++) {
        vec2 at = v_uv + (vec2(float(i % 4), float(i / 4)) - vec2(1.5, 0.5)) * px / vec2(4.0, 2.0);
        vec4 k = stvis_sample_target(u_pass_0, at);
        lit += k.g * (0.18 + 0.32 * k.b / max(k.r, 0.01) + 0.55 * max(k.b / max(k.r, 0.01) - 1.0, 0.0)) / 8.0;
        lit += 0.5 * smoothstep(0.40, 0.68, stvis_sample_target(u_pass_1, at).r) / 8.0;
        near += k.g * k.a / 8.0;
    }
    frag_color = vec4(lit, near, 0.0, 1.0);
}
