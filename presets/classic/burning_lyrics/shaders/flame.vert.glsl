// What is one for the whole picture, read once and not at every pixel
out vec2 v_uv;
flat out vec4 v_song; // the song's accent; the way it burns

void main() {
    v_uv = vec2((gl_VertexIndex << 1) & 2, gl_VertexIndex & 2);
    v_song = vec4(stvis_fetch(u_vpass_2, ivec2(4, 0)).rgb, stvis_fetch(u_vpass_2, ivec2(9, 0)).z);
    gl_Position = vec4(v_uv * 2.0 - 1.0, 0.0, 1.0);
}
