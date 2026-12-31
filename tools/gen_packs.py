# -*- coding: utf-8 -*-
"""憨包戰紀 — 卡包封面產生器。

卡包畫成一包夜市零食袋（上下有壓邊的鋁箔袋），64x90 的像素圖，遊戲裡放大 3～4 倍：

    art/pack/body.png      袋身，灰階。遊戲用系列的顏色去染（modulate）。
    art/pack/<款式>.png    印在袋子上的圖：一串燈泡、金框徽章和裡面的插畫、寫系列名的緞帶、掃過去的反光。
                           8 欄 x 4 列共 32 格動畫（每秒 8 格，跟動態卡面同一個節拍）。

徽章裡的角色直接拿動態卡面的動畫（tools/gen_anim.py）來用，所以改了卡面動畫之後要重跑這支。

    python tools/gen_packs.py                    產生 art/pack/*.png
    python tools/gen_packs.py --sheet <資料夾>    另外輸出檢查用的總覽圖和 GIF（需要 Pillow）
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_art as GA
import gen_anim as AN

PW, PH = 64, 90
FRAMES = 32
COLS = 8
CX, CY = 32, 38          # 徽章的圓心
TOOLS = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(TOOLS, "..", "art", "pack")

G0, G1, G2, G3 = "#5c5c66", "#a2a2ae", "#d6d6de", "#ffffff"   # 袋身的灰階：深影 / 影 / 底 / 亮
INKP = "#2a1e4a"          # 緞帶的深紫


def tri(f, period, phase=0):
    """0,0,...,1,1,...,0,0,...,-1,-1,... 的擺動（每一段停 period/4 格）。"""
    q = ((f + phase) % period) * 4 // period
    return (0, 1, 0, -1)[q]


# ============================================================ 袋身

def draw_body():
    s = GA.Sprite()
    body = GA.Pg([(4, 9), (59, 9), (61, 20), (62, 45), (61, 70), (59, 80), (4, 80), (2, 70), (1, 45), (2, 20)])
    s.shape(body, G2, o=False)
    # 左邊受光、右邊和底部背光
    for (x, y) in body:
        if x <= 5 and (x - 1, y) in body and (x - 2, y) not in body:
            pass
    left = {(x, y) for (x, y) in body if not all((x - k, y) in body for k in (1, 2, 3))}
    right = {(x, y) for (x, y) in body if not all((x + k, y) in body for k in (1, 2, 3, 4, 5))}
    s.shape(right, G1, o=False)
    s.shape({(x, y) for (x, y) in body if y >= 76}, G1, o=False)
    s.shape({(x, y) for (x, y) in right if y >= 74}, G0, o=False)
    s.shape(left, G3, o=False)
    # 袋子被壓邊拉出來的皺摺
    for (x0, y0, x1, y1, c) in (
            (10, 10, 12, 15, G1), (11, 10, 13, 15, G3), (21, 10, 22, 13, G1), (40, 10, 39, 13, G1), (41, 10, 40, 13, G3),
            (52, 10, 50, 15, G1), (53, 10, 51, 15, G3),
            (10, 79, 12, 75, G3), (22, 79, 23, 76, G1), (41, 79, 40, 76, G3), (52, 79, 50, 75, G1), (53, 79, 51, 75, G0)):
        s.shape(GA.L(x0, y0, x1, y1) & body, c, o=False)
    # 上下兩條壓邊：一條一條的直紋，邊緣是鋸齒
    for (y0, y1, teeth_y, inner_y) in ((2, 8, 1, 8), (81, 87, 88, 81)):
        seal = GA.R(5, y0, 58, y1)
        s.shape(seal, G2, o=False)
        s.shape({(x, y) for (x, y) in seal if x % 2 == 0}, G1, o=False)
        s.shape({(x, y) for (x, y) in seal if x % 2 == 1 and y in (y0, y0 + 1)}, G3, o=False)
        s.shape({(x, teeth_y) for x in range(5, 59) if x % 4 in (1, 2)}, G2, o=False)
        s.shape({(x, inner_y) for x in range(5, 59)}, G0, o=False)
        s.shape({(x, y) for (x, y) in seal if x >= 54}, G1, o=False)
        s.shape({(x, y) for (x, y) in seal if x >= 54 and x % 2 == 0}, G0, o=False)
    s.finish()
    return s


# ============================================================ 印在袋子上的圖

DISC = None       # 徽章裡面那個圓（在 build_all 裡、畫布換成大張之後才算）
BULBS = ("red", "yellow", "teal", "pink", "yellow", "teal", "red")


def string_lights(s, f):
    """袋子最上面那一串燈泡：一顆接一顆亮過去。"""
    wire = set()
    for x in range(5, 59):
        wire.add((x, 10 + int(round(3.2 * (1 - ((x - 31.5) / 27.0) ** 2)))))
    s.shape(wire, "K", o=False)
    for i, bx in enumerate((8, 16, 24, 32, 40, 48, 56)):
        by = 12 + int(round(3.2 * (1 - ((bx - 31.5) / 27.0) ** 2)))
        lit = (f // 2 + i) % 3 == 0
        ramp = BULBS[i]
        blob = {(bx, by), (bx - 1, by), (bx + 1, by), (bx, by + 1), (bx - 1, by + 1), (bx + 1, by + 1), (bx, by - 1), (bx, by + 2)}
        s.shape(blob, ramp + ("2" if lit else "1"), o=False)
        s.shape({(bx + 1, by + 1), (bx, by + 2)}, ramp + ("1" if lit else "0"), o=False)
        if lit:
            s.shape({(bx - 1, by)}, "W", o=False)


def medallion(s):
    s.shape(GA.E(CX, CY, 21.5, 21.5), "K", o=False)
    s.shape(GA.E(CX, CY, 20.5, 20.5), "yellow", o=False)
    # 金框上的鉚釘
    for k in range(12):
        a = math.radians(k * 30 + 15)
        s.shape({(int(CX + math.cos(a) * 18.6), int(CY + math.sin(a) * 18.6))}, "yellow0", o=False)
    s.shape(GA.E(CX, CY, 17.5, 17.5), "K", o=False)


def ribbon(s):
    band = GA.R(3, 64, 60, 73)
    s.shape(band, INKP, o=False)
    s.shape({(x, y) for (x, y) in band if y in (64, 73)}, "yellow1", o=False)
    s.shape({(x, y) for (x, y) in band if y == 72}, "#1c1434", o=False)
    s.erase({(3, 67), (3, 68), (3, 69), (3, 70), (4, 68), (4, 69), (60, 67), (60, 68), (60, 69), (60, 70), (59, 68), (59, 69)})
    # 緞帶下面的小星星
    s.shape({(32, 76), (31, 77), (32, 77), (33, 77), (32, 78)}, "yellow1", o=False)
    s.shape({(32, 77)}, "yellow2", o=False)
    for x in (24, 40):
        s.shape({(x, 77)}, "yellow1", o=False)
    for x in (17, 47):
        s.shape({(x, 77)}, "yellow0", o=False)


def fill(s, mask, spec):
    s.shape(mask & DISC, spec, o=False)


def stars(s, f, pts, spec="yellow2"):
    for i, (x, y) in enumerate(pts):
        if (f // 4 + i) % 3 != 0 and (x, y) in DISC:
            s.shape({(x, y)}, spec, o=False)


# ---- 各款徽章的背景（畫在圓裡面）和前景

def bg_lantern(s, f):
    fill(s, DISC, "#2a1e4a")
    fill(s, {(x, y) for (x, y) in DISC if y >= 47}, "#3b2a66")
    stars(s, f, [(22, 27), (42, 26), (46, 36), (19, 41), (24, 50), (41, 51), (36, 23)])
    # 主角：一顆憨憨的大燈籠（左右晃、會眨眼）
    dx = tri(f, 16)
    tdx = tri(f, 16, -1) + tri(f, 16, -2)        # 流蘇慢一拍、晃得更開
    s.shape(GA.L(CX, 19, CX + dx, 23), "yellow0", o=False)
    s.r(27 + dx, 23, 36 + dx, 26, "yellow")
    s.e(CX + dx, 37, 13, 11, "red")
    ribs = set()
    for y in range(27, 48):
        t = math.sqrt(max(0.0, 1 - ((y + 0.5 - 37) / 11.0) ** 2))
        for off in (-9.0, -4.5, 4.5, 9.0):
            ribs.add((int(round(CX + dx + off * t)), y))
    s.shape(ribs, "red0", o=False)
    s.shape({(23 + dx, 31), (24 + dx, 30), (25 + dx, 29), (23 + dx, 32)}, "red2", o=False)
    s.r(28 + dx, 48, 35 + dx, 50, "yellow")
    s.shape({(31 + dx, 51), (32 + dx, 51), (33 + dx, 51)}, "yellow1", o=False)
    for k in (-1, 0, 1):
        s.shape(GA.L(CX + dx + k, 52, CX + tdx + k, 57), "red1" if k else "red2", o=False)
    # 臉
    if f % FRAMES in (21, 22):
        s.shape({(26 + dx, 37), (27 + dx, 37), (28 + dx, 37), (35 + dx, 37), (36 + dx, 37), (37 + dx, 37)}, "K", o=False)
    else:
        s.shape({(27 + dx, 35), (27 + dx, 36), (27 + dx, 37), (36 + dx, 35), (36 + dx, 36), (36 + dx, 37)}, "K", o=False)
        s.shape({(27 + dx, 35), (36 + dx, 35)}, "W", o=False)
    s.shape({(24 + dx, 40), (25 + dx, 40), (38 + dx, 40), (39 + dx, 40)}, "pink1", o=False)
    s.shape({(30 + dx, 40), (31 + dx, 41), (32 + dx, 41), (33 + dx, 41), (34 + dx, 40)}, "K", o=False)


def bg_stall(s, f):
    fill(s, DISC, "#3a2440")
    fill(s, {(x, y) for (x, y) in DISC if y >= 42}, "#5a3040")
    stars(s, f, [(20, 38), (45, 40), (23, 46), (43, 47)], "yellow1")


def fg_stall(s, f):
    # 紅白條紋的棚子（擋在角色頭上）、底下的櫃檯
    awn = GA.R(13, 21, 51, 27) & DISC
    s.shape(awn, "red1", o=True)
    for x0 in (16, 24, 32, 40, 48):
        s.shape(GA.R(x0, 21, x0 + 3, 27) & DISC, "white1", o=False)
    s.shape({(x, y) for (x, y) in awn if y == 27}, "red0", o=False)
    for x0 in (16, 24, 32, 40, 48):
        s.shape({(x, 27) for x in range(x0, x0 + 4)} & DISC, "white0", o=False)
    for x0 in range(12, 52, 4):
        drop = {(x0 + 1, 28), (x0 + 2, 28)} & DISC
        s.shape(drop, "white1" if (x0 // 4) % 2 == 0 else "red1", o=True)
    counter = GA.R(14, 51, 50, 55) & DISC
    s.shape(counter, "brown", o=True)
    s.shape({(x, 51) for x in range(14, 51)} & DISC, "brown2", o=False)
    # 掛在棚子兩邊的小燈泡，一閃一閃
    for i, (x, y) in enumerate(((17, 31), (47, 31))):
        lit = (f // 4 + i) % 2 == 0
        s.shape({(x, y), (x, y + 1)}, "yellow2" if lit else "yellow0", o=True)


def bg_goldfish(s, f):
    fill(s, DISC, "#2e6cc8")
    fill(s, {(x, y) for (x, y) in DISC if y >= 32}, "#255bb0")
    fill(s, {(x, y) for (x, y) in DISC if y >= 44}, "#1d4a94")
    sh = (f // 4) % 4
    for (x, y, n) in ((19, 27, 4), (38, 25, 5), (42, 33, 3), (18, 36, 3), (28, 47, 4)):
        fill(s, {(x + sh + k, y) for k in range(n)}, "#5a9cf0")
    fill(s, GA.E(32, 59, 20, 8), "tan1")
    fill(s, {(24, 53), (33, 54), (41, 53), (29, 55)}, "tan0")
    for (x0, top) in ((20, 43), (45, 45)):
        weed = {(x0 + (1 if ((y + f // 4) % 4 < 2) else 0), y) for y in range(top, 54)}
        fill(s, weed, "green1")
        fill(s, {(x + 1, y) for (x, y) in weed if y % 3 == 0}, "green2")


def bg_ice(s, f):
    fill(s, DISC, "#345fb4")
    fill(s, {(x, y) for (x, y) in DISC if y >= 34}, "#4f86d6")
    fill(s, GA.E(32, 60, 22, 11), "ice2")
    fill(s, GA.E(22, 60, 12, 9), "ice1")
    stars(s, f, [(20, 30), (45, 28), (40, 22)], "W")


def fg_ice(s, f):
    # 飄雪：每格往下掉一格，32 格剛好繞一圈
    for i, (x, y0) in enumerate(((18, 3), (23, 17), (29, 9), (36, 25), (41, 5), (46, 14), (33, 30), (26, 22))):
        y = 22 + (y0 + f) % 32
        x2 = x + (1 if ((f + i * 3) // 4) % 2 else 0)
        if (x2, y) in DISC and s.px[y][x2] is not None and s.px[y][x2] != GA.K:
            s.px[y][x2] = GA.W


def bg_wok(s, f):
    fill(s, DISC, "#3a1018")
    fill(s, {(x, y) for (x, y) in DISC if y >= 40}, "#6a1a1e")
    # 底下的火舌：每 2 格換一次形狀
    v = (f // 2) % 4
    for i, x0 in enumerate(range(15, 51, 5)):
        h = (7, 10, 6, 9)[(i + v) % 4]
        fill(s, GA.Pg([(x0, 56), (x0 + 2 + (v + i) % 2, 56 - h), (x0 + 5, 56)]), "orange1")
        fill(s, GA.Pg([(x0 + 1, 56), (x0 + 2 + (v + i) % 2, 56 - h + 4), (x0 + 4, 56)]), "yellow1")


def fg_wok(s, f):
    for i, (x, y0) in enumerate(((19, 2), (24, 14), (40, 7), (45, 20), (30, 26), (36, 11))):
        k = (y0 + f) % 32
        y = 54 - k
        x2 = x + (1 if (k // 4) % 2 else 0)
        if k < 24 and (x2, y) in DISC and s.px[y][x2] is not None and s.px[y][x2] != GA.K:
            s.px[y][x2] = GA.hexc(GA.RAMPS["yellow"][2] if k < 12 else GA.RAMPS["orange"][1])


def bg_firework(s, f):
    fill(s, DISC, "#14122e")
    fill(s, {(x, y) for (x, y) in DISC if y >= 44}, "#1e1a44")
    stars(s, f, [(19, 33), (46, 31), (43, 44), (22, 44), (37, 22), (27, 24)], "white1")
    # 遠處的屋頂和亮著的窗
    roofs = set()
    for (x0, x1, top) in ((14, 20, 51), (21, 27, 48), (28, 33, 52), (34, 41, 49), (42, 47, 51), (48, 52, 53)):
        roofs |= GA.R(x0, top, x1, 56)
    fill(s, roofs, "#0c0a1c")
    for i, (x, y) in enumerate(((23, 50), (25, 53), (36, 51), (39, 53), (44, 53), (17, 53))):
        if (f // 8 + i) % 4 != 0:
            fill(s, {(x, y)}, "yellow1")


def bg_animals(s, f):
    # 巷子裡的夜晚：月亮、星星，下面一道紅磚牆（徽章裡是夜市貓老大）
    fill(s, DISC, "#223058")
    fill(s, {(x, y) for (x, y) in DISC if y >= 36}, "#2c3c6a")
    fill(s, GA.E(20, 30, 3, 3) - GA.E(21.5, 29, 2.6, 2.6), "yellow1")
    stars(s, f, [(26, 23), (38, 22), (47, 30), (17, 38), (48, 40), (32, 22)])
    wall = {(x, y) for (x, y) in DISC if y >= 49}
    fill(s, wall, "#8c3e2c")
    fill(s, {(x, y) for (x, y) in wall if y in (49, 53)}, "#5e2618")
    fill(s, {(x, y) for (x, y) in wall if (y < 53 and x % 8 == 3) or (y > 53 and x % 8 == 7)}, "#5e2618")
    fill(s, {(x, 50) for x in range(14, 52) if x % 8 in (5, 6)}, "#b4583e")


def bg_game(s, f):
    # 遊戲攤：條紋雨棚、一閃一閃的燈泡，後面架子上擺著獎品氣球（徽章裡是冒著火的骰子）
    fill(s, DISC, "#4a1c5e")
    fill(s, {(x, y) for (x, y) in DISC if y >= 47}, "#c23a6c")
    fill(s, {(x, y) for (x, y) in DISC if y == 47}, "#ffd23f")
    for i, x0 in enumerate(range(14, 52, 5)):
        c = "#f4f0fa" if i % 2 else "#e8458b"
        fill(s, {(x, y) for (x, y) in GA.R(x0, 20, x0 + 4, 27) | GA.E(x0 + 2.5, 28, 2.5, 2.5) if (x, y) in DISC}, c)
    for i, (x, y, c) in enumerate(((19, 37, "#3e80e2"), (45, 37, "#4ca848"), (18, 43, "#f8c832"), (46, 43, "#f0881c"))):
        up = 1 if ((f + i * 4) // 8) % 2 else 0
        fill(s, {q for q in GA.E(x, y - up, 2.5, 3) if q in DISC}, c)
    stars(s, f, [(24, 33), (40, 33), (32, 31), (22, 51), (42, 51)])


def bg_alley(s, f):
    # 暗巷：兩邊的磚牆夾著一條透光的巷子，霓虹招牌一閃一閃（徽章裡是打開風衣的黑市販子）
    fill(s, DISC, "#1c1434")
    fill(s, GA.Pg([(26, 20), (38, 20), (46, 56), (18, 56)]), "#4a2f7e")
    fill(s, GA.Pg([(29, 20), (35, 20), (39, 56), (25, 56)]), "#7a4fb8")
    for (x, y) in DISC:
        if (x < 22 or x > 42) and (y % 5 == 0 or (x + (y // 5) * 3) % 7 == 0):
            s.shape({(x, y)}, "#2c2050", o=False)
    on = (f // 4) % 4 != 1
    fill(s, GA.R(17, 29, 20, 39), "#ff5a9a" if on else "#6a2a4a")
    fill(s, {(18, 31), (19, 31), (18, 34), (19, 34), (18, 37), (19, 37)}, "W")
    on2 = (f // 4 + 2) % 4 != 1
    fill(s, GA.R(44, 27, 47, 34), "#5ae0ff" if on2 else "#2a5a6a")
    fill(s, {(45, 29), (46, 29), (45, 32), (46, 32)}, "W")
    stars(s, f, [(31, 23), (34, 25), (29, 28)], "yellow2")


def bg_thief(s, f):
    # 神偷幫：月光下的屋頂，探照燈掃過去（徽章裡是戴大禮帽的夜市怪盜）
    fill(s, DISC, "#141a33")
    fill(s, {q for q in GA.E(45, 22, 6, 6) if q in DISC}, "#f8e7a0")
    fill(s, {q for q in GA.E(48, 20, 5, 5) if q in DISC}, "#141a33")
    k = (f // 2) % 16
    sweep = 14 + (k if k < 8 else 16 - k) * 4
    fill(s, {q for q in GA.Pg([(32, 60), (sweep - 4, 18), (sweep + 4, 18)]) if q in DISC}, "#2e3a59")
    for (x, y) in DISC:
        if y >= 49 - (3 if (x // 6) % 2 else 0):
            s.shape({(x, y)}, "#0c0f1e", o=False)
    fill(s, {q for q in GA.R(20, 44, 23, 47) if q in DISC}, "#0c0f1e")
    on = (f // 4) % 4 != 2
    fill(s, {(12, 52), (13, 52), (50, 51), (51, 51)}, "#ffd257" if on else "#5a4a20")
    stars(s, f, [(18, 22), (27, 17), (38, 25), (14, 32)], "yellow2")


def bg_ghost(s, f):
    # 怪談：發青的大月亮、飄過去的烏雲、收攤後的攤位剪影和兩團鬼火（徽章裡是提著燈籠的好兄弟）
    fill(s, DISC, "#141030")
    fill(s, {(x, y) for (x, y) in DISC if y >= 40}, "#1e1642")
    fill(s, GA.E(24, 30, 6.5, 6.5), "#d6efb8")
    fill(s, GA.E(24, 30, 5.5, 5.5), "#eaf8cc")
    fill(s, {(22, 28), (23, 28), (26, 32), (25, 33), (21, 32)}, "#b4d498")
    drift = (f // 2) % 16
    for (cx, cy, w) in ((14 + drift * 2, 27, 5), (2 + drift * 2, 33, 7), (30 + drift * 2, 31, 4)):
        cx = 14 + (cx - 14) % 38
        fill(s, GA.E(cx, cy, w, 1.6), "#2c2458")
    stars(s, f, [(38, 24), (44, 30), (34, 27), (41, 37), (19, 38)], "#c8f0d8")
    # 收攤後的攤位：兩頂棚子和一根電線桿的剪影
    fill(s, GA.Pg([(15, 55), (15, 49), (19, 46), (26, 46), (29, 49), (29, 55)]), "#0a0818")
    fill(s, GA.Pg([(34, 55), (34, 50), (38, 47), (46, 47), (49, 50), (49, 55)]), "#0a0818")
    fill(s, GA.R(31, 42, 31, 55), "#0a0818")
    fill(s, GA.R(28, 43, 34, 43), "#0a0818")
    fill(s, {(x, y) for (x, y) in DISC if y >= 53}, "#0a0818")
    # 鬼火：兩團一高一低，輪流竄
    for i, (fx0, fy0) in enumerate(((19, 44), (45, 40))):
        k = (f // 2 + i * 2) % 4
        up = (0, 1, 2, 1)[k]
        fill(s, GA.E(fx0, fy0, 1.8, 2.2), "#58e0c0")
        fill(s, {(fx0, fy0 - 3 - j) for j in range(up + 1)} | {(fx0 + (1 if k % 2 else -1), fy0 - 2)}, "#58e0c0")
        fill(s, {(fx0, fy0), (fx0, fy0 + 1)}, "#e0fff0")


def fg_ghost(s, f):
    # 前面飄著幾張冥紙，底下一層薄霧
    for i, (x0, y0) in enumerate(((20, 22), (41, 26), (30, 20))):
        t = (f + i * 11) % 32
        x = x0 + (1, 0, -1, 0)[(t // 4) % 4]
        y = y0 + t
        tilt = (t // 4) % 2
        paper = {(x, y), (x + 1, y), (x + 2, y), (x + tilt, y + 1), (x + 1 + tilt, y + 1), (x + 2 + tilt, y + 1)}
        s.shape(paper & DISC, "tan2", o=False)
        s.shape({(x + 1, y)} & DISC, "yellow1", o=False)
    w = (f // 4) % 4
    for (x, y) in DISC:
        if y >= 51 and ((x + w * 2 + (y % 2) * 3) % 9) < 6 and (y > 51 or (x + w * 2) % 9 in (2, 3)):
            p = s.px[y][x]
            if p is not None and p != GA.K:
                s.px[y][x] = tuple(int(p[i] + ((150, 200, 215)[i] - p[i]) * 0.3) for i in range(3)) + (255,)


THEMES = {
    # 款式: (背景, 徽章裡的角色（動態卡面的圖名）, 角色的左上角, 前景)
    "lantern":  (bg_lantern, None, None, None),
    "stall":    (bg_stall, "bao", (16, 27), fg_stall),
    "goldfish": (bg_goldfish, "koi", (16, 21), None),
    "ice":      (bg_ice, "icelord", (16, 22), fg_ice),
    "wok":      (bg_wok, "wokking", (16, 23), fg_wok),
    "firework": (bg_firework, "fireworks", (16, 21), None),
    "animals":  (bg_animals, "c_mxlj2z1fat", (16, 23), None),
    "game":     (bg_game, "c_game_hot", (16, 22), None),
    "alley":    (bg_alley, "c_al_market", (16, 23), None),
    "thief":    (bg_thief, "c_th_thief", (16, 22), None),
    "ghost":    (bg_ghost, "ghost", (16, 23), fg_ghost),
}


def glint(s, f, body_mask):
    """鋁箔袋的反光：一道斜斜的亮帶每 4 秒掃過兩次。"""
    k = f % 16
    if k > 9:
        return
    c = -14 + k * 13
    for (x, y) in body_mask:
        d = abs(x + y * 0.45 - c)
        if d > 2.5:
            continue
        a = 128 if d <= 1.2 else 64
        p = s.px[y][x]
        if p is None:
            s.px[y][x] = (255, 255, 255, a)
        elif p != GA.K and p[3] == 255:
            t = a / 255.0 * 0.6
            s.px[y][x] = tuple(int(p[i] + (255 - p[i]) * t) for i in range(3)) + (255,)


def draw_cover(theme, f, sprite_frames, body_mask):
    bg, who, at, fg = THEMES[theme]
    s = GA.Sprite()
    string_lights(s, f)
    medallion(s)
    bg(s, f)
    ribbon(s)
    s.finish()
    # finish() 會幫整張圖描邊；描到袋子外面的不要
    for y in range(PH):
        for x in range(PW):
            if s.px[y][x] == GA.K and (x, y) not in body_mask:
                s.px[y][x] = None
    if who is not None:
        fr = sprite_frames[who][f]
        for y in range(32):
            for x in range(32):
                p = fr[y][x]
                if p is not None and 0 <= x + at[0] < PW and 0 <= y + at[1] < PH:
                    s.px[y + at[1]][x + at[0]] = p
    if fg is not None:
        fg(s, f)
    glint(s, f, body_mask)
    return s


def rows_of(px, w, h):
    return [[(px[y][x] if px[y][x] is not None else (0, 0, 0, 0)) for x in range(w)] for y in range(h)]


def build_all():
    """回傳 (袋身, {款式: [32 格]})。"""
    global DISC
    AN.build()
    sprite_frames = {}
    for (_, who, _, _) in THEMES.values():
        if who is not None and who not in sprite_frames:
            sprite_frames[who] = AN.make(who)[0]
    GA.set_canvas(PW, PH)
    try:
        DISC = GA.E(CX, CY, 16.5, 16.5)
        body = draw_body()
        body_mask = {(x, y) for y in range(PH) for x in range(PW) if body.px[y][x] is not None}
        inner = {(x, y) for (x, y) in body_mask if body.px[y][x] != GA.K}
        covers = {t: [draw_cover(t, f, sprite_frames, inner) for f in range(FRAMES)] for t in THEMES}
    finally:
        GA.set_canvas(GA.N, GA.N)
    return body, covers


def write_all(body, covers):
    os.makedirs(OUT, exist_ok=True)
    GA.write_png(os.path.join(OUT, "body.png"), PW, PH, rows_of(body.px, PW, PH))
    for t, frames in covers.items():
        sheet = [[(0, 0, 0, 0)] * (PW * COLS) for _ in range(PH * (FRAMES // COLS))]
        for f, s in enumerate(frames):
            ox, oy = (f % COLS) * PW, (f // COLS) * PH
            for y in range(PH):
                for x in range(PW):
                    if s.px[y][x] is not None:
                        sheet[oy + y][ox + x] = s.px[y][x]
        GA.write_png(os.path.join(OUT, t + ".png"), PW * COLS, PH * (FRAMES // COLS), sheet)


def write_preview(out_dir, body, covers, z=4):
    from PIL import Image
    os.makedirs(out_dir, exist_ok=True)
    tints = {"lantern": "b3261e", "stall": "d77070", "goldfish": "f0881c", "ice": "3e80e2", "wok": "403a54", "firework": "8050c2", "animals": "34a8a0", "game": "e8458b", "alley": "5b3a94", "thief": "2e3a59", "ghost": "241a3a"}
    bgc = (38, 30, 58)

    def comp(theme, f):
        tint = GA.hexc(tints[theme])
        im = Image.new("RGB", (PW, PH), bgc)
        for y in range(PH):
            for x in range(PW):
                col = None
                b = body.px[y][x]
                if b is not None:
                    col = tuple(b[i] * tint[i] // 255 for i in range(3))
                p = covers[theme][f].px[y][x]
                if p is not None:
                    base = col if col is not None else bgc
                    a = p[3] / 255.0
                    col = tuple(int(base[i] + (p[i] - base[i]) * a) for i in range(3))
                if col is not None:
                    im.putpixel((x, y), col)
        return im.resize((PW * z, PH * z), Image.NEAREST)

    names = list(covers)
    gif = []
    for f in range(FRAMES):
        im = Image.new("RGB", (len(names) * (PW * z + 12) + 12, PH * z + 24), bgc)
        for i, t in enumerate(names):
            im.paste(comp(t, f), (12 + i * (PW * z + 12), 12))
        gif.append(im)
    gif[0].save(os.path.join(out_dir, "packs.png"))
    gif[5].save(os.path.join(out_dir, "packs_f5.png"))
    pal = [g.convert("P", palette=Image.ADAPTIVE, colors=255) for g in gif]
    pal[0].save(os.path.join(out_dir, "packs.gif"), save_all=True, append_images=pal[1:], duration=125, loop=0)


def main():
    body, covers = build_all()
    write_all(body, covers)
    print("wrote art/pack/body.png and %d covers (%d frames each): %s" % (len(covers), FRAMES, ", ".join(covers)))
    if "--sheet" in sys.argv:
        out_dir = sys.argv[sys.argv.index("--sheet") + 1]
        write_preview(out_dir, body, covers)
        print("preview ->", out_dir)


if __name__ == "__main__":
    main()
