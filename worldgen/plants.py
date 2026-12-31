"""Shapes of trees, bushes, grass and flowers. Each vertex: position, normal, colour (hue, leaf depth, sway)."""
import numpy as np


def _unit(v):
    return v / (np.linalg.norm(v, axis=-1, keepdims=True) + 1e-9)


class Shape:
    """far keeps one leaf in that many, each larger, for things seen from a distance. 0 keeps them all."""
    far = 0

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
            count, size = max(4, count // Shape.far), size * (2.0 if Shape.far < 10 else 3.3)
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


def tree(seed, height, spread, lean, leaf=.21, many=1):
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
            s.leaves(rng, o, np.array([spread * .34, height * .075, spread * .34]), 52 * many, leaf, .32, mid, np.array([spread, height * .16, spread]))
    s.leaves(rng, mid + [0, height * .06, 0], np.array([spread * .55, height * .08, spread * .55]), 130 * many, leaf, .34, mid, np.array([spread, height * .16, spread]))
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
        s.tube([[x, h * .60, z], [x, h * .72, z], [x, h * .92, z], [x, h, z]], [.03, .052, .042, .01], 5, .98)
    return s.done()


def tuft(seed, blades, height, width, hue, heads=None):
    rng, s = np.random.default_rng(seed), Shape()
    if Shape.far:
        blades, width = max(3, blades // 2), width * 1.7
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


def leafage(s, rng, centre, radius, count, size, hue, middle, depth_scale, wide=.42, droop=.0, spread=.05):
    """Leaves folded along the spine, so each one catches the light twice."""
    if Shape.far:
        count, size = max(3, count // Shape.far), size * (2.3 if Shape.far < 10 else 4.6)
    d = _unit(rng.normal(size=(count, 3)))
    p = centre + d * radius * rng.random((count, 1)) ** .4
    out = _unit(p - middle)
    a = _unit(out * .7 + rng.normal(size=(count, 3)) * [.7, .4, .7] - [0, droop, 0])
    b = _unit(np.cross(a, out + rng.normal(size=(count, 3)) * .6))
    up = _unit(np.cross(b, a)); up *= np.sign((up * (out + [0, .6, 0])).sum(1, keepdims=True) + 1e-6)
    z = size * rng.uniform(.65, 1.35, (count, 1))
    base, tip, l, r = p - a * z * .5, p + a * z - up * z * .18, p + b * z * wide + up * z * .16, p - b * z * wide + up * z * .16
    soft = out * .55 + [0, .3, 0]
    nl, nr = _unit(soft + up * .7 - b * .45), _unit(soft + up * .7 + b * .45)
    v = np.stack([base, l, tip, base, tip, r], 1).reshape(-1, 3)
    n = np.stack([nl, nl, nl, nr, nr, nr], 1).reshape(-1, 3)
    depth = np.clip(np.linalg.norm((p - middle) / depth_scale, axis=1) * .8 + .22 * d[:, 1] + .05, .14, 1)
    c = np.stack([np.clip(hue + rng.normal(size=count) * spread * .4, .362, .468) if hue > .36 else np.full(count, hue), depth, np.full(count, .30)], 1)
    k = np.arange(count)[:, None] * 6
    s.add(v, n, np.repeat(c, 6, 0), np.concatenate([k + [0, 1, 2], k + [3, 4, 5]]))


BARK, BEARD, FERN, DEEP = .07, .093, .38, .43


def giant(seed, height, girth, spread):
    """A tree that has stood for a thousand years: flared roots, moss, creepers, beards of lichen."""
    rng, s, far = np.random.default_rng(seed), Shape(), Shape.far
    sides = 14 if not far else 7 if far < 10 else 4
    bend = rng.normal(size=2) * height * .035
    y = np.array([-1.2, 0, .5, 1.2, 2.4, 4.5, 8, 13, height * .66, height * .86]) if not far else np.array([-1, .4, 2, 8, height * .8])
    pts = np.stack([bend[0] * (y / height) ** 2, y, bend[1] * (y / height) ** 2], 1)
    flare = 1 + 1.15 * np.exp(-np.maximum(y, 0) / 1.0)
    rad = girth * (1 - .72 * np.clip(y / height, 0, 1) ** 1.1)
    first = len(s.v); s.tube(pts, rad, sides, BARK)
    # buttresses: the foot of the trunk swells into fins
    v = s.v[first]; q = np.arctan2(v[:, 2], v[:, 0]); fin = (np.maximum(np.cos(q * 2.5 + seed), 0) ** 2 * 1.5 + .25)
    v[:, [0, 2]] *= (1 + (np.repeat(flare, sides) - 1) * fin)[:, None]
    mid = pts[-1] * [1, 1, 1] - [0, height * .06, 0]
    boughs = 9 if far < 10 else 6
    for i in range(boughs):
        a, t = 2.4 * i + rng.random(), .52 + .42 * i / boughs
        o = np.array([np.interp(t * height, y, pts[:, k]) for k in range(3)])
        reach = spread * (1.05 - .55 * (t - .5) * 1.6) * rng.uniform(.8, 1.15)
        e = o + [np.cos(a) * reach, height * rng.uniform(.05, .13), np.sin(a) * reach]
        if far < 10:
            s.tube([o, o * .5 + e * .5 + [0, height * .025, 0], e], [girth * .30, girth * .17, .05], 5 if not far else 3, BARK)
        puffs = 3 if far < 10 else 1
        for k in range(puffs):
            c = o + (e - o) * (.55 + .5 * k / puffs) + rng.normal(size=3) * [.8, .5, .8]
            leafage(s, rng, c, np.array([spread * .40, height * .060, spread * .40]), 64, .50, DEEP, mid, np.array([spread * 1.1, height * .30, spread * 1.1]))
        if not far or far < 10:  # beards of lichen hang from the boughs
            for _ in range(5 if not far else 2):
                p = o + (e - o) * rng.uniform(.35, .95); h, w = rng.uniform(.8, 2.4), .10 * (1 if not far else 2)
                u = np.array([np.cos(a + 1.5), 0, np.sin(a + 1.5)]) * w
                s.add([p - u, p + u, p - [0, h * .6, 0] - u * .6, p - [0, h * .6, 0] + u * .6, p - [0, h, 0]], [[np.cos(a), .2, np.sin(a)]] * 5,
                      [[BEARD, .7, .0], [BEARD, .7, .0], [BEARD, .85, .5], [BEARD, .85, .5], [BEARD, 1, .9]], [[0, 1, 2], [1, 3, 2], [2, 3, 4]])
    leafage(s, rng, pts[-1] + [0, height * .06, 0], np.array([spread * .6, height * .09, spread * .6]), 170, .52, DEEP, mid, np.array([spread * 1.1, height * .3, spread * 1.1]))
    if far < 10:
        for i in range(5 if not far else 2):  # creepers: some hold the trunk, some hang free
            a = rng.random() * 6.28; t = np.linspace(0, 1, 9 if not far else 5)
            top = height * rng.uniform(.5, .66); free = rng.uniform(.4, 2.6) * (i % 2)
            r = np.interp(top * t, y, rad) * (1 + (np.interp(top * t, y, flare) - 1) * .5) + .05 + free * np.sin(np.pi * t) ** .7
            s.tube(np.stack([np.cos(a + t * 1.6) * r, top * t - .1, np.sin(a + t * 1.6) * r], 1), np.full(len(t), .045), 4 if not far else 3, BARK)
        for i in range(7 if not far else 3):  # climbing leaves on the trunk
            a, h = rng.random() * 6.28, rng.uniform(.8, height * .45); r = np.interp(h, y, rad) * 1.05
            leafage(s, rng, np.array([np.cos(a) * r, h, np.sin(a) * r]), np.array([.35, .9, .35]), 26, .15, FERN, np.array([0, h, 0]), np.array([r + .6, 2, r + .6]))
    return s.done()


def milkwood(seed):
    """Low, twisted and dense: the old thicket trees that grow right down to the sand."""
    rng, s, far = np.random.default_rng(seed), Shape(), Shape.far
    mid = np.array([.4, 3.4, 0]); depth = np.array([5.4, 3.2, 5.4])
    for i in range(4):
        a = 1.57 * i + rng.random(); d = np.array([np.cos(a), 0, np.sin(a)]); e = np.array([-d[2], 0, d[0]])
        pts = np.array([d * .15 - [0, .6, 0], d * .5 + [0, .7, 0], d * 1.3 + e * .5 + [0, 1.7, 0], d * 2.3 - e * .3 + [0, 2.9, 0], d * 3.6 + e * .4 + [0, 4.0, 0]])
        if far < 10:
            s.tube(pts, [.34, .27, .21, .15, .05], 8 if not far else 4, BARK)
        for k in range(3):
            c = d * (1.6 + 1.25 * k) + e * rng.normal() * 1.0 + [0, 4.5 - .45 * k + rng.normal() * .25, 0]
            leafage(s, rng, c, np.array([1.7, .85, 1.7]), 66, .32, DEEP + .012, mid, depth)
        c = d * 4.2 + e * rng.normal() + [0, 2.5, 0]  # skirts that sweep low
        leafage(s, rng, c, np.array([1.3, 1.1, 1.3]), 44, .31, DEEP, mid, depth)
    leafage(s, rng, np.array([0, 5.1, 0]), np.array([2.4, .7, 2.4]), 90, .32, DEEP + .01, mid, depth)
    return s.done()


def frond(s, o, d, long, rise, droop, wide, hue, pairs, sway=.6, lean=.0):
    """One feathered frond, arching out and over."""
    side = np.array([-d[2], 0, d[0]]); t = np.linspace(0, 1, pairs + 1)
    line = o + d * (long * t)[:, None] + np.array([0, 1., 0]) * (rise * np.sin(t * 1.9) - droop * t ** 3)[:, None]
    along = _unit(np.gradient(line, axis=0)); up = _unit(np.cross(along, side)); up *= np.sign(up[:, 1:2] + 1e-6)
    v, n, c, f = [], [], [], []
    for i in range(pairs):
        w = wide * np.sin(np.pi * (.12 + .86 * t[i]) ** .8) ** .8
        for k in (-1, 1):
            tip = line[i] + side * k * w + along[i] * w * .55 - up[i] * w * .22
            b = len(v); v += [line[i], line[i + 1], tip]
            nn = _unit(up[i] * 1.0 - side * k * .35); n += [nn] * 3
            sh = .45 + .55 * t[i]
            c += [[hue, sh * .7, sway * t[i] ** 2], [hue, sh * .75, sway * t[i + 1] ** 2], [hue, min(1, sh * 1.15), sway * t[i] ** 2 + .05]]
            f.append([b, b + 1, b + 2])
    s.add(v, n, c, f)


def fern(seed, count=9, long=1.25):
    rng, s, far = np.random.default_rng(seed), Shape(), Shape.far
    n = count if not far else 7
    for i in range(n):
        a = i * 2.4 + rng.random() * .5; d = np.array([np.cos(a), 0, np.sin(a)]); u = .5 + .5 * (i % 3) / 2
        frond(s, d * .05, d, long * rng.uniform(.75, 1.1) * (1.1 - .3 * u), .55 + .5 * u, .62, .20 * (1 if not far else 1.5), FERN, 15 if not far else 5)
    return s.done()


def treefern(seed):
    rng, s, far = np.random.default_rng(seed), Shape(), Shape.far
    top = np.array([.25, 3.0, .1])
    s.tube([[0, -.4, 0], [.02, .9, 0], [.12, 2.0, .05], top], [.17, .13, .12, .15], 7 if not far else 4, BARK)
    for i in range(17 if not far else 8):
        a = i * 2.4; d = np.array([np.cos(a), 0, np.sin(a)]); u = (i % 4) / 3
        frond(s, top + d * .06, d, 2.3 * rng.uniform(.85, 1.1), .35 + .75 * u, 1.35 - .5 * u, .36 * (1 if not far else 1.5), FERN + .008, 18 if not far else 5, .35)
    for i in range(6 if not far else 0):  # last year's fronds, hanging dead
        a = i * 1.05 + .3; d = np.array([np.cos(a), 0, np.sin(a)])
        frond(s, top - [0, .1, 0], d, .55, .1, 1.9, .16, .02, 6, .1)
    return s.done()


def banana(seed):
    """Wild banana: a fan of huge torn leaves on leaning stems."""
    rng, s, far = np.random.default_rng(seed), Shape(), Shape.far
    for j in range(4):
        q = j * 1.7 + rng.random(); foot = np.array([np.cos(q), 0, np.sin(q)]) * .55; h = rng.uniform(1.0, 3.4)
        crown = foot * 1.9 + [0, h, 0]
        s.tube([foot - [0, .3, 0], foot * 1.3 + [0, h * .5, 0], crown], [.13, .11, .09], 6 if not far else 3, BARK)
        plane = rng.random() * 3.14; e = np.array([np.cos(plane), 0, np.sin(plane)])
        for i in range(7 if not far else 4):
            lean = -1 + 2 * i / (6 if not far else 3); d = _unit(e * lean * .95 + [0, 1.25 - abs(lean) * .55, 0])
            L = rng.uniform(1.7, 2.4); stem = crown + d * L * .45
            flat = _unit(np.cross(d, np.cross(e, [0, 1, 0]))) ; face = _unit(np.cross(flat, d))
            t = np.linspace(0, 1, 6 if not far else 3); v, n, c, f = [], [], [], []
            for a in t:
                m = stem + d * L * .85 * a + (e * np.sign(lean + .01) * .35 - np.array([0, .55, 0])) * a * a * (.4 + abs(lean))
                w = .34 * np.sin(np.pi * (.10 + .84 * a)) ** .6
                v += [m - flat * w + face * .07, m, m + flat * w + face * .07]
                n += [_unit(face + flat * .5), face, _unit(face - flat * .5)]
                c += [[FERN + .004, .75 + .25 * a, .28 * a], [FERN + .015, .6 + .3 * a, .25 * a], [FERN + .004, .75 + .25 * a, .28 * a]]
            for k in range(len(t) - 1):
                b = 3 * k; f += [[b, b + 1, b + 3], [b + 1, b + 4, b + 3], [b + 1, b + 2, b + 4], [b + 2, b + 5, b + 4]]
            s.add(v, n, c, f)
            if not far:
                s.tube([crown, stem + d * .1], [.035, .025], 3, .30)
    return s.done()


def thicket(seed, tall, hue):
    """A shrub taller than you, leaves to the ground."""
    rng, s, far = np.random.default_rng(seed), Shape(), Shape.far
    mid = np.array([0, tall * .35, 0]); depth = np.array([1.5, tall * .7, 1.5])
    if not far:
        for i in range(5):
            a = i * 1.26; s.tube([[0, -.2, 0], [np.cos(a) * .45, tall * .45, np.sin(a) * .45], [np.cos(a) * .9, tall * .85, np.sin(a) * .9]], [.05, .035, .012], 4, BARK)
    for i in range(7):
        a, h = i * 2.4, tall * (.16 + .72 * i / 6); r = 1.0 * np.sin(np.pi * (.2 + .65 * i / 6))
        leafage(s, rng, np.array([np.cos(a) * r * .8, h, np.sin(a) * r * .8]), np.array([.78, tall * .19, .78]), 62, .135, hue, mid, depth, .36, .25)
    return s.done()


def sapling(seed):
    """Thin and straight, reaching for the light."""
    rng, s, far = np.random.default_rng(seed), Shape(), Shape.far
    x = np.array([[0, -.3, 0], [.1, 2.2, .05], [.05, 4.6, .15], [.25, 6.8, .1]])
    s.tube(x, [.07, .055, .04, .015], 5 if not far else 3, BARK)
    for i in range(9):
        a, h = i * 2.4, 2.6 + 4.2 * i / 8; o = np.array([np.interp(h, x[:, 1], x[:, k]) for k in range(3)]); d = np.array([np.cos(a), .25, np.sin(a)]) * (1.25 - .09 * i)
        if not far:
            s.tube([o, o + d], [.018, .006], 3, BARK)
        leafage(s, rng, o + d * .75, np.array([.5, .22, .5]), 26, .15, FERN + .02, np.array([0, h - .8, 0]), np.array([1.6, 1.8, 1.6]))
    return s.done()


def log(seed, long, thick):
    """A giant that fell long ago: moss on its back, ferns growing out of it."""
    rng, s, far = np.random.default_rng(seed), Shape(), Shape.far
    t = np.linspace(-.5, .5, 10 if not far else 4)
    s.tube(np.stack([t * long, thick * .62 + .10 * np.sin(t * 7), .22 * np.sin(t * 5)], 1), thick * (1 - .28 * (t + .5)) * (1 + .06 * np.sin(t * 31)), 13 if not far else 6, .082)
    for i in range(6):  # torn roots
        a = i * 1.05; p = np.array([-long * .5, thick * .62, 0]); d = np.array([-.35, np.cos(a), np.sin(a)])
        s.tube([p, p + d * thick * 1.1, p + d * thick * 1.9 - [.25, .1, 0]], [thick * .30, .11, .02], 5 if not far else 3, BARK)
    for i in range(6 if not far else 2):
        x = rng.uniform(-.42, .45) * long
        for k in range(5):
            a = k * 1.26 + i; frond(s, np.array([x, thick * 1.5, .1 * np.cos(i)]), np.array([np.cos(a), 0, np.sin(a)]), .55, .3, .35, .12, FERN, 6 if not far else 3)
    return s.done()


STONE, CHALK, BONE, DARK, WRACK = .70, .73, .76, .785, .66


def flame(seed):
    """A coral tree in full flower: bare grey boughs, every tip burning red."""
    rng, s, far = np.random.default_rng(seed), Shape(), Shape.far
    top = np.array([.6, 5.2, .2])
    s.tube([[0, -1, 0], [.1, .6, 0], [.3, 2.8, .2], top], [1.0, .68, .52, .46], 10 if not far else 5, BARK)
    mid = np.array([.6, 9, 0])
    for i in range(9):
        a = i * 2.4; d = np.array([np.cos(a), 0, np.sin(a)]); r = 4.6 + 1.8 * (i % 3) / 2; h = 8.2 + 4.2 * ((i * 5) % 9) / 8
        k = top - [0, .8 * (i % 2), 0]; e = k + d * r + [0, h - top[1], 0]; m = k * .5 + e * .5 + [0, -.8, 0]
        s.tube([k, m, e], [.27, .16, .05], 6 if not far else 3, BARK)
        for _ in range(4):
            c = m + (e - m) * rng.uniform(.45, 1.1) + rng.normal(size=3) * [1.1, .5, 1.1]
            n = 74 if not far else 8 if far < 10 else 3
            s.leaves(rng, c, np.array([1.25, .7, 1.25]), n * (5 if far else 1), .30 if not far else .34 if far < 10 else .75, .985, mid, np.array([6., 4, 6.]))
        leafage(s, rng, m + d, np.array([1.2, .5, 1.2]), 14, .3, FERN + .02, mid, np.array([6., 4, 6.]))
    return s.done()


def bleached(seed):
    """Dead for a century, silver-white, still standing."""
    rng, s, far = np.random.default_rng(seed), Shape(), Shape.far
    pts = np.array([[0, -1, 0], [.1, .5, 0], [.5, 4, .2], [.3, 8, .7], [1.1, 12, .9], [1.0, 14.5, 1.5]])
    s.tube(pts, [1.3, .72, .55, .42, .22, .04], 10 if not far else 5, BONE)
    for i in range(10):
        a, t = i * 2.4 + .4, .36 + .056 * i; o = np.array([np.interp(t * 14, pts[:, 1], pts[:, k]) for k in range(3)])
        d = np.array([np.cos(a), .35, np.sin(a)]); L = 5.2 * (1.2 - t); b = o + d * L * .55 + rng.normal(size=3) * .3
        s.tube([o, b, b + d * L * .5 + [0, L * .28, 0]], [.20 * (1.3 - t), .11, .02], 5 if not far else 3, BONE)
        for q in (-1, 1):
            e = b + np.array([-d[2] * q, .3, d[0] * q]) * L * .32
            s.tube([b, e], [.07, .012], 3, BONE)
    return s.done()


def mother(seed):
    """The oldest thing alive here: a fig as wide as a house, standing on its own hanging roots."""
    rng, s, far = np.random.default_rng(seed), Shape(), Shape.far
    H = 30.0
    for i in range(9):  # the trunk is a bundle of grown-together stems
        a = i * .698; d = np.array([np.cos(a), 0, np.sin(a)]); e = np.array([-d[2], 0, d[0]])
        s.tube([d * 4.6 - [0, 1.5, 0], d * 2.9 + [0, .8, 0], d * 1.9 + e * .3 + [0, 4, 0], d * 1.35 + e * .7 + [0, 10, 0], d * 1.7 + e * 1.0 + [0, 17, 0]],
               [.75, .95, 1.0, .85, .5], 9 if not far else 5 if far < 10 else 3, BARK)
    mid = np.array([0, H * .72, 0]); depth = np.array([19., 9, 19.])
    for i in range(12):
        a = i * 2.4; d = np.array([np.cos(a), 0, np.sin(a)]); r = 9 + 8 * ((i * 5) % 12) / 11; h = 19 + 8 * ((i * 7) % 12) / 11
        o = d * 1.2 + [0, 11 + .5 * i, 0]; e = d * r + [0, h, 0]; m = d * r * .55 + [0, h * .5 + 8.0, 0]
        s.tube([o, m, e], [.75, .45, .12], 7 if not far else 4 if far < 10 else 3, BARK)
        for k in range(5):
            c = m * (1 - k / 5) + e * k / 5 + d * 1.5 + rng.normal(size=3) * [2.0, .7, 2.0] + [0, 1.4, 0]
            leafage(s, rng, c, np.array([3.6, 1.5, 3.6]), 120, .62, DEEP + .02, mid, depth)
        if i % 2 == 0:  # roots that came down from the boughs and became pillars
            p = d * r * .62 + np.array([0, h * .55 + 6.0, 0])
            s.tube([p, p * [1, .5, 1] + [.3, 0, .2], p * [1.03, 0, 1.03] - [0, 1.5, 0]], [.12, .2, .42], 6 if not far else 3, BARK)
        for _ in range(4 if not far else 1):
            p = d * r * rng.uniform(.3, .85) + np.array([rng.normal(), h * .6 + 5.0, rng.normal()])
            s.tube([p, p - [0, rng.uniform(5, 11), 0]], [.04, .025], 3, BARK)
    leafage(s, rng, np.array([0, H * .9, 0]), np.array([8., 2.6, 8.]), 420, .66, DEEP + .02, mid, depth)
    return s.done()


def bridge(seed, long=29.0):
    """A fallen giant across the valley, bearded and mossed, along +x."""
    rng, s, far = np.random.default_rng(seed), Shape(), Shape.far
    t = np.linspace(0, 1, 14 if not far else 5)
    s.tube(np.stack([t * long, .35 * np.sin(t * 6), .5 * np.sin(t * 4)], 1), 1.35 * (1 - .3 * t) * (1 + .05 * np.sin(t * 40)), 14 if not far else 7, .082)
    for i in range(26 if not far else 9):
        x = rng.uniform(.04, .97) * long; z = rng.uniform(-.8, .8); h, w = rng.uniform(1.2, 4.0), .14 * (1 if not far else 2)
        s.add([[x - w, -.5, z], [x + w, -.5, z], [x - w * .5, -.5 - h * .6, z], [x + w * .5, -.5 - h * .6, z], [x, -.5 - h, z]], [[.2, .3, 1]] * 5,
              [[BEARD, .8, 0], [BEARD, .8, 0], [BEARD, .9, .4], [BEARD, .9, .4], [BEARD, 1, .8]], [[0, 1, 2], [1, 3, 2], [2, 3, 4]])
    for i in range(12 if not far else 5):
        x = rng.uniform(.05, .95) * long
        for k in range(6):
            a = k * 1.05 + i; frond(s, np.array([x, 1.05, 0]), np.array([np.cos(a), 0, np.sin(a)]), .95, .5, .6, .16, FERN, 9 if not far else 4)
    return s.done()


def pebble(s, rng, o, r, hue, rough=.12, flat=.62):
    """A low stone with soft shading."""
    rings, sides = (3, 6); v, n, f = [], [], []
    k = rng.uniform(1 - rough, 1 + rough, (rings, sides)); q = rng.random() * 6
    for i, (h, w) in enumerate([(-.3, .95), (.35, 1.0), (.85, .55)]):
        for j in range(sides):
            a = q + j * 2 * np.pi / sides; p = np.array([np.cos(a) * w * k[i, j], h * flat, np.sin(a) * w * k[i, j] * .8])
            v.append(o + p * r); n.append(_unit(p * [1, 1.6, 1]))
    v.append(o + np.array([0, flat * r, 0])); n.append([0, 1, 0]); shade = rng.uniform(.6, 1)
    for i in range(rings - 1):
        for j in range(sides):
            a, b = i * sides + j, i * sides + (j + 1) % sides; f += [[a, b, a + sides], [b, b + sides, a + sides]]
    f += [[12 + j, 12 + (j + 1) % sides, 18] for j in range(sides)]
    s.add(v, n, [[hue, shade, 0]] * len(v), f)


def cobbles(seed):
    """River-rounded stones, sorted by the water."""
    rng, s = np.random.default_rng(seed), Shape()
    for i in range(11 if not Shape.far else 4):
        pebble(s, rng, np.array([rng.normal() * .5, .01, rng.normal() * .5]), rng.uniform(.06, .19) * (1 if not Shape.far else 1.5), STONE)
    return s.done()


def scree(seed):
    """Broken chalk below its own cliff, with dark flint among it."""
    rng, s = np.random.default_rng(seed), Shape()
    for i in range(12 if not Shape.far else 5):
        pebble(s, rng, np.array([rng.normal() * .55, .0, rng.normal() * .55]), rng.uniform(.05, .24) * (1 if not Shape.far else 1.4), DARK if i % 4 == 3 else CHALK, .35, .8)
    return s.done()


def wrack(seed):
    """What the last high tide left: weed, sticks and a few shells."""
    rng, s = np.random.default_rng(seed), Shape()
    for i in range(7):
        a, x, z = rng.normal() * .5, rng.normal() * .7, rng.normal() * .16; d = np.array([np.cos(a), 0, np.sin(a)]); e = np.array([-d[2], 0, d[0]]) * .045
        t = np.linspace(-.5, .5, 5); p = np.array([x, .035, z]) + d * t[:, None] * .9 + e * np.sin(t * 9 + i)[:, None] * 2 + np.array([0, .03, 0]) * np.cos(t * 11)[:, None]
        s.add(np.concatenate([p - e, p + e]), [[0, 1, 0]] * 10, [[WRACK, .8, 0]] * 10, [q for j in range(4) for q in ([j, j + 1, j + 5], [j + 1, j + 6, j + 5])])
    for i in range(4):
        a = rng.normal() * .6; d = np.array([np.cos(a), .03, np.sin(a)]) * rng.uniform(.25, .6); o = np.array([rng.normal() * .7, .04, rng.normal() * .2])
        s.tube([o - d, o + d], [.022, .012], 4, BONE)
    for i in range(3):
        pebble(s, rng, np.array([rng.normal() * .7, .0, rng.normal() * .25]), .045, CHALK, .1, .5)
    return s.done()


def driftlog(seed):
    rng, s, far = np.random.default_rng(seed), Shape(), Shape.far
    t = np.linspace(-.5, .5, 7 if not far else 3)
    s.tube(np.stack([t * 4.6, .2 + .12 * np.sin(t * 5), .3 * np.sin(t * 4)], 1), .27 * (1 - .45 * (t + .5)), 9 if not far else 5, BONE)
    for i in range(5):
        a = i * 1.3; p = np.array([-2.2, .25, 0]); d = np.array([-.5, np.cos(a) * .8 + .1, np.sin(a)])
        s.tube([p, p + d * .5, p + d * .95 + [.1, .1, 0]], [.13, .07, .01], 4 if not far else 3, BONE)
    s.tube([[.6, .3, .1], [1.1, .8, .5], [1.3, 1.2, .5]], [.10, .06, .01], 5 if not far else 3, BONE)
    return s.done()


def reed(seed):
    """Bulrushes: straight blades and brown velvet heads, feet in the water."""
    rng, s, far = np.random.default_rng(seed), Shape(), Shape.far
    for i in range(12 if not far else 5):
        q, h = rng.random() * 6.28, rng.uniform(1.3, 2.3); o = np.array([rng.normal() * .3, -.2, rng.normal() * .3]); d = np.array([np.cos(q), 0, np.sin(q)]); e = np.array([-d[2], 0, d[0]]) * (.018 if not far else .04)
        m, t = o + d * .1 + [0, h * .6, 0], o + d * h * .22 + [0, h, 0]
        s.add([o - e, o + e, m - e, m + e, t], [d * .4 + [0, .8, 0]] * 5, [[.33, .35, 0], [.33, .35, 0], [.35, .8, .2], [.35, .8, .2], [.30, 1, .7]], [[0, 1, 2], [1, 3, 2], [2, 3, 4]])
    for i in range(2 if not far else 1):
        o = np.array([rng.normal() * .25, -.2, rng.normal() * .25]); h = rng.uniform(1.7, 2.3)
        s.tube([o, o + [.05, h, 0]], [.012, .009], 3, .34)
        s.tube([o + [.04, h * .82, 0], o + [.042, h * .84, 0], o + [.05, h * .97, 0], o + [.05, h, 0]], [.008, .021, .020, .006], 6 if not far else 3, WRACK)
    return s.done()


def boulder(seed):
    """A river rock: split along its beds, then rounded by water, mossy where it stays dry."""
    rng, s, far = np.random.default_rng(seed), Shape(), Shape.far
    rows, cols = (9, 14) if not far else (5, 8)
    cuts = _unit(rng.normal(size=(7, 3)) * [1, .6, 1])
    v = []
    for i in range(rows + 1):
        for k in range(cols):
            a, b = np.pi * i / rows, 2 * np.pi * (k + .5 * (i % 2)) / cols
            d = np.array([np.sin(a) * np.cos(b), np.cos(a), np.sin(a) * np.sin(b)])
            v.append(d * min([1.0] + [.80 / max(d @ c, .05) for c in cuts]) * [1.15, .78, .92])
    v = np.array(v) * (1 + .03 * rng.normal(size=(len(v), 1)) * (not far))
    f = []
    for i in range(rows):
        for k in range(cols):
            a, b, c, d = i * cols + k, i * cols + (k + 1) % cols, (i + 1) * cols + k, (i + 1) * cols + (k + 1) % cols
            f += [[a, b, c], [b, d, c]]
    f = np.array(f); fn = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]]); n = np.zeros_like(v)
    for k in range(3):
        np.add.at(n, f[:, k], fn)
    n = _unit(n); n *= np.sign((n * v).sum(1, keepdims=True) + 1e-9)
    s.add(v, n, np.stack([np.full(len(v), .69), np.clip(.62 + .5 * v[:, 1], .3, 1), np.zeros(len(v))], 1), f)
    return s.done()


