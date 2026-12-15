// stvis/1 Fragment Shader Prelude (flattened 368-byte StvisFrameBlock + canonical texture slots 0..10)
precision highp float;

layout(binding=1) uniform stvis_fs_frame {
    vec4 _stvis_f[23];
};

layout(binding=0)  uniform texture2D u_audio_tex;
layout(binding=0)  uniform sampler   u_audio_tex_smp;
layout(binding=1)  uniform texture2D u_cover_tex;
layout(binding=1)  uniform sampler   u_cover_tex_smp;
layout(binding=2)  uniform texture2D u_lyrics_tex;
layout(binding=2)  uniform sampler   u_lyrics_tex_smp;
layout(binding=3)  uniform texture2D u_asset_0;
layout(binding=3)  uniform sampler   u_asset_0_smp;
layout(binding=4)  uniform texture2D u_asset_1;
layout(binding=4)  uniform sampler   u_asset_1_smp;
layout(binding=5)  uniform texture2D u_asset_2;
layout(binding=5)  uniform sampler   u_asset_2_smp;
layout(binding=6)  uniform texture2D u_asset_3;
layout(binding=6)  uniform sampler   u_asset_3_smp;
layout(binding=7)  uniform texture2D u_pass_0;
layout(binding=7)  uniform sampler   u_pass_0_smp;
layout(binding=8)  uniform texture2D u_pass_1;
layout(binding=8)  uniform sampler   u_pass_1_smp;
layout(binding=9)  uniform texture2D u_pass_2;
layout(binding=9)  uniform sampler   u_pass_2_smp;
layout(binding=10) uniform texture2D u_pass_3;
layout(binding=10) uniform sampler   u_pass_3_smp;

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

// Offscreen FBO sampling: normalizes Metal top-left origin vs GL/GLES3 bottom-left origin.
vec4 _stvis_sample_target(texture2D t, sampler s, vec2 uv) {
#if defined(SOKOL_MSL) || defined(SOKOL_METAL)
    uv.y = 1.0 - uv.y;
#endif
    return textureLod(sampler2D(t, s), uv, 0.0);
}

// Static image sampling (row 0 = top on all backends; authored uv (0,0) = bottom-left).
vec4 _stvis_sample_image(texture2D t, sampler s, vec2 uv) {
    uv.y = 1.0 - uv.y;
    return textureLod(sampler2D(t, s), uv, 0.0);
}

#define stvis_sample_target(tex, uv) _stvis_sample_target(tex, tex##_smp, (uv))
#define stvis_sample_image(tex, uv)  _stvis_sample_image(tex, tex##_smp, (uv))

float _stvis_audio_row_v(float time_offset_sec) {
    float now_row = u_audio_ring.x;
    float total_rows = max(u_audio_ring.y, 1.0);
    float rows_per_sec = u_audio_ring.z;
    float ahead = u_audio_ring.w;
    float row_delta = clamp(time_offset_sec * rows_per_sec, -(total_rows - 1.0 - ahead), ahead);
    return fract((now_row + row_delta + 0.5) / total_rows);
}

float stvis_fft(float bin_0_to_1, float time_offset_sec) {
    float u = clamp(bin_0_to_1, 0.0, 1.0) * (255.0 / 512.0) + (0.5 / 512.0);
    float v = _stvis_audio_row_v(time_offset_sec);
    return textureLod(sampler2D(u_audio_tex, u_audio_tex_smp), vec2(u, v), 0.0).r;
}

float stvis_pcm(float x_0_to_1, float time_offset_sec) {
    float u = 0.5 + clamp(x_0_to_1, 0.0, 1.0) * (255.0 / 512.0) + (0.5 / 512.0);
    float v = _stvis_audio_row_v(time_offset_sec);
    return textureLod(sampler2D(u_audio_tex, u_audio_tex_smp), vec2(u, v), 0.0).r;
}
