in vec2 v_uv;
out vec4 frag_color;

// Vertical blur at 1/4 scale, about as wide as bloom_h
void main() {
    vec2 step_uv = vec2(0.0, 0.75 / max(u_resolution.y, 1.0));
    vec3 sum = vec3(0.0);
    float wsum = 0.0;
    for (int i = -6; i <= 6; i++) {
        float w = exp(-float(i * i) / 18.0);
        sum += stvis_sample_target(u_pass_0, clamp(v_uv + step_uv * float(i), 0.001, 0.999)).rgb * w;
        wsum += w;
    }
    frag_color = vec4(sum / wsum, 1.0);
}
