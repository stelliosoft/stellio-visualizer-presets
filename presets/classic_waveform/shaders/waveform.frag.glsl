in vec2 v_uv;
out vec4 frag_color;

// Sample a single bar's musical amplitude at normalized x in [0, 1] and history time t_off.
float sample_bar_raw(float u, float t_off, float phase) {
    // Rich balanced blend of bass, mids, highs, and instantaneous PCM envelope.
    float f_low  = stvis_fft(0.02 + 0.11 * fract(u * 4.13 + 0.07), t_off);
    float f_mid  = stvis_fft(0.12 + 0.34 * fract(u * 6.37 + 0.23), t_off);
    float f_high = stvis_fft(0.40 + 0.44 * fract(u * 8.19 + 0.51), t_off);
    float pcm_a  = abs(stvis_pcm(fract(u * 3.15 + 0.05), t_off));
    float pcm_b  = abs(stvis_pcm(fract(u * 3.15 + 0.55), t_off));

    float raw = f_low * 0.44 + f_mid * 0.36 + f_high * 0.18 + max(pcm_a, pcm_b) * 0.32;

    // 7-9 organic wave-packet clusters spanning the full width with crisp 1-2 bar valleys.
    float pkt_a = 0.5 + 0.5 * sin(u * 44.0 - phase * 1.05 + 0.3);
    float pkt_b = 0.5 + 0.5 * cos(u * 23.5 + phase * 0.60 - 0.9);
    float pkt_c = 0.5 + 0.5 * sin(u * 13.0 - phase * 0.40 + 1.4);
    float packet = clamp(pkt_a * 0.52 + pkt_b * 0.34 + pkt_c * 0.26 - 0.08, 0.0, 1.0);
    packet = pow(packet, 1.15);

    // Subtle bar-to-bar harmonic variation so neighboring pills step organically.
    float micro = 0.68 + 0.32 * sin(u * 149.0 + t_off * 11.0);
    float du_c = (u - 0.5) * 3.5;
    float center_lift = 0.92 + 0.18 * exp(-du_c * du_c);

    return raw * (0.28 + 1.38 * packet) * micro * center_lift;
}

float eval_bar_amp(float bar_idx, float num_bars, float smoothness, float playing, float phase) {
    float u = (bar_idx + 0.5) / num_bars;
    // Map horizontal position across recent audio history so beats glide organically as wave-packets.
    float t_base = -(1.0 - u) * 1.35;

    float a0 = sample_bar_raw(u, t_base, phase);
    float a1 = sample_bar_raw(u, t_base - 0.028, phase);
    float a2 = sample_bar_raw(u, t_base - 0.060, phase);
    float a3 = sample_bar_raw(u, t_base - 0.100, phase);
    float smoothed = a0 * 0.40 + a1 * 0.28 + a2 * 0.20 + a3 * 0.12;
    float amp = mix(a0, smoothed, smoothness);

    // Clean gate: only genuine quiet troughs collapse to centered dots; bursts stay lush and tall.
    float gated = clamp((amp - 0.055) / 0.48, 0.0, 1.0);
    gated = pow(gated, 1.10);

    // Gentle idle breathing when paused (minimal dots with a soft center pulse).
    float idle_s = clamp(0.5 + 0.5 * sin(u * 22.0 - u_time * 0.9), 0.0, 1.0);
    float du_i = (u - 0.5) * 2.8;
    float idle = 0.022 * (idle_s * idle_s * idle_s) * exp(-du_i * du_i);

    return mix(idle, gated, playing);
}

