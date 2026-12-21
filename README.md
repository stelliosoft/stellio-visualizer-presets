# Stellio Visualizer Presets (`stvis/1`)

Official source repository for Stellio's built-in `.stvis` music visualizer presets, in the packs **Particles**, **Classic** and **ExoBlur** (Dune's presets left the app; their sources stay here as examples). Each folder under [`presets/<pack>/`](presets/) is a standalone `stvis/1` preset source tree (`manifest.json`, GLSL 450 shaders, optional `update.c` WASM module, and optional texture assets) that also serves as a worked example of the `stvis/1` engine.

One `.stvis` runs unchanged on Android (OpenGL ES 3; compute needs 3.1+), iOS and macOS (Metal), and the Browser Studio (WebGPU, Chrome only). A preset with `"requires": ["compute"]` fails with `E_GPU_UNSUPPORTED` on a GPU without compute; there is no fallback.

## Packs

### Dune ([`presets/dune`](presets/dune)), examples only: not in the app

| Preset | Name | Engine features demonstrated |
|---|---|---|
| [`dune_sand`](presets/dune/dune_sand) | Dune Sand | 393,216 compute-simulated sand grains over a CC0 dune photo (`asset:0`); the dune's ripples, baked offline from the photo into two terrain assets (`presets/dune/shared/bake/`), follow its contours with perspective and flash on bass rises; bass level, bass flux, mids and highs drive a 3x1 feedback `drive` pass (spectrum only, no beat); shaders symlinked into `presets/dune/shared/`; grains thinned per quality tier (`u_quality`) |
| [`thumper`](presets/dune/thumper) | Thumper | a leaning clockwork thumper (stake, drive spring, weight) ray-marched into a real dune photo seen from the crest ~40 degrees down (two assets), strikes on low-end onsets in the look-ahead spectrum (no beat grid, 0.8 s refractory), a 6x1 feedback `drive` pass, mids and highs blow spindrift off the crest and the sunlit edge, glints round the stake, 2,500 instanced grains |
| [`dune_lyrics`](presets/dune/dune_lyrics) | Dune Lyrics | the synced lyric line (`lyrics`) written in sand over a CC0 Namib photo (two assets: portrait crop, wide frame); old lines blow away and new ones gather from grains; a soft dusk band under the shown line keeps it legible; the words to come are dusky and turn sunlit as they are sung; feedback targets hold the line that left (`cur`, `hold`); bass, voice band and highs (spectrum only, no beat) drive the ground drift, the line's glow and the dust off the letters |

### Particles ([`presets/particles`](presets/particles))

Glowing particles in the cover's accent colour (`presets/shared/accent.glsl`), moved by the spectrum only. The Palette setting has their own colours, which they also wear without a cover.

| Preset | Name | Engine features demonstrated |
|---|---|---|
| [`luminous_particles`](presets/particles/luminous_particles) | Luminous 3D Particles | 4,096 grains in three shells and a spiral galaxy, worked out in the vertex shader: each by its own band, the bass level running outwards through the shells from a 1 s history; trail feedback and bloom |
| [`pulse_nebula`](presets/particles/pulse_nebula) | Pulse Nebula | 65,536 compute particles in strands: a ring shaped by the circular spectrum, a torn shell, spiral arms and sparks; each strand hears the spectrum as it was when its head passed (`stvis_fft` ago); a 2x1 feedback `drive` pass; tiers thin the particles |

### Classic ([`presets/classic`](presets/classic))

Timeless spectrum visualizers, driven by the spectrum only.

| Preset | Name | Engine features demonstrated |
|---|---|---|
| [`spectrum_bars`](presets/classic/spectrum_bars) | Spectrum Analyzer | LED bar analyser with gravity peak caps; per-bar state (height, cap, cap age, slow dB, auto-gain) in a 65x1 `rgba16f` feedback target; 32 or 64 bars from the screen's aspect; shared GLSL by `#include` |
| [`spectrum_ring`](presets/classic/spectrum_ring) | Spectrum Ring | mirrored circular spectrum around an empty centre, per-bar caps and auto-gain in a 65x1 feedback target, a dB tilt so the highs read; cheaper per-pixel path at `u_quality` 2+ |
| [`oscilloscope`](presets/classic/oscilloscope) | Oscilloscope | P31 phosphor scope of the `waveform`: sweep locked by correlation with the last frame (1-row targets), a half-resolution phosphor feedback target, a separable quarter-resolution glow; 8 passes |
| [`ocean_lyrics`](presets/classic/ocean_lyrics) | Ocean Lyrics | a dusk sea rolled by the bass on a GPU FFT (`fft*` passes) over 30,000 instanced water quads with a depth target; pause dives under to the cover hanging in the water; the timed lyric line in the sky, word by word |
| [`sand_cover_shatter`](presets/classic/sand_cover_shatter) | Sand Cover Shatter | the cover as 262,144 compute-simulated grains: a small burst on play, each grain moving by its band while playing, gathered whole on pause |

## Preset Layout

```text
presets/<pack>/<id>/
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

On macOS, Linux or Windows with [Node](https://nodejs.org) 20+, in the folder your preset is in:

```sh
npm install https://stellio.ru/visualizer/studio/stvis-pack.tgz
npx stvis-pack preview my_preset              # packs, then looks: about 6 s
npx stvis-pack live my_preset                 # the Studio in your browser, showing each save
npx stvis-pack build my_preset -o my.stvis    # packs only
npx stvis-pack share my_preset                # publishes it: a stellio.ru/v/… link for 14 days
```

`preview` draws the preset with the Browser Studio's engine, off screen. It plays 10 s of music, a pause and a new track, prints what the picture does (what the bass, the mids and the highs each change, each beat, the pause, the new cover, jumps, flashes, brightness, text contrast) and writes `<prefix>_sheet.png`: stills, one beat frame by frame, what moved, the spectrum under it, and the same moments before your last edit. `--clip` adds a video with sound (needs ffmpeg). `npx stvis-pack` lists the rest: your own song and cover, chosen moments, a parameter's value, quality tiers, reduced motion. The engine is fetched from stellio.ru and kept in `~/.cache/stvis-pack`; nothing of yours is sent.

`build` (`tools/stvis-pack/`) turns GLSL 450 into GLES 3.00 (render) / 3.10 (compute), Metal MSL, WGSL and GL 4.3 with `sokol-shdc`. Only a preset with an `update.c` needs a C compiler: `clang` is fetched once, for the first one (100 MB). C is compiled only here, never in the browser.

- **Source inside:** every `.stvis` carries its preset folder under `src/` (manifest, shaders, `update.c`, assets), so anyone can edit a copy: `unzip x.stvis 'src/*'`. The players never read it.
- **Errors** point at your own files, included ones too: `shaders/main.frag.glsl:12:0: error: 'foo' : undeclared identifier [E_SHADER_COMPILE]`. Pasted Shadertoy code gets `hint` lines (`iTime is u_time`).
- **`live`** rebuilds on each save and shows it at a local address; errors go to the terminal and onto the page.
- **`--verify`** (with a local `stvis_headless`): every WGSL stage compiled by WebGPU, then 600 headless frames, `preview.webp` (your own in the folder stays), `--sheet` / `--mp4`.

The [Browser Studio](https://stellio.ru/visualizer/studio/) has this same packer for shaders: **Edit** opens any preset's `src/` and shows each change right away; **New** starts from a template; **Download folder** gives the files this tool works on.

`npm test` packs every preset and checks every entry's hash against `tools/stvis-pack/test/expected.json` (`UPDATE_EXPECTED=1 npm test` after an intended change).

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
