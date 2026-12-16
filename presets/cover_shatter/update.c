// Cover Art Shatter (1,000 Pieces) — stvis/1 WAMR 3D shard physics engine (zero imports)
// Live u_cover_tex shatters into 1,012 irregular 3D spinning shards on beat drops and
// magnetically reassembles seamlessly when music settles or pauses.

#include "stvis_abi.h"

#define MAX_GRID_X  23
#define MAX_GRID_Y  22
#define MAX_SHARDS  (MAX_GRID_X * MAX_GRID_Y * 2) /* 1,012 crystalline shards */
#define MAX_VERTS   (MAX_SHARDS * 3)              /* 3,036 vertices */
#define MAX_SPARKS  512u
#define PI          3.14159265358979323846f
#define TAU         6.28318530717958647692f

#define STATE_INTACT       0
#define STATE_SHATTERED    1
#define STATE_REASSEMBLING 2

typedef struct {
    float hx, hy;
    float lx[3], ly[3];
    float u[3], v[3];
    float r_home;
    float delay_out;
    float delay_in;
    float px, py, pz;
    float vx, vy, vz;
    float rx, ry, rz;
    float wx, wy, wz;
    float crack_glow;
    float shatter_amt;
    float seal_flash;
    uint8_t shattered;
    uint8_t sealed;
    float dir_x, dir_y, dir_z;
    float spin_x, spin_y, spin_z;
    float orbit_speed;
    float bob_phase;
} ShardState;

typedef struct {
    float x, y, z;
    float vx, vy, vz;
    float life, max_life;
    float size;
    float hue;
} SparkState;

static StvisWasmContext g_ctx;
static MeshVertex       g_verts[MAX_VERTS];
static ParticleInstance g_sparks[MAX_SPARKS];

static float      g_grid_x[(MAX_GRID_X + 1) * (MAX_GRID_Y + 1)];
static float      g_grid_y[(MAX_GRID_X + 1) * (MAX_GRID_Y + 1)];
static ShardState g_shards[MAX_SHARDS];
static SparkState g_spark_state[MAX_SPARKS];

static int      g_num_shards = MAX_SHARDS;
static uint32_t g_last_budget_verts = 0u;
static uint32_t g_seed_saved = 0x57E1110Bu;
static uint32_t g_rng = 0x57E1110Bu;

static int   g_state = STATE_INTACT;
static float g_state_t = 0.0f;
static float g_calm_hold = 0.0f;
static float g_crack_tension = 0.0f;
static float g_beat_spring = 0.0f;
static float g_beat_vel = 0.0f;
static float g_shock_flash = 0.0f;
static float g_sim_time = 0.0f;
static float g_avg_energy = 0.14f;
static float g_avg_bass = 0.18f;
static float g_prev_bass = 0.0f;
static float g_fast_energy = 0.0f;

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

static inline float rand_signed(void) {
    return rand01() * 2.0f - 1.0f;
}

static inline void euler_mat(float rx, float ry, float rz, float m[9]) {
    float cx = fast_cosf(rx), sx = fast_sinf(rx);
    float cy = fast_cosf(ry), sy = fast_sinf(ry);
    float cz = fast_cosf(rz), sz = fast_sinf(rz);
    m[0] = cz * cy;
    m[1] = cz * sy * sx - sz * cx;
    m[2] = cz * sy * cx + sz * sx;
    m[3] = sz * cy;
    m[4] = sz * sy * sx + cz * cx;
    m[5] = sz * sy * cx - cz * sx;
    m[6] = -sy;
    m[7] = cy * sx;
    m[8] = cy * cx;
}

