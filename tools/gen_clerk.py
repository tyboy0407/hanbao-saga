# -*- coding: utf-8 -*-
"""憨包戰紀 — 夜市服務處小妹的像素動畫產生器。

小妹是雙馬尾、戴遮陽帽、手上拿著小旗子的元氣妹，半身站在櫃台後面（下半身被櫃台擋住）。
64x80 的像素圖，遊戲裡放大 4 倍。每種心情一張動畫圖，8 欄、每秒 8 格：

    art/clerk/idle.png    待機：呼吸、眨眼、馬尾晃、旗子飄（32 格）
    art/clerk/hello.png   打招呼：舉旗子揮、跳一下
    art/clerk/talk.png    說話：嘴巴一開一合
    art/clerk/point.png   介紹：右手比向貨架
    art/clerk/happy.png   開心：瞇眼笑、跳、亮晶晶
    art/clerk/wow.png     驚喜：星星眼、兩手舉高
    art/clerk/sorry.png   抱歉：八字眉、冒汗
    art/clerk/shy.png     害羞：> < 閉眼、臉紅、左右晃

遊戲那邊每種心情有幾格寫在 main.gd 的 CLERK_MOODS，改了這裡的格數要一起改。

    python tools/gen_clerk.py                    產生 art/clerk/*.png
    python tools/gen_clerk.py --sheet <資料夾>    另外輸出檢查用的總覽圖和 GIF（需要 Pillow）
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_art as GA

PW, PH = 64, 80
COLS = 8
TOOLS = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(TOOLS, "..", "art", "clerk")

HAIR = "brown"
E, R, Pg, L = GA.E, GA.R, GA.Pg, GA.L


def sh(mask, dx, dy):
    return {(x + dx, y + dy) for (x, y) in mask}


def sway(mask, ay, k):
    """以 ay 那一列為根，越往下的列左右偏越多（馬尾）。"""
    return {(x + int(round((y - ay) * k)) if y > ay else x, y) for (x, y) in mask}


def mir(mask):
    return {(63 - x, y) for (x, y) in mask}


def tri(f, period, phase=0):
    return (0, 1, 0, -1)[((f + phase) % period) * 4 // period]


# ============================================================ 一格

def draw(p):
    """p：這一格的姿勢。hy 頭的上下、hop 整個人跳多高、dx 整個人左右、tail 馬尾擺多少、
    eyes／mouth／brows／blush 表情、al／ar 左右手的姿勢、flag 旗子飄到第幾格、fx 疊在最上面的效果。"""
    s = GA.Sprite()
    hy = p.get("hy", 0)
    oy = -p.get("hop", 0)
    ox = p.get("dx", 0)
    tail = p.get("tail", 0.0)
    al, ar = p.get("al", "hold"), p.get("ar", "down")

    def put(mask, spec, o=True, head=False):
        s.shape(sh(mask, ox, oy + (hy if head else 0)), spec, o)

    # ---- 馬尾（在最後面）
    tail_l = Pg([(19, 17), (13, 12), (7, 14), (3, 22), (2, 33), (4, 44), (8, 51), (12, 46), (10, 36), (11, 27), (15, 22), (20, 22)])
    put(sway(tail_l, 18, tail), HAIR, head=True)
    put(sway(mir(tail_l), 18, tail), HAIR, head=True)
    put(sway({(5, 24), (5, 25), (4, 30), (5, 36), (6, 42), (8, 47)}, 18, tail), HAIR + "0", o=False, head=True)
    put(sway(mir({(7, 20), (6, 26), (7, 32), (8, 40)}), 18, tail), HAIR + "2", o=False, head=True)
    # ---- 後面的手（右手放下、或是比向貨架、或是舉高）
    if ar == "down":
        put(L(45, 53, 48, 66, 3.4), "skin")
    # ---- 身體：白上衣、泡泡袖、粉紅圍裙
    put(R(29, 43, 34, 48), "skin0", o=False)
    put(Pg([(22, 47), (42, 47), (46, 56), (47, 80), (16, 80), (17, 56)]), "white")
    put(E(19.5, 51, 4.5, 4.5), "white")
    put(E(44.5, 51, 4.5, 4.5), "white")
    put({(17, 54), (18, 55), (19, 55), (20, 55), (21, 54), (43, 54), (44, 55), (45, 55), (46, 55), (47, 54)}, "pink1", o=False)
    put(Pg([(25, 53), (38, 53), (41, 80), (22, 80)]), "pink")
    put(L(25, 53, 27, 47, 1.6), "pink1", o=False)
    put(L(38, 53, 36, 47, 1.6), "pink1", o=False)
    put({(31, 61), (32, 61), (30, 62), (31, 62), (32, 62), (33, 62), (31, 63), (32, 63), (30, 60), (33, 60)}, "yellow1", o=False)
    put({(31, 62), (32, 62)}, "yellow2", o=False)
    put({(24, 70), (25, 70), (38, 70), (39, 70)}, "pink0", o=False)
    # 領口的小蝴蝶結
    put({(29, 48), (30, 48), (30, 49), (33, 48), (34, 48), (33, 49), (31, 49), (32, 49), (29, 50), (34, 50)}, "red1", o=False)
    put({(31, 49), (32, 49)}, "yellow1", o=False)
    # ---- 頭：後腦的頭髮、臉、瀏海
    put(E(32, 29.5, 15, 14), HAIR, head=True)
    put(E(32, 34, 12, 10.5), "skin", head=True)
    bang = {(x, y) for (x, y) in E(32, 29.5, 15, 14) if y <= 28}
    bang |= {(x, 29) for x in range(18, 47) if x % 5 in (0, 1, 2)} | {(x, 30) for x in range(18, 47) if x % 5 == 1}
    put(bang, HAIR, o=False, head=True)
    put(R(17, 29, 19, 40), HAIR, o=False, head=True)
    put(R(45, 29, 47, 40), HAIR, o=False, head=True)
    put({(18, 41), (46, 41), (19, 41)}, HAIR + "0", o=False, head=True)
    put({(24, 17), (25, 16), (26, 16), (27, 17), (30, 17), (36, 18)}, HAIR + "2", o=False, head=True)
    # 遮陽帽：帽帶和往前伸的帽簷
    put(R(18, 20, 46, 22), "white", head=True)
    put({(x, 21) for x in range(18, 47) if x % 4 < 2}, "pink1", o=False, head=True)
    put(Pg([(17, 23), (47, 23), (51, 27), (13, 27)]), "yellow", head=True)
    put({(x, 23) for x in range(18, 47)}, "yellow2", o=False, head=True)
    put({(x, 27) for x in range(14, 51)}, "yellow0", o=False, head=True)
    # 綁馬尾的蝴蝶結
    for bow in (Pg([(13, 12), (17, 15), (13, 19)]) | Pg([(21, 12), (17, 15), (21, 19)]),):
        put(bow, "pink", head=True)
        put(mir(bow), "pink", head=True)
    put({(17, 15), (17, 16), (46, 15), (46, 16)}, "pink2", o=False, head=True)
    # ---- 臉
    blush = p.get("blush", 1)
    put({(21, 38), (22, 38), (23, 38), (41, 38), (42, 38), (43, 38)}, "pink2" if blush == 1 else "pink1", o=False, head=True)
    if blush >= 2:
        put({(21, 37), (23, 37), (22, 39), (41, 37), (43, 37), (42, 39), (20, 38), (44, 38)}, "pink1", o=False, head=True)
    eyes = p.get("eyes", "open")
    for (ex, flip) in ((24, False), (36, True)):
        def m(pts):
            return {(ex + (3 - dx if flip else dx), y) for (dx, y) in pts}
        box = [(dx, y) for dx in range(4) for y in range(32, 37)]
        if eyes == "open":
            put(m(box), "K", o=False, head=True)
            put(m([(0, 32), (1, 32), (0, 33)]), "W", o=False, head=True)
            put(m([(2, 36), (3, 36), (3, 35)]), HAIR + "1", o=False, head=True)
            put(m([(-1, 31), (0, 31)]), "K", o=False, head=True)
        elif eyes == "closed":
            put(m([(0, 35), (1, 35), (2, 35), (3, 35), (-1, 34)]), "K", o=False, head=True)
        elif eyes == "happy":
            put(m([(-1, 36), (0, 35), (1, 34), (2, 34), (3, 35), (4, 36)]), "K", o=False, head=True)
        elif eyes == "sad":
            put(m([(dx, y) for (dx, y) in box if y >= 33]), "K", o=False, head=True)
            put(m([(0, 33), (1, 33)]), "W", o=False, head=True)
            put(m([(2, 36), (3, 36)]), HAIR + "1", o=False, head=True)
            put(m([(1, 37), (1, 38)]), "blue2", o=False, head=True)
        elif eyes == "wide":
            put(m(box + [(dx, 31) for dx in range(4)]), "K", o=False, head=True)
            put(m([(1, 32), (2, 32), (1, 33), (2, 33), (1, 34), (2, 34), (1, 35), (2, 35)]), "W", o=False, head=True)
            put(m([(2, 33), (2, 34)]), "K", o=False, head=True)
        elif eyes == "shut":   # > <
            put(m([(0, 32), (1, 33), (2, 34), (3, 34), (1, 35), (0, 36)]), "K", o=False, head=True)
        elif eyes == "star":
            put(m([(1, 32), (2, 32), (1, 36), (2, 36), (-1, 34), (4, 34), (0, 33), (3, 33), (0, 35), (3, 35), (0, 34), (3, 34),
                   (1, 33), (2, 33), (1, 35), (2, 35)]), "yellow1", o=False, head=True)
            put(m([(1, 34), (2, 34), (1, 33), (2, 35)]), "W", o=False, head=True)
    brows = p.get("brows", "")
    if brows == "worry":
        put({(23, 30), (24, 29), (25, 29), (26, 28), (40, 30), (39, 29), (38, 29), (37, 28)}, HAIR + "0", o=False, head=True)
    elif brows == "up":
        put({(24, 29), (25, 28), (26, 28), (27, 29), (36, 29), (37, 28), (38, 28), (39, 29)}, HAIR + "0", o=False, head=True)
    mouth = p.get("mouth", "smile")
    if mouth == "smile":
        put({(30, 40), (31, 41), (32, 41), (33, 40)}, "K", o=False, head=True)
    elif mouth == "open":
        put(R(30, 40, 33, 42), "#7a1c2c", o=False, head=True)
        put({(31, 42), (32, 42)}, "pink1", o=False, head=True)
    elif mouth == "big":
        put(R(29, 39, 34, 43) - {(29, 43), (34, 43)}, "#7a1c2c", o=False, head=True)
        put({(30, 39), (31, 39), (32, 39), (33, 39)}, "W", o=False, head=True)
        put({(31, 43), (32, 43), (30, 42), (33, 42), (31, 42), (32, 42)}, "pink1", o=False, head=True)
    elif mouth == "o":
        put(R(31, 40, 32, 42), "#7a1c2c", o=False, head=True)
    elif mouth == "wavy":
        put({(29, 41), (30, 40), (31, 41), (32, 40), (33, 41), (34, 40)}, "K", o=False, head=True)
    elif mouth == "cat":
        put({(29, 40), (30, 41), (31, 40), (32, 40), (33, 41), (34, 40)}, "K", o=False, head=True)
    # ---- 前面的手
    if ar == "point":      # 攤開手掌比向右邊的貨架
        put(L(45, 53, 54, 56, 3.4), "skin")
        put(E(57.5, 55.5, 3, 2.6), "skin")
        put({(60, 53), (61, 53), (61, 52)}, "skin1", o=False)
    elif ar == "cheer":
        put(L(45, 52, 53, 43, 3.4), "skin")
        put(E(54.5, 40.5, 2.8, 2.8), "skin")
    fl = p.get("flag", 0) % 4
    if al == "hold":       # 左手拿旗子靠在身邊
        put(L(11, 44, 11, 64, 1.2), "tan0", o=False)
        pen = [Pg([(10, 44), (1, 47), (10, 51)]), Pg([(10, 44), (1, 48), (10, 51)]), Pg([(10, 44), (2, 47), (10, 51)]), Pg([(10, 44), (1, 46), (10, 51)])][fl]
        put(pen, "red")
        put({(7, 47), (8, 47), (8, 48)}, "yellow2", o=False)
        put(L(19, 53, 14, 60, 3.4), "skin")
        put(E(12, 60.5, 2.8, 2.8), "skin")
    else:                  # 舉高揮旗子：wave1／wave2 兩個角度
        tip = (3, 18) if al == "wave1" else (11, 15)
        hand = (9, 41)
        put(L(hand[0], hand[1], tip[0], tip[1], 1.2), "tan0", o=False)
        if al == "wave1":
            pen = Pg([(4, 18), (14, 19 + (fl % 2)), (6, 25)])
        else:
            pen = Pg([(12, 15), (22, 18 + (fl % 2)), (12, 22)])
        put(pen, "red")
        put({(7, 21) if al == "wave1" else (14, 18)}, "yellow2", o=False)
        put(L(19, 52, 11, 44, 3.4), "skin")
        put(E(9.5, 41.5, 2.8, 2.8), "skin")
    s.finish()
    # ---- 疊在最上面的效果（不描框）
    for fx in p.get("fx", []):
        kind, x, y = fx[0], fx[1] + ox, fx[2] + oy
        if kind == "spark":      # 十字亮點，n＝0 小、1 大
            n = fx[3]
            s.shape({(x, y)}, "W", o=False)
            s.shape({(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)}, "yellow2", o=False)
            if n:
                s.shape({(x - 2, y), (x + 2, y), (x, y - 2), (x, y + 2)}, "yellow1", o=False)
        elif kind == "sweat":
            s.shape({(x, y), (x, y + 1), (x - 1, y + 1), (x + 1, y + 1), (x, y + 2), (x - 1, y + 2), (x + 1, y + 2)}, "blue2", o=False)
            s.shape({(x, y - 1)}, "blue1", o=False)
            s.shape({(x - 1, y + 1)}, "W", o=False)
        elif kind == "heart":
            s.shape({(x - 1, y), (x + 1, y), (x - 2, y + 1), (x - 1, y + 1), (x, y + 1), (x + 1, y + 1), (x + 2, y + 1), (x - 1, y + 2), (x, y + 2), (x + 1, y + 2), (x, y + 3)}, "pink1", o=False)
            s.shape({(x - 1, y)}, "pink2", o=False)
        elif kind == "note":
            s.shape({(x, y), (x, y + 1), (x, y + 2), (x, y + 3), (x + 1, y), (x + 2, y + 1), (x - 1, y + 3), (x - 1, y + 4), (x, y + 4)}, "teal2", o=False)
        elif kind == "bang":     # 驚嘆號
            s.shape({(x, y), (x, y + 1), (x, y + 2), (x, y + 4)}, "yellow2", o=False)
        elif kind == "puff":     # 害羞冒的熱氣
            s.shape({(x, y), (x + 1, y - 1), (x, y - 2)}, "pink2", o=False)
    return s


# ============================================================ 每種心情的每一格

def idle(f):
    return {"hy": 0 if f % 16 < 8 else 1, "tail": 0.05 * tri(f, 16), "eyes": "closed" if f in (21, 22) else "open",
            "mouth": "cat" if 26 <= f <= 29 else "smile", "flag": f // 2}


def hello(f):
    return {"hop": (0, 2, 3, 2, 0, 0, 0, 0, 0, 1, 2, 1, 0, 0, 0, 0)[f], "hy": 0, "tail": 0.09 * tri(f, 8),
            "eyes": "happy", "mouth": "big" if f % 4 < 2 else "open", "al": "wave1" if f % 4 < 2 else "wave2", "flag": f,
            "fx": [("spark", 50, 20, f % 4 < 2), ("spark", 56, 34, f % 4 >= 2)] if f % 8 < 6 else []}


def talk(f):
    return {"hy": 0 if f < 4 else 1, "tail": 0.04 * tri(f, 8), "eyes": "open", "mouth": "open" if f % 4 < 2 else "smile", "flag": f // 2}


def point(f):
    return {"hy": 0 if f % 8 < 4 else 1, "tail": 0.05 * tri(f, 16), "eyes": "closed" if f == 13 else "open",
            "mouth": "open" if f % 4 < 2 else "smile", "ar": "point", "brows": "up", "flag": f // 2,
            "fx": [("spark", 61, 47, 0)] if f % 8 < 3 else []}


def happy(f):
    return {"hop": (0, 2, 4, 4, 2, 0, 0, 0)[f % 8], "tail": 0.1 * tri(f, 8, 2), "eyes": "happy", "mouth": "big",
            "al": "wave1" if f % 4 < 2 else "wave2", "ar": "cheer", "flag": f, "blush": 2,
            "fx": [("spark", 6 + (f * 7) % 9, 30 + (f * 5) % 7, f % 2), ("spark", 52 + (f * 3) % 8, 22 + (f * 7) % 9, (f + 1) % 2),
                   ("note", 57, 12 - (f % 8) // 2)]}


def wow(f):
    return {"hop": (0, 3, 5, 5, 3, 0, 0, 0)[f % 8], "tail": 0.12 * tri(f, 8, 2), "eyes": "star", "mouth": "big", "brows": "up",
            "al": "wave1" if f % 4 < 2 else "wave2", "ar": "cheer", "flag": f, "blush": 2,
            "fx": [("spark", 5 + (f * 5) % 11, 26 + (f * 3) % 9, f % 2), ("spark", 50 + (f * 7) % 10, 16 + (f * 5) % 11, (f + 1) % 2),
                   ("spark", 30 + (f * 11) % 9, 6 + (f * 3) % 5, f % 2), ("bang", 58, 6 + (f % 2))]}


def sorry(f):
    drop = (f % 16) // 2
    return {"hy": 1, "tail": 0.02 * tri(f, 16), "eyes": "closed" if f in (9, 10) else "sad", "brows": "worry",
            "mouth": "wavy" if f % 8 < 6 else "o", "flag": f // 4, "fx": [("sweat", 49, 27 + drop)] if drop < 6 else []}


def shy(f):
    return {"dx": (1, 0, -1, 0)[f % 4] if f < 10 else 0, "hy": 1, "tail": 0.1 * tri(f, 4), "eyes": "shut" if f < 12 else "happy",
            "blush": 2, "mouth": "wavy" if f < 12 else "cat", "flag": f,
            "fx": [("puff", 16, 22 - (f % 6) // 2), ("puff", 47, 21 - ((f + 3) % 6) // 2), ("heart", 54, 12 - (f % 8) // 2)] if f % 2 == 0 or f > 8 else []}


MOODS = [("idle", idle, 32), ("hello", hello, 16), ("talk", talk, 8), ("point", point, 16), ("happy", happy, 16),
         ("wow", wow, 16), ("sorry", sorry, 16), ("shy", shy, 16)]


def build_all():
    GA.set_canvas(PW, PH)
    try:
        return {name: [draw(fn(f)) for f in range(n)] for (name, fn, n) in MOODS}
    finally:
        GA.set_canvas(GA.N, GA.N)


def write_all(sheets):
    os.makedirs(OUT, exist_ok=True)
    for name, frames in sheets.items():
        rows = (len(frames) + COLS - 1) // COLS
        sheet = [[(0, 0, 0, 0)] * (PW * COLS) for _ in range(PH * rows)]
        for f, s in enumerate(frames):
            ox, oy = (f % COLS) * PW, (f // COLS) * PH
            for y in range(PH):
                for x in range(PW):
                    if s.px[y][x] is not None:
                        sheet[oy + y][ox + x] = s.px[y][x]
        GA.write_png(os.path.join(OUT, name + ".png"), PW * COLS, PH * rows, sheet)


def write_preview(out_dir, sheets, z=4):
    from PIL import Image
    os.makedirs(out_dir, exist_ok=True)
    bgc = (58, 44, 78)

    def comp(s):
        im = Image.new("RGB", (PW, PH), bgc)
        for y in range(PH):
            for x in range(PW):
                p = s.px[y][x]
                if p is not None:
                    im.putpixel((x, y), p[:3])
        return im.resize((PW * z, PH * z), Image.NEAREST)

    names = list(sheets)
    # 每種心情挑四格排成一張總覽
    im = Image.new("RGB", (4 * (PW * z + 8) + 8, len(names) * (PH * z + 8) + 8), (24, 18, 36))
    for r, name in enumerate(names):
        fr = sheets[name]
        for c in range(4):
            im.paste(comp(fr[c * len(fr) // 4]), (8 + c * (PW * z + 8), 8 + r * (PH * z + 8)))
    im.save(os.path.join(out_dir, "clerk.png"))
    for name in names:
        gif = [comp(s).convert("P", palette=Image.ADAPTIVE, colors=255) for s in sheets[name]]
        gif[0].save(os.path.join(out_dir, "clerk_%s.gif" % name), save_all=True, append_images=gif[1:], duration=125, loop=0)


def main():
    sheets = build_all()
    write_all(sheets)
    print("wrote art/clerk: " + ", ".join("%s(%d)" % (n, len(f)) for n, f in sheets.items()))
    if "--sheet" in sys.argv:
        out_dir = sys.argv[sys.argv.index("--sheet") + 1]
        write_preview(out_dir, sheets)
        print("preview ->", out_dir)


if __name__ == "__main__":
    main()
