# -*- coding: utf-8 -*-
"""憨包戰紀 — 介面的邊框和底圖（夜市招牌風）：木頭招牌框、一排小燈泡、帆布底、菜單紙，還有每個模式一張自己的底圖。

    python tools/gen_ui.py                 產生 art/ui/*.png
    python tools/gen_ui.py --preview 目錄   另外輸出一張把全部東西排在一起的檢查圖

全部用程式畫，沒有用任何外部素材。邊框是九宮格（四個角不動、邊和中間重複鋪），先放大三倍再存檔（跟卡圖一樣的像素大小）；
模式底圖 112x108、放大四倍（跟背景一樣）。九宮格的邊界寫在 main.gd 的 UI_BOX。

可以染色的圖（btn、face）：灰色的地方在遊戲裡換成按鈕自己的顏色——200 是原色，比 200 亮的往白色靠，比 200 暗的變暗。
"""
import math
import os
import random
import sys

from PIL import Image, ImageDraw

import gen_bg
from gen_bg import rgb, mix

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "art", "ui")
S = 3          # 邊框放大幾倍
SCENE_S = 4    # 模式底圖放大幾倍
SW, SH = 112, 108

INK = rgb("3a2416")
WOOD_HI, WOOD, WOOD_DK, WOOD_LINE = rgb("d9a066"), rgb("a0683a"), rgb("6a3f24"), rgb("8a5530")
GOLD, GOLD_HI = rgb("d9a441"), rgb("ffe08a")
CANVAS, CANVAS_HI = rgb("241a3d"), rgb("2c2149")
BULB_OFF, BULB_OFF_HI = rgb("a8782a"), rgb("e8c060")
BULB_ON, BULB_GLOW = rgb("fff6c0"), rgb("ffd23f")
PAPER, PAPER_DK, PAPER_EDGE = rgb("f8ecc8"), rgb("e6d3a3"), rgb("8a5a2a")
CLEAR = (0, 0, 0, 0)


def a(c, alpha=255):
    return c + (alpha,)


def new(w, h):
    return Image.new("RGBA", (w, h), CLEAR)


def save(im, name, scale=S):
    os.makedirs(OUT, exist_ok=True)
    im.resize((im.width * scale, im.height * scale), Image.NEAREST).save(os.path.join(OUT, name + ".png"))
    return im


def corner_cut(im, steps=1):
    """把四個角削掉，變成像素的圓角。steps=2 是兩階的圓角。"""
    w, h = im.size
    cut = [(0, 0)] if steps == 1 else [(0, 0), (1, 0), (0, 1)]
    for (x, y) in cut:
        for (fx, fy) in ((x, y), (w - 1 - x, y), (x, h - 1 - y), (w - 1 - x, h - 1 - y)):
            im.putpixel((fx, fy), CLEAR)


# ============================================================ 木頭招牌框（有燈泡）：彈出視窗、模式大圖

FW, FH = 26, 20        # 左右各 5、中間 16（兩顆燈泡一組）；上 7、中間 8、下 5
F_L, F_T, F_R, F_B = 5, 7, 5, 5
BULB_X = (5 + 3, 5 + 11)   # 一組兩顆燈泡的中心
BULB_Y = 3


