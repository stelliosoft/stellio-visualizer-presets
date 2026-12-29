## 3. Standard Uniform Block (`StvisFrameBlock`)

Exact size: **432 bytes** (`27 × vec4`, `SG_UNIFORMLAYOUT_STD140`). Bound as `stvis_vs_frame` (vertex, slot 0), `stvis_fs_frame` (fragment, slot 1) and `stvis_cs_frame` (compute, slot 0), each `vec4 _stvis_f[27]`.

| Row | Offset | Field(s) | Type | Range / Semantics |
|---|---|---|---|---|
| 0 | `0..7` | `u_resolution` | `vec2` | Current render target `(width, height)` in pixels (compute: the viewport) |
| 0 | `8..15` | `u_screen_res` | `vec2` | The screen the preset draws, `(width, height)` in pixels: the surface, or in Cover with its Scale above Fill up to 3 times it, the surface showing its centre ("screen" passes: `u_resolution` too; `gl_FragCoord` counts the surface's own pixels, so place by `v_uv`) |
| 1 | `16..31` | `u_viewport_rect` | `vec4` | Normalized `(x, y, w, h)` of the surface's whole box in the player screen, top-left origin; past `[0, 1]` where it overhangs the screen, never clipped to what shows |
| 2 | `32..35` | `u_time` | `float` | Monotonic preset elapsed time in seconds; past 8192 s (2 h 16 min) it wraps to stay in `[4096, 8192)`, so step with `u_dt`, never with a difference of two `u_time`s |
| 2 | `36..39` | `u_dt` | `float` | Frame delta time in seconds, clamped to `[0.001, 0.05]` |
| 2 | `40..43` | `u_frame` | `float` | Monotonic integer frame counter stored as float; wraps to 0 at 2^24 (39 h at 120 Hz) |
| 2 | `44..47` | `u_dpi` | `float` | Pixels of `u_screen_res` per dp: the display's scale (`1.0`, `2.0`, `3.0`), times Cover's Scale above Fill, in a target's pass too, whose `u_resolution` stays the target's own |
| 3 | `48..51` | `u_track_pos` | `float` | Song playback position in seconds at exact glass presentation time |
| 3 | `52..55` | `u_track_dur` | `float` | Track duration in seconds (`0.0` for live streams) |
| 3 | `56..59` | `u_is_playing` | `float` | `1.0` playing, `0.0` paused |
| 3 | `60..63` | `u_loop_mode` | `float` | Stellio `Loop` ordinal: `0.0` = No, `1.0` = List, `2.0` = Track, `3.0` = NextStop, `4.0` = NextList |
| 4 | `64..67` | `u_shuffle` | `float` | `1.0` shuffle enabled, `0.0` disabled |
| 4 | `68..71` | `u_transition` | `float` | `[0.0, 1.0]` preset crossfade weight (`1.0` steady-state, ramps `0 → 1` on preset enter) |
| 4 | `72..75` | `u_count` | `float` | This pass's compute threads or GPU instances after the tier scale; `0` otherwise |
| 4 | `76..79` | `u_quality` | `float` | The quality tier the host runs: `0` High, `1` Balanced, `2` Low-End, `3` Minimal (Section 9) |
| 5 | `80..95` | `u_event_times` | `vec4` | Seconds since last `(play_pause, track_change, seek, mode_change)` (`999.0` if never fired) |
| 6 | `96..99` | `u_bpm` | `float` | The beat grid's tempo in BPM, `65..240` (its period to a row, `1/120 s`: within 1.7%); held while the grid has let go; `120.0` until it first locks |
| 6 | `100..103` | `u_beat_phase` | `float` | `[0.0, 1.0)` phase within the current beat: `0.0` at each `u_beat_impulse` jump, advancing at `u_bpm` |
| 6 | `104..107` | `u_beat_impulse` | `float` | `[0.0, 1.0]` 1.0 on each detected beat, decays `e^(-t/0.14 s)`. A guess that is often offbeat: use the spectrum instead (`SKILL.md`, *Music into motion*) |
| 6 | `108..111` | `u_energy` | `float` | Smoothed energy over its AGC peak `[0.0, 1.0]` |
| 7 | `112..115` | `u_bass` | `float` | Smoothed band energy over its AGC peak `[0.0, 1.0]`, lowest quarter of the log range (`~20–110 Hz`) |
| 7 | `116..119` | `u_low_mid` | `float` | Second quarter (`~110–630 Hz`) |
| 7 | `120..123` | `u_high_mid` | `float` | Third quarter (`~630 Hz–3.6 kHz`) |
| 7 | `124..127` | `u_treble` | `float` | Top quarter (`~3.6–20 kHz`) |
| 8 | `128..143` | `u_audio_ring` | `vec4` | `(now_row, total_rows, rows_per_sec, ahead_rows)` for `u_audio_tex` |
| 9 | `144..147` | `u_cover_aspect` | `float` | `cover_width / cover_height` (`1.0` when square or missing) |
| 9 | `148..151` | `u_has_cover` | `float` | `1.0` real album art bound, `0.0` fallback |
| 9 | `152..155` | `u_lyric_progress` | `float` | `[0.0, 1.0]` progress through the line being sung |
| 9 | `156..159` | `u_has_lyrics` | `float` | `1.0` while a line with text is being sung, else `0.0`: no timed lyrics, before the first line, in an empty line |
| 10 | `160..163` | `u_lyric_timing` | `float` | `0.0` no timed lyrics, `1.0` the line is timed, `2.0` each word of it is |
| 10 | `164..167` | `u_lyric_word` | `float` | Index of the word being sung, between two the last one sung; `-1.0` before the first, and always at timing 1 |
| 10 | `168..171` | `u_lyric_word_progress` | `float` | `[0.0, 1.0]` progress through that word |
| 10 | `172..175` | `u_lyric_words` | `float` | Words in the line being sung, at most 64 |
| 11 | `176..191` | `u_palette_secondary` | `vec4` | The accent, one shade darker: each sRGB channel x 0.72 (linear RGB + `1.0`) |
| 12 | `192..207` | `u_palette_accent` | `vec4` | The accent the player's own UI wears now: the current cover's average colour in the skin's range (kept 3:1 against the skin's accent contrast where the skin sets one); without a cover, and for a colourless one where the user chose so, the skin's default colour for the track's queue position; the user's own colour where they picked one in Settings; a fixed orange before the first track's colour is known (linear RGB + `1.0`) |
| 13 | `208..223` | `u_palette_bg` | `vec4` | The skin's ground, not the cover's: `#0A0A12` on a dark skin, `#F4F4F8` on a light one (linear RGB; `a` 1.0 on a dark skin, 0.0 on a light one) |
| 14 | `224..239` | `u_asset_aspect` | `vec4` | Aspect ratios (`w / h`) of `u_asset_0..3` |
| 15..18 | `240..303` | `stvis_mod(0..15)` | `float` | Modulators, or `uniforms[0..15]` of `update.c` |
| 19..22 | `304..367` | `stvis_param(0..15)` | `float` | The `params` of `manifest.json` in their order; a colour takes three (`r`, `g`, `b`, sRGB: not linear as `u_palette_*`) |
| 23 | `368..371` | `u_beat_ahead` | `float` | Seconds until the next beat: until `u_beat_impulse` next jumps to `1.0` when the look-ahead rows hold that beat (`<= 0.15`, a whole row, `1/120 s`, at a time); past them, until the beat grid expects the next kick (up to one period); `-1.0` when there is none: the grid has let go |
| 23 | `372..375` | `u_beat_confidence` | `float` | How sure that beat is: `1.0` when the look-ahead holds it (it fires); for one the grid expects, the grid's lock `0.3..1.0` (how periodic the onsets are: a steady four-on-the-floor `~0.8`, noise never locks); `0.0` when none |
| 23 | `376..379` | `u_reduce_motion` | `float` | `1.0` when the OS asks for reduced motion (Android: animations off; iOS: Reduce Motion; Mac and the Studio: `prefers-reduced-motion`), else `0.0`. The engine already holds the frame's full-screen mean luminance to at most 3 flashes a second then; a preset may also calm its motion. |
| 23 | `380..383` | `u_overlay` | `float` | `1.0` when a `"transparent": true` preset lies over the player: `"screen"` passes clear to `(0, 0, 0, 0)` and what they write (premultiplied) is laid over the player's screen. `0.0`: the picture has the surface to itself, draw a ground |
| 24 | `384..399` | `u_cover_rect` | `vec4` | The player's cover in this surface: `(x, y, w, h)` in fractions of the surface, top-left origin as `u_viewport_rect`. Cover: the cover in the screen-shaped surface its Scale lays on it, inside `0..1` at Fill (the surface overhangs the cover, cropped to it), past `0..1` short of Fill (the cover runs past the surface, black bars there), above Fill as at Fill (the whole picture is zoomed); Blend: the cover's hole; Full screen: the cover's slot; a screen with no cover (the visualizer's own screen): `(0, 0, 1, 1)`. The player draws the cover centre-cropped into it. In `v_uv` (bottom-left) the cover spans `x ∈ [x, x + w]`, `y ∈ [1 - y - h, 1 - y]`. |
| 25 | `400..403` | `u_lyric_next_words` | `float` | Words in the next line |
| 25 | `404..407` | `u_track_number` | `float` | The track's place in the queue, from `1.0`; `0.0` unknown, as for the three below |
| 25 | `408..411` | `u_track_count` | `float` | Tracks in the queue |
| 25 | `412..415` | `u_album_track` | `float` | The track's number on its album; the player does not know it yet |
| 26 | `416..419` | `u_year` | `float` | Release year |
| 26 | `420..423` | `u_track_seed` | `float` | `[0.0, 1.0)` from title, artist and album: the same song has the same number in every list, on every launch and platform. Give each song its own layout or hue from it |
| 26 | `424..431` | none | | Zero |

