// The ExoBlur playback screen's spectrum (SpectrumBars over SpectrumAnalyzer with SpectrumConfig's defaults), its
// surface the spectrum's own box: full pane width, the look's spectrum height, no padding.

#define EB_MAX_BANDS 512

// Bar width in dp: style3 (3.047619) on a pane 720 dp wide or more (the sw720 look), baseStyle3 (1.9047619) below.
float eb_bar_dp() { return u_screen_res.x / max(u_dpi, 0.01) >= 720.0 ? 3.047619 : 1.9047619; }

struct EbBars { float bw, pad, pitch, inset, maxh; int n; };

// SpectrumBars: px widths rounded as Compose's roundToPx, bands = whole steps, the run centred.
EbBars eb_bars() {
    EbBars b;
    float d = max(u_dpi, 0.01);
    b.bw = floor(eb_bar_dp() * d + 0.5);
    b.pad = floor(1.1428572 * d + 0.5);
    b.pitch = max(b.bw + 2.0 * b.pad, 1.0);
    b.n = min(int(floor(u_screen_res.x / b.pitch)), EB_MAX_BANDS);
    b.inset = (u_screen_res.x - float(b.n) * b.pitch) * 0.5;
    b.maxh = u_screen_res.y >= 2.0 * b.bw ? u_screen_res.y : 0.0;
    return b;
}
