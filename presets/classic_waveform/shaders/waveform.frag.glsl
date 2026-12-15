in vec2 v_uv;
out vec4 frag_color;

const float PI = 3.14159265359;

vec3 spectrum_color(float u, float energy) {
    float cr = mix(0.06, 0.92, u * u) + energy * 0.14;
    float cg = mix(0.88, 0.22, u) * (0.85 + 0.20 * sin(u * PI)) + energy * 0.10;
    float cb = mix(1.00, 0.85, u * 0.7) + energy * 0.08;
    return clamp(vec3(cr, cg, cb), vec3(0.04, 0.08, 0.25), vec3(1.0));
}

float find_zero_crossing(float t_off) {
    // Scan first 25% of PCM buffer for a rising-edge zero-crossing to phase-lock the oscilloscope
    const float step_u = 0.25 / 32.0;
    float prev = stvis_pcm(0.0, t_off);
    for (int i = 1; i <= 32; i++) {
        float u = float(i) * step_u;
        float curr = stvis_pcm(u, t_off);
        if (prev <= 0.0 && curr > 0.0) {
            float frac = clamp(-prev / max(curr - prev, 1e-4), 0.0, 1.0);
            return (float(i - 1) + frac) * step_u;
        }
        prev = curr;
    }
    return 0.0;
}

float sample_pcm_smooth(float u_base, float t_off, float smoothness) {
    // 5-tap spatial Gaussian along X, radius controlled by smoothness
    float dx = mix(0.0015, 0.018, smoothness);
    float s0 = stvis_pcm(clamp(u_base - dx * 2.0, 0.0, 1.0), t_off);
    float s1 = stvis_pcm(clamp(u_base - dx,       0.0, 1.0), t_off);
    float s2 = stvis_pcm(clamp(u_base,            0.0, 1.0), t_off);
    float s3 = stvis_pcm(clamp(u_base + dx,       0.0, 1.0), t_off);
    float s4 = stvis_pcm(clamp(u_base + dx * 2.0, 0.0, 1.0), t_off);
    return s0 * 0.12 + s1 * 0.22 + s2 * 0.32 + s3 * 0.22 + s4 * 0.12;
}

float eval_wave(float x_norm, float t_off, float trig_u, float y_scale, float playing, float smoothness) {
    float env = sin(clamp(x_norm, 0.0, 1.0) * PI);
    env = env * (0.35 + 0.65 * env);
    float u_sample = clamp(trig_u + x_norm * 0.75, 0.0, 1.0);
    float s_now = sample_pcm_smooth(u_sample, t_off, smoothness);
    float s_p1  = sample_pcm_smooth(u_sample, t_off - 0.018, smoothness);
    float s_p2  = sample_pcm_smooth(u_sample, t_off - 0.036, smoothness);
    float t_w1 = smoothness * 0.34;
    float t_w2 = smoothness * 0.18;
    float s = (s_now * (1.0 - t_w1 - t_w2) + s_p1 * t_w1 + s_p2 * t_w2) * playing;
    float idle = sin(x_norm * 12.56637 + u_time * 1.4) * 0.04 * (1.0 - playing);
    return (s + idle) * y_scale * env;
}

float seg_dist(vec2 p, vec2 a, vec2 b) {
    vec2 pa = p - a;
    vec2 ba = b - a;
    float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-8), 0.0, 1.0);
    return length(pa - ba * h);
}

