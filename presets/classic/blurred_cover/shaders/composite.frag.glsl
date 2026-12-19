// The small picture enlarged over the screen. Its grain is in it already: grain at full size cost the phone 2.4 ms
in vec2 v_uv;
out vec4 frag_color;

void main() { frag_color = vec4(stvis_sample_target(u_pass_0, v_uv).rgb, 1.0); }
