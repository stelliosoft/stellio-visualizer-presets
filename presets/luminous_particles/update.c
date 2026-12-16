// Luminous 3D Particles — stvis/1 WAMR particle physics engine (zero imports)
// Multi-shell 3D spherical harmonic orb + tilted galaxy ribbons + beat shockwaves.

#include "stvis_abi.h"

#define MAX_PARTICLES 4096u
#define SIN_LUT_N     256u
#define SIN_LUT_MASK  255u
#define INV_TAU_LUT   (256.0f / 6.28318530717958647692f)
#define PI  3.14159265358979323846f
#define TAU 6.28318530717958647692f

typedef struct {
    float theta;
    float phi;
    float radius;
    float speed;
    float phase;
    float size_var;
    uint32_t layer;
    float band_idx;
} ParticleSeed;

static StvisWasmContext g_ctx;
static ParticleInstance g_instances[MAX_PARTICLES];
static ParticleSeed g_seeds[MAX_PARTICLES];

static float g_rot_y = 0.0f;
static float g_rot_x = 0.25f;
static float g_rot_z = 0.0f;
static float g_bass_spring = 0.0f;
static float g_bass_vel = 0.0f;
static float g_shock_radius = 0.0f;
static float g_shock_energy = 0.0f;
static float g_hue_drift = 0.0f;
static float g_sim_time = 0.0f;
static uint32_t g_rng = 0x13579BDFu;
static float g_sin_lut[SIN_LUT_N];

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

