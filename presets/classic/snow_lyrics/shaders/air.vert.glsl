#include "shaders/common.glsl"
out vec2 v_uv;
out vec2 v_near; // both within 1: where a word can be
flat out vec4 v_song; // the ice's colour; how big the song is
flat out vec2 v_drift; // how far the haze has travelled

void main() {
    v_uv = vec2((gl_VertexIndex << 1) & 2, gl_VertexIndex & 2);
    vec4 r = busy_box();
    v_near = (v_uv * 2.0 - r.xy - r.zw) / (r.zw - r.xy);
    v_song = vec4(ice(stvis_fetch(u_vpass_3, ivec2(4, 0)).rgb, 1.0), stvis_fetch(u_vpass_3, ivec2(5, 0)).x);
    v_drift = vec2(-side(), 0.12) * (stvis_fetch(u_vpass_3, ivec2(1, 0)).w * 0.07);
    gl_Position = vec4(v_uv * 2.0 - 1.0, 0.0, 1.0);
}
