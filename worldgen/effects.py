"""Short sounds for your hands: picking up, knocking, twisting, drinking. Writes game/world/do_*.ogg."""
import os
import subprocess
import numpy as np
from common import OUT

R = 32000
rng = np.random.default_rng(8)


def save(name, x, level=.8):
    x = np.asarray(x) / (np.abs(x).max() + 1e-9) * level
    x[-400:] *= np.linspace(1, 0, 400)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(R), "-ac", "1", "-i", "-", "-c:a", "libvorbis", "-q:a", "3",
                    os.path.join(OUT, f"do_{name}.ogg")], input=(x * 32767).astype("<i2").tobytes(), check=True)


def hush(n, lo, hi):
    f = np.fft.rfftfreq(n, 1 / R)
    x = np.fft.irfft(np.fft.rfft(rng.normal(size=n)) * np.exp(-((np.log(np.maximum(f, 1)) - np.log((lo * hi) ** .5)) / np.log((hi / lo) ** .5)) ** 2), n)
    return x / x.std()


def ring(sec, tones, fade):
    t = np.arange(int(sec * R)) / R
    return sum(a * np.sin(2 * np.pi * f * t + p) * np.exp(-t / d) for f, a, d, p in tones) * np.minimum(t / fade, 1)


def at(total, parts):
    x = np.zeros(int(total * R))
    for when, s in parts:
        i = int(when * R); s = s[:len(x) - i]; x[i:i + len(s)] += s
    return x


def clack(f, d, g=1.):
    s = ring(.3, [(f, 1, d, 0), (f * 1.83, .7, d * .7, 1), (f * 2.71, .5, d * .5, 2), (f * 4.3, .3, d * .3, 0)], .0006)
    c = hush(int(.03 * R), 1500, 8000) * np.exp(-np.arange(int(.03 * R)) / R / .005)
    s[:len(c)] += c * .5
    return s * g


env = lambda n, a, d: np.minimum(np.arange(n) / R / a, 1) * np.exp(-np.arange(n) / R / d)
n = int(.35 * R); save("pick", hush(n, 700, 5000) * env(n, .03, .07) + .6 * ring(.35, [(170, 1, .05, 0)], .004), .45)
save("knock", at(.7, [(0, clack(620, .020)), (.26, clack(590, .022, 1.2))]), .7)
save("crack", at(1.3, [(0, clack(700, .018)), (.28, clack(760, .02)), (.56, clack(1450, .05, 1.5) + ring(.3, [(3900, .7, .16, 0), (5230, .5, .12, 1)], .0005)), (.80, clack(2900, .02, .25)), (.88, clack(3300, .02, .15))]), .85)
n = int(.22 * R)
save("scrape", at(.8, [(0, hush(n, 2200, 7000) * env(n, .05, .06)), (.33, hush(n, 2600, 9000) * env(n, .02, .05) * 1.5), (.35, clack(1900, .02, .8))]), .6)
g = lambda k: (rng.random(int(.42 * R)) > .985) * rng.normal(size=int(.42 * R))
save("twist", at(1.3, [(k * .3, (hush(int(.42 * R), 900, 4200) * .35 + np.convolve(g(k), np.exp(-np.arange(200) / 25), "same") * 2) * np.sin(np.linspace(0, np.pi, int(.42 * R))) ** 1.5) for k in range(3)]), .5)
gulp = []
for k, when in enumerate((.12, .52, .95)):
    m = int(.20 * R); u = np.arange(m) / m
    gulp.append((when, np.sin(2 * np.pi * np.cumsum(150 + 260 * u ** 1.6 + 30 * k) / R) * np.sin(np.pi * u) ** 1.4 + .25 * hush(m, 400, 1800) * np.sin(np.pi * u) ** 3))
drops = [(rng.uniform(0, 1.3), ring(.12, [(rng.uniform(900, 2400), rng.uniform(.05, .2), .018, 0)], .002)) for _ in range(16)]
save("drink", at(1.6, gulp + drops), .6)
n = int(.6 * R); save("splash", hush(n, 500, 5000) * env(n, .01, .12) + at(.6, [(.02, ring(.3, [(210, 1.5, .05, 0)], .004))]), .6)
notes = [(0, 196.0), (.10, 293.7), (.22, 392.0), (.40, 493.9), (.62, 587.3)]
bell = lambda f, d: ring(4.2, [(f, 1, d, 0), (f * 2.003, .35, d * .6, 1), (f * 3.01, .15, d * .35, 2), (f * 1.003, .6, d, 1)], .03)
save("find", at(4.6, [(w, bell(f, 1.5) * .7) for w, f in notes] + [(0, hush(int(3 * R), 90, 300) * np.sin(np.linspace(0, np.pi, 3 * R)) ** 2 * .25)]), .75)
n = int(9 * R); u = np.arange(n) / R
crack = at(9, [(rng.uniform(.3, 8.6), clack(rng.uniform(900, 3800), rng.uniform(.003, .012), rng.uniform(.3, 1.6))) for _ in range(150)])
save("fire", hush(n, 60, 420) * np.minimum(u / 1.6, 1) * np.minimum((9 - u) / 2.5, 1) * (.75 + .25 * np.sin(u * 5.1) * np.sin(u * 2.3)) * .55 + crack * 1.1, .8)
n = int(.5 * R); save("thud", hush(n, 60, 500) * env(n, .004, .06) + 1.4 * ring(.5, [(74, 1, .09, 0), (112, .5, .06, 1)], .003), .7)
print("effects done")
