// The current cover's accent as a preset's colour, the same in every preset that wears it (C twin:
// particles/luminous_particles/update.c accent_*). u_palette_primary is the cover colour the player's own UI wears;
// the engine switches it at once on a track change and without a cover it holds a skin default, so a preset keeps one
// feedback texel: rgb the eased colour, a the eased "has cover". Its colour: mix(own, accent_shade(t.rgb, f), t.a).

vec4 accent_ease(vec4 prev, float dt, bool first) {
    vec4 now = vec4(u_palette_primary.rgb, step(0.5, u_has_cover));
    bool bad = !(prev.r + prev.g + prev.b + prev.a < 8.0);
    if (first || bad) return now;
    float k = 1.0 - exp(-dt / 0.35);
    vec3 c = prev.a < 0.02 ? now.rgb : (now.a > 0.5 ? mix(prev.rgb, now.rgb, k) : prev.rgb);
    return vec4(c, mix(prev.a, now.a, k));
}

float accent_cbrt(float x) { return pow(max(x, 0.0), 1.0 / 3.0); }

// A shade of the accent (linear in, linear out), f 0 dark .. 1 light: OKLab lightness 0.42..0.92, so it shows on a
// dark ground whatever the cover. Darker than the hue's full colour keeps hue and saturation, lighter goes to white;
// grey stays grey, near-black is neutral.
vec3 accent_shade(vec3 accent, float f) {
    float m = max(max(accent.r, accent.g), accent.b);
    vec3 c = mix(vec3(1.0), accent / max(m, 1e-4), smoothstep(0.001, 0.01, m));
    vec3 lms = vec3(accent_cbrt(dot(c, vec3(0.4122214708, 0.5363325363, 0.0514459929))),
                    accent_cbrt(dot(c, vec3(0.2119034982, 0.6806995451, 0.1073969566))),
                    accent_cbrt(dot(c, vec3(0.0883024619, 0.2817188376, 0.6299787005))));
    float l0 = dot(lms, vec3(0.2104542553, 0.7936177850, -0.0040720468));
    float l = mix(0.42, 0.92, clamp(f, 0.0, 1.0));
    if (l <= l0) { float s = l / l0; return c * (s * s * s); }
    lms = mix(lms, vec3(1.0), (l - l0) / max(1.0 - l0, 1e-3));
    lms *= lms * lms;
    return max(vec3(dot(lms, vec3(4.0767416621, -3.3077115913, 0.2309699292)),
                    dot(lms, vec3(-1.2684380046, 2.6097574011, -0.3413193965)),
                    dot(lms, vec3(-0.0041960863, -0.7034186147, 1.7076147010))), vec3(0.0));
}
