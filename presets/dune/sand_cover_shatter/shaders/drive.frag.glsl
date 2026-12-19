#include "shaders/common.glsl"
in vec2 v_uv;
out vec4 frag_color;

// The drive, kept across frames (drive:prev): the play state and the spectrum, no beat input. Row 0:
//   0  bass, mid, high (each over its own slow peak, attack 30 ms / release 0.25 s), roll: the bass integrated
//   1  bass peak, mid peak, high peak (auto-gain, 8 s release)
//   2  the play shatter: seconds since play (999: none), strength 0.3..1, epicentre (box uv)
//   3  the pause: seconds since it (999: none), seconds since play when it came, seconds u_is_playing has been 0,
//      playing (0/1, a pause counts once it lasts PAUSE_HOLD)
//   4  play epoch, pause epoch (counters the grains compare), swirl phase (mids integrated), playing eased (0..1)
//   5  the loudest band's peak (12 s release); .w opened while playing: seconds since the sand cover began to form
//      (it waits FORM_WAIT for the engine's first frames, which draw only some of the grains)
// Row 1, one texel a band: level 0..1 (attack 40 ms / release 0.5 s for the lows to 0.25 s for the highs), its own peak, phase
// (the level integrated), the level held (3 s mean)
const float PAUSE_HOLD = 0.2;   // a track change's moment of not playing is no pause

float band(float lo, float hi, float ahead) {
    float s = 0.0;
    for (int i = 0; i < 6; i++) s += stvis_fft(mix(lo, hi, (float(i) + 0.5) / 6.0), ahead);
    return s / 6.0;
}

float bandRaw(int i) {
    float w = 0.84 / float(BANDS), f = 0.07 + w * float(i), s = 0.0;
    for (int k = 0; k < 3; k++) s += stvis_fft(f + w * (float(k) + 0.5) / 3.0, 0.03);
    return s / 3.0 * (0.7 + 1.3 * float(i) / float(BANDS));   // the highs carry less: lifted
}

vec4 bandTexel(int i) {
    if (i >= BANDS) return vec4(0.0);
    vec4 p = stvis_fetch(u_pass_0, ivec2(i, 1));
    if (u_frame < 1.0 || !(p.x >= 0.0 && p.x < 2.0 && p.y < 100.0 && p.z < 1e5)) p = vec4(0.0);
    float dt = clamp(u_dt, 0.001, 0.05);
    float raw = bandRaw(i);
    float own = max(raw, p.y * exp(-dt / 8.0));
    float loud = max(stvis_fetch(u_pass_0, ivec2(5, 0)).x, raw);
    // gain from the band's own peak and the loudest band's, so a quiet band lifts and a quiet passage stays calm
    float n = raw / max(pow(max(own, 0.03), 0.72) * pow(max(loud, 0.15), 0.28), 0.02);
    n = clamp((n - 0.25) / 0.75, 0.0, 1.0) * clamp(u_is_playing, 0.0, 1.0);
    n *= sqrt(n);
    // a band that only holds its level sinks to two thirds of it: what changes shows more than what stays
    float held = mix(p.w, n, 1.0 - exp(-dt / 3.0));
    n = clamp(1.15 * n - 0.45 * held, 0.0, 1.0);
    float fall = mix(0.50, 0.25, float(i) / float(BANDS));
    float lvl = mix(p.x, n, 1.0 - exp(-dt / (n > p.x ? 0.04 : fall)));
    return vec4(lvl, own, mod(p.z + dt * (0.2 + 4.5 * lvl), 628.31853), held);
}

