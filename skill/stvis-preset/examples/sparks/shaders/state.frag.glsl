// x: how hard the bellows blow, quick up and slow down; y: the distance risen, so a speed change never makes a jump
in vec2 v_uv;
out vec4 frag_color;

void main() {
    vec4 p = u_frame < 1.0 ? vec4(0.0) : stvis_fetch(u_pass_0, ivec2(0));
    float dt = clamp(u_dt, 0.001, 0.05), want = u_bass * u_is_playing;
    float blow = mix(p.x, want, 1.0 - exp(-dt / (want > p.x ? 0.05 : 0.5)));
    frag_color = vec4(blow, p.y + dt * (0.04 + 0.16 * blow), 0.0, 0.0);
}
