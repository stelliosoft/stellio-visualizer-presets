## 9. Quality Tiers & Stable Error Codes

### Quality Degradation Tiers

The C core applies the tier (`tier_scale_factor`, `tier_budget_cap`); the host picks it (`StvisQualityController`) and sets its surface scale.

| Tier (`quality_tier`) | Target scale cap | WASM `budget_*`, compute `threads`, GPU `instances` | `optional: true` passes | Host surface scale | FPS cap (Balanced, BatterySaver and Low Power Mode; Auto none) |
|---|---|---|---|---|---|
| **High** (`0`) | manifest `scale` | 100% | Run | `1.0` | none |
| **Balanced** (`1`) | `0.75` | 65% | Skipped | `1.0` | `60` |
| **Low-End** (`2`) | `0.5` | 35% | Skipped | `0.75` | `30` |
| **Minimal** (`3`) | `0.25` | 20% | Skipped | `0.5` | `30` |

Fixed-size targets are not scaled. User modes: **High**, **Balanced**, **BatterySaver** (= Low-End) and **Auto**; OS Low Power Mode, and the OS throttling for heat (Android thermal status severe and up, iOS `serious` and up), hold at least Low-End and 30 fps. Auto settles anywhere from Balanced on a phone (High on desktop) down to Minimal, the floor under GPU overload; the explicit modes reach it only by the GPU guard below.

