"""Shared shape of the coast: noise, the land outline and the numbers every stage agrees on.

World axes match Godot: +x is inland (east), +z is south, y is up, metres, sea level 0.
"""
import gzip
import os
import numpy as np
from numba import njit, prange

HERE = os.path.dirname(os.path.abspath(__file__))
CACHE = os.path.join(HERE, "cache")
OUT = os.path.join(HERE, "..", "game", "world")
os.makedirs(CACHE, exist_ok=True)
os.makedirs(OUT, exist_ok=True)

SUN = np.array([-0.80, 0.30, 0.52])
SUN /= np.linalg.norm(SUN)

# The walkable coast is a true volume (it can overhang); this is its box.
X0, X1, Y0, Y1, Z0, Z1 = -170, 230, -14, 146, -200, 200

# Edge of the high land, seen from above, north to south.
LAND = np.array([(-300, -9000), (-500, -4200), (-900, -2700), (-1500, -2300), (-2500, -2250), (-2750, -1900),
                 (-2300, -1650), (-1300, -1600), (-560, -1250), (-150, -620), (-75, -260),
                 (-95, -180), (-122, -122), (-72, -90), (-20, -80), (24, -64), (43, -40), (47, 0), (43, 36),
                 (37, 62), (32, 84), (8, 103), (-32, 112), (-60, 124), (-50, 160), (-20, 230), (60, 420), (-60, 900), (300, 2200),
                 (900, 4200), (1500, 9000), (12000, 9000), (12000, -9000)], float)

# The easy way up: a green valley climbing from the beach to the upland in steps. x, floor height, z
VALLEY = np.array([(26, 4.2, -7), (36, 6.2, -7), (54, 14.5, -8), (74, 24.5, -8), (98, 28.5, -8), (124, 40, -5), (142, 48.5, -2),
                   (158, 51, 1), (184, 63, 5), (204, 70, 8)], float)

# The adventurous way: through the sea cave, out into the valley, along a ledge, behind the waterfall and up.
ROUTE = np.array([(66, 3.0, 47), (82, 6.5, 53), (96, 11, 47), (100, 16, 33), (92, 21, 20), (81, 24, 7), (78, 25.2, -4), (84, 26.4, -12),
                  (71, 30.5, -19), (61, 35, -25), (54, 38, -31), (55, 41, -42), (45, 43.4, -53), (31, 45.6, -61), (15, 48, -70), (-5, 50.3, -78),
                  (-26, 52.6, -85), (-46, 55.5, -94), (-52, 57.8, -106), (-40, 60.8, -113), (-20, 63.4, -116), (0, 65.4, -116), (20, 67.2, -114)], float)

# Worn paths on top: from the head of the valley to the meadow, and on to the lookout.
UPLAND = np.array([(204, 8), (190, -22), (160, -56), (120, -88), (70, -108), (20, -114)], float)
TRAIL = np.array([(20, -114), (8, -129), (-45, -134), (-95, -125), (-138, -121)], float)

# Animal trails through the low forest: from where you wake to the cave, to the foot of the valley, and to the stream.
SHORE = np.array([(2, 50), (7, 41), (15, 33), (25, 29), (36, 29), (47, 31)], float)
GROVE = np.array([(25, 29), (32, 20), (28, 10), (22, 1), (25, -7)], float)
BROOK = np.array([(25, -7), (18, -14), (21, -24), (20, -33), (26, -39)], float)
COVE = np.array([(2, 50), (0, 60), (1, 75), (9, 84), (19, 87)], float)
SEAWARD = np.array([(25, -7), (17, -5), (9, -8)], float)


def _vale():
    """The way up the valley winds between the trees instead of running straight."""
    run = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(VALLEY[:, ::2], axis=0).T))])
    s = np.arange(0, run[-1], 4.0)
    x, z = np.interp(s, run, VALLEY[:, 0]), np.interp(s, run, VALLEY[:, 2])
    calm = np.clip(s / 16, 0, 1) * np.clip((run[-1] - s) / 20, 0, 1)
    return np.concatenate([np.stack([x, z + calm * (4.6 * np.sin(s / 8.6) + 1.2 * np.sin(s / 3.7))], 1), VALLEY[-1:, ::2]])


VALE = _vale()
# Places where the forest stands back: x, z, radius
GLADES = np.array([(37, -37, 9), (17, -27, 4), (45, 32, 11), (41, 20, 6), (32, 0, 4.5), (100, -13, 8), (80, -6, 4), (181, 1, 9), (2, -127, 23), (-130, -121, 17),
                   (-60, -132, 9), (120, -88, 6)], float)

