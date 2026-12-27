#!/usr/bin/env python3
"""Pictures for the spells that no sheet holds: fire, frost, chain lightning
and meteors, with their level-up icons; and the crimson fire and the thorns
that bosses call up.

    python tools/make_spells.py            (after slice_sheets.py)

Flames are computed; the skull, the molten rock, the crystals and the gauntlet
are cut out of the original sheets, so that the new pictures sit with the old.
"""
import json

import cv2
import numpy as np

from slice_sheets import OUT, lift, load, save

rng = np.random.default_rng(11)
FIRE = [(0.00, (26, 10, 10)), (0.10, (62, 18, 12)), (0.26, (142, 42, 16)), (0.45, (206, 88, 26)), (0.66, (240, 150, 54)), (0.86, (252, 208, 118)), (1.0, (255, 240, 200))]
HELL = [(0.00, (20, 5, 10)), (0.10, (64, 8, 16)), (0.26, (140, 18, 20)), (0.46, (208, 44, 26)), (0.68, (242, 104, 46)), (0.88, (255, 182, 100)), (1.0, (255, 236, 190))]


# ------------------------------------------------------------------- painting
def field(h, w, sizes):
    """Noise in 0..1 that repeats from left to right; sizes: (sy, sx, weight)."""
    out = np.zeros((h, w), np.float32)
    for sy, sx, k in sizes:
        n = rng.normal(0, 1, (h * 3, w)).astype(np.float32)
        n = np.hstack([n, n, n])
        n = cv2.GaussianBlur(n, (0, 0), sigmaX=sx, sigmaY=sy)[h:2 * h, w:2 * w]
        out += k * (n - n.mean()) / n.std()
    out = (out - out.mean()) / out.std()
    return (0.5 + out * 0.22).clip(0, 1)


def ramp(v, stops):
    xs = [s for s, _ in stops]
    return np.dstack([np.interp(v, xs, [c[i] for _, c in stops]) for i in (2, 1, 0)]).astype(np.float32)


