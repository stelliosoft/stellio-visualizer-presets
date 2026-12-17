// The photo (two tiles), the sand the strikes move (ring, mound, cast shadow), the thumper (ray-marched), its dust
// puff and the sand the wind lifts off the near crest. u_asset_0/1 = the photo's top and bottom halves; u_pass_0 = drive.
in vec2 v_uv;
out vec4 frag_color;
#include "shaders/common.glsl"


float P_SAND() { return stvis_param(0); }
float P_DUST() { return stvis_param(1); }
float P_WIND() { return stvis_param(2); }
float P_DEBUG() { return stvis_param(3); }

vec3 photo_px(vec2 px) {
    px = clamp(px, vec2(0.5), PHOTO_PX - 0.5);
    vec3 a = stvis_sample_image(u_asset_0, vec2(px.x / PHOTO_PX.x, 1.0 - px.y / 1448.0)).rgb;
    vec3 b = stvis_sample_image(u_asset_1, vec2(px.x / PHOTO_PX.x, 1.0 - (px.y - 1432.0) / 1448.0)).rgb;
    return mix(a, b, step(1440.0, px.y));
}

vec3 to_lin(vec3 c) { return pow(max(c, 0.0), vec3(2.2)); }
vec3 to_srgb(vec3 c) { return pow(max(c, 0.0), vec3(1.0 / 2.2)); }

float vnoise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = hash21(i), b = hash21(i + vec2(1.0, 0.0)), c = hash21(i + vec2(0.0, 1.0)), d = hash21(i + vec2(1.0, 1.0));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
float fbm(vec2 p) {
    float s = 0.0, a = 0.5;
    for (int i = 0; i < 4; i++) { s += a * vnoise(p); p = p * 2.03 + vec2(1.7, 9.2); a *= 0.5; }
    return s;
}

// ---- the thumper, a stake with a sliding hammer, in its own frame (origin where it enters the sand, y up) ----
const float ANVIL_TOP = 0.66;
const float HAMMER_LEN = 0.48;

float sd_rcyl(vec3 p, float r, float y0, float y1, float rr) {
    vec2 d = vec2(length(p.xz) - r + rr, abs(p.y - (y0 + y1) * 0.5) - (y1 - y0) * 0.5 + rr);
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0)) - rr;
}
float sd_box(vec3 p, vec3 b) { vec3 q = abs(p) - b; return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0); }

float thumper_sd(vec3 p, float hy, out float mat) {
    float d = sd_rcyl(p, 0.072, -0.8, 2.02, 0.008);                       // stake
    mat = 0.0;
    d = min(d, sd_rcyl(p, 0.15, -0.3, 0.12, 0.04));                      // cast foot at the sand line
    float an = sd_rcyl(p, 0.215, 0.56, ANVIL_TOP, 0.02);                 // anvil
    d = min(d, an);
    float sl = sd_rcyl(p, 0.10, 1.50, 1.98, 0.012);                      // upper sleeve
    d = min(d, sl);
    d = min(d, sd_rcyl(p, 0.12, 1.98, 2.07, 0.018));                     // cap
    d = min(d, sd_rcyl(p, 0.012, 2.0, 2.36, 0.004));                      // mast
    d = min(d, length(p - vec3(0.0, 2.37, 0.0)) - 0.024);                  // its knob
    d = min(d, sd_box(p - vec3(0.13, 1.73, 0.0), vec3(0.05, 0.15, 0.07)) - 0.008); // mechanism box
    // four bolts on the anvil rim
    vec2 q = abs(p.xz); q = vec2(max(q.x, q.y), min(q.x, q.y));
    vec3 bp = vec3(length(vec2(q.x - 0.0, q.y)) , p.y, 0.0);
    float bolt = length(vec3(q.x - 0.135, p.y - 0.665, q.y - 0.135)) - 0.026;
    d = min(d, bolt);
    // the hammer: a heavy sleeve, grooved, sliding on the stake
    float h0 = ANVIL_TOP + hy;
    float hm = sd_rcyl(p, 0.19, h0, h0 + HAMMER_LEN, 0.025);
    hm = max(hm, -(length(vec2(length(p.xz) - 0.195, p.y - (h0 + 0.34))) - 0.018));
    hm = max(hm, -(length(vec2(length(p.xz) - 0.195, p.y - (h0 + 0.13))) - 0.015));
    if (hm < d) mat = 1.0;
    d = min(d, hm);
    return d;
}

