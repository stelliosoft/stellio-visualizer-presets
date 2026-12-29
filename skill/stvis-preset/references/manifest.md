## 1. Bundle Layout, Platforms & Limits

A `.stvis` file is a standard ZIP archive (store or deflate). Shader files are named after the manifest's `shader` / `compute` name:

```text
<id>.stvis (ZIP)
├── manifest.json                     # Required: stvis/1 manifest
├── preview.webp                      # Optional: 512px-wide thumbnail: your own preview.webp beside manifest.json, else a frame stvis-pack --verify draws
├── update.wasm                       # Optional: wasm32 module implementing stvis_abi.h
├── shaders/
│   ├── <shader>.gles300.vert|frag    # Android render (GLSL ES 3.00)
│   ├── <shader>.gles310.comp         # Android compute (GLSL ES 3.10)
│   ├── <shader>.msl.vert|frag|comp   # iOS & macOS (Metal)
│   ├── <shader>.wgsl.vert|frag|comp  # Browser Studio (WebGPU)
│   ├── <shader>.hlsl.vert|frag|comp  # Windows (DirectX 11, shader model 5.0; absent from packs built before it)
│   ├── <shader>.spirv.vert|frag|comp # Android Vulkan (SPIR-V 1.x binary; absent from packs built before it)
│   └── <shader>.gl430.vert|frag|comp # Desktop GL 4.3 (built, no host uses it)
├── assets/                           # Optional: bundled images, PNG or JPEG (WebP fails E_MANIFEST_SCHEMA)
│   └── <name>.(png|jpg)
└── src/                              # The preset's source, always (Section 8): manifest, .glsl, update.c, assets
```

### Platforms

| Host | GPU API (`sokol_gfx`) | Render shaders | Compute shaders | `update.wasm` runs in |
|---|---|---|---|---|
| Android | OpenGL ES 3 context (`SOKOL_GLES3`) | `.gles300` (any GLES 3.0+) | `.gles310.comp` (GLES 3.1+) | WAMR fast interpreter |
| Android, Vulkan 1.3 + descriptor buffers (`StvisVulkan`) | Vulkan (`SOKOL_VULKAN`, `libstvis_vulkan.so`) | `.spirv` | `.spirv` | WAMR fast interpreter |
| iOS, macOS | Metal (`SOKOL_METAL`) | `.msl` | `.msl` | WAMR fast interpreter |
| Windows | DirectX 11 (`SOKOL_D3D11`, feature level 11.0) | `.hlsl` | `.hlsl` | WAMR fast interpreter |
| Browser Studio | WebGPU only (`SOKOL_WGPU`, Chrome); no WebGL2 | `.wgsl` | `.wgsl` | the browser's WebAssembly engine |
| none | OpenGL 4.3 core (`gl430`), built for completeness | `.gl430` | `.gl430` | — |

