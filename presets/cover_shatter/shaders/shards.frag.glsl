in vec2 v_uv;
in vec3 v_normal;
in vec3 v_world_pos;
in vec3 v_bary;
in float v_glow;
in float v_shatter;

out vec4 frag_color;

void main() {
    vec3 tex = stvis_sample_image(u_cover_tex, v_uv).rgb;
    vec3 albedo = pow(max(tex, vec3(0.0)), vec3(2.2));

    vec3 N = normalize(gl_FrontFacing ? v_normal : -v_normal);
    vec3 V = normalize(vec3(0.0, 0.0, 2.75) - v_world_pos);
    vec3 L1 = normalize(vec3(-0.45, 0.65, 0.85));
    vec3 L2 = normalize(vec3( 0.65,-0.35, 0.55));

    float ndl1 = max(dot(N, L1), 0.0);
    float ndl2 = max(dot(N, L2), 0.0);
    vec3 H1 = normalize(L1 + V);
    float spec = pow(max(dot(N, H1), 0.0), 28.0) * 0.65;

    vec3 face_albedo = gl_FrontFacing ? albedo : (albedo * 0.38 + vec3(0.03, 0.04, 0.09));
    vec3 lit = face_albedo * (0.42 + 0.72 * ndl1) + face_albedo * vec3(0.25, 0.78, 1.0) * (0.28 * ndl2);
    lit += vec3(1.0, 0.90, 0.78) * spec;

    float beat_pulse = stvis_mod(8);
    vec3 col = mix(albedo * (1.02 + 0.06 * beat_pulse), lit, clamp(v_shatter * 1.15, 0.0, 1.0));

    if (v_glow > 0.002) {
        float bmin = min(v_bary.x, min(v_bary.y, v_bary.z));
        float fw = max(fwidth(bmin), 0.002);
        float rim = 1.0 - smoothstep(0.0, fw * 2.6 + 0.032, bmin);
        float inner_rim = 1.0 - smoothstep(0.0, fw * 1.2 + 0.012, bmin);
        float color_mix = clamp(0.5 + 0.5 * sin(v_uv.x * 12.0 + v_uv.y * 9.0), 0.0, 1.0);
        vec3 warm_edge = mix(vec3(1.0, 0.62, 0.16), max(u_palette_accent.rgb, vec3(0.2)), 0.25);
        vec3 cool_edge = mix(vec3(0.18, 0.94, 1.0), max(u_palette_primary.rgb, vec3(0.2)), 0.25);
        vec3 rim_col = mix(warm_edge, cool_edge, color_mix);
        col += rim_col * (rim * 1.15 + inner_rim * 1.45) * v_glow;
    }

    frag_color = vec4(col, 1.0);
}
