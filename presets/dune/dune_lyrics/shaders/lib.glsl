// Shared helpers: hashes, value noise, the lyric box on screen.

float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

vec3 hash32(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    p3 += dot(p3, p3.yxz + 33.33);
    return fract((p3.xxy + p3.yzz) * p3.zyx);
}

float vnoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    float a = hash12(i);
    float b = hash12(i + vec2(1.0, 0.0));
    float c = hash12(i + vec2(0.0, 1.0));
    float d = hash12(i + vec2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// The lyric texture's 512 x 128 box on screen, in pixels: xy = bottom-left corner, zw = size.
vec4 lyric_box(vec2 res, float width_scale) {
    // the host leaves 16 of 512 texels empty each side: the text spans 90 % of the screen's width at most
    float bw = min(0.96 * res.x, 1.15 * res.y) * width_scale;
    float bh = bw * 0.25;
    float cy = res.y * (res.y > res.x ? 0.34 : 0.33);
    return vec4(0.5 * res.x - 0.5 * bw, cy - 0.5 * bh, bw, bh);
}
