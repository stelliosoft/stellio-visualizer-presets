# Burning Lyrics

A sheet of black paper lies over the cover. Each sung word glows white while it is sung, then catches fire and burns a
hole of its own shape through to the cover; the words to come stand pale, the next line small below. Paused, the whole
sheet burns away and only the cover is left. A new song's cover burns in over the old one.

Each song burns its own way (rising, tall gas, falling from the top, a side wind, a whirl round the cover) and in its
own colour (real fire, the cover's accent, fire with accent tips). A song without lyrics burns its title, each letter's
flame as high as its part of the spectrum.

The music reaches it through the fire, not the camera: bass lifts the low flames, the beat makes every burnt word flare,
highs throw sparks.

## Controls

| param | effect |
|---|---|
| Flame colour | another each song, always the cover's, always fire, or fire with the cover's tips |
| Flames | how high and how long it burns |
| Sparks | how many fly |
| Show the next line | the small line below |
| How it burns | another way each song, or always one |

## Passes

`state` and `layout` (memory, where each word stands: a block's ink, measured in its picture, is centred on the cover) -> `covers` (this cover and the last) -> `ink` (the letters and how
long each has burnt) -> `vel`, `pa`, `pc` (the air, a small fluid) -> `heat` (what burns) -> `light`, `glow` (the fire's
light, blurred) -> `sparks` -> `paper`, `flame` (both as the screen shows them, at a third of its size) -> the screen:
`sheet` (where no word or cover can be, two reads a pixel), `words` (the rest), `spark`.

On an Adreno 618 one full-screen shader for both took 21 of 30 ms (at its top clock); split like this the whole frame takes 9.
