"""Carves the walkable coast as a solid volume, then turns it into a mesh. Writes cache/coast.npz."""
import time
import numpy as np
import fast_simplification
from skimage.measure import marching_cubes
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from common import *

# x, z, radius, height, lean
STACKS = np.array([(-112, -30, 13, 66, .10), (-88, -58, 8, 38, .05), (-140, 14, 9, 46, -.06), (-64, 40, 5.5, 21, .12),
                   (-150, -78, 11, 54, .05), (-58, -48, 4, 13, 0), (-142, 84, 8, 34, .1),
                   (181, -8, 3.4, 76, 0), (182, 9.5, 3.2, 73, 0),
                   (28, 72, 8.5, 25, 0), (17.5, 74.5, 5.2, 12, .06),
                   (-22, 13, 6.2, 25, .06), (-33, 2, 3.6, 14, -.05), (-15, 1, 2.6, 7, 0), (-34, 70, 4.6, 17, .08)], float)  # stone gate at the head of the valley, then the spur between the coves,
# then the towers left standing on the open sand and at the end of the reef
_r = np.random.default_rng(7)
BOULDERS = np.array([(_r.uniform(-52, 38), _r.uniform(-62, 60), 0.7 + 3.4 * _r.random() ** 3) for _ in range(46)])
BOULDERS = BOULDERS[np.hypot(BOULDERS[:, 0] - 0, BOULDERS[:, 1] - 48) > 7]
BOULDERS = BOULDERS[(BOULDERS[:, 0] > 8) | (BOULDERS[:, 2] > 1.7)]  # out on the sand only the big ones still show  # clear sand where you wake
ARCH = np.array([-91.0, 58.0])


@njit(cache=True)
def strata(y, x, z):
    """How far each rock bed sticks out: hard beds make ledges, soft beds are eaten back."""
    v = y + 3.0 * vnoise(x / 60, 0.5, z / 60, 41) + 0.05 * x
    f = v / 7.5
    i = np.floor(f)
    u = f - i
    a, b = hash3(int(i), 3, 5, 1), hash3(int(i) + 1, 3, 5, 1)
    big = a + (b - a) * sstep(0.78, 1.0, u)
    f2 = v / 2.1
    j = np.floor(f2)
    c, e = hash3(int(j), 9, 2, 1), hash3(int(j) + 1, 9, 2, 1)
    return 4.2 * (big - 0.5) + 1.3 * (c + (e - c) * sstep(0.7, 1.0, f2 - j) - 0.5)


@njit(cache=True)
def joints(x, y, z):
    """Vertical cracks and buttresses."""
    r = ridged(x / 26, y / 150, z / 26, 4, 51)
    chips = ridged(x / 11, y / 8, z / 11, 3, 53)
    return 8.5 * (r - 0.55) + 1.6 * vnoise(x / 4.5, y / 11, z / 4.5, 52) - 3.4 * (chips - 0.45)