def whale(seed):
    """What the sea left: a great whale's bones, ribs taller than you, half sunk in the dune. Along x, jaws towards +x."""
    rng, s, far = np.random.default_rng(seed), Shape(), Shape.far
    side = 9 if not far else 5
    spine = lambda t: np.array([-9.5 + 17 * t, .55 + 1.25 * np.sin(np.pi * min(t * 1.15, 1)) ** .8 * (1 - .15 * t), .8 * np.sin(t * 2.6)])
    for i in range(24):  # backbone
        t = i / 23; o, e = spine(t), _unit(spine(min(t + .02, 1)) - spine(max(t - .02, 0))); q = .13 + .24 * np.sin(np.pi * (.12 + .8 * t))
        s.tube([o - e * .24, o - e * .19, o, o + e * .19, o + e * .24], [q * .55, q, q * .82, q, q * .55], side, BONE)
        s.tube([o, o + [-.12, q * 1.9 + .12, 0]], [q * .34, q * .12], 4, BONE)
        for w in (-1, 1):
            s.tube([o, o + [0, .04, w * q * 2.1]], [q * .34, q * .14], 4, BONE)
    for i in range(11):  # ribs, some snapped
        t = .40 + .47 * i / 10; o = spine(t); big = 3.1 * np.sin(np.pi * (.22 + .62 * i / 10)) ** .7
        for w in (-1, 1):
            cut = rng.uniform(.45, .7) if (i, w) in ((2, 1), (7, -1), (9, 1)) else 1.0
            a = np.linspace(0, cut, (9 if not far else 5))
            p = np.stack([o[0] - .5 * a + .06 * rng.normal(), o[1] + big * (.62 * np.sin(a * 2.6) - 1.15 * a ** 2.4), o[2] + w * big * (.98 * np.sin(a * 2.0) ** .85)], 1)
            s.tube(p, .115 * (1 - .45 * a) * (1 + .25 * np.sin(a * 6)), side - 2, BONE)
    j = spine(1.0)
    for w in (-1, 1):  # jaw bones arch together like a gate
        a = np.linspace(0, 1, 11 if not far else 6)
        s.tube(np.stack([j[0] + 1.0 + 5.6 * a, .35 + 1.5 * np.sin(a * 2.9) ** 1.4 - .1 * a, j[2] + w * (.75 + 1.35 * np.sin(a * 2.75))], 1), .24 * (1 - .55 * a), side, BONE)
    s.tube([j + [.1, -.5, 0], j + [.6, -.2, 0], j + [1.6, .1, 0], j + [2.8, -.15, 0], j + [4.6, -.75, 0]], [.5, 1.05, .92, .5, .12], side + 3, BONE)
    return s.done()


