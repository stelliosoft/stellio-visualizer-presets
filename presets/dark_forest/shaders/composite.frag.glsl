in vec2 v_uv;
out vec4 frag_color;

vec3 aces_tonemap(vec3 x) {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
}

void main() {
    float playing = clamp(u_is_playing, 0.0, 1.0);
    float beat = u_beat_impulse * playing;
    float bloom_strength = stvis_mod(6);
    float exposure = stvis_mod(7);

    vec3 scene = stvis_sample_target(u_pass_0, v_uv).rgb;
    vec3 bloom = stvis_sample_target(u_pass_1, v_uv).rgb;
    vec3 hdr = (scene + bloom * bloom_strength) * exposure;

    // Top-left UV for centered icy-blue 48-bar spectrum
    vec2 uv = vec2(v_uv.x, 1.0 - v_uv.y);
    float aspect = u_resolution.x / max(u_resolution.y, 1.0);
    float half_span = (aspect < 1.0) ? 0.34 : 0.16;
    float x0 = 0.5 - half_span;
    float x1 = 0.5 + half_span;
    const float base_y = 0.51;
    const float max_h = 0.115;
    vec3 ice_core = vec3(0.88, 0.96, 1.05);
    vec3 ice_glow = vec3(0.24, 0.78, 1.05);

    vec2 cdist = (uv - vec2(0.5, base_y - 0.03)) * vec2(2.6, 5.2);
    hdr *= (1.0 - 0.18 * exp(-dot(cdist, cdist)));

    if (uv.x >= x0 - 0.025 && uv.x <= x1 + 0.025 && uv.y >= base_y - max_h - 0.04 && uv.y <= base_y + 0.045) {
        float in_x = smoothstep(x0 - 0.004, x0, uv.x) * smoothstep(x1 + 0.004, x1, uv.x);
        float dy_base = abs(uv.y - base_y);
        float base_line = exp(-dy_base * dy_base * 950000.0) * in_x;
        float base_halo = exp(-dy_base * 110.0) * in_x * 0.32;
        hdr += ice_core * base_line * 1.15 + ice_glow * base_halo;

        if (uv.x >= x0 && uv.x <= x1) {
            float su = (uv.x - x0) / (x1 - x0);
            float fidx = su * 48.0;
            float idx_f = clamp(floor(fidx), 0.0, 47.0);
            float cell_x = fract(fidx);
            float d_ctr = abs((idx_f + 0.5) / 48.0 - 0.5) * 2.0;
            float raw = (stvis_fft(d_ctr, 0.0) * 0.72 + stvis_fft(d_ctr, -0.05) * 0.28) * playing;
            float env = 1.0 - 0.55 * d_ctr * d_ctr;
            float peak_boost = (d_ctr < 0.28) ? (beat * 0.35 * (1.0 - d_ctr * 3.2)) : 0.0;
            float amp = clamp(raw * 0.85 * env + peak_boost + 0.03, 0.03, 1.0);
            float h = amp * max_h;

            float bx = smoothstep(0.16, 0.24, cell_x) * smoothstep(0.84, 0.76, cell_x);
            float dy_up = base_y - uv.y;

            if (dy_up >= 0.0) {
                float bar_fill = bx * smoothstep(h + 0.002, h - 0.002, dy_up);
                float cap_d = (dy_up - h) * 260.0;
                float top_cap = exp(-cap_d * cap_d) * bx;
                float bar_glow = exp(-max(0.0, dy_up - h) * 42.0) * exp(-abs(cell_x - 0.5) * 3.0) * 0.28 * amp;
                float grad = clamp(dy_up / max(h, 0.005), 0.0, 1.0);
                vec3 bcol = mix(vec3(0.55, 0.85, 1.02), ice_core, 0.35 + 0.65 * grad);
                hdr += bcol * bar_fill * (1.25 + beat * 0.25) + ice_core * top_cap * 0.75 + ice_glow * bar_glow;
            } else {
                float dy_dn = -dy_up;
                float ref_h = h * 0.28;
                float ref_fill = bx * smoothstep(ref_h + 0.002, ref_h - 0.002, dy_dn) * exp(-dy_dn * 75.0);
                hdr += ice_glow * ref_fill * 0.42;
            }
        }
    }

    vec2 vp = (uv - 0.5) * vec2(1.15, 1.0);
    float vig = 1.0 - dot(vp, vp) * 0.48;
    hdr *= clamp(vig, 0.45, 1.0);

    vec3 ldr = aces_tonemap(hdr);
    ldr = pow(max(ldr, vec3(0.0)), vec3(1.0 / 2.2));
    frag_color = vec4(clamp(ldr, 0.0, 1.0), 1.0);
}
