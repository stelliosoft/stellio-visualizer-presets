in vec2 v_leaf;
in vec2 v_light;
out vec4 frag_color;

void main() {
    float along = v_leaf.x * 0.5 + 0.5, half_ = 0.85 * sin(3.14159 * pow(along, 0.75)) * (1.0 - 0.3 * along);
    float d = half_ - abs(v_leaf.y), shape = smoothstep(0.0, 1.5 * fwidth(v_leaf.y), d);
    vec3 c = mix(u_palette_accent.rgb, u_palette_secondary.rgb, v_light.y * 0.8) * (0.6 + 0.6 * along + 0.5 * u_bass * (1.0 - along) + 0.12 * sign(v_leaf.y));
    c *= 1.0 - 0.35 * (1.0 - smoothstep(0.02, 0.07, abs(v_leaf.y)));       // the rib
    frag_color = vec4(c + v_light.x * (0.3 + 0.5 * u_palette_accent.rgb), shape);
}