void main() {
    vec2 res = max(u_resolution, vec2(1.0));
    vec2 px = v_uv * res;
    float min_dim = min(res.x, res.y);

    float playing = clamp(u_is_playing, 0.0, 1.0);
    float trans = smoothstep(0.0, 1.0, clamp(u_transition, 0.0, 1.0));
    float bloom_param = clamp(stvis_param(0), 0.0, 2.0);
    vec3 wave_srgb = clamp(vec3(stvis_param(1), stvis_param(2), stvis_param(3)), vec3(0.02), vec3(1.0));
    vec3 wave_col = pow(wave_srgb, vec3(2.2));
    float smoothness = clamp(stvis_param(4), 0.0, 1.0);
    float num_bars = clamp(floor(stvis_param(5) + 0.5), 32.0, 120.0);

    float kick = stvis_mod(0) * playing;
    // Levels arrive over their own peak (~1.0 on kicks): scaled back to the raw range this look was tuned on
    float energy = stvis_mod(1) * 0.27 * playing;
    float bass = stvis_mod(2) * 0.31 * playing;
    float phase = stvis_mod(3);

    // 1. Deep midnight navy-black (#03020d) + subtle soft deep-indigo radial ambient glow (#14194a)
    vec3 bg_base = vec3(0.00045, 0.00028, 0.0034);
    vec2 center_p = (px - res * 0.5) / max(min_dim, 1.0);
    vec2 glow_p = center_p * vec2(1.45, 2.15);
    float radial = exp(-dot(glow_p, glow_p) * 3.2);
    float inner_radial = exp(-dot(center_p * vec2(2.6, 2.8), center_p * vec2(2.6, 2.8)) * 3.8);
    float glow_pulse = 0.65 + 0.45 * bass + 0.25 * kick + 0.15 * energy;
    vec3 indigo_glow = vec3(0.0035, 0.0052, 0.032) * radial * glow_pulse
                     + vec3(0.0085, 0.0125, 0.078) * inner_radial * (0.50 + 0.65 * bass + 0.30 * kick);
    vec3 col = bg_base + indigo_glow;

    // 2. Symmetrical vertical rounded pill/capsule bars in exact pixel space
    float margin_x = res.x * 0.026;
    float span_x = max(res.x - 2.0 * margin_x, 1.0);
    float pitch = span_x / num_bars;
    float radius = max(1.0, pitch * 0.175);
    float max_half_h = min(res.y * 0.275, res.x * 0.32);
    float center_y = res.y * 0.5;
    float aa = 0.55;
    float halo_r = max(4.0, pitch * 1.05);

    float local_f = (px.x - margin_x) / pitch;
    float center_i = floor(local_f);

    float pill_mask = 0.0;
    float halo_sum = 0.0;

    // Evaluate nearest 5 bars for razor-crisp AA + seamless cross-cell analytical halo.
    for (int k = -2; k <= 2; k++) {
        float bi = center_i + float(k);
        if (bi < 0.0 || bi >= num_bars) continue;

        float bx = margin_x + (bi + 0.5) * pitch;
        float amp = eval_bar_amp(bi, num_bars, smoothness, playing, phase);
        float half_h = amp * max_half_h * (0.88 + 0.14 * energy + 0.08 * kick);

        vec2 q = px - vec2(bx, center_y);
        float dx = q.x;
        float dy = max(abs(q.y) - half_h, 0.0);
        float d = length(vec2(dx, dy)) - radius;

        float m = 1.0 - smoothstep(-aa, aa, d);
        pill_mask = max(pill_mask, m);

        // Delicate soft white halo hugging taller bars; tiny dots stay razor-crisp.
        float d_pos = max(d, 0.0);
        float tight = exp(-d_pos / max(halo_r * 0.35, 1.0)) * 0.065;
        float wide  = exp(-d_pos / max(halo_r * 1.55, 1.0)) * 0.028;
        halo_sum += (tight + wide) * (0.12 + 0.88 * amp);
    }

    vec3 bar_core = wave_col * (1.45 + 0.15 * kick);
    vec3 bar_halo = mix(wave_col, vec3(0.80, 0.86, 1.0), 0.18) * halo_sum * (0.30 + 0.70 * bloom_param);

    col += bar_halo;
    col = mix(col, bar_core, pill_mask);

    vec3 out_col = max(col, vec3(0.0)) * (0.15 + 0.85 * trans);
    frag_color = vec4(out_col, 1.0);
}
