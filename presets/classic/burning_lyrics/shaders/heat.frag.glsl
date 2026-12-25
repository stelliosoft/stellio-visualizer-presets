// What burns. r heat, g ash and smoke, ba whose colour the flame has (`fire`), all carried by the air
#include "shaders/common.glsl"
#include "shaders/flow.glsl"
#include "shaders/reveal.glsl"
in vec2 v_uv;
in vec2 v_cq;
flat in vec4 v_push;
flat in vec4 v_song;
flat in vec4 v_peak;
flat in float v_way;
flat in vec4 v_from;
out vec4 frag_color;

// The corner radius of the cover's shape, a share of its side: how far from its corner the diagonal is clear
float cover_corner() {
    float lo = 0.0, hi = 0.15;
    for (int i = 0; i < 6; i++) { float at = 0.5 * (lo + hi); if (stvis_sample_image(u_cover_tex, vec2(at)).a < 0.5) lo = at; else hi = at; }
    return lo > 0.0 ? min(lo / 0.2929, 0.5) : 0.0;
}

void main() {
    float dt = clamp(u_dt, 0.001, 0.05), t = mod(u_time, 1000.0);
    float bass = v_push.x, mid = v_push.y, high = v_push.z, big = v_push.w, play = v_song.w;
    vec2 cov = v_song.xy;
    vec2 px = 1.0 / u_resolution, uv = v_uv, q = uv * vec2(aspect(), 1.0);
    vec2 v = stvis_sample_target(u_pass_1, uv).yz;
    v = stvis_sample_target(u_pass_1, uv - 0.5 * to_uv(v) * dt).yz;
    vec4 p = u_frame < 2.0 ? vec4(0.0) : stvis_sample_target(u_pass_0, uv - to_uv(v) * dt);
    float way = v_way, gas = way > 0.5 && way < 1.5 ? 1.0 : 0.0, falls = way > 1.5 && way < 2.5 ? 1.0 : 0.0;
    vec2 up = falls > 0.5 ? vec2(0.03, -0.55) : way > 2.5 && way < 3.5 ? vec2(u_track_seed > 0.5 ? 0.7 : -0.7, 0.2) : vec2(0.03, 0.55);
    vec3 n = stvis_sample_image(u_asset_0, q * mix(2.2, 1.5, gas) - up * t).rgb;
    vec3 m = stvis_sample_image(u_asset_0, q * 5.0 - up * 1.4 * t).rgb;

    // it cools unevenly: that is what cuts the flames into tongues
    float T = max(p.r * exp(-dt * 2.0) - dt * (0.9 + mix(3.2, 2.9, gas) * n.r * n.r) * (way > 2.5 ? 0.80 : 1.0) * mix(2.2, 1.0, play) / stvis_param(1), 0.0);
    float ash = p.g * exp(-dt * 1.1); vec2 k = p.ba;

    vec2 cq = v_cq;
    float in_c = inside(cq) * stvis_sample_image(u_cover_tex, clamp(cq, 0.0, 1.0)).a, open = -1.0;
    vec3 rg = vec3(0.0);
    if (in_c > 0.0 && (cov.x > 0.0 || cov.y < 0.999)) { rg = rag(cq); open = off_paper(cq, rg, cov.x, v_from.xy); }
    float sheet = 1.0 - in_c * smoothstep(0.0, 0.02, open) * step(0.001, cov.x);

    vec4 ink = stvis_sample_target(u_pass_2, uv);
    float letter = smoothstep(0.3, 0.7, ink.r), fuel = 0.0;
    if (ink.g > 65.0) fuel = 0.0;
    else if (ink.g > 40.0) {
        // the title is a burner: each letter's flame is as high as its part of the spectrum, low sounds left
        vec4 b = word_box();
        float x = clamp((uv.x - b.x) / b.z, 0.0, 1.0), lv = 0.0;
        for (int i = 0; i < 3; i++) lv += stvis_fft(mix(0.10, 0.86, x) + (float(i) - 1.0) * 0.02, 0.04) / 3.0;
        // over the peak of its part, or only the low letters would ever burn
        float at = clamp((mix(0.10, 0.86, x) - 0.18) / 0.225, 0.0, 2.999);
        float peak = mix(v_peak[int(at)], v_peak[int(at) + 1], fract(at));
        fuel = letter * ink.b * (0.10 + (0.55 + 0.6 * big) * pow(clamp(lv / (peak * 1.25 + 0.02), 0.0, 1.2), 2.2) * (0.6 + 0.8 * m.r));
    } else if (ink.g > 0.0) {
        float a = ink.g;
        fuel = letter * (1.15 * exp(-a / 0.40) + (0.12 + 0.75 * mid * n.g) * exp(-a / 2.2)) * (0.55 + 0.8 * m.r) * (0.65 + 0.6 * big);
        fuel += letter * exp(-a / 4.0) * smoothstep(0.62, 0.9, m.b) * 1.3 * high * high;         // the hats crackle in the embers
        ash = max(ash, letter * step(0.75, abs(ink.a)) * 0.9);
        fuel += letter * u_beat_impulse * u_beat_impulse * (1.05 * exp(-a / 1.8) + 0.20) * (0.4 + 1.0 * m.r) * (0.6 + 0.6 * big); // every burnt word flares on the beat
    }
    if (ink.g < 0.0 && ink.r > 0.3) fuel = letter * smoothstep(-1.0, -0.1, ink.g) * 0.30 * (0.4 + m.r);  // the word being sung only smoulders
    fuel *= max(sheet, step(0.5, u_is_playing)) * play * stvis_param(1);

    // a low fire under the screen that jumps with the bass: hung from its top where the fire falls, blown in from the side
    // by a wind, a burning frame round the cover in a whirl
    float bd = falls > 0.5 ? 1.0 - uv.y : uv.y;
    if (way > 3.5) { vec4 b = cover_box(); vec2 e = abs(uv - b.xy - 0.5 * b.zw) - 0.5 * b.zw; e.x *= aspect(); float r = cover_corner() * b.w, d = max(e.x, e.y); if (r > 0.0) d = min(d + r, 0.0) + length(max(e + r, 0.0)) - r; bd = abs(d - 0.012) + 0.008; }
    else if (way > 2.5) bd = (u_track_seed > 0.5 ? uv.x : 1.0 - uv.x) * aspect() + 0.03 * smoothstep(0.30, 0.55, uv.y);
    float bed = smoothstep(0.02 + 0.02 * bass, 0.0, bd) * smoothstep(0.35, 0.75, n.r * 0.6 + m.g * 0.4 + 0.18 * bass) * (0.12 + 0.55 * bass) * (0.35 + 1.0 * big) * (way > 2.5 ? 0.62 : 1.0);
    fuel = max(fuel, bed * play * stvis_param(1));

    // fronts: the cover being freed or charred, and a new one eating the old
    float going = cov.x > 0.001 && cov.x < 0.999 ? 1.0 : 0.0;
    fuel = max(fuel, going * in_c * smoothstep(0.035, 0.0, abs(open + 0.005)) * (0.5 + 0.8 * m.r) * 1.1);
    if (cov.y < 0.999) fuel = max(fuel, in_c * (1.0 - sheet) * smoothstep(0.035, 0.0, abs(new_cover(cq, rg, cov.y, v_from.zw))) * (0.5 + 0.8 * m.r) * 1.1);

    float lit = smoothstep(0.02, 0.25, fuel - T * 0.6);
    vec2 now = burns(v_song.z);
    k = mix(k, now, clamp(lit + step(T, 0.01), 0.0, 1.0));
    if (v_song.z < 0.5) k *= exp(-dt / 0.07); // what is left of a coloured fire does not linger in a real one: its colour would be the new cover's
    T = max(T, fuel);
    frag_color = vec4(min(T, 1.22), ash, k);
}
