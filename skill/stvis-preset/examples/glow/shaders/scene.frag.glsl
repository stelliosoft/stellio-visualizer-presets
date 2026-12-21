// Four soft lights in a dark room, each with its own part of the spectrum, seen through haze.
// Drawn at a quarter of the screen's size: all of it is soft, so a phone does a sixteenth of the work
in vec2 v_uv;
out vec4 frag_color;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void main() {
    float aspect = u_resolution.x / u_resolution.y, still = u_reduce_motion > 0.5 ? 0.25 : 1.0;
    vec2 p = (v_uv - 0.5) * vec2(aspect, 1.0);
    vec3 c = mix(vec3(0.004, 0.005, 0.010), vec3(0.012, 0.014, 0.028), v_uv.y); // linear light
    for (int i = 0; i < 4; i++) {
        vec4 s = stvis_fetch(u_pass_0, ivec2(i, 0));
        float big = stvis_fetch(u_pass_0, ivec2(8 + i, 0)).x;  // the chorus opens the light, a calm part draws it in
        float push = s.x * stvis_param(0), a = s.w * still + float(i) * 1.9;
        // low sounds: large, low and slow; high sounds: small, high and quick
        vec2 at = vec2(0.34 * aspect * sin(a * (0.7 + 0.2 * float(i))), -0.28 + 0.2 * float(i) + 0.05 * cos(a));
        float size = (0.30 - 0.06 * float(i)) * (0.85 + 0.35 * big + 0.35 * push);
        float d = length(p - at) / size;
        c += stvis_fetch(u_pass_0, ivec2(4 + i, 0)).rgb * (0.05 + 0.30 * push) * (0.6 + 0.8 * big) * (exp(-d * d * 2.5) + 0.18 / (1.0 + 6.0 * d * d)); // a core and its haze
    }
    c *= 1.0 - 0.55 * dot(p, p);                       // darker corners hold the eye in
    c = 1.0 - exp(-c * 1.3);                           // bright light rolls off, never clips
    c = pow(c, vec3(1.0 / 2.2));                       // linear to the screen
    frag_color = vec4(c + (hash(gl_FragCoord.xy + u_frame) - 0.5) / 255.0, 1.0); // half a step of noise: no banding
}
