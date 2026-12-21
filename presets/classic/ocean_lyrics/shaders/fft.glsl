// A quarter of the inverse transform: 128 = 16 x 8, along AXIS, STEP 0 then 1; two complex numbers a texel
in vec2 v_uv;
out vec4 frag_color;
void main() {
    const int N = 128, A = 16, B = N / A;
    ivec2 px = ivec2(v_uv * vec2(2 * N, N));
    int tile = AXIS == 0 ? (px.x / N) * N : 0, n = AXIS == 0 ? px.x - tile : px.y;
#if STEP == 0
    int from = n % B, hop = B, terms = A;
    float turn = float(n / B) / float(A);
#else
    int from = (n % A) * B, hop = 1, terms = B;
    float turn = float(n) / float(N);
#endif
    vec2 w = vec2(cos(6.2831853 * turn), sin(6.2831853 * turn));
    vec2 at = AXIS == 0 ? vec2(float(tile + from) + 0.5, float(px.y) + 0.5) : vec2(float(px.x) + 0.5, float(from) + 0.5);
    vec2 step_ = (AXIS == 0 ? vec2(hop, 0) : vec2(0, hop)) / vec2(2 * N, N);
    at = at / vec2(2 * N, N) + step_ * float(terms - 1);
    vec4 s = vec4(0.0);
    for (int j = terms - 1; j >= 0; j--) {
        s = s * w.x + vec4(-s.y, s.x, -s.w, s.z) * w.y + stvis_sample_target(u_pass_0, at);
        at -= step_;
    }
    frag_color = s;
}