def wood_frame(fill):
    """fill：中間鋪帆布、上面不畫燈泡（彈出視窗的底，中間照原本的大小重複鋪）；
    不 fill：中間是空的、上面有燈泡（疊在最上面的框；燈泡要剛好排滿整數顆，所以會稍微拉寬）。
    兩張分開，是因為帆布的紋路一拉寬，一格一格的接縫就看得出來。"""
    im = new(FW, FH)
    d = ImageDraw.Draw(im)
    if fill:
        d.rectangle([F_L, F_T, FW - F_R - 1, FH - F_B - 1], fill=a(CANVAS, 244))
        for y in range(F_T, FH - F_B):
            for x in range(F_L, FW - F_R):
                if (x + y * 2) % 4 == 0:
                    im.putpixel((x, y), a(CANVAS_HI, 244))
    # 外框一圈墨線
    d.rectangle([0, 0, FW - 1, FH - 1], outline=a(INK))
    # 上面的橫樑（比較粗，燈泡裝在上面）
    d.rectangle([1, 1, FW - 2, 5], fill=a(WOOD))
    d.line([1, 1, FW - 2, 1], fill=a(WOOD_HI))
    d.line([1, 5, FW - 2, 5], fill=a(WOOD_DK))
    # 左右和下面的木條
    d.rectangle([1, 6, 3, FH - 2], fill=a(WOOD))
    d.rectangle([FW - 4, 6, FW - 2, FH - 2], fill=a(WOOD))
    d.rectangle([1, FH - 4, FW - 2, FH - 2], fill=a(WOOD))
    d.line([1, 1, 1, FH - 2], fill=a(WOOD_HI))
    d.line([FW - 2, 2, FW - 2, FH - 2], fill=a(WOOD_DK))
    d.line([2, FH - 2, FW - 2, FH - 2], fill=a(WOOD_DK))
    d.line([4, FH - 4, FW - 5, FH - 4], fill=a(WOOD_HI))
    # 裡面一圈金線
    d.rectangle([4, 6, FW - 5, FH - 5], outline=a(GOLD))
    d.line([4, 6, FW - 5, 6], fill=a(GOLD_HI))
    # 四個角的鉚釘
    for (x, y) in ((2, 3), (FW - 3, 3), (2, FH - 3), (FW - 3, FH - 3)):
        im.putpixel((x, y), a(GOLD_HI))
        im.putpixel((x, y + 1 if y < 5 else y - 1), a(WOOD_DK))
    # 沒亮的燈泡
    for bx in (() if fill else BULB_X):
        for (dx, dy) in ((0, -1), (-1, 0), (1, 0), (0, 1)):
            im.putpixel((bx + dx, BULB_Y + dy), a(BULB_OFF))
        im.putpixel((bx, BULB_Y), a(BULB_OFF_HI))
        im.putpixel((bx, BULB_Y + 2), a(WOOD_DK))
    corner_cut(im)
    return im


def bulb_glow(which):
    """亮著的燈泡（一組兩顆裡的第 which 顆），疊在框上面。"""
    im = new(FW, FH)
    bx = BULB_X[which]
    for dy in range(-3, 4):
        for dx in range(-3, 4):
            x, y = bx + dx, BULB_Y + dy
            if not (0 <= x < FW and 0 <= y < FH):
                continue
            r = math.hypot(dx, dy)
            if r <= 1.0:
                im.putpixel((x, y), a(BULB_ON))
            elif r <= 1.5:
                im.putpixel((x, y), a(BULB_GLOW, 235))
            elif r <= 2.3:
                im.putpixel((x, y), a(BULB_GLOW, 110))
            elif r <= 3.2 and (dx + dy) % 2 == 0:
                im.putpixel((x, y), a(BULB_GLOW, 60))
    return im


# ============================================================ 木條框的深色板子（各頁的說明框）

def board(alpha=236):
    """alpha：中間的帆布多不透明。原本半透明的框用淡一點的（board_soft），後面的夜市還看得到。"""
    w = 18   # 四邊各 5，中間 8
    im = new(w, w)
    d = ImageDraw.Draw(im)
    base = CANVAS if alpha > 200 else rgb("140e26")
    d.rectangle([4, 4, w - 5, w - 5], fill=a(base, alpha))
    for y in range(4, w - 4):
        for x in range(4, w - 4):
            if (x + y * 2) % 4 == 0:
                im.putpixel((x, y), a(mix(base, CANVAS_HI, 0.6), alpha))
    d.rectangle([0, 0, w - 1, w - 1], outline=a(INK))
    d.rectangle([1, 1, w - 2, w - 2], outline=a(WOOD))
    d.rectangle([2, 2, w - 3, w - 3], outline=a(WOOD_LINE))
    d.line([1, 1, w - 2, 1], fill=a(WOOD_HI))
    d.line([1, 1, 1, w - 2], fill=a(WOOD_HI))
    d.line([2, w - 2, w - 2, w - 2], fill=a(WOOD_DK))
    d.line([w - 2, 2, w - 2, w - 2], fill=a(WOOD_DK))
    d.rectangle([3, 3, w - 4, w - 4], outline=a(rgb("1a1230")))
    for (x, y) in ((2, 2), (w - 3, 2), (2, w - 3), (w - 3, w - 3)):
        im.putpixel((x, y), a(GOLD_HI))
    corner_cut(im)
    return im


