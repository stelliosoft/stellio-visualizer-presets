// Where each word stands and what has become of it. A quad a word: 0..63 the sung line, 64..127 the next one, 128 the
// title, 129 the artist. `instances` is 5 times that many: the lowest tier draws a fifth
struct Word {
    vec4 rect;   // in its picture
    vec2 c, h;   // centre (from the top) and half size, in word box widths; h.y 0: not there
    float seen;  // opacity
    float light; // 0 still to come, 1 sung, 2 being sung
    float snow;  // how much has settled on it, 0..1 and a little over
    float going; // its snow slips off, 0..1
    bool title, next;
};

// Where a word of the picture stands while its line waits, small, under the sung one
void waiting(int line, vec4 r, float tall, out vec2 c, out vec2 h) {
    vec4 L = stvis_lyric_line(line);
    float s = 0.80 * min(1.0, 0.9025 / max(L.z, 0.01));
    c = vec2(0.5 + (r.x + 0.5 * r.z - L.x - 0.5 * L.z) * s, tall - 0.055 - (r.y + 0.5 * r.w - L.y) * 0.25 * s);
    h = vec2(0.5 * r.z, 0.125 * r.w) * s;
}

// Settles fast at first, then slowly on for as long as the line stands
float settled(float t) { return t <= 0.0 ? 0.0 : 0.82 * (1.0 - exp(-t / 1.0)) + 0.42 * (1.0 - exp(-t / 8.0)); }

// Small under the line -> gone -> large in its place, the first word whole just as its line starts, the rest right after,
// so that a line sung to its very end has room to leave; it comes down the last little way
void arrive(inout Word w, int line, int i, vec4 l, float tall, float left, float own) {
    float go = clamp(1.0 - (left + min(min(0.09 * float(i), 0.45), own)) / 0.55, 0.0, 1.0);
    vec2 sc, sh;
    waiting(line, w.rect, tall, sc, sh);
    if (go < 0.45) { w.c = sc; w.h = sh; w.seen = stvis_param(2) > 0.5 ? 0.95 * (1.0 - smoothstep(0.0, 0.42, go)) : 0.0; }
    else { float in_ = (go - 0.45) / 0.55, e = 1.0 - in_; w.c = l.xy - vec2(0.0, 0.16 * l.w * e * e); w.h = l.zw; w.seen = smoothstep(0.0, 1.0, in_); }
}

// What stands at place `id`. The pass reads `state`, then `layout`
Word word_at(int id) {
    int line = id / 64, i = id - 64 * line;
    vec4 b = word_box(), s8 = stvis_fetch(u_vpass_0, ivec2(8, 0));
    float word_vis = stvis_fetch(u_vpass_0, ivec2(4, 0)).x;
    float tall = b.w / (b.z * aspect()), t = u_track_pos, nextStart = u_lyric_next_words > 0.5 ? stvis_lyric_word(1, 0).start : 1.0e6;
    Word w = Word(vec4(0.0), vec2(0.0), vec2(0.0), 0.0, 0.0, 0.0, 0.0, false, false);
    if (id > 129) return w;
    if (line == 0 && u_has_lyrics > 0.5 && i < int(u_lyric_words)) {
        StvisWord k = stvis_lyric_word(0, i);
        float n = u_lyric_words, from = k.start, to = k.end;
        w.rect = k.rect;
        arrive(w, 0, i, stvis_fetch(u_vpass_1, ivec2(i, 0)), tall, stvis_lyric_word(0, 0).start - t, u_lyric_timing < 1.5 ? 0.45 : k.start - stvis_lyric_word(0, 0).start);
        if (u_lyric_timing < 1.5) { from = mix(k.start, k.end, float(i) / n * 0.88); to = mix(k.start, k.end, (float(i) + 1.0) / n * 0.88); } // only the line is timed
        // it leaves in time for the next line, the first words first, none before it is sung
        float last = u_lyric_timing < 1.5 ? k.end : stvis_lyric_word(0, int(n) - 1).end;
        float leave = max(min(last + 1.2, nextStart - 0.62 - 0.02 * max(8.0 - float(i), 0.0)), to);
        w.light = smoothstep(from - 0.10, from + 0.08, t) * (1.0 + (1.0 - smoothstep(to, to + 0.6, t)));
        w.snow = settled(t - from);
        w.going = smoothstep(0.0, 0.16, t - leave);
        w.seen *= 1.0 - smoothstep(0.02, 0.22, t - leave);
    } else if (line == 1 && i < int(u_lyric_next_words)) {
        w.next = true;
        w.rect = stvis_lyric_word(1, i).rect;
        float left = w.rect.w > 0.0 ? nextStart - t : 99.0;
        arrive(w, 1, i, stvis_fetch(u_vpass_1, ivec2(i, 1)), tall, left, u_lyric_timing < 1.5 ? 0.45 : stvis_lyric_word(1, i).start - nextStart);
        w.seen *= 1.0 - smoothstep(2.8, 3.6, left);
    } else if (id > 127 && s8.y > 0.002) {
        vec4 l = stvis_fetch(u_vpass_1, ivec2(id - 64, 0));
        w.title = true;
        w.rect = stvis_track_text(id - 128);
        w.c = l.xy; w.h = l.zw;
        w.seen = smoothstep(0.0, 1.0, s8.y); w.light = id == 128 ? 1.35 : 1.0;
        w.snow = id == 128 ? settled(min(u_event_times.y, t + 1.0)) * w.seen : 0.0; // the artist is too small to bear any
        w.going = 1.0 - smoothstep(0.55, 1.0, max(s8.y, step(0.5, 1.0 - s8.x)));
    }
    // Step back smoothly while the paused cover is shown (or turning to snow)
    float wv = smoothstep(0.0, 1.0, word_vis);
    w.seen *= wv;
    w.snow *= smoothstep(0.20, 0.90, word_vis);
    if (w.rect.z <= 0.0 || w.seen < 0.003) w.h = vec2(0.0);
    return w;
}
