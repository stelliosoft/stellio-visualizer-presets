#ifndef STVIS_ABI_H
#define STVIS_ABI_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#define STVIS_ABI_VERSION 1u

#define STVIS_MAX_ASSETS        4u
#define STVIS_MAX_PASSES        16u
#define STVIS_MAX_TARGETS       16u
#define STVIS_MAX_PASS_READS    4u
#define STVIS_MAX_MODULATORS    16u
#define STVIS_MAX_PARAMS        16u
#define STVIS_MAX_INSTANCES     65536u
#define STVIS_MAX_VERTICES      65536u
#define STVIS_MAX_INDICES       196608u
#define STVIS_MAX_BUFFERS       8u
#define STVIS_MAX_PASS_BUFFERS  4u
#define STVIS_MAX_GPU_ITEMS     1048576u /* compute threads, GPU instances, buffer elements */
#define STVIS_COMPUTE_GROUP     64u      /* local_size_x of every compute shader */

#define STVIS_WASM_MEM_DEFAULT_KB  4096u
#define STVIS_WASM_MEM_MAX_KB      16384u
#define STVIS_WASM_TIMEOUT_MS      25u

#define STVIS_AUDIO_TEX_WIDTH   512u
#define STVIS_AUDIO_TEX_HEIGHT  288u
#define STVIS_AUDIO_ROWS_PER_SEC 120.0f
#define STVIS_AUDIO_AHEAD_ROWS  36.0f   /* 0.30 s * 120 rows/sec */

/*
 * Shared flat memory layout between host (stvis_core) and preset (update.wasm).
 * Identical on wasm32, arm64, x86_64: strictly 4-byte aligned uint32_t / float.
 * Additive-only evolution: future fields may ONLY be appended after offset 424.
 */
typedef struct StvisWasmContext {
    /* --- ABI Header (offset 0..7) --- */
    uint32_t abi_version;      /* 0: must be STVIS_ABI_VERSION (1) */
    uint32_t ctx_size;         /* 4: sizeof(StvisWasmContext) compiled into preset */

    /* --- Host -> WASM (offset 8..335) --- */
    float time;                /* 8 */
    float dt;                  /* 12 */
    float track_pos;           /* 16 */
    float track_dur;           /* 20 */
    float is_playing;          /* 24 */
    float loop_mode;           /* 28: 0=No, 1=List, 2=Track, 3=NextStop, 4=NextList */
    float shuffle;             /* 32 */
    float transition;          /* 36 */
    float event_times[4];      /* 40..55: (play_pause, track_change, seek, mode_change) */
    float bpm;                 /* 56 */
    float beat_phase;          /* 60 */
    float beat_impulse;        /* 64 */
    float energy;              /* 68 */
    float bass;                /* 72 */
    float low_mid;             /* 76 */
    float high_mid;            /* 80 */
    float treble;              /* 84 */
    float bands[16];           /* 88..151: 16 log-spaced FFT bands, each over its AGC peak (0..1) */
    float lookahead_energy;    /* 152: RMS energy +150 ms ahead */
    float lookahead_bass;      /* 156: Bass energy +150 ms ahead */
    float screen_w;            /* 160 */
    float screen_h;            /* 164 */
    float cover_aspect;        /* 168 */
    float has_cover;           /* 172 */
    float viewport_rect[4];    /* 176..191: (x, y, w, h) normalized */
    float palette[16];         /* 192..255: primary, secondary, accent, bg (4 x RGBA) */
    float params[16];          /* 256..319: user parameters */
    uint32_t budget_instances; /* 320: active tier cap <= manifest max_instances */
    uint32_t budget_vertices;  /* 324: active tier cap <= manifest max_vertices */
    uint32_t budget_indices;   /* 328: active tier cap <= manifest max_indices */
    uint32_t quality_tier;     /* 332: 0=High, 1=Balanced, 2=Low-End, 3=Minimal */

    /* --- WASM -> Host (offset 336..423) --- */
    float uniforms[16];        /* 336..399: mapped directly to shader u_mod[0..3] */
    uint32_t instance_count;   /* 400 */
    uint32_t vertex_count;     /* 404 */
    uint32_t index_count;      /* 408 */
    uint32_t instance_ptr;     /* 412: WASM linear-memory offset -> ParticleInstance[] */
    uint32_t vertex_ptr;       /* 416: WASM linear-memory offset -> MeshVertex[] */
    uint32_t index_ptr;        /* 420: WASM linear-memory offset -> uint32_t[] */
} StvisWasmContext;

