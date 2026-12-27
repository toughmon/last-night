#!/usr/bin/env python3
"""Cut the hero's standing pictures into parts that can be animated.

    python tools/rig_hero.py            (after slice_sheets.py)

The sheets hold hardly any walk frames, so the game walks the knight as a
jointed figure: thigh, shin and foot for each leg, and an upper body with its
legs painted out. All coordinates below are pixels of assets/sprites/hero/*.
"""
import json
import sys
from pathlib import Path

import cv2
import numpy as np

ROOT = Path(__file__).resolve().parent.parent / "assets" / "sprites"
OUT = ROOT / "hero" / "rig"
Z = 4  # polygons are rasterised at this oversampling

# Upper bodies.  erase: leg outlines to remove; floor: everything below this
# line is legs or painted ground shadow; shade: the gap between the legs that
# shows the dark inside of the cloak; hip: where the legs hang from the belt;
# gap: how far each leg stands from the middle.
TORSOS = {
    "default": {
        "side": dict(src="hero/default/side", hip=(180, 184),
                     erase=[[(191, 233), (192, 209), (197, 197), (222, 195), (232, 206), (262, 255), (262, 295), (190, 295), (207, 266), (193, 246)],
                            [(111, 239), (122, 232), (133, 226), (143, 221), (157, 221), (164, 224), (166, 238), (150, 247), (136, 258), (130, 270), (146, 284), (146, 295), (88, 295), (88, 254), (103, 250)]],
                     shade=[(113, 236), (124, 214), (150, 200), (196, 192), (212, 200), (206, 222), (190, 232), (164, 238), (140, 242)]),
        "front": dict(src="hero/default/idle", hip=(121, 184), gap=17,
                      erase=[[(86, 212), (91, 206), (106, 205), (110, 216), (113, 236), (122, 238), (120, 212), (125, 201), (138, 200), (149, 204), (154, 214), (152, 238), (148, 246), (150, 303), (95, 303), (97, 244), (88, 236)]],
                      shade=[(88, 208), (152, 202), (152, 236), (140, 246), (120, 240), (100, 246), (89, 236)]),
        "back": dict(src="hero/default/back", hip=(140, 190), gap=11,
                     erase=[[(118, 246), (124, 238), (136, 236), (146, 228), (150, 214), (160, 212), (171, 214), (173, 226), (164, 248), (164, 304), (110, 304), (112, 250)]],
                     shade=[(114, 236), (130, 220), (170, 214), (172, 226), (160, 244), (136, 250), (118, 248)]),
        "windup": dict(src="hero/default/windup", hip=(140, 176), floor=264,
                       erase=[[(72, 240), (78, 216), (90, 208), (112, 204), (120, 212), (118, 226), (106, 240), (98, 252), (84, 290), (30, 290), (36, 262)],
                              [(168, 226), (166, 210), (172, 200), (188, 194), (200, 198), (208, 210), (210, 232), (210, 258), (228, 272), (228, 290), (150, 290), (150, 268), (178, 266), (176, 240)]],
                       shade=[(90, 214), (118, 200), (182, 196), (194, 208), (184, 228), (150, 232), (106, 232)]),
        "attack": dict(src="hero/default/attack", hip=(150, 186), floor=280,
                       erase=[[(80, 254), (86, 230), (98, 218), (120, 212), (130, 220), (128, 236), (114, 250), (104, 268), (90, 308), (28, 308), (34, 284), (56, 270)],
                              [(182, 236), (182, 218), (190, 210), (204, 208), (218, 212), (226, 226), (224, 262), (246, 286), (246, 308), (184, 308), (184, 280), (196, 274), (190, 252)]],
                       shade=[(98, 226), (126, 208), (196, 206), (208, 220), (198, 240), (160, 244), (116, 244)]),
        "swing": dict(src="hero/default/swing", hip=(146, 178), floor=270,
                      erase=[[(76, 244), (82, 222), (94, 210), (114, 206), (122, 214), (120, 228), (108, 242), (98, 258), (88, 296), (46, 296), (50, 276), (62, 262)],
                             [(190, 236), (188, 212), (196, 204), (212, 204), (226, 214), (226, 246), (224, 264), (242, 282), (242, 296), (130, 296), (130, 274), (196, 270), (194, 250)]],
                      shade=[(94, 218), (120, 202), (198, 200), (208, 214), (198, 232), (150, 236), (110, 236)]),
    },
    "eclipse": {
        "windup": dict(src="hero/eclipse/windup", hip=(158, 172), floor=267,
                       erase=[[(84, 246), (92, 222), (100, 212), (118, 206), (126, 214), (124, 232), (112, 246), (100, 256), (98, 292), (40, 292), (60, 262)],
                              [(190, 228), (190, 210), (200, 204), (214, 204), (226, 214), (229, 236), (232, 252), (256, 270), (262, 292), (200, 292), (218, 262), (204, 244)]],
                       shade=[(102, 216), (126, 202), (202, 204), (212, 216), (202, 236), (160, 242), (116, 240)]),
        "attack": dict(src="hero/eclipse/attack", hip=(178, 196), floor=290,
                       erase=[[(92, 262), (104, 242), (108, 232), (122, 226), (136, 230), (136, 246), (124, 262), (108, 272), (100, 316), (60, 316), (68, 290), (82, 278)],
                              [(210, 250), (210, 232), (218, 220), (236, 216), (246, 226), (246, 248), (242, 270), (264, 300), (264, 316), (205, 316), (218, 285), (214, 266)]],
                       shade=[(116, 238), (136, 220), (218, 216), (230, 230), (218, 250), (170, 258), (126, 256)]),
        "back": dict(src="hero/eclipse/back", hip=(158, 200), gap=11,
                     erase=[[(140, 280), (146, 266), (158, 258), (164, 240), (174, 231), (193, 231), (196, 242), (186, 256), (178, 272), (175, 296), (203, 296), (203, 317), (130, 317)], [(0, 298), (203, 298), (203, 320), (0, 320)]],
                     shade=[(134, 250), (150, 236), (190, 228), (194, 238), (182, 256), (158, 268), (138, 268)]),
    },
    "silver": {
        "attack": dict(src="hero/skins/silver_attack", hip=(172, 246), floor=346,
                       erase=[[(92, 310), (96, 290), (98, 272), (110, 262), (128, 262), (132, 276), (128, 296), (122, 310), (112, 330), (108, 369), (50, 369), (54, 345), (78, 328)],
                              [(212, 296), (212, 276), (224, 266), (244, 268), (256, 280), (258, 300), (262, 274), (276, 296), (300, 346), (300, 369), (235, 369), (250, 345), (238, 325), (224, 312)]],
                       shade=[(118, 276), (136, 260), (214, 264), (224, 276), (212, 288), (180, 294), (134, 290)]),
    },
    "rose": {
        "attack": dict(src="hero/skins/rose_attack", hip=(188, 230), floor=324,
                       erase=[[(96, 300), (106, 284), (108, 270), (122, 260), (138, 266), (138, 284), (128, 298), (112, 306), (100, 318), (94, 350), (40, 350), (58, 328), (78, 308)],
                              [(232, 278), (234, 258), (248, 246), (268, 246), (278, 260), (276, 282), (280, 312), (304, 336), (304, 350), (230, 350), (246, 322), (250, 305), (240, 294)]],
                       shade=[(118, 276), (138, 258), (250, 248), (262, 262), (248, 284), (190, 296), (130, 294)]),
    },
}

