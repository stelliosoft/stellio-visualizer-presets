---
name: stvis-preset
description: "Make a music visualizer preset (`.stvis`) for the Stellio player: shaders that move with the spectrum, behind the player's screen or above it, checked by looking at rendered frames. Use when creating, changing, debugging or judging a `.stvis` preset."
---

# Stellio visualizer presets

A preset is a folder: `manifest.json`, GLSL 450 shaders, optional images. Packed, it is one `.stvis` that looks the same on Android, iOS, macOS and in the [Browser Studio](https://stellio.ru/visualizer/studio/). Got this file alone? The rest of the skill (`references/`, `examples/`): https://github.com/stelliosoft/stellio-visualizer-presets/releases/latest/download/stvis-preset.zip

## Start

```sh
npm install "https://github.com/stelliosoft/stellio-visualizer-presets/releases/latest/download/stvis-pack.tgz"   # in the folder you work in; Node 20+, no compiler
cp -r <skill>/examples/glow my_preset   # then change id, name, author in manifest.json
npx stvis-pack preview my_preset --fast # packs and looks: a draft, about 2 s
```

- `examples/glow`: a full background: state kept between frames, each part of the spectrum its own light. Three short passes, start here.
- `examples/states`: the cover in 9,216 pieces, whole when paused, flying while playing, a burst on a new track: every state eased into the next.
- `examples/colors`: two colours the person picks in the app, in one pass.
- `examples/vine`: only when you need C: a vine that grows a step a frame and a leaf a hit (`update.c`, a mesh, instances).
- `examples/sparks`: light things above the player: a transparent screen, instanced particles.
- Bigger ones to learn from: our presets in the [repo](https://github.com/stelliosoft/stellio-visualizer-presets), each named in [PRESETS.md](https://github.com/stelliosoft/stellio-visualizer-presets/blob/main/PRESETS.md) with what its source teaches (compute particles, lyrics, the cover in pieces, the waveform...). Pick the one closest to the ask and read its folder.

## The loop

Edit, run `npx stvis-pack preview my_preset --fast`, **open the sheet it names and look**, read its lines, decide one change. The draft (30 fps, small) is the loop's; once it looks right, the full `preview` (beats, what each part of the spectrum moves, cost) and its CAPITALS fixed, before *Before you finish*. Never hand over a preset you have not seen. The person can watch meanwhile: `npx stvis-pack live my_preset` prints an address, and the page there redraws on each save.

- The sheet: moments of the track (calm, groove, build, drop, settle, paused, a new track), the pause and resume (the last playing frame, +0.2 s to +2 s into the pause, the first frame back, 0.5 s on), the same moments before your edit, one beat frame by frame, who moves what (bass red, mids green, highs blue: white is all three in one place; for a picture that moves by itself, like falling particles, their paths over 1 s instead), what moved between the beat's frames, and the spectrum over the picture's change. A beat in the spectrum with no bump under it is a beat nobody sees (here a beat is a drum hit of the test song, which the spectrum carries too).
- The lines say how much the picture changes with no sound, on each beat, how the pause goes (a jump into it, frozen at once, when it comes to rest, what still moves) and the resume, and what the bass, the mids and the highs each do, whether they do it in places of their own, and how much the loud part differs from the calm start. CAPITALS name a fault. As a feel: a beat that changes the picture by under 1 is barely seen, 2 to 4 is gentle, over 8 is strong; a small subject reads lower.
- The song as a whole: `--song --audio fireworks`: 8 moments of all of it, 15 s to make; `--song --at 60,170` for some. Look at it when anything grows, builds or counts on where the song is.
- A closer look: `--from 3 --to 3.6 --frames 8`, `--at 1.5,7 --width 1080 --height 1920` (up to 4 moments: each is also written whole, to see a detail); `--from 10 --to 24 --frames 15`: a pause, play at 12.5, another track at 13.5 s, the first one again at 23.5; `--pause 8` holds the pause 8 s (2.5 by default), for a paused look that takes seconds to settle, and moves the rest later by as much; `--play 5` plays 5 s before the new track, to see a whole resume. Something that must hold still (an object at rest while the camera rests): measure it, not by eye: a copy of the preset drawing it flat red, its edges fitted across `--at` frames, under 1 px of drift. `--clip` writes a video with sound for the person (not with `--song`).
- A video to match (the person's recording of a look): `--reference clip.mp4`: the preset over the video's sound, each still above the video's frame of the same second.
- An error names your file and line. The codes: `references/errors.md`. A long step says every 5 s that it is still at it; a stalled one ends the run with `E_TIMEOUT` naming it, a failed download with `E_NETWORK` and what to do.

## No shell (a chat)

You can write files, not build or look: tell the person so, keep the idea simple, no C. Give every file whole, each under its path. Then they do one of two things, and paste any error back to you:

- In the [Studio](https://stellio.ru/visualizer/studio/): **New**, then each file's text over the file of that name (**+** adds one). It draws at once.
- With [Node](https://nodejs.org) 20+: save the files in a folder `my_preset`, and beside it run `npx -y "https://github.com/stelliosoft/stellio-visualizer-presets/releases/latest/download/stvis-pack.tgz" live my_preset`. `build` in place of `live` writes the `.stvis`.

## Decide before you draw

1. **Where it sits.** Behind the player: titles and buttons lie over it, so keep it calm and mostly darker or softer than text (the `text over it` line gives the contrast). Above the player (`"transparent": true`): a few light things over an empty screen, see *Above the player*. Say it in the manifest's `blend` (`references/manifest.md`): `"above": true` for the second, `"album_art": "elements"` for a picture made of the cover, which would show the cover twice.
2. **One idea**, said in a sentence with a place, a material and a light ("embers rising from a fire below the screen"). Everything that doesn't serve it goes.
3. **What each part of the spectrum moves.** Give bass, mids and highs different things or places, matched in weight (one the person left out moves nothing): low sounds move large, slow, low things; high sounds small, quick, bright ones. If everything follows the bass, it looks like one picture being nudged.

4. **Shaders or C.** Shaders do nearly everything, particles and memory between frames too, so say nothing of C. Only when the idea needs a long step by step logic (a creature that walks, dominoes that fall in turn) or a shape built anew every frame (ribbons that branch, a growing tree), tell the person in one sentence that C code fits better here and why, then read `references/wasm.md` and start from `examples/vine`.

## States

Playing, paused, a new track, a cover or none, lyrics or none: a preset that looks different in each is worth more than one that only shakes. Keep one weight per state in the state target and move it towards its goal, `w += (goal - w) * (1.0 - exp(-u_dt / 0.4))`, with the goal from `u_is_playing`, `u_has_cover`, `u_has_lyrics`; then mix places, sizes and colours by the weights and nothing ever jumps. The states combine: words that burn while they are sung, the cover alone when paused, the accent colour on the next track. `u_track_seed` gives each song its own look, the same every time it plays. `u_event_times` counts the seconds since the last play or pause, track change, seek: start a burst or a wave from it. Particles can take their places from the screen, from the player's cover (`u_cover_rect`) or from any picture: give each a cell of it and hide those over empty cells.

## Settings: a colour the person picks, sliders, switches

"Let me choose the colour" is a `params` entry of type `color`, never a slider for the hue: the app draws a row with a circle of the colour, a tap opens its colour picker (Stellio newer than 7.11.2; 7.10.0 to 7.11.2 show a hex field and ready colours). **Before the first one read `references/manifest.md`, *Let people pick a colour*:** the entry, the shader lines to copy, a second colour. What goes wrong without it: a colour takes three `stvis_param` slots and moves every setting after it, and its floats are sRGB, not linear. Sliders, switches and choices: the same file, *`params` entries*.

## Lyrics

Read `"lyrics"` in the pass. `u_lyric_timing` says what the song has: 2 each word's times, 1 only the lines', 0 none; a preset about words must look right in all three. `stvis_lyric_word(0, i)` gives each word's box and when it is sung, `u_lyric_word` the one now, so a word can light, burn or scatter in its turn; the next line is there too, to arrive early. `"track_text"` draws the title, artist, album and genre the same way. All of it, with an example: `references/inputs.md`, *Lyrics and the track's texts*; whole presets: the lyrics ones in [PRESETS.md](https://github.com/stelliosoft/stellio-visualizer-presets/blob/main/PRESETS.md).

## Music into motion

**Follow the live spectrum: lows, mids and highs each move their own thing the moment they sound.** That is what reads as in time. A picture that pulses to a detected beat looks offbeat: finding the beat reliably takes a neural network, and Stellio has none, so `u_beat_impulse`, `u_beat_phase`, `u_bpm`, `u_beat_ahead` and the `"beat"` source of `modulators` are guesses that miss kicks and fire between them. Leave them out. Asked to pulse to the beat, use the hit below and say why in a sentence.

- **A hit** (a drum, a new note), per band: how far `stvis_fft` rose above that band's own average of the last tenths of a second, over its biggest rise lately. It is there in the frame it is heard. Let it set a place, a size or a light at once; as a force it moves things late. Many narrow bands, each with its own elements, look alive where one value for the whole picture looks like a pump. A whole preset built so: the one in [PRESETS.md](https://github.com/stelliosoft/stellio-visualizer-presets/blob/main/PRESETS.md) whose grains each move by their own band, its `drive` shader.
- `stvis_fft(x, t)`: the raw spectrum, `x` 0..1 over 20 Hz to 20 kHz in octaves (0.1 is one octave: 0.1 to 0.3 the kick and bass, 0.3 to 0.55 voices, over 0.75 hats). `t`: seconds from now, up to `+0.15` ahead: read `t = 0.03..0.08` to make up for your own smoothing.
- `u_bass`, `u_low_mid`, `u_high_mid`, `u_treble`, `u_energy`: the same made even for loud and quiet songs, about 1 on the loudest hits. A steady sound reads high all the time: a hit is the *rise* above its own average (`examples/glow`, `state`).
- The song's own arc: evened levels make a whisper and a chorus look alike. Keep a second, slow value for how big the song is now (the raw `stvis_fft` over 1 s against a peak that falls over 30 s) and let it set how much there is: more particles, wider paths, brighter light, a faster flow. Take it from the same part of the spectrum as the thing it opens (`examples/glow`, texels 8 to 11): one value of the whole spectrum moves everything with every sound, and the preview says THE SAME places. For a "very soft" preset this matters more than the beats.
- Keep state in a small `rgba32f` `feedback` target (texels read with `stvis_fetch`). Up in 30 to 60 ms, down in 250 to 600 ms: a hit lands on time and fades like something with weight. Use `1.0 - exp(-u_dt / seconds)`, never a constant per frame: screens run at 60 to 144 fps. In `rgba16f` an ease stalls short of its goal (a step under half the format's step, about 0.0002 near 1, is lost): a value that must reach 0 or 1 exactly (a stop, a weight that hides what is behind) snaps, `smoothstep(0.0, 0.95, x)`.
- Music changes a *speed*: add it up in the state (`phase += u_dt * speed`). `sin(u_time * speed)` jumps whenever the speed changes.
- Over 10 s something must also travel, slowly and by itself; paused (`u_is_playing` 0) it comes to rest without a jump.

## Beauty

- **Light:** add it in linear colour, roll it off (`1.0 - exp(-c)`), then `pow(c, vec3(1.0 / 2.2))` once, at the end. A bright core with a wide faint halo reads as light; a flat bright disc reads as a sticker.
- **Colour:** two related hues and one accent. The palette holds one hue: `u_palette_accent`, the player's accent (as a rule the cover's), and `u_palette_secondary`, the same one darker; `u_palette_bg` is the skin's ground, never the cover's. More hues come from the cover itself: `references/inputs.md`, *Several colours from the cover*. Fully saturated colours all over look cheap; most of the picture is quiet so that the accent speaks.
- **Depth:** near things larger, softer, faster; far ones small, dim, slow. Three sizes at least, never one, the large ones few and apart: crowded blurs read as smoke. A particle leaves the screen by its own size before it comes back on the other side, or it pops. Haze or a darker edge puts air between them.
- **Composition:** one place to look, off the centre; uneven spacing; empty room. Break every repeat: give each element its own size, speed and phase from a hash, with a different seed for each property.
- **Surface:** half a step of noise where the picture is made removes banding in dark gradients. No hard lines by accident: `smoothstep` over `fwidth`.

## Above the player

`"transparent": true` in the manifest. The last pass to `"screen"` writes premultiplied alpha: the `"alpha"` blend over a screen cleared to 0 does it, or write `vec4(rgb * a, a)` yourself. Above the player `u_overlay` is 1 and the screen starts empty; elsewhere it is 0 and you draw your own ground (`examples/sparks`, `ground`). Text stays readable under it: little of the screen covered, nothing large and opaque, and it must show on a white screen too (`--over light`), where light things vanish: draw them there in a deeper tint of their own, darkest in the middle; a grey rim or shadow turns flakes into water drops. `u_palette_bg.a` is 0 on a light screen, `u_cover_rect` is where the player's cover is.

## Rules that bite

- Omit `#version` and uniform blocks: they are prepended. `v_uv` is `(0, 0)` at the bottom left; a fullscreen pass needs only a `.frag.glsl`.
- `reads` numbers targets in order: `["audio", "a", "b"]` gives `u_pass_0` = `a`, `u_pass_1` = `b`; a vertex shader has them as `u_vpass_0..3`. `"a:prev"` is last frame's `a` and needs `"feedback": true`. Sample with `stvis_sample_target(u_pass_0, uv)`, pictures with `stvis_sample_image(u_cover_tex, uv)`.
- `"clear"` is true by default: a pass that draws over an earlier one needs `"clear": false`.
- The first frame: state is garbage or zero, start it when `u_frame < 1.0`. Guard divisions, `pow` and `sqrt` of negatives: one NaN stays in a feedback target permanently and shows as black blobs.
- Plan by the limits: 16 passes, 4 targets read in a pass (pack small things side by side into one target or its alpha), 4 pictures of yours.
- Sizes in fractions of the screen, never in pixels, and for round things the aspect `u_resolution.x / u_resolution.y`.
- Cost: a phone has 16 ms for a frame, 8 at 60 fps, less above the player, which draws too; past it the app shows the preset smaller and blurrier. The preview's `cost` line says about how much yours takes and which passes take it: look at it after every edit that adds one. It is a desktop GPU's guess: trust it for halves, not for a few ms; cut whole passes, reads and pixels, not work behind an `if`. The time goes into full-size pixels and texture reads, so:
  - Draw whatever is soft (glow, haze, snow, a blurred picture) into a target of `"scale": 0.5` down to `0.125`, and let the last pass only enlarge it: one texture read, nothing else. On a phone falling snow went from 12 ms to 5, a blurred cover from 36 to 4, with the same look; add the grain there too (`examples/glow`).
  - A phone pays for the long shader that covers the screen, far more than the `cost` line shows. Split it: a shader of two reads where nothing happens, the long one only on an `instanced_quad` over the words and the cover, with whatever is the same for every pixel worked out in its vertex shader (`flat out`). Small targets keep colours ready for the screen (tone-mapped, `rgba8`), so the last pass needs no `pow` or `exp`.
  - Blur a picture after shrinking it: the cover at 48 x 48, two passes of 21 reads. Full size: at most about 30 texture reads a pixel.
  - Particles in thousands go through a compute pass and an `instance_buffer`, never a loop over them in each pixel; a sprite's quad ends where the sprite does.
  - A target clears to opaque black: for see-through things drawn small, a first pass writes `vec4(0.0)` into it and theirs has `"clear": false`.

## References (read the one you need)

| file | what |
|---|---|
| `references/manifest.md` | every manifest field, limits, targets, params (sliders, switches, choices, colors), passes |
| `references/inputs.md` | every uniform, texture, audio timing, coordinates |
| `references/drawing.md` | instanced quads, meshes, compute particles, all shader helpers |
| `references/wasm.md` | C code, only for the ideas named under *Shaders or C* |
| `references/packer.md` | every `stvis-pack` command, what an error line says, `src/`, the Studio's meters |
| `references/errors.md` | quality tiers, every error code |

## Before you finish

Preview and look once with each that applies:

- `--cover light`, `dark`, `none`; above the player also `--over light`
- `--lyrics words`, `lines`, `none`, and `--track number=3,count=12,title="A long title of a song"`, if it draws text
- `--width 960 --height 540`, and `--tier 2` (a weak phone)
- a real song: `--audio fireworks --start 45` (a file, or a free Studio track by its title; needs ffmpeg)

## Hand over

`npx stvis-pack build my_preset -o my_preset.stvis`: the file, what it does in two sentences, its sliders. The person opens it in the Studio (drop it on the page, then press Play: until then the picture is still and dim) or in Stellio on the phone (presets, **Import**, **File**). Ask them for one thing to change.

**Then offer what could come next**: two or three from this list that fit this preset and are not in it yet, each a sentence about this picture ("the ring could sit around the album cover"), as a question. Build none of them unasked; the person may want it as it is. An idea that changes the whole layout (the first two) is worth asking before you draw, when the request leaves it open.

- **In the cover's place** (a ring, bars, any spectrum: usually the best one): on Full screen the picture sits where the album cover was, centred on it and its size, `u_cover_rect`.
- **Made of the cover:** its picture shattered, bent or blurred, or its colours.
- **Play and pause:** it falls apart, gathers or comes to rest on pause and wakes on play; a burst on a new track or a seek.
- **Lyrics or the track's title** in the picture, lit as they are sung.
- **Settings:** a colour to pick, a slider or a switch for what they are most likely to want different.
- **A look of its own for each song** (`u_track_seed`); a light theme; a screen on its side.

The person asks for a link: `npx stvis-pack share my_preset`, then give them the URL it prints (a public stellio.ru page that imports into Stellio, deleted after 14 days). Only on their ask.
