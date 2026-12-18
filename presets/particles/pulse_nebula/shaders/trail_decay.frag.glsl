in vec2 v_uv;
out vec4 frag_color;

// Trails: last frame, faded and pushed outwards (harder as the bass is louder), so bursts leave a warp
void main() {
    float zoom = 1.004 + 0.03 * 0.6 * stvis_fetch(u_pass_1, ivec2(0, 0)).x;
    vec2 uv = (v_uv - 0.5) / zoom + 0.5;
    vec3 c = stvis_sample_target(u_pass_0, uv).rgb;
    float fade = 0.60 + 0.054 * u_energy;
    frag_color = vec4(max(c - 0.002, vec3(0.0)) * fade, 1.0);
}
