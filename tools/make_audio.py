#!/usr/bin/env python3
"""Synthesise every sound effect and music loop into assets/audio.

    python -I tools/make_audio.py [name ...]

Nothing is sampled: the game owns all of its audio.
"""
import os, sys, wave, zlib
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path
import numpy as np
from scipy.signal import butter, sosfilt, fftconvolve

SR = 32000
OUT = Path(__file__).resolve().parent.parent / "assets" / "audio"
rng = np.random.default_rng(1)


def t_(d):
    return np.arange(int(d * SR)) / SR


def noise(d):
    return rng.uniform(-1, 1, int(d * SR))


def filt(x, kind, f, order=2):
    f = np.clip(np.atleast_1d(f).astype(float), 20, SR / 2 - 100)
    return sosfilt(butter(order, f if len(f) > 1 else f[0], kind, fs=SR, output="sos"), x)


def env(n, a=0.003, d=0.2, curve=1.0):
    t = np.arange(n) / SR
    return np.minimum(t / max(a, 1e-4), 1) * np.exp(-np.maximum(t - a, 0) / d) ** curve


def sweep(f0, f1, d, shape=1.0):
    k = np.linspace(0, 1, int(d * SR)) ** shape
    return np.sin(2 * np.pi * np.cumsum(f0 * (f1 / f0) ** k) / SR)


def mix(*parts):
    n = max(int(o * SR) + len(x) for o, x in parts)
    out = np.zeros(n)
    for o, x in parts:
        i = int(o * SR)
        out[i:i + len(x)] += x
    return out


def verb(x, d=0.8, wet=0.25, bright=3500):
    ir = noise(d) * np.exp(-t_(d) / (d * 0.28))
    ir = filt(ir, "low", bright)
    ir /= np.sqrt((ir ** 2).sum())
    w = fftconvolve(x, ir)
    out = np.zeros(len(w))
    out[:len(x)] = x
    return out + w * wet


def bell_tone(f, d, bright=1.0):
    t = t_(d)
    out = 0
    for r, a, k in [(0.5, .5, 1.0), (1, 1, .8), (1.19, .55, .6), (1.5, .4, .5), (2, .6, .45), (2.74, .35 * bright, .3), (3.76, .22 * bright, .2), (5.4, .12 * bright, .12)]:
        out = out + a * np.sin(2 * np.pi * f * r * t + r) * np.exp(-t / (d * k * 0.45))
    return out * np.minimum(t / 0.002, 1)


# --------------------------------------------------------------- sound effects
def growl(f, d, rough=28):
    t = t_(d)
    f_t = f * (1 + 0.25 * np.sin(np.pi * t / d)) * (1 + 0.03 * filt(noise(d), "low", 18) * 8)
    ph = 2 * np.pi * np.cumsum(f_t) / SR
    saw = sum(np.sin(ph * k) / k for k in range(1, 22))
    am = 0.6 + 0.4 * np.sign(np.sin(2 * np.pi * rough * t + 2 * np.sin(5 * t)))
    body = filt(saw * am + noise(d) * 0.7, "bandpass", (f * 2.2, f * 14))
    return np.tanh(body * 2.2) * np.sin(np.pi * np.clip(t / d, 0, 1) ** 0.55) ** 0.8


