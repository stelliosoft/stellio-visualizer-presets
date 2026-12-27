// The tops of the letters that snow can lie on: r how deep it lies there, in screen heights; g 1 while it slips off.
// Flat tops hold it, slopes shed it, a gap under a stroke stays bare
#include "shaders/common.glsl"
in vec2 v_uv;
in vec2 v_tex;
flat in vec4 v_word;
flat in vec4 v_size;
out vec4 frag_color;

float ink(vec2 p) { return stvis_sample_target(u_pass_2, p).r; }

void main() {
    float H = v_size.x, d = max(0.028 * H, 1.0 / u_resolution.y);
    if (v_word.z < 0.01 || v_word.w > 0.99 || v_size.z > 0.5) discard;
    float here = clamp(ink(v_uv) - ink(v_uv + vec2(0.0, d)), 0.0, 1.0);
    if (here < 0.08) discard;
    float flat_ = 0.4 * here, roof = 0.0, most = here;
    for (int j = 1; j < 4; j++) {
        vec2 x = vec2(float(j) * 0.018 * H / aspect(), 0.0), u = vec2(0.0, d);
        float r = clamp(ink(v_uv + x) - ink(v_uv + x + u), 0.0, 1.0), l = clamp(ink(v_uv - x) - ink(v_uv - x + u), 0.0, 1.0);
        flat_ += (0.4 - 0.1 * float(j)) * (r + l); most = max(most, max(r, l));
        roof = max(roof, ink(v_uv + vec2(0.0, (0.02 + 0.075 * float(j)) * H)));
    }
    flat_ = clamp((flat_ / (1.6 * most) - 0.46) / 0.42, 0.0, 1.0) * smoothstep(0.08, 0.35, here) * (1.0 - roof); // at the end of a stroke half of the reads miss: it rounds off to nothing there
    float n = stvis_sample_image(u_asset_0, vec2(v_uv.x * aspect() / H * 0.09 + v_size.w, v_size.w * 3.7)).r;
    float deep = 0.112 * H * sqrt(flat_) * (0.80 + 0.40 * n) * v_word.z;
    if (deep < 1.0e-5) discard;
    frag_color = vec4(deep, v_word.w > 0.0 ? 1.0 : 0.0, 0.0, 1.0);
}
