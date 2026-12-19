layout(location=0) in vec2 a_quad_pos;
layout(location=1) in vec4 a_inst_0;   // particles[i].pos: xyz, brightness (sparks: life)
layout(location=2) in vec4 a_inst_1;   // particles[i].vel: xyz, layer + colour key

out vec2 v_uv;     // x along the streak (-1 tail .. 1 head), y across
out vec4 v_color;

vec3 hsv(float h, float s, float v) {
    vec3 k = clamp(abs(fract(h + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
    return v * mix(vec3(1.0), k, s);
}

// k walks each palette's loop; Neon (and Cover, without one): green -> cyan -> blue -> violet -> magenta and back
vec3 palette(float k, int mode) {
    float w = 0.5 - 0.5 * cos(6.2831853 * k);
    if (mode == 2) return hsv(0.97 + 0.15 * w, 0.95 - 0.2 * w * w, 1.0);   // Ember: crimson -> orange -> gold
    if (mode == 3) return hsv(0.48 + 0.18 * w, 0.95 - 0.45 * w * w, 1.0);  // Ice: teal -> azure -> pale blue
    return hsv(0.30 + 0.58 * w, 1.0, 1.0);
}

vec3 cam(vec3 p, float az, float el) {
    float ca = cos(az), sa = sin(az);
    p = vec3(ca * p.x + sa * p.z, p.y, -sa * p.x + ca * p.z);
    float ce = cos(el), se = sin(el);
    return vec3(p.x, ce * p.y - se * p.z, se * p.y + ce * p.z);    // ring normal (y) tilts towards the camera
}

void main() {
    vec3 p = a_inst_0.xyz;
    vec3 vel = a_inst_1.xyz;
    int layer = int(a_inst_1.w);
    float key = fract(a_inst_1.w);
    float low = 0.6 * stvis_fetch(u_vpass_0, ivec2(0, 0)).x;
    // Levels arrive over their own peak (~1.0 on kicks): their coefficients keep the raw range this look was tuned on
    float drop = smoothstep(0.90, 1.0, u_energy);

    // Camera: slow orbit, elevation swinging round three-quarter view, a little nearer as the bass is louder
    float az = u_time * 0.09;
    float el = 1.08 + 0.22 * sin(u_time * 0.13);
    float D = 3.2;
    float S = 0.64 * (1.0 + 0.04 * low + 0.04 * drop);
    float tau = layer == 3 ? 0.07 : 0.045;                            // streak = distance moved in tau s
    vec3 ch = cam(p, az, el);
    vec3 ct = cam(p - vel * tau, az, el);
    float dh = max(D - ch.z, 0.4);
    float dtl = max(D - ct.z, 0.4);
    vec2 sh = ch.xy * (D / dh) * S;                                   // short-side units: 1 = half the short side
    vec2 st = ct.xy * (D / dtl) * S;

    vec2 sv = sh - st;
    float len = length(sv);
    vec2 dir = len > 1e-5 ? sv / len : vec2(1.0, 0.0);
    len = min(len, 0.22);
    float w = 0.0042 * (D / dh);
    float wide = max(1.5 / (min(u_resolution.x, u_resolution.y) * w), 1.0);   // at least 1.5 px across, or a streak breaks into dots
    w *= wide;
    vec2 c = sh - dir * len * 0.5;
    vec2 q = c + dir * a_quad_pos.x * (len * 0.5 + w) + vec2(-dir.y, dir.x) * a_quad_pos.y * w;

    vec2 fit = u_resolution.x < u_resolution.y ? vec2(1.0, u_resolution.x / u_resolution.y)
                                               : vec2(u_resolution.y / u_resolution.x, 1.0);
    gl_Position = vec4(q * fit, 0.0, 1.0);

    // Colour: the ring's hue swings magenta (calm) -> cyan/green (drop); the shell and galaxy sit off it
    int mode = int(stvis_param(1) + 0.5);
    float hk = 0.50 - 0.36 * drop + 0.04 * sin(u_time * 0.21);
    float spread = 1.0 / (1.0 + len * wide / (w * 5.0));                   // long streaks spread their light
    float depth_fade = smoothstep(0.5, 1.2, dh) * clamp(1.9 - 0.3 * dh, 0.4, 1.4);   // near = brighter
    vec3 col;
    float I;
    if (layer == 0) {
        col = palette(hk + 0.06 * key, mode);
        I = 0.34 * a_inst_0.w * (0.35 + 0.43 * u_bass + 1.2 * low);
        col = mix(col, vec3(1.0), 0.25 * low * key);
    } else if (layer == 1) {
        col = palette(hk + 0.30 + 0.25 * key, mode);
        I = 0.12 * a_inst_0.w * (0.6 + 0.22 * u_energy);
        I *= 0.3 + 0.7 * smoothstep(0.25, 0.42, length(sh) / S);        // keep the core dark
    } else if (layer == 2) {
        col = palette(hk + 0.62 + 0.35 * key, mode);
        I = 0.20 * a_inst_0.w * (0.5 + 0.19 * u_energy + 0.6 * low);
    } else {
        float life = clamp(a_inst_0.w / 0.35, 0.0, 1.0);
        float sp = length(vel);
        col = mix(palette(hk + 0.12 + 0.3 * key, mode), vec3(1.0), clamp(sp * 0.15 - 0.1, 0.0, 0.3));
        I = 0.19 * life * clamp(sp * 0.6, 0.05, 2.0);
    }
    if (mode == 0) {
        // Cover: the accent, the ring and sparks light, the shell mid, the galaxy's arms deep
        vec4 ac = stvis_fetch(u_vpass_0, ivec2(1, 0));
        float f = layer == 0 ? 0.52 + 0.30 * key : (layer == 1 ? 0.34 + 0.20 * key : (layer == 2 ? 0.40 + 0.22 * key : 0.75));
        col = mix(col, stvis_fetch(u_vpass_0, ivec2(2 + int(clamp(f + 0.25 * low * (layer == 0 ? key : 0.0), 0.0, 1.0) * 63.0 + 0.5), 0)).rgb, ac.a);
    }
    // a lower tier draws 65, 35 or 20% of the particles: each brighter, so the picture keeps its light
    float fewer = u_quality < 0.5 ? 1.0 : (u_quality < 1.5 ? 1.5 : (u_quality < 2.5 ? 2.6 : 4.0));
    v_color = vec4(col * I * fewer / wide * spread * depth_fade, 1.0);
    v_uv = a_quad_pos;
}
