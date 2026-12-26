// The snow at the foot of the screen, in 32 upright strips: the lowest tier draws a fifth of the instances, so no more than those, then the crystals: each has its root on the edge of a letter
// that has been sung and grows straight out of it
layout(location=0) in vec2 a_quad_pos;
#include "shaders/common.glsl"
#include "shaders/drift.glsl"
out vec2 v_uv;
out vec2 v_at;            // the drift: how high the far crest is, the near one. A crystal: its place in the picture
out vec2 v_lie;           // the drift: how each lies to the light
flat out mediump vec4 v_c; // w: how far a crystal has grown, -1 the drift

void main() {
    int id = gl_InstanceIndex;
    vec2 k = a_quad_pos * 0.5 + 0.5;
    float A = aspect(), over = words_over(stvis_fetch(u_vpass_1, ivec2(6, 0)).x), beat = u_beat_impulse * u_beat_impulse;
    v_lie = vec2(0.0);
    if (id < 32) {
        float x = (float(id) + k.x) / 32.0, q = x * A, e = 0.03;
        v_at = vec2(crest(q, 1.0), crest(q, 0.0));
        v_lie = vec2(crest(q + e, 1.0) - crest(q - e, 1.0), crest(q + e, 0.0) - crest(q - e, 0.0)) / (2.0 * e);
        v_uv = vec2(x, k.y * (max(v_at.x, v_at.y) + 0.03));
        v_c = vec4(stvis_sample_target(u_vpass_2, vec2(x, 0.24)).rgb * 0.8 + vec3(0.20, 0.26, 0.32) * beat, -1.0);
        gl_Position = vec4(v_uv * 2.0 - 1.0, 0.0, 1.0);
        return;
    }
    gl_Position = vec4(2.0, 2.0, 0.0, 1.0);
    v_uv = v_at = vec2(0.0); v_c = vec4(0.0);
    vec4 b = word_box();
    float U = b.z * A, key = fract(stvis_fetch(u_vpass_1, ivec2(9, 0)).y * 0.377) * 61.0 + float(id) * 1.618;
    vec4 ink = vec4(0.0);
    vec2 p = vec2(0.0);
    for (int i = 0; i < 14 && ink.r < 0.55; i++) {
        p = b.xy + b.zw * vec2(hash(key + float(i) * 7.13), hash(key * 1.7 + float(i) * 3.91));
        ink = stvis_sample_target(u_vpass_0, p);
    }
    if (over < 0.01 || ink.r < 0.55 || abs(ink.a) > 0.04 || ink.g < 0.0 || ink.g > 65.0) return;
    vec2 e = vec2(0.011 * U);
    e.x /= A;
    vec2 out_ = vec2(stvis_sample_target(u_vpass_0, p - vec2(e.x, 0.0)).r - stvis_sample_target(u_vpass_0, p + vec2(e.x, 0.0)).r,
                     stvis_sample_target(u_vpass_0, p - vec2(0.0, e.y)).r - stvis_sample_target(u_vpass_0, p + vec2(0.0, e.y)).r);
    if (length(out_) < 0.45) return;
    float r1 = hash(key + 51.0), r2 = hash(key + 77.0), turn = atan(out_.y, out_.x) + (r1 - 0.5) * 1.1, size = U * mix(0.09, 0.17, r2 * r2) * (1.0 + 0.25 * beat);
    vec2 up = vec2(cos(turn), sin(turn)), q = up * (k.y * 1.02 - 0.02) * size + vec2(up.y, -up.x) * a_quad_pos.x * 0.34 * size;
    v_uv = p + q / vec2(A, 1.0);
    v_at = (vec2(floor(hash(key + 9.0) * 2.0), floor(hash(key + 23.0) * 2.0)) + vec2(0.5 + 0.34 * a_quad_pos.x, 1.0 - k.y)) * 0.5;
    v_at.y = 1.0 - v_at.y;
    float kind = stvis_fetch(u_vpass_1, ivec2(7, 0)).x;
    v_c = vec4(ice(stvis_fetch(u_vpass_1, ivec2(4, 0)).rgb, kind) * over * mix(0.35, 1.15, hash(key + 5.0)) * (0.85 + 0.5 * exp(-ink.g / 1.5) + 1.8 * beat), 1.1 * (1.0 - exp(-ink.g * 2.6)));
    gl_Position = vec4(v_uv * 2.0 - 1.0, 0.0, 1.0);
}
