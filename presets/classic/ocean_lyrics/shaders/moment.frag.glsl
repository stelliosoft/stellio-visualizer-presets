// The sea this moment, still as waves: height + i x-drift (r, g) and z-drift (b, a), so one transform gives all three
#include "shaders/common.glsl"
in vec2 v_uv;
out vec4 frag_color;
vec4 strip(vec2 px) { return stvis_sample_target(u_pass_1, px / vec2(512.0, 3.0)); }
vec4 rest(ivec2 i, int c) { return stvis_sample_target(u_pass_0, (vec2(i & (N - 1)) + vec2(c * N, 0) + 0.5) / vec2(2 * N, N)); }
void main() {
    ivec2 i = ivec2(v_uv * vec2(2 * N, N));
    int c = i.x / N;
    i.x -= c * N;
    vec4 t = strip(vec2(0.5, 1.5));
    float at = (mod(t.x, 15.0) * 8.0 + t.y / 16.0 + t.z) / 120.0;
    vec4 a = rest(i, c), b = rest(-i, c);
    float p = -TAU * fract(a.b * at), q = TAU * fract(b.b * at);
    vec2 h = 0.5 * (vec2(a.x * cos(p) - a.y * sin(p), a.x * sin(p) + a.y * cos(p)) + vec2(b.x * cos(q) + b.y * sin(q), b.x * sin(q) - b.y * cos(q)));
    i -= ivec2(greaterThanEqual(i, ivec2(N / 2))) * N;
    vec2 k = vec2(i) / max(length(vec2(i)), 1e-6);
    // drift = i k h; height + i (i kx h) = h (1 - kx)
    frag_color = vec4(h * (1.0 - k.x), vec2(-h.y, h.x) * k.y);
}
