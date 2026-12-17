# Oscilloscope

A green phosphor (P31) oscilloscope: the waveform drawn as an anti-aliased beam over a graticule, its sweep locked to
the last frame's shape so the trace stands still on a steady tone, older traces fading in the phosphor. It reads the
waveform and the spectrum only, never the beat.

## Signal

| what | how |
|---|---|
| trace | 25 ms of waveform stitched from the audio rows, clipped peaks redrawn, 50 ms averaging, treble smoothed |
| trigger | the sweep start picked by correlating the new trace with the last one (`score`, `info`) |
| gain | from RMS plus peak with a soft knee, instant attack |
| persistence | the phosphor's decay follows how well the sweep locked |

## Passes

| pass | what |
|---|---|
| `score`, `info` | trigger candidates scored against the last trace; gain and lock state in a 48x1 feedback target |
| `trace`, `span` | the 1024x1 trace and its per-column vertical span |
| `phos` | the half-resolution phosphor, a feedback target |
| `glow_h`, `glow_v` | a separable quarter-resolution glow |
| `composite` | graticule, beam, phosphor and glow on screen |

## Params

| param | what |
|---|---|
| Persistence | how long the phosphor keeps old traces |
| Glow | the beam's glow |
| Graticule | the grid on or off |
