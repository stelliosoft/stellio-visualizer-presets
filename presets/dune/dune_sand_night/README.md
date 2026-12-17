# Dune Sand Night

Dune Sand's logic under the Milky Way: wind-blown sand over a real night dune photo, cool starlight on the ripples,
driven by parts of the spectrum (no beat grid). The bass level is the gust and lifts the Milky Way's glow, a sudden
bass rise makes resting grains hop and the dune's own ripples catch the light, the highs make stars twinkle, grains
glint and dust lift off the ridge.

## What you see

- Ripples: the photo's own ripples (their local phase, baked offline), so the reaction sits exactly on the real
  ripple crests, foreshortened with the slope; never on the sky.
- Sand graded silvery and cool where it catches the light, darker in the troughs.
- Grains and drift streamers in cool starlight; dust off the ridge on the highs.
- Stars twinkling on the highs, the Milky Way and a faint airglow above the ridge swelling with the bass.

## Controls

| param | effect |
|---|---|
| Wind | base wind speed |
| Sand density | how many grains are airborne |
| Sky glow | strength of the Milky Way and airglow reaction |
| Grain size | drawn grain size |
| Camera drift | slow parallax sway of the camera |

## Files

- `shaders/scene.glsl`, `shaders/scene_fx.glsl`: this photo's camera, ridge, light, stars and grade.
- Every other shader is a symlink into `../shared/` (one copy with Dune Sand; `stvis-pack` packs the contents).
- `assets/terrain_a.png`, `assets/terrain_b.png`: from
  `python3 ../shared/bake/bake.py ../shared/bake/dune_sand_night.json assets`.

## Photo

"Milky Way over Dune Ripples" by the U.S. National Park Service (Great Sand Dunes National Park and Preserve), public
domain (a work of the U.S. federal government).

- Source: https://commons.wikimedia.org/wiki/File:Milky_Way_over_Dune_Ripples_(51834877328).jpg
- Licence: public domain, https://www.nps.gov/aboutus/disclaimer.htm
- Changes: downscaled from 2677x3600 to 1523x2048 (`assets/night_dunes.jpg`).
