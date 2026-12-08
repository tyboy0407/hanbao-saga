# -*- coding: utf-8 -*-
"""憨包戰紀 — 像素風卡牌美術產生器。

每張圖是 32x32，用簡單的形狀（橢圓、矩形、多邊形、點陣）畫出來，
自動加上三階明暗與深色外框。執行後輸出到 ../art/*.png，
並在這個資料夾產生一張總覽圖 art_preview.png。

    python tools/gen_art.py
"""
import math
import os
import struct
import zlib

N = 32
K = (27, 22, 34, 255)       # 外框色
W = (255, 255, 255, 255)

RAMPS = {  # 暗 / 中 / 亮
    "white":   ("b4b0c6", "ecebf4", "ffffff"),
    "grey":    ("56546c", "8a88a0", "bdbbcf"),
    "dark":    ("231e30", "403a54", "625c7a"),
    "black":   ("17100f", "3a2a2c", "6c5450"),
    "red":     ("8c1c2c", "d63a3a", "f4705c"),
    "orange":  ("b04e18", "f0881c", "ffbc50"),
    "yellow":  ("c88818", "f8c832", "ffec90"),
    "green":   ("2a6438", "4ca848", "9ce26c"),
    "teal":    ("1c6868", "34a8a0", "7ce2d2"),
    "blue":    ("28489a", "3e80e2", "90c6ff"),
    "purple":  ("48287a", "8050c2", "ba92f2"),
    "pink":    ("b23a6c", "f272a2", "ffb4cc"),
    "brown":   ("58341e", "905a34", "c68c56"),
    "sugar":   ("382016", "6a3e26", "9c643a"),
    "tan":     ("a4682e", "dca052", "f8d48e"),
    "cream":   ("c8a67e", "f4e0ba", "fff8e4"),
    "milk":    ("a46c3a", "d8a676", "f4d4aa"),
    "skin":    ("c2764c", "f2b28a", "ffdabc"),
    "meat":    ("6a2a22", "a8483a", "da7c5c"),
    "sausage": ("782820", "b8442e", "e4764c"),
    "hair":    ("281838", "4a2a5c", "7c4c8e"),
}


def hexc(h):
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), 255)


def spec_color(spec):
    """回傳 (ramp, flat)。'red' 是有明暗的色階；'red0/1/2'、'K'、'W'、'#rrggbb' 是平塗。"""
    if spec == "K":
        return None, K
    if spec == "W":
        return None, W
    if spec.startswith("#"):
        return None, hexc(spec)
    if spec[-1] in "012" and spec[:-1] in RAMPS:
        return None, hexc(RAMPS[spec[:-1]][int(spec[-1])])
    return tuple(hexc(c) for c in RAMPS[spec]), None


# ---- 形狀（回傳像素座標集合） ----

def E(cx, cy, rx, ry):
    out = set()
    for y in range(N):
        for x in range(N):
            if ((x + 0.5 - cx) / rx) ** 2 + ((y + 0.5 - cy) / ry) ** 2 <= 1.0:
                out.add((x, y))
    return out


def R(x0, y0, x1, y1):
    return {(x, y) for x in range(x0, x1 + 1) for y in range(y0, y1 + 1)}


def Pg(pts):
    out = set()
    n = len(pts)
    for y in range(N):
        for x in range(N):
            px, py = x + 0.5, y + 0.5
            inside = False
            for i in range(n):
                ax, ay = pts[i][0] + 0.5, pts[i][1] + 0.5
                bx, by = pts[(i + 1) % n][0] + 0.5, pts[(i + 1) % n][1] + 0.5
                if (ay > py) != (by > py):
                    if px < (bx - ax) * (py - ay) / (by - ay) + ax:
                        inside = not inside
            if inside:
                out.add((x, y))
    for p in pts:  # 頂點一定畫到，細長的尖角才不會消失
        out.add((int(round(p[0])), int(round(p[1]))))
    return out


def L(x0, y0, x1, y1, w=1):
    out = set()
    if w <= 1:
        dx, dy = abs(x1 - x0), abs(y1 - y0)
        steps = max(dx, dy, 1)
        for i in range(steps + 1):
            out.add((int(round(x0 + (x1 - x0) * i / steps)), int(round(y0 + (y1 - y0) * i / steps))))
        return out
    ax, ay, bx, by = x0 + 0.5, y0 + 0.5, x1 + 0.5, y1 + 0.5
    for y in range(N):
        for x in range(N):
            px, py = x + 0.5, y + 0.5
            vx, vy = bx - ax, by - ay
            t = max(0.0, min(1.0, ((px - ax) * vx + (py - ay) * vy) / (vx * vx + vy * vy)))
            if math.hypot(px - ax - vx * t, py - ay - vy * t) <= w / 2.0:
                out.add((x, y))
    return out


def Bm(x0, y0, rows):
    return {(x0 + i, y0 + j) for j, row in enumerate(rows) for i, ch in enumerate(row) if ch not in ". _"}


