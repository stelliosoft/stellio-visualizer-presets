// The small picture enlarged over the screen, and nothing else: this pass costs a phone over 2 million pixels
in vec2 v_uv;
out vec4 frag_color;

void main() { frag_color = vec4(stvis_sample_target(u_pass_0, v_uv).rgb, 1.0); }
