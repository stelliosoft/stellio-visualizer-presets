// Dark Forest — stvis/1 WAMR update module (zero imports)
// Drives: 7-layer 2.5D forest camera glide, beat-reactive camera breath/zoom/fog pulse,
// and 420 drifting luminous cyan fireflies.

#include "stvis_abi.h"

#define MAX_PARTICLES 420u
#define PI  3.14159265358979323846f
#define TAU 6.28318530717958647692f

typedef struct {
    float x, y, z;
    float speed_z;
    float drift_freq;
    float phase;
    float size;
    float hue;
} FireflySeed;

static StvisWasmContext g_ctx;
static ParticleInstance g_instances[MAX_PARTICLES];
static FireflySeed g_flies[MAX_PARTICLES];

static float g_cam_z = 0.0f;
static float g_zoom_spring = 0.0f;
static float g_zoom_vel = 0.0f;
static float g_fog_smooth = 0.3f;
static float g_sim_time = 0.0f;
static uint32_t g_rng = 0xD42F04E5u;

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

static inline float lerpf(float a, float b, float t) {
    return a + (b - a) * t;
}

static inline float smoothstepf(float e0, float e1, float x) {
    float t = clampf((x - e0) / (e1 - e0), 0.0f, 1.0f);
    return t * t * (3.0f - 2.0f * t);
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
    g_rng = seed ? seed : 0xF02E5701u;

    for (uint32_t i = 0; i < MAX_PARTICLES; i++) {
        int clustered = (i < (MAX_PARTICLES * 55u) / 100u);
        if (clustered) {
            float rx = (rand01() + rand01() - 1.0f) * 0.72f;
            float ry = (rand01() + rand01() - 1.0f) * 0.42f + 0.14f;
            g_flies[i].x = rx;
            g_flies[i].y = ry;
            g_flies[i].z = 1.4f + rand01() * 3.6f;
        } else {
            g_flies[i].x = (rand01() * 2.0f - 1.0f) * 1.9f;
            g_flies[i].y = (rand01() * 2.0f - 1.0f) * 0.78f + 0.05f;
            g_flies[i].z = 0.55f + rand01() * 4.45f;
        }
        g_flies[i].speed_z = 0.22f + rand01() * 0.34f;
        g_flies[i].drift_freq = 0.8f + rand01() * 1.8f;
        g_flies[i].phase = rand01() * TAU;
        g_flies[i].size = 0.55f + rand01() * 1.35f;
        g_flies[i].hue = rand01();
    }

    g_cam_z = 0.0f;
    g_zoom_spring = 0.0f;
    g_zoom_vel = 0.0f;
    g_fog_smooth = 0.3f;
    g_sim_time = 0.0f;
}

