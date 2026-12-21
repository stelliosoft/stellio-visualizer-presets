in vec3 v_stem;
out vec4 frag_color;

void main() {
    float edge = 1.0 - smoothstep(1.0 - 1.5 * fwidth(v_stem.x), 1.0, abs(v_stem.x));
    vec3 bark = mix(u_palette_secondary.rgb, vec3(0.5), 0.3) * (0.5 + 0.6 * (1.0 - v_stem.x * v_stem.x));
    frag_color = vec4(mix(bark, u_palette_accent.rgb * 1.3 + 0.2, v_stem.y), edge * v_stem.z);
}
