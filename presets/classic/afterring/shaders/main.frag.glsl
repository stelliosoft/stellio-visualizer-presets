in vec2 v_uv;
out vec4 frag_color;
void main() {
    vec3 c = stvis_sample_target(u_pass_0,v_uv).rgb;
    vec3 glow = stvis_sample_target(u_pass_1,v_uv).rgb;
    frag_color = vec4(pow(1.0-exp(-stvis_param(1)*(c+0.19*glow)),vec3(0.4545)),1);
}
