"""Bakes light into the coast, plants it, and writes the files the game loads."""
import re
import json
import time
import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt, gaussian_filter, label, map_coordinates, zoom
from scipy.spatial import cKDTree
from common import *
from plants import DOT_KINDS, FAR_KINDS, FOREST, KINDS, LANDMARK
import plants
import fast_simplification

SW, SH = 2048, 1280


@njit(cache=True)
def at(D, x, y, z):
    x, y, z = x - X0, y - Y0, z - Z0
    if x < 0 or y < 0 or z < 0 or x >= D.shape[0] - 1 or y >= D.shape[1] - 1 or z >= D.shape[2] - 1:
        return -6.0
    i, j, k = int(x), int(y), int(z)
    u, v, w = x - i, y - j, z - k
    return ((D[i, j, k] * (1 - w) + D[i, j, k + 1] * w) * (1 - v) + (D[i, j + 1, k] * (1 - w) + D[i, j + 1, k + 1] * w) * v) * (1 - u) + \
           ((D[i + 1, j, k] * (1 - w) + D[i + 1, j, k + 1] * w) * (1 - v) + (D[i + 1, j + 1, k] * (1 - w) + D[i + 1, j + 1, k + 1] * w) * v) * u


@njit(cache=True)
def reach(D, x, y, z, dx, dy, dz, far):
    t = 1.2
    while t < far:
        d = at(D, x + dx * t, y + dy * t, z + dz * t)
        if d > 0:
            return t
        t += max(0.7, -d * 0.8)
    return -1.0


@njit(parallel=True, cache=True)
def normals(D, P):
    N = np.zeros_like(P)
    for i in prange(len(P)):
        x, y, z = P[i]
        a = b = c = 0.0
        for e in (0.8, 1.6):
            a += at(D, x - e, y, z) - at(D, x + e, y, z)
            b += at(D, x, y - e, z) - at(D, x, y + e, z)
            c += at(D, x, y, z - e) - at(D, x, y, z + e)
        m = np.sqrt(a * a + b * b + c * c) + 1e-9
        N[i, 0], N[i, 1], N[i, 2] = a / m, b / m, c / m
    return N


@njit(parallel=True, cache=True)
def gather(D, P, N, sun, rays):
    """Per point: open sky, and warm light bouncing off nearby sunlit rock."""
    out = np.zeros((len(P), 2))
    for i in prange(len(P)):
        x, y, z = P[i] + N[i] * 0.6
        nx, ny, nz = N[i]
        sky = warm = 0.0
        for r in range(rays):
            u, v = (r + 0.5) / rays, (r * 0.61803399 + hash3(i, 1, 1, 3)) % 1.0
            c, s, q = 1 - 2 * u, 2 * np.sqrt(u * (1 - u)), 6.2831853 * v
            dx, dy, dz = nx + s * np.cos(q) * 0.98, ny + c * 0.98, nz + s * np.sin(q) * 0.98
            m = np.sqrt(dx * dx + dy * dy + dz * dz) + 1e-9
            dx, dy, dz = dx / m, dy / m, dz / m
            t = reach(D, x, y, z, dx, dy, dz, 90.0)
            if t < 0:
                sky += (0.45 + 0.55 * max(0.0, dy)) if dy > -0.05 else 0.22
            else:
                hx, hy, hz = x + dx * (t - 1), y + dy * (t - 1), z + dz * (t - 1)
                if reach(D, hx, hy, hz, sun[0], sun[1], sun[2], 300.0) < 0:
                    warm += 1.0
        out[i, 0], out[i, 1] = sky / rays, warm / rays
    return out


@njit(cache=True)
def raster(Zb, A, B, C):
    h, w = Zb.shape
    for i in range(len(A)):
        ax, ay, az = A[i]
        bx, by, bz = B[i]
        cx, cy, cz = C[i]
        x0, x1 = max(0, int(min(ax, bx, cx))), min(w - 1, int(max(ax, bx, cx)) + 1)
        y0, y1 = max(0, int(min(ay, by, cy))), min(h - 1, int(max(ay, by, cy)) + 1)
        ar = (bx - ax) * (cy - ay) - (cx - ax) * (by - ay)
        if x0 > x1 or y0 > y1 or abs(ar) < 1e-9:
            continue
        for py in range(y0, y1 + 1):
            for px in range(x0, x1 + 1):
                qx, qy = px + 0.5, py + 0.5
                u = ((bx - qx) * (cy - qy) - (cx - qx) * (by - qy)) / ar
                v = ((cx - qx) * (ay - qy) - (ax - qx) * (cy - qy)) / ar
                if u >= 0 and v >= 0 and u + v <= 1:
                    d = u * az + v * bz + (1 - u - v) * cz
                    if d > Zb[py, px]:
                        Zb[py, px] = d


