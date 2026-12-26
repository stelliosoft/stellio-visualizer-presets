// That light spread wide: a core and a long tail, read whole from a tiny picture
in vec2 v_uv;
out vec4 frag_color;
void main() {
    vec2 px = 1.0 / vec2(stvis_target_size(u_pass_0));
    vec4 c = vec4(0.0); float sum = 0.0;
    vec2 f = fract(v_uv / px - 0.5);
    vec2 core[6], tail[6];
    for (int i = 0; i < 6; i++) {
        vec2 d = float(i) - 2.0 - f, n = max(1.0 - d * d / 9.0, 0.0);
        core[i] = exp(-d * d / 2.2) * n * n; tail[i] = exp(-d * d / 12.0) * n * n;
    }
    for (int y = 0; y < 6; y++) for (int x = 0; x < 6; x++) { // whole texels, each weighed by its distance and none cut off at the rim: no squares
        float w = core[x].x * core[y].y + 0.22 * tail[x].x * tail[y].y;
        c += stvis_sample_target(u_pass_0, v_uv + (vec2(x, y) - 2.0 - f) * px) * w; sum += w;
    }
    frag_color = c / sum;
}
