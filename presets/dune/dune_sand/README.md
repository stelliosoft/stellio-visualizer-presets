# Dune Sand

Wind-blown sand over a real dune photo, driven by parts of the spectrum (no beat grid): the bass level is the gust, a
sudden bass rise (positive bass flux over its running mean) makes resting grains hop and the dune's ripples flash, the
mids push the ripples along the slope, the highs make grains glint and lift dust off the crest. 393,216 grains
simulated by a GPU compute pass and drawn with GPU instancing; the quality tier (`u_quality`) thins them on slower phones.

## What you see

- Ripples: the dune's own surface ripples, running along its contours and foreshortened with perspective, lit by the
  photo's low sun; only on the sunlit sand, never on the sky or the shaded lee. Baked offline from the photo
  (`../shared/bake/`).
- Plume: sand tongues torn off the crest into the shaded lee; fine dust lingers as a warm haze.
- Saltation: grains hopping up the sunlit face in the ripples' bands, bouncing and settling.
- Drift: low streamers sweeping along the contours.
- Every grain is a motion-blurred capsule lit by the sand under it and the low sun, with quartz glints on the highs.

## Controls

| param | effect |
|---|---|
| Wind | base wind speed |
| Sand density | how many grains are airborne |
| Sun glow | strength of the dust haze |
| Grain size | drawn grain size |
| Camera drift | slow parallax sway of the camera |

## Files

- `shaders/scene.glsl`, `shaders/scene_fx.glsl`: this photo's camera, crest, light and grade.
- Every other shader is a symlink into `../shared/` (one copy with Dune Sand Night; `stvis-pack` packs the contents).
- `assets/terrain_a.png`, `assets/terrain_b.png`: the ripple phase, sand mask, sun-facing and streamer coordinates,
  from `python3 ../shared/bake/bake.py ../shared/bake/dune_sand.json assets` (prints the constants in `scene.glsl`).

## Passes

`drive` (3x1 feedback: bass gust, bass-rise kick, mid creep, highs) -> `simulate` (compute, 393,216 threads) ->
`dust` (quarter-res haze splats) -> `composite` (photo, ripples, light, haze) -> `grains` (instanced capsules).

## Photo

"Sea of dunes" by Chiara Ferroni, CC0 1.0 (public domain dedication), published on Unsplash and mirrored on
Wikimedia Commons.

- Source: https://commons.wikimedia.org/wiki/File:Sea_of_dunes_(Unsplash).jpg
- Original: https://unsplash.com/photos/fUbtdL_adv0 (author https://unsplash.com/@chiara)
- Licence: https://creativecommons.org/publicdomain/zero/1.0/
- Changes: downscaled from 3264x2448 to 2048x1536 (`assets/dune.jpg`).