def struck(seed):
    """A tree the lightning split and burnt: black outside, bone-pale where it tore."""
    rng, s, far = np.random.default_rng(seed), Shape(), Shape.far
    side = 9 if not far else 5
    s.tube([[0, -.4, 0], [.03, .3, 0], [.0, .9, .05], [.1, 1.5, .1]], [.42, .30, .26, .22], side, DARK)
    for w, h, k in ((1, 3.3, .75), (-1, 2.3, 1.1)):
        s.tube([[.1, 1.3, .05 * w], [.1 + .12 * w, 1.9, .2 * w * k], [.16 + .1 * w, h * .8, .30 * w * k], [.05 + .3 * w, h, .46 * w * k]], [.19, .15, .10, .05], side - 2, DARK)
        s.tube([[.05, 1.35, .02 * w], [.02 + .1 * w, 1.9, .12 * w * k], [.0 + .16 * w, h * .72, .33 * w * k]], [.10, .085, .012], 5, BONE)
    for i in range(6):
        a = rng.random() * 6.28; o = np.array([np.cos(a) * .5, .03, np.sin(a) * .5]); d = np.array([np.cos(a + .6), .05, np.sin(a + .6)]) * rng.uniform(.3, .8)
        s.tube([o, o + d * .5, o + d], [.07, .05, .01], 5 if not far else 3, DARK)
    return s.done()