def chunks(name, v, n, c, f, size, shift=0.0):
    """Split a mesh by place so the game only draws what is in view."""
    mid = v[f].mean(1) + shift
    key = np.floor(mid[:, 0] / size).astype(int) * 1000 + np.floor(mid[:, 2] / size).astype(int)
    out, blob, off = [], [], 0
    for k in np.unique(key):
        used, inv = np.unique(f[key == k], return_inverse=True)
        parts = [(np.round(v[used] * 256) / 256).astype("<f4").tobytes(), (np.round(n[used] * 128) / 128).astype("<f4").tobytes(),
                 (np.clip(c[used], 0, 1) * 255 + .5).astype(np.uint8).tobytes(), inv.reshape(-1).astype("<i4").tobytes()]
        out.append({"off": off, "verts": len(used), "tris": len(inv.reshape(-1)) // 3})
        blob += parts
        off += sum(map(len, parts))
    pack(name + ".bin", b"".join(blob))
    print(f"  {name}: {len(out)} pieces, {len(f)} triangles, {off / 1e6:.1f} MB")
    return out


def orient(v, n, f):
    """Wind the faces clockwise as seen from outside. The mesh is already consistent, so one vote decides for all."""
    a, b, c = v[f[:, 0]], v[f[:, 1]], v[f[:, 2]]
    outward = (np.cross(b - a, c - a) * n[f].sum(1)).sum(1).sum() > 0
    return f[:, ::-1].copy() if outward else f.copy()


@njit(parallel=True, cache=True)
def bed_under(D, P, up):
    """Height of the ground below each point, looking down from a little above it. Points inside rock count as bank."""
    out = np.zeros(len(P))
    for i in prange(len(P)):
        x, y, z = P[i]
        y += up
        if at(D, x, y, z) > 0:
            out[i] = y
            continue
        t = 0.0
        while t < 90 and at(D, x, y - t, z) <= 0:
            t += 0.1
        out[i] = y - t + 0.05
    return out


def running(D, line, half, step, across, rocks):
    """Water as a sheet laid in its bed: how deep, how steep, how broken and how fast it is at every point."""
    seg = np.linalg.norm(np.diff(line, axis=0), axis=1)
    run = np.concatenate([[0], np.cumsum(seg)])
    u = np.arange(0, run[-1], step)
    c = np.stack([np.interp(u, run, line[:, k]) for k in range(3)], 1)
    c[:, 1] = np.minimum.accumulate(gaussian_filter(c[:, 1], .6, mode="nearest"))
    d = np.gradient(c, axis=0)
    flat = np.hypot(d[:, 0], d[:, 2]) + 1e-6
    side = np.stack([-d[:, 2] / flat, 0 * flat, d[:, 0] / flat], 1)
    steep = np.clip(-d[:, 1] / flat, 0, 3)
    pace = gaussian_filter(np.clip(.8 + 4.5 * np.sqrt(steep), .8, 7.5), 1.5, mode="nearest")
    when = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(c, axis=0), axis=1) / pace[1:])])  # seconds since the top
    o = np.arange(-half, half + .01, across)
    v = (c[:, None] + side[:, None] * o[None, :, None]).reshape(-1, 3)
    deep = v[:, 1] - bed_under(D, v, 1.6)
    rough = np.zeros(len(v))
    lat, down = np.tile(o, len(c)), np.repeat(u, len(o))
    for x, y, z, q in rocks:  # every rock parts the water and trails white behind it
        k = np.hypot(c[:, 0] - x, c[:, 2] - z).argmin()
        if np.hypot(c[k, 0] - x, c[k, 2] - z) > half + q or abs(c[k, 1] - y) > 3:
            continue
        l = (np.array([x, 0, z]) - c[k] * [1, 0, 1]) @ side[k]
        s = down - u[k]
        rough += np.exp(-((lat - l) / (q * 1.25)) ** 2) * np.where(s < 0, np.exp(-(s / (q * 1.1)) ** 2), np.exp(-s / (q * 4.5)))
    n, m = len(c), len(o)
    i = np.arange(n * m).reshape(n, m)
    a, b, e, g = (w.reshape(-1) for w in (i[:-1, :-1], i[:-1, 1:], i[1:, :-1], i[1:, 1:]))
    f = np.concatenate([np.stack([a, b, e], 1), np.stack([b, g, e], 1)])
    data = np.stack([np.clip(deep / 1.5, 0, 1), np.clip(np.repeat(steep, m) / 1.5, 0, 1), np.clip(rough, 0, 1), np.repeat(pace, m) / 8], 1)
    return v, np.stack([lat, np.repeat(when, m)], 1), data, f, c, pace