class Sprite:
    def __init__(self):
        self.px = [[None] * N for _ in range(N)]

    def shape(self, mask, spec, o=True):
        mask = {(x, y) for (x, y) in mask if 0 <= x < N and 0 <= y < N}
        if not mask:
            return
        if o:  # 蓋在別的形狀上時，畫出分隔線
            for (x, y) in mask:
                for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                    if 0 <= nx < N and 0 <= ny < N and (nx, ny) not in mask and self.px[ny][nx] is not None:
                        self.px[ny][nx] = K
        ramp, flat = spec_color(spec)
        xs = [p[0] for p in mask]
        ys = [p[1] for p in mask]
        cx, cy = (min(xs) + max(xs) + 1) / 2.0, (min(ys) + max(ys) + 1) / 2.0
        hw, hh = max(1.0, (max(xs) - min(xs) + 1) / 2.0), max(1.0, (max(ys) - min(ys) + 1) / 2.0)
        for (x, y) in mask:
            if flat is not None:
                self.px[y][x] = flat
                continue
            t = (x + 0.5 - cx) / hw * 0.5 + (y + 0.5 - cy) / hh * 0.85
            self.px[y][x] = ramp[2] if t < -0.6 else (ramp[0] if t > 0.55 else ramp[1])

    def e(self, cx, cy, rx, ry, spec, o=True):
        self.shape(E(cx, cy, rx, ry), spec, o)

    def r(self, x0, y0, x1, y1, spec, o=True):
        self.shape(R(x0, y0, x1, y1), spec, o)

    def p(self, pts, spec, o=True):
        self.shape(Pg(pts), spec, o)

    def l(self, x0, y0, x1, y1, spec, w=1, o=False):
        self.shape(L(x0, y0, x1, y1, w), spec, o)

    def bm(self, x0, y0, rows, spec, o=True):
        self.shape(Bm(x0, y0, rows), spec, o)

    def d(self, pts, spec):
        self.shape(set(pts), spec, False)

    def erase(self, mask):
        for (x, y) in mask:
            if 0 <= x < N and 0 <= y < N:
                self.px[y][x] = None

    def eyes(self, x1, x2, y, h=2, spec="K"):
        self.d([(x1, y + i) for i in range(h)] + [(x2, y + i) for i in range(h)], spec)

    def finish(self):
        edge = []
        for y in range(N):
            for x in range(N):
                if self.px[y][x] is None:
                    for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                        if 0 <= nx < N and 0 <= ny < N and self.px[ny][nx] is not None:
                            edge.append((x, y))
                            break
        for (x, y) in edge:
            self.px[y][x] = K
        return self


# ============================================================ 各張圖

ART = {}


def art(name):
    def deco(fn):
        ART[name] = fn
        return fn
    return deco


def potsticker(s, ox, oy):
    s.p([(8 + ox, 23 + oy), (9 + ox, 19 + oy), (12 + ox, 15 + oy), (15 + ox, 14 + oy), (17 + ox, 14 + oy),
         (20 + ox, 15 + oy), (23 + ox, 19 + oy), (24 + ox, 23 + oy)], "cream")
    s.r(8 + ox, 23 + oy, 24 + ox, 25 + oy, "tan")
    s.d([(x + ox, y + oy) for (x, y) in ((11, 17), (12, 16), (14, 15), (16, 15), (18, 15), (20, 16), (21, 17))], "cream0")
    s.eyes(13 + ox, 19 + ox, 18 + oy)
    s.d([(15 + ox, 20 + oy), (16 + ox, 20 + oy), (17 + ox, 20 + oy)], "K")
    s.d([(11 + ox, 20 + oy), (21 + ox, 20 + oy)], "pink2")


@art("pearl")
def _(s):
    s.e(16, 17, 10, 10, "black")
    s.d([(10, 12), (11, 11), (12, 10), (10, 13)], "grey2")
    s.r(11, 15, 12, 18, "W", o=False)
    s.r(19, 15, 20, 18, "W", o=False)
    s.d([(14, 21), (15, 22), (16, 22), (17, 21)], "pink2")


@art("lil")
def _(s):
    potsticker(s, 0, -1)


@art("coin")
def _(s):
    s.r(8, 4, 23, 27, "red")
    s.p([(8, 4), (23, 4), (16, 12)], "red")
    s.e(16, 12.5, 2.5, 2.5, "yellow")
    s.d([(14, 18), (15, 18), (16, 18), (17, 18), (15, 19), (16, 20), (14, 21), (15, 21), (16, 21), (17, 21),
         (15, 22), (16, 23), (14, 24), (17, 24)], "yellow1")


@art("cat")
def _(s):
    s.l(22, 27, 27, 21, "orange", w=2.4)
    s.e(16, 26, 7, 4, "orange")
    s.p([(7, 11), (8, 3), (13, 8)], "orange")
    s.p([(24, 11), (23, 3), (18, 8)], "orange")
    s.e(16, 15, 10, 8, "orange")
    s.d([(9, 6), (9, 7), (10, 7), (22, 6), (22, 7), (21, 7)], "pink2")
    s.d([(16, 7), (16, 8), (16, 9), (13, 8), (13, 9), (19, 8), (19, 9)], "orange0")
    s.e(16, 18.5, 4, 3, "cream2", o=False)
    s.eyes(12, 19, 13, 3)
    s.d([(12, 13), (19, 13)], "green2")
    s.d([(15, 17), (16, 17)], "pink1")
    s.d([(14, 19), (15, 20), (16, 20), (17, 19)], "K")


