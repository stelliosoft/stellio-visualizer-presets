# ExoBlur Spectrum

The ExoBlur skin's playback spectrum as a preset: the bars the playback screen drew under its column (`PlaybackSpectrum`
over `SpectrumBars`, levels from `SpectrumAnalyzer` with `SpectrumConfig`'s defaults), black at 30 % (`0x4D000000`).
Its surface is the spectrum's own box: full pane width, the look's spectrum height, no padding.

## Look

| what | how |
|---|---|
| bars | `round(1.9047619 dp)` wide (`round(3.047619 dp)` on a pane 720 dp or wider), `round(1.1428572 dp)` padding each side, as many as fit, the run centred; bottom up to level x surface height; under half a pixel, none |
| ink | black at 77/255, edge pixels by covered area |
| `u_overlay` 1 | the bars alone, premultiplied over clear: the host's screen shows through |
| `u_overlay` 0 | a pastel ground from the cover's palette, drifting slowly, the bars over it |

## Levels

`SpectrumAnalyzer` read BASS's 2048-point FFT; this reads the same bins back from the audio texture:

| step | how |
|---|---|
| bands | `fillEdges`: half the bands linear from 20 Hz, one FFT bin (21.5 Hz at 44.1 kHz) at least, the rest log to 20 kHz |
| window | 6 rows ahead (`stvis_fft(b, 0.05)`): BASS's window starts at what is heard, the texture's rows end there |
| bin power | each log bin's raw row value (its one-row smoothing undone), decoded `(v^2 / 6)^2`, read at the FFT bin's frequency |
| dB | 10 log10 of the band's mean bin power, +3 dB/oct tilt from the middle edge, minus a fitted bias (below) |
| level | sensitivity 0.5: top -24 dB over 42.5 dB; the bass bands (to 90 Hz) -18.75 dB over 37 dB; eased 0.047 s both ways |

The bias, `-1.408 - 0.512 min(o, 0) - 1.098 max(o, 0)` dB with `o = log2(band centre / 1 kHz)`, was fitted on five
tracks, pink noise and a chord against a port of `SpectrumAnalyzer` on BASS-style FFT frames (VLA-1155): bar heights
within 4.0 px mean, 13.4 px p95 on a 236 px box; the old view's own 4 ms timing jitter moves its bars 3.4 px mean.

The frame block has no sample rate: band edges take 44.1 kHz.

## Passes

| pass | what |
|---|---|
| `levels` | a 512x1 `rgba16f` feedback target (`levels:prev`): r, band i's level |
| `bars` | the bars, over the ground or clear |
