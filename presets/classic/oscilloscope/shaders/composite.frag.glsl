// Screen: graticule, phosphor afterglow, glow (swells with the bass), and the newest sweep as a crisp beam whose
// white-hot core follows the treble. reads: phos, glow_b, trace, info.
#include "shaders/common.glsl"
in vec2 v_uv;
out vec4 frag_color;

float aa_line(float d, float px) {
    return clamp(1.0 - d / max(px, 1e-4), 0.0, 1.0);
}

void main() {
    vec3 fr = scope_frame();
    vec2 P = scope_pos(v_uv, fr);
    float px = scope_px(fr);
    float nx = fr.y, ny = fr.z;
    float bass = clamp(stvis_mod(0), 0.0, 1.5);
    float treb = clamp(stvis_mod(1), 0.0, 1.5);
    float glow_k = clamp(stvis_param(1), 0.0, 2.0);
    float grat_on = stvis_param(2);

    vec3 col = vec3(0.0012, 0.0022, 0.0018);

    // graticule: divisions, brighter frame, centre axes with fifth-division ticks
    vec2 a = abs(P);
    if (grat_on > 0.5 && a.x <= nx + px && a.y <= ny + px) {
        vec2 g = abs(fract(P + 0.5) - 0.5);
        float lines = max(aa_line(g.x, px), aa_line(g.y, px));
        float frame = max(aa_line(abs(a.x - nx), px * 1.3), aa_line(abs(a.y - ny), px * 1.3));
        vec2 t = abs(fract(P * 5.0 + 0.5) - 0.5) / 5.0;
        float ticks = max(aa_line(t.x, px) * step(a.y, 0.09), aa_line(t.y, px) * step(a.x, 0.09));
        float gl = max(lines * 0.55, max(frame, ticks * 0.9));
        col += vec3(0.055, 0.085, 0.075) * gl;
    }

    // phosphor afterglow: soft-saturating, so dense trails burn toward white
    vec3 ph = max(stvis_sample_target(u_pass_0, v_uv).rgb, vec3(0.0));
    col += vec3(1.0) - exp(-ph * 1.3);
    vec3 gl = max(stvis_sample_target(u_pass_1, v_uv).rgb, vec3(0.0));
    col += gl * glow_k * (0.5 + 0.8 * bass);

    // newest sweep, crisp at full resolution
    vec4 st = stvis_fetch(u_pass_3, ivec2(4, 0));
    vec4 r = stvis_fetch(u_pass_3, ivec2(0, 0));
    float gain = scope_amp(fr) / max(st.y, 0.02);
    if (abs(P.y) < min(r.z * 1.6 * gain, scope_amp(fr) * 1.12) + 4.0 * px) {
        float b;
        SCOPE_BEAM(u_pass_2, P, px, nx, gain, scope_amp(fr), 1.0 * px, b);
        vec3 tint = scope_tint(st.z);
        vec3 core = mix(tint, vec3(0.82, 1.0, 0.86), 0.5 + 0.35 * clamp(treb, 0.0, 1.0));
        col += core * b * 1.1;
    }

    // tone: soft shoulder, sRGB, slight edge falloff of the CRT face, dither
    col = col / (1.0 + 0.25 * max(max(col.r, col.g), col.b));
    vec2 q = v_uv - 0.5;
    col *= 1.0 - 0.35 * dot(q, q);
    col = pow(max(col, vec3(0.0)), vec3(1.0 / 2.2));
    float n = fract(sin(dot(floor(gl_FragCoord.xy), vec2(12.9898, 78.233))) * 43758.5453);
    col += (n - 0.5) / 255.0;
    frag_color = vec4(clamp(col, 0.0, 1.0), 1.0);
}
