# -*- coding: utf-8 -*-
"""憨包戰紀 — 無盡夜市車輪戰的場景：逛夜市的街景、六位攤販的攤位、夜市大魔王的牌樓、夜市補給站。

    python tools/gen_wheel.py                 產生 art/wheel/*.png
    python tools/gen_wheel.py --preview 目錄   另外輸出一張把全部東西排在一起的檢查圖

全部用程式畫，沒有用任何外部素材。畫布放大四倍存檔（跟背景、模式底圖一樣的像素大小）。
攤位和牌樓各分兩層：back（招牌、棚子、裡面）和 front（櫃台、櫃台上的東西、火盆），對手的頭像夾在中間，
看起來就像站在攤位裡；演出時再從攤位走出來。位置寫在 main.gd 的 WHEEL_* 常數。
"""
import os
import random
import sys

from PIL import Image, ImageDraw

import gen_bg
from gen_bg import rgb, mix

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "art", "wheel")
S = 4
VW, VH = 152, 74          # 路上那一格看得到的範圍（遊戲裡 608x296）
STREET_W = 304            # 街景兩格寬，左右接得起來（走路的時候一直捲）
STALL_W, STALL_H = 72, 62  # 攤位的畫布
GATE_W, GATE_H = 84, 66    # 大魔王牌樓的畫布
SUP_W, SUP_H = 152, 100    # 補給站（遊戲裡 608x400）

CLEAR = (0, 0, 0, 0)
DARK = rgb("1a1230")
CREAM = rgb("fff1d0")
GOLD, GOLD_HI = rgb("f2c14e"), rgb("ffe08a")
WOOD, WOOD_HI, WOOD_DK = rgb("7a4a2e"), rgb("c98a4a"), rgb("4a2a20")
WARM1, WARM2 = rgb("ffd98a"), rgb("f2a04e")
# 六位攤販棚子的顏色（跟遊戲裡 DB.CLS_COLOR 同一個色系，暗一點才壓得住）
HEROES = {
    "chicken": ("e8862e", "7a2a14"),
    "boba": ("b46ad0", "4a1f5c"),
    "tofu": ("4faa62", "1f4a2c"),
    "ice": ("4aa8e0", "1c3f6a"),
    "goldfish": ("e85a7a", "6a1a34"),
    "wok": ("d9b23a", "5c3a10"),
}


def a(c, alpha=255):
    return tuple(c) + (alpha,)


class Sprite:
    """透明底的小畫布。"""

    def __init__(self, w, h, seed=0):
        self.w, self.h = w, h
        self.img = Image.new("RGBA", (w, h), CLEAR)
        self.d = ImageDraw.Draw(self.img)
        self.r = random.Random(seed)

    def px(self, x, y, c):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.img.putpixel((int(x), int(y)), a(c))

    def rect(self, x0, y0, x1, y1, c):
        self.d.rectangle([min(x0, x1), min(y0, y1), max(x0, x1), max(y0, y1)], fill=a(c))

    def line(self, x0, y0, x1, y1, c):
        self.d.line([x0, y0, x1, y1], fill=a(c))

    def oval(self, x0, y0, x1, y1, c, outline=None):
        self.d.ellipse([x0, y0, x1, y1], fill=a(c), outline=a(outline) if outline else None)

    def vgrad(self, x0, y0, x1, y1, c0, c1):
        for y in range(y0, y1 + 1):
            self.line(x0, y, x1, y, mix(c0, c1, (y - y0) / max(1, y1 - y0)))

    def lantern(self, x, y, r=2):
        self.line(x, y - r - 2, x, y - r, DARK)
        self.oval(x - r, y - r, x + r, y + r, rgb("e8413a"), rgb("8f1f2a"))
        self.px(x - 1, y - 1, rgb("ffb35c"))
        self.rect(x - 1, y + r, x + 1, y + r, GOLD)
        self.px(x, y + r + 1, GOLD)

    def glyphs(self, x0, y0, x1, y1, n, back):
        """招牌上的假字：幾塊米色方塊，各挖掉兩點當筆畫。"""
        gh = y1 - y0 + 1
        gw = max(3, gh)
        gap = (x1 - x0 + 1 - n * gw) / (n + 1)
        for i in range(n):
            gx = int(round(x0 + gap + i * (gw + gap)))
            self.rect(gx, y0, gx + gw - 1, y1, CREAM)
            for _ in range(3):
                self.px(gx + self.r.randint(0, gw - 1), y0 + self.r.randint(0, gh - 1), back)

    def save(self, name):
        os.makedirs(OUT, exist_ok=True)
        self.img.resize((self.w * S, self.h * S), Image.NEAREST).save(os.path.join(OUT, name + ".png"))
        return self.img


