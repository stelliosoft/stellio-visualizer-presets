in vec2 v_uv;
out vec4 frag_color;

vec3 aces_tonemap(vec3 x) {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
}

float seg_dist(vec2 p, vec2 a, vec2 b) {
    vec2 pa = p - a;
    vec2 ba = b - a;
    float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-8), 0.0, 1.0);
    return length(pa - ba * h);
}

vec3 render_gauges(vec2 cuv, float rpm_needle, float speed_needle, float beat) {
    vec3 amber = vec3(1.0, 0.58, 0.14);
    vec3 gold  = vec3(1.0, 0.78, 0.36);
    vec3 col = vec3(0.05, 0.032, 0.012);

    vec2 c1 = vec2(0.185, 0.745);
    vec2 c2 = vec2(0.285, 0.745);
    float aspect = 1280.0 / 720.0;

    for (int g = 0; g < 2; g++) {
        vec2 ctr = (g == 0) ? c1 : c2;
        float rad = (g == 0) ? 0.095 : 0.085;
        float val = (g == 0) ? rpm_needle : speed_needle;
        vec2 d = (cuv - ctr) * vec2(aspect, 1.0);
        float r = length(d);
        float ang = atan(-d.y, d.x);
        float in_arc = step(-0.25, ang) * step(ang, 3.39);

        col += amber * exp(-r * 16.0) * 0.24;
        float ring_d = (r - rad) * 190.0;
        float ring = exp(-ring_d * ring_d) * in_arc;
        col += amber * ring * 0.75;

        float tick_p = fract((ang + 0.25) / 0.26);
        float tick = smoothstep(0.16, 0.06, abs(tick_p - 0.5)) *
                     smoothstep(rad - 0.016, rad - 0.012, r) * smoothstep(rad + 0.002, rad - 0.002, r) * in_arc;
        col += gold * tick * 0.95;

        float needle_ang = mix(2.75, 0.35, val);
        vec2 n_dir = vec2(cos(needle_ang), -sin(needle_ang));
        float nd = seg_dist(d, vec2(0.0), n_dir * (rad * 0.88));
        float needle = exp(-nd * 360.0) + exp(-nd * 95.0) * 0.45;
        col += vec3(1.15, 0.62, 0.16) * needle * (0.95 + beat * 0.35);
    }
    return col;
}

vec3 render_dash_screen(vec2 cuv, float bass, float mid, float treble, float energy, float beat, float playing) {
    vec2 suv = (cuv - vec2(0.3875, 0.7194)) / vec2(0.2719, 0.1639);
    if (suv.x < 0.0 || suv.x > 1.0 || suv.y < 0.0 || suv.y > 1.0) return vec3(0.0);

    float persp = 1.0 + (suv.y - 0.5) * 0.05;
    vec2 puv = vec2((suv.x - 0.5) * persp + 0.5, suv.y);

    vec3 amber = vec3(1.0, 0.56, 0.14);
    vec3 gold  = vec3(1.15, 0.82, 0.38);
    vec3 col = vec3(0.085, 0.052, 0.024);

    vec2 vc = puv - 0.5;
    col += amber * exp(-dot(vc, vc) * 3.6) * 0.22;

    if (puv.x > 0.03 && puv.x < 0.62 && puv.y > 0.07 && puv.y < 0.93) {
        float gx = (puv.x - 0.03) / 0.59;
        float gy = 1.0 - (puv.y - 0.07) / 0.86;

        float vgrid = smoothstep(0.06, 0.0, abs(fract(gx * 16.0) - 0.5));
        float hgrid = smoothstep(0.05, 0.0, abs(fract(gy * 5.0) - 0.5));
        col += amber * (vgrid * 0.16 + hgrid * 0.10);

        float fft_val = (stvis_fft(gx, 0.0) * 0.7 + stvis_fft(gx, -0.05) * 0.3) * playing;
        float amp = clamp(fft_val * 0.84 + 0.06, 0.05, 0.96);
        float dist = abs(gy - amp);
        float line_core = exp(-dist * dist * 2400.0);
        float line_glow = exp(-dist * 24.0) * 0.52;
        float fill = smoothstep(amp + 0.015, amp - 0.015, gy) * (0.12 + 0.34 * pow(clamp(gy / max(amp, 0.05), 0.0, 1.0), 1.6));

        col += amber * fill;
        col += gold * (line_core * 1.35 + line_glow * (0.95 + beat * 0.35));

        float bdr = step(gx, 0.012) + step(0.988, gx) + step(gy, 0.018) + step(0.982, gy);
        col += amber * clamp(bdr, 0.0, 1.0) * 0.25;
    }

    if (puv.x > 0.65 && puv.x < 0.97 && puv.y > 0.07 && puv.y < 0.93) {
        float rx = (puv.x - 0.65) / 0.32;
        float ry = (puv.y - 0.07) / 0.86;
        vec3 vals = vec3(bass, mid, treble);

        for (int k = 0; k < 3; k++) {
            vec2 kc = vec2(0.18 + float(k) * 0.32, 0.34);
            vec2 kd = (vec2(rx, ry) - kc) * vec2(1.0, 1.15);
            float kr = length(kd);
            float kr_d = (kr - 0.115) * 75.0;
            float ring = exp(-kr_d * kr_d);
            col += amber * ring * 0.72;
            float kv = (k == 0) ? vals.x : ((k == 1) ? vals.y : vals.z);
            float ka = mix(-2.2, 2.2, kv);
            vec2 kdir = vec2(sin(ka), -cos(ka));
            float knd = seg_dist(kd, vec2(0.0), kdir * 0.095);
            col += gold * exp(-knd * 95.0) * 0.95;
        }

        for (int s = 0; s < 2; s++) {
            float sy = 0.66 + float(s) * 0.17;
            float sv = (s == 0) ? clamp(0.25 + energy * 0.7, 0.1, 0.95) : clamp(0.20 + bass * 0.75, 0.1, 0.95);
            float track = smoothstep(0.032, 0.010, abs(ry - sy)) * step(0.06, rx) * step(rx, 0.94);
            float slider_active = track * step(rx, 0.06 + sv * 0.88);
            float thumb = exp(-length((vec2(rx, ry) - vec2(0.06 + sv * 0.88, sy)) * vec2(1.0, 1.2)) * 42.0);
            col += amber * track * 0.22 + gold * slider_active * 0.65 + gold * thumb * 1.1;
        }
    }

    float scan = 0.93 + 0.07 * sin(puv.y * 140.0);
    col *= scan;
    float sheen = smoothstep(0.32, 0.0, abs((puv.x * 0.6 + puv.y) - 0.65)) * 0.08;
    col += vec3(1.0, 0.92, 0.82) * sheen;
    return col;
}

