# -*- coding: utf-8 -*-
"""憨包戰紀 — 動態卡面：把 gen_art.py 的每張圖重畫成 32 格的循環動畫（逐格重畫，不是把整張圖拉來拉去）。

    python tools/gen_anim.py            產生 art/anim/<名字>.png（8x4 格，每格 32x32）
    python tools/gen_anim.py --ops 名字  列出那張圖每一筆形狀的編號（寫動作表時要對編號）
    python tools/gen_anim.py --sheet 目錄  另外輸出檢查用的分格圖和 GIF

做法：gen_art.py 的每張圖是一筆一筆形狀疊出來的。這裡把形狀錄下來，每一格依照動作表
（ANIMS）把指定的形狀平移、拉長、旋轉、變形後重新上色、重新描外框，再疊上蒸氣、火星、亮點等效果。

動畫規則整理自這幾份公開的像素動畫 skill（都只取做法，沒有用它們的程式或素材）：
  - xikhar/pixelcore（MIT）：動作一律走整數像素；每秒 6～12 步的「定格」節奏最耐看；
    每個週期都要整除循環長度，最後一格接回第一格；活的東西不要超過 1.5 秒完全不動；
    次要動作慢主體 80～120 毫秒；火焰閃的是火自己的像素，不是整張圖的亮度；不畫光暈。
  - omer-metin/skills-for-antigravity 的 pixel-art-sprites（Apache-2.0）：待機動畫每格 200～300 毫秒、
    呼吸 300～500 毫秒；外框固定 1 像素；粒子和光不描框；陰影偏冷、亮部偏暖；
    半透明只用 25／50／75% 三階；「四格好動作勝過十二格平庸的」。
  - willibrandon/pixel-plugin 的 pixel-art-animator（MIT）：呼吸用兩格來回、每格 400～500 毫秒；
    動作要有預備、定格、收尾。
  - SpriteCook/skills 的 spritecook-animate-assets（MIT）：循環要比對頭尾兩格；
    只閃一格又變回去的孤立像素要修掉；32 像素以下臉要畫簡單。
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_art as GA  # noqa: E402

N = GA.N
FPS = 8          # 每秒 8 步（125 毫秒一格）
FRAMES = 32      # 一個循環 4 秒；所有週期都要整除 32
COLS = 8


# ============================================================ 錄下每一筆形狀

class Rec(GA.Sprite):
    def __init__(self):
        GA.Sprite.__init__(self)
        self.ops = []
        self.tag = ""

    def shape(self, mask, spec, o=True):
        self.ops.append({"k": "s", "m": frozenset(mask), "spec": spec, "o": o, "tag": self.tag})
        GA.Sprite.shape(self, mask, spec, o)

    def erase(self, mask):
        self.ops.append({"k": "e", "m": frozenset(mask), "spec": "", "o": False, "tag": self.tag})
        GA.Sprite.erase(self, mask)

    def eyes(self, x1, x2, y, h=2, spec="K"):
        self.tag = "eyes"
        GA.Sprite.eyes(self, x1, x2, y, h, spec)
        self.tag = ""


def record(name):
    s = Rec()
    GA.ART[name](s)
    return s.ops


def bbox(mask):
    xs = [p[0] for p in mask]
    ys = [p[1] for p in mask]
    return min(xs), min(ys), max(xs), max(ys)


# ============================================================ 形狀的變形（全部落在整數像素上）

def t_shift(mask, dx, dy):
    if dx == 0 and dy == 0:
        return mask
    return frozenset((x + dx, y + dy) for (x, y) in mask)


def t_cut(mask, row, d):
    """呼吸：d=+1 把 row 以上整個往上抬一格（row 那一列補一列）；d=-1 往下壓一格（row 那一列被蓋掉）。"""
    if d == 0:
        return mask
    out = set()
    for (x, y) in mask:
        if d > 0:
            if y <= row:
                out.add((x, y - 1))
            if y >= row:
                out.add((x, y))
        else:
            if y < row:
                out.add((x, y + 1))
            elif y > row:
                out.add((x, y))
    return frozenset(out)


def t_cutx(mask, col, d):
    """左右版的 t_cut：d=+1 讓 col 左邊往左多一格（變寬），d=-1 變窄。"""
    if d == 0:
        return mask
    out = set()
    for (x, y) in mask:
        if d > 0:
            if x <= col:
                out.add((x - 1, y))
            if x >= col:
                out.add((x, y))
        else:
            if x < col:
                out.add((x + 1, y))
            elif x > col:
                out.add((x, y))
    return frozenset(out)


def _inverse(mask, fn, pad=3):
    x0, y0, x1, y1 = bbox(mask)
    out = set()
    for y in range(y0 - pad, y1 + pad + 1):
        for x in range(x0 - pad, x1 + pad + 1):
            sx, sy = fn(x + 0.5, y + 0.5)
            if (int(math.floor(sx)), int(math.floor(sy))) in mask:
                out.add((x, y))
    return frozenset(out)


def t_rot(mask, px, py, deg):
    """繞 (px, py) 轉 deg 度。用反向對應（從目的地回頭找來源），轉完不會破洞。"""
    if deg == 0:
        return mask
    a = math.radians(-deg)
    ca, sa = math.cos(a), math.sin(a)
    cx, cy = px + 0.5, py + 0.5

    def fn(x, y):
        dx, dy = x - cx, y - cy
        return cx + dx * ca - dy * sa, cy + dx * sa + dy * ca
    return _inverse(mask, fn, 6 if abs(deg) <= 30 else N)   # 轉很多的時候會離原本的位置很遠，要找整張圖


def t_scale(mask, ax, ay, kx, ky):
    if kx == 1 and ky == 1:
        return mask
    cx, cy = ax + 0.5, ay + 0.5
    return _inverse(mask, lambda x, y: (cx + (x - cx) / kx, cy + (y - cy) / ky), 5)


def t_shear(mask, ay, k, down=False):
    """搖擺：離 ay 越遠的列往旁邊偏越多（每 1/|k| 列偏一格）。down＝根在上面、往下垂的東西（觸手、鬍子、馬尾）。"""
    if k == 0:
        return mask
    if down:
        return frozenset((x + int(round((y - ay) * k)) if y > ay else x, y) for (x, y) in mask)
    return frozenset((x + int(round((ay - y) * k)) if y < ay else x, y) for (x, y) in mask)


def t_wave(mask, x0, v, sign=1):
    """旗子、頭巾尾巴的波浪：離 x0（綁住的那一邊）越遠的欄跟著波形上下一格。sign=-1 表示往左飄。"""
    out = set()
    for (x, y) in mask:
        d = (x - x0) * sign
        dy = (0, 1, 0, -1)[(d // 2 + v) % 4] if d >= 1 else 0
        out.add((x, y + dy))
    return frozenset(out)


def t_flame(mask, v, seed, box):
    """火焰的第 v 種樣子（0～7）：越靠上面的列左右晃越多，火舌伸縮 0～2 格。底部不動。box＝整團火的範圍。"""
    x0, y0, x1, y1 = box
    h = max(1, y1 - y0)
    grow = (0, 1, 2, 1, 0, -1, 0, 1)[(v + seed) % 8]
    out = set()
    for (x, y) in mask:
        up = (y1 - y) / float(h)                       # 0 在底、1 在火舌尖
        wob = math.sin((v / 8.0) * 2 * math.pi + y * 0.9 + seed * 1.7)
        dx = int(round(wob * (0.2 + up * 1.1)))
        ny = y1 - int(round((y1 - y) * (1.0 + grow * 0.09)))
        out.add((x + dx, ny))
        if ny < y1 and grow > 0:
            out.add((x + dx, ny + 1))                  # 拉長時補洞
    return frozenset(out)


def closed_eyes(mask):
    """把眼睛閉成一條橫線：每隻眼睛（相連的一塊）只留最下面那列，太窄的話左右各加一格。"""
    todo = set(mask)
    out = set()
    while todo:
        seed = todo.pop()
        comp = {seed}
        stack = [seed]
        while stack:
            x, y = stack.pop()
            for q in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if q in todo:
                    todo.discard(q)
                    comp.add(q)
                    stack.append(q)
        x0, y0, x1, y1 = bbox(comp)
        yy = y1 if y1 - y0 < 3 else y1 - 1
        if x1 - x0 < 1:
            x0, x1 = x0 - 1, x1 + 1
        out |= {(x, yy) for x in range(x0, x1 + 1)}
    return frozenset(out)


# ============================================================ 動作表的積木
# 每一個積木回傳 dict；make() 依序套用。ops 可以是編號、(起, 迄) 範圍，或它們的清單；None＝全部的「根」。
# 「根」是直接畫在空白上的形狀；整個畫在別的形狀上面的（眼睛、嘴巴、花紋、反光）會自動跟著底下那個形狀動，
# 所以動作表通常只要點名大塊的形狀。

def _ops(v, n):
    if v is None:
        return None
    if isinstance(v, int):
        v = [v]
    out = []
    for it in v:
        if isinstance(it, tuple):
            out += list(range(it[0], it[1] + 1))
        else:
            out.append(it)
    return [i if i >= 0 else n + i for i in out]


def breathe(cut, period=16, up=None, ops=None, still=None, lag=None, wide=False, phase=0):
    """呼吸：cut 那一列以上抬高一格（cut 那列補一列，腳不動）。up＝抬高維持幾格；still＝不跟著動的形狀；
    lag＝慢一格才跟上的形狀（帽子、手上的東西）；wide＝落下來時多壓扁一格再彈回（軟軟的東西）。"""
    return {"k": "breathe", "cut": cut, "period": period, "up": up, "ops": ops, "still": still, "lag": lag,
            "wide": wide, "phase": phase}


def bob(ops=None, amp=1, period=16, phase=0, lag=None, still=None):
    """漂浮：整個上下移動 amp 格（沒有腳的東西）。"""
    return {"k": "bob", "ops": ops, "amp": amp, "period": period, "phase": phase, "lag": lag, "still": still}


def blink(ops=None, at=(21, 22), hide=None):
    """眨眼：ops 預設是用 s.eyes() 畫的眼睛。hide＝閉眼時要藏起來的形狀（瞳孔、反光）。"""
    return {"k": "blink", "ops": ops, "at": at, "hide": hide}


def wag(ops, pivot, deg=10, period=8, phase=0, poses=None):
    """來回擺動：繞 pivot 轉 +deg、0、-deg、0。poses 可以自己給每一格的角度（長度要整除 32）。"""
    return {"k": "wag", "ops": ops, "pivot": pivot, "deg": deg, "period": period, "phase": phase, "poses": poses}


def sway(ops, ay, k=0.12, period=16, phase=0, down=False):
    """搖擺：以 ay 那一列為根，離得越遠的列左右偏越多（葉子、麵條、鬍子、觸手）。"""
    return {"k": "sway", "ops": ops, "ay": ay, "kk": k, "period": period, "phase": phase, "down": down}


def wave(ops, x0, period=8, phase=0, sign=1):
    """波浪：旗子、頭巾尾巴。x0＝綁住的那一欄。"""
    return {"k": "wave", "ops": ops, "x0": x0, "period": period, "phase": phase, "sign": sign}


def move(ops, seq, phase=0):
    """照 seq 逐格平移：seq 是 [(dx, dy), ...]，長度要整除 32。"""
    return {"k": "move", "ops": ops, "seq": seq, "phase": phase}


def flame(ops, period=8, seed=0, phase=0):
    """火焰：每格換一種火舌的樣子（畫在火裡面的內焰會自動跟著變）。"""
    return {"k": "flame", "ops": ops, "period": period, "seed": seed, "phase": phase}


def show(ops, frames):
    """只在 frames 這些格出現（閃爍的燈、汗珠、驚嘆號）。"""
    return {"k": "show", "ops": ops, "frames": set(frames)}


def pulse(ops, ax, ay, seq, phase=0):
    """照 seq 逐格縮放：seq 是 [(kx, ky), ...]（心跳、鼓起來）。"""
    return {"k": "pulse", "ops": ops, "ax": ax, "ay": ay, "seq": seq, "phase": phase}


def hop(at, cut, ops=None, h=2):
    """跳一下：預備下壓、跳起 h 格、落地下壓、站好。"""
    return {"k": "hop", "at": at, "ops": ops, "h": h, "cut": cut}


def fx(kind, **kw):
    """疊在最上面的效果（不描框）：steam、ember、sparkle、bubble、heart、note、zzz、star、drop、snow、glint。"""
    d = {"k": "fx", "kind": kind}
    d.update(kw)
    return d


def tri(f, period, phase=0):
    """+1、0、-1、0 的四段來回，每段 period/4 格。"""
    return (1, 0, -1, 0)[((f + phase) % period) * 4 // period]


def rep(v, n):
    return [v] * n


def frames_where(fn):
    return [f for f in range(FRAMES) if fn(f)]


# ============================================================ 效果（粒子，畫在最上面、不描框）

def col(spec, a=255):
    ramp, flat = GA.spec_color(spec)
    c = flat if flat is not None else ramp[1]
    return (c[0], c[1], c[2], a)


def _rng(seed):
    x = (seed * 2654435761 + 12345) & 0x7FFFFFFF

    def nxt():
        nonlocal x
        x = (x * 1103515245 + 12345) & 0x7FFFFFFF
        return (x >> 8) / float(0x7FFFFF)
    return nxt


SPARK = [
    [(0, 0)],
    [(0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)],
    [(0, 0), (1, 0), (-1, 0), (0, 1), (0, -1), (2, 0), (-2, 0), (0, 2), (0, -2)],
    [(0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)],
    [(0, 0)],
]
SYMBOLS = {
    "heart": [(0, 0), (2, 0), (0, 1), (1, 1), (2, 1), (1, 2)],
    "note": [(1, 0), (2, 0), (1, 1), (1, 2), (0, 3), (1, 3)],
    "zzz": [(0, 0), (1, 0), (2, 0), (1, 1), (0, 2), (1, 2), (2, 2)],
    "star": [(1, 0), (0, 1), (1, 1), (2, 1), (1, 2)],
    "drop": [(0, 0), (0, 1)],
    "dot": [(0, 0)],
}
SYMBOL_COLOR = {"heart": "red1", "note": "W", "zzz": "W", "star": "yellow2", "drop": "blue2", "dot": "W"}


def fx_pixels(d, f):
    """回傳這一格要畫的 [(x, y, (r, g, b, a)), ...]。"""
    kind = d["kind"]
    out = []
    if kind == "sparkle":
        # pts: [(x, y, 開始的格), ...]；每顆亮 5 格：點、十字、大十字、十字、點。small＝只到小十字。
        c1, c2 = col(d.get("c", "yellow2")), col("W")
        every = d.get("every", FRAMES)
        for (x, y, t0) in d["pts"]:
            k = (f - t0) % every
            if k >= len(SPARK):
                continue
            pts = SPARK[k]
            if d.get("small") and k == 2:
                pts = SPARK[1]
            for (dx, dy) in pts:
                out.append((x + dx, y + dy, c2 if (dx, dy) == (0, 0) and 1 <= k <= 3 else c1))
    elif kind == "steam":
        # 從 (x, y) 往上飄的熱氣：n 縷輪流冒，一縷飄 life 格、升 rise 格，邊飄邊左右扭、越高越淡
        n = d.get("n", 2)
        life = d.get("life", 16)
        rise = d.get("rise", 8)
        gap = d.get("gap", 5)
        c = col(d.get("c", "W"))
        for i in range(n):
            x0 = d["x"] + i * gap - (n - 1) * gap // 2
            t = (f + i * (life // n) + d.get("phase", 0)) % life
            yy = d["y"] - (t * rise) // life
            a = 200 if t < life * 0.4 else (128 if t < life * 0.75 else 64)
            for s in range(3):
                wob = (0, 1, 0, -1)[((t + s * 2) // 2 + i) % 4]
                out.append((x0 + wob, yy - s, (c[0], c[1], c[2], a if s < 2 else a // 2)))
    elif kind == "ember":
        # 火星：從 rect 底部往上竄的小亮點，越高越紅
        x0, y0, x1, y1 = d["rect"]
        rnd = _rng(d.get("seed", 7))
        for i in range(d.get("n", 4)):
            sx = x0 + int(rnd() * (x1 - x0 + 1))
            t0 = int(rnd() * 16)
            t = (f - t0) % 16
            if t >= 8:
                continue
            yy = y1 - (t * (y1 - y0)) // 7
            wob = (0, 1, 0, -1)[(t + i) % 4]
            c = col("yellow2") if t < 3 else (col("orange1") if t < 6 else col("red1"))
            out.append((sx + wob, yy, c))
    elif kind == "bubble":
        # 泡泡：在 rect 裡往上浮，到頂消失
        x0, y0, x1, y1 = d["rect"]
        rnd = _rng(d.get("seed", 3))
        c = col(d.get("c", "W"), d.get("a", 255))
        period = d.get("period", 16)
        life = d.get("life", 12)
        for i in range(d.get("n", 3)):
            sx = x0 + int(rnd() * (x1 - x0 + 1))
            t0 = int(rnd() * period)
            t = (f - t0) % period
            if t >= life:
                continue
            yy = y1 - (t * (y1 - y0)) // max(1, life - 1)
            wob = (0, 0, 1, 1)[(t // 2 + i) % 4]
            out.append((sx + wob, yy, c))
            if d.get("big") and t > 2:
                out.append((sx + wob + 1, yy, c))
    elif kind in SYMBOLS:
        # 小符號從 (x, y) 冒出來，往上飄 rise 格後消失（rise 給負的就是往下掉）
        c = col(d.get("c", SYMBOL_COLOR[kind]))
        period = d.get("period", 16)
        life = d.get("life", 10)
        t = (f - d.get("t0", 0)) % period
        if t < life:
            rise = d.get("rise", 5)
            dy = (t * abs(rise)) // max(1, life - 1) * (1 if rise > 0 else -1)
            wob = (0, 1, 0, -1)[(t // 2) % 4] if d.get("wob", rise > 0) else 0
            a = 255 if t < life - 3 else (160 if t < life - 1 else 80)
            for (dx, dy2) in SYMBOLS[kind]:
                out.append((d["x"] + dx + wob, d["y"] + dy2 - dy, (c[0], c[1], c[2], a)))
    elif kind == "snow":
        x0, y0, x1, y1 = d["rect"]
        rnd = _rng(d.get("seed", 5))
        c = col(d.get("c", "W"), 235)
        for i in range(d.get("n", 5)):
            sx = x0 + int(rnd() * (x1 - x0 + 1))
            t0 = int(rnd() * FRAMES)
            t = (f - t0) % FRAMES
            yy = y0 + (t * (y1 - y0 + 1)) // FRAMES
            wob = (0, 1, 1, 0)[(t // 3 + i) % 4]
            out.append((sx + wob, yy, c))
    return out


LIGHTER = {}
for _ramp in GA.RAMPS.values():
    _a, _b, _c = [GA.hexc(h) for h in _ramp]
    LIGHTER.setdefault(_a, _b)
    LIGHTER.setdefault(_b, _c)
    LIGHTER.setdefault(_c, (255, 255, 255, 255))


def apply_glint(px, d, f):
    """一道斜斜的亮帶掃過：經過的像素亮一階（照色階換色，不是疊一層白霧）。"""
    t = (f - d.get("at", 2)) % d.get("period", FRAMES)
    span = d.get("span", 8)
    if t >= span:
        return
    only = d.get("rect", (0, 0, N - 1, N - 1))
    lo, hi = only[0] + only[1] - 3, only[2] + only[3] + 3
    pos = lo + t * (hi - lo) // max(1, span - 1)
    wd = d.get("w", 3)
    for y in range(only[1], only[3] + 1):
        for x in range(only[0], only[2] + 1):
            p = px[y][x]
            if p is None or p == GA.K or p[3] < 255:
                continue
            if 0 <= (x + y) - pos < wd:
                px[y][x] = LIGHTER.get(p, (min(255, p[0] + 60), min(255, p[1] + 60), min(255, p[2] + 60), 255))


# ============================================================ 把動作表變成 32 格

ANIMS = {}
RIGID = ("shift", "cut", "cutx", "rot", "shear", "wave", "flame", "scale")


def anim(name, *tracks):
    ANIMS[name] = list(tracks)


def apply_key(m, step):
    kind = step[0]
    if kind == "shift":
        return t_shift(m, step[1], step[2])
    if kind == "cut":
        return t_cut(m, step[1], step[2])
    if kind == "cutx":
        return t_cutx(m, step[1], step[2])
    if kind == "rot":
        return t_rot(m, step[1], step[2], step[3])
    if kind == "shear":
        return t_shear(m, step[1], step[2], step[3])
    if kind == "wave":
        return t_wave(m, step[1], step[2], step[3])
    if kind == "flame":
        return t_flame(m, step[1], step[2], step[3])
    if kind == "scale":
        return t_scale(m, step[1], step[2], step[3], step[4])
    if kind == "closed":
        return closed_eyes(m)
    return m


class Rig:
    """一張圖的骨架：每個形狀的每個像素記得自己畫在誰上面（父形狀），父形狀動的時候跟著動。"""

    def __init__(self, name):
        self.ops = record(name)
        n = len(self.ops)
        self.par = [dict() for _ in range(n)]
        self.major = [None] * n
        self.follower = [False] * n
        for i, o in enumerate(self.ops):
            count = {}
            for p in o["m"]:
                for j in range(i - 1, -1, -1):
                    if self.ops[j]["k"] == "s" and p in self.ops[j]["m"]:
                        self.par[i][p] = j
                        count[j] = count.get(j, 0) + 1
                        break
            if count:
                self.major[i] = max(count, key=lambda j: count[j])
                self.follower[i] = len(self.par[i]) == len(o["m"])
        self.roots = [i for i in range(n) if not self.follower[i]]
        self.cache = {}

    def select(self, v):
        """動作要套在哪些形狀上：None＝所有的根；點名的話，父形狀也被點到的跟班就不重複套。"""
        if v is None:
            return list(self.roots)
        sel = _ops(v, len(self.ops))
        s = set(sel)
        return [i for i in sel if not (self.follower[i] and self.major[i] in s)]

    def run(self, keys, m):
        if not keys or not m:
            return m
        ck = (keys, m)
        got = self.cache.get(ck)
        if got is None:
            got = m
            for step in keys:
                got = apply_key(got, step)
            self.cache[ck] = got
        return got

    def chain(self, j, pts, rigid):
        pts = self.run(rigid[j], pts)
        if self.follower[j] and self.major[j] is not None:
            return self.chain(self.major[j], pts, rigid)
        return pts

    def final(self, i, shape_keys, rigid):
        m = self.ops[i]["m"]
        for step in shape_keys[i]:
            if step[0] == "hide":
                return None
            m = apply_key(m, step)
        if not self.follower[i]:
            return self.run(rigid[i], m)
        groups = {}
        for p in m:
            groups.setdefault(self.par[i].get(p, self.major[i]), set()).add(p)
        out = set()
        for j, sub in groups.items():
            out |= self.chain(j, self.run(rigid[i], frozenset(sub)), rigid)
        return frozenset(out)


def default_tracks(rig):
    ys = [bbox(o["m"])[3] for o in rig.ops if o["k"] == "s"]
    if any(o["tag"] == "eyes" for o in rig.ops):
        return [breathe(max(ys) - 3), blink()]
    return [bob(), fx("glint")]


def make(name):
    """回傳 32 格，每格是 N x N 的像素（None＝透明，或 (r, g, b, a)）。"""
    rig = Rig(name)
    ops = rig.ops
    n = len(ops)
    tracks = ANIMS.get(name) or default_tracks(rig)
    for t in tracks:
        if t["k"] == "detach":
            for i in _ops(t["ops"], n):
                rig.follower[i] = False
    rig.roots = [i for i in range(n) if not rig.follower[i]]
    eye_ops = [i for i, o in enumerate(ops) if o["tag"] == "eyes"]
    base = []
    for f in range(FRAMES):
        shape_keys = [[] for _ in range(n)]
        rigid = [[] for _ in range(n)]
        for t in tracks:
            k = t["k"]
            if k in ("fx", "detach"):
                continue
            sel = rig.select(t.get("ops"))
            if k == "breathe":
                per = t["period"]
                up = t["up"] if t["up"] is not None else per // 2
                still = set(_ops(t["still"], n) or [])
                lag = set(_ops(t["lag"], n) or [])
                for i in sel:
                    if i in still:
                        continue
                    ff = (f + t["phase"] - (1 if i in lag else 0)) % per
                    if ff >= per - up:
                        rigid[i].append(("cut", t["cut"], 1))
                    elif t["wide"] and ff < 2:
                        rigid[i].append(("cut", t["cut"], -1))
            elif k == "bob":
                still = set(_ops(t["still"], n) or [])
                lag = set(_ops(t["lag"], n) or [])
                for i in sel:
                    if i in still:
                        continue
                    ff = (f + t["phase"] - (1 if i in lag else 0)) % t["period"]
                    if ff >= t["period"] // 2:
                        rigid[i].append(("shift", 0, -t["amp"]))
            elif k == "blink":
                bops = _ops(t["ops"], n) if t["ops"] is not None else eye_ops
                if f in t["at"] and bops:
                    union = set()
                    for i in bops:
                        union |= ops[i]["m"]
                    hide = set(_ops(t["hide"], n) or [])
                    for i in range(n):
                        if i in bops:
                            shape_keys[i].append(("closed",))
                        elif i in hide or (i > min(bops) and ops[i]["m"] <= union):
                            shape_keys[i].append(("hide",))
            elif k == "wag":
                if t["poses"]:
                    deg = t["poses"][(f + t["phase"]) % len(t["poses"])]
                else:
                    deg = tri(f, t["period"], t["phase"]) * t["deg"]
                if deg:
                    for i in sel:
                        rigid[i].append(("rot", t["pivot"][0], t["pivot"][1], deg))
            elif k == "sway":
                s = tri(f, t["period"], t["phase"])
                if s:
                    for i in sel:
                        rigid[i].append(("shear", t["ay"], t["kk"] * s, t["down"]))
            elif k == "wave":
                v = ((f + t["phase"]) * 4 // t["period"]) % 4
                for i in sel:
                    rigid[i].append(("wave", t["x0"], v, t["sign"]))
            elif k == "move":
                dx, dy = t["seq"][(f + t["phase"]) % len(t["seq"])]
                if dx or dy:
                    for i in sel:
                        rigid[i].append(("shift", dx, dy))
            elif k == "flame":
                v = ((f + t["phase"]) * 8 // t["period"]) % 8
                for i in sel:
                    rigid[i].append(("flame", v, t["seed"], bbox(ops[i]["m"])))
            elif k == "show":
                if f not in t["frames"]:
                    for i in _ops(t["ops"], n):
                        shape_keys[i].append(("hide",))
            elif k == "pulse":
                kx, ky = t["seq"][(f + t["phase"]) % len(t["seq"])]
                if kx != 1 or ky != 1:
                    for i in sel:
                        rigid[i].append(("scale", t["ax"], t["ay"], kx, ky))
            elif k == "hop":
                rel = (f - t["at"]) % FRAMES
                h = t["h"]
                seq = {0: "sq", 1: -1, 2: -h, 3: -h, 4: -1, 5: "sq"}
                if rel in seq:
                    for i in sel:
                        # 跳的時候先蓋掉呼吸，免得兩種位移疊在一起
                        rigid[i] = [s for s in rigid[i] if s[0] != "cut"]
                        if seq[rel] == "sq":
                            rigid[i].append(("cut", t["cut"], -1))
                        else:
                            rigid[i].append(("shift", 0, seq[rel]))
        rigid = [tuple(r) for r in rigid]
        s = GA.Sprite()
        for i, o in enumerate(ops):
            m = rig.final(i, shape_keys, rigid)
            if not m:
                continue
            if o["k"] == "s":
                GA.Sprite.shape(s, m, o["spec"], o["o"])
            else:
                s.erase(m)
        s.finish()
        base.append(s.px)
    fixed = despeckle(base)
    for f in range(FRAMES):
        px = base[f]
        for t in tracks:
            if t["k"] != "fx":
                continue
            if t["kind"] == "glint":
                apply_glint(px, t, f)
                continue
            for (x, y, c) in fx_pixels(t, f):
                if not (0 <= x < N and 0 <= y < N):
                    continue
                under = px[y][x]
                if under is None or c[3] >= 255:
                    px[y][x] = c
                else:
                    a = c[3] / 255.0
                    px[y][x] = (int(under[0] + (c[0] - under[0]) * a), int(under[1] + (c[1] - under[1]) * a),
                                int(under[2] + (c[2] - under[2]) * a), 255)
    return base, fixed


def despeckle(frames):
    """修掉「只閃一格又變回去」的孤立像素：前後兩格一樣、只有中間那格不同，而且四周沒有別的像素跟著變。"""
    n = len(frames)
    fixed = 0
    for f in range(n):
        a, b, c = frames[(f - 1) % n], frames[f], frames[(f + 1) % n]
        for y in range(N):
            for x in range(N):
                if a[y][x] == c[y][x] and b[y][x] != a[y][x]:
                    lone = True
                    for (nx, ny) in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                        if 0 <= nx < N and 0 <= ny < N and b[ny][nx] != a[ny][nx]:
                            lone = False
                            break
                    if lone:
                        b[y][x] = a[y][x]
                        fixed += 1
    return fixed


def sheet_rows(frames):
    rows_n = (len(frames) + COLS - 1) // COLS
    out = [[(0, 0, 0, 0)] * (COLS * N) for _ in range(rows_n * N)]
    for i, px in enumerate(frames):
        ox, oy = (i % COLS) * N, (i // COLS) * N
        for y in range(N):
            for x in range(N):
                p = px[y][x]
                if p is not None:
                    out[oy + y][ox + x] = p
    return out


def print_ops(name):
    rig = Rig(name)
    parts = []
    for i, o in enumerate(rig.ops):
        x0, y0, x1, y1 = bbox(o["m"])
        mark = "*" if o["tag"] else ""
        mark += ("^%d" % rig.major[i]) if rig.follower[i] else ""
        parts.append("%d:%s%s[%d,%d-%d,%d]" % (i, o["spec"] or "ERASE", mark, x0, y0, x1, y1))
    print("%s (%d): %s" % (name, len(rig.ops), "  ".join(parts)))


def write_preview(out_dir, all_frames, per_sheet=12, z=3):
    """檢查用：每張圖列出不重複的畫面（最多 14 種），再輸出一張全部會動的 GIF。需要 Pillow。"""
    from PIL import Image, ImageDraw
    os.makedirs(out_dir, exist_ok=True)
    bg = (217, 210, 196)

    def to_img(px):
        im = Image.new("RGB", (N, N), bg)
        for y in range(N):
            for x in range(N):
                p = px[y][x]
                if p is not None:
                    a = p[3] / 255.0
                    im.putpixel((x, y), tuple(int(bg[k] + (p[k] - bg[k]) * a) for k in range(3)))
        return im.resize((N * z, N * z), Image.NEAREST)

    names = list(all_frames)
    cell = N * z + 6
    for s0 in range(0, len(names), per_sheet):
        part = names[s0:s0 + per_sheet]
        sheet = Image.new("RGB", (110 + 14 * cell, len(part) * cell), bg)
        dr = ImageDraw.Draw(sheet)
        for r, name in enumerate(part):
            seen, uniq = set(), []
            for f, px in enumerate(all_frames[name]):
                key = repr(px)
                if key not in seen:
                    seen.add(key)
                    uniq.append((f, px))
            dr.text((4, r * cell + 4), name[:16], fill=(40, 30, 30))
            dr.text((4, r * cell + 18), "%d kinds" % len(uniq), fill=(120, 90, 90))
            step = max(1, (len(uniq) + 13) // 14)
            for c, (f, px) in enumerate(uniq[::step][:14]):
                sheet.paste(to_img(px), (110 + c * cell, r * cell + 3))
                dr.text((110 + c * cell, r * cell + N * z - 8), str(f), fill=(120, 90, 90))
        sheet.save(os.path.join(out_dir, "anim_%02d.png" % (s0 // per_sheet)))
    cols = 12
    rows_n = (len(names) + cols - 1) // cols
    gif = []
    for f in range(FRAMES):
        im = Image.new("RGB", (cols * cell, rows_n * cell), bg)
        for i, name in enumerate(names):
            im.paste(to_img(all_frames[name][f]), ((i % cols) * cell + 3, (i // cols) * cell + 3))
        gif.append(im.convert("P", palette=Image.ADAPTIVE, colors=255))
    gif[0].save(os.path.join(out_dir, "anim_all.gif"), save_all=True, append_images=gif[1:], duration=1000 // FPS, loop=0)


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    args = sys.argv[1:]
    if args and args[0] == "--ops":
        for name in (args[1:] or list(GA.ART)):
            print_ops(name)
        return
    build()
    out_dir = os.path.join(here, "..", "art", "anim")
    os.makedirs(out_dir, exist_ok=True)
    sheet_dir = None
    if "--sheet" in args:
        sheet_dir = args[args.index("--sheet") + 1]
        args = [a for a in args if a not in ("--sheet", sheet_dir)]
    names = args or [n for n in GA.ART if n != "placeholder"]
    all_frames = {}
    notes = []
    for name in names:
        frames, fixed = make(name)
        all_frames[name] = frames
        kinds = len({repr(fr) for fr in frames})
        if kinds < 4 or name not in ANIMS:
            notes.append("%s：%d 種畫面%s" % (name, kinds, "" if name in ANIMS else "（沒有動作表，用預設）"))
        GA.write_png(os.path.join(out_dir, name + ".png"), COLS * N, (FRAMES // COLS) * N, sheet_rows(frames))
    print("wrote %d animations (%d frames each, %d fps)" % (len(names), FRAMES, FPS))
    for line in notes:
        print("  注意 " + line)
    if sheet_dir:
        write_preview(sheet_dir, all_frames)


def detach(ops):
    """這些形狀雖然整個畫在別的形狀上，但不要跟著它動（畫在火焰、光環前面的本體）。"""
    return {"k": "detach", "ops": ops}


# ============================================================ 每張圖的動作表
# 編號用 `python tools/gen_anim.py --ops 名字` 查。沒列在這裡的圖用預設動作：有眼睛的會呼吸、眨眼；沒有的會漂浮、掃光。

def build():
    a = anim
    UP8 = rep((0, 0), 4) + rep((0, -1), 4)            # 每 8 格：停 4 格、抬 4 格
    UP16 = rep((0, 0), 8) + rep((0, -1), 8)
    FLAP = rep(0, 14) + [25, 25, 0, 0, 25, 25] + rep(0, 12)
    NFLAP = [-d for d in FLAP]
    RISE = [(0, 0), (0, 0), (0, 0), (0, -1), (0, -1), (0, -1), (0, -2), (0, -2)]
    TOSS = [(0, 0), (0, 0), (0, -1), (0, -2), (0, -3), (0, -3), (0, -2), (0, -1)]
    ev = frames_where

    # ---- 共用卡
    a("pearl", breathe(24, wide=True), blink([2, 3]), fx("glint", at=8, span=8))
    a("lil", breathe(21), blink(), fx("steam", x=16, y=11, n=2, gap=6))
    a("coin", bob(), fx("glint", at=4), fx("sparkle", pts=[(15, 12, 14), (11, 7, 26)], small=True))
    a("cat", breathe(24), blink(), wag([0], (22, 27), deg=14, period=16),
      wag([3], (21, 10), poses=rep(0, 26) + [-14, -14, 0, 0, 0, 0]))
    a("oyster", breathe(23), blink(), move([0], rep((0, 0), 24) + rep((0, -1), 5) + rep((0, 0), 3)))
    a("fish", bob(period=16), wag([0], (21, 16), deg=14, period=8), wag([8], (14, 18), deg=12, period=8, phase=2),
      blink([4], hide=[5]), fx("bubble", rect=(0, 3, 2, 14), n=2, period=16, life=10))
    a("egg", breathe(24, still=[0, 1], lag=[7]), blink(), fx("sparkle", pts=[(27, 3, 10)], small=True, c="W"))
    a("corn", breathe(26), blink(), wave([23], 21), sway([0, 1], 30, k=0.08, period=16))
    a("bomb", breathe(25), blink(), show([3], ev(lambda f: f % 4 < 2)), show([2], ev(lambda f: f % 2 == 0)),
      fx("ember", rect=(21, 0, 26, 3), n=2, seed=3),
      move(None, rep((0, 0), 26) + [(1, 0), (-1, 0), (1, 0), (-1, 0), (0, 0), (0, 0)]))
    a("dumpling", breathe(16, ops=[0, 1]), breathe(25, ops=[6, 7], phase=8), blink([3], at=(10, 11)), blink([9], at=(25, 26)),
      fx("steam", x=10, y=6, n=1), fx("steam", x=25, y=15, n=1, phase=8))
    a("sausage", breathe(23, still=[0]), blink(), fx("glint", at=8, span=8),
      fx("sparkle", pts=[(8, 6, 4), (24, 18, 20)], small=True, c="W"))
    a("teppan", breathe(24, ops=[3, 4], lag=[3]), blink(), flame([0]), fx("ember", rect=(3, 10, 9, 18), n=3),
      wag([9, 10], (27, 27), deg=5, period=16))
    a("stick", bob(period=16), wave([6], 21), show([7], ev(lambda f: f not in (21, 22))), fx("glint", at=6, span=8))
    a("mochi", breathe(21, wide=True, lag=[0, 1]), hop(24, 21, h=1))
    a("ring", move([6], UP16), move([4], UP16, phase=-2), move([2], UP16, phase=-4), blink())
    a("guard", breathe(24, ops=[1, 2, 4], lag=[2, 4]), blink(), fx("sparkle", pts=[(15, 7, 12)], small=True))
    a("omelet", breathe(25, wide=True), blink(), fx("steam", x=16, y=6, n=2, gap=10))
    a("steak", breathe(25), blink([8, 9], hide=[10]), move([13], rep((0, 0), 4) + rep((0, 1), 4)),
      fx("steam", x=14, y=5, n=2, gap=8))
    a("bao", breathe(22, lag=[6]), blink(), fx("steam", x=16, y=3, n=2, gap=12))
    a("dragon", move(None, rep((0, 0), 4) + rep((1, -1), 4) + rep((0, 0), 4) + rep((-1, -1), 4)),
      blink([5, 6], hide=[7, 8], at=(26, 27)), move([3, 4], rep((0, 0), 12) + rep((0, -1), 4) + rep((0, 0), 16)),
      move([7, 8], rep((0, 0), 4) + rep((1, 0), 6) + rep((0, 0), 6) + rep((-1, 0), 6) + rep((0, 0), 10)),
      move([12], rep((0, 0), 4) + rep((0, 1), 4)))
    a("bigger", pulse([2], 15, 19, rep((1, 1), 6) + rep((1.06, 1.08), 2) + rep((1.12, 1.16), 6) + rep((1.06, 1.08), 2)),
      bob([8, 9], period=8), fx("steam", x=14, y=4, n=2, gap=6))
    a("sample", wave([7], 7), wave([8], 16, phase=2), wave([9], 25, phase=4, sign=-1),
      move([1, 4, 7], rep((0, 0), 10) + rep((0, -1), 3) + rep((0, 0), 19)),
      move([2, 5, 8], rep((0, 0), 16) + rep((0, -1), 3) + rep((0, 0), 13)),
      move([3, 6, 9], rep((0, 0), 22) + rep((0, -1), 3) + rep((0, 0), 7)),
      fx("sparkle", pts=[(29, 14, 4), (2, 14, 20)], small=True))
    a("sale", move([0, 1, 2, 3], rep((0, 0), 2) + rep((-1, 0), 2) + rep((0, 0), 4)),
      move([5, 6, 7], [(0, 0), (0, 0), (1, 0), (1, 0), (2, 0), (2, 0), (0, 0), (0, 0)]),
      show([5, 6, 7], ev(lambda f: f % 8 < 6)))
    a("takeout", bob(), fx("steam", x=16, y=9, n=2, gap=8), fx("sparkle", pts=[(27, 9, 12)], small=True))
    a("pepper", wag([0, 1, 2], (16, 29), poses=rep(0, 16) + [-10, -10, 10, 10, -10, -10, 10, 10] + rep(0, 8)),
      show([6], ev(lambda f: 16 <= f < 28)),
      move([6], rep((0, 0), 18) + [(0, 1), (0, 1), (0, 1), (0, 2), (0, 2), (0, 2), (0, 3), (0, 3), (0, 4), (0, 4)] + rep((0, 0), 4)),
      fx("glint", at=2, span=7))
    a("apprentice", breathe(27, lag=[3, 4]), blink(at=(26, 27)), wag([0], (8, 19), poses=FLAP), wag([1], (23, 19), poses=NFLAP),
      hop(14, 27))
    a("cutlet", fx("steam", x=10, y=6, n=2, gap=6), pulse([5], 21, 11, rep((1, 1), 8) + rep((1.15, 1.1), 8)),
      move([6, 7], rep((0, 0), 8) + rep((0, 1), 8)),
      fx("drop", x=21, y=22, c="yellow1", period=16, life=6, rise=-6, t0=10), fx("glint", at=20, span=8))
    a("chili", breathe(27, lag=[3]), blink(), flame([0], seed=1), fx("ember", rect=(22, 4, 30, 12), n=3),
      fx("sparkle", pts=[(12, 2, 8)], small=True))
    a("fryer", flame([0]),
      pulse([0], 16, 19, [(1, 1), (1.05, 1.06), (1.1, 1.12), (1.05, 1.06), (1, 1), (0.94, 0.92), (0.94, 0.92), (1, 1)]),
      fx("ember", rect=(4, 0, 28, 6), n=5),
      move([2, 3, 4, 5], rep((0, 0), 2) + rep((1, 0), 2) + rep((0, 0), 2) + rep((-1, 0), 2)))
    a("shaker", move([0, 1, 2], [(-1, 0), (-1, 0), (1, 0), (1, 0)] * 4 + rep((0, 0), 4) + rep((0, -1), 6) + rep((0, 0), 6)),
      show([8, 9, 10, 11], ev(lambda f: f < 16 and f % 4 < 3)), blink(at=(27, 28)))
    HOPP = [(0, 0), (0, 0), (0, -1), (0, -2), (0, -3), (0, -2), (0, -1), (0, 0)]
    a("army", detach([3, 4, 5, 6, 7, 8]), bob([0, 1, 2], period=16), wag([2], (18, 13), deg=9, period=16),
      *[move([3 + i], HOPP, phase=(0, 5, 2, 7, 3, 6)[i]) for i in range(6)],
      fx("glint", rect=(8, 11, 23, 28), at=6, span=6, period=16),
      fx("bubble", rect=(10, 14, 21, 21), n=2, c="milk2", a=255, period=16, life=8))
    a("sugar", bob(), wag([3], (16, 15), poses=rep(0, 4) + rep(90, 4) + rep(180, 4) + rep(270, 4)),
      show([5], ev(lambda f: f % 16 < 10)), show([6], ev(lambda f: (f + 8) % 16 < 10)), fx("glint", at=20, span=8))
    a("bouncer", breathe(23), fx("glint", rect=(7, 12, 24, 16), at=4, span=6, period=16))
    a("giant", breathe(21, period=32, up=14), blink([5], hide=[6], at=(8, 9)),
      fx("drop", x=6, y=24, c="sugar1", period=32, life=8, rise=-5, t0=18))
    a("grandkid", breathe(26, period=8), blink([2, 3], hide=[4], at=(13, 14)), move([6], UP8, phase=2), hop(20, 26))
    a("douhua", pulse([4], 15, 8, rep((1, 1), 3) + [(1.2, 1.2), (1, 1), (1.2, 1.2)] + rep((1, 1), 2)),
      fx("heart", x=24, y=9, period=16, life=10, rise=6, t0=4), fx("heart", x=4, y=11, period=16, life=10, rise=6, t0=12))
    DOT = rep((0, 0), 2) + rep((0, -2), 2) + rep((0, -1), 1) + rep((0, 0), 11)
    a("nag", bob([0, 1], period=16), move([2], DOT), move([3], DOT, phase=-2), move([4], DOT, phase=-4),
      show([5], ev(lambda f: f % 8 < 5)))
    a("ginger", breathe(26, lag=[4, 9]), blink(), sway([4], 4, k=0.5, period=16),
      fx("glint", rect=(20, 18, 29, 29), at=10, span=6))
    a("cane", wag([0, 1], (6, 27), poses=rep(0, 12) + rep(-16, 4) + [12, 12, 6, 6] + rep(0, 12)),
      show([2, 3, 4], [16, 17, 18, 19, 20]), show([5], [16, 17, 18, 19, 20, 21]),
      pulse([5], 26, 26, rep((1, 1), 16) + [(0.6, 0.6), (1, 1), (1.3, 1.3), (1.3, 1.3), (1, 1), (1, 1)] + rep((1, 1), 10)))
    a("stinky", breathe(26, still=[0, 1, 2, 3, 4]), blink(), move([0], RISE), move([1], RISE, phase=3), move([2], RISE, phase=5),
      sway([0, 1, 2], 8, k=0.25, period=8))
    a("eggcake", breathe(26, lag=[2]), blink(at=(26, 27)), wag([0], (7, 18), poses=FLAP), wag([1], (24, 18), poses=NFLAP),
      hop(14, 26), fx("steam", x=6, y=9, n=1), fx("steam", x=26, y=9, n=1, phase=8))
    a("ramune", breathe(27, ops=[3, 4, 5]), blink(),
      move([0, 2], rep((0, 0), 6) + [(1, -1), (1, -1), (2, -2), (2, -2), (2, -2), (1, -1), (1, -1)] + rep((0, 0), 3)),
      fx("bubble", rect=(10, 14, 19, 23), n=3, a=220, period=16, life=10))
    J1 = [(0, 0), (0, 0), (1, 0), (1, 0), (0, -1), (0, -1), (-1, 0), (-1, 0)]
    a("lottery", move([5], J1), move([6], J1, phase=2), move([7], J1, phase=5), move([8], J1, phase=3), move([9], J1, phase=6),
      move([10], J1, phase=1), wag([0, 1], (27, 17), poses=rep(0, 20) + [20, 20, 40, 40, 20, 20] + rep(0, 6)),
      fx("sparkle", pts=[(28, 8, 26)], small=True))
    a("squid", breathe(19, still=[0, 1, 2, 3, 4]), sway([1, 2], 18, k=0.14, period=16, down=True),
      sway([3, 4], 18, k=0.14, period=16, phase=8, down=True), blink([11], hide=[12]),
      fx("steam", x=4, y=8, n=1), fx("steam", x=28, y=8, n=1, phase=8))
    a("elder", breathe(18, period=32, up=14, still=[0, 1, 2, 3, 4, 7]), sway([7], 21, k=0.1, period=16, down=True),
      move([0], RISE), move([1], RISE, phase=3), move([2], RISE, phase=5), sway([0, 1, 2], 6, k=0.25, period=8),
      fx("sparkle", pts=[(27, 6, 4), (27, 6, 20)], small=True, c="green2"),
      move([8, 9], rep((0, 0), 26) + rep((0, -1), 4) + rep((0, 0), 2)))
    a("fortune", breathe(21, lag=[1, 2, 3, 4]), blink(),
      move([1, 2], [(0, 0), (0, 0), (0, 1), (0, 1), (0, 0), (0, 0), (0, -1), (0, -1)]),
      fx("glint", rect=(8, 23, 23, 29), at=6, span=6, period=16),
      fx("sparkle", pts=[(8, 23, 12), (23, 25, 28), (15, 4, 20)], small=True))
    BURST = [(0.3, 0.3)] * 2 + [(0.6, 0.6)] * 2 + [(0.85, 0.85)] * 2 + [(1, 1)] * 6 + [(1.12, 1.12)] * 2 + [(1, 1)] * 2
    a("fireworks", pulse([(1, 9)], 13, 12, BURST), show([(1, 9)], ev(lambda f: f % 16 < 14)),
      pulse([(10, 16)], 24, 23, BURST, phase=8), show([(10, 16)], ev(lambda f: (f + 8) % 16 < 14)),
      show([17], ev(lambda f: f % 8 < 5)),
      fx("sparkle", pts=[(26, 5, 3), (4, 24, 11), (28, 9, 19), (20, 30, 27)], small=True, c="pink1"))
    a("nugget", move([0, 1, 2], UP16), move([5], UP16, phase=5), move([8], UP16, phase=11), wave([1], 22),
      blink([3], at=(12, 13)), blink([6], at=(22, 23)), blink([9], at=(28, 29)))
    TW = [(1, 1)] * 5 + [(0.6, 0.6)] * 2 + [(0.3, 0.3)]
    a("sparks", *[pulse([3 + i], (6, 14, 22, 27, 10, 18)[i], (12, 5, 10, 15, 15, 14)[i], TW, phase=i * 3) for i in range(6)],
      move([2], rep((0, 0), 8) + [(0, -1)] * 3 + [(0, -2)] * 2 + [(0, -1)] * 3), show([9], ev(lambda f: f % 4 < 2)))
    a("master", breathe(24, ops=[2, 3, 4], lag=[4]), blink(), wave([4], 23), sway([13], 21, k=0.08, period=16, down=True))
    a("inferno", detach([4]), flame([0]), flame([1], seed=3, phase=3), breathe(28, ops=[2, 3, 4]),
      blink([6, 7], hide=[8], at=(18, 19)), fx("ember", rect=(3, 0, 28, 8), n=5))
    a("coconut", breathe(25, wide=True, lag=[0, 1]), blink(), show([9], ev(lambda f: f % 8 < 5)),
      fx("sparkle", pts=[(4, 6, 4), (27, 27, 16)], small=True, c="teal2"))
    a("robot", move([0, 1, 7], UP16), blink([9, 10], at=(10, 11)), wag([2], (9, 20), deg=10, period=16),
      wag([3], (22, 20), deg=-10, period=16), fx("sparkle", pts=[(15, 1, 2), (15, 1, 18)], small=True, c="red2"),
      fx("bubble", rect=(13, 21, 17, 24), n=1, c="cream2", period=8, life=6))
    a("general", breathe(25, lag=[2, 3]), blink([5, 6]), sway([2], 7, k=0.25, period=8),
      fx("glint", rect=(6, 5, 26, 13), at=4, span=6))
    ARC = [(0, 0), (0, 0), (0, -1), (0, -1), (0, -2), (0, -2), (0, -1), (0, -1)]
    a("flood", move([2], ARC), move([4], ARC, phase=3), move([6], ARC, phase=5),
      move([1], rep((0, 0), 4) + rep((1, 0), 4) + rep((0, 0), 4) + rep((-1, 0), 4)),
      move([8], UP8), move([10], UP8, phase=4), move([12], UP8, phase=2), bob([0], period=16))
    a("redbean", breathe(18, ops=[4, 3], lag=[3]), blink(), fx("sparkle", pts=[(25, 8, 6), (3, 10, 22)], small=True, c="ice2"))
    a("jelly", bob(), fx("glint", rect=(8, 6, 23, 25), at=4, span=7, period=16), show([5], ev(lambda f: f % 8 < 5)),
      fx("sparkle", pts=[(3, 4, 2), (28, 22, 14), (27, 4, 24)], small=True, c="teal2"))
    a("protector", breathe(22, still=[0, 1], lag=[15]), blink([4, 5], at=(18, 19)),
      fx("glint", rect=(1, 16, 10, 29), at=6, span=6), fx("sparkle", pts=[(27, 3, 24)], small=True, c="W"))
    a("sage", detach([5, 10]), pulse([0], 15, 11, rep((1, 1), 8) + rep((1.07, 1.07), 8)),
      breathe(17, ops=[5], period=32, up=14), sway([10], 19, k=0.1, period=16, down=True),
      fx("sparkle", pts=[(3, 4, 2), (28, 5, 12), (2, 16, 20), (29, 15, 28)], small=True))

    # ---- 攤販與攤販能力
    a("hero_chicken", breathe(25, ops=[1, 2, 3, 4]), blink([8]),
      move([10], rep((0, 0), 26) + [(0, -1), (0, -1), (0, 0), (0, -1), (0, -1), (0, 0)]),
      move([6, 7], rep((0, 0), 10) + rep((0, -1), 5) + rep((0, 0), 17)))
    a("hero_boba", breathe(26, lag=[5]), blink(), fx("sparkle", pts=[(10, 2, 6), (21, 3, 22), (16, 5, 14)], small=True),
      fx("glint", rect=(8, 1, 23, 9), at=26, span=5))
    a("hero_tofu", breathe(25, ops=[0, 1, 3], lag=[0]), blink([9]), fx("glint", rect=(9, 14, 22, 19), at=8, span=5))
    a("hero_ice", breathe(25, lag=[0, 1]), blink(), fx("sparkle", pts=[(19, 6, 6), (19, 6, 22)], small=True, c="ice2"))
    a("hero_goldfish", breathe(25, ops=[1, 2, 3, 4, 5]), wave([5], 24), blink([8]),
      move([14], [(0, 0), (0, 0), (0, -1), (0, -1)]),
      move([10], rep((0, 0), 24) + [(0, -1), (0, -1), (0, 0), (0, -1), (0, -1), (0, 0), (0, 0), (0, 0)]),
      move([13, 14], rep((0, 0), 8) + rep((1, 0), 8)))
    a("hero_wok", breathe(25, ops=[1, 2, 3, 4, 5]), wave([5], 24), blink(), fx("glint", rect=(13, 26, 18, 28), at=10, span=4))
    a("power_oil", pulse([0], 15, 26, rep((1, 1), 4) + rep((1.08, 0.93), 4) + rep((1, 1), 4) + rep((0.93, 1.07), 4)),
      move([2], UP8), move([3], UP8, phase=3), move([4], UP8, phase=5), move([5], UP8, phase=1),
      fx("glint", rect=(9, 3, 22, 26), at=2, span=6, period=16))
    ST = [(0, 0), (0, 0), (0, -1), (0, -1), (0, -2), (0, -2), (0, -3), (0, -3)]
    a("power_bowl", move([5], ST), move([6], ST, phase=3), move([7], ST, phase=6), sway([5, 6, 7], 12, k=0.2, period=8),
      bob([0], period=16))
    a("power_ice", bob(period=16), pulse([6], 15, 15, rep((1, 1), 10) + rep((1.4, 1.4), 2) + rep((1, 1), 2) + rep((1.4, 1.4), 2)),
      fx("glint", at=4, span=8, period=16), fx("snow", rect=(1, 1, 30, 30), n=5),
      fx("sparkle", pts=[(5, 5, 4), (27, 26, 20), (26, 5, 12), (4, 26, 28)], small=True, c="W"))
    a("power_net", wag([0, 1], (27, 29), deg=5, period=16), bob([3], period=8),
      fx("glint", rect=(4, 4, 21, 21), at=6, span=6, period=16))
    a("power_lid", move(None, rep((0, 0), 18) + [(0, -1), (0, 0), (0, -1), (0, 0), (0, -2), (0, -2), (0, -1), (0, 0)] + rep((0, 0), 6)),
      fx("glint", rect=(3, 8, 29, 22), at=4, span=7), fx("steam", x=3, y=24, n=1, life=8, rise=5, phase=4),
      fx("steam", x=29, y=24, n=1, life=8, rise=5))

    # ---- 自訂卡
    a("c_mxeovnktiv", breathe(24, lag=[2, 3]), blink(), wag([0], (21, 26), deg=16, period=4),
      move([11], [(0, 0), (0, 0), (0, 1), (0, 1)]))
    a("c_mxeorpcd79", breathe(22, ops=[1, 2, 3]), fx("glint", rect=(7, 11, 24, 15), at=6, span=6, period=16),
      wag([14], (15, 27), deg=14, period=16), fx("sparkle", pts=[(16, 29, 12)], small=True),
      wag([2], (22, 10), poses=rep(0, 24) + [12, 12, 0, 0, 12, 12, 0, 0]))
    a("c_mxeozav4gu", pulse([3], 21, 9, rep((1, 1), 10) + rep((1.1, 1.1), 2) + rep((1, 1), 2) + rep((1.1, 1.1), 2)),
      fx("steam", x=7, y=9, n=2, gap=6), move([5, 6], rep((0, 0), 4) + rep((1, 0), 4) + rep((0, 0), 4) + rep((-1, 0), 4)))
    a("c_mxep1xewm3", move([0, 1, 2], UP8), move([6, 7, 8], UP8, phase=4), breathe(27, ops=[12, 13, 14]),
      blink([4], at=(9, 10)), blink([10], at=(13, 14)), blink([18], at=(21, 22)),
      show([20], ev(lambda f: f % 16 < 10)), show([21], ev(lambda f: (f + 8) % 16 < 10)), show([22, 23], ev(lambda f: f % 4 < 2)))
    a("c_mxep4oyb55", breathe(19, ops=[2, 3]), blink([9, 10], hide=[11]),
      fx("sparkle", pts=[(4, 5, 4), (28, 8, 18)], small=True, c="ice2"))
    a("c_mxepeipe8l", breathe(27, lag=[13, 14, 16, 17]), wag([16, 17], (24, 6), deg=16, period=16),
      fx("glint", rect=(7, 13, 24, 18), at=4, span=5, period=16), pulse([3], 15, 22, rep((1, 1), 4) + rep((1, 0.6), 2) + rep((1, 1), 2)))
    a("c_mxepg7t81m", move([6, 7, 8], rep((0, 0), 12) + rep((0, -2), 4) + rep((0, 3), 2) + rep((0, 2), 2) + rep((0, 0), 12)),
      move([0], rep((0, 0), 16) + rep((-1, 0), 6) + rep((0, 0), 10)), move([2], rep((0, 0), 16) + rep((1, 0), 6) + rep((0, 0), 10)),
      fx("glint", rect=(11, 0, 28, 12), at=4, span=6))
    FALL = [(0, d) for d in (0, 0, 1, 1, 2, 3, 4, 5, 6, 8, 10, 12, 14, 16, 18, 20)]
    a("c_mxephc39lk", move([0], FALL), move([1], FALL, phase=5), move([2], FALL, phase=9), move([3], FALL, phase=13),
      move([4], FALL, phase=3), move([5], FALL, phase=11), bob([16], period=8))
    a("c_mxepisx6sc", breathe(27, period=32, up=14, ops=[4, 5]), sway([0, 2], 17, k=0.17, period=16),
      sway([1, 3], 17, k=0.17, period=16, phase=8), wave([11], 11), show([10], ev(lambda f: f % 16 < 11)), blink([7]))
    FOLD = rep((1, 1), 4) + rep((0.7, 1), 2) + rep((0.45, 1), 2)
    a("c_mxepjzpi7m", breathe(28, ops=[4, 5, 6]), pulse([0], 6, 14, FOLD), pulse([1], 25, 14, FOLD),
      wag([2, 3], (28, 25), deg=14, period=8), blink([9, 10], hide=[11], at=(12, 13)))
    a("c_mxepsgca5r", breathe(26), sway([0], 10, k=0.15, period=16),
      pulse([11], 16, 20, rep((1, 1), 12) + rep((1, 0.55), 2) + rep((1, 1), 2)), blink([7, 8], hide=[9, 10], at=(6, 7)))
    FLUT = [(1, 1), (1, 1), (0.6, 1), (0.6, 1)]
    a("c_mxepuezrb1", bob(period=16), pulse([0, 2], 10, 16, FLUT), pulse([1, 3], 21, 16, FLUT), blink([10, 11]),
      sway([8, 9], 6, k=0.2, period=16), show([16], ev(lambda f: f % 8 < 5)),
      show([14], ev(lambda f: f % 16 < 10)), show([15], ev(lambda f: (f + 8) % 16 < 10)))
    LEG = [(0, 0), (0, 0), (0, -1), (0, -1)]
    a("c_mxepwetuuo", move([2, 5, 6], LEG), move([3, 4, 7], LEG, phase=2), sway([8, 9], 9, k=0.2, period=8),
      sway([10, 11], 9, k=0.2, period=8, phase=4), blink([17, 18], at=(18, 19)),
      fx("sparkle", pts=[(12, 2, 8), (19, 2, 24)], small=True), bob([16, 23, 8, 9, 10, 11], period=16))
    a("c_mxg2dwsbdp", breathe(24, ops=[0, 1, 2, 4, 7]), blink(), move([13, 17, 20], UP16, phase=3), fx("steam", x=26, y=7, n=1))
    a("c_mxg2ipzhmn", move([2, 3], [(0, 0), (0, 0), (1, 0), (0, 0), (-1, 0), (0, 0), (0, 0), (0, 0)]), move([12, 13], UP8),
      blink([6, 7], hide=[8], at=(26, 27)), move([11], [(0, d) for d in (0, 0, 0, 1, 1, 2, 3, 4)] + rep((0, 0), 8)),
      show([11], ev(lambda f: f % 16 < 8)), pulse([10], 12, 17, rep((1, 1), 4) + rep((1.3, 1.3), 4)))
    a("c_mxg2n7qfb1", breathe(27, ops=[9], wide=True), sway([3], 31, k=0.035, period=16), blink([13, 14], at=(9, 10)),
      blink([6], at=(22, 23)), move([0], UP8), move([1], UP8, phase=4))

    SHIVER = [(0, 0), (1, 0), (0, 0), (-1, 0)]
    a("c_mxh6qnf77u", breathe(26), fx("glint", rect=(7, 12, 24, 16), at=6, span=6, period=16),
      fx("sparkle", pts=[(17, 21, 22)], small=True), fx("steam", x=16, y=3, n=2, gap=6))
    a("c_mxh6u6owxe", breathe(24, lag=[3, 5]), blink(), show([9], ev(lambda f: f % 16 < 8)),
      move([9], [(0, d) for d in (0, 0, 0, 1, 1, 2, 3, 4)] + rep((0, 0), 8)), fx("glint", rect=(4, 3, 27, 14), at=10, span=6))
    a("c_mxh6ymeqoe", breathe(27, ops=[3, 4, 5]), blink(), wag([0], (26, 29), deg=8, period=16),
      move([8], rep((0, 0), 12) + rep((0, -1), 4)), fx("sparkle", pts=[(15, 28, 10), (20, 26, 24)], small=True))
    a("c_mxh78usnnp", move([0, 1, 2, 3, 4, 12, 13], SHIVER), show([14], ev(lambda f: f % 4 < 2)),
      show([15], ev(lambda f: f % 16 < 10)), blink([8, 9], hide=[10], at=(25, 26)))
    a("c_mxh7de6ip4", breathe(24, still=[0, 14]), move([0, 14], UP8),
      move([12], [(0, 0), (0, 0), (0, 1), (0, 1), (0, 2), (0, 2), (0, 3), (0, 3)]), blink([8, 9], hide=[10, 11], at=(28, 29)))
    a("c_mxh7g9u4h9", wag([0, 1], (26, 30), deg=10, period=8), move([3, 4, 5, 6, 8], [(0, 0), (0, 0), (0, -1), (0, -1)]),
      pulse([11], 13, 20, rep((1, 1), 2) + rep((1, 0.6), 2)), show([14], ev(lambda f: f % 8 < 5)), show([15], ev(lambda f: f % 4 >= 2)))
    a("c_mxh7l8if1h", breathe(20, ops=[4]), blink(), move([0, 1], UP16, phase=2),
      fx("sparkle", pts=[(6, 8, 4), (22, 6, 18)], small=True, c="ice2"))
    a("c_mxh7n9fwc5", breathe(22, ops=[4, 6]), blink(), wag([4], (9, 6), deg=14, period=8), move([0, 1], UP16, phase=3),
      fx("glint", rect=(4, 6, 22, 12), at=8, span=6))
    a("c_mxh7ps1bnh", bob([0, 1, 5, 7, 8], period=16), sway([0, 1], 6, k=0.2, period=8), wave([8], 21), wag([2], (8, 26), deg=12, period=8),
      move([12], rep((0, 0), 4) + rep((2, 0), 2) + rep((0, 0), 2)), move([13], rep((0, 0), 8) + rep((-2, 0), 2) + rep((0, 0), 6)), blink())
    a("c_mxh7sawe7i", bob([0, 2], period=16), fx("steam", x=7, y=17, n=2, gap=6), fx("steam", x=25, y=17, n=1, phase=5),
      show([7], ev(lambda f: f % 16 < 9)), move([7], [(0, d) for d in (0, 0, 1, 1, 2, 2, 3, 4)] + rep((0, 0), 8)))
    a("c_mxh7vq2syd", breathe(27, ops=[1, 2, 3], wide=True), pulse([0], 16, 28, rep((1, 1), 8) + rep((1.08, 1), 8)),
      move([11], [(0, d) for d in (0, 1, 2, 3, 5, 7, 9, 11)]), blink([5, 6], hide=[7], at=(13, 14)),
      fx("sparkle", pts=[(4, 5, 6), (28, 6, 20)], small=True, c="ice2"))
    a("c_mxh82ednqo", bob([11, 12, 16], period=8), wag([11], (21, 16), deg=16, period=8),
      fx("sparkle", pts=[(4, 5, 4), (27, 5, 14), (4, 26, 24)], small=True, c="W"),
      fx("drop", x=24, y=10, c="blue2", period=16, life=8, rise=-5, t0=4))
    a("c_mxh89stmdf", breathe(25, ops=[4], wide=True), blink(), wag([0, 1], (23, 15), deg=6, period=16),
      fx("steam", x=9, y=11, n=2, gap=6), fx("sparkle", pts=[(29, 2, 12)], small=True))
    a("c_mxh8cf04yy", breathe(27, lag=[12, 14]), blink(), wag([0], (8, 18), deg=10, period=16),
      wag([1], (24, 18), deg=10, period=16, phase=8), fx("sparkle", pts=[(7, 4, 6), (25, 4, 20)], small=True))
    a("c_mxh8f7i11n", move([0, 1, 4, 5, 14, 15, 16], SHIVER), show([17], ev(lambda f: f % 4 < 2)), blink(at=(13, 14)))
    a("c_mxh8lxo306", move([2, 3, 4, 5, 6, 7, 9, 11, 12], UP16), wag([11], (21, 9), deg=14, period=8),
      move([1], rep((0, 0), 4) + rep((1, 0), 4)), show([15], ev(lambda f: f % 8 < 5)),
      fx("drop", x=14, y=25, c="blue2", period=16, life=6, rise=-4, t0=2))
    a("c_mxh8rfsgh5", flame([0]), move([3], UP8), move([4], UP8, phase=2), move([5], UP8, phase=4),
      move([7, 8, 9], rep((0, 0), 4) + rep((0, -1), 2) + rep((0, -2), 2) + rep((0, -1), 2) + rep((0, 0), 6)),
      show([11], ev(lambda f: f % 8 < 5)), show([12], ev(lambda f: (f + 4) % 8 < 5)), show([13], ev(lambda f: f % 8 >= 3)),
      fx("glint", rect=(9, 0, 25, 6), at=6, span=5, period=16))

    # ---- 夜市小動物幫
    PAD = [(0, 0), (0, 0), (0, -1), (0, -1)]
    a("c_mxlircn4z5", blink(), wag([3, 4], (19, 25), deg=12, period=16),
      fx("glint", rect=(3, 2, 11, 11), at=4, span=6, period=16), fx("sparkle", pts=[(2, 13, 8), (13, 1, 24)], small=True))
    a("c_mxlisd1y4b", breathe(24, still=[0, 1], lag=[9, 10, 11]), blink(), wag([0, 1], (22, 28), deg=12, period=8),
      wag([4, 6], (22, 9), poses=rep(0, 26) + [-12, -12, 0, 0, 0, 0]))
    a("c_mxlitc5bhk", move([0, 3, 4], LEG), move([1, 2, 5], LEG, phase=2), sway([6, 7], 6, k=0.2, period=8),
      blink([16, 17], hide=[18], at=(18, 19)), fx("glint", rect=(8, 3, 23, 10), at=6, span=6, period=16))
    a("c_mxliu40shx", move([6, 7, 8, 9, 10, 11, 12, 13, 17], rep((0, 0), 4) + rep((1, 1), 2) + rep((0, 0), 2)),
      show([17], ev(lambda f: f % 16 < 12)), fx("steam", x=25, y=19, n=2, gap=6),
      fx("glint", rect=(18, 20, 31, 31), at=10, span=5, period=16))
    a("c_mxlivnz9au", move([12, 13, 14], UP8), move([5, 6], UP8, phase=4), wag([0], (26, 27), deg=14, period=16),
      fx("heart", x=27, y=6, period=16, life=10, rise=6, t0=4), fx("heart", x=3, y=11, period=16, life=10, rise=6, t0=12))
    a("c_mxlixao16y", show([12, 13, 14], ev(lambda f: f % 16 not in (6, 7))),
      show([15, 16, 17], ev(lambda f: (f + 5) % 16 not in (6, 7))),
      show([18, 19, 20], ev(lambda f: (f + 10) % 16 not in (6, 7))), show([21, 22, 23], ev(lambda f: f % 32 < 22)),
      move([12, 13, 14], rep((0, 0), 8) + rep((1, 0), 8)), move([18, 19, 20], rep((0, 0), 8) + rep((-1, 0), 8), phase=4),
      wag([24, 25], (25, 31), deg=10, period=8))
    a("c_mxlixw6pqa", pulse([12, 13], 15, 29, rep((1, 1), 8) + rep((1.04, 1.12), 8)), wag([11], (4, 25), deg=12, period=8),
      fx("zzz", x=27, y=15, period=16, life=12, rise=6), fx("glint", rect=(0, 1, 13, 22), at=20, span=6))
    a("c_mxliyk0x6k", breathe(26, still=[0, 1], lag=[7, 8, 9, 10, 11]), blink(),
      wag([18], (6, 19), poses=FLAP), wag([19], (26, 19), poses=NFLAP), fx("glint", rect=(11, 19, 17, 24), at=6, span=5, period=16))
    a("c_mxlizhzj8h", breathe(19, still=[0, 1, 8, 9, 10, 11, 12, 13, 14, 15]), blink(),
      wag([3, 5], (22, 9), poses=rep(0, 26) + [-12, -12, 0, 0, 0, 0]), fx("glint", rect=(4, 17, 28, 29), at=4, span=7, period=16),
      fx("sparkle", pts=[(3, 17, 6), (29, 18, 18), (27, 30, 28)], small=True))
    a("c_mxlj0a1inr", move([1, 2, 3, 4, 5], UP8), move([6, 7, 8, 9, 10, 11], UP8, phase=4), move([12, 13, 14], UP8, phase=2),
      fx("heart", x=15, y=7, period=16, life=10, rise=5, t0=6))
    a("c_mxlj2z1fat", breathe(23, still=[0, 3, 4]), blink(), wag([0], (27, 29), deg=10, period=16),
      wag([17, 18], (18, 19), poses=rep(0, 12) + [8, 8, 0, 0, 8, 8, 0, 0] + rep(0, 12)))
    a("c_mxlj3tqzlw", breathe(23, still=[0, 1, 6, 14, 15, 16], lag=[2]), blink([10], hide=[11], at=(21, 22)),
      move([9], rep((0, 0), 2) + rep((0, 1), 2)), show([14, 15, 16], ev(lambda f: f % 16 < 11)),
      move([7, 8, 9, 10, 11, 12, 13], rep((0, 0), 12) + rep((1, 0), 4)))
    a("c_mxlj4lnsn3", breathe(27, still=[0, 1, 2]), blink([9, 10], hide=[11], at=(26, 27)), wave([8], 24),
      fx("glint", rect=(7, 16, 24, 27), at=6, span=6, period=16))
    a("c_mxlj5n2c0e", move([0, 1, 2, 3], rep((0, 0), 4) + rep((1, 1), 4)), move([4, 5, 6, 7], rep((0, 0), 6) + rep((-1, 1), 2)),
      move([8, 9, 10, 11], UP8, phase=2), move([19], TOSS), show([19], ev(lambda f: f % 8 != 0)))
    a("c_mxlj6amvom", breathe(21, still=[0, 1, 2, 3, 4, 5, 19]), blink([15, 16], hide=[17], at=(26, 27)),
      show([3], ev(lambda f: f % 8 < 5)), fx("glint", rect=(24, 1, 28, 6), at=12, span=4),
      fx("sparkle", pts=[(4, 4, 6), (30, 12, 20)], small=True, c="yellow2"))
    a("c_mxlj7cgb26", breathe(26, still=[0, 1], lag=[5, 6]), blink([9], hide=[10]), wag([0], (26, 28), deg=14, period=8),
      fx("glint", rect=(9, 0, 23, 6), at=6, span=5, period=16))
    a("c_mxlj8o1dmb", breathe(24, still=[0, 1, 2, 3, 4], lag=[15, 16, 17]), wag([12, 13, 14], (8, 17), deg=12, period=8),
      fx("glint", rect=(1, 0, 30, 24), at=4, span=8, period=16),
      fx("sparkle", pts=[(2, 3, 2), (29, 3, 10), (1, 20, 18), (30, 20, 26)], small=True), fx("glint", rect=(20, 16, 27, 23), at=12, span=4))

    BUZZ = [(0, 0), (0, -1)]                          # 翅膀嗡嗡振動
    a("c_mxoo3fzfkx", bob(ops=list(range(7, 23)), amp=1, period=16), move([7, 8, 9], BUZZ),
      fx("drop", x=2, y=23, c="red1", period=16, life=6, rise=-4, t0=4))
    a("c_mxoo43la33", bob(ops=list(range(2, 10)), period=16), bob(ops=list(range(10, 18)), period=16, phase=5),
      bob(ops=list(range(18, 26)), period=16, phase=10), move([2, 10, 18], BUZZ),
      move([26], UP8), move([27], UP8, phase=4), move([28], UP8, phase=2),
      fx("note", x=9, y=8, period=16, life=10, rise=6, t0=2), fx("note", x=24, y=10, period=16, life=10, rise=6, t0=10))
    a("c_mxoo5c3rr4", sway([0, 1], 4, k=0.25, period=8),
      move([23], rep((0, 0), 8) + rep((-1, 0), 4) + rep((0, 0), 8) + rep((1, 0), 4) + rep((0, 0), 8)),
      move([6, 7], LEG), move([8, 9], LEG, phase=2),
      show([28], ev(lambda f: f % 16 < 12)), move([28], rep((0, 0), 4) + rep((0, 1), 4) + rep((0, 2), 4) + rep((0, 0), 4)))
    a("c_mxoo8xuco3", move([1, 2, 3], BUZZ), move([13, 14, 15], SHIVER), blink([11], hide=[12], at=(14, 15)),
      move([16, 17], rep((0, 0), 6) + [(0, 1), (0, 2)]), show([16, 17], ev(lambda f: f % 8 < 7)),
      move([18], UP8))
    a("c_mxoofym04w", move([0, 1, 2], BUZZ), breathe(24, still=[0, 1, 2, 3, 4, 18, 19, 20, 21], lag=[16, 17]),
      wag([18, 19, 20], (26, 26), deg=8, period=16), fx("glint", rect=(11, 1, 20, 7), at=6, span=5, period=16),
      fx("sparkle", pts=[(9, 2, 4), (23, 3, 20)], small=True))

    # ---- 剉冰小妹
    a("snowball", bob([3], period=8), move([0, 1, 2], [(0, 0), (-1, 0), (-2, 0), (-1, 0)]),
      show([0, 2], ev(lambda f: f % 4 != 3)), show([6], ev(lambda f: f % 16 < 10)), show([7], ev(lambda f: (f + 8) % 16 < 10)))
    a("slushie", breathe(27, lag=[0]), blink(), fx("sparkle", pts=[(5, 6, 4), (27, 9, 18)], small=True, c="ice2"),
      fx("drop", x=9, y=22, c="ice2", period=32, life=10, rise=-6, t0=6))
    a("shatter", move([6, 7], rep((0, 0), 10) + rep((2, -3), 4) + rep((-1, 1), 2) + rep((0, 0), 16)), show([8], [16, 17, 18, 19]),
      move([0], rep((0, 0), 16) + [(0, 1), (0, 1), (0, 0), (0, 0)] + rep((0, 0), 12)),
      show([3, 4, 5], ev(lambda f: f >= 16 or f < 6)), fx("sparkle", pts=[(7, 11, 16), (25, 12, 17)], small=True, c="ice2"),
      fx("glint", rect=(4, 14, 27, 30), at=24, span=6))
    a("popsicle", breathe(23, still=[0], lag=[6]), blink(), move([8], [(0, d) for d in (0, 0, 0, 0, 1, 1, 2, 3)] + rep((0, 0), 8)),
      show([8], ev(lambda f: f % 16 < 8)), fx("glint", rect=(1, 14, 10, 26), at=12, span=5))
    SL = [(0, 0), (1, 0), (2, 0), (3, 0), (2, 0), (1, 0), (0, 0), (-1, 0)]
    a("coldwave", bob([0], period=16), move([3], SL), move([4], SL, phase=3), move([5], SL, phase=6),
      pulse([2], 15, 12, rep((1, 1), 4) + rep((1.4, 1.4), 4)), show([6], ev(lambda f: f % 16 < 10)),
      show([7], ev(lambda f: (f + 5) % 16 < 10)), show([8], ev(lambda f: (f + 10) % 16 < 10)), fx("snow", rect=(2, 15, 29, 31), n=4))
    a("mangoice", breathe(20, ops=[3, 4, 5, 6], lag=[4, 5, 6]), blink(), fx("sparkle", pts=[(23, 4, 6), (4, 5, 20)], small=True))
    a("icemachine", move([0], [(0, 0), (1, 0), (0, 0), (-1, 0)]), wag([3, 5], (26, 11), poses=[0, 0, -25, -25, 0, 0, 25, 25]),
      blink(), show([10], ev(lambda f: f % 2 == 0)), fx("snow", rect=(12, 22, 18, 25), n=3))
    a("snowgiant", breathe(27, lag=[0, 1]), blink([4, 5]), move([0], UP16), move([1], UP16, phase=8),
      fx("steam", x=24, y=22, n=1, life=16, rise=5), fx("snow", rect=(0, 0, 31, 8), n=3))
    a("icelord", breathe(22, lag=[1]), blink([14, 15]),
      *[move([6 + i], rep((0, 0), 12) + rep((0, -1), 4), phase=-i * 2) for i in range(8)],
      fx("sparkle", pts=[(12, 2, 4), (20, 2, 20)], small=True), fx("glint", rect=(10, 1, 22, 9), at=12, span=5))

    # ---- 撈金魚老闆
    a("scoopkid", breathe(26, still=[0, 1]), blink(), wag([0, 1], (27, 30), deg=6, period=16), hop(26, 26))
    a("papernet", bob(period=16), wag([3], (21, 13), deg=22, period=4), move([4], UP8), fx("glint", rect=(10, 5, 25, 20), at=8, span=6),
      fx("drop", x=28, y=28, c="ice2", period=16, life=5, rise=-3, t0=2))
    a("bigscoop", move([3], UP16), move([5], UP16, phase=8),
      move([7], rep((0, 0), 4) + rep((1, 0), 4) + rep((0, 0), 4) + rep((-1, 0), 4)),
      fx("bubble", rect=(8, 3, 23, 8), n=3, c="ice2", period=16, life=6))
    a("blackfish", bob(period=16), wag([0], (21, 17), deg=12, period=8), wag([10], (14, 24), deg=12, period=8, phase=2),
      blink([4], hide=[5]), move([5], rep((0, 0), 4) + rep((1, 0), 6) + rep((0, 0), 6)),
      fx("bubble", rect=(0, 6, 1, 17), n=2, period=16, life=10))
    a("sweepnet", move([4], UP8), move([6], UP8, phase=4),
      move([0, 1, 8], rep((0, 0), 24) + [(1, 0), (-1, 0), (1, 0), (-1, 0)] + rep((0, 0), 4)), fx("glint", at=4, span=8))
    BD = rep((0, 0), 4) + rep((1, 0), 4)
    a("abacus", bob([0, 1, 2], period=16), wag([0], (21, 12), deg=12, period=8),
      fx("glint", rect=(5, 8, 10, 13), at=4, span=4, period=16),
      move([12], BD), move([16], BD, phase=2), move([15], BD, phase=5), move([19], BD, phase=7))
    a("dragoneye", bob(period=16), wag([0], (11, 22), deg=10, period=8), wag([1], (20, 22), deg=-10, period=8),
      blink([7, 8], hide=[9], at=(29, 30)),
      move([9], rep((0, 0), 8) + rep((1, 0), 4) + rep((0, 0), 8) + rep((-1, 0), 4) + rep((0, 0), 8)),
      sway([2], 8, k=0.25, period=16), fx("bubble", rect=(27, 1, 30, 8), n=2, period=16, life=8))
    a("champion", bob(still=[0, 1]), fx("glint", rect=(3, 8, 27, 29), at=4, span=7, period=16),
      fx("sparkle", pts=[(3, 4, 2), (26, 22, 12), (5, 21, 22)], small=True), show([12], []))
    a("koi", bob(period=16, lag=[5]), wag([0], (23, 22), deg=12, period=8),
      fx("glint", rect=(4, 12, 25, 27), at=6, span=7, period=16), blink([7], hide=[8]),
      fx("sparkle", pts=[(6, 6, 14), (14, 6, 30)], small=True), fx("bubble", rect=(0, 10, 2, 20), n=2, period=16, life=10))

    # ---- 熱炒大哥
    a("friedrice", breathe(20, ops=[1]), blink(), fx("steam", x=18, y=8, n=2, gap=8), bob([8], period=16, phase=2),
      fx("glint", rect=(1, 17, 10, 26), at=14, span=4))
    a("highfire", flame([0]), move([2, 3, 4], rep((0, 0), 3) + rep((0, -1), 2) + rep((0, 0), 3)), move([5], TOSS),
      move([6], TOSS, phase=2), move([7], TOSS, phase=5), show([8], ev(lambda f: f % 4 < 2)))
    a("kungpao", breathe(26, still=[0, 1], lag=[4, 5, 10]), blink(), fx("glint", rect=(1, 15, 11, 26), at=8, span=5),
      sway([4, 5], 11, k=0.12, period=16))
    a("noodle", breathe(24, ops=[3, 0, 1]), blink(), fx("steam", x=9, y=8, n=2, gap=5), wag([0, 1], (22, 12), deg=6, period=16))
    a("stirfry", detach([2, 3, 4, 5, 6]), wag([0], (15, 15), deg=7, period=8), wag([1], (15, 15), deg=-14, period=8),
      move([2, 3], rep((0, 0), 2) + rep((0, -1), 2) + rep((0, 0), 4)), move([4], TOSS), move([5], TOSS, phase=4),
      fx("ember", rect=(2, 2, 29, 10), n=4))
    a("waitress", breathe(23, ops=[0, 1, 3]), blink(), sway([0], 9, k=0.15, period=16, down=True),
      move([13, 14], [(0, 0), (1, 0), (0, 1), (-1, 0)]), bob([10], period=16, phase=4))
    a("ironwok", move([0, 1], rep((0, 0), 10) + [(0, -1), (0, -1), (0, 0), (0, 0), (0, -1), (0, -1)] + rep((0, 0), 16)),
      blink([7, 8], hide=[9]), fx("steam", x=4, y=11, n=1, life=8, rise=5, phase=6), fx("steam", x=28, y=11, n=1, life=8, rise=5, phase=2),
      fx("glint", rect=(6, 5, 26, 12), at=20, span=5))
    a("bosslady", breathe(24, ops=[2, 3, 5], lag=[2]), blink(), wag([0, 1], (28, 30), deg=4, period=16), move([11], UP8),
      fx("sparkle", pts=[(16, 2, 10)], small=True))
    a("wokking", detach([5]), flame([0]), fx("ember", rect=(4, 0, 27, 7), n=5), blink([6, 7], hide=[8], at=(13, 14)),
      move([2, 3, 4, 5], rep((0, 0), 6) + [(1, 0), (-1, 0)]))

    # ---- 夜市遊戲攤
    G = "c_game_"
    a("doll", breathe(27, wide=True), blink())
    a("big_doll", breathe(28, wide=True), blink(), fx("heart", x=28, y=9, period=16, life=10, rise=6, t0=4),
      fx("sparkle", pts=[(3, 13, 12), (28, 14, 26)], small=True))
    a(G + "hoop", breathe(26, still=[11], lag=[5, 6]), blink(), wag([0, 1], (21, 23), deg=12, period=8), bob([11], period=16, phase=4))
    a(G + "balloon", move([4], UP8), move([5], UP8, phase=2), move([6], UP8, phase=4), move([7], UP8, phase=6),
      pulse([8], 16, 21, rep((1, 1), 8) + rep((1.08, 1.08), 8)), blink(), fx("glint", rect=(11, 9, 21, 21), at=10, span=6))
    a(G + "dart", breathe(26, lag=[3]), move([9, 10, 11, 12], rep((0, 0), 4) + [(-1, 1), (-1, 1), (-2, 2), (-2, 2), (-2, 2), (1, -1), (1, -1), (0, 0)] + rep((0, 0), 4)),
      fx("glint", rect=(24, 10, 31, 20), at=2, span=5, period=16))
    a(G + "token", move([4, 5, 6, 7, 8], UP16), blink(), show([2], ev(lambda f: f % 8 < 5)), move([13], TOSS), move([12], rep((0, 0), 8), phase=0),
      fx("glint", rect=(5, 22, 11, 27), at=6, span=5, period=16))
    a(G + "pinball", move([8], [(0, 0), (-2, -2), (-4, -4), (-6, -2), (-8, 1), (-6, 4), (-3, 6), (0, 8), (1, 6), (2, 4), (1, 2), (0, 0), (-2, -3), (-3, -6), (-1, -4), (0, -2)]),
      show([7, 9], []), pulse([2], 10, 10, rep((1, 1), 3) + rep((1.2, 1.2), 2) + rep((1, 1), 11)),
      pulse([4], 15, 17, rep((1, 1), 5) + rep((1.2, 1.2), 2) + rep((1, 1), 9)),
      wag([5], (8, 23), poses=rep(0, 6) + [-28, -28] + rep(0, 8)), wag([6], (23, 23), poses=rep(0, 7) + [28, 28] + rep(0, 7)),
      show([10], ev(lambda f: f % 8 < 5)))
    a(G + "again", move([6], [(0, 0), (0, 0), (0, -1), (0, -1), (0, 0), (0, 0), (1, 0), (2, 0), (3, 0), (3, 0), (2, 0), (1, 0), (0, 0), (0, 0), (0, 0), (0, 0)]),
      show([4], ev(lambda f: f % 8 < 5)), show([9], ev(lambda f: f % 16 < 6)), fx("glint", rect=(1, 9, 15, 22), at=12, span=5, period=16))
    a(G + "plush", breathe(27, wide=True), sway([0, 1], 11, k=0.16, period=16), wag([5], (21, 22), deg=14, period=8),
      fx("heart", x=26, y=12, period=16, life=10, rise=6, t0=6))
    a(G + "daruma", wag([1], (16, 29), deg=7, period=16), blink(at=(21, 22)), fx("glint", rect=(4, 3, 28, 29), at=10, span=8),
      fx("sparkle", pts=[(4, 5, 6), (28, 6, 20)], small=True))
    a(G + "mahjong", breathe(26, lag=[5]), wag([13, 14, 15, 16, 17], (22, 26), deg=10, period=16), fx("glint", rect=(21, 14, 30, 26), at=8, span=5, period=16),
      fx("note", x=28, y=9, period=16, life=10, rise=6, t0=2))
    a(G + "bingo", bob(period=16, still=[14]), show([10], ev(lambda f: f >= 3)), show([11], ev(lambda f: f >= 7)), show([12], ev(lambda f: f >= 11)),
      show([13], ev(lambda f: f >= 15)), show([14], ev(lambda f: f >= 15 and f % 4 < 3)), fx("star", x=26, y=12, period=32, life=12, rise=8, t0=16))
    a(G + "poke", move([17], rep((2, 2), 4) + rep((0, 0), 4)), show([15], ev(lambda f: f % 8 >= 4)), show([16], ev(lambda f: f % 8 < 5)),
      fx("glint", rect=(3, 4, 28, 8), at=8, span=6, period=16))
    a(G + "gunner", breathe(26, lag=[3, 4, 5]), blink(), move([10, 11, 13], rep((0, 0), 10) + [(-1, 1), (-2, 2), (-1, 1), (-1, 1), (0, 0), (0, 0)]),
      fx("sparkle", pts=[(30, 10, 10), (30, 10, 26)], small=True))
    a(G + "cheat", breathe(27, still=[0], lag=[4]), move([10], rep((0, 0), 4) + rep((0, 1), 4)), bob([0], period=8), fx("glint", rect=(22, 17, 31, 27), at=6, span=5, period=16))
    a(G + "hot", detach([2]), flame([0]), fx("ember", rect=(4, 0, 27, 9), n=5), blink(at=(13, 14)), move([2], rep((0, 0), 4) + rep((0, 1), 2) + rep((0, 0), 2)))
    OPEN = rep(0, 8) + [4, 8, 8, 8, 8, 4, 0, 0]
    a(G + "claw", move([0, 2], UP16), wag([9, 10, 13], (11, 13), poses=OPEN), wag([11, 12, 14], (20, 13), poses=[-d for d in OPEN]),
      move([4, 5, 6], rep((0, 0), 10) + [(0, 1), (0, 2), (0, 2), (0, 1), (0, 0), (0, 0)]), blink(), show([15], ev(lambda f: f % 8 < 4)))
    a(G + "gacha", move([6], UP16), blink(), wag([10, 11], (11, 24), poses=rep(0, 4) + [45, 90, 90, 90] + rep(0, 8)), move([3], UP8), move([4], UP8, phase=3), move([5], UP8, phase=5),
      move([13], rep((0, -3), 6) + [(0, -2), (0, -1)] + rep((0, 0), 8)), fx("sparkle", pts=[(4, 5, 6), (28, 4, 20)], small=True))
    a(G + "tsumo", move([2, 3], UP16), fx("glint", rect=(8, 9, 23, 13), at=6, span=6), move([12], rep((0, 0), 4) + rep((0, -1), 2) + rep((0, -2), 4) + rep((0, -1), 2) + rep((0, 0), 4)),
      fx("sparkle", pts=[(15, 20, 8), (15, 20, 24)], small=True))
    a(G + "dealer", breathe(26, ops=[0, 2, 3]), wag([9, 10], (5, 24), deg=12, period=4), move([11], [(0, 0), (1, 0), (0, 0), (-1, 0)]), move([12], TOSS),
      fx("glint", rect=(0, 20, 11, 30), at=10, span=5))
    a(G + "jackpot", wag([0, 1, 2, 3], (16, 18), deg=5, period=16), move([4, 5, 6], UP8), move([7, 8, 9], UP8, phase=4), move([10, 11, 12], RISE),
      move([15], rep((0, 0), 4) + rep((0, -1), 4)), show([18], ev(lambda f: f % 8 < 5)), fx("sparkle", pts=[(3, 4, 2), (28, 5, 12), (16, 24, 22)]))
    a(G + "crane", show([2], ev(lambda f: f % 8 < 5)), move([9, 10, 11], rep((0, 0), 4) + [(-1, 0), (-2, 0), (-3, 0), (-3, 1), (-3, 2), (-3, 2), (-3, 1), (-3, 0), (-2, 0), (-1, 0)] + rep((0, 0), 2)),
      move([14], rep((0, 0), 8) + rep((1, 0), 4) + rep((-1, 0), 4)), fx("glint", rect=(6, 6, 25, 18), at=18, span=7))
    # ---- 夜市遊戲攤（第二批）
    a(G + "tokens", breathe(27, wide=True), move([2, 3], TOSS), fx("glint", rect=(11, 19, 20, 27), at=8, span=5, period=16),
      fx("sparkle", pts=[(5, 6, 6), (27, 8, 22)], small=True))
    a(G + "basket", breathe(26), blink(), move([9, 10, 11, 12], rep((0, 0), 6) + [(0, -1), (0, -3), (0, -5), (0, -6), (0, -6), (0, -5), (0, -3), (0, -1)] + rep((0, 0), 2)))
    a(G + "loser", breathe(26, lag=[4, 5, 6]), move([9], [(0, 0), (0, 0), (0, 1), (0, 1), (0, 2), (0, 2), (0, 3), (0, 4)]), wag([11, 12, 13], (18, 28), deg=5, period=16),
      show([15], ev(lambda f: f % 16 < 10)))
    a(G + "bumper", move([2, 3, 4, 5, 6, 7], rep((0, 0), 4) + rep((0, -1), 4)), blink(), move([8, 9, 10, 13], [(0, 0), (0, -1), (0, 0), (0, 0)]),
      show([1], ev(lambda f: f % 8 < 5)), show([14], ev(lambda f: f % 4 < 2)), move([12], [(0, 0), (0, 0), (2, 0), (2, 0)]))
    a(G + "dollgift", move([0, 1, 2, 3, 4, 5], UP16), move([6, 7, 8, 9, 10, 11], UP16, phase=4), move([12, 13, 14, 15, 16, 17], UP16, phase=8),
      show([22], ev(lambda f: f % 8 < 5)), fx("heart", x=26, y=8, period=16, life=10, rise=6, t0=3))
    a(G + "tailor", breathe(26, lag=[4, 5]), move([19, 18], [(0, 0), (-1, 1), (-2, 2), (-2, 2), (-1, 1), (0, 0), (0, 0), (0, 0)]),
      fx("glint", rect=(7, 11, 20, 16), at=10, span=5), fx("heart", x=28, y=12, period=32, life=12, rise=7, t0=18))
    a(G + "rps", breathe(26, lag=[4, 5]), wag([9, 10, 11, 12], (25, 28), deg=8, period=16), fx("glint", rect=(4, 0, 22, 9), at=8, span=6),
      fx("sparkle", pts=[(28, 6, 4), (2, 12, 20)], small=True))
    a(G + "carousel", move([6], UP16, phase=4), move([7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17], rep((0, 0), 3) + rep((0, -1), 2) + rep((0, -2), 5) + rep((0, -1), 2) + rep((0, 0), 4)),
      sway([11], 15, k=0.16, period=16, down=True), show([19], ev(lambda f: f % 8 < 5)), fx("note", x=27, y=13, period=32, life=12, rise=3, t0=6))
    a(G + "water", pulse([0], 16, 16, rep((1, 1), 4) + rep((0.9, 0.9), 4)), pulse([1, 2, 3, 4], 16, 16, rep((1, 1), 2) + rep((1.08, 0.95), 2) + rep((1, 1), 2) + rep((0.95, 1.08), 2)),
      blink(), move([7], [(0, 0), (0, 0), (0, 1), (0, 1), (0, 2), (0, 2), (0, 1), (0, 0)]), fx("drop", x=27, y=20, period=16, life=8))
    a(G + "loaded", wag([0, 1, 2, 3, 4, 5, 6, 7], (16, 30), poses=rep(0, 6) + [-4, -7, -7, -4, 0, 3, 0, 0, 0, 0]), show([8], ev(lambda f: 12 <= f % 16 < 16)),
      fx("glint", rect=(19, 16, 25, 23), at=4, span=5, period=16), show([9], ev(lambda f: f % 8 < 5)))
    a(G + "catcher", breathe(25, ops=[0, 1, 2, 3, 4, 5, 6, 7]), blink(), wag([9, 10], (21, 26), poses=rep(0, 4) + rep(-14, 4) + rep(0, 4) + rep(14, 4)),
      move([14, 15, 16], rep((0, 0), 8) + [(0, 1), (0, 2), (0, 3), (0, 3), (0, 3), (0, 2), (0, 1), (0, 0)]), show([12], ev(lambda f: f % 8 < 5)))
    a(G + "mole", move([2, 3, 4, 5, 6, 7, 8, 9], rep((0, 0), 8) + [(0, 1), (0, 3), (0, 5), (0, 5), (0, 4), (0, 2), (0, 1), (0, 0)]), blink(hide=[4, 5]),
      wag([13, 14, 15], (30, 17), poses=rep(0, 7) + [6, -14, -28, -30, -22, -10, 0, 0, 0]), show([16], ev(lambda f: 9 <= f % 16 < 13)))
    a(G + "cheater", breathe(26, lag=[4, 5, 6]), move([14, 15], TOSS), fx("glint", rect=(4, 0, 24, 10), at=8, span=6), fx("sparkle", pts=[(29, 10, 14)], small=True))
    a(G + "arcade", breathe(18, ops=[0, 1, 2, 3, 4, 5, 6, 7], lag=[2, 3, 4]), move([10], [(0, 0), (0, 0), (1, 0), (1, 0), (1, 1), (1, 1), (0, 1), (0, 1)]), flame([13, 14]),
      show([11], ev(lambda f: f % 8 < 4)), show([12], ev(lambda f: f % 8 >= 4)), fx("ember", rect=(0, 8, 31, 20), n=4))
    a(G + "eighteen", move([3, 4], TOSS), move([5, 6], TOSS, phase=5), wag([0, 1, 2], (20, 17), deg=5, period=16), fx("glint", rect=(2, 18, 29, 29), at=10, span=6),
      fx("sparkle", pts=[(14, 12, 6), (4, 4, 22)], small=True))
    a(G + "bear", breathe(28, wide=True, still=[16, 17, 18]), blink(), wag([6], (6, 18), deg=7, period=16), wag([7], (25, 18), deg=-7, period=16),
      fx("glint", rect=(16, 20, 23, 27), at=12, span=5))
    SPIN = [round(11.25 * f, 2) for f in range(32)]
    a(G + "wheel", wag([2, 3, 4, 5, 6, 7, 8], (15.5, 15), poses=SPIN), detach([9, 10, 11]), wag([11], (15.5, 0), deg=7, period=4),
      fx("sparkle", pts=[(3, 4, 4), (28, 5, 16), (27, 26, 26)], small=True))
    a(G + "leopard", breathe(27, still=[0]), wag([0], (25, 28), deg=10, period=16), move([14], rep((0, 0), 2) + rep((0, 1), 2)), show([16], ev(lambda f: f % 8 < 5)),
      fx("glint", rect=(9, 11, 22, 14), at=10, span=5))

    # ---- 領域卡
    a("fd_crowd", wag([1, 2, 3], (6, 4), deg=8, period=16), wag([4, 5, 6], (16, 4), deg=-8, period=16), wag([7, 8, 9], (26, 4), deg=8, period=16),
      move([10, 11, 12], UP8), move([13, 14, 15], UP8, phase=3), move([16, 17, 18], UP8, phase=5), move([19, 20, 21, 22], UP8, phase=4), move([23, 24, 25, 26], UP8, phase=1))
    a("fd_blackout", flame([9, 10]), show([7], ev(lambda f: f % 8 < 5)), show([1], ev(lambda f: f % 16 < 11)),
      fx("sparkle", pts=[(10, 13, 10)], small=True, c="grey2"))
    a("fd_smoke", pulse([3, 4, 5, 6, 7], 16, 16, rep((1, 1), 4) + rep((1.06, 0.95), 4) + rep((1, 1), 4) + rep((0.95, 1.06), 4)), blink([6]),
      move([12], TOSS), move([13], TOSS, phase=4), fx("steam", x=15, y=9, n=3, gap=9, rise=7), fx("ember", rect=(5, 14, 26, 24), n=4))
    a("fd_twin", move([0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10], UP16), move([11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21], UP16, phase=8), blink([9, 20]),
      pulse([22, 23], 16, 7, rep((1, 1), 4) + rep((1.12, 1.12), 4)), fx("sparkle", pts=[(4, 6, 4), (28, 6, 20)], small=True))
    a("fd_kitchen", flame([9, 10]), wag([18], (19, 10), deg=12, period=16), move([15], TOSS), move([17], TOSS, phase=4), fx("steam", x=12, y=8, n=2, gap=7, rise=7))
    a("fd_frost", blink([8]), move([4, 5, 7, 8, 9, 3, 6], [(0, 0), (1, 0), (0, 0), (-1, 0)] * 2 + rep((0, 0), 8)), show([10], ev(lambda f: f % 16 < 11)), show([11], ev(lambda f: (f + 8) % 16 < 11)),
      fx("glint", rect=(0, 18, 31, 31), at=8, span=8), fx("snow", rect=(1, 0, 30, 28), n=6))
    a("fd_pond", move([3, 4, 5, 6], [(0, 3), (0, 1), (0, -1), (0, -3), (0, -3), (0, -2), (0, 0), (0, 2)]), move([7, 8, 9, 10], [(0, 0), (-1, 0), (-2, 0), (-1, 0), (0, 0), (1, 0), (1, 0), (0, 0)]),
      show([11], ev(lambda f: 2 <= f % 8 < 7)), fx("drop", x=26, y=12, period=16, life=8), fx("bubble", rect=(6, 16, 12, 24), n=3))
    a("fd_lids", move([0, 1, 2, 3, 4, 5, 6, 7], UP8), move([8, 9, 10, 11, 12, 13, 14, 15], UP8, phase=4), move([20, 21, 22, 23], rep((0, 0), 4) + rep((0, -1), 4)), blink([2, 10, 18]),
      fx("glint", rect=(0, 5, 31, 17), at=8, span=8))
    F = "c_fd_"
    a(F + "queue", wag([9, 10, 11], (21, 0), deg=8, period=16), move([6, 7], UP16), move([12, 13, 14, 15], UP8), move([16, 17, 18, 19], UP8, phase=3), move([20, 21, 22, 23], UP8, phase=5),
      fx("steam", x=8, y=13, n=1, rise=6))
    a(F + "oil", flame([0, 1]), move([7], rep((0, 1), 3) + rep((0, 0), 2) + rep((0, -1), 3)), move([8], rep((0, 0), 2) + rep((0, -1), 3) + rep((0, 1), 3)),
      move([9], rep((0, -1), 3) + rep((0, 1), 3) + rep((0, 0), 2)), move([11], [(0, 2), (0, 0), (0, -1), (0, -2), (0, -2), (0, -1), (0, 0), (0, 2)]),
      fx("ember", rect=(5, 0, 26, 12), n=5))
    a(F + "chill", move([6], rep((0, 0), 16) + rep((0, 1), 16)), show([15], ev(lambda f: f % 16 < 11)), fx("snow", rect=(1, 0, 30, 30), n=9),
      fx("glint", rect=(2, 11, 29, 24), at=8, span=8), fx("sparkle", pts=[(8, 15, 4), (24, 19, 20)], small=True))
    a(F + "fire", flame([0, 1, 2]), move([6], TOSS), move([7], TOSS, phase=3), move([8], TOSS, phase=5), show([10], ev(lambda f: f % 4 < 3)),
      fx("ember", rect=(4, 0, 27, 14), n=6))
    a(F + "strays", move([0, 1, 2, 3, 4, 10], rep((0, 0), 4) + rep((0, 1), 4)), move([5, 6, 7, 8, 9, 11, 12, 13], rep((0, 0), 10) + [(0, 1), (0, 3), (0, 5), (0, 5), (0, 3), (0, 1)]),
      blink([10]), fx("heart", x=15, y=6, period=32, life=12, rise=5, t0=2))
    a(F + "truck", move([0, 1, 2, 3, 4, 5, 6, 12], rep((0, 0), 2) + rep((0, -1), 2)), show([6], ev(lambda f: f % 8 < 5)), wag([10], (6.5, 27.5), deg=45, period=4), wag([11], (24, 27.5), deg=45, period=4),
      move([13], UP8), move([14], UP8, phase=4))
    a(F + "luck", pulse([0], 16, 15, rep((1, 1), 4) + rep((0.88, 0.88), 4)), detach([1, 2, 3, 4, 5]), move([1, 2, 3, 4, 5], TOSS), move([6], UP8), move([7], UP8, phase=4),
      fx("sparkle", pts=[(5, 8, 4), (27, 20, 14), (16, 4, 24)]))
    a(F + "gamble", detach([4, 5, 6, 7]), move([4, 5], TOSS), move([6, 7], TOSS, phase=4), fx("glint", rect=(2, 18, 30, 30), at=10, span=6), fx("sparkle", pts=[(5, 6, 4), (27, 6, 18)], small=True))

    # ---- 夜市暗巷（三選一、暗招、任務）
    A = "c_al_"
    BOUNCE = rep((0, 0), 4) + [(0, -1), (0, -2), (0, -2), (0, -1)]
    a(A + "sampler", breathe(22, still=[(9, 17)]), blink(), move([10, 11], UP8), move([12, 13], UP8, phase=2), move([14, 15], UP8, phase=4), move([16, 17], UP8, phase=6),
      fx("sparkle", pts=[(28, 8, 6), (4, 6, 20)], small=True))
    a(A + "touter", breathe(26, ops=[2, 3, 4, 5, 6, 7, 8, 9], lag=[5, 6]), blink(), wag([0, 1], (25, 24), deg=12, period=8), move([10, 11, 12], rep((0, 0), 2) + rep((1, 0), 2)),
      fx("note", x=4, y=12, period=16, life=10))
    a(A + "menu", pulse([3], 15.5, 11, rep((1, 1), 4) + rep((1.12, 1.12), 4)), show([5], ev(lambda f: f % 16 < 12)), show([7], ev(lambda f: (f + 5) % 16 < 12)),
      fx("glint", rect=(5, 3, 26, 29), at=6, span=8), fx("sparkle", pts=[(26, 5, 4), (5, 26, 20)], small=True))
    a(A + "spy", breathe(24, still=[0, 12, 13, 14]), wag([14], (23, 27), deg=8, period=4), fx("glint", rect=(10, 11, 21, 15), at=10, span=5))
    a(A + "tarot", breathe(26, still=[9, 10, 11, 12, 13]), sway([8], 15, k=0.14), pulse([12], 18, 26, rep((1, 1), 4) + rep((1.3, 1.3), 4)),
      fx("sparkle", pts=[(9, 22, 2), (24, 21, 12), (16, 19, 22)]))
    a(A + "combo", move([5, 11], UP8), move([6], UP8, phase=4), move([7], UP8, phase=2), move([8], UP8, phase=6), move([9], UP8, phase=1), move([10], UP8, phase=5), blink(),
      fx("steam", x=16, y=7, n=2, gap=9, rise=6))
    a(A + "market", breathe(22, ops=[3, 4, 5, 6, 7, 8]), show([7], ev(lambda f: f % 32 not in (21, 22))), wag([9], (11, 20), deg=10, period=16), wag([11], (21, 20), deg=-10, period=16),
      fx("sparkle", pts=[(9, 21, 2), (22, 21, 10), (11, 27, 18), (21, 28, 26)], small=True))
    a(A + "gourmet", breathe(22, lag=[5, 6], wide=True), blink(), wag([10, 11, 13], (3, 27), deg=10, period=8), wag([12, 14], (29, 27), deg=-10, period=8), show([9], ev(lambda f: f % 8 < 5)))
    a(A + "peel", move([1, 2, 3, 4, 5, 6, 7, 8], [(0, 0), (1, 0), (1, 0), (0, 0), (0, 0), (-1, 0), (-1, 0), (0, 0)]), blink(), show([9], ev(lambda f: f % 8 < 4)),
      fx("glint", rect=(2, 14, 30, 28), at=12, span=6))
    a(A + "slap", pulse([0], 15.5, 15.5, rep((1, 1), 2) + rep((1.06, 1.06), 2) + rep((1, 1), 2) + rep((0.94, 0.94), 2)), detach([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]),
      move([1, 2, 3, 4, 5, 6, 7, 8, 9, 10], rep((0, 0), 12) + [(-1, 0), (1, 0), (-1, 0), (0, 0)]), fx("glint", rect=(5, 6, 26, 27), at=6, span=6))
    a(A + "tip", sway([0], 9, k=0.12), sway([1], 9, k=-0.12), move([5], UP8), move([7], UP8, phase=4), blink([10]), fx("glint", rect=(4, 12, 28, 30), at=8, span=6),
      fx("sparkle", pts=[(26, 6, 4), (6, 5, 20)], small=True))
    a(A + "stray", breathe(27, still=[0, 1]), blink(), wag([0], (25, 27), deg=10, period=8), wag([11], (22, 20), deg=12, period=4), fx("heart", x=26, y=8, period=32, life=14, rise=6))
    a(A + "recipe", move([2, 3, 8, 9, 10], rep((0, 0), 8) + rep((1, 0), 8)), blink(hide=[9]), wag([13], (24, 27), deg=9, period=4))
    a(A + "check", breathe(22, ops=[0, 1, 2, 3, 4, 5, 6, 7, 8]), blink(), move([9, 10, 11, 12, 13], [(0, 0), (-1, 0), (-2, -1), (-2, -1), (-2, -1), (-1, 0), (0, 0), (0, 0)]),
      fx("glint", rect=(16, 15, 27, 26), at=10, span=5))
    a(A + "third", move([9, 10, 11], [(0, 0), (0, -2), (0, -4), (0, -4), (0, -4), (0, -2), (0, 0), (0, 0)]), fx("sparkle", pts=[(8, 18, 2), (16, 16, 10), (4, 27, 20)]),
      fx("glint", rect=(2, 6, 30, 28), at=14, span=6))
    a(A + "ice", move([1, 2, 9], rep((0, 0), 4) + rep((0, 1), 4)), move([5], [(0, -1), (0, 0), (0, 1), (0, 2)] * 2), move([6], [(1, -1), (0, 0), (-1, 1), (-1, 2)] * 2), move([7], [(0, 1), (0, 2), (0, -1), (0, 0)] * 2),
      show([8], ev(lambda f: f % 4 < 2)), fx("drop", x=24, y=20, period=16, life=9))
    a(A + "fake", show([0, 2], ev(lambda f: f % 16 not in (9, 11))), pulse([9, 10], 24, 24.5, rep((1, 1), 5) + [(1.15, 1.15), (1.1, 1.1), (1, 1)]), blink())
    a(A + "amulet", pulse([0], 16, 18, rep((1, 1), 4) + rep((0.9, 0.9), 4)), detach([3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 1, 2]), wag([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12], (16, 0), deg=5, period=16), blink(),
      fx("sparkle", pts=[(4, 10, 4), (28, 14, 14), (5, 26, 24)]))
    a(A + "q_chicken", flame([3]), detach([4, 5, 6, 7, 8, 9, 10]), move([4, 5, 6, 7, 8, 9, 10], rep((0, 0), 4) + rep((0, -1), 4)), fx("ember", rect=(5, 6, 26, 20), n=5))
    a(A + "q_boba", move([4, 5, 6], UP8), move([7, 8, 9], UP8, phase=3), move([10, 11, 12, 13, 14], UP8, phase=5), blink(), fx("sparkle", pts=[(26, 9, 8)], small=True))
    a(A + "q_tofu", pulse([7], 14, 10, rep((1, 1), 4) + rep((1.2, 1.2), 4)), blink(), fx("steam", x=8, y=15, n=2, gap=14, rise=8))
    a(A + "q_ice", wag([5, 6], (20, 20), deg=45, period=32), fx("glint", rect=(5, 8, 26, 20), at=6, span=8), fx("snow", rect=(4, 8, 27, 30), n=5))
    a(A + "q_goldfish", move([8, 13], BOUNCE), move([9], BOUNCE, phase=3), move([10], BOUNCE, phase=5), move([11], UP8), move([12], UP8, phase=4), fx("drop", x=14, y=28, period=16, life=6))
    a(A + "q_wok", move([4, 5], rep((0, 0), 4) + rep((0, 0), 4)), move([6, 7], UP8), move([8, 9, 10, 11, 12], rep((0, 0), 3) + rep((0, -1), 5)), blink(), fx("steam", x=10, y=7, n=2, gap=11, rise=6))

    # ---- 使用者在工作室做的卡（夜市暗巷）
    a("c_mxxbd9o8fu", wag([5, 6, 7], (16, 10), deg=6, period=16), show([9], ev(lambda f: f % 16 not in (10, 11))), move([13, 14], UP8),  # 挖西廖添丁
      fx("glint", rect=(22, 25, 26, 29), at=8, span=4))
    a("c_mxxbj12iri", move([6, 7, 8, 9, 10, 11, 12, 13], [(0, 0), (0, 0), (0, -1), (0, -1)] * 2),  # 肇事夭夭
      move([0, 1, 2], [(0, 0), (-1, 0), (-1, 0), (-2, 0), (-2, 0), (-1, 0), (-1, 0), (0, 0)]), wag([14, 16], (4, 5), deg=12, period=8), wag([15], (11, 3), deg=-12, period=8),
      show([17], ev(lambda f: f % 4 < 2)))
    a("c_mxxbkedeag", breathe(19, still=[8, 9, 10, 11]), pulse([8, 9], 16, 24, rep((1, 1), 4) + rep((1.12, 1.12), 4)), show([4], ev(lambda f: f % 16 not in (12, 13))),  # 偷心大盜
      fx("heart", x=26, y=8, period=32, life=14, rise=6))
    a("c_mxxbljvqib", wag([0], (9, 18), deg=12, period=8), move([4, 6, 8], [(0, 0), (0, -1), (0, -1), (0, 0)] * 2), move([5, 7], [(0, -1), (0, 0), (0, 0), (0, -1)] * 2),  # 凸眼金魚
      move([11, 12], UP8), fx("bubble", rect=(26, 14, 29, 20), n=2, period=16, life=10))
    a("c_mxxbmo1e0i", move([8], UP8), move([9], UP8, phase=3), move([10], UP8, phase=5), show([7], ev(lambda f: f % 8 < 5)))  # 提拉不蘇胡
    a("c_mxxbp3g0za", pulse([3], 14, 16, rep((1, 1), 4) + rep((1.08, 1.08), 4)), wag([9, 10, 11], (15, 16), deg=10, period=8),  # 傳說金漁網
      fx("glint", rect=(6, 7, 21, 23), at=6, span=6), fx("sparkle", pts=[(5, 6, 4), (27, 8, 14), (24, 24, 24)]))
    a("c_mxxbtwib8t", move([7, 8, 9, 10, 11], [(0, 0), (1, -1), (1, -1), (0, 0), (-1, 1), (-1, 1), (0, 0), (0, 0)]), wag([5, 6], (4, 12), deg=4, period=8),  # 髒髒的
      move([13], UP8), move([14], UP8, phase=4))

    # ---- 夜市神偷幫（暗招系列）和角色卡
    a("c_hero_liao", breathe(21, still=[0, 1]), blink([6, 8]), wag([9, 10, 11], (16, 17), deg=4, period=16), fx("glint", rect=(7, 4, 30, 12), at=10, span=6))
    a("pw_c_hero_liao", move([1, 2], UP8), move([3, 4], UP8, phase=4), move([5, 6], UP8, phase=2), show([7], ev(lambda f: f % 8 < 4)))
    a("c_th_thief", breathe(21, still=[0, 1, 2]), wag([10], (21, 16), deg=12, period=8), move([4, 5, 6], rep((0, 0), 12) + rep((0, -1), 4)),
      fx("glint", rect=(17, 11, 21, 16), at=6, span=4))
    a("c_th_first", move([4, 5, 6, 7, 8, 9], [(0, 0), (0, 0), (1, 0), (2, 0), (2, 0), (1, 0), (0, 0), (0, 0)]), show([1, 2, 3], ev(lambda f: f % 8 in (2, 3, 4, 5))),
      show([12], ev(lambda f: f % 4 < 2)))
    a("c_th_hijack", move([4, 5], [(0, 0), (-1, 0), (-1, 0), (0, 0)] * 2), move([6, 7], [(0, 0), (1, 0), (1, 0), (0, 0)] * 2, phase=2),
      wag([0, 1, 2, 3], (16, 20), deg=4, period=8), show([8], ev(lambda f: f % 8 < 5)))
    a("c_th_crowd", move([0, 1, 2, 10], UP8), move([3, 4, 5, 11], UP8, phase=4), move([6, 7, 8, 9], UP8, phase=2), wag([12, 13, 14, 15], (16, 12), deg=8, period=8))
    a("c_th_closing", show([8], ev(lambda f: f % 16 not in (6, 7))), show([9], ev(lambda f: f % 16 not in (12, 13))),
      move([1, 2, 3, 4, 5, 6], rep((0, 0), 12) + rep((0, 1), 4)))
    a("c_th_night", move([8], [(0, 0), (0, 0), (-1, 1), (-1, 1), (0, 0), (0, 0), (0, 0), (0, 0)]), show([2], ev(lambda f: f % 8 < 6)),
      fx("sparkle", pts=[(4, 4, 4), (11, 9, 14), (28, 20, 24)]))
    a("c_th_smoke", pulse([0, 1, 2, 3, 4, 5, 6], 16, 18, rep((1, 1), 4) + rep((1.06, 1.06), 4)), show([7], ev(lambda f: f % 8 < 4)), show([8], ev(lambda f: f % 16 < 10)))
    a("c_th_net", wag([0, 1, 2, 3, 4, 5, 6], (16, 0), deg=4, period=16), fx("glint", rect=(1, 4, 31, 27), at=8, span=8))
    a("c_th_empty", wag([8, 9, 10, 11, 12, 13, 14], (16, 21), deg=8, period=16), wave([0, 1, 2, 3, 4], 2, period=8), fx("sparkle", pts=[(6, 14, 6), (26, 16, 20)]))
    a("c_th_lookout", move([1, 2, 3, 4, 5, 6, 7], rep((0, 0), 4) + rep((1, 0), 4) + rep((0, 0), 4) + rep((-1, 0), 4)), show([8], ev(lambda f: f % 8 < 4)), blink([3]))
    a("c_th_pocket", move([5, 6, 7], [(0, 0), (0, 0), (1, -1), (1, -1), (2, -1), (1, -1), (0, 0), (0, 0)]), move([3, 4], rep((0, 0), 5) + rep((0, -1), 3)))
    a("c_th_lockpick", wag([2, 3, 4, 5, 6, 7], (9, 11), deg=8, period=8), fx("glint", rect=(17, 14, 29, 26), at=12, span=6))
    a("c_th_rookie", wag([0, 1, 2, 3], (12, 8), deg=5, period=16), move([4, 5, 6, 7, 8, 9], UP8), blink([8]))
    a("c_th_advisor", breathe(22, still=[0]), wag([7, 8, 9, 10], (18, 29), deg=10, period=8), blink([5]))
    a("c_th_flyer", move([3, 4, 5, 6, 7, 8, 9], [(0, 0), (0, -1), (0, -2), (0, -2), (0, -1), (0, 0), (0, 0), (0, 0)]), show([10], ev(lambda f: f % 4 < 2)))
    a("c_th_fence", fx("glint", rect=(7, 14, 26, 20), at=8, span=8), fx("sparkle", pts=[(10, 15, 4), (24, 17, 20)]))
    a("c_th_masked", breathe(22, still=[0, 1]), blink([6]), show([9], ev(lambda f: f % 16 in (4, 5, 6))), fx("glint", rect=(8, 13, 24, 15), at=14, span=6))
    a("c_th_guard", breathe(22, still=[9, 10, 11, 12]), wag([8], (24, 31), deg=8, period=16), blink([6]))
    a("c_th_phantom", wag([0, 1, 2], (8, 15), deg=8, period=8), wag([3, 4, 5], (16, 13), deg=6, period=8, phase=2), wag([6, 7, 8], (23, 15), deg=8, period=8, phase=4))
    a("c_th_rigger", breathe(22, still=[10, 11, 12]), wag([10, 11, 12], (23, 21), deg=9, period=8), blink([7]), fx("glint", rect=(1, 5, 3, 23), at=4, span=6))
    a("c_th_boss", breathe(20, still=[0, 1, 2]), wag([8], (19, 18), deg=10, period=8), fx("glint", rect=(8, 11, 24, 14), at=10, span=6))
    a("c_th_signal", wag([0, 1, 2, 3, 4, 5, 6], (15, 27), deg=5, period=16), show([8], ev(lambda f: f % 8 < 5)))
    a("c_th_backup", wag([9, 10], (24, 16), deg=6, period=8), fx("glint", rect=(13, 8, 17, 16), at=4, span=6))
    a("c_th_deal", move([1, 2, 3, 4], [(0, 0), (0, -1), (0, 0), (0, 1)] * 2), fx("sparkle", pts=[(4, 22, 4), (27, 24, 18)]))
    a("c_th_wanted", wag([0, 1, 2, 3, 4, 5, 6, 7], (16, 2), deg=3, period=16), fx("glint", rect=(11, 10, 19, 19), at=12, span=6))
    a("c_my05a42ri1", breathe(22, still=[0, 1], lag=[7, 8, 9, 10]), blink([5]), wag([11, 12], (25, 23), deg=10, period=8),  # 怪盜雞排
      fx("glint", rect=(26, 15, 30, 22), at=6, span=4))
    a("c_my05cdz8b1", move([13, 14], [(0, 0), (0, 0), (-1, 0), (-1, 0), (-2, -1), (-2, -1), (-1, 0), (0, 0)]),  # 拉進垃圾車
      move([15, 16], [(0, 0), (-1, -1), (-1, -1), (-2, -1), (-2, -2), (-1, -1), (0, 0), (0, 0)], phase=2),
      move([11, 12], [(0, 0), (0, 0), (0, 1), (0, 1), (0, 2), (0, 2), (0, 1), (0, 0)], phase=4),
      show([5], ev(lambda f: f % 8 < 4)), move([17], UP8))
    a("c_my06odqh10", breathe(22, still=[0, 1, 2, 3]), blink([8, 9], hide=[10]), wag([6, 7], (16, 5), deg=14, period=8),  # 豆豆先生
      move([13, 14], rep((0, 0), 10) + rep((0, 1), 4) + rep((0, 0), 2)))
    a("pw_c_my06odqh10", move([5, 6, 7, 8], [(0, 0), (0, 0), (1, -1), (1, -1), (2, -1), (2, -1), (1, -1), (0, 0)]),  # 耍白爛
      show([9], ev(lambda f: f % 8 in (3, 4, 5, 6))))

    # ---- 明星夜市戰役：寧夏夜市篇 ----
    JUG = [(0, 0), (0, 0), (0, -1), (0, -2), (0, -2), (0, -1), (0, 0), (0, 0)]
    a("nx_sesame", breathe(19, ops=[2, 3]), move([6, 7, 8], rep((0, 0), 26) + rep((0, -1), 4) + rep((0, 0), 2)),  # 麻油伯：挑眉、攪湯、冒熱氣
      wag([20], (27, 17), deg=7, period=16), move([16], UP8), move([17], UP8, phase=4), move([0], RISE),
      fx("steam", x=3, y=13, n=1, rise=6))
    a("nx_scan", breathe(22, ops=[5, 6, 8], lag=[5, 6]), blink(), show([16], ev(lambda f: f % 16 < 12)),  # 嗶嗶店長：螢幕的條碼點閃一下、掃過一道光
      fx("glint", rect=(8, 9, 23, 20), at=12, span=6), fx("sparkle", pts=[(27, 11, 13), (4, 13, 29)], small=True, c="teal2"))
    a("nx_tarosis", breathe(24, ops=[2, 4, 5], lag=[4]), blink(hide=[8]), wave([4], 6, sign=-1),  # 芋餅姊姊：頭巾尾巴飄、舉著的芋餅晃一晃
      move([11, 12, 13], UP16, phase=4), fx("sparkle", pts=[(24, 6, 6), (30, 8, 22)], small=True), fx("steam", x=27, y=4, n=1, rise=4))
    a("nx_pinball", breathe(20, ops=[1, 2, 3, 4, 5], lag=[4, 5]), blink([10]), move([15], JUG), move([16], JUG, phase=3), move([17], JUG, phase=6),  # 彈珠台阿公：手心的彈珠輪流彈起來
      fx("glint", rect=(9, 12, 22, 17), at=10, span=5))
    a("nx_inspector", breathe(23, ops=[4, 5, 6, 8], lag=[6, 8]), blink(), move([13], rep((0, 0), 12) + rep((0, 1), 3) + rep((0, 0), 1)),  # 環保稽查員：皺眉、在寫字板上打叉
      show([20], ev(lambda f: f % 16 >= 6)), fx("sparkle", pts=[(15, 6, 4)], small=True))
    a("nx_oysterman", breathe(21, ops=[4, 5, 6, 7], lag=[6]), blink(), wave([6], 6, sign=-1), wag([14, 15], (27, 22), poses=rep(0, 4) + rep(-6, 4)),  # 迴轉蚵仔煎師傅：甩鏟子、流汗、蚵仔煎冒煙
      move([13], [(0, 0), (0, 0), (0, 0), (0, 1), (0, 1), (0, 2), (0, 2), (0, 3)]), show([13], ev(lambda f: f % 8 < 7)),
      fx("steam", x=13, y=24, n=2, gap=8, rise=5))
    a("nx_chef", breathe(23, ops=[9, 10, 12, 16], lag=[10]), blink(),  # 千歲宴總舖師：鬍子抖兩下、舉起金湯杓、金釦子閃光
      move([16], rep((0, 0), 20) + [(0, -1), (0, -1), (0, 0), (0, 0), (0, -1), (0, -1)] + rep((0, 0), 6)),
      move([0, 1, 17], rep((0, 0), 12) + rep((0, -1), 4)), fx("glint", rect=(26, 2, 30, 22), at=6, span=6),
      fx("glint", rect=(0, 23, 30, 31), at=20, span=8), fx("sparkle", pts=[(28, 3, 14), (3, 23, 28)], small=True))
    a("nx_taro", bob(ops=[1, 4], period=16), move([0], rep((0, 0), 12) + [(0, -1), (0, -2), (0, -1), (0, 0)]),  # 蛋黃芋餅：冒熱氣、蛋黃反光、碎屑跳一下
      fx("steam", x=18, y=5, n=2, gap=8, rise=5), fx("glint", rect=(14, 12, 22, 20), at=8, span=5),
      fx("sparkle", pts=[(2, 27, 4), (29, 26, 20)], small=True))
    a("nx_yolk", breathe(18, wide=True, ops=[0]), blink(), fx("glint", rect=(7, 5, 24, 18), at=8, span=8),  # 鹹蛋黃：軟軟地彈、亮晶晶
      fx("sparkle", pts=[(11, 8, 20)], small=True, c="W"))
    a("nx_belt", move([1], [(0, 0), (-1, 0), (-2, 0), (-3, 0)]),  # 迴轉蚵仔煎：輸送帶一直跑、滾輪在轉、盤子顛一下
      move([4, 6, 8, 10], [(0, 0), (0, 0), (1, 0), (1, 0), (1, 1), (1, 1), (0, 1), (0, 1)]),
      move([13, 14, 15, 16], rep((0, 0), 6) + rep((0, -1), 2)), move([11, 12], rep((0, 0), 6) + rep((0, -1), 2), phase=4),
      blink(), wave([14], 20), fx("steam", x=9, y=6, n=2, gap=8, rise=5))

    def drop(hy):
        """彈珠台的彈珠：從檯面最上面左右彈著往下掉，掉進格子（被格子擋住）之後再從上面出現。hy＝彈珠原本畫在第幾列。"""
        out = []
        for f in range(FRAMES):
            t = (f + hy - 5) % FRAMES
            out.append(((0, 1, 1, 0, -1, -1)[t % 6] if t < 18 else 0, min(t, 21) + 5 - hy))
        return out
    a("fd_pinball", move([52], drop(8)), move([54], drop(14)), move([56], drop(20)),  # 懷舊彈珠台：彈珠一路彈下來掉進分數格，右邊發射道的彈珠彈上去
      move([51], rep((0, 0), 16) + [(0, 1), (0, 1), (0, -2), (-1, -6), (-1, -10), (-2, -13)] + rep((-2, -13), 8) + [(0, 2), (0, 1)]),
      show([51], ev(lambda f: not 22 <= f < 30)),
      fx("sparkle", pts=[(15, 27, 17), (20, 27, 11), (10, 27, 5)], small=True, c="W"))

    # ---- 明星夜市戰役：艋舺夜市篇 ----
    a("bk_lots", breathe(22, ops=[3, 4, 5, 6], lag=[3, 4]),  # 解籤阿婆：搖兩下籤筒，一支籤冒出來，挑一下眉
      move([13, 15, 17, 20], rep((0, 0), 4) + [(0, -1), (0, 0), (0, -1), (0, 0)] + rep((0, 0), 24)),
      move([13], rep((0, 0), 8) + [(0, -1)] + rep((0, -2), 14) + [(0, -1)] + rep((0, 0), 8)),
      move([8], rep((0, 0), 9) + rep((0, -1), 8) + rep((0, 0), 15)), fx("sparkle", pts=[(25, 2, 11)], small=True))
    a("bk_herb", breathe(21, ops=[9, 11, 12, 13], lag=[9]), blink(), sway([2], 13, k=0.08, period=16), detach([24]),  # 青草茶阿姨：青草搖、端起茶杯、茶冒熱氣
      move([20, 24], rep((0, 0), 20) + rep((0, -1), 8) + rep((0, 0), 4)), fx("steam", x=3, y=18, n=1, rise=5),
      fx("glint", rect=(1, 23, 6, 29), at=10, span=5))
    SNIP = rep(0, 8) + [-12, -12, 0, 0, -12, -12, 0, 0]
    a("bk_barber", breathe(21, ops=[12, 13]), blink(), move([1, 2], [(0, -(f // 2)) for f in range(16)]),  # 老理髮師：旋轉燈的條紋往上捲、剪刀喀嚓兩下、油頭反光
      wag([26, 22], (27, 15), poses=SNIP), wag([27, 24], (27, 15), poses=[-d for d in SNIP]),
      fx("glint", rect=(8, 4, 21, 8), at=2, span=6))
    a("bk_foot", breathe(19, ops=[5, 6, 7, 8]), blink(), move([16, 17, 18], JUG),  # 腳底按摩師傅：比讚的手一下一下往上頂、牙齒閃一下
      fx("sparkle", pts=[(30, 12, 4), (17, 15, 18)], small=True, c="W"))
    a("bk_stewer", breathe(19, ops=[1, 2, 3, 4]), blink(), wave([3], 5, sign=-1),  # 藥燉師傅：頭巾尾巴飄、夾起排骨、鍋裡的料浮浮沉沉冒泡
      move([10, 11, 12, 13, 14, 16], rep((0, 0), 10) + rep((0, -1), 6)), move([21], UP8), move([22], UP8, phase=3), move([23], UP8, phase=5),
      fx("steam", x=12, y=19, n=2, gap=18, rise=6), fx("bubble", rect=(5, 21, 19, 24), n=2, c="#7a4a2c", period=8, life=6))
    a("bk_judge", breathe(21, ops=[1, 5, 6], lag=[5, 6]),  # 神秘評審：墨鏡的反光滑過去、舉一下叉子、在本子上寫幾筆
      move([13], rep((0, 0), 16) + [(1, 0), (1, 0), (2, 0), (2, 0), (3, 0), (3, 0), (2, 0), (1, 0)] + rep((0, 0), 8)),
      breathe(30, ops=[15, 16, 17], period=16, phase=6), move([21], rep((0, 0), 16) + [(-1, 0), (-1, 0), (0, 0), (0, 0)] * 4),
      fx("sparkle", pts=[(22, 12, 18)], small=True, c="W"), fx("glint", rect=(26, 5, 30, 12), at=2, span=5))
    a("bk_snake", breathe(19, ops=[10, 11, 12, 13, 14, 16, 20], lag=[12, 13, 14]), blink([17]), blink([27], at=(6, 7), hide=[28]),  # 老蛇王：鬍子尾巴輕輕擺、青蛇的頭左右晃著吐信、金盤扣和帽圈閃光
      sway([20], 17, k=0.06, period=16, down=True), sway([23, 24, 26, 30], 31, k=0.05, period=16, phase=4),
      show([30], ev(lambda f: f % 8 in (0, 1, 2, 5))), fx("glint", rect=(5, 24, 23, 30), at=20, span=6),
      fx("glint", rect=(6, 5, 21, 6), at=12, span=5), fx("sparkle", pts=[(14, 0, 27), (5, 25, 22)], small=True))
    a("bk_tea", breathe(26, lag=[0, 2, 3, 4, 5]), blink(), sway([2, 3, 4, 5], 10, k=0.12, period=16),  # 青草茶：杯子軟軟地呼吸、青草搖、杯身掃過一道光
      fx("glint", rect=(7, 10, 24, 28), at=6, span=8), fx("sparkle", pts=[(8, 10, 22)], small=True, c="W"))
    a("bk_stew", breathe(27, still=[2, 3]), blink(), move([7, 8], UP8), move([9, 10], UP8, phase=4),  # 藥燉排骨：兩塊排骨在湯裡輪流浮起來、冒泡、冒熱氣
      fx("steam", x=16, y=5, n=2, gap=10, rise=5), fx("bubble", rect=(7, 11, 24, 14), n=3, c="#7a4a2c", period=8, life=6))
    a("bk_viper", breathe(26), blink(), sway([3, 5, 10], 20, k=0.08, period=16), show([10], ev(lambda f: f % 8 in (0, 1, 2, 5))),  # 小青蛇：頭左右晃、吐信、尾巴尖甩一甩
      wag([0], (6, 27), deg=12, period=16))
    a("bk_pomp", breathe(21, wide=True, lag=[0, 1, 2, 3, 5]), hop(24, 21, h=1),  # 油頭麻糬力士：跟麻糬力士一樣彈一下，飛機頭掃過一道油光，梳子梳兩下
      move([0, 1], rep((0, 0), 8) + [(-1, 0), (-1, -1), (-1, 0), (0, 0)] * 2),
      fx("glint", rect=(3, 0, 24, 10), at=6, span=8), fx("sparkle", pts=[(9, 2, 15)], small=True, c="W"))
    a("bk_arch", wag([21, 22, 23], (3, 12), deg=12, period=16), wag([25, 26, 27], (28, 12), deg=12, period=16, phase=4),  # 艋舺紅牌樓：兩盞燈籠輪流晃、金匾掃過一道光、屋簷閃光
      fx("glint", rect=(10, 13, 21, 19), at=8, span=6), fx("sparkle", pts=[(15, 1, 22), (2, 8, 4), (29, 8, 12)], small=True))

    # ---- 明星夜市戰役：南機場夜市篇 ----
    ONCE = rep((0, 0), 18) + [(0, -1), (0, -2), (0, -2), (0, -1)] + rep((0, 0), 10)   # 一個循環只跳一下
    a("nj_gate", breathe(20, ops=[4, 6, 7, 8], lag=[7, 8]), blink(), wave([7], 22),  # 雞肉飯門神阿姨：頭巾的結飄、挑一下眉、把碗端高、飯冒熱氣
      move([11], rep((0, 0), 26) + rep((0, -1), 4) + rep((0, 0), 2)), move([16, 19, 21], rep((0, 0), 20) + rep((0, -1), 8) + rep((0, 0), 4)),
      fx("steam", x=26, y=15, n=2, gap=4, rise=5))
    a("nj_cart", breathe(17, ops=[3, 4, 5, 6, 7], lag=[6, 7]), move([26], ONCE), move([24], ONCE, phase=-1),  # 燒餅推車伯：最上面兩塊燒餅彈一下、鬍子動一動、手在把手上拍、燒餅冒熱氣
      move([12], rep((0, 0), 4) + [(0, -1), (0, -1), (0, 0), (0, 0), (0, -1), (0, -1)] + rep((0, 0), 22)),
      move([14], rep((0, 0), 12) + rep((0, -1), 2) + rep((0, 0), 2)), fx("steam", x=5, y=12, n=2, gap=5, rise=5),
      fx("sparkle", pts=[(3, 16, 26)], small=True, c="W"))
    TAP = rep(0, 8) + [-10, -10, 0, 0, -10, -10, 0, 0]
    a("nj_sis", breathe(21, ops=[7, 8, 9, 10], lag=[7]), blink(), wag([0, 1, 2], (27, 20), poses=TAP),  # 水餃大姊：擀麵棍敲兩下、把水餃往上拋一下
      move([(23, 28)], rep((0, 0), 20) + [(0, -1), (0, -2), (0, -3), (0, -3), (0, -2), (0, -1)] + rep((0, 0), 6)),
      fx("sparkle", pts=[(5, 17, 23)], small=True, c="W"))
    a("nj_kid", breathe(22, ops=[6, 7, 8, 9], lag=[9]), blink(), wag([20, 21], (26, 13), deg=7, period=8),  # 紙飛機小弟：手上的紙飛機晃來晃去準備射出去
      fx("sparkle", pts=[(30, 2, 12), (8, 23, 28)], small=True, c="W"))
    a("nj_steam", breathe(17, period=32, ops=[3, 4, 6], lag=[6]), blink([10], at=tuple(range(12, 22))),  # 蒸臭豆腐老闆：慢慢呼吸、打瞌睡、沙漏的沙一直漏、蒸籠冒濃濃的蒸氣
      show([17], ev(lambda f: f % 4 < 2)), show([18], ev(lambda f: f % 4 >= 2)), move([0], RISE),
      fx("zzz", x=24, y=4, period=32, life=10, t0=12, rise=4), fx("steam", x=12, y=19, n=2, gap=20, rise=7),
      fx("glint", rect=(25, 10, 29, 17), at=26, span=4))
    a("nj_sweet", breathe(20, ops=[1]), blink(), move([24], UP8), move([25], UP8, phase=3), move([26], UP8, phase=5),  # 圓仔湯阿姨：碗裡的湯圓輪流浮起來、舉一下湯杓、湯冒熱氣
      move([13, 14, 19], rep((0, 0), 12) + rep((0, -1), 4)), fx("steam", x=3, y=21, n=1, rise=5),
      fx("sparkle", pts=[(24, 9, 14)], small=True, c="W"))
    a("nj_captain", breathe(20, ops=[12, 16, 20, 22], lag=[16, 20, 22]), blink(), wave([2], 7, sign=-1), wave([0], 6, sign=-1, phase=2),  # 老機長：圍巾被風吹得一直飄、護目鏡反光、鬍子抖兩下、紙飛機蓄勢待發
      move([29], rep((0, 0), 20) + [(0, -1), (0, -1), (0, 0), (0, 0), (0, -1), (0, -1)] + rep((0, 0), 6)),
      wag([33, 34], (25, 15), deg=5, period=16), fx("glint", rect=(6, 4, 20, 8), at=10, span=6),
      fx("glint", rect=(0, 24, 22, 31), at=22, span=8), fx("sparkle", pts=[(30, 1, 14), (4, 28, 30)], small=True, c="W"))
    a("nj_dump", breathe(25, wide=True), blink(), fx("steam", x=16, y=7, n=2, gap=10, rise=5),  # 水餃：軟軟地呼吸、輕輕跳一下、冒熱氣
      move(None, rep((0, 0), 24) + [(0, -1), (0, -1), (0, -2), (0, -2), (0, -1), (0, -1)] + rep((0, 0), 2)))
    a("nj_jiaozi", breathe(18, ops=[(24, 30)], wide=True), blink(), move([(3, 8)], rep((0, 0), 10) + rep((0, -1), 2) + rep((0, 0), 4)),  # 手工水餃：最上面那顆軟軟地呼吸、兩邊的水餃輪流動一下、醬油碟反光
      move([(10, 15)], rep((0, 0), 10) + rep((0, -1), 2) + rep((0, 0), 4), phase=8), fx("steam", x=15, y=5, n=2, gap=10, rise=5),
      fx("sparkle", pts=[(22, 26, 20)], small=True, c="W"))
    a("nj_stinky", breathe(21, ops=[9], wide=True), blink(), move([7], UP16, phase=4), move([8], UP16, phase=12),  # 現蒸臭豆腐：前面那塊豆腐軟軟地晃、後面兩塊在湯裡浮浮沉沉、蒸氣一直冒
      move([0], RISE), move([1], RISE, phase=4), fx("steam", x=16, y=8, n=3, gap=6, rise=7))
    a("nj_plane", bob(ops=[1, 2, 4]), blink(), move([0], [(0, 0), (0, 0), (-1, 1), (-1, 1), (-2, 2), (-2, 2), (0, 0), (0, 0)]),  # 紙飛機：上下飄、尾巴的風一道一道往後退、機翼掃過一道光
      show([0], ev(lambda f: f % 8 < 6)), fx("glint", rect=(2, 3, 29, 19), at=10, span=8))
    a("nj_pilot", breathe(26, lag=[2]), blink(at=(26, 27)), wag([0], (7, 18), poses=FLAP), wag([1], (24, 18), poses=NFLAP),  # 小飛官雞蛋糕：跟雞蛋糕寶寶一樣拍翅膀、跳一下，圍巾飄、護目鏡反光
      hop(14, 26), wave([18], 9, sign=-1), fx("glint", rect=(9, 8, 22, 12), at=4, span=5))
    a("fd_stairs", sway([20], 15, k=0.3, period=16),  # 旋轉樓梯：一點亮光沿著樓梯一圈一圈繞上去，盆栽的葉子晃一晃
      fx("sparkle", pts=[(26, 27, 0), (17, 24, 3), (7, 21, 6), (9, 18, 10), (21, 14, 13), (27, 11, 16), (21, 9, 19), (11, 6, 22), (4, 4, 25)], small=True, c="W"))

    # ---- 明星夜市戰役：公館夜市篇 ----
    a("gg_milk", breathe(21, ops=[0, 7, 8, 9, 11]), blink(), sway([0], 6, k=0.12, period=16, phase=4, down=True),  # 粉圓鮮奶學姊：馬尾輕輕甩、把杯子端高一下、杯身掃過一道光
      move([16, 17, 22, 24], rep((0, 0), 20) + rep((0, -1), 8) + rep((0, 0), 4)),
      fx("glint", rect=(22, 9, 30, 22), at=8, span=5), fx("sparkle", pts=[(30, 6, 24)], small=True, c="W"))
    FLIP = rep((0, 0), 18) + [(0, -1), (0, -2), (0, -2), (0, -1)] + rep((0, 0), 10)
    a("gg_cook", breathe(20, ops=[4, 5, 6, 7, 9, 10, 11]), wave([9, 10], 5, sign=-1),  # 蔥抓餅師傅：毛巾的結飄、挑一下眉、鍋鏟一頂把餅拋起來、餅冒熱氣
      move([13], rep((0, 0), 26) + rep((0, -1), 4) + rep((0, 0), 2)), move([22], FLIP),
      move([19, 20, 27], rep((0, 0), 17) + [(0, -1), (0, -1)] + rep((0, 0), 13)),
      fx("steam", x=25, y=2, n=2, gap=5, rise=3), fx("sparkle", pts=[(20, 3, 23)], small=True, c="W"))
    a("gg_books", breathe(19, ops=[15, 16, 17, 18, 19]), blink(at=(19, 20)),  # 舊書店老闆：手指往嘴前再靠一下、眼鏡反光、書堆上飄著灰塵
      move([30, 31], rep((0, 0), 2) + rep((0, -1), 6) + rep((0, 0), 24)),
      fx("glint", rect=(7, 11, 18, 15), at=10, span=5), fx("sparkle", pts=[(26, 10, 4), (30, 14, 18)], small=True, c="W"))
    DRIP = rep((0, 0), 12) + [(0, 1), (0, 1), (0, 2), (0, 3)] + rep((0, 3), 8) + rep((0, -1), 8)   # 水滴：掛著、滴下去、不見、再慢慢冒出來
    a("gg_pump", breathe(19, ops=[5, 6, 7, 8]), blink(),  # 水源地老技師：鬍子抖兩下、扳手往上頂兩下、水管口的水滴慢慢冒出來再滴下去、工程帽反光
      move([14], rep((0, 0), 16) + [(0, -1), (0, -1), (0, 0), (0, 0), (0, -1), (0, -1)] + rep((0, 0), 10)),
      move([0, 1, 16], rep((0, 0), 8) + [(0, -1), (0, -1), (0, 0), (0, 0), (0, -1), (0, -1), (0, 0), (0, 0)]),
      move([22], DRIP), show([22], ev(lambda f: f < 16 or f >= 24)),
      fx("glint", rect=(6, 1, 23, 9), at=4, span=6), fx("sparkle", pts=[(27, 2, 13)], small=True, c="W"))
    a("gg_artist", breathe(20, ops=[11, 14, 15, 16], lag=[15, 16]), blink(),  # 山城的藝術家：畫筆在空中揮兩筆、調色盤抬一下、筆尖閃一下
      wag([0, 1, 2], (27, 21), poses=rep(0, 8) + [8, 8, 0, 0, -8, -8, 0, 0]),
      move([26], UP16, phase=4), fx("sparkle", pts=[(29, 2, 14), (3, 23, 28)], small=True, c="pink2"))
    a("gg_singer", breathe(20, ops=[7, 8, 9, 10, 18], period=8), blink(at=(20, 21)),  # 樂團主唱：跟著節拍點頭、拳頭一下一下往上揮、嘴巴一張一合、音符飄出來
      move([0, 1, 2], [(0, 0), (0, 0), (0, -1), (0, -2), (0, -2), (0, -1), (0, 0), (0, 0)]),
      pulse([14], 13, 17, rep((1, 1), 6) + rep((1, 0.5), 2)),
      fx("note", x=27, y=11, c="purple1", period=16, life=10, rise=6, t0=2), fx("note", x=23, y=6, c="pink1", period=16, life=10, rise=5, t0=10),
      fx("sparkle", pts=[(21, 16, 5)], small=True, c="W"))
    a("gg_prez", breathe(19, ops=[9, 10, 11, 12, 13, 14], lag=[14]), sway([14], 4, k=0.3, period=16),  # 萬年社長：慢慢眨一下眼、眼珠往旁邊瞄一眼、紅筆點兩下、眼鏡和臂章反光、翹起來的頭髮晃
      show([25, 26], ev(lambda f: f not in (12, 13, 14))), move([26], rep((0, 0), 20) + rep((-1, 0), 8) + rep((0, 0), 4)),
      wag([0, 1], (27, 21), poses=rep(0, 24) + [-9, -9, 0, 0, -9, -9, 0, 0]),
      fx("glint", rect=(9, 11, 20, 15), at=4, span=5), fx("sparkle", pts=[(26, 28, 16)], small=True))
    CLICK = rep(0, 8) + [5, 5, 0, 0, 5, 5, 0, 0]
    a("gg_member", breathe(20, ops=[7, 8, 9, 10, 11]), blink(hide=[15]), wave([9, 10], 5, sign=-1),  # 宵夜社社員：頭巾的結飄、筷子喀喀夾兩下、拳頭往上頂一下
      wag([0], (26, 18), poses=CLICK), wag([1], (28, 18), poses=[-d for d in CLICK]),
      move([6], rep((0, 0), 12) + rep((0, -1), 4)), fx("sparkle", pts=[(27, 1, 12)], small=True, c="W"))
    a("gg_statue", breathe(24, ops=[3, 4, 5, 6]), blink(),  # 裝置藝術：三角形搖搖欲墜、圓球滾過去又滾回來、圓環一直轉
      wag([4, 6], (10, 15), poses=rep(0, 4) + rep(4, 4) + rep(0, 4) + rep(-4, 4)), move([5], rep((0, 0), 10) + rep((1, 0), 6)),
      pulse([6], 12, 2, rep((1, 1), 2) + rep((0.6, 1), 2) + rep((0.3, 1), 2) + rep((0.6, 1), 2)),
      fx("sparkle", pts=[(25, 5, 6), (4, 8, 20)], small=True))
    a("gg_pancake", breathe(19, ops=[0], wide=True), blink(hide=[5]),  # 蔥抓餅：軟軟地呼吸、冒熱氣、酥皮閃一下
      fx("steam", x=16, y=3, n=2, gap=10, rise=4), fx("sparkle", pts=[(7, 7, 6), (25, 8, 22)], small=True, c="W"))
    a("gg_cat", breathe(19, ops=[8]), blink([20], at=(20, 21, 22, 23), hide=[18, 19]),  # 舊書店的貓：肚子慢慢起伏、睜開的那隻眼睛左右瞄、瞇一下、耳朵抖一下、尾巴甩
      move([20], rep((0, 0), 4) + rep((-1, 0), 4) + rep((0, 0), 4) + rep((1, 0), 4) + rep((0, 0), 16)),
      wag([12], (13, 9), poses=rep(0, 26) + [-14, -14, 0, 0, 0, 0]), wag([7], (26, 15), deg=10, period=16, phase=4),
      fx("zzz", x=19, y=5, period=32, life=10, t0=24, rise=4))
    a("gg_grad", breathe(24, still=[0, 1], lag=[7, 10, 13, 14]), blink(),  # 畢業滷蛋：跟滷蛋衛兵一樣呼吸、眨眼、矛尖閃光，帽穗左右晃、證書反光
      sway([13, 14], 5, k=0.15, period=16, phase=4, down=True), fx("sparkle", pts=[(27, 3, 10)], small=True, c="W"),
      fx("glint", rect=(17, 26, 25, 28), at=22, span=4))
    TAPDRIP = rep((0, 0), 10) + [(0, 1), (0, 2), (0, 4), (0, 6)] + rep((0, 6), 6) + rep((0, -2), 4) + rep((0, -1), 4) + rep((0, 0), 4)
    a("gg_tap", pulse([0], 15, 4, rep((1, 1), 14) + rep((0.8, 1), 2) + rep((0.55, 1), 2) + rep((0.8, 1), 2) + rep((1, 1), 12)),  # 老水龍頭：水滴滴下去濺一下、把手轉一下、水滴再慢慢冒出來、黃銅掃過一道光
      move([8], TAPDRIP), show([8], ev(lambda f: f < 14 or f >= 20)),
      fx("glint", rect=(3, 3, 27, 22), at=24, span=8), fx("sparkle", pts=[(23, 30, 14)], small=True, c="blue2"))
    a("fd_books", detach([32, 34]), sway([31, 32, 33, 34, 16, 17], 0, k=0.13, period=16, phase=4, down=True),  # 舊書店：吊燈輕輕晃、茶冒熱氣、書背掃過一道光、燈下飄著灰塵
      fx("steam", x=26, y=18, n=1, rise=4), fx("glint", rect=(1, 3, 15, 11), at=6, span=6), fx("glint", rect=(1, 15, 20, 23), at=20, span=6),
      fx("sparkle", pts=[(20, 11, 12), (24, 10, 26)], small=True, c="yellow2"))

    # ---- 明星夜市戰役：景美夜市篇 ----
    TWICE = [(0, -1), (0, -1), (0, 0), (0, 0), (0, -1), (0, -1), (0, 0), (0, 0)]   # 往上頂兩下，每一下停兩格
    a("jm_bean", breathe(21, ops=[5, 6, 7, 8]), blink(),  # 豆花小老闆：頭上的汗珠滑下來、端碗的手抖兩下、豆花反光
      move([14], rep((0, 0), 16) + [(0, 1), (0, 1), (0, 2), (0, 2), (0, 3), (0, 4)] + rep((0, 0), 10)), show([14], ev(lambda f: 4 <= f < 22)),
      move([0, 15, 17, 18, 22], rep((0, 0), 24) + TWICE),
      fx("sparkle", pts=[(24, 14, 8)], small=True, c="W"))
    a("jm_bbq", breathe(21, ops=[8, 9, 10, 11]), blink(), wag([0, 1, 4], (27, 22), poses=[0, 0, -8, -8, -14, -14, -8, -8]),  # 炭烤頭家：扇子一直搧、汗珠滴下來、炭火一閃一閃、肉串冒煙、火星往上竄
      move([21], rep((0, 0), 8) + [(0, 1), (0, 1), (0, 2), (0, 3), (0, 4), (0, 5)] + rep((0, 0), 2)), show([21], ev(lambda f: f % 16 < 14)),
      show([29], ev(lambda f: f % 8 < 4)), show([30], ev(lambda f: f % 8 >= 2)),
      fx("steam", x=10, y=21, n=2, gap=10, rise=5), fx("ember", rect=(1, 21, 19, 28), n=4))
    CHOP = rep(0, 16) + [-12, -12, 0, 0, -12, -12, 0, 0] + rep(0, 8)
    a("jm_goose", breathe(21, ops=[9, 10, 11, 12, 15]), blink(hide=[18]), wag([0, 1], (28, 21), poses=CHOP),  # 鵝肉老闆娘：菜刀剁兩下、刀面反光、鵝肉冒煙、耳環閃一下
      move([39], RISE), fx("steam", x=5, y=23, n=1, rise=3),
      fx("glint", rect=(24, 2, 31, 11), at=4, span=5), fx("sparkle", pts=[(6, 18, 12)], small=True))
    a("jm_bunlady", breathe(21, ops=[8, 9, 10, 11, 12]), blink(), wave([10, 11], 5, sign=-1),  # 生煎包阿姨：頭巾的結飄、把鍋蓋掀高一下、鍋裡的生煎包輪流跳、冒蒸氣
      move([0, 1, 2, 34, 35], rep((0, 0), 16) + rep((0, -1), 8) + rep((0, 0), 8)),
      move([21], UP8), move([25], UP8, phase=4), move([29], UP8, phase=2),
      fx("steam", x=9, y=22, n=3, gap=6, rise=4), fx("glint", rect=(18, 4, 31, 12), at=10, span=6))
    a("jm_hermit", breathe(21, ops=[5, 6, 7, 14, 18], lag=[14, 18]), sway([7], 20, k=0.06, period=16, down=True),  # 仙跡岩的仙仔：鬍子尾巴輕輕擺、鬍子抖兩下偷笑、木杖在地上點兩下、斗笠閃一下
      move([9], rep((0, 0), 8) + TWICE + rep((0, 0), 16)), move([0, 1, 21], rep((0, 0), 24) + TWICE),
      fx("sparkle", pts=[(9, 4, 4)], small=True, c="W"))
    a("jm_wheel", breathe(21, ops=[4, 5, 6, 7, 8, 12, 13], period=8), blink(hide=[16]),  # 車輪餅少東：跟著節拍點頭、把車輪餅往上拋一下、車輪餅冒熱氣
      move([21], rep((0, 0), 18) + [(0, -1), (0, -2), (0, -2), (0, -1)] + rep((0, 0), 10)),
      move([30], rep((0, 0), 16) + rep((0, -1), 2) + rep((0, 0), 14)),
      fx("steam", x=24, y=2, n=2, gap=5, rise=3), fx("sparkle", pts=[(20, 3, 23)], small=True, c="W"))
    a("jm_grandpa", breathe(20, ops=[16, 17, 18, 19]),  # 米粉湯阿公：挑一下白眉毛、把湯杓舉高一下、掛在杓邊的米粉晃、鍋裡的米粉浮浮沉沉、湯鍋一直冒煙、湯杓和圍裙反光
      move([23], rep((0, 0), 26) + rep((0, -1), 4) + rep((0, 0), 2)),
      move([0, 1, 2, 3, 6, 7, 39], rep((0, 0), 10) + rep((0, -1), 2) + rep((0, -2), 6) + rep((0, -1), 2) + rep((0, 0), 12)),
      sway([6, 7], 6, k=0.2, period=16, down=True), move([36], UP8),
      fx("steam", x=24, y=22, n=3, gap=5, rise=7), fx("glint", rect=(20, 4, 31, 10), at=4, span=6),
      fx("glint", rect=(5, 23, 21, 31), at=22, span=8), fx("sparkle", pts=[(30, 2, 20), (3, 24, 30)], small=True, c="W"))
    a("jm_dad", breathe(20, ops=[12, 13, 14, 15]), blink(),  # 米粉湯阿爸：撈網抖兩下把油瀝掉、最上面那塊炸物跳一下、油滴下來、炸物冒熱氣
      move([0, 1, 2, 3, 4, 26], rep((0, 0), 16) + TWICE + rep((0, 0), 8)),
      move([3], rep((0, 0), 20) + [(0, -1), (0, -2), (0, -2), (0, -1)] + rep((0, 0), 8)),
      fx("drop", x=25, y=13, c="yellow1", period=16, life=6, rise=-5, t0=4), fx("steam", x=26, y=2, n=2, gap=5, rise=3))
    a("jm_girl", breathe(20, ops=[0, 7, 8, 9, 10, 11]), blink(hide=[16]), sway([0], 6, k=0.14, period=8, down=True),  # 米粉湯孫女：馬尾甩、一邊吆喝一邊把碗一下一下舉高、碗冒熱氣
      move([21, 23, 25, 27, 28], rep((0, 0), 4) + rep((0, -1), 4)),
      pulse([18], 13, 17, rep((1, 1), 6) + rep((1, 0.5), 2)),
      fx("steam", x=26, y=1, n=2, gap=5, rise=2), fx("sparkle", pts=[(19, 3, 10)], small=True, c="W"))
    a("jm_bao", breathe(21, ops=[2, 5], wide=True), blink(hide=[14]),  # 生煎包：軟軟地呼吸、冒熱氣、底下的冰花滋滋閃
      fx("steam", x=16, y=3, n=2, gap=10, rise=4), fx("sparkle", pts=[(4, 24, 6), (28, 25, 22), (15, 28, 14)], small=True, c="yellow2"))
    a("jm_skewer", move([0, 14, 15, 16, 17, 18], UP16), blink(), flame([10, 11]),  # 炭烤雞腿串：整串在火上一上一下、火舌在舔、醬汁反光、火星往上竄
      show([25], ev(lambda f: f % 8 < 4)), fx("ember", rect=(7, 12, 24, 20), n=5),
      fx("glint", rect=(2, 2, 30, 19), at=8, span=8))
    a("jm_hiker", breathe(26, still=[32, 33], lag=[27]), blink(), wave([23], 21), sway([0, 1], 30, k=0.08, period=16),  # 登山烤玉米：跟烤玉米戰士一樣呼吸、眨眼、頭巾飄、葉子搖，木杖點兩下、斗笠閃一下
      move([32, 33], rep((0, 0), 24) + TWICE), fx("sparkle", pts=[(12, 3, 10)], small=True, c="W"))
    a("jm_flume", move([6], [(f // 2, 0) for f in range(16)]), move([15], [(0, 0), (0, 1), (0, 2), (0, 3)]),  # 景美的老水梘：槽裡的水一直往前流、水柱往下沖、水花濺起來
      show([18], ev(lambda f: f % 4 < 2)), move([19], [(0, 0), (0, -1), (-1, -2), (-1, -2), (-1, -1), (0, 0), (0, 0), (0, 0)]),
      show([19], ev(lambda f: f % 8 < 6)), fx("sparkle", pts=[(23, 30, 3), (31, 27, 19)], small=True, c="W"))
    a("fd_twobowl", move([23], RISE), move([24], RISE, phase=4), move([10], UP16), move([19], UP16, phase=8),  # 兩種湯頭：兩碗豆花輪流晃一下、花生和紅豆浮浮沉沉、熱氣一直冒、碗身輪流掃過一道光
      move([12], UP8, phase=2), move([21], UP8, phase=6),
      fx("glint", rect=(1, 16, 14, 24), at=6, span=6), fx("glint", rect=(17, 16, 30, 24), at=22, span=6))
    a("fd_smokehouse", sway([5], 4, k=0.15, period=16, down=True),  # 煙燻爐：爐門裡的火一明一暗、鐵鉤輕輕晃、煙囪的煙往上飄、火星從爐門竄出來、爐頂掃過一道光
      pulse([15], 15, 21, rep((1, 1), 2) + rep((1.3, 1.3), 2) + rep((1, 1), 2) + rep((0.7, 0.7), 2)),
      move([20], [(0, 0), (0, 0), (1, 0), (1, 0), (1, -1), (1, -1), (0, -1), (0, -1)]),
      fx("ember", rect=(11, 11, 19, 17), n=2), fx("glint", rect=(7, 7, 23, 12), at=12, span=6))

    # ---- 明星夜市戰役：新店碧潭篇 ----
    RIPPLE = rep((0, 0), 4) + rep((1, 0), 4)                                        # 水紋：每半秒往旁邊挪一格再挪回來
    a("bt_duck", breathe(21, ops=[7, 8, 9, 10, 11, 12, 13, 16, 22]), blink(), wave([7, 8], 5, sign=-1),  # 鴨肉羹頭家：頭巾的結飄、挑一下眉、扛在肩上的湯杓不耐煩地敲兩下、羹湯冒熱氣、鴨肉絲浮浮沉沉、杓面反光
      move([17], rep((0, 0), 26) + rep((0, -1), 4) + rep((0, 0), 2)),
      wag([0, 1], (21, 26), poses=rep(0, 12) + [-5, -5, 0, 0, -5, -5, 0, 0] + rep(0, 12)),
      move([27], UP16), move([29], UP16, phase=8),
      fx("steam", x=7, y=22, n=2, gap=6, rise=4), fx("glint", rect=(23, 3, 31, 10), at=4, span=5))
    a("bt_auntie", breathe(21, ops=[5, 6, 10]), blink(hide=[13]),  # 油飯阿姨：嘴巴講個不停、把碗往前遞兩下、黃蘿蔔跳一下、油飯冒熱氣、耳環閃一下
      pulse([15], 13, 17, rep((1, 1), 5) + rep((1, 0.5), 3)),
      move([18, 21, 23, 25, 26], rep((0, 0), 8) + TWICE + rep((0, 0), 16)),
      move([21], rep((0, 0), 22) + [(0, -1), (0, -2), (0, -2), (0, -1)] + rep((0, 0), 6)),
      fx("steam", x=26, y=9, n=2, gap=5, rise=4), fx("sparkle", pts=[(5, 18, 4), (21, 18, 20)], small=True))
    TOSSCOIN = rep((0, 5), 10) + [(0, 3), (0, 1), (0, -1), (0, -2), (0, -3), (0, -3), (0, -2), (0, -1), (0, 1), (0, 3)] + rep((0, 6), 2) + rep((0, 5), 10)   # 銅板：躺在手心、往上拋、落回手心
    a("bt_toll", breathe(21, ops=[8, 9, 10, 11, 12, 13, 17, 23]), blink(at=(18, 19)),  # 吊橋收費阿伯：八字鬍抖兩下、把手心的銅板往上拋再接住、接住時手沉一下、銅板閃一下、帽簷反光
      move([23], rep((0, 0), 2) + TWICE + rep((0, 0), 22)),
      move([29], TOSSCOIN), move([26, 27], rep((0, 0), 20) + rep((0, 1), 2) + rep((0, 0), 10)),
      fx("sparkle", pts=[(29, 11, 13)], small=True), fx("glint", rect=(5, 8, 21, 11), at=26, span=5))
    a("bt_swan", breathe(21, ops=[10, 11, 12, 13, 15, 16], period=8),  # 天鵝船船東：笑得頭一點一點、大拇指往上頂兩下還閃一下、天鵝探頭啄兩下他的帽子、帽簷反光
      move([23, 24, 25], rep((0, 0), 16) + TWICE + rep((0, 0), 8)),
      wag([0, 1, 2], (30, 31), poses=rep(0, 4) + [-3, -3, 0, 0, -3, -3] + rep(0, 22)),
      fx("sparkle", pts=[(26, 18, 18)], small=True), fx("glint", rect=(2, 8, 21, 11), at=26, span=6))
    JET = rep((1, 0.5), 10) + [(1, 0.65), (1, 0.8), (1, 0.9)] + rep((1, 1), 15) + [(1, 0.9), (1, 0.75), (1, 0.6), (1, 0.5)]        # 右邊的水柱：矮矮的、拉桿一推衝到最高、再落回去
    a("bt_fountain", breathe(21, ops=[4, 9, 10, 11, 16, 17]), blink(),  # 水舞技師：把拉桿往上一推、右邊的水柱衝到最高、左邊的水柱跟著節拍高高低低、水珠濺開、控制箱的燈輪流亮
      pulse([1], 25, 20, JET), show([3], ev(lambda f: 13 <= f < 28 and f % 4 < 2)),
      pulse([0], 1, 25, rep((1, 1), 2) + rep((1, 0.86), 2) + rep((1, 0.72), 2) + rep((1, 0.86), 2)), show([2], ev(lambda f: f % 8 < 2)),
      move([25, 26], rep((0, 2), 10) + [(0, 1)] + rep((0, 0), 17) + [(0, 1)] + rep((0, 2), 3)),
      show([31], ev(lambda f: f % 8 < 4)), show([32], ev(lambda f: f % 8 >= 4)), show([30], ev(lambda f: 12 <= f < 28)),
      fx("sparkle", pts=[(25, 1, 14)], small=True, c="W"))
    a("bt_poet", breathe(20, ops=[9, 10, 11, 12, 13, 14]), blink(at=(19, 20)),  # 步道上的詩人：手指往嘴前再靠一下、眼鏡反光、圍巾的尾巴輕輕擺、把筆記本舉起來看一眼、想到一句好的
      move([27, 28], rep((0, 0), 2) + rep((0, -1), 6) + rep((0, 0), 24)),
      sway([6, 8], 25, k=0.2, period=16, down=True),
      move([0, 1, 24, 25], rep((0, 0), 20) + rep((0, -1), 8) + rep((0, 0), 4)),
      fx("glint", rect=(7, 11, 18, 15), at=10, span=5), fx("sparkle", pts=[(27, 10, 22)], small=True, c="W"))
    ROW = rep(0, 4) + [-2, -2, -4, -4, -4, -4, -2, -2] + rep(0, 4) + [-2, -2, -4, -4, -4, -4, -2, -2] + rep(0, 4)
    a("bt_ferryman", bob(period=32, still=[4]), breathe(21, ops=[7, 8, 9, 18, 22], lag=[18, 22]), blink([12], hide=[11]),  # 擺渡人：整艘船跟著水慢慢浮沉、兩手一下一下搖著槳、潭水的波紋一直流、槳邊濺起水花、斗笠閃一下
      wag([27, 28, 30, 31, 32], (24, 25), poses=ROW),
      move([5], RIPPLE), show([6], ev(lambda f: f % 16 in (6, 7, 8, 9, 10))),
      fx("sparkle", pts=[(6, 4, 14)], small=True, c="W"), fx("sparkle", pts=[(13, 31, 2), (29, 30, 18)], small=True, c="W"))
    a("bt_rice", breathe(17, ops=[0, 5, 7], wide=True), blink(hide=[9]),  # 光明街油飯：軟軟地呼吸、黃蘿蔔跳一下、香菜晃、冒熱氣、油亮亮地閃
      move([5], rep((0, 0), 26) + [(0, -1), (0, -2), (0, -2), (0, -1)] + rep((0, 0), 2)),
      sway([7], 7, k=0.25, period=16, phase=4),
      fx("steam", x=15, y=2, n=2, gap=12, rise=3), fx("sparkle", pts=[(8, 10, 6), (24, 13, 22)], small=True, c="W"))
    a("bt_boat", bob(ops=[1, 3, 4, 7, 8, 9], period=16), blink(),  # 天鵝船：在水上輕輕浮沉、歪一下頭、尾巴翹兩下、水紋流過去、冒一顆愛心
      wag([8, 9], (9, 11), poses=rep(0, 10) + rep(-8, 6) + rep(0, 16)),
      wag([3], (25, 19), poses=rep(0, 24) + [-10, -10, 0, 0, -10, -10, 0, 0]),
      move([12], RIPPLE), show([13], ev(lambda f: f % 8 < 5)),
      fx("heart", x=14, y=4, period=32, life=10, rise=4, t0=12))
    a("bt_rower", breathe(19, still=[0, 1, 2, 3, 4, 22, 23]), sway([1, 2], 18, k=0.14, period=16, down=True),  # 碧潭划船魷魚：跟烤魷魚船長一樣呼吸、觸手擺、眨眼，木槳划兩下、斗笠閃一下
      sway([3, 4], 18, k=0.14, period=16, phase=8, down=True), blink([11], hide=[12]),
      wag([22, 23], (29, 30), poses=rep(0, 20) + [-2, -4, -2, 0, -2, -4, -2, 0] + rep(0, 4)),
      fx("steam", x=4, y=8, n=1), fx("sparkle", pts=[(12, 3, 10)], small=True, c="W"))
    a("bt_bridge", move([18], RIPPLE), show([19], ev(lambda f: f % 8 < 6)),  # 碧潭吊橋：潭水的波紋流過去、月亮的倒影一閃一閃、橋上的燈一明一暗、星星輪流眨眼、水面閃兩下
      show([15], ev(lambda f: f % 16 < 12)),
      fx("sparkle", pts=[(20, 5, 2), (6, 12, 12), (25, 11, 20), (11, 5, 26)], small=True, c="W"),
      fx("sparkle", pts=[(21, 24, 8), (9, 24, 24)], small=True, c="W"))

    # ---- 明星夜市戰役：桃園夜市篇 ----
    DIP = [(0, 1), (0, 1), (0, 0), (0, 0), (0, 1), (0, 1), (0, 0), (0, 0)]            # 往下頓兩下，每一下停兩格
    a("ty_rider", breathe(21, ops=[12, 14], period=8), blink(hide=[21]),  # 外送騎士：跟著引擎一顛一顛、背後的保溫箱慢半拍跟著跳、催兩下油門、後照鏡抖一下還閃一下、鏡片反光
      move([0], rep((0, 0), 2) + rep((0, -1), 4) + rep((0, 0), 2)),
      move([4, 5], rep((0, 0), 6) + rep((0, -1), 2)),
      move([29], rep((0, 0), 20) + DIP + rep((0, 0), 4)),
      fx("glint", rect=(8, 6, 25, 8), at=6, span=5), fx("sparkle", pts=[(28, 16, 14)], small=True, c="W"))
    a("ty_sister", breathe(21, ops=[6, 7, 8, 9]), blink(),  # 蝦餅阿姊：把夾著的蝦餅頓兩下瀝油、滴下一滴油、油鍋裡的兩片蝦餅浮浮沉沉、油泡往上冒、鍋子冒熱氣、蝦餅閃一下
      move([26, 27, 28, 34], rep((0, 0), 16) + DIP + rep((0, 0), 8)),
      move([21], UP8), move([22], UP8, phase=4),
      fx("drop", x=26, y=15, c="yellow1", period=32, life=6, rise=-5, t0=19),
      fx("bubble", rect=(2, 27, 16, 29), n=3, period=8, life=5, c="W"),
      fx("steam", x=9, y=25, n=2, gap=8, rise=4), fx("sparkle", pts=[(22, 9, 26)], small=True, c="W"))
    a("ty_guotie", breathe(21, ops=[8, 9, 10, 11, 12]), blink(at=(20, 21)),  # 鍋貼師傅：煎鏟敲兩下、鍋貼像被點名一樣一顆接一顆跳一下、眉毛往下壓一下、鐵板冒熱氣、鏟面反光
      wag([0, 1, 2], (27, 22), poses=rep(0, 6) + [-8, -8, 0, 0, -8, -8, 0, 0] + rep(0, 18)),
      *[move([22 + 4 * i], rep((0, 0), 14 + 2 * i) + rep((0, -1), 2) + rep((0, 0), 16 - 2 * i)) for i in range(5)],
      move([15], rep((0, 0), 25) + rep((0, 1), 3) + rep((0, 0), 4)),
      fx("steam", x=10, y=23, n=3, gap=7, rise=4), fx("glint", rect=(23, 2, 31, 10), at=1, span=5))
    a("ty_granny", breathe(21, ops=[13, 14, 15, 16, 17, 18, 19, 21]),  # 甜湯阿婆：笑著點頭、把湯杓舉高一下、杓邊滴下一滴芋頭湯、碗裡的芋頭和米粒浮浮沉沉、碗冒熱氣、湯杓反光、髮簪和耳環閃一下
      move([0, 1, 2, 3, 37], rep((0, 0), 8) + rep((0, -1), 2) + rep((0, -2), 8) + rep((0, -1), 2) + rep((0, 0), 12)),
      move([7], rep((0, 0), 20) + [(0, 1), (0, 1), (0, 3), (0, 3), (0, 6), (0, 6), (0, 9), (0, 9)] + rep((0, 0), 4)), show([7], ev(lambda f: 20 <= f < 28)),
      move([31], UP16), move([33], UP16, phase=8),
      fx("steam", x=10, y=24, n=2, gap=8, rise=4), fx("glint", rect=(21, 5, 31, 10), at=12, span=5),
      fx("sparkle", pts=[(17, 1, 4), (21, 17, 14)], small=True, c="W"))
    a("ty_ding", breathe(19, ops=[0, 1, 5, 6, 7, 8, 9]), blink(), wave([0, 1], 22),  # 鼎邊趖老師傅：毛巾的結飄、拿杓子的手一沉一沉地淋、米漿一直往下流、鼎裡的料浮浮沉沉、大鼎冒熱氣、鼎邊那圈米漿反光
      move([18, 29, 30, 33], UP16),
      move([27], UP16), move([28], UP16, phase=8), move([26], UP8, phase=2),
      fx("drop", x=19, y=20, c="white0", period=4, life=4, rise=-4),
      fx("steam", x=5, y=23, n=1, rise=7), fx("steam", x=12, y=24, n=1, rise=4, phase=8),
      fx("glint", rect=(3, 25, 29, 28), at=20, span=8))
    a("ty_temple", breathe(21, ops=[14, 15, 16, 17, 18]), blink(at=(10, 11)),  # 大廟的廟公：背後的紅燈籠輕輕晃、八字鬍抖兩下、把手上的筊往上舉兩下、筊閃一下、老花眼鏡反光、一縷香煙往上飄
      sway([0, 1, 2, 3, 6], 0, k=0.1, period=16, down=True),
      move([33, 34, 36, 38], rep((0, 0), 18) + TWICE + rep((0, 0), 6)),
      move([30], rep((0, 0), 4) + [(0, -1), (0, -1), (0, 0), (0, 0), (0, -1), (0, -1)] + rep((0, 0), 22)),
      fx("glint", rect=(9, 14, 19, 16), at=8, span=4), fx("sparkle", pts=[(24, 14, 27), (30, 15, 29)], small=True, c="W"),
      fx("steam", x=2, y=24, n=1, rise=8, c="white1"))
    a("ty_chief", breathe(23, ops=[18, 19, 20, 21, 22, 23, 24]), blink(),  # 夜市會長：背後那串小燈泡輪流亮、輕輕晃，挑一下眉，手電筒左右照一圈、亮兩下，胸前的哨子跟著晃、徽章閃一下、背心的反光條掃過一道光
      move([1, 5], UP16), move([3, 7], UP16, phase=8),
      fx("sparkle", pts=[(1, 2, 0), (5, 4, 4), (25, 4, 8), (29, 3, 12)], small=True, every=16),
      move([27], rep((0, 0), 26) + rep((0, -1), 4) + rep((0, 0), 2)),
      sway([15, 16], 25, k=0.2, period=16, down=True),
      move([34, 35, 39], rep((0, 0), 2) + rep((-1, 0), 6) + rep((0, 0), 8) + rep((1, 0), 6) + rep((0, 0), 10)),
      show([37], ev(lambda f: f % 8 < 6)),
      fx("sparkle", pts=[(25, 24, 10), (25, 24, 24)]),
      fx("sparkle", pts=[(6, 26, 18)], small=True, c="W"), fx("glint", rect=(1, 30, 29, 30), at=28, span=4))
    a("ty_shrimpcake", breathe(27, ops=[0, 4, 13], wide=True), blink(hide=[15]),  # 煎蝦餅：軟軟地呼吸、頂上的蝦子跳一下、蝦鬚抖兩下、冒熱氣、酥脆的邊和檸檬角各閃一下
      move([4, 13], rep((0, 0), 24) + [(0, -1), (0, -2), (0, -2), (0, -1)] + rep((0, 0), 4)),
      move([13], rep((0, 0), 8) + TWICE + rep((0, 0), 16)),
      fx("steam", x=15, y=5, n=2, gap=14, rise=3), fx("sparkle", pts=[(5, 23, 6), (22, 27, 18)], small=True, c="W"),
      fx("sparkle", pts=[(28, 27, 12)], small=True, c="W"))
    a("ty_scooter", bob(ops=[5, 6, 7, 10, 12, 16, 17, 18, 20, 21, 22], period=8, lag=[12]), blink(at=(8, 9)),  # 外送機車：車身一顛一顛、保溫箱慢半拍跟著跳、輪子一直轉、後面的風一道一道往後飛、排氣管噗噗冒煙、大燈閃兩下
      move([0], [(0, 0), (1, 0), (2, 0), (3, 0)]),
      show([4], ev(lambda f: f % 4 < 2)),
      move([28], [(0, 0), (0, 0), (1, -1), (1, -1), (2, -1), (2, -2), (2, -2), (2, -2)]), show([28], ev(lambda f: f % 8 < 6)),
      fx("sparkle", pts=[(6, 11, 4), (6, 11, 20)], small=True, c="W"))
    a("ty_lace", breathe(16, ops=[4, 5]), breathe(25, ops=[16, 17], phase=8), blink([7], at=(10, 11)), blink([19], at=(25, 26)),  # 冰花鍋貼兄弟：跟鍋貼兄弟一樣呼吸、眨眼、冒熱氣，底下的冰花滋滋地閃
      fx("steam", x=10, y=6, n=1), fx("steam", x=25, y=15, n=1, phase=8),
      fx("sparkle", pts=[(1, 19, 4), (21, 20, 14), (30, 29, 20), (10, 30, 28)], small=True, c="W"))
    a("ty_roof", sway([0, 1, 3, 6], 19, k=0.12, period=16, down=True), sway([7, 8, 10, 13], 19, k=0.12, period=16, phase=4, down=True),  # 大廟的屋頂：兩盞燈籠一前一後輕輕晃、屋脊的寶珠閃一下、屋瓦掃過一道光、燕尾的尖端各閃一下
      fx("sparkle", pts=[(15, 5, 6)]), fx("glint", rect=(2, 10, 29, 16), at=18, span=8),
      fx("sparkle", pts=[(3, 3, 22), (28, 3, 26)], small=True, c="W"))
    a("fd_sweetsoup", move([30], RISE), move([31], RISE, phase=4), move([17], UP16), move([25], UP16, phase=8),  # 甜湯鍋：兩鍋輪流冒熱氣、芋頭塊和米粒浮浮沉沉、掛在鍋邊的湯杓晃一下、燈泡閃一下、鍋身輪流掃過一道光
      move([18], UP8, phase=2), move([26], UP8, phase=6),
      wag([27, 28, 29], (6, 12), poses=rep(0, 8) + [4, 4, 8, 8, 4, 4] + rep(0, 18)),
      show([6], ev(lambda f: f not in (9, 10, 24, 25))),
      fx("glint", rect=(1, 16, 14, 25), at=6, span=6), fx("glint", rect=(17, 16, 30, 25), at=22, span=6),
      fx("sparkle", pts=[(15, 3, 14)], small=True))
    a("fd_bigpot", flame([2], period=16, seed=1), flame([3], period=16, seed=4), move([17], RISE), move([18], RISE, phase=4),  # 大鼎：灶口的火舌在舔、火星往上竄、湯裡的料浮浮沉沉、湯面冒泡、熱氣一直冒、鼎邊那圈米漿掃過一道光
      move([13], UP16), move([14], UP16, phase=8), move([12], UP8, phase=2), move([15], UP8, phase=6),
      fx("bubble", rect=(8, 15, 24, 23), n=3, period=16, life=6, c="milk2"),
      fx("ember", rect=(0, 20, 3, 28), n=2, seed=2), fx("ember", rect=(28, 20, 31, 28), n=2, seed=9),
      fx("glint", rect=(2, 6, 29, 17), at=10, span=8))
    a("fd_poe", show([12], ev(lambda f: f % 8 < 5)), show([14], ev(lambda f: (f + 3) % 8 < 5)), show([16], ev(lambda f: (f + 6) % 8 < 5)),  # 擲筊：三炷香的火頭輪流亮、細細的煙往上飄、圓面朝上的那片筊落地後晃兩下、香爐和桌巾各掃過一道光、兩片筊各閃一下
      wag([28], (22, 25), poses=rep(0, 14) + [5, 5, 0, -5, -5, 0, 3, 3, 0, -3, -3] + rep(0, 7)),
      fx("steam", x=16, y=2, n=3, gap=2, rise=3, c="white1"),
      fx("glint", rect=(9, 7, 22, 12), at=4, span=5), fx("glint", rect=(0, 12, 31, 18), at=22, span=8),
      fx("sparkle", pts=[(20, 23, 6), (6, 25, 28)], small=True, c="W"))

    # ---- 明星夜市戰役：中壢夜市篇 ----
    DOWN8 = rep((0, 0), 4) + rep((0, 1), 4)                                           # 每 8 格：停 4 格、沉 4 格
    a("zl_qq", breathe(21, ops=[0, 12, 13, 14, 15]), blink(hide=[21]),  # 地瓜球小哥：把撈網往上顛兩下瀝油、最上面那顆地瓜球跟著彈起來、油鍋裡的地瓜球浮浮沉沉、油泡往上冒、鍋子冒熱氣、紙袋裡的地瓜球跳一下
      move([1, 2, 4, 5, 6, 7, 26], rep((0, 0), 12) + TWICE + rep((0, 0), 12)),
      move([4], rep((0, 0), 12) + rep((0, -1), 6) + rep((0, 0), 14)),
      move([31], UP8), move([34], UP8, phase=4), move([37], DOWN8, phase=2),
      fx("bubble", rect=(1, 28, 14, 30), n=3, period=8, life=5, c="W"),
      fx("steam", x=8, y=25, n=2, gap=8, rise=4),
      move([41], rep((0, 0), 24) + [(0, -1), (0, -1), (0, -2), (0, -2), (0, -1), (0, -1)] + rep((0, 0), 2)),
      fx("sparkle", pts=[(5, 3, 22), (29, 17, 2)], small=True, c="W"))
    a("zl_leicha", breathe(21, ops=[5, 6, 7, 8, 9], period=32), blink([13], hide=[12], at=(20, 21)),  # 擂茶阿伯：慢慢地點頭、兩隻手握著擂棍一圈一圈地擂、茶面的紋路跟著轉、花生和芝麻浮浮沉沉、慢慢眨一下眼
      wag([25, 26, 28, 29], (26, 5), deg=3, period=16),
      move([22], RIPPLE), move([23], UP16), move([24], UP16, phase=8),
      fx("sparkle", pts=[(16, 26, 6), (27, 27, 22)], small=True, c="W"))
    a("zl_film", breathe(21, ops=[5, 6, 7, 8, 9]), blink([16, 20], at=(18, 19)),  # 放映師阿伯：兩個片盤一直轉、那道光一閃一閃、光裡飄著灰塵、八字鬍抖兩下、放映機的小紅燈一明一暗、眼鏡反光
      show([31, 32], ev(lambda f: f % 4 < 2)), show([37, 38], ev(lambda f: (f + 1) % 4 < 2)),
      pulse([47], 17, 26, rep((1, 1), 5) + rep((1, 0.8), 2) + rep((1, 1), 1)),
      move([22], rep((0, 0), 24) + DIP),
      show([43], ev(lambda f: f % 16 < 10)),
      fx("sparkle", pts=[(4, 26, 2), (12, 27, 12), (8, 25, 22), (2, 29, 28)], small=True, c="W"),
      fx("glint", rect=(6, 13, 16, 17), at=10, span=5))
    a("zl_beef", breathe(21, ops=[12, 13, 14, 15], period=8),  # 牛肉麵老闆：笑得頭一點一點、嘴巴一開一合、把大湯杓往上舉兩下、杓邊滴下一滴紅燒湯、碗裡的牛肉晃、碗上那縷熱氣一直往上飄、湯杓反光
      pulse([20], 15, 16, rep((1, 1), 5) + rep((1, 0.67), 3)),
      move([0, 1, 2, 3, 25], rep((0, 0), 16) + TWICE + rep((0, 0), 8)),
      move([35], UP16), move([36], UP16, phase=8),
      fx("drop", x=1, y=11, c="sausage1", period=32, life=6, rise=-5, t0=26),
      move([41], RISE), show([41], ev(lambda f: f % 8 < 6)),
      fx("steam", x=23, y=17, n=1, rise=4, phase=4), fx("glint", rect=(0, 5, 7, 10), at=4, span=5),
      fx("sparkle", pts=[(24, 22, 12)], small=True, c="W"))
    a("zl_mama", breathe(21, ops=[0, 15, 22], period=8),  # 眷村媽媽：笑得頭一點一點、嘴巴一開一合、把大餅往上舉兩下給你看、餅上的芝麻閃、耳環閃一下、碎花圍裙掃過一道光
      pulse([25], 9, 15, rep((1, 1), 5) + rep((1, 0.75), 3)),
      move([28, 36], rep((0, 0), 10) + TWICE + rep((0, 0), 14)),
      fx("sparkle", pts=[(19, 8, 4), (27, 15, 14), (23, 16, 24)], small=True, c="W"),
      fx("sparkle", pts=[(1, 18, 20)], small=True), fx("glint", rect=(2, 24, 16, 31), at=26, span=6))
    a("zl_sunday", breathe(21, ops=[32, 33, 34, 35, 38]), blink(),  # 雜貨店老闆娘：馬尾輕輕擺、把綁好的包裹往前遞兩下、蝴蝶結閃一下、貨架上的罐子和小包輪流反光、耳環閃一下
      sway([29, 30], 17, k=0.15, period=16, down=True),
      move([44, 46, 47], rep((0, 0), 18) + TWICE + rep((0, 0), 6)),
      fx("glint", rect=(23, 3, 31, 9), at=4, span=5), fx("glint", rect=(24, 13, 31, 18), at=10, span=5),
      fx("glint", rect=(0, 4, 5, 9), at=28, span=4),
      fx("sparkle", pts=[(6, 17, 14), (22, 17, 30)], small=True),
      fx("sparkle", pts=[(25, 22, 24)], small=True, c="W"))
    a("zl_sergeant", breathe(19, ops=[11, 12, 13, 14]), blink(at=(22, 23)),  # 米干老班長：慢慢把大湯杓舉起來、眼睛跟著瞄過去、再放下來，白眉毛挑一下，鍋裡的米干慢慢漂、蔥花和肉末浮浮沉沉、整鍋冒著熱氣，鍋邊那縷熱氣一直往上飄，湯杓反光、哨子閃一下
      move([0, 1, 2, 3, 31, 32], rep((0, 0), 6) + rep((0, -1), 2) + rep((0, -2), 6) + rep((0, -1), 2) + rep((0, 0), 16)),
      move([21], rep((0, 0), 8) + rep((1, 0), 5) + rep((0, 0), 19)),
      move([19, 20], rep((0, 0), 27) + rep((0, -1), 3) + rep((0, 0), 2)),
      move([38], RIPPLE), move([40], UP16), move([41], UP16, phase=8),
      move([42], RISE), show([42], ev(lambda f: f % 8 < 6)),
      fx("steam", x=15, y=25, n=2, gap=10, rise=5),
      fx("glint", rect=(23, 3, 31, 10), at=18, span=5),
      fx("sparkle", pts=[(14, 23, 28)], small=True))
    a("zl_caibao", breathe(24, ops=[4, 5, 6, 7, 8, 9, 10, 11], wide=True), blink(hide=[14]),  # 客家菜包：軟軟地呼吸、眨眼、頂上那縷熱氣一直往上飄、另外再冒一縷、白白的皮閃一下
      move([0], RISE), show([0], ev(lambda f: f % 8 < 6)),
      fx("steam", x=9, y=7, n=1, rise=5, phase=6),
      fx("sparkle", pts=[(8, 14, 10), (24, 17, 26)], small=True, c="W"))
    a("zl_beefnoodle", breathe(27, still=[3]), blink(hide=[21]),  # 加湯牛肉麵：整碗一起呼吸、眨眼，兩縷熱氣輪流往上飄、兩塊牛肉浮浮沉沉、麵條晃、筷子敲兩下、碗邊那滴湯滴下去、湯面的油花閃
      move([0], RISE), show([0], ev(lambda f: f % 8 < 6)), move([1], RISE, phase=4), show([1], ev(lambda f: (f + 4) % 8 < 6)),
      move([11], UP16), move([12], UP16, phase=8), move([10], RIPPLE),
      move([17, 18, 19], rep((0, 0), 20) + TWICE + rep((0, 0), 4)),
      fx("drop", x=4, y=22, c="sausage1", period=32, life=6, rise=-6, t0=12),
      fx("sparkle", pts=[(8, 14, 6), (23, 13, 22)], small=True, c="W"))
    a("zl_wallcat", breathe(22, ops=[7, 8, 9, 10, 11]), blink(), wag([7], (22, 25), deg=14, period=16),  # 眷村牆頭的貓：跟夜市野貓一樣呼吸、眨眼、搖尾巴、抖一下耳朵，旁邊的月亮一閃一閃
      wag([10], (21, 8), poses=rep(0, 26) + [-14, -14, 0, 0, 0, 0]),
      fx("sparkle", pts=[(2, 5, 6), (4, 2, 20)], small=True), fx("glint", rect=(0, 2, 4, 6), at=13, span=4))
    a("zl_gate", show([13], ev(lambda f: f not in (9, 10, 25))),  # 眷村的紅門：門楣上的小燈一明一暗、亮起來的時候閃一下，一對門環晃兩下，灰瓦和紅門各掃過一道光
      fx("sparkle", pts=[(15, 14, 2), (16, 14, 18)]),
      move([9, 11], rep((0, 0), 20) + DIP + rep((0, 0), 4)),
      fx("glint", rect=(3, 6, 28, 12), at=10, span=8), fx("glint", rect=(9, 16, 22, 27), at=26, span=6))

    # ---- 明星夜市戰役：新竹城隍廟篇 ----
    SPIN8 = [0, 45, 90, 135, 180, 225, 270, 315]                                      # 風車轉一圈：每格轉 45 度
    SPIN16 = [d for d in SPIN8 for _i in range(2)]                                    # 慢一點的：每個角度停兩格
    HOP16 = [(0, 0), (0, 0), (0, -2), (0, -2), (0, -4), (0, -4), (0, -5), (0, -5), (0, -5), (0, -5), (0, -4), (0, -4), (0, -2), (0, -2), (0, 0), (0, 0)]   # 彈起來再落下
    JUMP6 = [(0, -1), (0, -1), (0, -2), (0, -2), (0, -1), (0, -1)]
    POUND = [(0, -1), (0, -1), (0, 3), (0, 3), (0, 5), (0, 5), (0, 2), (0, 2)]        # 木槌：先舉高一點、敲下去停一下、收回來
    a("hc_vendor", detach([10]), breathe(21, ops=[1, 4, 9, 10, 11, 13, 14, 15, 19]), blink(hide=[22]),  # 風車小販：兩支紙風車一快一慢地轉、頭髮和圍巾被風吹得一直飄、草帽被風掀起來又被她按回去、眨眼
      wave([1], 21), wave([6], 20, phase=3),
      wag([13, 14, 15], (5, 9), poses=rep(0, 10) + [-4, -4, -7, -7, -7, -7, -4, -4] + rep(0, 14)),
      wag([27], (25, 6), poses=SPIN8), wag([33], (26, 25), poses=SPIN16, phase=3))
    a("hc_meatball", breathe(20, ops=[11, 12, 13, 14, 16, 18]), blink(at=(28, 29)),  # 貢丸師傅：舉著木槌用力敲兩下、敲下去的時候檯子上的貢丸一顆接一顆跳起來、肉團被敲扁、旁邊那顆貢丸一直彈、額頭的汗往下滑
      move([0, 1, 29, 31], rep((0, 0), 6) + POUND + rep((0, 0), 2) + POUND + rep((0, 0), 8)),
      move([36], rep((0, 0), 10) + JUMP6 + rep((0, 0), 4) + JUMP6 + rep((0, 0), 6)),
      move([37], rep((0, 0), 12) + JUMP6 + rep((0, 0), 4) + JUMP6 + rep((0, 0), 4)),
      pulse([38], 20, 27, rep((1, 1), 10) + rep((1.15, 0.7), 4) + rep((1, 1), 6) + rep((1.15, 0.7), 4) + rep((1, 1), 8)),
      move([5], HOP16), show([6], ev(lambda f: 4 <= f % 16 < 12)),
      move([26, 27], rep((0, 0), 18) + rep((0, 1), 4) + rep((0, 2), 4) + rep((0, 3), 4) + rep((0, 0), 2)), show([26, 27], ev(lambda f: 12 <= f < 30)),
      fx("sparkle", pts=[(20, 24, 10), (20, 24, 20)], small=True, c="W"))
    a("hc_runbing", detach([34]), breathe(21, ops=[4, 5, 6]),  # 潤餅阿姨：笑著點頭、把捲好的潤餅往上舉兩下給你看、開口的料閃一下、髮夾閃一下、三碗配料輪流反光、圍裙掃過一道光
      move([16, 19, 24], rep((0, 0), 10) + TWICE + rep((0, 0), 14)),
      fx("sparkle", pts=[(27, 10, 20), (16, 8, 28)], small=True, c="W"),
      fx("glint", rect=(0, 26, 6, 28), at=0, span=4), fx("glint", rect=(8, 26, 14, 28), at=4, span=4), fx("glint", rect=(16, 26, 22, 28), at=8, span=4),
      fx("glint", rect=(5, 24, 19, 31), at=24, span=6))
    a("hc_dryer", breathe(19, ops=[5, 6, 7, 8, 11], period=32), blink(at=(14, 15)),  # 柿餅大叔：慢慢地呼吸、慢慢眨一下眼，肩膀上的毛巾被風吹得輕輕擺，把竹篩往下頓兩下、柿餅掃過一道光、其中兩顆閃一下
      sway([2], 19, k=0.12, period=16, down=True),
      move([(18, 77)], rep((0, 0), 20) + DIP + rep((0, 0), 4)),
      fx("glint", rect=(2, 23, 29, 31), at=4, span=8),
      fx("sparkle", pts=[(10, 25, 14), (20, 28, 30)], small=True, c="W"))
    a("hc_engineer", move([9, 10, 11, 12, 13, 14], rep((0, 0), 8) + rep((0, 1), 6) + rep((0, 2), 8) + rep((0, -1), 2) + rep((0, 0), 8)),  # 加班工程師：站著打瞌睡，頭越垂越低、眼睛閉起來、冒出一個 Z，手上的飲料跟著往下沉，然後猛然驚醒、把飲料提好，眼鏡反光、月亮閃一下
      blink([17, 20], at=tuple(range(12, 22)), hide=[16, 19]),
      fx("zzz", x=20, y=8, period=32, life=9, t0=13, rise=5),
      move([(24, 40)], rep((0, 0), 12) + rep((0, 1), 10) + rep((0, -1), 2) + rep((0, 0), 8)),
      fx("glint", rect=(7, 12, 17, 16), at=26, span=4), fx("sparkle", pts=[(26, 3, 2)], small=True))
    a("hc_glass", blink(at=(26, 27)),  # 玻璃師傅：鼓著腮幫子吹氣、吹管那頭的玻璃泡慢慢脹大又縮回去，背後窯爐的火在跳、火星往上竄，玻璃泡閃一下、護目鏡反光
      pulse([36], 27, 25, rep((0.8, 0.8), 4) + rep((0.9, 0.9), 4) + rep((1, 1), 4) + rep((1.1, 1.1), 8) + rep((1, 1), 4) + rep((0.9, 0.9), 4) + rep((0.8, 0.8), 4)),
      pulse([17], 9, 17, rep((1, 1), 2) + rep((1.14, 1.08), 14) + rep((1, 1), 16)),
      flame([3], period=16, seed=1), flame([4], period=16, seed=4),
      fx("ember", rect=(22, 0, 30, 6), n=2, seed=3),
      fx("sparkle", pts=[(24, 23, 14)], c="W"), fx("glint", rect=(3, 6, 15, 9), at=28, span=4))
    a("hc_mifen", breathe(19, ops=[11, 15, 16, 17, 18, 21, 22, 28]), blink(at=(22, 23)),  # 米粉當家：把手再舉高一點去摸風、眼睛跟著瞄過去，圍巾、髮絲和竹篩邊那一撮米粉絲都被風吹得一直飄，篩子上米粉的紋路晃、竹篩的邊掃過一道光、耳環閃一下
      move([0, 1], rep((0, 0), 4) + rep((0, -1), 12) + rep((0, 0), 16)),
      move([24], rep((0, 0), 6) + rep((-1, 0), 8) + rep((0, 0), 18)),
      wave([12], 19), wave([21, 22], 20, phase=2), wave([34], 21, phase=5),
      move([33], RIPPLE),
      fx("glint", rect=(0, 26, 28, 28), at=14, span=8), fx("sparkle", pts=[(21, 15, 28)], small=True))
    a("hc_gongwan", pulse([2], 16, 26, rep((1.06, 0.9), 2) + rep((0.94, 1.06), 2) + rep((1, 1), 8) + rep((0.94, 1.06), 2) + rep((1, 1), 2)),  # 摔貢丸：一直彈，落地的時候壓扁、彈起來的時候拉長，影子跟著變小變大，落地那一下旁邊冒出兩道線，在最高點眨一下眼
      move([2], HOP16),
      pulse([0], 16, 29, rep((1, 1), 2) + rep((0.85, 1), 2) + rep((0.65, 1), 8) + rep((0.85, 1), 2) + rep((1, 1), 2)),
      show([1], ev(lambda f: f % 16 < 4)), blink(at=(22, 23), hide=[7]))
    a("hc_persimmon", sway([0], 0, k=0.09, period=16, down=True),  # 風乾柿餅：吊在細繩上被風吹得左右輕輕晃、睡得冒出一個 Z、皮上的白霜閃一下
      move([1, 4], rep((1, 0), 4) + rep((0, 0), 4) + rep((-1, 0), 4) + rep((0, 0), 4)),
      fx("zzz", x=25, y=10, period=32, life=12, t0=6, rise=6),
      fx("sparkle", pts=[(9, 15, 12), (22, 16, 26)], small=True, c="W"))
    a("hc_marble", breathe(27, ops=[6, 7, 8]), blink(),  # 玻璃彈珠槍手：跟彈珠汽水槍手一樣呼吸、眨眼、冒泡、把彈珠彈出去再收回來，三顆玻璃彈珠輪流閃一下
      move([0, 5], rep((0, 0), 6) + [(1, -1), (1, -1), (1, -2), (1, -2), (1, -2), (1, -1), (1, -1)] + rep((0, 0), 3)),
      fx("bubble", rect=(10, 14, 19, 23), n=3, a=220, period=16, life=10),
      fx("sparkle", pts=[(24, 4, 0), (1, 25, 20), (25, 24, 26)], small=True, c="W"))
    BREEZE = [(0, 0), (0, 0), (1, 0), (1, 0), (2, 0), (2, 0), (2, 0), (2, 0)]         # 卡背用的：風只挪兩格，不碰到邊
    a("hc_wheel", wag([1], (15, 14), poses=SPIN16),  # 紙風車：一直轉，旁邊三道風輪流吹過去，中間的圓釘閃一下
      move([16], BREEZE), show([16], ev(lambda f: f % 16 < 8)),
      move([17], BREEZE, phase=4), show([17], ev(lambda f: (f + 4) % 16 < 8)),
      move([18], BREEZE, phase=2), show([18], ev(lambda f: (f + 10) % 16 < 8)),
      fx("sparkle", pts=[(15, 14, 6)], small=True, c="W"))
    a("fd_glass", flame([11], period=16, seed=1), flame([12], period=16, seed=4),  # 玻璃工坊：窯爐的火在跳、火星從爐口往上竄、地上的火光一明一暗，花瓶、玻璃球、小貓輪流掃過一道光再閃一下，吹管也反一下光
      show([6], ev(lambda f: f % 8 < 5)),
      fx("ember", rect=(3, 2, 10, 9), n=3, seed=2),
      fx("glint", rect=(16, 8, 20, 19), at=2, span=5), fx("glint", rect=(21, 14, 27, 19), at=12, span=5), fx("glint", rect=(26, 13, 31, 19), at=22, span=5),
      fx("sparkle", pts=[(18, 14, 8), (23, 15, 18), (29, 17, 28)], small=True, c="W"),
      fx("glint", rect=(12, 5, 15, 30), at=26, span=6))

    # ---- 明星夜市戰役：苗栗篇 ----
    DRIFT = rep((0, 0), 6) + rep((1, 0), 5) + rep((2, 0), 10) + rep((1, 0), 5) + rep((0, 0), 6)   # 山霧：慢慢飄出去兩格、停一下、再飄回來
    POP8 = rep((0.4, 0.4), 2) + rep((0.7, 0.7), 2) + rep((1, 1), 4)                              # 火花：從一個小點炸開
    TAP6 = [(0, -1), (0, -1), (0, 2), (0, 2), (0, 0), (0, 0)]                                    # 小木槌：先抬一點、敲下去、收回來
    FLUTTER = [(0, 0), (0, 0), (1, 1), (1, 1), (0, 2), (0, 2), (1, 3), (1, 3)] + rep((0, 0), 8)   # 鞭炮紙屑：左右晃著往下飄（後半段藏起來）
    a("ml_station", breathe(21, ops=[9, 10, 11, 13, 18]), blink(at=(13, 14)),  # 老站長：呼吸、眨眼，把號誌燈再舉高一點、燈裡的光一脹一縮、燈芯閃一下，身後兩縷霧和腳邊那團霧慢慢地飄
      move([28, 29, 30, 34, 36], UP16, phase=4),
      pulse([32], 26, 12, rep((1, 1), 4) + rep((1.2, 1.15), 4) + rep((1, 1), 4) + rep((0.75, 0.8), 4)),
      show([33], ev(lambda f: f % 16 < 12)),
      move([0], DRIFT), move([2], [(-dx, dy) for (dx, dy) in DRIFT], phase=10), move([38], DRIFT, phase=16),
      fx("sparkle", pts=[(26, 12, 6), (26, 12, 22)], small=True, c="W"))
    a("ml_picker", breathe(22, ops=[11, 18, 19]), blink(hide=[26]),  # 採莓姊姊：呼吸、眨眼，把手上那顆大草莓往上舉兩下給你看，大草莓掃過一道光、籃子裡的草莓輪流閃一下
      move([0, 4, 8], rep((0, 0), 10) + TWICE + rep((0, 0), 14)),
      fx("glint", rect=(23, 1, 29, 9), at=20, span=5),
      fx("sparkle", pts=[(25, 5, 24), (22, 20, 2), (17, 23, 8), (27, 22, 14)], small=True, c="W"))
    a("ml_bomber", breathe(20, ops=[19, 20, 21, 22, 24, 26]), blink(at=(28, 29)),  # 炸龍師傅：呼吸、眨眼，身後三朵火花輪流炸開、火星往上竄，把手上的香往上舉兩下、香頭一明一暗，肩膀上那串鞭炮輕輕地晃
      pulse([0], 2, 3, POP8 + rep((1, 1), 8)), show([0, 1, 2], ev(lambda f: f % 16 < 8)),
      show([3, 4], ev(lambda f: 5 <= f % 16 < 10)), show([5, 6], ev(lambda f: 11 <= f % 16)),
      show([7], ev(lambda f: f % 8 < 3)),
      move([8, 10, 45], rep((0, 0), 16) + TWICE + rep((0, 0), 8)),
      show([10], ev(lambda f: f % 4 != 3)),
      sway([15], 23, k=0.13, period=16, down=True),
      fx("ember", rect=(0, 7, 2, 15), n=2, seed=5), fx("ember", rect=(22, 0, 25, 9), n=2, seed=2),
      fx("sparkle", pts=[(28, 2, 4), (28, 2, 20)], small=True))
    a("ml_carver", breathe(21, ops=[15, 16, 17, 18, 25]), blink(at=(26, 27)),  # 木雕師傅：呼吸、眨眼，舉著小木槌輕輕敲兩下、每敲一下雕刻刀就往木獅那邊送一點、木屑彈出來往下掉，小木獅掃過一道光
      move([0, 1, 4, 5, 8], rep((0, 0), 8) + TAP6 + TAP6 + rep((0, 0), 12)),
      move([36, 37, 39], rep((0, 0), 10) + rep((1, -1), 2) + rep((0, 0), 4) + rep((1, -1), 2) + rep((0, 0), 14)),
      show([41], ev(lambda f: f in (10, 11, 12, 16, 17, 18))),
      fx("dot", x=21, y=22, c="cream2", period=32, life=7, rise=-7, t0=11, wob=True),
      fx("dot", x=19, y=21, c="tan2", period=32, life=7, rise=-8, t0=17, wob=True),
      fx("glint", rect=(22, 15, 31, 23), at=24, span=6))
    a("ml_milk", breathe(21, ops=[0, 13, 14, 15, 17, 18]), blink(hide=[23]),  # 牧場小妹：呼吸、眨眼，手上的鮮奶茶跟著一上一下、吸管在杯子裡一沉一浮，兩條麻花辮輕輕擺，杯子和牛奶桶各掃過一道光
      breathe(30, ops=[26, 27, 28, 31], phase=4),
      move([27], rep((0, 0), 4) + rep((0, 1), 4)),
      sway([9, 10], 18, k=0.14, period=16, down=True, phase=2),
      fx("glint", rect=(23, 9, 29, 17), at=6, span=5), fx("glint", rect=(25, 24, 31, 31), at=22, span=6),
      fx("sparkle", pts=[(24, 11, 12)], small=True, c="W"))
    a("ml_bantiao", breathe(21, ops=[0, 1, 7, 8, 9, 10]), blink(at=(18, 19)),  # 粄條阿姨：呼吸、眨眼，用筷子把粄條夾起來一點再放回去、兩片粄條一前一後地晃，碗裡冒熱氣、頭頂那縷熱氣往上飄走，陶甕上那枚銅板閃一下
      move([30, 31, 34, 35, 36], UP16, phase=2),
      sway([30], 11, k=0.1, period=16, down=True), sway([31], 11, k=0.1, period=16, down=True, phase=4),
      move([19], rep((0, 1), 6) + rep((0, 0), 6) + rep((1, -1), 6) + rep((1, -2), 6) + rep((0, -3), 8)), show([19], ev(lambda f: f < 26)),
      fx("steam", x=22, y=23, n=2, gap=10, rise=6, life=16),
      fx("sparkle", pts=[(3, 19, 12)], small=True), fx("glint", rect=(0, 21, 6, 28), at=14, span=5))
    a("ml_granny", detach([28]), breathe(21, ops=[12], period=32),  # 福菜阿婆：很慢地呼吸，一隻手在甕上輕輕拍兩下，封口的紅布邊被風吹得一掀一掀，一縷香氣從甕口往上飄，繩子上的芥菜輕輕晃，陶甕掃過一道光
      move([36], rep((0, 0), 6) + [(1, -2), (1, -2), (0, 0), (0, 0), (1, -2), (1, -2)] + rep((0, 0), 20)),
      move([26], rep((0, 0), 4) + rep((1, 0), 4)),
      sway([1, 6], 2, k=0.1, period=16, down=True),
      fx("steam", x=24, y=20, n=1, rise=9, life=16, c="cream2"),
      fx("glint", rect=(10, 26, 21, 31), at=20, span=6))
    a("ml_berry", move([7, 15, 16], rep((0, 0), 8) + rep((0, -1), 2) + rep((0, -2), 10) + rep((0, 0), 2) + rep((0, 2), 8) + rep((0, 1), 2)),  # 害羞草莓：躲在葉子底下偷看，慢慢把葉子掀高、兩隻眼睛都露出來、眨一下，突然害羞起來、把葉子拉低、整顆縮下去閉緊眼睛，過一會兒再偷偷探出來
      pulse([1], 16, 29, rep((1, 1), 22) + rep((1.04, 0.92), 8) + rep((1, 1), 2)),
      blink(at=(14, 15) + tuple(range(22, 30)), hide=[4]))
    a("ml_woodlion", blink(at=(26, 27)), wag([3], (23, 25), deg=8, period=16, phase=4),  # 小木獅：一道光從頭頂慢慢滑到腳邊、滑完鬃毛上閃一下，神氣地搖一搖尾巴、眨一下眼
      fx("glint", at=4, span=12, w=3),
      fx("sparkle", pts=[(21, 5, 17)], small=True, c="W"))
    a("ml_firedragon", move([0, 1, 2, 3, 4], rep((0, 0), 4) + rep((1, -1), 4) + rep((0, 0), 4) + rep((-1, -1), 4)),  # 炸龍：跟舞龍舞獅一樣左右搖頭、挑眉、轉眼珠、吐舌頭、眨眼，四周的火花輪流炸開、紅紙屑晃著往下飄
      blink([5, 6], hide=[7, 8], at=(26, 27)), move([3, 4], rep((0, 0), 12) + rep((0, -1), 4) + rep((0, 0), 16)),
      move([7, 8], rep((0, 0), 4) + rep((1, 0), 6) + rep((0, 0), 6) + rep((-1, 0), 6) + rep((0, 0), 10)),
      move([12], rep((0, 0), 4) + rep((0, 1), 4)),
      pulse([15], 3, 3, POP8 + rep((1, 1), 8)), show([15, 16, 17], ev(lambda f: f % 16 < 7)),
      show([20, 21], ev(lambda f: 9 <= f % 16 < 14)), show([18, 19], ev(lambda f: 11 <= f % 16)),
      move([22], FLUTTER), show([22], ev(lambda f: f % 16 < 8)),
      move([23], [(-dx, dy) for (dx, dy) in FLUTTER], phase=8), show([23], ev(lambda f: (f + 8) % 16 < 8)),
      fx("sparkle", pts=[(30, 12, 9), (1, 14, 1), (27, 30, 25), (5, 27, 19)], small=True, c="orange1"))
    PETAL_A = [(0, 0), (0, 0), (0, 1), (0, 1), (-1, 2), (-1, 2), (-1, 3), (-1, 3), (0, 4), (0, 4), (0, 5), (0, 5), (-1, 6), (-1, 6), (-1, 7), (-1, 7)] + rep((0, 7), 8) + rep((0, -2), 4) + rep((0, -1), 4)   # 右邊那片花瓣：晃著飄到底、不見、再從上面飄下來
    PETAL_B = rep((0, 0), 3) + rep((1, 1), 3) + rep((1, 2), 2) + rep((0, 2), 6) + rep((-1, -6), 3) + rep((-1, -5), 3) + rep((-1, -4), 3) + rep((-1, -3), 3) + rep((0, -2), 3) + rep((0, -1), 3)   # 左邊那片：慢半拍
    a("ml_tung", move([19], PETAL_A), show([19, 20], ev(lambda f: f < 16 or f >= 24)),  # 桐花：兩片花瓣一前一後慢慢飄下來（卡背用的：每一格都離邊至少兩格），花心閃一下、花瓣掃過一道光
      move([21], PETAL_B), show([21, 22], ev(lambda f: f < 8 or f >= 14)),
      fx("sparkle", pts=[(15, 13, 8)], small=True), fx("glint", rect=(5, 3, 25, 22), at=20, span=8))
    a("wh_endless", wag([20, 21, 22, 23, 24], (4, 17), deg=8, period=16), wag([25, 26, 27, 28, 29], (26, 17), deg=8, period=16, phase=8),  # 無盡夜市：最近的兩盞燈籠輪流晃，月亮掃過一道光，星星閃
      fx("glint", rect=(12, 1, 18, 8), at=10, span=6), fx("sparkle", pts=[(3, 3, 2), (27, 2, 12), (24, 6, 20)], small=True))
    a("ghost", bob(period=16), wag([15, 16, 17, 18], (27, 15), deg=14, period=8), blink([7, 8, 9]),  # 好兄弟：整隻上下飄，手上的燈籠晃，偶爾眨眼
      fx("sparkle", pts=[(4, 8, 6), (26, 6, 20)], small=True))
    a("joss", move([6, 7, 8], [(0, 0), (0, -1), (1, -1), (0, 0), (-1, 0), (0, -1), (0, 0), (0, 0)] * 4),  # 冥紙：兩縷鬼火一前一後晃，金箔掃過一道光
      move([9, 10], [(0, 0), (0, 0), (0, -1), (-1, -1), (0, 0), (1, 0), (0, -1), (0, 0)] * 4),
      fx("glint", rect=(9, 15, 18, 19), at=12, span=6))
    # ---- 夜市怪談（使用者做的卡，2026-12-30）
    a("c_mya82u6ums", bob(period=16, still=[13, 14]), blink([5, 6], hide=[7, 8]), wag([11, 12], (16, 19), deg=8, period=8),  # 燈籠鬼：整盞上下飄、舌頭甩、鬼火燒
      flame([13], seed=2), fx("ember", rect=(24, 18, 30, 24), n=2))
    a("c_mya87z0g2q", wag([3, 4, 5, 6, 7, 8, 9, 10], (16, 21), deg=4, period=16), fx("glint", rect=(21, 24, 25, 26), at=10, span=6),  # 紙紮店員：頭慢慢歪過來歪過去
      fx("sparkle", pts=[(5, 6, 8), (27, 9, 22)], small=True))
    a("c_mya89yb4hh", wag([0, 1, 2, 3, 4, 5, 6], (14, 18), deg=4, period=16), bob([12, 13], period=8), bob([14], period=8, phase=4),  # 找您靈鈔：鈔票抖、銅板跳
      show([15], [f for f in range(32) if f % 8 < 4]), fx("sparkle", pts=[(27, 16, 6), (5, 12, 20)], small=True))
    a("c_mya8bgiwzh", bob(period=16, still=[14, 15, 16]), wag([0, 1], (21, 17), deg=12, period=8), blink([6, 7, 8], hide=[9, 10, 11]),  # 三眼金魚：游、甩尾、三顆眼一起眨
      fx("bubble", rect=(2, 2, 8, 10), n=2, period=16, life=10))
    a("c_mya8tk6mys", move([12, 15], rep((0, 0), 4) + rep((1, 1), 4) + rep((0, 2), 4) + rep((1, 3), 4) + rep((2, 4), 4) + rep((1, 5), 4) + rep((2, 6), 4) + rep((0, 0), 4)),  # 半夜的彈珠台：彈珠自己滾、鬼火燒
      move([13, 16], rep((0, 0), 8) + rep((-1, 1), 4) + rep((-2, 2), 4) + rep((-1, 3), 4) + rep((-2, 4), 4) + rep((-1, 5), 4) + rep((0, 0), 4)),
      move([14, 17], rep((0, 0), 12) + rep((-1, 0), 4) + rep((-2, 1), 4) + rep((-3, 0), 4) + rep((0, 0), 8)),
      flame([18], seed=1), flame([21], seed=3), fx("ember", rect=(11, 0, 21, 5), n=2))
    a("c_mya8y17us1", fx("steam", x=16, y=2, n=2, gap=6), fx("steam", x=13, y=4, n=1, phase=8), show([7], [f for f in range(32) if f % 16 < 12]),  # 中元普渡：香的煙往上飄、香頭一明一滅
      fx("glint", rect=(3, 22, 28, 28), at=14, span=8))
    a("c_mya97993m1", breathe(21, still=[0, 3, 4, 18]), blink([13], hide=[14]), fx("glint", rect=(10, 1, 22, 7), at=10, span=6),  # 鬼王亞齊：呼吸、眨眼、金冠閃一下
      fx("ember", rect=(2, 10, 8, 20), n=1), fx("ember", rect=(24, 10, 30, 20), n=1, phase=8))
    a("pw_c_mya97993m1", bob([1, 2, 3, 4, 5, 6, 7, 8, 9], period=16), show([10], [f for f in range(32) if f % 8 < 4]))  # 怪談大全：書浮著、星光閃
    a("c_mya9dmh1n1", bob([6, 7, 8, 9, 10, 11], period=16), flame([12], seed=1), flame([14], seed=4),  # 鬼怪雜談：小鬼從書裡冒出來上下飄
      fx("sparkle", pts=[(10, 5, 4), (22, 4, 18)], small=True))
    # ---- 鬼王亞齊的專屬手下「鄉野怪談」（2026-12-31）
    DRIFT = [(0, 0), (0, 0), (1, 0), (1, 0), (2, 0), (2, 0), (3, 0), (3, 0), (3, 0), (3, 0), (2, 0), (2, 0), (1, 0), (1, 0), (0, 0), (0, 0)] * 2
    UPDOWN = rep((0, 0), 8) + rep((0, -1), 8) + rep((0, 0), 8) + rep((0, -1), 8)
    a("c_gt_rider", blink([9], hide=[10]), wag([12, 13, 14], (21, 26), deg=6, period=16),  # 隧道口的乘客：遞錢的手晃、隧道的燈一閃一閃
      show([2, 3], [f for f in range(32) if f % 16 < 13]), fx("glint", rect=(21, 24, 28, 28), at=20, span=6))
    a("c_gt_yellow", move([10], DRIFT), move([11], DRIFT, phase=6), move([12], DRIFT, phase=11),  # 黃色小飛俠：山霧飄過去、帽子底下的兩點光忽明忽暗
      show([8, 9], [f for f in range(32) if f % 16 < 12]), breathe(15, still=[0, 4, 10, 11, 12]))
    a("c_gt_chair", bob([7, 8, 9, 10, 11, 12, 13, 14], period=16), show([15], [f for f in range(32) if f % 8 < 4]),  # 椅仔姑：小女孩的靈在竹椅上飄
      fx("sparkle", pts=[(26, 9, 6), (5, 14, 20)], small=True))
    a("c_gt_redgirl", wag([8, 9, 10, 11, 12, 13, 14, 15, 16], (16, 16), deg=5, period=16), show([13], [f for f in range(32) if f % 16 < 10]),  # 紅衣小女孩：頭慢慢歪、眼睛的紅光忽明忽暗
      fx("ember", rect=(5, 4, 9, 12), n=1))
    a("c_gt_lintou", bob([4, 5, 6, 7, 8, 9, 10, 11], period=16), wag([12, 13, 14, 15, 16], (26, 19), deg=8, period=8),  # 林投姐：整個人飄著、手上的肉粽晃
      fx("sparkle", pts=[(4, 8, 10), (3, 22, 24)], small=True))
    a("c_gt_water", bob([0, 1, 2, 3, 4, 5, 6, 7, 8, 9], period=16), wag([10, 11, 12], (21, 20), deg=10, period=8),  # 水鬼：在水裡載浮載沉、伸出來的手招啊招
      move([14, 16], [(0, 0), (0, 0), (1, 0), (1, 0), (0, 0), (0, 0), (-1, 0), (-1, 0)] * 4), fx("bubble", rect=(1, 14, 6, 22), n=2, period=16, life=10))
    a("c_gt_bamboo", breathe(27, period=16, still=[0, 1, 2, 3, 13]), show([3], [f for f in range(32) if f % 16 < 13]),  # 竹篙鬼：一下一下抽高、路燈閃
      show([13], [f for f in range(32) if f % 8 < 4]))
    a("c_gt_ox", move([5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16], UPDOWN), move([17], rep((0, 0), 8) + rep((-1, -1), 4) + rep((-2, -2), 4) + rep((0, 0), 16)),  # 地牛：頭一拱一拱、鼻孔噴氣、土屑跳
      move([18], rep((0, 0), 8) + rep((1, -1), 4) + rep((2, -2), 4) + rep((0, 0), 16)), show([17, 18], [f for f in range(32) if 8 <= f < 16]),
      show([19], [f for f in range(32) if f % 16 >= 8]))
    # ---- 夜市怪談第二批 24 張（2026-12-31）
    FLICK = [f for f in range(32) if f % 16 < 12]
    a("c_gs_offer", show([10, 12, 14], FLICK), fx("steam", x=23, y=2, n=2, gap=4),  # 拜拜的供品：香頭一明一滅、煙往上飄、橘子掃過一道光
      fx("glint", rect=(5, 6, 15, 16), at=12, span=6))
    a("c_gs_fire", bob([0, 1, 2, 3, 4], period=16), blink([2]), flame([5], seed=1), flame([7], seed=3),  # 鬼火：大火團上下飄、眨眼，兩點小火星竄
      fx("sparkle", pts=[(27, 17, 6), (3, 21, 20)], small=True, c="teal2"))
    a("c_gs_whistle", bob([0, 1, 2], period=16), bob([11, 12], period=8), bob([13, 14], period=8, phase=4),  # 吹口哨的小孩：音符一跳一跳、背後的白影慢慢飄
      breathe(22, still=[0, 1, 2, 11, 12, 13, 14]))
    a("c_gs_student", wag([3, 4, 5, 6, 7, 8, 9, 10, 11], (16, 20), deg=4, period=16),  # 夜遊學生：頭慢慢歪、手電筒的光閃一下
      show([2], [f for f in range(32) if f not in (13, 14, 17)]), fx("sparkle", pts=[(4, 8, 6), (28, 12, 22)], small=True))
    a("c_gs_car", move([0, 1, 2, 3, 4, 5, 6, 7, 8, 13], [(0, 0), (0, 0), (0, -1), (0, 0)] * 8),  # 紙紮跑車：車身一顛一顛、車燈閃、金紙掃過一道光
      show([7], [f for f in range(32) if f % 8 < 5]), fx("glint", rect=(11, 13, 24, 21), at=10, span=8))
    a("c_gs_granny", breathe(21, still=[10, 11, 12, 13, 14, 15]), wag([10, 11, 12, 13, 14, 15], (27, 21), deg=7, period=16),  # 收驚阿嬤：拿香的手一下一下拜、香頭一明一滅
      show([13], FLICK))
    a("c_gs_guard", breathe(21, still=[0, 1, 13, 14, 15]), show([0], [f for f in range(32) if f not in (5, 6, 9)]),  # 巡夜保全：手電筒閃、光裡的手影後半段才出現、冒冷汗
      show([1], [f for f in range(32) if f >= 14]), show([12], [f for f in range(32) if f >= 16 and f % 8 < 6]))
    a("c_gs_monkey", flame([13], seed=2), wag([0, 1], (21, 27), deg=10, period=8), blink([8]),  # 燈猴：頭上的燈火燒、尾巴甩、眨眼
      fx("ember", rect=(12, 0, 19, 5), n=1))
    a("c_gs_burner", flame([0], seed=2), flame([1], seed=5), bob([16, 18], period=8), bob([17, 19], period=8, phase=4),  # 燒金桶：火舌竄、紙灰飄、透氣孔裡的火光閃
      show([6, 8, 10, 12], [f for f in range(32) if f % 8 < 5]), fx("ember", rect=(8, 0, 24, 10), n=3))
    a("c_gs_laundry", sway([2, 3, 4, 5, 6, 9, 10], 8, k=0.1, period=16, down=True), show([6], FLICK))  # 半夜晾的衣服：整件襯衫在竹竿下晃、領口裡的兩點光忽明忽暗
    a("c_gs_ouija", move([17, 18, 19], rep((0, 0), 4) + rep((-2, 0), 4) + rep((-4, -1), 4) + rep((-6, 0), 4) + rep((-5, 2), 4) + rep((-3, 3), 4) + rep((-1, 2), 4) + rep((0, 1), 4)),  # 碟仙：碟子自己繞一圈、蠟燭的火晃
      flame([22], seed=3))
    a("c_gs_dog", wag([4, 5, 6, 7, 8, 9], (14, 16), deg=5, period=16), wag([2], (7, 28), deg=12, period=8),  # 吹狗螺的黑狗：仰頭長嚎、聲波一圈一圈出去、尾巴甩
      show([13], [f for f in range(32) if f % 8 >= 4]), show([14], [f for f in range(32) if f % 8 >= 2]), show([15], [f for f in range(32) if f % 8 < 6]),
      fx("glint", rect=(1, 2, 8, 9), at=20, span=6))
    a("c_gs_dontlook", move([6, 7, 8, 9, 10, 11, 12], rep((0, 0), 10) + rep((0, -1), 2) + rep((0, 0), 2) + rep((0, -1), 2) + rep((0, 0), 16)),  # 別回頭：肩膀上的手拍兩下、人抖一下、冒冷汗
      move([0, 1, 2, 3, 4, 5], rep((0, 0), 16) + [(1, 0), (0, 0), (-1, 0), (0, 0)] + rep((0, 0), 12)), show([13], [f for f in range(32) if f >= 14]))
    a("c_gs_redpacket", sway([4, 5, 6, 7], 9, k=0.18, period=16), wag([2, 3], (23, 10), deg=6, period=16),  # 路邊的紅包：袋口的頭髮晃、紙錢抖、金字掃過一道光
      fx("glint", rect=(13, 17, 18, 23), at=12, span=6))
    a("c_gs_moshina", breathe(27, lag=[18, 19, 20, 21], still=[2, 3]), wag([0], (5, 21), deg=12, period=8), wag([1], (26, 21), deg=12, period=8, phase=4),  # 魔神仔：呼吸、兩隻手輪流招、眼睛的紅光忽明忽暗
      show([14, 15], [f for f in range(32) if f % 16 < 13]))
    a("c_gs_bride", bob(period=16), fx("sparkle", pts=[(3, 9, 6), (28, 12, 20)], small=True, c="red2"))  # 鬼新娘：整個人慢慢飄
    a("c_gs_fish", wag([10], (25, 13), deg=8, period=8), show([19, 20], [f for f in range(32) if f % 8 < 5]),  # 人面魚：嘴巴一張一合、尾巴拍、炭火一明一滅
      show([9], [f for f in range(32) if f % 8 < 5]), fx("steam", x=16, y=5, n=2, gap=9))
    a("c_gs_maze", move([10], DRIFT), move([11], DRIFT, phase=8), move([12], DRIFT, phase=4),  # 鬼打牆：霧飄過去、路上的腳印忽隱忽現、路牌晃
      show([5], FLICK), wag([6, 7, 8, 9], (27, 17), deg=3, period=16))
    a("c_gs_grudge", bob([5, 6, 7], period=8), bob([8, 9, 10], period=8, phase=2), bob([11, 12, 13], period=8, phase=4), bob([14, 15, 16], period=8, phase=6),  # 怨氣沖天：氣柱裡的哭臉一個接一個浮動、兩邊的黑氣竄
      flame([0], seed=1), flame([1], seed=4))
    a("c_gs_parade", bob([2, 3, 4, 5, 6, 7, 8, 9, 10, 11], period=16), bob([12, 13, 14, 15, 16, 17, 18, 19, 20, 21], period=16, phase=5),  # 百鬼夜行：三個好兄弟一前一後上下飄、月亮掃過一道光
      bob([22, 23, 24, 25, 26, 27, 28, 29, 30, 31], period=16, phase=10), fx("glint", rect=(20, 1, 29, 9), at=8, span=6))
    a("c_gs_tiger", breathe(21, still=[0, 1, 2]), wag([0, 1, 2], (24, 28), deg=10, period=8), blink([8, 9], hide=[10]),  # 虎姑婆：呼吸、尾巴甩、眨眼、耳朵抖一下
      move([17], rep((0, 0), 12) + rep((0, 1), 2) + rep((0, 0), 18)))
    a("c_gs_snake", breathe(22, still=[0, 1, 2, 3, 4]), wag([0], (25, 25), deg=12, period=8), blink([13]),  # 蛇郎君：呼吸、尾巴尖甩、眨眼、偶爾吐一下舌
      show([15], [f for f in range(32) if f % 16 < 3]))
    a("c_gs_gate", bob([10, 11, 12, 13, 14], period=16), show([4], FLICK), fx("glint", rect=(11, 2, 20, 4), at=18, span=6),  # 鬼門開：門縫裡的好兄弟上下飄、綠光忽明忽暗、門匾閃一下
      fx("sparkle", pts=[(15, 9, 4), (16, 28, 18)], small=True, c="W"))
    a("c_gs_banyan", sway([0, 1, 2, 3, 4, 5], 11, k=0.12, period=16, down=True), wag([21], (19, 25), deg=10, period=8), blink([16]),  # 千年老榕樹：氣根晃、紅布條飄、眨眼、落葉
      fx("snow", rect=(2, 14, 29, 30), n=3, c="green2"))


if __name__ == "__main__":
    main()
