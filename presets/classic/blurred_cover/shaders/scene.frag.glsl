// The blurred cover, at an eighth of the screen's size (it has no detail to lose), stirred slowly, bent by six bands of the spectrum
// (each its own part of it) and breathing with the beat
in vec2 v_uv;
out vec4 frag_color;

vec2 mirror(vec2 uv) {
    vec2 m = mod(uv, 2.0);
    return mix(m, 2.0 - m, step(vec2(1.0), m));
}

// smooth (b-spline) upscale: no creases between the small picture's texels
vec3 soft_sample(vec2 uv) {
    vec2 t = uv * 48.0 - 0.5;
    vec2 f = fract(t);
    vec2 c = t - f;
    vec2 f2 = f * f;
    vec2 f3 = f2 * f;
    vec2 w0 = (1.0 - 3.0 * f + 3.0 * f2 - f3) / 6.0;
    vec2 w1 = (4.0 - 6.0 * f2 + 3.0 * f3) / 6.0;
    vec2 w3 = f3 / 6.0;
    vec2 w2 = 1.0 - w0 - w1 - w3;
    vec2 g0 = w0 + w1;
    vec2 g1 = w2 + w3;
    vec2 a = (c - 0.5 + w1 / g0) / 48.0;
    vec2 b = (c + 1.5 + w3 / g1) / 48.0;
    return g0.y * (g0.x * stvis_sample_target(u_pass_0, a).rgb + g1.x * stvis_sample_target(u_pass_0, vec2(b.x, a.y)).rgb)
         + g1.y * (g0.x * stvis_sample_target(u_pass_0, vec2(a.x, b.y)).rgb + g1.x * stvis_sample_target(u_pass_0, b).rgb);
}

void main() {
    vec2 res = max(u_resolution, vec2(1.0));
    float aspect = res.x / res.y;
    float short_side = min(res.x, res.y);
    vec2 ext = res / short_side;                 // half the screen in p's units
    vec2 p = (v_uv * 2.0 - 1.0) * ext;           // short side spans -1..1

    vec4 flow = stvis_fetch(u_pass_1, ivec2(6, 0));
    float calm = mix(1.0, 0.3, clamp(u_reduce_motion, 0.0, 1.0));
    float move = clamp(stvis_param(0), 0.0, 2.0) * calm;
    float beat = stvis_fetch(u_pass_1, ivec2(7, 0)).x * clamp(stvis_param(1), 0.0, 2.0) * calm;
    float sway = stvis_fetch(u_pass_1, ivec2(8, 0)).x * clamp(stvis_param(1), 0.0, 2.0) * calm;
    float ph = flow.x;

    // the slow stir: two wide eddies turning against each other, so the picture never comes back to the same place
    vec2 e1 = vec2(0.45 * sin(ph * 0.31), 0.5 + 0.3 * cos(ph * 0.23)) * ext;
    vec2 e2 = vec2(-0.40 * cos(ph * 0.27), -0.5 + 0.3 * sin(ph * 0.35)) * ext;
    vec2 d1 = p - e1;
    vec2 d2 = p - e2;
    vec2 shift = 0.55 * sin(ph * 0.47) * vec2(-d1.y, d1.x) * exp(-dot(d1, d1) / 0.9)
               - 0.55 * sin(ph * 0.39 + 1.0) * vec2(-d2.y, d2.x) * exp(-dot(d2, d2) / 0.9)
               + 0.16 * vec2(sin(ph * 0.53 + p.y * 1.3), cos(ph * 0.41 + p.x * 1.5));

    // each band has its own part of the picture and its own way to move it; the slopes it raises catch a soft light
    float light = 0.0;
    for (int i = 0; i < 6; i++) {
        float v = stvis_fetch(u_pass_1, ivec2(i, 0)).x;
        float fi = float(i);
        float side = mod(fi, 2.0) < 0.5 ? -1.0 : 1.0;
        vec2 at = vec2(side * 0.45, mix(-0.78, 0.78, fi / 5.0)) * ext
                + 0.14 * vec2(sin(ph * 0.5 + fi * 2.1), cos(ph * 0.4 + fi * 1.3));
        vec2 d = p - at;
        float r2 = i < 2 ? 0.42 : (i < 4 ? 0.30 : 0.36);
        float g = exp(-dot(d, d) / r2);
        if (i < 2) shift += g * v * 0.48 * d;                                    // lows swell
        else if (i < 4) shift += g * v * (0.44 * side * vec2(-d.y, d.x) + vec2(0.13 * side, 0.0));   // mids twist
        else shift += g * v * vec2(0.12 * side, 0.30);                                 // highs lift
        light += (i < 4 ? 1.0 : 1.9) * g * v * (0.33 + 0.80 * dot(d, vec2(-0.5, 0.85)));
    }

    // the beat: the whole picture breathes out from just under its middle, and leans to the other side each time
    shift += 0.125 * beat * (p - vec2(0.0, -0.25 * ext.y));
    shift.x += 0.07 * sway;

    // the cover fills the screen, centre-cropped; mirrored past its edges
    vec2 q = (p - shift * move) / ext * 0.5;
    float ca = u_cover_aspect > 0.01 ? u_cover_aspect : 1.0;
    if (u_has_cover < 0.5) ca = 1.0;
    if (aspect > ca) q.y *= ca / aspect;
    else q.x *= aspect / ca;
    vec3 col = max(soft_sample(mirror(q * 0.92 + 0.5)), vec3(0.0));

    float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
    col = max(mix(vec3(luma), col, 1.15), vec3(0.0));
    float bright = clamp(stvis_param(3), 0.4, 1.6);
    float top = smoothstep(0.45, 1.0, v_uv.y);
    col *= flow.w * bright * mix(1.0, 0.66, top);
    col *= 1.0 + clamp(light, -0.5, 0.8) * min(move, 1.5) + 0.26 * beat;
    col *= 1.0 - 0.22 * smoothstep(0.5, 1.5, length(p / ext));
    // a ceiling for the luminance, lower at the top: white text keeps 4.5:1 there on any cover, 4:1 below
    luma = max(dot(col, vec3(0.2126, 0.7152, 0.0722)), 0.0);
    float cap = mix(0.20, 0.14, top) * bright;
    float k = luma / cap;
    col /= pow(1.0 + k * k * k, 1.0 / 3.0);

    // the last pass enlarges it: stored as shown on screen, with half a step of grain so 8 bits are enough
    float grain = fract(52.9829189 * fract(dot(gl_FragCoord.xy + 5.588238 * mod(u_frame, 64.0), vec2(0.06711056, 0.00583715))));
    frag_color = vec4(pow(col, vec3(1.0 / 2.2)) + (grain - 0.5) / 255.0, 1.0);
}
