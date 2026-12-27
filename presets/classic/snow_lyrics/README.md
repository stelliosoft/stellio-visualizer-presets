# Snow Lyrics

Snow falls slowly through a dark blue night, and the words of the song stand in it. A word waits as dim blue ice, shines
white while it is sung, and then the snow settles on it: a soft cap grows on the flat tops of its letters, thin on narrow
strokes, none on slopes or under a roof. When the line is over the letters fade, their snow drops, breaks into lumps and
goes to powder, and the next line comes down into its place.

The colours are its own, always the same cold ones: nothing is taken from the cover. The air is slow and even, no gust
and no beat pushes it; the bass only makes the light round the words breathe, and a big part of the song brings more
snow. A song without lyrics has its title in the snow. Paused, the flakes come to rest in the air.

## Controls

| param | effect |
|---|---|
| Snowflakes | how many fall |
| Drift | how far the slow air carries them |
| Show the next line | the small line below |

## Passes

`state` and `layout` (memory, where each word stands) -> `loose` (the snow that has let go of the last frame's letters,
falling) -> `ink` (the letters) -> `edge` (their tops: how deep snow can lie there) -> `cap` (that snow, found by looking
down from each pixel to the nearest top) -> `light`, `glow` (the light of the words, blurred) -> `flakes` (compute: one in
sixteen comes down on a sung letter, another is a crumb of a falling cap, the rest falls at every depth) -> `air` (the
night, small) -> the screen: `sheet`, `far` (flakes behind the letters), `words`, `near` (flakes before them).

The letters are no taller than 48 points on a phone and grow slower than the screen past it (`layout`), as in Burning Lyrics.
