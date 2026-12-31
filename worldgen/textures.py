"""Tiling surface textures: rock, sand/grass and water. Writes game/world/*.img (PNG inside)."""
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree
from common import OUT
import os

rng = np.random.default_rng(3)


def spectral(n, beta, lo=1, hi=9999, sx=1.0, sy=1.0):
    fx, fy = np.fft.fftfreq(n) * n, np.fft.fftfreq(n) * n
    r = np.hypot(fx[None, :] * sx, fy[:, None] * sy)
    amp = np.where((r >= lo) & (r <= hi), 1 / np.maximum(r, 1) ** beta, 0)
    a = np.fft.ifft2(amp * np.exp(2j * np.pi * rng.random((n, n)))).real
    return a / a.std()


def worley(n, count, wx=0, wy=0, stretch=1.0):
    p = rng.random((count, 2)) * [n, n * stretch]
    tile = np.concatenate([p + [i * n, j * n * stretch] for i in (-1, 0, 1) for j in (-1, 0, 1)])
    y, x = np.mgrid[0:n, 0:n].astype(float)
    d, _ = cKDTree(tile).query(np.stack([(x + wx).ravel(), ((y + wy) * stretch).ravel()], 1), k=2, workers=-1)
    s = np.sqrt(n * n * stretch / count)
    return (d[:, 0] / s).reshape(n, n), ((d[:, 1] - d[:, 0]) / s).reshape(n, n)


def normal(h, strength):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    k = 1 / np.sqrt(1 + dx * dx + dy * dy)
    return -dx * k * .5 + .5, -dy * k * .5 + .5


def unit(a, lo=1, hi=99):
    p, q = np.percentile(a, [lo, hi])
    return np.clip((a - p) / (q - p), 0, 1)


def save(name, *ch):
    Image.fromarray((np.clip(np.stack(ch, -1), 0, 1) * 255 + .5).astype(np.uint8)).save(os.path.join(OUT, name + ".img"), "PNG")


n = 1024
w1, w2 = spectral(n, 1.7) * 14, spectral(n, 1.7) * 14
_, big = worley(n, 26, w1, w2, 1.5)
_, mid = worley(n, 170, w1 * .6, w2 * .6, 1.7)
beds = spectral(n, 1.1, 3, 200, sx=7.0)
grain = spectral(n, 0.75, 20)
h = 0.9 * np.minimum(big * 3, 1) + 0.5 * np.minimum(mid * 3, 1) + 0.32 * beds + 0.35 * spectral(n, 1.5) + 0.07 * grain
cav = h - gaussian_filter(h, 14, mode="wrap")
nx, ny = normal(gaussian_filter(h, .7, mode="wrap"), 2.6)
save("rock", nx, ny, unit(cav), unit(h))

y, x = np.mgrid[0:n, 0:n] / n * 2 * np.pi
warp = spectral(n, 2.0, 1, 24) * .55
rip = np.sin(26 * y + 3 * x + warp * 3.2)
rip = np.where(rip > 0, np.abs(rip) ** 1.5, rip * .8) * (0.55 + 0.45 * unit(spectral(n, 2.0, 1, 10)))
sh = 1.1 * rip + .16 * spectral(n, .6, 60) + .5 * spectral(n, 1.6)
nx, ny = normal(sh, 1.3)
save("ground", nx, ny, unit(spectral(n, .9, 8)), unit(spectral(n, 1.8)))

m = 512
wh = spectral(m, 1.9, 2, 90)
nx, ny = normal(wh, 3.0)
a1, a2 = spectral(m, 1.8) * 9, spectral(m, 1.8) * 9
_, f1 = worley(m, 90, a1, a2)
_, f2 = worley(m, 420, a1 * .5, a2 * .5)
foam = np.clip(1 - np.minimum(f1 * 2.2, f2 * 2.4 + .15), 0, 1)
save("water", nx, ny, unit(foam), unit(spectral(m, 1.6)))

# the colours of the cliff, bed by bed
beds = np.array([[181, 92, 52], [224, 158, 92], [240, 214, 170], [200, 126, 98], [122, 70, 52], [214, 140, 78], [160, 118, 104], [236, 188, 128]]) / 255
rows, at = [], 0
while at < 512:
    k = int(rng.integers(5, 42))
    c = beds[rng.integers(len(beds))] * rng.uniform(.88, 1.1)
    rows += [c * rng.uniform(.93, 1.05) for _ in range(k)]
    at += k
strip = np.array(rows[:512])
strip = gaussian_filter(strip, (1.1, 0), mode="wrap")
save("strata", *[np.repeat(strip[:, c:c + 1].T, 4, 0) for c in range(3)])

# river pebbles: rounded stones packed together, small ones filling between the large
def stones(n, count, wx, wy):
    p = rng.random((count, 2)) * n
    tile = np.concatenate([p + [i * n, j * n] for i in (-1, 0, 1) for j in (-1, 0, 1)])
    y, x = np.mgrid[0:n, 0:n].astype(float)
    d, k = cKDTree(tile).query(np.stack([(x + wx).ravel(), (y + wy).ravel()], 1), k=2, workers=-1)
    gap = ((d[:, 1] - d[:, 0]) / np.sqrt(n * n / count)).reshape(n, n)
    return np.clip(gap / .55, 0, 1) ** .5, rng.random(count)[k[:, 0].reshape(n, n) % count]


m = 512
wx, wy = spectral(m, 2.0) * 3, spectral(m, 2.0) * 3
big, tone = stones(m, 230, wx, wy)
small, tone2 = stones(m, 1700, wx, wy)
keep = tone > .42  # some of the large ones are missing, and gravel lies there instead
high = np.where(keep, big, small * .5)
tone = np.where(keep & (big > .25), tone, tone2)
nx, ny = normal(gaussian_filter(high, 1.0, mode="wrap"), 5.0)
save("pebbles", nx, ny, high, tone)
print("textures done")
