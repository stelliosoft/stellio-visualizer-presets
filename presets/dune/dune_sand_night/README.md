# Dune Sand Night

Dune Sand's logic at night: wind-blown sand over a real moonlit dune photo (a 30 s exposure: moonlight on the sand,
stars in a deep blue sky), driven by parts of the spectrum (no beat grid). The bass level is the gust and lifts the
sky's glow, a sudden bass rise makes resting grains hop and the dune's own ripples catch the light, the highs make
stars twinkle, grains glint and dust lift off the skyline.

## What you see

- Ripples: the photo's own ripples (their local phase, baked offline), so the reaction sits exactly on the real
  ripple crests, foreshortened with the slope; never on the sky.
- The photo nearly as shot: a light, slightly cooler grade.
- Grains and drift streamers in the moonlight; dust off the skyline on the highs.
- Stars twinkling on the highs, the sky's glow over the dunes swelling with the bass.

## Controls

| param | effect |
|---|---|
| Wind | base wind speed |
| Sand density | how many grains are airborne |
| Sky glow | strength of the sky glow reaction |
| Grain size | drawn grain size |
| Camera drift | slow parallax sway of the camera |

## Files

- `shaders/scene.glsl`, `shaders/scene_fx.glsl`: this photo's camera, skyline, light, stars and grade.
- `shaders/composite.frag.glsl`: Dune Sand's composite plus one step, the sand under a phone's tall crop read from the
  full-resolution `assets/night_dunes_detail.jpg` (asset 3) instead of `assets/night_dunes.jpg`.
- Every other shader is a symlink into `../shared/` (one copy with Dune Sand; `stvis-pack` packs the contents).
- `assets/terrain_a.png`, `assets/terrain_b.png`: from
  `python3 ../shared/bake/bake.py ../shared/bake/dune_sand_night.json assets`.

## Photo

"Desert Skies" by Jared Evans (Unsplash), CC0 1.0. Great Sand Dunes, Colorado; Nikon D750, 30 s, f/4.5, ISO 3200.

- Source: https://commons.wikimedia.org/wiki/File:Desert_Skies_(Unsplash).jpg (from
  https://unsplash.com/photos/Wwg1TzCuV9E)
- Licence: CC0 1.0, https://creativecommons.org/publicdomain/zero/1.0/
- Changes: `assets/night_dunes.jpg` is the crop x 1804..5413 of the 6016 x 3530 original, scaled to 2048 x 2003;
  `assets/night_dunes_detail.jpg` the full-resolution crop x 2600..4648, y 1482..3530 (2048 x 2048).
