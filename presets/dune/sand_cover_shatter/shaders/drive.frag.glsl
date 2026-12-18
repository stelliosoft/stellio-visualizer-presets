#include "shaders/common.glsl"
in vec2 v_uv;
out vec4 frag_color;

// Six texels of drive, kept across frames (drive:prev); the play state and the spectrum, no beat input:
//   0  bass, mid, high (each over its own slow peak, attack 30 ms / release 0.25 s), bass running mean (1.6 s)
//   1  bass peak, mid peak, high peak (auto-gain, 8 s release), breathe (bass level, 0.12 s)
//   2  the play shatter: seconds since play (999: none), strength 0.3..1, epicentre (box uv)
//   3  the pause: seconds since it (999: none), seconds since play when it came, seconds u_is_playing has been 0,
//      playing (0/1, a pause counts once it lasts PAUSE_HOLD)
//   4  play epoch, pause epoch (counters the grains compare), swirl phase (mids integrated), playing eased (0..1)
//   5  the last kick: seconds since it (999: none), its strength; punch (the bass over its mean, 0.15 s release);
//      opened while playing: seconds since the sand cover began to form (it waits FORM_WAIT for the engine's first
//      frames, which draw only some of the grains)
const float PAUSE_HOLD = 0.2;   // a track change's moment of not playing is no pause

float band(float lo, float hi, float ahead) {
    float s = 0.0;
    for (int i = 0; i < 6; i++) s += stvis_fft(mix(lo, hi, (float(i) + 0.5) / 6.0), ahead);
    return s / 6.0;
}

void main() {
    int x = int(gl_FragCoord.x);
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
        p5 = vec4(999.0, 0.0, 0.0, -FORM_WAIT);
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
    float mean = mix(p0.w, norm.x, 1.0 - exp(-dt / 1.6));
    float breathe = mix(p1.w, norm.x, 1.0 - exp(-dt / 0.12));

    vec4 big = p2;
    vec4 gat = p3;
    vec4 c4 = p4;
    vec4 kick = p5;
    big.x = min(big.x + dt, 999.0);
    gat.x = min(gat.x + dt, 999.0);
    kick.x = min(kick.x + dt, 999.0);
    kick.w = min(kick.w + dt, 999.0);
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

    // A kick: the bass jumps past its 1.6 s mean; it sends a ripple out through the sand cover
    float jump = norm.x - mean;
    if (on > 0.5 && kick.x > 0.22 && jump > 0.12 && norm.x > 0.5) { kick.x = 0.0; kick.y = clamp(0.4 + jump * 2.5, 0.4, 1.0); }
    float pt = clamp(jump * 3.0, 0.0, 1.0);
    kick.z = mix(kick.z, pt, pt > kick.z ? 1.0 - exp(-dt / 0.02) : 1.0 - exp(-dt / 0.15));

    // swirl: the mids wind the vortex on
    c4.z = c4.z + dt * (0.25 + 2.2 * sm.y * sm.y) * on;
    if (c4.z > 1000.0) c4.z -= 1000.0;
    c4.w = mix(c4.w, gat.w, 1.0 - exp(-dt / 0.25));

    vec4 o = x == 0 ? vec4(sm, mean)
           : x == 1 ? vec4(peak, breathe)
           : x == 2 ? big
           : x == 3 ? gat
           : x == 4 ? c4
           : kick;
    frag_color = o;
}
