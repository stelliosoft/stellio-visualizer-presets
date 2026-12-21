in vec3 v_color;
in float v_d;
out vec4 frag_color;
void main() {
    frag_color = vec4(v_color*exp(-6.0*v_d*v_d),1.0);
}