# Legs.  Each part: outline and the joint it hangs from.  `tilt` is how far the
# painted foot points up, in radians; flip mirrors parts that point left.
LEGS = {
    "default": {
        "side": dict(src="hero/default/side", flip=False, hip=(192, 178), knee=(209, 219), ankle=(219, 268), sole=290, tilt=0.34,
                     thigh=[(196, 196), (221, 196), (228, 212), (226, 230), (224, 238), (206, 235), (192, 229), (192, 212)],
                     shin=[(192, 230), (206, 231), (225, 236), (227, 252), (234, 260), (227, 271), (216, 276), (209, 273), (208, 264), (195, 247)],
                     foot=[(212, 273), (218, 270), (228, 264), (234, 259), (243, 264), (252, 262), (260, 272), (256, 279), (243, 284), (231, 288), (214, 289)]),
        "front": dict(src="hero/default/idle", flip=False, hip=(136, 178), sole=300,
                      leg=[(124, 206), (137, 202), (149, 206), (152, 216), (150, 232), (148, 243), (142, 256), (141, 270), (144, 282), (145, 296), (138, 300), (124, 300), (115, 296), (116, 284), (119, 270), (120, 246), (121, 230), (121, 214)]),
        "back": dict(src="hero/default/back", flip=False, hip=(150, 190), sole=299,
                     leg=[(152, 218), (166, 218), (170, 228), (160, 246), (153, 258), (153, 276), (152, 292), (146, 299), (133, 299), (125, 288), (124, 272), (128, 260), (134, 248), (142, 234)]),
    },
    "eclipse": {
        "back": dict(src="hero/eclipse/back", flip=False, hip=(168, 200), sole=312,
                     leg=[(168, 240), (182, 234), (192, 238), (186, 252), (176, 268), (173, 285), (172, 300), (166, 312), (150, 312), (143, 303), (143, 290), (146, 274), (152, 262), (160, 250)]),
    },
}

