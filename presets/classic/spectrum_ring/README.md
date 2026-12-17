# Spectrum Ring

A mirrored circular spectrum around the track's cover: bars radiate from the cover's edge, the lows at the bottom and
the highs at the top on both sides, coloured from cyan through violet to pink, each with a solid peak cap in its own
colour. It listens to the spectrum only, never the beat.

## Spectrum

| what | how |
|---|---|
| bar length | 40 Hz up, 35 dB range with a 1.25 power curve, a +3.6 dB/octave tilt (+2 more above 2 kHz) so the highs read |
| auto-gain | half global, half per bar |
| peak caps | at most 0.14 above the bar, hidden below 0.07 |

## Passes

| pass | what |
|---|---|
| `analyze` | a 65x1 `rgba16f` feedback target (`spec:prev`): the bar levels, caps and gain from the spectrum |
| `ring` | the cover, the ring of bars and their glow; at `u_quality` 2 and up each pixel draws its own bar only |
