// Glow: horizontal Gaussian of the phosphor at 1/8 resolution. reads: phos.
in vec2 v_uv;
out vec4 frag_color;

float gw(int a) {
    if (a == 0) return 0.1974;
    if (a == 1) return 0.1747;
    if (a == 2) return 0.1210;
    if (a == 3) return 0.0656;
    return 0.0278;
}

void main() {
    vec2 st = vec2(1.0 / max(u_resolution.x, 1.0), 0.0);
    vec3 s = vec3(0.0);
    for (int i = -4; i <= 4; i++) {
        vec2 uv = v_uv + st * float(i);
        vec3 a = stvis_sample_target(u_pass_0, uv - st * 0.25).rgb + stvis_sample_target(u_pass_0, uv + st * 0.25).rgb;
        s += 0.5 * a * gw(abs(i));
    }
    frag_color = vec4(s, 1.0);
}