# ============================================================ 菜單紙（模式大圖上放說明文字）

def paper():
    w = 14   # 四邊各 3，中間 8
    im = new(w, w)
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, w - 1, w - 1], fill=a(PAPER, 248), outline=a(PAPER_EDGE))
    d.line([1, 1, w - 2, 1], fill=a(rgb("fffaf0"), 248))
    d.line([1, w - 2, w - 2, w - 2], fill=a(PAPER_DK, 248))
    d.line([w - 2, 2, w - 2, w - 2], fill=a(PAPER_DK, 248))
    for (x, y) in ((4, 5), (8, 4), (9, 9), (5, 9)):   # 紙上的小斑點
        im.putpixel((x, y), a(mix(PAPER, PAPER_DK, 0.6), 248))
    corner_cut(im)
    return im


# ============================================================ 掛著的木牌（模式大圖的標題）

def plank():
    w, h = 20, 16   # 左右各 4；高度固定，不拉長
    im = new(w, h)
    d = ImageDraw.Draw(im)
    light, grain, edge = rgb("f6d79a"), rgb("e3b56e"), rgb("b8793e")
    d.rectangle([0, 0, w - 1, h - 1], fill=a(light), outline=a(INK))
    d.line([1, 1, w - 2, 1], fill=a(rgb("fff0c4")))
    d.line([1, h - 3, w - 2, h - 3], fill=a(grain))
    d.line([1, h - 2, w - 2, h - 2], fill=a(edge))
    d.line([1, 5, w - 2, 5], fill=a(mix(light, grain, 0.5)))
    d.line([1, 10, w - 2, 10], fill=a(mix(light, grain, 0.5)))
    for x in (2, w - 3):   # 兩邊的釘子
        im.putpixel((x, 7), a(INK))
        im.putpixel((x, 8), a(edge))
    corner_cut(im, 2)
    for (x, y) in ((1, 1), (w - 2, 1), (1, h - 2), (w - 2, h - 2)):
        im.putpixel((x, y), a(INK))
    return im


# ============================================================ 可以染色的：小按鈕（立體邊）、主選單的招牌

def gray(v):
    return (v, v, v, 255)


def btn():
    w, h = 12, 13   # 四邊各 4；最下面一列是影子（畫在按鈕的範圍外面）
    im = new(w, h)
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, w - 1, h - 2], fill=gray(200), outline=a(INK))
    d.line([1, 1, w - 2, 1], fill=gray(255))
    d.line([1, 2, 1, h - 4], fill=gray(228))
    d.line([1, h - 3, w - 2, h - 3], fill=gray(150))
    d.line([w - 2, 2, w - 2, h - 3], fill=gray(176))
    # 兩階的圓角
    for (x, y) in ((0, 0), (1, 0), (0, 1)):
        for (fx, fy) in ((x, y), (w - 1 - x, y), (x, h - 2 - y), (w - 1 - x, h - 2 - y)):
            im.putpixel((fx, fy), CLEAR)
    for (fx, fy) in ((1, 1), (w - 2, 1), (1, h - 3), (w - 2, h - 3)):
        im.putpixel((fx, fy), a(INK))
    for x in range(2, w - 1):
        im.putpixel((x, h - 1), (0, 0, 0, 96))
    return im


