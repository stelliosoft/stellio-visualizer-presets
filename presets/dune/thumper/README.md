# Thumper

A Fremen thumper planted on a dune slope in a real desert photo, hammering the sand to the bass. It listens to the
spectrum only, never a beat grid: a sharp rise in the sub-bass drops the hammer, at most about once a second, so it
goes "pum, pum, pum" and skips the busy hits. Each strike sends a shock ring over the sand, makes grains hop and
settle, and throws a low dust puff that drifts downwind.

## Spectrum

| band | drives |
|---|---|
| sub-bass rise (60-110 Hz, 0.145 s look-ahead) | a strike: rise past an adaptive threshold (mean rise, recent max, slow peak), sharp hits only (pads never strike), at least 0.8 s apart and close to the strike rhythm |
| bass (against its slow mean) | hammer lift height, strike strength, so ring size and grain hops |
| mids | a low sheet of drifting sand creeping over the thumper's slope |
| highs | a veil of sand streaming off the near dune's edge, sparse glints on the sunlit sand, dust density |

## Passes

| pass | what |
|---|---|
| drive | 6x1 feedback state: sub-bass rise detector, scheduled impact, last three strikes and strengths, bass, mids and highs smoothed and against their 5 s means, lift |
| scene | the photo (two tiles), the ground near the stake re-lit by the ring height field with photo parallax, the ray-marched thumper (stake, anvil, sleeve, hammer, mast) lit by the photo's low sun, its cast shadow and sand mound, the edge veil, the drifting sheet, glints and dust |
| grains | 2,500 instanced glints of grains hopping as the ring front passes |

## Params

| param | default | what |
|---|---|---|
| Sand reaction | 1.0 | ring height, grain hop |
| Dust | 1.0 | dust puff density |
| Wind-blown sand | 1.0 | the edge veil, the drifting sheet and the glints |
| Debug meter | off | top strip: bass, mids, highs, lift; red on a strike |

## Credits

Backdrop: photo by Silas Baisch on Unsplash (Oman), Unsplash License,
https://unsplash.com/photos/brown-sand-under-blue-sky-during-daytime-CtESCAkBfBU, cropped to 9:16, downscaled
and lightly sharpened. The thumper is our own design, drawn procedurally.