// radius of the thumper at height y (for its cast shadow: a body of revolution about the vertical axis)
float band_r(float y, float y0, float y1, float r, float w) {
    return r * smoothstep(y0 - w, y0 + w, y) * (1.0 - smoothstep(y1 - w, y1 + w, y));
}
float thumper_r(float y, float hy, float w) {
    float r = band_r(y, -1.0, 2.02, 0.072, w);
    r = max(r, band_r(y, -1.0, 0.12, 0.15, w));
    r = max(r, band_r(y, 0.56, ANVIL_TOP, 0.215, w));
    r = max(r, band_r(y, 1.50, 1.98, 0.10, w));
    r = max(r, band_r(y, 1.98, 2.07, 0.12, w));
    r = max(r, band_r(y, 2.06, 2.36, 0.012, w));
    r = max(r, band_r(y, ANVIL_TOP + hy, ANVIL_TOP + hy + HAMMER_LEN, 0.19, w));
    return r;
}

vec3 thumper_normal(vec3 p, float hy) {
    float m;
    const vec2 k = vec2(1.0, -1.0);
    const float e = 0.002;
    return normalize(k.xyy * thumper_sd(p + k.xyy * e, hy, m) + k.yyx * thumper_sd(p + k.yyx * e, hy, m)
                   + k.yxy * thumper_sd(p + k.yxy * e, hy, m) + k.xxx * thumper_sd(p + k.xxx * e, hy, m));
}

// total height the strikes and the hum raise at r (m from the stake)
float sand_height(float r, vec4 s0, vec4 s1, vec4 s2, float mids, float t) {
    float h = ring_height_one(r, t - s0.y, s0.w) + ring_height_one(r, t - s0.z, s1.x) + ring_height_one(r, t - s2.y, s2.x);
    // the hum: the mids keep a fine standing ripple trembling round the stake, never a jolt
    h += 0.007 * mids * sin(r * 16.0 - t * 5.0) * exp(-r / 1.3) * smoothstep(0.15, 0.5, r);
    return h * P_SAND();
}

