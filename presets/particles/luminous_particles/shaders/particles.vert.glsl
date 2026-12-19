#include "shaders/accent.glsl"
layout(location=0) in vec2 a_quad_pos;

out vec2 v_uv;
out vec4 v_color;
out float v_glow;

// 4,096 grains placed afresh each frame from their number, the drive's levels and the turning: three shells of waves
// about a centre (30, 30 and 22 %) and a tilted three-armed galaxy round them.
const float TAU = 6.28318531;
const uint N = 4096u;

float h01(uint id, uint salt) {
    uint v = (id * 7919u + salt) * 747796405u + 2891336453u;
    v = ((v >> ((v >> 28u) + 4u)) ^ v) * 277803737u;
    return float(((v >> 22u) ^ v) >> 8u) * (1.0 / 16777216.0);
}

// The bass level as it was `ago` s before now
float punchAt(float ago) {
    float x = clamp(ago * 60.0, 0.0, 62.0);
    int i = int(x);
    return mix(stvis_fetch(u_vpass_0, ivec2(i, 2)).x, stvis_fetch(u_vpass_0, ivec2(i + 1, 2)).x, x - float(i));
}

vec3 ownPalette(float t) {
    return clamp(vec3(0.32, 0.42, 0.62) + vec3(0.48, 0.50, 0.38) * cos(TAU * (t + vec3(0.68, 0.30, 0.02))),
                 vec3(0.03, 0.05, 0.14), vec3(1.0));
}

