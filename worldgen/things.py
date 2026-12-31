"""Shapes of the things you can pick up, sculpted by numbers. Writes game/world/things.bin and things.json.

Each vertex: position, normal, colour with shine in alpha. Every thing is made twice: fine for your hands, coarser for the ground.
"""
import json
import os
import numpy as np
from common import OUT, fbm, pack, vnoise

UP = np.array([0., 1, 0])


def unit(v):
    return v / (np.linalg.norm(v, axis=-1, keepdims=True) + 1e-12)


def noise(p, scale, seed, octaves=3):
    return np.array([fbm(*(q / scale), octaves, seed) for q in np.asarray(p, float)])


def mix(a, b, t):
    t = np.clip(np.asarray(t, float), 0, 1)[..., None]
    return np.asarray(a, float) * (1 - t) + np.asarray(b, float) * t


def ball(level):
    """A sphere of even triangles."""
    g = (1 + 5 ** .5) / 2
    v = unit(np.array([[-1, g, 0], [1, g, 0], [-1, -g, 0], [1, -g, 0], [0, -1, g], [0, 1, g], [0, -1, -g], [0, 1, -g], [g, 0, -1], [g, 0, 1], [-g, 0, -1], [-g, 0, 1]]))
    f = np.array([[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
                  [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]])
    for _ in range(level):
        e = np.sort(np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]]), 1)
        u, i = np.unique(e, axis=0, return_inverse=True)
        i = i.reshape(3, -1) + len(v)
        v = np.concatenate([v, unit(v[u].mean(1))])
        f = np.concatenate([np.stack(c, 1) for c in ((f[:, 0], i[0], i[2]), (f[:, 1], i[1], i[0]), (f[:, 2], i[2], i[1]), (i[0], i[1], i[2]))])
    return v, f


def smooth(v, f):
    fn = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    n = np.zeros_like(v)
    for k in range(3):
        np.add.at(n, f[:, k], fn)
    return unit(n)


