// What is one for the whole picture, read once and not at every pixel
#include "shaders/common.glsl"
out vec2 v_uv;
out vec2 v_cq;
flat out vec4 v_push;  // the push of the bass, the mids, the highs; how big the song is now
flat out vec4 v_song;  // how far the cover is free, the new one over the old, the colour it burns in, playing
flat out vec4 v_peak;  // the bands' peaks
flat out float v_way;
flat out vec4 v_from;  // `reveal_way`

vec4 S(int i) { return stvis_fetch(u_vpass_3, ivec2(i, 0)); }

void main() {
    v_uv = vec2((gl_VertexIndex << 1) & 2, gl_VertexIndex & 2);
    v_cq = cover_uv(v_uv);
    v_push = vec4(S(0).x, S(2).x, S(3).x, S(5).x);
    v_song = vec4(S(6).xy, S(7).x, S(8).z);
    v_peak = vec4(S(0).z, S(1).z, S(2).z, S(3).z);
    v_way = S(9).z;
    v_from = reveal_way();
    gl_Position = vec4(v_uv * 2.0 - 1.0, 0.0, 1.0);
}
