in vec2 v_uv;
out vec4 frag_color;

void main() {
    float w0 = 0.227027;
    float w1 = 0.1945946;
    float w2 = 0.1216216;
    float w3 = 0.054054;
    float w4 = 0.016216;
    vec2 step_uv = vec2(1.15 / max(u_resolution.x, 1.0), 0.0);
    float thresh = 0.42;
    vec3 sum = vec3(0.0);

    for (int i = -4; i <= 4; i++) {
        vec3 c = stvis_sample_target(u_pass_0, clamp(v_uv + step_uv * float(i), 0.001, 0.999)).rgb;
        float lum = dot(c, vec3(0.2126, 0.7152, 0.0722));
        float k = max(0.0, lum - thresh) / (lum + 1e-4);
        c *= k;
        int ai = abs(i);
        float w = (ai == 0) ? w0 : ((ai == 1) ? w1 : ((ai == 2) ? w2 : ((ai == 3) ? w3 : w4)));
        sum += c * w;
    }
    frag_color = vec4(sum, 1.0);
}
