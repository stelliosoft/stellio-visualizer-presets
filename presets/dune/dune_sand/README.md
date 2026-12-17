# Dune Sand

Wind-blown sand over a real dune photo. Music drives the wind: bass is the gust strength, each kick makes resting grains hop and
throws a burst of sand off the crest. 393,216 grains simulated by a GPU compute pass and drawn with GPU instancing; the quality tier (`u_quality`) thins them on slower phones.

## What you see

- Plume: sand tongues torn off the crest into the shaded lee, heavy grains fall back, fine dust lingers as a warm haze.
- Saltation: grains hopping up the sunlit face, bouncing and settling.
- Drift: low streamers sweeping the near and mid field along gusty, curl-noise lanes.
- Near-lens: a few defocused grains passing the camera.
- Every grain is a motion-blurred capsule (1/45 s shutter), lit by the low sun with forward scatter, shadowed in the
  lee, with quartz glints that follow the treble.

## Controls

| param | effect |
|---|---|
| Wind | base wind speed |
| Sand density | how many grains are airborne |
| Sun glow | strength of the dust haze |
| Grain size | drawn grain size |
| Camera drift | slow parallax sway of the camera |

## Passes

`drive` (1x1 feedback: auto-gained bass gust, onset kick, treble) -> `simulate` (compute, 393,216 threads) ->
`dust` (quarter-res haze splats from the first 131,072 grains) -> `composite` (photo, light, haze) -> `grains`
(instanced capsules, premultiplied, onto the screen). VRAM ~44 MB in the Studio.

## Photo

"Sea of dunes" by Chiara Ferroni, CC0 1.0 (public domain dedication), published on Unsplash and mirrored on
Wikimedia Commons.

- Source: https://commons.wikimedia.org/wiki/File:Sea_of_dunes_(Unsplash).jpg
- Original: https://unsplash.com/photos/fUbtdL_adv0 (author https://unsplash.com/@chiara)
- Licence: https://creativecommons.org/publicdomain/zero/1.0/
- Changes: downscaled from 3264x2448 to 2048x1536 (`assets/dune.jpg`).
