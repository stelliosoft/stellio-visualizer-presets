// Phosphor screen at half resolution: decays the last frame per channel (red and blue faster than green, so trails age
// to a deeper green) and deposits this frame's sweep. reads: phos:prev, trace, info.
#include "shaders/common.glsl"
in vec2 v_uv;
out vec4 frag_color;

void main() {
    vec3 fr = scope_frame();
    vec2 P = scope_pos(v_uv, fr);
    float px = scope_px(fr);
    float dt = clamp(u_dt, 0.0, 0.1);
    float pers = clamp(stvis_param(0), 0.2, 2.5);
    vec4 st = stvis_fetch(u_pass_2, ivec2(4, 0));
    vec4 inf = stvis_fetch(u_pass_2, ivec2(0, 0));
    // the afterglow holds while sweeps repeat the same shape (a held note stacks into one bright trace) and lets go
    // fast when the music changes shape, so changes never leave a tangle of unrelated ghosts
    float hold = mix(0.35, 1.0, smoothstep(0.55, 0.92, inf.w));
    vec3 tau = vec3(0.05, 0.09, 0.065) * pers * hold;
    // the phosphor spreads a little as it fades, so older sweeps soften into one smear rather than stacked copies
    vec2 tx = 1.0 / max(u_resolution, vec2(1.0)) * clamp(dt * 30.0, 0.0, 2.0);
    vec3 pv = 0.25 * (stvis_sample_target(u_pass_0, v_uv + vec2(tx.x, tx.y)).rgb + stvis_sample_target(u_pass_0, v_uv - vec2(tx.x, tx.y))
        .rgb + stvis_sample_target(u_pass_0, v_uv + vec2(tx.x, -tx.y)).rgb + stvis_sample_target(u_pass_0, v_uv + vec2(-tx.x, tx.y)).rgb);
    vec3 col = max(pv, vec3(0.0)) * exp(-dt / tau);

    float n_new = stvis_fetch(u_pass_2, ivec2(5, 0)).x;
    float gain = scope_amp(fr) / max(st.y, 0.02);
    float w = 0.6 * px;
    if (n_new > 0.5 && abs(P.y) < min(inf.z * 1.6 * gain, scope_amp(fr) * 1.12) + 4.0 * w) {
        float b;
        SCOPE_BEAM(u_pass_1, P, px, fr.y, gain, scope_amp(fr), w, b);
        col += scope_tint(st.z) * (0.45 * clamp(dt * 30.0, 0.0, 2.0)) * b;
    }
    frag_color = vec4(min(col, vec3(60.0)), 1.0);
}
