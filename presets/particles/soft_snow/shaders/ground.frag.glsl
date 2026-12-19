// Everything is drawn at half the screen's size: snow is soft, and a phone does a quarter of the work.
// Above the player (u_overlay 1) the ground stays empty (a target clears to opaque black); on its own the preset brings a winter night
in vec2 v_uv;
out vec4 frag_color;

void main() {
    if (u_overlay > 0.5) { frag_color = vec4(0.0); return; }
    vec3 c = mix(vec3(0.030, 0.046, 0.078), vec3(0.004, 0.007, 0.016), smoothstep(0.0, 0.9, v_uv.y));
    vec2 d = (v_uv - vec2(0.7, 0.12)) * vec2(1.0, 1.8);
    c += vec3(0.030, 0.034, 0.045) * exp(-dot(d, d) * 5.0);
    float n = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
    frag_color = vec4(pow(c, vec3(1.0 / 2.2)) + (n - 0.5) / 255.0, 1.0);
}