@art("oyster")
def _(s):
    s.p([(4, 14), (6, 6), (11, 3), (16, 5), (21, 3), (26, 6), (28, 14)], "grey")
    s.p([(7, 14), (8, 8), (12, 6), (16, 8), (20, 6), (24, 8), (25, 14)], "white1", o=False)
    s.d([(10, 9), (10, 10), (16, 10), (16, 11), (22, 9), (22, 10)], "white0")
    s.e(16, 22, 13, 7, "grey")
    s.e(16, 18.5, 9.5, 5, "cream")
    s.eyes(13, 18, 16, 3)
    s.d([(15, 21), (16, 21)], "K")
    s.d([(11, 20), (20, 20)], "pink2")
    s.d([(6, 24), (10, 26), (14, 27), (18, 27), (22, 26), (26, 24)], "grey0")


@art("fish")
def _(s):
    s.p([(20, 16), (29, 7), (26, 16), (29, 25)], "red")
    s.p([(10, 10), (16, 5), (19, 11)], "red")
    s.e(13, 16, 10, 7, "orange")
    s.e(12, 19.5, 6, 2, "yellow2", o=False)
    s.r(6, 12, 9, 15, "W", o=False)
    s.d([(7, 13), (7, 14), (8, 13), (8, 14)], "K")
    s.d([(3, 17), (4, 18)], "red0")
    s.d([(14, 13), (17, 15), (14, 16), (19, 13), (18, 18)], "orange0")
    s.p([(12, 18), (17, 18), (15, 23)], "red")


@art("egg")
def _(s):
    s.l(27, 6, 27, 29, "brown1", w=1)
    s.p([(25, 7), (27, 2), (29, 7)], "grey")
    s.e(15, 16, 8, 11, "brown")
    s.d([(11, 9), (12, 8)], "brown2")
    s.eyes(12, 18, 13, 3)
    s.d([(11, 11), (12, 11), (18, 11), (19, 11)], "K")
    s.d([(14, 19), (15, 19), (16, 19)], "K")
    s.p([(2, 17), (11, 17), (11, 24), (6, 29), (2, 24)], "blue")
    s.d([(6, 19), (6, 20), (6, 21), (6, 22), (6, 23), (6, 24), (4, 21), (5, 21), (7, 21), (8, 21)], "yellow1")


@art("corn")
def _(s):
    s.p([(8, 30), (5, 16), (13, 24)], "green")
    s.p([(23, 30), (26, 16), (18, 24)], "green")
    s.e(16, 14, 6.5, 12, "yellow")
    for j, y in enumerate(range(5, 24, 3)):
        for x in (12, 15, 18):
            xx = x + (1 if j % 2 else 0)
            if (xx, y) in E(16, 14, 5.5, 11):
                s.d([(xx, y)], "yellow0")
    s.r(11, 8, 20, 9, "red1")
    s.d([(21, 9), (22, 10), (23, 11), (22, 8)], "red1")
    s.eyes(13, 18, 12, 3)
    s.d([(14, 17), (15, 18), (16, 18), (17, 17)], "K")
    s.p([(9, 30), (11, 23), (16, 28), (20, 23), (22, 30)], "green")


@art("bomb")
def _(s):
    s.l(19, 9, 22, 4, "brown1", w=2)
    s.e(16, 19, 10, 10, "tan")
    s.d([(23, 2), (24, 3), (22, 3)], "yellow2")
    s.d([(24, 1), (25, 4), (21, 1)], "red1")
    s.d([(9, 21), (22, 22), (16, 27), (11, 26), (21, 14), (20, 25)], "tan0")
    s.eyes(12, 19, 17, 3)
    s.d([(10, 14), (11, 15), (12, 15), (13, 16), (21, 14), (20, 15), (19, 15), (18, 16)], "K")
    s.d([(14, 23), (15, 22), (16, 22), (17, 23)], "K")


@art("dumpling")
def _(s):
    potsticker(s, -5, -6)
    potsticker(s, 4, 3)


@art("sausage")
def _(s):
    s.r(15, 24, 16, 30, "tan1")
    s.e(16, 13, 6.5, 12, "sausage")
    s.d([(12, 6), (13, 5), (19, 20), (20, 19), (18, 22), (19, 21)], "sausage0")
    s.d([(12, 9), (13, 9), (18, 9), (19, 9)], "W")
    s.eyes(13, 18, 11, 2)
    s.d([(11, 16), (12, 15), (13, 15), (14, 15), (15, 16), (16, 16), (17, 15), (18, 15), (19, 15), (20, 16),
         (11, 17), (20, 17)], "W")
    s.d([(15, 18), (16, 18)], "K")


@art("teppan")
def _(s):
    s.p([(2, 29), (4, 20), (6, 24), (8, 18), (10, 29)], "orange")
    s.d([(5, 26), (6, 27), (7, 25), (7, 27)], "yellow2")
    s.r(11, 25, 23, 30, "white")
    s.e(16, 7, 7, 5, "white")
    s.e(17, 19, 6.5, 6.5, "skin")
    s.r(11, 10, 22, 13, "white")
    s.eyes(14, 19, 18, 2)
    s.d([(15, 22), (16, 23), (17, 23), (18, 22)], "K")
    s.d([(17, 27), (17, 29)], "grey1")
    s.l(27, 13, 27, 27, "brown1", w=1)
    s.r(25, 5, 29, 12, "grey")


