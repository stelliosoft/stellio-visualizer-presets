in vec2 v_uv;
out vec4 frag_color;

#include "shaders/common.glsl"

// Rings from the bottom centre: a point at distance r shows the bass of r / speed seconds ago, so every kick leaves as
// a ring and travels out, fading, gone before the texture's 2 s of history ends

#define EB_SPAN_S 1.8

float eb_bin(float hz) { return clamp(log(hz / 20.0) / log(1000.0), 0.0, 1.0); }

// the kick band's level 0..1 at t seconds (<= 0)
float eb_bass(float t) {
    float v = max(max(stvis_fft(eb_bin(50.0), t), stvis_fft(eb_bin(70.0), t)), stvis_fft(eb_bin(100.0), t));
    float db = 20.0 * log(v * v / 6.0 + 1e-6) / log(10.0);
    return clamp((db + 34.0) / 26.0, 0.0, 1.0);
}

void main() {
    vec2 px = v_uv * u_resolution;
    vec2 c = vec2(0.5 * u_resolution.x, 0.0);
    float reach = length(vec2(0.5 * u_resolution.x, u_resolution.y));
    float r = length(px - c);
    float age = r / reach * EB_SPAN_S;
    if (u_reduce_motion > 0.5) age *= 1.6;
    float now = eb_bass(-age);
    float before = eb_bass(-age - 0.06);
    // a rise, not a level: only the front of a kick draws, as a ring a few pixels wide
    float ring = smoothstep(0.04, 0.18, now - before) * smoothstep(0.2, 0.5, now);
    float fade = 1.0 - smoothstep(0.35, 1.0, age / EB_SPAN_S);
    // gone by the top edge, which cuts the rings on a strip lower than half its width
    fade *= 1.0 - smoothstep(0.4, 0.97, v_uv.y);
    float cov = u_is_playing > 0.5 || age < 0.5 ? ring * fade : 0.0;
    frag_color = eb_out(v_uv, cov);
}
