// Left half: the cover now. Right half: the one before it, kept from the frame the song changed
in vec2 v_uv;
out vec4 frag_color;

void main() {
    ivec2 at = ivec2(gl_FragCoord.xy);
    bool fresh = stvis_fetch(u_pass_1, ivec2(6, 0)).z == 0.0;
    vec3 c;
    float shape; // the cover's own: a round one has clear corners
    if (at.x < 256) { vec4 t = stvis_sample_image(u_cover_tex, vec2(v_uv.x * 2.0, v_uv.y)); c = t.rgb * t.a; shape = t.a; }
    else { vec4 t = stvis_fetch(u_pass_0, fresh ? at - ivec2(256, 0) : at); c = t.rgb; shape = t.a; }
    if (fresh && at.x >= 256 && at.y == 0) shape = stvis_fetch(u_pass_0, ivec2(at.x - 256, 1)).a; // row 0 there begins with the numbers below
    // a, for `words`, which has no read left for the state: how far the cover is free, in two texels, and the colour it burns in
    float cov = stvis_fetch(u_pass_1, ivec2(6, 0)).x * 255.0;
    float a = at.y > 0 || at.x > 2 ? shape : at.x == 0 ? floor(cov) / 255.0 : at.x == 1 ? fract(cov) : at.x == 2 ? stvis_fetch(u_pass_1, ivec2(7, 0)).x * 0.5 : shape;
    frag_color = vec4(u_frame < 1.0 && at.x >= 256 ? vec3(0.0) : c, a);
}
