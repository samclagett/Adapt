"""Bakes light into the coast, plants it, and writes the files the game loads."""
import json
import time
import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt, gaussian_filter, label, map_coordinates, zoom
from scipy.spatial import cKDTree
from common import *
from plants import FAR_KINDS, KINDS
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


if __name__ == "__main__":
    t0 = time.time()
    rng = np.random.default_rng(12)
    d = np.load(os.path.join(CACHE, "coast.npz"))
    v, f, D = d["v"].astype(float), d["f"], d["D"]
    far = np.load(os.path.join(CACHE, "far.npz"))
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
    easy = np.array([min(line_near(q[0], q[2], VALLEY[:, ::2])[0], line_near(q[0], q[2], UPLAND)[0]) for q in v])
    trod = np.maximum(trod, np.clip(1.15 - easy / 2.0, 0, 1) * .85 * (v[:, 0] > 30) * (n[:, 1] > .7))
    wet = np.maximum(np.clip(1 - np.hypot(v[:, 0] - 44, v[:, 2] + 38) / 15, 0, 1),
                     np.array([np.clip(1.4 - line_near(p[0], p[2], STREAM)[0] / 3, 0, 1) for p in v]) * (v[:, 1] < 7))
    col = np.stack([g[:, 0], g[:, 1] * 1.6, trod, wet], 1)

    # planting: scatter over the ground, then let slope, height and sky decide
    tri = v[f]
    area = np.linalg.norm(np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), axis=1) / 2
    pick = rng.choice(len(f), 260000, p=area / area.sum())
    r1, r2 = np.sqrt(rng.random((2, len(pick), 1)))[0], rng.random((len(pick), 1))
    p = tri[pick, 0] * (1 - r1) + tri[pick, 1] * r1 * (1 - r2) + tri[pick, 2] * r1 * r2
    near = cKDTree(v).query(p, workers=-1)[1]
    pn, pg = n[near], g[near]
    trail = np.array([min(line_near(a, b, TRAIL)[0], line_near(a, b, UPLAND)[0], line_near(a, b, VALLEY[:, ::2])[0]) for a, b in p[:, ::2]])
    per_m2 = len(pick) / area.sum()
    up, y = pn[:, 1], p[:, 1]
    path = np.array([line_near(a, b, route)[0] for a, b in p[:, ::2]])
    path = np.where(np.abs(y - np.interp([line_near(a, b, route)[1] for a, b in p[:, ::2]], np.arange(len(ROUTE)), ROUTE[:, 1])) < 4, path, 99)
    path = np.where((y > 48) | (np.abs(p[:, 2]) < 25) & (p[:, 0] > 28), np.minimum(path, trail * .8), path)
    water = np.array([min(line_near(a, b, RIVER)[0], 99) for a, b in p[:, ::2]])
    water = np.where(y > 42, water, 99)
    stream = np.where(y < 9, [line_near(a, b, STREAM)[0] for a, b in p[:, ::2]], 99)
    patch = np.array([vnoise(a / 16, .5, b / 16, 101) for a, b in p[:, ::2]])
    patch2 = np.array([vnoise(a / 9, .5, b / 9, 102) for a, b in p[:, ::2]])
    top = (y > 44) & (up > .8) & (pg[:, 0] > .3) & (water > 4.2)
    back = (y > 3.9) & (y < 14) & (up > .72) & (pg[:, 0] > .22) & (stream > 2)
    shelf = (y > 14) & (up > .66) & (pg[:, 0] > .2) & ~top
    walk = (p[:, 0] > -145) & (p[:, 0] < 212) & (np.abs(p[:, 2]) < 165)
    lot, left = rng.random(len(p)), np.ones(len(p), bool)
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
        if kind.startswith("tree"):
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
        m[:, 12], m[:, 13], m[:, 14], m[:, 15] = pg[k, 0], pg[k, 1] * 1.6, rng.random(len(k)), 1
        sets[kind] = np.concatenate([sets[kind], m]) if kind in sets else m

    grove = top & (path > 5) & (patch > -.1)
    plant("tree_a", grove & walk, .010, .8, 1.3, .1, 5.5)
    plant("tree_c", grove, .003, .75, 1.2, .1, 8)
    plant("tree_b", (top | shelf | (back & (y > 5.5))) & (path > 3.2) & (up > .75), .004, .7, 1.15, .2, 6)
    plant("bush", (top | shelf | back) & (path > 2.6), .028, .7, 1.7)
    plant("bush_bloom", (top | shelf) & (path > 2.2) & (patch2 > .1), .07, .6, 1.3)
    plant("aloe", (shelf | back | (top & (patch2 < -.25))) & (path > 1.8), .045, .8, 1.7)
    plant("flower_pink", (top | shelf) & walk & (path > 1.3) & (patch2 > .25), 1.1, .8, 1.3)
    plant("flower_sun", (top | shelf) & walk & (path > 1.3) & (patch2 < -.22), .9, .8, 1.4)
    plant("grass", (top | shelf) & walk & (path > 1.1), .85, .8, 1.5)
    plant("grass_gold", (back | (top & (patch > .2))) & walk & (path > 1.2), .7, .7, 1.4)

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
        if kind.startswith(("tree", "bush", "aloe")):
            kv, _, _, kf = KINDS[kind]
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
            "route": ROUTE.tolist(), "valley": VALLEY.tolist(), "upland": UPLAND.tolist(), "trail": TRAIL.tolist(), "routeOpen": eye[:, 0].round(3).tolist()}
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
        c4 = np.concatenate([kc, np.ones((len(kc), 1))], 1)
        shape = chunks("plant_" + kind, kv, kn, c4, kf, 1000, 500)
        if kind in FAR_KINDS:
            lv, ln, lc, lf = FAR_KINDS[kind]
            chunks("plant_" + kind + "_far", lv, ln, np.concatenate([lc, np.ones((len(lc), 1))], 1), lf, 1000, 500)
            meta["plants"][kind + "_far"] = {"verts": len(np.unique(lf)), "tris": len(lf)}
        m = sets[kind]
        cell = np.floor(m[:, 3] / 45).astype(int) * 1000 + np.floor(m[:, 11] / 45).astype(int)
        order = np.argsort(cell, kind="stable")
        _, counts = np.unique(cell, return_counts=True)
        write("set_" + kind + ".bin", m[order])
        meta["plants"][kind] = {"verts": shape[0]["verts"], "tris": shape[0]["tris"], "cells": counts.tolist()}
        print("   ", kind, len(m), "x", len(kf), "triangles")
    # water that runs: the river on top, the free fall, and the stream over the beach
    crest = tall.astype(float)

    def ribbon(line, surface, lift, step=2.0):
        seg = np.linalg.norm(np.diff(line, axis=0), axis=1)
        s = np.concatenate([[0], np.cumsum(seg)])
        u = np.arange(0, s[-1], step)
        x, z = np.interp(u, s, line[:, 0]), np.interp(u, s, line[:, 1])
        yy = np.array([surface(a, b) for a, b in zip(x, z)]) + lift
        yy = np.minimum.accumulate(gaussian_filter(yy, 1.5, mode="nearest"))
        return np.stack([x, yy, z], 1)

    def stream_y(line):
        under = np.array([max(bed[int(x - X0), int(z - Z0)], -0.5) for x, _, z in line]) + 0.28
        return gaussian_filter(under, 1.5, mode="nearest")

    def crest_at(x, z):
        if X0 <= x < X1 - 1 and Z0 <= z < Z1 - 1:
            return crest[int(x - X0), int(z - Z0)]
        return map_coordinates(far["M"], [[(x - far["mx"][0]) / 3.5], [(z - far["mz"][0]) / 3.5]], order=1)[0]

    river = ribbon(RIVER, crest_at, 0.9)
    lip = next(i for i, q in enumerate(river) if q[0] < 90 and crest_at(q[0] - 2, q[2]) < q[1] - 4)
    river = river[:lip + 1]
    river[:, 1] = np.maximum(river[:, 1], crest_at(river[-1, 0], river[-1, 2]) + .5)
    print("river lip", river[-1])
    stream = ribbon(STREAM, lambda x, z: 0.0, 0.0, 1.5)
    stream = stream[stream[:, 0] < 31]
    stream[:, 1] = np.minimum.accumulate(stream_y(stream))
    meta["river"], meta["stream"] = river.round(2).tolist(), stream.round(2).tolist()

    # a lighter copy of the reachable ground to stand on
    c3 = v[f].mean(1)
    walkable = (c3[:, 0] > -150) & (c3[:, 0] < 222) & (np.abs(c3[:, 2]) < 185) & (c3[:, 1] > -4)
    used, inv = np.unique(f[walkable], return_inverse=True)
    sv, sf = fast_simplification.simplify(v[used].astype(np.float32), inv.reshape(-1, 3).astype(np.int32), target_count=110000, agg=4)
    sn = normals(D, sv.astype(float))
    meta["ground"] = chunks("ground", sv, sn, np.zeros((len(sv), 4)), orient(sv, sn, sf), 70)
    json.dump(meta, open(os.path.join(OUT, "world.json"), "w"))
    print("done", time.time() - t0)
