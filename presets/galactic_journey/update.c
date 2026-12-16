// Galactic Journey — stvis/1 WAMR simulation engine (zero imports)
// Drives cosmic wormhole warp speed, camera roll, palette drift, and 1,600 light-speed star streaks.

#include "stvis_abi.h"

#define MAX_STARS 1600u
#define PI  3.14159265358979323846f
#define TAU 6.28318530717958647692f

typedef struct {
    float angle;
    float radial;
    float z;
    float speed;
    float color_id;
    float bright;
} StarSeed;

static StvisWasmContext g_ctx;
static ParticleInstance g_stars[MAX_STARS];
static StarSeed g_seeds[MAX_STARS];

static float g_tunnel_z = 0.0f;
static float g_cam_roll = 0.0f;
static float g_color_phase = 0.15f;
static float g_bass_spring = 0.0f;
static float g_bass_vel = 0.0f;
static uint32_t g_rng = 0x57E11106u;

static inline float fast_sinf(float x) {
    float k = x * (1.0f / TAU);
    int32_t ki = (int32_t)(k >= 0.0f ? (k + 0.5f) : (k - 0.5f));
    x -= (float)ki * TAU;
    const float B = 4.0f / PI;
    const float C = -4.0f / (PI * PI);
    float y = B * x + C * x * (x < 0.0f ? -x : x);
    const float P = 0.225f;
    return P * (y * (y < 0.0f ? -y : y) - y) + y;
}

static inline float fast_cosf(float x) {
    return fast_sinf(x + PI * 0.5f);
}

static inline float clampf(float v, float lo, float hi) {
    return v < lo ? lo : (v > hi ? hi : v);
}

static inline float rand01(void) {
    uint32_t x = g_rng;
    x ^= x << 13;
    x ^= x >> 17;
    x ^= x << 5;
    g_rng = x;
    return (float)(x & 0x00FFFFFFu) * (1.0f / 16777216.0f);
}

uint32_t stvis_get_context_ptr(void) {
    g_ctx.abi_version = STVIS_ABI_VERSION;
    g_ctx.ctx_size = (uint32_t)sizeof(StvisWasmContext);
    return (uint32_t)(uintptr_t)&g_ctx;
}

void stvis_init(uint32_t seed, uint32_t ctx_ptr) {
    (void)ctx_ptr;
    g_ctx.abi_version = STVIS_ABI_VERSION;
    g_ctx.ctx_size = (uint32_t)sizeof(StvisWasmContext);
    g_rng = seed ? seed : 0x6A1AC71Cu;

    for (uint32_t i = 0; i < MAX_STARS; i++) {
        g_seeds[i].angle    = rand01() * TAU;
        g_seeds[i].radial   = 0.32f + rand01() * 1.15f;
        g_seeds[i].z        = 0.12f + rand01() * 3.4f;
        g_seeds[i].speed    = 0.65f + rand01() * 1.15f;
        g_seeds[i].color_id = rand01();
        g_seeds[i].bright   = 0.45f + rand01() * 0.85f;
    }

    g_tunnel_z = 0.0f;
    g_cam_roll = 0.0f;
    g_color_phase = 0.15f;
    g_bass_spring = 0.0f;
    g_bass_vel = 0.0f;
}

