in vec2 v_uv;
out vec4 frag_color;

#include "shaders/common.glsl"

#define EB_INK 0.30196078   // ExoBlur's spectrum colour 0x4D000000: black at 77/255

vec3 eb_srgb(vec3 lin) { return pow(clamp(lin, 0.0, 1.0), vec3(1.0 / 2.2)); }
// a quarter lighter, the hue kept: never past the top channel's 1
vec3 eb_bright(vec3 c) { return c * min(1.25, 1.0 / max(max(c.r, max(c.g, c.b)), 1e-3)); }

// The opaque surface's ground (u_overlay 0): ExoBlur's pastel blur of the cover's colours, drifting slowly
vec3 eb_ground(vec2 uv) {
    float aspect = u_resolution.x / max(u_resolution.y, 1.0);
    vec2 p = vec2(uv.x * aspect, uv.y);
    float t = u_time * (u_reduce_motion > 0.5 ? 0.02 : 0.06);
    vec3 a = mix(eb_srgb(u_palette_primary.rgb), vec3(1.0), 0.55);
    vec3 b = mix(eb_bright(eb_srgb(u_palette_accent.rgb)), vec3(1.0), 0.62);
    vec3 c = mix(eb_srgb(u_palette_secondary.rgb), vec3(1.0), 0.50);
    vec2 ca = vec2(aspect * (0.25 + 0.18 * sin(t * 1.3)), 0.75 + 0.25 * cos(t * 0.9));
    vec2 cb = vec2(aspect * (0.75 + 0.18 * cos(t * 1.1)), 0.30 + 0.25 * sin(t * 0.7));
    float wa = exp(-dot(p - ca, p - ca) / (0.35 * aspect + 0.4));
    float wb = exp(-dot(p - cb, p - cb) / (0.35 * aspect + 0.4));
    return (a * wa + b * wb + c * 0.35) / (wa + wb + 0.35);
}

float eb_cover_x(float x, float x0, float x1) { return clamp(min(x + 0.5, x1) - max(x - 0.5, x0), 0.0, 1.0); }

void main() {
    EbBars b = eb_bars();
    vec2 px = v_uv * u_resolution;            // pixel centre, y up from the box's bottom
    float cov = 0.0;
    if (b.n > 0 && b.maxh > 0.0) {
        int i = int(floor((px.x - b.inset) / b.pitch));
        for (int k = i - 1; k <= i + 1; k++) {
            if (k < 0 || k >= b.n) continue;
            float h = stvis_fetch(u_pass_0, ivec2(k, 0)).r * b.maxh;
            if (h < 0.5) continue;              // SpectrumBars skips a bar under half a pixel
            float x0 = b.inset + b.pad + float(k) * b.pitch;
            float cx = eb_cover_x(px.x, x0, x0 + b.bw);
            float cy = clamp(min(px.y + 0.5, h) - max(px.y - 0.5, 0.0), 0.0, 1.0);
            cov = max(cov, cx * cy);
        }
    }
    float a = EB_INK * cov;
    if (u_overlay > 0.5) frag_color = vec4(0.0, 0.0, 0.0, a);
    else frag_color = vec4(eb_ground(v_uv) * (1.0 - a), 1.0);
}
