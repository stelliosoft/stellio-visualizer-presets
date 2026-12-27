// Two colours a person picks: an orb that swells with the bass, a ground whose rings light up with the highs
in vec2 v_uv;
out vec4 frag_color;

// The colour setting whose first slot is i, in linear light
vec3 param_color(int i) {
    return pow(vec3(stvis_param(i), stvis_param(i + 1), stvis_param(i + 2)), vec3(2.2));
}

void main() {
    float size = stvis_param(0);
    vec3 orb = param_color(1);    // slots 1, 2, 3
    vec3 ground = param_color(4); // slots 4, 5, 6

    float drift = stvis_mod(2);
    vec2 middle = vec2(0.5 + 0.12 * sin(drift), 0.55 + 0.07 * cos(drift * 0.7));
    vec2 p = (v_uv - middle) * u_resolution / min(u_resolution.x, u_resolution.y);
    float d = length(p), r = 0.2 * size * (1.0 + 0.45 * stvis_mod(0));

    float rings = 0.5 + 0.5 * sin(d * 26.0 - drift * 5.0);
    vec3 c = ground * (1.0 + 2.5 * stvis_mod(1) * rings * exp(-d * 1.5));
    c = mix(c, orb, 0.45 * exp(-3.5 * max(d - r, 0.0) / r)); // the glow
    c = mix(c, orb, 1.0 - smoothstep(r * 0.8, r, d));        // the orb itself: exactly the colour picked

    frag_color = vec4(pow(c, vec3(1.0 / 2.2)), 1.0);
}
