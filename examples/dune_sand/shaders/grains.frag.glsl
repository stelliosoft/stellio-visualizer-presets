in vec3 v_local;
in vec4 v_color;
in float v_rad;
out vec4 frag_color;

// A grain smeared along its motion: a capsule with a 1 px soft edge; light is spread evenly along the streak
void main() {
    float d = length(vec2(max(abs(v_local.x) - v_local.z, 0.0), v_local.y));
    float r = v_rad;
    float m = 1.0 - smoothstep(r - 0.5, r + 0.5, d);
    // defocused discs get a soft rim, sharp grains a slightly brighter core
    float core = r > 2.5 ? (0.75 + 0.25 * smoothstep(r * 0.4, r, d)) : 1.0 + 0.3 * (1.0 - smoothstep(0.0, r, d));
    frag_color = v_color * clamp(m * core, 0.0, 1.0);
}
