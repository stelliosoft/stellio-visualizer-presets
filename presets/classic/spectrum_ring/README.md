# Spectrum Ring

A mirrored circular spectrum around an empty centre: bars radiate from a circle, the lows at the bottom and
the highs at the top on both sides, each with a solid peak cap in its own colour. It listens to the spectrum only,
never the beat.

The whole ring wears the cover's accent colour (`../../shared/accent.glsl`), one end a darker shade of it and the other a
lighter one, easing into the next cover's over a track change; without a cover it keeps its own cyan, violet and pink.

## Spectrum

| what | how |
|---|---|
| bar length | 40 Hz up, 35 dB range with a 1.25 power curve, a +3.6 dB/octave tilt (+2 more above 2 kHz) so the highs read |
| auto-gain | half global, half per bar |
| peak caps | at most 0.14 above the bar, hidden below 0.07 |

## Passes

| pass | what |
|---|---|
| `analyze` | a 68x1 `rgba16f` feedback target (`spec:prev`): the bar levels, caps and gain from the spectrum, the eased accent and its two shades |
| `ring` | the ring of bars and their glow; at `u_quality` 2 and up each pixel draws its own bar only |