# One thing to steer by in every area, tall or bright enough to be seen from the next one: x, height to look down from, z, turn, size
LANDMARKS = {"flame": (32, 9, 1.5, .6, 1.15), "bleached": (40.5, 9, 20.5, 2.2, 1.0), "mother": (100, 45, -13.5, 0, 1.0), "lone": (-1, 100, -121, .4, 1.0), "whale": (-9, 9, 87, .5, 1.0), "struck": (46.6, 14, -3.6, 1.2, 1.0)}
BRIDGE = np.array([(66, 31.5, -21), (67.5, 28.5, 7)], float)  # a giant that fell from one side of the valley to the other


def region(x, y, z):
    """Which part of the coast a plant stands in. Every area has its own mix, colour and openness."""
    a = np.zeros(len(x), int)
    low = y < 14
    a[low & (z > 8)] = 1                      # wind-bent low wood behind the beach, golden and dry
    a[low & (z <= 8)] = 3                     # lush foot of the valley, broad leaves
    a[low & (z < -17)] = 2                    # the falls: tree ferns and moss, dark and wet
    a[low & (z > 67)] = 9                     # the bone cove: open dune, dark rock, gold grass
    vale = ~low & (np.abs(z) < 26) & (x > 26)
    a[vale & (x < 112)] = 3
    a[vale & (x >= 112)] = 4                  # upper valley: sunlit steps of aloes and grass
    high = (y >= 44) & (z < -26)
    a[high & (x > 64)] = 5                    # the tall forest: bare columns over a floor of ferns
    a[high & (x <= 64)] = 6                   # meadow and its ring of trees
    a[high & (x < -28)] = 7                   # the headland, everything combed by the wind
    a[~low & ~vale & (z > 0)] = 8             # out of reach
    return a




def _bend(points, step=2.0):
    """A smooth line through the points, evenly spaced: x, water height, z."""
    p = np.array(points, float); p = np.concatenate([2 * p[:1] - p[1:2], p, 2 * p[-1:] - p[-2:-1]])
    out = []
    for i in range(1, len(p) - 2):
        n = max(2, int(np.linalg.norm(p[i + 1, ::2] - p[i, ::2]) / step)); t = np.arange(n)[:, None] / n
        a, b, c, d = p[i - 1], p[i], p[i + 1], p[i + 2]
        out.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    q = np.concatenate(out + [p[-2:-1]])
    q[:, 1] = np.minimum.accumulate(q[:, 1])  # water only ever goes down
    return q


# Running water as x, height of its surface, z. The land is carved to hold it, never the other way round.
RIVER = _bend([(420, 112, -60), (330, 99, -34), (250, 90, -47), (222, 91.5, -42), (211.5, 91, -39), (209.0, 90, -38.5), (207.0, 78, -38), (196, 76.4, -40), (178, 73.0, -46), (168, 70.6, -44), (160, 69.0, -41), (142, 66.6, -50),
               (124, 65.9, -57), (106, 65.3, -53), (90, 64.7, -58), (74, 64.0, -55), (62, 63.3, -46), (54, 62.7, -40.5), (44, 62.3, -37.5)])
STREAM = _bend([(40, 1.5, -38), (31, 1.45, -35.5), (24, 1.38, -36), (17.5, 1.28, -31.5), (13.5, 1.2, -25.5), (6.5, 1.08, -26.5), (-2, .92, -22), (-10, .74, -24.5), (-19, .52, -19), (-29, .26, -20.5), (-39, -.02, -15), (-50, -.6, -15), (-70, -5, -12)], 1.2)
RIVER_HALF, STREAM_HALF = 3.0, 1.5
# What closes the two ways up: a flood jam of dead thorn in the narrows, and living roots across the cave's back door.
JAM = np.array([51.5, 13.4, -7.6])  # middle of the narrows, on the ground
VINES = np.array([98.6, 16.7, 30.7])
FALL = np.array([47.0, -38.0])


@njit(cache=True)
def hash3(i, j, k, seed):
    n = (i * 374761393 + j * 668265263 + k * 2147483647 + seed * 1274126177) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFFFF) / 16777215.0


@njit(cache=True)
def _grad(i, j, k, seed, x, y, z):
    h = int(hash3(i, j, k, seed) * 4095.0)
    a = (h & 63) * 0.09817477
    c = ((h >> 6) & 63) / 31.5 - 1.0
    r = np.sqrt(max(0.0, 1 - c * c))
    return r * np.cos(a) * x + c * y + r * np.sin(a) * z


