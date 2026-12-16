in vec2 v_uv;
out vec4 frag_color;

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
    float a = 0.52;
    mat2 rot = mat2(0.80, 0.60, -0.60, 0.80);
    for (int i = 0; i < 5; i++) {
        v += a * noise2(p);
        p = rot * p * 2.04 + vec2(13.7, 9.2);
        a *= 0.5;
    }
    return v;
}

vec3 star_layer(vec2 uv, float scale, float t, float seed_off) {
    vec2 gv = fract(uv * scale) - 0.5;
    vec2 id = floor(uv * scale) + seed_off;
    float h = hash21(id);
    if (h < 0.82) return vec3(0.0);
    vec2 off = vec2(hash21(id + 11.3), hash21(id + 27.1)) - 0.5;
    float d = length(gv - off * 0.65);
    float tw = 0.65 + 0.35 * sin(t * (2.5 + h * 5.0) + h * 40.0);
    float core = exp(-d * d * 260.0) * tw;
    float halo = exp(-d * d * 28.0) * 0.38 * tw * smoothstep(0.92, 1.0, h);
    vec3 tint = mix(vec3(0.85, 0.92, 1.0), vec3(1.0, 0.68, 0.92), fract(h * 19.7));
    return tint * (core * 1.45 + halo);
}