def jam(seed, floor, x0=49.8, x1=53.4, z0=-15.0, z1=.5):
    """A flood wedged this between the walls: dead trunks, and years of dry thorn grown and blown into them.
    In world space. The fourth number says how soon the fire reaches it."""
    rng, s = np.random.default_rng(seed), Shape()
    base = floor(51.5, -7.5)
    for i in range(12):
        h = -.5 + 5.2 * (i + rng.random()) / 12; a, b = rng.uniform(x0, x1, 2)
        p = np.linspace([a, base + h + rng.normal() * .5, z0 - .5], [b, base + h + rng.normal() * .9, z1 + .5], 8)
        p[1:-1] += rng.normal(size=(6, 3)) * [.12, .10, 0]
        s.tube(p, np.linspace(.26, .13, 8) * rng.uniform(.7, 1.25), 8, BONE if i % 3 else BARK)
    for i in range(760):
        z, x = rng.uniform(z0, z1), rng.uniform(x0 - .5, x1 + .3); g = floor(x, z)
        top = base + 5.4 + .9 * np.sin(z * 1.1) - .10 * (z + 7.5) ** 2 * .25
        o = np.array([x, g + (max(top - g, .6)) * rng.random() ** 1.7, z]); d = _unit(rng.normal(size=3) * [1, .75, 1.1] + [0, .15, 0]); long = rng.uniform(.7, 1.7)
        side = _unit(np.cross(d, rng.normal(size=3))); t = np.linspace(-.5, .5, 5)
        p = o + d * t[:, None] * long + side * (.28 * long * np.cos(t * 2.4))[:, None]
        hue = BONE if rng.random() < .3 else .715 if rng.random() < .2 else BARK
        s.tube(p, np.array([.030, .026, .021, .015, .004]) * rng.uniform(.8, 1.5), 4, hue)
        for k in range(7):  # thorns as long as a finger
            q = p[0] + (p[-1] - p[0]) * rng.random() + side * .2 * long; e = _unit(rng.normal(size=3)); w = np.cross(e, d) * .013
            s.add([q - w, q + w, q + e * .16], [e] * 3, [[BONE, .9, 0]] * 3, [[0, 1, 2]])
    for i in range(620):  # dead leaves and grass the wind packed in
        z, x = rng.uniform(z0, z1), rng.uniform(x0, x1); g = floor(x, z); o = np.array([x, g + 4.4 * rng.random() ** 1.5, z])
        for k in range(4):
            e = _unit(rng.normal(size=3) * [1, .7, 1]); w = _unit(np.cross(e, [.3, 1, .2])) * .05; L = rng.uniform(.25, .6)
            s.add([o - w, o + w, o + e * L], [_unit(e + [0, .6, 0])] * 3, [[.13 + .03 * rng.random(), .55, 0], [.13, .55, 0], [.12, 1, .1]], [[0, 1, 2]])
    v, n, c, f = s.done()
    when = np.clip(np.hypot((v[:, 0] - x0) * .7, (v[:, 1] - base - .4) * .8) / 7 + np.abs(v[:, 2] + 7.5) / 14, 0, 1)
    return v, n, np.concatenate([c, when[:, None]], 1), f


