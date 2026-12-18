in vec2 v_uv;
out vec4 frag_color;

// Bright pass + horizontal blur at 1/4 scale. Two rows of 13 taps, 2 full-res px apart (bilinear),
// so a thin streak anywhere in the 4x4 block is caught and the glow does not flicker.
void main() {
    vec2 px = 1.0 / (u_resolution * 4.0);             // one full-res pixel (this target is 1/4 scale)
    float thresh = 0.25;
    vec3 sum = vec3(0.0);
    float wsum = 0.0;
    for (int i = -6; i <= 6; i++) {
        float w = exp(-float(i * i) / 18.0);
        for (int j = 0; j < 2; j++) {
            vec2 uv = v_uv + vec2(float(i) * 2.0 + 0.5, float(j) * 2.0 - 1.0) * px;
            vec3 c = stvis_sample_target(u_pass_0, clamp(uv, 0.001, 0.999)).rgb;
            float m = max(max(c.r, c.g), c.b);
            c *= max(0.0, m - thresh) / (m + 1e-4);
            sum += c * w;
            wsum += w;
        }
    }
    frag_color = vec4(sum / wsum, 1.0);
}
