// The tops of the letters that snow can lie on: r how deep it lies there, in screen heights; g 1 while it slips off.
// Piles thickly in uneven mounds on flat tops, thins on gentle curves, slides completely off steep sides/shoulders,
// and stays bare inside closed loops (o, a, d, e, в, р, о...).
#include "shaders/common.glsl"
in vec2 v_uv;
in vec2 v_tex;
flat in vec4 v_word;
flat in vec4 v_size;
flat in vec4 v_rect;
flat in vec2 v_tex_step;
out vec4 frag_color;

// No early return: with one, an Adreno 618 draws bright slivers down the left edge of words
float glyph(vec2 t) {
    vec2 lo = v_rect.xy, hi = v_rect.xy + v_rect.zw;
    vec2 inside = step(lo, t) * step(t, hi);
    return inside.x * inside.y * (v_size.y > 0.5 ? stvis_sample_image(u_track_text_tex, t).r : stvis_sample_image(u_lyrics_tex, t).r);
}

void main() {
    float H = v_size.x;
    vec2 st = max(v_tex_step * 0.022, vec2(v_tex_step.x, v_tex_step.y) * (1.2 / max(H * u_resolution.y, 1.0)));
    float c0 = glyph(v_tex);
    float up = glyph(v_tex + vec2(0.0, st.y));
    float here = clamp(c0 - up, 0.0, 1.0);
    if (here < 0.08) discard;

    // Physical snow angle of repose (~48 deg): thick on flat tops, tapers cleanly off curves, zero on steep shoulders
    float dn = glyph(v_tex - vec2(0.0, st.y));
    float lt = glyph(v_tex - vec2(st.x, 0.0));
    float rt = glyph(v_tex + vec2(st.x, 0.0));
    vec2 grad = vec2(rt - lt, up - dn);
    float ny = -grad.y / max(length(grad), 1.0e-4);
    float slope_raw = smoothstep(0.64, 0.96, ny);
    if (slope_raw < 0.01) discard;
    float slope_dome = pow(slope_raw, 0.72);

    // Sky-occlusion check within THIS word only (step <= 0.09, narrower than any letter stroke, early exit on hit)
    float roof = 0.0;
    float slant = -side() * 0.09;
    float heights[6] = float[6](0.055, 0.125, 0.200, 0.280, 0.365, 0.455);
    for (int j = 0; j < 6; j++) {
        float fh = heights[j];
        roof = max(roof, glyph(v_tex + vec2(slant * fh * v_tex_step.x, fh * v_tex_step.y)));
        if (roof > 0.65) discard;
    }
    float sky = 1.0 - smoothstep(0.20, 0.65, roof);
    if (sky < 0.01) discard;

    // Horizontal support width: wide flat bars (T, E, П, Г, Б) accumulate visibly thicker drifts than narrow curves/stems
    float span = 0.30, wsum = 0.30;
    for (int j = 1; j <= 2; j++) {
        float w = j == 1 ? 0.25 : 0.15;
        float ox = (j == 1 ? 0.032 : 0.068) * v_tex_step.x;
        float r_body = glyph(v_tex + vec2(ox, -0.042 * v_tex_step.y));
        float r_open = 1.0 - glyph(v_tex + vec2(ox, 0.055 * v_tex_step.y));
        float l_body = glyph(v_tex + vec2(-ox, -0.042 * v_tex_step.y));
        float l_open = 1.0 - glyph(v_tex + vec2(-ox, 0.055 * v_tex_step.y));
        span += w * (r_body * r_open + l_body * l_open);
        wsum += 2.0 * w;
    }
    float support = clamp(span / wsum, 0.0, 1.0);
    float profile = pow(smoothstep(0.10, 0.80, support), 0.55) * (0.48 + 0.52 * support);

    // Narrow interior troughs (bottom cup of u, v, s): snow nestles gently
    float wall_l = glyph(v_tex + vec2(-0.085 * v_tex_step.x, 0.095 * v_tex_step.y));
    float wall_r = glyph(v_tex + vec2( 0.085 * v_tex_step.x, 0.095 * v_tex_step.y));
    profile *= 1.0 - 0.50 * min(wall_l, wall_r);

    // Richer uneven organic drift mounds so snow thickness genuinely varies across every word and bar
    float xw = v_uv.x * aspect() / max(H, 0.01);
    float n_broad = stvis_sample_image(u_asset_0, vec2(xw * 0.15 + v_size.w * 2.3, v_size.w * 3.7)).r;
    float n_lump  = stvis_sample_image(u_asset_0, vec2(xw * 0.40 - v_size.w * 1.1, v_size.w * 1.9 + 0.37)).g;
    float organic = (0.56 + 0.78 * n_broad) * (0.82 + 0.36 * n_lump);

    float deep = 0.165 * H * slope_dome * sky * profile * smoothstep(0.08, 0.35, here) * organic * v_word.z;
    if (deep < 1.0e-5) discard;
    frag_color = vec4(deep, v_word.w > 0.0 ? 1.0 : 0.0, support, 1.0);
}
