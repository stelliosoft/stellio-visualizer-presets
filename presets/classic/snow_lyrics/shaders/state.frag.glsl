// Memory between frames, a texel each:
// 0     x the bass, soft: how the light breathes   y its peak (auto gain)
// 2     x how fast the snow falls now, eased: 1, and 0 while it is paused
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
    frag_color = vec4(0.0);
    if (i == 0) {
        float level = band(0.08, 0.28) * u_is_playing, peak = max(max(level, p.y * exp(-dt / 8.0)), 0.03), want = level / peak;
        frag_color = vec4(mix(p.x, want, 1.0 - exp(-dt / (want > p.x ? 0.12 : 0.70))), peak, 0.0, 1.0);
    } else if (i == 2) {
        float x = mix(p.x, u_is_playing, 1.0 - exp(-dt / 0.6)), step_ = dt * 0.08; // and the last bit in even steps, or it creeps for seconds
        frag_color = vec4(first ? u_is_playing : x + clamp(u_is_playing - x, -step_, step_), 0.0, 0.0, 1.0);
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
        bool away = track ? u_event_times.y > 0.6 : u_event_times.z > 0.6 && abs(u_track_pos - stvis_fetch(u_pass_0, ivec2(8, 0)).w) > 0.6;
        frag_color = vec4(turn ? 0.0 : first ? 99.0 : min(p.x + dt, 99.0), key, 0.0, turn ? (away ? 2.0 : track ? 1.0 : 0.0) : p.w);
    }
}
