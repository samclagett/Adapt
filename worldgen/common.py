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
                 (20, 66), (-30, 86), (-58, 112), (-50, 160), (-20, 230), (60, 420), (-60, 900), (300, 2200),
                 (900, 4200), (1500, 9000), (12000, 9000), (12000, -9000)], float)

# Walking route: out of the sea cave, along the cliff, behind the waterfall, up to the top.
ROUTE = np.array([(66, 3.0, 47), (82, 6.5, 53), (96, 11, 47), (100, 16, 33), (92, 21, 20), (74, 25, 9), (58, 28.5, 1),
                  (45.5, 31, -6), (45.5, 34, -17), (54, 38, -29), (55, 41, -42), (45, 45, -53), (31, 49, -61),
                  (15, 53, -70), (-5, 57, -78), (-26, 61, -85), (-46, 66, -94), (-52, 70, -106), (-40, 75, -113),
                  (-20, 82, -116), (0, 89, -116), (20, 96, -114)], float)

# From the head of the path along the headland to the lookout.
TRAIL = np.array([(20, -114), (8, -129), (-45, -134), (-95, -125), (-138, -121)], float)

RIVER = np.array([(420, -60), (330, -20), (240, -45), (180, -20), (130, -48), (90, -30), (62, -37), (48, -38)], float)
STREAM = np.array([(40, -38), (28, -34), (12, -26), (-8, -24), (-28, -18), (-60, -14)], float)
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
    t = 96 + 15 * vnoise(x / 62, 0.5, z / 62, 21) + 4 * vnoise(x / 21, 0.5, z / 21, 22) + 0.05 * max(0.0, s)
    calm = min(1.0, max(0.0, (np.sqrt((x + 20) ** 2 * 0.5 + (z + 116) ** 2) - 20) / 22))
    spire = max(0.0, vnoise(x / 19, 0.5, z / 19, 23) - 0.52) * sstep(5, 16, s) * calm
    t += 105 * min(spire, 0.36) * (0.6 + 0.4 * vnoise(x / 4, 0.5, z / 4, 24))
    return min(t, 143.0) - 9 * np.exp(-max(0.0, s) / 7)


@njit(cache=True)
def low_ground(x, z, s):
    """Beach and sea bed."""
    bay = 1 - sstep(62, 92, np.sqrt((x - 0) ** 2 * 0.55 + (z + 2) ** 2))
    beach = 5.2 + s * 0.118
    if s < -45:
        beach = -0.11 + (s + 45) * 0.075
    beach += 0.35 * vnoise(x / 17, 0.5, z / 17, 31)
    sea = -9 - 3 * vnoise(x / 40, 0.5, z / 40, 32) + max(s, -30.0) * 0.08
    h = sea + (beach - sea) * bay
    h += (3.5 + 3 * vnoise(x / 9, 0.5, z / 9, 33)) * np.exp(min(0.0, s) / 6)
    return max(h, -13.0)


def pack(name, data):
    """Gzipped, because the game downloads this over a phone connection."""
    with open(os.path.join(OUT, name), "wb") as fh:
        fh.write(gzip.compress(data, 9, mtime=0))


def write(name, arr):
    pack(name, arr.tobytes())
    print(f"  {name}: {arr.nbytes / 1e6:.2f} MB")
