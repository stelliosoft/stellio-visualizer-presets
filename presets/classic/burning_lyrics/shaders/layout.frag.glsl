// The words as a poster: rows of unlike size, each filling the width. Texel (i, line) is word i's place in the word
// box: centre x, centre y (from the top), half width, half height, all in box widths
#include "shaders/common.glsl"
in vec2 v_uv;
out vec4 frag_color;

const float GAP = 0.26, ROW = 1.0, CAP = 0.30; // between words, row step (of a row's height); the tallest row (of the width)

void main() {
    int me = int(gl_FragCoord.x), line = int(gl_FragCoord.y);
    // worked out anew only when the words change (and now and then, for a turned screen)
    if (u_frame > 2.0 && stvis_fetch(u_pass_0, ivec2(9, 0)).x > 0.05 && mod(u_frame, 16.0) > 0.5) { frag_color = stvis_fetch(u_pass_1, ivec2(gl_FragCoord.xy)); return; }
    int n = min(int(line == 0 ? u_lyric_words : u_lyric_next_words), 64);
    frag_color = vec4(0.0);
    if (me >= n) return;
    float a[64];
    bool rtl = n > 1 && stvis_lyric_word(line, 1).rect.x < stvis_lyric_word(line, 0).rect.x
                     && abs(stvis_lyric_word(line, 1).rect.y - stvis_lyric_word(line, 0).rect.y) < 0.02;
    for (int i = 0; i < n; i++) { vec4 r = stvis_lyric_word(line, i).rect; a[i] = r.w > 0.0 ? 4.0 * r.z / r.w : 0.0; }
    vec4 b = word_box();
    float tall = 0.80 * b.w / (b.z * aspect()); // the room, the next line's place left free
    float best = -1.0, keep = 4.0, shrink = 1.0, full = 0.0;
    for (int k = 0; k < 9; k++) {
        float lim = 1.8 * pow(1.36, float(k)), sum = 0.0, high = 0.0, area = 0.0;
        for (int i = 0; i <= n; i++) {
            float add = i < n ? a[i] + (sum > 0.0 ? GAP : 0.0) : 0.0;
            if (i == n || (sum > 0.0 && sum + add > lim)) {
                float h = min(1.0 / max(sum, 0.01), CAP);
                high += h * ROW; area += h * h * sum; sum = i < n ? a[i] : 0.0;
            } else sum += add;
        }
        float s = min(1.0, tall / high);
        if (area * s * s > best) { best = area * s * s; keep = lim; shrink = s; full = high; }
    }
    float sum = 0.0, y = 0.0; int from = 0;
    for (int i = 0; i <= n; i++) {
        float add = i < n ? a[i] + (sum > 0.0 ? GAP : 0.0) : 0.0;
        if (i == n || (sum > 0.0 && sum + add > keep)) {
            float h = min(1.0 / max(sum, 0.01), CAP) * shrink;
            if (me >= from && me < i) {
                float x = 0.0;
                for (int j = from; j < me; j++) x += a[j] + GAP;
                x = (x + 0.5 * a[me] - 0.5 * sum) * h;
                frag_color = vec4(0.5 + (rtl ? -x : x), 0.5 * (tall - full * shrink) + y + 0.5 * h * ROW, 0.5 * a[me] * h, 0.5 * h);
                return;
            }
            y += h * ROW; from = i; sum = i < n ? a[i] : 0.0;
        } else sum += add;
    }
}