def face():
    w, h = 18, 19   # 四邊各 5；最下面一列是影子
    im = new(w, h)
    d = ImageDraw.Draw(im)
    b = h - 2
    d.rectangle([0, 0, w - 1, b], fill=gray(200), outline=a(INK))
    d.rectangle([1, 1, w - 2, b - 1], outline=a(WOOD))
    d.rectangle([2, 2, w - 3, b - 2], outline=a(WOOD_LINE))
    d.line([1, 1, w - 2, 1], fill=a(WOOD_HI))
    d.line([1, 1, 1, b - 1], fill=a(WOOD_HI))
    d.line([2, b - 1, w - 2, b - 1], fill=a(WOOD_DK))
    d.line([w - 2, 2, w - 2, b - 1], fill=a(WOOD_DK))
    d.line([3, 3, w - 4, 3], fill=gray(255))       # 漆面上緣的反光
    d.line([3, b - 3, w - 4, b - 3], fill=gray(160))
    for (x, y) in ((2, 2), (w - 3, 2), (2, b - 2), (w - 3, b - 2)):
        im.putpixel((x, y), a(GOLD_HI))
    for (x, y) in ((0, 0), (w - 1, 0), (0, b), (w - 1, b)):
        im.putpixel((x, y), CLEAR)
    for x in range(2, w - 1):
        im.putpixel((x, h - 1), (0, 0, 0, 96))
    return im


# ============================================================ 模式底圖

def scene(seed):
    gen_bg.W, gen_bg.H = SW, SH
    return gen_bg.Scene(seed)


def flat(sc):
    """把會閃的光暈疊回底圖（模式底圖不會動）。"""
    im = sc.img.convert("RGBA")
    for g in sc.glow:
        im = Image.alpha_composite(im, g)
    return im


def night_sky(sc, horizon, top="140f30", mid="2a1a52", low="5a2a5e"):
    sc.bands(0, horizon, [(0.0, rgb(top)), (0.6, rgb(mid)), (1.0, rgb(low))])
    for i in range(26):
        x, y = sc.rnd.randint(0, SW - 1), sc.rnd.randint(0, max(1, horizon - 14))
        sc.px(x, y, rgb("cfc6e6") if i % 3 else rgb("fff6c0"))


def ground(sc, y0, c0="3a2a4e", c1="1c1430"):
    sc.bands(y0, SH - 1, [(0.0, rgb(c0)), (0.35, rgb(c1)), (1.0, rgb("120c24"))])


def scene_solo():
    """電腦對戰：夜市的遊戲機台，螢幕裡的對手在等你。"""
    sc = scene(11)
    d = sc.d
    night_sky(sc, 52)
    # 後面一排攤位的影子
    for i, (x, w, awn) in enumerate(((-4, 30, "b3261e"), (28, 22, "2f7fb8"), (84, 34, "2f8f6a"))):
        sc.stall(x, 54, w, 26, rgb(awn), rgb("5c1b28"), seed=20 + i, lit=True, vendor=(i != 1))
    sc.dither_rect(0, 24, SW - 1, 54, rgb("1a1230"), 7)
    ground(sc, 55)
    sc.string_lights(-2, 14, 60, 20, 3, 7, size=1)
    sc.string_lights(58, 20, 114, 12, 3, 7, size=1)
    # 機台
    x0, y0, x1, y1 = 46, 24, 72, 66
    d.rectangle([x0, y0, x1, y1], fill=rgb("6b2a7a"), outline=rgb("1a1230"))
    d.rectangle([x0 + 1, y0 + 1, x0 + 2, y1 - 1], fill=rgb("9a4ab0"))
    d.rectangle([x0 + 3, y0 + 2, x1 - 3, y0 + 6], fill=rgb("ffd23f"), outline=rgb("1a1230"))   # 上面的燈箱
    for gx in range(x0 + 6, x1 - 5, 4):
        d.rectangle([gx, y0 + 4, gx + 1, y0 + 4], fill=rgb("b3261e"))
    d.rectangle([x0 + 4, y0 + 9, x1 - 4, y0 + 24], fill=rgb("123a4a"), outline=rgb("1a1230"))   # 螢幕
    d.rectangle([x0 + 5, y0 + 10, x1 - 5, y0 + 23], fill=rgb("1f6f86"))
    sc.dither_rect(x0 + 5, y0 + 10, x1 - 5, y0 + 15, rgb("4fd0e8"), 6)
    # 螢幕裡的對手：兩顆方眼睛、一張嘴
    for ex in (x0 + 9, x1 - 11):
        d.rectangle([ex, y0 + 14, ex + 2, y0 + 16], fill=rgb("fff6c0"))
        sc.px(ex + 1, y0 + 15, rgb("123a4a"))
    d.line([x0 + 10, y0 + 20, x1 - 10, y0 + 20], fill=rgb("fff6c0"))
    sc.px(x0 + 9, y0 + 19, rgb("fff6c0"))
    sc.px(x1 - 9, y0 + 19, rgb("fff6c0"))
    # 控制台：搖桿和按鈕
    d.polygon([(x0 - 2, y0 + 31), (x1 + 2, y0 + 31), (x1, y0 + 27), (x0, y0 + 27)], fill=rgb("3a1a4a"), outline=rgb("1a1230"))
    d.line([x0 + 7, y0 + 25, x0 + 7, y0 + 28], fill=rgb("cfc6e6"))
    d.rectangle([x0 + 6, y0 + 23, x0 + 8, y0 + 25], fill=rgb("e8413a"))
    for i, c in enumerate(("ffd23f", "7cfc8a", "ff8fb0")):
        d.rectangle([x0 + 14 + i * 3, y0 + 28, x0 + 15 + i * 3, y0 + 29], fill=rgb(c))
    d.rectangle([x0 + 6, y0 + 34, x1 - 6, y0 + 39], fill=rgb("4a1a5a"), outline=rgb("1a1230"))   # 投幣口
    d.rectangle([x0 + 12, y0 + 36, x0 + 14, y0 + 37], fill=rgb("ffd23f"))
    sc.light((x0 + x1) / 2, y0 + 16, 22, rgb("4fd0e8"), which=0, strength=1.2)
    sc.light((x0 + x1) / 2, y0 + 4, 12, rgb("ffd23f"), which=1)
    # 來挑戰的人（背影）
    sc.person(30, 70, 34, rgb("1a1230"), rim=rgb("4fd0e8"), hat=rgb("2a1a40"))
    sc.person(88, 68, 22, rgb("20163a"), rim=rgb("ffb85c"))
    sc.lantern(98, 14, 4)
    sc.lantern(12, 10, 3)
    return flat(sc)


