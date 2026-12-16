// Ember Lyrics — stvis/1 WAMR ember spark physics & fire modulation engine (zero imports)

#include "stvis_abi.h"

#define MAX_EMBERS   1200u
#define SIN_LUT_N    256u
#define SIN_LUT_MASK 255u
#define PI           3.14159265358979323846f
#define TAU          6.28318530717958647692f
#define INV_TAU_LUT  (256.0f / TAU)

typedef struct {
    float x;
    float y;
    float vx;
    float vy;
    float life;
    float life_rate;
    float size_var;
    float phase;
    uint32_t zone;
    uint32_t band_idx;
} Ember;

static StvisWasmContext g_ctx;
static ParticleInstance g_instances[MAX_EMBERS];
static Ember g_embers[MAX_EMBERS];
static float g_sin_lut[SIN_LUT_N];

static uint32_t g_rng = 0xF1AE2026u;
static float g_fire_time = 0.0f;
static float g_bass_spring = 0.0f;
static float g_bass_vel = 0.0f;

static inline float init_sinf(float x) {
    float k = x * (1.0f / TAU);
    int32_t ki = (int32_t)(k >= 0.0f ? (k + 0.5f) : (k - 0.5f));
    x -= (float)ki * TAU;
    const float B = 4.0f / PI;
    const float C = -4.0f / (PI * PI);
    float y = B * x + C * x * (x < 0.0f ? -x : x);
    const float P = 0.225f;
    return P * (y * (y < 0.0f ? -y : y) - y) + y;
}

static inline float fast_sinf(float x) {
    int32_t idx = (int32_t)(x * INV_TAU_LUT);
    return g_sin_lut[(uint32_t)idx & SIN_LUT_MASK];
}

