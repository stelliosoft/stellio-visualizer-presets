// The letters: r how much of one is here, g seconds since it was sung (below 0: not yet; 60: the title; 70: the artist), from
// -1 up it freezes while it is sung, b how bright, over 1 while it is the word being sung (1 + 2 x how much), a 1 the wind takes
// it, 0.5 the next line's, 0.6 (0.1 of the sung line) it gathers out of flakes, -1 left over from a line or a song that is gone
#include "shaders/common.glsl"
in vec2 v_tex;
flat in vec4 v_time;
flat in vec4 v_rect;
in vec2 v_in;
flat in float v_dim;
flat in vec4 v_air;
out vec4 frag_color;

void main() {
    vec2 g = gl_FragCoord.xy / u_resolution.y;
    if (v_time.w > 1.5) {
        // the frame the words changed takes all that stood here (of a line only its own, not the next one's); then the wind has it
        float song = v_tex.y, t = v_tex.x;
        vec3 nn = stvis_sample_image(u_asset_0, g * 5.0).rgb;
        vec2 from = v_in * 0.5 + 0.5 - v_air.yz * vec2(1.0 / aspect(), 1.0) * u_dt * (t > 0.0 ? 0.05 + 0.75 * nn.g * nn.g : 0.0);
        vec4 p = t > 0.0 ? stvis_sample_target(u_pass_2, from) : stvis_fetch(u_pass_2, ivec2(gl_FragCoord.xy));
        bool mine = t == 0.0 ? song > 0.5 || p.a < 0.25 || p.a > 0.75 : p.a < -0.5;
        if (!mine || p.r < 0.004) discard;
        float gone = song > 0.5 ? smoothstep(0.10, 0.80, t) : smoothstep(0.0, 0.40, t);
        float c = p.r * smoothstep(0.0, 0.10, nn.r * 0.9 + 0.1 - gone * 1.1 + 0.0001);
        frag_color = vec4(c, p.g < 0.0 || p.g > 40.0 ? 0.001 : p.g + u_dt, min(p.b, 1.0), -1.0);
        return;
    }
    vec2 d = fwidth(v_tex) * 0.25, e = vec2(d.x, -d.y);
    vec3 n = stvis_sample_image(u_asset_0, g * 2.3).rgb;
    float x = clamp(v_in.x * 0.5 + 0.5, 0.0, 1.0);
    // taken by the wind: the side it blows from goes first, grain by grain, the far grains fastest
    float fall = v_time.w > 0.5 ? 0.0 : clamp((u_track_pos - v_time.z) / 0.42, 0.0, 1.0);
    float turn = clamp(fall * 1.7 - 0.7 * (v_air.y > 0.0 ? x : 1.0 - x), 0.0, 1.0), loose = max(v_air.x, fall);
    vec2 at = v_in;
    float keep = 1.0;
    if (loose > 0.0) {
        vec3 grain = stvis_sample_image(u_asset_0, g * 11.0 + 0.37).rgb;
        vec2 fly = (grain.rg - 0.5) * 1.6 * loose + v_air.yz * (fall > 0.0 ? turn * (0.15 + 2.2 * grain.b * grain.b) : -v_air.x * 1.3 * grain.b * grain.b);
        at -= fly * vec2(v_air.w, 1.0) * 1.1;
        keep = smoothstep(0.0, 0.16, grain.r * 0.8 + n.r * 0.3 + 0.06 - (fall > 0.0 ? turn * 1.15 : v_air.x * 0.62));
    }
    float c = 0.0;
    if (max(abs(at.x), abs(at.y)) < 1.03) {
        vec2 tex = v_rect.xy + (at * 0.5 + 0.5) * v_rect.zw;
        if (v_time.w > 0.5) c = 0.25 * (stvis_sample_image(u_track_text_tex, tex + d).r + stvis_sample_image(u_track_text_tex, tex - d).r + stvis_sample_image(u_track_text_tex, tex + e).r + stvis_sample_image(u_track_text_tex, tex - e).r);
        else c = 0.25 * (stvis_sample_image(u_lyrics_tex, tex + d).r + stvis_sample_image(u_lyrics_tex, tex - d).r + stvis_sample_image(u_lyrics_tex, tex + e).r + stvis_sample_image(u_lyrics_tex, tex - e).r);
    }
    if (v_time.w > 0.5) {
        c *= smoothstep(0.0, 0.12, v_dim * 1.12 - n.r);
        frag_color = vec4(c, v_time.x < 0.5 ? 60.0 : 70.0, v_dim, 0.0);
        return;
    }
    c *= keep;
    if (loose > 0.0 && c < 0.004) discard; // its wide quad lies over its neighbours
    // sung, it freezes in the direction it is read
    if (u_lyric_words > 1.5 && stvis_lyric_word(0, 1).rect.x < stvis_lyric_word(0, 0).rect.x
        && abs(stvis_lyric_word(0, 1).rect.y - stvis_lyric_word(0, 0).rect.y) < 0.02) x = 1.0 - x;
    float len = clamp(v_time.y - v_time.x, 0.08, 1.2);
    float hot = smoothstep(0.0, 0.14, u_track_pos - v_time.x - x * len * 0.7 + 0.05 - 0.05 * n.r);
    float age = u_track_pos - (max(v_time.y, v_time.x + 0.22) + x * 0.10 + n.g * 0.12);
    float sung = smoothstep(v_time.x - 0.12, v_time.x, u_track_pos) * (1.0 - smoothstep(v_time.y + 0.06, v_time.y + 0.30, u_track_pos));
    // just back from a pause: what was sung before it, or is about to go, does not come back over the cover
    if (u_is_playing > 0.5 && v_time.y < u_track_pos - u_event_times.x + 0.35) c = 0.0;
    bool next = v_time.x > 9.0e5;
    frag_color = vec4(c, age > 0.0 ? min(age, 30.0) : -1.0 + 0.9 * hot, sung > 0.0 ? 1.0 + 2.0 * sung : v_dim,
                      v_air.x > 0.0 ? (next ? 0.6 : 0.1) : next ? 0.5 : fall > 0.0 && fall < 1.0 ? 1.0 : 0.0);
}