void main() {
    float aspect = u_resolution.x / max(u_resolution.y, 1.0);
    float playing = clamp(u_is_playing, 0.0, 1.0);
    float trans = smoothstep(0.0, 1.0, clamp(u_transition, 0.0, 1.0));
    float tc_pulse = exp(-max(u_event_times.y, 0.0) * 3.0) * 0.45;

    float kick = stvis_mod(0) * playing;
    float energy = stvis_mod(1) * playing;
    float bass = stvis_mod(2) * playing;
    float pulse = clamp(bass * 0.75 + kick * 0.70 + tc_pulse, 0.0, 1.3);
    float smoothness = clamp(stvis_param(5), 0.0, 1.0);

    // 1. Deep obsidian studio backdrop + horizon hairline + faint grid
    vec2 p = (v_uv - 0.5) * vec2(1.0, 1.0 / max(aspect, 0.1));
    float r2 = dot(p, p);
    vec3 bg_tint = vec3(0.006 + kick * 0.008, 0.009 + u_low_mid * 0.009, 0.020 + energy * 0.016);
    vec3 accent = vec3(0.08 + u_treble * 0.15, 0.26 + u_low_mid * 0.18, 0.52 + bass * 0.22);

    vec3 col = vec3(0.002, 0.003, 0.007) + bg_tint * exp(-r2 * 1.85);
    float horiz = exp(-abs(p.y) * 5.5) * (0.045 + 0.055 * pulse);
    col += accent * horiz * exp(-p.x * p.x * 1.8);

    float hairline = exp(-abs(p.y) * 260.0) * (0.14 + 0.20 * energy + tc_pulse * 0.35)
                   * smoothstep(0.50, 0.08, abs(p.x));
    col += mix(vec3(0.15, 0.85, 1.0), vec3(0.65, 0.35, 1.0), v_uv.x) * hairline;

    float gx = abs(fract(v_uv.x * 32.0) - 0.5);
    float gy = abs(fract(v_uv.y * 56.0) - 0.5);
    float show_grid = clamp(stvis_param(4), 0.0, 1.0);
    float grid = (smoothstep(0.48, 0.50, gx) + smoothstep(0.48, 0.50, gy)) * 0.006 * exp(-r2 * 1.8) * show_grid;
    col += accent * grid;

    // 2. 64 Mirrored Rounded-Pill Spectrum Bars + Floating Peak-Hold Caps
    vec2 ndc = v_uv * 2.0 - 1.0;
    const float span_w = 1.80;
    const float num_bars = 64.0;
    if (abs(ndc.x) <= span_w * 0.52 && abs(ndc.y) <= 0.54) {
        float u_span = (ndc.x + span_w * 0.5) / span_w;
        float bar_f = clamp(u_span * num_bars, 0.0, num_bars - 0.001);
        float bar_i = floor(bar_f);
        float u_bar = (bar_i + 0.5) / num_bars;
        float local_x = (fract(bar_f) - 0.5) * 2.0; // -1..+1 across cell

        // Symmetric frequency layout: sub-bass in center, sparkling highs on flanks
        float dist_center = abs(u_bar - 0.5) * 2.0;
        float arch = 1.0 - 0.28 * dist_center * dist_center;
        float fft_0 = stvis_fft(dist_center, 0.0);
        float fft_h1 = stvis_fft(dist_center, -0.025);
        float fft_h2 = stvis_fft(dist_center, -0.055);
        float fft_smooth = mix(fft_0, fft_0 * 0.50 + fft_h1 * 0.32 + fft_h2 * 0.18, smoothness);
        float raw_now = (fft_smooth * 0.78 + stvis_fft(dist_center, 0.06) * 0.22) * playing * arch;
        float raw_p1 = stvis_fft(dist_center, -0.10) * playing * arch;
        float raw_p2 = stvis_fft(dist_center, -0.22) * playing * arch;

        float bar_h = clamp(0.018 + raw_now * (0.28 + 0.14 * pulse), 0.015, 0.44);
        float peak_raw = max(raw_now, max(raw_p1 * 0.96, raw_p2 * 0.88));
        float peak_y = clamp(0.024 + peak_raw * (0.28 + 0.14 * pulse) + 0.010, bar_h + 0.008, 0.48);

        float ax = abs(local_x) / 0.56; // crisp dark gap between bars
        float ay = abs(ndc.y);
        float is_lower = step(ndc.y, 0.0);

        float gap = 0.008;
        float cap_r = (span_w / num_bars) * 0.28 * min(aspect, 1.0);
        float body_mid = 0.5 * (gap + bar_h);
        float body_half = max(0.002, 0.5 * (bar_h - gap) - cap_r);
        float dy = max(0.0, abs(ay - body_mid) - body_half);
        float dx = max(0.0, (ax - 0.86) * (span_w / num_bars) * 0.28);
        float d_bar = length(vec2(dx, dy)) - cap_r;

        float body = 1.0 - smoothstep(-0.0012, 0.0016, d_bar);
        float halo = exp(-max(0.0, d_bar) * 300.0) * 0.18;

        float frac_y = clamp((ay - gap) / max(0.01, bar_h - gap), 0.0, 1.0);
        vec3 base_col = spectrum_color(u_bar, raw_now);
        vec3 tip_col = base_col * 1.15 + vec3(0.08, 0.06, 0.12) * frac_y;
        vec3 bar_col = mix(base_col * 0.22, tip_col, pow(frac_y, 0.85));
        float seg = 0.84 + 0.16 * sin(ay * 440.0);
        bar_col *= seg * (0.58 + 0.30 * clamp(raw_now * 0.85 + kick * 0.25, 0.0, 1.0));

        float peak_dy = abs(ay - peak_y);
        float peak_mask = (1.0 - smoothstep(0.0022, 0.0040, peak_dy)) * (1.0 - smoothstep(0.84, 1.00, ax));
        float peak_halo = exp(-peak_dy * 240.0) * exp(-max(0.0, ax - 0.85) * 12.0) * 0.28;
        vec3 peak_col = mix(base_col, vec3(1.0), 0.55) * 1.25;

        float mirror_dim = mix(1.0, 0.52, is_lower);
        col += (bar_col * (body + halo) + peak_col * (peak_mask + peak_halo)) * mirror_dim;
    }

    // 3. Analytical Oscilloscope Ribbons (Primary electric cyan->violet + Ghost magenta-violet from history!)
    if (abs(ndc.x) <= 0.94 && abs(ndc.y) <= 0.55) {
        float u_w = clamp((ndc.x + 0.92) / 1.84, 0.0, 1.0);
        float du = 1.0 / 128.0;
        float u0 = clamp(u_w - du, 0.0, 1.0);
        float u1 = clamp(u_w + du, 0.0, 1.0);
        float x0 = -0.92 + u0 * 1.84;
        float x1 = -0.92 + u1 * 1.84;
        vec2 iso = vec2(1.0, 1.0 / max(aspect, 0.1));

        // Ghost trace (60 ms history, phase-locked to rising-edge zero-crossing)
        float trig_g = find_zero_crossing(-0.06);
        float gy0 = eval_wave(u0, -0.06, trig_g, 0.29 + pulse * 0.07, playing, smoothness);
        float gyc = eval_wave(u_w, -0.06, trig_g, 0.29 + pulse * 0.07, playing, smoothness);
        float gy1 = eval_wave(u1, -0.06, trig_g, 0.29 + pulse * 0.07, playing, smoothness);
        float dg = min(
            seg_dist(ndc * iso, vec2(x0, gy0) * iso, vec2(ndc.x, gyc) * iso),
            seg_dist(ndc * iso, vec2(ndc.x, gyc) * iso, vec2(x1, gy1) * iso)
        );
        float g_half = 0.026 + kick * 0.008;
        float gd = clamp(dg / g_half, 0.0, 1.5);
        float g_core = exp(-gd * gd * 22.0);
        float g_halo = exp(-gd * gd * 3.8) * max(0.0, 1.0 - gd * 0.65);
        vec3 g_col = mix(vec3(0.55, 0.12, 1.00), vec3(1.00, 0.16, 0.62), u_w);
        float env_w = sin(u_w * PI);
        float edge_a = 0.25 + 0.75 * env_w;
        col += (g_col * (g_halo * 0.85 + g_core * 1.15) * (0.70 + energy * 0.35)) * 0.50 * edge_a;

        // Primary razor-crisp oscilloscope trace (phase-locked + temporally & spatially smoothed)
        float trig_p = find_zero_crossing(0.0);
        float py0 = eval_wave(u0, 0.0, trig_p, 0.34 + pulse * 0.09, playing, smoothness);
        float pyc = eval_wave(u_w, 0.0, trig_p, 0.34 + pulse * 0.09, playing, smoothness);
        float py1 = eval_wave(u1, 0.0, trig_p, 0.34 + pulse * 0.09, playing, smoothness);
        float dp = min(
            seg_dist(ndc * iso, vec2(x0, py0) * iso, vec2(ndc.x, pyc) * iso),
            seg_dist(ndc * iso, vec2(ndc.x, pyc) * iso, vec2(x1, py1) * iso)
        );
        float p_half = 0.015 + kick * 0.004;
        float pd = clamp(dp / p_half, 0.0, 1.5);
        float p_core = exp(-pd * pd * 28.0);
        float p_halo = exp(-pd * pd * 4.2) * max(0.0, 1.0 - pd * 0.65);
        vec3 user_wave = clamp(vec3(stvis_param(1), stvis_param(2), stvis_param(3)), vec3(0.05), vec3(1.0));
        vec3 p_col = mix(user_wave, vec3(0.72, 0.36, 1.00), u_w);
        float p_glow = 1.55 + kick * 0.55 + tc_pulse * 0.4;
        col += (p_col * (p_halo * 0.85 + p_core * 1.15) * p_glow + vec3(p_core * 0.72 * p_glow)) * edge_a;
    }

    vec3 out_col = max(col, vec3(0.0)) * (0.15 + 0.85 * trans);
    if (u_frame >= 2.0 && smoothness > 0.01) {
        vec3 prev = max(stvis_sample_target(u_pass_0, v_uv).rgb, vec3(0.0));
        float persist = mix(0.0, 0.64, smoothness);
        out_col = mix(out_col, prev, persist);
    }
    frag_color = vec4(out_col, 1.0);
}
