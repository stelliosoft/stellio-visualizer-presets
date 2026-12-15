in vec2 v_uv;
out vec4 frag_color;

void main() {
    float aspect = u_resolution.x / max(u_resolution.y, 1.0);
    vec2 p = (v_uv - 0.5) * ((aspect < 1.0) ? vec2(1.0, 1.0 / max(aspect, 0.1)) : vec2(aspect, 1.0));
    float r2 = dot(p, p);

    vec3 bg_col = vec3(stvis_mod(0), stvis_mod(1), stvis_mod(2));
    vec3 aura_base = vec3(stvis_mod(3), stvis_mod(4), stvis_mod(5));
    // Blend host cover palette into radial aura for track-matched atmosphere
    vec3 aura_col = mix(aura_base, max(u_palette_primary.rgb, vec3(0.08)), 0.35);
    float beat_pulse = stvis_mod(8);
    float shock_flash = stvis_mod(9);

    vec3 base = vec3(0.004, 0.003, 0.010);
    vec3 nebula = bg_col * exp(-r2 * 1.4);
    vec3 aura = aura_col * exp(-r2 * 3.6) * (0.14 + 0.10 * beat_pulse + 0.25 * shock_flash);

    float r = sqrt(r2);
    float shock_ring = exp(-abs(r - (1.0 - shock_flash) * 0.85) * 28.0) * shock_flash * 0.45;
    vec3 col = base + nebula + aura + vec3(0.45, 0.85, 1.0) * shock_ring;
    frag_color = vec4(col, 1.0);
}
