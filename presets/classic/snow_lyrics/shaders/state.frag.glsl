// Memory between frames, a texel each:
// 0     x the bass, soft: how the light breathes   y its peak (auto gain)
// 2     x how fast ambient snow falls now, eased (1 playing, 0 paused)   y falling loose snow speed
// 3     x cov_alpha (0..1)   y dissolve (0..1 cover -> snow)   z cov_snow (0..1 snow on cover)   w mode (1 dissolving to snow)
// 4     x word_vis (0..1 words visibility)   y swap_t (0..1 track crossfade on pause)   z prev_has_cover   w prev_dissolve
// 5     x how big the song is now 0..1   y loudness   z its peak
// 7     y last u_event_times.y
// 8     x a line is being sung   y the title stands instead   w where the song is, to see that it ran on unseen
// 9     x seconds since the words changed   y their start, to see it   w 1 they changed with the song, 2 unseen
#include "shaders/common.glsl"
in vec2 v_uv;
out vec4 frag_color;

float band(float lo, float hi) {
    float s = 0.0;
    for (int i = 0; i < 8; i++) s += stvis_fft(mix(lo, hi, (float(i) + 0.5) / 8.0), 0.06);
    return s / 8.0;
}

void main() {
    int i = int(gl_FragCoord.x);
    bool first = u_frame < 1.0;
    vec4 p = first ? vec4(0.0) : stvis_fetch(u_pass_0, ivec2(i, 0));
    vec4 t7 = first ? vec4(0.0, 999.0, 0.0, 0.0) : stvis_fetch(u_pass_0, ivec2(7, 0));
    float dt = clamp(u_dt, 0.001, 0.05);
    bool track = !first && u_event_times.y < t7.y - 0.001;
    bool playing = u_is_playing > 0.5;
    bool has_cov = u_has_cover > 0.5;
    frag_color = vec4(0.0);
    if (i == 0) {
        float level = band(0.08, 0.28) * u_is_playing, peak = max(max(level, p.y * exp(-dt / 8.0)), 0.03), want = level / peak;
        frag_color = vec4(mix(p.x, want, 1.0 - exp(-dt / (want > p.x ? 0.12 : 0.70))), peak, 0.0, 1.0);
    } else if (i == 2) {
        // Wake up quickly on play so snow falls naturally; settle gently to rest on pause
        float tau = playing ? 0.18 : 0.50;
        float x = mix(p.x, u_is_playing, 1.0 - exp(-dt / tau)), step_ = dt * 0.08;
        float live = first ? u_is_playing : x + clamp(u_is_playing - x, -step_, step_);
        float fall_speed = playing ? 1.0 : live;
        frag_color = vec4(live, fall_speed, 0.0, 1.0);
    } else if (i == 3 || i == 4) {
        vec4 p3 = first ? vec4(0.0) : stvis_fetch(u_pass_0, ivec2(3, 0));
        vec4 p4 = first ? vec4(0.0) : stvis_fetch(u_pass_0, ivec2(4, 0));
        float cov_alpha, dissolve, cov_snow, mode;
        float word_vis, swap_t, prev_has_cov, prev_dissolve;
        if (first) {
            bool show = !playing && has_cov;
            cov_alpha = show ? 1.0 : 0.0;
            dissolve = 0.0;
            cov_snow = show ? 1.0 : 0.0;
            mode = 0.0;
            word_vis = show ? 0.0 : 1.0;
            swap_t = 1.0;
            prev_has_cov = u_has_cover;
            prev_dissolve = 0.0;
        } else {
            cov_alpha = p3.x; dissolve = p3.y; cov_snow = p3.z; mode = p3.w;
            word_vis = p4.x; swap_t = p4.y; prev_has_cov = p4.z; prev_dissolve = p3.y;
            if (track) {
                // Smoothly crossfade old cover -> new cover (or fade out if new track has no cover)
                // Keep swap_t at 0.0 on the track-change frame so `covers` latches the previous cover
                if (cov_alpha > 0.04 && prev_has_cov > 0.5) swap_t = 0.0;
                else swap_t = 1.0;
            } else {
                swap_t = min(swap_t + dt / 0.45, 1.0);
            }
            if (!playing) {
                mode = 0.0;
                if (has_cov) {
                    dissolve = max(dissolve - dt / 0.55, 0.0);
                    cov_alpha = min(cov_alpha + dt / 0.70, 1.0);
                    cov_snow = cov_alpha > 0.25 ? min(cov_snow + dt / 0.90, 1.0) : max(cov_snow - dt / 0.30, 0.0);
                } else {
                    dissolve = 0.0;
                    cov_snow = max(cov_snow - dt / 0.35, 0.0);
                    if (swap_t >= 0.999) cov_alpha = max(cov_alpha - dt / 0.35, 0.0);
                }
            } else {
                if (cov_alpha > 0.01 && (has_cov || swap_t < 0.99)) {
                    mode = 1.0;
                    dissolve = min(dissolve + dt / 0.68, 1.0);
                    cov_snow = max(cov_snow - dt / 0.16, 0.0);
                    if (dissolve >= 0.999) {
                        cov_alpha = 0.0; dissolve = 0.0; cov_snow = 0.0; mode = 0.0;
                    }
                } else {
                    cov_alpha = 0.0; dissolve = 0.0; cov_snow = 0.0; mode = 0.0;
                }
            }
            bool hide_words = (!playing && has_cov) || (mode > 0.5 && dissolve < 0.92);
            float w_goal = hide_words ? 0.0 : 1.0;
            if (w_goal < word_vis) word_vis = max(word_vis - dt / 0.28, w_goal);
            else word_vis = min(word_vis + dt / 0.46, w_goal);
            prev_has_cov = u_has_cover;
        }
        frag_color = (i == 3)
            ? vec4(cov_alpha, dissolve, cov_snow, mode)
            : vec4(word_vis, swap_t, prev_has_cov, prev_dissolve);
    } else if (i == 5) {
        float level = band(0.0, 1.0), peak = first ? 0.22 : max(max(p.y, p.z * exp(-dt / 30.0)), 0.04);
        float loud = mix(p.y, level, 1.0 - exp(-dt / 0.8)) * u_is_playing;
        frag_color = vec4(mix(p.x, smoothstep(0.45, 1.0, loud / peak), 1.0 - exp(-dt / 1.5)), loud, peak, 1.0);
    } else if (i == 7) {
        frag_color = vec4(0.0, u_event_times.y, 0.0, 1.0);
    } else if (i == 8) {
        int n = int(u_lyric_words);
        bool sung = u_has_lyrics > 0.5 && n > 0 && u_track_pos < stvis_lyric_word(0, max(n - 1, 0)).end + 1.6;
        float next = u_lyric_next_words > 0.5 ? stvis_lyric_word(1, 0).start - u_track_pos : 99.0;
        float title = !sung && next > 2.0 ? 1.0 : 0.0;
        frag_color = vec4(mix(p.x, sung ? 1.0 : 0.0, 1.0 - exp(-dt / 0.2)),
                          first ? title : clamp(p.y + dt * (title > 0.5 ? 0.9 : -2.5), 0.0, 1.0), 0.0, u_track_pos);
    } else if (i == 9) {
        float key = u_has_lyrics > 0.5 && u_lyric_words > 0.5 ? stvis_lyric_word(0, 0).start : -1.0;
        bool turn = !first && (track || abs(key - p.y) > 0.01);
        // back from the background, the words of a while ago are not there to fall
        bool away = !playing || (track ? u_event_times.y > 0.6 : u_event_times.z > 0.6 && abs(u_track_pos - stvis_fetch(u_pass_0, ivec2(8, 0)).w) > 0.6);
        frag_color = vec4(turn ? 0.0 : first ? 99.0 : min(p.x + dt, 99.0), key, 0.0, turn ? (away ? 2.0 : track ? 1.0 : 0.0) : p.w);
    }
}
