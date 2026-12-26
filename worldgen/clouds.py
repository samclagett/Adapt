"""Towering clouds, marched as real volumes once and stored as a panorama. Writes game/world/clouds.img.

Red is sunlight reaching the cloud, green is skylight, alpha is how solid it is.
"""
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
from common import *

W, H = 2048, 512


@njit(cache=True)
def density(x, y, z, fine):
    base, top = 1500.0, 7200.0
    if y < base or y > top:
        return 0.0
    # where the great towers stand (azimuth is in x, z): well clear of the sun
    towers = 0.0
    for cx, cz, r, h in ((-9000.0, -13500.0, 5200.0, 7000.0), (3500.0, -17000.0, 5600.0, 6200.0), (15500.0, -7500.0, 6200.0, 6800.0),
                         (16000.0, 7000.0, 5200.0, 5600.0), (2500.0, 18500.0, 5200.0, 5400.0), (-19500.0, -3500.0, 3400.0, 4400.0)):
        q = np.sqrt((x - cx) ** 2 + (z - cz) ** 2) / r
        rise = (y - base) / (h - base)
        if rise < 1.25:
            towers = max(towers, 1.15 - q * (0.85 + 0.5 * rise) - 0.35 * max(0.0, rise - 0.6))
    low = (0.30 + 0.75 * vnoise(x / 6500, 0.3, z / 6500, 91)) * (1 - sstep(base + 500, base + 1300, y))
    shape = max(towers, low)
    if shape < -0.3:
        return 0.0
    n = fbm(x / 2100, y / 1700, z / 2100, 5 if fine else 3, 92)
    billow = 1 - abs(vnoise(x / 760, y / 640, z / 760, 95))
    d = shape * 1.1 - 0.52 + n * 1.25 + (billow - 0.55) * 0.42
    return max(0.0, min(1.0, d * 3.2)) * sstep(base, base + 160, y)


@njit(parallel=True, cache=True)
def march(W, H, sun):
    im = np.zeros((H, W, 4), np.float32)
    for j in prange(H):
        el = ((H - 0.5 - j) / H) ** 1.7 * np.pi / 2
        for i in range(W):
            az = (i + 0.5) / W * 2 * np.pi
            dx, dy, dz = np.cos(el) * np.cos(az), np.sin(el) + 0.012, np.cos(el) * np.sin(az)
            mu = dx * sun[0] + dy * sun[1] + dz * sun[2]
            t0, t1 = 1500 / dy, min(7200 / dy, 32000.0)
            if t0 > 30000:
                continue
            steps = 72
            st = (t1 - t0) / steps
            tr, lit, amb = 1.0, 0.0, 0.0
            t = t0 + st * hash3(i, j, 1, 5)
            for _ in range(steps):
                x, y, z = dx * t, dy * t, dz * t
                t += st
                d = density(x, y, z, True)
                if d <= 0.003:
                    continue
                d *= 1 - sstep(24000, 32000, t)
                od = 0.0
                for q in range(5):
                    r = 90.0 * 1.9 ** q
                    od += density(x + sun[0] * r, y + sun[1] * r, z + sun[2] * r, False) * r * 0.75
                b = np.exp(-od * 0.0042) * 0.75 + np.exp(-od * 0.0009) * 0.35
                powder = 1 - 0.55 * np.exp(-d * 5)
                a = 1 - np.exp(-d * st * 0.0065)
                lit += tr * a * b * powder * (0.8 + 1.5 * max(0.0, mu) ** 10)
                amb += tr * a * (0.45 + 0.55 * min(1.0, (y - 1500) / 3500))
                tr *= 1 - a
                if tr < 0.01:
                    break
            al = 1 - tr
            clear = 1 - 0.75 * sstep(0.955, 0.99, mu)
            im[j, i, 0], im[j, i, 1], im[j, i, 3] = lit / max(al, 1e-4), amb / max(al, 1e-4), al * clear
    return im


if __name__ == "__main__":
    im = march(W, H, SUN)
    im[..., 0] /= 2.0
    im = np.stack([gaussian_filter(im[..., c], 0.8, mode=("nearest", "wrap")) for c in range(4)], -1)
    Image.fromarray((np.clip(im, 0, 1) * 255 + .5).astype(np.uint8)).save(os.path.join(OUT, "clouds.img"), "PNG")
