in vec2 v_q;
in vec3 v_color;
out vec4 frag_color;

void main() {
    float g = exp(-dot(v_q, v_q) * 3.2);
    frag_color = vec4(v_color * g, 0.0);
}
