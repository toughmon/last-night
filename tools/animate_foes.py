"""Gives every creature a walk, an attack and a collapse.

Reads the single pictures cut by slice_sheets.py and writes one strip of frames
per creature to assets/sprites/foes. Joints below are pixels of those pictures.

    python tools/animate_foes.py [--only ch2] [--workers 4]
"""
import json
import sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from giants import GIANTS
from foe_motion import FALL_FRAMES, HIT_FRAMES, WALK_FRAMES, arm, film, hang, leg, neck, tail, wing

ROOT = Path(__file__).resolve().parent.parent / "assets" / "sprites"
COLS = 5
GAP = 4          # keeps mipmaps of neighbouring frames apart
SCALE = 0.66     # frames are drawn this much smaller than the source pictures
ELITE_SCALE = 0.62
GIANT_SCALE = 0.78
# cycles per second that go on even when the creature stands still
BEAT = dict(fly=1.7, glide=0.8, slither=1.1, ooze=0.9)

FOES = {
    # ------------------------------------------------------------- chapter 1
    "ch1/shadow_imp": dict(src="enemies/ch1/shadow_imp_move", gait="fly", stride=0.62, spine=[(122, 155), (132, 95)], lunge=0.20, lean=13, drop=0.55, topple=38,
        body=[(128, 88, 125, 150, 30)], limbs=[
            wing("wl", -3, [(122, 82), (72, 62), (18, 118)], [52, 50], up=16, down=-24, squeeze=0.16),
            wing("wr", -3, [(182, 84), (222, 66), (256, 128)], [44, 44], up=-14, down=22, squeeze=0.22),
            tail("tail", -2, [(92, 178), (54, 166), (58, 134), (44, 116)], 10, amp=10),
            leg("ll", -1, 0.0, [(112, 162), (86, 184), (72, 200), (80, 218)], [18, 17, 16]),
            leg("lr", -1, 0.5, [(142, 160), (172, 172), (156, 196), (188, 208)], [17, 14, 13]),
            arm("af", -1, 0.5, [(172, 126), (204, 148), (224, 170), (230, 198)], [13, 13, 16], amp=8, up=(-30, -25), hit=(16, 20), push=(12, 0)),
            neck("head", 1, [(146, 92), (180, 112)], [34], amp=3, up=(-10,), hit=(10,)),
            arm("an", 2, 0.0, [(112, 96), (90, 134), (104, 166), (102, 204)], [17, 15, 17], amp=8, up=(38, 24), hit=(-62, -26)),
        ]),
    "ch1/grave_serpent": dict(src="enemies/ch1/grave_serpent_move", gait="slither", stride=0.50, spine=[(110, 236), (110, 180)], lunge=0.06, lean=3, topple=0, drop=0.0,
        body=[(40, 196, 100, 214, 32), (100, 214, 186, 218, 26), (132, 176, 146, 214, 24), (44, 170, 90, 176, 16)], limbs=[
            tail("tip", -1, [(168, 192), (190, 172), (180, 142), (163, 124)], 14, amp=9),
            neck("neck", 1, [(136, 184), (106, 146), (68, 112), (70, 74), (104, 64), (156, 92)], [26, 24, 26, 26, 34], amp=4.5, extra=[(4, 118, 12, 118, 52, 32)],
                 up=(-5, -10, -14, -4, 12), hit=(10, 16, 20, 10, -22), limp=(16, 22, 24, 14, 10), stiff=4.0),
        ]),
    "ch1/spear_wraith": dict(src="enemies/ch1/spear_wraith_move", gait="glide", stride=0.75, fades=True, spine=[(110, 170), (120, 70)], lunge=0.20, lean=9,
        cloth=dict([("from", (128, 70)), ("to", (46, 190)), ("amp", 11)]),
        body=[(118, 60, 80, 170, 46), (140, 80, 146, 150, 20)], limbs=[
            arm("spear", 2, 0.25, [(106, 130), (246, 4)], [7], amp=3, extra=[(0, 6, 220, 106, 130, 5), (0, 208, 38, 238, 10, 12), (0, 156, 84, 162, 88, 11), (0, 182, 44, 208, 64, 9)],
                pull=(-22, 14), push=(38, -4), up=(-4,), hit=(24,)),
            tail("ribbon", 1, [(189, 62), (194, 92), (206, 124)], [9, 13], amp=11, on="spear"),
            neck("head", 1, [(126, 84), (126, 34)], [27], amp=4, up=(-8,), hit=(10,)),
        ]),
    "ch1/skeleton_knight": dict(src="enemies/ch1/skeleton_knight_move", gait="walk", spine=[(122, 122), (128, 62)], lunge=0.13,
        body=[(132, 62, 126, 116, 32)], limbs=[
            tail("cape", -3, [(98, 58), (62, 112), (26, 162)], [38, 40], amp=5, extra=[(1, 110, 130, 110, 170, 22)], shy=0.6, behind=160),
            leg("lf", -1, 0.5, [(146, 118), (164, 148), (168, 186), (184, 204)], [15, 13, 12]),
            leg("ln", 1, 0.0, [(102, 118), (92, 150), (78, 188), (70, 206)], [16, 14, 13]),
            neck("head", 2, [(136, 50), (138, 18)], [25], amp=2.5, hit=(8,), up=(-6,)),
            arm("shield", 4, 0.5, [(166, 72), (194, 108)], [26], amp=5, extra=[(0, 176, 72, 190, 150, 24)], up=(-8,), hit=(14,), pull=(4, 0), push=(-10, 0), grip=(-1.2, -0.4)),
            arm("sword", 5, 0.0, [(98, 56), (76, 90), (64, 130), (158, 204)], [20, 13, 9], amp=9, extra=[(2, 44, 112, 82, 146, 8)], up=(34, 26, 10), hit=(-58, -42, -14), limp=(-14, 0, 0), shy=-0.35),
        ]),
    "ch1/plague_cultist": dict(src="enemies/ch1/plague_cultist_move", gait="walk", tune=dict(sweep=0.30, lift=0.07, rock=3.0), spine=[(100, 160), (100, 70)], lunge=0.06,
        body=[(98, 70, 96, 196, 40), (60, 180, 140, 190, 24)], limbs=[
            leg("lf", -1, 0.5, [(116, 140), (124, 175), (126, 202), (138, 214)], [26, 28, 20], shy=0.12),
            leg("ln", 1, 0.0, [(84, 140), (68, 176), (52, 202), (60, 216)], [28, 30, 24], shy=0.12),
            arm("al", 2, 0.5, [(132, 74), (174, 82)], [16], amp=5, extra=[(0, 146, 90, 150, 134, 12)], up=(-34,), hit=(12,), grip=(-1.0, 0.4)),
            hang("lamp", 3, [(172, 90), (171, 172)], [23], amp=10, on="al", extra=[(0, 202, 56, 200, 140, 14)]),
            neck("head", 3, [(100, 62), (134, 52)], [34], amp=3, up=(-10,), hit=(10,)),
            arm("an", 4, 0.0, [(66, 70), (60, 100), (90, 128), (92, 178)], [18, 16, 12], amp=6, up=(8, -20), hit=(-14, -20)),
        ]),
    "ch1/stone_gargoyle": dict(src="enemies/ch1/stone_gargoyle_move", gait="prowl", spine=[(80, 135), (125, 85)], lunge=0.17, spring=0.8, crouch=0.2,
        body=[(108, 84, 104, 132, 38), (60, 130, 130, 140, 24)], limbs=[
            wing("wr", -4, [(134, 52), (150, 18), (176, 10)], [15, 14], up=-10, down=14),
            wing("wl", -3, [(102, 58), (62, 44), (14, 96)], [36, 34], up=12, down=-14, squeeze=0.1),
            leg("hf", -2, 0.0, [(128, 140), (160, 160), (142, 188), (170, 198)], [20, 20, 14]),
            leg("ff", -1, 0.5, [(180, 104), (204, 146), (222, 184), (240, 202)], [20, 17, 16]),
            leg("hn", 1, 0.5, [(62, 140), (34, 162), (28, 192), (32, 210)], [20, 17, 17]),
            neck("head", 2, [(136, 76), (172, 94)], [40], amp=3, extra=[(0, 118, 30, 158, 70, 14), (0, 176, 30, 188, 70, 12)], up=(-12,), hit=(14,)),
            leg("fn", 3, 0.0, [(92, 80), (82, 132), (108, 188), (120, 216)], [28, 23, 24]),
        ]),
    # ------------------------------------------------------------- chapter 2
    "ch2/ash_wolf": dict(gait="gallop", spine=[(70, 75), (150, 82)], lunge=0.16, spring=1.0, crouch=0.24,
        body=[(74, 72, 160, 72, 36), (130, 40, 190, 50, 24)], limbs=[
            tail("tail", -3, [(56, 66), (26, 98), (12, 150)], [18, 17], amp=8),
            leg("hf", -2, 0.12, [(96, 98), (90, 130), (96, 156), (114, 170)], [15, 11, 10]),
            leg("ff", -1, 0.58, [(178, 112), (190, 140), (206, 172), (228, 184)], [18, 12, 11]),
            leg("hn", 1, 0.0, [(58, 84), (48, 120), (32, 150), (36, 180)], [22, 13, 14]),
            neck("head", 2, [(164, 72), (204, 92), (236, 118)], [36, 26], amp=4, up=(-14, -6), hit=(8, 14)),
            leg("fn", 3, 0.46, [(126, 92), (120, 124), (134, 164), (148, 192)], [20, 13, 14]),
        ]),
    "ch2/ash_wraith": dict(gait="glide", stride=0.75, fades=True, spine=[(130, 180), (165, 80)], lunge=0.14, lean=9,
        cloth=dict([("from", (156, 84)), ("to", (66, 240)), ("amp", 13)]),
        body=[(165, 60, 120, 200, 50), (190, 80, 190, 190, 22)], limbs=[
            arm("af", 1, 0.5, [(196, 82), (212, 112), (236, 150)], [15, 15], amp=7, up=(-46, -20), hit=(-4, 16), cloth=False),
            neck("head", 2, [(172, 74), (176, 24)], [28], amp=4, up=(-8,), hit=(10,)),
            arm("an", 3, 0.0, [(126, 66), (108, 102), (136, 124), (154, 160)], [17, 16, 19], amp=8, up=(-62, -20), hit=(-14, 10)),
        ]),
    "ch2/scorched_crow": dict(gait="fly", stride=1.0, spine=[(130, 110), (170, 80)], lunge=0.12, lean=10, tune=dict(bob=0.22), drop=0.5, topple=50,
        erase=[[(20, 164), (90, 162), (90, 194), (20, 194)]], fill=1.05,
        body=[(124, 96, 178, 82, 30), (160, 60, 186, 62, 18)], limbs=[
            wing("wf", -2, [(168, 46), (150, 4)], [13], up=8, down=-64),
            tail("tail", -1, [(96, 118), (54, 138), (14, 156)], [18, 16], amp=5),
            leg("lf", -1, 0.5, [(134, 132), (148, 154), (166, 162), (186, 166)], [9, 7, 8]),
            leg("ln", 1, 0.0, [(100, 130), (108, 150), (112, 168), (138, 176)], [9, 8, 9]),
            neck("head", 1, [(170, 60), (200, 56), (238, 66)], [22, 17], amp=3, up=(-8,), hit=(12,)),
            wing("wn", 3, [(134, 50), (84, 40), (12, 66)], [36, 40], up=14, down=-72, extra=[(0, 110, 90, 60, 84, 22)], grip=(-0.7, 0.3)),
        ]),
    "ch2/ember_imp": dict(gait="prowl", spine=[(72, 105), (100, 60)], lunge=0.17, spring=0.5,
        body=[(88, 58, 78, 104, 27)], limbs=[
            tail("tail", -3, [(40, 104), (12, 112), (14, 138), (48, 150)], 8, amp=9),
            leg("hn", -2, 0.5, [(54, 118), (36, 144), (22, 158), (14, 172)], [15, 12, 13]),
            leg("hf", -1, 0.0, [(98, 112), (126, 130), (106, 148), (132, 168)], [16, 14, 12]),
            leg("ff", -1, 0.5, [(134, 78), (158, 114), (172, 138), (186, 162)], [13, 12, 16]),
            neck("head", 2, [(106, 50), (142, 58)], [29], amp=4, extra=[(0, 70, 6, 116, 26, 9), (0, 126, 4, 148, 34, 10)], up=(-14,), hit=(16,)),
            leg("fn", 3, 0.0, [(46, 84), (58, 122), (64, 152), (74, 182)], [17, 14, 17]),
        ]),
    "ch2/burnt_treant": dict(gait="stomp", spine=[(140, 185), (150, 80)], lunge=0.09,
        body=[(140, 74, 140, 172, 44), (170, 40, 176, 96, 34), (90, 40, 112, 66, 26)], limbs=[
            leg("lf", -1, 0.5, [(172, 176), (196, 212), (190, 246), (214, 266)], [26, 24, 20]),
            leg("ln", 1, 0.0, [(112, 178), (98, 214), (90, 248), (78, 270)], [26, 24, 24]),
            arm("af", 2, 0.0, [(204, 104), (228, 166), (268, 212), (300, 248)], [19, 15, 26], amp=9, up=(-104, -20), hit=(-14, 14), limp=(14,)),
            arm("an", 3, 0.5, [(92, 90), (46, 122), (36, 180), (30, 236)], [22, 19, 30], amp=9, up=(96, 34), hit=(-30, -18), limp=(-10,)),
        ]),
    "ch2/charcoal_golem": dict(gait="stomp", tune=dict(sweep=0.42), spine=[(115, 140), (130, 70)], lunge=0.12, spring=0.4, crouch=0.2,
        body=[(100, 62, 150, 84, 44), (114, 120, 120, 134, 28)], limbs=[
            leg("hn", -1, 0.5, [(96, 134), (80, 164), (76, 194), (82, 214)], [22, 21, 18]),
            leg("hf", -1, 0.0, [(130, 136), (160, 164), (150, 188), (166, 206)], [24, 24, 20]),
            leg("ff", 1, 0.5, [(188, 84), (206, 128), (224, 172), (232, 210)], [22, 21, 22]),
            neck("head", 2, [(152, 52), (170, 72)], [27], amp=2.5, extra=[(0, 166, 16, 176, 60, 16)], up=(-6,), hit=(10,)),
            leg("fn", 3, 0.0, [(64, 66), (38, 118), (36, 170), (44, 214)], [28, 27, 30]),
        ]),
    # ------------------------------------------------------------- chapter 3
    "ch3/drowned_sailor": dict(gait="walk", spine=[(168, 160), (178, 70)], lunge=0.12,
        cloth=dict([("from", (170, 130)), ("to", (150, 230)), ("amp", 4)]),
        body=[(180, 66, 168, 150, 32), (150, 168, 190, 172, 32)], limbs=[
            leg("ln", -2, 0.5, [(150, 172), (124, 208), (104, 234), (112, 250)], [17, 13, 10]),
            leg("lf", -1, 0.0, [(188, 160), (212, 192), (200, 226), (222, 246)], [20, 14, 11]),
            neck("head", 2, [(196, 62), (212, 34)], [33], amp=4, up=(-10,), hit=(12,)),
            arm("anchor", 3, 0.0, [(152, 62), (116, 100), (96, 144), (40, 226)], [18, 13, 17], amp=5,
                extra=[(2, 34, 156, 26, 226, 24), (2, 20, 238, 88, 238, 12), (2, 104, 130, 106, 214, 7)], up=(84, 22, 12), hit=(-72, -36, -26), limp=(-22,)),
        ]),
    "ch3/water_slime": dict(gait="ooze", stride=0.55, spine=[(176, 214), (176, 100)], lunge=0.08, topple=0, drop=0, lean=0, ground=214,
        body=[(176, 100, 176, 160, 90)], limbs=[]),
    "ch3/candle_ghost": dict(gait="glide", stride=0.75, fades=True, spine=[(120, 170), (150, 70)], lunge=0.09, lean=7,
        cloth=dict([("from", (146, 84)), ("to", (46, 226)), ("amp", 13)]),
        body=[(145, 60, 110, 180, 50), (170, 120, 176, 190, 20)], limbs=[
            neck("head", 1, [(152, 72), (160, 26)], [29], amp=4, up=(-8,), hit=(10,)),
            arm("candle", 2, 0.25, [(112, 96), (152, 108), (194, 96)], [15, 15], amp=4, extra=[(1, 192, 66, 194, 112, 16)], up=(-14, -8), hit=(6, 6), push=(14, 0), pull=(-8, 0)),
        ]),
    "ch3/blue_eel": dict(gait="slither", stride=0.75, spine=[(130, 236), (130, 180)], lunge=0.10, lean=4, topple=0, drop=0.0, crawl=4.5,
        body=[(60, 186, 170, 212, 26), (28, 170, 64, 140, 20), (66, 138, 116, 176, 20), (40, 224, 150, 226, 14)], limbs=[
            tail("tip", -1, [(196, 204), (228, 184), (228, 156), (204, 130)], [15, 15, 14], amp=10),
            neck("neck", 1, [(186, 194), (178, 152), (124, 116), (92, 84), (116, 46), (172, 44), (226, 84)], [24, 24, 26, 32, 38, 34], amp=4.5,
                 up=(-4, -8, -12, -8, 2, 10), hit=(8, 14, 18, 8, -8, -16), limp=(14, 18, 20, 14, 8, 6), stiff=4.0),
        ]),
    "ch3/tomb_crab": dict(gait="scuttle", spine=[(135, 160), (138, 60)], lunge=0.10, lean=4, topple=9, drop=0.5,
        erase=[[(4, 208), (24, 208), (24, 220), (4, 220)], [(40, 206), (96, 204), (112, 234), (40, 234)]],
        body=[(60, 126, 214, 126, 20), (138, 30, 140, 104, 46), (110, 150, 200, 160, 26)], limbs=[
            leg("l1", -2, 0.0, [(56, 138), (24, 148), (10, 184), (6, 208)], [13, 11, 9]),
            leg("r2", -2, 0.5, [(226, 142), (250, 150), (264, 176), (266, 194)], [11, 9, 8]),
            leg("l2", -1, 0.5, [(76, 146), (56, 156), (34, 192), (36, 220)], [13, 12, 10]),
            arm("cr", 1, 0.5, [(206, 138), (238, 152), (226, 206)], [18, 27], amp=6, up=(-30, -12), hit=(16, 14), limp=(8,)),
            arm("cn", 2, 0.0, [(92, 146), (100, 176), (166, 214)], [20, 25], amp=6, extra=[(1, 128, 220, 168, 230, 12), (1, 140, 186, 178, 216, 12)], up=(-38, -14), hit=(8, 10), limp=(2,), shy=-0.1),
        ]),
    "ch3/violet_angler": dict(gait="prowl", spine=[(90, 120), (150, 95)], lunge=0.17, spring=0.8, crouch=0.2,
        body=[(100, 84, 160, 92, 40), (120, 130, 180, 156, 24)], limbs=[
            tail("tail", -3, [(84, 92), (42, 82), (24, 116), (44, 140)], [16, 18, 16], amp=8, extra=[(1, 40, 50, 84, 74, 18)]),
            leg("hf", -2, 0.0, [(150, 150), (168, 172), (160, 182), (170, 186)], [14, 10, 8]),
            leg("ff", -1, 0.5, [(202, 146), (216, 174), (240, 192), (270, 202)], [16, 13, 12]),
            leg("hn", 1, 0.5, [(76, 128), (48, 160), (38, 186), (46, 208)], [22, 15, 16]),
            neck("head", 2, [(166, 88), (222, 112)], [44], amp=3.5, up=(-14,), hit=(14,)),
            tail("lure", 3, [(214, 76), (236, 54), (262, 64), (264, 104)], [6, 7, 22], amp=6, on="head", hit=(10, 10, 20)),
            leg("fn", 4, 0.0, [(126, 108), (112, 152), (140, 184), (156, 220)], [20, 16, 19]),
        ]),
    # ------------------------------------------------------------- chapter 4
    "ch4/rose_knight": dict(gait="walk", spine=[(150, 180), (155, 85)], lunge=0.12, erase=[[(50, 243), (78, 243), (78, 254), (50, 254)], [(104, 243), (140, 243), (140, 250), (104, 250)], [(142, 252), (158, 252), (158, 276), (142, 276)], [(160, 262), (176, 262), (176, 278), (164, 278)]],
        body=[(150, 84, 150, 172, 42), (110, 70, 120, 90, 28)], limbs=[
            tail("cape", -3, [(92, 104), (56, 168), (30, 222)], [36, 36], amp=6, shy=0.3, behind=215),
            leg("lf", -1, 0.5, [(180, 176), (196, 212), (194, 240), (212, 258)], [20, 17, 15]),
            leg("ln", 1, 0.0, [(114, 180), (102, 214), (96, 242), (90, 260)], [20, 17, 15]),
            arm("af", 1, 0.0, [(206, 88), (222, 130), (218, 186)], [16, 20], amp=8, up=(-16,), hit=(10,)),
            neck("head", 2, [(172, 76), (166, 26)], [32], amp=2.5, up=(-6,), hit=(8,)),
            arm("spear", 4, 0.5, [(94, 148), (200, 290)], [8], amp=4, extra=[(0, 2, 62, 94, 148, 9), (0, 26, 76, 50, 104, 13)], up=(10,), hit=(-46,), pull=(-14, -6), push=(26, 4), limp=(6,)),
        ]),
    "ch4/thorn_wolf": dict(gait="gallop", spine=[(75, 95), (170, 95)], lunge=0.16, spring=1.0, crouch=0.24, erase=[[(56, 183), (92, 183), (92, 191), (56, 191)]],
        body=[(80, 90, 170, 86, 38), (150, 40, 190, 60, 26), (60, 50, 110, 60, 22)], limbs=[
            tail("tail", -3, [(48, 90), (16, 112), (14, 150)], [18, 17], amp=8),
            leg("hf", -2, 0.12, [(102, 122), (100, 154), (112, 174), (132, 186)], [16, 11, 9]),
            leg("ff", -1, 0.58, [(212, 136), (226, 164), (246, 184), (264, 198)], [18, 12, 11]),
            leg("hn", 1, 0.0, [(70, 108), (60, 142), (32, 172), (42, 196)], [24, 15, 15]),
            neck("head", 2, [(184, 88), (222, 108), (262, 140)], [40, 24], amp=4, up=(-14, -6), hit=(8, 14)),
            leg("fn", 3, 0.46, [(128, 122), (138, 156), (162, 186), (182, 206)], [22, 14, 15]),
        ]),
    "ch4/golden_moth": dict(gait="fly", stride=0.55, spine=[(160, 170), (178, 120)], lunge=0.08, lean=8, drop=0.7, topple=30, tune=dict(bob=0.16),
        body=[(178, 116, 146, 186, 24), (180, 160, 200, 200, 26)], limbs=[
            wing("ul", -2, [(152, 124), (92, 72), (14, 14)], [40, 44], up=8, down=-40, squeeze=0.58, axis=(1, 0.15)),
            wing("ur", -2, [(202, 118), (238, 72), (290, 14)], [30, 34], up=-8, down=40, squeeze=0.58, axis=(1, -0.15)),
            wing("ll", -1, [(140, 146), (92, 164), (48, 214)], [24, 28], up=6, down=-30, squeeze=0.5, phase=-0.06, axis=(1, 0.0)),
            wing("lr", -1, [(208, 146), (228, 170), (240, 212)], [18, 22], up=-6, down=30, squeeze=0.5, phase=-0.06, axis=(1, 0.0)),
        ]),
    "ch4/weeping_angel": dict(gait="shift", stride=0.42, spine=[(110, 236), (115, 80)], lunge=0.22, lean=13, topple=26, drop=0.0, heave=5.0,
        body=[(115, 60, 115, 200, 60)], limbs=[
            wing("wl", 1, [(82, 78), (52, 74), (62, 176)], [22, 26], up=2, down=-2, limp=(0,), grip=(-0.6, 0.6)),
            wing("wr", -1, [(140, 58), (152, 100)], [13], up=-2, down=2),
        ]),
    "ch4/vine_serpent": dict(gait="slither", stride=0.6, spine=[(140, 232), (140, 180)], lunge=0.08, lean=3, topple=0, drop=0.0, crawl=4.0,
        body=[(30, 200, 240, 206, 26), (60, 180, 110, 160, 18), (240, 176, 264, 196, 18), (222, 146, 232, 158, 14)], limbs=[
            tail("tip", -1, [(30, 192), (14, 154), (56, 126), (62, 96), (34, 82), (14, 104)], [14, 13, 12, 11, 12], amp=6),
            neck("neck", 1, [(192, 194), (184, 152), (132, 122), (108, 82), (124, 36), (164, 28), (236, 44)], [26, 26, 24, 26, 26, 42], amp=4.5,
                 extra=[(5, 196, 80, 236, 116, 20), (5, 240, 112, 278, 122, 14)], up=(-4, -8, -12, -8, 2, 12), hit=(8, 13, 17, 8, -8, -14), limp=(14, 18, 20, 12, 8, 6), stiff=4.0),
        ]),
    "ch4/hedge_golem": dict(gait="stomp", spine=[(128, 150), (125, 70)], lunge=0.08,
        body=[(96, 60, 120, 124, 44), (170, 66, 176, 120, 26)], limbs=[
            leg("lf", -1, 0.5, [(160, 146), (166, 182), (164, 216), (170, 240)], [26, 24, 24]),
            leg("ln", 1, 0.0, [(94, 146), (90, 182), (94, 216), (96, 242)], [26, 24, 24]),
            neck("head", 2, [(164, 84), (164, 30)], [31], amp=2.5, up=(-6,), hit=(10,)),
            arm("af", 2, 0.0, [(200, 84), (204, 132), (218, 176), (224, 226)], [20, 18, 24], amp=9, up=(-112, -16), hit=(-10, 8), limp=(6,)),
            arm("an", 3, 0.5, [(54, 74), (42, 122), (40, 172), (48, 232)], [26, 21, 28], amp=9, up=(104, 26), hit=(-22, -14), limp=(-6,)),
        ]),
    # ------------------------------------------------------------- chapter 5
    "ch5/snow_wolf": dict(gait="gallop", spine=[(80, 100), (170, 80)], lunge=0.16, spring=1.0, crouch=0.24, erase=[[(84, 184), (110, 188), (106, 196), (84, 194)]],
        body=[(92, 92, 170, 66, 36), (150, 100, 190, 110, 32)], limbs=[
            tail("tail", -3, [(66, 96), (26, 118), (18, 156)], [16, 18], amp=8, extra=[(1, 40, 172, 78, 180, 9)]),
            leg("hf", -2, 0.12, [(114, 138), (108, 164), (124, 184), (144, 192)], [14, 11, 8]),
            leg("ff", -1, 0.58, [(212, 134), (226, 164), (246, 188), (270, 204)], [16, 13, 12]),
            leg("hn", 1, 0.0, [(82, 102), (62, 140), (42, 166), (42, 198)], [25, 15, 14]),
            neck("head", 2, [(182, 66), (222, 92), (258, 126)], [38, 30], amp=4, up=(-14, -6), hit=(8, 14)),
            leg("fn", 3, 0.46, [(126, 108), (128, 146), (162, 182), (188, 212)], [24, 16, 16]),
        ]),
    "ch5/frozen_crow": dict(gait="fly", stride=1.0, spine=[(150, 150), (190, 110)], lunge=0.12, lean=10, tune=dict(bob=0.22), drop=0.5, topple=50, fill=1.05,
        erase=[[(78, 215), (88, 215), (88, 232), (78, 232)]],
        body=[(140, 130, 196, 138, 38), (180, 90, 206, 100, 20)], limbs=[
            wing("wf", -2, [(172, 78), (152, 44), (118, 10)], [18, 18], up=8, down=-66),
            tail("tail", -1, [(112, 158), (64, 178), (18, 198)], [22, 20], amp=5),
            leg("lf", -1, 0.5, [(178, 178), (190, 202), (208, 212), (232, 220)], [10, 8, 9]),
            leg("ln", 1, 0.0, [(122, 176), (130, 200), (140, 218), (164, 232)], [10, 9, 11]),
            neck("head", 1, [(192, 90), (232, 94), (274, 116)], [26, 22], amp=3, up=(-8,), hit=(12,)),
            wing("wn", 3, [(152, 104), (100, 72), (12, 22)], [38, 42], up=12, down=-72, extra=[(1, 20, 74, 70, 110, 20)], grip=(-0.7, 0.3)),
        ]),
    "ch5/frost_knight": dict(gait="walk", spine=[(122, 130), (126, 65)], lunge=0.12,
        body=[(124, 66, 122, 120, 34), (80, 45, 100, 60, 26), (165, 45, 165, 70, 18)], limbs=[
            tail("cape", -3, [(84, 78), (52, 134), (22, 200)], [32, 34], amp=5, extra=[(1, 110, 140, 104, 206, 22)], shy=0.3, behind=200),
            leg("lf", -1, 0.5, [(146, 128), (156, 172), (148, 214), (170, 236)], [17, 16, 15]),
            leg("ln", 1, 0.0, [(104, 130), (92, 174), (76, 216), (70, 244)], [18, 17, 16]),
            neck("head", 2, [(132, 54), (136, 16)], [22], amp=2.5, up=(-6,), hit=(8,)),
            arm("sword", 4, 0.5, [(156, 96), (216, 250)], [15], amp=4, extra=[(0, 138, 128, 194, 112, 9), (0, 146, 84, 164, 98, 16)], up=(24,), hit=(-58,), pull=(-10, -14), push=(16, 6), limp=(8,)),
        ]),
    "ch5/dawn_wraith": dict(gait="glide", stride=0.75, fades=True, spine=[(130, 170), (150, 70)], lunge=0.09, lean=7, crumbs=400,
        cloth=dict([("from", (146, 70)), ("to", (46, 206)), ("amp", 12)]),
        body=[(145, 60, 120, 180, 52)], limbs=[
            arm("ab", 1, 0.5, [(166, 90), (200, 88), (230, 78)], [20, 14], amp=5, extra=[(0, 190, 100, 186, 180, 20)], up=(-30, -10), hit=(12, 10), grip=(-0.8, 0.2)),
            hang("bell", 2, [(226, 90), (225, 148)], [22], amp=14, on="ab"),
            neck("head", 2, [(150, 76), (160, 28)], [33], amp=4, up=(-8,), hit=(10,)),
            arm("an", 3, 0.0, [(116, 62), (84, 112), (64, 148)], [18, 15], amp=7, up=(-36, -14), hit=(-10, 6), cloth=True),
        ]),
    "ch5/frost_gargoyle": dict(gait="prowl", spine=[(100, 150), (155, 100)], lunge=0.17, spring=0.9, crouch=0.2, erase=[[(18, 224), (24, 224), (24, 236), (18, 236)], [(70, 222), (96, 222), (96, 240), (70, 240)]],
        body=[(122, 100, 132, 142, 38), (90, 146, 150, 156, 22)], limbs=[
            wing("wr", -4, [(150, 70), (182, 36), (228, 24)], [28, 20], up=-12, down=24, squeeze=0.1),
            wing("wl", -3, [(112, 80), (76, 44), (18, 116)], [40, 44], up=12, down=-22, squeeze=0.14),
            leg("hf", -2, 0.0, [(150, 150), (172, 180), (154, 204), (180, 222)], [19, 18, 13]),
            leg("ff", -1, 0.5, [(192, 146), (214, 184), (232, 214), (252, 228)], [18, 16, 15]),
            leg("hn", 1, 0.5, [(76, 146), (78, 182), (52, 210), (52, 228)], [18, 17, 16]),
            neck("head", 2, [(164, 94), (208, 122)], [40], amp=3, extra=[(0, 158, 52, 186, 98, 11), (0, 204, 58, 218, 94, 11)], up=(-12,), hit=(14,)),
            leg("fn", 3, 0.0, [(108, 126), (102, 168), (130, 206), (146, 238)], [24, 20, 22]),
        ]),
    "ch5/bell_golem": dict(gait="stomp", spine=[(116, 165), (120, 75)], lunge=0.08,
        body=[(100, 70, 122, 140, 44), (170, 60, 170, 100, 22)], limbs=[
            leg("lf", -1, 0.5, [(146, 160), (156, 196), (154, 226), (158, 246)], [25, 24, 24]),
            leg("ln", 1, 0.0, [(86, 160), (76, 196), (70, 226), (72, 248)], [26, 26, 26]),
            hang("bell", 1, [(134, 78), (135, 128)], [24], amp=11, phase=0.1),
            neck("head", 2, [(128, 62), (142, 26)], [28], amp=2.5, up=(-6,), hit=(10,)),
            arm("af", 2, 0.0, [(184, 66), (188, 122), (206, 162), (204, 206)], [20, 17, 18], amp=9, up=(-108, -18), hit=(-12, 8), limp=(6,)),
            arm("an", 3, 0.5, [(56, 66), (36, 122), (24, 162), (44, 206)], [26, 20, 19], amp=9, up=(100, 26), hit=(-26, -16), limp=(-6,)),
        ]),
}

