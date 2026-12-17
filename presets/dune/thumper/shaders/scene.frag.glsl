// The photo (two tiles), the sand the strikes move (ring, mound, cast shadow), the thumper (ray-marched), its dust
// puff and the sand the wind lifts off the near crest. u_asset_0/1 = the photo's top and bottom halves; u_pass_0 = drive.
in vec2 v_uv;
out vec4 frag_color;
#include "shaders/common.glsl"


float P_SAND() { return stvis_param(0); }
float P_DUST() { return stvis_param(1); }
float P_WIND() { return stvis_param(2); }

vec3 photo_px(vec2 px) {
    px = clamp(px, vec2(0.5), PHOTO_PX - 0.5);
    vec3 a = stvis_sample_image(u_asset_0, vec2(px.x / PHOTO_PX.x, 1.0 - px.y / 1508.0)).rgb;
    vec3 b = stvis_sample_image(u_asset_1, vec2(px.x / PHOTO_PX.x, 1.0 - (px.y - 1492.0) / 1508.0)).rgb;
    return mix(a, b, step(1500.0, px.y));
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
// The thumper: a slim stake planted at a lean, a clockwork drum near its top that winds a spring,
// the spring driving a heavy slotted weight down onto a collar just above the sand. Our own drawing.
const float TH_SCALE = 1.7;               // local units -> metres
const float LEAN = 0.22;                  // rad from vertical
const vec2 LEAN_DIR = vec2(0.944, 0.330); // it leans right and a little away
const float COLLAR_TOP = 0.15;
const float HAMMER_LEN = 0.26;
const float DRUM_Y0 = 1.22, DRUM_Y1 = 1.50;

vec3 th_axis() { return vec3(sin(LEAN) * LEAN_DIR.x, cos(LEAN), sin(LEAN) * LEAN_DIR.y); }
// world offset from the base -> the thumper's own frame (y up its axis, local units)
vec3 th_local(vec3 p) {
    vec2 pe = vec2(-LEAN_DIR.y, LEAN_DIR.x);
    float u = dot(p.xz, LEAN_DIR), w = dot(p.xz, pe);
    float c = cos(LEAN), s = sin(LEAN);
    float u2 = c * u - s * p.y, y2 = s * u + c * p.y;
    return vec3(u2 * LEAN_DIR.x + w * pe.x, y2, u2 * LEAN_DIR.y + w * pe.y) / TH_SCALE;
}

float sd_rcyl(vec3 p, float r, float y0, float y1, float rr) {
    vec2 d = vec2(length(p.xz) - r + rr, abs(p.y - (y0 + y1) * 0.5) - (y1 - y0) * 0.5 + rr);
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0)) - rr;
}
float sd_box(vec3 p, vec3 b) { vec3 q = abs(p) - b; return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0); }

// mat: 0 weathered steel, 1 the hammer weight, 2 the bright spring
float thumper_sd(vec3 pw, float hy, out float mat) {
    vec3 p = th_local(pw);
    mat = 0.0;
    float d = sd_rcyl(p, 0.028, -0.6, 1.78, 0.006);                        // stake
    d = min(d, sd_rcyl(p, 0.068, COLLAR_TOP - 0.10, COLLAR_TOP, 0.012));   // strike collar
    float dr = sd_rcyl(p, 0.085, DRUM_Y0, DRUM_Y1, 0.016);                  // clockwork drum
    dr = max(dr, -(length(vec2(length(p.xz) - 0.088, p.y - 1.36)) - 0.011));
    dr = max(dr, -(length(vec2(length(p.xz) - 0.088, p.y - 1.29)) - 0.008));
    d = min(d, dr);
    d = min(d, sd_rcyl(p, 0.052, DRUM_Y1, 1.57, 0.010));                    // cap
    d = min(d, sd_box(p - vec3(0.125, 1.40, 0.0), vec3(0.045, 0.011, 0.011)) - 0.004);   // winding arm
    d = min(d, sd_rcyl(p - vec3(0.17, 0.0, 0.0), 0.014, 1.38, 1.50, 0.005)); // its handle
    d = min(d, length(p - vec3(0.0, 1.80, 0.0)) - 0.028);                   // tip
    float h0 = COLLAR_TOP + hy;                                              // the weight, riding the stake
    float hm = sd_rcyl(p, 0.074, h0, h0 + HAMMER_LEN, 0.014);
    hm = max(hm, -(length(vec2(length(p.xz) - 0.077, p.y - (h0 + 0.13))) - 0.011));
    if (hm < d) mat = 1.0;
    d = min(d, hm);
    // the drive spring from the weight up to the drum, squeezed as the weight rises
    float y0 = h0 + HAMMER_LEN, pitch = (DRUM_Y0 - y0) / 9.0;
    float yy = p.y - y0 - pitch * atan(p.z, p.x) / 6.28318;
    yy -= pitch * floor(yy / pitch + 0.5);
    float sp = length(vec2(length(p.xz) - 0.046, yy)) - 0.0065;
    sp = max(sp, max(y0 - p.y, p.y - DRUM_Y0));
    if (sp < d) mat = 2.0;
    d = min(d, sp);
    return d * TH_SCALE;
}

