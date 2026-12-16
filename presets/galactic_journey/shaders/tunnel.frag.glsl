in vec2 v_uv;
out vec4 frag_color;

float hash31(vec3 p) {
    p = fract(p * 0.1031);
    p += dot(p, p.yzx + 33.33);
    return fract((p.x + p.y) * p.z);
}

float noise3(vec3 x) {
    vec3 i = floor(x);
    vec3 f = fract(x);
    f = f * f * (3.0 - 2.0 * f);
    float n000 = hash31(i + vec3(0.0, 0.0, 0.0));
    float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
    float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
    float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
    float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
    float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
    float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
    float n111 = hash31(i + vec3(1.0, 1.0, 1.0));
    float nx00 = mix(n000, n100, f.x);
    float nx10 = mix(n010, n110, f.x);
    float nx01 = mix(n001, n101, f.x);
    float nx11 = mix(n011, n111, f.x);
    return mix(mix(nx00, nx10, f.y), mix(nx01, nx11, f.y), f.z);
}

float fbm3(vec3 p) {
    float v = 0.0;
    float a = 0.52;
    for (int i = 0; i < 4; i++) {
        v += a * noise3(p);
        p = p * 2.03 + vec3(17.1, 31.7, 13.3);
        a *= 0.5;
    }
    return v;
}

float ridge_fbm(vec3 p) {
    float v = 0.0;
    float a = 0.55;
    float weight = 1.0;
    for (int i = 0; i < 4; i++) {
        float n = 1.0 - abs(noise3(p) * 2.0 - 1.0);
        n = n * n * weight;
        weight = clamp(n * 1.6, 0.15, 1.0);
        v += n * a;
        p = p * 2.08 + vec3(23.4, 11.2, 41.9);
        a *= 0.48;
    }
    return v;
}

void main() {
    float aspect = u_resolution.x / max(u_resolution.y, 1.0);
    vec2 p = (v_uv - 0.5) * 2.0;
    if (aspect >= 1.0) {
        p.x *= aspect;
    } else {
        p.y /= max(aspect, 0.1);
    }

    float tunnel_z    = stvis_mod(0);
    float cam_roll    = stvis_mod(1);
    float color_phase = stvis_mod(2);
    float eye_pulse   = stvis_mod(6);
    float playing     = clamp(u_is_playing, 0.0, 1.0);
    // Levels arrive over their own peak (~1.0 on kicks): scaled back to the raw range this look was tuned on
    float energy      = 0.27 * u_energy * playing;
    float beat        = u_beat_impulse * playing;

    float r = length(p);
    float ang = atan(p.y, p.x);

    float z = 1.25 / (r + 0.085) + tunnel_z * 1.25;
    float swirl = ang + cam_roll + 0.42 * sin(z * 0.28 + u_time * 0.45) + 0.14 * z;
    vec3 cyl = vec3(cos(swirl) * 1.55, sin(swirl) * 1.55, z * 0.52);

    vec3 q = vec3(
        fbm3(cyl),
        fbm3(cyl + vec3(5.2, 1.3, 2.8)),
        fbm3(cyl + vec3(1.7, 9.2, 4.1))
    );
    vec3 warped = cyl + (q - 0.5) * (2.35 + 0.45 * energy);
    float ridge1 = ridge_fbm(warped);
    float ridge2 = ridge_fbm(warped * 1.65 + vec3(0.0, 0.0, -tunnel_z * 0.65));
    float neb_cloud = fbm3(warped * 0.85 + q * 1.2);

    float sector  = sin(ang + (q.x - 0.5) * 3.4 + color_phase);
    float sector2 = cos(ang * 2.0 - (q.y - 0.5) * 2.8 + color_phase * 0.72);

    vec3 col_indigo  = vec3(0.015, 0.006, 0.055);
    vec3 col_cyan    = vec3(0.02, 0.72, 1.18);
    vec3 col_blue    = vec3(0.10, 0.24, 1.05);
    vec3 col_magenta = vec3(1.08, 0.10, 0.65);
    vec3 col_orange  = vec3(1.28, 0.36, 0.04);
    vec3 col_gold    = vec3(1.30, 0.78, 0.16);

    float warm_w = smoothstep(-0.50, 0.60, sector);
    vec3 cool_mix = mix(col_blue, col_cyan, smoothstep(0.25, 0.85, ridge2));
    vec3 warm_mix = mix(col_magenta, col_orange, smoothstep(-0.35, 0.65, sector2));
    warm_mix = mix(warm_mix, col_gold, pow(clamp(ridge2, 0.0, 1.0), 3.2) * 0.85);
    vec3 filament_col = mix(cool_mix, warm_mix, warm_w);

    float fil_sharp = pow(clamp(ridge1, 0.0, 1.3), 2.9);
    float fil_hot   = pow(clamp(ridge1 * ridge2, 0.0, 1.3), 3.4);
    float cloud_mask = smoothstep(0.32, 0.78, neb_cloud);

    vec3 neb = col_indigo * (0.25 + 0.85 * cloud_mask);
    neb += filament_col * fil_sharp * (0.68 + 0.52 * energy + 0.42 * beat);
    neb += (filament_col + vec3(0.28, 0.22, 0.32)) * fil_hot * (0.55 + 0.62 * beat);

    float streak_ang = noise3(vec3(cos(ang + cam_roll * 0.4) * 10.0, sin(ang + cam_roll * 0.4) * 10.0, z * 0.14));
    float outer_warp = smoothstep(0.48, 1.45, r) * pow(streak_ang, 3.6);
    neb += filament_col * outer_warp * (0.55 + 0.65 * energy + 0.45 * beat);

    float eye_r = 0.445 + eye_pulse * 0.4;
    float eye_mask = smoothstep(eye_r * 0.90, eye_r * 1.48, r);
    float rim_d = (r - eye_r * 1.24) * 8.0;
    float rim_ring = exp(-rim_d * rim_d) * (0.22 + 0.28 * beat);

    vec3 void_col = vec3(0.0025, 0.0035, 0.011);
    vec2 sp = (p * 74.0) + vec2(cam_roll * 3.5, -cam_roll * 2.5);
    vec2 star_grid = floor(sp);
    float sh = hash31(vec3(star_grid, 1.0));
    if (sh > 0.986) {
        vec2 sf = fract(sp) - 0.5;
        float tw = 0.4 + 0.6 * sin(u_time * 5.0 + sh * 90.0);
        void_col += vec3(0.55, 0.68, 0.95) * exp(-dot(sf, sf) * 34.0) * tw * 0.60;
    }

    vec3 col = mix(void_col, neb, eye_mask) + filament_col * rim_ring * (0.45 + 0.55 * ridge1);
    frag_color = vec4(max(col, vec3(0.0)), 1.0);
}
