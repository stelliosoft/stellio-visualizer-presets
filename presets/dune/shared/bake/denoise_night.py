# denoise.py <in.jpg> <out.jpg> <h>: non-local means on the sand below the ridge only (the stars stay untouched)
import sys, json, numpy as np, cv2
img = cv2.imread(sys.argv[1]); H, W = img.shape[:2]; h = float(sys.argv[3])
dn = cv2.fastNlMeansDenoisingColored(img, None, h, h * 0.6, 7, 21)
ridge = [(0, 0.211), (0.1, 0.239), (0.2, 0.268), (0.3, 0.294), (0.4, 0.321), (0.5, 0.339), (0.6, 0.354), (0.7, 0.372),
         (0.8, 0.387), (0.85, 0.405), (0.95, 0.413), (1, 0.42)]
xs = np.arange(W) / (W - 1)
rv = np.interp(xs, [p[0] for p in ridge], [p[1] for p in ridge])        # uv y up of the ridge
ys = 1.0 - (np.arange(H) + 0.5) / H                                        # uv y up of each row
m = np.clip((rv[None, :] - ys[:, None]) / 0.01, 0, 1)[..., None]           # 1 on sand
out = (dn * m + img * (1 - m)).astype(np.uint8)
cv2.imwrite(sys.argv[2], out, [cv2.IMWRITE_JPEG_QUALITY, 92, cv2.IMWRITE_JPEG_SAMPLING_FACTOR, cv2.IMWRITE_JPEG_SAMPLING_FACTOR_444])
