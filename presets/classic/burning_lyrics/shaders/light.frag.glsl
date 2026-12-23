// The light of the fire and of the open cover, shrunk for the blur in `glow`: every part of the heat counted, so thin
// flames make no streaks. a: where the word being sung is, fainter
// the words still to come, and every word while the cover lies behind them
#include "shaders/common.glsl"
#include "shaders/reveal.glsl"
in vec2 v_uv;
out vec4 frag_color;

void main() {
    vec2 px = 1.0 / u_resolution;
    vec4 cov = stvis_fetch(u_pass_2, ivec2(6, 0));
    vec3 acc = stvis_fetch(u_pass_2, ivec2(4, 0)).rgb, c = vec3(0.0);
    float word = 0.0, all = 0.32 * smoothstep(0.0, 0.3, cov.x);
    for (int i = 0; i < 12; i++) {
        vec2 at = v_uv + (vec2(float(i % 4), float(i / 4)) - vec2(1.5, 1.0)) * px / vec2(4.0, 3.0);
        vec4 h = stvis_sample_target(u_pass_0, at);
        if ((i + i / 4) % 2 == 0) { // every other one will do for the letters
            vec4 k = stvis_sample_target(u_pass_3, at);
            word += k.r * max(max(clamp((k.b - 1.0) * 0.5, 0.0, 1.0), k.g < 0.0 ? 0.30 : 0.0), all) / 6.0;
        }
        c += fire(h.r, acc, h.ba) / 12.0;
    }
    if (cov.x > 0.001) {
        vec2 q = cover_uv(v_uv);
        vec3 art = stvis_sample_target(u_pass_1, vec2(clamp(q.x, 0.01, 0.99) * 0.5, clamp(q.y, 0.01, 0.99))).rgb;
        c += art * art * 0.5 * inside(q) * smoothstep(0.0, 0.1, off_paper(q, vec3(0.5), cov.x, reveal_way().xy));
    }
    frag_color = vec4(c, word * words_over(cov.x));
}
