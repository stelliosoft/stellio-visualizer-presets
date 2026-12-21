in vec2 v_uv;
out vec4 frag_color;
// The halo widened by four diagonal taps 7 screen pixels out.
void main() {
    vec2 d = 1.75/u_resolution;
    vec3 g = stvis_sample_target(u_pass_0,v_uv).rgb;
    g += 0.16*(stvis_sample_target(u_pass_0,v_uv+d).rgb+stvis_sample_target(u_pass_0,v_uv-d).rgb+stvis_sample_target(u_pass_0,v_uv+vec2(d.x,-d.y)).rgb+stvis_sample_target(u_pass_0,v_uv+vec2(-d.x,d.y)).rgb);
    frag_color = vec4(g,1);
}
