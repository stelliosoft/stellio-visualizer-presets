# Snow Lyrics

A night of snow. The cover stands behind a frosted pane with the words on it: letters gather out of blowing flakes and
wait as packed snow, shine white while they are sung, then turn to clear ice with glowing crystals growing out of their
edges, until a gust breaks the line into powder and flakes, large soft ones close by, and carries them off. Paused, the
frost melts off the cover; playing on, it grows back from the rims. At a new song ice grows over the old cover, cracks, and
its shards drop off the new one. Snow settles on the cover's upper edge as the song goes on, and lies in drifts below.

Each song brings another weather: a quiet snowfall, a side wind, a blizzard, a whirl or an updraft. A song without lyrics
freezes its title, powder standing over each letter as high as its part of the spectrum.

The music reaches it through the air, not the camera: the bass and the beat are gusts, the bass lifts powder off the
drifts, the mids stir eddies, a beat shakes flakes off the sung words, highs glint in the ice, and the crystals flare on the beat.

## Controls

| param | effect |
|---|---|
| Sung words freeze to | clear ice (the default), ice in the cover's colour, or another each song |
| Wind | how hard it blows |
| Snowflakes | how many fall |
| Show the next line | the small line below |
| The weather | another each song, or always one |

## Passes

`state` and `layout` (memory, where each word stands) -> `covers` (this cover, the last, and this one dark and blurred,
a few of its rows a frame) -> `ink` (the letters, scattered while they come and go, and how long each has been sung) ->
`vel`, `pc` (the air, a small fluid) -> `powder` (snow dust the air carries) -> `light`, `glow` (the light, blurred) -> `flakes` (compute: three in five fly with the words, the rest fall) ->
`air` (night, haze and powder, at a quarter of the size) -> the screen: `sheet` (where no word or cover can be,
one read a pixel), `words` (the rest while the cover is frozen) or `open` (while any of it is free), `ice` (the drifts,
and the crystals, each rooted on the edge of a sung letter), `flake`.

The letters are no taller than 48 points on a phone and grow slower than the screen past it (`layout`), as in Burning Lyrics.
