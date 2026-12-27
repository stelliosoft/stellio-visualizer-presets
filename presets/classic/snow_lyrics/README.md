# Snow Lyrics

Snow falls slowly through a dark blue night, and the words of the song stand in it. A word waits as dim blue ice, lights
pale icy white while it is sung, and then snow settles on it: uneven soft caps with thickness on flat tops, thinner on
curves, none on steep sides or under a roof, lit from above with a soft cool shadow beneath and fine grains occasionally
slipping off. When the line is over the letters fade, their snow drops and breaks into falling clumps and snowflakes, and
the next line comes down into its place.

When playback pauses, the track's cover appears calmly with a bit of snow resting on its top edge and a light dusting on
its face, keeping the cover's own artwork and colours clear. Pressing play turns the cover into falling snow clumps and
flakes the same way the letters leave, then brings the words in. Without a cover, the words or title stay calmly in place
on pause.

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

`state`, `layout` (memory, where each word stands) and `covers` (the current and previous cover for calm crossfades on
pause, plus mirrored cover state) -> `loose` (snow let go from leaving letters or the dissolving cover, falling and
breaking into flakes) -> `ink` (the letters) -> `edge` (their tops: slope, sky occlusion and drift depth) -> `cap` (that
snow as a smooth SDF and 3D dome profile) -> `light`, `glow` (the light of the words, blurred into one smooth halo) ->
`flakes` (compute: settling on letters, streaming off leaving letters, the dissolving cover or snow caps, and ambient
snowfall at every depth) -> `air` (the night, small) -> the screen: `sheet`, `far` (flakes behind), `words` (paused cover
with snow, letters, falling snow and 3D letter caps), `near` (flakes before them).

The letters are no taller than 48 points on a phone and grow slower than the screen past it (`layout`), as in Burning Lyrics.
