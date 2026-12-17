// 64 x 16 blocks of 8 x 8 lyric texels: r the largest change between this frame's lyric texture and last frame's copy,
// g the most text in the block now.
#include "shaders/lib.glsl"
in vec2 v_uv;
out vec4 frag_color;

void main() {
    vec2 base = floor(gl_FragCoord.xy) * 8.0;
    float d = 0.0;
    float text = 0.0;
    for (int j = 0; j < 8; j++) {
        for (int i = 0; i < 8; i++) {
            vec2 uv = (base + vec2(float(i), float(j)) + 0.5) / vec2(512.0, 128.0);
            float now = stvis_sample_image(u_lyrics_tex, uv).r; // red: a blank line is opaque black
            float was = stvis_sample_target(u_pass_0, uv).a;
            d = max(d, abs(now - was));
            text = max(text, now);
        }
    }
    frag_color = vec4(d, text, 0.0, 1.0);
}
