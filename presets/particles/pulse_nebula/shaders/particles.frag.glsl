in vec2 v_uv;
in vec4 v_color;
out vec4 frag_color;

// Streak: a thin gaussian line, bright at the head and fading to the tail
void main() {
    float across = exp(-v_uv.y * v_uv.y * 3.0);
    float along = 0.15 + 0.85 * clamp(0.5 + 0.5 * v_uv.x, 0.0, 1.0);
    frag_color = vec4(v_color.rgb * across * along, 0.0);
}
