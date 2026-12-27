// The letters: r how much of one is here, and times that: g its opacity, b its light (0 to come, 1 sung, 2 being sung),
// a 1 the sung line's or the title's, 0 the next one's
in vec2 v_uv;
in vec2 v_tex;
flat in vec4 v_word;
flat in vec4 v_size;
flat in vec4 v_rect;
flat in vec2 v_tex_step;
out vec4 frag_color;

float text(vec2 at) { return v_size.y > 0.5 ? stvis_sample_image(u_track_text_tex, at).r : stvis_sample_image(u_lyrics_tex, at).r; }

void main() {
    vec2 d = fwidth(v_tex) * 0.25, e = vec2(d.x, -d.y);
    float c = 0.25 * (text(v_tex + d) + text(v_tex - d) + text(v_tex + e) + text(v_tex - e));
    if (c < 0.01) discard;
    frag_color = c * vec4(1.0, v_word.x, v_word.y, 1.0 - v_size.z);
}