void main() {
    // 4096 grains at every tier but the lowest (3277): the manifest asks for four times that, a tier draws 20..100% of it.
    // Their order is spread over every shell and arm
    if (gl_InstanceIndex >= int(N)) { gl_Position = vec4(2.0, 2.0, 0.0, 1.0); v_uv = vec2(2.0); v_color = vec4(0.0); v_glow = 0.0; return; }
    uint i = (uint(gl_InstanceIndex) * 1597u) & (N - 1u);
    vec4 s0 = stvis_fetch(u_vpass_0, ivec2(0, 0));
    vec4 s1 = stvis_fetch(u_vpass_0, ivec2(1, 0));
    vec4 tone = stvis_fetch(u_vpass_0, ivec2(2, 0));
    vec4 lv = stvis_fetch(u_vpass_0, ivec2(3, 0));
    float t = s0.x, punch = lv.x, mid = lv.y, treble = lv.z, energy = lv.w;
    float bass = 0.31 * s1.x, breath = clamp(s1.y, -0.2, 1.4);
    int mode = int(stvis_param(1) + 0.5);   // 0 Cover (Cosmic without one), 1 Cosmic, 2 Aurora, 3 Solar
    float shift = s0.y + (mode == 2 ? 0.28 : (mode == 3 ? 0.62 : 0.0));
    float accent = mode == 0 ? tone.a : 0.0;

    float phase = TAU * h01(i, 1u), size = 0.65 + 0.85 * h01(i, 2u);
    float r1 = h01(i, 3u) - 0.5, r2 = h01(i, 4u) - 0.5, r3 = h01(i, 5u) - 0.5, r4 = h01(i, 6u);
    vec3 p, col;
    float alpha, psize, limb = 0.5, shade;
    if (i < 3359u) {
        int layer = i < 1228u ? 0 : (i < 2456u ? 1 : 2);
        uint j = i - (layer == 0 ? 0u : (layer == 1 ? 1228u : 2456u));
        float n = layer == 2 ? 903.0 : 1228.0;
        int band = layer == 0 ? int(j % 6u) : (layer == 1 ? 4 : 8) + int(j % 8u);
        float b = stvis_fetch(u_vpass_0, ivec2(band, 1)).x;
        float y = clamp(1.0 - 2.0 * (float(j) + 0.5) / n + r1 * 0.04, -0.999, 0.999);
        float speed = layer == 0 ? 0.22 + 0.12 * r4 : (layer == 1 ? -0.18 - 0.10 * r4 : 0.14 + 0.16 * r4);
        float th = mod(float(j) * 2.39996323, TAU) + r2 * 0.12 + t * speed * (1.0 + energy * 0.8);
        float ring = sqrt(1.0 - y * y);
        vec3 nrm = vec3(ring * cos(th), y, ring * sin(th));
        float w1 = sin(th * 3.0 + t * 2.1 + phase * 0.3) * cos(y * 4.0 - t * 1.6);
        float w2 = sin(th * 5.0 - t * 2.8) * sin(y * 6.0 + t * 2.3);
        float w3 = cos(dot(nrm, vec3(4.0, 3.5, -4.5)) + t * 2.5);
        float rad, pal;
        if (layer == 0) {
            rad = (0.34 + r3 * 0.045) * (1.0 + breath * 0.22 + b * 0.16) + (w1 * 0.045 + w3 * 0.025) * (0.45 + bass * 1.1);
        } else if (layer == 1) {
            rad = (0.51 + r3 * 0.055) * (1.0 + breath * 0.16 + mid * 0.18 + b * 0.14) + (w1 * 0.075 + w2 * 0.045) * (0.5 + mid * 1.25);
        } else {
            rad = (0.68 + r3 * 0.08) * (1.0 + breath * 0.14 + treble * 0.22 + b * 0.18) + (w2 * 0.085 + w3 * 0.06) * (0.6 + treble * 1.4);
        }
        // the bass wave: the level heard as long ago as it takes to run out to this radius
        float wave = punchAt((rad - 0.28) * 1.1);
        wave *= wave;
        rad += wave * 0.075;
        p = nrm * rad;
        p.xz = vec2(p.x * cos(s0.z) + p.z * sin(s0.z), -p.x * sin(s0.z) + p.z * cos(s0.z));
        p.yz = vec2(p.y * cos(s1.w) - p.z * sin(s1.w), p.y * sin(s1.w) + p.z * cos(s1.w));
        p.xy = vec2(p.x * cos(s0.w) - p.y * sin(s0.w), p.x * sin(s0.w) + p.y * cos(s0.w));
        limb = 1.0 - abs(p.z / (length(p) + 1e-4));
        limb *= limb;
        pal = layer == 0 ? 0.04 + 0.14 * limb + 0.08 * w1 + bass * 0.10
            : (layer == 1 ? 0.24 + 0.16 * limb + 0.10 * w2 + mid * 0.14 : 0.48 + 0.18 * limb + 0.12 * w3 + treble * 0.18);
        // inner shell light, outer deep; the waves walk the shade, the hue stays the cover's
        col = mix(ownPalette(pal + shift), accent_shade(tone.rgb, 0.67 - 0.75 * pal + 0.28 * limb + 0.06 * sin(s0.y * TAU)), accent);
        col = col * (0.42 + 1.15 * limb + wave * 1.35 + b * 0.32)
            + wave * mix(vec3(0.45, 0.55, 0.70), accent_shade(tone.rgb, 0.85), accent);
        alpha = (0.14 + 0.30 * limb + wave * 0.28) * clamp(0.5 + 0.5 * p.z / (rad + 0.01), 0.18, 1.0);
        psize = (0.0026 + 0.0026 * size) * (0.80 + 0.50 * limb + punch * 0.25 + wave * 0.45);
    } else {
        uint j = i - 3359u;
        float b = stvis_fetch(u_vpass_0, ivec2(int(j % 16u), 1)).x;
        float out2 = r4 * r4, r0 = 0.55 + out2 * 0.92;
        float th = float(j % 3u) * TAU / 3.0 + r0 * 3.4 + r1 * (0.45 + 0.55 * out2)
                 + t * 0.35 / (0.4 + r0) * (1.0 + 0.4 * r3) * (1.0 + energy * 1.15);
        float r = r0 * (1.0 + breath * 0.10 + b * 0.08);
        p = vec3(r * cos(th), r2 * (0.18 + 0.40 * out2) + sin(th * 2.0 + t * 1.4 + phase) * (0.06 + mid * 0.09), r * sin(th));
        float tx = 0.92 + 0.15 * sin(t * 0.31);
        p.yz = vec2(p.y * cos(tx) - p.z * sin(tx), p.y * sin(tx) + p.z * cos(tx));
        p.xy = vec2(p.x * cos(0.42) - p.y * sin(0.42), p.x * sin(0.42) + p.y * cos(0.42));
        float twinkle = 0.5 + 0.5 * sin(t * 7.5 + phase * 3.0);
        float spark = twinkle * twinkle * (0.35 + treble * 1.45);
        col = mix(ownPalette(0.87 + 0.25 * (r - 0.55) + 0.12 * sin(th) + shift), accent_shade(tone.rgb, 0.45 + 0.35 * twinkle), accent);
        col *= 0.40 + spark * 0.95 + punch * 0.28;
        alpha = (0.14 + 0.38 * spark) * clamp(1.25 - (r - 0.55) * 0.95, 0.12, 1.0);
        psize = (0.0024 + 0.0032 * size) * (0.75 + 0.65 * spark);
    }
    float seen = smoothstep(0.0, 1.0, u_transition);
    float proj = 2.15 / clamp(2.75 - p.z, 0.55, 6.0) * (0.85 + 0.15 * seen);
    vec2 fit = u_resolution.x > u_resolution.y ? vec2(u_resolution.y / u_resolution.x, 1.0) : vec2(1.0, u_resolution.x / u_resolution.y);
    float sz = psize * proj;
    gl_Position = vec4(p.xy * proj * fit + a_quad_pos * sz * vec2(u_resolution.y / max(u_resolution.x, 1.0), 1.0), 0.0, 1.0);
    v_uv = a_quad_pos;
    v_color = vec4(col, alpha * (0.25 + 0.75 * seen));
    v_glow = 0.7 + 0.8 * limb + punch * 0.4;
}
