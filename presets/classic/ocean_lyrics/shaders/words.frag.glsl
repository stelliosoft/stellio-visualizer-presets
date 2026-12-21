// Sunlit letters with a soft dusk shade around them, so they read on the glow; with each word's times, the sung ones lit in turn
in vec2 v_p;
flat in vec4 v_k;
flat in vec4 v_s;
out vec4 frag_color;
float ink(vec2 t, float lo) { return stvis_sample_image(u_lyrics_tex, t).r * step(lo, t.y) * step(t.y, lo + 0.5); } // one line's half
float lit(int line, vec2 t) { // the word under t: sung 1, being sung its wipe, to come 0; a line timed whole: 1
    if (u_lyric_timing < 1.5) return 1.0;
    int n = int(line == 0 ? u_lyric_words : u_lyric_next_words);
    bool rtl = n > 1 && stvis_lyric_word(line, 1).rect.x < stvis_lyric_word(line, 0).rect.x;
    for (int i = 0; i < 64; i++) {
        if (i >= n) break;
        StvisWord w = stvis_lyric_word(line, i);
        vec2 p = (t - w.rect.xy) / w.rect.zw;
        if (any(lessThan(p, vec2(-0.04, -0.2))) || any(greaterThan(p, vec2(1.04, 1.2)))) continue;
        float g = clamp((u_track_pos - w.start) / max(w.end - w.start, 0.01), 0.0, 1.0), x = rtl ? 1.0 - p.x : p.x;
        return smoothstep(x - 0.08, x + 0.08, g * 1.16 - 0.08);
    }
    return 0.0;
}
void main() {
    vec2 a = vec2(0.5, 0.75) + v_p / v_s.z - vec2(0.0, v_k.z), b = vec2(0.5, 0.25) + v_p / v_s.w + vec2(0.0, v_k.w); // each line where it stands
    float i0 = ink(a, 0.5) * v_k.x, i1 = ink(b, 0.0) * v_k.y;
    float shade = 0.0, spin = fract(52.9829 * fract(dot(gl_FragCoord.xy, vec2(0.06711, 0.00584)))) * 6.2831853;
    for (int j = 0; j < 10; j++) { // the letters blurred wide: two rings, turned at random per pixel so no copy of them shows
        float an = float(j) * 2.3999632 + spin, r = j < 5 ? 12.0 : 26.0;
        vec2 o = vec2(cos(an), sin(an)) * vec2(r / 2048.0, r / 512.0);
        if (v_k.x > 0.0) shade += ink(a + o, 0.5) * v_k.x; // mostly one line shows: the other's reads are skipped
        if (v_k.y > 0.0) shade += ink(b + o, 0.0) * v_k.y;
    }
    shade = smoothstep(0.0, 1.0, shade * 0.19) * 0.5;
    float l = i0 >= i1 ? (i0 > 0.003 ? lit(0, a) : 0.0) : lit(1, b), on = max(i0, i1);
    float alpha = on * mix(0.62, 1.0, l);
    vec3 tone = mix(vec3(0.92, 0.92, 0.98), vec3(1.0, 0.93, 0.80) * (1.0 + 0.15 * v_s.y), l); // to come: cool, sung: the low sun's
    vec3 rgb = tone * alpha + vec3(0.03, 0.02, 0.06) * shade * (1.0 - alpha);
    frag_color = vec4(rgb, alpha + shade * (1.0 - alpha)) * v_s.x;
}
