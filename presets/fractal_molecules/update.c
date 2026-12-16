// Fractal Molecules Deep-Zoom — stvis/1 WAMR choreography engine (zero imports)

#include "stvis_abi.h"

#define PI  3.14159265358979323846f
#define TAU 6.28318530717958647692f

static StvisWasmContext g_ctx;

static float g_zoom_z = 0.0f;
static float g_cam_roll = 0.0f;
static float g_palette_shift = 0.08f;
static float g_bass_spring = 0.0f;
static float g_bass_vel = 0.0f;
static float g_mid_smooth = 0.0f;
static float g_treble_smooth = 0.0f;
static float g_fold_phase = 0.0f;
static float g_bond_phase = 0.0f;
static float g_sim_time = 0.0f;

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

uint32_t stvis_get_context_ptr(void) {
    g_ctx.abi_version = STVIS_ABI_VERSION;
    g_ctx.ctx_size = (uint32_t)sizeof(StvisWasmContext);
    return (uint32_t)(uintptr_t)&g_ctx;
}

void stvis_init(uint32_t seed, uint32_t ctx_ptr) {
    (void)seed;
    (void)ctx_ptr;
    g_ctx.abi_version = STVIS_ABI_VERSION;
    g_ctx.ctx_size = (uint32_t)sizeof(StvisWasmContext);
    g_zoom_z = 0.0f;
    g_cam_roll = 0.0f;
    g_palette_shift = 0.08f;
    g_bass_spring = 0.0f;
    g_bass_vel = 0.0f;
    g_mid_smooth = 0.0f;
    g_treble_smooth = 0.0f;
    g_fold_phase = 0.0f;
    g_bond_phase = 0.0f;
    g_sim_time = 0.0f;
}

void stvis_update(uint32_t ctx_ptr) {
    StvisWasmContext *ctx = (StvisWasmContext *)(uintptr_t)ctx_ptr;
    float dt = clampf(ctx->dt, 0.001f, 0.05f);
    float playing = clampf(ctx->is_playing, 0.0f, 1.0f);
    float play_scale = 0.16f + 0.84f * playing;
    float trans = clampf(ctx->transition, 0.0f, 1.0f);
    float trans_s = trans * trans * (3.0f - 2.0f * trans);

    float tc_age = ctx->event_times[1];
    float tc_pulse = (tc_age >= 0.0f && tc_age < 1.5f) ? (1.0f - tc_age / 1.5f) * 0.50f : 0.0f;

    g_sim_time += dt * play_scale;
    float t = g_sim_time;

    /* Levels arrive over their own peak (~1.0 on kicks): scaled back to the raw range this look was tuned on */
    float bass = ctx->bass * 0.31f * playing;
    float mid = (ctx->low_mid * 0.19f * 0.55f + ctx->high_mid * 0.086f * 0.45f) * playing;
    float treble = ctx->treble * 0.078f * playing;
    float energy = ctx->energy * 0.27f * playing;
    float beat = ctx->beat_impulse * playing;

    float target = bass * 0.75f + beat * 0.85f + tc_pulse * 0.6f;
    float force = (target - g_bass_spring) * 150.0f - g_bass_vel * 15.0f;
    g_bass_vel += force * dt;
    g_bass_spring += g_bass_vel * dt;
    float spring = clampf(g_bass_spring, -0.15f, 1.5f);

    g_mid_smooth += (mid - g_mid_smooth) * clampf(dt * 8.0f, 0.0f, 1.0f);
    g_treble_smooth += (treble - g_treble_smooth) * clampf(dt * 12.0f, 0.0f, 1.0f);

    float zoom_speed = (0.72f + energy * 0.95f + beat * 0.65f + spring * 0.25f) * play_scale;
    g_zoom_z += zoom_speed * dt;
    g_cam_roll += (0.14f + energy * 0.24f + beat * 0.16f) * dt * play_scale;

    float sway_x = 0.22f * fast_sinf(t * 0.55f) + 0.08f * fast_cosf(t * 1.15f);
    float sway_y = 0.22f * fast_cosf(t * 0.47f) + 0.08f * fast_sinf(t * 0.95f);

    g_fold_phase += (0.28f + g_mid_smooth * 0.42f + beat * 0.22f) * dt * play_scale;
    float fold_a1 = 0.46f + 0.22f * fast_sinf(g_fold_phase) + spring * 0.08f;
    float fold_a2 = 0.34f + 0.18f * fast_cosf(g_fold_phase * 0.77f + 0.6f) + g_treble_smooth * 0.09f;

    float fold_scale = 1.86f + 0.08f * fast_sinf(t * 0.62f) + spring * 0.05f;
    float atom_scale = 0.94f + spring * 0.16f + beat * 0.08f;

    g_palette_shift += (0.045f + energy * 0.075f + beat * 0.055f + tc_pulse * 0.14f) * dt;
    g_bond_phase += (2.4f + energy * 3.2f + beat * 2.5f) * dt * play_scale;

    ctx->uniforms[0]  = g_zoom_z;
    ctx->uniforms[1]  = g_cam_roll;
    ctx->uniforms[2]  = sway_x;
    ctx->uniforms[3]  = sway_y;
    ctx->uniforms[4]  = fold_a1;
    ctx->uniforms[5]  = fold_a2;
    ctx->uniforms[6]  = fold_scale;
    ctx->uniforms[7]  = atom_scale;
    ctx->uniforms[8]  = g_palette_shift;
    ctx->uniforms[9]  = g_bond_phase;
    ctx->uniforms[10] = clampf(0.35f + energy * 0.45f + beat * 0.65f + tc_pulse * 0.4f, 0.2f, 1.5f);
    ctx->uniforms[11] = 1.38f - clampf(spring * 0.12f + beat * 0.06f, 0.0f, 0.22f);
    ctx->uniforms[12] = 0.34f + energy * 0.20f + beat * 0.18f;
    ctx->uniforms[13] = (0.90f + beat * 0.10f) * (0.18f + 0.82f * trans_s);
    ctx->uniforms[14] = g_mid_smooth;
    ctx->uniforms[15] = (float)ctx->quality_tier;

    ctx->instance_count = 0u;
    ctx->vertex_count = 0u;
    ctx->index_count = 0u;
}
