// Where the lens is under the surface: the water's colour, light shafts, motes, and the cover hanging in it. The waterline between.
// Then the picture's tones
#include "shaders/quad_in.glsl"
vec4 sea_at(vec2 px) { return stvis_sample_target(u_pass_1, px / SEA); }
vec4 scene_at(vec2 u) { return stvis_sample_target(u_pass_0, clamp(u, 0.001, 0.999)); }
#include "shaders/cover.glsl"
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
vec3 drop(vec2 p, int c) { // height and drift, blended here: the sampler's own steps would show on the waterline
    vec2 at = sea_px(p, c) + vec2(0.0, G) - 0.5, i = floor(at), f = at - i;
    return mix(mix(sea_at(i + 0.5), sea_at(i + vec2(1.5, 0.5)), f.x), mix(sea_at(i + vec2(0.5, 1.5)), sea_at(i + 1.5), f.x), f.y).xyz;
}
float water_over(vec2 p) { // the surface's height at a place
    vec2 q = p;
    for (int i = 0; i < 3; i++) q = p - drop(q, 0).yz - drop(q, 1).yz;
    return drop(q, 0).x + drop(q, 1).x;
}
void show(vec3 c) { // tones, corners, a grain that hides the sky's steps
    c *= 1.15;
    vec3 x = sqrt(clamp(c * (2.51 * c + 0.03) / (c * (2.43 * c + 0.59) + 0.14), 0.0, 1.0));
    vec2 e = (v_uv - 0.5) * vec2(0.8, 0.9);
    x *= (1.12 - 0.12 * x) * (1.0 - 0.75 * dot(e, e));
    frag_color = vec4(x + (fract(52.9829 * fract(dot(gl_FragCoord.xy + fract(u_time * 1.7) * 97.0, vec2(0.06711, 0.00584)))) - 0.5) / 160.0, 1.0);
}
void main() {
    if (v_c1.w > v_c3.w + 1.6 && v_c4.w < 0.01) { show(stvis_sample_target(u_pass_0, v_uv).rgb); return; } // well above, the lens dry
    vec2 t = cam_tan(), s = v_uv * 2.0 - 1.0;
    float aspect = u_screen_res.x / u_screen_res.y;
    mat3 m = unpack();
    vec3 ray = m * vec3(s * t, 1.0), cam = CAM, lens = cam + ray * NEAR, d = normalize(ray);
    vec4 rays = vec4(0.0);
    float over = 9.0;
    if (abs(cam.y - LEVEL) < 1.6) over = lens.y - water_over(lens.xz); else over = cam.y - LEVEL;
    float line = over / NEAR; // in screens, about
    float wet = smoothstep(0.006, -0.006, line);

    vec2 uv = v_uv;
    if (wet > 0.0 || FILM > 0.01) rays = stvis_sample_target(u_pass_3, v_uv);
    float film = FILM * (1.0 - wet) * (1.0 - smoothstep(0.0, 0.7, DIVE));
    if (film > 0.01) { // water running off the glass
        uv += rays.gb * film;
    }
    if (wet > 0.0) uv += wet * 0.0035 * vec2(sin(v_uv.y * 23.0 + u_time * 1.3), cos(v_uv.x * 19.0 * aspect + u_time * 1.1));
    bool at_line = abs(line) < 0.35;
    if (at_line) uv.y += 0.05 * exp(-abs(line) * 26.0) * sign(line);
    vec4 v = scene_at(uv);
    vec3 c = v.rgb;

    if (wet > 0.0) {
        float dist = min(v.a, 400.0), depth = max(LEVEL - cam.y, 0.0), at;
        vec2 q;
        float art = cover_hit(cam, d, q, at);
        vec3 lit = vec3(0.0);
        if (art > 0.0) { // under every wave, so nearer than the surface: lit from above, the waves' light on it
            lit = pow(stvis_sample_image(u_cover_tex, clamp(q, 0.0, 1.0)).rgb, vec3(2.2));
            lit = mix(vec3(lum(lit)), lit, 0.75) * mix(0.22, 0.44, q.y * q.y * (3.0 - 2.0 * q.y)) * (1.0 + 1.2 * caustic(cam + d * at) * smoothstep(0.3, 1.0, q.y));
        }
        vec3 tint = mix(vec3(1.0), TINT, 0.2 * stvis_param(2));
        vec3 through = exp(-dist * vec3(0.150, 0.050, 0.046));
        float to = max(dot(d, normalize(vec3(SUN.x, 0.55, SUN.z))), 0.0);
        vec3 fog = mix(vec3(0.0012, 0.013, 0.026), vec3(0.010, 0.125, 0.130) * tint, smoothstep(-0.75, 0.8, d.y)) + vec3(0.10, 0.17, 0.11) * tint * pow(to, 6.0);
        vec3 w = c * through + fog * (1.0 - through.ggg * 0.9) * exp(-depth * 0.06);
        if (art > 0.0) { // the water between it and the camera; its soft edge mixes the two waters, not the colours before them
            vec3 by = exp(-at * 2.0 * vec3(0.150, 0.050, 0.046));
            w = mix(w, lit * by + fog * (1.0 - by.ggg * 0.9) * exp(-depth * 0.06), art);
        }
        w += vec3(0.13, 0.30, 0.24) * tint * rays.r * 0.15 * (0.08 + pow(to, 3.0));
        for (int k = 0; k < 3; k++) { // motes, and bubbles while it goes under
            float z = 7.0 + 6.0 * float(k);
            vec2 g = vec2(s.x * t.x, s.y * t.y) * z + vec2(cam.x * 0.6, cam.y * 1.1 - CLOCK * 0.12) + float(k) * 17.3, id = floor(g), f = fract(g) - 0.5;
            float h = hash(id + float(k) * 7.0), far = length(f - 0.6 * (vec2(hash(id + 3.1), hash(id + 5.7)) - 0.5));
            w += vec3(0.22, 0.34, 0.30) * tint * step(0.55, h) * smoothstep(0.022, 0.0, far) * 0.25 * (0.4 + to);
        }
        c = mix(c, w, wet);
    }
    if (at_line) { // the meniscus
        float rim = exp(-abs(line) * 95.0), edge = exp(-abs(line) * 30.0);
        c = mix(c, c * 0.35 + vec3(0.10, 0.13, 0.12) * rim, edge * 0.8);
    }
    show(c);
}
