in vec2 v_uv;
in vec4 v_color;
in float v_glow;
out vec4 frag_color;

void main() {
    float r2 = dot(v_uv, v_uv);
    if (r2 > 1.0) discard;
    float core = exp(-r2 * 18.0);
    float halo = exp(-r2 * 4.2) * (1.0 - r2);
    vec3 col = v_color.rgb * (halo * 0.80 + core * 1.25 * v_glow) + vec3(core * 0.16 * v_glow);
    float a = v_color.a * (halo * 0.85 + core);
    frag_color = vec4(col * a, a);
}