def kuwahara(rgba, r):
    """Flat patches with crisp borders, like short brush strokes."""
    a = rgba[..., 3:] / 255
    src = np.dstack([rgba[..., :3] * a, rgba[..., 3]]).astype(np.float32)
    k = r + 1
    mean = cv2.blur(src, (k, k))
    var = (cv2.blur(src * src, (k, k)) - mean * mean).sum(2)
    best, out = None, None
    for dy in (-(r // 2) - 1, r // 2 + 1):
        for dx in (-(r // 2) - 1, r // 2 + 1):
            m, v = np.roll(mean, (dy, dx), (0, 1)), np.roll(var, (dy, dx), (0, 1))
            if best is None:
                best, out = v.copy(), m.copy()
            else:
                w = v < best
                best[w], out[w] = v[w], m[w]
    out[..., :3] /= np.maximum(out[..., 3:] / 255, 1e-3)
    return out.clip(0, 255)


def flame(heat, stops=FIRE):
    """Heat 0..1 to paint, with a dark sooty rim where it runs out."""
    rgb = ramp(heat.clip(0, 1), stops)
    alpha = np.interp(heat, [0.0, 0.05, 0.16], [0, 150, 255]).astype(np.float32)
    return cv2.GaussianBlur(kuwahara(np.dstack([rgb, alpha]), 3), (0, 0), 0.8)


def over(top, bottom):
    a, b = top[..., 3:] / 255, bottom[..., 3:] / 255
    alpha = a + b * (1 - a)
    return np.dstack([(top[..., :3] * a + bottom[..., :3] * b * (1 - a)) / np.maximum(alpha, 1e-4), alpha * 255])


def warp(im, size, angle=0.0, scale=1.0, at=None, pivot=None):
    """im turned (degrees, clockwise on screen) and scaled around pivot, on a canvas of size (w, h)."""
    h, w = im.shape[:2]
    px, py = pivot or (w / 2, h / 2)
    x, y = at or (size[0] / 2, size[1] / 2)
    m = cv2.getRotationMatrix2D((px, py), -angle, scale)
    m[:, 2] += (x - px, y - py)
    pre = im.astype(np.float32).copy()
    pre[..., :3] *= pre[..., 3:] / 255
    pre = cv2.warpAffine(pre, m, size, flags=cv2.INTER_AREA if scale < 0.6 else cv2.INTER_CUBIC).clip(0, 255)
    pre[..., :3] /= np.maximum(pre[..., 3:] / 255, 1e-3)
    return pre.clip(0, 255)


def shrink(im, k):
    pre = im.astype(np.float32).copy()
    pre[..., :3] *= pre[..., 3:] / 255
    pre = cv2.resize(pre, None, fx=k, fy=k, interpolation=cv2.INTER_AREA)
    pre[..., :3] /= np.maximum(pre[..., 3:] / 255, 1e-3)
    return pre.clip(0, 255)


def tint(im, bgr, amount):
    lum = im[..., :3].max(2, keepdims=True) / 255
    out = im.copy()
    out[..., :3] = im[..., :3] * (1 - amount) + np.array(bgr, np.float32) * lum * amount
    return out


def polygon(shape, points, soft=1.0):
    m = np.zeros(shape[:2], np.uint8)
    cv2.fillPoly(m, [np.array(points, np.int32)], 255, cv2.LINE_AA)
    return cv2.GaussianBlur(m.astype(np.float32) / 255, (0, 0), soft)


# --------------------------------------------------------------------- flames
def comet(frames, w=300, h=180, radius=50, tail=1.0, core=1.0, stops=FIRE):
    """A ball of fire flying to the right; the frames loop."""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    cx, cy = w - radius - 26, h / 2
    near = field(h, w, [(6, 22, 1.0), (4, 11, 0.35)])
    far = field(h, w, [(12, 38, 1.0), (7, 18, 0.5)])
    out = []
    for f in range(frames):
        n = np.roll(near, -f * w // frames, 1)
        m = np.roll(far, -f * w // frames, 1)
        u = ((cx - xx) / ((cx - 8) * tail)).clip(0, 1)
        y = yy - cy - (m - 0.5) * 70 * u
        width = radius * (1 - u) ** 0.62 * (1 + 0.12 * np.cos(u * 9))
        d = np.where(xx > cx, np.hypot(xx - cx, y) / radius, np.abs(y) / np.maximum(width, 0.5))
        body = 1.10 - d ** 1.7
        heat = body * (1 - 0.55 * u) + (n - 0.56) * (0.45 + 1.5 * u) + (m - 0.5) * 0.5 * u
        heat *= np.interp(u, [0, 0.8, 1], [1, 0.85, 0])
        out.append(flame(heat * core, stops))
    return out


def blast(frames, size=360):
    """An explosion seen from above and in front: it opens, tears and turns to soot."""
    c = size / 2
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    r, a = np.hypot(xx - c, (yy - c) * 1.08) / c, np.arctan2(yy - c, xx - c)
    wide = 720
    spikes = field(64, wide, [(12, 9, 1.0), (9, 4, 0.5)])
    lumps = field(size, size, [(20, 20, 1.0), (10, 10, 0.6), (5, 5, 0.25)])
    out = []
    for f in range(frames):
        t = (f + 0.6) / frames
        reach = 0.34 + 0.56 * (1 - (1 - t) ** 2.2)
        spike = cv2.remap(spikes, ((a / (2 * np.pi) + 0.5) * wide).astype(np.float32) % wide, (r * 40 + f * 2).astype(np.float32).clip(0, 63), cv2.INTER_LINEAR)
        edge = reach * (0.80 + 0.62 * (spike - 0.42))
        heat = (1 - (r / edge.clip(0.05, 2)) ** 2.4) * (1.25 - 0.5 * t) + (lumps - 0.5) * (0.5 + 1.2 * t)
        heat -= max(0.0, t - 0.32) * 1.55 * (1 - r / max(reach, 0.01)).clip(0, 1)      # burns out from the middle
        heat *= 1 - 0.40 * t
        im = flame(heat)
        im[..., 3] *= np.interp(t, [0, 0.62, 1], [1, 1, 0.55])
        out.append(im)
    return out


def tongues(frames, w=150, h=200):
    """A flame standing on the ground."""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    n = field(w, h, [(7, 24, 1.0), (4, 12, 0.35)]).T          # repeats from top to bottom
    s = field(w, h, [(16, 26, 1.0)]).T
    out = []
    for f in range(frames):
        up = (h - 14 - yy) / (h - 30)
        k = np.roll(n, -f * h // frames, 0)
        sway = (np.roll(s, -f * h // frames, 0) - 0.5) * 60 * up.clip(0, 1)
        width = 46 * (1 - up.clip(0, 1)) ** 0.8 * np.interp(up, [-0.08, 0.02, 0.2], [0.2, 0.85, 1.0])
        d = np.abs(xx - w / 2 - sway) / np.maximum(width, 0.5)
        heat = (1.05 - d ** 1.6) * (1 - 0.45 * up.clip(0, 1)) + (k - 0.55) * (0.5 + 1.2 * up.clip(0, 1))
        heat[(up < -0.07) | (up > 1.0)] = 0
        out.append(flame(heat))
    return out


def pyre(frames, w=260, h=330):
    """Three crimson tongues that tear apart at the top."""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    n = field(w, h, [(9, 30, 1.0), (5, 13, 0.55), (3, 7, 0.2)]).T
    s = field(w, h, [(26, 34, 1.0)]).T
    out = []
    for f in range(frames):
        k = np.roll(n, -f * h // frames, 0)
        sway = np.roll(s, -f * h // frames, 0) - 0.5
        heat = np.full((h, w), -1.0, np.float32)
        for i, (x, tall, wide) in enumerate([(0.50, 0.97, 52), (0.27, 0.62, 38), (0.74, 0.70, 40)]):
            tall *= 1 + 0.09 * np.sin(2 * np.pi * (f / frames + i / 3))
            up = (h - 22 - yy) / ((h - 34) * tall)
            v = up.clip(0, 1)
            lean = (x - 0.5) * 46 * (1 - v) ** 2 - (x - 0.5) * 30 * v
            width = wide * (1 - v) ** 0.9 * np.interp(up, [-0.07, 0.03, 0.22], [0.25, 0.9, 1.08])
            d = np.abs(xx - w * x - lean * 0.4 - sway * (150 * v + 16)) / np.maximum(width, 0.5)
            t = (1.08 - d ** 1.7) * (1 - 0.50 * v) + (k - 0.54) * (0.45 + 2.0 * v)
            t[(up < -0.06) | (up > 1.0)] = -1
            heat = np.maximum(heat, t)
        out.append(flame(heat, HELL))
    return out


def briar(seed, w=360, h=340):
    """Blood-red thorns, bent and barbed, bursting out of torn earth."""
    r = np.random.default_rng(seed)
    out = np.zeros((h, w, 4), np.float32)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    foot = np.array([w / 2, h - 34.0])
    stems = [(-1.02, 0.60), (1.05, 0.58), (-0.62, 0.80), (0.66, 0.84), (-0.22, 0.97), (0.24, 0.90), (-0.86, 0.40), (0.84, 0.42), (0.02, 0.62)]

    def spike(base, angle, length, thick, bend):
        nonlocal out
        u = np.linspace(0, 1, 40)
        a = angle + bend * u ** 1.4
        step = np.stack([np.sin(a), -np.cos(a)], 1) * length / 40
        mid = base + np.cumsum(step, 0)
        side = np.stack([np.cos(a), np.sin(a)], 1) * (thick * (1 - u) ** 0.85)[:, None]
        body = polygon(out.shape, np.vstack([mid - side, (mid + side)[::-1]]), 0.7)
        rim = polygon(out.shape, np.vstack([mid - side * 1.0 - [2.4, 0], (mid + side * 1.0 + [2.4, 0])[::-1]]), 1.0)
        lit = polygon(out.shape, np.vstack([mid - side * 0.72, (mid - side * 0.18)[::-1]]), 1.6)
        rise = ((foot[1] - yy) / (h * 0.85)).clip(0, 1)
        shade = ramp(rise, [(0, (34, 16, 20)), (0.4, (92, 22, 28)), (0.8, (164, 38, 38)), (1, (214, 96, 76))])
        shade = shade + lit[..., None] * np.array([70, 84, 118], np.float32) * (0.45 + 0.55 * rise[..., None])
        out = over(np.dstack([np.full((h, w, 3), (12, 6, 14), np.float32), rim * 255]), out)
        out = over(np.dstack([shade.clip(0, 255), body * 255]), out)
        return mid, a

    for angle, tall in stems:
        length = tall * (h - 60)
        mid, a = spike(foot + [angle * 46, r.uniform(-6, 10)], angle * 0.72, length, 15 + 9 * tall, -angle * r.uniform(0.3, 0.8) + r.uniform(-0.2, 0.2))
        for at in (9, 17, 25):
            sign = 1 if (at // 8) % 2 else -1
            spike(mid[at], a[at] + sign * r.uniform(0.9, 1.25), length * 0.15 * (1.2 - at / 40), 6.0, -sign * 0.5)
    # clods of torn earth hide the roots
    clod = field(h, w, [(9, 13, 1.0), (4, 5, 0.5)])
    d = np.hypot((xx - foot[0]) / 128, (yy - foot[1] - 4) / 26)
    a = ((1.0 - d) * 3.2 + (clod - 0.5) * 3.4).clip(0, 1)
    earth = ramp((clod * 1.3 - 0.2 + (foot[1] - yy) / 90).clip(0, 1), [(0, (16, 10, 14)), (0.6, (52, 32, 34)), (1, (98, 64, 60))])
    out = over(np.dstack([earth, a * 255]), out)
    return cv2.GaussianBlur(kuwahara(out, 3), (0, 0), 0.7)


# -------------------------------------------------------- pieces of the sheets
def skull():
    """The horned skull without its chain, collar and blood."""
    im = load("evolved-weapons-sheet")[260:682, 60:560]
    head = polygon(im.shape, [(206, 118), (222, 100), (262, 88), (300, 92), (336, 112), (368, 140), (380, 172), (398, 190), (402, 212), (412, 240), (404, 252), (408, 280), (404, 310), (390, 330), (374, 342), (350, 340), (330, 330), (318, 306), (290, 312), (262, 306), (240, 300), (214, 268), (200, 232), (204, 190), (196, 160)])
    left = polygon(im.shape, [(206, 136), (170, 142), (128, 156), (92, 178), (62, 212), (46, 262), (50, 306), (72, 346), (106, 362), (140, 356), (172, 330), (150, 336), (124, 328), (104, 300), (102, 268), (120, 244), (152, 234), (186, 240), (214, 262), (222, 200)])
    right = polygon(im.shape, [(300, 88), (318, 66), (348, 52), (384, 52), (420, 72), (450, 108), (468, 154), (462, 190), (444, 214), (438, 176), (424, 142), (402, 128), (384, 136), (374, 152), (344, 118)])
    a = np.maximum.reduce([head, left, right])
    red = im[..., 2] - np.maximum(im[..., 0], im[..., 1])
    a = a * (1 - cv2.GaussianBlur(((red > 52) & (head < 0.5)).astype(np.float32), (0, 0), 1.0))
    return lift(np.dstack([im, a * 255]), 0.72)


def rock():
    im = load("elite-affix-icons")[512:1024, 0:512]
    yy, xx = np.mgrid[0:512, 0:512].astype(np.float32)
    d = np.hypot(xx - 291, yy - 316)
    out = lift(np.dstack([im, ((112 - d) / 2.0).clip(0, 1) * 255]), 0.72)
    return out[190:442, 165:417]


def crystal():
    """The tall crystal, its foot broken to a point."""
    im = load("elite-affix-icons")[512:1024, 1024:1536]
    a = polygon(im.shape, [(246, 122), (258, 146), (270, 168), (282, 200), (276, 250), (268, 300), (258, 340), (240, 392), (226, 360), (204, 338), (194, 296), (192, 250), (196, 206), (222, 160)], 0.8)
    return lift(np.dstack([im, a * 255]), 0.74)[112:400, 180:296]


def cluster():
    im = load("elite-affix-icons")[512:1024, 1024:1536]
    lum = im.max(2)
    a = ((cv2.GaussianBlur(lum, (0, 0), 0.8) - 50) / 34).clip(0, 1)
    solid = cv2.morphologyEx((a > 0.5).astype(np.uint8), cv2.MORPH_CLOSE, np.ones((9, 9), np.uint8)).astype(np.float32)
    a = np.maximum(a, cv2.GaussianBlur(solid, (0, 0), 0.8)) * polygon(im.shape, [(130, 118), (350, 118), (385, 240), (392, 440), (330, 458), (120, 458), (78, 440), (84, 300)])
    return lift(np.dstack([im, a * 255]), 0.76)[108:462, 72:408]


def gauntlet():
    im = load("hero-weapons-sheet")[590:900, 683:920]
    lum = im.max(2)
    a = ((cv2.GaussianBlur(lum, (0, 0), 1.0) - 34) / 20).clip(0, 1)
    solid = cv2.morphologyEx((a > 0.4).astype(np.uint8), cv2.MORPH_CLOSE, np.ones((13, 13), np.uint8)).astype(np.float32)
    a = np.maximum(a, cv2.GaussianBlur(solid, (0, 0), 0.8))
    keep = polygon(im.shape, [(40, 52), (190, 52), (222, 100), (222, 222), (176, 240), (176, 280), (152, 309), (112, 309), (92, 242), (6, 224)], 1.5)
    return lift(np.dstack([im, a * keep * 255]), 0.6)


# ---------------------------------------------------------------------- icons
def bolt(points, size, thick, forks=5, seed=0):
    """A painted lightning stroke on a canvas of size (w, h)."""
    r = np.random.default_rng(seed)
    w, h = size
    core = np.zeros((h, w), np.float32)

    def stroke(p, q, t, depth):
        p, q = np.array(p, float), np.array(q, float)
        n = max(3, int(np.hypot(*(q - p)) / 13))
        side = np.array([-(q - p)[1], (q - p)[0]]) / max(np.hypot(*(q - p)), 1)
        pts = [p + (q - p) * i / n + side * (r.normal(0, 7.5) if 0 < i < n else 0) for i in range(n + 1)]
        for i in range(n):
            k = t * (1 - 0.55 * i / n)
            cv2.line(core, tuple(np.int32(pts[i] * 16)), tuple(np.int32(pts[i + 1] * 16)), 1.0, max(1, int(round(k))), cv2.LINE_AA, 4)
        if depth:
            for _ in range(forks if depth > 1 else 2):
                i = r.integers(1, n)
                turn = r.choice([-1, 1]) * r.uniform(0.45, 1.0)
                d = (q - p) / np.hypot(*(q - p))
                d = np.array([d[0] * np.cos(turn) - d[1] * np.sin(turn), d[0] * np.sin(turn) + d[1] * np.cos(turn)])
                stroke(pts[i], pts[i] + d * np.hypot(*(q - p)) * r.uniform(0.18, 0.36), t * 0.45, depth - 1)
    for p, q in zip(points, points[1:]):
        stroke(p, q, thick, 2)
    halo = cv2.GaussianBlur(core, (0, 0), 7) * 1.5 + cv2.GaussianBlur(core, (0, 0), 2.2) * 0.8
    heat = np.maximum(core, halo.clip(0, 0.8))
    rgb = ramp(heat, [(0, (14, 24, 52)), (0.3, (38, 74, 138)), (0.62, (110, 162, 222)), (0.85, (196, 226, 250)), (1, (246, 250, 255))])
    return np.dstack([rgb, (heat * 1.5).clip(0, 1) * 255])


# frame icon, inside of the frame (left, top, right, bottom), how the corners are cut, arch
FRAMES = {1: ("blood_1", (18, 17, 138, 143), 13, 0), 2: ("blood_2", (15, 20, 114, 143), 11, 0), 3: ("blood_3", (14, 24, 104, 146), 9, 34)}


def icon(name, stage, paint, glow, manifest):
    base, (x0, y0, x1, y1), c, arch = FRAMES[stage]
    im = cv2.imdecode(np.fromfile(OUT / "icons" / f"{base}.png", np.uint8), cv2.IMREAD_UNCHANGED).astype(np.float32)
    h, w = im.shape[:2]
    if arch:
        top = [(x0 + (x1 - x0) * k / 12, y0 + arch * abs(k / 6 - 1) ** 2.0) for k in range(13)]
    else:
        top = [(x0, y0 + c), (x0 + c, y0), (x1 - c, y0), (x1, y0 + c)]
    inside = polygon(im.shape, top + [(x1, y1 - c), (x1 - c, y1), (x0 + c, y1), (x0, y1 - c)], 0.9)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    leather = 34 + (field(h, w, [(1.0, 1.4, 1.0), (4, 5, 0.7)]) - 0.5) * 20
    d = np.hypot((xx - (x0 + x1) / 2) / (x1 - x0), (yy - (y0 + y1) / 2) / (y1 - y0))
    panel = np.dstack([leather * 1.0, leather * 0.96, leather * 1.0]) * (1.12 - 0.75 * d)[..., None]
    panel += np.array(glow, np.float32)[::-1] * np.exp(-(d / 0.30) ** 2)[..., None]
    k = 3                                                   # paint is laid out at three times the size
    art = shrink(paint(((x1 - x0) * k, (y1 - y0) * k)), 1 / k)
    pic = np.zeros((h, w, 4), np.float32)
    pic[y0:y0 + art.shape[0], x0:x0 + art.shape[1]] = art[:h - y0, :w - x0]
    a = pic[..., 3:] / 255
    panel = panel * (1 - a) + pic[..., :3] * a
    # the gilt thorns in the corners stay in front
    out = im.copy()
    m = inside[..., None]
    out[..., :3] = im[..., :3] * (1 - m) + panel * m
    save(OUT / "icons" / f"{name}_{stage}.png", out)
    manifest[f"icons/{name}_{stage}"] = dict(size=[w, h], anchor=[w // 2, h])


def put(key, im, manifest, anchor=None):
    save(OUT / f"{key}.png", im)
    h, w = im.shape[:2]
    manifest[key] = dict(size=[w, h], anchor=list(anchor or (w // 2, h // 2)))


def main():
    path = OUT / "manifest.json"
    manifest = json.loads(path.read_text())
    for k in [k for k in manifest if k.startswith("spells/")]:
        del manifest[k]
    (OUT / "spells").mkdir(exist_ok=True)

    fire = comet(4)
    for i, im in enumerate(fire):
        put(f"spells/fireball_{i}", shrink(im, 0.5), manifest, (112, 45))   # anchored at the burning head
    for i, im in enumerate(blast(7)):
        put(f"spells/blast_{i}", shrink(im, 0.62), manifest)
    for i, im in enumerate(tongues(4)):
        im = shrink(im, 0.5)
        put(f"spells/flame_{i}", im, manifest, (im.shape[1] // 2, im.shape[0] - 8))

    bone = skull()
    trail = comet(4, 520, 330, 104)
    heads = []
    for i, im in enumerate(trail):
        head = warp(bone, (520, 330), -26, 0.60, (386, 168), (290, 215))
        lick = im.copy()
        lick[..., 3] *= 0.85 * polygon(im.shape, [(0, 0), (330, 0), (300, 165), (330, 330), (0, 330)], 22)      # flames run back over the bone
        warm = tint(head, (60, 150, 255), 0.22)
        heads.append(over(lick, over(warm, im)))
        put(f"spells/fireskull_{i}", shrink(heads[-1], 0.5), manifest, (193, 82))

    stone = rock()
    fall = []
    for i, im in enumerate(comet(4, 460, 270, 86, core=0.95)):
        ball = warp(stone, (460, 270), 35, 0.72, (346, 135))
        lick = im.copy()
        lick[..., 3] *= 0.8 * polygon(im.shape, [(0, 0), (300, 0), (285, 135), (300, 270), (0, 270)], 16)
        fall.append(over(lick, over(ball, im)))
        put(f"spells/meteor_{i}", shrink(fall[-1], 0.6), manifest, (208, 81))

    ice = crystal()
    shard = warp(ice, (300, 130), 90, 1.0)
    put("spells/shard", shrink(shard, 0.5), manifest)
    peaks = cluster()
    im = shrink(peaks, 0.5)
    put("spells/ice_spikes", im, manifest, (im.shape[1] // 2, im.shape[0] - 14))

    # icons ------------------------------------------------------------------
    def scene(*items):
        def paint(size):
            out = np.zeros((size[1], size[0], 4), np.float32)
            for im, angle, scale, x, y in items:
                out = over(warp(im, size, angle, scale, (x * size[0], y * size[1])), out)
            return out
        return paint

    icon("fireball", 1, scene((fire[0], -38, 1.25, 0.47, 0.53)), (52, 20, 6), manifest)
    icon("fireball", 2, scene((fire[1], -38, 0.95, 0.40, 0.33), (fire[3], -38, 1.05, 0.55, 0.68)), (52, 20, 6), manifest)
    icon("fireball", 3, scene((trail[2], 90, 0.62, 0.50, 0.40), (warp(bone, (520, 440), 0, 0.92), -4, 0.62, 0.50, 0.60)), (74, 26, 6), manifest)
    hand = gauntlet()
    icon("chain", 1, scene((hand, 0, 1.32, 0.56, 0.42)), (10, 22, 48), manifest)
    icon("chain", 2, lambda s: over(bolt([(s[0] * .70, s[1] * .04), (s[0] * .46, s[1] * .42), (s[0] * .60, s[1] * .52), (s[0] * .34, s[1] * .97)], s, 13, seed=4), bolt([(s[0] * .20, s[1] * .05), (s[0] * .30, s[1] * .45), (s[0] * .16, s[1] * .80)], s, 7, seed=8)), (12, 26, 56), manifest)
    ring = cv2.imdecode(np.fromfile(OUT / "effects" / "skull_ring.png", np.uint8), cv2.IMREAD_UNCHANGED).astype(np.float32)
    grey = ring[..., :3].max(2) / 255
    ring[..., :3] = ramp(grey ** 0.8, [(0, (8, 14, 30)), (0.4, (44, 78, 132)), (0.75, (140, 186, 228)), (1, (244, 250, 255))])
    def storm(s):
        out = warp(ring, s, 0, s[0] / 414 * 1.0, (s[0] * .5, s[1] * .57))
        for i, (x, y, t) in enumerate([(0.10, 0.36, 5), (0.90, 0.36, 5), (0.5, 0.0, 15)]):
            out = over(bolt([(s[0] * (0.5 + (x - 0.5) * 0.7), s[1] * 0.02), (s[0] * (0.5 + (0.5 - x) * 0.25), s[1] * 0.50), (s[0] * x, s[1] * (0.98 if t > 9 else 0.90))] if t < 9 else [(s[0] * .56, 0), (s[0] * .44, s[1] * .46), (s[0] * .57, s[1] * .56), (s[0] * .47, s[1] * .99)], s, t, 4, seed=30 + i), out)
        return out
    icon("chain", 3, storm, (22, 44, 86), manifest)
    icon("frost", 1, scene((ice, 42, 1.18, 0.50, 0.50)), (12, 26, 36), manifest)
    icon("frost", 2, scene((ice, -26, 0.86, 0.27, 0.54), (ice, 26, 0.86, 0.73, 0.54), (ice, 0, 1.08, 0.50, 0.46)), (12, 26, 36), manifest)
    icon("frost", 3, scene(*[(ice, 45 * i, 0.48, 0.5 + 0.23 * np.sin(np.pi * i / 4), 0.57 - 0.18 * np.cos(np.pi * i / 4)) for i in (1, 3, 5, 7)], *[(ice, 90 * i, [0.72, 0.50][i % 2], 0.5 + 0.25 * np.sin(np.pi * i / 2), 0.57 - 0.25 * np.cos(np.pi * i / 2)) for i in range(4)]), (22, 44, 60), manifest)
    icon("meteor", 1, scene((fall[0], 128, 0.92, 0.55, 0.45)), (52, 18, 6), manifest)
    icon("meteor", 2, scene((fall[1], 128, 0.52, 0.76, 0.27), (fall[3], 128, 0.74, 0.44, 0.60)), (52, 18, 6), manifest)
    icon("meteor", 3, scene((fall[1], 128, 0.36, 0.24, 0.30), (fall[2], 128, 0.34, 0.86, 0.66), (fall[3], 128, 0.76, 0.54, 0.54)), (86, 28, 8), manifest)

    # what bosses call up ----------------------------------------------------
    for i, im in enumerate(pyre(6)):
        im = shrink(im, 0.5)
        put(f"spells/hellfire_{i}", im, manifest, (im.shape[1] // 2, im.shape[0] - 13))
    for i, im in enumerate(comet(4, 340, 220, 62, stops=HELL)):
        put(f"spells/hellbreath_{i}", shrink(im, 0.5), manifest, (126, 55))
    for i in range(2):
        im = shrink(briar(5 + i), 0.5)
        put(f"spells/briar_{i}", im, manifest, (im.shape[1] // 2, im.shape[0] - 16))
    path.write_text(json.dumps(dict(sorted(manifest.items())), indent=1), newline="\n")


if __name__ == "__main__":
    main()
