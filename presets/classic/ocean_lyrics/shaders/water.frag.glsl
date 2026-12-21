// Water from above: sky in it, light through the crests, foam, the sun's glitter. From below: the sky through the surface
#include "shaders/common.glsl"
in vec3 v_rel;
in vec2 v_q;
in vec3 v_swell;
in vec2 v_lean;
flat in vec4 v_f0;
flat in vec4 v_f1;
flat in float v_f2;
out vec4 frag_color;
vec4 strip(vec2 px) { return vec4(0.0); }
vec4 sea_at(vec2 px) { return stvis_sample_target(u_pass_0, px / SEA); }
vec4 noise_at(vec2 u) { return stvis_sample_target(u_pass_3, (1.0 + fract(u) * 256.0) / 258.0); }
vec3 dome(vec3 d) { return stvis_sample_target(u_pass_2, 0.5 + 0.48 * sqrt(1.0 - max(d.y, 0.0)) * d.xz / max(length(d.xz), 1e-4)).rgb; }
float pow5(float x) { float y = x * x; return y * y * x; }
void main() {
    TINT = v_f0.rgb; BIG = v_f1.x; CLOCK = v_f1.y; GLITTER = v_f1.z; SWELL = v_f1.w;
    float dist = length(v_rel);
    vec3 D = v_rel / dist, V = -D;
    vec3 face_ = cross(dFdx(v_rel), dFdy(v_rel)); // the side the air is on, also where the lip hangs over
    vec2 qx = dFdx(v_q), qy = dFdy(v_q);
    face_ *= qx.y * qy.x - qx.x * qy.y < 0.0 ? -1.0 : 1.0;
    bool below = dist < 90.0 ? dot(face_, V) < 0.0 : v_f2 < v_f0.w;
    // slopes, three sizes of them, each gone before it would shimmer; what is gone is kept as roughness
    vec4 a = dist < 130.0 ? sea_at(sea_px(v_q, 0)) : vec4(0.0);
    if (dist > 45.0) a = mix(a, sea_at(sea_px4(v_q, 0)), smoothstep(45.0, 130.0, dist));
    vec4 b4 = sea_at(sea_px4(v_q, 1)), b = b4;
    if (dist < 18.0) b = mix(sea_at(sea_px(v_q, 1)), b4, smoothstep(5.0, 18.0, dist));
    if (dist > 22.0) b = mix(b, sea_at(sea_px16(v_q, 1)), smoothstep(22.0, 75.0, dist));
    float f1 = smoothstep(5.0, 18.0, dist), f3 = smoothstep(200.0, 700.0, dist);
    vec2 slope = a.xy * (1.0 - 0.7 * f3) + b.xy * (1.0 - f3);
    float near = 1.0 - smoothstep(5.0, 26.0, dist), close = 1.0 - smoothstep(1.2, 8.0, dist), mid = 1.0 - smoothstep(12.0, 60.0, dist);
    float rough = b4.z * f1 * 0.6 + 0.0004 + 0.010 * (1.0 - near) + 0.004 * (1.0 - close);
    vec2 ra = mat2(0.8, 0.6, -0.6, 0.8) * v_q, rb = mat2(0.28, -0.96, 0.96, 0.28) * v_q, ripple = vec2(0.0);
    if (mid > 0.0) ripple += sea_at(sea_px(ra * 2.7 + vec2(1.1, 0.7) * CLOCK, 1)).xy * mat2(0.8, 0.6, -0.6, 0.8) * 0.50 * mid;
    if (near > 0.0) ripple += sea_at(sea_px(rb * 7.9 - vec2(0.7, 1.3) * CLOCK, 1)).xy * mat2(0.28, -0.96, 0.96, 0.28) * 0.42 * near;
    if (close > 0.0) ripple += sea_at(sea_px(ra * 23.0 + vec2(1.9, 0.4) * CLOCK, 1)).xy * 0.30 * close;
    slope += ripple * (0.6 + 0.45 * GLITTER) * (below ? 0.35 : 1.0);
    vec3 N = normalize(vec3(slope.x, v_lean.x, slope.y + v_lean.y));

    vec3 tint = mix(vec3(1.0), TINT, 0.5 * stvis_param(2));
    vec3 sun = vec3(34.0, 17.0, 7.0) * mix(vec3(1.0), tint, 0.5) * (0.9 + 0.3 * BIG);
    vec3 teal = mix(vec3(0.010, 0.145, 0.135), vec3(0.030, 0.10, 0.11) * TINT, 0.25 * stvis_param(2));
    if (below) {
        vec3 n = -N;
        if (dot(n, V) < 0.05) n = normalize(n + V * (0.05 - dot(n, V)));
        vec3 T = refract(D, n, 1.333), R = reflect(D, n);
        float lens = smoothstep(1.12, 0.62, b.z) * (1.0 - f1); // thin troughs gather the light
        vec3 deep = mix(vec3(0.004, 0.030, 0.045), teal * 0.8, smoothstep(-0.75, -0.05, R.y)) * (0.75 + 0.9 * lens);
        vec3 c = deep;
        if (dot(T, T) > 0.0) {
            float nv = clamp(dot(T, -n), 0.0, 1.0), F = 0.02 + 0.98 * pow5(1.0 - nv), s = max(dot(T, SUN), 0.0);
            vec3 up = dome(normalize(vec3(T.x, max(T.y, 0.02), T.z))) * 1.15 + sun * (0.05 * pow(s, 20.0) + 0.7 * pow(s, 300.0)) * (0.7 + 0.8 * lens);
            c = mix(up * vec3(0.62, 0.95, 0.96), deep, F);
        }
        float lid = clamp(a.a * 0.9 + b.a * 0.4 + v_swell.z, 0.0, 1.0);
        if (lid > 0.01) c = mix(c, vec3(0.20, 0.34, 0.32), lid * 0.8 * smoothstep(0.25, 0.75, 0.35 * noise_at(v_q * 0.17).g + 0.4 * noise_at(rb * 0.61).g + 0.45 * noise_at(v_q * 0.11).r));
        frag_color = vec4(c, dist);
        return;
    }
    float nv = max(dot(N, V), 0.02), F = 0.02 + 0.98 * pow5(1.0 - nv) / (1.0 + 9.0 * rough);
    vec3 R = reflect(D, N);
    float up = smoothstep(-0.35, 0.12, R.y);
    R.y = abs(R.y) * 0.9 + 0.02 + rough;
    vec3 c = dome(normalize(R)) * F * mix(0.35, 1.0, up);
    // Light through a crest with the sun behind it
    float h = v_rel.y + v_f2, crest = clamp(h * 0.17 + 0.18 + 0.35 * v_swell.x + 0.9 * max(0.8 - a.z, 0.0), 0.0, 1.0);
    float back = (clamp(dot(D, normalize(SUN + vec3(0.0, 0.25, 0.0) - 0.35 * N)), 0.0, 1.0));
    back *= back * back;
    float face = clamp(0.30 - 1.5 * dot(N.xz, SUN.xz), 0.0, 1.4); // the side turned to us
    vec3 body = vec3(0.0022, 0.012, 0.024) + teal * (0.06 + crest * crest * (0.10 + 1.5 * back) * face);
    body += teal * vec3(1.3, 1.5, 1.2) * v_swell.y * v_swell.x * (0.5 + 0.9 * back); // a lip is thin
    c += body * (1.0 - F);
    // The sun's road
    vec3 H = normalize(SUN + V);
    float nh = max(dot(N, H), 0.0), al = 0.0011 + rough * 0.75, q = (nh * nh) * (al - 1.0) + 1.0;
    float spec = min(al / (3.1416 * q * q), 420.0) * (0.02 + 0.98 * pow5(1.0 - max(dot(H, V), 0.0)));
    c += sun * spec * max(dot(N, SUN) + 0.12, 0.0) * 0.55 * GLITTER;
    // Foam: fresh on the fold, lace as it ages, and what a breaking swell throws and leaves
    float lipped = v_swell.y * smoothstep(0.45, 0.95, v_swell.x), left = v_swell.z * (0.34 + 0.46 * smoothstep(0.35, 0.65, noise_at(v_q * vec2(0.041, 0.023)).r));
    float aged = clamp(a.a * 1.05 + b.a * 0.55 * smoothstep(-0.6, 1.6, h), 0.0, 1.0), made = clamp(max(aged, left) + 0.25 * min(aged, left) + lipped * 0.55, 0.0, 1.0);
    if (made > 0.05) {
        vec4 n1 = noise_at(v_q * 0.17 + slope * 0.02), n2 = noise_at(rb * 0.61), n3 = noise_at(ra * 2.3);
        float pour = noise_at(v_q * vec2(0.83, 0.11) + slope * 0.03).r; // it falls in ropes, away from us to us
        float web = 0.40 * n1.g + 0.34 * n2.g + 0.26 * n3.g, clump = n1.r * 0.6 + n2.r * 0.4, full = smoothstep(0.62, 1.0, made);
        float cover = smoothstep(0.0, 0.34, made * 1.15 - 0.95 + 0.75 * web + 0.55 * (clump - 0.3)) * smoothstep(0.05, 0.35, made);
        float ropes = smoothstep(0.36, 0.66, 0.45 * pour + 0.35 * n1.r + 0.20 * n2.r);
        float sheet = full * smoothstep(0.10, 0.75, ropes + 0.35 * (n3.b - 0.5) + 0.5 * smoothstep(0.80, 1.0, v_swell.x) * v_swell.y);
        cover = clamp(max(cover * (0.45 + 0.6 * n3.b), sheet), 0.0, 1.0) * mix(1.0, 0.55, smoothstep(60.0, 400.0, dist));
        float light = 0.45 + 0.55 * max(dot(normalize(vec3(slope.x * 1.4, 1.0, slope.y * 1.4)), normalize(SUN + vec3(0.0, 0.35, 0.0))), 0.0);
        vec3 white = (vec3(0.34, 0.32, 0.38) + vec3(0.70, 0.44, 0.28) * mix(vec3(1.0), tint, 0.6)) * light * (0.34 + 0.40 * n3.b + 0.50 * ropes);
        c = mix(c, white, cover * 0.92);
    }
    // Air
    if (dist > 50.0) {
        float air = 1.0 - exp((50.0 - dist) * 0.0018);
        c = mix(c, dome(normalize(vec3(D.x, 0.015, D.z))), air * air * (3.0 - 2.0 * air));
    }
    frag_color = vec4(c, dist);
}
