// Left half (x < 256, y < 256): current cover; right half (x >= 256, y < 256): previous cover latched on track change.
// Row 256: guard copy of row 255. Row 257: state texels 3 and 4 mirrored for `words` (which has no target read left for `state`).
in vec2 v_uv;
out vec4 frag_color;

void main() {
    ivec2 at = ivec2(gl_FragCoord.xy);
    if (at.y == 257) {
        if (at.x == 0) frag_color = stvis_fetch(u_pass_1, ivec2(3, 0));
        else if (at.x == 1) frag_color = stvis_fetch(u_pass_1, ivec2(4, 0));
        else frag_color = vec4(0.0);
        return;
    }
    int y = min(at.y, 255);
    bool fresh = stvis_fetch(u_pass_1, ivec2(4, 0)).y == 0.0;
    if (at.x < 256) {
        vec2 uv = vec2((float(at.x) + 0.5) / 256.0, (float(y) + 0.5) / 256.0);
        vec4 t = stvis_sample_image(u_cover_tex, uv);
        float shape = t.a * u_has_cover;
        frag_color = vec4(t.rgb * shape, shape);
    } else {
        if (u_frame < 1.0) { frag_color = vec4(0.0); return; }
        frag_color = stvis_fetch(u_pass_0, fresh ? ivec2(at.x - 256, y) : ivec2(at.x, y));
    }
}
