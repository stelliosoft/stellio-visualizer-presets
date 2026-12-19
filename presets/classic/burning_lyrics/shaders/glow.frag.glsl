// That light spread wide: a core and a long tail, read whole from a tiny picture
in vec2 v_uv;
out vec4 frag_color;
void main() {
    vec2 px = 1.0 / vec2(stvis_target_size(u_pass_0));
    vec4 c = vec4(0.0); float sum = 0.0;
    vec2 f = fract(v_uv / px - 0.5);
    for (int i = 0; i < 64; i++) { // whole texels, each weighed by its distance and none cut off at the rim: no squares
        vec2 d = vec2(float(i % 8), float(i / 8)) - 3.0 - f, n = max(1.0 - d * d / 16.0, 0.0);
        float r = dot(d, d), w = (exp(-r / 2.2) + 0.22 * exp(-r / 12.0)) * n.x * n.x * n.y * n.y;
        c += stvis_sample_target(u_pass_0, v_uv + d * px) * w; sum += w;
    }
    frag_color = c / sum;
}
