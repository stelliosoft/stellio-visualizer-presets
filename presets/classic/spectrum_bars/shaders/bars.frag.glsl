in vec2 v_uv;
out vec4 frag_color;

#include "shaders/common.glsl"

vec3 sb_lin(vec3 c) { return pow(max(c, vec3(0.0)), vec3(2.2)); }

// The classic LED ramp by height: green, lime, amber, orange, red (linear light).
vec3 sb_led(float y) {
    vec3 c = mix(vec3(0.10, 0.86, 0.42), vec3(0.62, 0.94, 0.18), smoothstep(0.0, 0.5, y));
    c = mix(c, vec3(1.00, 0.84, 0.16), smoothstep(0.45, 0.72, y));
    c = mix(c, vec3(1.00, 0.52, 0.12), smoothstep(0.72, 0.88, y));
    c = mix(c, vec3(1.00, 0.22, 0.18), smoothstep(0.86, 0.98, y));
    return sb_lin(c);
}

struct Layout { float mx, base, maxH, slot, barW, pitch, ledH; int n, nseg; };

Layout sb_layout(vec2 res) {
    Layout L;
    L.n = sb_bar_count();
    bool portrait = res.x <= res.y;
    L.mx = portrait ? 0.075 * res.x : 0.06 * res.x;
    L.base = portrait ? 0.20 * res.y : 0.20 * res.y;
    L.maxH = portrait ? 0.66 * res.y : 0.64 * res.y;
    L.nseg = portrait ? 60 : 32;
    L.slot = (res.x - 2.0 * L.mx) / float(L.n);
    L.barW = L.slot * 0.62;
    L.pitch = L.maxH / float(L.nseg);
    L.ledH = L.pitch * 0.86;
    return L;
}

// One bar's light at height y px above the baseline: the lit LEDs, the ghost of the unlit ones, the peak cap.
vec3 sb_column(Layout L, float y, float h, float peak, float ghost) {
    if (y < 0.0 || y > L.maxH + L.pitch) return vec3(0.0);
    float u = y / L.pitch;
    float s = floor(u);
    float ly = (u - s) * L.pitch;
    float cov = clamp(min(ly, L.ledH - ly) + 0.5, 0.0, 1.0);
    vec3 col = vec3(0.0);
    if (s < float(L.nseg)) {
        // a cell is lit or not (whole cells, crisp tops); the unlit ones a faint neutral grid
        float lit = smoothstep(0.4, 0.6, h * float(L.nseg) - s);
        float yc = (s + 0.5) / float(L.nseg);
        col = mix(vec3(ghost), sb_led(yc), lit) * cov;
    }
    // the cap: one pale white cell on the grid
    float cs = min(floor(peak * float(L.nseg) + 0.5), float(L.nseg) - 1.0);   // the cell just above the top lit one
    if (s == cs && peak > 0.01) col = max(col, vec3(0.80, 0.84, 0.86) * cov);
    return col;
}

void main() {
    vec2 res = u_resolution;
    vec2 p = v_uv * res;
    Layout L = sb_layout(res);
    float q = u_quality;

    // backdrop: deep graphite, a faint lift behind the bars
    float by = (p.y - L.base) / res.y;
    vec3 col = sb_lin(vec3(0.030, 0.034, 0.042));
    col += sb_lin(vec3(0.05, 0.06, 0.07)) * exp(-abs(by - 0.12) * 5.0);
    vec2 vc = v_uv - 0.5;
    col *= 1.0 - 0.55 * dot(vc, vc);

    float xx = p.x - L.mx;
    int b = int(floor(xx / L.slot));
    float inBar = 0.0;
    vec3 light = vec3(0.0);
    if (b >= 0 && b < L.n) {
        vec4 lv = stvis_fetch(u_pass_0, ivec2(b, 0));
        float lx = xx - float(b) * L.slot - 0.5 * (L.slot - L.barW);
        inBar = clamp(min(lx, L.barW - lx) + 0.5, 0.0, 1.0);
        float y = p.y - L.base;
        if (y >= 0.0) {
            light = sb_column(L, y, lv.r, lv.g, 0.0025) * inBar;
        } else if (q < 2.5) {
            // the glass floor: the bars mirrored, fading out below the baseline
            float d = -y - 0.35 * L.pitch;
            float fr = clamp(1.0 - d / (0.08 * res.y), 0.0, 1.0);
            float fade = 0.17 * fr * fr * fr * step(0.0, d);
            light = sb_column(L, d, lv.r, lv.g, 0.0) * inBar * fade;
        }
    }
    col += light;

    // soft glow around lit LEDs (High only): the nearest bars' light spilling into the gaps and above the tops
    if (q < 0.5) {
        vec3 g = vec3(0.0);
        float y = p.y - L.base;
        for (int k = -1; k <= 1; k++) {
            int j = b + k;
            if (j < 0 || j >= L.n) continue;
            vec4 lv = stvis_fetch(u_pass_0, ivec2(j, 0));
            float cx = L.mx + (float(j) + 0.5) * L.slot;
            float dx = max(abs(p.x - cx) - 0.5 * L.barW, 0.0);
            float top = lv.r * L.maxH;
            float dy = y > top ? y - top : (y < 0.0 ? -y : 0.0);
            float r = length(vec2(dx, dy));
            float w = exp(-r / (0.18 * L.slot)) * step(0.01, lv.r);
            g += sb_led(clamp(min(y, top) / L.maxH, 0.0, 1.0)) * w;
        }
        col += g * 0.06 * (1.0 - inBar);
    }

    // baseline: a hairline under the bars
    float bl = clamp(1.0 - abs(p.y - (L.base - 0.18 * L.pitch)) / max(res.y / 1600.0, 0.75), 0.0, 1.0);
    bl *= step(L.mx - 2.0, p.x) * step(p.x, res.x - L.mx + 2.0);
    col += sb_lin(vec3(0.20, 0.22, 0.25)) * bl;

    col = col / (1.0 + 0.15 * col);
    frag_color = vec4(pow(clamp(col, 0.0, 1.0), vec3(1.0 / 2.2)), 1.0);
}
