# Sand Cover Shatter

The album cover, drawn exactly where the player shows it (`u_cover_rect`), and 262,144 grains of sand in the cover's
own colours. Paused, the cover is whole and still. Play shatters it, once and briefly: a small burst of sand from a
random epicentre, drifting with the wind and swirling with the mids, that pours back bottom-up into the cover's shape
within a second. While the music plays the cover stays made of sand and every grain moves by its own part of the
spectrum, nothing moves the whole cover at once: the lows push out the sand at the bottom, the mids stir broad eddies
through the middle, the highs make the top hop. A hit (a drum, a new note) throws its grains in the frame it is heard,
and they fall back each at its own pace. There is no beat input. A pause gathers the sand home (the sand breathes out
and is drawn in, the centre first) and the cover is whole again in 1.4 s, before the host's paused frame rate drops.
Only play and pause break the cover: the music never does. Opened while playing, the sand forms in place.

## Play state

| `u_is_playing` | drives |
|---|---|
| 0 to 1 (play, or a track starting) | the shatter: strength from Shatter force, a random epicentre |
| 1 | the sand cover, each grain moving by its band |
| 1 to 0, held 0.2 s (a track change's moment of not playing is no pause) | the gathering, then the whole cover |

## Spectrum

48 bands, each read twice:

- its **hit**: how far the band rose above its own last tenths of a second, against its biggest rise lately. It sets the
  grains' places at once (a force would move them late) and is what you see in time with the music.
- its **level** against its own and the loudest band's peak (40 ms up, 0.25 to 0.5 s down): it carries the sand slowly
  between the hits.

Both grow and shrink with how loud the song is now against its own loudest: a quiet part keeps the cover nearly whole.

| band | drives |
|---|---|
| lows | bent swells that push the sand out at the bottom and both lower sides; a kick breaks all of it |
| mids | broad eddies through the middle; eddies in the flying sand |
| highs | grains hopping along the top; wind strength, glints, dust off the top and lee edges |

## Passes

| pass | what |
|---|---|
| drive | feedback state: the bands' hits, levels, peaks and phases, the play state with its shatter and pause clocks |
| simulate | per grain: its cell of a 512 x 512 cover grid; the shatter's flight (gravity, wind, eddies, curl noise, drag, the heap) and its return on a Hermite curve; the sand cover's motion by band; the gathering |
| drift | 8,192 dust motes, while playing |
| composite | the dusk ground tinted by the cover, the whole cover in every cell whose grain is home |
| grains | the grains as small capsules, streaked along their speed |
| dust | the motes, additive |

## Params

| param | default | what |
|---|---|---|
| Shatter force | 1.0 | how far the play shatter's burst throws the sand |
| Sand motion | 1.0 | how far the sand cover moves with the music |
| Wind | 1.0 | drift of flying sand and dust |
| Glints | 1.0 | how many grains catch the light |
