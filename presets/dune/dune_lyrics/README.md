# Dune Lyrics

The song's synced lyric line written in sunlit sand over a Namib dune photo. When the line changes, the old one blows
away downwind as grains and the new one gathers from grains blown in upwind; the next line waits below it, dimmer. No
lyric line (an instrumental gap, a track without lyrics) leaves the calm desert with no text box.

The music reaches it through parts of the spectrum, not the beat:

- bass: the sand streamers and airborne grains sweeping the ground;
- voice band (300 Hz to 3 kHz): the sung line glows warm and breathes;
- highs: fine dust lifting off the letters and quartz glints in them.

## Controls

| param | effect |
|---|---|
| Wind | strength of the ground drift and the dust off the letters |
| Voice glow | how much the voice band warms and breathes the line |
| Text width | width of the text block, 70 to 100 % |

## Passes

`diff` (64x16: where this frame's lyric texture differs from last frame's) -> `state` (2x1 feedback: seconds since
the line changed, auto-gained voice, bass and highs) -> `hold` (keeps the line that left) -> `cur` (this frame's lyric
texture) -> `prep` (splits the sung line from the next-line hint, for both the current and the held texture) ->
`halo` (their blur: shade and shadow under the letters) -> `scene` (photo, drift, sand letters, on the screen).

## Photo

"Sossusvlei Dunes Namib.jpg" by Vicartb, CC0 1.0 (public domain dedication), Wikimedia Commons, own work, 9 Aug 2014.

- Source: https://commons.wikimedia.org/w/index.php?curid=165992471
- Original: https://upload.wikimedia.org/wikipedia/commons/2/2c/Sossusvlei_Dunes_Namib.jpg
- Licence: https://creativecommons.org/publicdomain/zero/1.0/
- Changes: `assets/namib.jpg` is a 3:4 portrait crop (2916x3888 at x 1393) downscaled to 1536x2048 for tall screens;
  `assets/namib_wide.jpg` is the whole 5184x3888 frame downscaled to 2048x1536 for wide screens.