# The six skins (and the legendary) were painted in one composition: a boot in
# profile on the left, one seen from the front on the right.  Outlines are
# given once, for the silver armour, and moved for the others.
STANDING = {
    # skin: (picture, shift of the left leg, shift of the right leg, down)
    "silver": ("hero/skins/silver_idle", 0, 0, 0),
    "ash": ("hero/skins/ash_idle", 8, 8, -1),
    "flooded": ("hero/skins/flooded_idle", 1, 4, 0),
    "rose": ("hero/skins/rose_idle", 19, 27, -1),
    "frost": ("hero/skins/frost_idle", 19, 29, 1),
    "raven": ("hero/skins/raven_idle", 16, 29, 13),
    "eclipse": ("hero/eclipse/idle_crow", 8, 8, 10),
}


# The mace of the six skins, cut at the hand so that it can be raised: outline,
# the hand, and the corner of the patch of ground it leaves (chain and shadow).
_BONE = [(52, 184), (62, 184), (60, 196), (54, 208), (50, 222), (43, 240), (42, 250), (52, 249), (54, 254), (46, 266), (54, 279), (42, 281), (42, 298), (34, 292), (28, 284), (22, 290), (16, 297), (14, 284), (0, 278), (0, 274), (12, 262), (10, 243), (16, 241), (28, 250), (34, 236), (40, 218), (42, 208), (48, 198)]
MACES = {
    "silver": (_BONE, (57, 186), (62, 277)),
    "flooded": (_BONE, (57, 184), (62, 277)),
    "ash": ([(56, 174), (64, 176), (62, 192), (55, 202), (52, 216), (44, 232), (42, 246), (55, 249), (55, 256), (46, 264), (50, 274), (42, 284), (36, 290), (26, 284), (14, 290), (12, 276), (0, 272), (0, 268), (12, 260), (12, 238), (18, 238), (24, 246), (32, 246), (36, 230), (42, 212), (46, 202), (54, 190)], (60, 178), (66, 275)),
    "rose": ([(68, 182), (79, 180), (79, 188), (70, 200), (64, 212), (60, 226), (64, 240), (66, 262), (62, 284), (48, 288), (40, 294), (30, 288), (12, 299), (8, 298), (0, 284), (0, 260), (14, 240), (24, 222), (34, 204), (50, 202), (56, 204), (62, 196)], (75, 182), (68, 270)),
    "frost": ([(66, 182), (77, 180), (77, 190), (68, 202), (62, 216), (56, 230), (50, 244), (62, 250), (62, 256), (50, 264), (66, 279), (52, 282), (46, 292), (36, 288), (24, 290), (16, 300), (10, 292), (14, 280), (4, 276), (10, 268), (0, 266), (0, 263), (14, 258), (10, 238), (18, 236), (28, 244), (36, 236), (42, 224), (50, 212), (54, 200), (62, 194)], (73, 182), (78, 272)),
    "raven": ([(66, 194), (76, 192), (76, 200), (68, 212), (66, 224), (58, 240), (52, 254), (60, 262), (58, 270), (48, 274), (58, 284), (48, 288), (42, 304), (34, 296), (24, 298), (16, 312), (8, 310), (14, 296), (8, 286), (0, 276), (4, 268), (12, 262), (2, 246), (12, 248), (10, 228), (20, 234), (28, 248), (36, 254), (44, 238), (52, 224), (56, 212), (62, 204)], (72, 194), (64, 286)),
}


