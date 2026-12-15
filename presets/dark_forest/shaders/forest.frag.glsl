in vec2 v_uv;
out vec4 frag_color;

float hash11(float p) {
    p = fract(p * 0.1031);
    p *= p + 33.33;
    p *= p + p;
    return fract(p);
}

float hash21(vec2 p) {
    p = fract(p * vec2(234.34, 435.345));
    p += dot(p, p + 34.23);
    return fract(p.x * p.y);
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
               mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
    float v = 0.0;
    float a = 0.5;
    mat2 r = mat2(0.80, 0.60, -0.60, 0.80);
    for (int i = 0; i < 4; i++) {
        v += a * noise2(p);
        p = r * p * 2.03 + vec2(7.3, 11.1);
        a *= 0.5;
    }
    return v;
}

float tree_layer_mask(vec2 lp, float layer_id) {
    float mask = 0.0;
    float cell_w = 0.62;
    float cid = floor(lp.x / cell_w);

    for (int dx = -1; dx <= 1; dx++) {
        float id = cid + float(dx);
        float h1 = hash11(id * 17.31 + layer_id * 53.7);
        float h2 = hash11(id * 31.17 + layer_id * 19.3);
        float h3 = hash11(id * 71.53 + layer_id * 11.9);

        float cx = (id + 0.25 + 0.50 * h1) * cell_w;
        if (abs(cx) < 0.24 && h2 < 0.72) continue;

        float rx = lp.x - cx;
        float y = lp.y;
        float ground_bump = 0.018 * sin(rx * 22.0 + h1 * 8.0) - 0.035 * abs(rx);
        float ground_fade = smoothstep(ground_bump - 0.035, ground_bump + 0.018, y);
        if (ground_fade <= 0.001) continue;

        if (h3 > 0.78) {
            float stump_h = 0.24 + 0.22 * h2;
            float jagged = stump_h + 0.032 * sin(rx * 65.0 + h1 * 12.0) + 0.018 * cos(rx * 130.0);
            float root_flare = 0.075 * exp(-max(y, 0.0) * 6.0);
            float bark = 0.008 * sin(y * 28.0 + h2 * 10.0);
            float half_w = 0.062 + 0.042 * h1 + root_flare + bark;
            float m = smoothstep(half_w + 0.008, half_w - 0.004, abs(rx)) *
                      smoothstep(jagged + 0.010, jagged - 0.004, y) * ground_fade;
            mask = max(mask, m);
        } else {
            float lean = (h2 - 0.5) * 0.34;
            float gnarl = 0.040 * sin(y * 4.2 + h1 * 9.0) + 0.020 * sin(y * 9.5 + h3 * 6.0);
            float tx = rx - (lean * y * y + gnarl * smoothstep(0.0, 0.35, y));

            float root_flare = 0.095 * exp(-max(y, 0.0) * 5.0);
            float taper = mix(1.0, 0.40, clamp(y * 0.75, 0.0, 1.0));
            float bark = 0.007 * sin(y * 34.0 + h2 * 15.0);
            float half_w = (0.044 + 0.046 * h1) * taper + root_flare + bark;

            float trunk = smoothstep(half_w + 0.007, half_w - 0.003, abs(tx)) * ground_fade;
            mask = max(mask, trunk);

            for (int b = 0; b < 2; b++) {
                float dir = (b == 0) ? -1.0 : 1.0;
                float by0 = 0.48 + 0.24 * fract(h2 * 3.7 + float(b) * 0.43);
                if (y > by0 - 0.05) {
                    float dy = y - by0;
                    float b_curve = dir * (0.03 + dy * (0.55 + 0.45 * h3) + 0.040 * sin(dy * 9.0 + h1 * 7.0));
                    float bx = tx - b_curve;
                    float bw = (0.024 + 0.015 * h1) * exp(-max(dy, 0.0) * 2.2);
                    float bm = smoothstep(bw + 0.006, bw - 0.002, abs(bx)) * smoothstep(by0 - 0.02, by0 + 0.03, y);
                    mask = max(mask, bm);
                }
            }

            if (y > 0.72) {
                float cn = fbm(vec2(tx * 4.5 + h1 * 10.0, y * 5.5));
                float canopy = smoothstep(0.46, 0.56, cn + (y - 0.88) * 1.15) *
                               smoothstep(0.32, 0.08, abs(tx));
                mask = max(mask, canopy * 0.90);
            }
        }
    }
    return clamp(mask, 0.0, 1.0);
}