A track change brings everything of the new track in one frame: cover, palette, texts, numbers, `u_track_dur`, the lyrics' `0.0` and `u_event_times.y` at `0.0`. When the cover is not ready 300 ms after the change, the track comes without one (`u_has_cover` `0.0`, the palette as before) and the cover and its palette follow together.

### Lyrics and the track's texts

Read `"lyrics"` in a pass: the `u_lyric_*` numbers, `u_lyrics_tex` and the two functions below are filled only then. Read `"track_text"` for `u_track_text_tex`. The functions work in fragment, compute and vertex shaders; their rectangles `(x, y, w, h)` are in the uv of `stvis_sample_image` (bottom-left origin).

- `vec4 stvis_lyric_line(int line)`: the rectangle of the line's text, `0` the one being sung, `1` the next one; `w` is `0.0` without it.
- `StvisWord stvis_lyric_word(int line, int i)`: `{ vec4 rect; float start, end; }` of word `i` of that line, the times in seconds of `u_track_pos`. A word's progress at any moment is `clamp((u_track_pos - w.start) / (w.end - w.start), 0.0, 1.0)`.
- `vec4 stvis_track_text(int what)`: the rectangle of `0` title, `1` artist, `2` album, `3` genre in `u_track_text_tex`; `w` is `0.0` where the track has none.