void main() {
    // Convert bottom-left v_uv to top-left uv matching prototype coordinates
    vec2 uv = vec2(v_uv.x, 1.0 - v_uv.y);
    float aspect = u_resolution.x / max(u_resolution.y, 1.0);
    float t = u_time;
    float road_z = stvis_mod(0);
    float act = stvis_mod(9);
    // Levels arrive over their own peak (~1.0 on kicks): scaled back to the raw range this look was tuned on
    float energy = 0.27 * u_energy * clamp(u_is_playing, 0.0, 1.0);
    float beat = u_beat_impulse * clamp(u_is_playing, 0.0, 1.0);
    vec3 neb_amb = vec3(stvis_mod(6), stvis_mod(7), stvis_mod(8));

    float w_aurora  = smoothstep(0.24, 0.38, act) * (1.0 - smoothstep(0.62, 0.74, act));
    float w_crimson = smoothstep(0.64, 0.78, act) * (1.0 - smoothstep(0.92, 1.0, act));
    float w_blue    = clamp(1.0 - w_aurora - w_crimson, 0.0, 1.0);

    vec2 sky_p = (uv - vec2(0.5, 0.34)) * vec2(aspect, 1.0);
    vec2 drift = vec2(t * 0.025, -t * 0.015);
    vec2 q = vec2(fbm(sky_p * 2.1 + drift), fbm(sky_p * 2.1 - drift * 0.8 + vec2(4.2, 1.7)));
    float n1 = fbm(sky_p * 2.6 + q * 1.35 + vec2(t * 0.02, 0.0));
    float n2 = fbm(sky_p * 4.2 - q * 1.10 + vec2(0.0, t * 0.03));

    vec3 neb_act1 = vec3(0.02, 0.025, 0.06);
    neb_act1 += vec3(0.24, 0.36, 0.92) * smoothstep(0.32, 0.82, n1) * 0.95;
    neb_act1 += vec3(0.62, 0.22, 0.68) * smoothstep(0.40, 0.85, n2) * 0.65;
    neb_act1 += vec3(0.82, 0.56, 0.34) * smoothstep(0.54, 0.88, n1 * n2 * 1.8) * 0.85;

    vec3 neb_act2 = vec3(0.018, 0.008, 0.036);
    neb_act2 += vec3(0.28, 0.12, 0.48) * smoothstep(0.32, 0.82, n1) * 0.60;
    vec2 ap = sky_p - vec2(0.05 * sin(t * 0.4), -0.02);
    float wave_d = length(ap * vec2(0.95, 1.45) + vec2(0.14 * sin(ap.y * 5.0 + t * 0.6), 0.12 * cos(ap.x * 4.5)));
    float cloud_shape = smoothstep(0.60, 0.28, wave_d + (n1 - 0.5) * 0.22);
    float rim_band = smoothstep(0.58, 0.46, wave_d) * smoothstep(0.34, 0.47, wave_d);
    vec3 aurora_core = mix(vec3(0.68, 0.08, 0.24), vec3(0.82, 0.30, 0.08), smoothstep(-0.25, 0.35, ap.x));
    vec3 aurora_rim  = mix(vec3(0.82, 0.68, 0.08), vec3(0.08, 0.68, 0.52), smoothstep(0.38, 0.55, wave_d));
    neb_act2 += aurora_core * cloud_shape * (0.72 + beat * 0.16);
    neb_act2 += aurora_rim * rim_band * (0.80 + energy * 0.18);

    vec3 neb_act3 = vec3(0.04, 0.008, 0.006);
    neb_act3 += vec3(0.68, 0.14, 0.07) * smoothstep(0.34, 0.86, n1) * 0.95;
    neb_act3 += vec3(0.92, 0.36, 0.12) * smoothstep(0.48, 0.88, n2) * 0.55;

    vec3 col = neb_act1 * w_blue + neb_act2 * w_aurora + neb_act3 * w_crimson;
    col *= (0.92 + energy * 0.22 + beat * 0.14);

    col += star_layer(sky_p + vec2(t * 0.004, 0.0), 16.0, t, 1.0) * (1.1 + w_crimson * 0.8);
    col += star_layer(sky_p - vec2(t * 0.007, 0.0), 28.0, t, 53.0) * 0.85;
    col += star_layer(sky_p + vec2(0.0, t * 0.003), 46.0, t, 117.0) * 0.55;

    // Planet 1: volcanic lava-cracked planet
    float p1_a = stvis_mod(13);
    if (p1_a > 0.005) {
        vec2 dp = (uv - vec2(stvis_mod(10), stvis_mod(11))) * vec2(aspect, 1.0);
        float pr = stvis_mod(12);
        float d = length(dp);
        if (d < pr * 1.25) {
            float rim_glow = exp(-max(0.0, d - pr) * 38.0) * 0.45;
            col += vec3(1.0, 0.35, 0.20) * rim_glow * p1_a;
            if (d < pr) {
                vec2 sp = dp / pr;
                float z = sqrt(max(0.0, 1.0 - dot(sp, sp)));
                vec3 N = normalize(vec3(sp.x, -sp.y, z));
                float diff = max(0.0, dot(N, normalize(vec3(0.65, 0.45, 0.6))));
                float fres = pow(1.0 - z, 2.8);
                float lava = fbm(sp * 5.2 + vec2(t * 0.08, 0.0));
                float cracks = smoothstep(0.58, 0.72, lava);
                vec3 pcol = vec3(0.04, 0.015, 0.02) + vec3(0.12, 0.04, 0.05) * diff;
                pcol += vec3(1.35, 0.32, 0.08) * cracks * (0.85 + beat * 0.4);
                pcol += vec3(0.95, 0.38, 0.22) * fres * 0.75;
                col = mix(col, pcol, smoothstep(pr, pr * 0.94, d) * p1_a);
            }
        }
    }

    // Planet 2: distant crimson planet in Act 3
    float p2_a = smoothstep(0.62, 0.76, act) * (1.0 - smoothstep(0.93, 1.0, act));
    if (p2_a > 0.005) {
        float p2_u = smoothstep(0.60, 0.98, act);
        vec2 p2_pos = vec2(mix(0.64, 0.68, p2_u), mix(0.42, 0.36, p2_u));
        float pr = mix(0.018, 0.044, p2_u);
        vec2 dp = (uv - p2_pos) * vec2(aspect, 1.0);
        float d = length(dp);
        if (d < pr * 1.3) {
            col += vec3(0.95, 0.25, 0.18) * exp(-max(0.0, d - pr) * 45.0) * 0.35 * p2_a;
            if (d < pr) {
                vec2 sp = dp / pr;
                float z = sqrt(max(0.0, 1.0 - dot(sp, sp)));
                vec3 N = normalize(vec3(sp.x, -sp.y, z));
                float diff = max(0.0, dot(N, normalize(vec3(-0.5, 0.5, 0.6))));
                float fres = pow(1.0 - z, 2.5);
                float tex = fbm(sp * 4.0 - vec2(t * 0.06, 0.0));
                vec3 pcol = vec3(0.18, 0.03, 0.04) * (0.5 + 0.8 * tex) + vec3(0.55, 0.12, 0.10) * diff;
                pcol += vec3(0.95, 0.35, 0.28) * fres * 0.65;
                col = mix(col, pcol, smoothstep(pr, pr * 0.93, d) * p2_a);
            }
        }
    }

    // Infinite Perspective Space Highway + Metallic Guardrails (aspect-matched to cockpit cover framing)
    const float horizon_y = 0.405;
    if (uv.y > horizon_y) {
        float dy = uv.y - horizon_y;
        float z = 1.0 / max(dy, 0.0022);
        float rx = (uv.x - 0.5) * z * 0.34 * (aspect / (16.0 / 9.0));
        float abs_rx = abs(rx);
        float fog = exp(-z * 0.020);
        float wz = z * 0.45 + road_z;

        if (abs_rx <= 1.02) {
            float grain = noise2(vec2(rx * 22.0, wz * 4.0));
            vec3 road_col = vec3(0.008, 0.016, 0.032) * (0.80 + 0.35 * grain);
            road_col += neb_amb * (0.022 + 0.028 * smoothstep(0.0, 0.16, dy)) * (1.0 - 0.45 * abs_rx);

            float dash_cycle = fract(wz * 0.62);
            float dash_on = smoothstep(0.06, 0.12, dash_cycle) * smoothstep(0.46, 0.40, dash_cycle);
            float center_line = smoothstep(0.036, 0.012, abs_rx) * dash_on;
            float lane_dash = smoothstep(0.022, 0.007, abs(abs_rx - 0.46)) * dash_on * 0.40;
            vec3 yellow = vec3(1.10, 0.80, 0.16) * (0.95 + beat * 0.25);
            road_col = mix(road_col, yellow, clamp(center_line + lane_dash, 0.0, 1.0));

            float edge_line = smoothstep(0.028, 0.008, abs(abs_rx - 0.92));
            road_col += vec3(0.28, 0.40, 0.58) * edge_line * 0.85;

            vec3 horiz_glow = vec3(0.022, 0.035, 0.070) + neb_amb * 0.12;
            road_col = mix(horiz_glow, road_col, fog);
            float road_alpha = smoothstep(1.02, 0.98, abs_rx) * smoothstep(0.0, 0.006, dy);
            col = mix(col, road_col, road_alpha);
        }

        if (abs_rx > 0.98 && abs_rx < 1.42) {
            float g_u = (abs_rx - 0.98) / 0.44;
            float post_phase = fract(wz * 2.6);
            float post = smoothstep(0.20, 0.09, abs(post_phase - 0.5));
            float top_rail = smoothstep(0.02, 0.12, g_u) * smoothstep(0.34, 0.22, g_u);
            float mid_rail = smoothstep(0.32, 0.42, g_u) * smoothstep(0.62, 0.50, g_u);
            float post_bar = post * smoothstep(0.18, 0.28, g_u) * smoothstep(0.98, 0.82, g_u);
            vec3 metal_base = vec3(0.12, 0.16, 0.22) + neb_amb * 0.12;
            vec3 metal_hi   = vec3(0.55, 0.64, 0.78) + neb_amb * 0.16;
            vec3 rail_col = mix(metal_base, metal_hi, top_rail * 0.85 + mid_rail * 0.45);
            rail_col *= (0.65 + 0.45 * post);
            float rail_alpha = clamp(top_rail + mid_rail * 0.85 + post_bar * 0.92, 0.0, 1.0);
            rail_col = mix(vec3(0.025, 0.04, 0.08) + neb_amb * 0.10, rail_col, fog);
            col = mix(col, rail_col, rail_alpha * smoothstep(0.0, 0.008, dy));
        }
    }

    frag_color = vec4(max(col, vec3(0.0)), 1.0);
}
