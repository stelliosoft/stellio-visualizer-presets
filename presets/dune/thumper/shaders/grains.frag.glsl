in vec2 v_local;
in vec4 v_color;
in float v_rad;
out vec4 frag_color;

void main() {
    float d = length(v_local);
    float m = 1.0 - smoothstep(v_rad - 0.5, v_rad + 0.5, d);
    frag_color = v_color * m;
}