@art("stick")
def _(s):
    s.r(15, 1, 16, 30, "tan1")
    s.e(16, 7.5, 5.5, 4.5, "red")
    s.e(16, 16, 5.5, 4.5, "red")
    s.e(16, 24.5, 5.5, 4.5, "red")
    s.d([(13, 5), (13, 22), (14, 5), (14, 22)], "W")
    s.r(11, 15, 20, 17, "dark0", o=False)
    s.d([(21, 15), (22, 14), (23, 13), (22, 16), (23, 17)], "dark0")
    s.d([(13, 16), (14, 16), (18, 16), (19, 16)], "W")


@art("mochi")
def _(s):
    s.e(4.5, 18, 3, 3.5, "white")
    s.e(27.5, 18, 3, 3.5, "white")
    s.e(16, 18, 11.5, 11, "white")
    s.e(16, 6, 3, 2.5, "dark")
    s.r(6, 23, 25, 25, "blue")
    s.r(14, 23, 17, 27, "blue")
    s.d([(11, 15), (12, 14), (13, 15), (19, 15), (20, 14), (21, 15)], "K")
    s.d([(8, 18), (9, 18), (22, 18), (23, 18)], "pink2")
    s.d([(15, 19), (16, 20), (17, 19)], "K")


@art("ring")
def _(s):
    s.e(16, 26, 12, 3.5, "red")
    s.r(14, 8, 17, 25, "brown")
    s.e(16, 21, 9.5, 3, "yellow")
    s.r(14, 8, 17, 19, "brown")
    s.e(16, 16, 7.5, 2.6, "blue")
    s.r(14, 8, 17, 14, "brown")
    s.e(16, 7, 4.5, 4.5, "tan")
    s.eyes(14, 17, 6, 2)
    s.d([(15, 9), (16, 9)], "K")


@art("guard")
def _(s):
    s.r(7, 25, 24, 30, "blue")
    s.e(16, 18, 7.5, 7.5, "skin")
    s.e(16, 8.5, 9, 4.5, "blue")
    s.r(8, 11, 23, 12, "dark1")
    s.r(7, 13, 24, 13, "dark0")
    s.d([(15, 7), (16, 7), (15, 8), (16, 8), (15, 9), (16, 9)], "yellow1")
    s.eyes(13, 18, 16, 3)
    s.d([(15, 22), (16, 22), (17, 22)], "K")
    s.d([(8, 25), (9, 25), (22, 25), (23, 25), (16, 26), (16, 27), (16, 28)], "yellow1")
    s.d([(20, 23), (21, 23), (21, 24)], "grey2")


@art("omelet")
def _(s):
    s.e(16, 16, 13, 13, "yellow")
    s.e(11, 10.5, 3.5, 2.5, "yellow2", o=False)
    s.e(21, 21, 3.5, 2.5, "yellow2", o=False)
    s.e(20, 10, 2.2, 1.6, "cream0", o=False)
    s.e(11, 22, 2.2, 1.6, "cream0", o=False)
    s.d([(8, 17), (9, 18), (17, 7), (18, 8), (14, 24), (15, 25), (24, 15), (25, 14), (7, 13)], "green1")
    s.d([(21, 24), (22, 23), (23, 22), (24, 21), (6, 10), (7, 9), (8, 8)], "red1")
    s.eyes(13, 18, 14, 3)
    s.d([(14, 19), (15, 20), (16, 20), (17, 19)], "K")


@art("steak")
def _(s):
    s.l(23, 22, 27, 26, "white", w=3.2)
    s.e(28.5, 25.5, 2.2, 2.2, "white")
    s.e(26.5, 28.5, 2.2, 2.2, "white")
    s.p([(3, 13), (8, 6), (16, 4), (23, 6), (27, 12), (25, 21), (17, 26), (9, 25), (3, 20)], "meat")
    s.p([(3, 13), (8, 6), (10, 8), (6, 14), (6, 20), (9, 25), (3, 20)], "cream")
    s.l(14, 7, 18, 5, "meat0")
    s.l(20, 8, 23, 7, "meat0")
    s.l(9, 22, 11, 24, "meat0")
    s.r(10, 10, 12, 13, "W", o=False)
    s.r(18, 10, 20, 13, "W", o=False)
    s.d([(11, 11), (11, 12), (12, 11), (12, 12), (19, 11), (19, 12), (20, 11), (20, 12)], "K")
    s.e(15.5, 19, 5.5, 3.5, "#3a1018")
    s.d([(11, 17), (13, 17), (15, 17), (17, 17), (19, 17)], "W")
    s.e(15.5, 21, 3, 1.5, "pink1", o=False)


@art("bao")
def _(s):
    s.e(16, 22, 13.5, 6.5, "white")
    s.r(3, 14, 28, 20, "brown")
    s.d([(5, 16), (9, 18), (13, 16), (18, 18), (22, 16), (26, 18)], "brown2")
    s.d([(7, 19), (11, 19), (16, 19), (20, 19), (24, 19)], "yellow2")
    s.r(3, 13, 28, 14, "green")
    s.d([(4, 15), (8, 15), (12, 15), (17, 15), (21, 15), (25, 15), (28, 15)], "green1")
    s.e(16, 9, 13.5, 7.5, "white")
    s.eyes(11, 20, 8, 3)
    s.d([(8, 12), (9, 12), (22, 12), (23, 12)], "pink2")


