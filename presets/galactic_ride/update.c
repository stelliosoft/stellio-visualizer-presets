// Galactic Ride — stvis/1 WAMR update module (zero imports)
// Drives: highway speed/scroll, beat-driven cockpit suspension vibration,
// 3-act nebula evolution, drifting planets, speedometer needles, and 3D warp stars.

#include "stvis_abi.h"

#define MAX_PARTICLES 1024u
#define PI  3.14159265358979323846f
#define TAU 6.28318530717958647692f

typedef struct {
    float x, y, z;
    float speed;
    float size;
    float hue;
    float phase;
} StarSeed;

static StvisWasmContext g_ctx;
static ParticleInstance g_instances[MAX_PARTICLES];
static StarSeed g_stars[MAX_PARTICLES];

static float g_road_z = 0.0f;
static float g_vib_y = 0.0f;
static float g_vib_vy = 0.0f;
static float g_vib_x = 0.0f;
static float g_vib_vx = 0.0f;
static float g_smooth_speed = 0.55f;
static float g_smooth_rpm = 0.40f;
static float g_sim_time = 0.0f;
static uint32_t g_rng = 0xCAFEBABEu;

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
    g_rng = seed ? seed : 0x57E1110u;

    for (uint32_t i = 0; i < MAX_PARTICLES; i++) {
        float ang = rand01() * PI;
        float rad = 0.14f + 1.35f * rand01();
        g_stars[i].x = fast_cosf(ang) * rad * 1.45f;
        g_stars[i].y = fast_sinf(ang) * rad * 0.95f - 0.06f;
        g_stars[i].z = 0.15f + rand01() * 3.85f;
        g_stars[i].speed = 0.55f + rand01() * 0.85f;
        g_stars[i].size = 0.6f + rand01() * 1.2f;
        g_stars[i].hue = rand01();
        g_stars[i].phase = rand01() * TAU;
    }

    g_road_z = 0.0f;
    g_vib_y = g_vib_vy = 0.0f;
    g_vib_x = g_vib_vx = 0.0f;
    g_smooth_speed = 0.45f;
    g_smooth_rpm = 0.35f;
    g_sim_time = 0.0f;
}