def fx():
    n = lambda d: int(d * SR)
    S = {}
    S["hit"] = mix((0, filt(noise(.09), "bandpass", (500, 3200)) * env(n(.09), .001, .02) * 1.2), (0, sweep(210, 80, .1) * env(n(.1), .001, .03)))
    S["die"] = mix((0, filt(noise(.26), "bandpass", (250, 1800)) * env(n(.26), .004, .07)), (.01, sweep(320, 70, .24, .6) * env(n(.24), .004, .07) * .6))
    S["die_big"] = verb(mix((0, growl(70, .7) * .8), (0, sweep(120, 34, .6) * env(n(.6), .003, .2)), (.05, filt(noise(.6), "low", 1300) * env(n(.6), .005, .16))), 1.0, .4)
    S["die_boss"] = verb(mix((0, growl(48, 2.0, 20)), (0, sweep(95, 24, 2.0) * env(n(2.0), .004, .6)), (.4, bell_tone(98, 2.6) * .35), (.9, filt(noise(1.4), "low", 900) * env(n(1.4), .1, .5) * .7)), 2.2, .6)
    S["roar"] = verb(growl(64, 1.0), 1.0, .4)
    S["roar_boss"] = verb(mix((0, growl(46, 1.8, 24)), (.05, growl(69, 1.6, 31) * .5), (0, sweep(60, 34, 1.7) * env(n(1.7), .1, .7) * .8)), 1.8, .5)
    S["gem"] = mix((0, np.sin(2 * np.pi * 1318 * t_(.14)) * env(n(.14), .001, .035)), (.03, np.sin(2 * np.pi * 1976 * t_(.16)) * env(n(.16), .001, .04) * .6))
    whoosh = lambda d, lo, hi, p=.5: filt(noise(d), "bandpass", (lo, hi)) * np.sin(np.pi * np.linspace(0, 1, n(d)) ** p) ** 2
    S["fireball"] = mix((0, whoosh(.2, 500, 2600, .7) * .7), (0, sweep(260, 85, .32) * env(n(.32), .008, .09) * .8))
    S["swing_heavy"] = mix((0, whoosh(.34, 220, 1500, .7) * 1.3), (.1, sweep(130, 50, .25) * env(n(.25), .02, .08) * .6))
    S["throw"] = whoosh(.16, 700, 2400)
    S["scythe"] = mix((0, whoosh(.3, 1200, 5200, .8) * .9), (.04, np.sin(2 * np.pi * 2350 * t_(.3)) * env(n(.3), .01, .07) * .12))
    S["spear"] = mix((0, whoosh(.22, 500, 3400, .4)), (0, sweep(420, 160, .1) * env(n(.1), .001, .03) * .5))
    S["bolt"] = mix((0, filt(noise(.05), "high", 2200) * env(n(.05), .001, .009)), (0, sweep(900, 260, .12) * env(n(.12), .001, .03) * .7), (.01, whoosh(.14, 1500, 5000, .4) * .5))
    S["ballista"] = verb(mix((0, sweep(300, 60, .3) * env(n(.3), .001, .08) * 1.2), (0, filt(noise(.3), "bandpass", (300, 4000)) * env(n(.3), .001, .06)), (.02, whoosh(.4, 600, 3200, .4) * .7)), .6, .3)
    crack = lambda d: filt(noise(d), "high", 900) * env(n(d), .001, d * .13) * (1 + .8 * np.sign(filt(noise(d), "low", 90)))
    S["thunder"] = verb(mix((0, crack(.28)), (.02, filt(noise(.7), "low", 420) * env(n(.7), .006, .2) * 2.2)), .8, .3)
    S["whip"] = mix((0, whoosh(.13, 900, 4200, 1.4) * .6), (.11, filt(noise(.07), "high", 1500) * env(n(.07), .0005, .011) * 1.5), (.11, sweep(1500, 240, .06) * env(n(.06), .0005, .015) * .7))
    drops = [(rng.uniform(0, .2), sweep(rng.uniform(500, 1500), rng.uniform(1300, 2700), .05) * env(n(.05), .002, .014) * rng.uniform(.15, .4)) for _ in range(11)]
    S["splash"] = mix((0, filt(noise(.32), "bandpass", (500, 5200)) * env(n(.32), .006, .07) * .8), *drops)
    ting = [(rng.uniform(0, .09), np.sin(2 * np.pi * rng.uniform(2300, 6800) * t_(.22)) * env(n(.22), .0006, rng.uniform(.018, .06)) * rng.uniform(.15, .4)) for _ in range(14)]
    S["glass"] = mix((0, filt(noise(.12), "high", 2600) * env(n(.12), .0006, .02)), *ting)
    S["ice"] = verb(mix((0, filt(noise(.25), "high", 1800) * env(n(.25), .001, .04) * .8), (0, sweep(260, 70, .2) * env(n(.2), .001, .05)), *[(o + .02, x * .9) for o, x in ting[:9]]), .6, .3, 7000)
    S["slam"] = verb(mix((0, sweep(130, 28, .7, .5) * env(n(.7), .002, .2) * 1.5), (0, filt(noise(.5), "low", 1500) * env(n(.5), .001, .09)), (.08, filt(noise(.5), "bandpass", (300, 2400)) * env(n(.5), .02, .1) * .35)), .9, .35)
    S["explode"] = verb(mix((0, sweep(170, 32, .6, .5) * env(n(.6), .002, .16) * 1.3), (0, filt(noise(.7), "low", 2600) * env(n(.7), .002, .14) * 1.3)), .9, .35)
    caw = lambda f, d: filt(sum(np.sign(np.sin(2 * np.pi * np.cumsum(f * m * np.linspace(1.12, .86, n(d))) / SR)) for m in (1, 1.013)) + noise(d) * .9, "bandpass", (900, 3300)) * np.sin(np.pi * np.linspace(0, 1, n(d)) ** .6)
    S["crow"] = mix((0, caw(560, .16)), (.19, caw(520, .2) * .8))
    S["bell"] = verb(bell_tone(262, 1.7), 1.2, .3)
    S["heart"] = mix((0, sweep(95, 40, .16) * env(n(.16), .004, .05) * 1.4), (.17, sweep(80, 36, .2) * env(n(.2), .004, .06)), (0, filt(noise(.2), "low", 500) * env(n(.2), .004, .04) * .5))
    S["hurt"] = mix((0, sweep(260, 90, .2) * env(n(.2), .001, .06)), (0, filt(noise(.2), "bandpass", (300, 1900)) * env(n(.2), .001, .045) * 1.2), (0, filt(noise(.09), "high", 3000) * env(n(.09), .001, .014) * .4))
    S["death"] = verb(mix((0, growl(58, 1.2, 16) * .5), (0, bell_tone(110, 3.0) * .8), (.7, bell_tone(82.4, 3.0) * .7)), 2.0, .6)
    chime = lambda fs, gap, d: mix(*[(i * gap, bell_tone(f, d, .6) * .5) for i, f in enumerate(fs)])
    S["levelup"] = verb(chime([587, 740, 880, 1175], .07, .9), 1.0, .35, 6000)
    S["evolve"] = verb(mix((0, chime([294, 440, 587, 880, 1175, 1480], .085, 1.5)), (0, filt(noise(1.2), "bandpass", (800, 6000)) * np.linspace(0, 1, n(1.2)) ** 2 * .18), (.45, sweep(90, 40, .8) * env(n(.8), .004, .3))), 1.8, .5, 6000)
    S["chest"] = verb(mix((0, filt(noise(.18), "bandpass", (200, 1200)) * env(n(.18), .01, .05)), (.12, chime([523, 659, 784, 1047], .09, 1.0))), 1.1, .35, 6000)
    S["coin"] = mix((0, bell_tone(1760, .25) * .5), (.06, bell_tone(2350, .35) * .5), (.11, bell_tone(1976, .3) * .35))
    S["heal"] = verb(chime([523, 784, 1047], .08, .8), .9, .4, 5000)
    S["magnet"] = sweep(160, 980, .6, 1.6) * np.sin(np.pi * np.linspace(0, 1, n(.6))) * .7 * (1 + .4 * np.sin(2 * np.pi * 26 * t_(.6)))
    tick = filt(noise(.03), "bandpass", (1500, 5000)) * env(n(.03), .0005, .006)
    S["watch"] = verb(mix((0, sweep(900, 180, .8, .6) * env(n(.8), .01, .3) * .4), *[(i * .19, tick * 1.4) for i in range(5)], (.02, bell_tone(1320, 1.0) * .3)), 1.0, .35, 6000)
    S["holy"] = verb(mix((0, sum(bell_tone(f, 1.8, .4) for f in (392, 494, 587, 784)) * .3), (0, filt(noise(.9), "bandpass", (1500, 7000)) * env(n(.9), .08, .2) * .3)), 1.8, .5, 6500)
    S["click"] = mix((0, filt(noise(.03), "bandpass", (900, 3600)) * env(n(.03), .0005, .006)), (0, sweep(420, 210, .05) * env(n(.05), .001, .013) * .7))
    S["choose"] = verb(mix((0, sweep(180, 80, .16) * env(n(.16), .001, .05)), (0, bell_tone(587, .7, .5) * .6), (.05, bell_tone(880, .8, .5) * .5)), .8, .3, 5000)
    S["flip"] = whoosh(.13, 1200, 5200, .5)
    S["draw"] = verb(mix((0, sweep(110, 440, .9, 1.4) * np.linspace(0, 1, n(.9)) ** 2 * .3), (.5, bell_tone(440, 1.3) * .5)), 1.2, .45)
    S["eclipse"] = verb(mix((0, sweep(55, 42, 2.2) * np.sin(np.pi * np.linspace(0, 1, n(2.2)) ** .7)), (0, growl(44, 1.8, 12) * .35), (1.75, sum(bell_tone(f, 2.6) for f in (147, 220, 294, 370, 440)) * .4), (1.75, filt(noise(1.2), "low", 3000) * env(n(1.2), .003, .25) * .7)), 2.4, .6, 5000)
    crackle = lambda d, k: filt(noise(d) * (rng.uniform(0, 1, n(d)) < k), "bandpass", (700, 5200)) * 5
    S["burst"] = verb(mix((0, sweep(150, 45, .3, .5) * env(n(.3), .002, .08)), (0, filt(noise(.35), "low", 2200) * env(n(.35), .002, .08)), (.05, crackle(.4, .012) * env(n(.4), .01, .12) * .5)), .5, .2)
    buzz = np.sign(np.sin(2 * np.pi * 118 * t_(.26))) * (rng.uniform(.3, 1, n(.26)))
    S["zap"] = verb(mix((0, crack(.12)), (0, filt(buzz, "bandpass", (900, 6500)) * env(n(.26), .001, .07) * .8), (0, sweep(2600, 300, .12) * env(n(.12), .001, .03) * .4)), .4, .22, 6000)
    S["shard"] = mix((0, whoosh(.16, 1800, 6800, .5) * .7), *[(o * .6, x * .5) for o, x in ting[3:9]])
    S["meteor"] = mix((0, sweep(900, 170, .6, 1.3) * np.linspace(.1, 1, n(.6)) ** 2 * .35), (0, filt(noise(.62), "bandpass", (180, 1500)) * np.linspace(0, 1, n(.62)) ** 2.2))
    # new sounds go last: the noise of all others depends on their order
    S["swing"] = whoosh(.2, 500, 2600, .7)
    # the lucky monsters: a quick jingle when one shows up, a shower of coins when it is caught
    clink = lambda f, k: mix((0, bell_tone(f, .22, 1.2)), (0, bell_tone(f * 1.51, .16) * .5)) * k
    S["lucky"] = verb(mix((0, chime([784, 1175, 1568], .09, .8)), *[(.30 + i * .055, clink(rng.uniform(2100, 3300), rng.uniform(.18, .34))) for i in range(7)]), .9, .35, 7000)
    S["jackpot"] = verb(mix((0, chime([523, 659, 784, 1047, 1319], .06, 1.1)), *[(.05 + 1.1 * rng.uniform(0, 1) ** 1.5, clink(rng.uniform(1700, 3600), rng.uniform(.14, .40))) for _ in range(30)]), 1.1, .3, 7500)
    return S


