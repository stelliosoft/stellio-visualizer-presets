in vec2 v_uv;
out vec4 frag_color;

mat2 rot2(float a) {
    float c = cos(a);
    float s = sin(a);
    return mat2(c, s, -s, c);
}

vec3 irid_palette(float t) {
    vec3 a = vec3(0.28, 0.24, 0.38);
    vec3 b = vec3(0.48, 0.44, 0.50);
    vec3 d = vec3(0.05, 0.33, 0.64);
    vec3 col = clamp(a + b * cos(6.2831853 * (t + d)), 0.01, 1.0);
    return col * (0.82 + 0.18 * col);
}

vec2 cam_path(float z) {
    return vec2(sin(z * 0.28) * 0.72, cos(z * 0.24) * 0.72);
}

float smax(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return max(a, b) + h * h * k * 0.25;
}

float smin(float a, float b, float k) {
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

float map_dist(vec3 p, mat2 r1, mat2 r2, float fold_scale, float r_main, float r_sat, float r_b,
               vec3 off0, vec3 off1) {
    vec2 path_xy = cam_path(p.z);
    float carve = 0.62 - length(p.xy - path_xy);

    const float cell = 3.6;
    vec3 q = mod(abs(p) + 0.5 * cell, cell) - 0.5 * cell;
    q.xy = rot2(p.z * 0.11) * q.xy;

    float inv_scale = 1.0;
    float d_atom = 1e6;
    float d_bond = 1e6;

    for (int i = 0; i < 3; i++) {
        q = abs(q);
        if (q.x < q.y) q.xy = q.yx;
        if (q.x < q.z) q.xz = q.zx;
        if (q.y < q.z) q.yz = q.zy;

        q.xy = r1 * q.xy;
        q.yz = r2 * q.yz;

        float sc = (i == 0) ? 1.55 : fold_scale;
        q = q * sc - ((i == 0) ? off0 : off1);
        inv_scale /= sc;

        float sp0 = length(q) - r_main;
        vec3 s1 = q - vec3(0.64, 0.0, 0.0);
        vec3 s2 = q - vec3(0.0, 0.64, 0.0);
        vec3 s3 = q - vec3(0.0, 0.0, 0.58);
        float sat_d2 = min(dot(s1, s1), min(dot(s2, s2), dot(s3, s3)));
        float sp = min(sp0, sqrt(sat_d2) - r_sat) * inv_scale;
        d_atom = min(d_atom, sp);

        vec3 aq = abs(q);
        vec3 b1 = vec3(max(aq.x - 0.64, 0.0), q.y, q.z);
        vec3 b2 = vec3(q.x, max(aq.y - 0.64, 0.0), q.z);
        vec3 b3 = vec3(q.x, q.y, max(aq.z - 0.58, 0.0));
        float bn_d2 = min(dot(b1, b1), min(dot(b2, b2), dot(b3, b3)));
        float bn = (sqrt(bn_d2) - r_b) * inv_scale;
        d_bond = min(d_bond, bn);
    }

    float d_mol = smin(d_atom, d_bond, 0.035);
    return smax(d_mol, carve, 0.22);
}

vec4 map_molecules(vec3 p, mat2 r1, mat2 r2, float fold_scale, float r_main, float r_sat, float r_b,
                   vec3 off0, vec3 off1) {
    vec2 path_xy = cam_path(p.z);
    float carve = 0.62 - length(p.xy - path_xy);

    const float cell = 3.6;
    vec3 q = mod(abs(p) + 0.5 * cell, cell) - 0.5 * cell;
    q.xy = rot2(p.z * 0.11) * q.xy;

    float inv_scale = 1.0;
    float d_atom = 1e6;
    float d_bond = 1e6;
    float trap_atom = 0.0;
    float trap_bond = 0.0;

    for (int i = 0; i < 3; i++) {
        q = abs(q);
        if (q.x < q.y) q.xy = q.yx;
        if (q.x < q.z) q.xz = q.zx;
        if (q.y < q.z) q.yz = q.zy;

        q.xy = r1 * q.xy;
        q.yz = r2 * q.yz;

        float sc = (i == 0) ? 1.55 : fold_scale;
        q = q * sc - ((i == 0) ? off0 : off1);
        inv_scale /= sc;

        float lq = length(q);
        float sp0 = lq - r_main;
        vec3 s1 = q - vec3(0.64, 0.0, 0.0);
        vec3 s2 = q - vec3(0.0, 0.64, 0.0);
        vec3 s3 = q - vec3(0.0, 0.0, 0.58);
        float sat_d2 = min(dot(s1, s1), min(dot(s2, s2), dot(s3, s3)));
        float sp = min(sp0, sqrt(sat_d2) - r_sat) * inv_scale;
        if (sp < d_atom) {
            d_atom = sp;
            trap_atom = float(i) * 0.28 + clamp(lq * 0.35, 0.0, 0.45);
        }

        vec3 aq = abs(q);
        vec3 b1 = vec3(max(aq.x - 0.64, 0.0), q.y, q.z);
        vec3 b2 = vec3(q.x, max(aq.y - 0.64, 0.0), q.z);
        vec3 b3 = vec3(q.x, q.y, max(aq.z - 0.58, 0.0));
        float bn_d2 = min(dot(b1, b1), min(dot(b2, b2), dot(b3, b3)));
        float bn = (sqrt(bn_d2) - r_b) * inv_scale;
        if (bn < d_bond) {
            d_bond = bn;
            trap_bond = float(i) * 0.32 + 0.15;
        }
    }

    float d_mol = smin(d_atom, d_bond, 0.035);
    float mat_type = (d_bond < d_atom - 0.005) ? 1.0 : 0.0;
    float d = smax(d_mol, carve, 0.22);
    return vec4(d, trap_atom, trap_bond, mat_type);
}

vec3 calc_normal(vec3 p, float eps, mat2 r1, mat2 r2, float fold_scale, float r_main, float r_sat, float r_b,
                 vec3 off0, vec3 off1) {
    vec2 e = vec2(eps, -eps);
    return normalize(
        e.xyy * map_dist(p + e.xyy, r1, r2, fold_scale, r_main, r_sat, r_b, off0, off1) +
        e.yyx * map_dist(p + e.yyx, r1, r2, fold_scale, r_main, r_sat, r_b, off0, off1) +
        e.yxy * map_dist(p + e.yxy, r1, r2, fold_scale, r_main, r_sat, r_b, off0, off1) +
        e.xxx * map_dist(p + e.xxx, r1, r2, fold_scale, r_main, r_sat, r_b, off0, off1)
    );
}

void main() {
    float aspect = u_resolution.x / max(u_resolution.y, 1.0);
    vec2 uv = (v_uv - 0.5) * 2.0;
    if (aspect >= 1.0) {
        uv.x *= aspect;
    } else {
        uv.y /= max(aspect, 0.1);
    }

    float zoom_z        = stvis_mod(0);
    float cam_roll      = stvis_mod(1);
    float cam_sway_x    = stvis_mod(2);
    float cam_sway_y    = stvis_mod(3);
    float fold_a1       = stvis_mod(4);
    float fold_a2       = stvis_mod(5);
    float fold_scale    = stvis_mod(6);
    float atom_scale    = stvis_mod(7);
    float palette_shift = stvis_mod(8);
    float bond_pulse    = stvis_mod(9);
    float beat_glow     = stvis_mod(10);
    float fov_scale     = stvis_mod(11);
    float mid_s         = stvis_mod(14);
    float tier          = stvis_mod(15);

    // Hoist per-frame rotation matrices and fold constants out of the raymarch loop
    mat2 r1 = rot2(fold_a1 * 0.65);
    mat2 r2 = rot2(fold_a2 * 0.65);
    float r_main = 0.28 * atom_scale;
    float r_sat  = 0.155 * atom_scale;
    float r_b    = 0.044 * (0.92 + 0.16 * mid_s);
    vec3 off0    = vec3(1.18, 0.84, 0.56) * (1.55 - 1.0);
    vec3 off1    = vec3(1.18, 0.84, 0.56) * (fold_scale - 1.0);

    // Levels arrive over their own peak (~1.0 on kicks): scaled back to the raw range this look was tuned on
    float energy = 0.27 * u_energy * clamp(u_is_playing, 0.0, 1.0);
    float beat   = u_beat_impulse * clamp(u_is_playing, 0.0, 1.0);

    vec2 cxy = cam_path(zoom_z);
    vec3 ro = vec3(cxy.x + cam_sway_x * 0.14, cxy.y + cam_sway_y * 0.14, zoom_z);
    vec2 target_xy = cam_path(zoom_z + 1.5);
    vec3 ta = vec3(target_xy.x, target_xy.y, zoom_z + 1.5);

    vec3 fwd = normalize(ta - ro);
    vec3 up0 = vec3(sin(cam_roll), cos(cam_roll), 0.0);
    vec3 right = normalize(cross(fwd, up0));
    vec3 up = cross(right, fwd);
    vec3 rd = normalize(right * uv.x + up * uv.y + fwd * fov_scale);

    float t = 0.08;
    float max_t = 13.0;
    float glow_sum = 0.0;
    float glow_z_acc = 0.0;
    bool did_hit = false;
    int steps = 0;
    int max_steps = (tier > 1.5) ? 30 : ((tier > 0.5) ? 36 : 44);

    for (int i = 0; i < 44; i++) {
        if (i >= max_steps) break;
        steps = i;
        vec3 p = ro + rd * t;
        float d = map_dist(p, r1, r2, fold_scale, r_main, r_sat, r_b, off0, off1);

        if (d < 0.35) {
            float prox = min(0.0012 / (0.024 + d * d * 4.5), 0.048) / (1.0 + t * 0.28);
            glow_sum += prox;
            glow_z_acc += prox * p.z;
        }

        float thresh = 0.0020 + t * 0.0022;
        if (d < thresh) {
            did_hit = true;
            break;
        }
        t += d * 0.96;
        if (t > max_t) break;
    }

    vec3 fog_col = mix(vec3(0.005, 0.007, 0.022), vec3(0.018, 0.006, 0.036), 0.5 + 0.5 * sin(palette_shift * 6.28318));
    vec3 col = fog_col;
    float glow_pal_idx = palette_shift + 0.25;

    if (did_hit) {
        vec3 p = ro + rd * t;
        vec4 hit = map_molecules(p, r1, r2, fold_scale, r_main, r_sat, r_b, off0, off1);
        float eps = 0.0018 + t * 0.0008;
        vec3 N = calc_normal(p, eps, r1, r2, fold_scale, r_main, r_sat, r_b, off0, off1);
        vec3 V = -rd;

        float ndotv = clamp(dot(N, V), 0.0, 1.0);
        float fresnel = pow(1.0 - ndotv, 3.2);

        vec3 l1_pos = ro + fwd * 1.2 + right * 0.7 + up * 0.6;
        vec3 l2_pos = ro + fwd * 6.0 - right * 0.9 - up * 0.5;
        vec3 L1 = normalize(l1_pos - p);
        vec3 L2 = normalize(l2_pos - p);

        float diff1 = max(dot(N, L1), 0.0);
        float diff2 = max(dot(N, L2), 0.0);
        float spec1 = pow(max(dot(reflect(-L1, N), V), 0.0), 42.0);
        float spec2 = pow(max(dot(reflect(-L2, N), V), 0.0), 24.0);

        float ao = clamp(1.0 - float(steps) / float(max_steps), 0.12, 1.0);
        ao = ao * ao;

        float is_bond = hit.w;
        float pal_idx = mix(hit.y, hit.z, is_bond) * 0.85 + palette_shift;
        glow_pal_idx = pal_idx + 0.15;
        vec3 base_col = irid_palette(pal_idx);
        vec3 rim_col  = irid_palette(pal_idx + 0.36 + (1.0 - ndotv) * 0.28);

        float sss = pow(1.0 - ndotv, 2.0) * 0.45 + 0.25 * max(dot(-L1, V), 0.0);
        float bond_wave = pow(0.5 + 0.5 * sin(p.z * 3.4 - bond_pulse * 1.5 + (p.x + p.y) * 2.2), 5.0);

        vec3 surf = base_col * (0.06 + 0.58 * diff1 + 0.28 * diff2) * ao;
        surf += base_col * sss * (0.28 + 0.35 * energy) * ao;
        surf += rim_col * fresnel * (1.55 + 1.05 * beat_glow);
        surf += (vec3(0.90, 0.96, 1.0) * spec1 * 1.35 + rim_col * spec2 * 0.65) * ao;

        if (is_bond > 0.5) {
            surf += rim_col * (0.35 + 1.55 * bond_wave * (0.55 + 0.75 * beat_glow)) * ao;
        } else {
            surf += base_col * pow(ndotv, 5.0) * (0.22 + 0.38 * beat);
        }

        float fog = exp(-t * t * 0.022);
        col = mix(fog_col, surf, fog);
    }

    float avg_z = (glow_sum > 1e-4) ? (glow_z_acc / glow_sum) : zoom_z;
    float g_pulse = 0.5 + 0.5 * sin(avg_z * 2.2 - bond_pulse);
    vec3 glow_col = irid_palette(glow_pal_idx + avg_z * 0.05);
    col += glow_col * glow_sum * (0.45 + 0.55 * g_pulse) * (0.36 + 0.30 * beat_glow);

    // Subtle zoom-warped Milkdrop feedback trails from previous HDR frame
    vec2 trail_uv = (v_uv - 0.5) / (1.008 + beat * 0.012) + 0.5;
    vec3 prev = stvis_sample_target(u_pass_0, clamp(trail_uv, 0.001, 0.999)).rgb;
    float trail_mix = (u_frame < 2.0) ? 0.0 : (0.18 + 0.12 * energy);
    col = mix(max(col, vec3(0.0)), max(prev, vec3(0.0)), trail_mix);

    frag_color = vec4(max(col, vec3(0.0)), 1.0);
}
