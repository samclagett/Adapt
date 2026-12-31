"""Simpler versions of every heavy shape, for when it is far away. Run last, after bake.py and things.py.
The game keeps one set of corners and swaps the list of triangles, so these cost almost no room."""
import gzip
import json
import os
import numpy as np
from ctypes import POINTER, c_float, c_size_t, c_ubyte, c_uint
from meshoptimizer._loader import lib
from common import OUT, pack

SOLID = ("aloe", "log", "bleached", "bridge", "cobbles", "scree", "wrack", "driftlog", "boulder", "struck", "whale")  # loose leaves have no surface to simplify
meta = json.load(open(os.path.join(OUT, "world.json")))
blob, off, book = [], 0, {}


def simplify(dst, f, v, a, weights, err, option):
    """The wrapper that ships with the library passes its numbers on wrongly, so call it directly. 4 means err is in metres;
    the weights are measured against a shape shrunk to size one."""
    ints, floats = POINTER(c_uint), POINTER(c_float)
    call = lib.meshopt_simplifyWithAttributes
    call.argtypes = [ints, ints, c_size_t, floats, c_size_t, c_size_t, floats, c_size_t, floats, c_size_t, POINTER(c_ubyte), c_size_t, c_float, c_uint, floats]
    call.restype = c_size_t
    return call(dst.ctypes.data_as(ints), f.ctypes.data_as(ints), len(f), v.ctypes.data_as(floats), len(v), 12, a.ctypes.data_as(floats), 28,
                weights.ctypes.data_as(floats), 7, None, 3, err, 4 | option, None)


def lods(key, data, at, verts, tris, steps, lock, attr=(.6, .6, .6, .8, .5, .8, .8)):
    """Each step is the largest mistake allowed, in metres."""
    global off
    v = np.frombuffer(data, "<f4", verts * 3, at).reshape(-1, 3).copy()
    n = np.frombuffer(data, "<f4", verts * 3, at + verts * 12).reshape(-1, 3)
    c = np.frombuffer(data, np.uint8, verts * 4, at + verts * 24).reshape(-1, 4) / 255
    f = np.frombuffer(data, "<u4", tris * 3, at + verts * 28).copy()
    a = np.concatenate([n, c], 1).astype("<f4")
    out, before = [], len(f)
    for err in steps:
        dst = np.zeros_like(f)
        k = simplify(dst, f, v, a, np.array(attr, np.float32) * err / np.ptp(v, 0).max(), err, 1 if lock else 8)
        if k < 3 or k > before * .8:
            continue
        raw = dst[:k].astype("<i4").tobytes()
        out.append([err, off, int(k)])
        blob.append(raw); off += len(raw); before = k
    if out:
        book[key] = out
    return [tris] + [o[2] // 3 for o in out]


for name, steps in (("coast", (.12, .3, .7, 1.6)), ("mid", (.8, 2, 5, 12)), ("far", (6, 15, 35, 80))):
    data = gzip.decompress(open(os.path.join(OUT, name + ".bin"), "rb").read())
    total = {}
    for i, p in enumerate(meta[name]):
        r = lods(f"{name}:{i}", data, p["off"], p["verts"], p["tris"], steps, True)
        for j in range(5):
            total[j] = total.get(j, 0) + r[min(j, len(r) - 1)]
    print(name, list(total.values()))
for kind, p in meta["plants"].items():
    if kind.startswith(SOLID):
        data = gzip.decompress(open(os.path.join(OUT, f"plant_{kind}.bin"), "rb").read())
        print(kind, lods("plant_" + kind, data, 0, p["verts"], p["tris"], (.01, .025, .06, .14, .3), False))
for kind, p in meta["gates"].items():
    data = gzip.decompress(open(os.path.join(OUT, f"gate_{kind}.bin"), "rb").read())
    print(kind, lods("gate_" + kind, data, 0, p["verts"], p["tris"], (.012, .03, .07), False))
data, info = gzip.decompress(open(os.path.join(OUT, "things.bin"), "rb").read()), json.load(open(os.path.join(OUT, "things.json")))
for kind, p in info.items():
    p = p["lying"]
    print(kind, lods("thing_" + kind, data, p["off"], p["verts"], p["tris"], (.002, .006, .016, .035), False))
pack("slim.bin", b"".join(blob))
json.dump(book, open(os.path.join(OUT, "slim.json"), "w"), separators=(",", ":"))