// radius of the thumper at height y (for its cast shadow: a body of revolution about the vertical axis)
float band_r(float y, float y0, float y1, float r, float w) {
    return r * smoothstep(y0 - w, y0 + w, y) * (1.0 - smoothstep(y1 - w, y1 + w, y));
}
float thumper_r(float yw, float hy, float w) {      // yw: metres along the axis
    float y = yw / TH_SCALE;
    w /= TH_SCALE;
    float r = band_r(y, -1.0, 1.78, 0.028, w);
    r = max(r, band_r(y, COLLAR_TOP - 0.10, COLLAR_TOP, 0.068, w));
    r = max(r, band_r(y, COLLAR_TOP + hy, COLLAR_TOP + hy + HAMMER_LEN, 0.074, w));
    r = max(r, band_r(y, COLLAR_TOP + hy + HAMMER_LEN, DRUM_Y0, 0.05, w));
    r = max(r, band_r(y, DRUM_Y0, DRUM_Y1, 0.085, w));
    r = max(r, band_r(y, DRUM_Y1, 1.57, 0.052, w));
    r = max(r, band_r(y, 1.76, 1.83, 0.028, w));
    return r * TH_SCALE;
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

    bool behind_crest = px.x > crest_x(px.y) - 1.0;   // on the thumper's rippled slope
    float lift = hammer_lift(s0, s1, t) * LIFT * s3.y;

    // ---- the sand round the stake: ring, mound, cast shadow (only where the ground is the thumper's slope) ----
    vec2 rel = px - BASE_PX;
    float pxm = FOCAL / BASE_DIST;                // photo px per metre at the stake
    float tg = dot(B, N) / dot(rd, N);
    vec3 P = rd * tg;
    vec3 q = P - B;
    float r = length(q);
    if (behind_crest && tg > 0.0 && r < 8.8) {
        // the ray meets the raised sand (ring, mound) before the flat slope: step to that surface,
        // so the shadow, the mound and the stake's cut agree; q stays the in-plane position under it
        float h = sand_height(r, s0, s1, s2, mids, t);
        float mound = 0.16 * exp(-r * r / 0.08);   // the mound the stake was driven through
        for (int it = 0; it < 2; it++) {
            float Hs = h + mound;
            float ts = (dot(B, N) + Hs) / dot(rd, N);
            q = rd * ts - B - N * Hs;
            r = length(q);
            h = sand_height(r, s0, s1, s2, mids, t);
            mound = 0.16 * exp(-r * r / 0.08);
        }
        vec3 radial = q / max(r, 1e-4);
        float e = 0.02;
        float dh = (sand_height(r + e, s0, s1, s2, mids, t) - sand_height(max(r - e, 0.0), s0, s1, s2, mids, t)) / (2.0 * e);
        float dm = -2.0 * r / 0.08 * mound;
        vec3 n = normalize(N - radial * (0.6 * dh + dm));
        float f = (0.45 + max(dot(n, L), 0.0)) / (0.45 + max(dot(N, L), 0.0));   // sun plus the sky's fill
        // the mound reads harder: its shaded side gets little of the sky
        float fm = (0.12 + max(dot(n, L), 0.0)) / (0.12 + max(dot(N, L), 0.0));
        f = mix(f, fm, smoothstep(0.01, 0.06, mound));
        float fade = 1.0 - smoothstep(5.5, 8.0, r);
        f = mix(1.0, clamp(f, 0.84, 1.12), fade);
        // parallax: the raised sand carries the photo of the slope under it
        col = photo_px(mix(px, cam_project(B + q), fade)) * f;
        // cast shadow of the thumper: where the sun ray from this ground point passes the leaning axis
        vec3 g = q + N * (h + mound);
        vec3 AX = th_axis();
        float bb = dot(L, AX), dd = dot(L, g), ee = dot(AX, g);
        float den = max(1.0 - bb * bb, 1e-4);
        float sstar = (bb * ee - dd) / den;
        if (sstar > 0.0) {
            float y = (ee - bb * dd) / den;
            float dist = length(g + sstar * L - y * AX);
            float R0 = thumper_r(y, lift, 0.0);
            float w = min(0.012 + sstar * 0.012 + pixm * tg, 0.6 * R0 + 0.012);   // penumbra: the sun's disc, the photo's softness; thin parts stay whole
            float R = thumper_r(y, lift, w);
            float sh = (1.0 - smoothstep(R - w, R + w, dist)) * smoothstep(0.0, w, R);
            sh *= step(-0.05, y) * exp(-sstar / 4.0);
            col *= mix(vec3(1.0), vec3(0.62, 0.55, 0.55), sh);
        }
        // contact: the sand right at the stake sits in its shade
        col *= 1.0 - 0.45 * exp(-r * r / 0.012);
        // the trodden, kicked-up collar round the stake: rougher, a little darker, speckled
        float collar = exp(-r * r / 0.12);
        col *= 1.0 - collar * (0.10 + 0.10 * vnoise(q.xz * 40.0));
        // the bass: the sand round the stake warms and lifts a little as the low end swells
        col *= 1.0 + 0.10 * bass * exp(-r * r / 3.0) * fade;
    }

    // ---- wind-blown sand: the highs tear spindrift off the big dune's skyline and over the face's crest, carried right ----
    float hw = highs * P_WIND();
    for (int k = 0; k < 2; k++) {
        // k 0: up off the sunlit face's top edge; k 1: over the crest, right onto the rippled slope
        float ab = k == 0 ? sky_y(px.x) - px.y : px.x - crest_x(px.y);
        bool on_edge = k == 0 ? true : (px.y > 640.0 && px.y < 2100.0);
        float bw = k == 0 ? hw : mids * P_WIND();   // highs off the top edge, mids over the crest
        float H = (k == 0 ? 18.0 : 12.0) + (k == 0 ? 90.0 : 60.0) * bw;
        if (on_edge && ab > -4.0 && ab < H * 4.0) {
            // soft plumes of sand lifted off the edge, drifting with the wind, taller as the highs rise
            float along = k == 0 ? px.x : px.y;
            float pl = fbm(vec2(along * 0.006 - t * 0.45 + float(k) * 9.0, ab * 0.022 - t * 0.12));
            float fine = 0.75 + 0.25 * vnoise(vec2(along * 0.05 - t * 2.0, ab * 0.08));
            float veil = smoothstep(0.42, 0.78, pl) * fine;
            veil *= exp(-max(ab, 0.0) / H) * smoothstep(-4.0, 2.0, ab);
            vec3 vc = k == 0 ? vec3(0.93, 0.70, 0.46) : vec3(0.92, 0.62, 0.32);
            col = mix(col, vc, clamp(veil * (0.15 + 1.4 * bw), 0.0, 0.8));
        }
    }

    // ---- glints: grains catching the sun on the lit sand, twinkling with the highs ----
    {
        vec2 cell = floor(px / 3.0);
        float hsh = hash21(cell);
        float lum = dot(col, vec3(0.3, 0.55, 0.15));
        float tw = fract(hsh * 13.0 + t * (0.6 + hsh * 1.5));
        float near = behind_crest ? 6.0 * exp(-r * r / 1.2) : 0.0;
        float on = step(1.0 - 0.004 * near * (0.1 + 2.0 * highs * highs), hash21(cell + floor(t * (0.6 + hsh * 1.5) + hsh * 7.0)));
        float g = on * smoothstep(0.32, 0.5, lum) * sin(tw * 3.14159) * step(sky_y(px.x) + 40.0, px.y);
        col += vec3(1.0, 0.78, 0.50) * g * 0.5 * P_WIND();
    }

    // ---- dust puffs from the last strikes, rising and drifting right with the wind ----
    if (rel.x > -4.0 * pxm && rel.x < 6.5 * pxm && rel.y > -4.5 * pxm && rel.y < 1.0 * pxm) {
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
            if (a < 0.0 || a > 2.0) continue;
            vec2 c = vec2(0.8 * a, 0.08 + (0.3 + 0.45 * bass) * pow(a, 0.7));
            float rad = 0.45 + 1.3 * pow(a, 0.6);
            vec2 d = (uvm - c) / vec2(rad * 1.5, rad * 0.8);
            float g = exp(-dot(d, d) * 1.6);
            float nz = fbm(uvm * 5.0 + vec2(a * 0.8, -a * 1.3) + float(k) * 7.0);
            float puff = g * smoothstep(0.25, 0.75, nz * 0.9 + g * 0.4);
            float env = smoothstep(0.0, 0.06, a) * exp(-a / 0.5);
            dens += puff * env * (0.55 + 0.45 * st);
            if (k == 0) c0x = c.x;
        }
        dens *= P_DUST();
        // lit from the left: the sun side of the puff is brighter
        vec3 dc = mix(vec3(0.92, 0.60, 0.34), vec3(0.70, 0.42, 0.24), smoothstep(-0.6, 0.6, uvm.x - c0x));   // the slope's own sand
        col = mix(col, dc, clamp(dens * 2.2, 0.0, 0.8));
    }

    // ---- the thumper ----
    if (abs(rel.x - 0.3 * pxm) < 1.0 * pxm && rel.y < 0.6 * pxm && rel.y > -3.8 * pxm) {
        // ray vs the vertical cylinder that bounds it
        vec2 o = -(B.xz + th_axis().xz * 1.2 * TH_SCALE), dxz = rd.xz;
        float A = dot(dxz, dxz), Bq = dot(o, dxz), C = dot(o, o) - 0.75 * 0.75;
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
            float sandline = 0.16 * exp(-rr * rr / 0.08) + dot(ph, N) - ph.y * 0.0;
            float cov = hit ? 1.0 : clamp((1.5 - dmin) / 1.6, 0.0, 1.0);   // edges as soft as the photo's
            cov *= step(tmin, tg + 0.5) * smoothstep(-0.01, 0.02, dot(ph, N) - 0.16 * exp(-rr * rr / 0.08));
            if (cov > 0.0) {
                vec3 n = thumper_normal(ph, lift);
                vec3 lp = th_local(ph) * TH_SCALE;   // metres in the thumper's frame
                vec3 v = -rd;
                // materials: dark weathered steel; the hammer a little lighter and worn at its edges; sand dust low down
                vec3 alb = vec3(0.052, 0.036, 0.026);
                if (mat > 0.5) alb = vec3(0.066, 0.044, 0.030);
                if (mat > 1.5) alb = vec3(0.10, 0.075, 0.055);   // the spring: oiled, brighter steel
                vec3 sandA = vec3(0.40, 0.21, 0.10);
                alb = mix(alb, sandA * 0.6, (1.0 - smoothstep(0.02, 0.45, lp.y)) * 0.5);
                alb = mix(alb, sandA * 0.12, 0.5 * smoothstep(0.3, 0.8, fbm(lp.xy * vec2(60.0, 14.0))));
                // weathering: rust blooms and grime runs down the steel, so it is not one clean colour
                float rust = smoothstep(0.45, 0.8, fbm(vec2(atan(lp.z, lp.x) * 2.0, lp.y * 9.0) + 1.7));
                alb = mix(alb, vec3(0.10, 0.050, 0.026), rust * 0.7);
                alb *= 0.75 + 0.5 * vnoise(vec2(atan(lp.z, lp.x) * 9.0, lp.y * 2.5));
                // a film of the desert's dust over everything
                alb = mix(alb, sandA * 0.25, 0.25);
                // fine sand settles on every flat top, so the tops read as pale rings from above
                alb = mix(alb, sandA * 0.75, smoothstep(0.75, 0.97, n.y) * (0.35 + 0.3 * vnoise(lp.xz * 30.0)));
                vec3 Esun = vec3(5.0, 2.7, 1.2);
                float ndl = max(dot(n, L), 0.0);
                // the sun is hidden by the hammer above for the stake below it? small: skip self-shadow, add AO near joints
                float ao = 0.65 + 0.35 * smoothstep(0.0, 0.25, lp.y);
                vec3 sky = vec3(0.06, 0.045, 0.04) * (0.5 + 0.5 * n.y);
                vec3 bounce = to_lin(vec3(0.63, 0.33, 0.17)) * 0.32 * clamp(0.65 - 0.45 * n.y, 0.0, 1.0);
                vec3 c = alb * (Esun * ndl + (sky + bounce) * ao);
                vec3 hv = normalize(L + v);
                float spec = pow(max(dot(n, hv), 0.0), mat > 0.5 ? 18.0 : 30.0) * (mat > 0.5 ? 0.6 : 0.9);
                float fres = pow(1.0 - max(dot(n, v), 0.0), 4.0);
                c += Esun * vec3(1.0, 0.8, 0.6) * spec * ndl * 0.3 * (1.0 - rust * 0.7) + bounce * fres * 0.35;
                // the low sun from behind on the left skims the edges: a warm rim
                float rim = pow(1.0 - max(dot(n, v), 0.0), 5.0) * smoothstep(-0.2, 0.3, dot(n, L));
                c += Esun * vec3(1.0, 0.75, 0.5) * rim * 0.9;
                vec3 cs = to_srgb(c);
                // a little haze over ~18 m of dusty air, and the photo's own softness and grain
                cs = mix(cs, vec3(0.80, 0.55, 0.40), 0.08);
                cs *= 1.0 + (hash21(floor(px * 1.3)) - 0.5) * 0.16;   // the photo's grain, fixed like the photo's
                col = mix(col, cs, cov);
            }
        }
    }

    // a gentle vignette, like the lens that took the photo
    vec2 vq = v_uv - 0.5;
    col *= 1.0 - 0.22 * dot(vq, vq) * 1.6;

    frag_color = vec4(col, 1.0);
}
