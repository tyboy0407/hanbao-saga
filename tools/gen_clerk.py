# -*- coding: utf-8 -*-
"""憨包戰紀 — 夜市服務處的大嘴鳥（服務台人員）的像素動畫產生器。

大嘴鳥是原創角色：頭和身體連成一顆膠囊的黑鳥，白肚子、兩顆貼在一起的大圓眼、一張橘色大嘴，
綁著頭巾、穿粉紅圍裙、翅膀拿著小旗子，
半身站在櫃台後面（下半身被櫃台擋住），臉朝右邊的貨架。
64x80 的像素圖，遊戲裡放大 4 倍。每種心情一張動畫圖，8 欄、每秒 8 格：

    art/clerk/idle.png    待機：呼吸、眨眼、頭頂的毛晃、旗子飄（32 格）
    art/clerk/hello.png   打招呼：舉旗子揮、跳一下
    art/clerk/talk.png    說話：大嘴一開一合
    art/clerk/point.png   介紹：翅膀比向貨架
    art/clerk/happy.png   開心：瞇眼笑、跳、亮晶晶
    art/clerk/wow.png     驚喜：星星眼、拍翅膀
    art/clerk/sorry.png   抱歉：眼皮垂下來、冒汗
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

E, R, Pg, L = GA.E, GA.R, GA.Pg, GA.L


def sh(mask, dx, dy):
    return {(x + dx, y + dy) for (x, y) in mask}


def tri(f, period, phase=0):
    return (0, 1, 0, -1)[((f + phase) % period) * 4 // period]


# ============================================================ 一格

BODY = "dark"
RED_IN = "#7a1c2c"


def draw(p):
    """p：這一格的姿勢。hy 臉的上下、hop 整隻跳多高、dx 整隻左右、crest 頭頂的毛往哪邊歪、
    eyes／beak／blush 表情、al／ar 左右翅膀的姿勢、flag 旗子飄到第幾格、fx 疊在最上面的效果。"""
    s = GA.Sprite()
    hy = p.get("hy", 0)
    oy = -p.get("hop", 0)
    ox = p.get("dx", 0)
    crest = p.get("crest", 0)
    al, ar = p.get("al", "hold"), p.get("ar", "down")
    beak = p.get("beak", "shut")

    def put(mask, spec, o=True, head=False):
        s.shape(sh(mask, ox, oy + (hy if head else 0)), spec, o)

    # ---- 頭頂的三撮毛、頭巾打的結（在身體後面）
    tuft = Pg([(20, 14), (22, 9), (26, 13)]) | Pg([(25, 13), (28, 7), (31, 13)]) | Pg([(30, 14), (34, 10), (35, 15)])
    put(sh(tuft, crest, 0), BODY, head=True)
    put(Pg([(14, 17), (8, 13), (8, 19)]) | Pg([(14, 18), (9, 22), (14, 23)]), "white", head=True)
    # ---- 身體：頭和身體連成一顆膠囊，白肚子、粉紅圍裙
    cap = E(27, 26, 14.5, 14.5) | R(13, 26, 41, 66) | E(27, 66, 14.5, 16)
    put(cap, BODY)
    put(E(28, 52, 11, 10) & cap, "white", o=False)
    put(Pg([(17, 58), (39, 58), (42, 80), (13, 80)]) & cap, "pink")
    put((L(19, 58, 22, 49, 1.4) | L(37, 58, 34, 49, 1.4)) & cap, "pink1", o=False)
    put({(27, 66), (28, 66), (26, 67), (27, 67), (28, 67), (29, 67), (27, 68), (28, 68), (26, 65), (29, 65)}, "yellow1", o=False)
    put({(27, 67), (28, 67)}, "yellow2", o=False)
    # 頭巾
    band = {(x, y) for (x, y) in cap if 15 <= y <= 17}
    put(band, "white1", o=False, head=True)
    put({(x, y) for (x, y) in band if y == 16 and x % 4 < 2}, "red1", o=False, head=True)
    # ---- 右邊的翅膀（靠貨架那一邊）
    if ar == "down":
        put(Pg([(39, 50), (45, 54), (49, 62), (47, 68), (42, 66), (39, 60)]), BODY)
        put({(46, 62), (47, 64), (46, 66), (44, 65)}, BODY + "2", o=False)
    elif ar == "point":    # 伸出去比向貨架
        put(Pg([(39, 52), (48, 53), (58, 51), (62, 55), (56, 60), (46, 62), (39, 62)]), BODY)
        put({(58, 53), (59, 54), (60, 55), (57, 57), (54, 58)}, BODY + "2", o=False)
    elif ar == "flap":     # 往上拍
        put(Pg([(39, 54), (47, 53), (57, 50), (62, 53), (56, 60), (46, 63), (39, 63)]), BODY)
        put({(57, 52), (58, 53), (59, 54), (55, 57)}, BODY + "2", o=False)
    # ---- 臉：兩顆貼在一起的大圓眼
    blush = p.get("blush", 1)
    if blush >= 2:          # 害羞、開心才臉紅
        put({(15, 35), (16, 35), (17, 35), (15, 36), (16, 36), (17, 36), (14, 35), (14, 36), (18, 35), (18, 36),
             (15, 34), (16, 34), (17, 34), (15, 37), (16, 37), (17, 37)}, "pink1", o=False, head=True)
    eyes = p.get("eyes", "open")
    for (cx, cy, d) in ((21, 26, 1), (32, 26, -1)):     # d：這隻眼睛的外側在哪一邊（1＝左、-1＝右）
        white = E(cx + 0.5, cy + 0.5, 6.2, 6.8)
        if eyes in ("open", "sad", "star"):
            put(white, "W", head=True)
            put({(x, y) for (x, y) in white if y >= cy + 5}, "white0", o=False, head=True)
        if eyes == "open":
            put(E(cx + 2, cy + 1, 2.8, 3.3), "K", o=False, head=True)
            put({(cx, cy - 1), (cx + 1, cy - 1), (cx, cy)}, "W", o=False, head=True)
        elif eyes == "sad":     # 眼皮垂下來（外側比較低）、眼珠往下看
            lid = Pg([(cx - 8, cy - 8), (cx + 8, cy - 8), (cx + 8, cy - 1 - 3 * d), (cx - 8, cy - 1 + 3 * d)]) & white
            put(E(cx + 1, cy + 3, 2.6, 2.8), "K", o=False, head=True)
            put({(cx, cy + 2)}, "W", o=False, head=True)
            put(lid, BODY, head=True)
            put({(cx - 4 * d, cy + 8), (cx - 4 * d, cy + 9), (cx - 4 * d, cy + 10)}, "blue2", o=False, head=True)
        elif eyes == "star":
            star = {(cx + 1 + a, cy + 1) for a in range(-3, 4)} | {(cx + 1, cy + 1 + a) for a in range(-3, 4)}
            star |= {(cx + a, cy + b) for a in (0, 1, 2) for b in (0, 1, 2)}
            put(star, "orange1", o=False, head=True)
            put({(cx + 1, cy + 1), (cx + 1, cy), (cx, cy + 1), (cx + 2, cy + 1), (cx + 1, cy + 2)}, "yellow2", o=False, head=True)
        elif eyes == "closed":  # 眨眼：一條往下彎的線
            arc = [(-4, 0), (-3, 1), (-2, 2), (-1, 2), (0, 2), (1, 2), (2, 2), (3, 1), (4, 0)]
            put({(cx + 1 + a, cy + 1 + b) for (a, b) in arc} | {(cx + 1 + a, cy + 2 + b) for (a, b) in arc[2:7]}, "W", o=False, head=True)
        elif eyes == "happy":   # 瞇眼笑：往上彎
            arc = [(-4, 2), (-3, 1), (-2, 0), (-1, -1), (0, -1), (1, -1), (2, 0), (3, 1), (4, 2)]
            put({(cx + 1 + a, cy + 1 + b) for (a, b) in arc} | {(cx + 1 + a, cy + 2 + b) for (a, b) in arc}, "W", o=False, head=True)
        elif eyes == "shut":    # > <
            arr = [(-3 * d, -3), (-2 * d, -2), (-1 * d, -1), (0, 0), (-1 * d, 1), (-2 * d, 2), (-3 * d, 3)]
            put({(cx + 1 + a, cy + 1 + b) for (a, b) in arr} | {(cx + 1 + a + d, cy + 1 + b) for (a, b) in arr}, "W", o=False, head=True)
    # ---- 大嘴：上喙是橘色、脊上一道黃、尖端一塊黑；下喙會張開
    if beak == "open":
        put(Pg([(27, 41), (58, 43), (55, 48), (28, 46)]), RED_IN, head=True)
        put({(x, 45) for x in range(36, 48)} | {(x, 46) for x in range(38, 46)}, "pink1", o=False, head=True)
        put(Pg([(26, 45), (55, 48), (52, 51), (28, 49)]), "orange", head=True)
    elif beak == "big":
        put(Pg([(27, 41), (58, 43), (53, 52), (28, 49)]), RED_IN, head=True)
        put({(x, y) for x in range(35, 47) for y in (47, 48)} | {(x, 49) for x in range(38, 45)}, "pink1", o=False, head=True)
        put(Pg([(26, 48), (53, 52), (49, 55), (28, 52)]), "orange", head=True)
    else:
        put(Pg([(26, 41), (57, 43), (54, 46), (28, 45)]), "orange", head=True)
    upper = Pg([(26, 34), (33, 31), (44, 30), (53, 32), (59, 36), (61, 40), (58, 43), (26, 41)])
    put(upper, "orange", head=True)
    put({(x, y) for (x, y) in upper if (y <= 31 and x >= 34) or (y <= 33 and 30 <= x <= 50) or (y == 34 and 29 <= x <= 44)}, "yellow1", o=False, head=True)
    put({(x, y) for (x, y) in upper if y == 31 and 36 <= x <= 45}, "yellow2", o=False, head=True)
    put({(x, y) for (x, y) in upper if x + y * 0.6 >= 80.5}, "black1", o=False, head=True)
    put({(40, 35), (41, 35)}, "orange0", o=False, head=True)       # 鼻孔
    put({(25, 41), (24, 40)}, "K", o=False, head=True)             # 嘴角往上翹
    # ---- 左邊的翅膀拿旗子
    fl = p.get("flag", 0) % 4
    if al == "hold":
        put(L(9, 42, 9, 66, 1.2), "tan0", o=False)
        pen = [Pg([(8, 42), (1, 45), (8, 49)]), Pg([(8, 42), (1, 46), (8, 49)]), Pg([(8, 42), (2, 45), (8, 49)]), Pg([(8, 42), (1, 44), (8, 49)])][fl]
        put(pen, "red")
        put({(6, 45), (5, 45), (6, 46)}, "yellow2", o=False)
        put(Pg([(15, 50), (9, 54), (5, 61), (7, 67), (12, 65), (15, 60)]), BODY)
        put({(7, 62), (8, 64), (7, 65), (10, 64)}, BODY + "2", o=False)
    else:                  # 舉高揮旗子：wave1／wave2 兩個角度
        tip = (2, 18) if al == "wave1" else (7, 14)
        put(L(7, 42, tip[0], tip[1], 1.2), "tan0", o=False)
        if al == "wave1":
            put(Pg([(3, 18), (11, 20 + (fl % 2)), (4, 25)]), "red")
            put({(5, 21)}, "yellow2", o=False)
        else:
            put(Pg([(8, 14), (16, 12 + (fl % 2)), (9, 21)]), "red")
            put({(10, 16)}, "yellow2", o=False)
        put(Pg([(15, 56), (9, 49), (4, 43), (7, 38), (13, 42), (16, 48)]), BODY)
        put({(7, 40), (8, 41), (6, 43)}, BODY + "2", o=False)
    s.finish()
    # ---- 疊在最上面的效果（不描框）
    for fx in p.get("fx", []):
        kind, x, y = fx[0], fx[1] + ox, fx[2] + oy
        if kind == "spark":      # 十字亮點，n＝0 小、1 大
            n = fx[3]
            s.shape({(x, y)}, "W", o=False)
            s.shape({(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)}, "yellow1", o=False)
            if n:
                s.shape({(x - 2, y), (x + 2, y), (x, y - 2), (x, y + 2)}, "orange1", o=False)
        elif kind == "sweat":
            s.shape({(x, y), (x, y + 1), (x - 1, y + 1), (x + 1, y + 1), (x, y + 2), (x - 1, y + 2), (x + 1, y + 2)}, "blue2", o=False)
            s.shape({(x, y - 1)}, "blue1", o=False)
            s.shape({(x - 1, y + 1)}, "W", o=False)
        elif kind == "heart":
            s.shape({(x - 1, y), (x + 1, y), (x - 2, y + 1), (x - 1, y + 1), (x, y + 1), (x + 1, y + 1), (x + 2, y + 1), (x - 1, y + 2), (x, y + 2), (x + 1, y + 2), (x, y + 3)}, "pink1", o=False)
            s.shape({(x - 1, y)}, "pink2", o=False)
        elif kind == "note":
            s.shape({(x, y), (x, y + 1), (x, y + 2), (x, y + 3), (x + 1, y), (x + 2, y + 1), (x - 1, y + 3), (x - 1, y + 4), (x, y + 4)}, "teal1", o=False)
        elif kind == "bang":     # 驚嘆號
            s.shape({(x, y), (x, y + 1), (x, y + 2), (x, y + 4)}, "red1", o=False)
        elif kind == "puff":     # 害羞冒的熱氣
            s.shape({(x, y), (x + 1, y - 1), (x, y - 2)}, "pink1", o=False)
    return s


# ============================================================ 每種心情的每一格

def idle(f):
    return {"hy": 0 if f % 16 < 8 else 1, "crest": tri(f, 16), "eyes": "closed" if f in (21, 22) else "open",
            "beak": "open" if f in (27, 28) else "shut", "flag": f // 2}


def hello(f):
    return {"hop": (0, 2, 3, 2, 0, 0, 0, 0, 0, 1, 2, 1, 0, 0, 0, 0)[f], "crest": tri(f, 8),
            "eyes": "happy", "beak": "big" if f % 4 < 2 else "open", "al": "wave1" if f % 4 < 2 else "wave2", "flag": f,
            "fx": [("spark", 46, 12, f % 4 < 2), ("spark", 55, 20, f % 4 >= 2)] if f % 8 < 6 else []}


def talk(f):
    return {"hy": 0 if f < 4 else 1, "crest": tri(f, 8), "eyes": "open", "beak": "open" if f % 4 < 2 else "shut", "flag": f // 2}


def point(f):
    return {"hy": 0 if f % 8 < 4 else 1, "crest": tri(f, 16), "eyes": "closed" if f == 13 else "open",
            "beak": "open" if f % 4 < 2 else "shut", "ar": "point", "flag": f // 2,
            "fx": [("spark", 61, 45, 0)] if f % 8 < 3 else []}


def happy(f):
    return {"hop": (0, 2, 4, 4, 2, 0, 0, 0)[f % 8], "crest": tri(f, 8, 2), "eyes": "happy", "beak": "big",
            "al": "wave1" if f % 4 < 2 else "wave2", "ar": "flap" if f % 4 < 2 else "down", "flag": f, "blush": 2,
            "fx": [("spark", 44 + (f * 3) % 8, 8 + (f * 7) % 9, (f + 1) % 2), ("spark", 56 + (f * 5) % 5, 16 + (f * 3) % 6, f % 2),
                   ("note", 52, 10 - (f % 8) // 2)]}


def wow(f):
    return {"hop": (0, 3, 5, 5, 3, 0, 0, 0)[f % 8], "crest": tri(f, 4), "eyes": "star", "beak": "big",
            "al": "wave1" if f % 4 < 2 else "wave2", "ar": "flap" if f % 4 < 2 else "down", "flag": f, "blush": 2,
            "fx": [("spark", 43 + (f * 5) % 9, 8 + (f * 3) % 8, f % 2), ("spark", 54 + (f * 7) % 7, 14 + (f * 5) % 9, (f + 1) % 2),
                   ("spark", 38 + (f * 11) % 7, 5 + (f * 3) % 4, f % 2), ("bang", 60, 8 + (f % 2))]}


def sorry(f):
    drop = (f % 16) // 2
    return {"hy": 1, "crest": -1, "eyes": "closed" if f in (9, 10) else "sad",
            "beak": "shut" if f % 8 < 6 else "open", "flag": f // 4, "fx": [("sweat", 43, 14 + drop)] if drop < 6 else []}


def shy(f):
    return {"dx": (1, 0, -1, 0)[f % 4] if f < 10 else 0, "hy": 1, "crest": tri(f, 4), "eyes": "shut" if f < 12 else "happy",
            "blush": 2, "beak": "shut", "flag": f,
            "fx": [("puff", 11, 16 - (f % 6) // 2), ("puff", 42, 16 - ((f + 3) % 6) // 2), ("heart", 51, 12 - (f % 8) // 2)] if f % 2 == 0 or f > 8 else []}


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
    bgc = (242, 207, 143)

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
