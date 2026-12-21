// Tiling noise, made once: r clouds, g the lace foam leaves, b fine bubbles
in vec2 v_uv;
out vec4 frag_color;
float h(ivec2 p, int n, int s) {
    p = ivec2((p.x % n + n) % n, (p.y % n + n) % n);
    uint x = uint(p.x) * 374761393u + uint(p.y) * 668265263u + uint(s) * 2246822519u;
    x = (x ^ (x >> 13u)) * 1274126177u;
    return float((x ^ (x >> 16u)) & 65535u) / 65535.0;
}
float value(vec2 u, int n, int s) {
    vec2 p = u * float(n), f = fract(p);
    ivec2 i = ivec2(floor(p));
    f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    return mix(mix(h(i, n, s), h(i + ivec2(1, 0), n, s), f.x), mix(h(i + ivec2(0, 1), n, s), h(i + ivec2(1), n, s), f.x), f.y);
}
vec2 cells(vec2 u, int n, int s) { // the nearest two
    vec2 p = u * float(n), f = fract(p), d = vec2(9.0);
    ivec2 i = ivec2(floor(p));
    for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
        ivec2 o = ivec2(x, y);
        vec2 r = vec2(o) + vec2(h(i + o, n, s), h(i + o, n, s + 7)) - f;
        float l = length(r);
        if (l < d.x) d = vec2(l, d.x); else if (l < d.y) d.y = l;
    }
    return d;
}
void main() {
    vec2 u = (floor(v_uv * 258.0) - 0.5) / 256.0;
    float cloud = 0.0, a = 0.5, fine = 0.0;
    for (int i = 0; i < 6; i++) { cloud += a * value(u, 4 << i, i); a *= 0.5; }
    vec2 w = u + 0.05 * vec2(value(u, 8, 21), value(u, 8, 22)) + 0.02 * vec2(value(u, 24, 23), value(u, 24, 24));
    vec2 big = cells(w, 9, 31), small = cells(w, 23, 41), tiny = cells(u, 61, 51);
    float lace = max(1.0 - smoothstep(0.0, 0.22, big.y - big.x), 0.75 * (1.0 - smoothstep(0.0, 0.28, small.y - small.x)));
    fine = 0.6 * smoothstep(0.55, 0.1, tiny.x) + 0.4 * value(u, 64, 61);
    frag_color = vec4(cloud, lace * (0.55 + 0.6 * value(u, 12, 71)), fine, 1.0);
}
