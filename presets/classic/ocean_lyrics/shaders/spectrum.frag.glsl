// The sea at rest, made once: each wave's height and phase (r, g) and how many times it passes in 120 s (b). Two fields side by side.
// The waves are those of Ocean Zero, after Vercel Labs' ocean-wasm (see NOTICE.md)
#include "shaders/common.glsl"
in vec2 v_uv;
out vec4 frag_color;
vec4 strip(vec2 px) { return vec4(0.0); }
float hash(uint x, uint y) {
    uint h = x * 0x165667b1u + y * 0x27d4eb2fu;
    h = (h ^ (h >> 13u)) * 0x4bf375f1u;
    return float((h ^ (h >> 16u)) & 0x7fffffu) / 8388608.0;
}
void main() {
    ivec2 i = ivec2(v_uv * vec2(2 * N, N));
    int c = i.x / N;
    i.x -= c * N;
    i -= ivec2(greaterThanEqual(i, ivec2(N / 2))) * N;
    vec2 k = vec2(i) * TAU / TILE[c], wind = c == 0 ? vec2(0.65, 0.76) : vec2(0.74, 0.67);
    float U = c == 0 ? 19.0 : 13.0, amp = c == 0 ? 9.5e-6 : 4.8e-4, k2 = dot(k, k), l = sqrt(k2);
    frag_color = vec4(0.0, 0.0, 0.0, 1.0);
    if (l <= (c == 0 ? 1e-6 : 0.28) || i.x == -N / 2 || i.y == -N / 2) return;
    float t0 = U * U / 9.81 * l, P = exp(-1.0 / (t0 * t0) - 0.00035 * k2) * amp / k2 / k2, d = dot(k, wind) / l;
    P *= d > 0.0 ? d * d * d * d * 0.85 + 0.15 : d * d * 0.12;
    float w = sqrt(l * 9.81), wp = 0.855 * 9.81 / U, r = (w - wp) / (wp * 0.09);
    P *= exp(-0.5 * r * r) * 2.3 + 1.0;
    uint id = uint(((i.y & 255) << 8) | (i.x & 255)), seed = c == 0 ? 0x1337cafeu : 0x9e3779b9u;
    float A = sqrt(-log(max(hash(id ^ seed, id >> 8u), 1e-6)) * P), ph = TAU * hash((id + 1013u) ^ seed, (id >> 8u) + 31337u);
    frag_color = vec4(A * cos(ph), A * sin(ph), max(floor(w * 120.0 / TAU + 0.5), 1.0), 1.0);
}
