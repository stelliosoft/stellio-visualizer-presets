layout(location=0) in vec2 a_quad_pos;
out vec2 v_quad;
out vec3 v_light; // brightness, heat, softness

float hash(float n) { return fract(sin(n * 12.9898) * 43758.5453); }

void main() {
    float id = float(gl_InstanceIndex), depth = hash(id + 0.3); // 0 far, 1 near
    vec4 s = stvis_fetch(u_vpass_0, ivec2(0));
    float climb = hash(id) + s.y * mix(0.6, 1.8, depth), life = fract(climb); // near ones pass faster
    vec2 at = vec2(hash(id + 500.5 + 7.1 * floor(climb)), life * 1.1 - 0.05); // a new column each time
    at.x += 0.03 * sin(life * 9.0 + id) * (0.4 + s.x);
    float size = mix(0.0015, 0.006, depth * depth) * (1.0 + 0.5 * s.x) * 4.0; // the quad holds the halo too
    vec2 scale = vec2(u_resolution.y / u_resolution.x, 1.0) * size;
    v_quad = a_quad_pos;
    v_light = vec3(smoothstep(0.0, 0.08, life) * (1.0 - life) * mix(0.35, 1.0, depth) * (0.5 + 0.5 * s.x), 1.0 - life, depth);
    gl_Position = vec4(at * 2.0 - 1.0 + a_quad_pos * scale * 2.0, 0.0, 1.0);
}
