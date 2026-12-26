in vec2 v_q;
flat in mediump vec4 v_c;
out mediump vec4 frag_color;
void main() {
    mediump float d = dot(v_q, v_q);
    frag_color = vec4(v_c.rgb * (mix(exp(-d * 3.2), 0.55 * (1.0 - d) * (1.0 - d), v_c.w) * (1.0 - smoothstep(0.6, 1.0, d))), 0.0);
}
