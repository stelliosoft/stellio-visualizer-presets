// Shared by analyze and ring: the bar count per half ring and the state texel layout.
// spec texel i < BARS: r shown level (0..1), g peak cap, b the bar's own slow peak (auto-gain), a seconds since the cap rose.
// spec texel BARS:     r global peak: the highest bar peak (auto-gain), g smoothed low end (ring breath), b smoothed overall level.
// spec texel BARS + 1: the cover's accent, eased (accent.glsl); + 2 and + 3: its shade at the lows and at the highs, a the
// eased "has cover": 0 wears the ring's own colours.
#define BARS 64
#define F_LO 0.1003   // 40 Hz on the 20 Hz .. 20 kHz log axis: the kick's body, no sub-bass notch
#define F_HI 0.9320   // 12.5 kHz: lossy files cut above ~16 kHz
