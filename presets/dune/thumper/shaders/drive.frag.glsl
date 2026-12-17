// Strike timing and smoothed levels, from the spectrum alone (no beat grid).
// A strike fires when the sub-bass in the look-ahead rows rises past an adaptive threshold; the hammer starts its fall
// then and lands when that rise is heard. A 0.8 s refractory keeps it to a calm "pum ... pum" about once a second.
in vec2 v_uv;
out vec4 frag_color;
#include "shaders/common.glsl"


const float AHEAD = 0.145;   // s: the look-ahead row we detect in (the hosts send 0.15 s)
const float ONSET_FRAC = 0.25;  // share of the rise that marks the onset row
const float IMPACT_LAG = -0.02;  // s: impact after that row
const float REFRACT = 0.8;   // s between impacts at least; 90% of the recent gap (to 0.98 s) once it settles

float band(float x0, float x1, float off) {
    float e = 0.0;
    for (int i = 0; i < 6; i++) e += stvis_fft(mix(x0, x1, (float(i) + 0.5) / 6.0), off);
    return e / 6.0;
}
// log bins over 20 Hz .. 20 kHz: x = log(f / 20) / log(1000)
float subbass(float off) { return band(0.06, 0.23, off); } // ~30 .. 100 Hz
float punch(float off) { return band(0.25, 0.37, off); }   // ~110 .. 250 Hz: a kick's body; a bass line note has little
// the low end a listener hears as the hit: a kick's body often leads its sub (an 808's sub swells ~80 ms later)
float lowb(float off) { return subbass(off) + 0.7 * punch(off); }

void main() {
    int ix = int(gl_FragCoord.x);
    vec4 s0 = stvis_fetch(u_pass_0, ivec2(0, 0));
    vec4 s1 = stvis_fetch(u_pass_0, ivec2(1, 0));
    vec4 s2 = stvis_fetch(u_pass_0, ivec2(2, 0));
    vec4 s3 = stvis_fetch(u_pass_0, ivec2(3, 0));
    vec4 s4 = stvis_fetch(u_pass_0, ivec2(4, 0));
    vec4 s5;
    float t = u_time;
    float dt = clamp(u_dt, 0.001, 0.05);

    if (u_frame < 1.5 || s1.y <= 0.0) {
        s0 = vec4(-1.0, t - 0.5, t - 9.0, 0.0);
        s1 = vec4(0.0, 1.0, 0.02, 0.1);
        s2 = vec4(0.0, t - 9.0, 0.0, 0.0);
        s3 = vec4(0.0, 0.6, 0.0, 0.0);
        s4 = vec4(0.5, 0.5, 0.25, 0.0);
    }

    // AGC levels, smoothed so nothing twitches
    float kb = 1.0 - exp(-dt / 0.35);
    float kh = 1.0 - exp(-dt / 0.25);
    s2.z = mix(s2.z, clamp(u_bass, 0.0, 1.2), kb);
    s2.w = mix(s2.w, clamp(max(u_treble, u_high_mid * 0.8), 0.0, 1.2), kh);
    s3.x = mix(s3.x, clamp(u_low_mid, 0.0, 1.2), kh);
    // each level against its own slow mean (5 s): what the eye follows is the swell, not the AGC's resting level
    vec3 lv = vec3(s2.z, s3.x, s2.w);
    s4.xyz = mix(s4.xyz, lv, 1.0 - exp(-dt / 5.0));
    vec3 rel = clamp(0.5 + 1.6 * (lv - s4.xyz) / max(s4.xyz, vec3(0.08)), 0.0, 1.0);
    vec3 ab = smoothstep(vec3(0.1), vec3(0.6), lv);
    s5 = vec4(clamp(0.7 * rel + 0.3 * ab, 0.0, 1.0), 0.0);    // (bass, mids, highs): 0 quiet .. 1 surging

    // the impact scheduled earlier lands now
    if (s0.x > 0.0 && t >= s0.x) {
        s2.y = s0.z; s2.x = s1.x;   // before-previous <- previous
        s0.z = s0.y; s1.x = s0.w;   // previous <- last
        float gap = s0.x - s0.y;
        if (gap < 2.0) s1.y = mix(s1.y, gap, 0.3);
        s0.y = s0.x;
        s0.x = -1.0;
    }

    // low-end rise in the look-ahead: now's row at AHEAD against 50 ms before it
    float e = lowb(AHEAD);
    float rise = max(e - max(lowb(AHEAD - 0.035), lowb(AHEAD - 0.06)), 0.0);
    s1.w = max(e, s1.w * exp(-dt / 6.0));                    // slow peak of the sub-bass
    s3.z = max(rise, s3.z * exp(-dt / 2.5));                 // recent strongest rise: kicks, not the bass line
    float prise = max(punch(AHEAD) - max(punch(AHEAD - 0.035), punch(AHEAD - 0.06)), 0.0);
    s3.w = max(prise, s3.w * exp(-dt / 2.5));                // recent strongest punch rise
    float thr = max(max(1.8 * s1.z, 0.28 * s3.z), 0.06 * s1.w + 0.004);
    // a long wait lowers the bar: a softer bass rise may strike after ~1.6 s, so the rhythm keeps no 3 s holes
    float wait = smoothstep(1.5, 2.2, t + AHEAD - s0.y);
    thr *= mix(1.0, 0.55, wait);
    bool playing = u_is_playing > 0.5;
    bool loud = e > mix(0.42, 0.25, wait) * s1.w && s1.w > 0.02;
    bool sharp = rise > mix(0.12, 0.06, wait) * e;             // a hit, not a swell (ambient pads never strike)
    bool kick = prise > mix(0.3, 0.08, wait) * s3.w;           // the body rises with it: a kick, not a bass line note
    // land on the onset itself: scan the look-ahead rows (120/s) for the first that left the floor before the rise
    float e_pre = min(lowb(AHEAD - 0.075), lowb(AHEAD - 0.067));
    float on_off = AHEAD;
    for (int k = 0; k <= 9; k++) {
        float off = AHEAD - 0.075 + float(k) / 120.0;
        if (lowb(off) > e_pre + ONSET_FRAC * (e - e_pre)) { on_off = off; break; }
    }
    float impact = t + on_off + IMPACT_LAG;
    if (playing && s0.x < 0.0 && loud && sharp && rise > thr && impact - s0.y >= clamp(0.9 * s1.y, REFRACT, 0.98)) {
        s0.x = impact;
        float k = clamp(rise / max(thr, 1e-4), 1.0, 3.0);
        s0.w = clamp(0.55 + 0.18 * k + 0.25 * s2.z, 0.6, 1.25);
    }
    // the adaptive mean rise follows every rise (strikes or not), so a busy bass line raises its own bar
    if (rise > 0.0) s1.z = mix(s1.z, rise, 1.0 - exp(-dt / 1.6));
    else s1.z *= exp(-dt / 8.0);

    // the hammer's travel follows the bass level, eased (a loud passage lifts it higher)
    s3.y = mix(s3.y, 0.55 + 0.45 * s5.x, 1.0 - exp(-dt / 0.6));

    vec4 o = s0;
    if (ix == 1) o = s1;
    else if (ix == 2) o = s2;
    else if (ix == 3) o = s3;
    else if (ix == 4) o = s4;
    else if (ix >= 5) o = s5;
    frag_color = o;
}