def scene_online():
    """連線對戰：兩個攤位面對面，中間一條燈串和飛來飛去的訊號。"""
    sc = scene(12)
    d = sc.d
    night_sky(sc, 56, mid="1f2a5e", low="3a3a7a")
    # 月亮
    d.ellipse([49, 6, 63, 20], fill=rgb("fff1d0"))
    d.ellipse([53, 9, 56, 12], fill=rgb("e6d3a3"))
    sc.light(56, 13, 16, rgb("fff1d0"), which=0, strength=0.7)
    ground(sc, 58, "2a2a5a", "161436")
    sc.stall(2, 62, 40, 38, rgb("2f7fb8"), rgb("123a6a"), seed=31)
    sc.stall(70, 62, 40, 38, rgb("e8418a"), rgb("6a1a4a"), seed=32)
    sc.string_lights(40, 26, 72, 26, 3, 6, size=2)
    # 訊號：從兩邊往中間的一圈一圈
    for cx, sgn, col in ((44, 1, "6bdcff"), (68, -1, "ff9ad0")):
        for k, r in enumerate((4, 8, 12)):
            box = [cx - r, 44 - r, cx + r, 44 + r]
            if sgn > 0:
                d.arc(box, -40, 40, fill=rgb(col))
            else:
                d.arc(box, 140, 220, fill=rgb(col))
    for (x, y, c) in ((52, 40, "fff6c0"), (58, 46, "6bdcff"), (55, 50, "ff9ad0"), (60, 38, "fff6c0")):
        d.rectangle([x, y, x + 1, y + 1], fill=rgb(c))
    sc.light(56, 44, 14, rgb("b0a0ff"), which=1, strength=0.8)
    # 兩邊各站一個人
    sc.person(30, 72, 26, rgb("141030"), rim=rgb("6bdcff"))
    sc.person(82, 72, 26, rgb("141030"), rim=rgb("ff9ad0"), hat=rgb("2a1a40"))
    return flat(sc)