def curtain(seed, o, along, wide=3.5, tall=5.6):
    """Living roots and creepers hanging across the cave's back door. World space. The fourth number is which cut frees it; 0 stays."""
    rng, s, part = np.random.default_rng(seed), Shape(), []
    out = np.array([-along[1], 0, along[0]]); d = np.array([along[0], 0, along[1]])
    def tag(k):
        part.append(np.full(s.k - sum(map(len, part)), k))
    for i in range(96):
        u, w = rng.uniform(-wide, wide), rng.normal() * .32
        group = (min(2, int((u + wide) / (2 * wide) * 3 + rng.normal() * .25 + .02)) if u > -wide else 0) + 1
        thick = .10 if i % 9 == 0 else rng.uniform(.018, .045); hue = BARK if i % 3 == 0 else FERN + .02
        y = np.linspace(tall, -.25, 13)
        p = o + out * (u + .22 * np.sin(y * 1.3 + i) + .10 * np.sin(y * 3.1 + i * 2))[:, None] + d * (w + .20 * np.sin(y * 1.1 + i * 1.7))[:, None] + np.stack([0 * y, y, 0 * y], 1)
        for lo, hi, k in ((0, 6, 0), (6, 13, group * .25)):  # above your reach it stays, below it falls
            q = p[max(lo - 0, 0):hi] if lo == 0 else p[lo - 1:hi]
            s.tube(q, np.full(len(q), thick) * np.linspace(1, .8, len(q)), 5 if thick > .05 else 4, hue); tag(k)
            for m in range(len(q) - 1):
                if thick < .06:
                    leafage(s, rng, (q[m] + q[m + 1]) / 2, np.array([.16, .22, .16]), 5, .13, FERN + .025, q[m] - d * .4, np.array([.5, .5, .5]), .5); tag(k)
    for i in range(16):  # creepers that tie it all together
        h, k = rng.uniform(.3, 2.5), i % 3 + 1; a = -wide + (k - 1) * wide * 2 / 3; u = np.linspace(a - .2, a + wide * 2 / 3 + .2, 7)
        s.tube(o + out * u[:, None] + d * (.2 * np.sin(u * 2 + i))[:, None] + np.stack([0 * u, h + .25 * np.sin(u * 1.4 + i * 2), 0 * u], 1), np.full(7, .035), 4, BARK if i % 2 else FERN); tag(k * .25)
    v, n, c, f = s.done()
    return v, n, np.concatenate([c, np.concatenate(part)[:, None]], 1), f