```glsl
// the sung word lit, the sung ones bright, the rest dim; uv: where this pixel is in the lyrics picture
float lit = 0.35;
for (int i = 0; i < int(u_lyric_words); i++) {
    StvisWord w = stvis_lyric_word(0, i);
    vec2 p = (uv - w.rect.xy) / w.rect.zw;
    if (all(greaterThan(p, vec2(0.0))) && all(lessThan(p, vec2(1.0))) && u_track_pos >= w.start) lit = 1.0;
}
float ink = stvis_sample_image(u_lyrics_tex, uv).r * lit;
```

- The sung line lies in the top half, the next one in the bottom half, both in one size and style, so a line looks the same when its turn comes: move it up by half the picture. Each is centred in its half, white on nothing.
- The line changes in one frame. To ease it with no target holding the old one: the last word's `end` is when the next line takes over (timing 1 too); fade the line out over its last half second and fade the next one in at the same place (its half moved up by 0.5), so when its turn comes it is there already.
- A long line takes two rows, broken between words and made smaller when it must be; a word's rectangle stays in one row. Past that it ends in an ellipsis and the words cut off have no rectangle.
- Timing 1: every word has its rectangle, and the times of the whole line. A script without spaces is then one word.
- Right to left: the words' order stays the sung one, their rectangles run from the right. Wipe such a word from its right edge: compare the first two words' `rect.x`.
- An empty line in the lyrics (a pause in the singing) has no words and `u_has_lyrics` `0.0`, while the next one is there to prepare.
- Lyrics without times give nothing (timing 0).