def shift(points, dx, dy):
    return [(x + dx, y + dy) for x, y in points]


for _skin, (_src, _l, _r, _d) in STANDING.items():
    TORSOS.setdefault(_skin, {})["front"] = dict(
        src=_src, hip=(112 + (_l + _r) // 2, 184 + _d), scrub=268 + _d, gap=27 + (_r - _l) // 2,
        erase=[shift([(68, 214), (76, 204), (86, 204), (91, 212), (93, 230), (97, 250), (104, 262), (107, 303), (52, 303), (54, 286), (62, 278), (76, 268), (78, 256), (71, 240)], _l, _d),
               shift([(125, 222), (128, 208), (140, 203), (154, 206), (161, 214), (163, 228), (158, 246), (160, 262), (166, 280), (170, 308), (132, 308), (137, 280), (141, 262), (137, 250), (128, 238)], _r, _d)],
        shade=[(72 + _l, 208 + _d), (158 + _r, 206 + _d), (158 + _r, 226 + _d), (140 + _r, 236 + _d), (112 + _l, 240 + _d), (86 + _l, 236 + _d), (74 + _l, 226 + _d)])
    LEGS.setdefault(_skin, {})["front"] = dict(
        src=_src, flip=False, hip=(141 + _r, 182 + _d), sole=303 + _d,
        leg=shift([(126, 222), (129, 209), (140, 204), (153, 207), (160, 216), (161, 230), (157, 246), (158, 262), (163, 280), (165, 296), (158, 303), (142, 303), (136, 296), (138, 280), (141, 262), (138, 248), (129, 238)], _r, _d))
    LEGS[_skin]["side"] = dict(
        src=_src, flip=True, hip=(86 + _l, 180 + _d), knee=(83 + _l, 226 + _d), ankle=(91 + _l, 272 + _d), sole=297 + _d, tilt=0.0,
        thigh=shift([(70, 212), (78, 205), (88, 206), (92, 222), (94, 240), (88, 245), (76, 243), (70, 232)], _l, _d),
        shin=shift([(78, 240), (92, 238), (97, 250), (101, 262), (99, 274), (90, 276), (80, 270), (79, 255)], _l, _d),
        foot=shift([(56, 290), (59, 283), (74, 275), (81, 268), (92, 272), (101, 274), (103, 292), (100, 297), (60, 298)], _l, _d))

# puddle and feathers painted on the floor under two of the cloaks
TORSOS["flooded"]["front"]["erase"].append([(164, 284), (250, 284), (250, 312), (164, 312)])
TORSOS["eclipse"]["front"]["erase"].append([(186, 288), (270, 288), (270, 320), (186, 320)])

# The legendary also has its own profile, drawn like the default one.
TORSOS["eclipse"]["side"] = dict(src="hero/eclipse/side", hip=(214, 197), scrub=284, **{
    k: [shift(p, 34, 13) for p in v] if k == "erase" else shift(v, 34, 13)
    for k, v in TORSOS["default"]["side"].items() if k in ("erase", "shade")})
LEGS["eclipse"]["side"] = {
    k: shift(v, 34, 13) if isinstance(v, list) else (shift([v], 34, 13)[0] if isinstance(v, tuple) else v)
    for k, v in LEGS["default"]["side"].items()} | dict(src="hero/eclipse/side", sole=303)

# Pictures used whole (the painted slash runs across the legs, or the hero is
# down): only the painted ground shadow is taken off.  value: first row to scrub
# The game wants everything to look right. Turned round are the standing pictures
# of the six skins, whose bodies point left, and these painted strikes:
STRIKES_LEFT = {"hero/skins/flooded_attack", "hero/skins/frost_attack", "hero/skins/raven_attack"}
WHOLE = {
    "hero/default/hit": 262, "hero/eclipse/hit": 256, "hero/eclipse/swing": 278, "hero/eclipse/ultimate": 312,
    "hero/skins/ash_attack": 270, "hero/skins/flooded_attack": 322, "hero/skins/frost_attack": 262, "hero/skins/raven_attack": 312,
}


def read(key):
    im = cv2.imdecode(np.fromfile(ROOT / f"{key}.png", np.uint8), cv2.IMREAD_UNCHANGED)
    return im.astype(np.float32)


def write(key, im, anchor, manifest, pad=0, turned=False, **extra):
    if pad:
        im = cv2.copyMakeBorder(im, 0, 0, pad, pad, cv2.BORDER_CONSTANT, value=(0, 0, 0, 0))
        anchor = (anchor[0] + pad, anchor[1])
    a = im[..., 3] > 6
    ys, xs = np.nonzero(a)
    x0, x1, y0, y1 = max(0, int(xs.min()) - 2), int(xs.max()) + 3, max(0, int(ys.min()) - 2), int(ys.max()) + 3
    if pad:
        x0, x1 = max(0, x0 - pad), min(im.shape[1], x1 + pad)
    im = im[y0:y1, x0:x1]
    if turned:
        im = im[:, ::-1].copy()
        anchor = (x0 + x1 - 1 - anchor[0], anchor[1])
    # carry colour into the clear pixels so scaling does not draw dark seams
    m = (im[..., 3] > 6).astype(np.uint8)
    solid = im[..., :3].clip(0, 255).astype(np.uint8)
    im[..., :3] = np.where(m[..., None] > 0, im[..., :3], cv2.inpaint(solid, 1 - m, 3, cv2.INPAINT_TELEA) if m.size < 90000 and m.min() == 0 else im[..., :3])
    path = OUT / f"{key}.png"
    path.parent.mkdir(parents=True, exist_ok=True)
    cv2.imencode(".png", im.clip(0, 255).astype(np.uint8), [cv2.IMWRITE_PNG_COMPRESSION, 9])[1].tofile(path)
    manifest[f"hero/rig/{key}"] = dict(size=[im.shape[1], im.shape[0]], anchor=[round(float(anchor[0] - x0), 1), round(float(anchor[1] - y0), 1)], **extra)


def fill(shape, polys, soft=0.8):
    h, w = shape[:2]
    big = np.zeros((h * Z, w * Z), np.uint8)
    for p in polys:
        cv2.fillPoly(big, [(np.array(p, float) * Z).astype(np.int32)], 255)
    m = cv2.resize(big, (w, h), interpolation=cv2.INTER_AREA).astype(np.float32) / 255
    return cv2.GaussianBlur(m, (0, 0), soft)


def scrub(im, top):
    """Take off flat dark patches near the ground: shadow the matting kept."""
    grey = im[..., :3].mean(2)
    mean = cv2.blur(grey, (5, 5))
    rough = np.sqrt(np.maximum(cv2.blur(grey * grey, (5, 5)) - mean * mean, 0))
    flat = ((im[..., :3].max(2) < 58) & (rough < 7) & (im[..., 3] > 0)).astype(np.uint8)
    flat[:top] = 0
    flat = cv2.morphologyEx(flat, cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))
    n, lab, stats, _ = cv2.connectedComponentsWithStats(flat, connectivity=4)
    big = np.isin(lab, [i for i in range(1, n) if stats[i][4] >= 30]).astype(np.uint8)
    big = cv2.dilate(big, np.ones((5, 5), np.uint8)) * (im[..., :3].max(2) < 70)
    big[:top] = 0
    out = im.copy()
    out[..., 3] *= 1 - cv2.GaussianBlur(big.astype(np.float32), (0, 0), 0.7)
    n, lab, stats, _ = cv2.connectedComponentsWithStats((out[..., 3] > 40).astype(np.uint8), connectivity=8)
    for i in range(1, n):
        if stats[i][4] < 60 and stats[i][1] >= top - 4:
            out[..., 3][lab == i] = 0
    return out