@art("dragon")
def _(s):
    s.e(16, 25, 10, 5, "white")
    s.p([(14, 6), (16, 1), (18, 6)], "yellow")
    s.e(16, 14, 13, 11, "red")
    s.e(9.5, 8.5, 4.5, 2.5, "white")
    s.e(22.5, 8.5, 4.5, 2.5, "white")
    s.e(10, 13.5, 3.5, 3.5, "W")
    s.e(22, 13.5, 3.5, 3.5, "W")
    s.r(10, 13, 11, 15, "K", o=False)
    s.r(21, 13, 22, 15, "K", o=False)
    s.e(16, 17, 3, 2, "yellow")
    s.r(8, 20, 23, 23, "#3a1018")
    s.d([(9, 20), (11, 20), (13, 20), (18, 20), (20, 20), (22, 20)], "W")
    s.e(16, 23, 3, 1.5, "pink1", o=False)
    s.d([(4, 16), (5, 17), (27, 16), (26, 17), (16, 9), (15, 10), (17, 10)], "yellow1")


@art("bigger")
def _(s):
    s.l(21, 2, 27, 13, "tan1", w=1)
    s.l(24, 2, 29, 12, "tan1", w=1)
    s.e(16, 12, 10.5, 8, "white")
    s.d([(11, 8), (15, 6), (19, 8), (13, 11), (17, 10), (21, 11), (9, 12)], "white0")
    s.p([(3, 15), (28, 15), (24, 27), (7, 27)], "blue")
    s.r(3, 14, 28, 15, "blue2")
    s.r(11, 27, 20, 29, "blue")
    s.d([(8, 19), (9, 20), (10, 19), (13, 20), (14, 21), (15, 20), (18, 21), (19, 20), (20, 21), (23, 19)], "W")
    s.bm(2, 2, [".XX.", "XXXX", "XXXX", ".XX."], "green2")
    s.d([(3, 1), (4, 1), (3, 6), (4, 6), (1, 3), (1, 4), (6, 3), (6, 4)], "green2")


@art("sample")
def _(s):
    s.e(16, 26, 13, 4, "white")
    s.l(7, 7, 7, 18, "brown1")
    s.l(16, 4, 16, 15, "brown1")
    s.l(25, 7, 25, 18, "brown1")
    s.r(4, 17, 10, 23, "cream")
    s.r(13, 14, 19, 21, "sausage")
    s.r(22, 17, 28, 23, "tan")
    s.p([(8, 7), (12, 9), (8, 11)], "red1")
    s.p([(17, 4), (21, 6), (17, 8)], "yellow1")
    s.p([(24, 7), (20, 9), (24, 11)], "blue1")
    s.d([(15, 16), (17, 18), (15, 19)], "sausage2")


@art("sale")
def _(s):
    s.r(9, 20, 13, 28, "dark")
    s.r(3, 13, 6, 19, "dark")
    s.p([(6, 12), (6, 20), (21, 27), (21, 5)], "red")
    s.r(21, 4, 23, 28, "white")
    s.d([(9, 14), (10, 13), (11, 13), (12, 12), (13, 12)], "red2")
    s.l(26, 8, 29, 5, "yellow2", w=1)
    s.l(26, 16, 30, 16, "yellow2", w=1)
    s.l(26, 24, 29, 27, "yellow2", w=1)


@art("takeout")
def _(s):
    for pts in ([(9, 11), (8, 6), (10, 3), (12, 3), (14, 6), (13, 11)], [(18, 11), (17, 6), (19, 3), (21, 3), (23, 6), (22, 11)]):
        for i in range(len(pts) - 1):
            s.l(pts[i][0], pts[i][1], pts[i + 1][0], pts[i + 1][1], "white1")
    s.p([(7, 11), (24, 11), (27, 29), (4, 29)], "white")
    for x in (8, 11, 14, 17, 20, 23):
        s.l(x, 12, x, 28, "red1")
    s.d([(5, 26), (5, 28), (26, 26), (26, 28)], "red1")
    s.r(7, 12, 24, 12, "white0", o=False)


@art("pepper")
def _(s):
    s.e(16, 8, 6.5, 4, "grey")
    s.r(10, 9, 21, 12, "grey")
    s.p([(10, 13), (21, 13), (23, 29), (8, 29)], "white")
    s.d([(14, 6), (16, 5), (18, 6), (16, 7)], "K")
    s.r(12, 17, 19, 25, "dark1", o=False)
    s.d([(14, 19), (14, 20), (14, 21), (14, 22), (14, 23), (15, 19), (16, 19), (17, 20), (16, 21), (15, 21)], "W")
    s.d([(5, 4), (4, 9), (7, 12), (26, 3), (28, 8), (25, 11)], "dark1")


@art("apprentice")
def _(s):
    s.e(6.5, 22, 2.5, 3.5, "yellow")
    s.e(25.5, 22, 2.5, 3.5, "yellow")
    s.e(16, 20, 9.5, 9, "yellow")
    s.e(16, 5.5, 6.5, 4, "white")
    s.r(11, 8, 20, 11, "white")
    s.p([(14, 20), (18, 20), (16, 23)], "orange")
    s.eyes(12, 19, 16, 3)
    s.d([(10, 21), (11, 21), (20, 21), (21, 21)], "pink2")
    s.d([(13, 29), (14, 29), (18, 29), (19, 29)], "orange1")