# The six elites of chapter 1 are drawn larger, in nearly the same stance:
# their joints are those above, stretched and moved (sx, sy, dx, dy).
ELITES = {
    "shadow_imp": (1.59, 1.58, 0, 4), "grave_serpent": (1.56, 1.55, 0, 2), "spear_wraith": (1.69, 1.63, 2, 4),
    "skeleton_knight": (1.66, 1.50, 0, 48), "plague_cultist": (1.50, 1.42, 6, 48), "stone_gargoyle": (1.58, 1.50, -4, 8),
}


def stretched(rig, by):
    sx, sy, dx, dy = by
    k = (sx + sy) / 2
    p = lambda q: (q[0] * sx + dx, q[1] * sy + dy)
    cap = lambda c: (*p(c[:2]), *p(c[2:4]), c[4] * k)
    out = dict(rig, spine=[p(q) for q in rig["spine"]], body=[cap(c) for c in rig["body"]], limbs=[], erase=[], crumbs=rig.get("crumbs", 260) * 3)
    if "cloth" in rig:
        out["cloth"] = dict(rig["cloth"], amp=rig["cloth"]["amp"] * k, **{e: p(rig["cloth"][e]) for e in ("from", "to")})
    for l in rig["limbs"]:
        m = dict(l, pts=[p(q) for q in l["pts"]], r=[r * k for r in l["r"]])
        if "extra" in l:
            m["extra"] = [(e[0], *cap(e[1:])) for e in l["extra"]]
        for slide in ("push", "pull"):
            if slide in l:
                m[slide] = (l[slide][0] * k, l[slide][1] * k)
        out["limbs"].append(m)
    return out


