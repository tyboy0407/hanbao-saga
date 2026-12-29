# -*- coding: utf-8 -*-
"""頂級憨包的專屬背景：每一張頂級卡一幅自己的場景。

每個場景畫兩張（art/cardbg/）：
  <卡片代號>.png       52x32，放大兩倍放在卡面的圖框裡（角落照卡片類型切掉：手下、角色是小圓角，法術是橢圓，領域、任務是方的）
  <卡片代號>_wide.png  100x32，放大十倍鋪在牌桌上，登場動畫拿它當舞台

場景函式只拿到一張畫布（寬度可能是 52 或 100），所以東西要靠左、靠右或照寬度重複擺，不要寫死在中間：
卡面上中間那一塊會被角色蓋住，牌桌上中間站的是手下。

用法：
  python tools/gen_cardbg.py                 產生全部
  python tools/gen_cardbg.py --preview 資料夾  另外輸出一張排在一起的檢查圖（卡面版疊上角色、下面是寬版）
新增一張：在 SCENES 加「卡片代號: (場景函式, 卡片類型)」。改完要跑 godot --headless --path . --import。
"""
import math
import os
import random
import sys

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "art", "cardbg")
CW, WW, H = 52, 100, 32


def rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def mix(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


class C:
    """一張畫布。座標用整數像素；顏色用 "rrggbb"。"""

    def __init__(self, w, seed=1):
        self.W, self.H = w, H
        self.im = Image.new("RGB", (w, H), (0, 0, 0))
        self.p = self.im.load()
        self.d = ImageDraw.Draw(self.im)
        self.r = random.Random(seed)
        self.wide = w > CW

    # ---- 位置
    def R(self, x):   # 從右邊數過來
        return self.W - 1 - x

    def both(self, x):   # 左右各一個：回傳 [(x, 方向)]，方向 1 是左邊那個、-1 是右邊鏡射的
        return [(x, 1), (self.W - 1 - x, -1)]

    def cols(self, step, start=0):   # 照寬度重複擺
        return range(start, self.W, step)

    # ---- 基本
    def px(self, x, y, c, a=1.0):
        x, y = int(x), int(y)
        if 0 <= x < self.W and 0 <= y < self.H and a > 0:
            c = rgb(c) if isinstance(c, str) else c
            self.p[x, y] = c if a >= 1 else mix(self.p[x, y], c, a)

    def rect(self, x0, y0, x1, y1, c, a=1.0):
        for y in range(int(min(y0, y1)), int(max(y0, y1)) + 1):
            for x in range(int(min(x0, x1)), int(max(x0, x1)) + 1):
                self.px(x, y, c, a)

    def bands(self, y0, y1, stops, x0=0, x1=None):
        """由上到下的漸層，顏色之間用棋盤格過渡。"""
        x1 = self.W - 1 if x1 is None else x1
        n = len(stops) - 1
        for y in range(y0, y1 + 1):
            f = (y - y0) / max(1, y1 - y0) * n
            i = min(int(f), n - 1) if n > 0 else 0
            fr = f - i
            for x in range(x0, x1 + 1):
                nxt = fr > 0.7 or (fr > 0.35 and (x + y) % 2 == 0)
                self.px(x, y, stops[min(i + 1, n)] if nxt and n > 0 else stops[i])

    def disc(self, cx, cy, r, c, a=1.0):
        for y in range(int(cy - r) - 1, int(cy + r) + 2):
            for x in range(int(cx - r) - 1, int(cx + r) + 2):
                if (x - cx) ** 2 + (y - cy) ** 2 <= r * r + 0.3:
                    self.px(x, y, c, a)

    def ell(self, cx, cy, rx, ry, c, a=1.0):
        for y in range(int(cy - ry) - 1, int(cy + ry) + 2):
            for x in range(int(cx - rx) - 1, int(cx + rx) + 2):
                if ((x - cx) / max(rx, 0.5)) ** 2 + ((y - cy) / max(ry, 0.5)) ** 2 <= 1.05:
                    self.px(x, y, c, a)

    def poly(self, pts, c):
        self.d.polygon([(int(x), int(y)) for x, y in pts], fill=rgb(c))

    def line(self, x0, y0, x1, y1, c, a=1.0):
        n = int(max(abs(x1 - x0), abs(y1 - y0))) + 1
        for i in range(n + 1):
            t = i / max(1, n)
            self.px(round(x0 + (x1 - x0) * t), round(y0 + (y1 - y0) * t), c, a)

    def glow(self, cx, cy, r, c, s=0.6):
        """一團光：往外分三階變淡。"""
        for y in range(int(cy - r), int(cy + r) + 1):
            for x in range(int(cx - r), int(cx + r) + 1):
                d = math.hypot(x - cx, y - cy) / r
                if d < 1:
                    self.px(x, y, c, s * (1.0 if d < 0.34 else 0.6 if d < 0.67 else 0.28))

    def rays(self, cx, cy, c, n=10, a=0.25, rot=0.0, reach=999):
        """從一點放射出去的光芒（一格亮一格暗）。"""
        for y in range(self.H):
            for x in range(self.W):
                d = math.hypot(x - cx, y - cy)
                if d < 1 or d > reach:
                    continue
                ang = (math.atan2(y - cy, x - cx) + rot) / (2 * math.pi) * n
                if int(math.floor(ang)) % 2 == 0:
                    self.px(x, y, c, a)

    def shade(self, y0, y1, c="000000", a=0.3):
        self.rect(0, y0, self.W - 1, y1, c, a)

    def vignette(self, a=0.3, c="000000"):
        for y in range(self.H):
            for x in range(self.W):
                dx = abs(x - (self.W - 1) / 2) / (self.W / 2)
                dy = abs(y - (self.H - 1) / 2) / (self.H / 2)
                d = max(dx ** 3, dy ** 3)
                if d > 0.55:
                    self.px(x, y, c, a * (0.5 if d < 0.8 else 1.0))

    # ---- 常用的景物
    def stars(self, n, y1, c="fff6d0", seed=3):
        r = random.Random(seed + self.W)
        for _ in range(int(n * self.W / CW)):
            self.px(r.randrange(self.W), r.randrange(0, y1), c, r.choice([0.5, 0.8, 1.0]))

    def moon(self, x, y, r, c="fff2c0", halo="fff2c0"):
        self.glow(x, y, r * 2.2, halo, 0.25)
        self.disc(x, y, r, c)
        self.disc(x - r * 0.3, y - r * 0.25, r * 0.22, mix(rgb(c), (190, 170, 120), 0.5))

    def hills(self, base, amp, c, seed=1, step=7):
        r = random.Random(seed)
        ph = r.random() * 6
        for x in range(self.W):
            hgt = amp * (0.55 + 0.45 * math.sin(x / step + ph) * math.cos(x / (step * 2.3) + ph * 2))
            self.rect(x, int(base - hgt), x, self.H - 1, c)

    def peaks(self, base, hgt, c, seed=1, gap=13, snow=None):
        r = random.Random(seed)
        x = -r.randrange(gap)
        while x < self.W + gap:
            hh = hgt * r.uniform(0.6, 1.0)
            w = hh * r.uniform(0.7, 1.0)
            self.poly([(x - w, base), (x, base - hh), (x + w, base)], c)
            if snow:
                self.poly([(x - w * 0.28, base - hh * 0.72), (x, base - hh), (x + w * 0.28, base - hh * 0.72)], snow)
            x += r.randrange(gap - 3, gap + 5)

    def skyline(self, base, c, seed=1, lit=None, hmin=3, hmax=9):
        r = random.Random(seed)
        x = 0
        while x < self.W:
            w = r.randrange(3, 7)
            hh = r.randrange(hmin, hmax)
            self.rect(x, base - hh, x + w - 1, base, c)
            if lit:
                for _ in range(2):
                    self.px(x + r.randrange(w), base - r.randrange(1, hh + 1), lit, 0.9)
            x += w + r.randrange(0, 2)

    def checker(self, y0, y1, c0, c1, size=3, skew=0):
        for y in range(y0, y1 + 1):
            for x in range(self.W):
                self.px(x, y, c0 if ((x + (y - y0) * skew) // size + (y - y0) // 2) % 2 == 0 else c1)

    def planks(self, y0, y1, c0, c1, step=6):
        self.rect(0, y0, self.W - 1, y1, c0)
        for y in range(y0, y1 + 1, 3):
            self.rect(0, y, self.W - 1, y, c1)
        for x in self.cols(step, 2):
            self.rect(x, y0, x, y1, c1, 0.6)

    def bricks(self, y0, y1, c0, c1, bw=5, bh=3):
        self.rect(0, y0, self.W - 1, y1, c0)
        for j, y in enumerate(range(y0, y1 + 1, bh)):
            self.rect(0, y, self.W - 1, y, c1)
            for x in range((j % 2) * (bw // 2), self.W, bw):
                self.rect(x, y, x, min(y1, y + bh - 1), c1)

    def stripes(self, y0, y1, cs, w=3, x0=0, x1=None):
        x1 = self.W - 1 if x1 is None else x1
        for x in range(x0, x1 + 1):
            self.rect(x, y0, x, y1, cs[((x - x0) // w) % len(cs)])

    def bulbs(self, y, step=5, cs=("ffe08a", "ff8a6a", "8ad8ff"), sag=1):
        for i, x in enumerate(self.cols(step, 2)):
            yy = y + (sag if i % 2 else 0)
            self.glow(x, yy, 2.2, cs[i % len(cs)], 0.35)
            self.px(x, yy, cs[i % len(cs)])

    def lantern(self, x, y, c="e23b2e", hi="ffb14a"):
        self.glow(x, y + 2, 4.5, hi, 0.3)
        self.rect(x, y - 1, x, y - 1, "3a2418")
        self.rect(x - 1, y, x + 1, y + 3, c)
        self.rect(x - 2, y + 1, x + 2, y + 2, c)
        self.px(x, y + 1, hi)
        self.px(x, y + 4, "ffd23f")

    def flame(self, x, base, hgt, c0="ff5a1a", c1="ffc83a"):
        for i in range(hgt):
            w = max(0, int((hgt - i) * 0.45 + math.sin(i * 1.3 + x) * 0.8))
            self.rect(x - w, base - i, x + w, base - i, c0)
            if i < hgt * 0.6 and w > 1:
                self.rect(x - w // 2, base - i, x + w // 2, base - i, c1)

    def puff(self, x, y, r, c="ffffff", a=0.5):
        self.disc(x, y, r, c, a)
        self.disc(x + r, y + 1, r * 0.7, c, a)
        self.disc(x - r, y + 1, r * 0.6, c, a)

    def person(self, x, base, hgt, c):
        self.rect(x - 1, base - hgt + 2, x + 1, base, c)
        self.disc(x, base - hgt + 1, 1.2, c)

    def flag_row(self, y, cs, step=4, drop=3):
        self.rect(0, y, self.W - 1, y, "3a2418", 0.7)
        for i, x in enumerate(self.cols(step, 1)):
            c = cs[i % len(cs)]
            self.rect(x, y + 1, x + 2, y + 1, c)
            self.rect(x, y + 2, x + 1, y + 2, c) if drop > 2 else None
            self.px(x + 1, y + drop, c)


# ============================================================ 場景（一張卡一個）

def s_generic(c):   # 還沒有專屬背景的頂級卡：金光
    c.bands(0, 31, ["5a2a12", "8a4a16", "c8861e", "f2c84a"])
    c.rays(c.W / 2, 34, "fff0a8", 14, 0.28)
    c.vignette(0.35, "2a1206")


def s_fortune(c):   # 財神爺：紅牆金光的財神廟，兩邊堆著金元寶，掛著紅燈籠
    c.bands(0, 22, ["7a1418", "a81e1c", "c8321e"])
    c.rays(c.W / 2, 30, "ffd84a", 16, 0.22)
    c.planks(23, 31, "8a2a16", "5e1a10", 7)
    for x in c.cols(10, 1):   # 牆上的金色回紋
        c.rect(x, 12, x + 5, 12, "f2b838", 0.7)
        c.rect(x, 12, x, 15, "f2b838", 0.7)
    for x, s in c.both(5):
        c.lantern(x, 2)
        for i, (dx, dy) in enumerate([(-3, 0), (2, 0), (-1, -3), (5, -1)]):   # 金元寶
            c.ell(x + dx * s, 28 + dy, 2.4, 1.4, "f2b838")
            c.rect(x + dx * s - 1, 26 + dy, x + dx * s + 1, 26 + dy, "ffe890")
    for x in c.cols(6, 3):
        c.px(x, 30, "ffe890")
    c.vignette(0.22, "3a0608")


def s_chef(c):   # 千歲宴總舖師：辦桌的紅白藍帆布棚，一桌一桌的紅圓桌
    c.bands(0, 20, ["2a2148", "4a2a5a", "7a3a52"])
    c.stripes(0, 5, ["d9362e", "f4efe2", "2f5fb0", "f4efe2"], 3)
    for x in c.cols(6, 0):
        c.disc(x + 1, 6, 1.6, ["d9362e", "f4efe2", "2f5fb0", "f4efe2"][(x // 3) % 4])
    c.bulbs(9, 6, ("ffe08a",))
    c.planks(21, 31, "6a4a3a", "4a3226", 8)
    for x in (list(c.cols(22, 6)) if c.wide else [5, c.R(5)]):
        c.ell(x, 24, 6, 2.5, "c8281e")
        c.ell(x, 23, 6, 2.2, "e8443a")
        c.rect(x - 4, 25, x + 4, 29, "a81e1c")
        c.rect(x - 1, 22, x + 1, 22, "f4efe2")
        c.px(x - 3, 22, "ffd23f")
        c.px(x + 3, 23, "9be38a")
    c.vignette(0.2)


def s_snake(c):   # 老蛇王：暗巷裡的綠色霓虹，架子上一甕一甕的蛇酒
    c.bands(0, 31, ["0e1a16", "12261e", "1a3426"])
    c.bricks(0, 20, "17302a", "0e201c", 6, 3)
    c.glow(c.W / 2, 6, 16, "39e58a", 0.22)
    c.planks(21, 31, "1e2a22", "121a16", 6)
    for x in c.cols(16, 2) if c.wide else [2, c.R(8)]:
        for sy in (8, 15):
            c.rect(x, sy + 4, x + 6, sy + 4, "5a3a22")
            for jx in (x, x + 4):
                c.rect(jx, sy, jx + 2, sy + 3, "7ac89a", 0.75)
                c.rect(jx, sy, jx + 2, sy, "c8a05a")
                c.px(jx + 1, sy + 2, "d94a3a")
    for x, s in c.both(1):
        c.lantern(x + 10 * s if c.wide else x + 1 * s, 0, "c8281e", "ff6a4a")
    c.line(0, 29, c.W - 1, 27, "39e58a", 0.18)
    c.vignette(0.35)


def s_captain(c):   # 老機長：黃昏的跑道，兩排跑道燈往遠方收，旁邊是塔台
    c.bands(0, 17, ["2a2a6a", "6a3a7a", "d8643a", "f8b84a"])
    c.disc(c.W / 2, 17, 5, "ffe89a")
    c.bands(18, 31, ["3a3448", "2a2638"])
    m = c.W / 2
    for i in range(7):   # 跑道往前收
        y = 19 + i * 2
        half = 2 + i * (c.W / 16)
        c.px(m - half, y, "ffd23f")
        c.px(m + half, y, "ffd23f")
        if i % 2 == 0:
            c.rect(m - 0.5, y, m + 0.5, y, "f4efe2")
    for x, s in c.both(4):
        c.rect(x - 1, 9, x + 1, 18, "4a4460")   # 塔台
        c.rect(x - 3, 6, x + 3, 9, "5a5474")
        c.rect(x - 2, 7, x + 2, 8, "8ad8ff")
        c.px(x, 4, "ff4a4a")
        c.rect(x, 5, x, 5, "4a4460")
    for x in c.cols(17, 9):
        c.puff(x, 5 + (x % 3), 2, "ffd0b0", 0.35)
    c.vignette(0.2)


def s_prez(c):   # 萬年社長：社團教室，黑板、獎狀和排好的課桌
    c.bands(0, 20, ["e8d8b0", "dcc89a"])
    for x0, x1 in ([(2, c.W - 3)] if not c.wide else [(4, 44), (56, 96)]):
        c.rect(x0, 2, x1, 14, "6a4a2a")
        c.rect(x0 + 1, 3, x1 - 1, 13, "2f5a44")
        for i in range(x0 + 3, x1 - 2, 5):
            c.rect(i, 5 + (i % 3), i + 2, 5 + (i % 3), "f4efe2", 0.8)
            c.rect(i, 9 + (i % 2), i + 3, 9 + (i % 2), "f4efe2", 0.5)
        c.rect(x0 + 2, 14, x0 + 4, 14, "f4efe2")
    c.planks(21, 31, "b88a5a", "8a6238", 7)
    for x in c.cols(13, 1) if c.wide else [1, c.R(8)]:
        c.rect(x, 23, x + 7, 24, "d8a868")
        c.rect(x, 25, x, 29, "6a4a2a")
        c.rect(x + 7, 25, x + 7, 29, "6a4a2a")
        c.rect(x + 2, 21, x + 4, 22, "f4efe2")
    c.rect(0, 16, c.W - 1, 16, "b89a6a")
    c.vignette(0.18, "3a2a10")


def s_granny(c):   # 守甕阿婆：客家三合院的紅磚牆，一排一排的老甕，竹篩上曬著菜脯
    c.bands(0, 8, ["f0a45a", "f8c878"])
    c.bricks(9, 20, "b8482e", "8a3220", 6, 3)
    c.stripes(6, 8, ["7a4a3a", "5e382c"], 2)
    c.bands(21, 31, ["c8a070", "a88456"])
    for x in c.cols(9, 1) if c.wide else [1, 8, c.R(8), c.R(1)]:
        c.ell(x + 3, 25, 3.4, 4, "6a3a22")
        c.ell(x + 3, 25, 2.2, 3, "8a5230")
        c.rect(x + 1, 20, x + 5, 21, "a8322d")
        c.px(x + 2, 24, "c88a5a")
    for x, s in c.both(6):
        c.ell(x + (22 if c.wide else 0) * s, 13, 4, 2, "e8c87a")
        c.ell(x + (22 if c.wide else 0) * s, 13, 3, 1.2, "f8e8b0")
    c.vignette(0.2, "3a1a08")


def s_mifen(c):   # 米粉當家：新竹的風，竹架上一片一片曬著的米粉被吹得飄起來
    c.bands(0, 19, ["6ab8e8", "a8dcf4", "e4f4fa"])
    for x in c.cols(19, 5):
        c.puff(x, 4 + (x % 4), 2.4, "ffffff", 0.7)
    c.hills(20, 5, "8ac86a", 3, 9)
    c.bands(22, 31, ["c8b070", "a8905a"])
    for x in c.cols(12, 1) if c.wide else [1, c.R(9)]:
        c.rect(x, 12, x, 25, "8a6238")
        c.rect(x + 8, 12, x + 8, 25, "8a6238")
        for yy in (13, 18):
            c.rect(x, yy, x + 8, yy, "6a4a2a")
            for i in range(1, 8):
                c.rect(x + i, yy + 1, x + i, yy + 3 + (i % 2), "fbf6e4")
    for i, y in enumerate((7, 11, 16)):   # 風
        x0 = (i * 17) % c.W
        for k in range(c.W // 3):
            c.px((x0 + k) % c.W, y + int(math.sin(k / 2.0) * 1.2), "ffffff", 0.75)
    c.vignette(0.12, "2a4a6a")


def s_sergeant(c):   # 米干老班長：眷村的紅門和竹籬笆，門口的大鍋冒著熱氣
    c.bands(0, 6, ["8ac8f0", "c8e4f4"])
    c.stripes(5, 7, ["5a6a5a", "48584a"], 2)
    c.rect(0, 8, c.W - 1, 20, "e8e0c8")
    c.rect(0, 16, c.W - 1, 20, "6a9a6a")
    for x in c.cols(25, 3) if c.wide else [2, c.R(8)]:
        c.rect(x, 9, x + 6, 20, "b8281e")
        c.rect(x + 3, 9, x + 3, 20, "7a1a14")
        c.px(x + 2, 15, "ffd23f")
        c.px(x + 4, 15, "ffd23f")
        c.rect(x - 1, 8, x + 7, 8, "ffd23f")
    c.flag_row(8, ["d9362e", "2f5fb0", "f4efe2"], 4)
    c.bands(21, 31, ["b8a888", "988868"])
    for x, s in c.both(6):
        xx = x + (30 if c.wide else 0) * s
        c.ell(xx, 26, 4, 2.4, "3a3a44")
        c.rect(xx - 3, 24, xx + 3, 24, "f8e8c0")
        c.puff(xx, 20, 1.8, "ffffff", 0.6)
        c.puff(xx + s, 16, 1.4, "ffffff", 0.4)
    c.vignette(0.15)


def s_chief(c):   # 夜市會長：整條夜市往遠方延伸，兩邊都是亮著燈的攤位
    c.bands(0, 14, ["160f34", "2a1a52", "5a2a5e"])
    c.stars(10, 9)
    m = c.W / 2
    c.glow(m, 17, 12, "ffb14a", 0.3)
    c.bands(18, 31, ["4a3248", "2a2038"])
    n = 6 if c.wide else 3
    for i in range(n):   # 兩排攤位，越遠越小
        f = i / n
        w = int((c.W / 2 - 3) / n)
        hgt = int(13 - 8 * f)
        for s in (1, -1):
            x0 = int(m - s * (c.W / 2 - i * w))
            x1 = x0 + s * (w - 1)
            top = 19 - hgt
            awn = ["d94a3a", "3a8a9a", "e2a03a", "8a5ac8"][(i + (0 if s > 0 else 2)) % 4]
            c.rect(x0, top, x1, top + 2, awn)
            c.rect(x0, top + 3, x1, 18 + int(6 * (1 - f)), "3a2a2e")
            c.rect(min(x0, x1) + 1, top + 3, max(x0, x1) - 1, top + 5, "ffd98a")
    c.bulbs(3, 5)
    for x in c.cols(7, 3):
        c.person(x, 30 - (x % 3), 4, "1a1228")
    c.vignette(0.25)


def s_ferry(c):   # 擺渡人：碧潭的夜，吊橋、遠山和水面上的月光
    c.bands(0, 15, ["0e1a3a", "1a3458", "2a5a78"])
    c.stars(12, 10)
    c.moon(c.R(8) if not c.wide else c.W * 0.72, 5, 3)
    c.hills(16, 7, "163a4a", 5, 8)
    c.hills(17, 4, "0e2a38", 9, 5)
    c.bands(17, 31, ["1a5a6a", "144858", "0e3444"])
    for x, s in c.both(3):   # 吊橋的橋塔
        c.rect(x, 6, x, 17, "c8483a")
        c.rect(x + s, 6, x + s, 17, "8a2a22")
    for x in range(4, c.W - 4):
        f = (x - 3) / (c.W - 7)
        c.px(x, 7 + int(18 * (f - 0.5) ** 2 * 1.6), "c8483a")
        if x % 3 == 0:
            c.rect(x, 8 + int(18 * (f - 0.5) ** 2 * 1.6), x, 12, "c8483a", 0.5)
    c.rect(3, 13, c.W - 4, 13, "8a2a22")
    mx = c.R(8) if not c.wide else int(c.W * 0.72)
    for y in range(19, 31, 2):
        c.rect(mx - 2 + (y % 3), y, mx + 2 - (y % 2), y, "fff2c0", 0.55)
    for x in c.cols(9, 2):
        c.rect(x, 22 + (x % 5) * 2, x + 2, 22 + (x % 5) * 2, "4a9aa8", 0.6)
    c.vignette(0.25)


def s_grandpa(c):   # 米粉湯阿公：老店裡的白磁磚牆、手寫價目表和冒煙的大湯鍋
    c.rect(0, 0, c.W - 1, 20, "e8e4d4")
    for x in c.cols(4, 0):
        c.rect(x, 0, x, 20, "c8c4b0")
    for y in (4, 9, 14, 19):
        c.rect(0, y, c.W - 1, y, "c8c4b0")
    c.rect(0, 0, c.W - 1, 1, "6a4a2a")
    for x in c.cols(15, 2) if c.wide else [1, c.R(9)]:
        c.rect(x, 3, x + 8, 9, "8a2a22")
        c.rect(x + 1, 4, x + 7, 8, "f8e8c0")
        for yy in (5, 7):
            c.rect(x + 2, yy, x + 6, yy, "6a4a2a")
    for x in c.cols(11, 5):
        c.glow(x, 2, 3.5, "ffe08a", 0.4)
        c.px(x, 2, "fff6c8")
    c.planks(21, 31, "a87a4a", "7a5632", 8)
    for x, s in c.both(5):
        xx = x + (24 if c.wide else 0) * s
        c.rect(xx - 4, 22, xx + 4, 27, "a8a8b0")
        c.rect(xx - 5, 21, xx + 5, 21, "d8d8e0")
        c.rect(xx - 3, 28, xx + 3, 29, "5a5a64")
        c.puff(xx, 17, 2.2, "ffffff", 0.65)
        c.puff(xx - s, 12, 1.6, "ffffff", 0.45)
    c.vignette(0.15, "3a2a10")


def s_inferno(c):   # 地獄辣雞排王：火山、岩漿和兩邊的火牆
    c.bands(0, 18, ["1a0408", "4a0c0c", "a8200e", "e8581a"])
    c.peaks(21, 13, "2a0a0c", 4, 15)
    c.glow(c.W / 2, 20, 12, "ffb03a", 0.3)
    c.bands(21, 31, ["f8a82a", "e8581a", "a8200e"])
    for x in c.cols(7, 1):
        c.rect(x, 23 + (x % 4) * 2, x + 3, 23 + (x % 4) * 2, "ffe06a", 0.8)
        c.rect(x + 2, 27 + (x % 3), x + 4, 27 + (x % 3), "3a0a0a", 0.6)
    for x in (list(c.cols(9, 2)) if c.wide else [1, 5, 9, c.R(9), c.R(5), c.R(1)]):
        if c.wide and c.W * 0.3 < x < c.W * 0.7:
            continue
        c.flame(x, 31, 9 + (x * 7) % 7)
    for i in range(int(10 * c.W / CW)):
        c.px(c.r.randrange(c.W), c.r.randrange(2, 20), "ffb03a", 0.8)
    c.vignette(0.3, "1a0204")


def s_flood(c):   # 千珠齊發：奶茶的大浪捲起來，珍珠滿天飛
    c.bands(0, 31, ["f4dcb4", "e4bc84", "c8945a", "a8703a"])
    for x in range(c.W):
        top = 15 + int(5 * math.sin(x / 5.0) + 2 * math.sin(x / 2.3))
        c.rect(x, top, x, 31, "b87a44")
        c.rect(x, top, x, top + 1, "fbf0d8")
        if top + 5 < 31:
            c.rect(x, top + 6 + (x % 3), x, 31, "9a6032")
    for x, s in c.both(6):   # 兩邊捲起來的浪頭
        for k in range(9):
            ang = math.pi * (0.9 + k * 0.14)
            c.disc(x + math.cos(ang) * 5 * s, 9 - math.sin(ang) * 5, 1.5, "b87a44")
            c.px(x + math.cos(ang) * 6 * s, 9 - math.sin(ang) * 6, "fbf0d8")
    for i in range(int(16 * c.W / CW)):
        x, y = c.r.randrange(c.W), c.r.randrange(1, 28)
        c.disc(x, y, 1.3, "2a1810")
        c.px(x, y - 1, "8a6a5a")
    c.vignette(0.15, "4a2a10")


def s_sage(c):   # 豆花宗師：雲霧裡一層一層的遠山，兩旁是竹子
    c.bands(0, 31, ["f4ecd8", "e8e0c8", "d4d8c0"])
    c.disc(c.W * 0.7, 7, 4, "f8b89a")
    c.hills(15, 8, "b8c8b0", 2, 9)
    c.rect(0, 16, c.W - 1, 17, "f4ecd8", 0.7)
    c.hills(21, 8, "8aa890", 6, 7)
    c.rect(0, 22, c.W - 1, 23, "f4ecd8", 0.6)
    c.hills(27, 6, "5a8068", 8, 6)
    for x in (list(c.cols(13, 2)) if c.wide else [2, 6, c.R(6), c.R(2)]):
        if c.wide and c.W * 0.32 < x < c.W * 0.68:
            continue
        c.rect(x, 0, x, 31, "4a7a4a")
        for y in range(3 + x % 4, 31, 6):
            c.rect(x, y, x, y, "2f5a34")
            c.line(x + 1, y - 1, x + 4, y - 3, "6a9a5a")
            c.line(x - 1, y + 2, x - 3, y, "6a9a5a")
    c.vignette(0.12, "5a6a4a")


def s_icelord(c):   # 八寶冰大帝：冰宮，冰柱、極光和飄雪
    c.bands(0, 20, ["0e1a4a", "1a3a7a", "3a7ab8", "8ad0e8"])
    for x in range(c.W):   # 極光
        y = 5 + int(3 * math.sin(x / 6.0))
        c.rect(x, y, x, y + 3, "7af0c8", 0.3)
        c.px(x, y, "c8fff0", 0.5)
    c.peaks(21, 12, "5aa8d8", 5, 12, "e8f8ff")
    c.bands(21, 31, ["c8ecf8", "8ac8e8"])
    for x in c.cols(6, 1):
        c.rect(x, 24 + (x % 4), x + 2, 24 + (x % 4), "ffffff", 0.7)
    for x, s in c.both(3):   # 冰晶柱
        for k, hh in enumerate((16, 11, 7)):
            xx = x + k * 3 * s
            c.poly([(xx - 2, 31), (xx, 31 - hh), (xx + 2, 31)], "a8e4f8")
            c.line(xx, 31 - hh, xx, 31, "ffffff")
    for x in c.cols(5, 2):
        c.px(x, 0, "e8f8ff")
        c.rect(x, 0, x, 1 + (x % 3), "c8ecf8")
    c.stars(14, 22, "ffffff", 8)
    c.vignette(0.2, "0a1438")


def s_koi(c):   # 黃金錦鯉王：池底往上看，荷葉、透下來的光和池底的金幣
    c.bands(0, 31, ["7ae0d0", "3ab0b8", "1a7a98", "0e4a70"])
    for x in c.cols(16, 4):   # 光柱
        for y in range(0, 26):
            c.rect(x + y // 4, y, x + y // 4 + 3, y, "e8fff0", 0.16)
    for x in (list(c.cols(14, 1)) if c.wide else [3, c.R(4)]):
        c.ell(x + 2, 1, 5, 1.6, "3a8a4a")
        c.rect(x + 2, 1, x + 4, 1, "2a6a3a")
        c.px(x + 6, 0, "f8a8c8")
    c.bands(27, 31, ["c8b070", "a8905a"])
    for x in c.cols(5, 1):
        c.ell(x + 1, 29 + (x % 2), 1.5, 0.8, "f2b838")
        c.px(x + 1, 28 + (x % 2), "ffe890")
    for x, s in c.both(4):   # 水草
        for k in range(3):
            xx = x + k * 2 * s
            for y in range(27, 14 + k * 3, -1):
                c.px(xx + int(math.sin(y / 2.0 + k) * 1.2), y, "2f9a5a")
    for i in range(int(12 * c.W / CW)):
        x, y = c.r.randrange(c.W), c.r.randrange(3, 26)
        c.px(x, y, "e8fff0", 0.8)
        c.px(x + 1, y - 2, "e8fff0", 0.4)
    c.vignette(0.22, "06243a")


def s_wokking(c):   # 鑊氣之王：快炒店的廚房，爐火竄得老高，上面掛著鍋子和杓子
    c.bands(0, 20, ["1a1418", "2a1c1c", "4a2418"])
    c.rect(0, 0, c.W - 1, 3, "5a5a64")
    c.rect(0, 4, c.W - 1, 4, "3a3a44")
    for x in c.cols(8, 2):
        c.rect(x, 5, x, 6, "8a8a94")
        if (x // 8) % 2 == 0:
            c.disc(x, 9, 2.2, "2a2a30")
            c.px(x - 1, 8, "6a6a74")
        else:
            c.rect(x, 7, x, 11, "8a8a94")
            c.disc(x, 12, 1.2, "8a8a94")
    c.bands(21, 31, ["4a4a54", "2a2a32"])
    for x, s in c.both(6):
        xx = x + (22 if c.wide else 0) * s
        c.glow(xx, 22, 9, "ff8a2a", 0.35)
        c.flame(xx - 3, 24, 9)
        c.flame(xx, 24, 14)
        c.flame(xx + 3, 24, 8)
        c.rect(xx - 5, 25, xx + 5, 26, "1a1a20")
    for i in range(int(10 * c.W / CW)):
        c.px(c.r.randrange(c.W), c.r.randrange(5, 20), "ffc83a", 0.8)
    c.vignette(0.3)


def s_roach(c):   # 蟑螂帝王：下水道，磚牆、水管、滴下來的綠色黏液，人孔蓋透下來一道光
    c.bricks(0, 22, "2a3028", "1a201a", 6, 3)
    c.shade(0, 22, "0a1410", 0.25)
    m = c.W / 2
    for y in range(0, 24):   # 人孔蓋的光
        c.rect(m - 3 - y // 3, y, m + 3 + y // 3, y, "c8f0a0", 0.14)
    c.bands(23, 31, ["3a5a3a", "22402a"])
    for x in c.cols(7, 2):
        c.rect(x, 25 + (x % 3) * 2, x + 3, 25 + (x % 3) * 2, "7ac86a", 0.6)
    for x, s in c.both(2):
        c.rect(x, 0, x + s, 22, "5a5a50")
        c.rect(x - 1, 9, x + 2 * s if s > 0 else x + 1, 10, "7a7a6a")
        c.rect(x, 6, x + 7 * s, 7, "5a5a50")
        c.rect(x + 7 * s, 6, x + 7 * s, 11, "5a5a50")
        for k in range(5):
            c.px(x + 7 * s, 12 + k, "8af06a", 0.9 - k * 0.15)
    for x in c.cols(9, 5):
        c.rect(x, 0, x, 2 + (x % 4), "6ad85a")
        c.px(x, 3 + (x % 4), "a8f08a")
    c.vignette(0.38)


def s_idol(c):   # 雞排妹：粉紅色的舞台，聚光燈、布幕和愛心
    c.bands(0, 22, ["5a1a5a", "a83a8a", "f07ab0", "ffb8d0"])
    m = c.W / 2
    for sx, tx in ((2, m - 4), (c.W - 3, m + 4), (m, m)):   # 聚光燈
        for y in range(0, 23):
            xx = sx + (tx - sx) * y / 22
            c.rect(xx - 1 - y // 6, y, xx + 1 + y // 6, y, "fff0f8", 0.16)
    c.bands(23, 31, ["c84a8a", "8a2a6a"])
    c.rect(0, 23, c.W - 1, 23, "ffe0f0")
    for x in c.cols(4, 1):
        c.px(x, 24, "fff6a8")
    for x, s in c.both(0):   # 布幕
        for k in range(8):
            c.rect(x + k * s, 0, x + k * s, 22 - k * 2, "d92a5a" if k % 2 == 0 else "a81e48")
        c.rect(x, 0, x + 9 * s, 1, "ffd23f")
    for i in range(int(9 * c.W / CW)):   # 愛心
        x, y = c.r.randrange(4, c.W - 4), c.r.randrange(2, 21)
        c.px(x - 1, y, "ffffff", 0.85)
        c.px(x + 1, y, "ffffff", 0.85)
        c.px(x, y + 1, "ffffff", 0.85)
    c.vignette(0.18, "3a0a3a")


def s_thirty(c):   # 我的豆花30塊：放學的校門口，夕陽、圍牆，地上翻倒的那一碗
    c.bands(0, 16, ["f07a4a", "f8a85a", "fcd88a"])
    c.disc(c.W * 0.3, 14, 5, "fff0b0")
    c.skyline(17, "c8684a", 4, None, 2, 6)
    c.rect(0, 17, c.W - 1, 21, "d8c8a8")
    for x in c.cols(5, 0):
        c.rect(x, 17, x, 21, "b8a888")
    c.rect(0, 16, c.W - 1, 16, "8a5a3a")
    c.bands(22, 31, ["8a8490", "6a6474"])
    for x in c.cols(8, 3):
        c.rect(x, 26, x + 3, 26, "f4efe2", 0.7)
    for x, s in c.both(6):
        xx = x + (20 if c.wide else 0) * s
        c.ell(xx, 28, 5, 1.8, "fbf6e4")
        c.ell(xx - 2 * s, 29, 3, 1, "fbf6e4")
        c.rect(xx + 2 * s, 25, xx + 5 * s, 27, "e8e0d0")
        c.rect(xx + 2 * s, 25, xx + 5 * s, 25, "c8281e")
        c.px(xx - 1, 28, "c8944a")
    for x, s in c.both(1):
        c.rect(x, 5, x, 21, "5a4a44")
        c.rect(x, 5, x + 2 * s, 5, "5a4a44")
        c.px(x + 2 * s, 6, "fff6c8")
    c.vignette(0.18, "4a1a0a")


def s_twins(c):   # 雙粉兄弟：手搖飲料店的吧台，後面一整面的杯子和兩大桶粉圓
    c.bands(0, 20, ["f4e4c8", "ecd4a8"])
    c.stripes(0, 3, ["e8643a", "fbf6e4"], 3)
    for x in c.cols(6, 0):
        c.disc(x + 1, 4, 1.6, "e8643a" if (x // 3) % 2 == 0 else "fbf6e4")
    for sy in (9, 15):
        c.rect(0, sy + 4, c.W - 1, sy + 4, "a8703a")
        for x in c.cols(4, 1):
            col = ["c8945a", "f8b8c8", "9be38a", "e8c87a"][(x // 4 + sy) % 4]
            c.rect(x, sy + 1, x + 1, sy + 3, col)
            c.rect(x, sy, x + 1, sy, "fbf6e4")
    c.rect(0, 21, c.W - 1, 23, "8a5a2a")
    c.bands(24, 31, ["e8a868", "c8844a"])
    for x, s in c.both(5):
        xx = x + (18 if c.wide else 0) * s
        c.rect(xx - 4, 14, xx + 4, 22, "d8f0f4", 0.85)
        c.rect(xx - 4, 17, xx + 4, 22, "3a2418" if s > 0 else "8a5a3a")
        c.rect(xx - 5, 13, xx + 5, 13, "8a8a94")
        for k in range(4):
            c.px(xx - 3 + k * 2, 18 + k % 2, "6a4a3a" if s > 0 else "c8a07a")
    c.vignette(0.15, "4a2a10")


def s_monkey(c):   # 刨冰吱吱猴王：一座一座淋了糖漿的刨冰雪山，山腳下冒著溫泉的熱氣
    c.bands(0, 19, ["8ac8f0", "b8e0f8", "e8f6fc"])
    r = random.Random(11)
    x = -3
    i = 0
    while x < c.W + 8:
        hh = r.randrange(10, 17)
        w = hh * 0.75
        c.poly([(x - w, 23), (x, 23 - hh), (x + w, 23)], "f4fbff")
        syrup = ["e84a5a", "f2b838", "5ac86a", "8a5ac8"][i % 4]
        c.poly([(x - w * 0.45, 23 - hh * 0.55), (x, 23 - hh), (x + w * 0.45, 23 - hh * 0.55)], syrup)
        for k in (-2, 1):
            c.rect(x + k, 23 - int(hh * 0.55), x + k, 23 - int(hh * 0.55) + 2, syrup)
        c.px(x, 22 - hh, "d92a3a")
        x += r.randrange(11, 16)
        i += 1
    c.bands(23, 31, ["e8f6fc", "b8e0f8"])
    for x, s in c.both(6):
        xx = x + (18 if c.wide else 0) * s
        c.ell(xx, 28, 6, 2, "7ac8d8")
        c.ell(xx, 28, 4, 1.2, "a8e4ec")
        c.puff(xx, 23, 2, "ffffff", 0.7)
        c.puff(xx + s, 19, 1.5, "ffffff", 0.5)
    c.stars(10, 30, "ffffff", 12)
    c.vignette(0.12, "2a5a8a")


def s_scoop(c):   # 海底撈：深海的海底，珊瑚、海草，一張網子從上面垂下來
    c.bands(0, 31, ["1a6a9a", "0e4a7a", "0a2a58", "081a3a"])
    for x in c.cols(15, 3):
        for y in range(0, 22):
            c.rect(x + y // 3, y, x + y // 3 + 2, y, "8ad8f0", 0.13)
    for x in c.cols(4, 0):   # 網子
        for y in range(0, 7):
            if (x // 4 + y) % 2 == 0:
                c.px(x + (y % 2) * 2, y, "e8c87a", 0.75)
    c.rect(0, 7, c.W - 1, 7, "e8c87a", 0.5)
    c.hills(30, 4, "c8b070", 2, 5)
    for x, s in c.both(4):
        for k, col in enumerate(("e84a6a", "f08a4a")):   # 珊瑚
            xx = x + k * 5 * s
            c.rect(xx, 21, xx, 29, col)
            c.rect(xx - 2, 23, xx - 2, 26, col)
            c.rect(xx + 2, 22, xx + 2, 25, col)
            c.rect(xx - 2, 26, xx + 2, 26, col)
        for y in range(29, 15, -1):
            c.px(x - 3 * s + int(math.sin(y / 2.0) * 1.3), y, "2f9a5a")
    for i in range(int(12 * c.W / CW)):
        x, y = c.r.randrange(c.W), c.r.randrange(8, 27)
        c.px(x, y, "c8f0ff", 0.8)
    c.vignette(0.28, "020a1e")


def s_steam(c):   # 熱氣沖天：疊得高高的蒸籠，白煙一路衝上天
    c.bands(0, 31, ["f8c060", "f09a48", "d8643a", "8a3222"])
    for x in (list(c.cols(12, 4)) if c.wide else [4, 10, c.R(10), c.R(4)]):
        for y in range(31, -1, -3):
            c.puff(x + int(math.sin(y / 4.0 + x) * 2), y, 2.2, "fff6e4", 0.45)
    for x, s in c.both(5):
        xx = x + (26 if c.wide else 0) * s
        for k in range(4):
            y = 28 - k * 4
            c.rect(xx - 5, y, xx + 5, y + 3, "d8a868")
            c.rect(xx - 5, y, xx + 5, y, "8a5a2a")
            c.rect(xx - 5, y + 2, xx + 5, y + 2, "b8864a")
        c.ell(xx, 12, 5, 1.6, "e8c080")
    c.vignette(0.2, "3a1206")


def s_luckycat(c):   # 夜市招財貓神：神桌、金色的光圈、香爐和供品
    c.bands(0, 20, ["6a1418", "a81e1c", "d8482a"])
    c.rays(c.W / 2, 12, "ffd84a", 18, 0.2)
    c.glow(c.W / 2, 12, 14, "fff0a8", 0.35)
    c.rect(0, 21, c.W - 1, 23, "ffd23f")
    c.rect(0, 22, c.W - 1, 22, "c8841e")
    c.rect(0, 24, c.W - 1, 31, "b8281e")
    for x in c.cols(6, 1):
        c.rect(x, 26, x + 3, 26, "ffd23f", 0.8)
        c.px(x + 1, 28, "ffd23f")
        c.px(x + 2, 29, "ffd23f")
    for x, s in c.both(5):
        xx = x + (20 if c.wide else 0) * s
        c.rect(xx - 2, 17, xx + 2, 20, "c8841e")   # 香爐
        c.rect(xx - 3, 16, xx + 3, 16, "ffd23f")
        for k in (-1, 0, 1):
            c.rect(xx + k, 11, xx + k, 15, "8a2a22")
            c.px(xx + k, 10, "ff8a4a")
        c.puff(xx, 7, 1.4, "ffffff", 0.35)
        c.disc(xx + 5 * s, 19, 1.5, "f08a2a")   # 橘子
        c.disc(xx + 7 * s, 19, 1.5, "f08a2a")
        c.disc(xx + 6 * s, 17, 1.5, "f8a83a")
        c.lantern(x - 3 * s, 1)
    c.vignette(0.22, "2a0406")


def s_notroach(c):   # 喔不素嘎抓：半夜的廚房，磁磚地板，手電筒的光圈照過來
    c.bands(0, 17, ["1a2038", "222a48"])
    c.rect(0, 0, c.W - 1, 9, "3a3248")
    for x in c.cols(9, 0):
        c.rect(x, 1, x + 7, 8, "4a4060")
        c.px(x + 6, 5, "c8b070")
    c.rect(0, 10, c.W - 1, 11, "6a6a7a")
    for x in c.cols(22, 4) if c.wide else [c.R(11)]:
        c.rect(x, 12, x + 7, 17, "2a2a3a")
        c.rect(x + 1, 13, x + 6, 16, "4a6a8a")
    c.checker(18, 31, "4a4a5e", "3a3a4c", 4, 1)
    m = c.W / 2
    c.glow(m, 22, 15, "fff0a8", 0.4)
    c.ell(m, 26, 14, 5, "fff6c8", 0.22)
    for x, s in c.both(3):
        c.rect(x - 1, 24, x + 2, 30, "5a8a5a")   # 垃圾桶
        c.rect(x - 2, 23, x + 3, 23, "7aa87a")
        c.px(x + 4 * s, 30, "c8b070")
    c.vignette(0.4)


def s_jackpot(c):   # 頭獎通通給你：紅黃相間的放射光，獎品架上排滿布偶，彩帶亂飛
    c.rect(0, 0, c.W - 1, 31, "e8483a")
    c.rays(c.W / 2, 20, "ffd23f", 16, 1.0)
    c.glow(c.W / 2, 20, 12, "fff6c8", 0.5)
    for x, s in c.both(0):
        for sy in (8, 16, 24):
            c.rect(x, sy + 4, x + 9 * s, sy + 4, "8a5a2a")
            for k in range(3):
                xx = x + (1 + k * 3) * s
                col = ["f8a8c8", "8ad8ff", "c8a05a", "9be38a"][(k + sy) % 4]
                c.rect(xx - 1, sy + 1, xx + 1, sy + 3, col)
                c.px(xx - 1, sy, col)
                c.px(xx + 1, sy, col)
                c.px(xx, sy + 2, "2a1810")
    for i in range(int(22 * c.W / CW)):
        x, y = c.r.randrange(c.W), c.r.randrange(32)
        c.px(x, y, ["ffffff", "8ad8ff", "f8a8c8", "9be38a"][i % 4])
        c.px(x + 1, y + 1, ["ffffff", "8ad8ff", "f8a8c8", "9be38a"][i % 4], 0.6)
    c.vignette(0.15, "5a0a0a")


def s_crane(c):   # 永遠夾不起來的娃娃機：紫色霓虹的遊樂場，一整排夾娃娃機
    c.bands(0, 21, ["1a0e3a", "3a1a6a", "5a2a8a"])
    for x in c.cols(13, 2):
        c.rect(x, 2, x + 6, 2, ["ff4ad8", "4af0ff", "ffe04a"][(x // 13) % 3])
        c.glow(x + 3, 2, 4, ["ff4ad8", "4af0ff", "ffe04a"][(x // 13) % 3], 0.25)
    c.checker(22, 31, "3a2a6a", "241848", 4, 1)
    for x in (list(c.cols(11, 1)) if c.wide else [0, c.R(8)]):
        if c.wide and c.W * 0.36 < x < c.W * 0.6:
            continue
        c.rect(x, 7, x + 8, 26, "d93a8a" if (x // 11) % 2 == 0 else "3a9ad8")
        c.rect(x + 1, 9, x + 7, 18, "c8f0ff", 0.85)
        c.rect(x + 4, 9, x + 4, 12, "8a8a94")
        c.rect(x + 3, 13, x + 5, 13, "8a8a94")
        for k in range(3):
            c.rect(x + 1 + k * 2, 16, x + 2 + k * 2, 18, ["f8a8c8", "ffe04a", "9be38a"][k])
        c.rect(x + 2, 21, x + 4, 23, "1a0e3a")
        c.px(x + 6, 22, "ffe04a")
    c.vignette(0.3, "0a0420")


def s_wheel(c):   # 命運大轉盤：嘉年華的夜晚，條紋大帳篷、一圈燈泡和煙火
    c.bands(0, 20, ["100a34", "24145a", "4a2a7a"])
    c.stars(14, 16)
    for i, x in enumerate(c.cols(17, 8)):   # 煙火
        col = ["ff6a8a", "ffe04a", "6ae0ff"][i % 3]
        for k in range(10):
            ang = k / 10 * 2 * math.pi
            c.px(x + math.cos(ang) * 4, 6 + (i % 2) * 3 + math.sin(ang) * 4, col)
            c.px(x + math.cos(ang) * 2, 6 + (i % 2) * 3 + math.sin(ang) * 2, col, 0.6)
    for x, s in c.both(0):   # 帳篷
        for k in range(11):
            top = 9 + k
            c.rect(x + k * s, top, x + k * s, 22, "e8483a" if (k // 2) % 2 == 0 else "fbf6e4")
        c.rect(x, 22, x + 10 * s, 22, "ffd23f")
        c.px(x, 7, "ffd23f")
        c.rect(x, 8, x, 9, "8a5a2a")
    c.bands(23, 31, ["5a3a2a", "3a241a"])
    c.bulbs(23, 4, ("ffe08a", "ff8a6a"), 0)
    c.vignette(0.22, "06021e")


def s_leopard(c):   # 豹子通殺：叢林的夜，一輪大月亮，兩邊是大片的葉子
    c.bands(0, 31, ["0a2a2a", "124a3a", "1a6a44"])
    c.moon(c.W / 2, 10, 8, "ffe88a", "ffe88a")
    c.hills(26, 5, "0e3a2a", 4, 6)
    c.bands(27, 31, ["0a2a1e", "061a14"])
    for x, s in c.both(0):
        for k, (yy, ln) in enumerate(((3, 12), (10, 14), (18, 13), (25, 10))):
            for j in range(ln):
                w = max(0, int(2.5 * math.sin(j / ln * math.pi)))
                c.rect(x + j * s, yy + j // 3 - w, x + j * s, yy + j // 3 + w, "1e7a3a" if k % 2 == 0 else "2a9a4a")
                c.px(x + j * s, yy + j // 3, "0e4a26")
    for x in c.cols(9, 4):
        c.px(x, 14 + (x % 7), "f0ff8a", 0.9)   # 螢火蟲
    c.vignette(0.3, "020e0a")


def s_gamble(c):   # 賭一把：鋪綠絨布的賭桌，白線、籌碼和骰子
    c.rect(0, 0, c.W - 1, 31, "1e7a4a")
    for y in range(32):
        for x in range(c.W):
            if (x * 3 + y * 5) % 7 == 0:
                c.px(x, y, "176a3e")
    c.rect(2, 2, c.W - 3, 2, "f4efe2", 0.7)
    c.rect(2, 29, c.W - 3, 29, "f4efe2", 0.7)
    c.rect(2, 2, 2, 29, "f4efe2", 0.7)
    c.rect(c.W - 3, 2, c.W - 3, 29, "f4efe2", 0.7)
    c.ell(c.W / 2, 15.5, c.W * 0.3, 9, "2a8a56")
    for x, s in c.both(6):
        for k, col in enumerate(("e8483a", "2f5fb0", "ffd23f")):   # 籌碼
            xx = x + (k * 3 - 2) * s
            for j in range(3 + k):
                c.rect(xx - 1, 25 - j, xx + 1, 25 - j, col if j % 2 == 0 else "f4efe2")
        c.rect(x - 1, 6, x + 2, 9, "fbf6e4")   # 骰子
        c.px(x, 7, "c8281e")
        c.px(x + 1, 8, "2a1810")
    c.vignette(0.25, "06281a")


def s_wanted(c):   # 挖西廖添丁：夜裡的磚牆上貼滿懸賞單，一盞街燈
    c.bands(0, 6, ["140f30", "2a1a52"])
    c.stars(6, 5)
    c.bricks(6, 24, "6a3a32", "4a2620", 6, 3)
    c.shade(6, 24, "1a1030", 0.3)
    for x in (list(c.cols(11, 2)) if c.wide else [1, c.R(8)]):
        yy = 9 + (x % 3)
        c.rect(x, yy, x + 7, yy + 9, "e8d8a8")
        c.rect(x + 1, yy + 1, x + 6, yy + 1, "8a2a22")
        c.rect(x + 2, yy + 3, x + 5, yy + 6, "6a5a4a")
        c.rect(x + 1, yy + 8, x + 6, yy + 8, "6a5a4a")
        c.px(x, yy, "c8b888")
    c.bands(25, 31, ["3a3448", "2a2638"])
    for x, s in c.both(11 if not c.wide else 30):
        c.rect(x, 3, x, 25, "2a2a34")
        c.rect(x - 1, 2, x + 1, 3, "2a2a34")
        c.glow(x, 5, 7, "ffe08a", 0.45)
        c.px(x, 4, "fff6c8")
    c.vignette(0.35)


def s_goldnet(c):   # 傳說金漁網：清晨的漁港，金色的網子掛在上頭，太陽從海面升起
    c.bands(0, 17, ["f8845a", "f8b86a", "fce4a0"])
    c.disc(c.W / 2, 18, 7, "fff6c8")
    c.glow(c.W / 2, 18, 14, "fff0a8", 0.3)
    c.bands(18, 31, ["3a8ab8", "2a6a9a", "1a4a7a"])
    for y in range(19, 31, 2):
        c.rect(c.W / 2 - 6 + (y % 4), y, c.W / 2 + 6 - (y % 3), y, "fff0a8", 0.6)
    for x in range(c.W):   # 垂下來的金網
        drop = 5 + int(3 * math.sin(x / (c.W / 9.4)))
        for y in range(0, drop):
            if (x + y) % 3 == 0 or (x - y) % 3 == 0:
                c.px(x, y, "f2b838")
        c.px(x, drop, "ffe890")
    for x, s in c.both(5):
        xx = x + (16 if c.wide else 0) * s
        c.rect(xx - 4, 21, xx + 4, 22, "8a3a2a")   # 漁船
        c.rect(xx - 3, 23, xx + 3, 23, "5a2418")
        c.rect(xx, 14, xx, 20, "5a4a3a")
        c.poly([(xx + s, 15), (xx + 4 * s, 19), (xx + s, 19)], "fbf6e4")
    c.vignette(0.15, "5a1a0a")


def s_phantom(c):   # 夜市怪盜：屋頂上，一輪超大的滿月，探照燈在天上掃
    c.bands(0, 31, ["0a0a2a", "141a4a", "24306a"])
    c.stars(16, 22)
    c.moon(c.W / 2, 11, 9, "fff6d8", "c8d8ff")
    for x, s in c.both(4):   # 探照燈
        for y in range(27, 0, -1):
            xx = x + (27 - y) * 0.55 * s
            c.rect(xx - (27 - y) // 7, y, xx + (27 - y) // 7, y, "c8d8ff", 0.16)
    c.skyline(27, "0e1030", 7, "ffe08a", 3, 10)
    c.rect(0, 27, c.W - 1, 31, "080a20")
    for x in c.cols(6, 0):
        c.rect(x, 27, x + 4, 27, "1a1e48")
    c.vignette(0.3)


def s_liao(c):   # 廖添丁：老台北的紅磚街屋和騎樓，屋瓦上掛著月亮
    c.bands(0, 12, ["1a1440", "3a2460", "6a3a6a"])
    c.stars(8, 9)
    c.moon(c.R(7) if not c.wide else c.W * 0.5, 4, 3)
    for x in c.cols(13, 0):
        c.rect(x, 8, x + 11, 24, "8a3a2e")
        c.rect(x, 6, x + 11, 8, "4a4a58")
        for k in range(0, 12, 2):
            c.px(x + k, 5, "4a4a58")
        c.rect(x + 2, 10, x + 4, 14, "ffd98a" if (x // 13) % 2 == 0 else "2a2238")
        c.rect(x + 7, 10, x + 9, 14, "2a2238" if (x // 13) % 3 == 0 else "ffd98a")
        c.rect(x + 1, 17, x + 10, 24, "1a1428")   # 騎樓
        c.rect(x, 16, x + 11, 16, "c8a888")
        c.rect(x, 16, x, 24, "c8a888")
    c.bands(25, 31, ["4a4458", "2a2638"])
    for x, s in c.both(5):
        c.lantern(x, 17, "e23b2e", "ffb14a")
    c.vignette(0.3)


def s_rigger(c):   # 夜市樁腳俠：造勢晚會，一排一排的旗子、舞台上的大喇叭和滿天彩帶
    c.bands(0, 20, ["2a2a8a", "4a4ac8", "8a8af0"])
    c.rays(c.W / 2, 22, "ffffff", 12, 0.12)
    c.flag_row(1, ["e8483a", "ffd23f", "3ac86a", "f4efe2"], 4)
    c.flag_row(6, ["ffd23f", "3ac86a", "f4efe2", "e8483a"], 4)
    c.rect(0, 21, c.W - 1, 23, "c8281e")
    c.rect(0, 21, c.W - 1, 21, "ffd23f")
    c.bands(24, 31, ["3a3a6a", "24244a"])
    for x in c.cols(5, 1):
        c.person(x, 31 - (x % 2), 4 + (x % 3), "14143a")
    for x, s in c.both(3):
        c.rect(x - 2, 11, x + 2, 20, "2a2a34")   # 喇叭
        c.disc(x, 13, 1.4, "6a6a74")
        c.disc(x, 17, 1.8, "6a6a74")
        c.rect(x + 5 * s, 8, x + 5 * s, 20, "8a8a94")   # 旗桿
        c.rect(x + 5 * s, 8, x + 9 * s, 11, "e8483a")
    for i in range(int(18 * c.W / CW)):
        c.px(c.r.randrange(c.W), c.r.randrange(10, 22), ["ffd23f", "ffffff", "f8a8c8"][i % 3])
    c.vignette(0.2, "0a0a3a")


def s_cutlet(c):   # 怪盜雞排：半夜的展覽廳，紅色的雷射防盜線、玻璃展示櫃和窗外的月亮
    c.bands(0, 21, ["12142e", "1e2248", "2a305e"])
    for x in (list(c.cols(24, 4)) if c.wide else [2, c.R(8)]):
        c.rect(x, 2, x + 6, 12, "3a4a8a")   # 窗
        c.rect(x + 3, 2, x + 3, 12, "1e2248")
        c.rect(x, 7, x + 6, 7, "1e2248")
        c.disc(x + 5, 4, 1.5, "fff6d8")
    c.checker(22, 31, "3a3a5a", "2a2a44", 4, 1)
    for x, s in c.both(5):
        xx = x + (16 if c.wide else 0) * s
        c.rect(xx - 3, 21, xx + 3, 29, "5a4a6a")   # 展示台
        c.rect(xx - 4, 20, xx + 4, 20, "8a7a9a")
        c.rect(xx - 3, 13, xx + 3, 19, "c8f0ff", 0.4)
        c.disc(xx, 17, 1.6, "ffd23f")
        c.px(xx, 16, "fff6c8")
    for k, (y0, y1) in enumerate(((6, 14), (18, 9), (12, 20), (25, 22))):   # 雷射
        c.line(0, y0, c.W - 1, y1, "ff3a4a", 0.75)
        c.line(0, y0 + 1, c.W - 1, y1 + 1, "ff3a4a", 0.2)
    c.vignette(0.3)


def s_bean(c):   # 豆豆先生：大太陽底下的黃豆田，一排一排的豆苗和豆莢
    c.bands(0, 16, ["5ab8f0", "a0dcf8", "e4f6fc"])
    c.disc(c.R(7) if not c.wide else c.W * 0.5, 5, 4, "fff0a0")
    c.glow(c.R(7) if not c.wide else c.W * 0.5, 5, 9, "fff6c8", 0.35)
    for x in c.cols(21, 3):
        c.puff(x, 9 + (x % 3), 2.2, "ffffff", 0.8)
    c.hills(18, 4, "6ab85a", 3, 8)
    c.bands(19, 31, ["8a6238", "6a4626"])
    for row, y in enumerate((21, 25, 29)):
        for x in c.cols(5, row * 2):
            c.rect(x, y - 2, x, y, "3a9a4a")
            c.px(x - 1, y - 2, "5ac86a")
            c.px(x + 1, y - 3, "5ac86a")
            c.px(x + 1, y - 1, "e8d88a")
    for x, s in c.both(2):   # 大豆莢
        for k in range(3):
            c.disc(x + k * 2 * s, 10 + k * 3, 2, "5ac86a")
            c.px(x + k * 2 * s, 10 + k * 3, "e8f0a0")
        c.line(x, 0, x, 8, "3a9a4a")
    c.vignette(0.1, "2a5a8a")


SCENES = {
    "generic": (s_generic, "minion"),
    "fortune": (s_fortune, "minion"), "nx_chef": (s_chef, "minion"), "bk_snake": (s_snake, "minion"), "nj_captain": (s_captain, "minion"),
    "gg_prez": (s_prez, "minion"), "ml_granny": (s_granny, "minion"), "hc_mifen": (s_mifen, "minion"), "zl_sergeant": (s_sergeant, "minion"),
    "ty_chief": (s_chief, "minion"), "bt_ferryman": (s_ferry, "minion"), "jm_grandpa": (s_grandpa, "minion"), "inferno": (s_inferno, "minion"),
    "flood": (s_flood, "spell"), "sage": (s_sage, "minion"), "icelord": (s_icelord, "minion"), "koi": (s_koi, "minion"), "wokking": (s_wokking, "minion"),
    "c_mxepwetuuo": (s_roach, "minion"), "c_mxg2dwsbdp": (s_idol, "minion"), "c_mxg2ipzhmn": (s_thirty, "spell"), "c_mxg2n7qfb1": (s_twins, "minion"),
    "c_mxh8cf04yy": (s_monkey, "minion"), "c_mxh8lxo306": (s_scoop, "spell"), "c_mxh8rfsgh5": (s_steam, "spell"), "c_mxlj8o1dmb": (s_luckycat, "minion"),
    "c_mxoo5c3rr4": (s_notroach, "minion"), "c_game_jackpot": (s_jackpot, "spell"), "c_game_crane": (s_crane, "minion"), "c_game_wheel": (s_wheel, "spell"),
    "c_game_leopard": (s_leopard, "minion"), "c_fd_gamble": (s_gamble, "field"), "c_mxxbd9o8fu": (s_wanted, "quest"), "c_mxxbp3g0za": (s_goldnet, "quest"),
    "c_th_thief": (s_phantom, "hero"), "c_hero_liao": (s_liao, "hero"), "c_th_rigger": (s_rigger, "minion"), "c_my05a42ri1": (s_cutlet, "minion"),
    "c_my06odqh10": (s_bean, "hero"),
}


def masked(im, kind):
    """照卡片類型把角落切掉：圖在卡面上是放大兩倍、貼在圖框（106x68）裡往內 1、2 的地方。"""
    out = im.convert("RGBA")
    p = out.load()
    for y in range(H):
        for x in range(CW):
            fx, fy = 1 + x * 2 + 1.0, 2 + y * 2 + 1.0   # 這一格的中心在圖框裡的位置
            keep = True
            if kind == "spell":   # 兩頭是半圓
                cx = min(max(fx, 34.0), 72.0)
                keep = math.hypot(fx - cx, fy - 34.0) <= 32.6
            elif kind in ("minion", "hero"):   # 小圓角
                cx = min(max(fx, 8.0), 98.0)
                cy = min(max(fy, 8.0), 60.0)
                keep = math.hypot(fx - cx, fy - cy) <= 7.2
            if not keep:
                p[x, y] = (0, 0, 0, 0)
    return out


def main():
    os.makedirs(OUT, exist_ok=True)
    made = {}
    for i, (name, (fn, kind)) in enumerate(SCENES.items()):
        card = C(CW, 100 + i)
        fn(card)
        wide = C(WW, 100 + i)
        fn(wide)
        masked(card.im, kind).save(os.path.join(OUT, name + ".png"))
        wide.im.convert("RGBA").save(os.path.join(OUT, name + "_wide.png"))
        made[name] = (masked(card.im, kind), wide.im)
    print("OK：art/cardbg 產生 %d 張場景（各一張卡面版、一張寬版）" % len(made))
    if "--preview" in sys.argv:
        out_dir = sys.argv[sys.argv.index("--preview") + 1]
        cols, k = 5, 4
        cell_w, cell_h = WW * 3 + 12, H * k + H * 3 + 18
        rows = (len(made) + cols - 1) // cols
        sheet = Image.new("RGB", (cols * cell_w, rows * cell_h), (30, 24, 44))
        for i, (name, (card, wide)) in enumerate(made.items()):
            x0, y0 = (i % cols) * cell_w + 6, (i // cols) * cell_h + 6
            big = card.resize((CW * k, H * k), Image.NEAREST)
            sheet.paste(big, (x0, y0), big)
            art = os.path.join(ROOT, "art", name + ".png")
            if os.path.exists(art):   # 疊上角色，看擋住多少
                sp = Image.open(art).convert("RGBA")
                sp = sp.resize((sp.width * k, sp.height * k), Image.NEAREST)
                sheet.paste(sp, (x0 + 10 * k, y0), sp)
            plain = card.resize((CW * 2, H * 2), Image.NEAREST)
            sheet.paste(plain, (x0 + CW * k + 8, y0), plain)
            sheet.paste(wide.resize((WW * 3, H * 3), Image.NEAREST), (x0, y0 + H * k + 6))
        os.makedirs(out_dir, exist_ok=True)
        sheet.save(os.path.join(out_dir, "cardbg_preview.png"))
        print("預覽：" + os.path.join(out_dir, "cardbg_preview.png"))


if __name__ == "__main__":
    main()