void stvis_update(uint32_t ctx_ptr) {
    StvisWasmContext *ctx = (StvisWasmContext *)(uintptr_t)ctx_ptr;
    float dt = clampf(ctx->dt, 0.001f, 0.05f);
    float playing = clampf(ctx->is_playing, 0.0f, 1.0f);
    float play_scale = 0.18f + 0.82f * playing;
    float trans = clampf(ctx->transition, 0.0f, 1.0f);
    float trans_s = trans * trans * (3.0f - 2.0f * trans);

    float tc_age = ctx->event_times[1];
    float tc_pulse = (tc_age >= 0.0f && tc_age < 1.2f) ? (1.0f - tc_age / 1.2f) * 0.4f : 0.0f;

    g_sim_time += dt * play_scale;
    float t = g_sim_time;

    /* Levels arrive over their own peak (~1.0 on kicks): scaled back to the raw range this look was tuned on */
    float bass = ctx->bass * 0.31f * playing;
    float treble = ctx->treble * 0.078f * playing;
    float energy = ctx->energy * 0.27f * playing;
    float beat = ctx->beat_impulse * playing;

    float target_speed = (0.35f + 0.65f * playing) * (1.0f + energy * 0.85f + beat * 0.25f);
    g_smooth_speed = lerpf(g_smooth_speed, target_speed, clampf(dt * 5.0f, 0.0f, 1.0f));
    g_road_z += g_smooth_speed * 6.8f * dt;

    /* Suspension spring reacting to bass/beat + asphalt rumble */
    float rumble_y = (fast_sinf(t * 29.0f) * 0.4f + fast_sinf(t * 47.0f) * 0.3f) * (0.0007f + energy * 0.0011f) * playing;
    float beat_kick = -(beat * beat + tc_pulse * 0.5f) * 0.0065f;
    float fy = (beat_kick + rumble_y - g_vib_y) * 260.0f - g_vib_vy * 18.0f;
    g_vib_vy += fy * dt;
    g_vib_y += g_vib_vy * dt;

    float rumble_x = (fast_sinf(t * 19.3f) * (0.0005f + energy * 0.0009f) + fast_sinf(t * 1.4f) * 0.0022f) * playing;
    float fx = (rumble_x - g_vib_x) * 180.0f - g_vib_vx * 16.0f;
    g_vib_vx += fx * dt;
    g_vib_x += g_vib_vx * dt;

    float target_rpm = clampf(0.18f + (0.10f + bass * 0.42f + beat * 0.28f + 0.06f * fast_sinf(t * 4.5f)) * playing, 0.15f, 0.96f);
    g_smooth_rpm = lerpf(g_smooth_rpm, target_rpm, clampf(dt * 12.0f, 0.0f, 1.0f));

    /* Smooth looping 3-act nebula cycle (every 10s) */
    float cyc = t * 0.1f;
    float act_phase = cyc - (float)((int32_t)cyc);
    if (act_phase < 0.0f) act_phase += 1.0f;
    float w_aurora = smoothstepf(0.24f, 0.38f, act_phase) * (1.0f - smoothstepf(0.62f, 0.74f, act_phase));
    float w_crimson = smoothstepf(0.64f, 0.78f, act_phase) * (1.0f - smoothstepf(0.92f, 1.0f, act_phase));
    float w_blue = clampf(1.0f - w_aurora - w_crimson, 0.0f, 1.0f);

    float neb_r = w_blue * 0.38f + w_aurora * 0.98f + w_crimson * 0.88f;
    float neb_g = w_blue * 0.52f + w_aurora * 0.38f + w_crimson * 0.24f;
    float neb_b = w_blue * 0.96f + w_aurora * 0.72f + w_crimson * 0.16f;
    float neb_boost = 0.75f + 0.35f * energy + 0.25f * beat + tc_pulse * 0.25f;

    float p1_u = smoothstepf(0.12f, 0.42f, act_phase);
    float p1_out = 1.0f - smoothstepf(0.55f, 0.72f, act_phase);

    ctx->uniforms[0]  = g_road_z;
    ctx->uniforms[1]  = g_smooth_speed;
    ctx->uniforms[2]  = g_vib_x;
    ctx->uniforms[3]  = g_vib_y;
    ctx->uniforms[4]  = clampf(0.32f + (g_smooth_speed - 1.0f) * 0.55f, 0.15f, 0.95f);
    ctx->uniforms[5]  = g_smooth_rpm;
    ctx->uniforms[6]  = neb_r * neb_boost;
    ctx->uniforms[7]  = neb_g * neb_boost;
    ctx->uniforms[8]  = neb_b * neb_boost;
    ctx->uniforms[9]  = act_phase;
    ctx->uniforms[10] = lerpf(0.38f, 0.21f, p1_u);
    ctx->uniforms[11] = lerpf(0.41f, 0.33f, p1_u);
    ctx->uniforms[12] = lerpf(0.022f, 0.072f, p1_u);
    ctx->uniforms[13] = smoothstepf(0.08f, 0.22f, act_phase) * p1_out;
    ctx->uniforms[14] = 0.52f + energy * 0.22f + beat * 0.18f;
    ctx->uniforms[15] = (1.05f + beat * 0.08f + tc_pulse * 0.10f) * (0.20f + 0.80f * trans_s);

    uint32_t budget = ctx->budget_instances;
    if (budget == 0u || budget > MAX_PARTICLES) budget = MAX_PARTICLES;

    const float vp_x = 0.0f;
    const float vp_y = 0.22f;
    for (uint32_t i = 0; i < budget; i++) {
        StarSeed *s = &g_stars[i];
        s->z -= s->speed * (0.45f + g_smooth_speed * 0.65f) * dt;
        if (s->z < 0.12f) {
            s->z += 3.85f;
        }

        float inv_z = 1.0f / s->z;
        float sx = vp_x + s->x * inv_z * 0.55f;
        float sy = vp_y + s->y * inv_z * 0.55f;

        float fade_far = smoothstepf(3.9f, 2.6f, s->z);
        float fade_near = smoothstepf(0.12f, 0.45f, s->z);
        float twinkle = 0.65f + 0.35f * fast_sinf(t * 5.2f + s->phase);
        float a = fade_far * fade_near * twinkle * (0.55f + treble * 0.45f);
        if (sy < -0.18f) a = 0.0f;

        ParticleInstance *out = &g_instances[i];
        out->x = sx;
        out->y = sy;
        out->size = (0.0022f + 0.0038f * s->size) * clampf(inv_z * 0.85f, 0.3f, 2.2f);
        out->aux = 0.85f + beat * 0.45f + treble * 0.45f;
        out->r = lerpf(1.0f, neb_r, 0.40f + 0.25f * s->hue);
        out->g = lerpf(0.95f, neb_g, 0.40f + 0.25f * s->hue);
        out->b = lerpf(1.0f, neb_b, 0.40f + 0.25f * s->hue);
        out->a = clampf(a * trans_s, 0.0f, 1.0f);
    }

    ctx->instance_count = budget;
    ctx->instance_ptr = (uint32_t)(uintptr_t)&g_instances[0];
    ctx->vertex_count = 0u;
    ctx->index_count = 0u;
}
