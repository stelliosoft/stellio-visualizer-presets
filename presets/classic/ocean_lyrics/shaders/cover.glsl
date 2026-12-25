// The cover under the water: COVER metres wide, in its own shape (round or rounded: clear corners), fixed where it hangs, COVER_AWAY ahead of where the camera comes
// to rest paused (quad.glsl), facing it. Nothing moves it: the camera's dive brings it into view, and at rest it is still.
// Where the ray d meets it: q its uv, at how far; returns how much shows
float cover_hit(vec3 cam, vec3 d, out vec2 q, out float at) {
    q = vec2(-1.0); at = 0.0;
    if (SHOWN.y < 0.004) return 0.0;
    vec3 r = v_c6.xyz, u = v_c7.xyz, n = v_c8.xyz, o = vec3(v_c6.w, v_c7.w, v_c8.w);
    float dn = dot(d, n); if (dn < 1e-3) return 0.0; // its front only
    at = dot(o - cam, n) / dn;
    vec3 p = cam + d * at - o;
    q = vec2(dot(p, r), dot(p, u)) / COVER + 0.5;
    vec2 edge = smoothstep(vec2(0.0), vec2(at * 5.0 * 2.0 * cam_tan().y / u_resolution.y / COVER), min(q, 1.0 - q));
    if (edge.x * edge.y <= 0.0) return 0.0;
    float straight = stvis_sample_image(u_cover_tex, vec2(0.2, 0.01)).a; // clear beside a circle: it brings its own soft edge
    return mix(1.0, edge.x * edge.y, straight) * stvis_sample_image(u_cover_tex, q).a * step(0.0, at) * smoothstep(0.0, 0.95, SHOWN.y); // the eased value stalls short of 1 in a half float: the water behind would leak through
}
// The sunlight the waves above gather on it, 0 to 1
float lens(vec2 q) { // how much the waves over q gather the light: the refracted grid's area, shrunk
    vec2 e = vec2(0.09, 0.0);
    vec2 dx = (sea_at(sea_px(q + e.xy, 1)).xy - sea_at(sea_px(q - e.xy, 1)).xy) / (2.0 * e.x), dz = (sea_at(sea_px(q + e.yx, 1)).xy - sea_at(sea_px(q - e.yx, 1)).xy) / (2.0 * e.x);
    const float K = 0.8; // how far down the light bends: the waves' lenses focus at about this
    float det = (1.0 + K * dx.x) * (1.0 + K * dz.y) - K * K * dx.y * dz.x;
    return clamp((1.0 / max(abs(det), 0.12) - 1.2) * 0.45, 0.0, 1.0);
}
float caustic(vec3 p) { // two sets of waves crossing, so a net of cells rather than streaks along the wind
    vec2 q = (p.xz - vec2(SUN.x, SUN.z) / 0.75 * p.y) * 3.5;
    return 0.5 * (lens(q) + lens(mat2(0.5, -0.866, 0.866, 0.5) * q * 0.8 + 3.7));
}