@njit(cache=True)
def ell(x, y, z, cx, cy, cz, rx, ry, rz):
    q = np.sqrt(((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 + ((z - cz) / rz) ** 2)
    return (1 - q) * min(rx, min(ry, rz))


@njit(parallel=True, cache=True)
def carve(X, Y, Z, land, route, river, stream, stacks, boulders, arch, sun):
    D = np.zeros((len(X), len(Y), len(Z)), np.float32)
    flat = route[:, ::2].copy()
    al = np.sqrt(sun[0] ** 2 + sun[2] ** 2)
    hx, hz = sun[0] / al, sun[2] / al
    for i in prange(len(X)):
        x = X[i]
        for k in range(len(Z)):
            z = Z[k]
            s = warp_dist(x, z, land)
            top, low = plateau(x, z, s), low_ground(x, z, s)
            edge = rim_wall(x, z)
            top = channel(top + edge, x, z, river, 3.0, 0.6, 1.3, 9.0)
            vy, vside, vd = valley(x, z, top)
            top = min(top, vy + (0.9 + 2.6 * narrows(x) + 1.1 * sstep(105, 130, x) * (1 - sstep(174, 190, x)) + 1.5 * sstep(5, 13, z) * sstep(60, 70, x)) * vside + 0.10 * vside * vside)
            if x < 62:  # where it meets the beach the valley spills out as a grassy fan
                low = max(low, min(vy, 24.0) - 0.62 * vside)
            dw, wh = water_at(x, z, river)
            pool = np.sqrt((x - 38) ** 2 + (z + 38) ** 2)
            if pool < 17:  # a rim that keeps the pool in
                low = max(low, 1.9 - 0.4 * sstep(13, 17, pool))
            ds, wy = water_at(x, z, stream)
            if wy > -0.5 and x < 36:
                low = channel(low, x, z, stream, 1.5, 0.45, 0.35, 4.0)
            low -= 5.0 * (1 - sstep(3, 11, pool))
            sink = np.sqrt((x - 86) ** 2 + (z - 34) ** 2)
            rd, ra = line_near(x, z, flat)
            if 5.75 < ra < 6.9:  # here the route simply crosses the valley floor
                rd = 99.0
            ri = min(int(ra), len(route) - 2)
            ry = route[ri, 1] + (route[ri + 1, 1] - route[ri, 1]) * (ra - ri)
            wob = 0.9 * vnoise(x / 5, 1.5, z / 5, 61)
            tunnel = 3.0 <= ra <= 5.4
            open_sky = ra > 16.6
            fx, fz = x - arch[0], z - arch[1]
            across, along = fx * hx + fz * hz, -fx * hz + fz * hx
            for j in range(len(Y)):
                y = Y[j]
                st, jo = strata(y, x, z), joints(x, y, z)
                d = min(s + 0.3 * edge - 0.13 * max(y, 0.0) + st + jo + 1.5, top - y)  # the scarp stands out to the very brink
                d = max(d, low - y)
                for q in range(len(stacks)):
                    cx, cz, r, h, lean = stacks[q]
                    dist = np.sqrt((x - cx - lean * y) ** 2 + (z - cz) ** 2)
                    if dist < r + 14:
                        w = r * (1.06 - 0.42 * max(0.0, y) / h) - 2.2 * np.exp(-((y - 2) / 3.0) ** 2)
                        d = max(d, min(w - dist + 0.62 * st + 0.42 * jo, h + 4 * vnoise(x / 6, 0.5, z / 6, 62) - y))
                if abs(along) < 64 and abs(across) < 34:
                    tall = 88 - 0.011 * along * along + 5 * vnoise(x / 9, .5, z / 9, 63)
                    fin = 12.5 - 0.055 * max(y, 0.0) - abs(across) + 0.7 * st + 0.45 * jo
                    fin = min(fin, 47 - abs(along) + 0.6 * st, tall - y)
                    hole = (np.sqrt((along / 21) ** 2 + (max(y + 4, 0.0) / 61) ** 2) - 1) * 21 + 0.45 * st + 0.3 * jo
                    d = max(d, min(fin, hole))
                # sea cave: mouth, hall, and a sinkhole open to the sky
                if 20 < x < 125 and -5 < z < 75:
                    n = 2.2 * fbm(x / 9, y / 7, z / 9, 3, 64)
                    c = max(ell(x, y, z, 46, 5, 34, 24, 14, 10), ell(x, y, z, 80, 11, 36, 27, 22, 22))
                    c = max(c, min(5.5 + 0.0045 * max(0.0, y - 30) ** 2 - sink, y - 18.0))
                    fl = 2.6 + 0.8 * vnoise(x / 6, .5, z / 6, 65) - 6.0 * np.exp(-((x - 83) ** 2 + (z - 33) ** 2) / 120)
                    door = low_ground(x, z, min(s, -9.0))
                    fl = door + (fl - door) * sstep(44, 66, x)
                    d = min(d, -(c + n))
                    if x > 20 and y < 9:
                        d = max(d, min(fl - y, c + 14))
                if x < 66 and dw < 12 and y < wh + 3:  # the hard bed the river leaves the cliff from
                    d = max(d, min(6.0 - dw + 0.3 * jo, min(top - y, min(y - wh + 9 + 0.5 * jo, x - 50.5 + 0.25 * st))))
                # hollow behind the waterfall so the water falls free
                d = min(d, -(ell(x, y, z, 45, 25, -38, 11, 31, 11) + 0.4 * st))
                # the walking ledge: solid under your feet, clear above your head
                half = 2.5 + wob
                if rd < 9 and ra > 0.02:
                    under = min(half + 0.8 - rd - 0.34 * max(0.0, ry - y - 1.0), ry - y)
                    d = max(d, min(under, y - ry + 11.0))
                    roof = ry + (60.0 if open_sky else 5.2 + 0.5 * wob)
                    room = half if not tunnel else 2.7 + 0.5 * wob
                    lift = max(0.0, y - ry - 2.5)
                    clear = min(room - rd - (0.35 * lift if not open_sky else -0.22 * lift), min(y - ry, roof - y))
                    d = min(d, -clear)
                # the lookout: a blade of rock hanging over the sea
                lx, lz = (x + 128) / 22, (z + 121) / (6.5 - 0.05 * (-108 - x))
                d = max(d, min((1 - np.sqrt(lx * lx + lz * lz)) * 6, 68.5 + 0.05 * (-108 - x) - y,
                               y - 58 - 0.36 * (-108 - x)) + 0.3 * st)
                for q in range(len(boulders)):
                    bx, bz, br = boulders[q]
                    if abs(x - bx) < br * 2 and abs(z - bz) < br * 2 and ds > br + 1.5:
                        by = low + br * 0.25
                        bd = np.sqrt((x - bx) ** 2 + 1.7 * (y - by) ** 2 + (z - bz) ** 2)
                        d = max(d, br - bd + 0.45 * br * vnoise(x / br, y / br, z / br, 70 + q))
                if y < Y[0] + 1:
                    d = max(d, 1.0)
                D[i, j, k] = min(max(d, -6.0), 6.0)
    return D


if __name__ == "__main__":
    t = time.time()
    X, Y, Z = np.arange(X0, X1 + 1.0), np.arange(Y0, Y1 + 1.0), np.arange(Z0, Z1 + 1.0)
    D = carve(X, Y, Z, LAND, ROUTE, RIVER, STREAM, STACKS, BOULDERS, ARCH, SUN)
    print("carved", time.time() - t)
    v, f, _, _ = marching_cubes(D, 0.0)
    v = v + np.array([X0, Y0, Z0])
    print("mesh", len(v), len(f), time.time() - t)
    # drop crumbs that ended up floating free of the land
    part, label = connected_components(coo_matrix((np.ones(len(f)), (f[:, 0], f[:, 1])), (len(v), len(v))), directed=False)
    f = f[np.bincount(label)[label[f[:, 0]]] > 1500]
    f = f[(v[f][:, :, 1].max(1) > -13.4)]
    v2, f2 = fast_simplification.simplify(v.astype(np.float32), f.astype(np.int32), target_count=330000, agg=4)
    print("simplified", len(v2), len(f2), time.time() - t)
    np.savez(os.path.join(CACHE, "coast.npz"), v=v2, f=f2, D=D)
