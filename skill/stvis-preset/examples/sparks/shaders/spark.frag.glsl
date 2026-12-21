in vec2 v_quad;
in vec3 v_light;
out vec4 frag_color;

void main() {
    float d = dot(v_quad, v_quad);
    float a = v_light.x * (exp(-d * 40.0) + 0.25 * exp(-d * 5.0)) * step(d, 1.0);
    vec3 c = mix(vec3(0.95, 0.25, 0.08), vec3(1.0, 0.85, 0.55), v_light.y);
    frag_color = vec4(c, a); // "blend": "alpha" multiplies rgb by a
}
