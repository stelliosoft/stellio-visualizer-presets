// The snow that lies on them: r how much of it is here; g how far under its surface, 0..1 of its depth; b 1 while it slips off
#include "shaders/common.glsl"
in vec2 v_uv;
in vec2 v_tex;
flat in vec4 v_word;
flat in vec4 v_size;
out vec4 frag_color;

void main() {
    if (v_word.z < 0.01 || v_word.w > 0.99 || v_size.z > 0.5) discard;
    float H = v_size.x, px = 1.0 / u_resolution.y, s = max(px, 0.165 * H / 14.0), best = -1.0, deep = 1.0, going = 0.0;
    float sag = 0.22 + 0.35 * stvis_sample_image(u_asset_0, vec2(v_uv.x * aspect() / H * 0.35, v_size.w)).g;
    for (int k = -4; k < 14; k++) {
        float d = float(k) * s;
        vec4 e = stvis_sample_target(u_pass_2, v_uv - vec2(0.0, d));
        float f = k < 0 ? e.r * sag + d : e.r - d; // under the edge it hangs over the letter a little
        if (e.r > 0.0 && f > best) { best = f; deep = e.r; going = e.g; }
        if (k == 0 && e.r > 0.0) best = max(best, e.r);
    }
    float c = smoothstep(-0.6, 0.6, best / px) * smoothstep(1.0, 3.0, deep / px) * (1.0 - v_word.w);
    if (c < 0.004) discard;
    frag_color = vec4(c, clamp(best / deep, 0.0, 1.0) * c, going * c, 1.0);
}
