# Stellio Visualizer Presets (`stvis/1`)

Official source repository for Stellio's built-in `.stvis` music visualizer presets. Each folder under [`presets/`](presets/) is a standalone `stvis/1` preset source tree (`manifest.json`, GLSL 450 shaders, optional `update.c` WASM module, and optional texture assets) that also serves as a worked example of the `stvis/1` engine.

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

## Preset Layout

```text
presets/<id>/
├── manifest.json          # stvis/1 manifest (inputs, params, modulators/wasm, targets, passes)
├── update.c               # Optional: pure C99 (-nostdlib) compiled to wasm32
├── shaders/
│   ├── <pass>.frag.glsl   # GLSL 450 fragment shader body (no #version)
│   └── <pass>.vert.glsl   # Optional vertex shader (for instanced_quad / mesh passes)
└── assets/                # Optional PNG/JPEG/WebP textures (slots 0..3)
```

## Packing & Verifying

Presets are compiled and verified with `stvis_pack.py` (which cross-compiles GLSL 450 via `sokol-shdc` to GLES 3.00, Metal, and Desktop GL 4.10, compiles optional `update.c` to `wasm32`, and runs the headless verifier).

From a sibling `stellio` checkout (`../stellio` alongside this repository):

```sh
# Pack and headlessly verify a single preset
python3 ../stellio/player/feature/visualizer_stvis/tools/stvis-pack/stvis_pack.py build \
  presets/classic_waveform -o /tmp/classic_waveform.stvis \
  --verify --sheet /tmp/classic_waveform_sheet.png

# Pack and verify all 7 built-in presets into stellio's presets/built/
../stellio/player/feature/visualizer_stvis/scripts/pack_builtin_presets.sh
```

Override the preset repo location when invoking `pack_builtin_presets.sh` with `STVIS_PRESETS_REPO=/path/to/stellio-visualizer-presets`.

## `stvis/1` Format Reference

- **ABI & Uniforms:** `player/feature/visualizer_stvis/native/include/stvis_abi.h` (in `stellio`)
- **Shader Preludes:** `player/feature/visualizer_stvis/tools/stvis-pack/prelude/stvis_prelude.{vert,frag}.glsl`
- **Browser Previewer & Live Docs:** `player/feature/visualizer_stvis/web/`
