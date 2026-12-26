// What gives light, shrunk for the blur in `glow`: the word being sung, the frost, the free cover, and the cover behind its
// frost, faint. a: where the word being sung is, fainter the words still to come, and every word while the cover lies free
#include "shaders/common.glsl"
#include "shaders/thaw.glsl"
in vec2 v_uv;
out vec4 frag_color;

void main() {
    vec2 px = 1.0 / u_resolution;
    vec4 cov = stvis_fetch(u_pass_2, ivec2(6, 0));
    vec3 cold = ice(stvis_fetch(u_pass_2, ivec2(4, 0)).rgb, stvis_fetch(u_pass_2, ivec2(7, 0)).x), c = vec3(0.0);
    float word = 0.0, all = 0.32 * smoothstep(0.0, 0.3, cov.x), lit = 0.0, frost = 0.0;
    for (int i = 0; i < 8; i++) {
        vec2 at = v_uv + (vec2(float(i % 4), float(i / 4)) - vec2(1.5, 0.5)) * px / vec2(4.0, 2.0);
        vec4 k = stvis_sample_target(u_pass_3, at);
        float now = clamp((k.b - 1.0) * 0.5, 0.0, 1.0);
        word += k.r * max(max(now, k.g < 0.0 ? 0.30 : 0.0), all) / 8.0;
        lit += k.r * now / 8.0;
        if (i % 3 == 0) frost += stvis_sample_target(u_pass_0, at).g / 3.0;
    }
    float over = words_over(cov.x);
    c = (cold * 0.6 + 0.4) * lit * 1.5 * over + cold * frost * (0.16 + 0.55 * u_beat_impulse * u_beat_impulse) * over;
    vec2 q = cover_uv(v_uv);
    vec4 art = stvis_sample_target(u_pass_1, vec2((clamp(q.x, 0.01, 0.99) + 2.0) / 3.0, clamp(q.y, 0.01, 0.99)));
    if (u_has_cover > 0.5) c += min(pow(art.rgb, vec3(2.2)) * 5.0, 1.0) * inside(q) * mix(0.07, 0.42, smoothstep(0.0, 0.1, thaw(q, 0.5, cov.x, vec2(0.5))) * step(0.001, cov.x));
    frag_color = vec4(c, word * over);
}
