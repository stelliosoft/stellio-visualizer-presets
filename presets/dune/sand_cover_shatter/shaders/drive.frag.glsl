#include "shaders/common.glsl"
in vec2 v_uv;
out vec4 frag_color;

// Five texels of spectrum drive, kept across frames (drive:prev); no beat input:
//   0  bass, mid, high (each over its own slow peak, attack 30 ms / release 0.25 s), bass running mean (1.6 s)
//   1  bass peak, mid peak, high peak (auto-gain, 8 s release), breathe (bass level, 0.12 s)
//   2  big shatter: seconds since (999: none), strength 0.35..1, epicentre (box uv)
//   3  gust: seconds since (999: none), strength, epicentre on the cover's edge (box uv)
//   4  big epoch, gust epoch (counters the grains compare), swirl phase (mids integrated), seconds since any event
//   5  bass loudness (raw, 0.08 s rise / 0.5 s fall), its 6 s mean, its long peak (60 s release), its valley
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
            || !(abs(p2.x) + abs(p3.x) + abs(p4.x) + abs(p4.y) + abs(p4.z) + abs(p4.w) + abs(p5.x) + abs(p5.y) + abs(p5.z) < 1e7);
    if (u_frame < 1.0 || bad) {
        p0 = vec4(0.0); p1 = vec4(0.15, 0.12, 0.08, 0.0);
        p2 = vec4(999.0, 0.0, 0.5, 0.5); p3 = vec4(999.0, 0.0, 0.5, 0.5);
        p4 = vec4(0.0, 0.0, 0.0, 3.0);
        p5 = vec4(0.0, 0.0, 0.05, 0.0);
    }
    if (u_frame < 1.0 || bad || u_event_times.y < 0.05) {
        // a track starting is no drop: the mean starts at its first loudness
        float b0 = band(0.008, 0.07, 0.03);
        p5 = vec4(b0, b0, max(b0, 0.05), b0);
    }
    float dt = clamp(u_dt, 0.001, 0.05);
    float on = clamp(u_is_playing, 0.0, 1.0);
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

    // The big shatter: the bass loudness leaps far above its 6 s mean (a drop after a breakdown, a loud entry). The
    // bar is high right after the cover is whole again and falls over `calm` s, so a song with no drop still shatters
    float calm = clamp(stvis_param(1), 2.0, 30.0);
    float force = clamp(stvis_param(0), 0.3, 1.6);
    vec4 big = p2;
    vec4 gust = p3;
    vec4 c4 = p4;
    vec4 c5 = p5;
    big.x = min(big.x + dt, 999.0);
    gust.x = min(gust.x + dt, 999.0);
    c4.w = min(c4.w + dt, 999.0);
    float loud = mix(c5.x, bl, 1.0 - exp(-dt / (bl > c5.x ? 0.08 : 0.5)));
    float mean6 = mix(c5.y, loud, 1.0 - exp(-dt / 6.0));
    float lpeak = max(loud, max(c5.z * exp(-dt / 60.0), 0.05));
    // the valley: the lowest loudness lately, creeping up a quarter of the peak a second; a breakdown digs it deep
    float valley = min(loud, c5.w + dt * 0.12 * lpeak);
    // the first 1.5 s of a track are no drop: its intro sets the mean and the valley
    if (u_event_times.y < 1.5) { mean6 = loud; valley = loud; }
    c5 = vec4(loud, mean6, lpeak, valley);
    float drop = max(loud - mean6, 0.8 * (loud - valley)) / lpeak;
    bool bigBusy = big.x < bigEnd(big.y) + 0.3;
    bool gustBusy = gust.x < GUST_END + 0.3;
    float jump = norm.x - mean;
    bool warm = u_time > 1.0;
    float calmFor = c4.x < 0.5 ? u_time : big.x - bigEnd(big.y);
    float bar = mix(0.6, 0.3, clamp((calmFor - 1.5) / (1.5 * calm), 0.0, 1.0));
    // the bass coming back after a breakdown (its valley near silence) always shatters
    bool comeback = loud > 1.9 * c5.w && loud > 0.42 * lpeak;
    if (warm && on > 0.5 && !bigBusy && calmFor > 1.5 && (comeback || (drop > bar && loud > 0.45 * lpeak))) {
        float s = clamp((drop - bar) * 2.0 + 0.55, 0.4, 1.0);
        float hsh = fract(sin(u_time * 12.9898) * 43758.5453);
        float hsh2 = fract(sin(u_time * 78.233) * 12543.123);
        big = vec4(0.0, clamp(s * force, 0.3, 1.0), 0.35 + 0.3 * hsh, 0.35 + 0.35 * hsh2);
        c4.x += 1.0;
        c4.w = 0.0;
    }
    // A gust: a smaller bass rise blows a patch of the cover's edge away for a breath
    else if (warm && on > 0.5 && !bigBusy && !gustBusy && c4.w > 3.0 && jump > 0.14 && norm.x > 0.55 && loud > 0.3 * lpeak) {
        float hsh = fract(sin(u_time * 39.425) * 24634.6345);
        float side = floor(hsh * 4.0);
        float along = fract(hsh * 7.31) * 0.8 + 0.1;
        vec2 e = side < 1.0 ? vec2(along, 0.0) : side < 2.0 ? vec2(1.0, along) : side < 3.0 ? vec2(along, 1.0) : vec2(0.0, along);
        gust = vec4(0.0, clamp(0.4 + jump * 2.0, 0.4, 1.0), e);
        c4.y += 1.0;
        c4.w = 0.0;
    }
    // swirl: the mids wind the vortex on
    c4.z = c4.z + dt * (0.25 + 2.2 * sm.y * sm.y) * on;
    if (c4.z > 1000.0) c4.z -= 1000.0;

    vec4 o = x == 0 ? vec4(sm, mean)
           : x == 1 ? vec4(peak, breathe)
           : x == 2 ? big
           : x == 3 ? gust
           : x == 4 ? c4
           : c5;
    frag_color = o;
}
