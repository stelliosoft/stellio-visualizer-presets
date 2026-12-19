// This frame's lyric box: r the sung line, g the next one. The frame after, it is also the line that left (hold).
#include "shaders/lib.glsl"
in vec2 v_uv;
out vec4 frag_color;

void main() {
    vec2 sung = lyric_uv(v_uv, 0);
    vec2 next = lyric_uv(v_uv, 1);
    float a = sung.x < 0.0 ? 0.0 : stvis_sample_image(u_lyrics_tex, sung).r;
    float b = next.x < 0.0 || next.x > 1.0 ? 0.0 : stvis_sample_image(u_lyrics_tex, next).r;
    frag_color = vec4(a, b, 0.0, 1.0) * u_has_lyrics;
}
