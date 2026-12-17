// Dune Sand presets, fragment and compute: the terrain fields baked from the photo (tools/bake.py), in PHOTO_SUB's
// uv like the photo. Ripples run along the dune's contours, spaced a world wavelength on the ground (so they
// foreshorten with depth), only on windward sand; on a photo with ripples of its own they are those ripples.
//   asset 1 terrain_a (linear): rg = 0.5 + 0.5 * mask * (cos, sin) of the ripple phase, b = 0 sky, on sand
//                               0.3 + 0.35 * (1 + sunward) (how much the ripple's wave vector faces the light)
//   asset 2 terrain_b (nearest, read here with a bilinear of its own): rg = along-contour coordinate (16 bit),
//                               b = along-wind coordinate (8 bit)

struct Terrain {
    vec2 rip;      // mask * (cos, sin) of the ripple phase
    float sunward; // -1 the ripple's wave vector faces away from the light .. 1 towards it
    float sand;    // 1 on sand, 0 sky
};

vec2 terrainUV(vec2 puv) { return clamp((puv - PHOTO_SUB.xy) / PHOTO_SUB.zw, vec2(0.0), vec2(1.0)); }

Terrain terrainAt(vec2 puv) {
    vec3 a = stvis_sample_image(u_asset_1, terrainUV(puv)).rgb;
    Terrain t;
    t.rip = a.rg * 2.0 - 1.0;
    t.sand = smoothstep(0.12, 0.28, a.b);
    t.sunward = clamp((a.b - 0.3) / 0.35 - 1.0, -1.0, 1.0);
    return t;
}

// The ripple at a ground point, its phase moved by `drift` cycles: x = mask * cos, y = mask * sin
vec2 rippleAt(Terrain t, float drift) {
    float a = 6.2831853 * drift;
    float c = cos(a), s = sin(a);
    return vec2(t.rip.x * c + t.rip.y * s, t.rip.y * c - t.rip.x * s);
}

// (along the wind, along the contours) in world units: streamers of blowing sand follow the dune's surface
vec2 streamCoord(vec2 puv) {
    vec2 tc = terrainUV(puv) * TERRAIN_SIZE - 0.5;
    vec2 i = floor(tc), f = tc - i;
    ivec2 lo = ivec2(clamp(i, vec2(0.0), TERRAIN_SIZE - 1.0));
    ivec2 hi = ivec2(clamp(i + 1.0, vec2(0.0), TERRAIN_SIZE - 1.0));
    int h = int(TERRAIN_SIZE.y) - 1;   // texel rows run from the top
    vec3 a = stvis_fetch(u_asset_2, ivec2(lo.x, h - lo.y)).rgb, b = stvis_fetch(u_asset_2, ivec2(hi.x, h - lo.y)).rgb;
    vec3 c = stvis_fetch(u_asset_2, ivec2(lo.x, h - hi.y)).rgb, d = stvis_fetch(u_asset_2, ivec2(hi.x, h - hi.y)).rgb;
    vec3 k = vec3(255.0 / 256.0, 1.0 / 256.0, 1.0);
    // decode each texel before mixing: hi/lo bytes do not interpolate
    vec2 da = vec2(a.b, dot(a.rg, k.xy)), db = vec2(b.b, dot(b.rg, k.xy));
    vec2 dc = vec2(c.b, dot(c.rg, k.xy)), dd = vec2(d.b, dot(d.rg, k.xy));
    vec2 m = mix(mix(da, db, f.x), mix(dc, dd, f.x), f.y);
    return m * vec2(PHIS_SCALE, PSI_SCALE);
}
