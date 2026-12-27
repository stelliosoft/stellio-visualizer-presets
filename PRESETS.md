# Presets

Every preset in `presets/`, by pack: what it shows and what its source is good to learn from. Open a folder to read
its `manifest.json` and shaders; copy one to start your own.

## Classic

- `classic/spectrum_bars` **Spectrum Analyzer**: LED bars lit cell by cell, peak caps that fall under gravity. Learn: the spectrum alone in two fullscreen passes, the simplest start.
- `classic/spectrum_ring` **Spectrum Ring**: a mirrored circular spectrum in the cover's accent colour. Learn: polar layout, `history`, easing colours into the next cover's on a track change.
- `classic/oscilloscope` **Oscilloscope**: a green phosphor beam that holds still on a steady tone, older traces fading. Learn: the waveform (PCM), feedback targets for afterglow, a separable blur.
- `classic/blurred_cover` **Blurred Cover**: the cover, blurred, stirred and bent by six bands of the spectrum. Learn: drawing small and upscaling smoothly, a blur chain, `lookahead` to land on the beat.
- `classic/burning_lyrics` **Burning Lyrics**: black paper over the cover; each sung word glows, catches fire and burns to embers. Learn: word-timed lyrics and `track_text`, compute passes, a fluid simulation, per-song looks from `u_track_seed`, images.
- `classic/snow_lyrics` **Snow Lyrics**: calm snow in a dark blue night; it settles on the words as they are sung and drops off them when the line is over, while pause shows the cover under a light snow cap that turns to falling snow on play. Learn: word-timed lyrics, 3D snow caps on any letters (slope, sky occlusion, SDF), pause/play cover-to-snow transition in a feedback target, flakes in a compute pass behind and before the text.
- `classic/ocean_lyrics` **Ocean Lyrics**: a dusk sea that rolls in on the bass, the cover under water when paused, the lyric line in the sky. Learn: an FFT ocean on the GPU, a depth-tested mesh, optional passes, play and pause states.
- `classic/sand_cover_shatter` **Sand Cover Shatter**: the cover made of 262,144 grains that shatter on play and pour back. Learn: compute particles placed from the cover (`u_cover_rect`), each grain moved by its own band.
- `classic/afterring` **Afterring**: a hundred neon rings running into the distance, rising in peaks with the spectrum, the bass swelling the sides. Learn: an instanced line mesh read from a feedback history target, a cheap glow (a quarter size downsample, then two small blurs).

## Particles

- `particles/luminous_particles` **Luminous 3D Particles**: rotating shells and a spiral galaxy of 4,096 glowing grains. Learn: GPU instances in 3D, trails, palettes with the cover's accent as one choice.
- `particles/pulse_nebula` **Pulse Nebula**: 65,536 compute particles in a ring shaped by the spectrum, shell, arms and sparks. Learn: a compute pass feeding an instanced draw (`instance_buffer`), optional passes.
- `particles/soft_snow` **Snowfall**: snow falling over the player, near flakes and far ones. Learn: a transparent preset above the player, instanced quads with their own vertex shader.

## ExoBlur

- `exoBlur/exoblur_spectrum` **ExoBlur Spectrum**: the ExoBlur skin's playback spectrum bars, see-through. Learn: a transparent strip sized to its own box.
- `exoBlur/exoblur_wave` **ExoBlur Wave**: a soft hill line of 48 log bands along the bottom, see-through. Learn: a Catmull-Rom curve through the bands, a swell from the energy.
