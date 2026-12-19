# Pulse Nebula

65,536 compute particles in strands: a ring shaped by the circular spectrum, a torn shell around it, spiral arms and
sparks, in shades of the cover's accent colour (Palette Cover; Neon, Ember and Ice are its own colours, and Neon is
what Cover shows without a cover). It listens to the spectrum only, never the beat.

## Spectrum

| what | how |
|---|---|
| ring | its outline is the spectrum around the circle, each strand hearing it as it was when its head passed |
| shell, arms | the smoothed bass level runs outwards from the ring; each strand is pushed by its own band |
| sparks | thrown by the spectrum's level at their place on the ring |

## Passes

| pass | what |
|---|---|
| `drive` | a 66x1 `rgba32f` feedback target: the smoothed levels, the cover's accent eased over 0.35 s and its 64 shades (`accent.glsl`, a link to `presets/shared`) |
| `simulate` | the particles; a lower quality tier runs fewer, each drawn brighter and at least 1.5 px wide, so the picture keeps its light |
| `trail_decay`, `particles`, `blur_h`, `blur_v`, `composite` | trails, the drawn strands, bloom and the final grade |
