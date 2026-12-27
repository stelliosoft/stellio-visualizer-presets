## 8. `stvis-pack` CLI Contract

`stvis-pack` runs on your computer: Node 20 or newer on macOS, Windows or Linux, nothing else to install. Its source, with our presets: [`stelliosoft/stellio-visualizer-presets`](https://github.com/stelliosoft/stellio-visualizer-presets) (`tools/stvis-pack/`).

```sh
npm install "https://github.com/stelliosoft/stellio-visualizer-presets/releases/latest/download/stvis-pack.tgz"
npx stvis-pack preview ./my_preset     # packs, draws, says what it does, writes a sheet of frames
npx stvis-pack live ./my_preset        # the Studio on your computer, redrawn on each save; errors here and there
npx stvis-pack build ./my_preset -o my_preset.stvis
```

A preset with C code (`update.c`) is built only here: the first one fetches the compiler, 100 MB, once. The Studio edits shaders, the manifest and pictures of any preset and shows the result at once; C it only shows, and plays the `update.wasm` the bundle came with.

### Source In Every Bundle (`src/`)

`stvis-pack` always copies the preset's source into the bundle under `src/`, with its own paths: `src/manifest.json`, `src/shaders/*.glsl`, the asset images, any `.md`. A source file is any file of the preset folder with the extension `glsl`, `c`, `h`, `json`, `md`, `png`, `jpg`, `jpeg` or `webp`, outside dot folders (`.stvis/`, `.git/`); there is no opt-out, so anyone can edit a copy of any preset. The runtimes never read `src/`. Nothing checks that `src/` builds the shipped binaries; it counts in the size limits (Section 1) like any entry, and stellio.ru accepts only those extensions under `src/`.

### Diagnostics

A failed build reports diagnostics in the author's own files and lines (the prelude and combined sources are mapped back):

```text
shaders/composite.frag.glsl:5:0: error: 'undefined_thing' : undeclared identifier [E_SHADER_COMPILE]
shaders/main.frag.glsl:0:0: hint: iTime is u_time
```

`file:line:col: severity: message [CODE]`: severity is `error`, `warning` or `hint`; line `0` means the whole file and col `0` an unknown column (glslang gives none). An error the WGSL translator (Tint) raises has no line and says `(in the WGSL (WebGPU) translation, which is stricter than GLSL)`. Hints name the stvis/1 equivalent of Shadertoy code (`mainImage`, `iTime`, `iResolution`, `iChannelN`, `texture2D`, `gl_FragColor`) and of a `#version`, `precision` or `uniform` line, the prelude's job.

### The Studio's Meters

**Record** saves the canvas with its sound as heard to a `.webm`: a frame drawing the PCM heard now sits within 5 ms of its sound (Chrome). The meters read at its canvas (1080 × 1920, a 1080p phone):

| Meter | Definition |
|---|---|
| `FPS` | Frames drawn per second, capped by the display |
| `WASM` | CPU ms of this frame's `stvis_update` |
| `Frame` | CPU ms of this frame in the engine (WASM, uploads, encoding the passes) |
| `GPU` | GPU ms of this frame: WebGPU timestamps at each pass's start and end, the time any pass ran; `--` where the browser grants no `timestamp-query`. A light preset reads higher than its share of a busy GPU, which clocks down when idle |
| `Tier` | The quality tier (Section 9); `(8b)` when `rgba16f` targets fell back to `rgba8` |
| `Passes` | Passes run this frame; `(-n)` optional passes skipped below High |
| `Geom` | Vertices of a WASM mesh, else instances drawn this frame: WASM `instance_count` plus each `instance_buffer` pass's count |
| `VRAM` | The sum `E_BUDGET_VRAM` checks (targets, assets, storage buffers `count × stride`, crossfade images) at the canvas size and tier; a phone at 1080 × 2400 reads up to a quarter more (its viewport-scaled targets) |

### Deterministic Pipeline

1. **Schema Check:** Validates `manifest.json`, `requires` vs `buffers` / compute passes, buffer and pass references, pass DAG acyclicity, and asset paths.
2. **WASM Compile (optional):** Compiles `update.c` with clang `--target=wasm32 -O3 -nostdlib` (headers: `stvis_abi.h` and clang's freestanding ones such as `stdint.h`, no libc); `stvis_abi.h`'s prototypes refuse an export of another signature at its `update.c` line. Without `update.c`, a prebuilt `update.wasm` is copied; `--verify` then refuses one the hosts would (Host Checks, Section 7).
3. **Shader Cross-Compile:** Prepends the stage prelude and compiles render shaders via `sokol-shdc -l glsl300es:metal_macos:hlsl5:glsl430:wgsl` and compute shaders via `-l glsl310es:metal_macos:hlsl5:glsl430:wgsl` (`-f bare`) to `.gles300` / `.gles310`, `.msl` and `.hlsl` (canonical slot normalization), `.gl430` and `.wgsl`; `-l spirv_vk` to `.spirv`.
4. **Headless 600-Frame Verification (`--verify`, CLI only):** Boots `stvis_core` offscreen at 60 fps with the synthesised reference track, test cover art, and test lyrics. Fails on shader error, WASM trap/timeout, NaN pixel, all-black output, or zero frame delta. Emits `preview.webp`, 4-frame contact sheet, and optional beat-synced H.264 MP4.
5. **Archive Emission:** Writes `<id>.stvis` (ZIP, deflate level 6, entries `src/` included sorted by path, a fixed date): the same sources give the same bytes in Node and in the browser.
