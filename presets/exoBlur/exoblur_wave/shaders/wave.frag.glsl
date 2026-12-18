in vec2 v_uv;
out vec4 frag_color;

#include "shaders/common.glsl"

// One soft hill line along the bottom: the 48 band levels joined by a Catmull-Rom curve, a slow swell rolling under it

float eb_level(int i) { return stvis_fetch(u_pass_0, ivec2(clamp(i, 0, EB_POINTS - 1), 0)).r; }

float eb_curve(float x01) {
    float u = x01 * float(EB_POINTS - 1);
    int i = int(floor(u));
    float t = u - float(i);
    float p0 = eb_level(i - 1), p1 = eb_level(i), p2 = eb_level(i + 1), p3 = eb_level(i + 2);
    float t2 = t * t, t3 = t2 * t;
    return 0.5 * (2.0 * p1 + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t3);
}

void main() {
    vec2 px = v_uv * u_resolution;
    float h = u_resolution.y;
    float motion = u_reduce_motion > 0.5 ? 0.3 : 1.0;
    float swell = sin(6.2831853 * (v_uv.x * 1.5 - u_time * 0.12 * motion))
                * (0.035 + 0.05 * clamp(u_energy, 0.0, 1.0));
    float level = clamp(eb_curve(v_uv.x), 0.0, 1.0);
    // the crests lifted to where ExoBlur Spectrum's bars reach
    level += 0.9 * level * level * level * (1.0 - level);
    float tall = max(0.06 + 0.94 * level + swell, 0.0);
    // a soft limit: a loud crest rounds off under the top, never cut flat by it
    if (tall > 0.8) tall = 0.8 + 0.18 * (1.0 - exp((0.8 - tall) / 0.18));
    float top = h * tall;
    if (u_is_playing < 0.5 && top < 0.5) top = 0.0;
    // area coverage of the fill's top edge in this pixel
    float cov = clamp(top - (px.y - 0.5), 0.0, 1.0);
    frag_color = eb_out(v_uv, cov);
}
