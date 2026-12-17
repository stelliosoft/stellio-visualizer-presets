#!/usr/bin/env python3
"""bake.py <scene.json> <out_dir>: the dune terrain fields from a photo, for the Dune presets' ripples.

Ripples follow the dune: their crests run along the photo's contours (structure tensor of the shading, or the photo's
own ripples' local phase with `photo_phase`), spaced a fixed world wavelength on the scene's ground model (so they
foreshorten with perspective), masked to lit sand (never sky, never the lee polygons).

Outputs (RGB PNG, A = 255):
  terrain_a.png  linear: R,G = 0.5 + 0.5 * mask * (cos, sin) of the ripple phase; B = 0 sky, 0.3 + 0.35 * (1 + sunward)
                 on sand
  terrain_b.png  nearest (the shader does its own bilinear): R,G = psi (along the contour) hi/lo bytes; B = phi_s
                 (along the wind) for the streamers
Prints the GLSL constants (TERRAIN_SIZE, PSI_SCALE, PHIS_SCALE) for the preset's scene.glsl.
Run: python3 bake.py dune_sand.json ../../dune_sand/assets (paths in the json are relative to it).
"""
import json, sys, os
import numpy as np
from PIL import Image

cfg = json.load(open(sys.argv[1]))
base = os.path.dirname(os.path.abspath(sys.argv[1]))
out = sys.argv[2]
os.makedirs(out, exist_ok=True)
W, H = cfg['size']
SUB = cfg['photo_sub']            # asset = this crop of the original photo uv (x, y, w, h), uv y up
P, VH, FL, CAMH = cfg['aspect'], cfg['vh'], cfg['fl'], cfg.get('camh', 1.0)

img = Image.open(os.path.join(base, cfg['asset'])).convert('RGB').resize((W, H), Image.LANCZOS)
rgb = (np.asarray(img).astype(np.float64) / 255.0) ** 2.2
L = rgb @ np.array([0.2126, 0.7152, 0.0722])


def gblur(a, s):
    if s <= 0: return a
    r = int(3 * s) + 1
    x = np.arange(-r, r + 1)
    k = np.exp(-0.5 * (x / s) ** 2); k /= k.sum()
    p = np.pad(a, ((r, r), (0, 0)), mode='reflect')
    a = sum(k[i] * p[i:i + a.shape[0]] for i in range(2 * r + 1))
    p = np.pad(a, ((0, 0), (r, r)), mode='reflect')
    return sum(k[i] * p[:, i:i + a.shape[1]] for i in range(2 * r + 1))


# ---- ground model: pixel -> photo uv -> world (X, Z) on the ground plane ----
yy, xx = np.mgrid[0:H, 0:W].astype(np.float64)
u = SUB[0] + (xx + 0.5) / W * SUB[2]
v = SUB[1] + (1.0 - (yy + 0.5) / H) * SUB[3]
below = np.maximum(VH - v, 0.004)
Z = FL * CAMH / below
X = (u - 0.5) * P * Z / FL
dXdx, dXdy = np.gradient(X, axis=1), np.gradient(X, axis=0)
dZdx, dZdy = np.gradient(Z, axis=1), np.gradient(Z, axis=0)

# ---- sand mask ----
if cfg.get('sky') == 'horizon':
    sand = (v < VH - 0.004).astype(np.float64)
else:
    # sky above the ridge: per column, the ridge row from cfg['ridge'] (list of [u, v] in photo uv, sorted by u)
    rid = np.array(cfg['ridge'])
    rv = np.interp(u[0], rid[:, 0], rid[:, 1])
    sand = (v < rv[None, :] + cfg.get('sand_pad', 0.0)).astype(np.float64)   # pad: the shader's own ridge cuts the edge
sand = np.clip(gblur(sand, 1.0), 0, 1)

# ---- orientation: structure tensor of the shading (dune scale), optional fine scale (visible ripples) ----
def tensor(sd, si):
    Ls = gblur(np.log(L + 1e-3), sd)
    Ix, Iy = np.gradient(Ls, axis=1), np.gradient(Ls, axis=0)
    return gblur(Ix * Ix, si), gblur(Ix * Iy, si), gblur(Iy * Iy, si)

J11, J12, J22 = tensor(cfg['sd'], cfg['si'])
if 'fine' in cfg:   # where the photo's own ripples are strong, follow them
    f = cfg['fine']
    F11, F12, F22 = tensor(f['sd'], f['si'])
    ef = np.sqrt((F11 - F22) ** 2 + 4 * F12 ** 2) / (F11 + F22 + 1e-12)
    wgt = np.clip((ef - f['coh0']) / (f['coh1'] - f['coh0']), 0, 1) * f['weight']
    # tensors of different scale: normalise each by its trace before blending
    t1, t2 = J11 + J22 + 1e-12, F11 + F22 + 1e-12
    J11, J12, J22 = [(1 - wgt) * a / t1 + wgt * b / t2 for a, b in ((J11, F11), (J12, F12), (J22, F22))]
