// stvis/1 prelude shared by every stage (stvis-pack puts it where a stage prelude says `// @stvis_common`).
// The stage prelude above it declares `vec4 _stvis_f[27]`, the flattened StvisFrameBlock, and _stvis_text_data,
// the texture of word boxes and times (StvisTexts in the engine).

#define u_resolution        (_stvis_f[0].xy)
#define u_screen_res        (_stvis_f[0].zw)
#define u_viewport_rect     (_stvis_f[1])
#define u_time              (_stvis_f[2].x)
#define u_dt                (_stvis_f[2].y)
#define u_frame             (_stvis_f[2].z)
#define u_dpi               (_stvis_f[2].w)
#define u_track_pos         (_stvis_f[3].x)
#define u_track_dur         (_stvis_f[3].y)
#define u_is_playing        (_stvis_f[3].z)
#define u_loop_mode         (_stvis_f[3].w)
#define u_shuffle           (_stvis_f[4].x)
#define u_transition        (_stvis_f[4].y)
#define u_count             (_stvis_f[4].z)
#define u_quality           (_stvis_f[4].w)
#define u_event_times       (_stvis_f[5])
#define u_bpm               (_stvis_f[6].x)
#define u_beat_phase        (_stvis_f[6].y)
#define u_beat_impulse      (_stvis_f[6].z)
#define u_energy            (_stvis_f[6].w)
#define u_bass              (_stvis_f[7].x)
#define u_low_mid           (_stvis_f[7].y)
#define u_high_mid          (_stvis_f[7].z)
#define u_treble            (_stvis_f[7].w)
#define u_audio_ring        (_stvis_f[8])
#define u_cover_aspect      (_stvis_f[9].x)
#define u_has_cover         (_stvis_f[9].y)
#define u_lyric_progress    (_stvis_f[9].z)
#define u_has_lyrics        (_stvis_f[9].w)
#define u_lyric_timing      (_stvis_f[10].x) // 0 no lyrics, 1 the lines are timed, 2 the words are
#define u_lyric_word        (_stvis_f[10].y) // the word sung, or the last one; -1 before the first and at timing 1
#define u_lyric_word_progress (_stvis_f[10].z)
#define u_lyric_words       (_stvis_f[10].w) // in the sung line
#define u_palette_secondary (_stvis_f[11])
#define u_palette_accent    (_stvis_f[12])
#define u_palette_bg        (_stvis_f[13])
#define u_asset_aspect      (_stvis_f[14])
#define u_beat_ahead        (_stvis_f[23].x)
#define u_beat_confidence   (_stvis_f[23].y)
// 1.0 when the OS asks for reduced motion (the engine limits full-screen flashes already); calm the motion then
#define u_reduce_motion     (_stvis_f[23].z)
// 1.0 when the host lays this surface over its own screen and shows that screen through the final pass's alpha:
// write premultiplied (vec4(rgb * a, a)) over a clear (0, 0, 0, 0) and leave the ground out. 0.0 when the surface is
// opaque: every other placement, the Studio, and an older host (it sends 0)
#define u_overlay           (_stvis_f[23].w)
// The player's cover in this surface: (x, y, w, h) in fractions of the surface, top-left origin as u_viewport_rect;
// outside 0..1 where the surface is smaller than the cover. (0, 0, 1, 1) where the screen has no cover slot. In v_uv
// (bottom-left) the cover spans x in [x, x + w], y in [1 - y - h, 1 - y]. An older host leaves it 0 (GL) or stray
// (Metal): treat w or h outside (0, 8] as (0, 0, 1, 1).
#define u_cover_rect        (_stvis_f[24])
#define u_lyric_next_words  (_stvis_f[25].x)
#define u_track_number      (_stvis_f[25].y) // 1-based place in the queue; 0 unknown, as for the rest
#define u_track_count       (_stvis_f[25].z)
#define u_album_track       (_stvis_f[25].w)
#define u_year              (_stvis_f[26].x)
#define u_track_seed        (_stvis_f[26].y) // 0..1, the same for the same song everywhere

float _stvis_vec4_at(vec4 v, int c) {
    if (c == 0) return v.x;
    if (c == 1) return v.y;
    if (c == 2) return v.z;
    return v.w;
}

float stvis_mod(int i) {
    int k = clamp(i, 0, 15);
    int r = k / 4;
    int c = k - r * 4;
    vec4 v = _stvis_f[15];
    if (r == 1) v = _stvis_f[16];
    else if (r == 2) v = _stvis_f[17];
    else if (r == 3) v = _stvis_f[18];
    return _stvis_vec4_at(v, c);
}

float stvis_param(int i) {
    int k = clamp(i, 0, 15);
    int r = k / 4;
    int c = k - r * 4;
    vec4 v = _stvis_f[19];
    if (r == 1) v = _stvis_f[20];
    else if (r == 2) v = _stvis_f[21];
    else if (r == 3) v = _stvis_f[22];
    return _stvis_vec4_at(v, c);
}

// A word of a lyric line: its rect in the uv of stvis_sample_image(u_lyrics_tex, uv), (x, y, w, h) with (x, y) its
// bottom left, and when it is sung, in seconds of u_track_pos.
struct StvisWord { vec4 rect; float start; float end; };

vec4 _stvis_text_rect(int x, int y) {
    vec4 r = texelFetch(_stvis_text_data, ivec2(x, y), 0);
    return r.z > 0.0 ? vec4(r.x, 1.0 - r.y - r.w, r.zw) : vec4(0.0);
}

// The rect of a lyric line's text in u_lyrics_tex: 0 the sung line, 1 the next one; zero size: none.
vec4 stvis_lyric_line(int line) { return _stvis_text_rect(clamp(line, 0, 1), 4); }

// Word i of line 0 (u_lyric_words of them) or 1 (u_lyric_next_words); all zeros past the last.
StvisWord stvis_lyric_word(int line, int i) {
    int l = clamp(line, 0, 1);
    if (i < 0 || float(i) >= (l == 0 ? u_lyric_words : u_lyric_next_words)) return StvisWord(vec4(0.0), 0.0, 0.0);
    vec4 t = texelFetch(_stvis_text_data, ivec2(i, l * 2 + 1), 0);
    return StvisWord(_stvis_text_rect(i, l * 2), t.x, t.y);
}

// The rect of a text in u_track_text_tex: 0 title, 1 artist, 2 album, 3 genre; zero size: the track has none.
vec4 stvis_track_text(int what) { return what < 0 || what > 3 ? vec4(0.0) : _stvis_text_rect(2 + what, 4); }