class Thing:
    def __init__(self):
        self.v, self.n, self.c, self.f, self.k = [], [], [], [], 0

    def add(self, v, f, c, shine=.2, n=None, flat=False):
        v, f = np.asarray(v, float), np.asarray(f)
        c = np.broadcast_to(np.asarray(c, float), (len(v), 3))
        a = np.broadcast_to(np.asarray(shine, float), (len(v),))
        if flat:
            v, c, a, f = v[f].reshape(-1, 3), c[f].reshape(-1, 3), a[f].reshape(-1), np.arange(len(f) * 3).reshape(-1, 3)
        self.v.append(v); self.n.append(smooth(v, f) if n is None else n)
        self.c.append(np.concatenate([c, a[:, None]], 1)); self.f.append(f + self.k); self.k += len(v)
        return self

    def tube(self, pts, radii, colour, shine=.12, sides=8, wobble=0., seed=0):
        """colour: one colour, or a function of (points on the skin, distance along, angle)."""
        pts = np.asarray(pts, float); radii = np.broadcast_to(radii, (len(pts),))
        t = unit(np.gradient(pts, axis=0))
        side = unit(np.cross(t[0], [.31, .9, .2])); V, along, turn = [], [], []
        for i in range(len(pts)):
            side = unit(side - t[i] * side.dot(t[i])); b = np.cross(t[i], side)
            q = np.arange(sides) * 2 * np.pi / sides
            r = radii[i] * (1 + wobble * np.array([vnoise(np.cos(a) * 1.3 + seed, i * .35, np.sin(a) * 1.3, seed) for a in q])) if wobble else np.full(sides, radii[i])
            V.append(pts[i] + (side * np.cos(q)[:, None] + b * np.sin(q)[:, None]) * r[:, None]); along += [i / (len(pts) - 1)] * sides; turn += list(q)
        V = np.concatenate(V); m = len(pts)
        i, s = np.meshgrid(np.arange(m - 1), np.arange(sides), indexing="ij"); i, s = i.ravel(), s.ravel(); s2 = (s + 1) % sides
        F = np.concatenate([np.stack([i * sides + s, i * sides + sides + s, i * sides + s2], 1), np.stack([i * sides + s2, i * sides + sides + s, i * sides + sides + s2], 1)])
        ends = [pts[0], pts[-1]]; e = len(V)
        F = np.concatenate([F, [[e, (k + 1) % sides, k] for k in range(sides)][::-1], [[e + 1, (m - 1) * sides + k, (m - 1) * sides + (k + 1) % sides] for k in range(sides)]])
        V = np.concatenate([V, ends]); along += [0, 1]; turn += [0, 0]
        c = colour(V, np.array(along), np.array(turn)) if callable(colour) else colour
        # triangles face outward whichever way the line runs
        mid = pts[np.clip((F.min(1) // sides), 0, m - 1)]
        fn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
        flip = np.einsum("ij,ij->i", fn, V[F].mean(1) - mid) < 0
        flip[-2 * sides:] = False
        F[flip] = F[flip][:, ::-1]
        return self.add(V, F, c, shine)

    def blades(self, rng, count, height, width, spread, lean, low, high, shine=.12, base=0., steps=4):
        for _ in range(count):
            q = rng.random() * 6.283; d = np.array([np.cos(q), 0, np.sin(q)]); side = np.array([-d[2], 0, d[0]]) * width * rng.uniform(.7, 1.3)
            h, b = height * rng.uniform(.6, 1.1), lean * rng.uniform(.3, 1.2)
            o = d * spread * rng.random() ** .5 + [0, base, 0]
            t = np.linspace(0, 1, steps + 1)
            mid = o + d * (b * h * t ** 2)[:, None] + UP * (h * t * (1 - .3 * b * t))[:, None]
            w = (1 - t ** 2)[:, None] * .9 + .1
            V = np.stack([mid - side * w, mid + side * w], 1).reshape(-1, 3)
            F = np.array([[[2 * i, 2 * i + 1, 2 * i + 2], [2 * i + 1, 2 * i + 3, 2 * i + 2]] for i in range(steps)]).reshape(-1, 3)
            tone = rng.random()
            self.add(V, F, mix(mix(low, high, tone * .5), high, np.repeat(t, 2)) * rng.uniform(.8, 1.15), shine, np.tile(unit(d * .5 + UP), (len(V), 1)))
        return self

    def done(self):
        return [np.concatenate(x) for x in (self.v, self.n, self.c, self.f)]


def stone(l):
    v, f = ball(4 if l else 3)
    p = v * [.075, .046, .058] * (1 + .10 * noise(v, .9, 5, 2) + .012 * noise(v, .16, 6, 2))[:, None]
    band = .5 + .5 * np.sin(p @ [30, 95, 24] + 3 * noise(v, .8, 7))
    c = mix([.19, .195, .20], [.36, .34, .31], band * .6 + .25 * noise(v, .12, 8, 2))
    c = mix(c, [.68, .66, .62], np.exp(-((p @ [.5, .8, -.4] - .012) / .0028) ** 2))  # a vein of quartz
    return Thing().add(p, f, c, .42).done()


def flint(l):
    v, f = ball(5 if l else 3)
    r = 1 + .30 * noise(v, .75, 15, 2) + .06 * noise(v, .22, 16, 2)
    p = v * [.082, .060, .064] * r[:, None]
    dark = np.zeros(len(v))
    for n, d in (([.75, .55, .36], .034), ([-.45, .62, .64], .043)):  # two broken faces
        n = unit(np.array(n)); over = p @ n - d; hit = over > 0
        flat = p - n * over[:, None]
        rr = np.linalg.norm(flat - n * d - unit(np.cross(n, UP)) * .05, axis=1)
        bowl = d - .006 * np.cos(np.clip(rr / .07, 0, 1) * 1.57) + .0007 * np.sin(rr * 620)
        p[hit] = (flat + n * (bowl - d)[:, None])[hit]; dark = np.maximum(dark, np.clip(over / .003, 0, 1))
    skin = mix([.74, .69, .58], [.52, .44, .33], .5 + .9 * noise(v, .3, 17))
    glass = mix([.030, .034, .042], [.14, .13, .12], .45 + 1.2 * noise(p, .03, 18))
    rim = np.clip(4 * dark * (1 - dark), 0, 1)
    c = mix(mix(skin, glass, dark), [.85, .82, .74], rim * .7)
    return Thing().add(p, f, c, .06 + .90 * dark).done()


def pyrite(l):
    rng = np.random.default_rng(3)
    v, f = ball(4 if l else 3)
    p = v * [.052, .044, .050] * (1 + .22 * noise(v, .6, 25, 2) + .05 * noise(v, .15, 26, 2))[:, None]
    t = Thing().add(p, f, mix([.20, .085, .035], [.36, .19, .075], .5 + noise(v, .25, 27)), .16)
    cube = np.array([[x, y, z] for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)], float)
    face = np.array([[0, 1, 3], [0, 3, 2], [4, 6, 7], [4, 7, 5], [0, 4, 5], [0, 5, 1], [2, 3, 7], [2, 7, 6], [0, 2, 6], [0, 6, 4], [1, 5, 7], [1, 7, 3]])
    for _ in range(38 if l else 16):
        d = unit(rng.normal(size=3) + [.5, .8, .45]); q, _ = np.linalg.qr(rng.normal(size=(3, 3)))
        s = rng.uniform(.005, .0135); at = d * [.050, .043, .048] * rng.uniform(.88, 1.04)
        V = cube * s @ (q * np.sign(np.linalg.det(q))) + at
        t.add(V, face, np.array([.86, .63, .24]) * rng.uniform(.8, 1.1), 1., flat=True)
    return t.done()


def flake(l):
    n, m = (40, 9) if l else (20, 5)
    q = np.arange(n) * 2 * np.pi / n
    rough = np.array([vnoise(np.cos(a) * 3, .5, np.sin(a) * 3, 31) for a in q])
    edge = np.stack([np.cos(q) * (.052 + .006 * rough) + .012 * np.cos(2 * q), np.sin(q) * (.026 + .005 * rough) * (1 - .35 * np.cos(q))], 1)
    t = Thing()
    for s in (1, -1):
        rs = np.linspace(0, 1, m)
        V = np.array([[x * r, s * (.0075 if s > 0 else .0035) * (1 - r ** 1.7) * (1 + .12 * np.sin(r * 26) * (s < 0)), z * r] for r in rs for x, z in edge])
        F = [[i * n + k, i * n + (k + 1) % n, (i + 1) * n + k] for i in range(m - 1) for k in range(n)] + [[i * n + (k + 1) % n, (i + 1) * n + (k + 1) % n, (i + 1) * n + k] for i in range(m - 1) for k in range(n)]
        F = np.array(F); F = F if s > 0 else F[:, ::-1]
        r = np.repeat(rs, n)
        c = mix(mix([.035, .038, .046], [.16, .14, .12], .5 + noise(V, .02, 33)), [.62, .50, .36], np.clip((r - .72) / .28, 0, 1) ** 1.5)
        t.add(V, F, c, .95)
    return t.done()


def bark(V, a, q):
    grain = np.array([vnoise(np.cos(b) * 2.6, y * 5, np.sin(b) * 2.6, 41) for b, y in zip(q, a)])
    crack = np.array([vnoise(np.cos(b) * 7, y * 7, np.sin(b) * 7, 42) for b, y in zip(q, a)])
    return mix(mix([.44, .39, .33], [.68, .63, .56], .5 + .8 * grain), [.13, .10, .08], np.clip((crack - .15) * 2.6, 0, 1))


def branch(t, l, long=.42, thick=.026):
    x = np.linspace(-1, 1, 34 if l else 12)
    line = np.stack([x * long, .05 * np.sin(x * 2.3) + .02 * np.sin(x * 6), .035 * np.cos(x * 3.1)], 1)
    t.tube(line, thick * (1 - .22 * x + .18 * np.exp(-((x - .2) / .09) ** 2)), bark, .10, 16 if l else 7, .28, 3)
    s = np.linspace(0, 1, 9 if l else 5)[:, None]
    t.tube(line[int(len(x) * .6)] + s * [.14, .10, .06] + s ** 2 * [.03, -.02, .03], (thick * .62 * (1 - .6 * s))[:, 0], bark, .10, 10 if l else 5, .25, 9)
    return t


def wood(l):
    return branch(Thing(), l).done()


GOLD = ([.42, .27, .09], [.93, .72, .33])


def drygrass(l):
    rng = np.random.default_rng(5); t = Thing()
    t.blades(rng, 90 if l else 34, .34, .0028 if l else .005, .020, .55, *GOLD, steps=5 if l else 3)
    t.blades(rng, 40 if l else 14, .14, .0025, .016, -.0, GOLD[0], GOLD[0], steps=2)
    v, n, c, f = t.done()
    return v - [0, .15, 0], n, c, f


def tussock(l):
    rng = np.random.default_rng(6); t = Thing()
    t.blades(rng, 120, .82, .0065, .13, .62, *GOLD, steps=4)
    for _ in range(16):  # seed heads
        q = rng.random() * 6.28; d = np.array([np.cos(q), 0, np.sin(q)]); s = np.linspace(0, 1, 6)[:, None]
        line = d * .06 + d * .30 * s ** 2 + UP * .98 * s
        t.tube(np.concatenate([line, line[-1:] + d * .05 + [[0, .05, 0]], line[-1:] + d * .11 + [[0, .05, 0]]]), [.003, .003, .003, .003, .003, .008, .013, .003], [.86, .62, .28], .1, 4)
    return t.done()


def reeds(l):
    """Tall dead stalks peeling in strips."""
    rng = np.random.default_rng(7); t = Thing()
    for i in range(15):
        o, q = rng.normal(size=3) * [.13, 0, .13], rng.random() * 6.28
        d, h = np.array([np.cos(q), 0, np.sin(q)]), rng.uniform(1.5, 2.3); s = np.linspace(0, 1, 6)[:, None]
        line = o + d * .22 * s ** 2 + UP * h * s
        tone = rng.uniform(.75, 1.1)
        t.tube(line, .011 * (1 - .5 * s[:, 0]), lambda V, a, b: mix([.52, .47, .24], [.80, .68, .40], a) * tone, .25, 5)
        t.tube(line[-1] + s * [d[0] * .05, .26, d[2] * .05], [.010, .021, .023, .020, .013, .002], [.50, .30, .15], .05, 6)
        for k in range(2):
            y = rng.uniform(.25, .8); p = o + d * .22 * y ** 2 + UP * h * y; e = unit(rng.normal(size=3) * [1, 0, 1])
            u = np.linspace(0, 1, 5)[:, None]; m = p + e * .28 * u - UP * (.42 * u ** 2 - .16 * u); w = np.cross(e, UP) * .010
            V = np.stack([m - w * (1 - u * .8), m + w * (1 - u * .8)], 1).reshape(-1, 3)
            t.add(V, [[2 * j + a for a in tri] for j in range(4) for tri in ((0, 1, 2), (1, 3, 2))], [.84, .74, .48], .15, np.tile(unit(e + UP), (10, 1)))
    return t.done()


def fibre(l):
    rng = np.random.default_rng(8); t = Thing()
    for _ in range(46 if l else 16):
        s = np.linspace(-1, 1, 14 if l else 7)[:, None]
        y, z, bow = rng.normal() * .010, rng.normal() * .010, rng.uniform(.6, 1.3)
        fan = 1 + 2.4 * np.abs(s) ** 3
        t.tube(np.concatenate([s * .19 * rng.uniform(.8, 1.1), y * fan - .05 * bow * s ** 2, z * fan + .012 * np.sin(s * 5 + y * 90)], 1), .0021 if l else .004,
               mix([.62, .55, .30], [.90, .82, .58], rng.random()), .25, 4)
    s = np.linspace(0, 1, 40)
    t.tube(np.stack([.012 * np.sin(s * 4) - .004, .018 * np.cos(s * 19), .018 * np.sin(s * 19)], 1), .0035, [.72, .62, .36], .2, 5)
    return t.done()


def cord(t, line, thick, l, tones=([.66, .53, .30], [.86, .74, .47])):
    """Two strands twisted round each other."""
    line = np.asarray(line, float); d = unit(np.gradient(line, axis=0))
    a = unit(np.cross(d, UP) + 1e-6); b = np.cross(d, a)
    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))]) / thick * 1.25
    for k in (0, np.pi):
        t.tube(line + (a * np.cos(run + k)[:, None] + b * np.sin(run + k)[:, None]) * thick * .52, thick * .60, tones[int(k > 0)], .16, 5 if l else 3)
    return t


