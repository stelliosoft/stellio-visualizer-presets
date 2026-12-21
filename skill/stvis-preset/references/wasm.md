## 7. WASM ABI (`stvis_abi.h`)

Optional `update.wasm` is compiled as standalone `wasm32` with **zero imports** (no WASI, no libc, no I/O, no network). It runs on the CPU every frame; per-particle work at scale belongs in a compute pass (Section 5).

```sh
clang --target=wasm32 -O3 -nostdlib \
  -Wl,--no-entry \
  -Wl,--export=stvis_get_context_ptr \
  -Wl,--export=stvis_init \
  -Wl,--export=stvis_update \
  -o update.wasm update.c
```

### Required Exports

```c
#include <stdint.h>

#define STVIS_ABI_VERSION 1u

// Returns the WASM linear-memory byte offset of the preset's static StvisWasmContext.
// The preset MUST initialize abi_version = STVIS_ABI_VERSION and ctx_size = sizeof(StvisWasmContext)
// before or inside stvis_get_context_ptr().
uint32_t stvis_get_context_ptr(void);

// Called once after instantiation (and on preset reset).
void stvis_init(uint32_t seed, uint32_t ctx_ptr);

// Called once per frame before GPU passes execute.
void stvis_update(uint32_t ctx_ptr);
```

### Exact Struct Definitions (`stvis_abi.h`)

```c
#pragma once
#include <stdint.h>

#define STVIS_ABI_VERSION         1u
#define STVIS_WASM_MEM_DEFAULT_KB 4096u
#define STVIS_WASM_MEM_MAX_KB     16384u
#define STVIS_WASM_TIMEOUT_MS     25u
#define STVIS_WASM_SIMD_AFTER     "7.10.0"

typedef struct StvisWasmContext {
    // --- ABI Header (offset 0..7) ---
    uint32_t abi_version;      // 0: must be STVIS_ABI_VERSION (1)
    uint32_t ctx_size;         // 4: sizeof(StvisWasmContext) compiled into preset

    // --- Host -> WASM (offset 8..815) ---
    float time;                // 8
    float dt;                  // 12
    float track_pos;           // 16
    float track_dur;           // 20: 0, unknown or a live stream
    float is_playing;          // 24
    float loop_mode;           // 28: 0=No, 1=List, 2=Track, 3=NextStop, 4=NextList
    float shuffle;             // 32
    float transition;          // 36
    float event_times[4];      // 40..55: (play_pause, track_change, seek, mode_change)
    float bpm;                 // 56
    float beat_phase;          // 60
    float beat_impulse;        // 64
    float energy;              // 68
    float bass;                // 72
    float low_mid;             // 76
    float high_mid;            // 80
    float treble;              // 84
    float bands[16];           // 88..151: 16 log-spaced FFT bands, each over its AGC peak (0..1)
    float lookahead_energy;    // 152: RMS energy +150 ms ahead
    float lookahead_bass;      // 156: Bass energy +150 ms ahead
    float screen_w;            // 160
    float screen_h;            // 164
    float cover_aspect;        // 168
    float has_cover;           // 172
    float viewport_rect[4];    // 176..191: (x, y, w, h) normalized
    float palette_secondary[4]; // 192
    float palette_accent[4];   // 208
    float palette_bg[4];       // 224
    float params[16];          // 240..303: user parameters
    uint32_t budget_instances; // 304: active tier cap <= manifest max_instances
    uint32_t budget_vertices;  // 308: active tier cap <= manifest max_vertices
    uint32_t budget_indices;   // 312: active tier cap <= manifest max_indices
    uint32_t quality_tier;     // 316: 0=High, 1=Balanced, 2=Low-End, 3=Minimal
    float lyric_timing;        // 320: the lyrics, as u_lyric_* and u_has_lyrics
    float has_lyrics;          // 324
    float lyric_progress;      // 328
    float lyric_word;          // 332
    float lyric_word_progress; // 336
    float lyric_words;         // 340
    float lyric_next_words;    // 344
    float track_number;        // 348: the track, as u_track_*, u_album_track, u_year
    float track_count;         // 352
    float album_track;         // 356
    float year;                // 360
    float track_seed;          // 364
    char title[128];           // 368: UTF-8, zero terminated, cut between characters; "" unknown
    char artist[128];          // 496
    char album[128];           // 624
    char genre[64];            // 752

    // --- WASM -> Host (offset 816..903) ---
    float uniforms[16];        // 816..879: stvis_mod(0..15) in shaders
    uint32_t instance_count;   // 880
    uint32_t vertex_count;     // 884
    uint32_t index_count;      // 888
    uint32_t instance_ptr;     // 892: WASM linear-memory offset -> ParticleInstance[]
    uint32_t vertex_ptr;       // 896: WASM linear-memory offset -> MeshVertex[]
    uint32_t index_ptr;        // 900: WASM linear-memory offset -> uint32_t[]
} StvisWasmContext;

typedef struct {
    float x, y, size, aux;     // location 1: vec4 a_inst_0
    float r, g, b, a;          // location 2: vec4 a_inst_1
} ParticleInstance;

typedef struct {
    float x, y, z;             // location 0: vec3 a_pos
    float u, v;                // location 1: vec2 a_uv
    float nx, ny, nz;          // location 2: vec3 a_normal
    float r, g, b, a;          // location 3: vec4 a_color
    float aux0, aux1, aux2, aux3; // location 4: vec4 a_aux
} MeshVertex;

_Static_assert(sizeof(StvisWasmContext) == 904, "StvisWasmContext ABI size mismatch");
_Static_assert(sizeof(ParticleInstance) == 32,  "ParticleInstance ABI size mismatch");
_Static_assert(sizeof(MeshVertex) == 64,        "MeshVertex ABI size mismatch");
```

