# Burning Lyrics

A sheet of black paper lies over the cover. Each sung word glows white while it is sung, then catches fire and burns out
to embers, or, burning in the cover's colours, through to the cover; the words to come stand pale, the next line small below. Paused, the whole
sheet burns away and only the cover is left. A new song's cover burns in over the old one.

Each song burns its own way (rising, tall gas, falling from the top, a side wind, a whirl round the cover), in natural
fire or in a colour chosen below. A song without lyrics burns its title, each letter's
flame as high as its part of the spectrum.

The music reaches it through the fire, not the camera: bass lifts the low flames, the beat makes every burnt word flare,
highs throw sparks.

## Controls

| param | effect |
|---|---|
| Lyrics burn in | natural fire (the default: burnt words are embers), the cover's colours, fire with the cover's tips, or another each song; in these three the cover shows through the burnt words |
| Flames | how high and how long it burns |
| Sparks | how many fly |
| Show the next line | the small line below |
| How it burns | another way each song, or always one |

## Passes

`state` and `layout` (memory, where each word stands: a block's ink, measured in its picture, is centred on the cover) -> `covers` (this cover and the last) -> `ink` (the letters and how
long each has burnt) -> `vel`, `pc` (the air, a small fluid) -> `heat` (what burns) -> `light`, `glow` (the fire's
light, blurred) -> `sparks` -> `paper`, `flame` (both as the screen shows them, at a third of its size) -> the screen:
`sheet` (where no word or cover can be, two reads a pixel), `words` (the rest while the paper is closed) or `open` (while
any of the cover shows), `spark`.

What is one for the whole picture is worked out in a vertex shader and handed on `flat`. On an Adreno 618 (1080x2400,
Balanced, its top clock of 700 MHz) a frame takes 7.7 ms with the words burning and 10.1 while a new cover burns in,
against 11.0 and 11.9 in 1.1.0. The Mac and iPhone packs have no half precision: what `mediump` does shows on a phone only.