def torso(skin, view, cfg, manifest):
    im = read(cfg["src"])
    h, w = im.shape[:2]
    polys = list(cfg["erase"])
    if "floor" in cfg:
        polys.append([(-5, cfg["floor"]), (w + 5, cfg["floor"]), (w + 5, h + 5), (-5, h + 5)])
    gone = fill(im.shape, polys)
    body = im.copy()
    turned = view == "front" and skin in MACES
    if turned:
        outline, hand, (cx, cy) = MACES[skin]
        write(f"{skin}/mace", part(im, outline), hand, manifest, turned=True, at=[cfg["hip"][0] - hand[0], hand[1] - cfg["hip"][1]])
        hole = cv2.dilate(fill(im.shape, [outline]), np.ones((5, 5), np.uint8))
        hole[:hand[1] + 6] = 0      # the fist stays closed around the grip
        gone = np.maximum(gone, np.maximum(hole, fill(im.shape, [[(-5, cy), (cx, cy), (cx, h + 5), (-5, h + 5)]])))
    body[..., 3] *= 1 - gone
    if "scrub" in cfg:
        body = scrub(body, cfg["scrub"])
    # loose crumbs left around the cut
    near = cv2.dilate((gone > 0.05).astype(np.uint8), np.ones((9, 9), np.uint8)) > 0
    n, lab, stats, _ = cv2.connectedComponentsWithStats((body[..., 3] > 4).astype(np.uint8), connectivity=8)
    for i in range(1, n):
        if stats[i][4] < 260 and near[lab == i].any():
            body[..., 3][lab == i] = 0
    write(f"{skin}/torso_{view}", body, cfg["hip"], manifest, pad=8, turned=turned, **({"gap": cfg["gap"]} if "gap" in cfg else {}))
    shade = np.zeros_like(im)
    dark = np.percentile(im[im[..., 3] > 200][:, :3], 24, axis=0) * 0.62
    rng = np.random.default_rng(5)
    streak = cv2.GaussianBlur(rng.normal(0, 1, (h, w)).astype(np.float32), (0, 0), sigmaX=1.6, sigmaY=14)
    shade[..., :3] = (dark * 0.9 + 6)[None, None] * (1 + 1.6 * streak[..., None]).clip(0.6, 1.7)
    shade[..., 3] = fill(im.shape, [cfg["shade"]], 2.2) * 255
    write(f"{skin}/shade_{view}", shade, cfg["hip"], manifest, turned=turned)