def source(name):
    """Rig, picture and drawing scale of a creature."""
    if name.startswith("elite/"):
        kind = name[6:]
        return stretched(FOES["ch1/" + kind], ELITES[kind]), "elites/" + kind, ELITE_SCALE
    if name in GIANTS:
        return GIANTS[name], GIANTS[name]["src"], GIANT_SCALE
    return FOES[name], FOES[name].get("src", "enemies/" + name), SCALE


def job(name):
    rig, src, k = source(name)
    acts = rig.get("acts", ("walk", "hit", "fall"))
    im = cv2.cvtColor(cv2.imdecode(np.fromfile(ROOT / f"{src}.png", np.uint8), cv2.IMREAD_UNCHANGED), cv2.COLOR_BGRA2RGBA)
    anchor = json.loads((ROOT / "manifest.json").read_text())[src]["anchor"]
    frames, (ox, oy), actor = film(im, rig, k)
    fh, fw = frames[0].shape[:2]
    cw, ch = fw + GAP, fh + GAP
    rows = -(-len(frames) // COLS)
    sheet = np.zeros((rows * ch, COLS * cw, 4), np.float32)
    for i, f in enumerate(frames):
        y, x = i // COLS * ch + GAP // 2, i % COLS * cw + GAP // 2
        sheet[y:y + fh, x:x + fw] = f
    a = sheet[..., 3:]
    rgb = np.where(a > 0.004, sheet[..., :3] / np.maximum(a, 0.004), 0)
    out = np.clip(np.concatenate([rgb, a], axis=2) * 255 + 0.5, 0, 255).astype(np.uint8)
    out[out[..., 3] < 6] = 0
    path = ROOT / "foes" / f"{name}.webp"
    path.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(out).save(path, quality=93, alpha_quality=100, method=5)
    stand = im.shape[0]
    return f"foes/{name}", dict(ext="webp", size=[cw, ch], anchor=[round((anchor[0] - ox) * k + GAP / 2, 1), round((anchor[1] - oy) * k + GAP / 2, 1)],
        cols=COLS, rows=rows, scale=k, stride=round(actor.stride(), 1), tall=stand, beat=BEAT.get(rig["gait"], 0.0), walk=WALK_FRAMES,
        hit=HIT_FRAMES * ("hit" in acts), fall=FALL_FRAMES * ("fall" in acts))


def main():
    arg = lambda key, default: sys.argv[sys.argv.index(key) + 1] if key in sys.argv else default
    only = arg("--only", "").split(",")
    names = [n for n in list(FOES) + ["elite/" + e for e in ELITES] + list(GIANTS) if any(o in n for o in only)]
    with ProcessPoolExecutor(int(arg("--workers", "4"))) as pool:
        made = dict(pool.map(job, names))
    path = ROOT / "manifest.json"
    manifest = json.loads(path.read_text())
    if only == [""]:
        manifest = {k: v for k, v in manifest.items() if not k.startswith("foes/")}
    manifest.update(made)
    path.write_text(json.dumps(dict(sorted(manifest.items())), indent=1), newline="\n")
    for k, v in made.items():
        print(k, v["size"], "stride", v["stride"])


if __name__ == "__main__":
    main()
