// A vine that climbs with the bass and puts out a leaf on each hit. Every step starts where the last one ended, which is
// why it is C. Only the path is here; the shaders do width, light and the leaf's unfolding from the times written below.
#include "stvis_abi.h"

#define POINTS 400
#define LEAVES 64
static StvisWasmContext ctx; // the host fills its inputs before each update and reads its outputs after
static MeshVertex vert[POINTS * 2];
static uint32_t idx[(POINTS - 1) * 6];
static ParticleInstance leaf[LEAVES]; // x y size birth | the stem's direction, random, side
static struct { float x, y, dx, dy, birth; } path[POINTS];
static int stem[LEAVES]; // the path point each leaf grew from, counted from the start
static int points, leaves, dropped; // dropped: how many points the far end has lost
static float x, y, dx, dy, mean, wait, side, song;
static uint32_t rnd;

static float rand01(void) { rnd ^= rnd << 13; rnd ^= rnd >> 17; rnd ^= rnd << 5; return (float)(rnd >> 8) / 16777216.0f; }

static void turn(float a) { // there is no libm: for a small angle this is enough
    float nx = dx - dy * a, ny = dy + dx * a, k = 1.0f / __builtin_sqrtf(nx * nx + ny * ny);
    dx = nx * k; dy = ny * k;
}

static int least(int a, uint32_t b) { return a < (int)b ? a : (int)b; }
static float share(int a, int b) { return a < b ? (float)a / b : 1.0f; }

static void shed(void) { // the oldest leaf goes
    leaves--;
    __builtin_memmove(leaf, leaf + 1, sizeof leaf[0] * (size_t)leaves);
    __builtin_memmove(stem, stem + 1, sizeof stem[0] * (size_t)leaves);
}

static void start(void) { // the track's own number: the same song always grows the same vine
    rnd = 1u + (uint32_t)(ctx.track_seed * 4.0e9f);
    points = leaves = dropped = 0;
    x = 0.0f; y = -0.02f; dx = 0.0f; dy = side = 1.0f; mean = wait = 0.0f;
}

uint32_t stvis_get_context_ptr(void) {
    ctx.abi_version = STVIS_ABI_VERSION;
    ctx.ctx_size = sizeof ctx;
    return (uint32_t)(uintptr_t)&ctx;
}

void stvis_init(uint32_t seed, uint32_t ctx_ptr) {
    for (uint32_t i = 0; i < POINTS - 1; i++) {
        uint32_t v = i * 2, q[6] = { v, v + 1, v + 2, v + 2, v + 1, v + 3 };
        for (int k = 0; k < 6; k++) idx[i * 6 + k] = q[k];
    }
    start();
}

void stvis_update(uint32_t ctx_ptr) {
    float dt = ctx.dt < 0.05f ? ctx.dt : 0.05f, half = 0.5f * ctx.screen_w / ctx.screen_h; // y from 0 to 1, x from -half to half
    int room = least(least(POINTS, ctx.budget_vertices / 2), ctx.budget_indices / 6), slots = least(LEAVES, ctx.budget_instances); // a weak phone gets less
    if (ctx.event_times[1] < song) start(); // seconds since the track changed: they began again
    song = ctx.event_times[1];
    if (ctx.is_playing > 0.5f) {
        mean += (ctx.bass - mean) * (dt < 0.4f ? dt / 0.4f : 1.0f);
        wait -= dt;
        if (ctx.bass > mean + 0.08f && wait < 0.0f) { // a hit: well over the last half second
            if (leaves == slots) shed();
            stem[leaves] = dropped + points;
            leaf[leaves++] = (ParticleInstance){ x, y, 0.05f + 0.05f * ctx.bass, ctx.time, dx * side, dy * side, rand01(), side };
            side = -side;
            turn(side * (0.3f + 0.5f * rand01()));
            wait = 0.16f;
        }
        float ahead = 0.16f, tx = x + dx * ahead, ty = y + dy * ahead; // near an edge it bends back to the middle
        if (tx > half || tx < -half || ty > 0.95f || (ty < 0.05f && dy < 0.0f)) turn((dx * (0.5f - y) + dy * x > 0.0f ? 5.0f : -5.0f) * dt);
        else turn(side * 1.2f * dt);
        float step = (0.03f + 0.22f * ctx.bass) * dt;
        x += dx * step; y += dy * step;
        if (!points || (x - path[points - 1].x) * (x - path[points - 1].x) + (y - path[points - 1].y) * (y - path[points - 1].y) > 0.00004f) {
            path[points].x = x; path[points].y = y; path[points].dx = dx; path[points].dy = dy;
            path[points++].birth = ctx.time;
        }
    }
    for (; points > room; dropped++) __builtin_memmove(path, path + 1, sizeof path[0] * (size_t)--points);
    while (leaves && (leaves > slots || stem[0] < dropped)) shed();
    for (int i = 0; i < points; i++) for (int k = 0; k < 2; k++) {
        MeshVertex *v = &vert[i * 2 + k];
        v->x = path[i].x; v->y = path[i].y; v->nx = -path[i].dy; v->ny = path[i].dx;
        v->u = k ? 1.0f : -1.0f; v->v = (float)i / (POINTS - 1); v->aux0 = path[i].birth; v->aux1 = (float)(points - 1 - i);
        v->aux2 = dropped ? share(i, 24) : 1.0f; // the far end fades
    }
    for (int i = 0; i < leaves; i++) { // the oldest shrink before they go, with their stem or for a new one
        float a = dropped ? share(stem[i] - dropped, 40) : 1.0f, b = share(i + 1 + slots - leaves, 8), left = a < b ? a : b;
        leaf[i].a = leaf[i].a < 0.0f ? -left : left;
    }
    ctx.uniforms[0] = x; ctx.uniforms[1] = y; // stvis_mod(0), stvis_mod(1): the tip
    ctx.vertex_count = (uint32_t)points * 2; ctx.index_count = points > 1 ? (uint32_t)(points - 1) * 6 : 0;
    ctx.instance_count = (uint32_t)leaves;
    ctx.vertex_ptr = (uint32_t)(uintptr_t)vert; ctx.index_ptr = (uint32_t)(uintptr_t)idx; ctx.instance_ptr = (uint32_t)(uintptr_t)leaf;
}
