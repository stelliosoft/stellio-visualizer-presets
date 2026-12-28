#include "shaders/common.glsl"
in vec2 v_uv;
out vec4 frag_color;

// The ground (a dusk desert floor in the cover's colours), and the cover itself in every cell whose grain is home,
// centre-cropped into u_cover_rect as the player draws it: assembled, it is the player's cover to the pixel.
float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

void main() {
    vec2 res = u_resolution;
    vec2 px = v_uv * res;
    vec4 box = coverBox(res);
    vec4 d0 = stvis_fetch(u_pass_0, ivec2(0, 0));
    vec4 big = stvis_fetch(u_pass_0, ivec2(2, 0));
    vec4 gat = stvis_fetch(u_pass_0, ivec2(3, 0));
    float playing = stvis_fetch(u_pass_0, ivec2(4, 0)).w;

    // ground: deep dusk over warm sand, tinted by the cover; a glow round the cover, brighter beside a loud band
    vec3 sandTone = mix(vec3(0.34, 0.24, 0.16), u_palette_accent.rgb, 0.25);
    vec3 sky = mix(vec3(0.035, 0.03, 0.04), u_palette_bg.rgb * 0.35, 0.5);
    float yy = v_uv.y;
    vec3 col = mix(sandTone * 0.42, sky, smoothstep(0.0, 0.85, yy));
    vec2 bc = box.xy + 0.5 * box.zw;
    vec2 gd = (px - bc) / max(box.z, box.w);
    float rr = length(gd);
    float gb = atan(abs(gd.x), -gd.y) / PI;
    float gx = gb * float(BANDS - 1);
    int gi = int(min(gx, float(BANDS - 2)));
    vec2 n0 = stvis_fetch(u_pass_0, ivec2(gi, 1)).xy, n1 = stvis_fetch(u_pass_0, ivec2(gi + 1, 1)).xy;
    n0.y = stvis_fetch(u_pass_0, ivec2(gi, 2)).w; n1.y = stvis_fetch(u_pass_0, ivec2(gi + 1, 2)).w;
    vec2 nb = mix(n0, n1, gx - float(gi));
    float near = min(0.6 * nb.x + nb.y, 1.2);
    col += sandTone * (0.10 + 0.22 * near) * exp(-rr * rr * 2.2);
    // a fine grain in the ground, a few motes glinting with the highs while playing
    float n = hash12(floor(px / max(u_dpi, 1.0)));
    col *= 0.94 + 0.12 * n;
    col += vec3(0.5, 0.42, 0.3) * step(0.9985 - 0.002 * d0.z, hash12(floor(px / max(u_dpi, 1.0)) + floor(u_time * 6.0))) * 0.5 * playing;

    vec2 b = (px - box.xy) / box.zw;
    if (all(greaterThanEqual(b, vec2(0.0))) && all(lessThan(b, vec2(1.0)))) {
        uvec2 cell = uvec2(min(b * GF, vec2(GF - 1.0)));
        Flight f = flightOf(cell, big, gat, stvis_fetch(u_pass_0, ivec2(5, 0)).w);
        if (f.kind < 0.5) {
            vec4 c = stvis_sample_image(u_cover_tex, cropUv(b, box.z / box.w));
            if (u_has_cover < 0.5) c = vec4(mix(vec3(0.80, 0.64, 0.44), u_palette_accent.rgb, 0.3), 1.0);
            col = mix(col, c.rgb, c.a); // a round cover has clear corners: the ground there
        } else if (u_has_cover < 0.5 || stvis_sample_image(u_cover_tex, cropUv(b, box.z / box.w)).a > 0.5) {
            // the hole a grain left: the ground, darker under the sand cover so the grains stand out
            col *= f.kind > 1.5 ? 0.7 : 0.85;
        }
    }
    frag_color = vec4(col, 1.0);
}
