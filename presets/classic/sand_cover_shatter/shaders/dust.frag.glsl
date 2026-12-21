in vec2 v_q;
in vec4 v_color;
out vec4 frag_color;

void main() {
    float d = dot(v_q, v_q);
    frag_color = v_color * exp(-d * 3.0);
}
