// The cover shrunk to 48 x 48 in linear light; with no cover, soft clouds of the palette in its place
in vec2 v_uv;
out vec4 frag_color;

void main() {
    vec3 sum = vec3(0.0);
    if (u_has_cover > 0.5) {
        for (int y = 0; y < 3; y++) {
            for (int x = 0; x < 3; x++) {
                vec2 o = ((vec2(float(x), float(y)) + 0.5) / 3.0 - 0.5) / 48.0;
                vec3 c = stvis_sample_image(u_cover_tex, v_uv + o).rgb;
                sum += pow(max(c, vec3(0.0)), vec3(2.2));
            }
        }
        sum /= 9.0;
    } else {
        vec2 p = v_uv;
        sum = pow(max(u_palette_bg.rgb, vec3(0.04)), vec3(2.2));
        vec2 d = p - vec2(0.35, 0.70);
        sum = mix(sum, pow(max(u_palette_accent.rgb, vec3(0.0)), vec3(2.2)), smoothstep(0.42, 0.08, length(d)));
        d = p - vec2(0.66, 0.46);
        sum = mix(sum, pow(max(u_palette_accent.rgb, vec3(0.0)), vec3(2.2)), smoothstep(0.30, 0.05, length(d)));
        d = p - vec2(0.40, 0.20);
        sum = mix(sum, pow(max(u_palette_secondary.rgb, vec3(0.0)), vec3(2.2)), smoothstep(0.36, 0.06, length(d)));
    }
    frag_color = vec4(sum, 1.0);
}
