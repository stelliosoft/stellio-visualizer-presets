// Trace table with its neighbourhood: (lo, hi) of column c, and (lo, hi) over columns c-4..c+4, which the beam
// reads first to skip pixels no stroke can reach. reads: trace.
in vec2 v_uv;
out vec4 frag_color;

void main() {
    int c = int(gl_FragCoord.x);
    int n = int(stvis_target_size(u_pass_0).x);
    vec2 e = stvis_fetch(u_pass_0, ivec2(c, 0)).xy;
    vec2 r = e;
    for (int k = -4; k <= 4; k++) {
        vec2 q = stvis_fetch(u_pass_0, ivec2(clamp(c + k, 0, n - 1), 0)).xy;
        r = vec2(min(r.x, q.x), max(r.y, q.y));
    }
    frag_color = vec4(e, r);
}