void main() {
    vec4 s0 = stvis_fetch(u_pass_0, ivec2(0, 0));
    vec4 s1 = stvis_fetch(u_pass_0, ivec2(1, 0));
    vec4 s2 = stvis_fetch(u_pass_0, ivec2(2, 0));
    vec4 s3 = stvis_fetch(u_pass_0, ivec2(3, 0));
    vec4 s5 = stvis_fetch(u_pass_0, ivec2(5, 0));
    float t = u_time;
    float bass = s5.x, mids = s5.y, highs = s5.z;

    vec2 puv = screen_to_photo(v_uv, u_resolution);
    vec2 px = puv_to_px(puv);
    float ppx = max(length(dFdx(px)), 0.5);      // photo px per screen px
    vec3 col = photo_px(px);

    vec3 B = base_pos();
    vec3 N = ground_n();
    vec3 L = sun_dir();
    vec3 rd = cam_dir(px);
    float pixm = ppx / FOCAL;                     // m per metre of distance, one screen px

    float crest = crest_y(px.x);
    bool behind_crest = px.y < crest + 1.0;
    float lift = hammer_lift(s0, s1, t) * LIFT * s3.y;

    // ---- the sand round the stake: ring, mound, cast shadow (only where the ground is the thumper's slope) ----
    vec2 rel = px - BASE_PX;
    if (behind_crest && rel.x > -620.0 && rel.x < 520.0 && rel.y > -230.0) {
        float tg = dot(B, N) / dot(rd, N);
        vec3 P = rd * tg;
        vec3 q = P - B;
        float r = length(q);
        vec3 radial = q / max(r, 1e-4);
        float h = sand_height(r, s0, s1, s2, mids, t);
        float e = 0.02;
        float dh = (sand_height(r + e, s0, s1, s2, mids, t) - sand_height(max(r - e, 0.0), s0, s1, s2, mids, t)) / (2.0 * e);
        // the mound the stake was driven through
        float mound = 0.17 * exp(-r * r / 0.25);
        float dm = -2.0 * r / 0.25 * mound;
        vec3 n = normalize(N - radial * (dh + dm));
        float f = max(dot(n, L), 0.02) / max(dot(N, L), 0.05);
        float fade = 1.0 - smoothstep(5.5, 8.0, r);
        f = mix(1.0, clamp(f, 0.55, 1.22), fade);
        // parallax: the raised surface shows the photo a little lower
        vec2 shift = cam_project(P + N * (h + mound)) - cam_project(P);
        col = photo_px(px - shift * fade) * f;
        // freshly shaken sand reads a touch darker and rougher than the wind-combed surface
        float dist_ring = 0.0;
        for (int k = 0; k < 2; k++) {
            float a = t - (k == 0 ? s0.y : s0.z);
            if (a > 0.0 && a < 2.5) dist_ring += exp(-pow((r - ring_radius(a)) / (0.35 + 0.2 * a), 2.0)) * exp(-a / 0.9) * (1.0 - smoothstep(0.0, 6.0, r));
        }
        col *= 1.0 - 0.10 * min(dist_ring, 1.0) * P_SAND();

        // cast shadow of the thumper: the sun ray from this ground point past the stake's axis
        vec3 g = q + N * (h + mound);
        vec2 lxz = L.xz;
        float sstar = -dot(g.xz, lxz) / dot(lxz, lxz);
        if (sstar > 0.0) {
            float y = g.y + sstar * L.y / 1.0;
            float dist = length(g.xz + sstar * lxz);
            float w = 0.012 + sstar * 0.008 + pixm * tg;   // penumbra: the sun's disc and the photo's softness
            float R = thumper_r(y, lift, w);
            float sh = 1.0 - smoothstep(R - w, R + w, dist);
            sh *= step(-0.05, y);
            col *= mix(vec3(1.0), vec3(0.50, 0.52, 0.62), sh);
        }
        // contact: the sand right at the stake sits in its shade
        col *= 1.0 - 0.38 * exp(-r * r / 0.012);
        // the trodden, kicked-up collar round the stake: rougher, a little darker, speckled
        float collar = exp(-r * r / 0.35);
        col *= 1.0 - collar * (0.10 + 0.10 * vnoise(q.xz * 40.0));
    }

    // ---- wind-blown sand: the highs tear spindrift off the near crest and the mid-ground ridge, carried left ----
    float hw = highs * P_WIND();
    {
        float ab = edge_y(px.x) - px.y;                         // photo px above the near dune's edge
        float H = 10.0 + 50.0 * hw;
        if (ab > -4.0 && ab < H * 4.0) {
            // a veil of sand streaming along the edge, combed into fine streaks, rushing left in the gusts
            float sp = t * (1.2 + 3.5 * hw);
            float n1 = fbm(vec2(px.x * 0.0045 + sp, ab * 0.10));
            float n2 = vnoise(vec2(px.x * 0.02 + sp * 3.0, ab * 0.45));
            float gust = 0.3 + 0.7 * smoothstep(0.30, 0.75, fbm(vec2(px.x * 0.0015 + sp * 0.4, 3.0)));
            float veil = smoothstep(0.35, 0.75, n1) * (0.5 + 0.5 * n2) * (0.35 + 0.65 * gust);
            veil *= exp(-max(ab, 0.0) / H) * smoothstep(-4.0, 1.0, ab);
            col = mix(col, vec3(0.97, 0.74, 0.52), clamp(veil * (0.28 + 1.3 * hw), 0.0, 0.8));
        }
    }

    // ---- the mids: a low sheet of drifting sand creeps over the thumper's slope, thicker as the mids rise ----
    if (behind_crest && px.y > 1360.0) {
        float creep = mids;
        vec2 sp = vec2(px.x * 0.006 + t * (0.35 + 0.7 * creep), px.y * 0.03);
        float s = fbm(sp * vec2(1.0, 1.0) + vec2(0.0, fbm(sp * 0.5 + 3.0) * 1.5));
        float sheet = smoothstep(0.38, 0.80, s) * smoothstep(1250.0, 1400.0, px.y);
        col = mix(col, vec3(0.97, 0.76, 0.56), clamp(sheet * (0.06 + 0.5 * creep) * P_WIND(), 0.0, 0.45));
    }

    // ---- glints: grains catching the sun on the lit sand, twinkling with the highs ----
    {
        vec2 cell = floor(px / 3.0);
        float hsh = hash21(cell);
        float lum = dot(col, vec3(0.3, 0.55, 0.15));
        float tw = fract(hsh * 13.0 + t * (0.6 + hsh * 1.5));
        float on = step(1.0 - 0.0016 * (0.1 + 2.0 * highs * highs), hash21(cell + floor(t * (0.6 + hsh * 1.5) + hsh * 7.0)));
        float g = on * smoothstep(0.55, 0.7, lum) * sin(tw * 3.14159) * step(px.y, 2880.0) * step(1300.0, px.y);
        col += vec3(1.0, 0.84, 0.64) * g * 0.35 * P_WIND();
    }

    // ---- dust puffs from the last strikes, rising and drifting left with the wind ----
    if (rel.x > -420.0 && rel.x < 260.0 && rel.y > -300.0 && rel.y < 50.0) {
        vec3 fwd = normalize(B);
        vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), fwd));
        vec3 up = cross(fwd, right);
        float tb = dot(B, fwd) / dot(rd, fwd);
        vec3 D = rd * tb - B;
        vec2 uvm = vec2(dot(D, right), dot(D, up));
        float dens = 0.0, c0x = 0.0;
        for (int k = 0; k < 3; k++) {
            float a = t - (k == 0 ? s0.y : (k == 1 ? s0.z : s2.y));
            float st = k == 0 ? s0.w : (k == 1 ? s1.x : s2.x);
            if (a < 0.0 || a > 2.6) continue;
            vec2 c = vec2(-0.55 * a, 0.05 + 0.28 * pow(a, 0.7));
            float rad = 0.30 + 0.95 * pow(a, 0.6);
            vec2 d = (uvm - c) / vec2(rad * 1.5, rad * 0.8);
            float g = exp(-dot(d, d) * 1.6);
            float nz = fbm(uvm * 5.0 + vec2(a * 0.8, -a * 1.3) + float(k) * 7.0);
            float puff = g * smoothstep(0.25, 0.75, nz * 0.9 + g * 0.4);
            float env = smoothstep(0.0, 0.08, a) * exp(-a / 0.75);
            dens += puff * env * (0.55 + 0.45 * st);
            if (k == 0) c0x = c.x;
        }
        dens *= P_DUST() * (0.7 + 0.5 * highs);
        // lit from the right: the sun side of the puff is brighter
        vec3 dc = mix(vec3(0.76, 0.48, 0.30), vec3(0.96, 0.72, 0.50), smoothstep(-0.6, 0.6, uvm.x - c0x));
        col = mix(col, dc, clamp(dens * 1.6, 0.0, 0.75));
    }

    // ---- the thumper ----
    if (abs(rel.x) < 48.0 && rel.y < 16.0 && rel.y > -190.0) {
        // ray vs the vertical cylinder that bounds it
        vec2 o = -B.xz, dxz = rd.xz;
        float A = dot(dxz, dxz), Bq = dot(o, dxz), C = dot(o, o) - 0.3 * 0.3;
        float disc = Bq * Bq - A * C;
        if (disc > 0.0) {
            float sq = sqrt(disc);
            float t0 = (-Bq - sq) / A, t1 = (-Bq + sq) / A;
            float tg = dot(B, N) / dot(rd, N);
            float tt = t0, dmin = 1e9, tmin = t0, mat = 0.0;
            bool hit = false;
            for (int i = 0; i < 56; i++) {
                vec3 p = rd * tt - B;
                float m;
                float d = thumper_sd(p, lift, m);
                float foot = pixm * tt;
                if (d / foot < dmin) { dmin = d / foot; tmin = tt; mat = m; }
                if (d < foot * 0.2) { hit = true; break; }
                if (tt > t1) break;
                tt += max(d * 0.9, foot * 0.25);
            }
            // buried below the mound and the sand
            vec3 ph = rd * tmin - B;
            float rr = length(ph.xz);
            float sandline = 0.17 * exp(-rr * rr / 0.25) + dot(ph, N) - ph.y * 0.0;
            float cov = hit ? 1.0 : clamp((1.05 - dmin) / 0.85, 0.0, 1.0);
            cov *= step(tmin, tg + 0.5) * smoothstep(-0.01, 0.02, dot(ph, N) - 0.17 * exp(-rr * rr / 0.25));
            if (cov > 0.0) {
                vec3 n = thumper_normal(ph, lift);
                vec3 v = -rd;
                // materials: dark weathered steel; the hammer a little lighter and worn at its edges; sand dust low down
                vec3 alb = vec3(0.036, 0.026, 0.020);
                if (mat > 0.5) alb = vec3(0.058, 0.040, 0.028);
                vec3 sandA = vec3(0.40, 0.21, 0.10);
                alb = mix(alb, sandA * 0.6, (1.0 - smoothstep(0.02, 0.45, ph.y)) * 0.5);
                alb = mix(alb, sandA * 0.12, 0.5 * smoothstep(0.3, 0.8, fbm(ph.xy * vec2(60.0, 14.0))));
                vec3 Esun = vec3(4.2, 2.3, 1.15);
                float ndl = max(dot(n, L), 0.0);
                // the sun is hidden by the hammer above for the stake below it? small: skip self-shadow, add AO near joints
                float ao = 0.65 + 0.35 * smoothstep(0.0, 0.25, ph.y);
                vec3 sky = vec3(0.03, 0.036, 0.05) * (0.5 + 0.5 * n.y);
                vec3 bounce = to_lin(vec3(0.86, 0.55, 0.36)) * 0.20 * clamp(0.65 - 0.45 * n.y, 0.0, 1.0);
                vec3 c = alb * (Esun * ndl + (sky + bounce) * ao);
                vec3 hv = normalize(L + v);
                float spec = pow(max(dot(n, hv), 0.0), mat > 0.5 ? 28.0 : 46.0) * (mat > 0.5 ? 0.35 : 0.55);
                float fres = pow(1.0 - max(dot(n, v), 0.0), 4.0);
                c += Esun * spec * ndl * 0.25 + bounce * fres * 0.35;
                // the low sun skims the right-hand edge: a warm rim
                float rim = pow(1.0 - max(dot(n, v), 0.0), 2.5) * smoothstep(0.0, 0.5, dot(n, L));
                c += Esun * vec3(1.0, 0.75, 0.5) * rim * 0.10;
                vec3 cs = to_srgb(c);
                // haze of ~60 m of warm air, and the photo's own softness and grain
                cs = mix(cs, vec3(0.84, 0.58, 0.42), 0.12);
                cs += (hash21(floor(gl_FragCoord.xy) + fract(t) * 91.0) - 0.5) * 0.02;
                col = mix(col, cs, cov);
            }
        }
    }

    // a gentle vignette, like the lens that took the photo
    vec2 vq = v_uv - 0.5;
    col *= 1.0 - 0.22 * dot(vq, vq) * 1.6;

    if (P_DEBUG() > 0.5 && v_uv.y > 0.965) {
        float x = v_uv.x;
        float bar = x < 0.25 ? bass : (x < 0.5 ? mids : (x < 0.75 ? highs : s3.y));
        float fx = fract(x * 4.0);
        col = fx < bar ? vec3(0.2, 0.9, 0.4) : vec3(0.05);
        if (t - s0.y < 0.1) col = vec3(1.0, 0.2, 0.1);
    }
    frag_color = vec4(col, 1.0);
}