def string(l):
    s = np.linspace(0, 1, 420 if l else 110); q = s * 2 * np.pi * 5.2
    r = .058 + .007 * np.sin(q * .41) + .004 * np.sin(q * 1.7)
    line = np.stack([np.cos(q) * r * 1.2, .010 * np.sin(q * .63) + .012 * (s - .5), np.sin(q) * r], 1)
    tail = np.linspace(0, 1, 60 if l else 16)[1:, None]
    line = np.concatenate([line, line[-1] + tail * [.05, -.03, .06] + np.sin(tail * 6) * [.012, 0, 0]])
    return cord(Thing(), line, .0042, l).done()


def shell(l, hole=False):
    v, f = ball(4 if l else 3)
    p = v * [.066, .080, .066] * (1 + .05 * v[:, 1:2] * -1)
    pore = np.array([vnoise(*(q * 38), 51) for q in v])
    c = mix([.72, .61, .43], [.90, .82, .66], .5 + .9 * noise(v, .5, 52)) * (1 - .55 * np.clip(pore - .22, 0, 1))[:, None]
    shine = np.full(len(v), .5)
    if hole:
        r = np.hypot(v[:, 0], v[:, 2]); top = v[:, 1] > 0
        inside = top & (r < .17)
        p[inside, 1] -= .030 * (1 - (r[inside] / .17) ** 4)
        c[inside] = [.05, .035, .025]; shine[inside] = .05
        rim = top & (r >= .17) & (r < .24); c[rim] = [.99, .97, .90]
    return p, f, c, shine