# ----------------------------------------------------------------------- music
def hz(m):
    return 440 * 2 ** ((m - 69) / 12)


class Loop:
    def __init__(self, bpm, beats):
        self.spb = 60 / bpm
        self.n = int(round(beats * self.spb * SR))
        self.dry = np.zeros((2, self.n))
        self.wet = np.zeros((2, self.n))

    def put(self, beat, x, vol=1.0, pan=0.0, send=0.3):
        i = int(beat * self.spb * SR) % self.n
        idx = (i + np.arange(len(x))) % self.n        # tails wrap: the loop is seamless
        for ch, g in ((0, np.cos((pan + 1) * np.pi / 4)), (1, np.sin((pan + 1) * np.pi / 4))):
            np.add.at(self.dry[ch], idx, x * vol * g)
            np.add.at(self.wet[ch], idx, x * vol * g * send)

    def render(self, room=2.4, wet=0.5, bright=3000):
        out = []
        for ch in range(2):
            ir = filt(noise(room) * np.exp(-t_(room) / (room * .25)), "low", bright)
            ir /= np.sqrt((ir ** 2).sum())
            size = self.n
            pad = np.zeros(size)
            pad[:min(size, len(ir))] = ir[:size]
            w = np.fft.irfft(np.fft.rfft(self.wet[ch]) * np.fft.rfft(pad), size)
            out.append(self.dry[ch] + w * wet * 2)
        x = np.stack(out)
        x /= np.abs(x).max()
        return np.tanh(x * 1.5) / np.tanh(1.5) * 0.86


