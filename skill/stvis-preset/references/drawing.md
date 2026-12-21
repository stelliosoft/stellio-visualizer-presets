## 5. Geometry, Instancing & Compute

| Mode | Draw / Dispatch | Vertex Buffer(s) | Vertex Attribute Locations (declare them: `layout(location=0) in vec2 a_quad_pos;`, -1 to 1) |
|---|---|---|---|
| `"fullscreen"` | `sg_draw(0, 3, 1)` | None | Prelude default VS outputs `v_uv ∈ [0, 1]^2`. |
| `"instanced_quad"` (GPU: `instances` / `instance_buffer`) | `sg_draw(0, 4, u_count)`, a triangle strip | `buf[0]`: unit quad<br>`buf[1]`: the named storage buffer (stride = buffer `stride`, per-instance) | `loc 0`: `vec2 a_quad_pos`<br>`loc 1..`: `vec4 a_inst_0..(stride/16 - 1)`; without `instance_buffer`, use `gl_InstanceIndex` and `u_vpass_*` |
| compute | `sg_dispatch(ceil(u_count / 64), 1, 1)` | storage buffers 0..3 | `layout(local_size_x = 64)`; `stvis_thread_id` |

- **Compute → draw:** a compute pass writes a `buffers` entry; a later `instanced_quad` pass names it as `instance_buffer` and reads it per instance. Hundreds of thousands of particles fit (393,216 in one of ours, [PRESETS.md](https://github.com/stelliosoft/stellio-visualizer-presets/blob/main/PRESETS.md)).
- **State across frames:** buffers keep their contents between frames and start zeroed; seed them in the compute shader (e.g. when `u_frame == 0.0` or a slot is all zero). `rgba32f` feedback targets hold exact per-texel state too.
- **Tier scaling:** compute `threads` and GPU `instances` scale together (Section 9), so a lower tier simulates and draws the same first `u_count` elements. Phones start at Balanced, 65% of them: where each instance is a word or a title, declare 5 times as many as you need and throw the rest off the screen (Minimal draws 20%), or the last ones vanish; check with `preview --tier 1`.

## 6. GLSL 450 Authoring Prelude

Authors write GLSL 450 bodies (no `#version`) under `shaders/<name>.frag.glsl`, optional `<name>.vert.glsl` (for `instanced_quad` / `mesh`), and `<name>.comp.glsl` (compute). `stvis-pack` prepends the stage prelude before invoking `sokol-shdc`:

```glsl
// Fragment and compute:
//   stvis_fft(float bin_0_to_1, float time_offset_sec) -> float
//   stvis_pcm(float x_0_to_1, float time_offset_sec)   -> float   (mono)
//   stvis_sample_target(tex_id, vec2 uv)               -> vec4  (macro; tex_id = u_pass_0..3)
//   stvis_sample_image(tex_id, vec2 uv)                -> vec4  (macro; u_cover_tex, u_lyrics_tex, u_track_text_tex, u_asset_0..3)
// Every stage:
//   stvis_fetch(tex_id, ivec2) -> vec4, stvis_target_size(tex_id) -> ivec2
//   stvis_lyric_line(int line), stvis_lyric_word(int line, int i), stvis_track_text(int what)   (inputs.md)
//   stvis_mod(int i) -> float, stvis_param(int i) -> float   (i in 0..15)
// Vertex: target reads are u_vpass_0..3 (stvis_fetch, stvis_sample_target); no audio helpers, no assets or cover:
// sample those in the compute pass and store the result in the instance buffer.
// Compute:
//   stvis_buffer(slot, Type, name);   // declares Type name[] at pass "buffers" slot 0..3 (std430)
//   stvis_thread_id                   // gl_GlobalInvocationID.x; local_size_x = 64
//   if (stvis_thread_id >= uint(u_count)) return;   // the last workgroup is padded
//
// Example: FFT 150 ms ahead (look-ahead):  float kick = stvis_fft(0.05, +0.15);
// Example: waveform 0.5 s in the past:     float old_wave = stvis_pcm(v_uv.x, -0.50);
```

- **Avoid `vec3` in custom uniforms** (no custom uniform blocks exist in `stvis/1`; all dynamic parameters flow through `StvisFrameBlock`).
- **Avoid `vec3` in buffer structs:** use `vec4` members (std430 aligns `vec3` to 16 bytes).
- **Avoid nested vector ternary (`?:`) chains** (known Adreno compiler bug; use `if`/`else` or `mix()`).
- **Use `textureLod(..., 0.0)`** inside divergent branches when sampling FBOs on mobile GPUs.
- **Shared code:** `#include "shaders/common.glsl"` on a line of its own splices that file in (a `.glsl` path from the preset folder; each file once per shader, so a second include of it is skipped). `stvis-pack` resolves it; diagnostics point at the included file's own lines, and the file ships in `src/` like any source.
- **WGSL reserved words:** a GLSL name WGSL reserves (`target`, `match`, `type`, `ref`, ...) is packed as `w_<name>` in every target; `src/` keeps the name as written. `--verify` compiles each WGSL stage in WebGPU (Dawn) first and names the GLSL file and line of a word it still refuses.
- **WGSL shifts by `u32` only:** when Tint rejects a signed shift amount (`no matching overload for 'operator >> (i32, i32)'`), `stvis-pack` recompiles the shader with every shift amount made unsigned at its width; a shader that compiles as written keeps its exact output.
