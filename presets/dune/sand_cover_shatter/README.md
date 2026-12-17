# Sand Cover Shatter

The album cover, drawn exactly where the player shows it (`u_cover_rect`), made of 262,144 grains of sand in the
cover's own colours. A big bass rise (a drop, or the bass coming back after a breakdown) blows the cover apart: the
sand is thrown out, falls under gravity into a heap on the cover's bottom edge, drifts with the wind and swirls with
the mids, then pours back bottom-up and the cover is whole again. Between shatters the cover stays readable: its edge
grains lift and settle with the bass and mids, a smaller bass rise blows a ragged patch off one edge for a moment,
and the highs take fine dust off the top. It listens to the spectrum only, never a beat grid.

## Spectrum

| band | drives |
|---|---|
| bass rise (a drop past its 6 s mean and recent valley, or a comeback at about twice the valley) | the big shatter: its strength and a random epicentre; held back while the cover is calm for less than Calm (s) |
| bass jump past its 1.6 s mean | a gust: a ragged patch of one edge lifts, is carried downwind and drops back |
| bass level, mids | the edge shiver: border grains lift and settle |
| mids | eddies in the flying sand |
| highs | wind strength, glints on flying grains, dust off the top and lee edges |

## Passes

| pass | what |
|---|---|
| drive | 6x1 feedback state: smoothed bands and peaks, the bass loudness envelope with its mean, valley and slow peak, the big shatter and gust clocks and epicentres |
| simulate | per grain: its cell of a 512 x 512 cover grid, the flight (gravity, wind, eddies, curl noise, drag, the heap), the return on a Hermite curve that lands at rest on its cell |
| drift | 8,192 dust motes |
| composite | the dusk ground tinted by the cover, the assembled cover in its cells, the holes flying grains leave |
| grains | the flying grains as small capsules, streaked along their speed |
| dust | the motes, additive |

## Params

| param | default | what |
|---|---|---|
| Shatter force | 1.0 | how far the big shatter throws the sand |
| Calm (s) | 8.0 | how long the cover holds between big shatters before a weaker rise may break it |
| Wind | 1.0 | drift of flying sand and dust |
| Glints | 1.0 | how many grains catch the light |
