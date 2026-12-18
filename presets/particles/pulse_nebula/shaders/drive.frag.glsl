#include "shaders/accent.glsl"
in vec2 v_uv;
out vec4 frag_color;

// Kept across frames (drive:prev), from the spectrum's levels, no beat:
//   0  bass level smoothed (50 ms up, 0.3 s down) and squared, mids, highs (the same times), 0
//   1  the cover's accent, eased over a track change (accent.glsl)
//   2..65  its 64 shades, dark to light, worked out here once for all the particles
void main() {
    int x = int(gl_FragCoord.x);
    vec4 prev = stvis_fetch(u_pass_0, ivec2(x, 0));
    float dt = clamp(u_dt, 0.001, 0.05);
    if (x >= 1) {
        vec4 ac = accent_ease(stvis_fetch(u_pass_0, ivec2(1, 0)), dt, u_frame < 1.0);
        frag_color = x == 1 ? ac : vec4(accent_shade(ac.rgb, float(x - 2) / 63.0), 1.0);
        return;
    }
    vec3 now = clamp(vec3(u_bass, 0.5 * (u_low_mid + u_high_mid), u_treble), 0.0, 1.0);
    now = vec3(now.x * now.x, now.yz);
    vec3 was = u_frame < 1.0 || !(prev.x + prev.y + prev.z < 8.0) ? vec3(0.0) : prev.xyz;
    vec3 k = 1.0 - exp(-dt / mix(vec3(0.30), vec3(0.05), step(was, now)));
    frag_color = vec4(mix(was, now, k), 0.0);
}
