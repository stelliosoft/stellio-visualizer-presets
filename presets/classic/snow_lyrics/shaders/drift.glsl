// The snowdrift at the foot of the screen: the height of its crest at x (in screen heights); far 1 the one behind.
// It stays under the words on a low screen
float crest(float x, float far) {
    float s = u_track_seed * 6.2832 + far * 2.1, a = 0.5 + 0.34 * sin(x * (6.6 - 1.9 * far) + s) + 0.16 * sin(x * 13.7 + s * 2.3);
    return (mix(0.055, 0.115, far) + 0.085 * a) * clamp((word_box().y - 0.01) / 0.20, 0.25, 1.0);
}