def pad(m, d, voices=5, dark=900, a=.8):
    t = t_(d + 1.2)
    out = np.zeros(len(t))
    for v in range(voices):
        f = hz(m) * 2 ** (rng.uniform(-9, 9) / 1200)
        ph = rng.uniform(0, 6.28)
        out += sum(np.sin(2 * np.pi * f * k * t + ph * k) / k ** 1.25 for k in range(1, 9))
    e = np.minimum(t / a, 1) * np.clip((d + 1.2 - t) / 1.2, 0, 1)
    return filt(out / voices, "low", dark) * e


def choir(m, d):
    x = pad(m, d, 6, 5200, 1.0)
    return filt(x, "bandpass", (480, 900)) * 1.4 + filt(x, "bandpass", (950, 1500)) * .8 + x * .12


def organ(m, d):
    t = t_(d + .15)
    e = np.minimum(t / .02, 1) * np.clip((d + .15 - t) / .15, 0, 1)
    return sum(a * np.sin(2 * np.pi * hz(m) * r * t) for r, a in [(.5, .5), (1, 1), (2, .6), (3, .3), (4, .32), (6, .14), (8, .1)]) * e * (1 + .04 * np.sin(2 * np.pi * 5.6 * t))


def pluck(m, d=1.2, bright=1.0):
    t = t_(d)
    f = hz(m)
    return sum(np.sin(2 * np.pi * f * k * t * (1 + .0004 * k * k)) / k ** (1.1 / bright) * np.exp(-t * (2.2 + k * 1.5) / d) for k in range(1, 12)) * np.minimum(t / .002, 1)


