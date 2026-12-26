// Memory between frames, a texel each:
// 0..3  bass, low mids, mids, highs:  x push (quick up, slow down)  y long average  z peak (auto gain)  w travelled phase
// 4     the song's accent colour, eased       5  x how big the song is now 0..1  y loudness  z its peak
// 6     x how far the frost has melted off the cover 0..1   y the old cover freezing, then its ice off the new one 0..1   z seconds since a new cover
// 7     x what this song's words freeze to: clear ice 0, the cover's colour 1   y tracks so far   z last u_event_times.y   w had a cover
// 9     x seconds since the words changed   y their start, to see it   z this song's weather (`wind`)   w 1 they changed with the song, 2 unseen
// 8     x a line is being sung   y the title stands instead   z playing, eased   w where the song is, to see that it ran on unseen
#include "shaders/common.glsl"
in vec2 v_uv;
out vec4 frag_color;

float band(float lo, float hi) {
    float s = 0.0;
    for (int i = 0; i < 8; i++) s += stvis_fft(mix(lo, hi, (float(i) + 0.5) / 8.0), 0.04);
    return s / 8.0;
}

void main() {
    int i = int(gl_FragCoord.x);
    bool first = u_frame < 1.0;
    vec4 p = first ? vec4(0.0) : stvis_fetch(u_pass_0, ivec2(i, 0));
    float dt = clamp(u_dt, 0.001, 0.05);

    if (i < 4) {
        float lo = i == 0 ? 0.08 : i == 1 ? 0.30 : i == 2 ? 0.50 : 0.78;
        float hi = i == 0 ? 0.28 : i == 1 ? 0.50 : i == 2 ? 0.75 : 0.95;
        float level = band(lo, hi) * u_is_playing;
        float peak = max(max(level, p.z * exp(-dt / 8.0)), 0.03);
        float now = level / peak;
        float mean = mix(p.y, now, 1.0 - exp(-dt / 1.2));
        float want = clamp(0.40 * now + 1.8 * max(now - mean, 0.0), 0.0, 1.4);
        float push = mix(p.x, want, 1.0 - exp(-dt / (want > p.x ? 0.035 : 0.30)));
        frag_color = vec4(push, mean, peak, mod(p.w + dt * (0.15 + 0.6 * mean) * u_is_playing, 628.318));
        return;
    }
    vec4 t7 = first ? vec4(0.0, 0.0, 999.0, u_has_cover) : stvis_fetch(u_pass_0, ivec2(7, 0));
    bool track = !first && u_event_times.y < t7.z - 0.001;
    if (i == 4) {
        frag_color = vec4(first || (track && t7.x < 0.5) ? u_palette_accent.rgb : mix(p.rgb, u_palette_accent.rgb, 1.0 - exp(-dt / 0.25)), 1.0);
    } else if (i == 5) {
        float level = band(0.0, 1.0), peak = first ? 0.22 : max(max(p.y, p.z * exp(-dt / 30.0)), 0.04);
        float loud = mix(p.y, level, 1.0 - exp(-dt / 0.8)) * u_is_playing;
        frag_color = vec4(mix(p.x, smoothstep(0.45, 1.0, loud / peak), 1.0 - exp(-dt / 0.5)), loud, peak, 1.0);
    } else if (i == 6) {
        if (first) { frag_color = vec4((1.0 - u_is_playing) * u_has_cover, 1.0, 99.0, 0.0); return; }
        bool fresh = track || (u_has_cover > 0.5 && t7.w < 0.5);
        float since = fresh ? 0.0 : min(p.z + dt, 99.0);
        // paused: the frost melts off the cover. A new song shows its cover for a moment, then it freezes over
        // for its first line
        float coming = u_has_lyrics > 0.5 ? 0.0 : u_lyric_next_words > 0.5 ? stvis_lyric_word(1, 0).start - u_track_pos : 99.0;
        float goal = u_has_cover * max(1.0 - u_is_playing, since < 1.9 || (since < 2.6 && coming > 1.0) ? 1.0 : 0.0);
        float c = goal > p.x ? min(p.x + dt / 0.9, goal) : max(p.x - dt / 1.3, goal);
        float x = min(u_event_times.y / 1.35, 1.0);
        frag_color = vec4(c, x, since, 0.0);
    } else if (i == 7) {
        float n = t7.y + (track ? 1.0 : 0.0);
        float kind = stvis_param(0) < 0.5 ? 0.0 : stvis_param(0) < 1.5 ? 1.0 : mod(n, 2.0);
        frag_color = vec4(kind, n, u_event_times.y, u_has_cover);
    } else if (i == 8) {
        int n = int(u_lyric_words);
        bool sung = u_has_lyrics > 0.5 && n > 0 && u_track_pos < stvis_lyric_word(0, max(n - 1, 0)).end + 1.6;
        float next = u_lyric_next_words > 0.5 ? stvis_lyric_word(1, 0).start - u_track_pos : 99.0;
        float title = !sung && next > 2.0 ? 1.0 : 0.0;
        frag_color = vec4(mix(p.x, sung ? 1.0 : 0.0, 1.0 - exp(-dt / 0.2)),
                          first ? title : clamp(p.y + dt * (title > 0.5 ? 0.9 : -2.5), 0.0, 1.0),
                          mix(p.z, u_is_playing, 1.0 - exp(-dt / 0.25)), u_track_pos);
    } else if (i == 9) {
        float key = u_has_lyrics > 0.5 && u_lyric_words > 0.5 ? stvis_lyric_word(0, 0).start : -1.0;
        bool turn = !first && (track || abs(key - p.y) > 0.01);
        float n = t7.y + (track ? 1.0 : 0.0), way = stvis_param(4) < 0.5 ? mod(n, 5.0) : stvis_param(4) - 1.0;
        // back from the background, the words of a while ago are not there to be blown away
        bool away_ = track ? u_event_times.y > 0.6 : u_event_times.z > 0.6 && abs(u_track_pos - stvis_fetch(u_pass_0, ivec2(8, 0)).w) > 0.6;
        frag_color = vec4(turn ? 0.0 : first ? 99.0 : min(p.x + dt, 99.0), key, way, turn ? (away_ ? 2.0 : track ? 1.0 : 0.0) : p.w);
    } else frag_color = vec4(0.0);
}
