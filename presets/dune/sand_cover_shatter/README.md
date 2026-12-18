# Sand Cover Shatter

The album cover, drawn exactly where the player shows it (`u_cover_rect`), and 262,144 grains of sand in the cover's
own colours. Paused, the cover is whole and still. Play shatters it, once: the sand is thrown out from a random
epicentre, falls under gravity into a heap on the cover's bottom edge, drifts with the wind and swirls with the mids,
then pours back bottom-up into the cover's shape. While the music plays the cover stays made of sand and pulses with
it: the cloud swells with the bass, each kick sends a ripple out from the centre, every grain circles a little with
the mids and highs, and the highs take fine dust off the top. A pause gathers the sand home (the sand breathes out and
is drawn in, the centre first) and the cover is whole again in 1.4 s, before the host's paused frame rate drops.
Only play and pause break the cover: the music never does. Opened while playing, the sand forms in place.

## Play state

| `u_is_playing` | drives |
|---|---|
| 0 to 1 (play, or a track starting) | the shatter: strength from Shatter force, a random epicentre |
| 1 | the sand cover, pulsing with the music |
| 1 to 0, held 0.2 s (a track change's moment of not playing is no pause) | the gathering, then the whole cover |

## Spectrum

| band | drives |
|---|---|
| bass level, bass over its 1.6 s mean (the punch) | the sand cover's swell; the grains grow a little on the punch |
| bass jump past its 1.6 s mean | a kick: a ripple out through the sand cover, its grains lit as it passes |
| mids | eddies in the flying sand, the grains' circling |
| highs | wind strength, glints, the grains' circling, dust off the top and lee edges |

## Passes

| pass | what |
|---|---|
| drive | 6x1 feedback state: smoothed bands and peaks, the play state with its shatter and pause clocks, the kick and the punch |
| simulate | per grain: its cell of a 512 x 512 cover grid; the shatter's flight (gravity, wind, eddies, curl noise, drag, the heap) and its return on a Hermite curve; the sand cover's pulse; the gathering |
| drift | 8,192 dust motes, while playing |
| composite | the dusk ground tinted by the cover, the whole cover in every cell whose grain is home |
| grains | the grains as small capsules, streaked along their speed |
| dust | the motes, additive |

## Params

| param | default | what |
|---|---|---|
| Shatter force | 1.0 | how far the play shatter throws the sand |
| Pulse | 1.0 | how far the sand cover moves with the music |
| Wind | 1.0 | drift of flying sand and dust |
| Glints | 1.0 | how many grains catch the light |