## 4. Textures, Samplers, Buffers & Audio

### Canonical Textures (fragment and compute)

Canonical index `k` is the sampler slot `k` and the GLSL combined name `<name>_<name>_smp` (e.g. `u_audio_tex_u_audio_tex_smp`); the view slot is `k` in a fragment shader and `4 + k` in a compute shader (12 apart from this: the table below):

| Slot | GLSL Name | Format | Filter / Wrap | Description |
|---|---|---|---|---|
| `0` | `u_audio_tex` | `R16F` | Linear / Clamp-X, Repeat-Y | `512 × 288` ring texture (120 rows/s of audio time, ~2.1 s history + up to `0.30 s` look-ahead). Left half `x ∈ [0, 0.5)`: 256 log-spaced FFT bins (`20 Hz` to `min(20 kHz, Nyquist)`). Right half `x ∈ [0.5, 1.0)`: 256 mono PCM samples (`[-1, 1]`). |
| `1` | `u_cover_tex` | `RGBA8` | Linear / Clamp | Live album cover art (sRGB; decode via `pow(c, vec3(2.2))` in HDR passes). The player sends `512 × 512`, the art centre-cropped to a square as its cover shows it (`u_cover_aspect` `1.0`): laid into a square `u_cover_rect` it is the player's picture. `.a` cuts it to the shape the player's skin shows, a circle or rounded corners: `0` outside it, the colours stay. Drawing the cover, mix it over your ground by `.a`. |
| `2` | `u_lyrics_tex` | `R8` | Linear / Clamp | Coverage in `.r`: the line being sung in the top half, the next one in the bottom half, `2048 × 512` on every platform. Read `"lyrics"`. |
| `3..6` | `u_asset_0..3` | `RGBA8` | Manifest | Bundled image slots 0..3 (`assets/`). |
| `7..10` | `u_pass_0..3` | Target format | Target `filter` / Clamp | 1st..4th offscreen target listed in pass `reads`. `rgba32f` binds unfilterable with a nearest sampler. |
| `12` | `u_track_text_tex` | `R8` | Linear / Clamp | Coverage in `.r`: title, artist, album and genre from the top, a quarter each, `2048 × 1024`. Read `"track_text"`. |

### Several colours from the cover

The palette holds one hue: `u_palette_accent`, the player's accent (as a rule the cover's), and `u_palette_secondary`, the same one darker; `u_palette_bg` is the skin's ground, never the cover's. For more hues, read `"cover"` and take each from its own part of the cover, in the state pass, one texel a colour:

