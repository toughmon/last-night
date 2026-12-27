"""Puppet engine for the creatures: one painted picture in, animation frames out.

A creature is a body plus limbs. A limb is a chain of joints with a thickness;
every pixel belongs to the nearest chain, so no outlines have to be traced. What
a front limb hides of the parts behind it is painted in, then all layers are bent
at their joints and drawn at the size the game needs.

Angles are degrees, positive turns clockwise on screen. Creatures look right.
"""
import math

import cv2
import numpy as np

# drawing-back and striking amounts of the attack pictures
DRAW = [0.6, 1.0, 0.35, 0.0, 0.0, 0.0]
HIT = [0.0, 0.0, 0.45, 1.0, 0.8, 0.3]
WALK_FRAMES, HIT_FRAMES, FALL_FRAMES = 10, len(HIT), 4


# --------------------------------------------------------------- descriptions
def limb(kind, name, z, pts, r, **o):
    r = list(r) if isinstance(r, (list, tuple)) else [r] * (len(pts) - 1)
    r += [r[-1]] * (len(pts) - 1 - len(r))
    return dict(kind=kind, name=name, z=z, pts=[tuple(map(float, p)) for p in pts], r=r, **o)


def leg(name, z, phase, pts, r, **o):
    """hip, knee, ankle, toe; the foot stays where it is put down. For a picture
    painted in full stride: `home` is where the ankle belongs under the body and
    `tilt` turns the sole flat on the ground."""
    return limb("leg", name, z, pts, r, phase=phase, **o)


def arm(name, z, phase, pts, r, amp=14, up=(0,), hit=(0,), **o):
    """Swings with the walk; `up` and `hit` are joint angles of the attack."""
    return limb("arm", name, z, pts, r, phase=phase, amp=amp, up=up, hit=hit, **o)


def tail(name, z, pts, r, amp=8, phase=0.0, **o):
    """A travelling wave: tails, capes, vines, ribbons. A cape with `behind` also
    hangs unseen behind the body and the legs, down to that height."""
    return limb("tail", name, z, pts, r, amp=amp, phase=phase, **o)


def neck(name, z, pts, r, amp=4, up=(0,), hit=(0,), **o):
    return limb("neck", name, z, pts, r, amp=amp, up=up, hit=hit, phase=o.pop("phase", 0.0), **o)


def wing(name, z, pts, r, up=20, down=-20, squeeze=0.0, **o):
    """Beats between two angles of the shoulder; squeeze foreshortens it."""
    return limb("wing", name, z, pts, r, up=up, down=down, squeeze=squeeze, phase=o.pop("phase", 0.0), **o)


def hang(name, z, pts, r, amp=12, **o):
    """A pendulum: lanterns and bells."""
    return limb("hang", name, z, pts, r, amp=amp, phase=o.pop("phase", 0.0), **o)


# --------------------------------------------------------------------- algebra
def rot(deg, about, shift=(0.0, 0.0)):
    a = math.radians(deg)
    c, s = math.cos(a), math.sin(a)
    x, y = about
    return np.array([[c, -s, x - c * x + s * y + shift[0]], [s, c, y - s * x - c * y + shift[1]], [0, 0, 1.0]])


def scale_along(direction, k, about):
    d = np.array(direction, float)
    d /= max(np.hypot(*d), 1e-6)
    m = np.eye(3)
    m[:2, :2] += (k - 1) * np.outer(d, d)
    m[:2, 2] = np.array(about) - m[:2, :2] @ np.array(about)
    return m


def at(m, p):
    return m[:2, :2] @ np.array(p, float) + m[:2, 2]


def seg_dist(px, py, a, b):
    ax, ay = a
    dx, dy = b[0] - ax, b[1] - ay
    n = dx * dx + dy * dy
    t = np.clip(((px - ax) * dx + (py - ay) * dy) / max(n, 1e-6), 0, 1)
    return np.hypot(px - ax - t * dx, py - ay - t * dy)