@njit(cache=True)
def vnoise(x, y, z, seed=0):
    """Smooth gradient noise, roughly -1..1."""
    i, j, k = int(np.floor(x)), int(np.floor(y)), int(np.floor(z))
    x, y, z = x - i, y - j, z - k
    u, v, w = x * x * x * (x * (x * 6 - 15) + 10), y * y * y * (y * (y * 6 - 15) + 10), z * z * z * (z * (z * 6 - 15) + 10)
    r = 0.0
    for a in range(2):
        for b in range(2):
            for c in range(2):
                r += _grad(i + a, j + b, k + c, seed, x - a, y - b, z - c) * (u if a else 1 - u) * (v if b else 1 - v) * (w if c else 1 - w)
    return max(-1.0, min(1.0, r * 1.75))


@njit(cache=True)
def fbm(x, y, z, octaves=4, seed=0):
    a, s = 0.5, 0.0
    for o in range(octaves):
        s += a * vnoise(x, y, z, seed + o)
        x, y, z, a = (x * 0.8 - z * 0.6) * 2.03 + 3.1, y * 2.03 + 1.7, (x * 0.6 + z * 0.8) * 2.03 + 5.3, a * 0.5
    return s


@njit(cache=True)
def ridged(x, y, z, octaves=5, seed=0):
    a, s, w = 0.5, 0.0, 1.0
    for o in range(octaves):
        n = 1 - abs(vnoise(x, y, z, seed + o))
        n = n * n * w
        w = min(1.0, max(0.0, n * 1.8))
        s += a * n
        x, y, z, a = (x * 0.8 - z * 0.6) * 2.07 + 7.7, y * 2.07 + 3.3, (x * 0.6 + z * 0.8) * 2.07 + 1.9, a * 0.5
    return s


