# Luminous 3D Particles

Three rotating shells and a spiral galaxy of 4,096 glowing grains, in shades of the cover's accent colour (Palette
Cover; Cosmic, Aurora and Solar are its own colours, and Cosmic is what Cover shows without a cover). It listens to
the spectrum only, never the beat.

## Spectrum

| what | how |
|---|---|
| each grain | pushed out by its own of the 16 bands |
| shells | the smoothed bass level (50 ms up, 0.3 s down) runs outwards through them from a 1 s history |
| glow, trails | energy and the same bass level |

## Colour

`presets/shared/accent.glsl`: the accent eases over 0.35 s at a track change, the shade follows the shell, the limb
and a slow drift.

## Passes

`drive` keeps the state (clock, spin, smoothed bands, eased accent, the 1 s bass history) in a 64x3 feedback target;
`particles.vert` works out each of the 4,096 grains from it, with no buffer and no WASM.
