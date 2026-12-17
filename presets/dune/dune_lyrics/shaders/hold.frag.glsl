// The line that just left: on the frame the lyric texture changes, last frame's copy is frozen here.
in vec2 v_uv;
out vec4 frag_color;

void main() {
    float age = stvis_fetch(u_pass_0, ivec2(0, 0)).r;
    frag_color = age < 1e-4 ? stvis_sample_target(u_pass_1, v_uv) : stvis_sample_target(u_pass_2, v_uv);
}
