// One weight per state, each easing to its goal, so no change of state ever snaps:
//   x playing: 0 the cover is whole, 1 it flies   y the distance flown   z the bass, quick up and slow down
//   w a new track: 1 as it starts, gone in a second
// The second texel: the accent colour, eased too
in vec2 v_uv;
out vec4 frag_color;

float ease(float from, float goal, float seconds) { return mix(from, goal, 1.0 - exp(-clamp(u_dt, 0.001, 0.05) / seconds)); }

void main() {
    if (gl_FragCoord.x > 1.0) {
        vec3 was = u_frame < 1.0 ? u_palette_accent.rgb : stvis_fetch(u_pass_0, ivec2(1, 0)).rgb;
        frag_color = vec4(ease(was.r, u_palette_accent.r, 0.5), ease(was.g, u_palette_accent.g, 0.5), ease(was.b, u_palette_accent.b, 0.5), 1.0);
        return;
    }
    vec4 p = u_frame < 1.0 ? vec4(u_is_playing, 0.0, 0.0, 0.0) : stvis_fetch(u_pass_0, ivec2(0));
    float bass = u_bass * u_is_playing;
    frag_color = vec4(ease(p.x, u_is_playing, 0.45), p.y + u_dt * p.x * (0.06 + 0.25 * p.z),
                      ease(p.z, bass, bass > p.z ? 0.04 : 0.35), exp(-u_event_times.y * 3.0));
}
