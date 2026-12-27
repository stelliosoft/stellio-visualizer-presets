// What has let go: r the snow that slides off the letters or falls from the dissolving cover and breaks into flakes/powder,
// g how long it has been falling, b the letters of a line that is over, on their way out
#include "shaders/common.glsl"
#include "shaders/snow.glsl"
in vec2 v_uv;
flat in vec4 v_now;  // seconds since words changed, how they changed, falling speed, bass
flat in vec4 v_cov;  // cov_alpha, dissolve, cov_snow, mode
flat in vec4 v_cov2; // word_vis, swap_t, prev_has_cover, prev_dissolve
out vec4 frag_color;

void main() {
    if (u_frame < 2.0) { frag_color = vec4(0.0); return; }
    float dt = clamp(u_dt, 0.001, 0.05) * v_now.z;
    vec2 q = v_uv * vec2(aspect(), 1.0);
    vec3 n = stvis_sample_image(u_asset_0, q * 3.1 + u_track_seed).rgb;
    vec3 m = stvis_sample_image(u_asset_0, q * 9.0).rgb;

    // Look slightly higher to carry falling snow age downward smoothly
    float age = max(stvis_sample_target(u_pass_1, v_uv).g,
                max(stvis_sample_target(u_pass_1, v_uv + vec2(0.0, 0.008)).g,
                    stvis_sample_target(u_pass_1, v_uv + vec2(0.0, 0.020)).g));
    // Clumps accelerate downward at varied speeds and clear the cover box cleanly over ~1.2-1.4s
    float t = max(age - 0.025 * n.r, 0.0);
    float v = min(0.09 * smoothstep(0.0, 0.03, age) + (1.35 + 0.85 * n.g) * t, 0.62);
    float drift_x = ((m.r - 0.5) * 0.28 + (n.b - 0.5) * 0.16 + side() * 0.065) * t / aspect();
    vec2 from = v_uv + vec2(drift_x, v + (m.g - 0.5) * 0.24 * t) * dt;
    vec4 p = stvis_sample_target(u_pass_1, from);
    float r = max(p.r * exp(-dt * (0.42 + 2.6 * p.g)) - dt * 0.36 * p.g * m.b, 0.0);
    float a = r > 0.003 ? p.g + dt : 0.0;

    // 1. Snow of a letter word that leaves, and all letter snow the moment a line turns
    vec4 cap = stvis_sample_target(u_pass_2, v_uv);
    float cap_cov = smoothstep(0.40, 0.62, cap.r);
    bool turn = v_now.x == 0.0 && v_now.y < 1.5;
    float add = turn ? cap_cov : cap.b * (1.0 - exp(-dt * 22.0));

    // 2. Cover turning to snow on Play: inject the newly dissolved strip and its top snow cap into the same falling snow
    if (v_cov.w > 0.5 && v_cov.x > 0.01) {
        vec4 cb = cover_box();
        vec2 cq = (v_uv - cb.xy) / max(cb.zw, vec2(1.0e-5));
        if (cq.x > -0.01 && cq.x < 1.01 && cq.y > -0.01 && cq.y < 1.07) {
            float cov_vis = smoothstep(0.0, 1.0, v_cov.x);
            if (cq.x >= 0.0 && cq.x <= 1.0 && cq.y >= 0.0 && cq.y <= 1.0) {
                float shape = stvis_sample_image(u_cover_tex, cq).a * u_has_cover;
                if (shape > 0.15) {
                    float D = cover_dissolve_field(cq);
                    float d_prev = v_cov2.w, d_now = v_cov.y;
                    float band = smoothstep(d_prev - 0.048, d_prev + 0.004, D) * smoothstep(d_now + 0.032, d_now - 0.014, D);
                    // Discrete snow clumps (not a continuous sheet) so it immediately scatters into falling flakes & crumbs
                    float edge_soft = smoothstep(0.0, 0.12, cq.x) * smoothstep(0.0, 0.12, 1.0 - cq.x);
                    float clumps = smoothstep(0.36, 0.86, 0.40 * n.g + 0.60 * m.r);
                    float cov_add = band * clumps * shape * cov_vis * mix(0.25, 0.88, edge_soft);
                    add = max(add, cov_add);
                }
            }
            // Cover's top snow cap immediately slips off into falling lumps when Play starts
            if (v_cov.z > 0.02 && cq.x >= 0.0 && cq.x <= 1.0 && cq.y > 0.90 && cq.y < 1.07) {
                vec2 prof = cover_cap_profile(cq.x);
                float sd = min(1.0 + prof.x - cq.y, cq.y - (1.0 - prof.y));
                float cap_here = smoothstep(-0.004, 0.006, sd) * smoothstep(0.4, 0.6, stvis_sample_image(u_cover_tex, vec2(cq.x, 0.985)).a) * u_has_cover * cov_vis;
                add = max(add, cap_here * 0.95);
            }
        }
    }

    a = mix(a, 0.0, clamp(add / max(r + add, 0.01), 0.0, 1.0));
    r = turn ? max(r, add) : min(r + add * (1.0 - r), 1.0);
    vec4 ink = stvis_sample_target(u_pass_3, v_uv);
    float old = turn && ink.r > 0.0 ? ink.g * ink.a / max(ink.r, 0.01) : max(stvis_sample_target(u_pass_1, v_uv).b - dt * 9.0, 0.0);
    frag_color = vec4(r, a, old, 1.0);
}
