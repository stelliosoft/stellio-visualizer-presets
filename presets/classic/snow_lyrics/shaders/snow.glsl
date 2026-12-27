// Shared snow geometry and shading for both the letters and the paused cover.
// Requires common.glsl and u_asset_0 (noise.png).

// Smooth top-to-bottom organic dissolve field in [0.04, 0.96] across the cover UV cq in [0, 1]^2.
// Erodes naturally from the top and upper corners downward into falling snow clumps and flakes.
float cover_dissolve_field(vec2 cq) {
    vec2 s = vec2(u_track_seed * 3.7, u_track_seed * 7.1);
    float n1 = stvis_sample_image(u_asset_0, cq * 2.2 + s).r;
    float n2 = stvis_sample_image(u_asset_0, cq * 6.5 - s * 1.3).g;
    float rim = 1.0 - 4.0 * cq.x * (1.0 - cq.x); // 0 in middle, 1 at left/right edges
    float base = (1.0 - cq.y) * 0.72 + 0.14 - 0.12 * rim;
    float wave = (n1 - 0.5) * 0.20 + (n2 - 0.5) * 0.10;
    return clamp(base + wave, 0.04, 0.96);
}

// Smooth, natural snow cap profile along the cover's top edge at x in [0, 1].
// Rounded, irregular pillows right up to the corners (never tapering to sharp paper points).
// Returns vec2(height_above, overhang_below) in cover-height units.
vec2 cover_cap_profile(float x) {
    float s = u_track_seed * 6.2832;
    // Rounded dome corners with subtle left/right asymmetry (not sharp wedge tips)
    float end_l = pow(smoothstep(0.0, 0.045, x), 0.42);
    float end_r = pow(smoothstep(0.0, 0.055, 1.0 - x), 0.42);
    float end_taper = end_l * end_r;
    // Uneven natural snowdrifts: 2-3 asymmetric soft mounds
    float w1 = sin(x * 6.2832 * 1.15 + s) * 0.28;
    float w2 = sin(x * 6.2832 * 2.35 - s * 1.7) * 0.16;
    float w3 = sin(x * 6.2832 * 3.90 + s * 0.6) * 0.07;
    float drift = 0.86 + w1 + w2 + w3 + 0.14 * (x - 0.5) * side();
    float h = 0.034 * max(drift, 0.30) * end_taper;
    // Gentle irregular overhang lip dipping slightly over the top edge of the cover
    float lip_wave = 0.5 + 0.32 * sin(x * 6.2832 * 2.6 + s * 2.1) + 0.18 * sin(x * 6.2832 * 5.2 - s * 0.9);
    float sag = (0.005 + 0.010 * clamp(lip_wave, 0.0, 1.0)) * end_taper;
    return vec2(h, sag);
}

// Discrete, non-repeating procedural snow grains & small clumps (no tiled static noise).
vec2 hash22(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.xx + p3.yz) * p3.zy);
}

float snow_speck_layer(vec2 uv, float cells, float seed, float density) {
    vec2 g = uv * cells + vec2(seed * 17.3, seed * 29.1);
    vec2 id = floor(g), f = fract(g);
    vec2 h = hash22(id + seed * 11.7);
    if (h.x > density) return 0.0;
    vec2 center = 0.22 + 0.56 * hash22(id * 1.37 + 4.2);
    float rad = mix(0.09, 0.24, h.y * h.y);
    float d = length(f - center);
    return smoothstep(rad, rad * 0.25, d) * (0.65 + 0.35 * h.y);
}

// Realistic 3D snow shading: soft high-albedo winter snow lit from above,
// smooth translucent rolloff into a subtle cool sky-blue shadow only on the tucked underside
// (no flat blue stripe), fine crystalline grain, and rare crisp micro-glints.
mediump vec3 shade_snow(mediump float v_pos, mediump float thick, mediump float nx, mediump vec3 n_med, mediump vec3 n_fine) {
    // Organic dome height variation so shadow depth varies naturally across the mound (breaks any flat band)
    mediump float v_var = clamp(v_pos + (n_med.r - 0.5) * 0.16, 0.0, 1.0);
    mediump float ny = mix(-0.55, 0.96, smoothstep(0.0, 0.85, v_var));
    mediump vec2 bump = (n_med.rg - 0.5) * 0.20 + (n_fine.rg - 0.5) * 0.06;
    mediump vec3 N = normalize(vec3(nx * 0.48 + bump.x, ny + bump.y, 0.72 + 0.18 * (1.0 - abs(ny))));
    mediump vec3 L = normalize(vec3(-0.18 * side(), 0.88, 0.44));
    mediump float ndl = dot(N, L);
    mediump float wrap = clamp((ndl + 0.56) / 1.56, 0.0, 1.0);
    mediump float lit = smoothstep(0.04, 0.94, wrap);
    // Subtle underside tuck shadow only in the very bottom ~25% of the overhang
    mediump float under = smoothstep(0.30, 0.0, v_var);
    mediump float ao = 1.0 - 0.13 * under * (0.75 + 0.25 * n_med.b);
    // High-albedo snow palette: bright white crest rolling smoothly into soft pale ice-blue underside
    mediump vec3 cool_col = mix(vec3(0.62, 0.74, 0.90), vec3(0.84, 0.90, 0.97), lit);
    mediump vec3 lit_col = vec3(0.975, 0.990, 1.00);
    mediump vec3 col = mix(cool_col, lit_col, smoothstep(0.24, 0.80, lit) * (1.0 - 0.45 * under)) * ao;
    // Fine crystalline snow grain (subtle, crisp, never cottony)
    col *= 1.0 + (n_fine.r - 0.5) * 0.055;
    // Rare crisp ice-crystal micro-glints on sunlit snow
    mediump float glint = smoothstep(0.962, 0.995, n_fine.b) * smoothstep(0.50, 0.88, lit) * smoothstep(0.35, 0.82, v_pos);
    col += vec3(0.20, 0.24, 0.30) * glint;
    return clamp(col, 0.0, 1.0);
}