def egg(l):
    return Thing().add(*shell(l)).done()


def flask(l):
    return Thing().add(*shell(l, True)).done()


def plug(t, l):
    rng = np.random.default_rng(9)
    return t.blades(rng, 40 if l else 14, .045, .0024, .010, .5, *GOLD, base=.066, steps=3)


def fullflask(l):
    return plug(Thing().add(*shell(l, True)), l).done()


def net(t, l):
    """A string net knotted round the shell, with a loop to hang it by."""
    def skin(q, y):
        r = np.sqrt(np.clip(1 - (y / .080) ** 2, 0, 1)) * .066 * (1 - .05 * y / .08) + .0022
        return np.stack([np.cos(q) * r, y, np.sin(q) * r], 1)
    s = np.linspace(0, 1, 56 if l else 18)
    y = -.076 + s * .134
    for k in range(7):
        for way in (1, -1):
            cord(t, skin(k * 2 * np.pi / 7 + way * s * 2.7, y), .0016, l)
    q = np.linspace(0, 2 * np.pi, 80 if l else 20)
    cord(t, skin(q, np.full(len(q), .058)), .0026, l)
    u = np.linspace(0, np.pi, 90 if l else 24)
    cord(t, np.stack([np.cos(u) * .038, .058 + np.sin(u) * .17, .012 * np.sin(u * 2)], 1), .0030, l)
    return t


