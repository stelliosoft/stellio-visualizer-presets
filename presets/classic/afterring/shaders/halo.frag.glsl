in vec2 v_uv;
out vec4 frag_color;
// A 2.5 texel box (10 screen pixels) over the quarter size light field.
void main() {
    vec2 d = 1.0/u_resolution;
    vec3 c = vec3(0);
    for(int i=-1;i<=1;i++) for(int j=-1;j<=1;j++)
        c += (i==0?1.0:0.75)*(j==0?1.0:0.75)*stvis_sample_target(u_pass_0,v_uv+vec2(i,j)*d).rgb;
    frag_color = vec4(c/6.25,1);
}
