// One direction of a gaussian over the 48 x 48 picture (u_pass_0)
vec3 blur_line(vec2 uv, vec2 dir) {
    float sigma = 2.1 * clamp(stvis_param(2), 0.3, 2.0);
    vec3 sum = vec3(0.0);
    float total = 0.0;
    for (int i = -10; i <= 10; i++) {
        float x = float(i);
        float w = exp(-0.5 * x * x / (sigma * sigma));
        sum += w * stvis_sample_target(u_pass_0, uv + dir * x / 48.0).rgb;
        total += w;
    }
    return sum / total;
}