def netbag(l):
    """A looped string bag: an open mesh that sags, a drawn mouth and a long strap."""
    t = Thing()
    def skin(q, u):  # u: 0 at the bottom, 1 at the mouth
        r = .105 * np.sin(np.pi * np.clip(.04 + u * .80, 0, 1)) ** .62 * (1 + .06 * np.sin(q * 3 + 1))
        return np.stack([np.cos(q) * r, -.13 + .19 * u + .012 * np.sin(q * 2) * u, np.sin(q) * r * .72], 1)
    s = np.linspace(0, 1, 30 if l else 14)
    for k in range(12):
        for way in (1, -1):
            cord(t, skin(k * 2 * np.pi / 12 + way * s * 2.2, s), .0019, l)
    q = np.linspace(0, 2 * np.pi, 90 if l else 24)
    for u, w in ((1.0, .0036), (.97, .0030), (.06, .0022)):
        cord(t, skin(q, np.full(len(q), u)), w, l)
    u = np.linspace(0, np.pi, 100 if l else 26)
    cord(t, np.stack([np.cos(u) * .062, .058 + np.sin(u) * .20, .02 * np.sin(u * 2)], 1), .0046, l)
    return t.done()


def netflask(l):
    return net(Thing().add(*shell(l, True)), l).done()


