// The night on the whole screen, with half a step of noise against bands
in vec2 v_uv;
out vec4 frag_color;
void main() {
    float n = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
    frag_color = vec4(stvis_sample_target(u_pass_0, v_uv).rgb + (n - 0.5) / 255.0, 1.0);
}
