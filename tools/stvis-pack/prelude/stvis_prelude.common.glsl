// stvis/1 prelude shared by every stage (stvis-pack puts it where a stage prelude says `// @stvis_common`).
// The stage prelude above it declares `vec4 _stvis_f[25]`, the flattened 400-byte StvisFrameBlock.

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
#define u_palette_primary   (_stvis_f[10])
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
