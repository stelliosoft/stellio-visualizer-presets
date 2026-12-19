// The letters: r how much of one is here, g seconds since it caught fire (below 0: not yet; 60: the title, which burns
// without end; 70: the artist, which only glows), from -1 up it heats while it is sung), b how bright, over 1 while it is the word
// being sung (1 + 2 x how much), a 1 it falls to ash, 0.5 the next line's, -1 left over from a line or a song that is gone
#include "shaders/common.glsl"
in vec2 v_tex;
flat in vec4 v_time;
flat in vec4 v_rect;
in vec2 v_in;
flat in float v_dim;
out vec4 frag_color;

void main() {
    if (v_time.w > 1.5) {
        // the frame the words changed takes all that stood here (of a line only its own, not the next one's); then it burns up
        vec4 p = stvis_fetch(u_pass_2, ivec2(gl_FragCoord.xy));
        float song = v_tex.y, t = v_tex.x;
        bool mine = t == 0.0 ? song > 0.5 || p.a < 0.25 || p.a > 0.75 : p.a < -0.5;
        if (!mine || p.r < 0.004) discard;
        float nn = stvis_sample_image(u_asset_0, gl_FragCoord.xy / u_resolution.y * 2.3).r;
        float gone = song > 0.5 ? smoothstep(0.15, 0.85, t) : smoothstep(0.0, 0.34, t);
        float c = p.r * smoothstep(0.0, 0.10, nn * 0.9 + 0.1 - gone * 1.1 + 0.0001);
        frag_color = vec4(c, p.g < 0.0 || p.g > 40.0 ? 0.001 : p.g + u_dt, min(p.b, 1.0), -1.0);
        return;
    }
    vec2 d = fwidth(v_tex) * 0.25;
    vec2 e = vec2(d.x, -d.y);
    float c;
    if (v_time.w > 0.5) c = 0.25 * (stvis_sample_image(u_track_text_tex, v_tex + d).r + stvis_sample_image(u_track_text_tex, v_tex - d).r + stvis_sample_image(u_track_text_tex, v_tex + e).r + stvis_sample_image(u_track_text_tex, v_tex - e).r);
    else c = 0.25 * (stvis_sample_image(u_lyrics_tex, v_tex + d).r + stvis_sample_image(u_lyrics_tex, v_tex - d).r + stvis_sample_image(u_lyrics_tex, v_tex + e).r + stvis_sample_image(u_lyrics_tex, v_tex - e).r);
    vec3 n = stvis_sample_image(u_asset_0, gl_FragCoord.xy / u_resolution.y * 2.3).rgb;
    if (v_time.w > 0.5) {
        c *= smoothstep(0.0, 0.12, v_dim * 1.12 - n.r);
        frag_color = vec4(c, v_time.x < 0.5 ? 60.0 : 70.0, v_dim, 0.0);
        return;
    }
    // sung, it glows in the direction it is read; it catches fire only once it is sung, so it can be read. Ragged both times
    float x = clamp(v_in.x * 0.5 + 0.5, 0.0, 1.0);
    if (u_lyric_words > 1.5 && stvis_lyric_word(0, 1).rect.x < stvis_lyric_word(0, 0).rect.x
        && abs(stvis_lyric_word(0, 1).rect.y - stvis_lyric_word(0, 0).rect.y) < 0.02) x = 1.0 - x;
    float len = clamp(v_time.y - v_time.x, 0.08, 1.2);
    float hot = smoothstep(0.0, 0.10, u_track_pos - v_time.x - x * len * 0.7 + 0.05);
    float age = u_track_pos - (max(v_time.y, v_time.x + 0.22) + x * 0.10 + n.g * 0.12);
    float sung = smoothstep(v_time.x - 0.12, v_time.x, u_track_pos) * (1.0 - smoothstep(v_time.y + 0.06, v_time.y + 0.22, u_track_pos));
    float fall = clamp((u_track_pos - v_time.z) / 0.28, 0.0, 1.0);
    c *= smoothstep(0.0, 0.10, n.r * 0.9 + 0.1 - fall * 1.1 + 0.0001);
    // just back from a pause: what was sung before it, or is about to go, does not come back over the cover
    if (u_is_playing > 0.5 && v_time.y < u_track_pos - u_event_times.x + 0.35) c = 0.0;
    frag_color = vec4(c, age > 0.0 ? min(age, 30.0) : -1.0 + 0.9 * hot, sung > 0.0 ? 1.0 + 2.0 * sung : v_dim,
                      v_time.x > 9.0e5 ? 0.5 : fall > 0.0 && fall < 1.0 ? 1.0 : 0.0);
}
