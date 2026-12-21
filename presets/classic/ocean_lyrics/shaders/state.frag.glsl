// What the sea keeps between frames: how far it has come, the eased music, the swells the bass sent
#include "shaders/common.glsl"
in vec2 v_uv;
out vec4 frag_color;
vec4 strip(vec2 px) { return stvis_sample_target(u_pass_0, px / vec2(512.0, 3.0)); }
vec4 sea_at(vec2 px) { return stvis_sample_target(u_pass_1, px / SEA); }
float ease(float s, float goal, float up, float down) { return s + (goal - s) * u_dt / (u_dt + (goal > s ? up : down)); }
float sent(float age) { // the bass of [age] seconds ago
    float at = mod(u_time * 60.0 - age * 60.0, 512.0) - 0.5, i = floor(at);
    return mix(strip(vec2(mod(i, 512.0) + 0.5, 0.5)).r, strip(vec2(mod(i + 1.0, 512.0) + 0.5, 0.5)).r, at - i);
}
vec4 tick(vec4 t, float go) { // eights of seconds, sixteenths, and the rest: exact in half floats for hours
    t.z += go;
    float n = floor(t.z * 16.0);
    t.z -= n / 16.0; t.y += n;
    if (t.y >= 128.0) { t.y -= 128.0; t.x += 1.0; }
    if (t.x >= 1725.0) t.x = 0.0;
    return t;
}
float swell(float d) { // and as a wave [d] metres away: soft shoulders, no steps
    float age = (135.0 - d) / 22.0, s = 0.0;
    for (int i = -3; i <= 3; i++) s += sent(max(age + float(i) * 0.033, 0.02)) * (1.0 - abs(float(i)) * 0.25);
    return s / 4.0 * smoothstep(135.0, 100.0, d) * smoothstep(3.0, 15.0, d);
}
void main() {
    ivec2 px = ivec2(v_uv * vec2(512.0, 3.0));
    bool fresh = u_frame < 2.0;
    float on = u_is_playing;
    vec4 t = strip(vec2(0.5, 1.5)), c = strip(vec2(1.5, 1.5)), k = strip(vec2(4.5, 1.5)), o = strip(vec2(5.5, 1.5)), a = strip(vec2(6.5, 1.5)), b = strip(vec2(7.5, 1.5)), e = strip(vec2(8.5, 1.5)), w = strip(vec2(9.5, 1.5));
    if (fresh) { t = a = b = c = o = k = e = w = vec4(0.0); }

    float slow = o.y + (u_bass * on - o.y) * (1.0 - exp(-u_dt / 1.5)), hit = clamp((u_bass * on - slow) * 2.2, 0.0, 1.0);
    float now = o.x + (hit - o.x) * (1.0 - exp(-u_dt / (hit > o.x ? 0.07 : 0.22)));
    if (px.y == 0) {
        float behind = mod(mod(u_time * 60.0, 512.0) - float(px.x), 512.0);
        frag_color = fresh ? vec4(0.0) : behind < u_dt * 60.0 + 1.0 ? vec4(now, 0.0, 0.0, 1.0) : strip(vec2(px) + 0.5);
        return;
    }
    if (px.y == 2) { // a swell's height, how far it has broken, the white it left behind
        if (fresh) { frag_color = vec4(0.0); return; }
        float d = float(px.x) / 511.0 * REACH, s = swell(d), left = 0.0;
        for (int i = 1; i < 9; i++) left = max(left, sent((135.0 - d) / 22.0 + float(i) * 0.14) * exp(-float(i) * 0.14 / 0.55));
        float near = smoothstep(85.0, 42.0, d); // and how steep it is
        frag_color = vec4(s, smoothstep(0.30, 0.75, s) * near, max(left, s) * near * smoothstep(3.0, 12.0, d), (swell(d + 0.3) - swell(d - 0.3)) / 0.6);
        return;
    }
    a = vec4(ease(a.x, on, 0.9, 0.9), ease(a.y, u_bass * on, 0.22, 1.1), ease(a.z, u_energy * on, 5.0, 5.0), ease(a.w, u_treble * on, 0.05, 0.35));
    float down = ease(b.y, (1.0 - on) * stvis_param(3), 1.3, 0.9);
    b = vec4(ease(b.x, (u_low_mid + u_high_mid) * 0.5 * on, 0.1, 0.5), down, ease(b.z, down, 1.3, 0.9), b.w);
    float go = u_dt * (0.3 + 0.7 * a.x + 0.25 * a.y);
    // paused with a cover, the camera stops under the water and holds still: its clock slows to nothing (common.glsl load() knows where it stops)
    float still = ease(e.w, (1.0 - on) * step(0.5, u_has_cover) * stvis_param(3), 0.6, 0.6);
    t = tick(t, go); w = tick(w, go * going(still));
    if (px.x == 0) { frag_color = t; return; }
    if (px.x == 9) { frag_color = w; return; }
    float along = w.x * 8.0 + w.y / 16.0 + w.z;
    vec2 cam = vec2(7.0 * sin(0.037 * along), mod(14.4 * w.x, 4140.0) + 1.8 * (w.y / 16.0 + w.z));
    vec3 at = fresh ? vec3(0.0) : sea_at(sea_px(cam, 0) + vec2(0.0, G)).xyz;
    float level = at.x, rides = ease(c.x, level, 0.35, 0.35);
    b.w = ease(b.w, mix(HOLD, rides, going(still)) + 2.4 - 5.0 * mix(settle(b.z), b.z, going(still)) < level ? 1.0 : 0.0, 0.05, 2.5);
    vec3 goal = min(u_palette_accent.rgb / max(lum(u_palette_accent.rgb), 0.02), vec3(4.0));
    switch (px.x) {
    case 1: frag_color = vec4(rides, at); break;
    case 2: frag_color = vec4(stvis_param(0) * (0.62 + 0.5 * a.y + 0.3 * a.z), b.z, a.z, 0.5 + a.w); break;
    case 3: frag_color = vec4(0.75 + 0.5 * b.x, stvis_param(1) * (0.45 + 0.75 * a.w + 0.5 * a.z), b.w, 1.0); break;
    case 4: frag_color = vec4(k.a < 0.5 ? goal : mix(k.rgb, goal, 1.0 - exp(-u_dt / 0.8)), 1.0); break;
    case 5: frag_color = vec4(now, slow, 0.0, 1.0); break;
    case 6: frag_color = a; break;
    case 7: frag_color = b; break;
    case 8: { // the line shown: a timed one, playing, the person wants them; the cover; the voice; the camera stopping
        float lyric = on * u_has_lyrics * step(0.5, u_lyric_timing) * stvis_param(4);
        float voice = clamp((u_low_mid + u_high_mid) * 0.6 * on, 0.0, 1.0);
        frag_color = vec4(ease(e.x, lyric, 0.25, 0.35), ease(e.y, u_has_cover, 0.6, 0.6), ease(e.z, voice, 0.06, 0.5), still);
        break;
    }
    default: frag_color = vec4(0.0);
    }
}
