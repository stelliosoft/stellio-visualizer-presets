# Stellio Visualizer Presets (`stvis/1`)

Official source repository for Stellio's 9 built-in `.stvis` music visualizer presets. Each folder under [`presets/`](presets/) is a standalone `stvis/1` preset source tree (`manifest.json`, GLSL 450 shaders, optional `update.c` WASM module, and optional texture assets) that also serves as a worked example of the `stvis/1` engine.

One `.stvis` runs unchanged on Android (OpenGL ES 3; compute needs 3.1+), iOS and macOS (Metal), and the Browser Studio (WebGPU, Chrome only). A preset with `"requires": ["compute"]` fails with `E_GPU_UNSUPPORTED` on a GPU without compute; there is no fallback.

## Official Presets

| Preset | Name | Engine features demonstrated |
|---|---|---|
| [`classic_waveform`](presets/classic_waveform) | Classic Reactive Waveform | Zero-WASM declarative `modulators` (`attack`/`release`, `smooth`, `integrate`), `history`/`lookahead` audio ring sampling, `scene:prev` feedback, user `params` (`smoothness`, `wave_color`, `bloom`, `show_grid`) |
| [`luminous_particles`](presets/luminous_particles) | Luminous 3D Particles | `update.c` (WAMR `wasm32`) driving up to 4,096 `instanced_quad` particles, `scene:prev` trail decay feedback, track/theme palette modes, optional separable bloom |
| [`galactic_ride`](presets/galactic_ride) | Galactic Ride | Custom image asset (`asset:0` cockpit overlay with cover-fit sampling), procedural space highway shader, WASM-driven instanced warp stars |
| [`dark_forest`](presets/dark_forest) | Dark Forest Fly-Through | 3D SDF raymarching forest scene combined with 420 WASM-driven additive `instanced_quad` fireflies and audio-reactive compositing |
| [`fractal_molecules`](presets/fractal_molecules) | Fractal Molecules Deep-Zoom | 3D SDF fractal deep-zoom raymarching at scaled HDR resolution (`scale: 0.45`) with `scene:prev` temporal feedback and WASM-driven modulation |
| [`galactic_journey`](presets/galactic_journey) | Galactic Journey | Multi-pass warp tunnel, 1,600 WASM-driven `instanced_quad` stars, and an additive audio-reactive HUD (`lookahead:0.15s`, spectrum + waveform) |
| [`cover_shatter`](presets/cover_shatter) | Cover Art Shatter | Dynamic 1,000-shard 3D `mesh` (`depth: true`, `depth_test: true`, 3,036 vertices in `update.c`) textured with playing track `cover` art, plus 512 additive `instanced_quad` sparks |
| [`fire_lyrics`](presets/fire_lyrics) | Ember Lyrics | Synced `lyrics` texture (`u_lyrics_tex`, `u_has_lyrics`, `u_lyric_progress`) with turbulent FBM flames rising directly off the letters, volumetric fire curtain fallback, 1,200 WASM-driven `instanced_quad` ember sparks, and live `params` (`fire_intensity`, `flame_palette`, `ember_density`) |
| [`pulse_nebula`](presets/pulse_nebula) | Pulse Nebula | Compute demo: 262,144 particles simulated in a compute pass (`requires: ["compute"]`, `buffers`, `threads`) and drawn by GPU instancing (`instance_buffer`), `scene:prev` trails, optional bloom |

[`examples/`](examples/) holds presets that are not built in:

| Folder | Name | Shows |
| --- | --- | --- |
| [`dune_sand`](examples/dune_sand) | Dune Sand | 786,432 compute-simulated sand grains over a CC0 dune photo (`asset:0`), kicks make grains hop (`u_beat_impulse`), a 1x1 feedback `drive` pass for gusts |

## Preset Layout

```text
presets/<id>/
├── manifest.json            # stvis/1 manifest (inputs, requires, params, modulators/wasm, buffers, targets, passes)
├── update.c                 # Optional: pure C99 (-nostdlib) compiled to wasm32
├── shaders/
│   ├── <shader>.frag.glsl   # GLSL 450 fragment shader body (no #version)
│   ├── <shader>.vert.glsl   # Optional vertex shader (for instanced_quad / mesh passes)
│   ├── <shader>.comp.glsl   # Compute shader (for compute passes; workgroup 64)
│   └── <any>.glsl           # Optional shared code: #include "shaders/<any>.glsl" (path from the preset folder)
└── assets/                  # Optional PNG/JPEG textures (slots 0..3; no WebP)
```

## Packing & Previewing

`stvis-pack` (`tools/stvis-pack/`) packs a preset folder into a `.stvis`: GLSL 450 to GLES 3.00 (render) / 3.10 (compute), Metal MSL, WGSL and GL 4.3 with `sokol-shdc`, and `update.c` to `update.wasm` with clang. Both compilers run as WebAssembly (sokol-shdc built by `tools/stvis-pack/sokol-shdc/build.sh`; clang from the pinned [`@yowasp/clang`](https://yowasp.org/)), so nothing native is installed. Node 20 or newer:

```sh
git clone https://github.com/stelliosoft/stellio-visualizer-presets.git
cd stellio-visualizer-presets && npm ci
npx stvis-pack build presets/classic_waveform -o classic_waveform.stvis
npx stvis-pack build ./my_preset --watch
```

- **Source inside:** every `.stvis` carries its preset folder under `src/` (manifest, shaders, `update.c`, assets), so anyone can remix it: `unzip x.stvis 'src/*'`. The players never read it.
- **Errors** point at your own files: `shaders/main.frag.glsl:12:0: error: 'foo' : undeclared identifier [E_SHADER_COMPILE]`. Pasted Shadertoy code gets `hint` lines (`iTime is u_time`). An error in an `#include`d file points at that file's line.
- **`--watch`** rebuilds on each save and writes `<preset>/.stvis/status.json` (`generation`, `state`, `diagnostics`): an agent edits, waits for the next generation and reads it. Format: [API reference](https://stellio.ru/visualizer) §8.
- **`--verify`** (with a local `stvis_headless`): 600 headless frames, `preview.webp`, `--sheet` / `--mp4`.

The Browser Studio runs this same packer in the page and writes byte-identical files: **Open folder** (Chrome or Edge) rebuilds and renders on each save and adds the first frames' fps, GPU time and `frame.png` to the status; **Remix** opens any preset's `src/`; **New** starts from a template.

`npm test` packs the 9 presets and checks every entry's hash against `tools/stvis-pack/test/expected.json` (`UPDATE_EXPECTED=1 npm test` after an intended change).

### Rebuilding all built-in presets (Stellio contributors)

From a sibling `stellio` checkout (`../stellio` alongside this repository):

```sh
../stellio/player/feature/visualizer_stvis/scripts/pack_builtin_presets.sh
```

Override the preset repo location when invoking `pack_builtin_presets.sh` with `STVIS_PRESETS_REPO=/path/to/stellio-visualizer-presets`.

## `stvis/1` Format Reference

- **Packager:** [`tools/stvis-pack/`](tools/stvis-pack/) (`packer.mjs` shared by `cli.mjs` and the Studio's `worker.mjs`)
- **ABI & Uniforms:** [`tools/stvis-pack/include/stvis_abi.h`](tools/stvis-pack/include/stvis_abi.h)
- **Shader Preludes:** [`tools/stvis-pack/prelude/stvis_prelude.{vert,frag,comp,common}.glsl`](tools/stvis-pack/prelude/)
