// Three squares side by side: the cover now; the one before it, kept from the frame the song changed; the cover now, blurred,
// dark, as it shows through frost. Colours by their shape (a round cover has clear corners)
#include "shaders/common.glsl"
in vec2 v_uv;
out vec4 frag_color;

void main() {
    ivec2 at = ivec2(gl_FragCoord.xy);
    bool fresh = stvis_fetch(u_pass_1, ivec2(6, 0)).z == 0.0;
    vec4 t = vec4(0.0);
    vec2 q = vec2(fract(v_uv.x * 3.0), v_uv.y);
    if (at.x < 256) { t = stvis_sample_image(u_cover_tex, q); t.rgb *= t.a; }
    else if (at.x < 512) t = u_frame < 1.0 ? vec4(0.0) : stvis_fetch(u_pass_0, fresh ? at - ivec2(256, 0) : at);
    else if (u_frame > 1.0 && u_event_times.y > 2.5 && (((at.y >> 1) ^ int(u_frame)) & 15) != 0) t = stvis_fetch(u_pass_0, at); // a sixteenth of the rows a frame, by twos as a GPU shades: a blur is dear
    else {
        // a new song's cover comes over the old one's, few reads a frame, each on a turned spiral
        bool coming = u_frame > 1.0 && u_event_times.y < 2.5;
        int n = coming ? 8 : 22;
        float sum = 0.0, seen = 0.0, turn = coming ? mod(u_frame, 64.0) * 1.7 : 0.0;
        for (int i = 0; i < n; i++) { // on a spiral: soft with few reads
            float r = sqrt((float(i) + 0.5) / float(n)), a = float(i) * 2.39996 + turn, w = exp(-r * r * 2.0);
            vec2 p = q + 0.085 * r * vec2(cos(a), sin(a));
            vec4 c = stvis_sample_image(u_cover_tex, clamp(p, 0.0, 1.0));
            vec2 in_ = step(vec2(0.0), min(p, 1.0 - p));
            t += vec4(c.rgb * c.a, c.a * in_.x * in_.y) * w; sum += w; seen += c.a * w;
        }
        t.a /= sum;
        // dimmed as the pane shows it, and as the screen does: a power for every pixel of a phone is dear. A light cover is
        // no lighter than the words on it
        vec3 dim = t.rgb / max(seen, 0.02);
        dim *= dim;
        dim = mix(dim, vec3(0.26, 0.58, 1.25) * dot(dim, vec3(0.25, 0.6, 0.15)), 0.85); // seen through ice
        t.rgb = shown(dim / (1.0 + 2.6 * dot(dim, vec3(0.2, 0.7, 0.1))) * 0.15 + vec3(0.0002, 0.0010, 0.0040));
        if (coming) t = mix(stvis_fetch(u_pass_0, at), t, 1.0 - exp(-clamp(u_dt, 0.001, 0.05) * 4.0));
    }
    if (fresh && at.x >= 256 && at.x < 512 && at.y == 0) t.a = stvis_fetch(u_pass_0, ivec2(at.x - 256, 1)).a; // row 0 there begins with the numbers below
    // for `words`, which has no read left for the state: how far the cover is free, in two texels, and its ice
    if (at.y == 0 && at.x < 3) {
        float cov = stvis_fetch(u_pass_1, ivec2(6, 0)).x * 255.0;
        t.a = at.x == 0 ? floor(cov) / 255.0 : at.x == 1 ? fract(cov) : stvis_fetch(u_pass_1, ivec2(7, 0)).x;
    }
    frag_color = t;
}