static void init_shard(int idx, float u0, float v0_top, float u1, float v1_top, float u2, float v2_top) {
    const float COVER_HALF = 1.0f;
    float wx0 = (u0 * 2.0f - 1.0f) * COVER_HALF;
    float wy0 = (1.0f - v0_top * 2.0f) * COVER_HALF;
    float wx1 = (u1 * 2.0f - 1.0f) * COVER_HALF;
    float wy1 = (1.0f - v1_top * 2.0f) * COVER_HALF;
    float wx2 = (u2 * 2.0f - 1.0f) * COVER_HALF;
    float wy2 = (1.0f - v2_top * 2.0f) * COVER_HALF;

    float cx = (wx0 + wx1 + wx2) * (1.0f / 3.0f);
    float cy = (wy0 + wy1 + wy2) * (1.0f / 3.0f);

    ShardState *s = &g_shards[idx];
    s->hx = cx;
    s->hy = cy;
    s->lx[0] = wx0 - cx; s->ly[0] = wy0 - cy;
    s->lx[1] = wx1 - cx; s->ly[1] = wy1 - cy;
    s->lx[2] = wx2 - cx; s->ly[2] = wy2 - cy;
    /* Store bottom-left UV (v=1 at top) so stvis_sample_image() renders right-side-up on all backends */
    s->u[0] = u0; s->v[0] = 1.0f - v0_top;
    s->u[1] = u1; s->v[1] = 1.0f - v1_top;
    s->u[2] = u2; s->v[2] = 1.0f - v2_top;

    float r = __builtin_sqrtf(cx * cx + cy * cy);
    s->r_home = r;
    float rn = clampf(r * 0.7071f, 0.0f, 1.0f);

    float inv_r = 1.0f / (r + 0.08f);
    float rx = cx * inv_r;
    float ry = cy * inv_r;
    float rad_scale = (rand01() < 0.35f) ? (0.18f + 0.38f * rand01()) : (0.55f + 0.68f * rand01());
    s->dir_x = rx * rad_scale + rand_signed() * 0.32f;
    s->dir_y = ry * rad_scale + rand_signed() * 0.42f;
    s->dir_z = rand_signed() * 1.35f + (0.40f - rn * 0.55f);

    s->spin_x = rand_signed() * 7.5f;
    s->spin_y = rand_signed() * 7.5f;
    s->spin_z = rand_signed() * 5.5f;
    s->orbit_speed = (0.35f + 0.55f * rand01()) * (rand01() > 0.2f ? 1.0f : -1.0f);
    s->bob_phase = rand01() * TAU;

    s->delay_out = rn * 0.22f + rand01() * 0.05f;
    s->delay_in = (1.0f - rn) * 0.26f + rand01() * 0.12f;

    s->px = cx; s->py = cy; s->pz = 0.0f;
    s->vx = 0.0f; s->vy = 0.0f; s->vz = 0.0f;
    s->rx = 0.0f; s->ry = 0.0f; s->rz = 0.0f;
    s->wx = 0.0f; s->wy = 0.0f; s->wz = 0.0f;
    s->crack_glow = 0.0f;
    s->shatter_amt = 0.0f;
    s->seal_flash = 0.0f;
    s->shattered = 0;
    s->sealed = 0;
}

