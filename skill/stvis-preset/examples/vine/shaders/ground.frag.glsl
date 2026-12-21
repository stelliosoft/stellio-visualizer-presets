in vec2 v_uv;
out vec4 frag_color;

void main() {
    vec2 at = vec2((v_uv.x - 0.5) * u_resolution.x / u_resolution.y, v_uv.y) - vec2(stvis_mod(0), stvis_mod(1)); // the tip lights the air
    vec3 c = mix(u_palette_secondary.rgb * 0.02, u_palette_secondary.rgb * 0.10 + 0.01, 0.4 + 0.6 * v_uv.y);
    c += u_palette_accent.rgb * (0.08 + 0.30 * u_bass) * exp(-dot(at, at) * 6.0);
    c += (fract(sin(dot(gl_FragCoord.xy, vec2(12.9898, 78.233))) * 43758.5453) - 0.5) / 255.0;
    frag_color = vec4(c, 1.0);
}
