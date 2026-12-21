in vec3 v_local;
in vec4 v_color;
in float v_rad;
out vec4 frag_color;

// A grain smeared along its motion: a capsule with a 1 px soft edge
void main() {
    float d = length(vec2(max(abs(v_local.x) - v_local.z, 0.0), v_local.y));
    float m = 1.0 - smoothstep(v_rad - 0.5, v_rad + 0.5, d);
    // a streak spreads the grain's light over its length
    float spread = v_rad / (v_rad + v_local.z);
    float a = m * mix(1.0, spread, 0.6);
    frag_color = vec4(v_color.rgb * a, a);
}
