in vec2 v_uv;
out vec4 frag_color;

// Fast value noise & FBM for turbulent rising flames
float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float vnoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = hash21(i);
    float b = hash21(i + vec2(1.0, 0.0));
    float c = hash21(i + vec2(0.0, 1.0));
    float d = hash21(i + vec2(1.0, 1.0));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm4(vec2 p) {
    float v = 0.0;
    float a = 0.52;
    mat2 rot = mat2(0.80, 0.60, -0.60, 0.80);
    for (int i = 0; i < 4; i++) {
        v += a * vnoise(p);
        p = rot * p * 2.04 + vec2(13.7, 7.3);
        a *= 0.50;
    }
    return v;
}

float fbm2(vec2 p) {
    float v = 0.62 * vnoise(p);
    mat2 rot = mat2(0.80, 0.60, -0.60, 0.80);
    v += 0.38 * vnoise(rot * p * 2.07 + vec2(9.1, 4.7));
    return v;
}

// Rich blackbody-inspired fire color ramp with 3 flame styles (preserves fiery orange/crimson saturation)
vec3 flame_color(float t, int mode) {
    float x = clamp(t, 0.0, 1.45);
    vec3 c0, c1, c2, c3;
    if (mode == 1) {
        // Blue Plasma
        c0 = vec3(0.015, 0.03, 0.18);
        c1 = vec3(0.04, 0.28, 0.92);
        c2 = vec3(0.24, 0.78, 1.38);
        c3 = vec3(1.25, 1.62, 1.95);
    } else if (mode == 2) {
        // Hellfire Violet
        c0 = vec3(0.12, 0.008, 0.18);
        c1 = vec3(0.62, 0.05, 0.82);
        c2 = vec3(1.25, 0.28, 1.08);
        c3 = vec3(1.85, 1.18, 1.68);
    } else {
        // Classic Fire: deep coal crimson -> molten orange -> blazing gold -> white-hot core
        c0 = vec3(0.22, 0.012, 0.002);
        c1 = vec3(0.95, 0.16, 0.008);
        c2 = vec3(1.48, 0.62, 0.035);
        c3 = vec3(1.95, 1.48, 0.62);
    }

    vec3 col = mix(vec3(0.0), c0, smoothstep(0.0, 0.22, x));
    col = mix(col, c1, smoothstep(0.20, 0.58, x));
    col = mix(col, c2, smoothstep(0.55, 0.98, x));
    col = mix(col, c3, smoothstep(0.96, 1.42, x));
    return col;
}

// Sample lyrics alpha with safe out-of-bounds fade
float sample_lyrics_mask(vec2 luv) {
    if (luv.x <= 0.003 || luv.x >= 0.997 || luv.y <= 0.003 || luv.y >= 0.997) {
        return 0.0;
    }
    vec4 s = stvis_sample_image(u_lyrics_tex, luv);
    float edge_x = smoothstep(0.003, 0.025, luv.x) * (1.0 - smoothstep(0.975, 0.997, luv.x));
    float edge_y = smoothstep(0.003, 0.04, luv.y) * (1.0 - smoothstep(0.96, 0.997, luv.y));
    return max(s.a, max(s.r, max(s.g, s.b))) * edge_x * edge_y;
}