def strings(m, d):
    t = t_(d + .08)
    f = hz(m) * (1 + .004 * np.sin(2 * np.pi * 5.4 * t))
    ph = 2 * np.pi * np.cumsum(f) / SR
    x = sum(np.sin(ph * k * (1 + .001 * j)) / k for k in range(1, 14) for j in (-1, 1))
    return filt(x, "low", 1700) * np.minimum(t / .02, 1) * np.exp(-t / (d * .9)) * np.clip((d + .08 - t) / .08, 0, 1)


def flute(m, d):
    t = t_(d + .3)
    ph = 2 * np.pi * np.cumsum(hz(m) * (1 + .006 * np.sin(2 * np.pi * 4.8 * t) * np.minimum(t, 1))) / SR
    air = filt(noise(d + .3), "bandpass", (hz(m) * .9, hz(m) * 2.4))[:len(t)]
    return (np.sin(ph) + .22 * np.sin(2 * ph) + .3 * air) * np.minimum(t / .14, 1) * np.clip((d + .3 - t) / .3, 0, 1)


def kick(d=.4):
    return sweep(120, 38, d, .4) * env(int(d * SR), .002, .1)


def tom(f=85, d=.6):
    return sweep(f * 1.5, f, d, .3) * env(int(d * SR), .002, .16) + filt(noise(d), "low", 700) * env(int(d * SR), .001, .03) * .4