if 'prior_n' in cfg:   # a weak prior gradient direction (pixel space) where the shading has no structure
    pn = np.array(cfg['prior_n'], dtype=np.float64); pn /= np.linalg.norm(pn)
    tr = J11 + J22 + 1e-12
    J11, J12, J22 = J11 / tr, J12 / tr, J22 / tr
    pw = cfg.get('prior_w', 0.3)
    J11, J12, J22 = J11 + pw * pn[0] * pn[0], J12 + pw * pn[0] * pn[1], J22 + pw * pn[1] * pn[1]
    J11, J12, J22 = gblur(J11, cfg['si']), gblur(J12, cfg['si']), gblur(J22, cfg['si'])
theta = 0.5 * np.arctan2(2 * J12, J11 - J22)          # dominant gradient angle, pixel space (x right, y down)
coh = np.sqrt((J11 - J22) ** 2 + 4 * J12 ** 2) / (J11 + J22 + 1e-12)
n_p = np.stack([np.cos(theta), np.sin(theta)], -1)    # across the contours
t_p = np.stack([-n_p[..., 1], n_p[..., 0]], -1)        # along them

# world tangent and wave vector
tw = np.stack([dXdx * t_p[..., 0] + dXdy * t_p[..., 1], dZdx * t_p[..., 0] + dZdy * t_p[..., 1]], -1)
tw /= np.linalg.norm(tw, axis=-1, keepdims=True) + 1e-12
kw = np.stack([tw[..., 1], -tw[..., 0]], -1)
ref = np.array(cfg['wave_ref'])                        # world (X, Z): ripple wave vectors point this way
sgn = np.sign((kw * ref).sum(-1) + 1e-9)
kw *= sgn[..., None]
tw2 = tw * np.sign((tw * np.array(cfg['along_ref'])).sum(-1) + 1e-9)[..., None]


def pix_grad(kworld, lam, cap):
    # d phi / d pixel = J^T k / lam, capped to `cap` cycles per pixel
    gx = (dXdx * kworld[..., 0] + dZdx * kworld[..., 1]) / lam
    gy = (dXdy * kworld[..., 0] + dZdy * kworld[..., 1]) / lam
    m = np.hypot(gx, gy)
    s = np.minimum(1.0, cap / (m + 1e-12))
    return gx * s, gy * s


def solve(gx, gy, w, iters=600):
    """phi minimising sum w |grad phi - g|^2 (forward differences), conjugate gradients"""
    wx = 0.5 * (w[:, :-1] + w[:, 1:]); wy = 0.5 * (w[:-1, :] + w[1:, :])
    bx = 0.5 * (gx[:, :-1] + gx[:, 1:]); by = 0.5 * (gy[:-1, :] + gy[1:, :])

    def A(p):
        r = np.zeros_like(p)
        dx = wx * (p[:, 1:] - p[:, :-1]); dy = wy * (p[1:, :] - p[:-1, :])
        r[:, 1:] += dx; r[:, :-1] -= dx; r[1:, :] += dy; r[:-1, :] -= dy
        return r
    b = np.zeros_like(w)
    fx = wx * bx; fy = wy * by
    b[:, 1:] += fx; b[:, :-1] -= fx; b[1:, :] += fy; b[:-1, :] -= fy
    # initial guess: row/column integration
    p = np.zeros_like(w)
    p[:, 1:] = np.cumsum(bx, axis=1)
    r = b - A(p); d = r.copy(); rr = (r * r).sum()
    for i in range(iters):
        Ad = A(d); a = rr / ((d * Ad).sum() + 1e-30)
        p += a * d; r -= a * Ad
        rn = (r * r).sum()
        if rn < 1e-14 * b.size: break
        d = r + (rn / rr) * d; rr = rn
    return p


Lb = gblur(L, cfg['mask_blur'])
m0, m1 = cfg['lit']
lit = np.clip((Lb - m0) / (m1 - m0), 0, 1)
lit = lit * lit * (3 - 2 * lit)
zfade = np.clip((cfg['zfar'] - Z) / (cfg['zfar'] - cfg['znear']), 0, 1)
ripmask = (cfg.get('shade_floor', 0.0) + (1 - cfg.get('shade_floor', 0.0)) * lit) * zfade * sand * np.clip(coh * 3.0, 0.3, 1.0)
if 'mask_poly_off' in cfg:   # regions where ripples must not run (slip faces): polygons in photo uv
    from PIL import ImageDraw
    mk = Image.new('L', (W, H), 255)
    dr = ImageDraw.Draw(mk)
    for poly in cfg['mask_poly_off']:
        pts = [((pu - SUB[0]) / SUB[2] * W, (1 - (pv - SUB[1]) / SUB[3]) * H) for pu, pv in poly]
        dr.polygon(pts, fill=0)
    ripmask *= gblur(np.asarray(mk).astype(np.float64) / 255.0, cfg.get('poly_blur', 6))

