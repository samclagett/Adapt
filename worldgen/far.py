"""Everything beyond the walkable coast: eroded mountains, islands and the coast running away. Writes cache/far.npz."""
import time
import numpy as np
import fast_simplification
from scipy.ndimage import map_coordinates, gaussian_filter
from common import *

N, CELL, FX, FZ = 1152, 10.0, -4500.0, -5760.0
# x, z, reach, height of the big uplifts
PEAKS = np.array([(2900, -1500, 1500, 1900), (3700, 300, 1700, 2300), (2300, 1700, 1100, 1250), (1500, -2700, 1100, 1300),
                  (5200, -2800, 1800, 2100), (5400, 2600, 1900, 1900),
                  (-900, -2000, 620, 900), (-1700, -1950, 520, 780), (-2400, -1950, 420, 620), (-200, -1500, 600, 760),
                  (-1750, -760, 190, 430), (-1500, -900, 120, 260), (-3300, -1150, 330, 640), (-3700, 300, 240, 420),
                  (-2700, 1250, 170, 300), (1300, -700, 650, 420), (1200, 900, 700, 380), (600, 2600, 700, 700)], float)


@njit(parallel=True, cache=True)
def ground(xs, zs, land, river, peaks):
    H = np.zeros((len(xs), len(zs)))
    for i in prange(len(xs)):
        for k in range(len(zs)):
            x, z = xs[i], zs[k]
            s = warp_dist(x, z, land)
            d0 = np.sqrt((x - 30) ** 2 + z * z)
            away = sstep(260, 900, d0)
            wx, wz = x + 160 * fbm(x / 620, .5, z / 620, 3, 81), z + 160 * fbm(x / 620, 3.5, z / 620, 3, 82)
            up = 0.0
            for p in range(len(peaks)):
                px, pz, r, h = peaks[p]
                q = np.sqrt((wx - px) ** 2 + (wz - pz) ** 2) / r
                if q < 2.4:
                    up += (h * np.exp(-1.9 * q * q)) ** 3
            up = up ** (1 / 3)
            rg = ridged(wx / 760, .5, wz / 760, 6, 83)
            mount = up * (0.36 + 1.05 * rg) * away
            if s > 0 or mount > 14:
                inland = max(s, 0.0)
                h = plateau(x, z, s) * sstep(0, 9 + 14 * away, s + 4) + away * (inland * 0.03 + 120 * ridged(x / 420, .5, z / 420, 5, 84) * sstep(0, 500, inland))
                h = max(h, low_ground(x, z, min(s, 0.0))) if s > -4 else -12.0
                island = mount - 40
                h = h + mount * sstep(-10, 160, s) if s > 0 else max(h, island)
                dr, _ = line_near(x, z, river)
                h -= 6.5 * (1 - sstep(2.5, 10, dr))
            else:
                h = low_ground(x, z, s)
            H[i, k] = h
    return H


@njit(cache=True)
def erode(H, drops, seed):
    """Rain: each drop runs downhill, cutting where fast and dropping silt where slow."""
    np.random.seed(seed)
    n = H.shape[0]
    for _ in range(drops):
        x, z = np.random.random() * (n - 3) + 1, np.random.random() * (n - 3) + 1
        if H[int(x), int(z)] < 60:
            continue
        dx = dz = 0.0
        v, water, silt = 1.0, 1.0, 0.0
        for _s in range(80):
            i, k = int(x), int(z)
            u, w = x - i, z - k
            a, b, c, d = H[i, k], H[i + 1, k], H[i, k + 1], H[i + 1, k + 1]
            gx, gz = (b - a) * (1 - w) + (d - c) * w, (c - a) * (1 - u) + (d - b) * u
            h = a * (1 - u) * (1 - w) + b * u * (1 - w) + c * (1 - u) * w + d * u * w
            dx, dz = dx * 0.12 - gx * 0.88, dz * 0.12 - gz * 0.88
            m = np.sqrt(dx * dx + dz * dz) + 1e-9
            dx, dz = dx / m, dz / m
            x, z = x + dx, z + dz
            if not (1 < x < n - 2 and 1 < z < n - 2):
                break
            i2, k2 = int(x), int(z)
            u2, w2 = x - i2, z - k2
            h2 = H[i2, k2] * (1 - u2) * (1 - w2) + H[i2 + 1, k2] * u2 * (1 - w2) + H[i2, k2 + 1] * (1 - u2) * w2 + H[i2 + 1, k2 + 1] * u2 * w2
            dh = h2 - h
            cap = max(-dh, 0.4) * v * water * 1.1
            if silt > cap or dh > 0:
                put = min(dh, silt) if dh > 0 else (silt - cap) * 0.25
                silt -= put
            else:
                put = -min((cap - silt) * 0.22, -dh * 0.6)
                silt -= put
            H[i, k] += put * (1 - u) * (1 - w)
            H[i + 1, k] += put * u * (1 - w)
            H[i, k + 1] += put * (1 - u) * w
            H[i + 1, k + 1] += put * u * w
            v = np.sqrt(max(0.05, v * v - dh * 0.02))
            v = min(v, 4.0)
            water *= 0.975
            if h2 < 1:
                break


