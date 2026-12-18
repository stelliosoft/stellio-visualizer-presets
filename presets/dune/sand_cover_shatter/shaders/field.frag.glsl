#include "shaders/common.glsl"
in vec2 v_uv;
out vec4 frag_color;

// The spectrum on its way out from the cover's centre: x = band (low to high), y = distance from the centre.
// Row 0 is the level now, each row out the level as it was when it left the centre, WAVE_ROWS_S rows a second.
void main() {
    ivec2 c = ivec2(gl_FragCoord.xy);
    float now = stvis_fetch(u_pass_0, ivec2(c.x, 1)).x;
    float from = float(c.y) - clamp(u_dt, 0.0, 0.05) * WAVE_ROWS_S;
    float v = now;
    if (from > 0.0 && u_frame > 0.5) {
        int i = int(floor(from));
        v = mix(stvis_fetch(u_pass_1, ivec2(c.x, i)).x, stvis_fetch(u_pass_1, ivec2(c.x, i + 1)).x, from - float(i));
    }
    frag_color = vec4(v >= 0.0 && v <= 2.0 ? v : 0.0, 0.0, 0.0, 1.0);
}