void main() {
    float fire_intensity = clamp(stvis_param(0), 0.3, 2.0);
    int flame_mode = int(stvis_param(1) + 0.5);

    float fire_surge = stvis_mod(0);
    float ft = stvis_mod(1);
    float heat_wave = stvis_mod(5);
    float firebed_h = stvis_mod(6);

    float aspect = u_resolution.x / max(u_resolution.y, 1.0);
    bool has_lyrics = (u_has_lyrics > 0.5);

    // 1) Deep obsidian charcoal atmosphere + subtle warm glow & faint optional cover tint
    vec3 bg = flame_color(0.08 + 0.09 * (1.0 - v_uv.y), flame_mode) * 0.20;
    if (u_has_cover > 0.5) {
        vec3 cov = pow(max(stvis_sample_image(u_cover_tex, v_uv).rgb, vec3(0.0)), vec3(2.2));
        float cov_lum = dot(cov, vec3(0.299, 0.587, 0.114));
        bg += mix(vec3(cov_lum), cov, 0.55) * 0.022 * (1.0 - 0.55 * v_uv.y);
    }

    // 2) Smooth organic volumetric firebed (zero vertical FFT striping!)
    // Sample broad low-frequency audio wave across x instead of raw per-column FFT bins
    float sx = abs(v_uv.x * 2.0 - 1.0);
    float spec_smooth = (
        stvis_fft(clamp(sx * 0.35 + 0.02, 0.0, 0.95), 0.0) +
        stvis_fft(clamp(sx * 0.35 + 0.08, 0.0, 0.95), 0.0) +
        stvis_fft(clamp(sx * 0.35 + 0.14, 0.0, 0.95), 0.0)
    ) * 0.333;

    vec2 fp = vec2((v_uv.x - 0.5) * max(aspect, 0.62) * 4.4, v_uv.y * 4.2);
    float qx = fbm4(fp * 0.95 - vec2(0.0, ft * 1.25)) - 0.5;
    float qy = fbm4(fp * 1.10 + vec2(4.2, -ft * 1.65)) - 0.5;
    vec2 warped_fp = fp + vec2(qx * 1.45, qy * 0.95);
    float fire_billow = fbm4(warped_fp * 1.45 - vec2(0.0, ft * 2.15));
    float fire_detail = fbm2(warped_fp * 3.10 - vec2(qx * 1.2, ft * 3.45));
    float fire_field = mix(fire_billow, fire_detail, 0.38);

    float bed_reach = has_lyrics
        ? (firebed_h * (0.76 + 0.36 * fire_intensity) + spec_smooth * 0.11 * fire_intensity)
        : (0.48 + 0.28 * fire_surge + spec_smooth * 0.26 + u_bass * 0.043) * clamp(0.62 + 0.38 * fire_intensity, 0.45, 1.35);

    float y_norm = v_uv.y / max(bed_reach, 0.14);
    float bed_density = (1.0 - y_norm) * 1.08 + (fire_field - 0.42) * (0.95 + 0.35 * fire_surge);
    float bed_mask = smoothstep(0.04, 0.82, bed_density) * (1.0 - smoothstep(0.02, 1.28, y_norm));

    // Keep rich fiery gradient (deep red tips -> bright orange body -> golden-white base cores)
    float base_glow = exp(-v_uv.y * (has_lyrics ? 13.0 : 7.0)) * (0.32 + 0.11 * u_bass + 0.25 * fire_detail);
    float bed_heat = (bed_mask * (0.58 + 0.55 * fire_field + 0.22 * spec_smooth) + base_glow) * (0.65 + 0.35 * fire_intensity);
    vec3 col = bg + flame_color(bed_heat, flame_mode) * (has_lyrics ? 0.95 : 1.18);

    // 3) Synced Lyrics with Continuous Turbulent FBM Flames Rising Directly Off the Letters
    if (has_lyrics) {
        // Aspect-safe centered lyric framing (works cleanly on portrait phones & widescreen desktop)
        float box_h = clamp(0.26 * aspect, 0.19, 0.36);
        float box_w = clamp(box_h * 3.65 / max(aspect, 0.25), 0.58, 0.92);
        vec2 box_center = vec2(0.50, 0.50);
        vec2 luv = (v_uv - (box_center - vec2(box_w, box_h) * 0.5)) / vec2(box_w, box_h);

        // Precompute rich continuous turbulent flame flow field once per pixel
        vec2 p_flow = vec2((v_uv.x - 0.5) * max(aspect, 0.62) * 7.8, v_uv.y * 7.8);
        float flow_x = fbm4(p_flow * 0.82 - vec2(0.0, ft * 1.95)) - 0.5;
        float flow_y = fbm2(p_flow * 1.35 + vec2(3.7, -ft * 2.75)) - 0.5;
        float tongue_field = fbm4(p_flow * 1.45 + vec2(flow_x * 2.1, -ft * 3.15));
        float wisp_field = fbm2(p_flow * 2.95 + vec2(flow_x * 2.8, -ft * 4.40));

        // Continuous smooth 12-tap vertical advection with per-column tongue height variation (zero flat ceiling, zero grain!)
        float ign = fract(52.9829189 * fract(dot((floor(v_uv * u_resolution) + 0.5), vec2(0.06711056, 0.00583715))));
        float base_reach = (0.45 + 0.17 * u_bass + 0.11 * u_energy + 0.32 * u_beat_impulse) * fire_intensity;
        float local_reach = base_reach * (0.48 + 1.05 * tongue_field);
        float flame_accum = 0.0;
        float core_flame = 0.0;

        for (int i = 0; i < 12; i++) {
            float fi = (float(i) + 0.35 + 0.30 * ign) / 12.0;
            // Non-linear vertical reach + continuous turbulent vertical displacement
            float rise_y = (fi * fi * 0.40 + fi * 0.60) * local_reach + flow_y * 0.12 * fi;
            // Curling horizontal sway that widens organically as flame rises
            float curl = (flow_x * (0.075 + 0.16 * fi) + sin(fi * 6.283 + ft * 3.2 + p_flow.x * 0.9) * 0.018 * fi)
                       * (0.65 + 0.55 * heat_wave);

            vec2 su = luv - vec2(curl, rise_y);
            float m = sample_lyrics_mask(su);

            // Narrow and carve into flickering flame tongues with height
            float carve = smoothstep(0.14 + fi * 0.48, 0.78 + fi * 0.16, mix(tongue_field, wisp_field, fi * 0.55) + (1.0 - fi) * 0.34);
            float taper = 1.0 - smoothstep(0.0, 1.0, fi);
            float w = taper * taper;
            flame_accum += m * carve * w * 0.28;
            core_flame += m * w * taper * 0.18;
        }

        // Crisp letter core + subtle heat-shimmer aura
        float text_core = sample_lyrics_mask(luv);
        float aura = (
            sample_lyrics_mask(luv + vec2(0.008, 0.0)) +
            sample_lyrics_mask(luv - vec2(0.008, 0.0)) +
            sample_lyrics_mask(luv + vec2(0.0, 0.022)) +
            sample_lyrics_mask(luv - vec2(0.0, 0.022))
        ) * 0.25;

        // Rising turbulent flames anchored to every letter
        float lyric_heat = (flame_accum * 1.45 + core_flame * 0.72 + aura * 0.30) * (0.72 + 0.38 * fire_intensity);
        vec3 lyric_flames = flame_color(lyric_heat * (0.78 + 0.48 * tongue_field), flame_mode);
        col += lyric_flames * (1.05 + 0.095 * u_energy);

        // Warm incandescent progress sweep across the lyric line
        float prog = clamp(u_lyric_progress, 0.0, 1.0);
        float sung = 1.0 - smoothstep(prog - 0.04, prog + 0.06, luv.x);
        float sweep_d = (luv.x - prog) * 14.0;
        float sweep_front = exp(-sweep_d * sweep_d);

        // Crisp, glowing molten-gold / white-hot letters
        vec3 unsung_col = flame_color(0.74 + 0.16 * tongue_field, flame_mode) * 0.92;
        vec3 sung_col = flame_color(1.18 + 0.18 * wisp_field + 0.14 * u_beat_impulse, flame_mode) * 1.18;
        vec3 sweep_col = flame_color(1.42, flame_mode) * 1.25;
        vec3 letter_col = mix(unsung_col, sung_col, sung) + sweep_col * sweep_front * 0.55;

        // Subtle dark contrast rim behind letters so text stays razor-sharp over flames
        col *= (1.0 - aura * 0.38 * (1.0 - text_core));
        col = mix(col, max(col * 0.35, letter_col), smoothstep(0.08, 0.70, text_core));
        col += letter_col * text_core * (0.28 + 0.22 * sung + 0.24 * sweep_front);
    }

    frag_color = vec4(max(col, vec3(0.0)), 1.0);
}