def snare(d=.25):
    return filt(noise(d), "bandpass", (700, 5200)) * env(int(d * SR), .001, .05) + sweep(230, 150, d) * env(int(d * SR), .001, .04) * .5


def hat(d=.06):
    return filt(noise(d), "high", 6500) * env(int(d * SR), .001, .013)


def wind(d, lo=250, hi=900):
    x = filt(noise(d), "bandpass", (lo, hi))
    t = t_(d)
    return x * (.55 + .45 * np.sin(2 * np.pi * t * round(d / 9) / d + 1)) * (.7 + .3 * np.sin(2 * np.pi * t * round(d / 3.7) / d))


def song(name):
    if name == "bgm_title":
        L = Loop(66, 32)
        for i, (root, chord) in enumerate([(38, (50, 57, 62, 65)), (34, (50, 58, 62, 65)), (31, (50, 55, 58, 62)), (33, (49, 57, 61, 64))] * 2):
            for m in chord:
                L.put(i * 4, pad(m, 4 * L.spb, 5, 800), .16)
                L.put(i * 4, choir(m + 12, 4 * L.spb), .07 if i > 3 else .03)
            L.put(i * 4, organ(root, 4 * L.spb), .10, 0, .5)
        for b, m in [(0, 74), (3, 77), (6, 76), (8, 70), (11, 74), (14, 72), (16, 74), (19, 81), (22, 79), (24, 76), (27, 73), (30, 69)]:
            L.put(b, bell_tone(hz(m), 3.0, .5), .13, .25, .8)
        return L.render(3.2, .7)
    if name == "bgm_ch1":
        L = Loop(98, 64)
        prog = [(38, (62, 65, 69)), (38, (62, 65, 69)), (34, (62, 65, 70)), (36, (60, 64, 67)), (38, (62, 65, 69)), (31, (58, 62, 67)), (33, (61, 64, 69)), (33, (61, 64, 67))] * 2
        for i, (r, ch) in enumerate(prog):
            for m in ch:
                L.put(i * 4, pad(m - 12, 4 * L.spb, 4, 700), .13)
            for k, o in enumerate([0, 0, 12, 0, 7, 0, 12, 7]):
                L.put(i * 4 + k * .5, strings(r + o, .42 * L.spb), .17 if k % 4 == 0 else .11, -.2 + .1 * (k % 3))
            for b in (0, 2.5):
                L.put(i * 4 + b, kick(), .55, 0, .1)
            L.put(i * 4 + 2, tom(92), .3, .3)
            for k in range(8):
                L.put(i * 4 + k * .5, hat(), .05 + .04 * (k % 2), .4, .1)
            if i % 2 == 0:
                L.put(i * 4, bell_tone(hz(ch[0] + 12), 2.6), .12, .3, .8)
            if i >= 8:
                for k, m in enumerate((ch[2] + 12, ch[1] + 12, ch[0] + 12, ch[1] + 12)):
                    L.put(i * 4 + k, pluck(m, 1.1), .10, .35, .6)
        return L.render(2.4, .5)
    if name == "bgm_ch2":
        L = Loop(90, 64)
        prog = [(40, (59, 64, 67)), (36, (60, 64, 67)), (38, (57, 62, 66)), (40, (59, 64, 67))] * 4
        L.put(0, wind(64 * L.spb), .5, 0, .2)
        mel = [(0, 71, 3), (3, 74, 1), (4, 72, 3), (7, 71, 1), (8, 69, 2), (10, 66, 2), (12, 67, 4), (16, 76, 3), (19, 74, 1), (20, 72, 2), (22, 71, 2), (24, 69, 2), (26, 74, 2), (28, 71, 4)]
        for rep in (0, 32):
            for b, m, d in mel:
                L.put(rep + b, flute(m, d * L.spb * .92), .11 if rep else .08, -.25, .9)
        for i, (r, ch) in enumerate(prog):
            for m in ch:
                L.put(i * 4, pad(m - 12, 4 * L.spb, 4, 560), .14)
            for b, f, v in ((0, 66, .6), (1.5, 82, .3), (2.5, 66, .42), (3.5, 98, .24)):
                L.put(i * 4 + b, tom(f), v, .2 if f > 80 else 0, .35)
            for k in range(4):
                L.put(i * 4 + k + .5, strings(r + (0, 7, 12, 7)[k], .4 * L.spb), .10, .3)
        return L.render(2.8, .6, 2200)
    if name == "bgm_ch3":
        L = Loop(86, 64)
        prog = [(36, (60, 63, 67)), (32, (60, 63, 68)), (29, (60, 65, 68)), (31, (59, 62, 67))] * 4
        for i, (r, ch) in enumerate(prog):
            for m in ch:
                L.put(i * 4, choir(m, 4 * L.spb), .09)
            L.put(i * 4, np.sin(2 * np.pi * hz(r) * t_(3.9 * L.spb)) * np.sin(np.pi * np.linspace(0, 1, len(t_(3.9 * L.spb)))) ** .4, .34, 0, .05)
            seq = (ch[0], ch[1], ch[2], ch[1] + 12, ch[2], ch[1], ch[0] + 12, ch[2])
            for k, m in enumerate(seq):
                L.put(i * 4 + k * .5, bell_tone(hz(m + 12), .9, .3), .055 + .02 * (k % 3 == 0), .5 * np.sin(k * 1.7), .9)
            L.put(i * 4, kick(), .5, 0, .2)
            L.put(i * 4 + 2.75, kick(), .32, 0, .2)
            L.put(i * 4 + 2, snare(), .10, -.2, .9)
        for _ in range(46):
            f = rng.uniform(700, 1900)
            L.put(rng.uniform(0, 64), sweep(f, f * 1.7, .06) * env(int(.06 * SR), .002, .016), rng.uniform(.05, .13), rng.uniform(-.8, .8), 1.6)
        return L.render(3.4, .8, 3600)
    if name == "bgm_ch4":
        L = Loop(134, 96)
        prog = [(43, (62, 67, 70)), (38, (62, 66, 69)), (39, (63, 67, 70)), (38, (62, 66, 72)), (43, (62, 67, 70)), (36, (63, 67, 72)), (38, (62, 66, 69)), (43, (62, 67, 70))] * 4
        mel = [79, 0, 78, 79, 82, 81, 79, 0, 74, 75, 0, 74, 72, 74, 75, 74, 0, 70, 69, 0, 66, 67, 0, 0]
        for i, (r, ch) in enumerate(prog):
            b = i * 3
            L.put(b, pluck(r, 1.3), .30)
            for k in (1, 2):
                for m in ch:
                    L.put(b + k, pluck(m, .5, .8), .075, .25)
            L.put(b, kick(), .42, 0, .1)
            L.put(b + 1, hat(), .10, .4, .1)
            L.put(b + 2, hat(), .10, .4, .1)
            if i % 2 == 1:
                L.put(b + 2, snare(), .13, -.2, .3)
            if i >= 8:
                for m in ch:
                    L.put(b, pad(m - 12, 3 * L.spb, 3, 700, .3), .08)
            if i >= 16:
                L.put(b, strings(r + 12, 2.8 * L.spb), .10, -.3)
            for k in range(3):
                m = mel[(i * 3 + k) % 24]
                if m and i >= 4:
                    L.put(b + k, pluck(m, 1.1, 1.3), .15, -.2, .6)
                    if i >= 16:
                        L.put(b + k, flute(m, .85 * L.spb), .05, .2, .8)
        return L.render(1.9, .42, 3400)
    if name == "bgm_ch5":
        L = Loop(112, 64)
        prog = [(42, (61, 66, 69)), (38, (62, 66, 69)), (45, (61, 64, 69)), (40, (59, 64, 68))] * 4
        L.put(0, wind(64 * L.spb, 500, 1700), .25, 0, .2)
        for i, (r, ch) in enumerate(prog):
            for m in ch:
                L.put(i * 4, choir(m, 4 * L.spb), .09)
                L.put(i * 4, pad(m - 12, 4 * L.spb, 3, 700), .07)
            for k in range(8):
                L.put(i * 4 + k * .5, strings(r - 12 + (0, 12, 0, 7, 0, 12, 7, 12)[k], .4 * L.spb), .15 if k % 2 == 0 else .10, 0, .2)
            for b in (0, 1.5, 2, 3.5):
                L.put(i * 4 + b, kick(), .52, 0, .1)
            for b in (1, 3):
                L.put(i * 4 + b, snare(), .20, 0, .5)
            L.put(i * 4, bell_tone(hz(ch[2] + 12), 2.6), .13, .3, .9)
            if i >= 4:
                for k, m in enumerate((ch[0], ch[2], ch[1] + 12, ch[2])):
                    L.put(i * 4 + k + .5, bell_tone(hz(m + 12), 1.4, .4), .06, -.4, .9)
        return L.render(3.0, .65, 4200)
    if name == "bgm_boss":
        L = Loop(146, 64)
        prog = [(38, (62, 65, 69)), (38, (62, 65, 69)), (39, (63, 67, 70)), (37, (61, 64, 70)), (38, (62, 65, 69)), (34, (62, 65, 70)), (31, (62, 67, 70)), (33, (61, 64, 69))] * 2
        for i, (r, ch) in enumerate(prog):
            for k in range(16):
                L.put(i * 4 + k * .25, strings(r - 12 + (0, 0, 12, 0, 0, 7, 0, 12, 0, 0, 13, 12, 0, 7, 5, 3)[k], .22 * L.spb), .17 if k % 4 == 0 else .11, 0, .12)
            for b in (0, .75, 1.5, 2, 2.75, 3.5):
                L.put(i * 4 + b, kick(.3), .6, 0, .05)
            for b in (1, 3):
                L.put(i * 4 + b, snare(), .36, 0, .35)
            for k in range(8):
                L.put(i * 4 + k * .5, hat(), .09, .3, .1)
            for m in ch:
                L.put(i * 4, organ(m, .9 * L.spb), .085, 0, .6)
                L.put(i * 4 + 2.5, organ(m, .4 * L.spb), .06, 0, .6)
                L.put(i * 4, choir(m, 4 * L.spb), .06)
            if i >= 8:
                for k in range(8):
                    m = (ch[0], ch[1], ch[2], ch[1] + 12, ch[0] + 12, ch[2], ch[1], ch[2])[k]
                    L.put(i * 4 + k * .5, organ(m + 12, .4 * L.spb), .055, .3 if k % 2 else -.3, .5)
            if i % 4 == 3:
                for k in range(4):
                    L.put(i * 4 + 3 + k * .25, tom(70 + k * 14, .35), .5, -.4 + k * .25, .3)
            L.put(i * 4, tom(48, .9), .5, 0, .4)
        return L.render(1.8, .4, 3000)
    raise KeyError(name)


SONGS = ["bgm_title", "bgm_ch1", "bgm_ch2", "bgm_ch3", "bgm_ch4", "bgm_ch5", "bgm_boss"]


def write(name, x):
    x = np.atleast_2d(x)
    data = (np.clip(x, -1, 1).T * 32767).astype("<i2")
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(x.shape[0])
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    return f"{name:14s} {x.shape[1] / SR:6.2f}s  rms {np.sqrt((x ** 2).mean()):.3f}"


def job(name):
    global rng
    rng = np.random.default_rng(zlib.crc32(name.encode()))
    if name == "fx":
        lines = []
        for k, v in fx().items():
            v = v / np.abs(v).max() * 0.9
            fade = min(len(v), 300)
            v[-fade:] *= np.linspace(1, 0, fade)
            quiet = np.nonzero(np.abs(v) > 0.0012)[0]
            lines.append(write(k, v[:quiet[-1] + 1]))
        return "\n".join(lines)
    return write(name, song(name))


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    wanted = sys.argv[1:] or SONGS + ["fx"]
    with ProcessPoolExecutor(min(len(wanted), max(1, (os.cpu_count() or 2) - 2))) as pool:
        for line in pool.map(job, wanted):
            print(line, flush=True)