static void build_shard_grid(int gx, int gy, uint32_t seed) {
    g_rng = seed ? seed : 0x57E1110Bu;
    const float du = 1.0f / (float)gx;
    const float dv = 1.0f / (float)gy;
    for (int j = 0; j <= gy; j++) {
        for (int i = 0; i <= gx; i++) {
            float u = (float)i * du;
            float v = (float)j * dv;
            if (i > 0 && i < gx) u += rand_signed() * du * 0.34f;
            if (j > 0 && j < gy) v += rand_signed() * dv * 0.34f;
            g_grid_x[j * (gx + 1) + i] = clampf(u, 0.0f, 1.0f);
            g_grid_y[j * (gx + 1) + i] = clampf(v, 0.0f, 1.0f);
        }
    }

    int idx = 0;
    for (int j = 0; j < gy; j++) {
        for (int i = 0; i < gx; i++) {
            int i00 = j * (gx + 1) + i;
            int i10 = i00 + 1;
            int i01 = (j + 1) * (gx + 1) + i;
            int i11 = i01 + 1;
            float u00 = g_grid_x[i00], v00 = g_grid_y[i00];
            float u10 = g_grid_x[i10], v10 = g_grid_y[i10];
            float u01 = g_grid_x[i01], v01 = g_grid_y[i01];
            float u11 = g_grid_x[i11], v11 = g_grid_y[i11];

            if (rand01() > 0.5f) {
                init_shard(idx++, u00, v00, u10, v10, u11, v11);
                init_shard(idx++, u00, v00, u11, v11, u01, v01);
            } else {
                init_shard(idx++, u00, v00, u10, v10, u01, v01);
                init_shard(idx++, u10, v10, u11, v11, u01, v01);
            }
        }
    }
    g_num_shards = idx;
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
    g_seed_saved = seed ? seed : 0x57E1110Bu;
    g_last_budget_verts = MAX_VERTS;
    build_shard_grid(MAX_GRID_X, MAX_GRID_Y, g_seed_saved);

    for (uint32_t i = 0; i < MAX_SPARKS; i++) {
        g_spark_state[i].life = 0.0f;
        g_spark_state[i].max_life = 1.0f;
        g_spark_state[i].x = 0.0f;
        g_spark_state[i].y = 0.0f;
        g_spark_state[i].z = 0.0f;
        g_spark_state[i].size = 0.012f + rand01() * 0.020f;
        g_spark_state[i].hue = rand01();
    }

    g_state = STATE_INTACT;
    g_state_t = 0.0f;
    g_calm_hold = 0.0f;
    g_crack_tension = 0.0f;
    g_beat_spring = 0.0f;
    g_beat_vel = 0.0f;
    g_shock_flash = 0.0f;
    g_sim_time = 0.0f;
    g_avg_energy = 0.14f;
    g_avg_bass = 0.18f;
    g_prev_bass = 0.0f;
    g_fast_energy = 0.0f;
}