def kinds():
    return {
        "tree_a": tree(1, 7.5, 4.4, 1.6), "tree_b": tree(2, 5.6, 3.8, 2.4), "tree_c": tree(3, 9.5, 5.2, 1.0),
        "bush": bush(4, False), "bush_bloom": bush(5, True), "aloe": aloe(6),
        "grass": tuft(7, 8, .62, .022, .28), "grass_gold": tuft(8, 9, .95, .017, .14),
        "giant_a": giant(21, 27, 1.15, 6.6), "giant_b": giant(22, 21, .85, 5.6), "milkwood": milkwood(23),
        "fern": fern(24), "treefern": treefern(25), "banana": banana(26), "sapling": sapling(29),
        "thicket_a": thicket(27, 2.5, DEEP), "thicket_b": thicket(28, 1.7, FERN + .02), "log": log(30, 9.0, .62),
        "flame": flame(41), "bleached": bleached(42), "mother": mother(43), "bridge": bridge(44), "lone": tree(45, 13, 11, 1.2, .42, 3),
        "cobbles": cobbles(46), "scree": scree(47), "wrack": wrack(48), "driftlog": driftlog(49), "reed": reed(50),
        "flower_pink": tuft(9, 6, .5, .012, .3, .90), "boulder": boulder(51), "struck": struck(53), "whale": whale(52),
        "flower_sun": tuft(10, 6, .42, .012, .3, .84),
    }


KINDS = kinds()
FOREST = ("giant", "milkwood", "fern", "treefern", "banana", "sapling", "thicket", "log", "reed", "cobbles", "scree", "driftlog", "boulder")
LANDMARK = ("flame", "bleached", "mother", "bridge", "lone", "whale", "struck")
Shape.far = 5
FAR_KINDS = {k: s for k, s in kinds().items() if k.startswith(("tree", "bush", "grass", "flower") + FOREST + LANDMARK)}
Shape.far = 14  # seen across the bay: a few big leaves are enough
DOT_KINDS = {k: s for k, s in kinds().items() if k.startswith(("giant", "milkwood", "sapling", "flame", "mother", "bush", "tree"))}