**Auto** degrades on the frame cost = max(CPU ms, GPU ms) (`stvis_last_frame_ms`); where the GPU time is whole (GL `TIMESTAMP` pairs, Metal), the CPU ms leave out the passes to the screen, which hold the wait for the next display image. GPU time comes from GL `EXT_disjoint_timer_query` (a `GL_TIMESTAMP` pair a frame where the GPU has timestamps: Adreno's `GL_TIME_ELAPSED` leaves compute dispatches out) or Metal command-buffer GPU times (commit to completion on the iOS Simulator, which reports none); the Studio runs a simpler port of Auto (`autoQuality`). Without the GL extension the cost is CPU time only. Auto cannot see a GPU-bound frame there.

- The budget is 93% of the frame interval at the even pace the display gives the active FPS cap (45 shows as 40 at 120 Hz): `31 ms` at the default 30 fps, `15.5 ms` at 60. A GPU time is read at whatever clock the GPU runs, and the OS lowers the clock until the GPU is mostly busy: on an Adreno 618 at 30 fps a frame that takes 47% of the GPU reads 24 ms, one that takes 75% 26 ms. A time within the budget says little about the load; over 93% of the interval the clock is at its top or close (the OS lets the GPU run up to about 90% busy below it).
- A cost over two frame intervals jumps at once to the tier predicted to fit the budget.
- A sustained cost over the budget (90 frames, or 13 in a row over the whole frame interval) steps down one tier. The first half second after a load, a tier change or a pause does not count: the GPU clock is still rising.
- A tier up is tried once after 120 frames within the budget. A try that overruns within 180 frames steps back, and the ratio it measured predicts the next one: only when that fits 2/3 of the budget (a tier left later than that: by the ratio of the GPU `instances` column above, until the preset is shown again). Beats that miss more than one frame in eight step down too.
- A step down that leaves a frame over its interval and takes less than a tenth off the cost is undone, and Auto stays at least at that tier while the preset is shown: put the cost in what the tiers shrink (scaled targets, `instances`, `threads`, `budget_*`).
- The tier is remembered per preset pack (name, version and bytes) and graphics API, across sessions, with the too heavy list's expiry: an app or system update (on Android the GPU driver too) starts it over (`GpuVerdicts`).
- Auto trades resolution, never frame rate: its tiers keep the user's FPS limit (a worm held at Minimal costs 7 ms of GPU on an iPhone 16 Pro Max: 95 fps, where the old 30 fps tier cap made it lag).
- In every mode, a floor still over a frame interval at the cap caps the FPS at the first even part of the rate (half, a third...) that keeps the GPU at most 60% busy (at least `4 fps`); the full rate is tried again after 4 s, then 8 and so on up to 32, until it holds.

**GPU guard** (every mode, `StvisQualityController`): no preset may hang the GPU, since a hang takes the whole app down (Adreno: the driver faults the process, Android kills it).

- A preset with no tier remembered starts at Minimal and climbs: Auto a tier per 10 frames within the budget, an explicit mode up to its own tier while the tier above, priced by its pixels and budget share (a pessimistic price: Sand Leviathan's 142 ms at Minimal prices High at 45 s, where it costs 1.8 s), stays under `500 ms`. The host surface starts at Minimal's scale.
- Pre-flight (GLES and Android Vulkan): before a preset's first frame this session, the frame is drawn off screen at 1/16 of each side and its GPU time measured (`glFinish`, on Vulkan `vkDeviceWaitIdle`; the lower of 2 frames, one if the first reaches `500 ms`) and scaled by the pixel ratio (about 256) to the real size. Up to `125 ms` predicted it passes; a prediction whose 1/4-side frame would itself pass `500 ms` stops the preset as too heavy; between, a second probe at 1/4 of each side (ratio about 16) decides: over `500 ms` stops it before any visible frame. A finer probe the host cannot time leaves the coarse verdict (over `500 ms` stops). A larger surface later re-probes only when the last probe's cost per pixel, scaled to it, passes `250 ms` (a pass on the coarse probe alone counts 4 times its prediction); a preset stopped is probed again at its retry. A probe frame that itself hangs the GPU (a preset about 256 times heavier than one that hangs at full size) still kills the app; the unproven marker below catches it next start. A climb on an unchanged surface (Balanced to High: larger targets, optional passes) is not probed; its price guards it. Metal has no pre-flight yet.
- The first 4 frames after a load or a tier change are not judged (the GPU timer reports late).
- Two frames over `100 ms`, or one over `500 ms`, drop to Minimal and cap the preset below the tier that overran, for the session (a later one climbs again from Minimal).
- 8 frames over `100 ms` at Minimal stop the preset: it shows "Too heavy for this device", stays on its last frame, and is not loaded on this device again until the app or the system changes (on Android the GPU driver too), or the user taps Retry on its error (`GpuVerdicts`, a file no backup takes).
- A preset a drawing renderer took is "unproven" until a judged frame under `100 ms` once its climb is over (or the renderer stops); presets a run finds unproven at start (the last run died on their first frames, a hang no watchdog can stop: on Adreno it takes the whole process down) are marked too heavy the same way.
- Android asks for a context the driver can reset (`EGL_EXT_create_context_robustness`); a context lost while drawing stops the preset as too heavy, and the next context reloads nothing. Metal: a command buffer that errors (the GPU watchdog cut it short) reads as a `10 s` frame.

### Stable Error Codes (`stvis-pack` & `stvis_core`)

| Code | Meaning |
|---|---|
| `E_FORMAT_VERSION` | Unsupported `"format"` major version (expected `"stvis/1"`). |
| `E_MANIFEST_SCHEMA` | Invalid JSON, missing required key, cycle in pass DAG, unknown `requires`, blend into `rgba32f`, or exceeded slot/pass count. |
| `E_GPU_UNSUPPORTED` | The GPU lacks a feature the preset needs (compute, `rgba32f` targets). No fallback. |
| `E_NO_HLSL` | Windows: the pack was built before `stvis-pack` wrote HLSL. Pack it again. |
| `E_SHADER_COMPILE` | GLSL/MSL/WGSL compile or link error (includes pass id and backend). |
| `E_BUDGET_VRAM` | Archive size, asset dimension, fixed target size, or total GPU memory exceeded device limit. |
| `E_BUDGET_GPU` | Reserved: an overloaded preset is paced at the Minimal floor, not stopped. |
| `E_RENDER_NAN` | Headless verification detected NaN/Inf pixel output. |
| `E_RENDER_BLACK` | Headless verification detected all-black or frozen frames. |
| `E_GPU_LOST` | Browser Studio: the WebGPU device was lost while the preset ran. |
| `E_INTERNAL` | Host or runtime failure outside the preset's control. |
| `E_NETWORK` | `stvis-pack`: a download (the Studio's engine, a Studio track, clang) or the share upload failed after a retry; the line names the URL and what to do. |
| `E_TIMEOUT` | `stvis-pack`: a step stalled (no frame for 20 s: an endless loop in `update.c` or a shader; GPU or engine start over 60 s); the line names the step, its time and the likely cause. |