void main() {
    int x = int(gl_FragCoord.x);
    if (gl_FragCoord.y > 1.0) { frag_color = bandTexel(x); return; }
    vec4 p0 = stvis_fetch(u_pass_0, ivec2(0, 0));
    vec4 p1 = stvis_fetch(u_pass_0, ivec2(1, 0));
    vec4 p2 = stvis_fetch(u_pass_0, ivec2(2, 0));
    vec4 p3 = stvis_fetch(u_pass_0, ivec2(3, 0));
    vec4 p4 = stvis_fetch(u_pass_0, ivec2(4, 0));
    vec4 p5 = stvis_fetch(u_pass_0, ivec2(5, 0));
    bool bad = !(abs(p0.x) + abs(p0.y) + abs(p0.z) + abs(p0.w) + abs(p1.x) + abs(p1.w) < 1e6)
            || !(abs(p2.x) + abs(p3.x) + abs(p3.y) + abs(p3.z) + abs(p4.x) + abs(p4.y) + abs(p4.z) + abs(p5.x) < 1e7);
    float on = clamp(u_is_playing, 0.0, 1.0);
    if (u_frame < 1.0 || bad) {
        // opened while playing: the sand cover forms from the whole cover, no shatter
        float pl = on > 0.5 ? 1.0 : 0.0;
        p0 = vec4(0.0); p1 = vec4(0.15, 0.12, 0.08, 0.0);
        p2 = vec4(999.0, 0.85, 0.5, 0.5);
        p3 = vec4(999.0, 999.0, 0.0, pl);
        p4 = vec4(0.0, 0.0, 0.0, pl);
        p5 = vec4(0.0, 0.0, 0.0, -FORM_WAIT);
    }
    float dt = clamp(u_dt, 0.001, 0.05);
    float ahead = 0.03;

    float bl = band(0.008, 0.07, ahead);
    float ml = band(0.10, 0.38, ahead);
    float hl = band(0.48, 0.85, ahead) * 2.5;
    vec3 lvl = vec3(bl, ml, hl);
    vec3 peak = max(lvl, max(p1.xyz * exp(-dt / 8.0), vec3(0.10, 0.08, 0.05)));
    vec3 norm = clamp(lvl / peak, 0.0, 1.0) * on;
    vec3 prev = p0.xyz;
    vec3 k = mix(vec3(1.0 - exp(-dt / 0.25)), vec3(1.0 - exp(-dt / 0.03)), step(prev, norm));
    vec3 sm = mix(prev, norm, k);

    vec4 big = p2;
    vec4 gat = p3;
    vec4 c4 = p4;
    vec4 form = vec4(p5.x * exp(-dt / 12.0), 0.0, 0.0, p5.w);
    for (int i = 0; i < BANDS; i += 2) form.x = max(form.x, bandRaw(i));
    big.x = min(big.x + dt, 999.0);
    gat.x = min(gat.x + dt, 999.0);
    form.w = min(form.w + dt, 999.0);
    gat.z = on > 0.5 ? 0.0 : min(gat.z + dt, 999.0);

    // Play shatters the cover, once; a pause gathers the sand home. Nothing else breaks it.
    if (gat.w < 0.5 && on > 0.5) {
        float force = clamp(stvis_param(0), 0.3, 1.6);
        float hsh = fract(sin(u_time * 12.9898 + c4.x) * 43758.5453);
        float hsh2 = fract(sin(u_time * 78.233 + c4.x) * 12543.123);
        big = vec4(0.0, clamp(0.85 * force, 0.3, 1.0), 0.35 + 0.3 * hsh, 0.35 + 0.35 * hsh2);
        c4.x += 1.0;
        gat.w = 1.0;
    } else if (gat.w > 0.5 && gat.z >= PAUSE_HOLD) {
        gat.x = 0.0;
        gat.y = big.x;
        c4.y += 1.0;
        gat.w = 0.0;
    }

    // swirl: the mids wind the vortex on
    c4.z = c4.z + dt * (0.35 + 2.6 * sm.y) * on;
    if (c4.z > 1000.0) c4.z -= 1000.0;
    float roll = mod(p0.w + dt * (0.6 + 7.0 * sm.x) * on, 628.31853);
    c4.w = mix(c4.w, gat.w, 1.0 - exp(-dt / 0.25));

    vec4 o = x == 0 ? vec4(sm, roll)
           : x == 1 ? vec4(peak, 0.0)
           : x == 2 ? big
           : x == 3 ? gat
           : x == 4 ? c4
           : x == 5 ? form
           : vec4(0.0);
    frag_color = o;
}
