// 0 the words that were just here, blown away. Then a quad a word, from 1: 0..63 the sung line, 64..127 the next one, 128 the title, 129 the artist.
// `instances` is 5 times that many: the lowest tier draws a fifth
layout(location=0) in vec2 a_quad_pos;
#include "shaders/common.glsl"
out vec2 v_tex;
flat out vec4 v_time;  // when it is sung: start, end; when the wind takes it; which picture (0 lyrics, 1 title)
flat out vec4 v_rect;
out vec2 v_in;
flat out float v_dim;
flat out vec4 v_air;   // how far it is in flakes: gathering 0..1; the way the wind carries it (yz); its height over its width (w)

// Where a word of the picture stands while its line waits, small, under the sung one
void waiting(int line, vec4 r, float tall, out vec2 c, out vec2 h) {
    vec4 L = stvis_lyric_line(line);
    float s = 0.80 * min(1.0, 0.9025 / max(L.z, 0.01));
    c = vec2(0.5 + (r.x + 0.5 * r.z - L.x - 0.5 * L.z) * s, tall - 0.055 - (r.y + 0.5 * r.w - L.y) * 0.25 * s);
    h = vec2(0.5 * r.z, 0.125 * r.w) * s;
}
// 0 waiting .. 1 in its place, in 0.5 s, whole just as its line starts: the small word goes to flakes, they fly up and
// settle as the large one. The first words lead
float risen(float left, int i) { return clamp(1.0 - (left - 0.02 * max(6.0 - float(i), 0.0) + 0.08) / 0.50, 0.0, 1.0); }

float in_flakes(float go) { return stvis_param(3) > 0.5 ? 1.0 - abs(2.0 * go - 1.0) : 1.0 - max(2.0 * go - 1.0, 0.0); }

void main() {
    int id = gl_InstanceIndex - 1, line = id / 64, i = id - 64 * line;
    if (id > 129) { v_tex = v_in = vec2(0.0); v_time = v_rect = v_air = vec4(0.0); v_dim = 0.0; gl_Position = vec4(2.0, 2.0, 0.0, 1.0); return; }
    vec4 s9 = stvis_fetch(u_vpass_0, ivec2(9, 0));
    v_air = vec4(0.0, away(s9.z), 1.0);
    if (id < 0) {
        v_tex = vec2(s9.x, s9.w); v_in = a_quad_pos; v_rect = vec4(0.0); v_dim = 1.0;
        v_time = vec4(0.0, 0.0, 0.0, 2.0);
        gl_Position = s9.x < 1.0 && s9.w < 1.5 ? vec4(a_quad_pos, 0.0, 1.0) : vec4(2.0, 2.0, 0.0, 1.0);
        return;
    }
    vec4 b = word_box(), s8 = stvis_fetch(u_vpass_0, ivec2(8, 0)), r = vec4(0.0);
    float A = aspect(), tall = b.w / (b.z * A);
    vec2 c = vec2(0.0), h = vec2(0.0);
    v_time = vec4(0.0); v_dim = 1.0;
    float nextStart = u_lyric_next_words > 0.5 ? stvis_lyric_word(1, 0).start : 1.0e6;
    if (line == 0 && u_has_lyrics > 0.5 && i < int(u_lyric_words)) {
        StvisWord w = stvis_lyric_word(0, i);
        vec4 l = stvis_fetch(u_vpass_1, ivec2(i, 0));
        r = w.rect;
        vec2 sc, sh;
        waiting(0, r, tall, sc, sh);
        float go = risen(stvis_lyric_word(0, 0).start - u_track_pos, i), up = stvis_param(3) > 0.5 ? smoothstep(0.25, 0.75, go) : 1.0;
        c = mix(sc, l.xy, up); h = mix(sh, l.zw, up); v_air.x = in_flakes(go);
        v_dim = mix(0.62, 1.0, up);
        v_time.xyz = vec3(w.start, w.end, max(min(stvis_lyric_word(0, int(u_lyric_words) - 1).end + 1.2, nextStart - 0.46 - 0.03 * (u_lyric_words - 1.0 - float(i))), w.end + 0.06)); // the first words go first, none before it is sung
        if (u_lyric_timing < 1.5) { v_time.xy = mix(vec2(w.start), vec2(w.end), vec2(float(i), float(i) + 1.0) / u_lyric_words * 0.88); v_time.z = max(min(w.end + 1.2, nextStart - 0.46 - 0.03 * (u_lyric_words - 1.0 - float(i))), v_time.y + 0.06); }
    } else if (line == 1 && i < int(u_lyric_next_words)) {
        StvisWord w = stvis_lyric_word(1, i);
        vec4 l = stvis_fetch(u_vpass_1, ivec2(i, 1));
        float left = w.rect.w > 0.0 ? nextStart - u_track_pos : 99.0;
        float go = risen(left, i);
        r = w.rect;
        vec2 sc, sh;
        waiting(1, r, tall, sc, sh);
        float up = stvis_param(3) > 0.5 ? smoothstep(0.25, 0.75, go) : 1.0;
        c = mix(sc, l.xy, up); h = mix(sh, l.zw, up); v_air.x = in_flakes(go);
        v_time.xyz = vec3(1.0e6, 1.0e6 + 1.0, 1.0e6);
        v_dim = (stvis_param(3) > 0.5 ? mix(0.62, 1.0, up) : smoothstep(0.3, 0.6, go)) * (1.0 - smoothstep(2.8, 3.6, left));
        if (v_dim < 0.01) h = vec2(0.0);
    } else if (id >= 128 && s8.y > 0.002) {
        r = stvis_track_text(id - 128);
        vec4 l = stvis_fetch(u_vpass_1, ivec2(id - 64, 0));
        c = l.xy; h = l.zw;
        v_time = vec4(id == 128 ? 0.0 : 1.0, 1.0, 0.0, 1.0);
        v_dim = s8.y;
    }
    if (r.z <= 0.0) h = vec2(0.0);
    bool loose = v_air.x > 0.0 || (v_time.w < 0.5 && u_track_pos > v_time.z);
    vec2 pad = h.y > 0.0 ? vec2((loose ? 1.3 : 0.02) * h.y) / max(h, vec2(1.0e-4)) : vec2(0.0);
    v_air.w = h.y / max(h.x, 1.0e-4);
    vec2 q = a_quad_pos * (1.0 + pad);
    v_in = q;
    v_rect = r;
    v_tex = r.xy + (q * 0.5 + 0.5) * r.zw;
    vec2 at = vec2(b.x + (c.x + q.x * h.x) * b.z, b.y + b.w - (c.y - q.y * h.y) * b.z * A);
    gl_Position = h.y > 0.0 ? vec4(at * 2.0 - 1.0, 0.0, 1.0) : vec4(2.0, 2.0, 0.0, 1.0);
}
