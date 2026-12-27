"""Straightens the painted thorn whip into one long strip, so that the game can
bend it any way it likes, and cuts out the loose rose petals beside it.

    python tools/make_whip.py
Reads assets/sprites/weapons/whip_evolved.png (cut by slice_sheets.py).
"""
import json
import os

import numpy as np
from PIL import Image
from scipy.interpolate import splev, splprep
from scipy.ndimage import binary_dilation, label, map_coordinates

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "sprites")
# down the middle of the vine, from the grip to the tip
SPINE = [(238, 84), (222, 75), (205, 71.5), (185, 71), (165, 75), (145, 81), (125, 88), (105, 96), (85, 103.5), (65, 109), (48, 109),
         (33, 103), (22, 91), (18, 77), (22, 62), (33, 48), (48, 37), (66, 27.5), (86, 19.5), (108, 15.5), (130, 15.5), (147, 19), (154, 25),
         (147, 30.5), (130, 33.5), (112, 37), (97, 40.5)]
HALF = 15            # how far the thorns reach to each side
ZOOM = 2             # finer than the painting, to stay smooth when bent
PETALS = [(183, 31, 213, 46), (236, 37, 273, 64), (150, 179, 178, 201), (84, 208, 105, 224)]


def straighten(im):
    pre = im.copy()
    pre[..., :3] *= im[..., 3:]
    tck, _ = splprep(np.array(SPINE, float).T, s=6)
    u = np.linspace(0, 1, 4000)
    x, y = splev(u, tck)
    run = np.concatenate([[0], np.cumsum(np.hypot(np.diff(x), np.diff(y)))])
    n = int(run[-1] * ZOOM)
    u = np.interp(np.linspace(0, run[-1], n), run, u)
    x, y = splev(u, tck)
    dx, dy = splev(u, tck, der=1)
    d = np.hypot(dx, dy)
    off = np.linspace(-HALF, HALF, HALF * 2 * ZOOM)[:, None]
    px, py = x - dy / d * off, y + dx / d * off
    strip = np.stack([map_coordinates(pre[..., c], [py, px], order=1) for c in range(4)], -1)
    # neighbouring loops of the painting do not belong to this stretch
    lab, _ = label(strip[..., 3] > 0.25)
    mid = strip.shape[0] // 2
    own = np.unique(lab[mid - 6:mid + 6])
    strip[~binary_dilation(np.isin(lab, own[own > 0]), iterations=2)] = 0
    a = strip[..., 3:]
    rgb = np.where(a > 0.01, strip[..., :3] / np.maximum(a, 0.01), 0)
    # it has to read on dark floors
    rgb = np.clip(np.clip(rgb, 0, 1) ** 0.72 * np.array([1.12, 0.95, 0.9]), 0, 1)
    return np.concatenate([rgb, a], -1), [0, mid]


def petal(im, box):
    x0, y0, x1, y1 = box
    cut = im[y0:y1, x0:x1].copy()
    lab, _ = label(cut[..., 3] > 0.2)
    big = np.argmax(np.bincount(lab.ravel())[1:]) + 1
    cut[(lab != big) & (lab > 0)] = 0
    cut[..., :3] = np.clip(cut[..., :3] ** 0.85 * 1.1, 0, 1)
    return cut, [cut.shape[1] // 2, cut.shape[0] // 2]


def main():
    im = np.asarray(Image.open(os.path.join(ROOT, "weapons", "whip_evolved.png")).convert("RGBA")).astype(float) / 255
    made = {"weapons/whip_lash": straighten(im)}
    for i, box in enumerate(PETALS):
        made["effects/petal_%d" % i] = petal(im, box)
    path = os.path.join(ROOT, "manifest.json")
    with open(path, encoding="utf-8") as f:
        manifest = json.load(f)
    for key, (rgba, anchor) in made.items():
        Image.fromarray((rgba * 255 + 0.5).astype("uint8")).save(os.path.join(ROOT, key + ".png"))
        manifest[key] = dict(size=[rgba.shape[1], rgba.shape[0]], anchor=anchor)
        print(key, manifest[key])
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(json.dumps(dict(sorted(manifest.items())), indent=1))


if __name__ == "__main__":
    main()
