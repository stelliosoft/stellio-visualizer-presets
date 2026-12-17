// 8 x 2 maxima of the 64 x 16 change and text blocks, so the state pass reads 16 texels, not 1024.
in vec2 v_uv;
out vec4 frag_color;

void main() {
    ivec2 base = ivec2(floor(gl_FragCoord.xy)) * 8;
    vec2 d = vec2(0.0);
    for (int j = 0; j < 8; j++) {
        for (int i = 0; i < 8; i++) d = max(d, stvis_fetch(u_pass_0, base + ivec2(i, j)).rg);
    }
    frag_color = vec4(d, 0.0, 1.0);
}