### Context Size Rule

The host loads a module with `abi_version == 1` and `ctx_size == sizeof(StvisWasmContext)`; another size is `E_WASM_ABI`: pack the preset again with this packer.

### SIMD (`simd128`)

- `update.wasm` may use WebAssembly's fixed-width SIMD (`v128`) in every Stellio after 7.10.0 (`STVIS_WASM_SIMD_AFTER`) and in the Browser Studio. Stellio 7.10.0 and older refuse the whole preset at load. `stvis-pack` takes such a module and warns (`W_WASM_SIMD`). Relaxed SIMD is another proposal: browsers may run it, the apps refuse it.
- `stvis-pack` compiles `update.c` without SIMD. Ask for it per function: `#include <wasm_simd128.h>` and `__attribute__((target("simd128")))`.
- SIMD does not make heavy maths fit: the apps interpret `update.wasm`, a browser compiles it. One step of a 256 × 256 wave simulation takes 2 ms in a desktop browser's engine and 186 ms in the app on a Galaxy A71, where 25 ms stops the preset. Put such maths in a shader or a compute pass (Section 5). `stvis-pack` runs the module and warns (`W_WASM_SLOW`) when a call takes over 1 ms compiled; no warning is no proof that it fits a phone.

### Host Checks (`E_WASM_ABI`)

- Before running it, every host reads the module's own bytes the same way (`stvis_wasm_abi.c`
  `stvis_wasm_check_exports`, native and Browser Studio alike): zero imports, an exported linear `memory`, and the
  three exports with exactly the signatures above (`stvis_get_context_ptr: () -> (i32)`, `stvis_init: (i32, i32) ->
  ()`, `stvis_update: (i32) -> ()`), and no start function (it would run before any time limit). `stvis_abi.h` declares them for a `wasm32` build, so an `update.c` defining one
  otherwise fails to compile at its line.
- Counts are clamped to the tier's `budget_*`; every pointer + count must lie inside linear memory.
- Every index must be `< vertex_count`.
- The module's initial memory pages must be `<= max_pages` (`memory_kb / 64`); growth is capped at the same value.

### Runtime Execution & Watchdog Notes