@art("cutlet")
def _(s):
    s.p([(4, 9), (12, 3), (22, 4), (29, 11), (28, 22), (20, 29), (9, 28), (3, 19)], "tan")
    s.d([(9, 10), (14, 8), (20, 9), (8, 16), (13, 14), (18, 15), (23, 19), (10, 22), (15, 21), (19, 25), (13, 26),
         (24, 23), (6, 19)], "tan0")
    s.d([(11, 7), (17, 6), (7, 13), (16, 12), (21, 16), (12, 19), (17, 23)], "tan2")
    s.d([(10, 13), (17, 19), (22, 24), (14, 17), (8, 23)], "red1")
    s.erase(E(27.5, 7.5, 5.5, 5.5))
    s.e(22, 11.5, 3.5, 3, "yellow")
    s.r(21, 13, 22, 19, "yellow1", o=False)
    s.d([(21, 20), (24, 14), (24, 15)], "yellow1")


@art("chili")
def _(s):
    s.p([(19, 16), (27, 12), (25, 16), (30, 18), (25, 20), (27, 24), (19, 20)], "orange")
    s.e(22.5, 18, 2.5, 1.5, "yellow2", o=False)
    s.p([(11, 8), (20, 8), (23, 14), (22, 21), (18, 27), (12, 30), (14, 24), (10, 19), (9, 13)], "red")
    s.p([(10, 8), (10, 2), (13, 5), (15, 1), (18, 5), (21, 2), (21, 8)], "yellow")
    s.d([(15, 4), (12, 6), (19, 6)], "red1")
    s.eyes(13, 18, 13, 2)
    s.d([(11, 11), (12, 12), (13, 12), (20, 11), (19, 12), (18, 12)], "K")
    s.r(15, 17, 18, 19, "#3a1018", o=False)
    s.d([(11, 20), (12, 22), (14, 26)], "red2")


@art("fryer")
def _(s):
    s.p([(16, 1), (19, 7), (25, 3), (23, 10), (29, 12), (23, 14), (25, 19), (16, 17), (7, 19), (9, 14), (3, 12),
         (9, 10), (7, 3), (13, 7)], "orange")
    s.p([(16, 5), (18, 9), (22, 8), (20, 11), (22, 14), (16, 13), (10, 14), (12, 11), (10, 8), (14, 9)], "yellow")
    s.r(2, 21, 5, 23, "dark")
    s.r(26, 21, 29, 23, "dark")
    s.r(6, 20, 25, 29, "dark")
    s.r(5, 18, 26, 20, "grey")
    s.d([(8, 23), (8, 24), (8, 25), (9, 22)], "dark2")


@art("shaker")
def _(s):
    s.r(13, 2, 18, 6, "grey")
    s.r(11, 6, 20, 11, "grey")
    s.p([(9, 12), (22, 12), (21, 29), (10, 29)], "grey")
    s.r(9, 12, 22, 13, "teal1")
    s.d([(11, 16), (11, 17), (11, 18), (11, 19), (12, 15)], "W")
    s.eyes(13, 18, 18, 3)
    s.r(15, 23, 16, 24, "#3a1018", o=False)
    s.d([(11, 22), (12, 22), (19, 22), (20, 22)], "pink1")
    s.l(4, 9, 6, 13, "W", w=1)
    s.l(27, 9, 25, 13, "W", w=1)
    s.l(3, 17, 5, 20, "W", w=1)
    s.l(28, 17, 26, 20, "W", w=1)


@art("army")
def _(s):
    s.p([(8, 10), (23, 10), (21, 29), (10, 29)], "milk")
    s.r(7, 8, 24, 10, "white")
    s.l(20, 1, 17, 13, "red1", w=2.2, o=True)
    for (x, y) in ((11, 26), (14, 26), (18, 26), (12, 23), (16, 23), (19, 22)):
        s.d([(x, y), (x + 1, y), (x, y + 1), (x + 1, y + 1)], "black0")
    s.d([(10, 13), (10, 14), (10, 15), (10, 16)], "milk2")


@art("sugar")
def _(s):
    s.p([(10, 16), (3, 9), (1, 16), (3, 23)], "pink")
    s.p([(21, 16), (28, 9), (30, 16), (28, 23)], "pink")
    s.e(16, 16, 7.5, 7.5, "pink")
    s.d([(15, 11), (16, 11), (17, 11), (18, 12), (19, 13), (20, 15), (20, 16), (19, 18), (18, 19), (16, 20),
         (15, 20), (13, 19), (12, 17), (12, 15), (13, 14), (15, 14), (16, 14), (17, 15), (17, 16), (16, 17)], "W")
    s.d([(4, 13), (4, 19), (27, 13), (27, 19)], "pink0")
    s.bm(24, 2, [".X.", "XXX", ".X."], "yellow2", o=False)
    s.bm(5, 26, [".X.", "XXX", ".X."], "yellow2", o=False)


@art("bouncer")
def _(s):
    s.e(16, 16, 13, 13, "black")
    s.d([(9, 7), (10, 6), (11, 5), (8, 8)], "grey2")
    s.r(7, 12, 14, 16, "blue")
    s.r(17, 12, 24, 16, "blue")
    s.d([(15, 13), (16, 13)], "K")
    s.d([(8, 13), (9, 13), (18, 13), (19, 13)], "W")
    s.d([(14, 20), (15, 20), (16, 20), (17, 20)], "grey2")
    s.p([(13, 25), (19, 25), (16, 29)], "white")
    s.bm(12, 23, ["X....X", "XX..XX", "XXXXXX", "XX..XX", "X....X"], "red1", o=True)