w = 0.03 + ripmask + 0.2 * sand * zfade
gx, gy = pix_grad(kw, cfg['lam'], cfg['cap'])
if 'photo_phase' in cfg:
    # the photo's own ripples: local phase of the band-passed shading (monogenic signal), signed by the wave field
    pp = cfg['photo_phase']
    lg = np.log(L + 1e-3)
    f = gblur(lg, pp['s_lo']) - gblur(lg, pp['s_hi'])
    F = np.fft.fft2(f)
    ky = np.fft.fftfreq(H)[:, None]; kx = np.fft.fftfreq(W)[None, :]
    kk = np.hypot(kx, ky); kk[0, 0] = 1
    Rx = np.real(np.fft.ifft2(-1j * kx / kk * F)); Ry = np.real(np.fft.ifft2(-1j * ky / kk * F))
    gm = np.hypot(gx, gy) + 1e-12
    Rn = (Rx * gx + Ry * gy) / gm
    A = np.sqrt(f * f + Rn * Rn) + 1e-6
    cphi, sphi = f / A, -Rn / A
    conf = np.clip(gblur(A, 4.0) / (np.percentile(gblur(A, 4.0)[sand > 0.5], 70) + 1e-9), 0, 1)
    ripmask = ripmask * conf
    if 'ridge_gap' in pp:   # the band under the ridge: the sky's edge, not ripples, rings in the band-pass
        g0, g1 = pp['ridge_gap']
        ripmask = ripmask * np.clip((rv[None, :] - v - g0) / (g1 - g0), 0, 1)
    phi = np.arctan2(sphi, cphi) / (2 * np.pi)
else:
    phi = solve(gx, gy, w)
    cphi, sphi = np.cos(2 * np.pi * phi), np.sin(2 * np.pi * phi)
gx2, gy2 = pix_grad(tw2, cfg['lam_psi'], cfg['cap'])
psi = solve(gx2, gy2, w)
gx3, gy3 = pix_grad(kw, cfg['lam_s'], cfg['cap'])
phis = solve(gx3, gy3, w)

sun = np.array(cfg['sun'], dtype=np.float64); sun /= np.linalg.norm(sun)
sunward = (kw * sun).sum(-1)


def enc16(a):
    lo_, hi_ = a.min(), a.max()
    q = np.round((a - lo_) / (hi_ - lo_) * 65535).astype(np.int64)
    return (q >> 8).astype(np.uint8), (q & 255).astype(np.uint8), lo_, hi_ - lo_


def u8(a):
    return np.round(np.clip(a, 0, 1) * 255).astype(np.uint8)


dv = cfg.get('b_div', 1)   # terrain_b is smooth: a coarser texture is enough
if dv > 1:
    hb, wb = H // dv, W // dv
    psi = psi[:hb * dv, :wb * dv].reshape(hb, dv, wb, dv).mean((1, 3))
    phis = phis[:hb * dv, :wb * dv].reshape(hb, dv, wb, dv).mean((1, 3))
sh, sl, psi0, psiR = enc16(psi)
phs0, phsR = phis.min(), phis.max() - phis.min()
ta = np.stack([u8(0.5 + 0.5 * ripmask * cphi), u8(0.5 + 0.5 * ripmask * sphi),
               u8(np.where(sand > 0.5, 0.3 + 0.35 * (1 + sunward), 0.0))], -1)
tb = np.stack([sh, sl, u8((phis - phs0) / phsR)], -1)
Image.fromarray(ta, 'RGB').save(f'{out}/terrain_a.png', optimize=True)
Image.fromarray(tb, 'RGB').save(f'{out}/terrain_b.png', optimize=True)

# debug: ripple stripes over the photo, the mask, the fields
dbg_rip = 0.5 + 0.5 * cphi
over = np.asarray(img).astype(np.float64) / 255.0
over = over * (1 - 0.6 * ripmask[..., None]) + 0.6 * ripmask[..., None] * dbg_rip[..., None] * np.array([1.0, 0.9, 0.6])
Image.fromarray((np.clip(over, 0, 1) * 255).astype(np.uint8)).save(f'{out}/dbg_ripples.png')
Image.fromarray(u8(np.stack([ripmask, sand, 0.5 + 0.5 * sunward], -1))).save(f'{out}/dbg_mask.png')
print(f'// baked by tools/bake.py from {os.path.basename(cfg["asset"])}, {W}x{H}')
print(f'const vec2 TERRAIN_SIZE = vec2({psi.shape[1]}.0, {psi.shape[0]}.0);   // terrain_b')
print(f'const float PSI_SCALE = {psiR * cfg["lam_psi"]:.4f};   // world units along the contours across terrain_b.rg (16 bit)')
print(f'const float PHIS_SCALE = {phsR * cfg["lam_s"]:.4f};  // world units along the wind across terrain_b.b (8 bit)')
