in vec2 v_at;
flat in vec4 v_light;
out vec4 frag_color;
void main() { frag_color = vec4(v_light.rgb * smoothstep(1.0, 0.1, dot(v_at, v_at)), 0.0); }
