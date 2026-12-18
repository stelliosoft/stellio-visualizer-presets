# ExoBlur Ripple

Rings from the bottom centre in ExoBlur's ink: a point at distance r shows the bass of r / speed seconds ago, so each
kick leaves as a ring, travels out and fades within 1.8 s. One pass, no state: the audio texture's history is the
memory. A companion of ExoBlur Spectrum.

| what | how |
|---|---|
| bass | the loudest of 50, 70 and 100 Hz, in dB, 26 dB shown |
| ring | the rise over the 60 ms before, not the level: only a kick's front draws |
| reach | the far corner at 1.8 s; fading from 35 % of it, and from 40 % of the height to the top edge |
| ink | black at 77/255: premultiplied over clear at `u_overlay` 1, over the pastel ground at 0 |
| reduce motion | rings travel 1.6 times slower |