def fullnetflask(l):
    return plug(net(Thing().add(*shell(l, True)), l), l).done()


def torch(l):
    t = branch(Thing(), l); rng = np.random.default_rng(12)
    s = np.linspace(0, 1, 170 if l else 60); q = s * 2 * np.pi * 9
    x = .20 + s * .19; r = .030 + .012 * np.sin(s * np.pi)
    cx = np.stack([x, .05 * np.sin(x / .42 * 2.3) + .02 * np.sin(x / .42 * 6), .035 * np.cos(x / .42 * 3.1)], 1)
    t.tube(cx[::8], r[::8] * .97, [.62, .43, .16], .08, 12)
    for k in range(5 if l else 2):
        w = q + k * 1.3
        t.tube(cx + np.stack([0 * s, np.cos(w) * r, np.sin(w) * r], 1), .0042, mix(*GOLD, rng.random()), .12, 4)
    for _ in range(70 if l else 24):
        a = rng.random() * 6.28; o = cx[int(rng.uniform(.1, .99) * len(s))]; d = np.array([.4 + rng.random(), np.cos(a) * .5, np.sin(a) * .5]); u = np.linspace(0, 1, 4)[:, None]
        t.tube(o + np.array([0, np.cos(a), np.sin(a)]) * .036 + u * unit(d) * rng.uniform(.03, .09), .0014, mix(*GOLD, rng.random()), .12, 3)
    return t.done()


