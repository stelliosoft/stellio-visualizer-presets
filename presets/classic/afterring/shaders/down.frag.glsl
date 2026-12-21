in vec2 v_uv;
out vec4 frag_color;
// The light field averaged 4 x 4 into a quarter size texel: four bilinear taps.
void main() {
    vec2 d = 0.25/u_resolution;
    vec3 c = stvis_sample_target(u_pass_0,v_uv+vec2(-d.x,-d.y)).rgb+stvis_sample_target(u_pass_0,v_uv+vec2(d.x,-d.y)).rgb
           + stvis_sample_target(u_pass_0,v_uv+vec2(-d.x,d.y)).rgb+stvis_sample_target(u_pass_0,v_uv+d).rgb;
    frag_color = vec4(0.25*c,1);
}
