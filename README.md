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
| [`fire_lyrics`](presets/fire_lyrics) | Ember Lyrics | Synced `lyrics` texture (`u_lyrics_tex`, `u_has_lyrics`, `u_lyric_progress`) with turbulent FBM flames rising directly off the letters, volumetric fire curtain fallback, 1,200 WASM-driven `instanced_quad` ember sparks, and live `params` (`fire_intensity`, `flame_palette`, `ember_density`) |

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

## Packing & Previewing

This repository bundles the standalone `stvis-pack` packager (`tools/stvis-pack/stvis_pack.py`), shader preludes, and `stvis_abi.h`. On first run, `stvis_pack.py` automatically downloads `sokol-shdc` into `~/.cache/stellio-stvis/bin/` (macOS arm64/x64, Linux x64/arm64, Windows x64) and cross-compiles GLSL 450 to GLES 3.00, Metal MSL, and Desktop GL 4.10 — with zero `stellio` monorepo dependencies.

```sh
git clone https://github.com/stelliosoft/stellio-visualizer-presets.git
python3 stellio-visualizer-presets/tools/stvis-pack/stvis_pack.py build ./my_preset -o my_preset.stvis
```

To pack one of the official presets right away:

```sh
python3 tools/stvis-pack/stvis_pack.py build presets/classic_waveform -o classic_waveform.stvis
```

Drag and drop the resulting `.stvis` file into the Stellio Browser Studio (or click **Watch `.stvis`** over HTTPS / `localhost` in Chromium for instant hot-reload on every rebuild). Optional `--verify` (600-frame headless check + `preview.webp` + `--sheet` / `--mp4`) is also supported when a local `stvis_headless` binary is available.

### Rebuilding all built-in presets (Stellio contributors)

From a sibling `stellio` checkout (`../stellio` alongside this repository):

```sh
../stellio/player/feature/visualizer_stvis/scripts/pack_builtin_presets.sh
```

Override the preset repo location when invoking `pack_builtin_presets.sh` with `STVIS_PRESETS_REPO=/path/to/stellio-visualizer-presets`.

## `stvis/1` Format Reference

- **Packager CLI:** [`tools/stvis-pack/stvis_pack.py`](tools/stvis-pack/stvis_pack.py)
- **ABI & Uniforms:** [`tools/stvis-pack/include/stvis_abi.h`](tools/stvis-pack/include/stvis_abi.h)
- **Shader Preludes:** [`tools/stvis-pack/prelude/stvis_prelude.{vert,frag}.glsl`](tools/stvis-pack/prelude/)
