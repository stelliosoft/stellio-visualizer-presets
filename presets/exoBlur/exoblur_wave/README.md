# ExoBlur Wave

A soft hill line along the bottom in ExoBlur's ink: 48 log bands from 30 Hz to 16 kHz joined by a Catmull-Rom curve,
filled from the bottom, a slow swell rolling under it that grows with the energy. A companion of ExoBlur Spectrum.

| what | how |
|---|---|
| bands | each the loudest of 4 log-bin reads, dB with +3 dB/oct, 42 dB shown from -57 dB; up in 0.05 s, down in 0.22 s |
| curve | Catmull-Rom through the levels, 6 % floor, 94 % range, as tall as ExoBlur Spectrum on the same audio, swell 3.5..8.5 % of the height, 1.5 waves across |
| ink | black at 77/255 by covered area: premultiplied over clear at `u_overlay` 1, over the pastel ground at 0 |
| reduce motion | the swell rolls at 30 % |

## Passes

| pass | what |
|---|---|
| `levels` | a 48x1 `rgba16f` feedback target (`levels:prev`): r, band i's level |
| `wave` | the fill, over the ground or clear |