void stvis_update(uint32_t ctx_ptr) {
    StvisWasmContext *ctx = (StvisWasmContext *)(uintptr_t)ctx_ptr;
    float dt = clampf(ctx->dt, 0.001f, 0.05f);
    float playing = clampf(ctx->is_playing, 0.0f, 1.0f);
    float trans = clampf(ctx->transition, 0.0f, 1.0f);
    float trans_s = trans * trans * (3.0f - 2.0f * trans);

    /* Adapt shard grid density cleanly to quality-tier vertex budget (zero missing shards!) */
    uint32_t v_budget = ctx->budget_vertices;
    if (v_budget == 0u || v_budget > MAX_VERTS) v_budget = MAX_VERTS;
    if (v_budget != g_last_budget_verts) {
        g_last_budget_verts = v_budget;
        if (v_budget >= 3036u) {
            build_shard_grid(23, 22, g_seed_saved);
        } else if (v_budget >= 1944u) {
            build_shard_grid(18, 18, g_seed_saved);
        } else {
            build_shard_grid(13, 13, g_seed_saved);
        }
        g_state = STATE_INTACT;
        g_state_t = 0.0f;
    }

    g_sim_time += dt * (0.25f + 0.75f * playing);
    float t = g_sim_time;

    /* Levels arrive over their own peak (~1.0 on kicks): scaled back to the raw range this look was tuned on */
    float bass = ctx->bass * 0.31f * playing;
    float mid = (ctx->low_mid * 0.19f * 0.55f + ctx->high_mid * 0.086f * 0.45f) * playing;
    float treble = ctx->treble * 0.078f * playing;
    float energy = ctx->energy * 0.27f * playing;
    float beat = ctx->beat_impulse * playing;
    float ahead_bass = ctx->lookahead_bass * 0.31f * playing;

    float tc_age = ctx->event_times[1];
    int track_just_changed = (tc_age >= 0.0f && tc_age < 0.08f && g_state == STATE_SHATTERED && g_state_t > 0.4f);

    /* Snappy beat spring for breathing & bass kicks */
    float target = bass * 0.70f + beat * 0.75f;
    float force = (target - g_beat_spring) * 150.0f - g_beat_vel * 15.0f;
    g_beat_vel += force * dt;
    g_beat_spring += g_beat_vel * dt;
    float pulse = clampf(g_beat_spring, 0.0f, 1.3f);

    /* Adaptive fast/slow energy & bass onset tracking (works on real mastered music RMS 0.08..0.40 AND synthetic audio) */
    float bass_flux = bass - g_prev_bass;
    if (bass_flux < 0.0f) bass_flux = 0.0f;
    g_prev_bass = bass;

    if (playing > 0.5f && energy > 0.02f) {
        g_fast_energy = lerpf(g_fast_energy, energy, clampf(dt * 8.0f, 0.0f, 1.0f));
        g_avg_energy  = lerpf(g_avg_energy,  energy, clampf(dt * 0.55f, 0.0f, 1.0f));
        g_avg_bass    = lerpf(g_avg_bass,    bass,   clampf(dt * 0.65f, 0.0f, 1.0f));
    } else {
        g_fast_energy = lerpf(g_fast_energy, 0.0f, clampf(dt * 4.0f, 0.0f, 1.0f));
    }

    float rel_energy = g_fast_energy / (g_avg_energy + 0.04f);
    float rel_bass   = bass / (g_avg_bass + 0.05f);

    /* --- Music-Driven State Machine (Intact -> Shattered -> Magnetic Reassembly -> Intact) --- */
    g_state_t += dt;

    if (g_state == STATE_INTACT) {
        /* Build glowing fracture spiderweb tension as groove energy rises */
        float crack_target = clampf((rel_energy - 0.85f) * 1.15f + beat * 0.48f + bass_flux * 2.5f, 0.0f, 1.0f);
        if (playing < 0.5f || energy < 0.03f) crack_target = 0.0f;
        float rate = (crack_target > g_crack_tension) ? 4.0f : 4.5f;
        g_crack_tension = lerpf(g_crack_tension, crack_target, clampf(dt * rate, 0.0f, 1.0f));

        /* Trigger explosive 1,000-piece shatter on strong kicks, bass drops, or sustained chorus hits! */
        int strong_beat  = (beat > 0.30f && (rel_energy > 1.02f || bass > 0.24f));
        int bass_drop    = (bass_flux > 0.07f && rel_bass > 1.25f) || (rel_energy > 1.38f && bass > 0.20f);
        int ahead_drop   = (ahead_bass > (g_avg_bass * 1.45f + 0.14f) && energy > 0.08f);
        int chorus_surge = (g_state_t > 3.2f && energy > 0.10f && (beat > 0.16f || rel_bass > 1.12f));
        int drop_hit = (playing > 0.5f && energy > 0.04f && g_state_t > 1.1f &&
                        (strong_beat || bass_drop || ahead_drop || chorus_surge));
        if (drop_hit) {
            g_state = STATE_SHATTERED;
            g_state_t = 0.0f;
            g_calm_hold = 0.0f;
            g_shock_flash = 1.0f;
            for (int i = 0; i < g_num_shards; i++) {
                g_shards[i].shattered = 0;
                g_shards[i].sealed = 0;
            }
        }
    } else if (g_state == STATE_SHATTERED) {
        /* Stay shattered during drop; magnetically reassemble when music calms, pauses, changes track, or after a phrase */
        int is_calm = (energy < g_avg_energy * 0.74f) || (energy < 0.05f);
        int phrase_dip = (g_state_t > 5.5f && rel_energy < 0.96f);
        if (playing < 0.5f || is_calm || phrase_dip || track_just_changed) {
            g_calm_hold += dt;
        } else {
            g_calm_hold = 0.0f;
        }
        if (playing < 0.5f || track_just_changed || g_state_t > 8.5f || (g_state_t > 1.4f && g_calm_hold > 0.30f)) {
            g_state = STATE_REASSEMBLING;
            g_state_t = 0.0f;
            for (int i = 0; i < g_num_shards; i++) {
                g_shards[i].sealed = 0;
            }
        }
    } else if (g_state == STATE_REASSEMBLING) {
        if (g_state_t >= 1.45f) {
            g_state = STATE_INTACT;
            g_state_t = 0.0f;
            g_crack_tension = 0.0f;
            for (int i = 0; i < g_num_shards; i++) {
                ShardState *s = &g_shards[i];
                s->px = s->hx; s->py = s->hy; s->pz = 0.0f;
                s->rx = 0.0f; s->ry = 0.0f; s->rz = 0.0f;
                s->vx = 0.0f; s->vy = 0.0f; s->vz = 0.0f;
                s->shatter_amt = 0.0f;
                s->crack_glow = 0.0f;
                s->seal_flash = 0.0f;
            }
        }
    }

    g_shock_flash *= (1.0f - 4.5f * dt);
    if (g_shock_flash < 0.001f) g_shock_flash = 0.0f;

    /* In Cover placement, keep intact cover locked flush to [-1, 1] x [-1, 1] (zero shrink/drift vs player cover!) */
    int is_cover_box = (ctx->viewport_rect[2] < 0.96f || ctx->viewport_rect[3] < 0.96f);
    float tilt_amt = (g_state == STATE_INTACT && is_cover_box) ? 0.0f : 1.0f;
    float global_scale = is_cover_box
        ? (1.0f + ((g_state == STATE_INTACT) ? 0.0f : 0.022f * pulse))
        : ((1.0f + 0.022f * pulse) * (0.94f + 0.06f * trans_s));
    float global_tilt_y = fast_sinf(t * 0.65f) * 0.065f * tilt_amt;
    float global_tilt_x = fast_cosf(t * 0.52f) * 0.045f * tilt_amt;
    float gm[9];
    euler_mat(global_tilt_x, global_tilt_y, 0.0f, gm);

    uint32_t v_out = 0u;
    const float REASSEMBLE_DUR = 1.35f;

    for (int i = 0; i < g_num_shards; i++) {
        ShardState *s = &g_shards[i];

        if (g_state == STATE_INTACT) {
            s->px = s->hx;
            s->py = s->hy;
            s->pz = 0.0f;
            s->rx = 0.0f;
            s->ry = 0.0f;
            s->rz = 0.0f;
            s->shatter_amt = 0.0f;

            if (g_crack_tension > 0.04f) {
                float wave_r = g_crack_tension * 1.15f;
                float crack = smoothstepf(s->r_home - 0.14f, s->r_home + 0.18f, wave_r);
                s->crack_glow = crack * g_crack_tension * (0.55f + 0.45f * beat);
                if (g_crack_tension > 0.65f) {
                    float trem = smoothstepf(0.65f, 1.0f, g_crack_tension) * 0.005f;
                    s->pz = trem * fast_sinf(t * 60.0f + s->bob_phase);
                }
            } else {
                s->crack_glow = 0.0f;
            }
        } else if (g_state == STATE_SHATTERED) {
            if (g_state_t < s->delay_out) {
                s->px = s->hx;
                s->py = s->hy;
                s->pz = 0.0f;
                s->crack_glow = 0.95f;
            } else {
                if (!s->shattered) {
                    s->shattered = 1;
                    float force_scale = clampf(ctx->params[0], 0.3f, 2.5f);
                    float rn = clampf(s->r_home * 0.7071f, 0.0f, 1.0f);
                    float blast = (1.85f + (1.0f - rn) * 1.25f) * force_scale;
                    s->vx = s->dir_x * blast;
                    s->vy = s->dir_y * blast;
                    s->vz = s->dir_z * (1.25f + 0.45f * blast);
                    s->wx = s->spin_x;
                    s->wy = s->spin_y;
                    s->wz = s->spin_z;
                }

                float since_shatter = g_state_t - s->delay_out;
                float drag = (since_shatter < 0.75f) ? 2.6f : 1.75f;
                float damp = 1.0f - drag * dt;
                if (damp < 0.80f) damp = 0.80f;
                s->vx *= damp;
                s->vy *= damp;
                s->vz *= damp;

                float orbit_w = s->orbit_speed * (0.28f + 0.25f * energy);
                float tang_x = -s->py * orbit_w;
                float tang_y =  s->px * orbit_w;
                float dist_xy = __builtin_sqrtf(s->px * s->px + s->py * s->py + 0.001f);
                float pull_in = (dist_xy > 0.78f) ? -(dist_xy - 0.78f) * 2.8f : -dist_xy * 0.22f;
                float bass_kick = beat * 0.48f * (0.35f + 0.65f * fast_sinf(s->bob_phase + t * 2.4f));

                s->vx += (tang_x + (s->px / dist_xy) * (pull_in + bass_kick)) * dt;
                s->vy += (tang_y + (s->py / dist_xy) * (pull_in * 0.62f + bass_kick)) * dt;
                s->vz += (-s->pz * 0.65f + fast_sinf(t * 2.1f + s->bob_phase) * 0.28f) * dt;

                s->px += s->vx * dt;
                s->py += s->vy * dt;
                s->pz += s->vz * dt;
                s->pz = clampf(s->pz, -1.35f, 1.05f);

                float ang_damp = 1.0f - 0.65f * dt;
                s->wx *= ang_damp;
                s->wy *= ang_damp;
                s->wz *= ang_damp;
                s->rx += (s->wx + s->spin_x * 0.14f) * dt;
                s->ry += (s->wy + s->spin_y * 0.14f) * dt;
                s->rz += (s->wz + s->spin_z * 0.12f) * dt;

                s->shatter_amt = clampf(s->shatter_amt + dt * 5.0f, 0.0f, 1.0f);
                float blast_heat = clampf(1.0f - since_shatter * 1.1f, 0.0f, 1.0f);
                s->crack_glow = clampf(0.42f + blast_heat * 0.75f + beat * 0.35f, 0.0f, 1.25f);
            }
        } else {
            /* STATE_REASSEMBLING: Magnetic spring-damper back to exact (hx, hy, 0) */
            float span = REASSEMBLE_DUR - s->delay_in;
            if (span < 0.35f) span = 0.35f;
            float u_in = clampf((g_state_t - s->delay_in) / span, 0.0f, 1.0f);

            float stiffness = 14.0f + u_in * 62.0f;
            float damping   = 6.2f + u_in * 11.0f;

            float dx = s->hx - s->px;
            float dy = s->hy - s->py;
            float dz = 0.0f  - s->pz;

            float curl = (1.0f - u_in) * (1.0f - u_in) * 2.0f;
            s->vx += (dx * stiffness - dy * curl - s->vx * damping) * dt;
            s->vy += (dy * stiffness + dx * curl - s->vy * damping) * dt;
            s->vz += (dz * stiffness - s->vz * damping) * dt;

            s->px += s->vx * dt;
            s->py += s->vy * dt;
            s->pz += s->vz * dt;

            float rot_k = clampf(dt * (5.5f + u_in * 20.0f), 0.0f, 1.0f);
            float rkx = s->rx - (float)((int32_t)(s->rx / TAU + (s->rx >= 0.0f ? 0.5f : -0.5f))) * TAU;
            float rky = s->ry - (float)((int32_t)(s->ry / TAU + (s->ry >= 0.0f ? 0.5f : -0.5f))) * TAU;
            float rkz = s->rz - (float)((int32_t)(s->rz / TAU + (s->rz >= 0.0f ? 0.5f : -0.5f))) * TAU;
            s->rx = lerpf(rkx, 0.0f, rot_k);
            s->ry = lerpf(rky, 0.0f, rot_k);
            s->rz = lerpf(rkz, 0.0f, rot_k);

            if (u_in > 0.70f) {
                float snap = smoothstepf(0.70f, 0.95f, u_in);
                s->px = lerpf(s->px, s->hx, snap);
                s->py = lerpf(s->py, s->hy, snap);
                s->pz = lerpf(s->pz, 0.0f, snap);
                s->rx = lerpf(s->rx, 0.0f, snap);
                s->ry = lerpf(s->ry, 0.0f, snap);
                s->rz = lerpf(s->rz, 0.0f, snap);
            }

            float dist_home = __builtin_sqrtf((s->px - s->hx)*(s->px - s->hx)
                                            + (s->py - s->hy)*(s->py - s->hy)
                                            + s->pz * s->pz);
            s->shatter_amt = clampf(dist_home * 4.5f, 0.0f, 1.0f);

            if (!s->sealed && u_in > 0.80f && dist_home < 0.015f) {
                s->sealed = 1;
                s->seal_flash = 1.0f;
            }
            s->seal_flash *= (1.0f - 5.5f * dt);
            if (s->seal_flash < 0.001f) s->seal_flash = 0.0f;

            float in_glow = smoothstepf(0.002f, 0.08f, dist_home) * 0.65f;
            s->crack_glow = clampf(in_glow + s->seal_flash * 1.15f, 0.0f, 1.2f);
        }

        float sm[9];
        euler_mat(s->rx, s->ry, s->rz, sm);
        float lnx = sm[2], lny = sm[5], lnz = sm[8];
        float gnx = gm[0] * lnx + gm[1] * lny + gm[2] * lnz;
        float gny = gm[3] * lnx + gm[4] * lny + gm[5] * lnz;
        float gnz = gm[6] * lnx + gm[7] * lny + gm[8] * lnz;

        for (int k = 0; k < 3; k++) {
            float lx = s->lx[k];
            float ly = s->ly[k];
            float vx = s->px + sm[0] * lx + sm[1] * ly;
            float vy = s->py + sm[3] * lx + sm[4] * ly;
            float vz = s->pz + sm[6] * lx + sm[7] * ly;

            vx *= global_scale;
            vy *= global_scale;
            vz *= global_scale;
            float wx = gm[0] * vx + gm[1] * vy + gm[2] * vz;
            float wy = gm[3] * vx + gm[4] * vy + gm[5] * vz;
            float wz = gm[6] * vx + gm[7] * vy + gm[8] * vz;

            MeshVertex *out = &g_verts[v_out++];
            out->x = wx;
            out->y = wy;
            out->z = wz;
            out->u = s->u[k];
            out->v = s->v[k];
            out->nx = gnx;
            out->ny = gny;
            out->nz = gnz;
            /* location 3 (a_color) carries barycentric coordinates for razor-sharp fracture edges */
            out->r = (k == 0) ? 1.0f : 0.0f;
            out->g = (k == 1) ? 1.0f : 0.0f;
            out->b = (k == 2) ? 1.0f : 0.0f;
            out->a = 1.0f;
            /* location 4 (a_aux) carries (crack_glow, shatter_amt, 0, 0) */
            out->aux0 = s->crack_glow;
            out->aux1 = s->shatter_amt;
            out->aux2 = 0.0f;
            out->aux3 = 0.0f;
        }
    }

    /* Update 3D fracture dust sparks */
    uint32_t s_budget = ctx->budget_instances;
    if (s_budget == 0u || s_budget > MAX_SPARKS) s_budget = MAX_SPARKS;
    float density = clampf(ctx->params[2], 1.0f, 5.0f) * 0.2f;
    s_budget = (uint32_t)((float)s_budget * density);
    if (s_budget < 16u) s_budget = 16u;
    uint32_t sc = 0u;
    int emit_sparks = (g_state == STATE_SHATTERED || g_state == STATE_REASSEMBLING);

    for (uint32_t i = 0; i < s_budget; i++) {
        SparkState *sp = &g_spark_state[i];
        sp->life -= dt;
        if (sp->life <= 0.0f && emit_sparks && g_num_shards > 0) {
            int si = (int)(rand01() * (float)g_num_shards);
            if (si >= g_num_shards) si = g_num_shards - 1;
            const ShardState *sh = &g_shards[si];
            sp->x = sh->px + rand_signed() * 0.06f;
            sp->y = sh->py + rand_signed() * 0.06f;
            sp->z = sh->pz + rand_signed() * 0.06f;
            float spd = (g_state == STATE_SHATTERED && g_state_t < 0.6f)
                        ? (1.2f + rand01() * 1.4f) : (0.18f + rand01() * 0.42f);
            sp->vx = sh->dir_x * spd + rand_signed() * 0.25f;
            sp->vy = sh->dir_y * spd + rand_signed() * 0.25f;
            sp->vz = sh->dir_z * spd * 0.7f;
            sp->max_life = 0.65f + rand01() * 1.35f;
            sp->life = sp->max_life;
            sp->size = 0.008f + rand01() * 0.016f;
            sp->hue = rand01();
        }
        if (sp->life > 0.0f) {
            if (g_state == STATE_REASSEMBLING) {
                sp->vx += (-sp->x * 2.2f - sp->y * 1.1f) * dt;
                sp->vy += (-sp->y * 2.2f + sp->x * 1.1f) * dt;
                sp->vz += (-sp->z * 2.0f) * dt;
            }
            sp->vx *= (1.0f - 1.2f * dt);
            sp->vy *= (1.0f - 1.2f * dt);
            sp->vz *= (1.0f - 1.2f * dt);
            sp->x += sp->vx * dt;
            sp->y += sp->vy * dt;
            sp->z += sp->vz * dt;

            float nl = clampf(sp->life / sp->max_life, 0.0f, 1.0f);
            float fade = fast_sinf(nl * PI);
            float is_gold = (sp->hue > 0.48f) ? 1.0f : 0.0f;

            /* Pack 3D spark into ParticleInstance: a_inst_0 = (x, y, z, size), a_inst_1 = (r, g, b, a) */
            ParticleInstance *out = &g_sparks[sc++];
            out->x    = sp->x;
            out->y    = sp->y;
            out->size = sp->z;
            out->aux  = sp->size * (0.65f + 0.55f * fade);
            out->r    = lerpf(0.18f, 1.00f, is_gold);
            out->g    = lerpf(0.92f, 0.72f, is_gold);
            out->b    = lerpf(1.00f, 0.28f, is_gold);
            out->a    = fade * (0.55f + 0.45f * energy) * trans_s;
        }
    }

    /* Uniforms mapped to shader stvis_mod(0..9) */
    ctx->uniforms[0] = 0.009f + beat * 0.010f + g_shock_flash * 0.03f; /* bg_r */
    ctx->uniforms[1] = 0.004f + mid * 0.006f + g_shock_flash * 0.015f; /* bg_g */
    ctx->uniforms[2] = 0.022f + energy * 0.014f + g_shock_flash * 0.04f;/* bg_b */
    ctx->uniforms[3] = 0.55f + g_shock_flash * 0.45f;                  /* aura_r */
    ctx->uniforms[4] = 0.16f + treble * 0.25f + g_shock_flash * 0.35f; /* aura_g */
    ctx->uniforms[5] = 0.72f + bass * 0.20f;                           /* aura_b */
    ctx->uniforms[6] = 0.34f + energy * 0.14f + g_shock_flash * 0.30f; /* bloom_strength */
    ctx->uniforms[7] = (1.00f + g_shock_flash * 0.15f) * (0.20f + 0.80f * trans_s); /* exposure */
    ctx->uniforms[8] = pulse;                                          /* beat_pulse */
    ctx->uniforms[9] = g_shock_flash;                                  /* shock_flash */

    ctx->vertex_count   = v_out;
    ctx->vertex_ptr     = (uint32_t)(uintptr_t)&g_verts[0];
    ctx->index_count    = 0u;
    ctx->index_ptr      = 0u;
    ctx->instance_count = sc;
    ctx->instance_ptr   = (uint32_t)(uintptr_t)&g_sparks[0];
}