void main() {
    vec2 uv = vec2(v_uv.x, 1.0 - v_uv.y);
    float aspect = u_resolution.x / max(u_resolution.y, 1.0);
    float t = u_time;

    float cam_z = stvis_mod(0);
    float cam_x = stvis_mod(1);
    float cam_y = stvis_mod(2);
    float zoom_pulse = stvis_mod(3);
    float fog_pulse = stvis_mod(4);
    float ray_intensity = stvis_mod(5);
    float beat = u_beat_impulse * clamp(u_is_playing, 0.0, 1.0);

    float zoom = 1.0 + zoom_pulse;
    vec2 p = (uv - 0.5) / zoom + 0.5;
    p += vec2(cam_x, cam_y);

    float sky_grad = clamp(1.0 - p.y * 1.25, 0.0, 1.0);
    vec3 mist_deep = vec3(0.035, 0.075, 0.145);
    vec3 mist_mid  = vec3(0.11, 0.23, 0.39);
    vec3 mist_cyan = vec3(0.22, 0.62, 0.85);

    vec3 col = mix(mist_deep, mist_mid, pow(sky_grad, 0.85));
    vec2 light_src = vec2(0.56 + 0.04 * sin(t * 0.35), 0.28);
    float d_light = length((p - light_src) * vec2(aspect * 0.72, 1.0));
    col += mist_cyan * exp(-d_light * 2.1) * (0.68 + fog_pulse * 0.42);
    float d_open = length((p - vec2(0.48, 0.56)) * vec2(aspect * 0.65, 1.4));
    col += vec3(0.16, 0.52, 0.74) * exp(-d_open * 2.6) * (0.45 + fog_pulse * 0.35);

    const float horizon_y = 0.65;
    if (p.y > horizon_y) {
        float dy = p.y - horizon_y;
        float gz = 0.26 / max(dy, 0.004);
        float gx = (p.x - 0.5) * gz * aspect;
        vec2 gcoord = vec2(gx, gz + cam_z * 2.4);
        float leaf = fbm(gcoord * 4.5) * 0.65 + noise2(gcoord * 19.0) * 0.35;
        float moss = fbm(gcoord * 1.6 + vec2(5.2, 1.8));
        vec3 earth = mix(vec3(0.018, 0.012, 0.010), vec3(0.088, 0.052, 0.034), leaf);
        earth = mix(earth, vec3(0.022, 0.048, 0.030), smoothstep(0.50, 0.76, moss) * 0.55);
        float gfog = exp(-gz * 0.24);
        vec3 floor_mist = mix(mist_mid * 0.50, mist_cyan * 0.34, fog_pulse * 0.5);
        earth = mix(floor_mist, earth, gfog);
        col = mix(col, earth, smoothstep(0.0, 0.040, dy));
    }

    const int NUM_LAYERS = 7;
    float step_n = cam_z * 0.16 * float(NUM_LAYERS);
    float frac_step = fract(step_n);
    float base_id = floor(step_n);
    for (int i = 0; i < NUM_LAYERS; i++) {
        float depth_u = (float(i) + frac_step) / float(NUM_LAYERS);
        float cycle_id = base_id - float(i);

        float z = mix(5.8, 0.78, depth_u);
        float scale = 1.0 / z;
        float ground_y = horizon_y + 0.14 * (depth_u * depth_u);
        float alpha_env = smoothstep(0.0, 0.14, depth_u) * smoothstep(1.0, 0.88, depth_u);

        vec2 lp;
        lp.x = ((p.x - 0.5) * aspect) / (scale * 1.15) + cam_x * (1.2 / scale);
        lp.y = (ground_y - p.y) / (scale * 0.92);

        float tmask = tree_layer_mask(lp, cycle_id) * alpha_env;

        float fog_amt = pow(1.0 - depth_u, 1.45);
        vec3 bark_dark = vec3(0.012, 0.016, 0.024);
        vec3 tree_fog  = mix(mist_mid * 0.72, mist_cyan * 0.48, 0.35 + 0.35 * fog_pulse);
        vec3 tree_col  = mix(bark_dark, tree_fog, fog_amt * 0.88);

        float rim_w = smoothstep(0.65, 0.15, abs(p.x - 0.52)) * (0.25 + 0.75 * fog_amt);
        tree_col += mist_cyan * rim_w * 0.08 * (1.0 + beat * 0.35);

        col = mix(col, tree_col, tmask);

        vec2 muv = vec2(p.x * 2.4 + t * (0.04 + 0.03 * depth_u) + float(i) * 1.7, p.y * 2.2 - t * 0.015);
        float mnoise = fbm(muv);
        float height_band = smoothstep(0.05, 0.45, p.y) * smoothstep(0.95, 0.48, p.y);
        float mist_density = mnoise * height_band * (0.095 + 0.055 * fog_pulse) * (1.0 - 0.45 * depth_u);
        vec3 mist_tint = mix(mist_mid * 0.85, mist_cyan * 0.75, smoothstep(0.45, 0.85, mnoise));
        col = mix(col, mist_tint, clamp(mist_density, 0.0, 0.35));
    }

    vec2 rp = p - vec2(0.68, -0.12);
    float ray_coord = rp.x * 0.88 + rp.y * 0.48;
    float rays = pow(0.5 + 0.5 * sin(ray_coord * 19.0 + t * 0.35), 4.0) * 0.55
               + pow(0.5 + 0.5 * sin(ray_coord * 31.0 - t * 0.22 + 1.4), 5.0) * 0.45;
    float ray_noise = fbm(vec2(ray_coord * 6.0 + t * 0.06, p.y * 2.5));
    float ray_falloff = smoothstep(0.92, 0.08, p.y) * smoothstep(0.05, 0.42, p.x) * smoothstep(1.02, 0.55, p.x);
    col += vec3(0.20, 0.72, 0.96) * rays * ray_noise * ray_falloff * 0.42 * ray_intensity;

    frag_color = vec4(max(col, vec3(0.0)), 1.0);
}
