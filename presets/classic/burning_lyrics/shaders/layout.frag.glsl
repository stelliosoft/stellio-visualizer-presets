// The words as a poster: rows of unlike size, each filling the width. Texel (i, line) is word i's place in the word
// box: centre x, centre y (from the top), half width, half height, all in box widths. Texels 64 and 65: the title, the artist.
// What is centred is the ink, not the rows it stands in: lines 2 and 3 hold how far into each of these its ink begins, of its
// height: x from the top, y from the bottom
#include "shaders/common.glsl"
in vec2 v_uv;
out vec4 frag_color;

const float GAP = 0.26, CAP = 0.30; // between words (of a row's height); the tallest row the breaks are chosen for (of the width)
const float ROOM = 0.74; // of the box's height: the next line waits under it

// The tallest a row is drawn, of the box's width: 80 points (capitals of 48), or a short line fills a big phone; past 400
// points of width that grows, slower than the width: a bigger screen is looked at from further away
float tallest(float width) {
    float points = max(width * u_screen_res.x / max(u_dpi, 0.01), 1.0);
    return 80.0 * pow(max(points / 400.0, 1.0), 0.75) / points;
}

float ink_at(vec4 r, bool title, bool up) {
    int xs = int(clamp(r.z * 160.0, 12.0, 160.0));
    for (int y = 0; y < 32; y++) {
        float f = (float(y) + 0.5) / 32.0;
        for (int x = 0; x < xs; x++) {
            vec2 at = r.xy + r.zw * vec2((float(x) + 0.5) / float(xs), up ? f : 1.0 - f);
            if ((title ? stvis_sample_image(u_track_text_tex, at).r : stvis_sample_image(u_lyrics_tex, at).r) > 0.5) return f;
        }
    }
    return 0.5;
}

float row(float wide, float shrink, float most) { return min(min(1.0 / max(wide, 0.01), CAP) * shrink, most); } // the height of a row this wide

void main() {
    int me = int(gl_FragCoord.x), line = int(gl_FragCoord.y);
    vec4 b = word_box();
    float all = b.w / (b.z * aspect()), most = tallest(b.z);
    if (me > 63 && line < 2) {
        frag_color = vec4(0.0);
        if (line > 0) return;
        vec4 t = stvis_track_text(0), a = stvis_track_text(1);
        vec2 th = vec2(0.5 * t.z, 0.25 * t.w) * min(min(0.96 / max(t.z, 0.01), 2.6), most / max(0.5 * t.w, 0.01)), ah = vec2(0.5 * a.z, 0.25 * a.w) * min(0.5, 0.8 / max(a.z, 0.01));
        bool two = a.z > 0.0;
        float top = 2.0 * th.y * stvis_fetch(u_pass_1, ivec2(64, 2)).x, low = 2.0 * (two ? ah.y : th.y) * stvis_fetch(u_pass_1, ivec2(two ? 65 : 64, 2)).y;
        float high = 2.0 * th.y + (two ? 0.02 + 2.0 * ah.y : 0.0), y = 0.5 * (all - high - top + low);
        frag_color = me == 64 ? vec4(0.5, y + th.y, th) : vec4(0.5, y + high - ah.y, ah);
        return;
    }
    float since = stvis_fetch(u_pass_0, ivec2(9, 0)).x;
    // worked out anew only when the words change (and now and then, for a turned screen)
    if (u_frame > 2.0 && since > 0.05 && mod(u_frame, line > 1 ? 64.0 : 16.0) > 0.5) { frag_color = stvis_fetch(u_pass_1, ivec2(gl_FragCoord.xy)); return; }
    if (line > 1) {
        bool title = me > 63;
        vec4 r = title ? (line > 2 ? vec4(0.0) : stvis_track_text(me - 64)) : me < int(line == 2 ? u_lyric_words : u_lyric_next_words) ? stvis_lyric_word(line - 2, me).rect : vec4(0.0);
        frag_color = r.z > 0.0 ? vec4(ink_at(r, title, false), ink_at(r, title, true), 0.0, 0.0) : vec4(0.0);
        return;
    }
    int n = min(int(line == 0 ? u_lyric_words : u_lyric_next_words), 64);
    frag_color = vec4(0.0);
    if (me >= n) return;
    float a[64];
    bool rtl = n > 1 && stvis_lyric_word(line, 1).rect.x < stvis_lyric_word(line, 0).rect.x
                     && abs(stvis_lyric_word(line, 1).rect.y - stvis_lyric_word(line, 0).rect.y) < 0.02;
    for (int i = 0; i < n; i++) { vec4 r = stvis_lyric_word(line, i).rect; a[i] = r.w > 0.0 ? 4.0 * r.z / r.w : 0.0; }
    float tall = ROOM * all;
    float best = -1.0, keep = 4.0, shrink = 1.0;
    for (int k = 0; k < 9; k++) {
        float lim = 1.8 * pow(1.36, float(k)), sum = 0.0, high = 0.0, area = 0.0;
        for (int i = 0; i <= n; i++) {
            float add = i < n ? a[i] + (sum > 0.0 ? GAP : 0.0) : 0.0;
            if (i == n || (sum > 0.0 && sum + add > lim)) {
                float h = min(1.0 / max(sum, 0.01), CAP);
                high += h; area += h * h * sum; sum = i < n ? a[i] : 0.0;
            } else sum += add;
        }
        float s = min(1.0, tall / high);
        if (area * s * s > best) { best = area * s * s; keep = lim; shrink = s; }
    }
    // the ink of the first row from its top, of the last from its bottom; the frame a line comes, still where it waited
    int inks = line == 0 && since == 0.0 && stvis_fetch(u_pass_0, ivec2(9, 0)).w < 0.5 ? 3 : 2 + line;
    float sum = 0.0, y = 0.0, full = 0.0, top = 1.0, low = 1.0; int from = 0;
    for (int i = 0; i < n; i++) {
        float add = a[i] + (sum > 0.0 ? GAP : 0.0);
        if (sum > 0.0 && sum + add > keep) { float h = row(sum, shrink, most); if (from == 0) y = h; full += h; from = i; sum = a[i]; } else sum += add;
        if (from == 0 && a[i] > 0.0) top = min(top, stvis_fetch(u_pass_1, ivec2(i, inks)).x);
    }
    for (int i = from; i < n; i++) if (a[i] > 0.0) low = min(low, stvis_fetch(u_pass_1, ivec2(i, inks)).y);
    float last = row(sum, shrink, most);
    float start = 0.5 * (all - (full + last + top * (from == 0 ? last : y) - low * last));
    sum = 0.0; y = 0.0; from = 0;
    for (int i = 0; i <= n; i++) {
        float add = i < n ? a[i] + (sum > 0.0 ? GAP : 0.0) : 0.0;
        if (i == n || (sum > 0.0 && sum + add > keep)) {
            float h = row(sum, shrink, most);
            if (me >= from && me < i) {
                float x = 0.0;
                for (int j = from; j < me; j++) x += a[j] + GAP;
                x = (x + 0.5 * a[me] - 0.5 * sum) * h;
                frag_color = vec4(0.5 + (rtl ? -x : x), start + y + 0.5 * h, 0.5 * a[me] * h, 0.5 * h);
                return;
            }
            y += h; from = i; sum = i < n ? a[i] : 0.0;
        } else sum += add;
    }
}
