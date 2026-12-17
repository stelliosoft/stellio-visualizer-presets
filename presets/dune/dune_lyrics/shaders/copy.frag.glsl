// This frame's lyric texture, kept for the next frame's change test and for freezing the line when it leaves.
in vec2 v_uv;
out vec4 frag_color;

// Coverage from red, not alpha: the text is premultiplied white, and a blank line binds an opaque black texel (alpha 1).
void main() {
    frag_color = vec4(stvis_sample_image(u_lyrics_tex, v_uv).r);
}