@art("giant")
def _(s):
    s.r(2, 22, 29, 30, "sugar")
    s.r(7, 3, 24, 23, "sugar")
    s.r(7, 3, 24, 4, "black0", o=False)
    s.d([(9, 5), (9, 6), (13, 5), (18, 5), (18, 6), (18, 7), (22, 5), (22, 6)], "black0")
    s.r(8, 10, 23, 11, "sugar0", o=False)
    s.d([(10, 13), (11, 13), (12, 13), (10, 14), (11, 14), (12, 14), (19, 13), (20, 13), (21, 13), (19, 14),
         (20, 14), (21, 14)], "yellow2")
    s.d([(11, 13), (11, 14), (20, 13), (20, 14)], "orange1")
    s.r(15, 13, 16, 18, "sugar")
    s.r(12, 20, 19, 20, "K", o=False)
    s.d([(4, 25), (5, 26), (26, 25), (25, 26), (12, 26), (19, 27)], "sugar0")
    s.d([(21, 8), (22, 9), (9, 17), (10, 18)], "sugar2")


@art("grandkid")
def _(s):
    s.e(16, 18, 10, 10, "pink")
    s.d([(16, 7), (16, 6), (17, 5), (18, 6), (18, 7)], "K")
    s.r(11, 15, 13, 18, "K", o=False)
    s.r(19, 15, 21, 18, "K", o=False)
    s.d([(11, 15), (12, 15), (19, 15), (20, 15)], "W")
    s.d([(8, 20), (9, 20), (10, 20), (22, 20), (23, 20), (24, 20)], "red2")
    s.e(16, 23, 3, 3, "yellow")
    s.d([(15, 22), (16, 22), (15, 23), (16, 23)], "W")


@art("douhua")
def _(s):
    s.p([(3, 18), (28, 18), (24, 29), (7, 29)], "blue")
    s.e(16, 18, 12, 3.5, "cream")
    s.d([(9, 18), (13, 19), (20, 17), (23, 18)], "tan1")
    s.d([(8, 22), (9, 23), (10, 22), (14, 24), (15, 25), (16, 24), (20, 23), (21, 24), (22, 23)], "W")
    s.bm(10, 3, [".XXX...XXX.",
                 "XXXXX.XXXXX",
                 "XXXXXXXXXXX",
                 "XXXXXXXXXXX",
                 "XXXXXXXXXXX",
                 ".XXXXXXXXX.",
                 "..XXXXXXX..",
                 "...XXXXX...",
                 "....XXX....",
                 ".....X....."], "red")
    s.d([(12, 5), (13, 5), (12, 6)], "W")


@art("nag")
def _(s):
    s.p([(8, 19), (4, 29), (15, 21)], "white")
    s.e(16, 13, 13.5, 9.5, "white", o=False)
    for x in (8, 14, 20):
        s.r(x, 12, x + 2, 14, "purple1", o=False)
    s.d([(21, 5), (23, 5), (22, 6), (21, 7), (23, 7)], "red1")


@art("ginger")
def _(s):
    s.e(7.5, 13, 4, 4, "tan")
    s.e(24, 12, 3.5, 3.5, "tan")
    s.e(16, 8, 4.5, 4.5, "tan")
    s.e(15, 19, 10, 8.5, "tan")
    s.d([(15, 3), (16, 2), (17, 1), (17, 2)], "green1")
    s.d([(9, 23), (10, 24), (11, 25), (14, 10), (15, 11), (16, 11), (17, 10)], "tan0")
    s.eyes(12, 17, 17, 3)
    s.d([(11, 15), (12, 15), (17, 15), (18, 15)], "K")
    s.d([(14, 22), (15, 22)], "K")
    s.p([(20, 18), (29, 18), (29, 24), (25, 29), (20, 24)], "teal")
    s.d([(24, 20), (24, 21), (24, 22), (24, 23), (24, 24), (22, 22), (23, 22), (25, 22), (26, 22)], "W")


@art("cane")
def _(s):
    s.l(5, 27, 25, 4, "tan", w=3.4)
    s.d([(9, 21), (10, 22), (11, 23), (14, 15), (15, 16), (16, 17), (19, 9), (20, 10), (21, 11)], "tan0")
    s.l(21, 21, 27, 15, "W", w=1)
    s.l(18, 26, 26, 23, "W", w=1)
    s.l(3, 13, 8, 6, "W", w=1)
    s.bm(24, 25, ["..X..", "XXXXX", ".XXX.", "XX.XX"], "yellow2", o=False)