void stvis_update(uint32_t ctx_ptr) {
    StvisWasmContext *ctx = (StvisWasmContext *)(uintptr_t)ctx_ptr;
    float dt = clampf(ctx->dt, 0.001f, 0.05f);
    float playing = clampf(ctx->is_playing, 0.0f, 1.0f);
    float play_scale = 0.18f + 0.82f * playing;
    float trans = clampf(ctx->transition, 0.0f, 1.0f);
    float trans_s = trans * trans * (3.0f - 2.0f * trans);

    float tc_age = ctx->event_times[1];
    float tc_pulse = (tc_age >= 0.0f && tc_age < 1.2f) ? (1.0f - tc_age / 1.2f) * 0.55f : 0.0f;

    /* Levels arrive over their own peak (~1.0 on kicks): scaled back to the raw range this look was tuned on */
    float bass = ctx->bass * 0.31f * playing;
    float energy = (ctx->energy * 0.65f + ctx->lookahead_energy * 0.35f) * 0.27f * playing;
    float beat = ctx->beat_impulse * playing;

    float target = bass * 0.72f + beat * 0.90f + tc_pulse * 0.6f;
    float force = (target - g_bass_spring) * 165.0f - g_bass_vel * 16.0f;
    g_bass_vel += force * dt;
    g_bass_spring += g_bass_vel * dt;
    float spring = clampf(g_bass_spring, -0.15f, 1.5f);

    float warp_speed = (1.15f + energy * 1.65f + beat * 1.45f + spring * 0.45f) * play_scale;
    g_tunnel_z += warp_speed * dt;
    g_cam_roll += (0.12f + energy * 0.22f + beat * 0.12f) * dt * play_scale;
    g_color_phase += (0.20f + energy * 0.24f + beat * 0.14f + tc_pulse * 0.4f) * dt;

    float sw = ctx->screen_w > 1.0f ? ctx->screen_w : 540.0f;
    float sh = ctx->screen_h > 1.0f ? ctx->screen_h : 960.0f;
    float aspect = sw / sh;
    float scale_x = (aspect >= 1.0f) ? (1.0f / aspect) : 1.0f;
    float scale_y = (aspect >= 1.0f) ? 1.0f : aspect;

    uint32_t budget = ctx->budget_instances;
    if (budget == 0u || budget > MAX_STARS) budget = MAX_STARS;

    float streak_factor = (0.075f + energy * 0.095f + beat * 0.085f) * play_scale;
    float star_vel_mult = (0.95f + energy * 1.45f + beat * 1.25f) * play_scale;

    for (uint32_t i = 0; i < budget; i++) {
        StarSeed *s = &g_seeds[i];
        s->z -= s->speed * star_vel_mult * dt;
        if (s->z < 0.09f) {
            s->z = 2.4f + rand01() * 1.4f;
            s->angle = rand01() * TAU;
            s->radial = 0.30f + rand01() * 1.15f;
        }

        float ang = s->angle + g_cam_roll * 0.35f;
        float ca = fast_cosf(ang);
        float sa = fast_sinf(ang);

        float z_head = s->z;
        float z_tail = z_head + s->speed * streak_factor;

        float r_head = s->radial / z_head;
        float r_tail = s->radial / z_tail;

        float x1 = ca * r_head * scale_x;
        float y1 = sa * r_head * scale_y;
        float x0 = ca * r_tail * scale_x;
        float y0 = sa * r_tail * scale_y;

        float depth_fade = clampf((2.9f - z_head) * 0.55f, 0.0f, 1.0f);
        float eye_fade = clampf((r_head - 0.39f) * 5.0f, 0.0f, 1.0f);
        float intensity = s->bright * depth_fade * eye_fade * (0.68f + 0.55f * beat + 0.30f * energy) * trans_s;

        float cr, cg, cb;
        if (s->color_id < 0.55f) {
            cr = 0.85f; cg = 0.95f; cb = 1.00f;
        } else if (s->color_id < 0.78f) {
            cr = 1.00f; cg = 0.78f; cb = 0.42f;
        } else {
            cr = 0.92f; cg = 0.45f; cb = 1.00f;
        }

        /* Pack oriented streak into 32-byte ParticleInstance:
         * a_inst_0 = (x0, y0, x1, y1), a_inst_1 = (width, r, g, b) */
        ParticleInstance *out = &g_stars[i];
        out->x    = x0;
        out->y    = y0;
        out->size = x1;
        out->aux  = y1;
        out->r    = clampf((0.0020f + 0.0024f * depth_fade) * (0.85f + 0.35f * beat), 0.0014f, 0.0065f);
        out->g    = cr * intensity;
        out->b    = cg * intensity;
        out->a    = cb * intensity;
    }

    ctx->uniforms[0] = g_tunnel_z;
    ctx->uniforms[1] = g_cam_roll;
    ctx->uniforms[2] = g_color_phase;
    ctx->uniforms[3] = warp_speed;
    ctx->uniforms[4] = 0.30f + energy * 0.16f + beat * 0.14f;
    ctx->uniforms[5] = (0.90f + beat * 0.08f + tc_pulse * 0.08f) * (0.18f + 0.82f * trans_s);
    ctx->uniforms[6] = clampf(spring * 0.018f + beat * 0.012f, -0.01f, 0.04f);

    ctx->instance_count = budget;
    ctx->instance_ptr = (uint32_t)(uintptr_t)&g_stars[0];
    ctx->vertex_count = 0u;
    ctx->index_count = 0u;
}
