# -*- coding: utf-8 -*-
"""憨包戰紀 — 攤販的表情圖。

拿 gen_art.py 裡的攤販頭像，跳過眉毛、眼睛、嘴巴那幾個形狀，再畫上新的表情，
輸出到 ../art/face/<攤販>_<表情>.png（32x32）。表情什麼時候出現寫在 scripts/main.gd 的 mood_now()。

    python tools/gen_faces.py                  產生全部
    python tools/gen_faces.py --sheet 檔名.png  另外存一張放大的總覽圖

    hurt 受傷　worry 快輸了　proud 放大招　happy 開心、贏了　sad 輸了
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_art as GA  # noqa: E402

# skip：原本頭像裡畫五官的形狀編號（用 gen_anim.py --ops hero_xxx 查）。
# l／r：左右眼 4x3 點陣的左上角；brow：眉毛在哪一列；m：嘴巴（12 格寬、置中）的最上面一列；
# b：眉毛的顏色；drop：汗滴的位置；big：嘴巴放得下三列高
FACES = {
    "chicken": dict(skip=[6, 7, 8, 11], l=10, r=18, y=15, brow=13, m=22, b="W", drop=(22, 12), big=True),
    "boba": dict(skip=[8, 9, 10], l=11, r=17, y=16, brow=14, m=21, b="K", drop=(22, 15), big=True),
    "tofu": dict(skip=[9, 10], l=10, r=18, y=16, brow=12, m=22, b="grey0", drop=(23, 11), big=True),
    "ice": dict(skip=[8, 9, 10], l=11, r=17, y=16, brow=14, m=21, b="K", drop=(22, 15), big=True),
    "goldfish": dict(skip=[8, 11], l=10, r=18, y=14, brow=12, m=22, b="K", drop=(23, 12), big=True),
    "wok": dict(skip=[8, 9, 10, 11], l=10, r=18, y=17, brow=15, m=22, b="K", drop=(23, 15), big=True),
}
MOODS = ["hurt", "worry", "proud", "happy", "sad"]
# 左眼的點陣（右眼左右相反）
EYES = {
    "hurt": ["XX..", "..XX", "XX.."],
    "worry": ["....", ".XX.", ".XX."],
    "proud": ["XXX.", ".XX.", "...."],
    "happy": [".XX.", "X..X", "...."],
    "sad": ["X..X", ".XX.", "...."],
}
# 左邊的眉毛（兩列，右邊左右相反）；外側在左
BROWS = {
    "hurt": None,
    "worry": ["..XX", "XX.."],
    "proud": ["XX..", "..XX"],
    "happy": ["XXXX", "...."],
    "sad": ["..XX", "XX.."],
}


class Skip:
    """把呼叫轉給真正的 Sprite，但跳過指定編號的形狀。"""

    def __init__(self, s, skip):
        self.s, self.skip, self.n = s, set(skip), 0

    def __getattr__(self, k):
        f = getattr(self.s, k)

        def call(*a, **kw):
            i = self.n
            self.n += 1
            if i not in self.skip:
                f(*a, **kw)
        return call


def flip(rows):
    return [r[::-1] for r in rows]


def mouth(s, mood, y):
    if mood == "hurt":      # 咬牙
        s.r(13, y, 18, y + 2, "K", o=False)
        s.d([(14, y + 1), (15, y + 1), (16, y + 1), (17, y + 1)], "W")
    elif mood == "worry":   # 波浪嘴
        s.d([(13, y + 1), (14, y), (15, y + 1), (16, y), (17, y + 1), (18, y)], "K")
    elif mood == "proud":   # 一邊翹起來的大笑
        s.d([(x, y) for x in range(12, 20)], "K")
        s.d([(x, y + 1) for x in range(13, 19)], "W")
        s.d([(12, y + 1), (19, y + 1), (13, y + 2), (14, y + 2), (15, y + 2), (16, y + 2), (17, y + 2), (18, y + 2), (20, y - 1)], "K")
    elif mood == "happy":   # 張嘴笑
        s.r(13, y, 18, y, "K", o=False)
        s.r(13, y + 1, 18, y + 1, "red0", o=False)
        s.r(14, y + 2, 17, y + 2, "K", o=False)
        s.d([(12, y), (19, y), (13, y + 1), (18, y + 1)], "K")
        s.d([(15, y + 1), (16, y + 1)], "pink1")
    else:                   # 嘴角往下
        s.d([(14, y), (15, y), (16, y), (17, y), (13, y + 1), (18, y + 1)], "K")


def face(hid, mood):
    f = FACES[hid]
    s = GA.Sprite()
    GA.ART["hero_" + hid](Skip(s, f["skip"]))
    s.bm(f["l"], f["y"], EYES[mood], "K", o=False)
    s.bm(f["r"], f["y"], flip(EYES[mood]), "K", o=False)
    if BROWS[mood] and not (mood == "happy" and hid == "tofu"):
        s.bm(f["l"], f["brow"], BROWS[mood], f["b"], o=False)
        s.bm(f["r"], f["brow"], flip(BROWS[mood]), f["b"], o=False)
    mouth(s, mood, f["m"])
    if mood == "worry":     # 汗滴
        x, y = f["drop"]
        s.d([(x, y), (x - 1, y + 1), (x, y + 1), (x - 1, y + 2), (x, y + 2)], "ice1")
        s.d([(x - 1, y + 1)], "W")
    elif mood == "sad":     # 兩行眼淚
        for x in (f["l"] + 1, f["r"] + 2):
            s.d([(x, f["y"] + 2 + i) for i in range(5)], "blue2")
            s.d([(x, f["y"] + 3), (x, f["y"] + 6)], "W")
    elif mood == "happy":   # 腮紅
        s.d([(f["l"] - 1, f["y"] + 3), (f["l"], f["y"] + 3), (f["r"] + 3, f["y"] + 3), (f["r"] + 4, f["y"] + 3)], "pink2")
    elif mood == "hurt":    # 額頭旁邊的十字
        s.d([(f["l"] - 1, f["brow"]), (f["l"], f["brow"] + 1)], "red1")
    s.finish()
    return [[(p if p is not None else (0, 0, 0, 0)) for p in row] for row in s.px]


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    out = os.path.join(here, "..", "art", "face")
    os.makedirs(out, exist_ok=True)
    all_rows = []
    for hid in FACES:
        line = []
        for mood in MOODS:
            rows = face(hid, mood)
            GA.write_png(os.path.join(out, "%s_%s.png" % (hid, mood)), GA.N, GA.N, rows)
            line.append(rows)
        all_rows.append(line)
    print("wrote %d faces" % (len(FACES) * len(MOODS)))
    if "--sheet" in sys.argv:
        z, bg = 6, GA.hexc("d9d2c4")
        cell = GA.N * z + 8
        sheet = [[bg] * (cell * len(MOODS)) for _ in range(cell * len(FACES))]
        for j, line in enumerate(all_rows):
            for i, rows in enumerate(line):
                for y in range(GA.N * z):
                    for x in range(GA.N * z):
                        p = rows[y // z][x // z]
                        if p[3]:
                            sheet[j * cell + 4 + y][i * cell + 4 + x] = p
        GA.write_png(sys.argv[sys.argv.index("--sheet") + 1], len(sheet[0]), len(sheet), sheet)


if __name__ == "__main__":
    main()
