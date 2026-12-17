# Spectrum Analyzer

The classic LED bar analyser: 32 log-frequency bars on a portrait screen (64 on landscape) lit cell by cell from green
through yellow to red, each with a peak cap that holds 0.3 s and falls under gravity, over a dim grey grid and a short
reflection. It listens to the spectrum only, never the beat.

## Spectrum

| what | how |
|---|---|
| bar height | the band's level in dB (34 dB range, soft ceiling near 90 %), 50 ms look-ahead, instant rise, smooth fall |
| auto-gain | each bar's slow dB level partly evened toward the mean, so the mids do not sit in a trough |
| peak caps | one grid cell, held 0.3 s, then a gravity fall |

## Passes

| pass | what |
|---|---|
| `levels` | a 65x1 `rgba16f` feedback target (`levels:prev`): per bar its height, cap, cap age and slow dB, plus the auto-gain |
| `bars` | the panel: grid, lit cells, caps and reflection |