static inline float fast_cosf(float x) {
    int32_t idx = (int32_t)(x * INV_TAU_LUT) + 64;
    return g_sin_lut[(uint32_t)idx & SIN_LUT_MASK];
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

static void spawn_ember(Ember *e, uint32_t idx, int initial_scatter) {
    e->zone = (idx % 100u) < 58u ? 0u : 1u;
    e->band_idx = idx & 15u;
    e->phase = rand01() * TAU;
    e->size_var = 0.55f + 1.15f * rand01();

    if (e->zone == 0u) {
        /* Bottom firebed embers */
        e->x = (rand01() * 2.0f - 1.0f) * 1.04f;
        e->y = -1.04f + rand01() * 0.30f;
        e->vy = 0.22f + 0.42f * rand01();
        e->vx = (rand01() - 0.5f) * 0.14f;
        e->life_rate = 0.24f + 0.32f * rand01();
    } else {
        /* Lyric-band crackling embers */
        e->x = (rand01() * 2.0f - 1.0f) * 0.88f;
        e->y = -0.18f + rand01() * 0.34f;
        e->vy = 0.18f + 0.36f * rand01();
        e->vx = (rand01() - 0.5f) * 0.18f;
        e->life_rate = 0.32f + 0.44f * rand01();
    }

    if (initial_scatter) {
        float age = rand01();
        e->life = age;
        e->y += e->vy * (age / e->life_rate) * 0.65f;
        if (e->y > 1.08f) e->y -= 1.85f;
    } else {
        e->life = 0.0f;
    }
}

static inline void ember_color(int palette_mode, float heat, float *r, float *g, float *b) {
    float h = clampf(heat, 0.0f, 1.35f);
    if (palette_mode == 1) {
        /* Blue Plasma: deep indigo -> electric cyan -> incandescent white-blue */
        *r = clampf(0.10f + h * h * 0.85f, 0.04f, 1.8f);
        *g = clampf(0.32f + h * 0.82f, 0.10f, 1.8f);
        *b = clampf(0.85f + h * 0.65f, 0.35f, 2.0f);
    } else if (palette_mode == 2) {
        /* Hellfire Violet: deep purple -> vivid magenta -> hot rose-white */
        *r = clampf(0.68f + h * 0.85f, 0.25f, 2.0f);
        *g = clampf(0.12f + h * h * 0.78f, 0.04f, 1.7f);
        *b = clampf(0.82f + h * 0.65f, 0.30f, 2.0f);
    } else {
        /* Classic Fire: crimson -> blazing amber-orange -> molten white-gold */
        *r = clampf(0.95f + h * 0.65f, 0.45f, 2.0f);
        *g = clampf(0.18f + h * 0.92f, 0.06f, 1.8f);
        *b = clampf(0.02f + h * h * 0.65f, 0.01f, 1.5f);
    }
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
    g_rng = seed ? seed : 0xF1AE2026u;

    for (uint32_t k = 0u; k < SIN_LUT_N; k++) {
        g_sin_lut[k] = init_sinf((float)k * (TAU / (float)SIN_LUT_N));
    }
    for (uint32_t i = 0u; i < MAX_EMBERS; i++) {
        spawn_ember(&g_embers[i], i, 1);
    }

    g_fire_time = 0.0f;
    g_bass_spring = 0.0f;
    g_bass_vel = 0.0f;
}

/* bands[] arrive over their own peak: each scaled back to the raw range this look was tuned on (bass bands were louder) */
static const float BAND_SCALE[16] = {0.35f, 0.37f, 0.39f, 0.36f, 0.31f, 0.25f, 0.19f, 0.15f,
                                     0.12f, 0.10f, 0.10f, 0.10f, 0.10f, 0.10f, 0.10f, 0.10f};

void stvis_update(uint32_t ctx_ptr) {
    StvisWasmContext *ctx = (StvisWasmContext *)(uintptr_t)ctx_ptr;
    float dt = clampf(ctx->dt, 0.001f, 0.05f);
    float playing = clampf(ctx->is_playing, 0.0f, 1.0f);
    float play_scale = 0.30f + 0.70f * playing;
    float trans = clampf(ctx->transition, 0.0f, 1.0f);
    float trans_s = trans * trans * (3.0f - 2.0f * trans);

    float fire_intensity = clampf(ctx->params[0], 0.3f, 2.0f);
    int palette_mode = (int)(ctx->params[1] + 0.5f);
    float density_param = clampf(ctx->params[2], 100.0f, (float)MAX_EMBERS);

    /* Levels arrive over their own peak (~1.0 on kicks): scaled back to the raw range this look was tuned on */
    float bass = ctx->bass * 0.31f * playing;
    float mid = (ctx->low_mid * 0.19f * 0.55f + ctx->high_mid * 0.086f * 0.45f) * playing;
    float treble = ctx->treble * 0.078f * playing;
    float energy = ctx->energy * 0.27f * playing;
    float beat = ctx->beat_impulse * playing;

    /* Snappy bass spring for organic flame surges */
    float target = bass * 0.85f + beat * 0.75f + energy * 0.25f;
    float force = (target - g_bass_spring) * 130.0f - g_bass_vel * 13.5f;
    g_bass_vel += force * dt;
    g_bass_spring += g_bass_vel * dt;
    float surge = clampf(g_bass_spring, 0.0f, 1.5f);

    g_fire_time += dt * play_scale * (0.95f + energy * 1.15f + bass * 0.80f + beat * 0.45f);
    float ft = g_fire_time;

    /* Export smooth fire modulators to shaders via stvis_mod(0..6) */
    ctx->uniforms[0] = clampf(0.45f + surge * 0.75f + energy * 0.40f, 0.25f, 2.1f);      /* fire_surge */
    ctx->uniforms[1] = ft;                                                                /* fire_time */
    ctx->uniforms[2] = (0.40f + energy * 0.28f + beat * 0.24f) * (0.65f + 0.35f * fire_intensity); /* bloom_strength */
    ctx->uniforms[3] = (0.96f + beat * 0.14f) * (0.20f + 0.80f * trans_s);               /* exposure */
    ctx->uniforms[4] = 0.50f + bass * 0.45f + treble * 0.35f;                             /* ember_glow */
    ctx->uniforms[5] = 0.45f + mid * 0.55f + bass * 0.40f;                                /* heat_wave */
    ctx->uniforms[6] = clampf(0.24f + bass * 0.16f + energy * 0.14f + beat * 0.08f, 0.18f, 0.62f); /* firebed_height */

    /* Respect both user ember_density and active quality-tier budget */
    uint32_t budget = ctx->budget_instances;
    if (budget == 0u || budget > MAX_EMBERS) budget = MAX_EMBERS;
    uint32_t active_n = (uint32_t)(density_param + 0.5f);
    if (active_n > budget) active_n = budget;

    float boost_up = 0.70f + energy * 0.80f + bass * 0.55f + beat * 0.95f;
    float intensity_scale = 0.60f + 0.40f * fire_intensity;

    for (uint32_t i = 0u; i < active_n; i++) {
        Ember *e = &g_embers[i];
        float band = ctx->bands[e->band_idx] * BAND_SCALE[e->band_idx] * playing;

        /* Buoyant rise + swirling curl drift */
        float curl_x = fast_sinf(e->y * 4.6f + ft * 2.1f + e->phase) * 0.28f
                     + fast_cosf(e->x * 3.4f - ft * 1.6f + e->phase * 0.7f) * 0.14f;
        float vy_now = e->vy * boost_up * intensity_scale * (0.85f + 0.40f * band);
        float vx_now = e->vx + curl_x * (0.55f + 0.65f * mid + 0.45f * beat);

        e->x += vx_now * dt * play_scale;
        e->y += vy_now * dt * play_scale;
        e->life += e->life_rate * dt * (0.75f + 0.45f * energy) * play_scale;

        if (e->life >= 1.0f || e->y > 1.12f || e->x < -1.15f || e->x > 1.15f) {
            spawn_ember(e, i, 0);
        }

        /* Fade in rapidly on birth, cool down smoothly towards death */
        float fade_in = clampf(e->life * 8.0f, 0.0f, 1.0f);
        float fade_out = clampf(1.0f - e->life, 0.0f, 1.0f);
        float env = fade_in * fade_out * fade_out;

        float flicker = 0.55f + 0.45f * fast_sinf(ft * 14.0f + e->phase * 4.0f);
        float heat = (1.0f - e->life * 0.78f) * (0.72f + 0.38f * flicker) + beat * 0.30f + band * 0.20f;

        float r_col, g_col, b_col;
        ember_color(palette_mode, heat, &r_col, &g_col, &b_col);
        float bright = (0.75f + 0.85f * flicker + beat * 0.55f) * intensity_scale;
        r_col *= bright;
        g_col *= bright;
        b_col *= bright;

        float sz = (0.0040f + 0.0075f * e->size_var) * (0.55f + 0.55f * fade_out) * (0.85f + 0.35f * beat);
        float stretch = clampf(1.0f + vy_now * 1.65f, 1.0f, 3.2f);

        ParticleInstance *out = &g_instances[i];
        out->x = e->x;
        out->y = e->y;
        out->size = sz;
        out->aux = stretch;
        out->r = r_col;
        out->g = g_col;
        out->b = b_col;
        out->a = clampf(env * (0.55f + 0.45f * flicker) * trans_s, 0.0f, 1.4f);
    }

    ctx->instance_count = active_n;
    ctx->instance_ptr = (uint32_t)(uintptr_t)&g_instances[0];
    ctx->vertex_count = 0u;
    ctx->index_count = 0u;
}
