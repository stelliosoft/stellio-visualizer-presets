in vec2 v_q;
flat in mediump vec4 v_c;
flat in vec4 v_cell;
out mediump vec4 frag_color;
void main() {
    mediump float d = dot(v_q, v_q), round_ = exp(-d * 3.6) * (1.0 - smoothstep(0.6, 1.0, d));
    mediump float lump = stvis_sample_image(u_asset_1, (v_cell.xy + 0.5 + 0.48 * clamp(v_q, -1.0, 1.0)) / 4.0).r * (1.0 - smoothstep(0.8, 1.0, d));
    mediump float blur = 0.8 * max(1.0 - d, 0.0) * max(1.0 - d, 0.0) * (0.55 + 0.75 * lump); // out of focus: an even soft disc
    frag_color = vec4(v_c.rgb * mix(mix(round_, lump, v_cell.z), blur, v_cell.w), 0.0);
}
