"""Surf, wind, falling water and gulls, made from shaped noise. Writes game/world/*.ogg."""
import os
import subprocess
import numpy as np
from common import OUT

R = 32000
rng = np.random.default_rng(4)


def noise(sec, shape):
    n = int(sec * R)
    f = np.fft.rfftfreq(n, 1 / R)
    a = np.fft.irfft(np.fft.rfft(rng.normal(size=n)) * shape(np.maximum(f, 5)), n)
    return a / a.std()


def save(name, l, r):
    pcm = np.stack([l, r], 1)
    pcm = np.tanh(pcm / np.abs(pcm).max() * 1.3) * .8
    raw = (pcm * 32767).astype("<i2").tobytes()
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(R), "-ac", "2", "-i", "-", "-c:a", "libvorbis",
                    "-q:a", "2", os.path.join(OUT, name)], input=raw, check=True)


T = 24
t = np.arange(T * R) / R


def swell(centres, rise, fall):
    e = np.zeros_like(t)
    for c, g in centres:
        d = (t - c + T / 2) % T - T / 2
        e += g * np.where(d < 0, np.exp(d / rise), np.exp(-d / fall))
    return e


deep, crash, hiss = (lambda f: 1 / (1 + (f / 120) ** 2)), (lambda f: f ** -.55 / (1 + (f / 2500) ** 2)), (lambda f: (f / 3000) ** .8 / (1 + (f / 5000) ** 4))
waves = [(2.5, 1), (8.7, .75), (14.2, 1.1), (20.4, .8)]
ch = []
for side in (0, .25):
    w = [(c + side, g) for c, g in waves]
    ch.append(.35 * noise(T, deep) * (.4 + swell(w, 1.1, 2.0)) + .55 * noise(T, crash) * (.1 + swell(w, .55, 1.3)) + .30 * noise(T, hiss) * swell([(c + 1.1, g) for c, g in w], .8, 1.9))
save("surf.ogg", *ch)
g = lambda k, p: .55 + .3 * np.sin(2 * np.pi * k * t / T + p) + .15 * np.sin(2 * np.pi * 3 * k * t / T + p * 2)
save("wind.ogg", *[noise(T, lambda f: 1 / (1 + ((f - 260) / 160) ** 2) + .5 / (1 + (f / 110) ** 2)) * g(2, p) + .3 * noise(T, lambda f: 1 / (1 + ((f - 620) / 90) ** 2)) * g(3, p) ** 2 for p in (0, .8)])
save("fall.ogg", *[noise(10, lambda f: f ** -.42 / (1 + (f / 7000) ** 2)) for _ in range(2)])
birds = np.zeros((2, T * R))
for at, base, pan, calls in ((1.5, 1350, .3, 4), (6.2, 1180, .75, 3), (12.5, 1450, .55, 6), (18.3, 1250, .2, 3)):
    for k in range(calls):
        d = .34 if k else .55
        n = int(d * R); u = np.arange(n) / n
        f = base * (1 + .32 * np.sin(np.pi * u ** .6) - .18 * u)
        ph = 2 * np.pi * np.cumsum(f) / R
        s = (np.sin(ph) + .55 * np.sin(2 * ph) + .3 * np.sin(3 * ph) + .12 * np.sin(5 * ph)) * np.sin(np.pi * u) ** .7 * (1 + .25 * np.sin(2 * np.pi * 38 * u * d))
        i = int((at + (0 if k == 0 else .35 + k * .42)) * R)
        for q in range(4):  # echo off the cliffs
            j = i + int(q * .31 * R)
            if j + n < T * R:
                birds[0, j:j + n] += s * (1 - pan) * .45 ** q; birds[1, j:j + n] += s * pan * .45 ** q
save("gulls.ogg", *birds)
print("sound done")
