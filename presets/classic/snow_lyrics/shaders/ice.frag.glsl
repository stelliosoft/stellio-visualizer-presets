// The lit snow at the foot of the screen, and the ice crystals on the letters
#include "shaders/common.glsl"
in vec2 v_uv;
in vec2 v_at;
in vec2 v_lie;
flat in mediump vec4 v_c;
out mediump vec4 frag_color;

// light from the upper left: d below the crest, in screen heights
mediump vec3 snow(float d, mediump float lie, mediump vec3 n, mediump float far) {
    mediump float lit = clamp(0.52 + lie * 0.9 + (n.r - 0.5) * 0.55, 0.0, 1.0), top = exp(-d / 0.007), deep = smoothstep(0.0, 0.15, d);
    mediump vec3 c = mix(vec3(0.16, 0.30, 0.52), vec3(0.76, 0.89, 1.0), lit * (1.0 - 0.75 * deep)) * mix(1.0, 0.36, deep);
    return (c + vec3(0.30, 0.32, 0.32) * top * (0.4 + 0.6 * lit)) * mix(vec3(1.0), vec3(0.26, 0.38, 0.62), far);
}

void main() {
    if (v_c.w < 0.0) {
        float a = aspect();
        vec2 q = v_uv * vec2(a, 1.0), d = v_at - v_uv.y;
        mediump vec3 n = stvis_sample_image(u_asset_0, vec2(q.x * 1.1 + v_uv.y * 0.8, d.y * 5.0) + u_track_seed).rgb, m = stvis_sample_image(u_asset_0, q * 5.3).rgb;
        n.r = mix(n.r, m.g, 0.35);
        d += (m.r - 0.5) * 0.0035;
        float w = 0.7 / u_screen_res.y;
        mediump float near = smoothstep(-w, w, d.y), on = max(near, smoothstep(-w, w, d.x));
        mediump vec3 c = mix(snow(max(d.x, 0.0), v_lie.x, n.gbr, 1.0), snow(max(d.y, 0.0), v_lie.y, n, 0.0), near);
        c += (1.0 - c) * v_c.rgb;
        // grains that catch the light, each for a moment
        mediump float g = fract(m.b * 37.0 + 0.23 * u_track_pos);
        c += smoothstep(0.66, 0.76, m.r) * smoothstep(0.93, 1.0, g) * mix(0.35, 0.8, near);
        // what the wind lifts off the crest
        mediump float blown = exp(-max(-max(d.x, d.y), 0.0) / 0.009) * smoothstep(0.35, 0.75, n.g) * 0.40;
        frag_color = mix(vec4(vec3(0.55, 0.72, 0.95) * blown, blown), vec4(c, 1.0), on);
        return;
    }
    mediump vec3 t = stvis_sample_image(u_asset_2, v_at).rgb;
    mediump float on = t.g * (1.0 - smoothstep(v_c.w - 0.08, v_c.w, t.b)) * (1.0 - smoothstep(0.25, 0.6, stvis_sample_target(u_pass_0, v_uv).r));
    mediump float tip = smoothstep(v_c.w - 0.30, v_c.w, t.b) * smoothstep(1.09, 0.8, v_c.w); // it glows where it is growing
    mediump vec3 c = v_c.rgb * (vec3(0.05, 0.22, 0.42) + vec3(0.75, 1.0, 1.05) * t.r * t.r) + smoothstep(0.62, 0.95, t.r) * 0.9 * v_c.g + tip * 0.6;
    frag_color = vec4(c * on * 1.35, on * 0.8);
}
