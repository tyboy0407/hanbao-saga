# -*- coding: utf-8 -*-
"""憨包戰紀 — 夜市背景：主選單一張（夜市街景）、對戰一張（擂台四周的攤位和圍觀的人）。

    python tools/gen_bg.py            產生 art/bg/menu.png、arena.png，和各兩張會閃的光暈（*_glow_a.png、*_glow_b.png）
    python tools/gen_bg.py --preview 目錄   另外輸出放大四倍、疊好光暈的檢查圖

畫布 320x180，遊戲裡放大四倍（跟卡圖差不多的像素大小）。全部用程式畫，沒有用任何外部素材。
底圖是不會動的部分；光暈（燈籠、燈泡、攤位裡的燈）分成 a、b 兩張，遊戲裡各自一階一階地變亮變暗，看起來像燈在閃。
"""
import math
import os
import random
import sys

from PIL import Image, ImageDraw

W, H = 320, 180
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "art", "bg")

BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]


def rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def mix(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


class Scene:
    def __init__(self, seed):
        self.img = Image.new("RGB", (W, H), rgb("140f30"))
        self.d = ImageDraw.Draw(self.img)
        self.glow = [Image.new("RGBA", (W, H), (0, 0, 0, 0)), Image.new("RGBA", (W, H), (0, 0, 0, 0))]
        self.rnd = random.Random(seed)
        self.n_glow = 0

    # ---- 基本形狀
    def px(self, x, y, c):
        if 0 <= x < W and 0 <= y < H:
            self.img.putpixel((int(x), int(y)), c)

    def rect(self, x0, y0, x1, y1, c):
        self.d.rectangle([x0, y0, x1, y1], fill=c)

    def bands(self, y0, y1, stops):
        """由上到下的漸層，顏色之間用 4x4 的網點過渡（像素圖不做平滑漸層）。stops：[(位置 0～1, 顏色)]"""
        for y in range(y0, y1 + 1):
            t = (y - y0) / max(1, y1 - y0)
            for i in range(len(stops) - 1):
                if stops[i][0] <= t <= stops[i + 1][0]:
                    k = (t - stops[i][0]) / max(1e-6, stops[i + 1][0] - stops[i][0])
                    for x in range(W):
                        self.img.putpixel((x, y), stops[i + 1][1] if k * 16 > BAYER[y % 4][x % 4] + 0.5 else stops[i][1])
                    break

    def dither_rect(self, x0, y0, x1, y1, c, level):
        """level 0～16：網點蓋多少。"""
        for y in range(max(0, y0), min(H, y1 + 1)):
            for x in range(max(0, x0), min(W, x1 + 1)):
                if level > BAYER[y % 4][x % 4]:
                    self.img.putpixel((x, y), c)

    def light(self, x, y, r, c, which=None, strength=1.0):
        """一圈三階的光暈，畫在會閃的那一層（不描邊、只用三種透明度）。"""
        if which is None:
            which = self.n_glow % 2
            self.n_glow += 1
        g = ImageDraw.Draw(self.glow[which])
        for k, a in ((1.0, 26), (0.66, 44), (0.36, 70)):
            rr = r * k
            g.ellipse([x - rr, y - rr * 0.9, x + rr, y + rr * 0.9], fill=c + (int(a * strength),))

    # ---- 夜市的東西
    def lantern(self, x, y, r, glow=True):
        """紅燈籠：中心在 (x, y)，r 是半徑（2～6）。"""
        d = self.d
        red, dark, hot = rgb("e8413a"), rgb("8f1f2a"), rgb("ffb35c")
        d.ellipse([x - r, y - r, x + r, y + r], fill=red, outline=dark)
        if r >= 3:
            d.line([x, y - r + 1, x, y + r - 1], fill=rgb("ff6a4d"))
            d.rectangle([x - r // 2, y - r - 1, x + r // 2, y - r], fill=rgb("f2c14e"))
            d.rectangle([x - r // 2, y + r, x + r // 2, y + r + 1], fill=rgb("f2c14e"))
            d.line([x, y + r + 2, x, y + r + 2 + r // 2], fill=rgb("f2c14e"))
            self.px(x - r // 2, y - r // 2, hot)
        else:
            self.px(x, y, rgb("ff8a5c"))
        if glow:
            self.light(x, y, r * 3.2 + 2, rgb("ff8a4a"))

    def string_lights(self, x0, y0, x1, y1, sag, n, size=1, glow=True):
        cols = [rgb("ffd166"), rgb("ff6b6b"), rgb("6bdcff"), rgb("9dff9d")]
        last = None
        for i in range(n * 4 + 1):
            t = i / (n * 4)
            x = x0 + (x1 - x0) * t
            y = y0 + (y1 - y0) * t + sag * 4 * t * (1 - t)
            if last:
                self.d.line([last, (x, y)], fill=rgb("0e0a22"))
            last = (x, y)
        for i in range(n + 1):
            t = i / n
            x = int(round(x0 + (x1 - x0) * t))
            y = int(round(y0 + (y1 - y0) * t + sag * 4 * t * (1 - t)))
            c = cols[i % 4]
            if size >= 2:
                self.rect(x - 1, y + 1, x, y + 2, c)
                self.px(x - 1, y + 1, mix(c, (255, 255, 255), 0.5))
            else:
                self.px(x, y + 1, c)
            if glow and (size >= 2 or i % 2 == 0):
                self.light(x, y + 1, 3 + size * 2, c, strength=0.8)

    def person(self, x, base, h, body, rim=None, hat=None):
        """背對或側對鏡頭的人影：x 是中間，base 是腳底，h 是身高。"""
        d = self.d
        head = max(2, int(h * 0.26))
        sh = max(2, int(h * 0.34))          # 肩寬的一半
        top = base - h
        hx0, hx1 = x - head // 2 - (head % 2), x + head // 2
        d.ellipse([hx0, top, hx1, top + head], fill=body)
        neck = top + head
        drop = max(2, sh // 2)   # 肩膀是圓的，不是方的
        d.ellipse([x - sh, neck - 1, x + sh, neck - 1 + drop * 2], fill=body)
        d.rectangle([x - sh, neck - 1 + drop, x + sh, base], fill=body)
        d.rectangle([x - max(1, head // 4), neck - 1, x + max(1, head // 4), neck + 1], fill=body)
        if hat:
            d.rectangle([hx0 - 1, top, hx1 + 1, top + max(1, head // 3)], fill=hat)
        if rim:
            d.line([x + sh, neck - 1 + drop, x + sh, base - 1], fill=rim)
            if sh >= 6:
                d.arc([x - sh, neck - 1, x + sh, neck - 1 + drop * 2], 280, 360, fill=rim)
            d.point([(hx1, top + 1), (hx1, top + 2)], fill=rim)

    def stall(self, x, base, w, h, awn, sign, seed=0, lit=True, vendor=True):
        """正面的攤位：x 是左邊，base 是地面，w、h 是整個攤位的寬高。awn：棚子條紋的顏色，sign：招牌底色。"""
        d = self.d
        r = random.Random(seed)
        cream, dark = rgb("fff1d0"), rgb("1a1230")
        sign_h = max(3, int(h * 0.17))
        awn_h = max(3, int(h * 0.17))
        top = base - h
        post = max(1, w // 26)
        # 裡面：暖色的燈光
        in_top = top + sign_h + awn_h - 1
        counter_h = max(3, int(h * 0.26))
        in_bot = base - counter_h
        warm1, warm2 = rgb("ffd98a"), rgb("f2a04e")
        for y in range(in_top, in_bot + 1):
            t = (y - in_top) / max(1, in_bot - in_top)
            d.line([x + post, y, x + w - post - 1, y], fill=mix(warm1, warm2, t) if lit else rgb("2a2040"))
        # 掛著的東西（香腸、糖葫蘆、燈泡）
        if w >= 26:
            for i in range(w // 9):
                hx = x + post + 3 + i * 9 + r.randint(-1, 1)
                hl = r.randint(2, max(3, (in_bot - in_top) // 3))
                c = r.choice([rgb("c2452d"), rgb("8f3a1e"), rgb("e86a3a"), rgb("d9a441")])
                d.line([hx, in_top, hx, in_top + hl], fill=c)
                d.line([hx + 1, in_top + 1, hx + 1, in_top + hl], fill=mix(c, dark, 0.35))
        # 老闆的影子
        if vendor and w >= 14:
            vx = x + w // 2 + r.randint(-w // 6, w // 6)
            vh = max(5, int((in_bot - in_top) * 0.8))
            self.person(vx, in_bot + 1, vh, rgb("5a3524"), hat=rgb("f4ead2") if r.random() < 0.6 else None)
        # 櫃台
        wood, wood_hi, wood_dk = rgb("7a4a2e"), rgb("c98a4a"), rgb("4a2a20")
        d.rectangle([x, in_bot, x + w - 1, base], fill=wood)
        d.line([x, in_bot, x + w - 1, in_bot], fill=wood_hi)
        d.line([x, base, x + w - 1, base], fill=wood_dk)
        if w >= 20:   # 櫃台上的東西
            for i in range(w // 7):
                cx = x + 3 + i * 7 + r.randint(0, 2)
                c = r.choice([rgb("ffcf5c"), rgb("e8413a"), rgb("8fd8a0"), rgb("f4ead2"), rgb("ff9a5c")])
                d.rectangle([cx, in_bot - 2, cx + 2, in_bot - 1], fill=c)
                self.px(cx, in_bot - 2, mix(c, (255, 255, 255), 0.5))
            # 櫃台正面：價目表
            mx0 = x + w // 5
            d.rectangle([mx0, in_bot + 2, mx0 + w // 3, base - 2], fill=rgb("f4ead2"))
            for yy in range(in_bot + 3, base - 2, 2):
                d.line([mx0 + 1, yy, mx0 + w // 3 - 1 - r.randint(0, 2), yy], fill=rgb("b3261e") if yy == in_bot + 3 else rgb("6a5a4a"))
        # 柱子
        d.rectangle([x, top + sign_h, x + post - 1, base], fill=dark)
        d.rectangle([x + w - post, top + sign_h, x + w - 1, base], fill=dark)
        # 棚子：一條一條的，下面是波浪邊
        ay = top + sign_h
        stripe = max(2, w // 10)
        for i in range(-2, w + 2):
            c = awn if (i // stripe) % 2 == 0 else cream
            d.line([x - 1 + i, ay, x - 1 + i, ay + awn_h - 2], fill=c if 0 <= i < w + 2 else c)
            if (i % stripe) not in (0, stripe - 1) or stripe <= 2:
                self.px(x - 1 + i, ay + awn_h - 1, mix(c, dark, 0.25))
        d.line([x - 2, ay, x + w + 1, ay], fill=mix(awn, (255, 255, 255), 0.3))
        d.line([x - 2, ay + awn_h - 2, x + w + 1, ay + awn_h - 2], fill=mix(awn, dark, 0.35))
        # 招牌：底色、黃框、幾塊「字」、一排小燈泡
        d.rectangle([x + 1, top, x + w - 2, top + sign_h - 1], fill=sign, outline=rgb("f2c14e"))
        n_glyph = max(2, w // 9)
        gw = max(2, sign_h - 4)
        gap = (w - 4 - n_glyph * gw) / (n_glyph + 1)
        for i in range(n_glyph):
            gx = int(x + 2 + gap + i * (gw + gap))
            d.rectangle([gx, top + min(2, sign_h - 2), gx + gw - 1, max(top + min(2, sign_h - 2), top + sign_h - 3)], fill=cream)
            if gw >= 3:   # 假的筆畫
                self.px(gx + r.randint(0, gw - 1), top + 2 + r.randint(0, max(0, sign_h - 5)), sign)
                self.px(gx + r.randint(0, gw - 1), top + 2 + r.randint(0, max(0, sign_h - 5)), sign)
        if lit:
            self.light(x + w / 2, (in_top + in_bot) / 2, w * 0.62, rgb("ffb85c"), strength=0.9)

    def steam(self, x, y, n=5):
        for i in range(n):
            sx = x + int(math.sin(i * 1.7) * 2)
            self.dither_rect(sx - 1, y - i * 3 - 2, sx + 1 + i % 2, y - i * 3, rgb("cfc6e6"), 7 - i)

    def save(self, name):
        os.makedirs(OUT, exist_ok=True)
        self.img.save(os.path.join(OUT, name + ".png"))
        for i, g in enumerate(self.glow):
            g.save(os.path.join(OUT, "%s_glow_%s.png" % (name, "ab"[i])))

    def preview(self, out_dir, name, dim=0.0):
        im = self.img.convert("RGBA")
        for g in self.glow:
            im = Image.alpha_composite(im, g)
        if dim > 0:
            im = Image.alpha_composite(im, Image.new("RGBA", (W, H), (13, 10, 28, int(255 * dim))))
        im.resize((W * 4, H * 4), Image.NEAREST).save(os.path.join(out_dir, name + "_preview.png"))


# ============================================================ 主選單：夜市街景

def draw_menu():
    s = Scene(7)
    d = s.d
    r = s.rnd
    HZ = 104   # 地平線
    # 夜空
    s.bands(0, HZ, [(0.0, rgb("120e2e")), (0.45, rgb("1d1545")), (0.8, rgb("3a2060")), (1.0, rgb("6a2f5e"))])
    for i in range(70):
        x, y = r.randint(0, W - 1), r.randint(0, 70)
        s.px(x, y, rgb("fff6d6") if i % 9 == 0 else rgb("8f86c8"))
    # 月亮
    d.ellipse([244, 16, 262, 34], fill=rgb("ffe9a8"), outline=rgb("d9b96a"))
    for cx, cy in ((249, 22), (256, 28), (252, 30)):
        d.rectangle([cx, cy, cx + 1, cy + 1], fill=rgb("e6cd85"))
    s.light(253, 25, 22, rgb("ffe9a8"), which=0, strength=0.6)
    # 雲
    for cx, cy, cw in ((40, 30, 34), (200, 44, 40), (120, 20, 26)):
        s.dither_rect(cx, cy, cx + cw, cy + 2, rgb("2c2058"), 9)
        s.dither_rect(cx + 5, cy - 2, cx + cw - 8, cy, rgb("2c2058"), 6)
    # 遠處的樓房
    x = 0
    while x < W:
        bw, bh = r.randint(10, 22), r.randint(12, 34)
        d.rectangle([x, HZ - bh, x + bw, HZ], fill=rgb("1a1338"))
        for wy in range(HZ - bh + 3, HZ - 3, 4):
            for wx in range(x + 2, x + bw - 1, 3):
                if r.random() < 0.3:
                    s.px(wx, wy, rgb("ffd166") if r.random() < 0.7 else rgb("8fd0ff"))
        x += bw + r.randint(0, 3)
    # 街底的牌樓
    gx0, gx1, gy = 134, 186, 74
    pil = rgb("a8262c")
    d.rectangle([gx0 + 3, gy + 8, gx0 + 6, HZ + 2], fill=pil)
    d.rectangle([gx1 - 6, gy + 8, gx1 - 3, HZ + 2], fill=pil)
    d.line([gx0 + 6, gy + 9, gx0 + 6, HZ + 2], fill=rgb("6a1620"))
    d.line([gx1 - 3, gy + 9, gx1 - 3, HZ + 2], fill=rgb("6a1620"))
    roof, roof_hi = rgb("2a5c5a"), rgb("4c9a8c")
    d.polygon([(gx0 - 4, gy + 8), (gx0 + 2, gy + 3), (gx1 - 2, gy + 3), (gx1 + 4, gy + 8)], fill=roof)
    d.line([gx0 + 2, gy + 3, gx1 - 2, gy + 3], fill=roof_hi)
    d.line([gx0 - 4, gy + 8, gx0 - 6, gy + 6], fill=roof)
    d.line([gx1 + 4, gy + 8, gx1 + 6, gy + 6], fill=roof)
    d.polygon([(gx0 + 8, gy + 3), (gx0 + 13, gy - 2), (gx1 - 13, gy - 2), (gx1 - 8, gy + 3)], fill=roof)
    d.line([gx0 + 13, gy - 2, gx1 - 13, gy - 2], fill=roof_hi)
    d.rectangle([gx0 + 10, gy + 9, gx1 - 10, gy + 16], fill=rgb("b3261e"), outline=rgb("f2c14e"))   # 匾額
    for i in range(3):
        d.rectangle([gx0 + 16 + i * 8, gy + 11, gx0 + 20 + i * 8, gy + 14], fill=rgb("ffe9a8"))
    for lx in (gx0 + 12, 160, gx1 - 12):
        s.lantern(lx, gy + 21, 2)
    # 地面：越近越亮的路，中間一條被燈照亮
    s.bands(HZ, H - 1, [(0.0, rgb("3a2448")), (0.3, rgb("2c1d40")), (1.0, rgb("1c1430"))])
    d.polygon([(150, HZ), (170, HZ), (236, H), (84, H)], fill=rgb("3a2a52"))
    for i, (xa, xb) in enumerate(((155, 108), (165, 212), (160, 160))):   # 地磚的線
        d.line([xa, HZ, xb, H], fill=rgb("2a1d42"))
    for y in (110, 118, 130, 148, 172):
        half = 10 + (y - HZ) * 0.87
        d.line([160 - half, y, 160 + half, y], fill=rgb("2a1d42"))
    # 兩邊的攤位：由遠到近
    palette = [(rgb("d9453a"), rgb("b3261e")), (rgb("3a7bd5"), rgb("27508f")), (rgb("e6a82e"), rgb("8f5a14")), (rgb("3fa36a"), rgb("1f6a44"))]
    rows = [(118, 108, 20, 24), (90, 112, 30, 32), (50, 120, 44, 46), (-10, 136, 66, 68)]
    for i, (x, base, w, h) in enumerate(rows):
        a, sg = palette[i % 4]
        s.stall(x, base, w, h, a, sg, seed=10 + i)
        a, sg = palette[(i + 2) % 4]
        s.stall(W - x - w, base, w, h, a, sg, seed=20 + i)
        # 攤位前面地上的光
        s.dither_rect(x + 2, base + 1, x + w + 6, base + 3 + i, rgb("7a4a4a"), 6)
        s.dither_rect(W - x - w - 6, base + 1, W - x - 3, base + 3 + i, rgb("7a4a4a"), 6)
        if i >= 1:
            s.lantern(x + w + 2, base - h + 6 + i, i + 1)
            s.lantern(W - x - w - 3, base - h + 6 + i, i + 1)
    s.steam(74, 92)
    s.steam(W - 70, 90)
    s.steam(26, 84, 6)
    # 掛過街的燈串
    s.string_lights(126, 82, 194, 82, 2, 8, 1)
    s.string_lights(96, 70, 224, 70, 4, 12, 1)
    s.string_lights(52, 52, 268, 52, 7, 14, 2)
    s.string_lights(-6, 28, 326, 28, 10, 16, 2)
    # 逛街的人：遠的小、近的大
    dark, mid = rgb("171028"), rgb("241a3d")
    for i in range(26):
        t = r.random() ** 1.6
        y = int(HZ + 4 + t * 30)
        hgt = int(7 + t * 16)
        spread = 14 + (y - HZ) * 1.6
        x = int(160 + r.uniform(-spread, spread))
        s.person(x, y, hgt, mid if t < 0.4 else dark, rim=rgb("c9744a") if r.random() < 0.5 else None)
    # 最前面幾個大人影（只看得到肩膀以上）
    for x, hgt in ((36, 60), (104, 50), (222, 54), (290, 62), (160, 40)):
        s.person(x, H + hgt // 3, hgt, rgb("0f0a1e"), rim=rgb("8a4a3a"))
    return s


# ============================================================ 對戰：擂台四周

BOARD = (24, 34, 274, 114)   # 擂台（main.gd 的 BOARD_RECT 除以四）


def draw_arena():
    s = Scene(11)
    d = s.d
    r = s.rnd
    bx0, by0, bx1, by1 = BOARD
    # 地面：深色的柏油和地磚，擂台四周被燈照亮
    s.rect(0, 0, W - 1, H - 1, rgb("1a1330"))
    for y in range(0, H, 12):
        d.line([0, y, W - 1, y], fill=rgb("1f1738"))
    for x in range(0, W, 16):
        for y in range(0, H, 24):
            d.line([x + (8 if (y // 12) % 2 else 0), y, x + (8 if (y // 12) % 2 else 0), y + 11], fill=rgb("1f1738"))
    for grow, c in ((12, rgb("221838")), (8, rgb("2c1d3e")), (4, rgb("3a2442"))):   # 一圈一圈的暖光，不用網點（邊緣才乾淨）
        d.rounded_rectangle([bx0 - grow, by0 - grow, bx1 + grow, by1 + grow], radius=grow, fill=c)
    # 後面一整排攤位（擂台上方）
    palette = [(rgb("d9453a"), rgb("b3261e")), (rgb("3a7bd5"), rgb("27508f")), (rgb("e6a82e"), rgb("8f5a14")), (rgb("3fa36a"), rgb("1f6a44")),
        (rgb("c0508f"), rgb("7a2a5a"))]
    x = -6
    i = 0
    while x < W:
        w = 50 + (i * 7) % 12
        a, sg = palette[i % 5]
        s.stall(x, 32, w, 34, a, sg, seed=40 + i)
        x += w + 4
        i += 1
    # 攤位和擂台之間的人：看熱鬧的後腦勺
    for i in range(20):
        px_ = int(8 + i * 16 + r.randint(-3, 3))
        if 136 < px_ < 184:
            continue   # 對手的攤販站這裡
        s.person(px_, 34 + r.randint(0, 2), 9 + r.randint(0, 3), rgb("120c24"), rim=rgb("8a4a3a") if i % 3 == 0 else None)
    # 擂台四個角的柱子和紅燈籠
    for cx, cy in ((bx0 - 3, by0 - 4), (bx1 + 1, by0 - 4), (bx0 - 3, by1 - 2), (bx1 + 1, by1 - 2)):
        d.rectangle([cx, cy, cx + 2, cy + 9], fill=rgb("f4ead2"))
        d.rectangle([cx, cy + 2, cx + 2, cy + 3], fill=rgb("d9453a"))
        d.rectangle([cx, cy + 6, cx + 2, cy + 7], fill=rgb("d9453a"))
        d.rectangle([cx - 1, cy - 1, cx + 3, cy], fill=rgb("f2c14e"))
        d.line([cx + 2, cy + 1, cx + 2, cy + 9], fill=rgb("b8a888"))
    # 兩邊：竹竿上掛的燈籠（左邊大多被出牌紀錄蓋住，右邊是牌庫和按鈕，所以只點綴）
    for x, ys in ((11, (120, 134)), (W - 12, (122,))):
        d.line([x, 116, x, 150], fill=rgb("3a2a24"))
        for y in ys:
            s.lantern(x, y, 4)
    # 下面：地上的暖光、塑膠椅、兩邊圍觀的人
    for x, y, c in ((100, 136, rgb("d9453a")), (212, 138, rgb("3a7bd5")), (120, 160, rgb("3a7bd5")), (196, 162, rgb("d9453a"))):
        d.rectangle([x, y, x + 7, y + 2], fill=c)   # 塑膠椅
        d.line([x, y, x + 7, y], fill=mix(c, (255, 255, 255), 0.4))
        d.line([x + 1, y + 3, x + 1, y + 7], fill=mix(c, (0, 0, 0), 0.4))
        d.line([x + 6, y + 3, x + 6, y + 7], fill=mix(c, (0, 0, 0), 0.4))
    crowd = rgb("0f0a1e")
    for row, (base, hgt, step) in enumerate(((150, 26, 17), (168, 34, 21), (190, 46, 26))):
        for side in (0, 1):
            n = 3 + row
            for i in range(n):
                x = int(4 + i * step + r.randint(-2, 2) + row * 3)
                if x > 96:
                    continue
                if side:
                    x = W - x
                s.person(x, base + r.randint(0, 3), hgt + r.randint(-2, 2), crowd if row else rgb("17102a"),
                    rim=rgb("8a4a3a") if (i + row) % 2 == 0 else None, hat=rgb("2a2040") if (i + row) % 4 == 1 else None)
    # 橫過上面的燈串（最上面那一條遊戲自己會畫）
    s.string_lights(-4, 40, 22, 46, 1, 3, 1)
    s.string_lights(276, 46, 324, 40, 1, 3, 1)
    return s


def main():
    menu = draw_menu()
    arena = draw_arena()
    menu.save("menu")
    arena.save("arena")
    if "--preview" in sys.argv:
        out_dir = sys.argv[sys.argv.index("--preview") + 1]
        os.makedirs(out_dir, exist_ok=True)
        menu.preview(out_dir, "menu")
        arena.preview(out_dir, "arena")
        menu.preview(out_dir, "menu_dim", 0.5)
    print("art/bg: menu.png arena.png (+ glow a/b)")


if __name__ == "__main__":
    main()
