// The letters, the paused cover with snow on it, the falling snow from both, and realistic 3D snow caps on the letters.
// u_pass_0: covers   u_pass_1: ink   u_pass_2: cap   u_pass_3: loose
#include "shaders/common.glsl"
#include "shaders/snow.glsl"
in vec2 v_uv;
flat in vec4 v_cov;  // cov_alpha, dissolve, cov_snow, mode
flat in vec4 v_cov2; // word_vis, swap_t, prev_has_cover, prev_dissolve
out mediump vec4 frag_color;

// Sample cover artwork + shape alpha, crossfading cleanly from previous cover on track change while paused
vec4 sample_cover_art(vec2 cq, float swap_t) {
    vec2 edge_aa = fwidth(cq) * 0.75 + 0.001;
    float in_x = smoothstep(0.0, edge_aa.x, cq.x) * smoothstep(0.0, edge_aa.x, 1.0 - cq.x);
    float in_y = smoothstep(0.0, edge_aa.y, cq.y) * smoothstep(0.0, edge_aa.y, 1.0 - cq.y);
    float box = in_x * in_y;
    vec2 cc = clamp(cq, 0.0, 1.0);
    vec4 cur = stvis_sample_image(u_cover_tex, cc);
    float ca = cur.a * u_has_cover * box;
    vec4 cur_pm = vec4(cur.rgb * ca, ca);
    if (swap_t < 0.996) {
        vec2 puv = vec2(0.5 + 0.5 * clamp(cc.x, 0.002, 0.998), clamp(cc.y, 0.002, 0.998) * (256.0 / 258.0));
        vec4 prv_pm = textureLod(sampler2D(u_pass_0, u_pass_0_smp), puv, 0.0) * box;
        return mix(prv_pm, cur_pm, smoothstep(0.0, 1.0, swap_t));
    }
    return cur_pm;
}

float cover_shape_at(vec2 cq, float swap_t) {
    if (cq.x < 0.0 || cq.x > 1.0 || cq.y < 0.0 || cq.y > 1.0) return 0.0;
    float ca = stvis_sample_image(u_cover_tex, cq).a * u_has_cover;
    if (swap_t < 0.996) {
        vec2 puv = vec2(0.5 + 0.5 * clamp(cq.x, 0.002, 0.998), clamp(cq.y, 0.002, 0.998) * (256.0 / 258.0));
        float pa = textureLod(sampler2D(u_pass_0, u_pass_0_smp), puv, 0.0).a;
        return mix(pa, ca, smoothstep(0.0, 1.0, swap_t));
    }
    return ca;
}