@njit(parallel=True, cache=True)
def light(H, cell, sun):
    """Sun reaching each spot, and how open it is to the sky."""
    n, m = H.shape
    S, A = np.ones((n, m)), np.ones((n, m))
    al = np.sqrt(sun[0] ** 2 + sun[2] ** 2)
    sx, sz, slope = sun[0] / al, sun[2] / al, sun[1] / al
    for i in prange(n):
        for k in range(m):
            h = H[i, k]
            worst = -1e9
            t = 1.0
            while t < 420:
                a, b = i + sx * t, k + sz * t
                if not (0 <= a < n - 1 and 0 <= b < m - 1):
                    break
                over = (H[int(a), int(b)] - h) / (t * cell)
                worst = max(worst, over)
                t *= 1.06
                t += 0.4
            S[i, k] = 1 - sstep(slope - 0.03, slope + 0.03, worst)
            o = 0.0
            for q in range(12):
                ax, az = np.cos(q * np.pi / 6), np.sin(q * np.pi / 6)
                hi = 0.0
                for t2 in (1.5, 3.0, 6.0, 12.0, 24.0, 48.0):
                    a, b = int(i + ax * t2), int(k + az * t2)
                    if 0 <= a < n and 0 <= b < m:
                        hi = max(hi, (H[a, b] - h) / (t2 * cell))
                o += 1 - hi / np.sqrt(1 + hi * hi)
            A[i, k] = o / 12
    return S, A


def grid_mesh(H, xs, zs, keep, hole):
    n, m = H.shape
    idx = np.arange(n * m).reshape(n, m)
    a, b, c, d = idx[:-1, :-1], idx[1:, :-1], idx[:-1, 1:], idx[1:, 1:]
    k = keep[:-1, :-1] | keep[1:, :-1] | keep[:-1, 1:] | keep[1:, 1:]
    k &= ~(hole[:-1, :-1] | hole[1:, :-1] | hole[:-1, 1:] | hole[1:, 1:])
    f = np.concatenate([np.stack([a[k], b[k], c[k]], 1), np.stack([b[k], d[k], c[k]], 1)])
    gx, gz = np.meshgrid(xs, zs, indexing="ij")
    v = np.stack([gx.ravel(), H.ravel(), gz.ravel()], 1).astype(np.float32)
    used, inv = np.unique(f, return_inverse=True)
    return v[used], inv.reshape(-1, 3).astype(np.int32)


if __name__ == "__main__":
    t = time.time()
    xs, zs = FX + CELL * np.arange(N), FZ + CELL * np.arange(N)
    raw = ground(xs, zs, LAND, RIVER, PEAKS)
    H = raw.copy()
    erode(H, 700000, 5)
    gx, gz = np.meshgrid(xs, zs, indexing="ij")
    near = np.maximum(np.abs(gx - 30) - 200, np.abs(gz) - 200)
    blend = np.clip((near - 90) / 250, 0, 1)
    H = raw * (1 - blend) + H * blend
    print("eroded", time.time() - t, H.max())
    S, A = light(H, CELL, SUN)
    # middle ring at 3.5 m so the neighbouring cliffs stay crisp
    mx, mz = np.arange(-480, 721, 3.5), np.arange(-700, 701, 3.5)
    M = ground(mx, mz, LAND, RIVER, PEAKS)
    q = np.meshgrid((mx - FX) / CELL, (mz - FZ) / CELL, indexing="ij")
    M += map_coordinates(H - raw, q, order=1)
    gmx, gmz = np.meshgrid(mx, mz, indexing="ij")
    hole = (gmx > X0 + 5) & (gmx < X1 - 5) & (gmz > Z0 + 5) & (gmz < Z1 - 5)
    mv, mf = grid_mesh(M, mx, mz, M > -9.5, hole)
    inner = (gx > mx[0] + 12) & (gx < mx[-1] - 12) & (gz > mz[0] + 12) & (gz < mz[-1] - 12)
    fv, ff = grid_mesh(H, xs, zs, H > -9, inner)
    mv, mf = fast_simplification.simplify(mv, mf, target_count=60000, agg=7)
    fv, ff = fast_simplification.simplify(fv, ff, target_count=110000, agg=7)
    print("meshes", len(mf), len(ff), time.time() - t)
    np.savez(os.path.join(CACHE, "far.npz"), mv=mv, mf=mf, fv=fv, ff=ff, H=H, S=S, A=A, M=M, mx=mx, mz=mz)
