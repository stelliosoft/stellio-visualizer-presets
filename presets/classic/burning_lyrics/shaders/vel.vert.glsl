// What is one for the whole picture, read once and not at every pixel
out vec2 v_uv;
flat out vec4 v_push; // the push of the bass, the mids; how big the song is now; the way it burns
flat out float v_turn;

vec4 S(int i) { return stvis_fetch(u_vpass_2, ivec2(i, 0)); }

void main() {
    v_uv = vec2((gl_VertexIndex << 1) & 2, gl_VertexIndex & 2);
    v_push = vec4(S(0).x, S(2).x, S(5).x, S(9).z);
    v_turn = S(0).w;
    gl_Position = vec4(v_uv * 2.0 - 1.0, 0.0, 1.0);
}
