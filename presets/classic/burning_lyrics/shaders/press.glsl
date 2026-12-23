vec2 vel(ivec2 p, ivec2 m) { return stvis_fetch(u_pass_1, clamp(p, ivec2(0), m)).xy; }
float prs(ivec2 p, ivec2 m) { return stvis_fetch(u_pass_0, clamp(p, ivec2(0), m)).x; }
float relax(ivec2 p, ivec2 m) {
    ivec2 x = ivec2(1, 0), y = ivec2(0, 1);
    p = clamp(p, ivec2(0), m);
    float div = 0.5 * (vel(p + x, m).x - vel(p - x, m).x + vel(p + y, m).y - vel(p - y, m).y);
    return (prs(p + x, m) + prs(p - x, m) + prs(p + y, m) + prs(p - y, m) - div) * 0.25;
}
