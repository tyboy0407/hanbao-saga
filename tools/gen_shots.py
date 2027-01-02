# -*- coding: utf-8 -*-
"""憨包戰紀 — 效果演出的投擲物小圖產生器。

卡片效果發動時丟出去的東西（撲克牌、彈珠、骰子、冥紙……），16x16 的像素圖，遊戲裡放大 3 倍：

    art/shot/<代號>.png

代號要和 scripts/cards.gd 的 SHOTS 對得上（另外兩張 cardback、copy 是偷牌和複製用的，不在選單裡）。
會指方向的（飛鏢、飛刀、火球……）一律畫成頭朝右，遊戲裡照飛行方向轉。

    python tools/gen_shots.py                    產生 art/shot/*.png
    python tools/gen_shots.py --sheet <資料夾>    另外輸出檢查用的總覽圖（需要 Pillow）
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_art as GA

SZ = 16
TOOLS = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(TOOLS, "..", "art", "shot")
SHOTS = {}


def shot(name):
    def deco(fn):
        SHOTS[name] = fn
        return fn
    return deco


@shot("card")  # 撲克牌：白底紅菱形
def _(s):
    s.r(4, 2, 11, 13, "W")
    s.d([(7, 6), (8, 6), (6, 7), (7, 7), (8, 7), (9, 7), (6, 8), (7, 8), (8, 8), (9, 8), (7, 9), (8, 9)], "red1")
    s.d([(5, 3), (10, 12)], "red1")
    s.d([(11, y) for y in range(3, 14)], "white0")


@shot("marble")  # 彈珠：透明的玻璃珠，裡面一道藍色的花紋
def _(s):
    s.e(7.5, 7.5, 4.5, 4.5, "ice")
    s.d([(6, 8), (7, 7), (8, 7), (9, 8), (8, 9), (7, 9)], "blue1")
    s.d([(5, 5), (6, 5), (5, 6)], "W")


@shot("dice")  # 骰子：五點，中間那點是紅的
def _(s):
    s.r(3, 3, 12, 12, "W")
    for (x, y) in ((4, 4), (10, 4), (4, 10), (10, 10)):
        s.r(x, y, x + 1, y + 1, "K", o=False)
    s.r(7, 7, 8, 8, "red1", o=False)
    s.d([(12, y) for y in range(4, 13)] + [(x, 12) for x in range(4, 13)], "white0")


@shot("token")  # 代幣：銀色的遊戲幣，中間一圈
def _(s):
    s.e(7.5, 7.5, 4.7, 4.7, "grey")
    s.e(7.5, 7.5, 3, 3, "grey2", o=False)
    s.d([(7, 7), (8, 7), (7, 8), (8, 8)], "grey0")
    s.d([(5, 4), (4, 5)], "W")


@shot("dart")  # 飛鏢：尖頭朝右，紅色的尾翼
def _(s):
    s.p([(1, 3), (5, 7), (1, 7)], "red")
    s.p([(1, 8), (5, 8), (1, 12)], "red")
    s.r(4, 7, 11, 8, "yellow")
    s.p([(11, 6), (14, 7.5), (11, 9)], "grey")


@shot("cork")  # 軟木塞：射擊攤的子彈
def _(s):
    s.r(4, 5, 11, 10, "tan")
    s.d([(6, 6), (9, 8), (7, 9), (10, 6)], "tan0")
    s.d([(5, 5), (6, 5)], "tan2")


@shot("knife")  # 飛刀：刀尖朝右
def _(s):
    s.r(1, 6, 5, 9, "brown")
    s.p([(6, 6), (14, 7.5), (6, 9)], "grey")
    s.d([(7, 7), (8, 7), (9, 7), (10, 7)], "W")
    s.r(5, 5, 6, 10, "yellow")


@shot("fire")  # 火球：往右飛，後面拖著火尾巴
def _(s):
    s.p([(1, 7.5), (8, 4), (8, 11)], "red")
    s.e(9.5, 7.5, 4.5, 4.5, "glow")
    s.e(10, 7.5, 2, 2, "glow2", o=False)


@shot("oil")  # 油滴：金黃色的一滴熱油
def _(s):
    s.p([(2, 7.5), (8, 4), (8, 11)], "yellow")
    s.e(9.5, 7.5, 4, 4, "yellow")
    s.d([(9, 5), (10, 5), (8, 6)], "W")


@shot("pepper")  # 胡椒粉：一團粉，裡面黑的紅的小顆粒
def _(s):
    s.e(7.5, 7.5, 5.2, 4.2, "cream")
    s.d([(5, 6), (9, 5), (7, 8), (11, 8), (4, 9), (8, 10)], "K")
    s.d([(6, 9), (10, 7), (7, 5), (12, 6)], "red1")


@shot("food")  # 熱炒：一口青菜配一尾蝦
def _(s):
    s.e(6, 9, 4.5, 3.5, "green")
    s.d([(4, 8), (6, 10), (7, 8)], "green2")
    s.e(10.5, 6, 3.5, 3, "shrimp")
    s.d([(9, 5), (11, 6), (12, 4)], "shrimp2")


@shot("ball")  # 地瓜球：炸得金黃的一顆
def _(s):
    s.e(7.5, 7.5, 4.7, 4.7, "golden")
    s.d([(5, 5), (6, 4), (5, 6)], "golden2")
    s.d([(9, 10), (10, 9)], "golden0")


@shot("roach")  # 蟑螂：頭朝右，六隻腳
def _(s):
    s.d([(4, 3), (5, 4), (8, 3), (8, 4), (11, 3), (10, 4), (4, 12), (5, 11), (8, 12), (8, 11), (11, 12), (10, 11)], "K")
    s.d([(14, 4), (13, 5), (14, 11), (13, 10)], "K")
    s.e(7.5, 7.5, 5, 3, "sugar")
    s.e(12, 7.5, 1.6, 1.8, "sugar")
    s.d([(5, 7), (7, 6), (9, 7)], "sugar2")


@shot("ice")  # 冰晶：尖端朝右的菱形冰塊
def _(s):
    s.p([(1, 7.5), (8, 3), (14, 7.5), (8, 12)], "ice")
    s.d([(5, 7), (6, 6), (7, 5), (8, 5)], "W")
    s.d([(8, 10), (10, 9), (11, 8)], "ice0")


@shot("snow")  # 雪球
def _(s):
    s.e(7.5, 7.5, 4.7, 4.7, "white")
    s.d([(5, 5), (6, 4), (5, 6)], "W")
    s.d([(9, 10), (10, 9), (11, 8), (8, 11)], "white0")


@shot("wisp")  # 鬼火：藍綠色的火團，往右飄，中間一張小臉
def _(s):
    s.p([(1, 7.5), (8, 4), (8, 11)], "teal")
    s.e(9.5, 7.5, 4.5, 4.5, "teal")
    s.e(10, 7.5, 2.6, 2.6, "#b6fbe6", o=False)
    s.d([(9, 7), (11, 7)], "K")


@shot("joss")  # 冥紙：土黃色的紙錢，中間一塊金箔
def _(s):
    s.p([(2, 4), (13, 3), (14, 11), (3, 12)], "tan")
    s.r(6, 6, 10, 9, "yellow", o=False)
    s.d([(8, 7), (7, 8)], "red1")


@shot("net")  # 漁網：撈金魚的紙網，把手朝左
def _(s):
    s.r(0, 7, 4, 8, "pink")
    s.e(9.5, 7.5, 5.2, 5.2, "pink")
    s.e(9.5, 7.5, 4, 4, "W", o=False)
    s.d([(7, 6), (9, 6), (11, 6), (8, 8), (10, 8), (12, 8), (7, 10), (9, 10), (11, 10)], "white0")


@shot("claw")  # 夾爪：娃娃機的三爪，爪子朝下
def _(s):
    s.r(7, 0, 8, 3, "grey")
    s.r(4, 3, 11, 5, "grey")
    s.p([(4, 5), (2, 10), (4, 14), (5, 13), (4, 10), (6, 5)], "grey")
    s.p([(11, 5), (13, 10), (11, 14), (10, 13), (11, 10), (9, 5)], "grey")
    s.r(7, 5, 8, 11, "grey")
    s.d([(5, 3), (6, 3)], "W")
    s.d([(7, 4), (8, 4)], "red1")


@shot("hand")  # 水鬼的手：青綠色的手，往右伸
def _(s):
    s.r(0, 6, 7, 9, "teal")
    s.r(10, 3, 13, 4, "teal")
    s.r(11, 7, 15, 8, "teal")
    s.r(10, 11, 13, 12, "teal")
    s.e(8.5, 7.5, 3, 3.5, "teal")
    s.d([(2, 5), (4, 11)], "ice1")
    s.d([(7, 6), (8, 6)], "teal2")


@shot("wind")  # 一陣風：三道往右捲的氣流
def _(s):
    s.d([(x, 4) for x in range(2, 11)] + [(11, 3), (12, 2), (11, 1), (10, 2)], "W")
    s.d([(x, 8) for x in range(0, 13)] + [(13, 7), (14, 6), (13, 5), (12, 6)], "W")
    s.d([(x, 12) for x in range(3, 10)] + [(10, 11), (11, 10), (10, 9)], "W")


@shot("heart")  # 愛心
def _(s):
    s.e(5, 5.5, 3, 3, "pink")
    s.e(10, 5.5, 3, 3, "pink")
    s.p([(2, 7), (13, 7), (7.5, 13)], "pink")
    s.r(4, 5, 11, 7, "pink", o=False)
    s.d([(4, 4), (5, 4)], "W")


@shot("star")  # 星星
def _(s):
    s.p([(7.5, 1), (9.5, 5.5), (14, 6), (10.5, 9), (11.5, 14), (7.5, 11.5), (3.5, 14), (4.5, 9), (1, 6), (5.5, 5.5)], "yellow")
    s.d([(7, 4), (7, 5), (6, 6)], "W")


@shot("coin")  # 銅板：中間一個方孔
def _(s):
    s.e(7.5, 7.5, 4.7, 4.7, "yellow")
    s.r(7, 7, 8, 8, "yellow0", o=False)
    s.d([(5, 4), (4, 5)], "W")
    s.d([(10, 11), (11, 10)], "yellow0")


@shot("sausage")  # 香腸：烤得紅紅的一條，兩頭綁著
def _(s):
    s.p([(2, 9), (4, 5), (11, 4), (14, 6), (12, 10), (5, 11)], "red")
    s.d([(5, 6), (6, 6), (7, 5), (8, 5)], "red2")
    s.d([(6, 9), (9, 8), (11, 7)], "red0")
    s.d([(1, 10), (15, 5)], "tan")


@shot("meatball")  # 貢丸：灰白色的一顆，Q 彈
def _(s):
    s.e(7.5, 7.5, 4.7, 4.7, "cream")
    s.d([(5, 5), (6, 4), (5, 6)], "W")
    s.d([(9, 10), (10, 9), (10, 10)], "cream0")
    s.d([(8, 6), (6, 9)], "tan1")


@shot("hammer")  # 槌子：頭朝下，從上面砸下來
def _(s):
    s.r(7, 0, 8, 8, "brown")
    s.r(3, 8, 12, 13, "grey")
    s.d([(4, 9), (5, 9), (6, 9)], "W")
    s.d([(3, 13), (12, 13), (11, 12)], "grey0")


@shot("talk")  # 碎碎念：對話框裡三個點
def _(s):
    s.p([(4, 10), (3, 14), (8, 11)], "white")
    s.e(7.5, 6, 6.5, 4.8, "white")
    s.d([(4, 5), (5, 5), (4, 6), (5, 6), (7, 5), (8, 5), (7, 6), (8, 6), (10, 5), (11, 5), (10, 6), (11, 6)], "K")


@shot("douhua")  # 豆花：藍邊的碗，白嫩嫩的豆花淋糖水
def _(s):
    s.p([(1, 7), (14, 7), (12, 13), (3, 13)], "blue")
    s.e(7.5, 6.5, 6, 2.6, "cream")
    s.d([(5, 6), (6, 6), (9, 7), (10, 6)], "sugar1")
    s.d([(4, 10), (5, 11)], "W")


@shot("snail")  # 蝸牛：頭朝右，慢慢來
def _(s):
    s.r(1, 11, 13, 13, "yellow")
    s.p([(11, 13), (11, 8), (13, 7), (14, 8), (14, 13)], "yellow")
    s.d([(12, 5), (14, 5), (12, 6), (14, 6)], "yellow0")
    s.d([(13, 9)], "K")
    s.e(6, 7.5, 4.5, 4.5, "brown")
    s.d([(6, 7), (7, 7), (7, 8), (6, 9), (5, 8), (5, 6), (6, 5), (8, 6)], "brown0")
    s.d([(4, 5), (5, 4)], "brown2")


@shot("hotwater")  # 熱水：一瓢潑出去的水，冒著白煙，往右
def _(s):
    s.p([(1, 9.5), (8, 6), (8, 13)], "blue")
    s.e(9.5, 9.5, 4.5, 4, "blue")
    s.d([(9, 8), (10, 8), (8, 9)], "W")
    s.r(5, 2, 6, 3, "white", o=False)
    s.r(9, 1, 10, 2, "white", o=False)
    s.r(12, 3, 13, 4, "white", o=False)


@shot("stamp")  # 印章：紅色的「不合格」，章面朝下，從上面蓋下來
def _(s):
    s.r(6, 0, 9, 6, "brown")
    s.d([(7, 1), (7, 2)], "brown2")
    s.r(2, 7, 13, 13, "red")
    s.d([(x, 12) for x in range(3, 13)], "red0")
    s.d([(3, 8), (4, 8), (5, 8)], "red2")


@shot("grab")  # 人群的手：肉色的手往右伸，藍色袖口
def _(s):
    s.r(0, 6, 7, 9, "skin")
    s.r(10, 3, 13, 4, "skin")
    s.r(11, 7, 15, 8, "skin")
    s.r(10, 11, 13, 12, "skin")
    s.e(8.5, 7.5, 3, 3.5, "skin")
    s.r(0, 5, 2, 10, "blue")


@shot("leaf")  # 樹葉：魔神仔帽子上那一片
def _(s):
    s.p([(2, 13), (4, 5), (10, 2), (13, 3), (12, 9), (6, 13)], "green")
    s.d([(4, 11), (5, 10), (6, 9), (7, 8), (8, 7), (9, 6), (10, 5)], "green2")
    s.d([(1, 14), (2, 14)], "brown1")


@shot("cardback")  # 卡背：偷牌的時候飛過去的那一張（看不到是哪張）
def _(s):
    s.r(3, 1, 12, 14, "purple")
    s.d([(x, 2) for x in range(4, 12)] + [(x, 13) for x in range(4, 12)] + [(4, y) for y in range(2, 14)] + [(11, y) for y in range(2, 14)], "yellow1")
    s.d([(7, 6), (8, 6), (6, 7), (7, 7), (8, 7), (9, 7), (6, 8), (7, 8), (8, 8), (9, 8), (7, 9), (8, 9)], "yellow2")


@shot("copy")  # 分身：複製的時候飛過去的那一張（淡淡的）
def _(s):
    s.r(3, 1, 12, 14, "ice")
    s.d([(x, 2) for x in range(4, 12)] + [(x, 13) for x in range(4, 12)] + [(4, y) for y in range(2, 14)] + [(11, y) for y in range(2, 14)], "W")
    s.d([(6, 5), (7, 4), (8, 8), (9, 7)], "W")


def build_all():
    GA.set_canvas(SZ, SZ)
    out = {}
    try:
        for name, fn in SHOTS.items():
            s = GA.Sprite()
            fn(s)
            s.finish()
            out[name] = s
    finally:
        GA.set_canvas(GA.N, GA.N)
    return out


def main():
    sprites = build_all()
    os.makedirs(OUT, exist_ok=True)
    for name, s in sprites.items():
        rows = [[(p if p is not None else (0, 0, 0, 0)) for p in row] for row in s.px]
        GA.write_png(os.path.join(OUT, name + ".png"), SZ, SZ, rows)
    print("wrote %d shots: %s" % (len(sprites), " ".join(sprites)))
    if "--sheet" in sys.argv:
        from PIL import Image
        out_dir = sys.argv[sys.argv.index("--sheet") + 1]
        os.makedirs(out_dir, exist_ok=True)
        z, pad, cols = 8, 8, 9
        names = list(sprites)
        cell = SZ * z + pad * 2
        rows_n = (len(names) + cols - 1) // cols
        im = Image.new("RGB", (cols * cell, rows_n * cell * 2), (217, 210, 196))
        for half, bg in enumerate(((217, 210, 196), (58, 48, 84))):
            for i, name in enumerate(names):
                tile = Image.new("RGBA", (SZ, SZ), bg + (255,))
                for y in range(SZ):
                    for x in range(SZ):
                        p = sprites[name].px[y][x]
                        if p is not None:
                            tile.putpixel((x, y), p)
                tile = tile.resize((SZ * z, SZ * z), Image.NEAREST)
                im.paste(Image.new("RGB", (cell, cell), bg), ((i % cols) * cell, (half * rows_n + i // cols) * cell))
                im.paste(tile, ((i % cols) * cell + pad, (half * rows_n + i // cols) * cell + pad))
        im.save(os.path.join(out_dir, "shots.png"))
        print("preview ->", out_dir)


if __name__ == "__main__":
    main()