```glsl
vec3 cover_colour(vec2 at) { // linear; leans to the coloured pixels: a plain average goes grey
    vec4 sum = vec4(0.0);
    for (int i = 0; i < 25; i++) {
        vec3 c = pow(stvis_sample_image(u_cover_tex, at + (vec2(i % 5, i / 5) - 2.0) * 0.075).rgb, vec3(2.2));
        sum += vec4(c, 1.0) * (0.02 + max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b)));
    }
    return sum.rgb / sum.a;
}
// at: vec2(0.25), vec2(0.75), vec2(0.25, 0.75) ..., then ease it as `examples/glow` does
vec3 goal = u_has_cover > 0.5 ? cover_colour(at) : u_palette_accent.rgb;
float top = max(goal.r, max(goal.g, goal.b)); // even brightness: a dark cover still glows, a white one doesn't glare
goal = mix(u_palette_accent.rgb, goal * 0.45 / max(top, 1e-4), smoothstep(0.0, 0.005, top)); // black has no hue: the accent
```

### Binding Slots per Stage

| Stage | Uniform block | Textures (view slots) | Samplers | Storage buffers |
|---|---|---|---|---|
| Vertex | `stvis_vs_frame`, slot 0 | `u_vpass_0..3` (target reads, unfilterable): views 11..14; `u_vtext_data`: view 17 | `u_vpass_smp` (nonfiltering): slot 11 | — |
| Fragment | `stvis_fs_frame`, slot 1 | canonical: views 0..10; `u_track_text_tex`: view 15; `u_text_data`: view 16 | 0..10, 12, 13 | — |
| Compute | `stvis_cs_frame`, slot 0 | canonical: views 4..14; `u_track_text_tex`: view 15; `u_text_data`: view 16 | 0..10, 12, 13 | `stvis_buffer_0..3`: views 0..3 |

The preludes declare them for every backend: `tools/stvis-pack/prelude/stvis_prelude.{vert,frag,comp,common}.glsl` in stellio-visualizer-presets.

### Audio Analysis (one C analysis for every host)

Android, iOS, macOS and the Browser Studio run the same analysis on raw PCM, once per frame:

- 2048-point Hann-windowed FFT at the real sample rate, zero-padded to 4096 (a magnitude every half FFT bin), mapped to 256 log bins over `20 Hz..min(20 kHz, Nyquist)`; a tone reads the same level at 44.1 and 48 kHz.
- Rows advance by audio time at `120 rows/s`, never per display frame, so 60 Hz, 120 Hz and the browser give the same rows.
- Look-ahead: hosts send 150 ms (18 rows; the texture holds up to 36).
- Timing: the row at `t = 0` ends at the sample heard now (`u_track_pos`: hosts take off the output latency and add the present lead, so it is the instant the frame reaches the screen); each row is the FFT of the 2048 samples ending at its time (43 ms at 48 kHz, it never sees the future), so an onset rises through the rows of the 43 ms after it. `u_energy`, the bands and `u_beat_impulse` are at `t = 0`; `lookahead_*` and `stvis_fft(bin, +0.15)` are the newest row (hosts send 150 ms of look-ahead). The spectrum rises with an 8 ms attack and the levels follow with their own (`~16 ms` in all), both fall in ~50 ms; rows sit every 1/120 s, so the frame shows the row at or up to 8 ms before its instant: a kick's `u_bass` is half up the frame after it starts (`~+25 ms` at 60 fps, `~+20 ms` at 144), never before.
- A seek or a track change replaces the future the look-ahead rows were made from: the analysis remakes them from the new audio, so a skipped kick never shows.
- Stereo is mixed to mono; the PCM half of the texture is mono.
- Levels are normalised (AGC): `u_energy`, the four bands and `bands[16]` are each divided by its own peak, which rises at once and falls by 1/e in 8 s, so a loud and a quiet track both reach `~1.0` on their kicks; on the 20 Studio tracks `u_energy` has median `0.25..0.8`, `u_bass` `0.4..0.9`, both `~1.0` at the 95th percentile (the user's Reaction setting then scales them: at its lowest they reach `~0.25`). Silence stays near `0` and hiss at -60 dBFS under `~0.33` however long it lasts, -50 dBFS hiss near half scale and -40 dBFS near `~0.85` (louder steady noise reads as music, but never beats) (the peak never drops below 3× what white noise at -60 dBFS reads), and a band is boosted at most 4× past the loudest band's peak, so a bass-only track keeps its treble low. A steady level reads high: a hit is the change of a band (`SKILL.md`, *Music into motion*). `u_audio_tex` and `stvis_fft` stay raw.
- What the beat fields hold, for reading a preset that has them; a new one follows the spectrum, since they are often offbeat (`SKILL.md`, *Music into motion*). `u_beat_impulse` jumps to `1.0` on each detected beat and decays `e^(-t/0.14 s)`, `~0.5` after 100 ms: test `u_beat_impulse > 0.5` for a beat in the last `~0.1 s`; its strength is in `u_bass` and the bands. A beat is a bass onset (the bass rising over 25 ms, more than a quarter of the treble's rise, so a hi-hat alone does not beat) where the beat grid expects one, or one big enough alone (as big as a typical kick and 8× the mean onset, or a rise 14× the mean out of quiet); none in the first 0.5 s. The grid is the tempo (the period whose multiples the last ~2 s of onsets repeat at most, 65–240 BPM, leaning to 120) and where in the period the kicks fall; off it, chugs, claps and noise do not beat, and steady noise never locks it. It locks about 2 s after a track starts, a seek or a track change (up to ~5 s when guitar chugs or a new tempo blur the period) and lets go after 6 periods with no beat (a breakdown: no beat then but a big bass onset, a new chord's bass note). On four-on-the-floor tracks it fires once per kick. It fires on the onset itself, `~25 ms` (17–33) after the kick at 60 fps, never before; to land on the kick, lead with the look-ahead (`lookahead_bass`, `stvis_fft(…, +0.03)`). `u_beat_ahead` counts down to its next jump: `u_beat_confidence` says how sure it is. Within the look-ahead (150 ms, less near a seek or a stream's buffer end) the countdown is the detected beat itself, `u_beat_confidence = 1.0`; further out it is the grid's guess, a period after the last beat, the kick it names may land a frame off or not come. In the Studio's mic mode (no look-ahead) it is the grid's guess alone.

### Coordinate, UV & Depth Conventions

- **Screen & Texture UVs:** `(0.0, 0.0)` is **bottom-left** and `(1.0, 1.0)` is **top-right** in all authored GLSL shaders (matching Shadertoy / OpenGL).
- **Offscreen FBO Sampling:** Always sample `u_pass_0..3` through `stvis_sample_target(u_pass_0, uv)`; it flips `uv.y` on Metal, WebGPU, DirectX and Vulkan (top-left FBO origin) and leaves GL/GLES bottom-left.
- **Exact texels:** `stvis_fetch(tex, ivec2)` and `stvis_target_size(tex)`; row 0 is the row a fragment at `gl_FragCoord.y = 0.5` wrote, on every backend. What you will read by texel, write by `gl_FragCoord`: from `v_uv` it comes out upright only on OpenGL ES (most Android phones). A picture's `uv` is the other way round: from `v_uv`, never `gl_FragCoord` (upside down on iPhones).
- **Image Textures (`u_cover_tex`, `u_lyrics_tex`, `u_track_text_tex`, `u_asset_0..3`):** Uploaded row-0 = top, sampled via `stvis_sample_image(tex, uv)` so `uv = (0, 0)` is bottom-left on all backends.
- **Clip-Space Depth:** Authored GLSL vertex shaders output OpenGL clip-space `z ∈ [-w, +w]`. `sokol-shdc` converts to `[0, 1]` for Metal, WebGPU, DirectX and Vulkan.
