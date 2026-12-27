// The snow that lies on the letters:
// r: smooth SDF coverage (0 outside by margin, 0.5 at exact snow surface, 1.0 deep inside)
// g: vertical 3D dome profile (0 at overhanging bottom lip .. 1 at sunlit top crest)
// b: 1 while slipping off, weighted by coverage
#include "shaders/common.glsl"
in vec2 v_uv;
in vec2 v_tex;
flat in vec4 v_word;
flat in vec4 v_size;
flat in vec4 v_rect;
flat in vec2 v_tex_step;
out vec4 frag_color;

void main() {
    if (v_word.z < 0.01 || v_word.w > 0.99 || v_size.z > 0.5) discard;
    float H = v_size.x, px = 1.0 / u_resolution.y;
    float max_h = 0.23 * H;
    float s = max(px, max_h / 14.0);
    float best_sd = -1.0;
    float best_vpos = 0.5;
    float best_deep = 0.0;
    float best_going = 0.0;

    // Gentle uneven overhanging lip below the letter's top edge
    float xw = v_uv.x * aspect() / max(H, 0.01);
    vec2 n_sag = stvis_sample_image(u_asset_0, vec2(xw * 0.16 + v_size.w * 1.7, v_size.w * 2.9)).rg;
    float sag = 0.15 + 0.18 * smoothstep(0.20, 0.84, 0.65 * n_sag.r + 0.35 * n_sag.g);

    for (int k = -4; k <= 14; k++) {
        float d = float(k) * s;
        vec4 e = stvis_sample_target(u_pass_2, v_uv - vec2(0.0, d));
        if (e.r <= 0.0) continue;
        float top_h = e.r;
        float bot_h = e.r * sag;
        float sd = min(top_h - d, d + bot_h);
        if (sd > best_sd) {
            best_sd = sd;
            best_deep = top_h + bot_h;
            best_vpos = clamp((d + bot_h) / max(best_deep, 1.0e-5), 0.0, 1.0);
            best_going = e.g;
        }
    }

    float margin = max(2.8 * px, 0.030 * H);
    if (best_sd <= -margin || best_deep < 0.55 * px) discard;
    float sdf = clamp(0.5 + 0.5 * best_sd / margin, 0.0, 1.0);
    float vis = smoothstep(0.55, 2.0, best_deep / px) * (1.0 - v_word.w);
    sdf *= vis;
    if (sdf < 0.004) discard;
    float cov = smoothstep(0.35, 0.65, sdf);
    frag_color = vec4(sdf, best_vpos, best_going * cov, 1.0);
}