- **No fallback:** a preset with `"requires": ["compute"]` on a GPU without compute (or with `rgba32f` targets on a GPU that can't render and sample them) fails the load with `E_GPU_UNSUPPORTED` ("This preset needs a newer GPU"). Nothing is substituted.
- **Android's two hosts:** Vulkan where `StvisVulkan.usable` (Android 13+, 64-bit, Vulkan 1.3 with `VK_EXT_descriptor_buffer`, dynamic rendering, synchronization2 and buffer device address; the native probe passes) and the session can stay on it; GLES otherwise, and for this build after a Vulkan attach fails. The host is picked as a session starts, so the device comes up while the preset loads: Vulkan only when the library is warm (its last scan found every preset with `.spirv` shaders, every warm done, none failed) and the last preset opened was warm (`StvisPipelineWarmup.sessionOnVulkan`); a GLES session stays on GLES, and a Vulkan one goes to GLES only for a preset imported while it is open (it cannot warm while a view holds the one host; compiling it in the open would cost more than the switch), whose warm, once it lands, starts the next session on Vulkan. Warm: its pipelines are in the cache (`cacheDir/stvis_vulkan_pipelines.bin`), compiled ahead in a headless engine: an imported or downloaded pack after it is saved, the library 30 s after a launch's first frame when the state is new or stale (an install, an app or system update, a driver that started the cache over). The index `stvis_vulkan_warm.txt` keys packs by a hash of the zip's central directory; its head holds the fingerprint (vendor, device, driver version, pipeline cache UUID, app version, system build), the cache's length and the two flags: another fingerprint or a shorter cache makes all cold. Warms run one at a time at the lowest thread priority, only while the UI is idle (no window drawn for 2 s, or no activity in front: `StvisUiIdle`), never while a visualizer is open, and never beside a view on the native host; the queued ones go in one batch whose host reads and writes the cache once (so warming a library costs disk I/O linear in its size), ended early by a busy UI or a session's open, the rest staying queued; two warms in a row that ended in a crash turn Vulkan off for that build. An open reads no file, probes nothing and hashes only the zip's directory. `adb shell setprop debug.stellio.stvis.gpu gles|vulkan` forces either (the kill switch; forced Vulkan skips the warm check). A/B on an Intel Iris Xe Googlebook (the only eligible pool device; Adreno 618 lacks descriptor buffers): frame time p50/p95/p99 within ±5%, render-thread CPU −33…−65%; first open, session start to first frame, 268 ms on warm Vulkan vs 291 on GLES (medians of 12); an open plus 7 preset switches 677 ms vs 1081 (sums of medians), no dropped frame at a switch (GLES drops 1–2 while ANGLE compiles); a session before the warm is today's GLES (70 vs 79 ms load to frame). GLES warm (`StvisGlesWarm`): the first scan after an install, an app or system update loads the library's packs in a headless engine on a pbuffer context of its own (`nGlesWarm`), so the driver's shader cache holds their programs at the first open (A71 (S22 ROM) cold first opens 194–447 ms vs 12–75 warm); on the Vulkan warm's lane, a pack at a time under the same idle rules, sokol held by one side at a time (a view's setup waits for the pack warming); the marker `cacheDir/stvis_gles_warm` names the build, and a batch that ended in a crash is not tried again for it. A preset compiled cold on Vulkan would take 250–1300 ms, so a cold one never loads on it; a Vulkan session's switch to GLES costs ~90 ms more than a GLES open. The library's warm takes 60–1100 ms a preset; while scrolling it waits (jank 58–64% vs 60–66% without a warm, the debug build's continuous scroll) and runs ~2.5 s after the scroll stops, with no audio underrun.
- **Load-time compiling:** GPU drivers compile the shipped shader source at load (GLSL, MSL, HLSL, WGSL; SPIR-V is compiled to the GPU's code at load too); WAMR prepares the bytecode at load. Nothing compiles per frame.
- **Same picture everywhere:** one C core, one audio analysis (Section 4) and one lyric texture size on every host.

### Hard Limits (Enforced by `stvis-pack` and `stvis_core`)

| Resource | Limit | Error Code |
|---|---|---|
| Compressed `.stvis` archive size | `<= 16 MB` | `E_BUDGET_VRAM` |
| Uncompressed archive contents | `<= 32 MB` | `E_BUDGET_VRAM` |
| Custom image count (`assets`) | `<= 4` (`slot 0..3`) | `E_MANIFEST_SCHEMA` |
| Single custom image dimension | `<= 2048 × 2048` px | `E_BUDGET_VRAM` |
| GPU memory: targets + assets + buffers (+ crossfade images) | `<= 64 MB` in the Browser Studio (its canvas is a 1080p phone's), `128 MB` in the desktop app, a 32nd of the device's memory on Android and iOS (64 to 512 MB). Only buffers, fixed-size targets and assets past it refuse the preset; screen-sized (`scale`) targets past it are drawn smaller to fit (a 1320 × 2868 iPhone Pro Max), on Android and iOS also past a quarter of the memory the app may still take before the OS kills it (iOS `os_proc_available_memory`, Android `MemAvailable`, read when the engine is created; never under 64 MB). Sum it as buffers `count × stride` + targets `w × h × 8` (`rgba16f`; `4` `rgba8`, `16` `rgba32f`; × 2 with `feedback`, `+ w × h × 4` with `depth`) + assets `w × h × 4` | `E_BUDGET_VRAM` |
| Offscreen render targets (`targets`) | `<= 16` | `E_MANIFEST_SCHEMA` |
| Fixed target size | `<= 4096` px per side; every target is clamped to the GPU's max 2D image size | `E_BUDGET_VRAM` |
| Passes per preset (`passes`, render + compute) | `<= 16` | `E_MANIFEST_SCHEMA` |
| Offscreen target reads per pass | `<= 4` (`u_pass_0..3`, `u_vpass_0..3`) | `E_MANIFEST_SCHEMA` |
| Storage buffers (`buffers`, `STVIS_MAX_BUFFERS`) | `<= 8` per preset | `E_MANIFEST_SCHEMA` |
| Storage buffers per compute pass (`STVIS_MAX_PASS_BUFFERS`) | `<= 4` | `E_MANIFEST_SCHEMA` |
| Buffer `count`, compute `threads`, GPU `instances` (`STVIS_MAX_GPU_ITEMS`) | `<= 1048576` | `E_MANIFEST_SCHEMA` |
| Buffer `stride` | `16`, `32`, `48` or `64` bytes | `E_MANIFEST_SCHEMA` |
| Declarative modulators | `<= 16` (`stvis_mod(0..15)`) | `E_MANIFEST_SCHEMA` |
| User parameters (`params`) | `<= 16` floats (`stvis_param(0..15)`) | `E_MANIFEST_SCHEMA` |

## 2. `manifest.json` Schema (`stvis/1`)

### Top-Level Fields

| Key | Type | Required | Description |
|---|---|---|---|
| `format` | `string` | Yes | Must be `"stvis/1"`. |
| `id` | `string` | Yes | Lowercase slug `[a-z0-9_-]{1,64}` uniquely identifying the preset. |
| `name` | `string` | Yes | Display name shown in Stellio's preset picker. |
| `author` | `string` | Yes | Creator name or handle. |
| `version` | `string` | Yes | SemVer string (e.g. `"1.0.0"`). |
| `inputs` | `string[]` | Yes | Informational list of host inputs used: `"spectrum"`, `"waveform"`, `"energy"`, `"palette"`, `"history:<sec>s"`, `"lookahead:<sec>s"`, `"cover"`, `"lyrics"`, `"track_text"`. The host always uploads the whole audio texture. |
| `optional_inputs` | `string[]` | No | Informational (`"beats"`, `"lyrics"`, `"cover"`). A missing cover or lyric binds a 1×1 black texture and `u_has_* = 0.0`. |
| `transparent` | `bool` | No | Default `false`. `true`: made to lie over the player. Over it `u_overlay` is `1.0`, the screen starts empty and the final pass writes premultiplied RGBA; elsewhere `u_overlay` is `0.0` and the preset draws its own ground. Without it the player makes the dark parts of the picture see-through. |
| `blend` | `object` | No | The player's Blend settings this preset brings while it shows, see *`blend`*. |
| `requires` | `string[]` | No | GPU features the preset can't run without. Only `"compute"`. Required by any `buffers` or compute pass. |
| `assets` | `Asset[]` | No | Up to 4 bundled images: `{ "slot": 0..3, "path": "assets/...", "wrap": "clamp"\|"repeat", "filter": "linear"\|"nearest" }`. |
| `params` | `object` | No | User-tweakable parameters (`float`, `int`, `bool`, `color`, `choice`) exposed live in Stellio Player and packed sequentially into `stvis_param(0..15)` (16 floats max; `color` takes 3 floats RGB). |
| `modulators` | `object` | No | Up to 16 host-computed scalar envelopes/accumulators mapped in declaration order to `stvis_mod(0..15)`. |
| `buffers` | `object` | No | Named storage buffers, zero-filled at load and kept across frames: `{ "<name>": { "count": 1..1048576, "stride": 16\|32\|48\|64 } }`. Up to 8. |
| `targets` | `object` | No | Named offscreen render targets: `{ "format": "rgba16f"\|"rgba8"\|"rgba32f", "scale": 0.0..1.0, "width": int, "height": int, "feedback": bool, "depth": bool, "filter": "linear"\|"nearest" }`. Use either `scale` (of the viewport) or fixed `width`+`height`. |
| `passes` | `Pass[]` | Yes | Ordered pass list (render and compute; target reads form an acyclic DAG). Final pass must be a render pass targeting `"screen"`; earlier passes may target `"screen"` too (a later one with `"clear": false` draws over it, no full-size target needed). |

> **Host-owned placement:** The listener picks the placement (Cover, Blend, Full screen); a manifest cannot. Stellio renders the preset into whatever viewport area it owns and supplies `u_resolution` and `u_viewport_rect`, and where the player's cover is in that area, `u_cover_rect` (Cover: the cover in the screen-shaped surface the Scale setting lays on it; Blend: the cover's hole; Full screen: the cover's slot).

### `blend`

Settings of the Blend placement the preset looks best with; each key is optional, and one left out stays the listener's own. They apply while the preset shows and only to it: a setting the listener then changes is kept for this preset alone, and Reset brings the manifest's back. An unknown key fails `E_MANIFEST_SCHEMA`.

| Key | Value | Setting |
|---|---|---|
| `album_art` | `"visualize"`, `"hide"` or `"elements"` | Album art: the picture in the cover's place, no cover, or the cover drawn with the player's elements. |
| `above` | `bool` | Above elements: the preset lies over the player, which looks as with no visualizer. Goes with `"transparent": true`. |
| `elements_opacity` | `0..1` | Elements opacity. |
| `overlay_opacity` | `0..1` | Overlay opacity: the black veil between the picture and the elements. |

```json
"blend": { "album_art": "elements" }
```

### `targets` Formats

| `format` | Bytes/px | Sampling | Blending | Notes |
|---|---|---|---|---|
| `rgba16f` (default) | 8 | `linear` (default) or `nearest` | Yes | Falls back to `rgba8` on a GPU that can't render, sample and blend it. |
| `rgba8` | 4 | `linear` or `nearest` | Yes | LDR. |
| `rgba32f` | 16 | `nearest` only (unfilterable float) | No: a pass with `blend` other than `"none"` into it fails `E_MANIFEST_SCHEMA` | Exact state (positions, velocities). No fallback: unsupported → `E_GPU_UNSUPPORTED`. |

### `params` Entries

Declare interactive controls that Stellio automatically renders in the preset customization sheet. Values pack sequentially into `stvis_param(0..15)`:

| Type | Float Slots | JSON Schema | Shader Value |
|---|---|---|---|
| `"float"` | `1` | `{ "type": "float", "default": 1.0, "min": 0.0, "max": 2.0, "label": "Bloom" }` | Continuous float in `[min, max]` |
| `"int"` | `1` | `{ "type": "int", "default": 3, "min": 1, "max": 5, "label": "Sparks" }` | Integer stored as float |
| `"bool"` | `1` | `{ "type": "bool", "default": true, "label": "Studio grid" }` | `1.0` (true) or `0.0` (false) |
| `"color"` | `3` (RGB) | `{ "type": "color", "default": "#B1A8F6", "label": "Wave color" }` | 3 sequential floats: `r`, `g`, `b` in `[0, 1]`, sRGB as the hex is written |
| `"choice"` | `1` | `{ "type": "choice", "default": 0, "options": ["Rings", "Grid"], "label": "Style" }` | 0-based option index as float |

#### Let people pick a colour

`examples/colors` is this recipe as a whole preset. One slider, then two colours:

```json
"params": {
  "size":   { "type": "float", "default": 1.0, "min": 0.5, "max": 1.5, "label": "Size" },
  "orb":    { "type": "color", "default": "#FFB45C", "label": "Orb color" },
  "ground": { "type": "color", "default": "#2A1B4D", "label": "Background color" }
}
```

Slots follow the order of `params`, and a colour takes three of the 16. Count from 0, adding 3 for each colour above and 1 for anything else:

| setting | slots | in the shader |
|---|---|---|
| `size` | 0 | `stvis_param(0)` |
| `orb` | 1, 2, 3 | `param_color(1)` |
| `ground` | 4, 5, 6 | `param_color(4)` |

A setting added, removed or moved above a colour shifts its slots: nothing warns, the colour is just wrong. Add new ones at the end.

```glsl
// Above main(): the colour setting whose first slot is i, in linear light
vec3 param_color(int i) {
    return pow(vec3(stvis_param(i), stvis_param(i + 1), stvis_param(i + 2)), vec3(2.2));
}

// In main()
vec3 orb = param_color(1);
vec3 ground = param_color(4);
vec3 c = mix(ground, orb, 1.0 - smoothstep(0.30, 0.31, length(v_uv - 0.5)));
frag_color = vec4(pow(c, vec3(1.0 / 2.2)), 1.0); // back to sRGB, once, in the last pass
```

- The floats are the hex's own channels (`/ 255`, sRGB); `u_palette_*` is linear already. Linear colours mix and add with it as they are.
- Where the picked colour must show exactly, `mix` towards it; `1.0 - exp(-c)` or light added on top changes it.
- Any colour can be picked: look at yours in black and in white, each way round: `npx stvis-pack preview my_preset --fast --set 'orb=#000000' --set 'ground=#ffffff'` (`--set` takes a switch as `0` or `1`). In the Studio its color inputs change it live.
- `update.c` has the same floats, sRGB too, in `ctx->params[i]` to `[i + 2]`.

**Which app version:** a `color` setting works from Stellio 7.10.0. The circle in the row and the app's color picker need a Stellio newer than 7.11.2; 7.10.0 to 7.11.2 show a hex field and a strip of ready colors instead, and the preset itself draws the same.

What the person sees: a row with the label and a circle filled with the colour; a tap opens Stellio's own color picker, and the preset is drawn in the new colour. The pick is saved per preset `id` and setting key; **Reset** brings `default` back. The Studio shows the browser's color input.

- `default` is `"#RRGGBB"`: no alpha, no short form. Left out, it is white. Anything else is `E_MANIFEST_SCHEMA` in `stvis-pack` and the Studio; a file that got past them shows white in the app, and Stellio up to 7.11.2 refuses the whole preset over a wrong text (such as `"#FFF"`).
- A new `default` shows only to those who picked nothing; a renamed key starts at its default. A shared or exported `.stvis` carries the defaults, not the picks; the Studio's Save writes its picks in as the defaults.

### `modulators` Entries

Each modulator evaluates once per frame using seconds-based math (frame-rate independent):

- **Envelope follower:** `{ "source": "energy"|"bass"|"low_mid"|"high_mid"|"treble"|"beat", "attack": 0.015, "release": 0.20 }` (`"beat"` is a guess and often offbeat: take a band)
- **Phase accumulator:** `{ "integrate": "energy"|"bass"|"low_mid"|"high_mid"|"treble", "speed": 0.8, "base": 0.15 }` (`value += (base + source * speed) * dt`)
- **EMA smoother:** `{ "smooth": "energy"|"bass"|..., "tau": 0.25 }` (`alpha = 1 - exp(-dt / tau)`)

### `passes` Entries: Render Pass

| Key | Type | Default | Description |
|---|---|---|---|
| `id` | `string` | Required | Unique pass identifier. |
| `geometry` | `string` | Required | `"fullscreen"`, `"instanced_quad"`, or `"mesh"`. |
| `shader` | `string` | Required | Shader name: `shaders/<shader>.<backend>.(vert|frag)`. |
| `target` | `string` | Required | Offscreen target name from `targets`, or `"screen"`. |
| `clear` | `bool` | `true` | If `true`, clears color to `(0, 0, 0, 1)` (and depth to `1.0` if target has `depth: true`). If `false`, keeps previous contents. |
| `depth_test` | `bool` | `false` | Enables `LESS_EQUAL` depth test & depth write (target must have `"depth": true`). |
| `blend` | `string` | `"none"` | `"none"`, `"alpha"`, `"additive"`, or `"premultiplied"`. `"none"` only into `rgba32f`. |
| `optional` | `bool` | `false` | Skipped in every tier below **High**; a read of its target that frame binds black. |
| `reads` | `string[]` | `[]` | Textures read by this pass: built-ins (`"audio"`, `"cover"`, `"lyrics"`, `"track_text"`, `"asset:0..3"`) and up to 4 offscreen targets (`"<target>"` or `"<target>:prev"` for feedback targets), bound as `u_pass_0..3` (fragment) and `u_vpass_0..3` (vertex), numbered over the targets in `reads` order, the same `k` in both stages. |
| `instances` | `int` | buffer `count` | `instanced_quad` only: GPU-driven instance count `1..1048576`; below the `instance_buffer`'s `count` it draws the first `instances` elements (a cheap haze pass over a quarter of the particles). |
| `instance_buffer` | `string` | — | `instanced_quad` only: a `buffers` name read per instance as `a_inst_0..(stride/16 - 1)`. |

### `passes` Entries: Compute Pass

`{ "id": "simulate", "compute": "simulate", "threads": 262144, "buffers": ["particles"], "reads": ["audio"] }`

| Key | Type | Description |
|---|---|---|
| `id` | `string` | Unique pass identifier. |
| `compute` | `string` | Shader name: `shaders/<compute>.<backend>.comp`. No `geometry`, `shader` or `target`. |
| `threads` | `int` | Invocations `1..1048576`, at most the `count` of every buffer the pass binds; dispatched as `ceil(threads / 64)` workgroups of 64 (buffers are allocated to a whole workgroup, so the padding threads stay in bounds; still guard on `u_count`). The active tier scales it (Section 9); the shader reads the scaled count as `u_count`. |
| `buffers` | `string[]` | Up to 4 `buffers` names, bound in order as storage buffer slots `0..3` (read-write). |
| `reads` | `string[]` | Same built-ins and target reads as a render pass. |
