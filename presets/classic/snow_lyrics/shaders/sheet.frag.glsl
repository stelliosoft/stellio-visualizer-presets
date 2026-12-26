// The night wherever no word and no cover lies: one read a pixel. `words` draws the rest
in vec2 v_uv;
out vec4 frag_color;

void main() { frag_color = vec4(stvis_sample_target(u_pass_0, v_uv).rgb, 1.0); }
