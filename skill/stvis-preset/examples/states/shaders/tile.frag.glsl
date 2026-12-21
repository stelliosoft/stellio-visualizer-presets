in vec2 v_cell;
in vec2 v_quad;
in vec3 v_look;
out vec4 frag_color;

void main() {
    // the exact point of the cover while whole, the tile's one colour when loose; no cover: the accent colour
    vec3 c = mix(stvis_sample_image(u_cover_tex, v_cell + v_quad / 192.0).rgb, stvis_sample_image(u_cover_tex, v_cell).rgb, v_look.x);
    c = mix(pow(u_palette_accent.rgb, vec3(1.0 / 2.2)), c, u_has_cover);
    float round_off = 1.0 - smoothstep(0.7, 1.0, length(v_quad)); // a square at home, a soft dot when loose
    frag_color = vec4(min(c * v_look.y, 1.0), v_look.z * mix(1.0, round_off, v_look.x));
}