def whole(key, top, manifest):
    a = manifest[key]["anchor"]
    parts = key.split("/")
    name = "/".join(parts[1:]) if parts[1] != "skins" else parts[2].replace("_", "/")
    skin, pose = name.split("/")
    write(f"{skin}/whole_{pose}", scrub(read(key), top), a, manifest, turned=key in STRIKES_LEFT)


def limb(im, start, end, r0, r1, tone):
    """A plain armoured limb under the painted part, for the stretch the skirt hides."""
    h, w = im.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    a, b = np.array(start, float), np.array(end, float)
    d = b - a
    t = (((xx - a[0]) * d[0] + (yy - a[1]) * d[1]) / (d @ d)).clip(0, 1)
    dist = np.hypot(xx - a[0] - d[0] * t, yy - a[1] - d[1] * t)
    r = r0 + (r1 - r0) * t
    out = np.zeros_like(im)
    side = (dist / r).clip(0, 1)
    out[..., :3] = tone * (1.05 - 0.75 * side ** 2)[..., None]
    out[..., 3] = ((r - dist + 0.5).clip(0, 1)) * 255
    return out


def over(top, bottom):
    a = top[..., 3:] / 255
    b = bottom[..., 3:] / 255
    alpha = a + b * (1 - a)
    rgb = (top[..., :3] * a + bottom[..., :3] * b * (1 - a)) / np.maximum(alpha, 1e-4)
    return np.dstack([rgb, alpha * 255])


