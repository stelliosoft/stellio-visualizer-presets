// r powder in the air, carried by it: off the words the wind takes, off the drift, at the rims of a melting or a new cover.
// g frost: 1 on a sung letter, less the further it has grown out of it over the pane
#include "shaders/common.glsl"
#include "shaders/flow.glsl"
#include "shaders/thaw.glsl"
#include "shaders/drift.glsl"
in vec2 v_uv;
in vec2 v_cq;
flat in vec4 v_push;
flat in vec4 v_song;
flat in vec4 v_peak;
flat in float v_clock;
flat in vec4 v_from;
out vec4 frag_color;

float frost(vec2 uv) { return stvis_sample_target(u_pass_0, uv).g; }

void main() {
    float dt = clamp(u_dt, 0.001, 0.05), t = v_clock;
    float bass = v_push.x, mid = v_push.y, high = v_push.z, big = v_push.w, play = v_song.z;
    vec2 px = 1.0 / u_resolution, uv = v_uv, q = uv * vec2(aspect(), 1.0);
    vec2 v = stvis_sample_target(u_pass_1, uv).yz;
    bool first = u_frame < 2.0;
    vec3 n = stvis_sample_image(u_asset_0, q * 1.9 - v * 0.1 - vec2(side() * 0.3, 0.0) * t).rgb, m = stvis_sample_image(u_asset_0, q * 5.0 - vec2(side() * 0.5, 0.06) * t).rgb;
    // frayed on the way, or it gathers in sharp folds
    float p = first ? 0.0 : stvis_sample_target(u_pass_0, uv - to_uv(v + (m.rg - 0.5) * (0.10 + 0.5 * length(v))) * dt).r;
    p = max(p * exp(-dt * mix(2.4, 1.15, play)) - dt * 0.08 * n.r, 0.0);

    vec4 ink = stvis_sample_target(u_pass_2, uv);
    float letter = smoothstep(0.25, 0.6, ink.r), snow = 0.0, cold = 0.0, b2 = u_beat_impulse * u_beat_impulse, flag = abs(ink.a);
    if (ink.g > 40.0) {
        if (ink.g < 65.0) {
            // the title: over each letter the powder stands and the frost grows as high as its part of the spectrum, low sounds left
            vec4 b = word_box();
            float x = mix(0.10, 0.86, clamp((uv.x - b.x) / b.z, 0.0, 1.0)), lv = 0.0;
            for (int i = 0; i < 3; i++) lv += stvis_fft(x + (float(i) - 1.0) * 0.02, 0.04) / 3.0;
            float at = clamp((x - 0.18) / 0.225, 0.0, 2.999), peak = mix(v_peak[int(at)], v_peak[int(at) + 1], fract(at));
            lv = pow(clamp(lv / (peak * 1.25 + 0.02), 0.0, 1.2), 1.8);
            snow = letter * ink.b * lv * (0.25 + 0.4 * big) * m.r;
            cold = letter * ink.b * (0.42 + 0.58 * min(lv, 1.0));
        }
    } else {
        cold = letter * clamp((ink.g + 1.0) / 0.9, 0.0, 1.0) * (1.0 - step(0.9, flag));
        snow = letter * step(0.9, flag) * (0.55 + 0.7 * m.r);                               // the wind takes it
        snow = max(snow, letter * step(0.05, abs(flag - 0.5)) * step(0.05, flag) * step(flag, 0.7) * 0.22 * m.g);  // it gathers
        snow = max(snow, letter * step(0.0, ink.g) * (0.55 * b2 * (0.4 + big) * m.r + 0.10 * mid * m.b)); // a beat shakes powder off the sung ones
    }

    snow *= play;
    // spindrift off the crest of the drift, thrown up by the bass
    float edge = uv.y - crest(q.x, 0.0), lift = 0.010 + 0.055 * bass;
    snow = max(snow, smoothstep(-0.02, 0.0, edge) * (1.0 - smoothstep(0.0, lift, edge)) * smoothstep(0.40, 0.75, n.g * 0.65 + m.g * 0.35 + 0.16 * bass) * (0.10 + 0.75 * bass) * (0.4 + 0.8 * big) * play);

    vec2 cov = v_song.xy, cq = v_cq;
    if (u_has_cover > 0.5 && inside(cq) > 0.0 && (cov.x > 0.001 && cov.x < 0.999 || cov.y < 0.999)) {
        float in_c = stvis_sample_image(u_cover_tex, cq).a;
        vec3 rg = stvis_sample_image(u_asset_0, cq * 0.9 + u_track_seed * 7.0).rgb;
        if (cov.x > 0.001 && cov.x < 0.999) snow = max(snow, in_c * (1.0 - smoothstep(0.0, 0.05, abs(thaw(cq, rg.r, cov.x, v_from.xy)))) * 0.45 * (0.3 + m.r));
        // the storm the new cover comes out of
        if (cov.y < 0.999) snow = max(snow, in_c * (1.0 - smoothstep(0.0, 0.14, abs(new_cover(cq, rg.g, cov.y, v_from.zw)))) * (0.15 + 0.75 * m.r));
    }
    p = min(p + (max(snow - p, 0.0)) * (1.0 - exp(-dt * 14.0)), 1.3);

    // the frost takes the place next to it a little weaker each time: it dies out about 0.03 of the screen away, unevenly
    float far = px.y / 0.030 * (0.45 + 1.1 * m.b), c = first ? 0.0 : frost(uv);
    float near = first ? 0.0 : max(max(frost(uv + vec2(px.x, 0.0)), frost(uv - vec2(px.x, 0.0))), max(frost(uv + vec2(0.0, px.y)), frost(uv - vec2(0.0, px.y)))) - far;
    c += clamp(max(cold, near * step(0.12, near)) - c, -dt / 0.40, dt / 0.16);
    frag_color = vec4(p, max(c, 0.0), 0.0, 1.0);
}
