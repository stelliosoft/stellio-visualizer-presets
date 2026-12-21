// The atlas every later pass reads: see common.glsl
#include "shaders/common.glsl"
in vec2 v_uv;
out vec4 frag_color;
vec4 strip(vec2 px) { return stvis_sample_target(u_pass_2, px / vec2(512.0, 3.0)); }
vec3 wave(ivec2 i, int c) { // height, drift
    float g = c == 0 ? SWELL : CHOP * (0.55 + 0.45 * SWELL);
    return stvis_sample_target(u_pass_0, (vec2((i & (N - 1)) + ivec2(c * N, 0)) + 0.5) / vec2(2 * N, N)).xyz * vec3(1.0, vec2(c == 0 ? 1.40 : 1.35)) * g;
}
vec4 was(vec2 px) { return stvis_sample_target(u_pass_1, px / SEA); }
void main() {
    const int g = N + 2;
    ivec2 px = ivec2(v_uv * SEA);
    bool fresh = u_frame < 2.0;
    load();
    load_more();
    if (px.y < 2 * g) {
        int c = px.x / g;
        ivec2 i = ivec2(px.x % g, px.y % g) - 1;
        if (px.y >= g) { frag_color = vec4(wave(i, c), 1.0); return; }
        float k = float(N) * 0.5 / TILE[c];
        vec3 dx = (wave(i + ivec2(1, 0), c) - wave(i - ivec2(1, 0), c)) * k, dz = (wave(i + ivec2(0, 1), c) - wave(i - ivec2(0, 1), c)) * k;
        float xx = 1.0 + dx.y, zz = 1.0 + dz.z, j = xx * zz - dx.z * dz.y, den = max(j, 0.25);
        vec2 slope = vec2(dz.x * dx.z - dx.x * zz, dx.x * dz.y - dz.x * xx) / den;
        float src = c == 0 ? smoothstep(0.76, 0.44, j) : 0.75 * smoothstep(0.68, 0.38, j);
        float foam = fresh ? 0.0 : clamp(was(vec2(px) + 0.5).a, 0.0, 1.0) * exp(-u_dt / (c == 0 ? 3.6 : 1.4));
        frag_color = vec4(slope, j, max(foam, src * min(FOAM, 1.4)));
        return;
    }
    ivec2 i = px - ivec2(0, 2 * g); // the small ones: mean slope, mean squared slope, foam, a frame late
    const int a = N / 4, b = N / 16;
    int c, n;
    bool first = i.x < 2 * (a + 2);
    if (first) { c = i.x / (a + 2); i = ivec2(i.x % (a + 2), i.y) - 1; n = a; }
    else if (i.x < 2 * (a + 2) + 4 + 2 * (b + 2) && i.x >= N / 2 + 8 && i.y < b + 2) { i.x -= N / 2 + 8; c = i.x / (b + 2); i = ivec2(i.x % (b + 2), i.y) - 1; n = b; }
    else { frag_color = vec4(0.0); return; }
    i &= n - 1;
    vec4 sum = vec4(0.0);
    for (int y = 0; y < 2; y++) for (int x = 0; x < 2; x++) { // each read is four texels
        vec4 v = was(vec2(i * 4 + ivec2(x, y) * 2) + 2.0 + (first ? vec2(c * g, 0) : vec2(c * (a + 2), 2 * g)));
        sum += vec4(v.xy, first ? dot(v.xy, v.xy) * 1.25 : v.z, v.a);
    }
    frag_color = fresh ? vec4(0.0) : sum / 4.0;
}
