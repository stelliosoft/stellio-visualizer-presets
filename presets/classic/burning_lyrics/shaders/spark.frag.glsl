in vec2 v_q;
flat in mediump vec3 v_c;
out mediump vec4 frag_color;
void main() {
    mediump float d = dot(v_q, v_q);
    frag_color = vec4(v_c * ((exp(-d * 9.0) + 0.16 * exp(-d * 2.5)) * smoothstep(1.0, 0.6, d)), 0.0);
}