def part(im, poly):
    out = im.copy()
    out[..., 3] *= fill(im.shape, [poly], 0.7)
    return out


def mirror(im, points):
    w = im.shape[1]
    return im[:, ::-1].copy(), [(w - 1 - x, y) for x, y in points]


def legs(skin, view, cfg, manifest):
    im = read(cfg["src"])
    pad = 40
    im = cv2.copyMakeBorder(im, 0, 0, pad, pad, cv2.BORDER_CONSTANT, value=(0, 0, 0, 0))
    move = lambda pts: [(x + pad, y) for x, y in pts]
    seen = im[(im[..., 3] > 200) & (fill(im.shape, [move(cfg.get("thigh", cfg.get("leg")))]) > 0.9)][:, :3]
    tone = np.percentile(seen, 42, axis=0).astype(np.float32)
    if "leg" in cfg:
        hip = move([cfg["hip"]])[0]
        poly = move(cfg["leg"])
        top = min(y for _, y in poly)
        mid = np.mean([x for x, y in poly if y < top + 14])
        img = over(part(im, poly), limb(im, hip, (mid, top + 12), 13, 14, tone))
        (img, (hip,)) = mirror(img, [hip]) if cfg["flip"] else (img, (hip,))
        write(f"{skin}/{view}_leg", img, hip, manifest, len=cfg["sole"] - cfg["hip"][1])
        return
    hip, knee, ankle = move([cfg["hip"], cfg["knee"], cfg["ankle"]])
    thigh = over(part(im, move(cfg["thigh"])), limb(im, hip, knee, 14, 13, tone))
    shin = over(part(im, move(cfg["shin"])), limb(im, knee, ankle, 11, 8, tone * 0.8))
    foot = over(part(im, move(cfg["foot"])), limb(im, ankle, (ankle[0], ankle[1] + 6), 9, 9, tone * 0.8))
    if cfg["flip"]:
        pts = [hip, knee, ankle]
        thigh, (hip, knee, ankle) = mirror(thigh, pts)
        shin, foot = shin[:, ::-1].copy(), foot[:, ::-1].copy()
    bone = lambda a, b: dict(rest=round(float(np.arctan2(b[1] - a[1], b[0] - a[0])), 4), len=round(float(np.hypot(b[0] - a[0], b[1] - a[1])), 2))
    write(f"{skin}/thigh", thigh, hip, manifest, **bone(hip, knee))
    write(f"{skin}/shin", shin, knee, manifest, **bone(knee, ankle))
    write(f"{skin}/foot", foot, ankle, manifest, rest=-cfg["tilt"], len=cfg["sole"] - cfg["ankle"][1])


def main():
    path = ROOT / "manifest.json"
    manifest = json.loads(path.read_text())
    for k in [k for k in manifest if k.startswith("hero/rig/")]:
        del manifest[k]
    for skin, views in TORSOS.items():
        for view, cfg in views.items():
            torso(skin, view, cfg, manifest)
    for skin, views in LEGS.items():
        for view, cfg in views.items():
            legs(skin, view, cfg, manifest)
    for key, top in WHOLE.items():
        whole(key, top, manifest)
    path.write_text(json.dumps(dict(sorted(manifest.items())), indent=1))
    print(sum(k.startswith("hero/rig/") for k in manifest), "rig parts")


if __name__ == "__main__":
    main()