#if defined(__wasm__) && !defined(__EMSCRIPTEN__)
/* update.wasm's three exports, exactly so: every host refuses another signature with E_WASM_ABI
 * (stvis_wasm_check_exports), and a preset's update.c that defines one differently does not compile. */
uint32_t stvis_get_context_ptr(void);       /* the StvisWasmContext's linear-memory offset, abi_version and ctx_size set */
void stvis_init(uint32_t seed, uint32_t ctx_ptr); /* once after instantiation */
void stvis_update(uint32_t ctx_ptr);        /* once a frame, before the GPU passes */
#endif

/* 32 bytes per particle instance */
typedef struct ParticleInstance {
    float x, y, size, aux;     /* location 1: vec4 a_inst_0 */
    float r, g, b, a;          /* location 2: vec4 a_inst_1 */
} ParticleInstance;

/* 64 bytes per dynamic mesh vertex */
typedef struct MeshVertex {
    float x, y, z;                /* location 0: vec3 a_pos (offset 0) */
    float u, v;                   /* location 1: vec2 a_uv (offset 12) */
    float nx, ny, nz;             /* location 2: vec3 a_normal (offset 20) */
    float r, g, b, a;             /* location 3: vec4 a_color (offset 32) */
    float aux0, aux1, aux2, aux3; /* location 4: vec4 a_aux (offset 48) */
} MeshVertex;

/* 400 bytes = 25 x vec4 standard shader uniform block (SG_UNIFORMLAYOUT_STD140); a preset packed for 23 or 24 rows
 * (368 or 384 bytes, before u_beat_ahead or u_cover_rect) reads its rows and ignores the rest */
typedef struct StvisFrameBlock {
    float u_resolution[2];        /* 0..7 */
    float u_screen_res[2];        /* 8..15 */
    float u_viewport_rect[4];     /* 16..31 */
    float u_time;                 /* 32..35 */
    float u_dt;                   /* 36..39 */
    float u_frame;                /* 40..43 */
    float u_dpi;                  /* 44..47 */
    float u_track_pos;            /* 48..51 */
    float u_track_dur;            /* 52..55 */
    float u_is_playing;           /* 56..59 */
    float u_loop_mode;            /* 60..63 */
    float u_shuffle;              /* 64..67 */
    float u_transition;           /* 68..71 */
    float u_count;                /* 72..75: compute threads or GPU instances of this pass (0 otherwise) */
    float u_quality;              /* 76..79: quality tier: 0 High, 1 Balanced, 2 Low-End, 3 Minimal */
    float u_event_times[4];       /* 80..95 */
    float u_bpm;                  /* 96..99 */
    float u_beat_phase;           /* 100..103 */
    float u_beat_impulse;         /* 104..107 */
    float u_energy;               /* 108..111 */
    float u_bass;                 /* 112..115 */
    float u_low_mid;              /* 116..119 */
    float u_high_mid;             /* 120..123 */
    float u_treble;               /* 124..127 */
    float u_audio_ring[4];        /* 128..143 */
    float u_cover_aspect;         /* 144..147 */
    float u_has_cover;            /* 148..151 */
    float u_lyric_progress;       /* 152..155 */
    float u_has_lyrics;           /* 156..159 */
    float u_palette_primary[4];   /* 160..175 */
    float u_palette_secondary[4]; /* 176..191 */
    float u_palette_accent[4];    /* 192..207 */
    float u_palette_bg[4];        /* 208..223 */
    float u_asset_aspect[4];      /* 224..239 */
    float u_mod[16];              /* 240..303 (vec4[4]) */
    float u_param[16];            /* 304..367 (vec4[4]) */
    float u_beat_ahead;           /* 368..371: seconds until the next beat, the look-ahead's or the beat grid's guess; -1,
                                   * none (an older host sends 23 rows: 0 on GL, stray bytes on Metal) */
    float u_beat_confidence;      /* 372..375: 1 for one the look-ahead holds, the grid's lock for a guess; 0, none */
    float u_reduce_motion;        /* 376..379: 1 when the OS asks for reduced motion (the engine limits flashes already;
                                   * a preset may also calm its motion); an older host leaves it 0 */
    float u_overlay;              /* 380..383: 1 where the surface lies over the screen, transparent where the final pass's
                                   * alpha is under 1 (premultiplied; "screen" passes clear to (0, 0, 0, 0)); an older
                                   * host leaves it 0 */
    float u_cover_rect[4];        /* 384..399: the player's cover in the surface, normalized (x, y, w, h), top-left
                                   * origin as u_viewport_rect, past 0..1 where the cover runs past the surface;
                                   * (0, 0, 1, 1) where none shows;
                                   * an older host sends 24 rows: 0 on GL, stray bytes on Metal */
} StvisFrameBlock;

