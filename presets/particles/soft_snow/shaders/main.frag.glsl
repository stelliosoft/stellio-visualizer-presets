// The snow enlarged over the screen. Nothing else here: each step in this pass costs a phone over 2 million pixels
in vec2 v_uv;
out vec4 frag_color;

void main() { frag_color = stvis_sample_target(u_pass_0, v_uv); }
