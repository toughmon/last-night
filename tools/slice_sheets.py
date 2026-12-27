#!/usr/bin/env python3
"""Cut the design sheets in art_source/sheets into transparent game sprites.

    python -I tools/slice_sheets.py [--only NAME_PREFIX]

Writes assets/sprites/**.png and assets/sprites/manifest.json
(size + foot anchor of every sprite, in pixels of the exported PNG).
"""
import json, os, sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path
import numpy as np
import cv2
from scipy import ndimage as ndi

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "art_source" / "sheets"
OUT = ROOT / "assets" / "sprites"


# ----------------------------------------------------------------- image io
def load(name):
    im = cv2.imdecode(np.fromfile(SRC / f"{name}.webp", np.uint8), cv2.IMREAD_COLOR)
    return im.astype(np.float32)


def save(path, rgba):
    path.parent.mkdir(parents=True, exist_ok=True)
    ok, buf = cv2.imencode(".png", np.clip(rgba + 0.5, 0, 255).astype(np.uint8), [cv2.IMWRITE_PNG_COMPRESSION, 9])
    assert ok
    buf.tofile(path)


# ------------------------------------------------------------------ matting
def estimate_background(im):
    """The sheets sit on a nearly flat dark grey; follow its slow drift."""
    g = im.mean(2)
    mean = cv2.blur(im, (9, 9))
    std = np.sqrt(np.maximum(cv2.blur(g * g, (9, 9)) - cv2.blur(g, (9, 9)) ** 2, 0))
    base = np.median(im[std < 1.6], axis=0)
    flat = (np.abs(mean - base).max(2) < 6) & (std < 1.8)
    w = flat.astype(np.float32)
    k = 0.0
    num = cv2.GaussianBlur(im * w[..., None], (0, 0), 40)
    den = cv2.GaussianBlur(w, (0, 0), 40)
    bg = (num + base * 1e-3) / (den[..., None] + 1e-3)
    return bg, std


