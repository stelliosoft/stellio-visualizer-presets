// The quad of a word, PAD (left and right, down, up: of its height) wider than it; none where SNOW is asked for and no snow lies
layout(location=0) in vec2 a_quad_pos;
#include "shaders/common.glsl"
#include "shaders/place.glsl"
out vec2 v_uv;
out vec2 v_tex;
flat out vec4 v_word;     // opacity, light, snow on it, how far that snow is gone
flat out vec4 v_size;     // its height in screen heights, 1 the title's picture, 1 the next line, a number of its own
flat out vec4 v_rect;     // this word's rect in its text texture
flat out vec2 v_tex_step; // 1 word-height (x, y) in text texture coordinates

void main() {
    Word w = word_at(gl_InstanceIndex);
    vec4 b = word_box();
    vec2 lo = -w.h - vec2(PAD.x, PAD.y) * 2.0 * w.h.y, hi = w.h + vec2(PAD.x, PAD.z) * 2.0 * w.h.y, d = mix(lo, hi, a_quad_pos * 0.5 + 0.5);
    v_uv = vec2(b.x + (w.c.x + d.x) * b.z, b.y + b.w - (w.c.y - d.y) * b.z * aspect());
    v_tex = w.rect.xy + (d / max(w.h, vec2(1.0e-5)) * 0.5 + 0.5) * w.rect.zw;
    v_word = vec4(w.seen, w.light, w.snow, w.going);
    v_size = vec4(2.0 * w.h.y * b.z * aspect(), w.title ? 1.0 : 0.0, w.next ? 1.0 : 0.0, fract(float(gl_InstanceIndex) * 0.618 + u_track_seed * 7.0));
    v_rect = w.rect;
    v_tex_step = vec2((w.h.y / max(w.h.x, 1.0e-5)) * w.rect.z, w.rect.w);
    bool there = w.h.y > 0.0;
#ifdef SNOW
    there = there && w.snow >= 0.01 && w.going <= 0.99 && !w.next;
#endif
    gl_Position = there ? vec4(v_uv * 2.0 - 1.0, 0.0, 1.0) : vec4(2.0, 2.0, 0.0, 1.0);
}