- **Native (Android, iOS, macOS):** WAMR with `WAMR_BUILD_FAST_INTERP=1`, `WAMR_BUILD_AOT=0`, `WAMR_BUILD_THREAD_MGR=1`, `WAMR_BUILD_SIMD=1`. `WAMR_BUILD_FAST_JIT=0` on every target, x86_64 too: WAMR 2.4.6 Fast JIT (`jit_compile_op_br_if`) emits no suspend check on a `br_if` back-edge, so the watchdog cannot stop a `while` loop (an endless `stvis_update` hung the render thread on an x86_64 Android device), so every platform runs the fast interpreter. The watchdog budgets the calling thread's CPU time (`STVIS_WASM_TIMEOUT_MS = 25 ms`), so a thread the OS starves on a busy phone is not killed; a wall backstop of 40 budgets (`stvis_wasm.c` / `STVIS_WASM_WALL_BUDGETS`) still ends one. On expiry the watchdog thread calls `wasm_runtime_terminate(inst)` and `wasm_cluster_cancel_thread(exec_env)` to stop tight loops.
- **Browser Studio (https://stellio.ru/visualizer/studio/):** `stvis_core` built with Emscripten (`SOKOL_WGPU`); `stvis_wasm_web.c` replaces WAMR and runs `update.wasm` in the browser's `WebAssembly.Instance` with the same zero-import, memory-cap, ABI and bounds checks. The page's thread cannot stop a runaway loop, so before the engine loads a preset a Worker runs every WebAssembly module in it through `stvis_init` and 120 `stvis_update` calls (the param defaults; silence, then music with beats); a call still running after 0.1 s, all of them past 5 s, or a ZIP the page cannot read is refused with `E_WASM_TIMEOUT` and the page stays usable. After that three frames in a row over 25 ms of wall time are `E_WASM_TIMEOUT` too.

### In The Manifest

| Field | Type | Required | Description |
|---|---|---|---|
| `wasm` | `object` | No | `{ "path": "update.wasm", "memory_kb": 4096, "max_instances": 0, "max_vertices": 0, "max_indices": 0 }`. |

`modulators` are ignored when `update.wasm` writes `uniforms[0..15]`. `ctx->params[0..15]` are the manifest's `params`, `quality_tier` is `u_quality`, `bands[16]` and `lookahead_*` come from the same analysis as the band uniforms.

| Limit | Value | Code past it |
|---|---|---|
| WASM linear memory cap (initial pages included) | `4096 KB` default, `16384 KB` max | `E_WASM_ABI` |
| WASM per-frame execution time | `2 ms` soft target (`STVIS_WASM_TIMEOUT_MS = 25 ms` of CPU time, 1 s wall backstop, hard watchdog in `stvis_abi.h`) | `E_WASM_TIMEOUT` |
| WASM instanced particles (`max_instances`) | `<= 65536` | `E_MANIFEST_SCHEMA` |
| WASM mesh vertices (`max_vertices`) | `<= 65536` | `E_MANIFEST_SCHEMA` |
| WASM mesh indices (`max_indices`; each index `< vertex_count`) | `<= 196608` | `E_MANIFEST_SCHEMA` / `E_WASM_ABI` |

### Geometry From C

| Geometry | Draw Call | Vertex Buffers | Attributes |
|---|---|---|---|
| `"instanced_quad"` (WASM) | `sg_draw(0, 4, instance_count)`, a triangle strip | `buf[0]`: unit quad `[-1,1]^2` (stride 8)<br>`buf[1]`: `ParticleInstance[]` from WASM (stride 32, per-instance) | `loc 0`: `vec2 a_quad_pos`<br>`loc 1`: `vec4 a_inst_0` (`x, y, size, aux`)<br>`loc 2`: `vec4 a_inst_1` (`r, g, b, a`) |
| `"mesh"` | `sg_draw(0, count, 1)` (indexed if `index_count > 0`) | `buf[0]`: `MeshVertex[]` (stride 64)<br>`index_buf`: `uint32_t[]` (optional) | `loc 0`: `vec3 a_pos` (off `0`)<br>`loc 1`: `vec2 a_uv` (off `12`)<br>`loc 2`: `vec3 a_normal` (off `20`)<br>`loc 3`: `vec4 a_color` (off `32`)<br>`loc 4`: `vec4 a_aux` (off `48`) |

### Packing And Errors

`stvis-pack` compiles `update.c` with clang (WebAssembly too, 100 MB, fetched once) and stores it as `update.wasm`; a preset with a ready `update.wasm` and no `update.c` needs no compiler. Errors name your line: `update.c:21:9: error: use of undeclared identifier 'x' [E_WASM_ABI]`.

| Code | Meaning |
|---|---|
| `E_WASM_ABI` | Missing export or one of another signature, no exported `memory`, a start function, `abi_version` mismatch, forbidden host import, initial memory over the cap, out-of-bounds pointer/count, or index `>= vertex_count`. |
| `E_WASM_TRAP` | Runtime WASM trap (unreachable, OOB memory access, divide by zero). |
| `E_WASM_TIMEOUT` | WASM `stvis_init` or `stvis_update` used over `25 ms` of its thread's CPU time (`STVIS_WASM_TIMEOUT_MS`), or 1 s of wall time. |