def scene_cut():
    """夜市黑白切：攤子的櫃台，砧板、菜刀、切好的小菜，上面掛著香腸。"""
    sc = scene(13)
    d = sc.d
    sc.bands(0, 50, [(0.0, rgb("5a2418")), (0.5, rgb("a04a22")), (1.0, rgb("e89a4a"))])
    # 上面的橫桿和掛著的東西
    d.rectangle([0, 15, SW - 1, 17], fill=rgb("3a2416"))
    d.line([0, 15, SW - 1, 15], fill=rgb("7a4a2e"))
    r = random.Random(5)
    for i in range(11):
        hx = 6 + i * 10 + r.randint(-1, 1)
        hl = r.randint(10, 17)
        c = (rgb("b83a2a"), rgb("8f2a1e"), rgb("d9643a"))[i % 3]
        d.line([hx, 18, hx, 20], fill=rgb("f4ead2"))
        d.rectangle([hx - 1, 20, hx + 1, 20 + hl], fill=c)
        d.line([hx - 1, 21, hx - 1, 19 + hl], fill=mix(c, (255, 255, 255), 0.35))
        d.line([hx - 1, 20 + hl // 2, hx + 1, 20 + hl // 2], fill=rgb("f4ead2"))
    # 燈泡
    for bx in (28, 84):
        d.line([bx, 0, bx, 9], fill=rgb("1a1230"))
        d.rectangle([bx - 1, 9, bx + 1, 12], fill=rgb("fff6c0"))
        sc.light(bx, 11, 22, rgb("ffd98a"), strength=1.2)
    # 櫃台
    d.rectangle([0, 50, SW - 1, SH - 1], fill=rgb("7a4a2e"))
    d.line([0, 50, SW - 1, 50], fill=rgb("d9a066"))
    d.line([0, 51, SW - 1, 51], fill=rgb("a0683a"))
    d.rectangle([0, 66, SW - 1, SH - 1], fill=rgb("4a2a20"))
    # 砧板（從上往下看一點點）
    d.polygon([(26, 64), (70, 64), (66, 52), (30, 52)], fill=rgb("e3b56e"), outline=rgb("3a2416"))
    d.line([31, 53, 65, 53], fill=rgb("f6d79a"))
    d.line([28, 62, 68, 62], fill=rgb("b8793e"))
    # 切好的香腸片
    for i, (sx, sy) in enumerate(((36, 57), (40, 56), (44, 57), (48, 56), (52, 57))):
        d.ellipse([sx, sy, sx + 3, sy + 3], fill=rgb("c2452d"), outline=rgb("6a1a14"))
        sc.px(sx + 1, sy + 1, rgb("ff9a7a"))
    # 菜刀
    d.polygon([(56, 44), (70, 44), (70, 53), (58, 53)], fill=rgb("cfd6e6"), outline=rgb("3a2416"))
    d.line([58, 45, 69, 45], fill=rgb("ffffff"))
    d.line([59, 52, 69, 52], fill=rgb("8d99ae"))
    d.rectangle([70, 45, 78, 47], fill=rgb("6a3f24"), outline=rgb("3a2416"))
    # 小菜盤
    for (px0, cols) in ((6, ("f4ead2", "fff6dc", "e6d3a3")), (78, ("7ac86a", "4a9a4a", "a8e08a"))):
        d.ellipse([px0, 55, px0 + 18, 63], fill=rgb("f8f4ff"), outline=rgb("3a2416"))
        d.ellipse([px0 + 2, 56, px0 + 16, 61], fill=rgb("d8cfee"))
        for k in range(5):
            cx = px0 + 4 + k * 2 + (k % 2)
            d.rectangle([cx, 55 - (k % 2), cx + 2, 58], fill=rgb(cols[k % 3]), outline=mix(rgb(cols[k % 3]), INK, 0.6))
    sc.steam(15, 52, 5)
    sc.steam(88, 52, 4)
    return flat(sc)


def scene_wheel():
    """無盡夜市車輪戰：一條看不到盡頭的夜市，對手一個接一個排在路上。"""
    sc = scene(14)
    d = sc.d
    vx, vy = 56, 34
    night_sky(sc, vy + 2, mid="3a1a52", low="8a2a5e")
    d.ellipse([46, 6, 66, 26], fill=rgb("fff1d0"))
    d.ellipse([52, 11, 56, 15], fill=rgb("e6d3a3"))
    d.ellipse([59, 17, 62, 20], fill=rgb("e6d3a3"))
    sc.light(56, 16, 22, rgb("ffd98a"), which=0, strength=0.9)
    ground(sc, vy + 2, "4a2a5a", "241640")
    # 路：往遠方縮小
    d.polygon([(vx - 2, vy + 2), (vx + 2, vy + 2), (SW - 12, SH - 1), (12, SH - 1)], fill=rgb("3a2a52"))
    for k in range(7):   # 路中間的線
        t0, t1 = (k / 7) ** 1.6, ((k + 0.5) / 7) ** 1.6
        y0, y1 = vy + 3 + t0 * (SH - vy), vy + 3 + t1 * (SH - vy)
        d.line([vx, y0, vx, y1], fill=rgb("8a7ab0"))
    # 兩邊的攤位：越遠越小
    awn = ("b3261e", "2f7fb8", "2f8f6a", "c98a1e", "8a3ab0")
    for side in (-1, 1):
        for k in range(5, -1, -1):
            t = (k + 1) / 6.0
            w = int(6 + (1 - t) * 26)
            h = int(7 + (1 - t) * 30)
            base = int(vy + 4 + (1 - t) ** 1.3 * 44)
            off = int(4 + (1 - t) ** 1.2 * 44)
            x = vx + side * off - (w if side < 0 else 0)
            sc.stall(x, base, w, h, rgb(awn[(k + (side > 0)) % 5]), rgb("5c1b28"), seed=40 + k + side, vendor=w >= 16)
    # 往遠方收攏的燈串
    for side in (-1, 1):
        sc.string_lights(vx + side * 3, vy - 4, vx + side * 60, 4, 4, 8, size=1)
    # 排隊的對手：越遠越小
    for k, (px0, base, h) in enumerate(((56, 44, 6), (51, 49, 9), (62, 55, 13), (46, 63, 18), (68, 72, 25))):
        sc.person(px0, base, h, rgb("1a1230") if k % 2 else rgb("241640"), rim=rgb("ffb85c") if h >= 9 else None,
                  hat=rgb("f4ead2") if k == 3 else None)
    return flat(sc)


def scene_story():
    """明星夜市戰役：攤開的地圖，一路往南的路線和一站一站的圖釘。"""
    sc = scene(15)
    d = sc.d
    sc.bands(0, SH - 1, [(0.0, rgb("3a2a1e")), (0.5, rgb("5a3a24")), (1.0, rgb("2a1a16"))])
    for y in range(0, SH, 9):   # 桌面的木紋
        d.line([0, y + 3, SW - 1, y + 3], fill=rgb("4a2f20"))
    # 地圖紙
    mx0, my0, mx1, my1 = 10, 18, 101, 66
    d.rectangle([mx0 + 2, my0 + 2, mx1 + 2, my1 + 2], fill=rgb("1a100c"))
    d.rectangle([mx0, my0, mx1, my1], fill=rgb("f0dcae"), outline=rgb("8a5a2a"))
    for x in range(mx0 + 23, mx1, 23):   # 摺痕
        d.line([x, my0 + 1, x, my1 - 1], fill=rgb("dcc48e"))
    sc.dither_rect(mx0 + 1, my0 + 1, mx1 - 1, my1 - 1, rgb("e6cf9c"), 3)
    # 海
    d.rectangle([mx0 + 3, my0 + 3, mx1 - 3, my1 - 3], fill=rgb("8fd0d8"))
    sc.dither_rect(mx0 + 3, my0 + 3, mx1 - 3, my1 - 3, rgb("7ac0d0"), 5)
    # 島：橫著放的番薯形（北邊在左、南邊在右，路線由左往右）
    land = [(18, 40), (22, 33), (30, 28), (42, 26), (56, 27), (70, 30), (82, 35), (92, 42), (95, 47), (90, 50),
            (80, 53), (66, 56), (50, 57), (36, 56), (26, 52), (20, 47)]
    d.polygon(land, fill=rgb("b8dc8a"), outline=rgb("4a7a4a"))
    # 中間一排山
    for (px0, py0, h) in ((34, 38, 5), (44, 36, 7), (55, 36, 8), (66, 38, 7), (76, 41, 5)):
        d.polygon([(px0 - h, py0 + h), (px0, py0 - 1), (px0 + h, py0 + h)], fill=rgb("6aa86a"), outline=rgb("3a6a4a"))
        sc.px(px0, py0, rgb("f8f4ff"))
    # 路線：沿著西邊（下緣）一站一站
    stops = [(24, 44), (31, 49), (39, 52), (47, 53), (55, 53), (63, 52), (71, 50), (79, 48), (86, 45), (91, 44)]
    for i in range(len(stops) - 1):
        (x0, y0), (x1, y1) = stops[i], stops[i + 1]
        for k in range(0, 5, 2):
            t = k / 5.0
            sc.px(int(x0 + (x1 - x0) * t), int(y0 + (y1 - y0) * t), rgb("b3261e"))
    for i, (x, y) in enumerate(stops):
        done = i < 4
        d.rectangle([x - 1, y - 1, x + 1, y + 1], fill=rgb("e8413a") if done else rgb("fff6c0"), outline=rgb("3a2416"))
    # 現在在哪：一面小旗
    fx, fy = stops[4]
    d.line([fx, fy - 9, fx, fy - 1], fill=rgb("3a2416"))
    d.polygon([(fx + 1, fy - 9), (fx + 7, fy - 7), (fx + 1, fy - 5)], fill=rgb("ffd23f"), outline=rgb("3a2416"))
    # 指北針（北邊在左）
    cx, cy = 88, 27
    d.ellipse([cx - 5, cy - 5, cx + 5, cy + 5], fill=rgb("fff6dc"), outline=rgb("8a5a2a"))
    d.polygon([(cx - 4, cy), (cx, cy - 2), (cx, cy + 2)], fill=rgb("e8413a"))
    d.polygon([(cx + 4, cy), (cx, cy - 2), (cx, cy + 2)], fill=rgb("8d99ae"))
    # 桌上的燈籠和一枚銅板
    sc.lantern(8, 12, 4)
    d.ellipse([96, 70, 104, 78], fill=rgb("f2c035"), outline=rgb("8a5a2a"))
    return flat(sc)


SCENES = {"solo": scene_solo, "online": scene_online, "cut": scene_cut, "wheel": scene_wheel, "story": scene_story}


# ============================================================ 輸出

def main():
    made = {}
    made["window"] = save(wood_frame(True), "window")
    made["sign"] = save(wood_frame(False), "sign")
    made["bulbs_a"] = save(bulb_glow(0), "bulbs_a")
    made["bulbs_b"] = save(bulb_glow(1), "bulbs_b")
    made["board"] = save(board(), "board")
    made["board_soft"] = save(board(168), "board_soft")
    made["paper"] = save(paper(), "paper")
    made["plank"] = save(plank(), "plank")
    made["btn"] = save(btn(), "btn")
    made["face"] = save(face(), "face")
    for k, fn in SCENES.items():
        made["mode_" + k] = save(fn(), "mode_" + k, SCENE_S)
    print("OK：art/ui 產生 %d 張" % len(made))
    if "--preview" in sys.argv:
        out_dir = sys.argv[sys.argv.index("--preview") + 1]
        os.makedirs(out_dir, exist_ok=True)
        sheet = Image.new("RGBA", (SW * SCENE_S * 5 + 60, SH * SCENE_S + 140), (20, 15, 48, 255))
        for i, k in enumerate(SCENES):
            im = made["mode_" + k].resize((SW * SCENE_S, SH * SCENE_S), Image.NEAREST)
            sheet.paste(im, (10 + i * (SW * SCENE_S + 10), 10))
        x = 10
        for k in ("window", "sign", "bulbs_a", "board", "paper", "plank", "btn", "face"):
            im = made[k].resize((made[k].width * 5, made[k].height * 5), Image.NEAREST)
            sheet.alpha_composite(im, (x, SH * SCENE_S + 24))
            x += im.width + 16
        sheet.save(os.path.join(out_dir, "ui_preview.png"))


if __name__ == "__main__":
    main()