#if defined(__STDC_VERSION__) && __STDC_VERSION__ >= 201112L
_Static_assert(sizeof(StvisWasmContext) == 424, "StvisWasmContext ABI size mismatch");
_Static_assert(offsetof(StvisWasmContext, time) == 8, "StvisWasmContext.time offset mismatch");
_Static_assert(offsetof(StvisWasmContext, bands) == 88, "StvisWasmContext.bands offset mismatch");
_Static_assert(offsetof(StvisWasmContext, budget_instances) == 320, "StvisWasmContext.budget_instances offset mismatch");
_Static_assert(offsetof(StvisWasmContext, uniforms) == 336, "StvisWasmContext.uniforms offset mismatch");
_Static_assert(offsetof(StvisWasmContext, instance_count) == 400, "StvisWasmContext.instance_count offset mismatch");
_Static_assert(offsetof(StvisWasmContext, index_ptr) == 420, "StvisWasmContext.index_ptr offset mismatch");

_Static_assert(sizeof(ParticleInstance) == 32, "ParticleInstance ABI size mismatch");
_Static_assert(offsetof(ParticleInstance, r) == 16, "ParticleInstance.r offset mismatch");

_Static_assert(sizeof(MeshVertex) == 64, "MeshVertex ABI size mismatch");
_Static_assert(offsetof(MeshVertex, u) == 12, "MeshVertex.u offset mismatch");
_Static_assert(offsetof(MeshVertex, nx) == 20, "MeshVertex.nx offset mismatch");
_Static_assert(offsetof(MeshVertex, r) == 32, "MeshVertex.r offset mismatch");
_Static_assert(offsetof(MeshVertex, aux0) == 48, "MeshVertex.aux0 offset mismatch");

_Static_assert(sizeof(StvisFrameBlock) == 400, "StvisFrameBlock size mismatch");
_Static_assert(offsetof(StvisFrameBlock, u_cover_rect) == 384, "StvisFrameBlock.u_cover_rect offset mismatch");
_Static_assert(offsetof(StvisFrameBlock, u_beat_ahead) == 368, "StvisFrameBlock.u_beat_ahead offset mismatch");
_Static_assert(offsetof(StvisFrameBlock, u_reduce_motion) == 376, "StvisFrameBlock.u_reduce_motion offset mismatch");
_Static_assert(offsetof(StvisFrameBlock, u_overlay) == 380, "StvisFrameBlock.u_overlay offset mismatch");
_Static_assert(offsetof(StvisFrameBlock, u_event_times) == 80, "StvisFrameBlock.u_event_times offset mismatch");
_Static_assert(offsetof(StvisFrameBlock, u_audio_ring) == 128, "StvisFrameBlock.u_audio_ring offset mismatch");
_Static_assert(offsetof(StvisFrameBlock, u_mod) == 240, "StvisFrameBlock.u_mod offset mismatch");
_Static_assert(offsetof(StvisFrameBlock, u_param) == 304, "StvisFrameBlock.u_param offset mismatch");
#endif

#ifdef __cplusplus
}
#endif

#endif /* STVIS_ABI_H */