static inline float fast_fabsf(float x) {
    return x < 0.0f ? -x : x;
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

static inline void palette(float t, float shift, float *r, float *g, float *b) {
    float ph = t + shift;
    float cr = 0.32f + 0.48f * fast_cosf(TAU * (ph + 0.68f));
    float cg = 0.42f + 0.50f * fast_cosf(TAU * (ph + 0.30f));
    float cb = 0.62f + 0.38f * fast_cosf(TAU * (ph + 0.02f));
    *r = clampf(cr, 0.03f, 1.0f);
    *g = clampf(cg, 0.05f, 1.0f);
    *b = clampf(cb, 0.14f, 1.0f);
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
    g_rng = seed ? seed : 0xCAFEBABEu;
    for (uint32_t k = 0; k < SIN_LUT_N; k++) {
        g_sin_lut[k] = init_sinf((float)k * (TAU / (float)SIN_LUT_N));
    }

    uint32_t count = MAX_PARTICLES;
    uint32_t n0 = (count * 30u) / 100u;
    uint32_t n1 = (count * 30u) / 100u;
    uint32_t n2 = (count * 22u) / 100u;

    const float golden_angle = 2.39996322972865332f;

    for (uint32_t i = 0; i < count; i++) {
        ParticleSeed *s = &g_seeds[i];
        s->phase = rand01() * TAU;
        s->size_var = 0.65f + 0.85f * rand01();

        if (i < n0) {
            float u = ((float)i + 0.5f) / (float)n0;
            float y = 1.0f - 2.0f * u;
            s->layer = 0;
            s->theta = (float)i * golden_angle + (rand01() - 0.5f) * 0.08f;
            s->phi = clampf(y + (rand01() - 0.5f) * 0.03f, -0.999f, 0.999f);
            s->radius = 0.34f + (rand01() - 0.5f) * 0.045f;
            s->speed = 0.22f + 0.12f * rand01();
            s->band_idx = (float)(i % 6u);
        } else if (i < n0 + n1) {
            uint32_t j = i - n0;
            float u = ((float)j + 0.5f) / (float)n1;
            float y = 1.0f - 2.0f * u;
            s->layer = 1;
            s->theta = (float)j * golden_angle + (rand01() - 0.5f) * 0.12f;
            s->phi = clampf(y + (rand01() - 0.5f) * 0.04f, -0.999f, 0.999f);
            s->radius = 0.51f + (rand01() - 0.5f) * 0.055f;
            s->speed = -0.18f - 0.10f * rand01();
            s->band_idx = 4.0f + (float)(j % 8u);
        } else if (i < n0 + n1 + n2) {
            uint32_t j = i - n0 - n1;
            float u = ((float)j + 0.5f) / (float)n2;
            float y = 1.0f - 2.0f * u;
            s->layer = 2;
            s->theta = (float)j * golden_angle + (rand01() - 0.5f) * 0.16f;
            s->phi = clampf(y + (rand01() - 0.5f) * 0.05f, -0.999f, 0.999f);
            s->radius = 0.68f + (rand01() - 0.5f) * 0.08f;
            s->speed = 0.14f + 0.16f * rand01();
            s->band_idx = 8.0f + (float)(j % 8u);
        } else {
            uint32_t j = i - n0 - n1 - n2;
            uint32_t arm = j % 3u;
            float radial = rand01();
            radial = radial * radial;
            float r = 0.55f + radial * 0.92f;
            float arm_angle = ((float)arm * TAU / 3.0f) + r * 3.4f + (rand01() - 0.5f) * (0.45f + 0.55f * radial);
            s->layer = 3;
            s->theta = arm_angle;
            s->phi = (rand01() - 0.5f) * (0.18f + 0.40f * radial);
            s->radius = r;
            s->speed = (0.35f / (0.4f + r)) * (0.8f + 0.4f * rand01());
            s->band_idx = (float)(j % 16u);
        }
    }

    g_rot_y = 0.0f;
    g_rot_x = 0.22f;
    g_rot_z = 0.0f;
    g_bass_spring = 0.0f;
    g_bass_vel = 0.0f;
    g_shock_radius = 0.0f;
    g_shock_energy = 0.0f;
    g_hue_drift = 0.0f;
    g_sim_time = 0.0f;
}

/* bands[] arrive over their own peak: each scaled back to the raw range this look was tuned on (bass bands were louder) */
static const float BAND_SCALE[16] = {0.35f, 0.37f, 0.39f, 0.36f, 0.31f, 0.25f, 0.19f, 0.15f,
                                     0.12f, 0.10f, 0.10f, 0.10f, 0.10f, 0.10f, 0.10f, 0.10f};

void stvis_update(uint32_t ctx_ptr) {
    StvisWasmContext *ctx = (StvisWasmContext *)(uintptr_t)ctx_ptr;
    float dt = clampf(ctx->dt, 0.001f, 0.05f);
    float playing = clampf(ctx->is_playing, 0.0f, 1.0f);
    float play_scale = 0.22f + 0.78f * playing;
    float trans = clampf(ctx->transition, 0.0f, 1.0f);
    float trans_s = trans * trans * (3.0f - 2.0f * trans);

    /* Subtle luminous pulse on track change */
    float tc_age = ctx->event_times[1];
    float tc_pulse = (tc_age >= 0.0f && tc_age < 1.5f) ? (1.0f - tc_age / 1.5f) * (1.0f - tc_age / 1.5f) * 0.55f : 0.0f;

    g_sim_time += dt * play_scale;
    float t = g_sim_time;

    /* Levels arrive over their own peak (~1.0 on kicks): scaled back to the raw range this look was tuned on */
    float bass = ctx->bass * 0.31f * playing;
    float mid = (ctx->low_mid * 0.19f * 0.55f + ctx->high_mid * 0.086f * 0.45f) * playing;
    float treble = ctx->treble * 0.078f * playing;
    float energy = ctx->energy * 0.27f * playing;
    float beat = ctx->beat_impulse * playing;

    /* Spring physics for snappy, musical bass breathing */
    float target = bass * 0.9f + beat * 0.65f + tc_pulse * 0.6f;
    float force = (target - g_bass_spring) * 140.0f - g_bass_vel * 14.0f;
    g_bass_vel += force * dt;
    g_bass_spring += g_bass_vel * dt;
    float breath = clampf(g_bass_spring, -0.2f, 1.4f);

    /* Beat shockwave ring propagation */
    if ((beat > 0.72f || tc_pulse > 0.45f) && g_shock_energy < 0.45f) {
        g_shock_radius = 0.28f;
        g_shock_energy = 1.0f;
    }
    g_shock_radius += (0.85f + energy * 0.6f) * dt * play_scale;
    g_shock_energy *= (1.0f - 2.2f * dt);
    if (g_shock_energy < 0.001f) g_shock_energy = 0.0f;

    /* Smooth camera / orb rotation driven by musical energy & user spin_speed param */
    float spin_scale = clampf(ctx->params[2], 0.0f, 2.5f);
    int color_mode = (int)(ctx->params[1] + 0.5f);
    float mode_shift = (color_mode == 1) ? 0.28f : ((color_mode == 2) ? 0.62f : 0.0f);
    g_rot_y += (0.28f + energy * 0.65f + beat * 0.4f) * dt * play_scale * spin_scale;
    g_rot_x = 0.26f + 0.22f * fast_sinf(t * 0.43f) + mid * 0.14f;
    g_rot_z += (0.09f + mid * 0.18f) * dt * play_scale * spin_scale;
    g_hue_drift += (0.035f + energy * 0.065f + beat * 0.08f + tc_pulse * 0.15f) * dt;

    float cy = fast_cosf(g_rot_y), sy = fast_sinf(g_rot_y);
    float cx = fast_cosf(g_rot_x), sx = fast_sinf(g_rot_x);
    float cz = fast_cosf(g_rot_z), sz = fast_sinf(g_rot_z);

    /* Dynamic aspect handling for portrait, landscape, or square viewports */
    float sw = ctx->screen_w > 1.0f ? ctx->screen_w : 540.0f;
    float sh = ctx->screen_h > 1.0f ? ctx->screen_h : 960.0f;
    float aspect = sw / sh;
    float aspect_x = (aspect > 1.0f) ? (1.0f / aspect) : 1.0f;
    float aspect_y = (aspect > 1.0f) ? 1.0f : aspect;
    const float cam_dist = 2.75f;

    /* Determine active particle count respecting degradation-tier budget */
    uint32_t budget = ctx->budget_instances;
    if (budget == 0u || budget > MAX_PARTICLES) budget = MAX_PARTICLES;
    uint32_t stride = 1u;
    if (budget < MAX_PARTICLES) {
        /* Stride across all 4 layers evenly so Balanced/Low-End keeps all shells + ribbons */
        stride = (MAX_PARTICLES + budget - 1u) / budget;
    }

    /* Uniforms mapped to shader stvis_mod(0..6) */
    ctx->uniforms[0] = clampf(0.78f - beat * 0.05f + (1.0f - energy) * 0.04f, 0.70f, 0.83f); /* trail_decay */
    ctx->uniforms[1] = 1.0018f + bass * 0.0038f + beat * 0.0045f;                            /* trail_zoom */
    ctx->uniforms[2] = 0.42f + energy * 0.24f + beat * 0.20f;                                /* bloom_strength */
    ctx->uniforms[3] = (0.92f + beat * 0.14f + tc_pulse * 0.12f) * (0.15f + 0.85f * trans_s);/* exposure */
    ctx->uniforms[4] = 0.004f + beat * 0.006f;                                               /* bg_r */
    ctx->uniforms[5] = 0.009f + mid * 0.008f;                                                /* bg_g */
    ctx->uniforms[6] = 0.022f + energy * 0.018f;                                             /* bg_b */

    uint32_t out_n = 0u;
    float size_comp = (stride > 1u) ? 1.18f : 1.0f;

    for (uint32_t i = 0; i < MAX_PARTICLES && out_n < budget; i += stride) {
        const ParticleSeed *s = &g_seeds[i];
        int bidx = (int)s->band_idx & 15;
        float band = ctx->bands[bidx] * BAND_SCALE[bidx] * playing;

        float px, py, pz;
        float limb = 0.5f;
        float r_col, g_col, b_col, alpha;
        float psize;

        if (s->layer < 3u) {
            float cos_p = s->phi;
            float sin_p = __builtin_sqrtf(clampf(1.0f - cos_p * cos_p, 0.0f, 1.0f));
            float th = s->theta + t * s->speed * (1.0f + energy * 0.8f);

            float nx = sin_p * fast_cosf(th);
            float ny = cos_p;
            float nz = sin_p * fast_sinf(th);

            float w1 = fast_sinf(th * 3.0f + t * 2.1f + s->phase * 0.3f) * fast_cosf(cos_p * 4.0f - t * 1.6f);
            float w2 = fast_sinf(th * 5.0f - t * 2.8f) * fast_sinf(cos_p * 6.0f + t * 2.3f);
            float w3 = fast_cosf((nx * 4.0f + ny * 3.5f - nz * 4.5f) + t * 2.5f);

            float rad = s->radius;
            if (s->layer == 0u) {
                rad *= (1.0f + breath * 0.22f + band * 0.16f);
                rad += (w1 * 0.045f + w3 * 0.025f) * (0.45f + bass * 1.1f);
            } else if (s->layer == 1u) {
                rad *= (1.0f + breath * 0.16f + mid * 0.18f + band * 0.14f);
                rad += (w1 * 0.075f + w2 * 0.045f) * (0.5f + mid * 1.25f);
            } else {
                rad *= (1.0f + breath * 0.14f + treble * 0.22f + band * 0.18f);
                rad += (w2 * 0.085f + w3 * 0.06f) * (0.6f + treble * 1.4f);
            }

            float shock_dist = fast_fabsf(rad - g_shock_radius);
            float shock_hit = 0.0f;
            if (g_shock_energy > 0.01f && shock_dist < 0.14f) {
                float u = 1.0f - shock_dist * (1.0f / 0.14f);
                shock_hit = u * u * g_shock_energy;
                rad += shock_hit * 0.075f;
            }

            px = nx * rad;
            py = ny * rad;
            pz = nz * rad;

            float x1 = px * cy + pz * sy;
            float z1 = -px * sy + pz * cy;
            float y2 = py * cx - z1 * sx;
            float z2 = py * sx + z1 * cx;
            px = x1 * cz - y2 * sz;
            py = x1 * sz + y2 * cz;
            pz = z2;

            float rlen = __builtin_sqrtf(px * px + py * py + pz * pz) + 1e-4f;
            float nz_view = pz / rlen;
            limb = 1.0f - fast_fabsf(nz_view);
            limb = limb * limb;

            float pal_t = 0.0f;
            if (s->layer == 0u) {
                pal_t = 0.04f + 0.14f * limb + 0.08f * w1 + bass * 0.10f;
            } else if (s->layer == 1u) {
                pal_t = 0.24f + 0.16f * limb + 0.10f * w2 + mid * 0.14f;
            } else {
                pal_t = 0.48f + 0.18f * limb + 0.12f * w3 + treble * 0.18f;
            }

            palette(pal_t, g_hue_drift + mode_shift, &r_col, &g_col, &b_col);
            if (color_mode == 3 && ctx->has_cover > 0.5f) {
                r_col = r_col * 0.35f + ctx->palette[0] * 0.65f;
                g_col = g_col * 0.35f + ctx->palette[1] * 0.65f;
                b_col = b_col * 0.35f + ctx->palette[2] * 0.65f;
            }

            float boost = 0.42f + 1.15f * limb + shock_hit * 1.35f + band * 0.32f;
            r_col = r_col * boost + shock_hit * 0.45f;
            g_col = g_col * boost + shock_hit * 0.55f;
            b_col = b_col * boost + shock_hit * 0.70f;

            float depth_fade = clampf(0.50f + 0.50f * (pz / (rad + 0.01f)), 0.18f, 1.0f);
            alpha = (0.14f + 0.30f * limb + shock_hit * 0.28f) * depth_fade;
            psize = (0.0026f + 0.0026f * s->size_var) * (0.80f + 0.50f * limb + beat * 0.25f + shock_hit * 0.45f);
        } else {
            float swirl = t * s->speed * (1.0f + energy * 1.15f);
            float th = s->theta + swirl;
            float r = s->radius * (1.0f + breath * 0.10f + band * 0.08f);
            float y_wave = fast_sinf(th * 2.0f + t * 1.4f + s->phase) * (0.06f + mid * 0.09f);

            px = r * fast_cosf(th);
            py = s->phi + y_wave;
            pz = r * fast_sinf(th);

            const float tilt_x = 0.92f;
            const float tilt_z = 0.42f;
            float ctx_t = fast_cosf(tilt_x + 0.15f * fast_sinf(t * 0.31f));
            float stx_t = fast_sinf(tilt_x + 0.15f * fast_sinf(t * 0.31f));
            float ctz_t = fast_cosf(tilt_z);
            float stz_t = fast_sinf(tilt_z);

            float gy1 = py * ctx_t - pz * stx_t;
            float gz1 = py * stx_t + pz * ctx_t;
            float gx2 = px * ctz_t - gy1 * stz_t;
            float gy2 = px * stz_t + gy1 * ctz_t;
            px = gx2;
            py = gy2;
            pz = gz1;

            float twinkle = 0.5f + 0.5f * fast_sinf(t * 7.5f + s->phase * 3.0f);
            float spark = (twinkle * twinkle) * (0.35f + treble * 1.45f);

            float pal_t = 0.72f + 0.25f * (r - 0.55f) + 0.12f * fast_sinf(th);
            palette(pal_t, g_hue_drift + 0.15f + mode_shift, &r_col, &g_col, &b_col);
            if (color_mode == 3 && ctx->has_cover > 0.5f) {
                r_col = r_col * 0.35f + ctx->palette[8] * 0.65f;
                g_col = g_col * 0.35f + ctx->palette[9] * 0.65f;
                b_col = b_col * 0.35f + ctx->palette[10] * 0.65f;
            }
            float boost = 0.40f + spark * 0.95f + beat * 0.28f;
            r_col *= boost;
            g_col *= boost;
            b_col *= boost;

            float radial_fade = clampf(1.25f - (r - 0.55f) * 0.95f, 0.12f, 1.0f);
            alpha = (0.14f + 0.38f * spark) * radial_fade;
            psize = (0.0024f + 0.0032f * s->size_var) * (0.75f + 0.65f * spark);
        }

        float inv_z = 1.0f / clampf(cam_dist - pz, 0.55f, 6.0f);
        float proj_scale = 2.15f * inv_z * (0.85f + 0.15f * trans_s);
        float sx_clip = px * proj_scale * aspect_x;
        float sy_clip = py * proj_scale * aspect_y;

        ParticleInstance *out = &g_instances[out_n++];
        out->x = sx_clip;
        out->y = sy_clip;
        out->size = psize * proj_scale * size_comp;
        out->aux = 0.7f + 0.8f * limb + beat * 0.4f;
        out->r = r_col;
        out->g = g_col;
        out->b = b_col;
        out->a = clampf(alpha * (0.25f + 0.75f * trans_s), 0.0f, 1.5f);
    }

    ctx->instance_count = out_n;
    ctx->instance_ptr = (uint32_t)(uintptr_t)&g_instances[0];
    ctx->vertex_count = 0u;
    ctx->index_count = 0u;
}
