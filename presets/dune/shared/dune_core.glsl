// Dune Sand presets, every stage: the camera, the screen crop of the photo, projection and hashes.
// Needs shaders/scene.glsl first (PHOTO_ASPECT, PHOTO_SUB, VH, FL, CAMH, FOCUS_*).

// The photo's visible part (origin, size in photo uv): fills the screen, centred on the focus, inside PHOTO_SUB
vec4 photoCrop() {
    float A = u_resolution.x / max(u_resolution.y, 1.0);
    float hv = min(PHOTO_SUB.w, PHOTO_SUB.z * PHOTO_ASPECT / A);
    vec2 size = vec2(A * hv / PHOTO_ASPECT, hv);
    vec2 focus = vec2(mix(FOCUS_TALL.x, FOCUS_WIDE.x, smoothstep(0.6, 1.0, A)), mix(FOCUS_TALL.y, FOCUS_WIDE.y, smoothstep(1.8, 4.0, A)));
    vec2 o = clamp(focus - 0.5 * size, PHOTO_SUB.xy, PHOTO_SUB.xy + PHOTO_SUB.zw - size);
    return vec4(o, size);
}
// The camera's slow sway (param 4 "Camera drift")
vec3 camPos() {
    float on = stvis_param(4) > 0.5 ? 1.0 : 0.0;
    return vec3(0.018 * sin(u_time * 0.071) * on, CAMH + 0.010 * sin(u_time * 0.053 + 1.3) * on, 0.0);
}
// World point -> photo uv
vec2 projectUV(vec3 p, vec3 cam) {
    float z = max(p.z - cam.z, 0.05);
    return vec2(0.5 + FL * (p.x - cam.x) / (z * PHOTO_ASPECT), VH + FL * (p.y - cam.y) / z);
}
// Photo uv -> the ground plane point under it
vec3 groundAt(vec2 uv) {
    float z = FL * CAMH / max(VH - uv.y, 0.012);
    return vec3((uv.x - 0.5) * PHOTO_ASPECT * z / FL, 0.0, z);
}
// A ground point's photo uv seen from the resting camera
vec2 groundUV(vec3 p) { return vec2(0.5 + FL * p.x / (max(p.z, 0.05) * PHOTO_ASPECT), VH - FL * CAMH / max(p.z, 0.05)); }

float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}
float vnoise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = hash12(i), b = hash12(i + vec2(1.0, 0.0)), c = hash12(i + vec2(0.0, 1.0)), d = hash12(i + vec2(1.0, 1.0));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
