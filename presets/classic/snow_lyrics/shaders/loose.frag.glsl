// What has let go: r the snow that slides off the letters and falls apart into powder, g how long it has been falling,
// b the letters of a line that is over, on their way out
#include "shaders/common.glsl"
in vec2 v_uv;
flat in vec4 v_now; // seconds since the words changed, how they did, how fast time runs
out vec4 frag_color;

void main() {
    if (u_frame < 2.0) { frag_color = vec4(0.0); return; }
    float dt = clamp(u_dt, 0.001, 0.05) * v_now.z;
    vec2 q = v_uv * vec2(aspect(), 1.0);
    vec3 n = stvis_sample_image(u_asset_0, q * 3.1 + u_track_seed).rgb, m = stvis_sample_image(u_asset_0, q * 9.0).rgb;
    // how long what comes from above has been falling: under a lump there is nothing yet, and it must not stop there
    float age = max(stvis_sample_target(u_pass_1, v_uv).g, max(stvis_sample_target(u_pass_1, v_uv + vec2(0.0, 0.004)).g, stvis_sample_target(u_pass_1, v_uv + vec2(0.0, 0.010)).g));
    // it goes by lumps, each at a moment of its own, faster and faster, then as fast as powder falls
    float t = max(age - 0.06 * n.r, 0.0), v = min(0.80 * t, 0.26);
    vec2 from = v_uv + vec2((m.r - 0.5) * 0.07 * t / aspect(), v + (m.g - 0.5) * 0.14 * t) * dt;
    vec4 p = stvis_sample_target(u_pass_1, from);
    float r = max(p.r * exp(-dt * (0.5 + 6.5 * p.g)) - dt * 0.6 * p.g * m.b, 0.0), a = r > 0.003 ? p.g + dt : 0.0;
    // the snow of a word that goes, and all of it the moment the words are others
    vec4 cap = stvis_sample_target(u_pass_2, v_uv);
    bool turn = v_now.x == 0.0 && v_now.y < 1.5;
    float add = turn ? cap.r : cap.b * (1.0 - exp(-dt * 22.0));
    a = mix(a, 0.0, clamp(add / max(r + add, 0.01), 0.0, 1.0));
    r = turn ? max(r, add) : min(r + add * (1.0 - r), 1.0);
    vec4 ink = stvis_sample_target(u_pass_3, v_uv);
    float old = turn && ink.r > 0.0 ? ink.g * ink.a / max(ink.r, 0.01) : max(stvis_sample_target(u_pass_1, v_uv).b - dt * 9.0, 0.0);
    frag_color = vec4(r, a, old, 1.0);
}
