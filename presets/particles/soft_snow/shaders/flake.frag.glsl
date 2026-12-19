in vec2 v_quad;
in vec4 v_look;
in vec2 v_glint;
out vec4 frag_color;

// The flake's own plane: it turns, seen at a slant
vec2 turned(vec2 q, float blur) {
    float c = cos(v_look.z), s = sin(v_look.z);
    q = mat2(c, -s, s, c) * q;
    q.x /= mix(0.74 + 0.26 * abs(cos(v_look.z * 0.8 + v_look.w)), 1.0, blur);
    return q;
}

// Soft light: a heart and six feathered arms, plainer on some; blur melts it towards a round softness
float snow(vec2 q, float blur, float px) {
    float r = length(q), arm = 0.5 + 0.5 * cos(atan(q.y, q.x + 1e-5) * 6.0);
    float lace = mix(0.55, 1.0, fract(v_look.w * 7.31)) * smoothstep(3.0, 6.0, px);
    float star = exp(-r * r * 2.1) * 0.85 + (0.16 + 0.46 * arm) * exp(-r * r * 1.35) * smoothstep(0.2, 0.8, r);
    return mix(mix(exp(-r * r * 1.9), star, lace), exp(-r * r * 1.7), max(blur, 1.0 - smoothstep(2.5, 6.0, px)));
}

// The same flake drawn fine: an arm every 60 degrees with two pairs of twigs
float twigs(vec2 q, float blur, float px) {
    float r = length(q), a = atan(q.y, q.x + 1e-5);
    a = abs(mod(a + 0.5235988, 1.0471976) - 0.5235988);
    vec2 p = r * vec2(cos(a), sin(a));
    float w = 0.055 + 0.03 * blur, soft = max(0.05 + 0.17 * blur, 1.0 / max(px, 1.0)), at = mix(0.40, 0.56, fract(v_look.w * 3.17));
    float d = max(p.y, p.x - 1.2);
    for (int i = 0; i < 2; i++) {
        vec2 o = p - vec2(at + 0.34 * float(i), 0.0), dir = vec2(0.5, 0.8660254);
        float len = 0.42 - 0.14 * float(i), along = clamp(dot(o, dir), 0.0, len);
        d = min(d, length(o - dir * along));
    }
    return 1.0 - smoothstep(w, w + soft * 1.6, d);
}

void main() {
    vec2 q = v_quad * 2.0; // length 1 at the flake's edge
    float px = v_glint.y / 2.0, r = length(q), blur = v_look.y, rim = smoothstep(2.0, 1.6, r);
    vec2 t = turned(q, blur);
    float flake = clamp(snow(t, blur, px) * rim * v_look.x * (1.0 + 0.6 * v_glint.x), 0.0, 1.0);
    // Two layers for two screens. Ice: nearly white on dark, pale blue on white. Ink takes light and gives little:
    // hardly seen on dark, on white it draws the crystal, where light alone would leave a blot
    vec3 ice = vec3(0.78, 0.89, 1.0);
    float fine = exp(-r * r * 2.0) * rim;
    if (px > 3.0) fine = mix(fine, twigs(t, blur, px) * rim, smoothstep(3.0, 6.0, px));
    float ink = 0.36 * fine * min(v_look.x * 1.2, 1.0) * (1.0 - 0.45 * blur) * (1.0 - flake);
    float glint = min(v_glint.x, 1.2) * (exp(-r * r * 5.0) * 0.5 + exp(-r * r * 0.8) * 0.28) * rim * (1.0 - flake);
    vec3 c = ice * flake + vec3(0.06, 0.28, 0.66) * ink + vec3(0.97, 0.98, 1.0) * glint;
    frag_color = vec4(min(c, vec3(1.0)), min(flake + ink + glint, 1.0));
}
