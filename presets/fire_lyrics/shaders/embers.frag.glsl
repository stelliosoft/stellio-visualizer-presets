in vec2 v_uv;
in vec4 v_color;
in float v_stretch;
out vec4 frag_color;

void main() {
    float r2 = dot(v_uv, v_uv);
    if (r2 > 1.0) discard;
    float core = exp(-r2 * 16.0);
    float halo = exp(-r2 * 3.8) * (1.0 - r2);
    vec3 col = v_color.rgb * (halo * 0.72 + core * 1.45) + vec3(core * 0.28);
    float a = v_color.a * (halo * 0.80 + core);
    frag_color = vec4(col * a, a);
}
