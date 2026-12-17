# Thumper

A Fremen-style thumper (a slim stake planted at a lean, a clockwork drum winding a spring that drives a heavy weight) on a rippled dune slope in a real desert photo, seen from the crest about 40 degrees down, hammering the sand to the bass. It listens to the
spectrum only, never a beat grid: a sharp rise in the low end drops the weight, at most about once a second, so it
goes "pum, pum, pum" and skips the busy hits. Each strike sends a shock ring over the sand, makes grains hop and
settle, and throws a low dust puff that drifts downwind.

## Spectrum

| band | drives |
|---|---|
| low-end rise (sub-bass 30-100 Hz plus a kick's body 110-250 Hz, 0.145 s look-ahead) | a strike, landing on the onset: rise past an adaptive threshold (mean rise, recent max, slow peak), sharp hits only (pads never strike), at least 0.8 s apart and close to the strike rhythm |
| bass (against its slow mean) | hammer lift height, strike strength, so ring size and grain hops; how high the dust rises; the sand round the stake warming |
| mids | spindrift blown over the sharp crest onto the rippled slope |
| highs | spindrift off the sunlit face's top edge, glints on the sand round the stake |

## Passes

| pass | what |
|---|---|
| drive | 6x1 feedback state: low-end rise detector, scheduled impact, last three strikes and strengths, bass, mids and highs smoothed and against their 5 s means, lift |
| ring | 4096x1: the sand's height and slope against distance from the stake, which the scene reads |
| scene | the photo (two tiles), the ground near the stake re-lit by the ring height field with photo parallax, the ray-marched leaning thumper (stake, strike collar, weight, drive spring, clockwork drum with winding crank) lit by the photo's low sun, its cast shadow and sand mound, the spindrift veils, glints and dust. At Minimal, no spindrift |
| grains | 2,500 instanced glints of grains hopping as the ring front passes |

## Params

| param | default | what |
|---|---|---|
| Sand reaction | 1.0 | ring height, grain hop |
| Dust | 1.0 | dust puff density |
| Wind-blown sand | 1.0 | the spindrift veils and the glints |

## Credits

Backdrop: photo by 光曦 刘 (Liu Guangxi) on Pexels, Pexels License,
https://www.pexels.com/photo/sand-dunes-in-desert-landscape-16908874/, cropped to 9:16 and downscaled. The thumper is our own design, drawn procedurally.
