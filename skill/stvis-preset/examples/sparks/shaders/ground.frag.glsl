// Above the player (u_overlay 1) the ground stays empty; on its own the preset brings a dark one
in vec2 v_uv;
out vec4 frag_color;

void main() {
    vec3 c = pow(mix(vec3(0.010, 0.006, 0.006), vec3(0.002, 0.002, 0.005), v_uv.y), vec3(1.0 / 2.2));
    frag_color = u_overlay > 0.5 ? vec4(0.0) : vec4(c, 1.0);
}
