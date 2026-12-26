// The snowdrift at the foot of the screen: the height of its crest at x (in screen heights); far 1 the one behind
float crest(float x, float far) {
    float s = u_track_seed * 6.2832 + far * 2.1, a = 0.5 + 0.34 * sin(x * (6.6 - 1.9 * far) + s) + 0.16 * sin(x * 13.7 + s * 2.3);
    return mix(0.022, 0.066, far) + 0.062 * a + 0.010 * stvis_sample_image(u_asset_0, vec2(x * 0.9 + s, 0.21 + far * 0.3)).r;
}