void main() {
    float playing = clamp(u_is_playing, 0.0, 1.0);
    // Levels arrive over their own peak (~1.0 on kicks): scaled back to the raw range this look was tuned on
    float bass = 0.31 * u_bass * playing;
    float mid = (0.19 * u_low_mid * 0.55 + 0.086 * u_high_mid * 0.45) * playing;
    float treble = 0.078 * u_treble * playing;
    float energy = 0.27 * u_energy * playing;
    float beat = u_beat_impulse * playing;

    float shake_x = stvis_mod(2);
    float shake_y = stvis_mod(3);
    float speed_needle = stvis_mod(4);
    float rpm_needle = stvis_mod(5);
    vec3 neb_col = vec3(stvis_mod(6), stvis_mod(7), stvis_mod(8));
    float bloom_strength = stvis_mod(14);
    float exposure = stvis_mod(15);

    vec3 scene = stvis_sample_target(u_pass_0, v_uv).rgb;
    vec3 bloom = stvis_sample_target(u_pass_1, v_uv).rgb;
    vec3 hdr = (scene + bloom * bloom_strength) * exposure;
    vec3 col = aces_tonemap(hdr);

    // Aspect-preserving "cover" (aspect-fill) UV mapping for cockpit.png (zero stretching in portrait, square, or landscape)
    float view_aspect = u_resolution.x / max(u_resolution.y, 1.0);
    float asset_aspect = max(u_asset_aspect.x, 0.1);
    vec2 uv = vec2(v_uv.x, 1.0 - v_uv.y);
    vec2 cuv = uv;
    if (view_aspect < asset_aspect) {
        cuv.x = (uv.x - 0.5) * (view_aspect / asset_aspect) + 0.5;
    } else {
        cuv.y = (uv.y - 0.5) * (asset_aspect / max(view_aspect, 0.1)) + 0.5;
    }
    cuv += vec2(shake_x, shake_y);
    vec2 cuv_c = clamp(cuv, 0.001, 0.999);
    // stvis_sample_image expects bottom-left UV (0,0)=bottom-left
    vec4 cock = stvis_sample_image(u_asset_0, vec2(cuv_c.x, 1.0 - cuv_c.y));

    if (cuv.x > 0.085 && cuv.x < 0.355 && cuv.y > 0.595 && cuv.y < 0.83) {
        vec3 gcol = render_gauges(cuv, rpm_needle, speed_needle, beat);
        col = mix(col, gcol, 1.0 - cock.a);
    }
    if (cuv.x > 0.386 && cuv.x < 0.661 && cuv.y > 0.718 && cuv.y < 0.885) {
        vec3 scol = render_dash_screen(cuv, bass, mid, treble, energy, beat, playing);
        col = mix(col, scol, 1.0 - cock.a);
    }

    vec2 up1 = clamp(cuv + vec2(0.0, -0.012), 0.001, 0.999);
    vec2 up2 = clamp(cuv + vec2(0.0, -0.026), 0.001, 0.999);
    float a_up = stvis_sample_image(u_asset_0, vec2(up1.x, 1.0 - up1.y)).a;
    float a_in = stvis_sample_image(u_asset_0, vec2(up2.x, 1.0 - up2.y)).a;
    float rim_light = clamp(cock.a * (1.0 - a_up) * 1.3 + cock.a * (1.0 - a_in) * 0.35, 0.0, 1.0);
    float sky_facing = smoothstep(0.90, 0.54, cuv.y) * smoothstep(0.08, 0.22, cuv.y);
    vec3 cock_lit = pow(max(cock.rgb, vec3(0.0)), vec3(2.2)) * 0.55;
    float dash_shelf = smoothstep(0.64, 0.56, cuv.y) * smoothstep(0.50, 0.57, cuv.y);
    cock_lit += neb_col * (rim_light * sky_facing * 0.11 + dash_shelf * 0.020);

    vec2 s_dist = max(abs(cuv - vec2(0.523, 0.801)) - vec2(0.136, 0.082), vec2(0.0));
    float bezel_glow = exp(-length(s_dist) * 42.0) * 0.075;
    cock_lit += vec3(1.0, 0.50, 0.10) * bezel_glow * (0.85 + energy * 0.3);

    col = mix(col, cock_lit, cock.a);
    col = pow(max(col, vec3(0.0)), vec3(1.0 / 2.2));
    frag_color = vec4(clamp(col, 0.0, 1.0), 1.0);
}
