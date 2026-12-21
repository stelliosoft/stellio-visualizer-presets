// 96 x 96 tiles of the cover. Each has two places, its cell of the cover and its own orbit, and the weights mix them
layout(location=0) in vec2 a_quad_pos;
out vec2 v_cell;
out vec2 v_quad;
out vec3 v_look; // how loose, brightness, how solid

float hash(float n) { return fract(sin(n * 12.9898) * 43758.5453); }

void main() {
    float id = float(gl_InstanceIndex), aspect = u_resolution.x / u_resolution.y;
    vec4 s = stvis_fetch(u_vpass_0, ivec2(0));
    vec2 cell = (vec2(mod(id, 96.0), floor(id / 96.0)) + 0.5) / 96.0;

    // at home: the player's cover; a screen that shows none gives its whole self, so take a square in its middle
    vec4 r = u_cover_rect;
    if (r.z > 0.99 && r.w > 0.99) { r.zw = vec2(0.8, 0.8 * aspect); r.xy = 0.5 - 0.5 * r.zw; }
    vec2 home = vec2(r.x + cell.x * r.z, 1.0 - r.y - r.w + cell.y * r.w);

    // loose: an orbit round the middle, the inner ones faster
    float far = sqrt(hash(id + 0.5)), turn = 6.2832 * hash(id + 300.5) + s.y * mix(5.0, 1.0, far);
    vec2 loose = 0.5 + vec2(cos(turn) / aspect, sin(turn)) * (0.05 + 0.6 * far) * (1.0 + 0.10 * s.z + 0.4 * s.w);

    float w = smoothstep(0.0, 1.0, clamp(s.x * 1.8 - 0.8 * hash(id + 700.5), 0.0, 1.0)); // not all leave at once
    float size = mix(r.z / 96.0 * 0.51, 0.0015 + 0.008 * pow(hash(id + 900.5), 4.0) * (1.0 + s.z), w);
    v_cell = cell;
    v_quad = a_quad_pos;
    v_look = vec3(w, mix(1.0, 0.45 + 1.4 * s.z * hash(id + 40.5), w), mix(1.0, smoothstep(0.1, 0.5, far), w)); // none in the middle, where titles lie
    gl_Position = vec4(mix(home, loose, w) * 2.0 - 1.0 + a_quad_pos * size * vec2(1.0, aspect) * 2.0, 0.0, 1.0);
}