def sheet(parts):
    """Writes the running water: place, metres across and seconds downstream, then depth, slope, roughness and pace."""
    v, uv, c, f, k = [], [], [], [], 0
    for a, b, d, e in parts:
        e = e[(d[e, 0] > .002).any(1)]
        v.append(a); uv.append(b); c.append(d); f.append(e + k); k += len(a)
    v, uv, c, f = map(np.concatenate, (v, uv, c, f))
    used, f = np.unique(f, return_inverse=True)
    pack("water.bin", v[used].astype("<f4").tobytes() + uv[used].astype("<f4").tobytes() + (c[used] * 255 + .5).astype(np.uint8).tobytes() + f.reshape(-1).astype("<i4").tobytes())
    print("  water:", len(used), len(f.reshape(-1)) // 3)
    return {"verts": len(used), "tris": len(f.reshape(-1)) // 3}


# every trail through the low forest
LOW = [SHORE, GROVE, BROOK, SEAWARD, COVE]


if __name__ == "__main__":
    t0 = time.time()
    rng = np.random.default_rng(12)
    d = np.load(os.path.join(CACHE, "coast.npz"))
    v, f, D = d["v"].astype(float), d["f"], d["D"]
    far = np.load(os.path.join(CACHE, "far.npz"))
    bed_under(D, v[:1], 1.0)  # compile it before the name `at` is reused below
    n = normals(D, v)
    f = orient(v, n, f)
    g = gather(D, v, n, SUN, 72)
    print("light gathered", time.time() - t0)
    route = ROUTE[:, [0, 2]]
    dr = np.array([line_near(p[0], p[2], route) for p in v])
    ry = np.interp(dr[:, 1], np.arange(len(ROUTE)), ROUTE[:, 1])
    trod = np.clip(1.25 - dr[:, 0] / 2.4, 0, 1) * (np.abs(v[:, 1] - ry) < 2.5)
    head = np.array([line_near(q[0], q[2], TRAIL)[0] for q in v])
    trod = np.maximum(trod, np.clip(1.1 - head / 2.2, 0, 1) * .8 * (v[:, 1] > 48))
    easy = np.array([min(line_near(q[0], q[2], VALE)[0], line_near(q[0], q[2], UPLAND)[0]) for q in v])
    trod = np.maximum(trod, np.clip(1.15 - easy / 1.8, 0, 1) * .85 * (v[:, 0] > 30) * (n[:, 1] > .7))
    shore = np.array([min(line_near(q[0], q[2], w)[0] for w in LOW) for q in v])
    trod = np.maximum(trod, np.clip(1.15 - shore / 1.7, 0, 1) * .85 * (v[:, 1] > 1.8) * (v[:, 1] < 14))
    wet = np.maximum(np.clip(1 - np.hypot(v[:, 0] - 44, v[:, 2] + 38) / 15, 0, 1),
                     np.array([np.clip(1.4 - line_near(p[0], p[2], STREAM[:, ::2])[0] / 3, 0, 1) for p in v]) * (v[:, 1] < 7))
    dw = np.array([water_at(q[0], q[2], RIVER) if q[1] > 55 else (99, 0) for q in v])
    wet = np.maximum(wet, np.clip(1.5 - (dw[:, 0] - 3) / 3.0, 0, 1) * (np.abs(v[:, 1] - dw[:, 1]) < 2.4))
    col = np.stack([g[:, 0], g[:, 1] * 1.6, trod, wet], 1)

    # planting: scatter over the ground, then let slope, height and sky decide
    tri = v[f]
    area = np.linalg.norm(np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), axis=1) / 2
    pick = rng.choice(len(f), 420000, p=area / area.sum())
    r1, r2 = np.sqrt(rng.random((2, len(pick), 1)))[0], rng.random((len(pick), 1))
    p = tri[pick, 0] * (1 - r1) + tri[pick, 1] * r1 * (1 - r2) + tri[pick, 2] * r1 * r2
    near = cKDTree(v).query(p, workers=-1)[1]
    pn, pg = n[near], g[near]
    trail = np.array([min(line_near(a, b, TRAIL)[0], line_near(a, b, UPLAND)[0], line_near(a, b, VALE)[0]) for a, b in p[:, ::2]])
    per_m2 = len(pick) / area.sum()
    up, y = pn[:, 1], p[:, 1]
    path = np.array([line_near(a, b, route)[0] for a, b in p[:, ::2]])
    path = np.where(np.abs(y - np.interp([line_near(a, b, route)[1] for a, b in p[:, ::2]], np.arange(len(ROUTE)), ROUTE[:, 1])) < 4, path, 99)
    path = np.where((y > 48) | (np.abs(p[:, 2]) < 25) & (p[:, 0] > 28), np.minimum(path, trail), path)
    shore = np.array([min(line_near(a, b, w)[0] for w in LOW) for a, b in p[:, ::2]])
    path = np.where(y < 14, np.minimum(path, shore), path)
    water = np.array([min(line_near(a, b, RIVER[:, ::2])[0], 99) for a, b in p[:, ::2]])
    water = np.where(y > 42, water, 99)
    stream = np.where(y < 9, [line_near(a, b, STREAM[:, ::2])[0] for a, b in p[:, ::2]], 99)
    patch = np.array([vnoise(a / 16, .5, b / 16, 101) for a, b in p[:, ::2]])
    patch2 = np.array([vnoise(a / 9, .5, b / 9, 102) for a, b in p[:, ::2]])
    top = (y > 44) & (up > .8) & (pg[:, 0] > .3) & (water > 5.2)
    back = (y > 3.9) & (y < 14) & (up > .72) & (pg[:, 0] > .22) & (stream > 2)
    shelf = (y > 14) & (up > .66) & (pg[:, 0] > .2) & ~top
    walk = (p[:, 0] > -145) & (p[:, 0] < 212) & (np.abs(p[:, 2]) < 165)
    left = np.ones(len(p), bool)
    sets = {}

    def plant(kind, where, density, lo, hi, tilt=.25, gap=0.0):
        global left
        k = np.flatnonzero(where & left & (rng.random(len(p)) < density / per_m2))
        if gap:
            keep = []
            for i in k:
                if all((p[i, 0] - p[j, 0]) ** 2 + (p[i, 2] - p[j, 2]) ** 2 > gap * gap for j in keep):
                    keep.append(i)
            k = np.array(keep, int)
        left[k] = False
        s, q = rng.uniform(lo, hi, len(k)), rng.random(len(k)) * 6.283
        if kind.startswith("tree_"):
            q = rng.normal(size=len(k)) * .5 + .5  # crowns stream inland, away from the sea wind
        yy = np.array([0, 1.0, 0]) * (1 - tilt) + pn[k] * tilt
        yy /= np.linalg.norm(yy, axis=1, keepdims=True)
        xx = np.stack([np.cos(q), np.zeros(len(k)), np.sin(q)], 1)
        xx -= yy * (xx * yy).sum(1, keepdims=True)
        xx /= np.linalg.norm(xx, axis=1, keepdims=True)
        zz = np.cross(xx, yy)
        m = np.zeros((len(k), 16), "<f4")
        for a in range(3):
            m[:, a * 4], m[:, a * 4 + 1], m[:, a * 4 + 2], m[:, a * 4 + 3] = xx[:, a] * s, yy[:, a] * s, zz[:, a] * s, p[k, a]
        # the third number carries the area in its whole part and a pinch of chance in the rest
        m[:, 12], m[:, 13], m[:, 14], m[:, 15] = pg[k, 0], pg[k, 1] * 1.6, zone[k] + rng.random(len(k)) * .98, 1
        sets[kind] = np.concatenate([sets[kind], m]) if kind in sets else m

    # Old forest, as it stood before anyone cut it: closed wherever there is soil, open only on worn trails,
    # beside water, in a few glades, and where the sea wind keeps it low.
    glade = np.min([np.hypot(p[:, 0] - x, p[:, 2] - z) / q for x, z, q in GLADES], axis=0)
    glade = np.where((y > 14) & (y < 44) & (p[:, 2] < -28), 9, glade)
    low = (y > 3.0) & (y < 14) & (p[:, 0] > 4) & (np.abs(p[:, 2]) < 72) & (stream > 3.2) & (np.hypot(p[:, 0] - 2, p[:, 2] - 50) > 5)
    soil = (low | top | shelf) & (up > .68) & (pg[:, 0] > .12)
    lying = np.array([(float(a), float(b)) for a, b in re.findall(r'\["\w+", (-?[\d.]+), (-?[\d.]+), \d+, [\d.]+\]', open(os.path.join(HERE, "../game/life.gd")).read())])
    spot = cKDTree(lying).query(p[:, ::2], workers=-1)[0]  # never bury the things you can pick up
    inside = soil & (glade > 1)
    seen = inside & (path < 34)  # undergrowth is only drawn where a trail lets you see it
    edge = np.clip(1.4 - np.abs(path - 3.4) / 2.2, 0, 1)  # growth is thickest where the light of the trail reaches it

    left &= ~((p[:, 0] > 37) & (p[:, 0] < 58) & (np.abs(p[:, 2] + 7) < 9) & (y < 26))  # the narrows hold only the thorn jam
    zone = region(p[:, 0], y, p[:, 2])
    at = lambda *n: np.isin(zone, n)
    tide = np.abs(y - 1.55 - .22 * np.sin(p[:, 2] * .9)) < .13

    # the marks to steer by come first, and nothing may crowd them
    for kind, (x, h, z, turn, size) in LANDMARKS.items():
        d2 = np.where(y < h, np.hypot(p[:, 0] - x, p[:, 2] - z), 99)
        k = d2.argmin()
        c, q = np.cos(turn) * size, np.sin(turn) * size
        sets[kind] = np.array([[c, 0, q, x, 0, size, 0, y[k], -q, 0, c, z, .95, .1, 9.5, 1]], "<f4")
        left &= d2 > {"mother": 7.5, "flame": 4, "bleached": 3.5, "lone": 5, "whale": 8.5, "struck": 1.5}[kind]
    a, b = BRIDGE
    x = (b - a) / 28; zz = np.cross(x, [0, 1, 0]); zz /= np.linalg.norm(zz); yy = np.cross(zz, x / np.linalg.norm(x))
    sets["bridge"] = np.array([[x[0], yy[0], zz[0], a[0], x[1], yy[1], zz[1], a[1], x[2], yy[2], zz[2], a[2], .6, .2, 3.5, .5]], "<f4")

    # low wood behind the beach: wind-bent, dry, golden underfoot, sky between the crowns
    plant("milkwood", inside & at(1) & (path > 3.6) & (spot > 2.6), .10, .62, .95, .12, 5.2)
    plant("thicket_b", seen & at(1) & (path > 2.4) & (spot > 1.6), .10, .7, 1.2, .2, 1.8)
    plant("grass_gold", (y > 2.85) & (up > .72) & (pg[:, 0] > .28) & at(1) & walk & (path > 1.0) & (glade > .55), 1.3, .8, 1.6)
    plant("aloe", inside & at(1) & (path > 2.2) & (spot > 1.4), .02, .8, 1.3)
    # the falls: tree ferns over moss
    plant("giant_b", inside & at(2) & (path > 3.4) & (spot > 2.6) & (y > 3), .014, .8, 1.1, .06, 9)
    plant("treefern", inside & at(2) & (path > 2.4) & (spot > 1.4), .11, .7, 1.35, .08, 2.3)
    plant("fern", seen & at(2) & (path > 1.0) & (spot > .8), .95, .6, 1.4, .4, .6)
    # the lower valley: broad leaves shoulder to shoulder under a few giants
    plant("giant_b", inside & at(3) & (path > 3.2) & (spot > 2.4) & (y > 3), .016, .75, 1.1, .06, 9)
    plant("banana", inside & at(3) & (path > 3.8) & (spot > 2), .13, .8, 1.2, .1, 2.5)
    plant("thicket_a", seen & at(3) & (path > 2.7) & (edge > .2), .05, .7, 1.1, .15, 2.2)
    plant("fern", seen & at(3) & (path > 1.1) & (spot > .8), .30, .55, 1.1, .4, .8)
    # the upper valley: open steps, low sun, burning aloes
    plant("aloe", soil & at(4) & (path > 1.7), .20, .9, 1.55)
    plant("tree_b", inside & at(4) & (path > 3.4) & (up > .72), .007, .8, 1.2, .2, 8)
    plant("grass_gold", soil & at(4) & (path > 1.0), .9, .8, 1.6)
    plant("bush_bloom", soil & at(4) & (path > 2.0), .035, .7, 1.4)
    # the tall forest: columns far apart, a sea of ferns, long views between
    plant("giant_a", inside & at(5) & (path > 3.6) & (water > 7), .020, 1.0, 1.45, .04, 9.5)
    plant("fern", seen & at(5) & (path > 1.1), .55, .6, 1.3, .4, .75)
    plant("log", seen & at(5) & (path > 5.0) & (up > .86), .014, .9, 1.4, .75, 14)
    plant("sapling", seen & at(5) & (path > 2.2), .012, .8, 1.3, .05, 3)
    # round the meadow, and out on the headland where the wind combs everything
    plant("giant_b", inside & at(6) & (path > 3.4) & (water > 7), .030, .7, 1.0, .06, 7.5)
    plant("thicket_b", seen & at(6) & (path > 2.4), .06, .7, 1.2, .2, 1.8)
    plant("fern", seen & at(6) & (path > 1.1), .25, .55, 1.1, .4, .8)
    plant("tree_b", soil & at(7) & (path > 3.0) & (glade > .8), .016, .7, 1.1, .2, 6)
    plant("bush_bloom", soil & at(7) & (path > 1.8), .13, .7, 1.5)
    plant("aloe", soil & at(7) & (path > 1.8), .03, .8, 1.6)
    # the bone cove: open dune, gold grass combed inland, dark rock at the back
    cove = at(9) & (y > 2.6) & (y < 13)
    plant("grass_gold", cove & (up > .72) & (path > 1.1) & (spot > .5) & (patch2 > -.25), 1.0, .8, 1.7)
    plant("aloe", cove & (up > .7) & (y > 5) & (path > 1.8) & (spot > 1.2), .045, .8, 1.5)
    plant("milkwood", cove & (up > .72) & (y > 6) & (path > 3.6) & (spot > 2.6), .03, .5, .75, .12, 6)
    # along the river: ferns and moss lean over the banks
    bank = (y > 55) & (water > 5.4) & (water < 9) & (up > .6)
    plant("fern", bank & (path > 1.4), 1.0, .6, 1.2, .4, .7)
    plant("cobbles", (y > 55) & (water < 5.2) & (up > .5), 1.0, .8, 2.0, .7)
    plant("treefern", bank & (water > 5) & (path > 2.6), .06, .7, 1.1, .1, 3)
    # what you only ever see from across the bay
    plant("giant_a", inside & at(0, 8) & (path > 4) & (water > 7), .020, .72, 1.12, .05, 9.5)
    plant("giant_b", inside & at(0, 8) & (path > 4) & (water > 7), .030, .7, 1.15, .06, 8)
    plant("bush", soil & at(0, 8) & (path > 3), .012, .9, 2.0)
    plant("bush_bloom", shelf & at(0) & (path > 2.2), .03, .7, 1.4)
    plant("aloe", shelf & at(0) & (path > 1.8), .05, .8, 1.7)
    sunny = walk & (glade < 1.1) & (path > .9) & (y > 14)
    plant("flower_pink", sunny & at(6, 7) & (patch2 > -.05), 1.5, .8, 1.3)
    plant("flower_sun", ((sunny & at(6, 3)) | (soil & at(4) & (path > .9))) & (patch2 < -.05), 1.3, .8, 1.4)
    plant("grass", (sunny | (seen & (path < 3) & at(3, 6))) & (path > .9) & (y > 3), 1.2, .7, 1.4)

    # what the land itself drops: this is how you read where things are
    pool = np.hypot(p[:, 0] - 38, p[:, 2] + 38)
    plant("reed", (pool < 17) & (y > -.35) & (y < 3.6) & (p[:, 0] < 34) & (path > 1.0) & (spot > .7), 2.4, .8, 1.25, .05, .42)
    plant("cobbles", (stream < 4.6) & (y > .1) & (y < 4) & (p[:, 0] < 31) & (spot > .25), np.where(p[:, 0] > 5, 1.5, .5), .7, 1.5, .7)
    chalk = (y > 1.5) & (y < 10) & (up > .6) & (p[:, 0] > 36) & (p[:, 0] < 60) & (((p[:, 2] > 12) & (p[:, 2] < 27)) | ((p[:, 2] > 38) & (p[:, 2] < 46)))
    wall = cKDTree(v[(n[:, 1] < .35) & (v[:, 1] > 6) & (v[:, 1] < 14)]).query(p + [0, 3, 0], workers=-1)[0]
    plant("scree", chalk & (wall < 6.5) & (spot > .25), 2.4, .7, 1.7, .6)
    plant("driftlog", tide & (p[:, 0] > -45) & (p[:, 0] < 22) & (p[:, 2] > -8) & (p[:, 2] < 90) & (spot > .7), .16, .6, 1.2, .8, 6)
    plant("wrack", tide & (p[:, 0] > -60) & (p[:, 0] < 22) & (p[:, 2] > -8) & (p[:, 2] < 90) & (patch2 > -.1), .55, .8, 1.5, .8)

    # shell grit in drifts along the last tide, and cobbles jammed in the cracks of the reef
    on_reef = np.array([reef(a, b) for a, b in p[:, ::2]]) > .5
    plant("cobbles", on_reef & (y < .55) & (y > -.6), .22, .6, 1.3, .7)
    # boulders where water leaves them: rapids and banks above, a ring round the plunge pool, a few in the stream,
    # and black ones fallen from the shale at the back of the cove
    ways = [*LOW, UPLAND, TRAIL, VALE, route]
    rocks = []
    def drop(x, y, z, q, sink=.35):
        if min(line_near(x, z, w)[0] for w in ways) < q + 1.5 and not 5 < y < 60 or np.hypot(lying[:, 0] - x, lying[:, 1] - z).min() < q + .6:
            return
        g = bed_under(D, np.array([[x, y, z]], float), 2.0)[0]
        if abs(g - y) < 3.2:
            rocks.append((x, g + q * (.55 - sink), z, q))
    line = RIVER[(RIVER[:, 0] < 226) & (RIVER[:, 0] > 55)]
    for i in range(150):
        k = rng.integers(1, len(line) - 1); t = line[k + 1] - line[k - 1]; a = np.array([-t[2], 0, t[0]]) / (np.hypot(t[0], t[2]) + 1e-6)
        q = .35 + 1.25 * rng.random() ** 2.2; o = rng.choice([-1, 1]) * (rng.uniform(2.6, 4.6) if i % 4 else rng.uniform(0, 2.2)); w = line[k] + a * o
        drop(w[0], w[1], w[2], q)
    line = STREAM[(STREAM[:, 1] > .1) & (STREAM[:, 0] < 33)]
    for i in range(46):
        k = rng.integers(1, len(line) - 1); t = line[k + 1] - line[k - 1]; a = np.array([-t[2], 0, t[0]]) / np.hypot(t[0], t[2])
        w = line[k] + a * rng.choice([-1, 1]) * (rng.uniform(1.2, 2.6) if i % 3 else rng.uniform(0, 1)); drop(w[0], w[1], w[2], .16 + .4 * rng.random() ** 2)
    for i in range(60):
        a = rng.uniform(0, 6.283); q = .4 + 1.5 * rng.random() ** 2; w = rng.uniform(9.0, 12.5)
        if not 2.6 < a < 3.6:
            drop(38 + np.cos(a) * w, 1.5, -38 + np.sin(a) * w, q)
    for i in range(70):
        k = rng.integers(0, len(p)); 
        while not (zone[k] == 9 and y[k] > 5.5 and up[k] > .6): k = rng.integers(0, len(p))
        drop(p[k, 0], y[k], p[k, 2], .25 + 1.0 * rng.random() ** 2)
    rocks = np.array(rocks); q = rng.random(len(rocks)) * 6.283; m = np.zeros((len(rocks), 16), "<f4"); tip = rng.uniform(.75, 1.15, len(rocks))
    m[:, 0], m[:, 2], m[:, 5], m[:, 8], m[:, 10] = np.cos(q) * rocks[:, 3], np.sin(q) * rocks[:, 3], tip * rocks[:, 3], -np.sin(q) * rocks[:, 3], np.cos(q) * rocks[:, 3]
    m[:, 3], m[:, 7], m[:, 11] = rocks.T[:3]
    k = cKDTree(v).query(rocks[:, :3])[1]
    m[:, 12], m[:, 13], m[:, 14], m[:, 15] = g[k, 0], g[k, 1] * 1.6, rng.random(len(rocks)) * .98, .2
    sets["boulder"] = m
    away = cKDTree(rocks[:, [0, 2]])
    for kind in ("fern", "treefern", "reed", "cobbles", "grass_gold"):  # nothing grows through a rock
        far_off, k = away.query(sets[kind][:, [3, 11]]); sets[kind] = sets[kind][far_off > rocks[k, 3] * .8]

    # the canopy keeps the sky off whatever stands beneath it
    def spread(kinds, wide, size=(X1 - X0 + 1, Z1 - Z0 + 1)):
        a = np.zeros(size)
        for k in kinds:
            m = sets[k]
            np.add.at(a, (np.clip(np.round(m[:, 3] - X0).astype(int), 0, size[0] - 1), np.clip(np.round(m[:, 11] - Z0).astype(int), 0, size[1] - 1)), np.hypot(m[:, 0], np.hypot(m[:, 4], m[:, 8])) ** 2)
        return gaussian_filter(a, wide) * 6.283 * wide * wide

    def base(kinds):
        """Height of the ground those plants stand on, so that caves under the forest stay as they are."""
        m = np.concatenate([sets[k] for k in kinds])
        return cKDTree(m[:, [3, 11]]), m[:, 7]

    crowns = 1 - np.exp(-.55 * (spread(["giant_a", "giant_b"], 4.2) + spread(["milkwood"], 2.6) * .8))
    roots, floor = base(["giant_a", "giant_b", "milkwood"])

    def shaded(q):
        k = roots.query(q[:, ::2], workers=-1)[1]
        under = map_coordinates(crowns, [q[:, 0] - X0, q[:, 2] - Z0], order=1, mode="nearest") * (np.abs(q[:, 1] - floor[k]) < 9)
        return under

    dim = shaded(v)
    lush = np.isin(region(v[:, 0], v[:, 1], v[:, 2]), (2, 3)) & (v[:, 0] > 14)
    dim = np.maximum(dim, .72 * np.clip((v[:, 1] - 2.8) / 1.2, 0, 1) * lush * (n[:, 1] > .6))
    col[:, 0] *= 1 - .38 * dim
    col[:, 3] = .5 + .5 * col[:, 3] - .5 * dim * (1 - col[:, 3])  # above a half is wet, below it is forest floor
    for kind, m in sets.items():
        if kind in LANDMARK:
            continue
        if not kind.startswith(("giant", "milkwood", "tree_")):
            m[:, 15] = shaded(m[:, [3, 7, 11]])
            m[:, 12] *= 1 - .25 * m[:, 15]
        else:
            m[:, 15] = .35

    # what stops you, and what only slows you down
    solid_kinds = {"giant_a": (1.5, 9), "giant_b": (1.12, 9), "milkwood": (.5, 3), "treefern": (.2, 3), "banana": (.55, 2.2), "thicket_a": (.45, 2.2), "tree_b": (.36, 4), "flame": (.75, 5), "bleached": (.75, 6), "mother": (3.4, 9), "lone": (.9, 6), "struck": (.34, 2), "driftlog": (.5, .5)}
    solids = []
    for kind, (q, h) in solid_kinds.items():
        for m in sets[kind][:]:
            i = np.hypot(m[1], np.hypot(m[5], m[9]))
            solids.append((m[3], m[7], m[11], q * i, h * i))
    for m in sets["log"]:
        i = np.hypot(m[1], np.hypot(m[5], m[9]))
        for a in np.linspace(-4.2, 4.2, 9):
            solids.append((m[3] + m[0] * a, m[7] + m[4] * a, m[11] + m[8] * a, .55 * i, 1.2 * i))
    for x, h, z, q in rocks:
        if q > .45:
            solids.append((x, h - q * .7, z, q * .86, q * 1.25))
    m = sets["whale"][0]; tip = np.hypot(m[0], np.hypot(m[4], m[8]))
    for a, q, h in [(a, .5, 1.5) for a in np.arange(-9, 7.6, 1.0)] + [(a, .95, 1.5) for a in (8.2, 9.2, 10.2, 11.2)]:  # its spine and skull
        solids.append((m[3] + m[0] * a, m[7] - .4, m[11] + m[8] * a, q * tip, h * tip))
    for t in np.linspace(0, 1, 34):  # you can cross on the fallen giant
        q = BRIDGE[0] + (BRIDGE[1] - BRIDGE[0]) * t
        solids.append((q[0], q[1] - 1.2, q[2], 1.0 - .25 * t, 2.35 - .35 * t))
    m = sets["mother"][0]
    for i in range(0, 12, 2):  # its pillars
        r = (9 + 8 * ((i * 5) % 12) / 11) * .62
        solids.append((m[3] + np.cos(i * 2.4) * r, m[7], m[11] + np.sin(i * 2.4) * r, .3, 6))
    solids = np.array(solids, "<f4")
    near_way = np.array([min([line_near(q[0], q[2], w)[0] for w in (*LOW, VALE, UPLAND, TRAIL, route)]) for q in solids]) < 34
    write("solids.bin", solids[near_way])
    thick = np.clip(spread(["thicket_a", "thicket_b"], .8) * .5 + spread(["fern"], .6) * .12, 0, 1)
    stems, foot = base(["thicket_a", "thicket_b", "fern", "grass_gold", "aloe"])
    at = np.stack(np.meshgrid(np.arange(X0, X1 + 1), np.arange(Z0, Z1 + 1), indexing="ij"), -1).reshape(-1, 2)
    stem = stems.query(at, workers=-1)[1]
    dusk = np.clip((.72 - np.concatenate([sets[k][:, 12] for k in ("thicket_a", "thicket_b", "fern", "grass_gold", "aloe")])[stem]) / .4, 0, 1)
    dusk = np.maximum(crowns, gaussian_filter(dusk.reshape(crowns.shape), 3))  # how much your eyes open up here
    write("growth.bin", np.stack([thick.reshape(-1), foot[stem], dusk.reshape(-1)], 1).astype("<f4"))
    print("forest", time.time() - t0, len(solids[near_way]), "solid")

    # the sun's own view of the coast: whatever it sees first is lit, the rest is in shadow
    across = np.cross([0, 1, 0], SUN); across /= np.linalg.norm(across)
    rise = np.cross(SUN, across)
    corners = np.array([[x, yy, z] for x in (X0, X1) for yy in (-3, 143) for z in (Z0, Z1)], float)
    lo = [(corners @ a).min() for a in (across, rise, SUN)]
    hi = [(corners @ a).max() for a in (across, rise, SUN)]
    hi[2] += 40
    span = [b - a for a, b in zip(lo, hi)]
    Zb = np.zeros((SH, SW))

    def cast(verts, faces):
        q = np.stack([(verts @ across - lo[0]) / span[0] * SW, (verts @ rise - lo[1]) / span[1] * SH, (verts @ SUN - lo[2]) / span[2]], 1)
        raster(Zb, q[faces[:, 0]], q[faces[:, 1]], q[faces[:, 2]])

    cast(v, f)
    mv = far["mv"].astype(float)
    cast(mv, far["mf"])
    for kind, m in sets.items():
        if kind.startswith(("tree", "bush", "aloe") + FOREST + LANDMARK) and not kind.startswith(("fern", "cobbles", "scree", "reed", "boulder")):
            small = kind.startswith(("thicket", "banana", "treefern", "log", "sapling"))
            kv, _, _, kf = (FAR_KINDS if small else KINDS)[kind]
            if kind.startswith(("giant", "milkwood", "mother")):  # gaps in the crowns let the sun down in pieces
                leaf = KINDS[kind][2][kf[:, 0], 0] > .36
                kf = kf[~leaf | np.repeat(rng.random(len(kf) // 2 + 1) < .2, 2)[:len(kf)]]
            for row in m:
                cast(kv @ row[[0, 1, 2, 4, 5, 6, 8, 9, 10]].reshape(3, 3).T + row[[3, 7, 11]], kf)
    z16 = (np.clip(Zb, 0, 1) * 65535).astype(np.uint16)
    Image.fromarray(np.stack([z16 >> 8, z16 & 255, np.zeros_like(z16)], -1).astype(np.uint8)).save(os.path.join(OUT, "sunmap.img"), "PNG")
    print("sun map", time.time() - t0)

    # sea bed height, distance to shore, open sea, and height of the land for reflections
    solid = D > 0
    first = np.argmin(solid, axis=1)
    lower = np.maximum(first - 1, 0)
    a = np.take_along_axis(D, lower[:, None], 1)[:, 0]
    b = np.take_along_axis(D, np.minimum(first, D.shape[1] - 1)[:, None], 1)[:, 0]
    bed = Y0 + lower + a / np.maximum(a - b, 1e-3)
    tall = Y0 + D.shape[1] - 1 - np.argmax(solid[:, ::-1], axis=1)
    lab, _ = label(bed < 0)
    sea = lab == lab[0, 0]
    shore = distance_transform_edt(bed < 0)
    fine = [zoom(a, 2, order=3, mode="nearest", grid_mode=True) for a in (gaussian_filter(bed, .6), gaussian_filter(shore, 1))]
    # square-rooted so the first centimetres of water get the most precision
    px = np.stack([np.clip(.5 + .5 * np.sign(fine[0]) * np.sqrt(np.abs(fine[0]) / 14), 0, 1), np.clip(fine[1] / 40, 0, 1),
                   zoom(gaussian_filter(sea.astype(float), 2), 2, order=1), np.clip(zoom(tall, 2, order=0) / 150, 0, 1)], -1)
    px = np.clip(px, 0, 1)
    Image.fromarray((px.transpose(1, 0, 2) * 255 + .5).astype(np.uint8)).save(os.path.join(OUT, "seabed.img"), "PNG")

    # distant land: detail normals, sunlight and sky in one picture
    H, S, A = far["H"], far["S"], far["A"]
    gx, gz = np.gradient(H, 10.0)
    k = 1 / np.sqrt(1 + gx * gx + gz * gz)
    px = np.stack([-gx * k * .5 + .5, -gz * k * .5 + .5, S, A], -1)
    Image.fromarray((np.clip(px, 0, 1).transpose(1, 0, 2) * 255 + .5).astype(np.uint8)).save(os.path.join(OUT, "farmap.img"), "PNG")

    # how bright it is along the path, so eyes can adjust in the tunnels
    walk_eye = ROUTE + [0, 1.6, 0]
    eye = sum(gather(D, walk_eye, np.tile(np.array(q, float), (len(ROUTE), 1)), SUN, 48) for q in ([0, 1, 0], [1, 0, 0], [-1, 0, 0], [0, 0, 1], [0, 0, -1])) / 5
    eye = eye.sum(1, keepdims=True)

    meta = {"sun": SUN.tolist(), "across": across.tolist(), "rise": rise.tolist(), "sunLo": lo, "sunSpan": span,
            "sunSize": [SW, SH], "box": [X0, Z0, X1 - X0 + 1, Z1 - Z0 + 1], "farBox": [-4500 - 5.0, -5760 - 5.0, 11520.0],
            "route": ROUTE.tolist(), "valley": VALE.tolist(), "shore": SHORE.tolist(), "upland": UPLAND.tolist(), "trail": TRAIL.tolist(), "routeOpen": eye[:, 0].round(3).tolist()}
    meta["coast"] = chunks("coast", v, n, col, f, 60)
    for name, vk, fk, size in (("mid", "mv", "mf", 300), ("far", "fv", "ff", 2600)):
        fv, ff = far[vk].astype(float), far[fk]
        q = [(fv[:, 0] + 4500) / 10, (fv[:, 2] + 5760) / 10]
        fn = np.stack([map_coordinates(-gx * k, q, order=1), map_coordinates(k, q, order=1), map_coordinates(-gz * k, q, order=1)], 1)
        if name == "mid":
            m, mx, mz = far["M"], far["mx"], far["mz"]
            ax, az = np.gradient(m, 3.5)
            kk = 1 / np.sqrt(1 + ax * ax + az * az)
            q2 = [(fv[:, 0] - mx[0]) / 3.5, (fv[:, 2] - mz[0]) / 3.5]
            fn = np.stack([map_coordinates(-ax * kk, q2, order=1), map_coordinates(kk, q2, order=1), map_coordinates(-az * kk, q2, order=1)], 1)
        c = np.stack([map_coordinates(A, q, order=1), map_coordinates(S, q, order=1), np.zeros(len(fv)), np.zeros(len(fv))], 1)
        meta[name] = chunks(name, fv, fn, c, orient(fv, np.tile([0., 1, 0], (len(fv), 1)), ff), size)
    meta["plants"] = {}
    for kind, (kv, kn, kc, kf) in KINDS.items():
        if kind not in sets:
            continue
        c4 = np.concatenate([kc, np.ones((len(kc), 1))], 1)
        shape = chunks("plant_" + kind, kv, kn, c4, kf, 1000, 500)
        if kind in FAR_KINDS:
            lv, ln, lc, lf = FAR_KINDS[kind]
            chunks("plant_" + kind + "_far", lv, ln, np.concatenate([lc, np.ones((len(lc), 1))], 1), lf, 1000, 500)
            meta["plants"][kind + "_far"] = {"verts": len(np.unique(lf)), "tris": len(lf)}
        if kind in DOT_KINDS:
            lv, ln, lc, lf = DOT_KINDS[kind]
            chunks("plant_" + kind + "_dot", lv, ln, np.concatenate([lc, np.ones((len(lc), 1))], 1), lf, 1000, 500)
            meta["plants"][kind + "_dot"] = {"verts": len(np.unique(lf)), "tris": len(lf)}
        m = sets[kind]
        cell = 30 if kind.startswith(FOREST) else 45
        cell = np.floor(m[:, 3] / cell).astype(int) * 1000 + np.floor(m[:, 11] / cell).astype(int)
        order = np.argsort(cell, kind="stable")
        _, counts = np.unique(cell, return_counts=True)
        write("set_" + kind + ".bin", m[order])
        meta["plants"][kind] = {"verts": shape[0]["verts"], "tris": shape[0]["tris"], "cells": counts.tolist()}
        print("   ", kind, len(m), "x", len(kf), "triangles")
    # water that runs: the river on top, the free fall, the plunge pool and the stream over the beach
    top = RIVER[(RIVER[:, 0] < 229)]
    rv, ruv, rc, rf, rl, rp = running(D, top, 5.4, .7, .6, rocks)
    drop_at = next(i for i in range(len(rl)) if rl[i, 0] < 58 and rl[i, 1] - bed_under(D, rl[i:i + 1], 1.0)[0] > 2.0)
    m = len(rv) // len(rl)
    rf = rf[rf.max(1) < (drop_at + 1) * m]
    lip = rl[drop_at]
    rc[:, 2] = np.maximum(rc[:, 2], np.repeat(np.clip(1 - np.linalg.norm(rl - lip, axis=1) / 5, 0, 1) * .8, m))
    print("river lip", lip, rp[drop_at])
    pool_y = float(STREAM[0, 1])
    lands = float(np.sqrt(2 * (lip[1] - pool_y) / 9.8)); hit = np.array([lip[0] - 2.6 * lands, lip[2]])
    px, pz = np.meshgrid(np.arange(24, 60.1, .75), np.arange(-54, -21.9, .75), indexing="ij")
    pv = np.stack([px.ravel(), np.full(px.size, pool_y), pz.ravel()], 1)
    deep = pool_y - bed_under(D, pv, 1.0)
    deep[np.hypot(pv[:, 0] - 38, pv[:, 2] + 38) > 17] = -1
    i = np.arange(px.size).reshape(px.shape); a, b, e, h = (w.reshape(-1) for w in (i[:-1, :-1], i[1:, :-1], i[:-1, 1:], i[1:, 1:]))
    pf = np.concatenate([np.stack([a, b, e], 1), np.stack([b, h, e], 1)])
    pc = np.stack([np.clip(deep / 1.5, 0, 1), 0 * deep, np.clip(1.15 - np.hypot(pv[:, 0] - hit[0], pv[:, 2] - hit[1]) / 7.5, 0, 1), 0 * deep], 1)
    sv, suv, sc, sf, sl, sp = running(D, STREAM[(STREAM[:, 1] > .0) & (STREAM[:, 0] < 31.5)], 3.0, .45, .35, rocks)
    meta["water"] = sheet([(rv, ruv, rc, rf), (pv, pv[:, ::2], pc, pf), (sv, suv, sc, sf)])
    meta["river"], meta["stream"] = rl[:drop_at + 1:3].round(2).tolist(), sl[::3].round(2).tolist()
    meta["fall"] = {"lip": lip.round(3).tolist(), "pace": 2.6, "pool": pool_y, "hit": hit.round(2).tolist()}

    # the two things that close the ways up
    plants.Shape.far = 0
    ground_at = lambda x, z: float(bed_under(D, np.array([[x, 20.0, z]]), 0.0)[0])
    t = ROUTE[4, ::2] - ROUTE[3, ::2]; t = t / np.linalg.norm(t)
    vy = float(bed_under(D, VINES[None], 1.5)[0])
    meta["gates"] = {}
    for name, (kv, kn, kc, kf) in (("jam", plants.jam(61, ground_at)), ("vines", plants.curtain(62, np.array([VINES[0], vy, VINES[2]]), t))):
        near_v = cKDTree(v).query(kv[::50])[1]
        shape = chunks("gate_" + name, kv, kn, kc, kf, 4000, 2000)[0]
        meta["gates"][name] = {"verts": shape["verts"], "tris": shape["tris"], "sky": round(float(g[near_v, 0].mean()), 3), "warm": round(float(g[near_v, 1].mean()) * 1.6, 3)}
    meta["gates"]["jam"]["at"] = [JAM[0], ground_at(JAM[0], JAM[2]), JAM[2]]
    meta["gates"]["vines"].update({"at": [VINES[0], vy, VINES[2]], "along": t.tolist()})

    # a lighter copy of the reachable ground to stand on
    c3 = v[f].mean(1)
    walkable = (c3[:, 0] > -150) & (c3[:, 0] < 222) & (np.abs(c3[:, 2]) < 185) & (c3[:, 1] > -4)
    used, inv = np.unique(f[walkable], return_inverse=True)
    sv, sf = fast_simplification.simplify(v[used].astype(np.float32), inv.reshape(-1, 3).astype(np.int32), target_count=110000, agg=4)
    sn = normals(D, sv.astype(float))
    meta["ground"] = chunks("ground", sv, sn, np.zeros((len(sv), 4)), orient(sv, sn, sf), 70)
    json.dump(meta, open(os.path.join(OUT, "world.json"), "w"))
    print("done", time.time() - t0)
