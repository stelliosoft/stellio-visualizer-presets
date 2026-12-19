layout(location=0) in vec2 a_quad_pos;
out vec2 v_quad;
out vec4 v_look;  // opacity, edge blur, turn, shape seed
out vec2 v_glint; // glint, quad radius in pixels

float hash(float n, float seed) {
    vec3 p = fract(vec3(n, n + seed, seed) * vec3(0.1031, 0.1030, 0.0973));
    p += dot(p, p.yzx + 33.33);
    return fract((p.x + p.y) * p.z);
}

void main() {
    float id = float(gl_InstanceIndex), music = stvis_param(3);
    vec4 go = stvis_fetch(u_vpass_0, ivec2(3, 0));
    float bass = stvis_fetch(u_vpass_0, ivec2(0, 0)).x * music;
    float mids = stvis_fetch(u_vpass_0, ivec2(1, 0)).x * music;
    float highs = stvis_fetch(u_vpass_0, ivec2(2, 0)).x * music;
    float big = mix(0.4, stvis_fetch(u_vpass_0, ivec2(4, 0)).x, min(music, 1.0));

    // Every 46th is a near one. The near ones fall side by side, evenly spread, so they never bunch into smoke
    float k = floor(id / 46.0);
    bool near = id - k * 46.0 < 0.5;
    float depth = near ? mix(0.55, 1.0, hash(id, 3.7)) : 0.5 * pow(hash(id, 3.7), 2.6); // 0 far, 1 near
    float speed = near ? 0.085 : mix(0.036, 0.085, depth * 2.0) * mix(0.8, 1.2, hash(id, 29.1));
    float fall = (near ? fract(k * 0.5698403 + 0.31) : hash(id, 11.3)) + go.x * speed;
    float life = fract(fall), turn = mod(floor(fall), 97.0);
    float column = near ? fract(k * 0.7548777 + 0.17) : hash(id + 17.0 * turn, 67.7);

    float short_side = min(u_resolution.x, u_resolution.y);
    vec2 per = short_side / u_resolution; // a length in fractions of the short side, on each axis
    float core = near ? mix(0.016, 0.030, (depth - 0.55) / 0.45) : mix(0.0018, 0.0125, smoothstep(0.0, 0.5, depth)) * mix(0.75, 1.25, hash(id, 83.4));
    core *= stvis_param(1) * (0.94 + 0.14 * big);
    vec2 room = ((near ? 0.033 * stvis_param(1) : core) * 2.2 + 0.008) * per; // comes and goes wholly outside the screen

    // The air: everyone rides one slow wave, each flake rocks in its own time
    float own = go.z * mix(0.5, 1.1, hash(id, 41.9)) + 40.0 * hash(id, 53.2);
    float rock = sin(own) + 0.5 * sin(own * 1.7 + 2.0);
    float wave = sin(life * 5.0 + go.z * 0.35 + (near ? 1.2 : depth * 1.5));
    float lean = near ? 1.35 : mix(0.35, 1.3, depth * 2.0);
    float drift = go.y * lean + 0.030 * wave * (0.4 + min(depth, 0.6)) + 0.016 * rock * mix(0.6, 1.2, depth);
    float x = fract(column + drift * per.x) * (1.0 + 2.0 * room.x) - room.x;
    float y = 1.0 + room.y - life * (1.0 + 2.0 * room.y) + 0.006 * sin(own * 1.3) * per.y;

    // A calm part is a few flakes, the song's big part a fuller fall; each one fades in and out by itself
    float much = stvis_param(0) * (0.66 + 0.62 * big);
    float rank = near ? (k + 0.5) / 19.0 : hash(id, 97.6);
    float shown = 1.0 - smoothstep(much - 0.04, much + 0.04, rank);

    float tiny = core * short_side, quad = core * 2.0;
    float glow = near ? mix(0.50, 0.30, (depth - 0.55) / 0.45) : mix(0.55, 0.95, smoothstep(0.0, 0.2, depth));
    glow *= min(1.0, tiny / 1.1) * (0.72 + 0.16 * big);
    // Bass: the big near ones breathe. Mids: light runs up through the others
    glow *= near ? 1.0 + 0.55 * bass : 1.0 + 0.60 * mids * (0.5 + 0.5 * sin((life + 0.15 * hash(id, 13.7)) * 9.0 + go.z * 1.2));

    // Highs: now and then a flake turns a face to the light
    float face = near ? 0.0 : pow(0.5 + 0.5 * sin(own * 2.3 + 30.0 * hash(id, 5.5)), 10.0);
    v_glint = vec2(face * highs * smoothstep(0.02, 0.08, depth), quad * short_side);
    v_look = vec4(glow * shown, near ? mix(0.35, 0.75, (depth - 0.55) / 0.45) : 0.0, own * 0.6, hash(id, 71.3) * 6.2832);
    v_quad = a_quad_pos;
    gl_Position = vec4(vec2(x, y) * 2.0 - 1.0 + a_quad_pos * quad * per * 2.0, 0.0, 1.0);
    if (shown < 0.002) gl_Position = vec4(2.0, 2.0, 0.0, 1.0);
}