def matte_solid(im, noise, haze=0.0):
    """Opaque art. Pockets of background enclosed by limbs become holes too."""
    bg, std = estimate_background(im)
    diff = np.abs(im - bg).max(2)
    soft = np.abs(cv2.GaussianBlur(im, (0, 0), 1.6) - bg).max(2)
    std5 = np.sqrt(np.maximum(cv2.blur(im.mean(2) ** 2, (5, 5)) - cv2.blur(im.mean(2), (5, 5)) ** 2, 0))
    like_bg = (soft < 2.6 + noise) & (std5 < 1.6 + noise)
    like_bg = cv2.morphologyEx(like_bg.astype(np.uint8), cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5, 5)))
    lab, n = ndi.label(like_bg)
    area = np.bincount(lab.ravel(), minlength=n + 1)
    keep = area > 90
    keep[0] = False
    back = keep[lab]
    # grow back into the soft fringe the opening removed
    grow = diff < 4.0 + noise * 2
    for _ in range(3):
        back |= ndi.binary_dilation(back) & grow
    dist = cv2.distanceTransform((~back).astype(np.uint8), cv2.DIST_L2, 5)
    lo, hi = 3.0 + noise, 26.0
    ramp = np.clip((diff - lo) / (hi - lo), 0, 1)
    inside = np.clip((dist - 0.6) / 2.6, 0, 1)
    alpha = np.maximum(ramp * np.clip(dist, 0, 1), inside ** 1.5)
    alpha[back] = 0

    # Painted contact shadows: smooth, colourless, darker than the backdrop. The
    # game draws its own. `ground` is a looser test that would also match black
    # cloth, so process() only applies it to the strip a figure stands on.
    d = bg - im
    chroma = d.max(2) - d.min(2)
    shade = (d.min(2) > 1.5) & (chroma < 4.5) & (std < 3.2)
    shade = cv2.morphologyEx(shade.astype(np.uint8), cv2.MORPH_OPEN, np.ones((5, 5), np.uint8)) > 0
    lab, n = ndi.label(shade)
    hit = np.unique(lab[ndi.binary_dilation(back, iterations=3) & shade])
    shade = np.isin(lab, hit[hit > 0])
    peak = cv2.dilate(-d.min(2), np.ones((7, 7), np.uint8))
    ground = (cv2.blur(d.mean(2), (5, 5)) > 1.0) & (cv2.blur(chroma, (5, 5)) < 6) & (peak < 8)
    ground = cv2.dilate(ground.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
    ground &= peak < 12

    # Haze (fire, water spray, dust between branches): faint, smooth and brighter
    # than the backdrop. Coverage follows its light instead of being opaque.
    e = (im - bg).max(2)
    e_soft = cv2.GaussianBlur(np.maximum(e, 0), (0, 0), 2.0)
    faint = (e > 0) & (std < 3.0)
    if haze:
        faint |= (e_soft < haze) & (std5 < 3.0 + haze * 0.2) & (cv2.blur(d.mean(2), (7, 7)) < 0.5)
    faint = cv2.morphologyEx(faint.astype(np.uint8), cv2.MORPH_OPEN, np.ones((5, 5), np.uint8)) > 0
    reach = ndi.binary_propagation(back, mask=back | faint, structure=np.ones((3, 3)))
    near = cv2.distanceTransform((~back).astype(np.uint8), cv2.DIST_L2, 5) < 40
    alpha = np.where(faint & reach & near, np.minimum(alpha, np.clip(e_soft / 95.0, 0, 1)), alpha)
    alpha = np.where(shade, 0, alpha)
    alpha[0, 0] = 0
    matte_solid.ground = ground
    return im, bg, alpha


def matte_glow(im, noise, white=105.0):
    """Light on black: coverage is brightness, colour is un-multiplied."""
    bg, _ = estimate_background(im)
    e = np.maximum(im - bg, 0).max(2)
    alpha = np.clip((e - 2.0 - noise * 1.5) / white, 0, 1)
    return im, bg, alpha


def resolve(im, bg, alpha):
    a = np.maximum(alpha, 1e-3)[..., None]
    col = np.where(alpha[..., None] > 0.02, (im - (1 - a) * bg) / a, 0)
    col = np.clip(col, 0, 255)
    # bleed colour outwards so filtering never pulls in black
    solid = alpha > 0.35
    if solid.any() and not solid.all():
        idx = ndi.distance_transform_edt(~solid, return_distances=False, return_indices=True)
        near = col[idx[0], idx[1]]
        col = np.where((alpha > 0.02)[..., None], col, near)
    return np.dstack([col, alpha * 255])


# ---------------------------------------------------------------- splitting
def assign_cells(alpha, diff, xcuts, ycuts):
    """Whole blobs go to one grid cell; blobs that bridge cells are cut along
    the faintest seam between them."""
    h, w = alpha.shape
    cols, rows = len(xcuts) - 1, len(ycuts) - 1
    cx = np.clip(np.searchsorted(xcuts, np.arange(w), side="right") - 1, 0, cols - 1)
    cy = np.clip(np.searchsorted(ycuts, np.arange(h), side="right") - 1, 0, rows - 1)
    cell = cy[:, None] * cols + cx[None, :]
    mask = alpha > 0.12
    joined = cv2.dilate(mask.astype(np.uint8), np.ones((3, 3), np.uint8)) > 0
    lab, n = ndi.label(joined, np.ones((3, 3)))
    count = np.zeros((n + 1, cols * rows), np.int64)
    np.add.at(count, (lab[mask], cell[mask]), 1)
    total = count.sum(1)
    best = count.argmax(1)
    owner = best[lab]
    owner[lab == 0] = cell[lab == 0]
    for i in range(1, n + 1):
        parts = np.nonzero(count[i] > max(5000, 0.15 * total[i]))[0]
        if len(parts) < 2:
            continue
        region = lab == i
        core = cv2.distanceTransform((mask & region).astype(np.uint8), cv2.DIST_L2, 5)
        markers = np.zeros((h, w), np.int32)
        markers[~region] = 999
        for c in parts:
            r0, c0 = divmod(int(c), cols)
            y0, y1, x0, x1 = ycuts[r0], ycuts[r0 + 1], xcuts[c0], xcuts[c0 + 1]
            sub = np.zeros((h, w), bool)
            sub[int(y0 + .22 * (y1 - y0)):int(y0 + .78 * (y1 - y0)), int(x0 + .22 * (x1 - x0)):int(x0 + .78 * (x1 - x0))] = True
            markers[(core > 4) & sub & region] = c + 1
        height = 255 - np.clip(cv2.GaussianBlur(diff, (0, 0), 1.2) * 4 + core * 2, 0, 255)
        ws = cv2.watershed(cv2.cvtColor(height.astype(np.uint8), cv2.COLOR_GRAY2BGR), markers.copy())
        good = region & (ws > 0) & (ws < 999)
        idx = ndi.distance_transform_edt(~good, return_distances=False, return_indices=True)
        split = ws[idx[0], idx[1]] - 1
        # a scrap cut off from its own figure belongs to the figure it touches
        for _ in range(2):
            for c in parts:
                sl, sn = ndi.label(region & mask & (split == c), np.ones((3, 3)))
                if sn < 2:
                    continue
                size = np.bincount(sl.ravel(), minlength=sn + 1)
                size[0] = 0
                for k in np.nonzero((size > 0) & (size < size.max()))[0]:
                    piece = sl == k
                    rim = ndi.binary_dilation(piece, iterations=4) & ~piece & region & mask & (split != c)
                    if rim.sum() > 6:
                        split[piece] = np.bincount(split[rim]).argmax()
        owner[region] = split[region]
    return owner


def drop_strays(rgba):
    """Remove small bits lying clearly outside the main figure."""
    a = rgba[..., 3] > 40
    lab, n = ndi.label(cv2.dilate(a.astype(np.uint8), np.ones((5, 5), np.uint8)), np.ones((3, 3)))
    if n < 2:
        return rgba
    area = np.bincount(lab.ravel(), minlength=n + 1)
    area[0] = 0
    main = int(area.argmax())
    boxes = ndi.find_objects(lab)
    my, mx = boxes[main - 1]
    for i, (by, bx) in enumerate(boxes, 1):
        if i == main or area[i] > 0.12 * area[main]:
            continue
        cy, cx = (by.start + by.stop) / 2, (bx.start + bx.stop) / 2
        gap = max(my.start - cy, cy - my.stop, mx.start - cx, cx - mx.stop)
        if gap > 0:
            rgba[..., 3][lab == i] = 0
    return rgba


def drop_specks(rgba, min_area):
    a = rgba[..., 3] > 24
    lab, n = ndi.label(a, np.ones((3, 3)))
    if n:
        area = np.bincount(lab.ravel(), minlength=n + 1)
        rgba[..., 3][(area < min_area)[lab] & (lab > 0)] = 0
    return rgba


def crop(rgba, pad=3, floor=10):
    ys, xs = np.nonzero(rgba[..., 3] > floor)
    if len(ys) == 0:
        return rgba, (0, 0)
    y0, y1 = max(ys.min() - pad, 0), min(ys.max() + pad + 1, rgba.shape[0])
    x0, x1 = max(xs.min() - pad, 0), min(xs.max() + pad + 1, rgba.shape[1])
    out = rgba[y0:y1, x0:x1].copy()
    out[[0, -1], :, 3] = 0
    out[:, [0, -1], 3] = 0
    return out, (x0, y0)


def resize(rgba, s):
    if abs(s - 1) < 1e-3:
        return rgba
    h, w = rgba.shape[:2]
    size = (max(1, round(w * s)), max(1, round(h * s)))
    a = rgba[..., 3:4] / 255
    pre = np.dstack([rgba[..., :3] * a, rgba[..., 3]])
    pre = cv2.resize(pre, size, interpolation=cv2.INTER_AREA if s < 1 else cv2.INTER_CUBIC)
    na = np.clip(pre[..., 3:4], 0, 255) / 255
    full = cv2.resize(rgba[..., :3], size, interpolation=cv2.INTER_AREA)
    col = np.where(na > 0.02, pre[..., :3] / np.maximum(na, 1e-3), full)
    return np.dstack([np.clip(col, 0, 255), np.clip(pre[..., 3], 0, 255)])


def foot_anchor(rgba):
    """x = where the body mass stands, y = lowest solid row."""
    a = rgba[..., 3] / 255
    h, w = a.shape
    solid = a > 0.5
    rows = np.nonzero(solid.sum(1) > max(3, w * 0.015))[0]
    y = int(rows.max()) if len(rows) else h - 1
    core = cv2.erode(solid.astype(np.uint8), np.ones((max(3, w // 40) | 1,) * 2, np.uint8))
    col = (core if core.sum() > 50 else solid).sum(0).astype(np.float64)
    c = np.cumsum(col)
    x = int(np.searchsorted(c, c[-1] * 0.5)) if c[-1] > 0 else w // 2
    return [x, y]


def lift(rgba, gamma, sat=1.0):
    """Mid-tone lift so dark art keeps its silhouette at game size."""
    if gamma == 1 and sat == 1:
        return rgba
    c = rgba[..., :3] / 255
    c = c ** gamma
    g = c.mean(2, keepdims=True)
    c = np.clip(g + (c - g) * sat, 0, 1)
    return np.dstack([c * 255, rgba[..., 3]])


# ------------------------------------------------------------------- config
def S(sheet, cols, rows, folder, names, height=None, scale=None, mode="solid", noise=0.5, gamma=0.86, specks=60, **kw):
    return dict(sheet=sheet, cols=cols, rows=rows, folder=folder, names=names, height=height, scale=scale,
                mode=mode, noise=noise, gamma=gamma, specks=specks, **kw)


SKINS = ["silver", "ash", "flooded", "rose", "frost", "raven"]
BOSS_POSE = ["idle", "attack", "awakened"]
BOSS_ACT = ["move", "windup", "impact", "special", "awakened_act", "defeat"]
WEAPONS_A = ["", "crow", "lantern", "blood", "whip", "scythe"]
WEAPONS_B = ["crossbow", "holywater", "spear", "rune", "shield", "bell"]
MONSTERS = {
    2: ["ash_wraith", "burnt_treant", "ember_imp", "ash_wolf", "scorched_crow", "charcoal_golem"],
    3: ["drowned_sailor", "water_slime", "candle_ghost", "tomb_crab", "blue_eel", "violet_angler"],
    4: ["rose_knight", "hedge_golem", "thorn_wolf", "golden_moth", "weeping_angel", "vine_serpent"],
    5: ["frost_knight", "snow_wolf", "frost_gargoyle", "bell_golem", "frozen_crow", "dawn_wraith"],
}
LUCKY = [("toad", "lucky-toad"), ("hyena", "grave-hyena"), ("weasel", "sly-weasel")]
# speed lines, puffs and flying coins painted around the poses: the game adds its own
LOOSE = {
    "toad": [
        [(1470, 205), (1660, 205), (1660, 262), (1600, 264), (1560, 266), (1548, 300), (1546, 400), (1572, 425), (1592, 470), (1594, 505), (1640, 515), (1660, 580), (1470, 580)],
        [(1640, 530), (1795, 530), (1820, 545), (1900, 545), (1900, 520), (1935, 516), (2010, 516), (2010, 580), (1640, 580)],
        [(1030, 780), (1092, 780), (1092, 845), (1030, 845)],
        [(1010, 930), (1050, 930), (1074, 985), (1078, 1030), (1084, 1080), (1175, 1084), (1175, 1115), (1010, 1115)],
        [(1402, 940), (1500, 940), (1500, 1010), (1430, 1008), (1402, 996)], [(1160, 1085), (1500, 1085), (1500, 1115), (1160, 1115)],
        [(1600, 665), (1800, 665), (1800, 700), (1772, 748), (1730, 758), (1690, 785), (1660, 788), (1600, 780)],
        [(1893, 760), (1965, 760), (1965, 850), (1893, 835)], [(1500, 1098), (2040, 1098), (2040, 1150), (1500, 1150)]],
    "weasel": [
        [(1290, 440), (1346, 440), (1350, 500), (1398, 508), (1385, 540), (1362, 562), (1346, 590), (1344, 608), (1404, 612), (1402, 580), (1412, 560), (1435, 534), (1475, 540), (1520, 520), (1545, 530),
         (1552, 556), (1585, 582), (1648, 586), (1652, 560), (1645, 530), (1650, 512), (1710, 510), (1718, 490), (1840, 480), (1840, 690), (1290, 690)],
        [(1340, 225), (1400, 225), (1452, 272), (1440, 285), (1340, 285)]],
}
CH1 = ["shadow_imp", "grave_serpent", "spear_wraith", "skeleton_knight", "plague_cultist", "stone_gargoyle"]

# the bone mace of the sheets is no item: it is the hero's own blow and only
# needs its first icon ("" skips a cell)
skip = lambda pattern, names: [pattern.format(n) if n else "" for n in names]

SHEETS = [
    # hero: every sheet is scaled so that the standing body is ~300 px tall
    S("hero-sheet", 3, 2, "hero/default", ["idle_crow", "idle", "side", "back", "attack", "hit"], scale=0.53, noise=0.9, gamma=0.8, whole_head=("idle_crow", "idle", "side", "back", "attack", "hit")),
    S("hero-action-sheet", 4, 2, "hero/default", ["walk1", "walk2", "walk3", "walk4", "windup", "swing", "hurt", "dead"], scale=0.585, noise=0.9, gamma=0.8),
    S("hero-weapons-sheet", 3, 2, "hero/weapons", ["crossbow", "holywater", "spear", "shield", "rune", "bell"], scale=0.55, noise=0.8, gamma=0.8),
    S("hero-skins-sheet", 3, 2, "hero/skins", [f"{s}_idle" for s in SKINS], scale=0.49, noise=0.8, gamma=0.84),
    S("hero-skins-attack", 3, 2, "hero/skins", [f"{s}_attack" for s in SKINS], scale=0.55, noise=0.8, gamma=0.84),
    S("hero-legendary-sheet", 3, 2, "hero/eclipse", ["idle_crow", "idle", "side", "back", "attack", "hit"], scale=0.52, noise=1.1, gamma=0.78),
    S("hero-legendary-action", 3, 2, "hero/eclipse", ["walk", "windup", "swing", "ultimate", "hurt", "dead"], scale=0.52, noise=1.2, gamma=0.78),
    S("hero-legendary-set", 3, 2, "hero/eclipse", ["crow", "crow_fly", "crow_dive", "", "lantern", "scythe"], scale=0.4, gamma=0.8, haze=26),
    S("crow-skins-sheet", 3, 2, "crow", SKINS, scale=0.26, noise=0.8, gamma=0.84),
    # large figures for menus ("" skips a cell)
    S("hero-sheet", 3, 2, "portrait", ["default"] + [""] * 5, scale=1.0, noise=0.9, gamma=0.78, whole_head=("default",)),
    S("hero-skins-sheet", 3, 2, "portrait", SKINS, scale=0.95, noise=0.8, gamma=0.82),
    S("hero-legendary-sheet", 3, 2, "portrait", ["eclipse"] + [""] * 5, scale=1.0, noise=1.1, gamma=0.75),
    # enemies
    S("enemies-sheet", 3, 2, "enemies/ch1", CH1, scale=0.42, gamma=0.84),
    S("enemies-action-sheet", 4, 3, "enemies/ch1", [f"{n}_{p}" for n in CH1 for p in ("move", "attack")], scale=0.54, gamma=0.84),
    *[S(f"chapter{c}-monsters", 3, 2, f"enemies/ch{c}", MONSTERS[c], scale=0.42, gamma=0.86 if c != 2 else 0.9) for c in MONSTERS],
    S("elite-monsters-sheet", 3, 2, "elites", CH1, scale=0.6, gamma=0.84),
    S("elite-attack-sheet", 3, 2, "elites", [f"{n}_attack" for n in CH1], scale=0.6, gamma=0.84),
    S("miniboss-sheet-1", 3, 1, "miniboss", ["bell_golem", "grave_keeper", "seraph"], scale=0.52, gamma=0.8),
    S("miniboss-sheet-2", 3, 1, "miniboss", ["archbishop", "jailer", "crow_queen"], scale=0.52, gamma=0.8),
    S("miniboss-attack-sheet", 3, 2, "miniboss", ["bell_golem_slam", "grave_keeper_swing", "seraph_shards", "bell_golem_ring", "grave_keeper_hands", "seraph_dive"], scale=0.8, gamma=0.8),
    # bosses
    S("boss-sheet", 3, 1, "boss/ch1", BOSS_POSE, scale=0.62, gamma=0.8),
    S("boss-action-sheet", 3, 2, "boss/ch1", BOSS_ACT, scale=0.86, gamma=0.8),
    *[S(f"chapter{c}-boss", 3, 1, f"boss/ch{c}", BOSS_POSE, scale=0.6, gamma=0.8, haze=22) for c in (2, 3, 4, 5)],
    *[S(f"chapter{c}-boss-action", 3, 2, f"boss/ch{c}", BOSS_ACT, scale=0.86, gamma=0.8, haze=22) for c in (2, 3, 4, 5)],
    # lucky monsters: the running picture is animated, the rest are painted poses.
    # Poses that look left are mirrored, so that all of them look right.
    S("lucky-toad-sheet", 3, 2, "lucky/toad", ["greet", "", "", "", "", ""], scale=0.43, gamma=1.12, floor=0.2),
    S("lucky-toad-action", 4, 2, "lucky/toad", ["", "", "", "hurt", "", "", "rest", "down"], scale=0.55, gamma=1.08, floor=0.2,
      erase=LOOSE["toad"]),
    S("lucky-toad-action", 4, 2, "enemies/lucky", ["toad"] + [""] * 7, scale=0.55, gamma=1.08, floor=0.2, mirror=("toad",)),
    S("grave-hyena-sheet", 3, 2, "lucky/hyena", ["", "greet", "", "", "rest", ""], scale=0.42, gamma=0.74),
    S("grave-hyena-sheet", 3, 2, "enemies/lucky", ["", "", "hyena", "", "", ""], scale=0.42, gamma=0.74),
    S("grave-hyena-action", 4, 2, "lucky/hyena", ["", "", "", "", "leave", "", "", "hurt"], scale=0.48, gamma=0.74, mirror=("hurt",),
      erase=[[(1740, 1180), (1840, 1180), (1840, 1260), (1745, 1260)]]),
    S("grave-hyena-action", 4, 2, "lucky/hyena", [""] * 6 + ["down", ""], scale=0.48, gamma=0.74),
    S("sly-weasel-sheet", 3, 2, "lucky/weasel", ["", "", "", "greet", "", ""], scale=0.40, gamma=0.78, floor=0.12),
    S("sly-weasel-action", 4, 2, "lucky/weasel", ["", "", "", "hurt", "rest", "", "down", "leave"], scale=0.45, gamma=0.78, floor=0.16, specks=400, mirror=("rest",),
      erase=LOOSE["weasel"]),
    S("sly-weasel-action", 4, 2, "enemies/lucky", ["", "weasel"] + [""] * 6, scale=0.45, gamma=0.78, floor=0.16),
    *[S(f"{sheet}-effects", 4, 2, f"lucky/{who}", ["burst", "circle", "pillar", "smoke" if who == "toad" else "", "", "", "" if who == "toad" else "vortex", ""], stands=False, scale=0.5, haze=34, loose=True, specks=16,
        glow={"circle", "pillar", "smoke"} | ({"burst"} if who != "hyena" else set())) for who, sheet in LUCKY],
    *[S(f"{sheet}-defeat", 4, 2, f"lucky/{who}", ["jackpot", "ring", "remains", "soul", "", "", "", ""], stands=False, scale=0.45, haze=34, loose=True, specks=16, glow={"jackpot", "ring", "soul"}) for who, sheet in LUCKY],
    *[S(f"{sheet}-defeat", 4, 2, f"lucky/{who}", [""] * 7 + ["charm"], stands=False, scale=0.3, haze=34) for who, sheet in LUCKY],
    *[S(f"{sheet}-defeat", 4, 2, "pickups", [""] * 6 + [f"crystal_{who}", ""], stands=False, scale=0.36, gamma=0.9, haze=34) for who, sheet in LUCKY],
    # weapons, effects, items
    S("evolved-weapons-sheet", 3, 2, "weapons", skip("{}_evolved", WEAPONS_A), stands=False, scale=0.5, haze=34),
    S("evolved-weapons-sheet-2", 3, 2, "weapons", [f"{w}_evolved" for w in WEAPONS_B], stands=False, scale=0.5, haze=34),
    S("weapon-effects-sheet", 3, 2, "effects", ["silver_bolt", "water_splash", "bone_burst", "storm_bolt", "skull_ring", "bell_wave"], scale=0.6, mode="glow", noise=0.3),
    S("effects-sheet", 4, 3, "effects", ["slash", "bone_shards", "feather_swirl", "holy_light", "blood_hit", "poison_cloud", "lightning", "soul", "levelup_ring", "shock_ring", "gem_burst", "heal"], stands=False, scale=0.6,
      glow={"slash", "holy_light", "lightning", "soul", "levelup_ring", "heal", "poison_cloud", "blood_hit"}),
    S("pickups-sheet", 4, 3, "pickups", ["chest_wood", "chest_iron", "chest_legend", "gem_small", "gem_large", "coins", "chicken", "potion", "magnet", "bomb", "watch", "rosary"], scale=0.36, gamma=0.9),
    S("props-sheet", 4, 3, "props", ["tombstone", "dead_tree", "pillar", "coffin", "candelabra", "fence", "angel", "well", "cart", "bones", "roses", "bell_shrine"], scale=0.7, noise=1.3, gamma=0.85, haze=20),
    S("decals-sheet", 4, 3, "decals", ["blood_pool", "blood_streak", "cracks", "summon_circle", "bones", "ash", "puddle", "moss", "leaves", "feathers", "glass", "scorch"], stands=False, scale=0.6, noise=0.7, gamma=0.95, haze=20, loose=True,
      glow={"summon_circle"}),
    S("telegraph-sheet", 4, 2, "telegraph", ["circle", "ring", "fan", "line", "cross", "triple", "spiral", "checker"], scale=1.0, mode="telegraph", gamma=1),
    # framed icons keep their dark panel, only the outside is cut
    S("weapon-evolution-icons", 6, 3, "icons", ["mace_1"] + [n for i in (1, 2, 3) for n in skip("{}_%d" % i, WEAPONS_A)][1:], mode="icon", height=160, gamma=0.8, xcuts=[416, 715, 1013, 1312, 1614], ycuts=[354, 729]),
    S("weapon-evolution-icons-2", 6, 3, "icons", [f"{w}_{i}" for i in (1, 2, 3) for w in WEAPONS_B], mode="icon", height=160, gamma=0.8, xcuts=[416, 715, 1013, 1312, 1614], ycuts=[411, 847]),
    S("passive-icons", 4, 3, "icons", ["boots", "armor", "magnet", "hourglass", "whetstone", "clover", "purse", "heart", "fangs", "monocle", "scroll", "thorns"], mode="icon", height=160, gamma=0.8, xcuts=[567, 1017, 1463], ycuts=[700, 1125]),
    S("elite-affix-icons", 4, 3, "icons/affix", ["swift", "armored", "split", "vampiric", "explosive", "poison", "frost", "lightning", "summoner", "reflect", "giant", "regen"], mode="icon", height=128, gamma=0.86),
    S("hero-skins-cards", 3, 2, "cards", SKINS, mode="icon", height=620, gamma=0.92),
    S("hero-legendary-card", 1, 1, "cards", ["eclipse"], mode="icon", height=1100, gamma=0.9),
]


def lift_shadow(a, im, bg, part):
    """A painted shadow under a leaping figure: broad, colourless and darker than
    the backdrop. Looks only at the lowest `part` of the figure."""
    body = np.nonzero((a > 0.5).sum(1) > 8)[0]
    top, bottom = body.min(), body.max()
    d = cv2.blur(bg - im, (5, 5))
    dark = (d.min(2) > 1.0) & (d.max(2) - d.min(2) < 7) & (a > 0)
    dark[:int(bottom - (bottom - top) * part)] = False
    dark = cv2.morphologyEx(dark.astype(np.uint8), cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (9, 5)))
    dark = cv2.dilate(dark, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7)))
    a *= 1 - np.clip(cv2.GaussianBlur(dark.astype(np.float32), (0, 0), 1.0) * 1.6, 0, 1)
    lab, n = ndi.label(a > 0.12, np.ones((3, 3)))
    if n > 1:
        area = np.bincount(lab.ravel(), minlength=n + 1)
        light = np.bincount(lab.ravel(), im.max(2).ravel(), n + 1) / np.maximum(area, 1)
        low = np.zeros(n + 1, bool)
        for i, box in enumerate(ndi.find_objects(lab), 1):
            low[i] = (area[i] < 700 or (light[i] < 48 and area[i] < area[1:].max() * 0.1)) and box[0].start > bottom - (bottom - top) * part * 1.3
        a[low[lab]] = 0


def fill_inside(alpha):
    """Framed icon: everything within the outline is opaque."""
    m = alpha > 0.3
    m = cv2.morphologyEx(m.astype(np.uint8), cv2.MORPH_CLOSE, np.ones((7, 7), np.uint8)) > 0
    m = ndi.binary_fill_holes(m)
    return np.maximum(alpha, m.astype(np.float32) * np.clip(cv2.distanceTransform(m.astype(np.uint8), cv2.DIST_L2, 5) / 2.5, 0, 1))


def fill_head(rgba, src):
    """Flat dark cloth can look like backdrop; close holes in the top third."""
    solid = rgba[..., 3] > 60
    ys = np.nonzero(solid.any(1))[0]
    holes = ndi.binary_fill_holes(solid) & (rgba[..., 3] < 250)
    holes &= ndi.binary_erosion(ndi.binary_fill_holes(solid), iterations=3)
    holes[ys.min() + (ys.max() - ys.min()) // 3:] = False
    rgba[holes, :3] = src[holes]
    rgba[holes, 3] = 255


def process(cfg, manifest):
    im = load(cfg["sheet"])
    mode = cfg["mode"]
    glow_names = cfg.get("glow", set())
    layers = {}
    if mode == "telegraph":
        bg, _ = estimate_background(im)
        red = im[..., 2] - np.maximum(im[..., 0], im[..., 1])
        a = np.clip((red - 6) / 22, 0, 1)
        layers["main"] = (im, bg * 0, a)
    elif mode == "glow":
        layers["main"] = matte_glow(im, cfg["noise"])
    else:
        layers["main"] = matte_solid(im, cfg["noise"], cfg.get("haze", 0.0))
    if glow_names:
        layers["glow"] = matte_glow(im, cfg["noise"], 100.0)
    base = layers["main"][2]
    cover = np.maximum(base, layers["glow"][2]) if glow_names else base
    h, w = base.shape
    xcuts = [0, *cfg.get("xcuts", [w * k / cfg["cols"] for k in range(1, cfg["cols"])]), w]
    ycuts = [0, *cfg.get("ycuts", [h * k / cfg["rows"] for k in range(1, cfg["rows"])]), h]
    diff = np.abs(im - layers["main"][1]).max(2)
    owner = assign_cells(cover, diff, xcuts, ycuts)
    for i, name in enumerate(cfg["names"]):
        if not name:
            continue
        src, bg, alpha = layers["glow" if name in glow_names else "main"]
        a = np.where(owner == i, alpha, 0).astype(np.float32)
        for poly in cfg.get("erase", ()):
            hole = np.zeros(a.shape, np.uint8)
            cv2.fillPoly(hole, [np.array(poly, np.int32)], 255)
            a *= 1 - cv2.GaussianBlur(hole, (0, 0), 1.0) / np.float32(255)
        if mode == "solid" and cfg.get("stands", True):
            body = np.nonzero((a > 0.5).sum(1) > 8)[0]
            top, bottom = body.min(), body.max()
            strip = np.zeros(a.shape, bool)
            strip[int(bottom - (bottom - top) * 0.13):] = True
            # shadows are flat slivers; boots and roots are thick, keep those
            thick = cv2.morphologyEx((a > 0.2).astype(np.uint8), cv2.MORPH_OPEN, np.ones((15, 5), np.uint8)) > 0
            a[strip & matte_solid.ground & ~thick] = 0
        if "floor" in cfg:
            lift_shadow(a, im, bg, cfg["floor"])
        if mode == "icon":
            a = fill_inside(a)
            col = src.copy()
            rgba = np.dstack([np.where(a[..., None] > 0, col, 0), a * 255])
        elif mode == "telegraph":
            rgba = np.dstack([src, a * 255])
        else:
            rgba = resolve(src, bg, a)
            rgba[..., 3] = np.where(a > 0.02, a * 255, 0)
        rgba = drop_specks(rgba, cfg["specks"])
        if mode in ("solid", "icon") and name not in glow_names and not cfg.get("loose"):
            rgba = drop_strays(rgba)
        if name in cfg.get("whole_head", ()):
            fill_head(rgba, src)
        rgba, _ = crop(rgba, floor=30 if mode == "solid" and name not in glow_names else (70 if cfg["folder"] == "cards" else 10))
        s = cfg["scale"] if cfg["scale"] else cfg["height"] / rgba.shape[0]
        rgba = lift(resize(rgba, s), cfg["gamma"])
        if name in cfg.get("mirror", ()):
            rgba = rgba[:, ::-1].copy()
        path = OUT / cfg["folder"] / f"{name}.png"
        save(path, rgba)
        key = f"{cfg['folder']}/{name}"
        manifest[key] = dict(size=[rgba.shape[1], rgba.shape[0]], anchor=foot_anchor(rgba))


def lift_from_icons(manifest):
    """Loose weapon objects do not exist on any sheet, so take them out of the
    framed level-1 icons: everything clearly brighter than the leather panel."""
    # name: (sheet, centre x, y0, y1 of the panel interior, half width, threshold)
    items = {
        "blood_1": ("weapon-evolution-icons", 1161, 76, 296, 90, 22),
        "scythe_1": ("weapon-evolution-icons", 1766, 74, 298, 108, 24),
        "crossbow_1": ("weapon-evolution-icons-2", 266, 88, 342, 108, 22),
        "holywater_1": ("weapon-evolution-icons-2", 566, 92, 340, 92, 24),
        "spear_1": ("weapon-evolution-icons-2", 866, 84, 348, 112, 22),
        "shield_1": ("weapon-evolution-icons-2", 1462, 92, 336, 112, 16),
        "bell_1": ("weapon-evolution-icons-2", 1758, 92, 344, 88, 20),
    }
    for name, (sheet, cx, y0, y1, half, thr) in items.items():
        im = load(sheet)[y0:y1, cx - half:cx + half]
        lum = im.max(2)
        panel = np.median(lum[lum < np.percentile(lum, 55)])
        core = cv2.GaussianBlur(lum, (0, 0), 1.0) - panel > thr
        core = cv2.morphologyEx(core.astype(np.uint8), cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (9, 9))) > 0
        lab, n = ndi.label(core, np.ones((3, 3)))
        size = np.bincount(lab.ravel(), minlength=n + 1)
        size[0] = 0
        core = np.isin(lab, np.nonzero(size > max(60, (0.6 if name in ("spear_1", "crossbow_1", "bell_1") else 0.04) * size.max()))[0])
        if name != "scythe_1":
            core = ndi.binary_fill_holes(core)
        a = cv2.GaussianBlur(core.astype(np.float32), (0, 0), 0.9)
        rgba, _ = crop(drop_strays(np.dstack([im, np.clip(a * 1.5 - 0.35, 0, 1) * 255])), floor=30)
        rgba = lift(rgba, 0.78)
        save(OUT / "weapons" / f"{name}.png", rgba)
        manifest[f"weapons/{name}"] = dict(size=[rgba.shape[1], rgba.shape[0]], anchor=foot_anchor(rgba))
    # neutral slash that the game tints with the skin's trail colour
    raw = np.fromfile(OUT / "effects" / "slash.png", np.uint8)
    sl = cv2.imdecode(raw, cv2.IMREAD_UNCHANGED).astype(np.float32)
    lum = sl[..., :3].max(2)
    lum = 255 * np.clip(lum / max(np.percentile(lum[sl[..., 3] > 60], 90), 1), 0, 1) ** 0.6
    out = np.dstack([lum, lum, lum, np.clip(sl[..., 3] * 1.25, 0, 255)])
    save(OUT / "effects" / "slash_white.png", out)
    manifest["effects/slash_white"] = dict(size=[out.shape[1], out.shape[0]], anchor=[out.shape[1] // 2, out.shape[0] // 2])


def lift_prints(manifest):
    """One footprint of each lucky monster, turned to point to the right."""
    for who, sheet, (x0, y0, x1, y1), turn in (("toad", "lucky-toad", (1384, 1132, 1446, 1190), -35), ("hyena", "grave-hyena", (1640, 846, 1738, 954), -72), ("weasel", "sly-weasel", (1526, 922, 1618, 1012), -72)):
        im, bg, a = matte_glow(load(sheet + "-effects"), 0.5, 80.0)
        rgba = resolve(im, bg, a)[y0:y1, x0:x1]
        side = int(np.hypot(*rgba.shape[:2])) + 2
        out = np.zeros((side, side, 4), np.float32)
        oy, ox = (side - rgba.shape[0]) // 2, (side - rgba.shape[1]) // 2
        out[oy:oy + rgba.shape[0], ox:ox + rgba.shape[1]] = rgba
        out[..., :3] *= out[..., 3:] / 255
        out = cv2.warpAffine(out, cv2.getRotationMatrix2D((side / 2, side / 2), turn, 1.0), (side, side), flags=cv2.INTER_CUBIC)
        out[..., :3] /= np.maximum(out[..., 3:] / 255, 1e-3)
        out, _ = crop(np.clip(out, 0, 255))
        out = resize(out, 48.0 / max(out.shape[:2]))
        save(OUT / "lucky" / who / "print.png", out)
        manifest[f"lucky/{who}/print"] = dict(size=[out.shape[1], out.shape[0]], anchor=[out.shape[1] // 2, out.shape[0] // 2])


def run_sheet(cfg):
    cv2.setNumThreads(1)
    part = {}
    process(cfg, part)
    return cfg["sheet"], part


def slice_ui(manifest):
    """The HUD sheet has no regular grid: explicit boxes, bars split into an
    empty frame and a fill strip."""
    im = load("ui-sheet")
    _, bg, alpha = matte_solid(im, 0.3)
    outline = fill_inside(alpha)
    parts = {  # name: (x0, y0, x1, y1, scale, [hollow boxes])
        "hp_frame": (50, 0, 1272, 160, 0.75, [(166, 53, 1190, 115)]),
        "xp_frame": (98, 148, 1242, 252, 0.75, [(177, 173, 1163, 226)]),
        "boss_frame": (338, 450, 1580, 626, 0.75, [(452, 511, 885, 589), (1032, 511, 1468, 589)]),
        "badge": (120, 238, 388, 524, 0.6, []),
        "panel": (512, 264, 1206, 464, 0.8, []),
        "pause": (1344, 230, 1584, 470, 0.5, []),
        "card": (1312, 626, 1578, 1040, 1.0, []),
        "slot": (1214, 1044, 1448, 1268, 0.6, []),
    }
    for name, (x0, y0, x1, y1, s, hollow) in parts.items():
        a = outline.copy()
        a[:, :x0] = a[:, x1:] = a[:y0] = a[y1:] = 0
        if name == "boss_frame":  # the card pinnacle below pokes into the box
            a[618:, 930:985] = 0
            a[:469, 1300:] = 0
        if name == "badge":  # and the XP bar's thorns hang into this one
            a[:252, :232] = a[:252, 268:] = 0
        lab, n = ndi.label(a > 0.2, np.ones((3, 3)))
        if n > 1:
            size = np.bincount(lab.ravel())
            size[0] = 0
            a[lab != size.argmax()] = 0
        rgba = np.dstack([im, a * 255])
        if name == "slot":  # blank the whip icon: reuse the timer panel's leather
            rgba[1072:1240, 1246:1416, :3] = cv2.resize(im[310:420, 620:731], (170, 168), interpolation=cv2.INTER_CUBIC)
        for hx0, hy0, hx1, hy1 in hollow:
            m = np.zeros(a.shape, np.float32)
            cv2.rectangle(m, (hx0, hy0), (hx1 - 1, hy1 - 1), 1, -1)
            m = cv2.GaussianBlur(m, (0, 0), 1.2)
            if name == "boss_frame":  # keep the skull medallion whole
                yy, xx = np.mgrid[0:m.shape[0], 0:m.shape[1]]
                m[(xx - 957) ** 2 + (yy - 546) ** 2 < 84 ** 2] = 0
            rgba[..., 3] *= 1 - m
        out = lift(resize(rgba[y0:y1, x0:x1], s), 0.86)
        save(OUT / "ui" / f"{name}.png", out)
        manifest[f"ui/{name}"] = dict(size=[out.shape[1], out.shape[0]], anchor=[out.shape[1] // 2, out.shape[0]])
    for name, (x0, y0, x1, y1) in {"hp_fill": (168, 54, 1188, 114), "xp_fill": (180, 174, 1160, 225), "boss_fill": (650, 513, 780, 587)}.items():
        out = lift(resize(np.dstack([im[y0:y1, x0:x1], np.full((y1 - y0, x1 - x0), 255, np.float32)]), 0.75), 0.8)
        save(OUT / "ui" / f"{name}.png", out)
        manifest[f"ui/{name}"] = dict(size=[out.shape[1], out.shape[0]], anchor=[0, 0])


def main():
    only = sys.argv[sys.argv.index("--only") + 1].split(",") if "--only" in sys.argv else [""]
    mpath = OUT / "manifest.json"
    manifest = json.loads(mpath.read_text()) if mpath.exists() else {}
    todo = [c for c in SHEETS if c["sheet"].startswith(tuple(only))]
    # Sheets are independent. A worker peaks near 700 MB, so stay well below the core count.
    workers = min(len(todo), 10, max(1, (os.cpu_count() or 2) - 2))
    with ProcessPoolExecutor(workers) as pool:
        for sheet, part in pool.map(run_sheet, todo):
            print(sheet, len(part), flush=True)
            manifest.update(part)
    if "ui-sheet".startswith(tuple(only)):
        slice_ui(manifest)
    if "weapon-evolution-icons".startswith(tuple(only)):
        lift_from_icons(manifest)
    if "lucky-toad".startswith(tuple(only)):
        lift_prints(manifest)
    mpath.write_text(json.dumps(dict(sorted(manifest.items())), indent=1))


if __name__ == "__main__":
    main()