def smooth(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


# ---------------------------------------------------------------------- puppet
class Puppet:
    def __init__(self, rgba, rig):
        self.rig = rig
        self.im = self._tidy(rgba.astype(np.float32), rig)
        self.h, self.w = rgba.shape[:2]
        self.spine = [np.array(p, float) for p in rig["spine"]]
        self.limbs = rig["limbs"]
        self.leg_len = np.mean([self._reach(l) for l in self.limbs if l["kind"] == "leg"] or [self.h * 0.35])
        self._split()

    @staticmethod
    def _reach(l):
        p = l["pts"]
        return math.dist(p[0], p[1]) + math.dist(p[1], p[2])

    @staticmethod
    def _tidy(im, rig):
        """Crumbs of ground that were cut out along with the feet."""
        solid = (im[..., 3] > 24).astype(np.uint8)
        n, lab, stat, _ = cv2.connectedComponentsWithStats(solid, connectivity=8)
        h = im.shape[0]
        for i in range(1, n):
            x, y, w, hh, area = stat[i]
            if area < rig.get("crumbs", 260) and y > h * 0.72 and area < solid.sum() * 0.1:
                im[lab == i, 3] = 0
        for poly in rig.get("erase", []):
            m = np.zeros(im.shape[:2], np.uint8)
            cv2.fillPoly(m, [np.array(poly, np.int32)], 1)
            im[m > 0, 3] = 0
        return im

    def _split(self):
        yy, xx = np.mgrid[0:self.h, 0:self.w].astype(np.float32)
        near = []
        body = np.min([seg_dist(xx, yy, c[:2], c[2:4]) / c[4] for c in self.rig["body"]], axis=0)
        for l in self.limbs:
            p = l["pts"]
            bones = [seg_dist(xx, yy, p[i], p[i + 1]) / l["r"][i] for i in range(len(p) - 1)]
            for i, *c in l.get("extra", []):
                bones[i] = np.minimum(bones[i], seg_dist(xx, yy, c[:2], c[2:4]) / c[4])
            l["bones"] = np.array(bones)
            near.append(np.min(bones, axis=0) + l.get("shy", 0.0))
        dist = np.array([body] + near)
        self.owner = np.argmin(dist, axis=0)
        z = [0.0] + [l["z"] for l in self.limbs]
        solid = self.im[..., 3] > 0
        self._mend_owners(solid)
        self.layers = []
        for i in range(len(dist)):
            mine = self.owner == i
            alpha = np.where(mine, self.im[..., 3], 0)
            rgb = self.im[..., :3].copy()
            higher = np.isin(self.owner, [j for j in range(len(dist)) if z[j] > z[i]])
            hidden = higher & solid & (dist[i] < self.rig.get("fill", 0.92))
            if i and "behind" in self.limbs[i - 1]:
                capes = [j for j in range(1, len(dist)) if "behind" in self.limbs[j - 1]]
                cloth = np.isin(self.owner, capes + [0]) & solid
                span = (np.cumsum(cloth, axis=1) > 0) & (np.cumsum(cloth[:, ::-1], axis=1)[:, ::-1] > 0) & (np.isin(self.owner, capes) & solid).any(axis=1)[:, None]
                hidden |= higher & solid & span & (yy < self.limbs[i - 1]["behind"]) & (dist[i] <= dist[capes].min(axis=0))
            if hidden.any() and mine.any():
                src = np.clip(rgb, 0, 255).astype(np.uint8)
                hole = (~(mine & (self.im[..., 3] > 200))).astype(np.uint8)
                rgb[hidden] = cv2.inpaint(src, hole, 3, cv2.INPAINT_TELEA)[hidden]
                alpha[hidden] = 255
            self.layers.append((z[i], i, rgb, alpha))
        self.layers.sort(key=lambda l: l[0])
        self.xx, self.yy = xx, yy

    def _mend_owners(self, solid):
        """Scraps cut off from their limb go to the part they touch."""
        for _ in range(2):
            for i in range(len(self.limbs) + 1):
                n, lab, stat, _c = cv2.connectedComponentsWithStats(((self.owner == i) & solid).astype(np.uint8), connectivity=8)
                if n < 3:
                    continue
                most = stat[1:, 4].max()
                for j in range(1, n):
                    if stat[j, 4] < max(40, most * 0.14):
                        scrap = lab == j
                        ring = cv2.dilate(scrap.astype(np.uint8), np.ones((3, 3), np.uint8)).astype(bool) & solid & ~scrap
                        if ring.sum() > 2:
                            self.owner[scrap] = np.bincount(self.owner[ring]).argmax()

    # ------------------------------------------------------------------- poses
    def _body(self, pose):
        """Pelvis and chest; everything else hangs from a blend of the two."""
        hips, chest = self.spine
        root = rot(pose["turn"], hips, pose["shift"])
        top = root @ rot(pose["bend"], hips)
        return root, top

    def _chest_weight(self, x, y):
        a, b = self.spine
        d = b - a
        return smooth(((x - a[0]) * d[0] + (y - a[1]) * d[1]) / max(d @ d, 1e-6), 0.0, 1.0)

    def _hold(self, l, body, done):
        """Matrix of whatever the limb is attached to."""
        on = l.get("on")
        if on is not None:
            name, bone = on if isinstance(on, tuple) else (on, -1)
            return done[name][bone]
        k = float(self._chest_weight(*l["pts"][0]))
        return body[0] * (1 - k) + body[1] * k

    def solve(self, pose):
        body = self._body(pose)
        done = {}
        for l in self.limbs:
            base = self._hold(l, body, done)
            p = l["pts"]
            out = []
            if l["kind"] == "leg":
                foot, tilt = pose["foot"](l)
                hip, ankle = at(base, p[0]), np.array(p[2]) + foot
                l1, l2 = math.dist(p[0], p[1]), math.dist(p[1], p[2])
                side = np.sign((p[2][0] - p[0][0]) * (p[1][1] - p[0][1]) - (p[2][1] - p[0][1]) * (p[1][0] - p[0][0])) or l.get("knee", -1)
                v = ankle - hip
                full = np.hypot(*v)
                d = np.clip(full, abs(l1 - l2) + 1.0, (l1 + l2) * 0.998)
                ankle = hip + v / max(full, 1e-6) * d
                a = math.acos(np.clip((l1 * l1 + d * d - l2 * l2) / (2 * l1 * d), -1, 1))
                base_dir = math.atan2(v[1], v[0])
                knee = hip + l1 * np.array([math.cos(base_dir + side * a), math.sin(base_dir + side * a)])
                for q0, q1, n0, n1 in ((p[0], p[1], hip, knee), (p[1], p[2], knee, ankle)):
                    turn = math.degrees(math.atan2(n1[1] - n0[1], n1[0] - n0[0]) - math.atan2(q1[1] - q0[1], q1[0] - q0[0]))
                    out.append(rot(turn, q0, (n0[0] - q0[0], n0[1] - q0[1])))
                if len(p) > 3:
                    out.append(rot(tilt, p[2], (ankle[0] - p[2][0], ankle[1] - p[2][1])))
            else:
                angles, squeeze, slide = pose["joints"](l)
                m = base.copy()
                m[:2, 2] += slide
                for i in range(len(p) - 1):
                    m = m @ rot(angles[min(i, len(angles) - 1)] if i < len(angles) else 0.0, p[i])
                    if i == 0 and squeeze != 1.0:
                        m = m @ scale_along((p[-1][0] - p[0][0], p[-1][1] - p[0][1]) if "axis" not in l else l["axis"], squeeze, p[0])
                    out.append(m)
            done[l["name"]] = out
        return body, done

    def _place(self, i, xs, ys, body, done, pose):
        """Where the source points of layer i end up."""
        if i == 0:
            k = self._chest_weight(xs, ys)
            px, py = pose["cloth"](xs, ys)
            mats = [(1 - k, body[0]), (k, body[1])]
        else:
            l = self.limbs[i - 1]
            px, py = xs, ys
            if l.get("cloth"):
                px, py = pose["cloth"](xs, ys)
            xi, yi = np.clip(xs, 0, self.w - 1).astype(int), np.clip(ys, 0, self.h - 1).astype(int)
            d = l["bones"][:, yi, xi]
            w = np.exp(-(d - d.min(axis=0)) * l.get("stiff", 5.0))
            w /= w.sum(axis=0)
            a, b = np.array(l["pts"][0]), np.array(l["pts"][1])
            u = (b - a) / max(np.hypot(*(b - a)), 1e-6)
            t = ((xs - a[0]) * u[0] + (ys - a[1]) * u[1]) / l["r"][0]
            held = 1 - smooth(t, l.get("grip", (-0.8, 0.5))[0], l.get("grip", (-0.8, 0.5))[1])
            mats = [(held, self._hold(l, body, done))] + [(w[j] * (1 - held), m) for j, m in enumerate(done[l["name"]])]
        ox = sum(k * (m[0, 0] * px + m[0, 1] * py + m[0, 2]) for k, m in mats)
        oy = sum(k * (m[1, 0] * px + m[1, 1] * py + m[1, 2]) for k, m in mats)
        warp = pose.get("warp")
        return warp(ox, oy) if warp else (ox, oy)

    def draw(self, pose, k, pad):
        """Paint one pose at scale k on a canvas `pad` source pixels larger on every side."""
        body, done = self.solve(pose)
        cw, ch = int((self.w + pad * 2) * k), int((self.h + pad * 2) * k)
        out = np.zeros((ch * cw, 4), np.float32)
        sub = (np.arange(2) + 0.5) / 2 - 0.5
        for _, i, rgb, alpha in self.layers:
            ys, xs = np.nonzero(cv2.dilate((alpha > 0).astype(np.uint8), np.ones((5, 5), np.uint8)))
            if not len(xs):
                continue
            col = np.concatenate([rgb[ys, xs] / 255.0, alpha[ys, xs, None] / 255.0], axis=1)
            col[:, :3] *= col[:, 3:]
            acc, cover = np.zeros((ch * cw, 4)), np.zeros(ch * cw)
            for sy in sub:
                for sx in sub:
                    tx, ty = self._place(i, xs + sx, ys + sy, body, done, pose)
                    tx, ty = (tx + pad) * k - 0.5, (ty + pad) * k - 0.5
                    x0, y0 = np.floor(tx).astype(int), np.floor(ty).astype(int)
                    fx, fy = tx - x0, ty - y0
                    for dx, dy, wt in ((0, 0, (1 - fx) * (1 - fy)), (1, 0, fx * (1 - fy)), (0, 1, (1 - fx) * fy), (1, 1, fx * fy)):
                        ok = (x0 + dx >= 0) & (x0 + dx < cw) & (y0 + dy >= 0) & (y0 + dy < ch)
                        idx = ((y0 + dy) * cw + x0 + dx)[ok]
                        cover += np.bincount(idx, wt[ok], ch * cw)
                        for c in range(4):
                            acc[:, c] += np.bincount(idx, wt[ok] * col[ok, c], ch * cw)
            full = 4.0 / (k * k)
            layer = (acc / np.maximum(cover, full * 0.30)[:, None]).astype(np.float32)
            out = layer + out * (1 - layer[:, 3:])
        return out.reshape(ch, cw, 4)


# ---------------------------------------------------------------------- acting
def tau(x):
    return math.sin(2 * math.pi * x)


class Actor:
    """Turns a gait and a moment into a pose."""

    GAITS = dict(
        walk=dict(duty=0.60, sweep=0.55, lift=0.20, bob=0.045, rock=2.0, twist=2.5),
        stomp=dict(duty=0.64, sweep=0.50, lift=0.24, bob=0.06, rock=3.5, twist=3.0),
        prowl=dict(duty=0.60, sweep=0.60, lift=0.20, bob=0.04, rock=2.0, twist=-2.5),
        gallop=dict(duty=0.42, sweep=0.95, lift=0.30, bob=0.10, rock=5.0, twist=6.0),
        scuttle=dict(duty=0.55, sweep=0.45, lift=0.30, bob=0.05, rock=2.5, twist=0.0),
        glide=dict(duty=0.60, sweep=0.0, lift=0.0, bob=0.05, rock=2.5, twist=3.0),
        fly=dict(duty=0.60, sweep=0.0, lift=0.0, bob=0.09, rock=2.0, twist=2.0),
        slither=dict(duty=0.60, sweep=0.0, lift=0.0, bob=0.02, rock=0.0, twist=0.0),
        ooze=dict(duty=0.60, sweep=0.0, lift=0.0, bob=0.0, rock=0.0, twist=0.0),
        shift=dict(duty=0.60, sweep=0.0, lift=0.0, bob=0.0, rock=0.0, twist=0.0),
    )

    def __init__(self, puppet):
        self.p = puppet
        self.rig = puppet.rig
        self.g = dict(self.GAITS[self.rig["gait"]], **self.rig.get("tune", {}))
        self.tall = puppet.h
        self.unit = puppet.leg_len

    def stride(self):
        """Source pixels travelled in one walking cycle."""
        g = self.g
        if g["sweep"] > 0:
            return g["sweep"] * self.unit / g["duty"] * g.get("leap", 1.0)    # leap: ground covered in the air
        return self.rig.get("stride", 0.85) * self.tall

    # --------------------------------------------------------------- the walk
    def _step(self, phase):
        g, u = self.g, self.unit
        q = phase % 1.0
        reach, lift = g["sweep"] * u, g["lift"] * u
        if q < g["duty"]:
            t = q / g["duty"]
            return np.array([reach * (0.5 - t), 0.0]), 14.0 * max(0.0, (t - 0.75) / 0.25)
        t = (q - g["duty"]) / (1 - g["duty"])
        s = t * t * (3 - 2 * t)
        return np.array([reach * (s - 0.5), -lift * math.sin(math.pi * t)]), 14.0 * (1 - t) ** 2 + 16.0 * math.sin(math.pi * t) - 12.0 * t * t

    def _cloth(self, t, wild=1.0):
        c = self.rig.get("cloth")
        if not c:
            return lambda x, y: (x, y)
        (ax, ay), (bx, by), amp = c["from"], c["to"], c["amp"] * wild
        n = math.hypot(bx - ax, by - ay)
        ux, uy = (bx - ax) / n, (by - ay) / n
        waves = c.get("waves", 1.25)

        def f(x, y):
            s = ((x - ax) * ux + (y - ay) * uy) / n
            side = ((x - ax) * -uy + (y - ay) * ux) / n
            loose = np.clip(s, 0, 1.35) ** 1.5
            a = 2 * np.pi * (s * waves - t + side * 0.35)
            d = amp * loose * np.sin(a)
            e = amp * 0.45 * loose * np.sin(a * 1.0 + 1.9)
            return x - uy * d + ux * e, y + ux * d + uy * e
        return f

    def _ooze(self, t, flat=0.0, lean=0.0):
        """Jelly: spreads and gathers over its base, the top lags behind."""
        cx, base = self.p.w * 0.5, self.rig.get("ground", self.p.h - 8.0)
        sy = (1.0 + 0.11 * tau(t)) * (1.0 - flat)
        sx = (1.0 - 0.07 * tau(t)) * (1.0 + flat * 0.35)
        h = self.p.h

        def f(x, y):
            up = (base - y) / h
            w = np.clip(up, 0, 1)
            wob = 3.0 * np.sin(x * 0.07 + 2 * np.pi * t) * w + 2.4 * np.sin(y * 0.09 - 4 * np.pi * t) * w
            return cx + (x - cx) * sx + (13 * tau(t - 0.16) + lean) * w ** 1.4 + wob, base - (base - y) * sy
        return f

    def _angles(self, l, t, act=(0.0, 0.0), fall=0.0, wild=1.0):
        """Joint angles of one limb at time t of the cycle."""
        k = l["kind"]
        draw, hit = act
        n = len(l["pts"]) - 1
        q = t + l["phase"]
        pick = lambda v, i: v[i] if i < len(v) else 0.0
        slide = np.zeros(2)
        squeeze = 1.0
        calm = 1.0 - max(draw, hit) * 0.7
        if k == "arm":
            a = [l["amp"] * (1.0 if i == 0 else 0.55) * tau(q - 0.09 * i) * calm for i in range(n)]
            a = [a[i] + pick(l["up"], i) * draw + pick(l["hit"], i) * hit + pick(l.get("limp", (18, 14, 8)), i) * fall for i in range(n)]
            slide = np.array(l.get("pull", (0, 0)), float) * draw + np.array(l.get("push", (0, 0)), float) * hit
        elif k == "neck":
            a = [l["amp"] * tau(l.get("beat", 1) * q - 0.13 * i) * calm for i in range(n)]
            a = [a[i] + pick(l["up"], i) * draw + pick(l["hit"], i) * hit + pick(l.get("limp", (16,)), i) * fall for i in range(n)]
        elif k == "tail":
            a = [l["amp"] * wild * (0.55 + 0.5 * i) * tau(q - 0.17 * i) + pick(l.get("up", ()), i) * draw + pick(l.get("hit", ()), i) * hit + pick(l.get("limp", ()), i) * fall for i in range(n)]
        elif k == "hang":
            a = [l["amp"] * tau(q) * (1.0 + 0.6 * hit) + 16 * hit - 14 * draw] + [l["amp"] * 0.4 * tau(q - 0.12)] * (n - 1)
        else:  # wing
            beat = 0.5 + 0.5 * math.cos(2 * math.pi * q)            # 1 raised, 0 down
            beat = beat * (1 - max(draw, hit)) + draw
            a0 = l["down"] + (l["up"] - l["down"]) * beat
            lag = 0.5 + 0.5 * math.cos(2 * math.pi * (q - 0.12))
            a = [a0] + [(l["up"] - l["down"]) * 0.32 * (lag - beat)] * (n - 1)
            a[0] = a[0] * (1 - fall) + l["up"] * 0.8 * fall
            squeeze = 1.0 - l["squeeze"] * (1 - beat)
        return a, squeeze, slide

    def _pose(self, t, act=(0.0, 0.0), fall=0.0, air=0.0):
        g, u, rig = self.g, self.unit, self.rig
        draw, hit = act
        name = rig["gait"]
        lunge = rig.get("lunge", 0.13) * self.tall
        bob, rock = g["bob"] * u, g["rock"]
        still = 1.0 - max(draw, hit, fall)
        dx, dy, turn, bend = 0.0, 0.0, 0.0, 0.0
        if name in ("walk", "stomp", "prowl", "scuttle"):
            dy = bob * math.cos(4 * math.pi * t) * still
            turn = rock * tau(t + 0.12) * still
            bend = -g["twist"] * tau(t + 0.22) * still
        elif name == "gallop":
            dy = -bob * tau(t + 0.05) * still
            turn = -rock * tau(t + 0.30) * still
            bend = g["twist"] * tau(t + 0.12) * still
        elif name in ("glide", "fly"):
            dy = bob * tau(t + 0.20)
            turn = rock * tau(t)
            bend = g["twist"] * tau(t - 0.18)
        elif name == "slither":
            dx = 0.03 * self.tall * tau(t)
        elif name == "shift":
            # a statue is heaved from corner to corner
            turn = rig.get("heave", 4.5) * tau(t) * still
            dy = -abs(tau(t)) * 0.02 * self.tall * still
        dx += lunge * (hit - 0.45 * draw)
        dy += rig.get("crouch", 0.10) * u * draw + 0.05 * u * hit
        lean = rig.get("lean", 7.0)
        turn += lean * (hit - 0.8 * draw)
        bend += lean * 0.8 * (hit - draw)
        warp = None
        if fall > 0:
            drop = rig.get("drop", 0.62)
            dy += drop * u * fall ** 1.4
            dx += rig.get("tumble", 0.10) * self.tall * fall
            turn += rig.get("topple", 24.0) * fall
            bend += 16.0 * fall
        if name == "ooze":
            warp = self._ooze(t, flat=0.16 * draw - 0.10 * hit + 0.62 * fall, lean=26 * hit - 16 * draw)
        if rig.get("fades") and fall > 0:
            # ghosts are drawn out upwards instead of falling
            cx, base = self.p.spine[0]
            sx, sy = 1.0 - 0.45 * fall, 1.0 + 0.30 * fall
            warp = lambda x, y: (cx + (x - cx) * sx, base - (base - y) * sy)
            dy, turn, bend, dx = -0.06 * self.tall * fall, 0.0, 0.0, 0.0
        if name == "slither":
            flex = 2 * math.pi * t

            def warp(x, y, amp=rig.get("crawl", 3.2) * still):
                low = np.clip((y - self.tall * 0.55) / (self.tall * 0.3), 0, 1)
                return x + amp * 0.8 * low * np.sin(x * 0.045 + flex), y - amp * low * (0.6 + 0.6 * np.sin(x * 0.055 - flex + 0.8))

        if fall > 0 and warp is None:
            # nothing sinks into the floor: what hangs lower comes to rest on it
            floor = rig.get("ground", self.tall - 6.0)

            def warp(x, y):
                over = np.maximum(y - floor, 0)
                return x + over * 0.35, np.minimum(y, floor) + 5.0 * (1 - np.exp(-over / 14.0))

        def foot(l):
            step, tilt = self._step(t + l["phase"])
            step, tilt = step * still * l.get("sweep", 1.0), tilt * still
            if "home" in l:
                step = step + np.array(l["home"], float) - np.array(l["pts"][2])
            if "tilt" in l:
                q = (t + l["phase"]) % 1.0
                tilt += l["tilt"] * (1.0 if q < g["duty"] else 1.0 - 0.7 * math.sin(math.pi * (q - g["duty"]) / (1 - g["duty"])))
            if g["sweep"] == 0:
                step = np.array([dx * 0.7, dy]) + np.array([0.05 * u * tau(t + l["phase"]), 0.03 * u * tau(t + l["phase"] + 0.3)])
            hop = rig.get("spring", 0.0)
            front = l["pts"][0][0] > self.p.spine[0][0] + 0.12 * self.p.w
            if hop and hit > 0:
                # leaping beasts stretch out: fore paws ahead, hind legs behind
                step = step + np.array([(0.55 if front else -0.12) * u * hit * hop + lunge * hit * 0.5, -(0.34 if front else 0.10) * u * hit * hop])
                tilt += -18 * hit * hop if front else 26 * hit * hop
            elif draw + hit > 0 and l["phase"] < 0.25:
                step = step + np.array([lunge * 0.9 * hit, 0.0])    # one foot steps into the blow
            return step, tilt

        return dict(shift=(dx, dy), turn=turn, bend=bend, foot=foot, warp=warp,
                    joints=lambda l: self._angles(l, t, act, fall, 1.0 + 0.6 * max(hit, fall)),
                    cloth=self._cloth(t, 1.0 + 0.7 * max(draw, hit) + 0.6 * fall))

    def poses(self, acts):
        out = [self._pose(i / WALK_FRAMES) for i in range(WALK_FRAMES)]
        if "hit" in acts:
            out += [self._pose(0.02 + 0.05 * i, act=(DRAW[i], HIT[i])) for i in range(HIT_FRAMES)]
        if "fall" in acts:
            out += [self._pose(0.10, fall=(i + 1) / FALL_FRAMES) for i in range(FALL_FRAMES)]
        return out


def film(rgba, rig, k):
    """All frames of a creature, cut to one common box. Returns frames, box origin (source px), stride."""
    actor = Actor(Puppet(rgba, rig))
    pad = int(max(rgba.shape[:2]) * 0.55)
    frames = [actor.p.draw(p, k, pad) for p in actor.poses(rig.get("acts", ("walk", "hit", "fall")))]
    seen = np.max([f[..., 3] for f in frames], axis=0) > 0.03
    ys, xs = np.nonzero(seen)
    x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    return [f[y0:y1, x0:x1] for f in frames], (x0 / k - pad, y0 / k - pad), actor
