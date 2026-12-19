// The flames at half size, as light over whatever is behind them. They draw back from the word being sung, so it can be
// read. a: how dark it is round it (fainter round the words to come, and round every word while the cover lies behind them)
#include "shaders/common.glsl"
in vec2 v_uv;
out vec4 frag_color;

void main() {
    vec2 q = v_uv * vec2(aspect(), 1.0);
    float way = stvis_fetch(u_pass_2, ivec2(9, 0)).z, fine = way > 0.5 && way < 1.5 ? 0.35 : 1.0;
    vec3 lick = stvis_sample_image(u_asset_0, q * 4.0 - sign(drive(way, v_uv).y + 0.01) * vec2(0.05, 0.7) * mod(u_time, 1000.0)).rgb; // small licks the air is too coarse for
    vec4 h = stvis_sample_target(u_pass_0, v_uv + (lick.rg - 0.5) * vec2(0.022, 0.030) * fine);
    vec3 acc = stvis_fetch(u_pass_2, ivec2(4, 0)).rgb;
    vec3 c = fire(h.r * mix(1.0, 0.62 + 0.45 * lick.b + 0.35 * lick.r, fine), acc, h.ba) * 0.85;
    float halo = smoothstep(0.015, 0.22, stvis_sample_target(u_pass_1, v_uv).a);
    frag_color = vec4(shown(c * (1.0 - 0.96 * halo)), halo);
}
