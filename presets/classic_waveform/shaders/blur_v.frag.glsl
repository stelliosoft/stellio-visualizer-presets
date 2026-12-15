in vec2 v_uv;
out vec4 frag_color;

float gauss_w(int ai) {
    if (ai == 0) return 0.227027;
    if (ai == 1) return 0.1945946;
    if (ai == 2) return 0.1216216;
    if (ai == 3) return 0.054054;
    return 0.016216;
}

void main() {
    vec2 step_uv = vec2(0.0, 1.45 / max(u_resolution.y, 1.0));
    vec3 sum = vec3(0.0);
    for (int i = -4; i <= 4; i++) {
        vec3 c = stvis_sample_target(u_pass_0, clamp(v_uv + step_uv * float(i), 0.001, 0.999)).rgb;
        sum += c * gauss_w(abs(i));
    }
    frag_color = vec4(sum, 1.0);
}
