// The sung line in the sky, on a quad only as large as its text: the line being sung, and the next one taking its place.
// Each line as large as fits: up to 1.2 times a screen-wide picture, a long one as wide as 92% of the screen
#include "shaders/common.glsl"
layout(location=0) in vec2 a_quad_pos;
out vec2 v_p;      // where on the screen, from the line's middle, in screen-wide pictures' halves (u_lyrics_tex uv - (0.5, 0.75))
flat out vec4 v_k; // how much of the sung line, of the next one, then how far each is lifted (in the picture's uv)
flat out vec4 v_s; // the whole line's weight, the voice, each line's size
vec4 strip(vec2 px) { return stvis_sample_target(u_vpass_0, px / vec2(512.0, 3.0)); }
void main() {
    load();
    load_more();
    float show = SHOWN.x * (1.0 - DIVE) * smoothstep(-0.6, 0.4, CAM.y - LEVEL); // not under the water
    // a line rises and goes in its last 0.5 s, the next one rises into its place: when its turn comes, it is there already
    const float LIFT = 0.1; // of the picture's uv, about a row
    int n = int(u_lyric_words);
    vec4 r0 = stvis_lyric_line(0), r1 = stvis_lyric_line(1) + vec4(0.0, 0.5, 0.0, 0.0);
    float left = n > 0 ? clamp((stvis_lyric_word(0, n - 1).end - u_track_pos) / 0.5, 0.0, 1.0) : 0.0; // 1 until its last 0.5 s, 0 at its end
    float k = smoothstep(0.4, 1.0, left) * step(1e-4, r0.z), next = r1.z > 0.0 ? 1.0 - smoothstep(0.0, 0.6, left) : 0.0;
    v_k = vec4(k, next, LIFT * (1.0 - left), LIFT * left);
    vec2 res = u_resolution, size = vec2(min(res.x, 1.15 * res.y)) * vec2(1.0, 0.125) / res; // the half is 8 to 1
    vec2 fit = 0.92 / (size.x * max(vec2(r0.z, r1.z), 0.05));
    vec2 s = min(vec2(1.2), fit);
    v_s = vec4(show, SHOWN.z, s);
    vec2 lo = vec2(9.0), hi = vec2(-9.0), m = vec2(36.0 / 2048.0, 36.0 / 512.0); // both lines' text, room for the shade and the lift
    if (k > 0.0) { lo = min(lo, (r0.xy - m - vec2(0.5, 0.75)) * s.x); hi = max(hi, (r0.xy + r0.zw + m + vec2(0.0, v_k.z) - vec2(0.5, 0.75)) * s.x); }
    if (next > 0.0) { lo = min(lo, (r1.xy - m - vec2(0.0, v_k.w) - vec2(0.5, 0.75)) * s.y); hi = max(hi, (r1.xy + r1.zw + m - vec2(0.5, 0.75)) * s.y); }
    v_p = mix(lo, hi, a_quad_pos * 0.5 + 0.5);
    vec2 mid = vec2(0.5, res.y > res.x ? 0.75 : 0.77), at = mid + v_p * vec2(size.x, 2.0 * size.y);
    gl_Position = show * (k + next) < 0.003 || hi.x <= lo.x ? vec4(2.0, 2.0, 0.0, 1.0) : vec4(at * 2.0 - 1.0, 0.0, 1.0);
}