# ============================================================ 攤位

SX0, SX1 = 4, 67          # 攤位左右（含柱子）
S_BASE = 59               # 地面
S_SIGN = (2, 12)          # 招牌上下
S_AWN = (13, 22)          # 棚子上下
S_IN = (23, 43)           # 裡面
S_TOP = 44                # 櫃台的檯面


def stall_back(kind):
    awn, sign = (rgb(c) for c in HEROES[kind])
    sp = Sprite(STALL_W, STALL_H, hash(kind) % 1000)
    # 裡面：暖色的牆、一層架子
    sp.vgrad(SX0 + 3, S_IN[0], SX1 - 3, S_BASE, WARM1, WARM2)
    sp.line(SX0 + 3, 30, SX1 - 3, 30, mix(WARM2, WOOD, 0.6))
    sp.line(SX0 + 3, 31, SX1 - 3, 31, mix(WARM2, WOOD_DK, 0.35))
    for i, jx in enumerate(range(SX0 + 6, SX1 - 6, 6)):   # 架子上的瓶瓶罐罐（中間留給老闆）
        if 26 <= jx <= 44:
            continue
        c = [rgb("c2452d"), rgb("f4ead2"), rgb("8fd8a0"), rgb("d9a441")][i % 4]
        sp.rect(jx, 27, jx + 2, 29, c)
        sp.px(jx, 27, mix(c, (255, 255, 255), 0.5))
        sp.px(jx + 1, 26, DARK)
    back_extra(sp, kind)
    # 柱子
    for x in (SX0, SX1 - 2):
        sp.rect(x, S_AWN[0], x + 2, S_BASE, DARK)
        sp.line(x, S_AWN[0], x, S_BASE, rgb("3a2a5a"))
    # 棚子：一條一條，下面是波浪邊
    stripe = 6
    for i in range(SX0 - 2, SX1 + 3):
        c = awn if ((i - SX0 + 2) // stripe) % 2 == 0 else CREAM
        sp.line(i, S_AWN[0], i, S_AWN[1] - 1, c)
        k = (i - SX0 + 2) % stripe
        if k not in (0, stripe - 1):
            sp.px(i, S_AWN[1], mix(c, DARK, 0.18))
        if k in (2, 3):
            sp.px(i, S_AWN[1] + 1, mix(c, DARK, 0.3))
    sp.line(SX0 - 2, S_AWN[0], SX1 + 2, S_AWN[0], mix(awn, (255, 255, 255), 0.45))
    sp.line(SX0 - 2, S_AWN[1] - 1, SX1 + 2, S_AWN[1] - 1, mix(awn, DARK, 0.4))
    # 招牌：底色、金框、假字，上緣一排小燈泡
    sp.rect(SX0 + 3, S_SIGN[0], SX1 - 3, S_SIGN[1], sign)
    sp.d.rectangle([SX0 + 3, S_SIGN[0], SX1 - 3, S_SIGN[1]], outline=a(GOLD))
    sp.line(SX0 + 4, S_SIGN[0] + 1, SX1 - 4, S_SIGN[0] + 1, mix(sign, (255, 255, 255), 0.18))
    sp.glyphs(SX0 + 7, S_SIGN[0] + 3, SX1 - 7, S_SIGN[1] - 3, 4, sign)
    for i, bx in enumerate(range(SX0 + 5, SX1 - 3, 4)):
        sp.px(bx, S_SIGN[0] - 1, GOLD_HI if i % 2 == 0 else rgb("ff8a5c"))
    # 兩邊掛的紅燈籠
    sp.lantern(SX0 + 7, S_IN[0] + 4)
    sp.lantern(SX1 - 7, S_IN[0] + 4)
    return sp


def back_extra(sp, kind):
    """攤位裡面、老闆後面的東西。"""
    if kind == "boba":      # 兩個茶桶
        for x in (10, 52):
            sp.rect(x, 32, x + 9, 43, rgb("b0763a"))
            sp.rect(x, 32, x + 9, 33, rgb("e6d3a3"))
            sp.line(x, 37, x + 9, 37, rgb("6a3f24"))
            sp.rect(x + 4, 40, x + 5, 42, rgb("cfc6e6"))
    elif kind == "ice":     # 刨冰機
        sp.rect(49, 30, 61, 43, rgb("5a7a9a"))
        sp.rect(49, 30, 61, 31, rgb("9ac0e0"))
        sp.oval(52, 33, 58, 39, rgb("dff3ff"), rgb("2a3a5a"))
        sp.px(55, 36, rgb("2a3a5a"))
        sp.rect(53, 41, 57, 43, rgb("dff3ff"))
    elif kind == "goldfish":   # 掛著的紙網
        for x in (12, 20, 50, 58):
            sp.line(x, S_IN[0], x, S_IN[0] + 3, DARK)
            sp.oval(x - 2, S_IN[0] + 4, x + 2, S_IN[0] + 8, rgb("fff1d0"), rgb("e85a7a"))
    elif kind == "wok":     # 掛著的辣椒和蒜頭
        for i, x in enumerate((11, 15, 19, 51, 55, 59)):
            sp.line(x, S_IN[0], x, S_IN[0] + 3 + i % 2, DARK)
            c = rgb("d92a2a") if i % 3 else rgb("f4ead2")
            sp.rect(x - 1, S_IN[0] + 4 + i % 2, x, S_IN[0] + 7 + i % 2, c)
    elif kind == "chicken":   # 保溫燈
        for x in (14, 56):
            sp.line(x, S_IN[0], x, S_IN[0] + 4, DARK)
            sp.rect(x - 2, S_IN[0] + 5, x + 2, S_IN[0] + 6, rgb("8a8296"))
            sp.rect(x - 1, S_IN[0] + 7, x + 1, S_IN[0] + 7, rgb("fff6c0"))
    elif kind == "tofu":    # 後面一疊蒸籠
        for k in range(3):
            sp.rect(50, 40 - k * 4, 61, 43 - k * 4, rgb("d9b27a"))
            sp.line(50, 40 - k * 4, 61, 40 - k * 4, rgb("f4dfb0"))
            sp.line(50, 43 - k * 4, 61, 43 - k * 4, rgb("8a5a2a"))


def stall_front(kind):
    awn, sign = (rgb(c) for c in HEROES[kind])
    sp = Sprite(STALL_W, STALL_H, hash(kind) % 997 + 3)
    # 櫃台
    sp.rect(SX0, S_TOP, SX1, S_BASE, WOOD)
    sp.rect(SX0 - 1, S_TOP, SX1 + 1, S_TOP + 1, WOOD_HI)
    sp.line(SX0 - 1, S_TOP + 2, SX1 + 1, S_TOP + 2, WOOD_DK)
    for x in range(SX0 + 8, SX1, 9):
        sp.line(x, S_TOP + 3, x, S_BASE - 1, mix(WOOD, WOOD_DK, 0.5))
    sp.line(SX0, S_BASE, SX1, S_BASE, WOOD_DK)
    # 櫃台正面：價目表、攤販顏色的布條
    sp.rect(9, 47, 28, 57, rgb("f4ead2"))
    sp.line(11, 49, 26, 49, rgb("b3261e"))
    for y in (51, 53, 55):
        sp.line(11, y, 26 - sp.r.randint(0, 5), y, rgb("6a5a4a"))
    sp.rect(36, 47, 62, 57, awn)
    sp.d.rectangle([36, 47, 62, 57], outline=a(mix(awn, DARK, 0.5)))
    sp.oval(45, 48, 53, 56, CREAM)
    sp.oval(47, 50, 51, 54, sign)
    front_goods(sp, kind)
    return sp


def front_goods(sp, kind):
    """櫃台上的東西：放兩邊，中間留給老闆。"""
    top = S_TOP - 1
    if kind == "chicken":
        sp.rect(8, top - 1, 26, top, rgb("cfc6e6"))                # 鐵盤
        for x in (9, 15, 21):                                       # 三塊雞排
            sp.oval(x, top - 5, x + 5, top - 1, rgb("d9a441"), rgb("8a5a1e"))
            sp.px(x + 2, top - 4, rgb("ffe08a"))
        sp.rect(48, top - 7, 60, top, rgb("5a5a6a"))               # 油鍋
        sp.rect(49, top - 6, 59, top - 4, rgb("f2c14e"))
        sp.line(46, top - 9, 54, top - 5, rgb("8a8296"))            # 撈網的柄
    elif kind == "boba":
        for i, x in enumerate((9, 15, 21, 47, 53, 59)):             # 一排珍奶
            sp.rect(x, top - 6, x + 3, top, rgb("e6c9a0"))
            sp.rect(x, top - 2, x + 3, top, rgb("3a2416"))
            sp.rect(x, top - 7, x + 3, top - 7, rgb("fff1d0"))
            sp.line(x + 2, top - 10, x + 2, top - 7, [rgb("e85a7a"), rgb("4aa8e0"), rgb("4faa62")][i % 3])
    elif kind == "tofu":
        sp.rect(8, top - 7, 22, top, rgb("b0763a"))                 # 木桶
        sp.rect(9, top - 7, 21, top - 6, rgb("fffdf0"))
        sp.line(8, top - 3, 22, top - 3, rgb("6a3f24"))
        sp.line(22, top - 11, 18, top - 7, rgb("8a8296"))           # 勺子
        for k in range(3):                                          # 一疊碗
            sp.rect(48 + k, top - 2 - k * 2, 58 - k, top - 1 - k * 2, rgb("fffdf0"))
            sp.line(48 + k, top - 2 - k * 2, 58 - k, top - 2 - k * 2, rgb("4aa8e0"))
    elif kind == "ice":
        for x, syr in ((9, rgb("e8413a")), (19, rgb("f2c14e"))):    # 兩碗剉冰
            sp.rect(x, top - 1, x + 8, top, rgb("9ac0e0"))
            sp.oval(x, top - 7, x + 8, top, rgb("f4fbff"))
            sp.rect(x + 2, top - 7, x + 5, top - 5, syr)
            sp.px(x + 6, top - 4, syr)
        sp.rect(50, top - 4, 60, top, rgb("c6e6ff"))                # 冰塊
        sp.line(50, top - 4, 60, top - 4, rgb("f4fbff"))
        sp.line(55, top - 4, 55, top, rgb("9ac0e0"))
    elif kind == "goldfish":
        for x0, x1 in ((7, 26), (46, 64)):                          # 兩個水盆
            sp.rect(x0, top - 6, x1, top, rgb("3a8fd0"))
            sp.rect(x0, top - 6, x1, top - 5, rgb("9ad8ff"))
            sp.d.rectangle([x0, top - 6, x1, top], outline=a(rgb("1c3f6a")))
            for _ in range(4):
                fx, fy = sp.r.randint(x0 + 2, x1 - 3), sp.r.randint(top - 4, top - 1)
                sp.rect(fx, fy, fx + 1, fy, rgb("ff8a3a"))
                sp.px(fx + 2, fy, rgb("ffd166"))
    elif kind == "wok":
        sp.rect(8, top - 2, 24, top, rgb("3a3a4a"))                 # 瓦斯爐
        for x in (10, 13, 16, 19, 22):                              # 火
            sp.px(x, top - 3, rgb("ff8a3a"))
            sp.px(x, top - 4, rgb("ffd166"))
        sp.d.chord([6, top - 13, 26, top - 1], 0, 180, fill=a(rgb("2a2a36")))   # 鍋子
        sp.line(6, top - 7, 26, top - 7, rgb("5a5a6a"))
        sp.rect(11, top - 9, 21, top - 8, rgb("f2a04e"))            # 鍋裡的炒飯
        sp.line(26, top - 8, 31, top - 11, rgb("8a5a2a"))           # 鍋柄
        for k in range(3):                                          # 一疊盤子
            sp.rect(49, top - 1 - k * 2, 60, top - k * 2, rgb("fffdf0"))
            sp.line(49, top - k * 2, 60, top - k * 2, rgb("cfc6e6"))


# ============================================================ 夜市大魔王的牌樓

G_BASE = 63
G_OPEN = (17, 66)         # 門洞左右
G_STEP = 56               # 台階最上面那一階


def gate_back():
    sp = Sprite(GATE_W, GATE_H, 77)
    red, red_dk, red_hi = rgb("b3261e"), rgb("5c1010"), rgb("e8413a")
    # 門洞：黑漆漆的，越下面越亮一點
    sp.vgrad(G_OPEN[0], 20, G_OPEN[1], G_BASE, rgb("0a0716"), rgb("2a1640"))
    # 兩邊的紅布幕
    for side, x0 in ((1, G_OPEN[0]), (-1, G_OPEN[1])):
        for k in range(8):
            c = [red_dk, red, red_hi, red][k % 4]
            x = x0 + side * k
            sp.line(x, 20, x, G_BASE - k * 2, c)
    # 上面的布幔和金穗
    for x in range(G_OPEN[0], G_OPEN[1] + 1):
        k = (x - G_OPEN[0]) % 10
        dip = (0, 1, 2, 3, 4, 4, 3, 2, 1, 0)[k]
        sp.line(x, 20, x, 21 + dip, red if k % 2 else red_dk)
        if k in (4, 5):
            sp.px(x, 22 + dip, GOLD)
            sp.px(x, 23 + dip, GOLD_HI)
    # 柱子
    for x in (9, 67):
        sp.rect(x, 18, x + 7, G_BASE, red)
        sp.line(x, 18, x, G_BASE, red_dk)
        sp.line(x + 7, 18, x + 7, G_BASE, red_dk)
        sp.line(x + 2, 20, x + 2, G_BASE - 2, red_hi)
        for y in (20, 21, G_BASE - 6, G_BASE - 5):
            sp.line(x, y, x + 7, y, GOLD)
    # 橫樑
    sp.rect(6, 12, 77, 19, red)
    sp.line(6, 12, 77, 12, GOLD)
    sp.line(6, 19, 77, 19, red_dk)
    for x in range(9, 76, 6):
        sp.rect(x, 15, x + 2, 16, GOLD)
    # 屋頂：兩層，兩頭往上翹
    roof, roof_hi = rgb("3a1a2a"), rgb("6a2a3a")
    sp.rect(3, 7, 80, 11, roof)
    for x in range(4, 80, 3):
        sp.line(x, 7, x, 10, roof_hi)
    sp.line(2, 11, 81, 11, GOLD)
    for side, x in ((-1, 3), (1, 80)):
        sp.rect(x + side, 5, x + side * 2, 7, roof)
        sp.px(x + side * 2, 4, GOLD)
        sp.px(x + side * 3, 3, GOLD_HI)
    sp.rect(18, 2, 65, 6, roof)
    for x in range(19, 65, 3):
        sp.line(x, 2, x, 5, roof_hi)
    sp.line(17, 6, 66, 6, GOLD)
    sp.line(20, 1, 63, 1, GOLD)
    for x in (20, 41, 42, 63):
        sp.px(x, 0, GOLD_HI)
    # 匾額
    sp.rect(29, 9, 54, 21, rgb("120c24"))
    sp.d.rectangle([29, 9, 54, 21], outline=a(GOLD))
    sp.d.rectangle([30, 10, 53, 20], outline=a(rgb("8a5a1e")))
    for gx in (33, 40, 47):   # 匾額上的三個金字
        sp.rect(gx, 12, gx + 4, 18, GOLD)
        sp.px(gx + 1, 14, rgb("120c24"))
        sp.px(gx + 3, 16, rgb("120c24"))
        sp.px(gx + 2, 13, GOLD_HI)
    # 掛在橫樑兩頭的大燈籠
    sp.lantern(4, 24, 3)
    sp.lantern(79, 24, 3)
    return sp


def gate_front():
    sp = Sprite(GATE_W, GATE_H, 78)
    # 三階石階
    for k in range(3):
        y = G_STEP + k * 3
        sp.rect(8 - k * 2, y, 75 + k * 2, y + 2, mix(rgb("6a5a8a"), rgb("2a1f45"), k / 3))
        sp.line(8 - k * 2, y, 75 + k * 2, y, rgb("9a8ab8"))
    sp.rect(34, G_STEP, 49, G_BASE + 1, rgb("8f1f2a"))     # 紅地毯
    sp.line(34, G_STEP, 34, G_BASE + 1, GOLD)
    sp.line(49, G_STEP, 49, G_BASE + 1, GOLD)
    # 兩邊的火盆（火另外畫，會動）
    for x in (2, 73):
        sp.rect(x + 3, 48, x + 5, G_BASE, rgb("2a2030"))
        sp.rect(x + 1, G_BASE - 1, x + 7, G_BASE, rgb("2a2030"))
        sp.d.chord([x, 39, x + 8, 49], 0, 180, fill=a(rgb("3a2a3a")))
        sp.line(x, 44, x + 8, 44, rgb("8a6a4a"))
    return sp


def fire(frame):
    """火盆上的火（12x16），兩格輪流。"""
    sp = Sprite(12, 16, 5 + frame)
    shapes = [
        [(5, 0), (4, 2), (3, 4), (2, 7), (1, 10), (1, 13), (3, 15), (8, 15), (10, 13), (10, 9), (8, 6), (7, 3)],
        [(7, 1), (8, 3), (9, 5), (10, 8), (10, 12), (9, 15), (3, 15), (1, 12), (2, 9), (3, 6), (5, 4), (6, 2)],
    ][frame]
    sp.d.polygon(shapes, fill=a(rgb("ff5a2a")))
    inner = [(x + (6 - x) * 0.45, y + (15 - y) * 0.4) for (x, y) in shapes]
    sp.d.polygon(inner, fill=a(rgb("ffb03a")))
    core = [(x + (6 - x) * 0.72, y + (15 - y) * 0.68) for (x, y) in shapes]
    sp.d.polygon(core, fill=a(rgb("fff6c0")))
    return sp


# ============================================================ 街景（捲動用）、補給站

def scene(w, h, seed):
    gen_bg.W, gen_bg.H = w, h
    return gen_bg.Scene(seed)


def flat(sc):
    im = sc.img.convert("RGBA")
    for g in sc.glow:
        im = Image.alpha_composite(im, g)
    return im


def street():
    """路上的背景：遠處一排小攤位、燈串、石板路。左右接得起來。"""
    w = STREET_W
    sc = scene(w, VH, 31)
    horizon = 46
    sc.bands(0, horizon, [(0.0, rgb("140f30")), (0.55, rgb("2a1a52")), (1.0, rgb("6a2a5e"))])
    for i in range(60):
        x, y = sc.rnd.randint(0, w - 1), sc.rnd.randint(0, 22)
        sc.px(x, y, rgb("cfc6e6") if i % 3 else rgb("fff6c0"))
    # 最遠的屋頂剪影
    x = 0
    while x < w:
        bw, bh = sc.rnd.randint(10, 22), sc.rnd.randint(6, 14)
        sc.rect(x, horizon - 14 - bh, min(w - 1, x + bw - 1), horizon, rgb("1c1438"))
        if bw > 12:
            sc.px(x + 3, horizon - 14 - bh + 3, rgb("ffd98a"))
            sc.px(x + bw - 5, horizon - 14 - bh + 6, rgb("ffd98a"))
        x += bw + sc.rnd.randint(0, 2)
    # 遠處一排小攤位（不跨過左右邊界）
    awn = ("b3261e", "2f7fb8", "2f8f6a", "c98a1e", "8a3ab0", "c2452d")
    x = 6
    k = 0
    while x < w - 30:
        sw, sh = sc.rnd.randint(22, 30), sc.rnd.randint(22, 28)
        sc.stall(x, horizon + 1, sw, sh, rgb(awn[k % 6]), rgb("5c1b28"), seed=60 + k)
        x += sw + sc.rnd.randint(5, 10)
        k += 1
    # 逛街的人影
    for i in range(9):
        px0 = 12 + i * 33 + sc.rnd.randint(-5, 5)
        sc.person(px0, horizon + 4 + i % 2, 9 + i % 3, rgb("1a1230") if i % 2 else rgb("241640"), rim=rgb("ffb85c"))
    # 石板路
    sc.bands(horizon + 2, VH - 1, [(0.0, rgb("4a3566")), (0.5, rgb("362650")), (1.0, rgb("241a3d"))])
    for y in range(horizon + 6, VH, 6):
        sc.d.line([0, y, w - 1, y], fill=rgb("2a1f45"))
        for x in range((y // 6 % 2) * 12, w, 24):
            sc.d.line([x, y, x, min(VH - 1, y + 5)], fill=rgb("2a1f45"))
    # 燈串：一根一根的竿子，頭尾同高才接得起來
    poles = [26 + i * 76 for i in range(4)]
    for px0 in poles:
        sc.rect(px0, 6, px0, horizon + 1, rgb("0e0a22"))
    for i, px0 in enumerate(poles):
        sc.string_lights(px0, 7, px0 + 76, 7, 3, 7, size=1)
        if i == 3:
            sc.string_lights(px0 - w, 7, px0 - w + 76, 7, 3, 7, size=1)
    return flat(sc)


def supply():
    """夜市補給站：一整座服務棚，三個窗口——熱湯（回血）、卡片（加卡）、招牌（加持）。"""
    w, h = SUP_W, SUP_H
    sc = scene(w, h, 52)
    d = sc.d
    horizon = 44
    sc.bands(0, horizon, [(0.0, rgb("140f30")), (0.55, rgb("2a1a52")), (1.0, rgb("5a2a5e"))])
    for i in range(40):
        x, y = sc.rnd.randint(0, w - 1), sc.rnd.randint(0, 16)
        sc.px(x, y, rgb("cfc6e6") if i % 3 else rgb("fff6c0"))
    sc.bands(horizon, h - 1, [(0.0, rgb("4a3566")), (0.4, rgb("362650")), (1.0, rgb("1c1430"))])
    for y in range(horizon + 22, h, 6):
        d.line([0, y, w - 1, y], fill=rgb("2a1f45"))
    base = 62
    teal, teal_dk = rgb("2f8f6a"), rgb("1a4a3a")
    posts = [(2, 3), (50, 51), (100, 101), (148, 149)]
    # 裡面：三個窗口
    for y in range(26, 51):
        d.line([4, y, 147, y], fill=mix(WARM1, WARM2, (y - 26) / 24))
    d.line([4, 33, 147, 33], fill=mix(WARM2, WOOD, 0.55))
    # 窗口一：一大鍋熱湯，旁邊一疊碗，掛一塊愛心牌
    d.rectangle([14, 41, 36, 50], fill=rgb("3a3a4a"))
    d.rectangle([12, 39, 38, 41], fill=rgb("5a5a6a"))
    d.rectangle([14, 38, 36, 39], fill=rgb("ffb85c"))
    d.line([15, 38, 22, 38], fill=rgb("fff1d0"))
    d.rectangle([10, 43, 13, 44], fill=rgb("5a5a6a"))
    d.rectangle([37, 43, 40, 44], fill=rgb("5a5a6a"))
    sc.steam(20, 37, 4)
    sc.steam(30, 37, 5)
    for k in range(3):
        d.rectangle([41 + k, 48 - k * 2, 48 - k, 49 - k * 2], fill=rgb("fffdf0"))
        d.line([41 + k, 48 - k * 2, 48 - k, 48 - k * 2], fill=rgb("e8413a"))
    d.rectangle([5, 27, 13, 35], fill=rgb("fff1d0"), outline=rgb("8a5a2a"))
    for (hx, hy) in ((7, 29), (8, 29), (10, 29), (11, 29), (6, 30), (7, 30), (8, 30), (9, 30), (10, 30), (11, 30), (12, 30),
                     (7, 31), (8, 31), (9, 31), (10, 31), (11, 31), (8, 32), (9, 32), (10, 32), (9, 33)):
        sc.px(hx, hy, rgb("e8413a"))
    # 窗口二：攤開的卡片、外帶盒
    for i, cx in enumerate((58, 68, 78)):
        top = 34 + (1 if i != 1 else 0)
        d.rectangle([cx, top, cx + 8, top + 12], fill=rgb("6a3ab0"), outline=GOLD)
        d.rectangle([cx + 2, top + 2, cx + 6, top + 10], outline=rgb("b48ae8"))
        sc.px(cx + 4, top + 6, GOLD_HI)
    d.rectangle([89, 42, 97, 50], fill=rgb("f4ead2"), outline=rgb("8a5a2a"))
    d.line([89, 45, 97, 45], fill=rgb("b3261e"))
    d.line([91, 40, 95, 40], fill=rgb("8a5a2a"))
    d.line([91, 40, 91, 42], fill=rgb("8a5a2a"))
    d.line([95, 40, 95, 42], fill=rgb("8a5a2a"))
    # 窗口三：一塊小招牌（周圍一圈燈泡）、一箱備用燈泡
    d.rectangle([108, 34, 132, 48], fill=rgb("8f1f2a"), outline=GOLD)
    for (sx, sy) in ((120, 37), (119, 39), (120, 39), (121, 39), (117, 40), (118, 40), (119, 40), (120, 40), (121, 40), (122, 40), (123, 40),
                     (118, 41), (119, 41), (120, 41), (121, 41), (122, 41), (119, 42), (120, 42), (121, 42), (118, 43), (119, 43), (121, 43), (122, 43),
                     (118, 44), (122, 44)):
        sc.px(sx, sy, GOLD_HI)
    for i, bx in enumerate(range(108, 133, 4)):
        sc.px(bx, 33, GOLD_HI if i % 2 == 0 else rgb("ff8a5c"))
        sc.px(bx, 49, GOLD_HI if i % 2 else rgb("ff8a5c"))
    sc.light(120, 41, 16, rgb("ffd23f"), strength=0.7)
    d.rectangle([136, 43, 146, 50], fill=WOOD, outline=WOOD_DK)
    for bx in (138, 141, 144):
        sc.px(bx, 42, GOLD_HI)
        sc.px(bx, 43, rgb("fff6c0"))
    # 櫃台：木頭，三塊布條（愛心紅、卡片紫、招牌金）
    d.rectangle([2, 50, 149, base], fill=WOOD)
    d.rectangle([1, 50, 150, 51], fill=WOOD_HI)
    d.line([1, 52, 150, 52], fill=WOOD_DK)
    for x in range(10, 149, 9):
        d.line([x, 53, x, base - 1], fill=mix(WOOD, WOOD_DK, 0.5))
    for (x0, x1, c) in ((8, 45, rgb("c2452d")), (57, 94, rgb("7a4ac0")), (107, 143, rgb("d9a441"))):
        d.rectangle([x0, 53, x1, 60], fill=c, outline=mix(c, DARK, 0.5))
        d.line([x0 + 1, 54, x1 - 1, 54], fill=mix(c, (255, 255, 255), 0.35))
    # 柱子
    for (x0, x1) in posts:
        d.rectangle([x0, 14, x1, base], fill=DARK)
    # 大棚子
    stripe = 8
    for i in range(0, w):
        c = teal if (i // stripe) % 2 == 0 else CREAM
        d.line([i, 14, i, 24], fill=c)
        k = i % stripe
        if k not in (0, stripe - 1):
            sc.px(i, 25, mix(c, DARK, 0.18))
        if k in (3, 4):
            sc.px(i, 26, mix(c, DARK, 0.3))
    d.line([0, 14, w - 1, 14], fill=mix(teal, (255, 255, 255), 0.45))
    d.line([0, 24, w - 1, 24], fill=teal_dk)
    # 屋頂上的大招牌（字由遊戲寫上去）：深紅底、兩層金框、一圈燈泡
    d.rectangle([40, 1, 111, 14], fill=rgb("5c1b28"), outline=GOLD)
    d.rectangle([42, 3, 109, 12], outline=rgb("8a5a1e"))
    for i, bx in enumerate(range(42, 111, 4)):
        sc.px(bx, 0, GOLD_HI if i % 2 == 0 else rgb("ff8a5c"))
        sc.light(bx, 0, 4, rgb("ffd23f"), strength=0.5)
    d.rectangle([36, 8, 39, 14], fill=DARK)
    d.rectangle([112, 8, 115, 14], fill=DARK)
    # 掛在棚子下的紅燈籠
    for lx in (26, 76, 126):
        sc.lantern(lx, 29, 2)
    for lx in (8, 143):
        sc.lantern(lx, 9, 3)
    # 暖光
    for lx in (26, 76, 126):
        sc.light(lx, 40, 30, rgb("ffb85c"), strength=0.8)
    # 地上：兩邊的木箱和水桶（中間會被三張選項蓋住）
    for (x0, y0) in ((1, 86), (8, 90), (141, 86), (134, 90)):
        d.rectangle([x0, y0, x0 + 9, y0 + 9], fill=WOOD, outline=WOOD_DK)
        d.line([x0, y0, x0 + 9, y0 + 9], fill=WOOD_DK)
    return flat(sc)


def main():
    made = {}
    made["street"] = street()
    made["supply"] = supply()
    os.makedirs(OUT, exist_ok=True)
    for k in ("street", "supply"):
        im = made[k]
        im.resize((im.width * S, im.height * S), Image.NEAREST).save(os.path.join(OUT, k + ".png"))
    for kind in HEROES:
        made["stall_%s_back" % kind] = stall_back(kind).save("stall_%s_back" % kind)
        made["stall_%s_front" % kind] = stall_front(kind).save("stall_%s_front" % kind)
    made["gate_back"] = gate_back().save("gate_back")
    made["gate_front"] = gate_front().save("gate_front")
    made["fire_a"] = fire(0).save("fire_a")
    made["fire_b"] = fire(1).save("fire_b")
    print("OK：art/wheel 產生 %d 張" % len(made))
    if "--preview" in sys.argv:
        out_dir = sys.argv[sys.argv.index("--preview") + 1]
        os.makedirs(out_dir, exist_ok=True)
        k = 6
        sheet = Image.new("RGBA", (max(STREET_W, 6 * (STALL_W + 4)) * k + 20, (VH * 2 + STALL_H + GATE_H + SUP_H + 40) * k), (20, 15, 48, 255))
        st = made["street"].resize((STREET_W * k, VH * k), Image.NEAREST)
        sheet.paste(st, (10, 10))
        y = 10 + VH * k + 10
        for i, kind in enumerate(HEROES):   # 攤位疊在街景上看效果
            bg = made["street"].crop((i * 40, 0, i * 40 + STALL_W + 4, VH)).convert("RGBA")
            bg.alpha_composite(made["stall_%s_back" % kind], (2, VH - STALL_H - 4))
            bg.alpha_composite(made["stall_%s_front" % kind], (2, VH - STALL_H - 4))
            sheet.paste(bg.resize((bg.width * k, bg.height * k), Image.NEAREST), (10 + i * (STALL_W + 6) * k, y))
        y += VH * k + 10
        bg = made["street"].crop((0, 0, GATE_W + 20, VH)).convert("RGBA")
        bg.alpha_composite(made["gate_back"], (10, VH - GATE_H - 2))
        bg.alpha_composite(made["gate_front"], (10, VH - GATE_H - 2))
        bg.alpha_composite(made["fire_a"], (10 + 0, VH - GATE_H - 2 + 27))
        bg.alpha_composite(made["fire_b"], (10 + 72, VH - GATE_H - 2 + 27))
        sheet.paste(bg.resize((bg.width * k, bg.height * k), Image.NEAREST), (10, y))
        sp = made["supply"].resize((SUP_W * k, SUP_H * k), Image.NEAREST)
        sheet.paste(sp, (10 + (GATE_W + 30) * k, y))
        sheet.save(os.path.join(out_dir, "wheel_preview.png"))


if __name__ == "__main__":
    main()