@art("hero_chicken")
def _(s):
    s.r(5, 26, 26, 31, "orange")
    s.e(7, 16, 2.5, 4.5, "white")
    s.e(25, 16, 2.5, 4.5, "white")
    s.e(16, 16, 9.5, 10, "skin")
    s.r(7, 9, 24, 11, "white")
    s.d([(15, 9), (16, 9), (15, 10), (16, 10), (15, 11), (16, 11)], "red1")
    s.r(10, 13, 13, 13, "W", o=False)
    s.r(18, 13, 21, 13, "W", o=False)
    s.d([(10, 16), (11, 15), (12, 15), (13, 16), (18, 16), (19, 15), (20, 15), (21, 16)], "K")
    s.d([(15, 18), (16, 18)], "skin0")
    s.bm(10, 19, ["..XXX..XXX..", ".XXXXXXXXXX.", "XXX......XXX"], "white")
    s.d([(15, 22), (16, 22)], "K")
    s.d([(13, 26), (14, 27), (15, 28), (16, 28), (17, 27), (18, 26)], "white2")


@art("hero_boba")
def _(s):
    s.e(16, 18, 12, 13, "hair")
    s.r(6, 27, 25, 31, "pink")
    s.e(16, 18, 7.5, 8.5, "skin")
    s.r(9, 9, 22, 12, "hair1", o=False)
    s.d([(9, 13), (10, 13), (21, 13), (22, 13), (9, 14), (22, 14)], "hair1")
    s.p([(8, 9), (8, 3), (12, 6), (16, 1), (19, 6), (23, 3), (23, 9)], "yellow")
    s.d([(15, 5), (16, 5), (15, 6), (16, 6)], "red1")
    s.d([(10, 7), (21, 7)], "blue1")
    s.eyes(13, 18, 16, 3)
    s.d([(12, 15), (19, 15)], "K")
    s.d([(15, 22), (16, 22)], "red1")
    s.d([(11, 20), (12, 20), (19, 20), (20, 20)], "pink2")
    s.d([(12, 27), (14, 28), (16, 29), (18, 28), (20, 27)], "W")


@art("hero_tofu")
def _(s):
    s.e(16, 4.5, 4.5, 3.5, "grey")
    s.e(16, 14, 11, 10, "grey")
    s.r(5, 27, 26, 31, "green")
    s.e(16, 18, 8.5, 8.5, "skin")
    s.e(12, 17, 3.5, 3.5, "K", o=False)
    s.e(20, 17, 3.5, 3.5, "K", o=False)
    s.e(12, 17, 2.5, 2.5, "#d6ecff", o=False)
    s.e(20, 17, 2.5, 2.5, "#d6ecff", o=False)
    s.d([(15, 16), (16, 16)], "K")
    s.d([(12, 17), (19, 17), (12, 16), (19, 16)], "K")
    s.d([(13, 22), (14, 23), (15, 23), (16, 23), (17, 23), (18, 22)], "K")
    s.d([(9, 21), (22, 21)], "pink1")
    s.d([(14, 27), (15, 28), (16, 28), (17, 27)], "green2")


@art("power_oil")
def _(s):
    s.shape(E(16, 20, 7.5, 7.5) | Pg([(16, 3), (9, 18), (22, 18)]), "yellow")
    s.d([(13, 17), (12, 18), (12, 19), (12, 20), (13, 21)], "W")
    s.e(6, 9, 2.5, 2.5, "yellow")
    s.e(26, 7, 2.5, 2.5, "yellow")
    s.e(27, 22, 2, 2, "orange")
    s.e(4, 24, 2, 2, "orange")


@art("power_bowl")
def _(s):
    s.l(26, 6, 21, 16, "grey", w=2.4)
    s.p([(3, 16), (28, 16), (24, 28), (7, 28)], "red")
    s.e(16, 16, 12, 3, "cream")
    s.r(11, 28, 20, 29, "red")
    s.d([(9, 21), (10, 21), (15, 23), (16, 23), (21, 21), (22, 21)], "yellow1")
    for x in (10, 15, 20):
        s.d([(x, 11), (x + 1, 10), (x, 9), (x + 1, 8), (x, 7), (x + 1, 6)], "W")


# ============================================================ 輸出

def write_png(path, w, h, rows):
    raw = b"".join(b"\x00" + bytes(v for px in row for v in px) for row in rows)

    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)))
        f.write(chunk(b"IDAT", zlib.compress(raw, 9)))
        f.write(chunk(b"IEND", b""))


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    out_dir = os.path.join(here, "..", "art")
    os.makedirs(out_dir, exist_ok=True)
    sprites = {}
    for name, fn in ART.items():
        s = Sprite()
        fn(s)
        s.finish()
        sprites[name] = s
        rows = [[(p if p is not None else (0, 0, 0, 0)) for p in row] for row in s.px]
        write_png(os.path.join(out_dir, name + ".png"), N, N, rows)

    # 總覽圖：每張放大 5 倍，背景用卡面底色
    cols, z, pad = 8, 5, 6
    names = list(sprites)
    cell = N * z + pad * 2
    rows_n = (len(names) + cols - 1) // cols
    bg = hexc("d9d2c4")
    sheet = [[bg] * (cols * cell) for _ in range(rows_n * cell)]
    for i, name in enumerate(names):
        ox, oy = (i % cols) * cell + pad, (i // cols) * cell + pad
        for y in range(N):
            for x in range(N):
                p = sprites[name].px[y][x]
                if p is None:
                    continue
                for dy in range(z):
                    for dx in range(z):
                        sheet[oy + y * z + dy][ox + x * z + dx] = p
    write_png(os.path.join(here, "art_preview.png"), cols * cell, rows_n * cell, sheet)
    print("wrote %d sprites: %s" % (len(names), " ".join(names)))


if __name__ == "__main__":
    main()
