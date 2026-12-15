in vec2 v_uv;
in vec3 v_col;
out vec4 frag_color;

void main() {
    float across = exp(-v_uv.y * v_uv.y * 5.5);
    float along  = pow(clamp(v_uv.x, 0.0, 1.0), 1.4) * smoothstep(1.0, 0.88, v_uv.x * 0.92);
    float head_d = (v_uv.x - 0.92) * 8.0;
    float head   = exp(-head_d * head_d) * exp(-v_uv.y * v_uv.y * 9.0);
    vec3 c = v_col * (across * along * 1.15 + head * 1.45);
    frag_color = vec4(c, 1.0);
}