@njit(cache=True)
def sstep(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


@njit(cache=True)
def land_dist(px, pz, poly):
    """Signed distance to the land outline, positive inland."""
    best, inside, n = 1e18, False, len(poly)
    for i in range(n):
        ax, az = poly[i]
        bx, bz = poly[(i + 1) % n]
        ex, ez, wx, wz = bx - ax, bz - az, px - ax, pz - az
        t = min(1.0, max(0.0, (wx * ex + wz * ez) / (ex * ex + ez * ez)))
        dx, dz = wx - ex * t, wz - ez * t
        best = min(best, dx * dx + dz * dz)
        if (az > pz) != (bz > pz) and px < (bx - ax) * (pz - az) / (bz - az) + ax:
            inside = not inside
    d = np.sqrt(best)
    return d if inside else -d


@njit(cache=True)
def line_near(px, pz, line):
    """Distance to a 2D line, and how far along it (in points) the nearest place is."""
    best, at = 1e18, 0.0
    for i in range(len(line) - 1):
        ax, az = line[i]
        ex, ez = line[i + 1][0] - ax, line[i + 1][1] - az
        t = min(1.0, max(0.0, ((px - ax) * ex + (pz - az) * ez) / (ex * ex + ez * ez)))
        d = (px - ax - ex * t) ** 2 + (pz - az - ez * t) ** 2
        if d < best:
            best, at = d, i + t
    return np.sqrt(best), at


@njit(cache=True)
def warp_dist(x, z, poly):
    """The land outline, roughened."""
    d = land_dist(x + 9 * vnoise(x / 38, 0.5, z / 38, 11), z + 9 * vnoise(x / 38, 0.5, z / 38, 12), poly)
    return d + 3.5 * vnoise(x / 13, 0.5, z / 13, 13)


@njit(cache=True)
def plateau(x, z, s):
    """Height of the high land just behind the cliffs, with rock spires standing on it."""
    t = 74 + 12 * vnoise(x / 62, 0.5, z / 62, 21) + 4 * vnoise(x / 21, 0.5, z / 21, 22) + 0.05 * max(0.0, s)
    calm = min(1.0, max(0.0, (np.sqrt((x + 20) ** 2 * 0.5 + (z + 116) ** 2) - 20) / 22))
    calm *= sstep(9, 20, line_near(x, z, UPLAND)[0]) * sstep(24, 40, line_near(x, z, VALLEY[:, ::2])[0])
    spire = max(0.0, vnoise(x / 19, 0.5, z / 19, 23) - 0.52) * sstep(5, 16, s) * calm
    t += 105 * min(spire, 0.36) * (0.6 + 0.4 * vnoise(x / 4, 0.5, z / 4, 24))
    return min(t, 143.0) - 9 * np.exp(-max(0.0, s) / 7)


@njit(cache=True)
def valley(x, z, top):
    """Height of the valley floor and its rising sides, blending into the upland at its head."""
    d, at = line_near(x, z, VALLEY[:, ::2])
    i = min(int(at), len(VALLEY) - 2)
    y = VALLEY[i, 1] + (VALLEY[i + 1, 1] - VALLEY[i, 1]) * (at - i)
    y += (top - y) * sstep(len(VALLEY) - 2.2, len(VALLEY) - 1.0, at)
    wide = (9 + 3 * vnoise(x / 14, 0.5, z / 14, 26)) * (1 - 0.64 * narrows(x))
    return y, max(0.0, d - wide), d


@njit(cache=True)
def water_at(x, z, line):
    """Distance to running water and the height of its surface there."""
    best, y = 1e18, 0.0
    for i in range(len(line) - 1):
        ax, az = line[i, 0], line[i, 2]
        ex, ez = line[i + 1, 0] - ax, line[i + 1, 2] - az
        t = min(1.0, max(0.0, ((x - ax) * ex + (z - az) * ez) / (ex * ex + ez * ez)))
        d = (x - ax - ex * t) ** 2 + (z - az - ez * t) ** 2
        if d < best:
            best, y = d, line[i, 1] + (line[i + 1, 1] - line[i, 1]) * t
    return np.sqrt(best), y


@njit(cache=True)
def channel(h, x, z, line, half, deep, rim, reach):
    """Cuts a bed for the water into ground of height h, and raises banks wherever the ground is too low to hold it."""
    d, y = water_at(x, z, line)
    if d > half + reach + 2:
        return h
    bed = y - deep + (deep + rim) * sstep(half - 0.7, half + 1.5, d)
    away = sstep(half + 1.0, half + reach, d)
    return bed + (max(h, y + rim) - bed) * away if h < y + rim else bed + (h - bed) * away


@njit(cache=True)
def rim_wall(x, z):
    """A scarp of bare rock closes off the high land, so the edge of this place is a real edge."""
    u = max(max(x - 208.0, abs(z) - 172.0), min(z - 15.0, x - 124.0))
    t = u + 1.6 * vnoise(x / 9, 0.5, z / 9, 27)
    return (21 + 5 * vnoise(x / 13, 0.5, z / 13, 28)) * sstep(0.0, 3.4, t) * (1 - sstep(14, 22, u))


@njit(cache=True)
def narrows(x):
    """The valley pinches between two walls just above the beach."""
    return np.exp(-((x - 51.0) / 6.5) ** 2)


@njit(cache=True)
def low_ground(x, z, s):
    """Beach and sea bed."""
    zz = z + 2 - min(max(z - 34, 0.0), 44.0)  # the bay runs on south into a second cove
    bay = 1 - sstep(62, 92, np.sqrt(x ** 2 * 0.55 + zz ** 2))
    beach = 5.2 + s * 0.118  # the dune under the cliffs, then a long shelf of open sand, then the sea
    if s < -17:
        beach = 3.19 + (s + 17) * 0.048
    if s < -84:
        beach = -0.03 + (s + 84) * 0.085
    beach += 0.35 * vnoise(x / 17, 0.5, z / 17, 31)
    sea = -9 - 3 * vnoise(x / 40, 0.5, z / 40, 32) + max(s, -30.0) * 0.08
    h = sea + (beach - sea) * bay
    h += (3.5 + 3 * vnoise(x / 9, 0.5, z / 9, 33)) * np.exp(min(0.0, s) / 6)
    r = reef(x, z)
    if r > 0:  # a flat of black rock the waves have planed off, full of pools
        hole = sstep(0.10, 0.42, vnoise(x / 4.2, 0.5, z / 4.2, 34) + 0.35 * vnoise(x / 1.9, 0.5, z / 1.9, 35))
        h += (0.66 + 0.30 * vnoise(x / 2.6, 0.5, z / 2.6, 36) + 0.35 * sstep(-14.0, 4.0, x) - 1.45 * hole - h) * r
    return max(h, -13.0)


@njit(cache=True)
def reef(x, z):
    """The rock platform that runs out to sea from the spur between the two coves."""
    q = np.sqrt(((x + 20.0) / 27.0) ** 2 + ((z - 71.0) / 10.5) ** 2) + 0.20 * vnoise(x / 8, 0.5, z / 8, 37)
    return 1 - sstep(0.80, 1.02, q)


def pack(name, data):
    """Gzipped, because the game downloads this over a phone connection."""
    with open(os.path.join(OUT, name), "wb") as fh:
        fh.write(gzip.compress(data, 9, mtime=0))


def write(name, arr):
    pack(name, arr.tobytes())
    print(f"  {name}: {arr.nbytes / 1e6:.2f} MB")
