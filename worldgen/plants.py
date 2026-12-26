"""Shapes of trees, bushes, grass and flowers. Each vertex: position, normal, colour (hue, leaf depth, sway)."""
import numpy as np


def _unit(v):
    return v / (np.linalg.norm(v, axis=-1, keepdims=True) + 1e-9)


class Shape:
    """far=True keeps a quarter of the leaves, each larger, for things seen from a distance."""
    far = False

    def __init__(self):
        self.v, self.n, self.c, self.f, self.k = [], [], [], [], 0

    def add(self, v, n, c, f):
        self.v.append(np.asarray(v, float)); self.n.append(np.asarray(n, float)); self.c.append(np.asarray(c, float))
        self.f.append(np.asarray(f) + self.k); self.k += len(v)

    def tube(self, pts, radii, sides=6, hue=0.0):
        pts = np.asarray(pts, float)
        rings, norms, cols, faces = [], [], [], []
        for i, p in enumerate(pts):
            t = _unit(pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)])
            a = _unit(np.cross(t, [0.31, 0.1, 0.94])); b = np.cross(t, a)
            for s in range(sides):
                q = 2 * np.pi * s / sides
                d = a * np.cos(q) + b * np.sin(q)
                rings.append(p + d * radii[i]); norms.append(d); cols.append([hue, 0.75, 0.02 * p[1]])
        for i in range(len(pts) - 1):
            for s in range(sides):
                a, b = i * sides + s, i * sides + (s + 1) % sides
                faces += [[a, b, a + sides], [b, b + sides, a + sides]]
        self.add(rings, norms, cols, faces)

    def leaves(self, rng, centre, radius, count, size, hue, middle, depth_scale):
        """A cloud of leaf blades lit as one soft mass."""
        if Shape.far:
            count, size = max(4, count // 5), size * 2.0
        d = _unit(rng.normal(size=(count, 3)))
        p = centre + d * radius * rng.random((count, 1)) ** 0.45
        soft = _unit(_unit(p - middle) * 0.9 + d * 0.6 + [0, 0.25, 0])
        a = _unit(rng.normal(size=(count, 3)) * [1, 0.45, 1]); b = _unit(np.cross(a, soft + rng.normal(size=(count, 3)) * 0.5))
        s = size * rng.uniform(0.7, 1.3, (count, 1))
        v = np.stack([p - a * s, p + b * s * 0.42, p + a * s, p - b * s * 0.42], 1).reshape(-1, 3)
        depth = np.clip(np.linalg.norm((p - middle) / depth_scale, axis=1) * 0.75 + 0.25 * d[:, 1] + 0.1, 0.12, 1)
        c = np.stack([np.clip(hue + rng.normal(size=count) * 0.05, 0, 1), depth, np.full(count, 0.35)], 1)
        i = np.arange(count)[:, None] * 4
        self.add(v, np.repeat(soft, 4, 0), np.repeat(c, 4, 0), np.concatenate([i + [0, 1, 2], i + [0, 2, 3]]))

    def done(self):
        return [np.concatenate(x) for x in (self.v, self.n, self.c, self.f)]


def tree(seed, height, spread, lean):
    """An umbrella-crowned tree pushed over by the sea wind."""
    rng, s = np.random.default_rng(seed), Shape()
    fork = np.array([lean * 0.45, height * 0.5, 0.2])
    s.tube([[0, -0.5, 0], [lean * 0.08, height * 0.2, 0.1], [lean * 0.25, height * 0.38, 0], fork], [.34, .25, .2, .17])
    mid = np.array([lean, height * 0.86, 0])
    for i in range(6):
        q = 2 * np.pi * (i + rng.random() * .6) / 6
        end = np.array([lean + np.cos(q) * spread * .68, height * rng.uniform(.82, .94), np.sin(q) * spread * .68])
        s.tube([fork, fork * .45 + end * .55 - [0, height * .05, 0], end], [.13, .08, .03], 4)
        for _ in range(3):
            o = end + rng.normal(size=3) * [spread * .27, height * .03, spread * .27]
            s.leaves(rng, o, np.array([spread * .34, height * .075, spread * .34]), 52, .21, .32, mid, np.array([spread, height * .16, spread]))
    s.leaves(rng, mid + [0, height * .06, 0], np.array([spread * .55, height * .08, spread * .55]), 130, .22, .34, mid, np.array([spread, height * .16, spread]))
    return s.done()


def bush(seed, flowers):
    rng, s = np.random.default_rng(seed), Shape()
    for _ in range(4):
        o = rng.normal(size=3) * [.42, .1, .42] + [0, .45, 0]
        s.leaves(rng, o, np.array([.55, .42, .55]), 46, .115, .42, np.array([0, .1, 0]), np.array([1., .9, 1.]))
    if flowers:
        s.leaves(rng, np.array([0, .55, 0]), np.array([.95, .55, .95]), 40, .07, .92, np.array([0, .1, 0]), np.array([.7, .6, .7]))
    return s.done()


def aloe(seed):
    """Fat leaves in a rosette and tall burning-red flower spikes."""
    rng, s = np.random.default_rng(seed), Shape()
    for i in range(18):
        q, up = i * 2.4, 0.35 + 0.5 * i / 18
        d, side = np.array([np.cos(q), 0, np.sin(q)]), np.array([-np.sin(q), 0, np.cos(q)])
        L = rng.uniform(.75, 1.05)
        p0, p1, p2 = d * .08, d * L * .5 + [0, L * up * .75, 0], d * L * .85 + [0, L * up * 1.25, 0]
        n = _unit(np.array([-d[0] * up, 1, -d[2] * up]))
        s.add([p0 - side * .09, p0 + side * .09, p1 - side * .07, p1 + side * .07, p2], [n] * 5,
              [[.55, .35, 0], [.55, .35, 0], [.55, .8, .02], [.55, .8, .02], [.62, 1, .05]], [[0, 1, 2], [1, 3, 2], [2, 3, 4]])
    for i in range(3):
        x, z, h = rng.normal() * .16, rng.normal() * .16, rng.uniform(1.4, 1.9)
        s.tube([[x * .3, .2, z * .3], [x, h * .7, z]], [.025, .02], 3, .5)
        s.tube([[x, h * .68, z], [x, h * .78, z], [x, h * .92, z], [x, h, z]], [.03, .085, .06, .01], 5, .98)
    return s.done()


def tuft(seed, blades, height, width, hue, heads=None):
    rng, s = np.random.default_rng(seed), Shape()
    for _ in range(blades):
        q, h = rng.random() * 6.28, height * rng.uniform(.55, 1.1)
        o = np.array([rng.normal() * .16, 0, rng.normal() * .16])
        d, side = np.array([np.cos(q), 0, np.sin(q)]), np.array([-np.sin(q), 0, np.cos(q)]) * width
        lean = h * rng.uniform(.15, .55)
        p1, p2 = o + d * lean * .35 + [0, h * .55, 0], o + d * lean + [0, h, 0]
        s.add([o - side - [0, .08, 0], o + side - [0, .08, 0], p1 - side * .7, p1 + side * .7, p2], [[0, 1, 0]] * 5,
              [[hue, .25, 0], [hue, .25, 0], [hue, .7, .35], [hue, .7, .35], [hue + .04, 1, 1]], [[0, 1, 2], [1, 3, 2], [2, 3, 4]])
        if heads is not None and rng.random() < .75:
            r = .055
            ring = [p2 + [np.cos(a) * r, .012, np.sin(a) * r] for a in np.arange(5) * 1.2566]
            s.add([p2] + ring, [[0, 1, 0]] * 6, [[heads, .7, 1]] + [[heads, 1, 1]] * 5, [[0, i + 1, (i + 1) % 5 + 1] for i in range(5)])
    return s.done()


def kinds():
    return {
        "tree_a": tree(1, 7.5, 4.4, 1.6), "tree_b": tree(2, 5.6, 3.8, 2.4), "tree_c": tree(3, 9.5, 5.2, 1.0),
        "bush": bush(4, False), "bush_bloom": bush(5, True), "aloe": aloe(6),
        "grass": tuft(7, 8, .62, .022, .28), "grass_gold": tuft(8, 9, .95, .017, .14),
        "flower_pink": tuft(9, 6, .5, .012, .3, .90), "flower_sun": tuft(10, 6, .42, .012, .3, .84),
    }


KINDS = kinds()
Shape.far = True
FAR_KINDS = {k: s for k, s in kinds().items() if k.startswith(("tree", "bush"))}