def splint(l):
    """Two straight sticks and a string wound round them."""
    t = branch(branch(Thing(), l, .36, .015), l, .34, .013)
    for v in t.v[len(t.v) // 2:]:
        v += [0, .012, .052]
    for x in (-.11, .0, .11):
        s = np.linspace(0, 1, 90 if l else 26); q = s * 2 * np.pi * 4
        cord(t, np.stack([x + (s - .5) * .030, .006 + np.sin(q) * .040, .026 + np.cos(q) * .058], 1), .0028, l)
    return t.done()


def cockle(t, l, at=(0., 0, 0), turn=0., size=1.0):
    """A ribbed seashell with a hole worn through near the hinge."""
    m, k = (26, 64) if l else (12, 34)
    u, q = np.meshgrid(np.linspace(.03, 1, m), np.linspace(-1.12, 1.12, k), indexing="ij")
    rib = np.cos(q * 26) * .5 + .5
    r = u * (.052 - .010 * np.abs(q) ** 2) * (1 + .035 * rib * u)
    dome = .021 * np.sqrt(np.clip(1 - (u * .97) ** 2.4, 0, 1)) * (1 - .22 * np.abs(q)) + .0016 * rib * u
    c = mix([.80, .52, .38], [.97, .90, .80], .5 + .5 * np.sin(u * 21 + .4 * np.sin(q * 5))) * (.82 + .2 * rib[..., None])
    i = np.arange(m * k).reshape(m, k); a, b, d, e = (x.ravel() for x in (i[:-1, :-1], i[1:, :-1], i[:-1, 1:], i[1:, 1:]))
    f = np.concatenate([np.stack([a, b, d], 1), np.stack([b, e, d], 1)])
    hole = np.hypot(u - .22, q * .22) < (.075 if l else .10)
    f = f[~hole.ravel()[f].any(1)]
    spin = np.array([[np.cos(turn), 0, np.sin(turn)], [0, 1, 0], [-np.sin(turn), 0, np.cos(turn)]])
    for inner in (False, True):
        v = np.stack([np.sin(q) * r, dome - .0016 * inner - .010, np.cos(q) * r - .022], -1).reshape(-1, 3) * size
        t.add(v @ spin.T + at, f[:, ::-1] if inner else f, [.95, .84, .80] if inner else c.reshape(-1, 3), .75 if inner else .45)
    return t


def seashell(l):
    return cockle(Thing(), l).done()


def beads(l):
    """Two shells on a loop of string."""
    t = Thing(); u = np.linspace(0, 2 * np.pi, 110 if l else 40)
    cord(t, np.stack([np.cos(u) * .085, .012 * np.sin(u * 3), np.sin(u) * .105 - .02], 1), .0026, l)
    cockle(t, l, (-.026, .012, .088), .25, .92)
    return cockle(t, l, (.030, .016, .086), -.30, .80).done()


def blade(l):
    """A stone edge set in the split end of a stick and bound there."""
    t = branch(Thing(), l, .34, .015)
    v, n, c, f = flake(l)
    long = np.argmax(np.ptp(v, 0)); order = [long] + [k for k in np.argsort(-np.ptp(v, 0)) if k != long]
    v, n = v[:, order], n[:, order]
    if np.linalg.det(np.eye(3)[order]) < 0:
        v[:, 2], n[:, 2] = -v[:, 2], -n[:, 2]
    v = v - (v.min(0) + v.max(0)) / 2
    v = v * (.13 / np.ptp(v[:, 0]))
    t.add(v + [.385, .032, -.035], f, c[:, :3], c[:, 3], n)
    for x in (.298, .324):
        k = x / .34; y0, z0 = .05 * np.sin(k * 2.3) + .02 * np.sin(k * 6), .035 * np.cos(k * 3.1)
        s = np.linspace(0, 1, 90 if l else 26); q = s * 2 * np.pi * 5
        cord(t, np.stack([x + (s - .5) * .026, y0 + np.sin(q) * .019, z0 + np.cos(q) * .020], 1), .0028, l)
    return t.done()


def nest(l):
    rng = np.random.default_rng(14); t = Thing()
    for _ in range(170):
        q, r = rng.random() * 6.28, rng.uniform(.27, .50); s = np.linspace(-1, 1, 5)
        a = q + s * rng.uniform(.25, .7); rr = r + .06 * s * rng.normal()
        h = .10 * np.exp(-((r - .37) / .09) ** 2)
        t.tube(np.stack([np.cos(a) * rr, h + .02 * rng.normal() + .02 * s * rng.normal(), np.sin(a) * rr], 1), .0055, mix([.40, .30, .17], [.80, .64, .36], rng.random()), .08, 4)
    v, f = ball(3)
    t.add(v * [.33, .035, .33], f, [.55, .40, .24], .05)
    for _ in range(9):  # a few feathers
        q = rng.random() * 6.28; p = np.array([np.cos(q) * .34, .10, np.sin(q) * .34]); d = unit(rng.normal(size=3) * [1, .3, 1]); w = np.cross(d, UP) * .018
        t.add([p - d * .07, p - w, p + w, p + d * .08], [[0, 2, 1], [1, 2, 3]], [.88, .86, .82], .2, np.tile(UP, (4, 1)))
    return t.done()


MADE = {f.__name__: f for f in (stone, flint, pyrite, flake, wood, drygrass, tussock, reeds, fibre, string, egg, flask, fullflask, netflask, fullnetflask, netbag, torch, splint, blade, beads, nest)}
MADE["shell"] = seashell

if __name__ == "__main__":
    blob, info = b"", {}
    for name, make in MADE.items():
        info[name] = {}
        for key, fine in (("held", True), ("lying", False)):
            v, n, c, f = make(fine)
            rgba = (np.clip(c, 0, 1) ** np.array([1 / 2.2, 1 / 2.2, 1 / 2.2, 1]) * 255).round().astype(np.uint8)
            info[name][key] = {"off": len(blob), "verts": len(v), "tris": len(f)}
            info[name]["size"] = [round(float(x), 3) for x in np.concatenate([v.min(0), v.max(0)])]
            blob += v.astype("<f4").tobytes() + n.astype("<f4").tobytes() + rgba.tobytes() + f.astype("<i4").tobytes()
        print(f"  {name}: {info[name]['held']['tris']} / {info[name]['lying']['tris']} triangles")
    pack("things.bin", blob)
    json.dump(info, open(os.path.join(OUT, "things.json"), "w"), separators=(",", ":"))