void stvis_update(uint32_t ctx_ptr) {
    StvisWasmContext *ctx = (StvisWasmContext *)(uintptr_t)ctx_ptr;
    float dt = clampf(ctx->dt, 0.001f, 0.05f);
    float playing = clampf(ctx->is_playing, 0.0f, 1.0f);
    float play_scale = 0.20f + 0.80f * playing;
    float trans = clampf(ctx->transition, 0.0f, 1.0f);
    float trans_s = trans * trans * (3.0f - 2.0f * trans);

    float tc_age = ctx->event_times[1];
    float tc_pulse = (tc_age >= 0.0f && tc_age < 1.5f) ? (1.0f - tc_age / 1.5f) * 0.45f : 0.0f;

    g_sim_time += dt * play_scale;
    float t = g_sim_time;

    /* Levels arrive over their own peak (~1.0 on kicks): scaled back to the raw range this look was tuned on */
    float bass = ctx->bass * 0.31f * playing;
    float mid = (ctx->low_mid * 0.19f * 0.55f + ctx->high_mid * 0.086f * 0.45f) * playing;
    float treble = ctx->treble * 0.078f * playing;
    float energy = ctx->energy * 0.27f * playing;
    float beat = ctx->beat_impulse * playing;

    g_cam_z += (0.42f + energy * 0.22f + beat * 0.14f) * dt * play_scale;

    float z_target = bass * 0.45f + beat * 0.75f + tc_pulse * 0.5f;
    float z_force = (z_target - g_zoom_spring) * 120.0f - g_zoom_vel * 14.0f;
    g_zoom_vel += z_force * dt;
    g_zoom_spring += g_zoom_vel * dt;
    float zoom_pulse = clampf(g_zoom_spring * 0.045f, -0.01f, 0.065f);

    float fog_target = 0.25f + energy * 0.55f + beat * 0.40f + tc_pulse * 0.35f;
    g_fog_smooth = lerpf(g_fog_smooth, fog_target, clampf(dt * 6.5f, 0.0f, 1.0f));

    float cam_x = 0.032f * fast_sinf(t * 0.58f) + 0.012f * fast_sinf(t * 1.37f);
    float cam_y = 0.014f * fast_cosf(t * 0.74f) - beat * 0.006f;

    ctx->uniforms[0] = g_cam_z;
    ctx->uniforms[1] = cam_x;
    ctx->uniforms[2] = cam_y;
    ctx->uniforms[3] = zoom_pulse;
    ctx->uniforms[4] = g_fog_smooth;
    ctx->uniforms[5] = 0.65f + mid * 0.45f + beat * 0.35f + tc_pulse * 0.35f;
    ctx->uniforms[6] = 0.58f + energy * 0.25f + beat * 0.18f;
    ctx->uniforms[7] = (1.08f + beat * 0.08f) * (0.18f + 0.82f * trans_s);

    uint32_t budget = ctx->budget_instances;
    if (budget == 0u || budget > MAX_PARTICLES) budget = MAX_PARTICLES;

    for (uint32_t i = 0; i < budget; i++) {
        FireflySeed *f = &g_flies[i];
        f->z -= f->speed_z * (0.65f + energy * 0.55f) * dt * play_scale;
        if (f->z < 0.45f) {
            f->z += 4.55f;
        }

        float dx = 0.14f * fast_sinf(t * f->drift_freq + f->phase);
        float dy = 0.09f * fast_cosf(t * (f->drift_freq * 0.83f) + f->phase * 1.4f);

        float inv_z = 1.0f / f->z;
        float zoom = 1.0f + zoom_pulse * 2.2f;
        float sx = ((f->x + dx) - cam_x * 2.2f) * inv_z * 1.25f * zoom;
        float sy = ((f->y + dy) - cam_y * 2.2f) * inv_z * 1.25f * zoom;

        float fade_far = smoothstepf(5.0f, 3.2f, f->z);
        float fade_near = smoothstepf(0.45f, 1.05f, f->z);
        float twinkle = 0.45f + 0.55f * fast_sinf(t * (2.6f + f->drift_freq * 1.4f) + f->phase * 2.3f);
        float spark = twinkle * twinkle;
        float a = fade_far * fade_near * (0.35f + 0.65f * spark) * (0.75f + treble * 0.45f + beat * 0.25f);

        ParticleInstance *out = &g_instances[i];
        out->x = sx;
        out->y = sy;
        out->size = (0.0045f + 0.0075f * f->size) * clampf(inv_z * 1.15f, 0.35f, 2.8f) * (0.85f + beat * 0.22f);
        out->aux = 0.90f + spark * 0.85f + beat * 0.35f;
        out->r = lerpf(0.18f, 0.65f, f->hue * 0.6f + spark * 0.4f);
        out->g = lerpf(0.82f, 0.98f, f->hue * 0.4f + spark * 0.5f);
        out->b = 1.05f;
        out->a = clampf(a * trans_s, 0.0f, 1.15f);
    }

    ctx->instance_count = budget;
    ctx->instance_ptr = (uint32_t)(uintptr_t)&g_instances[0];
    ctx->vertex_count = 0u;
    ctx->index_count = 0u;
}