void main() {
    vec4 ink = stvis_sample_target(u_pass_1, v_uv);
    vec4 gone = stvis_sample_target(u_pass_3, v_uv);
    vec2 wq = v_uv * vec2(aspect(), 1.0);
    mediump vec4 r = vec4(0.0);

    // 1. Paused cover with a bit of snow on its top edge and a light dusting (turns to snow on Play)
    if (v_cov.x > 0.002) {
        vec4 cb = cover_box();
        vec2 cq = (v_uv - cb.xy) / max(cb.zw, vec2(1.0e-5));
        if (cq.x > -0.05 && cq.x < 1.05 && cq.y > -0.05 && cq.y < 1.09) {
            mediump float vis = smoothstep(0.0, 1.0, v_cov.x);
            mediump float swap_t = v_cov2.y;
            mediump float cov_snow = smoothstep(0.0, 1.0, v_cov.z) * vis;
            mediump vec3 n_med = stvis_sample_image(u_asset_0, wq * 9.0 + u_track_seed * 2.1).rgb;
            mediump vec3 n_fine = stvis_sample_image(u_asset_0, wq * 34.0 - u_track_seed * 3.7).rgb;

            // Soft backdrop shadow that fades cleanly to exact 0.0 well inside the +-0.05 margin (zero visible box)
            vec2 sd_box = max(abs(cq - 0.5) - 0.5, 0.0);
            float dist_box = length(sd_box);
            mediump float drop_sh = exp(-dist_box * dist_box * 1100.0) * smoothstep(0.048, 0.0, dist_box) * 0.28 * vis * (1.0 - smoothstep(0.05, 0.65, v_cov.y));
            drop_sh *= cover_shape_at(clamp(cq, 0.0, 1.0), swap_t) * cover_shape_at(vec2(0.06), swap_t);
            r = vec4(vec3(0.003, 0.008, 0.020) * drop_sh, drop_sh);

            // Cover picture & dissolve-to-snow front
            mediump float intact = 1.0;
            mediump float snowify = 0.0;
            mediump float front = -1.0;
            if (v_cov.y > 0.001) {
                float D = cover_dissolve_field(clamp(cq, 0.0, 1.0));
                front = v_cov.y - D;
                mediump float jit = (n_fine.r - 0.5) * 0.045 + (n_med.g - 0.5) * 0.028;
                intact = smoothstep(0.024, -0.024, front + jit);
                snowify = smoothstep(-0.080, 0.008, front + jit * 0.85);
            }

            vec4 art_pm = sample_cover_art(cq, swap_t);
            mediump float art_a = art_pm.a * vis * intact;
            if (art_a > 0.002) {
                mediump vec3 art = art_pm.rgb / max(art_pm.a, 1.0e-4);

                // Light dusting of crisp fine snow grains + a few tiny soft clumps near the upper edge; artwork stays crystal clear
                if (cov_snow > 0.005 && snowify < 0.98) {
                    mediump float upper = smoothstep(0.58, 0.985, cq.y);
                    mediump float s_fine  = snow_speck_layer(cq, 72.0, u_track_seed + 1.1, 0.025 + 0.16 * upper);
                    mediump float s_med   = snow_speck_layer(cq, 38.0, u_track_seed + 3.7, 0.008 + 0.09 * upper);
                    mediump float s_clump = snow_speck_layer(cq, 20.0, u_track_seed + 6.3, 0.004 + 0.045 * upper);
                    mediump float dust_a = clamp((0.60 * s_fine + 0.74 * s_med + 0.82 * s_clump) * cov_snow * (1.0 - snowify), 0.0, 0.80);
                    mediump vec3 dust_col = mix(vec3(0.86, 0.92, 0.99), vec3(0.975, 0.99, 1.0), n_fine.r);
                    art = mix(art, dust_col, dust_a);
                }

                // Conversion front on Play: cover turns cleanly into bright powdery snow right before breaking into falling flakes
                if (snowify > 0.002) {
                    mediump vec3 front_snow = mix(vec3(0.84, 0.91, 0.99), vec3(0.98, 0.992, 1.0), clamp(0.48 + 0.52 * n_fine.r, 0.0, 1.0));
                    art = mix(art, front_snow, snowify);
                }
                r = mix(r, vec4(art, 1.0), art_a);
            }

            // Cover's top snow cap (rounded ends at corners, fine crystalline grain, smooth soft contact shadow)
            if (cov_snow > 0.005 && cq.x > -0.006 && cq.x < 1.006 && cq.y > 0.58 && cq.y < 1.08) {
                float cx = clamp(cq.x, 0.002, 0.998);
                float y_top = 1.0;
                float rim_ok = smoothstep(-0.003, 0.003, cq.x) * smoothstep(1.003, 0.997, cq.x);
                if (cover_shape_at(vec2(cx, 0.998), swap_t) < 0.5) {
                    float lo = 0.55, hi = 1.0;
                    for (int k = 0; k < 9; k++) {
                        float mid = 0.5 * (lo + hi);
                        if (cover_shape_at(vec2(cx, mid), swap_t) > 0.5) lo = mid; else hi = mid;
                    }
                    y_top = 0.5 * (lo + hi);
                    float yt_r = cover_shape_at(vec2(clamp(cx + 0.02, 0.0, 1.0), y_top), swap_t);
                    float yt_l = cover_shape_at(vec2(clamp(cx - 0.02, 0.0, 1.0), y_top), swap_t);
                    rim_ok *= smoothstep(0.58, 0.92, y_top) * (0.5 + 0.5 * min(yt_r + yt_l, 1.0));
                }
                vec2 prof = cover_cap_profile(cx) * cov_snow * rim_ok;
                if (prof.x > 0.001) {
                    // Single short, soft contact shadow cast by the snow overhang onto the cover's top edge
                    mediump float sh_dist = (y_top - prof.y) - cq.y;
                    if (sh_dist > -0.003 && sh_dist < 0.016 && art_a > 0.01) {
                        mediump float sh = smoothstep(0.016, 0.0, sh_dist) * smoothstep(-0.003, 0.002, sh_dist) * smoothstep(0.004, 0.016, prof.x);
                        sh *= sh;
                        r.rgb *= 1.0 - vec3(0.30, 0.22, 0.13) * sh * art_a;
                    }
                    // Smooth natural snow-cap SDF with delicate fine grain (no torn-paper/cotton fuzz)
                    mediump float sd = min(y_top + prof.x - cq.y, cq.y - (y_top - prof.y));
                    mediump float grain_jit = (n_med.b - 0.5) * 0.0012 + (n_fine.r - 0.5) * 0.0010;
                    mediump float fw = max(fwidth(cq.y) * 0.95, 0.0016);
                    mediump float cmask = smoothstep(-fw, fw, sd + grain_jit);
                    if (cmask > 0.003) {
                        mediump float v_pos = clamp((cq.y - (y_top - prof.y)) / max(prof.x + prof.y, 1.0e-4), 0.0, 1.0);
                        mediump float thick = smoothstep(0.0, 0.022, sd);
                        float h_r = cover_cap_profile(clamp(cx + 0.02, 0.0, 1.0)).x * cov_snow * rim_ok;
                        mediump float nx = clamp((prof.x - h_r) * 32.0, -1.0, 1.0);
                        mediump vec3 csnow = shade_snow(v_pos, thick, nx, n_med, n_fine);
                        r = mix(r, vec4(csnow, 1.0), cmask);
                    }
                }
            }
        }
    }

    // 2. Letters: dim cold blue to come, bright icy pale-blue being sung (so white snow still reads on it!), pale ice blue sung
    mediump float w = fwidth(ink.r) * 0.7 + 0.02;
    mediump float letter = smoothstep(0.5 - w, 0.5 + w, ink.r);
    mediump float k = 1.0 / max(ink.r, 0.01), light = ink.b * k;
    mediump float a = letter * ink.g * k;
    mediump vec3 lc = mix(vec3(0.40, 0.52, 0.69), vec3(0.58, 0.74, 0.93), min(light, 1.0));
    lc = mix(lc, vec3(0.84, 0.92, 1.0), clamp(light - 1.0, 0.0, 1.0));
    a = max(a, gone.b * 0.9);
    if (ink.r < 0.02) lc = vec3(0.58, 0.74, 0.93);
    if (a > 0.001) r = mix(r, vec4(lc, 1.0), a);

    // 3. Falling snow (from leaving letters AND from the dissolving cover): discrete bright falling clumps & snow grains (no grey lace)
    if (gone.r > 0.002) {
        vec2 fq = (v_uv + vec2(-side() * 0.04 * gone.g / aspect(), 0.24 * gone.g)) * vec2(aspect(), 1.0);
        mediump float sp_lg = snow_speck_layer(fq, 36.0, u_track_seed + 2.3, 0.48);
        mediump float sp_md = snow_speck_layer(fq, 68.0, u_track_seed + 5.1, 0.58);
        mediump float sp_sm = snow_speck_layer(fq + vec2(0.0, 0.06 * gone.g), 115.0, u_track_seed + 8.7, 0.55);
        mediump float lumps = clamp(sp_lg * 0.95 + sp_md * 0.85 + sp_sm * 0.65, 0.0, 1.0);
        mediump float apart = smoothstep(0.02, 0.16, gone.g);
        mediump float dust = smoothstep(0.0, 0.75, gone.r) * mix(0.75 * max(lumps, 0.30), 0.92 * lumps, apart);
        mediump vec3 fall_col = mix(vec3(0.84, 0.91, 0.99), vec3(0.985, 0.995, 1.0), clamp(sp_lg + 0.5 * sp_md, 0.0, 1.0));
        r = mix(r, vec4(fall_col, 1.0), dust * (1.0 - 0.65 * a));
    }

    // 4. Realistic 3D snow caps resting on the letters (single soft contact shadow, no stepped bands)
    vec4 cap_c = stvis_sample_target(u_pass_2, v_uv);
    if (cap_c.r > 0.005 || a > 0.01) {
        mediump float cap_up = 0.0;
        if (a > 0.01 && cap_c.r < 0.95) {
            vec2 sh_off = vec2(-0.0005 * side() / aspect(), 0.0030);
            cap_up = stvis_sample_target(u_pass_2, v_uv + sh_off).r;
        }
        if (cap_c.r > 0.005 || cap_up > 0.02) {
            mediump vec3 n_med = stvis_sample_image(u_asset_0, wq * 9.5 + u_track_seed * 2.3).rgb;
            mediump vec3 n_fine = stvis_sample_image(u_asset_0, wq * 32.0 - u_track_seed * 4.1).rgb;

            // Crisp-soft powdery snow boundary at full screen resolution
            mediump float edge_jit = (n_med.g - 0.5) * 0.032 + (n_fine.r - 0.5) * 0.024;
            mediump float fw = max(fwidth(cap_c.r) * 0.95, 0.048);
            mediump float cap_mask = smoothstep(0.50 - fw, 0.50 + fw, cap_c.r + edge_jit * smoothstep(0.05, 0.35, cap_c.r));

            // ONE continuous soft short contact shadow directly from the smooth SDF ramp (zero stepped bands!)
            if (a > 0.01 && cap_mask < 0.99) {
                mediump float sh = smoothstep(0.04, 0.85, cap_up);
                sh = sh * sh * (1.0 - cap_mask) * letter;
                r.rgb *= 1.0 - vec3(0.30, 0.22, 0.12) * sh;
            }

            if (cap_mask > 0.003) {
                mediump float cap_r = stvis_sample_target(u_pass_2, v_uv + vec2(0.0024 / aspect(), 0.0)).r;
                mediump float nx = clamp((cap_c.r - cap_r) * 4.6, -1.0, 1.0);
                mediump float v_pos = cap_c.g;
                mediump float thick = smoothstep(0.46, 0.95, cap_c.r);
                mediump vec3 snow = shade_snow(v_pos, thick, nx, n_med, n_fine);
                r = mix(r, vec4(snow, 1.0), cap_mask);
            }
        }
    }

    frag_color = r;
}
