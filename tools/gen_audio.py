# -*- coding: utf-8 -*-
"""憨包戰紀 — 音效與配樂產生器。

全部用 numpy / scipy 程序化合成（晶片音樂＋夜市節慶味：五聲音階、撥弦、木魚、小鑼），
不使用任何取樣或外部素材，旋律皆為原創。亂數種子固定，重跑會得到位元組相同的檔案。
輸出到 ../audio/*.wav（單聲道、16-bit PCM、32000 Hz）。

    python tools/gen_audio.py           # 重新產生全部檔案
    python tools/gen_audio.py --check   # 不寫檔，只列出 長度／峰值／RMS（音樂另列循環接點落差）
"""
import os
import sys
import wave
import zlib

import numpy as np
from scipy import signal

SR = 32000          # 取樣率
HLIM = 12500.0      # 加法合成的泛音上限（低於 Nyquist，避免混疊）
TBL = 2048          # 波表長度
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "audio")


# ============================================================ 基本工具

def sec(s):
    return max(1, int(round(s * SR)))


def buf(s):
    return np.zeros(sec(s))


def db(v):
    return 20.0 * np.log10(max(float(v), 1e-10))


def nrm(x):
    m = float(np.max(np.abs(x)))
    return x / m if m > 0 else x


def put(b, x, at=0.0, g=1.0):
    """把 x 疊進 b 的 at 秒處（超出尾端的部分捨棄）。"""
    i = int(round(at * SR))
    k = min(len(x), len(b) - i)
    if k > 0:
        b[i:i + k] += g * x[:k]


def seed_rng(name):
    # 用 crc32 當種子（內建 hash() 每次執行都不同，不能用）
    return np.random.default_rng(zlib.crc32(name.encode("utf-8")))


_SEMI = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def midi(name):
    p, i = _SEMI[name[0]], 1
    while name[i] in "#b":
        p += 1 if name[i] == "#" else -1
        i += 1
    return p + 12 * (int(name[i:]) + 1)


def hz(m):
    return 440.0 * 2.0 ** ((m - 69) / 12.0)


def nf(name):
    return hz(midi(name))


def notes(text):
    """'D5:1.5 E5:.5 -:1 | ...' → ([(起拍, 拍長, MIDI)], 總拍數)；'-' 是休止。"""
    out, t = [], 0.0
    for tok in text.replace("|", " ").split():
        p, d = tok.split(":")
        d = float(d)
        if p != "-":
            out.append((t, d, midi(p)))
        t += d
    return out, t


# ============================================================ 包絡

def ramp(n, a=0.002):
    """升餘弦起音（至少 2 ms，避免爆音）。"""
    k = min(n, max(2, sec(max(a, 0.002))))
    e = np.ones(n)
    e[:k] = 0.5 - 0.5 * np.cos(np.pi * np.arange(k) / k)
    return e


def tail(n, r=0.008):
    """升餘弦收尾，最後一個取樣剛好歸零。"""
    k = min(n, max(2, sec(r)))
    e = np.ones(n)
    e[n - k:] = 0.5 + 0.5 * np.cos(np.pi * (np.arange(k) + 1) / k)
    return e


def perc(n, a=0.002, tau=0.05, r=0.008):
    """打擊型：快起音＋指數衰減。"""
    t = np.arange(n) / SR
    return ramp(n, a) * np.exp(-t / tau) * tail(n, r)


def adsr(n, a=0.01, d=0.1, s=0.7, r=0.06):
    """n 含釋放段；d 秒內由 1 落到持續音量 s。"""
    t = np.arange(n) / SR
    e = s + (1.0 - s) * np.exp(-np.maximum(t - a, 0.0) / max(d / 3.0, 1e-4))
    return e * ramp(n, a) * tail(n, r)


def hump(n, peak=0.4):
    """0→1→0 的平滑鼓包；peak 是最高點位置（0~1）。"""
    k = int(np.clip(round(n * peak), 64, n - 64))
    e = np.empty(n)
    e[:k] = np.sin(0.5 * np.pi * np.arange(k) / k) ** 2
    e[k:] = np.cos(0.5 * np.pi * np.arange(n - k) / (n - k)) ** 2
    return e


def glide(n, f0, f1, curve=1.0):
    """由 f0 指數滑到 f1；curve<1 前段變化快。"""
    u = (np.arange(n) / max(n - 1, 1)) ** curve
    return f0 * (f1 / f0) ** u


# ============================================================ 振盪器（限頻波表）

_TABLES = {}


def _hamp(kind, k):
    """各波形第 k 泛音的振幅。"""
    if kind == "tri":
        return ((-1.0) ** ((k - 1) // 2)) / (k * k) if k % 2 else 0.0
    if kind == "square":
        return 1.0 / k if k % 2 else 0.0
    if kind == "saw":
        return 1.0 / k
    if kind == "soft":          # 柔化鋸齒
        return 1.0 / k ** 1.7
    if kind == "string":        # 撥弦本體（比鋸齒暗一點）
        return 1.0 / k ** 1.25
    if kind == "p25":           # 25% 脈衝波的頻譜
        return np.sin(np.pi * k * 0.25) / k
    if kind == "flute":
        return (1.0, 0.32, 0.10, 0.04)[k - 1] if k <= 4 else 0.0
    raise ValueError(kind)


def table(kind, nh):
    key = (kind, nh)
    tb = _TABLES.get(key)
    if tb is None:
        ph = np.arange(TBL + 1) * (2.0 * np.pi / TBL)
        tb = np.zeros(TBL + 1)
        for k in range(1, nh + 1):
            a = _hamp(kind, k)
            if a:
                tb += a * np.sin(k * ph)
        tb /= np.max(np.abs(tb))
        _TABLES[key] = tb
    return tb


def osc(kind, f, n=None, maxh=24):
    """限頻振盪器：泛音數依最高頻率決定，不超過 HLIM。f 可為純量或陣列。"""
    if np.isscalar(f):
        f = np.full(n, float(f))
    nh = int(max(1, min(maxh, HLIM // float(np.max(f)))))
    tb = table(kind, nh)
    x = (((np.cumsum(f) - f[0]) / SR) % 1.0) * TBL
    i = np.minimum(x.astype(np.int64), TBL - 1)
    return tb[i] + (tb[i + 1] - tb[i]) * (x - i)


def sine(f, n=None):
    if np.isscalar(f):
        return np.sin(2.0 * np.pi * f * np.arange(n) / SR)
    return np.sin(2.0 * np.pi * (np.cumsum(f) - f[0]) / SR)


# ============================================================ 濾波器

_SOS = {}


def _sos(btype, fc, order):
    key = (btype, fc, order)
    if key not in _SOS:
        _SOS[key] = signal.butter(order, fc, btype=btype, fs=SR, output="sos")
    return _SOS[key]


def lp(x, fc, order=2):
    return signal.sosfilt(_sos("lowpass", fc, order), x)


def hp(x, fc, order=2):
    return signal.sosfilt(_sos("highpass", fc, order), x)


def bp(x, lo, hi, order=2):
    return signal.sosfilt(_sos("bandpass", (lo, hi), order), x)


def svf(x, fc, q=1.0):
    """可掃頻的帶通（TPT 狀態變數濾波器），fc 為逐取樣的截止頻率陣列。"""
    n = len(x)
    g = np.tan(np.pi * np.clip(fc, 30.0, SR * 0.45) / SR)
    k = 1.0 / q
    a1 = 1.0 / (1.0 + g * (g + k))
    a2 = g * a1
    a3 = g * a2
    xl, a1, a2, a3 = x.tolist(), a1.tolist(), a2.tolist(), a3.tolist()
    out = [0.0] * n
    s1 = s2 = 0.0
    for i in range(n):
        v3 = xl[i] - s2
        v1 = a1[i] * s1 + a2[i] * v3
        v2 = s2 + a2[i] * s1 + a3[i] * v3
        s1 = 2.0 * v1 - s1
        s2 = 2.0 * v2 - s2
        out[i] = v1 * k
    return np.array(out)


# ============================================================ 合成積木

def burst(r, dur, lo, hi, tau, a=0.002):
    """短噪音：lo=0 → 低通；hi=0 → 高通；其餘帶通。輸出峰值 1。"""
    n = sec(dur)
    x = r.standard_normal(n)
    if not lo:
        x = lp(x, hi)
    elif not hi:
        x = hp(x, lo)
    else:
        x = bp(x, lo, hi)
    return nrm(x * perc(n, a, tau))


def whoosh(r, n, f0, f1, q=1.2, peak=0.5, curve=1.0):
    """掃頻帶通噪音（咻聲），頭尾自然歸零。"""
    y = svf(r.standard_normal(n), glide(n, f0, f1, curve), q)
    return nrm(y * hump(n, peak))


def crackle(r, n, rate, smooth=0.002):
    """隨機爆點包絡（油炸、撕紙、碎裂用），rate = 每秒爆點數。"""
    imp = (r.random(n) < rate / SR) * r.uniform(0.3, 1.0, n)
    ker = np.exp(-np.arange(sec(smooth * 6)) / (smooth * SR))
    return np.convolve(imp, ker)[:n]


def modal(n, parts, bend=0.0, bend_tau=0.06, a=0.002):
    """模態合成：parts = [(頻率, 振幅, 衰減秒)]；bend 讓音高在起音時偏移後回正。"""
    t = np.arange(n) / SR
    pt = t if not bend else np.cumsum(1.0 + bend * np.exp(-t / bend_tau)) / SR
    out = np.zeros(n)
    for f, amp, tau in parts:
        if f * (1.0 + max(bend, 0.0)) < 14500.0:
            out += amp * np.exp(-t / tau) * np.sin(2.0 * np.pi * f * pt)
    return out * ramp(n, a) * tail(n, 0.008)


def chime(n, f, tau=0.25, bright=1.0):
    """小鐘琴：音高清楚的鐘聲，兩個微分音造成輕微閃爍。"""
    return modal(n, [(f, 1.0, tau), (f * 1.003, 0.35, tau),
                     (f * 2.0, 0.38 * bright, tau * 0.55), (f * 3.0, 0.20 * bright, tau * 0.35),
                     (f * 4.16, 0.14 * bright, tau * 0.22), (f * 6.3, 0.06 * bright, tau * 0.12)])


def gong(n, f, tau=0.4, bend=0.0, bright=1.0):
    """鑼：不諧和泛音群。bend>0 起音偏高再下滑（大鑼），bend<0 由低往上（小鑼）。"""
    ratios = (1.0, 1.48, 2.0, 2.53, 2.97, 3.51, 4.18, 4.93, 5.71, 6.6)
    amps = (1.0, 0.5, 0.75, 0.35, 0.5, 0.28, 0.3, 0.2, 0.14, 0.1)
    parts = []
    for i, (rt, am) in enumerate(zip(ratios, amps)):
        tt = tau / (1.0 + 0.3 * i)
        aa = am * (bright if i >= 3 else 1.0)
        parts.append((f * rt, aa, tt))
        parts.append((f * rt * 1.0065, aa * 0.45, tt * 0.9))
    return modal(n, parts, bend=bend, bend_tau=0.07)


def lid(n, f, tau, bright=1.0):
    """鍋蓋：圓板的不諧和泛音，成對微分音造成金屬嗡鳴。"""
    ratios = (1.0, 1.73, 2.33, 2.91, 3.60, 4.15, 5.12, 5.98, 7.1)
    amps = (1.0, 0.8, 0.7, 0.55, 0.5, 0.4, 0.3, 0.22, 0.15)
    parts = []
    for i, (rt, am) in enumerate(zip(ratios, amps)):
        tt = tau / (1.0 + 0.25 * i)
        aa = am * (bright if i >= 4 else 1.0)
        parts.append((f * rt, aa, tt))
        parts.append((f * rt * 1.011, aa * 0.5, tt * 0.85))
    return modal(n, parts)


def sparkles(r, dur, count, pool, tau=0.05):
    """隨機高音小亮點（閃爍尾巴），音高取自 pool（五聲音階）。"""
    b = buf(dur)
    for at in np.sort(r.uniform(0.0, dur * 0.8, count)):
        f = nf(pool[int(r.integers(len(pool)))])
        g = r.uniform(0.35, 1.0) * (1.0 - 0.5 * at / dur)
        put(b, modal(sec(tau * 6), [(f, 1.0, tau), (f * 2.0, 0.25, tau * 0.5)]), at, g)
    return b


_IRS = {}


def make_ir(tau=0.18, seed=7):
    """殘響脈衝響應：指數衰減的濾波噪音（能量正規化為 1）。"""
    key = (tau, seed)
    if key not in _IRS:
        n = sec(tau * 7)
        x = np.random.default_rng(seed).standard_normal(n) * np.exp(-np.arange(n) / (tau * SR))
        x = lp(hp(x, 300.0), 5000.0) * ramp(n, 0.004)
        x = np.concatenate([np.zeros(sec(0.012)), x])
        _IRS[key] = x / np.sqrt(np.sum(x * x))
    return _IRS[key]


def reverb(x, mix=0.2, tau=0.18):
    """音效用小殘響（長度不變，尾巴交給收尾淡出）。"""
    return x + mix * signal.fftconvolve(x, make_ir(tau))[:len(x)]


# ============================================================ 樂器

def i_lead(f, dur, style="mellow"):
    """主奏：起音微微由下滑入，長音才慢慢加抖音。"""
    rel = 0.08
    n = sec(dur + rel)
    t = np.arange(n) / SR
    vib = 0.0045 * np.clip((t - 0.13) / 0.2, 0.0, 1.0) * np.sin(2.0 * np.pi * 5.4 * t)
    fa = f * (1.0 - 0.016 * np.exp(-t / 0.02)) * (1.0 + vib)
    if style == "mellow":       # 選單：柔和的笛／胡琴感
        x = 0.38 * osc("tri", fa) + 0.52 * osc("p25", fa, maxh=16) + 0.25 * osc("flute", fa)
        return x * adsr(n, 0.016, 0.14, 0.78, rel)
    if style == "bright":       # 戰鬥：明亮方波
        x = 0.5 * osc("square", fa, maxh=20) + 0.35 * osc("saw", fa * 1.005, maxh=18) + 0.2 * osc("p25", fa, maxh=16)
        return x * adsr(n, 0.006, 0.10, 0.70, rel)
    if style == "boss":         # 魔王：鋸齒＋低八度方波
        x = 0.5 * osc("saw", fa, maxh=20) + 0.3 * osc("saw", fa * 1.007, maxh=20) + 0.3 * osc("square", fa * 0.5, maxh=16)
        return x * adsr(n, 0.005, 0.09, 0.72, rel)
    x = 0.7 * osc("tri", fa) + 0.25 * osc("p25", fa, maxh=7)          # harm：和聲用的柔音色
    return x * adsr(n, 0.010, 0.10, 0.70, rel)


def i_pluck(f, dur, bright=1.0):
    """撥弦：亮的泛音快衰、柔的本體慢衰（三層），放開後迅速收掉。"""
    n = sec(dur + 0.42)
    t = np.arange(n) / SR
    fa = f * (1.0 + 0.008 * np.exp(-t / 0.015))
    x = (0.7 * osc("soft", fa, maxh=16) * np.exp(-t / 0.30) + 0.8 * osc("string", fa, maxh=20) * np.exp(-t / 0.13)
         + 0.8 * bright * osc("saw", fa, maxh=28) * np.exp(-t / 0.05))
    gate = np.where(t < dur, 1.0, np.exp(-np.maximum(t - dur, 0.0) / 0.07))
    return x * gate * ramp(n, 0.002) * tail(n, 0.03)


def i_koto(f, dur):
    """回應句用的亮撥弦（疊高八度）。"""
    return i_pluck(f, dur, 1.3) + 0.4 * i_pluck(f * 2.0, dur, 1.0)


def i_bass(f, dur, style="soft"):
    n = sec(dur + 0.04)
    if style == "soft":
        x = 0.7 * osc("tri", f, n) + 0.25 * sine(f, n) + 0.3 * osc("p25", f, n, maxh=8)
        return x * adsr(n, 0.008, 0.25, 0.6, 0.04)
    if style == "drive":
        x = 0.7 * osc("p25", f, n, maxh=18) + 0.45 * osc("saw", f, n, maxh=14)
        return np.tanh(1.5 * lp(x, 2400.0)) * adsr(n, 0.004, 0.10, 0.6, 0.035)
    x = 0.7 * osc("saw", f, n, maxh=22) + 0.5 * osc("square", f, n, maxh=16) + 0.4 * osc("square", f * 2.0, n, maxh=10)
    return np.tanh(1.9 * lp(x, 2600.0)) * adsr(n, 0.003, 0.07, 0.6, 0.03)


def i_pad(f, dur):
    n = sec(dur + 0.35)
    x = osc("soft", f * 0.997, n, maxh=6) + osc("soft", f * 1.003, n, maxh=6) + 0.5 * sine(f, n)
    return x * ramp(n, 0.14) * tail(n, 0.4)


def i_bell(f, dur):
    return chime(sec(dur + 0.6), f, 0.4, 0.6)


# ============================================================ 鼓組（輸出峰值 1）

def dense(x):
    """噪音軟飽和：降低峰值因數，同樣的峰值聽起來更紮實。"""
    return np.tanh(x / (1.2 * np.std(x)))


def d_kick(r, heavy=False):
    n = sec(0.26 if heavy else 0.2)
    t = np.arange(n) / SR
    f = 52.0 + 190.0 * np.exp(-t / 0.03) if heavy else 58.0 + 150.0 * np.exp(-t / 0.026)
    x = np.tanh((2.4 if heavy else 1.8) * sine(f) * np.exp(-t / (0.075 if heavy else 0.06)))
    put(x, burst(r, 0.025, 0, 3000.0, 0.005), 0.0, 0.4)
    return nrm(x * ramp(n) * tail(n, 0.03))


def d_snare(r, heavy=False):
    n = sec(0.24)
    t = np.arange(n) / SR
    x = 0.9 * dense(bp(r.standard_normal(n), 1300.0, 7000.0)) * np.exp(-t / (0.07 if heavy else 0.05))
    x += 0.75 * sine(190.0 * (1.0 + 0.3 * np.exp(-t / 0.012))) * np.exp(-t / 0.04)
    if heavy:
        x += 0.45 * sine(125.0 * (1.0 + 0.3 * np.exp(-t / 0.015))) * np.exp(-t / 0.06)
    return nrm(x * ramp(n) * tail(n, 0.03))


def d_hat(r, open_=False):
    n = sec(0.2 if open_ else 0.06)
    t = np.arange(n) / SR
    x = hp(dense(hp(r.standard_normal(n), 6500.0, 4)), 5000.0) * np.exp(-t / (0.055 if open_ else 0.012))
    return nrm(x * ramp(n) * tail(n, 0.01))


def d_tom(r, f):
    n = sec(0.3)
    t = np.arange(n) / SR
    x = sine(f * (1.0 + 0.55 * np.exp(-t / 0.03))) * np.exp(-t / 0.1)
    put(x, burst(r, 0.02, 0, 2000.0, 0.005), 0.0, 0.2)
    return nrm(x * ramp(n) * tail(n, 0.03))


def d_block(f):
    """木魚。"""
    return nrm(modal(sec(0.12), [(f, 1.0, 0.028), (f * 2.47, 0.4, 0.011), (f * 4.2, 0.15, 0.005)]))


def d_shaker(r):
    n = sec(0.07)
    return nrm(hp(dense(bp(r.standard_normal(n), 4500.0, 9500.0)), 3500.0) * hump(n, 0.28))


def d_ding():
    """碰鈴。"""
    f = 2349.0
    return nrm(modal(sec(1.0), [(f, 1.0, 0.32), (f * 1.006, 0.6, 0.30), (f * 2.63, 0.3, 0.13), (f * 4.2, 0.12, 0.06)]))


def d_crash(r, dur=0.9):
    n = sec(dur)
    t = np.arange(n) / SR
    x = hp(r.standard_normal(n), 3000.0) * np.exp(-t / (dur * 0.25))
    return nrm(x * ramp(n, 0.003) * tail(n, 0.05))


def d_softdrum(r):
    """小手鼓。"""
    n = sec(0.28)
    t = np.arange(n) / SR
    x = sine(88.0 * (1.0 + 0.5 * np.exp(-t / 0.02))) * np.exp(-t / 0.09)
    x += 0.3 * sine(176.0 * (1.0 + 0.4 * np.exp(-t / 0.02))) * np.exp(-t / 0.05)
    put(x, burst(r, 0.03, 0, 1200.0, 0.008), 0.0, 0.25)
    return nrm(x * ramp(n, 0.003) * tail(n, 0.03))


# ============================================================ 音效

SFX = []    # (名稱, 函式, 峰值 dBFS, 淡出秒, 軟飽和量)
SPK_G = ("D7", "E7", "G7", "A7", "B7", "D8")       # 閃爍用音高（G 大調五聲）
SPK_D = ("D7", "E7", "F#7", "A7", "B7", "D8")      # 同上（D 大調五聲）


def sfx(name, peak=-3.0, fo=0.012, drive=0.0):
    def deco(fn):
        SFX.append((name, fn, peak, fo, drive))
        return fn
    return deco


def seq_put(b, text, beat, inst, at=0.0, g=1.0, gate=0.92, tr=0, **kw):
    """小樂句：把音符字串排進音效緩衝。beat = 一拍的秒數。"""
    for t, d, m in notes(text)[0]:
        put(b, inst(hz(m + tr), d * beat * gate, **kw), at + t * beat, g)


def stab(names, dur, decay=0.3):
    """銅管感和弦：脈衝波＋微分音柔鋸齒，快起音。"""
    n = sec(dur)
    out = np.zeros(n)
    for nm in names:
        f = nf(nm)
        out += 0.5 * osc("p25", f, n, maxh=14) + 0.4 * osc("soft", f * 1.004, n, maxh=16) + 0.3 * osc("soft", f * 0.996, n, maxh=16)
    return out / len(names) * adsr(n, 0.006, decay, 0.55, min(0.25, dur * 0.4))


def strum(names, dur, tau, gap=0.022, bright=1.0):
    """鐘琴琶音：由低到高快速帶過。"""
    b = buf(dur)
    for j, nm in enumerate(names):
        put(b, chime(sec(dur - j * gap), nf(nm), tau, bright), j * gap)
    return b / len(names) ** 0.5


def boom(r, dur=0.6, f0=120.0, f1=46.0, tau=0.2):
    """低頻轟隆（加飽和與中低頻噪音，小喇叭也聽得出來）。"""
    n = sec(dur)
    x = np.tanh(2.2 * sine(glide(n, f0, f1, 0.5)) * perc(n, 0.003, tau))
    x += 0.5 * nrm(bp(r.standard_normal(n), 60.0, 400.0)) * perc(n, 0.004, tau * 0.8)
    put(x, burst(r, 0.04, 0, 1800.0, 0.01), 0.0, 0.4)
    return x


def riser(r, dur, n0="D3", n1="D5"):
    """漸強上升：掃頻噪音＋越抖越快的上滑音。"""
    n = sec(dur)
    t = np.arange(n) / SR
    f = glide(n, nf(n0), nf(n1), 1.4)
    trem = 1.0 + 0.35 * np.sin(2.0 * np.pi * np.cumsum(9.0 + 12.0 * t / dur) / SR)
    tone = (0.6 * osc("soft", f, maxh=12) + 0.4 * osc("soft", f * 1.008, maxh=12)) * hump(n, 0.93) * trem
    return whoosh(r, n, 300.0, 6000.0, q=1.3, peak=0.93) + 0.45 * nrm(tone)


# ---------------------------------------------------------------- 介面

def _press(r, dur, f0, f1, m1, m2):
    """按鈕：滑音本體＋木頭共鳴＋極短的敲擊噪音。"""
    b = buf(dur)
    n = len(b)
    put(b, sine(glide(n, f0, f1, 0.6)) * perc(n, 0.003, dur * 0.24))
    put(b, modal(n, [(m1, 1.0, dur * 0.16), (m2, 0.45, dur * 0.08)]), 0.0, 0.55)
    put(b, burst(r, 0.012, 1500.0, 5000.0, 0.003), 0.0, 0.2)
    return b


@sfx("ui_click")
def s_ui_click(r):
    return _press(r, 0.07, 540.0, 840.0, 1250.0, 2600.0)


@sfx("ui_back")
def s_ui_back(r):
    return _press(r, 0.08, 560.0, 330.0, 830.0, 1700.0)


@sfx("ui_tab", peak=-12.0)
def s_ui_tab(r):
    b = buf(0.04)
    put(b, modal(len(b), [(1650.0, 1.0, 0.006), (3300.0, 0.4, 0.003)]))
    put(b, burst(r, 0.008, 2500.0, 7000.0, 0.002), 0.0, 0.3)
    return b


@sfx("ui_error")
def s_ui_error(r):
    b = buf(0.2)
    for at, f in ((0.0, 185.0), (0.105, 155.0)):       # 兩聲低沉的「嘟嘟」，低通後不刺耳
        n = sec(0.085)
        x = lp(0.7 * osc("square", f, n, maxh=9) + 0.4 * osc("tri", f * 2.0, n), 1400.0)
        put(b, x * adsr(n, 0.005, 0.03, 0.75, 0.02), at)
    return b


@sfx("ui_open")
def s_ui_open(r):
    b = buf(0.25)
    n = len(b)
    put(b, whoosh(r, n, 350.0, 3200.0, q=1.1, peak=0.55))
    put(b, sine(glide(n, 260.0, 780.0)) * hump(n, 0.5), 0.0, 0.18)
    return b


def coin(n, f, tau=0.13):
    """銅板：高音雙微分音＋不諧和泛音。"""
    return modal(n, [(f, 1.0, tau), (f * 1.007, 0.55, tau * 0.92), (f * 0.5, 0.25, tau * 0.3),
                     (f * 1.5, 0.35, tau * 0.6), (f * 2.52, 0.3, tau * 0.4), (f * 3.4, 0.12, tau * 0.25)])


@sfx("coin_gain", fo=0.05)
def s_coin_gain(r):
    b = buf(0.4)
    put(b, coin(len(b), nf("C#7")))
    put(b, burst(r, 0.01, 3500.0, 0, 0.003), 0.0, 0.25)
    return b


@sfx("coins_many", fo=0.08)
def s_coins_many(r):
    b = buf(1.0)
    times = (0.0, 0.10, 0.19, 0.27, 0.345, 0.415, 0.48)
    for i, (at, nm) in enumerate(zip(times, ("G6", "A6", "C7", "D7", "E7", "G7", "A7"))):
        last = i == len(times) - 1
        put(b, coin(sec(0.5 if last else 0.3), nf(nm), 0.16 if last else 0.09), at, r.uniform(0.7, 1.0))
        put(b, burst(r, 0.008, 3500.0, 0, 0.003), at, 0.18)
    return b


@sfx("crumb_gain")
def s_crumb_gain(r):
    b = buf(0.3)
    put(b, burst(r, 0.04, 2200.0, 6500.0, 0.01))                     # 酥脆的一下
    for at in np.sort(r.uniform(0.02, 0.17, 8)):                     # 碎屑顆粒
        put(b, burst(r, 0.014, 2600.0, 6500.0, 0.004), at, r.uniform(0.4, 0.8))
    for at, nm in ((0.04, "E7"), (0.095, "A7"), (0.15, "D8")):       # 小亮點
        put(b, modal(sec(0.1), [(nf(nm), 1.0, 0.016), (nf(nm) * 1.5, 0.3, 0.009)]), at, 0.24)
    return b


@sfx("buy", fo=0.06)
def s_buy(r):
    b = buf(0.55)
    for at, g, f in ((0.0, 1.0, 210.0), (0.075, 0.7, 260.0)):        # 「喀、喀」機械聲
        put(b, burst(r, 0.04, 600.0, 2800.0, 0.011), at, g * 0.8)
        n = sec(0.06)
        put(b, sine(glide(n, f, f * 0.7)) * perc(n, 0.002, 0.018), at, g * 0.6)
    f = nf("D#7")                                                    # 「鏘」收銀鈴
    put(b, modal(sec(0.42), [(f, 1.0, 0.16), (f * 1.006, 0.6, 0.15), (f * 1.34, 0.3, 0.1),
                             (f * 2.4, 0.4, 0.07), (f * 3.9, 0.15, 0.03)]), 0.13, 0.9)
    put(b, coin(sec(0.25), nf("G7"), 0.07), 0.17, 0.3)
    put(b, coin(sec(0.25), nf("A#7"), 0.07), 0.215, 0.22)
    return b


@sfx("unlock", fo=0.2)
def s_unlock(r):
    b = buf(1.1)
    run = ("D5", "E5", "G5", "A5", "B5", "D6", "E6", "G6", "A6", "B6")
    for i, nm in enumerate(run):                                     # 上行的閃亮音階
        put(b, chime(sec(0.3), nf(nm), 0.1, 0.8), i * 0.045, 0.35 + 0.05 * i)
    put(b, whoosh(r, sec(0.5), 1800.0, 7500.0, q=1.5, peak=0.85), 0.0, 0.22)
    put(b, strum(("G5", "B5", "D6", "A6"), 0.6, 0.3, 0.016, 0.7), 0.5, 1.0)   # 收在柔和的和弦
    n = sec(0.6)
    pad = sum(osc("tri", nf(nm), n) for nm in ("G4", "D5", "B5")) / 3.0
    put(b, pad * adsr(n, 0.02, 0.2, 0.5, 0.3), 0.5, 0.35)
    return reverb(b, 0.2, 0.18)


@sfx("quest_done", fo=0.12)
def s_quest_done(r):
    b = buf(0.7)
    for i, nm in enumerate(("A5", "D6", "F#6")):                     # 三音成功動機
        last = i == 2
        put(b, chime(sec(0.5 if last else 0.25), nf(nm), 0.22 if last else 0.09), i * 0.1, 0.8 + 0.1 * i)
        put(b, i_pluck(nf(nm), 0.3 if last else 0.08, 1.2), i * 0.1, 0.45)
    put(b, modal(sec(0.3), [(nf("F#7"), 1.0, 0.08)]), 0.22, 0.15)
    return reverb(b, 0.12, 0.12)


@sfx("level_up", fo=0.15, drive=1.2)
def s_level_up(r):
    b = buf(1.1)
    for i, nm in enumerate(("G4", "C5", "E5", "G5", "C6", "E6")):    # 上行琶音
        n = sec(0.075)
        f = nf(nm) * glide(n, 0.97, 1.0)
        x = 0.55 * osc("p25", f, maxh=12) + 0.5 * osc("tri", f)
        put(b, x * adsr(n, 0.004, 0.03, 0.7, 0.02), i * 0.068, 0.55 + 0.06 * i)
    t0 = 0.41
    put(b, stab(("C5", "G5", "C6", "E6", "G6"), 0.65, 0.35), t0, 1.0)  # 收在大三和弦
    put(b, strum(("C6", "E6", "G6", "C7"), 0.65, 0.3, 0.02), t0, 0.5)
    put(b, sparkles(r, 0.5, 6, ("C7", "D7", "E7", "G7", "A7")), t0 + 0.05, 0.25)
    put(b, whoosh(r, sec(0.4), 600.0, 5000.0, q=1.2, peak=0.9), 0.0, 0.15)
    return reverb(b, 0.15, 0.15)


@sfx("emote")
def s_emote(r):
    b = buf(0.12)
    n = sec(0.1)
    f = glide(n, 340.0, 1150.0, 0.55)
    put(b, (0.85 * sine(f) + 0.2 * osc("tri", f)) * perc(n, 0.003, 0.03))
    put(b, burst(r, 0.008, 1000.0, 3500.0, 0.002), 0.0, 0.2)
    return b


@sfx("dice_roll")
def s_dice_roll(r):
    b = buf(0.62)                           # 骰子在碗裡滾：一串越來越慢的硬碰聲
    t = 0.0
    gap = 0.034
    while t < 0.55:
        f = r.uniform(1500.0, 2700.0)
        put(b, modal(sec(0.05), [(f, 1.0, 0.008), (f * 1.62, 0.5, 0.005), (f * 0.48, 0.4, 0.011)]), t, r.uniform(0.5, 0.95))
        put(b, burst(r, 0.006, 1500.0, 6000.0, 0.002), t, 0.3)
        t += gap
        gap *= 1.13
    return reverb(b, 0.14, 0.09)


@sfx("dice_stop")
def s_dice_stop(r):
    b = buf(0.24)
    for at, f, g in ((0.0, 1250.0, 1.0), (0.055, 1500.0, 0.45)):
        put(b, modal(sec(0.12), [(f, 1.0, 0.016), (f * 1.7, 0.45, 0.008), (f * 0.4, 0.7, 0.026)]), at, g)
        put(b, burst(r, 0.01, 900.0, 5000.0, 0.003), at, 0.35 * g)
    return reverb(b, 0.12, 0.09)


# ---------------------------------------------------------------- 卡牌與戰鬥

@sfx("card_draw")
def s_card_draw(r):
    return whoosh(r, sec(0.18), 1800.0, 4800.0, q=0.8, peak=0.35)


@sfx("card_hover", peak=-12.0)
def s_card_hover(r):
    b = buf(0.04)
    put(b, modal(len(b), [(920.0, 1.0, 0.007), (1900.0, 0.3, 0.004)]))
    put(b, burst(r, 0.008, 0, 3000.0, 0.002), 0.0, 0.25)
    return b


@sfx("card_pick")
def s_card_pick(r):
    b = buf(0.1)
    n = len(b)
    put(b, whoosh(r, n, 1100.0, 5200.0, q=1.2, peak=0.45))
    put(b, sine(glide(n, 480.0, 1400.0)) * hump(n, 0.4), 0.0, 0.2)
    return b


@sfx("card_play")
def s_card_play(r):
    b = buf(0.25)
    put(b, whoosh(r, sec(0.2), 3400.0, 650.0, q=0.9, peak=0.45))
    put(b, burst(r, 0.06, 0, 1600.0, 0.014), 0.165, 0.55)            # 卡片落桌
    n = sec(0.07)
    put(b, sine(glide(n, 180.0, 120.0)) * perc(n, 0.002, 0.02), 0.165, 0.4)
    return b


def _thud(r, dur, f0, f1, tau, wood, knock_hi):
    """悶響：下滑的低音＋木頭共鳴＋敲擊噪音。"""
    b = buf(dur)
    n = len(b)
    put(b, np.tanh(1.4 * sine(glide(n, f0, f1, 0.5)) * perc(n, 0.002, tau)))
    put(b, modal(n, [(wood, 1.0, tau * 0.6), (wood * 1.85, 0.45, tau * 0.35)]), 0.0, 0.6)
    put(b, burst(r, 0.04, 0, knock_hi, 0.008), 0.0, 0.5)
    return b


@sfx("minion_land")
def s_minion_land(r):
    return _thud(r, 0.2, 165.0, 88.0, 0.05, 330.0, 2500.0)


@sfx("minion_land_big", fo=0.06)
def s_minion_land_big(r):
    b = _thud(r, 0.5, 150.0, 58.0, 0.1, 215.0, 1800.0)
    n = len(b)
    put(b, nrm(bp(r.standard_normal(n), 70.0, 350.0)) * perc(n, 0.006, 0.14), 0.0, 0.55)   # 低頻餘震
    put(b, sine(glide(n, 90.0, 48.0)) * perc(n, 0.004, 0.16), 0.0, 0.25)
    return b


@sfx("summon")
def s_summon(r):
    b = buf(0.2)
    n = len(b)
    t = np.arange(n) / SR
    f = 360.0 * 2.0 ** (1.35 * np.minimum(t / 0.11, 1.0))
    put(b, (0.8 * sine(f) + 0.25 * osc("tri", f * 2.0)) * perc(n, 0.004, 0.055))
    put(b, burst(r, 0.01, 900.0, 3000.0, 0.003), 0.0, 0.2)
    return b


@sfx("spell_cast", fo=0.04)
def s_spell_cast(r):
    b = buf(0.45)
    put(b, whoosh(r, sec(0.4), 450.0, 6500.0, q=1.3, peak=0.8))
    n = sec(0.36)
    t = np.arange(n) / SR
    f = glide(n, 300.0, 1250.0, 1.3) * (1.0 + 0.012 * np.sin(2.0 * np.pi * 11.0 * t))
    put(b, (0.5 * osc("soft", f, maxh=10) + 0.5 * sine(f)) * hump(n, 0.75), 0.0, 0.3)
    put(b, sparkles(r, 0.26, 7, SPK_G, 0.035), 0.18, 0.55)
    return b


@sfx("attack_swing")
def s_attack_swing(r):
    return whoosh(r, sec(0.15), 650.0, 4200.0, q=1.5, peak=0.42)


@sfx("hit_small")
def s_hit_small(r):
    b = buf(0.15)
    n = len(b)
    put(b, np.tanh(1.5 * sine(glide(n, 280.0, 110.0, 0.5)) * perc(n, 0.002, 0.03)))
    put(b, burst(r, 0.06, 900.0, 4500.0, 0.012), 0.0, 0.6)
    return b


@sfx("hit_big")
def s_hit_big(r):
    b = buf(0.35)
    n = len(b)
    put(b, np.tanh(2.2 * sine(glide(n, 230.0, 75.0, 0.45)) * perc(n, 0.002, 0.075)))
    cr = bp(r.standard_normal(n), 600.0, 3800.0) * (0.3 + crackle(r, n, 260.0)) * perc(n, 0.002, 0.08)
    put(b, nrm(cr), 0.0, 1.0)                                        # 碎裂感
    put(b, burst(r, 0.02, 2000.0, 7000.0, 0.004), 0.0, 0.4)
    return b


@sfx("hit_hero", fo=0.05)
def s_hit_hero(r):
    b = buf(0.45)
    n = len(b)
    put(b, np.tanh(1.8 * sine(glide(n, 200.0, 62.0, 0.4)) * perc(n, 0.002, 0.09)))
    put(b, burst(r, 0.14, 200.0, 1600.0, 0.05), 0.0, 0.7)
    put(b, modal(n, [(523.0, 1.0, 0.16), (527.0, 0.6, 0.15), (790.0, 0.5, 0.1), (1318.0, 0.25, 0.06)]), 0.0, 0.4)   # 餘音
    return b


@sfx("shield_block", fo=0.06, drive=1.3)
def s_shield_block(r):
    b = buf(0.45)
    n = len(b)
    put(b, lid(n, 640.0, 0.24))
    put(b, burst(r, 0.03, 1500.0, 7000.0, 0.006), 0.0, 0.4)
    m = sec(0.08)
    put(b, sine(glide(m, 200.0, 120.0)) * perc(m, 0.002, 0.02), 0.0, 0.3)
    return b


@sfx("shield_up")
def s_shield_up(r):
    b = buf(0.25)
    f = 1975.0
    put(b, modal(len(b), [(f, 1.0, 0.08), (f * 1.006, 0.5, 0.075), (f * 2.32, 0.5, 0.04), (f * 3.85, 0.25, 0.02)]))
    put(b, whoosh(r, sec(0.1), 4000.0, 8000.0, q=2.0, peak=0.3), 0.0, 0.2)
    return b


@sfx("death", fo=0.04)
def s_death(r):
    b = buf(0.4)
    n = len(b)
    f = glide(n, 560.0, 85.0, 0.7)
    put(b, (0.6 * osc("tri", f) + 0.4 * sine(f)) * perc(n, 0.004, 0.11))
    put(b, whoosh(r, n, 2600.0, 350.0, q=0.8, peak=0.12), 0.0, 0.7)
    return b


@sfx("heal", fo=0.08)
def s_heal(r):
    b = buf(0.5)
    for i, nm in enumerate(("D5", "F#5", "A5", "D6")):
        put(b, chime(sec(0.5 - i * 0.07), nf(nm), 0.16, 0.5), i * 0.07, 0.7 + 0.1 * i)
    n = len(b)
    put(b, sine(glide(n, 294.0, 330.0)) * hump(n, 0.4), 0.0, 0.3)    # 溫暖的底
    return reverb(b, 0.12, 0.12)


@sfx("buff")
def s_buff(r):
    b = buf(0.35)
    for i, nm in enumerate(("C5", "E5", "G5", "C6", "E6")):
        n = sec(0.05 if i < 4 else 0.11)
        f = nf(nm) * glide(n, 0.97, 1.0)
        x = 0.6 * osc("p25", f, maxh=10) + 0.5 * osc("tri", f)
        put(b, x * adsr(n, 0.004, 0.02, 0.7, 0.02), i * 0.058, 0.6 + 0.1 * i)
    return b


@sfx("debuff", fo=0.03)
def s_debuff(r):
    b = buf(0.35)
    n = len(b)
    t = np.arange(n) / SR
    f = glide(n, 620.0, 170.0) * (1.0 + 0.07 * np.sin(2.0 * np.pi * 17.0 * t))
    x = lp(0.6 * osc("square", f, maxh=9) + 0.5 * osc("tri", f), 2200.0)
    put(b, x * ramp(n, 0.006) * (0.35 + 0.65 * np.exp(-t / 0.12)) * tail(n, 0.1))
    return b


@sfx("freeze", fo=0.06)
def s_freeze(r):
    b = buf(0.5)
    n = len(b)
    put(b, modal(n, [(2350.0, 1.0, 0.25), (3520.0, 0.6, 0.2), (4700.0, 0.35, 0.15)], a=0.06), 0.0, 0.25)  # 結冰的高頻底
    for at in np.sort(r.uniform(0.0, 0.42, 16)):                     # 冰晶碎響
        f, tau = r.uniform(2800.0, 6500.0), r.uniform(0.008, 0.03)
        put(b, modal(sec(tau * 6), [(f, 1.0, tau), (f * 1.31, 0.5, tau * 0.7)]), at, r.uniform(0.3, 0.8))
    put(b, nrm(bp(r.standard_normal(n), 3500.0, 7500.0) * crackle(r, n, 160.0, 0.001) * hump(n, 0.35)), 0.0, 0.3)
    return b


@sfx("shatter", fo=0.04)
def s_shatter(r):
    b = buf(0.45)
    put(b, burst(r, 0.14, 2000.0, 7500.0, 0.03))
    n = sec(0.06)
    put(b, sine(glide(n, 320.0, 140.0)) * perc(n, 0.002, 0.012), 0.0, 0.6)
    for at in r.exponential(0.07, 26):                               # 碎片四散
        f, tau = r.uniform(2000.0, 6800.0), r.uniform(0.012, 0.06)
        g = r.uniform(0.25, 0.8) * np.exp(-at / 0.2)
        if at < 0.38:
            put(b, modal(sec(tau * 6), [(f, 1.0, tau), (f * 1.47, 0.5, tau * 0.6)]), at, g)
    return b


@sfx("steal")
def s_steal(r):
    b = buf(0.3)
    n = sec(0.22)
    t = np.arange(n) / SR
    f = glide(n, 520.0, 1900.0, 0.8) * (1.0 + 0.01 * np.sin(2.0 * np.pi * 14.0 * t))
    put(b, (0.8 * osc("flute", f) + 0.2 * osc("tri", f)) * adsr(n, 0.015, 0.1, 0.6, 0.05), 0.0, 0.7)   # 滑哨
    put(b, whoosh(r, sec(0.13), 1800.0, 6000.0, q=1.4, peak=0.35), 0.17, 0.9)                         # 一把抄走
    return b


@sfx("bounce", fo=0.03)
def s_bounce(r):
    b = buf(0.3)
    n = len(b)
    t = np.arange(n) / SR
    f = 200.0 * (1.0 + 0.9 * t / 0.3) + 110.0 * np.exp(-t / 0.09) * np.sin(2.0 * np.pi * 27.0 * t)
    put(b, (0.8 * osc("soft", f, maxh=14) + 0.4 * sine(f)) * perc(n, 0.004, 0.11))
    return b


@sfx("turn_start", fo=0.12)
def s_turn_start(r):
    b = buf(0.7)
    for at, nm, g in ((0.0, "F#5", 0.85), (0.17, "B5", 1.0)):        # 兩聲上揚的小鑼
        n = sec(0.7 - at)
        put(b, gong(n, nf(nm), 0.22, bend=-0.03), at, g)
        put(b, chime(n, nf(nm) * 2.0, 0.2, 0.7), at, g * 0.4)
        put(b, burst(r, 0.01, 2000.0, 6000.0, 0.003), at, 0.15)
    return reverb(b, 0.1, 0.12)


@sfx("turn_enemy", fo=0.12)
def s_turn_enemy(r):
    b = buf(0.6)
    n = len(b)
    put(b, lp(gong(n, 185.0, 0.34, bend=0.03, bright=0.8), 3200.0))  # 低沉下滑的大鑼
    put(b, burst(r, 0.05, 0, 700.0, 0.015), 0.0, 0.3)
    return reverb(b, 0.1, 0.12)


@sfx("end_turn")
def s_end_turn(r):
    b = buf(0.2)
    n = len(b)
    put(b, sine(glide(n, 210.0, 105.0, 0.5)) * perc(n, 0.002, 0.04))
    put(b, modal(n, [(430.0, 1.0, 0.028), (1010.0, 0.4, 0.012)]), 0.0, 0.5)
    put(b, burst(r, 0.012, 1500.0, 4500.0, 0.003), 0.0, 0.35)
    put(b, burst(r, 0.01, 2000.0, 5000.0, 0.002), 0.075, 0.15)       # 按鍵回彈
    return b


@sfx("power_fire", fo=0.05)
def s_power_fire(r):
    b = buf(0.4)
    n = len(b)
    hiss = bp(r.standard_normal(n), 2200.0, 7500.0) * (0.35 + crackle(r, n, 220.0, 0.003)) * perc(n, 0.012, 0.14)
    put(b, nrm(hiss))                                                # 油花滋滋
    put(b, whoosh(r, sec(0.16), 250.0, 1400.0, q=0.9, peak=0.25), 0.0, 0.6)   # 點火的「呼」
    return b


def _bubble(f0, f1, d):
    n = sec(d)
    return sine(glide(n, f0, f1, 0.6)) * perc(n, 0.004, d * 0.3)


@sfx("power_pearl")
def s_power_pearl(r):
    b = buf(0.3)
    n = sec(0.06)
    put(b, sine(glide(n, 190.0, 105.0)) * perc(n, 0.003, 0.02), 0.0, 0.8)     # 「咚」
    put(b, _bubble(330.0, 820.0, 0.09), 0.03, 1.0)
    put(b, _bubble(480.0, 1150.0, 0.08), 0.13, 0.7)
    put(b, _bubble(620.0, 1400.0, 0.06), 0.2, 0.4)
    return b


@sfx("power_bowl", fo=0.1)
def s_power_bowl(r):
    b = buf(0.5)
    f = 660.0
    put(b, modal(len(b), [(f, 1.0, 0.2), (f * 1.005, 0.5, 0.19), (f * 2.71, 0.5, 0.11),
                          (f * 5.15, 0.22, 0.05), (f * 8.1, 0.08, 0.02)]))
    put(b, burst(r, 0.012, 0, 3000.0, 0.004), 0.0, 0.25)
    return b


@sfx("power_ice", fo=0.06)
def s_power_ice(r):
    b = buf(0.4)
    f = 3140.0
    put(b, modal(len(b), [(f, 1.0, 0.11), (f * 1.005, 0.4, 0.1), (f * 1.47, 0.6, 0.07), (f * 2.09, 0.35, 0.04)]))
    put(b, burst(r, 0.01, 5000.0, 0, 0.003), 0.0, 0.5)
    for at in r.uniform(0.03, 0.2, 4):
        ff = r.uniform(4500.0, 7500.0)
        put(b, modal(sec(0.06), [(ff, 1.0, 0.01)]), at, 0.2)
    return b


@sfx("power_net", fo=0.04)
def s_power_net(r):
    b = buf(0.35)
    put(b, whoosh(r, sec(0.2), 500.0, 2600.0, q=1.0, peak=0.5))      # 咻——
    put(b, whoosh(r, sec(0.2), 2200.0, 700.0, q=1.0, peak=0.4), 0.14, 0.8)    # ——唰
    for at, f0 in ((0.06, 520.0), (0.17, 700.0), (0.25, 600.0)):     # 水泡
        put(b, _bubble(f0, f0 * 1.9, 0.05), at, 0.22)
    return b


@sfx("power_lid", fo=0.05)
def s_power_lid(r):
    b = buf(0.35)
    put(b, lid(len(b), 1040.0, 0.12, bright=0.6))
    put(b, burst(r, 0.02, 2000.0, 7000.0, 0.004), 0.0, 0.4)
    return b


@sfx("legend_enter", fo=0.25, drive=1.3)
def s_legend_enter(r):
    b = buf(1.8)
    put(b, boom(r), 0.0, 0.6)
    put(b, riser(r, 0.74), 0.06, 0.8)
    t0 = 0.8                                                         # 大三和弦亮相
    put(b, boom(r, 0.5, 105.0, 50.0, 0.16), t0, 0.5)
    put(b, stab(("D4", "A4", "D5", "F#5", "A5"), 1.0), t0, 0.9)
    put(b, strum(("D6", "F#6", "A6", "D7"), 1.0, 0.38), t0, 0.5)
    put(b, d_crash(r, 0.5), t0, 0.18)
    put(b, sparkles(r, 0.9, 12, SPK_D), t0 + 0.06, 0.3)
    return reverb(b, 0.22, 0.22)


@sfx("secret_flip", fo=0.12)
def s_secret_flip(r):
    """暗招翻開：蓋著的牌「唰」地掀起來，接一個使壞的小調兩連音和一聲悶響（中計了）。"""
    b = buf(0.95)
    put(b, whoosh(r, sec(0.16), 700.0, 5200.0, q=1.3, peak=0.8), 0.0, 0.8)       # 掀牌
    put(b, burst(r, 0.02, 1200.0, 5000.0, 0.004), 0.15, 0.5)                     # 啪
    t0 = 0.17
    put(b, boom(r, 0.32, 150.0, 60.0, 0.09), t0, 0.5)                            # 悶響
    put(b, stab(("D4", "F4", "Ab4"), 0.16, 0.12), t0, 0.75)                      # 使壞的減和弦
    put(b, stab(("D4", "F4", "A4", "D5"), 0.5, 0.2), t0 + 0.15, 0.9)             # 落在小調上
    seq_put(b, "D6:.5 A5:.5 D6:1", 0.15, i_koto, at=t0, g=0.5)                   # 撥弦點一下
    put(b, sparkles(r, 0.35, 5, ("D7", "F7", "A7")), t0 + 0.2, 0.18)
    return reverb(b, 0.2, 0.16)


@sfx("top_enter", fo=0.3, drive=1.4)
def s_top_enter(r):
    b = buf(2.5)
    put(b, boom(r, 0.8, 125.0, 44.0, 0.25), 0.0, 0.7)
    put(b, riser(r, 0.95, "D3", "A5"), 0.05, 0.9)
    for i in range(14):                                              # 越敲越急的木魚
        at = 0.25 + 0.72 * (i / 14.0) ** 0.7
        put(b, d_block(900.0 + 25.0 * i), at, 0.12 + 0.02 * i)
    # 三個和弦的號角進行：IV → V → I
    chords = ((1.0, 0.3, ("G4", "B4", "D5", "G5"), ("B5", "D6", "G6")),
              (1.28, 0.3, ("A4", "C#5", "E5", "A5"), ("C#6", "E6", "A6")),
              (1.56, 0.94, ("D4", "A4", "D5", "F#5", "A5", "D6"), ("D6", "F#6", "A6", "D7")))
    for at, d, low, high in chords:
        put(b, boom(r, 0.4, 110.0, 52.0, 0.13), at, 0.4)
        put(b, stab(low, d), at, 0.9)
        put(b, strum(high, d, 0.42 if d > 0.5 else 0.15, 0.018), at, 0.5)
    put(b, gong(sec(0.94), nf("D3"), 0.5, bend=0.02), 1.56, 0.4)
    put(b, d_crash(r, 0.7), 1.56, 0.2)
    put(b, sparkles(r, 0.95, 20, SPK_D), 1.6, 0.32)
    return reverb(b, 0.24, 0.25)


@sfx("victory", fo=0.15, drive=1.2)
def s_victory(r):
    b = buf(2.6)
    bt = 0.36
    seq_put(b, "D5:.5 G5:.5 A5:.5 B5:.75 A5:.25 B5:.5 E6:1 D6:2.7", bt, i_lead, style="bright")
    seq_put(b, "B4:.5 D5:.5 E5:.5 G5:.75 E5:.25 G5:.5 B5:1 B5:2.7", bt, i_lead, g=0.4, style="harm")
    chords = ((0.0, ("G3", "D4", "G4", "B4")), (1.5, ("C4", "E4", "G4", "C5")),
              (3.0, ("D4", "A4", "D5", "F#5")), (4.0, ("G3", "D4", "G4", "B4", "D5", "G5")))
    for at, ch in chords:
        for j, nm in enumerate(ch):
            put(b, i_pluck(nf(nm), bt * 1.2), at * bt + j * 0.012, 0.3)
    seq_put(b, "G2:1.5 C3:1.5 D3:1 G2:2.7", bt, i_bass, g=0.6, gate=0.9, style="drive")
    wb = d_block(1050.0)
    for k in (0.5, 1.5, 2.5):
        put(b, wb, k * bt, 0.35)
    sn = d_snare(r)
    for i in range(4):                                               # 小鼓帶進最後一拍
        put(b, sn, (3.0 + i * 0.25) * bt, 0.2 + 0.1 * i)
    put(b, gong(sec(1.1), nf("D5"), 0.4, bend=-0.03), 4 * bt, 0.5)
    put(b, d_crash(r, 0.6), 4 * bt, 0.2)
    put(b, sparkles(r, 0.9, 10, SPK_G), 4 * bt + 0.05, 0.22)
    return reverb(b, 0.18, 0.2)


@sfx("defeat", fo=0.25)
def s_defeat(r):
    b = buf(2.2)
    bt = 0.42
    seq_put(b, "E5:1 D5:.5 C5:.5 A4:1 G4:.5 A4:2", bt, i_lead, style="mellow")
    seq_put(b, "E4:1 D4:.5 C4:.5 A3:1 G3:.5 A3:2", bt, i_bell, g=0.3)
    for at, d, ch in ((0.0, 2.0, ("A3", "C4", "E4")), (2.0, 1.5, ("F3", "A3", "C4")), (3.5, 1.7, ("A3", "C4", "E4"))):
        for nm in ch:
            put(b, i_pad(nf(nm), d * bt), at * bt, 0.13)
    seq_put(b, "A2:2 F2:1.5 A2:1.7", bt, i_bass, g=0.45, style="soft")
    put(b, d_softdrum(r), 3.5 * bt, 0.5)
    return reverb(lp(b, 5000.0), 0.2, 0.22)


@sfx("draw_game", fo=0.2)
def s_draw_game(r):
    b = buf(1.3)
    bt = 0.3
    seq_put(b, "G5:.5 A5:.5 D5:1 E5:2.2", bt, i_lead, style="mellow")
    seq_put(b, "G4:.5 A4:.5 D4:1", bt, i_pluck, g=0.5)
    for j, nm in enumerate(("D4", "G4", "A4", "E5")):                # 掛留和弦，不解決
        put(b, i_pluck(nf(nm), 0.6), 2 * bt + j * 0.02, 0.4)
    put(b, d_block(820.0), 0.0, 0.3)
    return reverb(b, 0.18, 0.18)


# ---------------------------------------------------------------- 開包

@sfx("pack_shake", fo=0.03)
def s_pack_shake(r):
    b = buf(0.4)
    for i, at in enumerate((0.0, 0.07, 0.15, 0.22, 0.30)):           # 紙袋來回晃
        m = sec(0.085)
        x = bp(r.standard_normal(m), 1400.0 + 500.0 * (i % 2), 5200.0 + 800.0 * (i % 2))
        put(b, nrm(x * (0.4 + crackle(r, m, 400.0, 0.0015)) * hump(m, 0.3)), at, 1.0 if i % 2 == 0 else 0.7)
    return b


@sfx("pack_open", fo=0.06)
def s_pack_open(r):
    b = buf(0.6)
    n = sec(0.3)
    tear = whoosh(r, n, 1500.0, 6500.0, q=0.7, peak=0.75) * (0.3 + crackle(r, n, 600.0, 0.0012))
    put(b, nrm(tear), 0.0, 0.85)                                     # 撕開鋁箔
    put(b, whoosh(r, sec(0.32), 3800.0, 600.0, q=0.8, peak=0.08), 0.28, 1.0)   # 「噗」地噴出
    put(b, sparkles(r, 0.22, 5, SPK_G, 0.03), 0.3, 0.25)
    return b


@sfx("card_flip")
def s_card_flip(r):
    b = buf(0.18)
    put(b, whoosh(r, sec(0.1), 1200.0, 4200.0, q=1.0, peak=0.6), 0.0, 0.9)
    put(b, whoosh(r, sec(0.1), 4200.0, 1500.0, q=1.0, peak=0.3), 0.08, 1.0)
    put(b, burst(r, 0.015, 1500.0, 5000.0, 0.003), 0.095, 0.35)      # 翻面的啪
    return b


@sfx("reveal_0", peak=-6.0)
def s_reveal_0(r):
    b = buf(0.2)
    put(b, chime(len(b), nf("G5"), 0.07, 0.4))
    put(b, burst(r, 0.008, 0, 3000.0, 0.002), 0.0, 0.15)
    return b


@sfx("reveal_1", fo=0.08)
def s_reveal_1(r):
    b = buf(0.5)
    put(b, chime(len(b), nf("D6"), 0.18, 1.0))
    put(b, chime(len(b), nf("G5"), 0.12, 0.4), 0.0, 0.3)
    put(b, modal(sec(0.3), [(nf("A7"), 1.0, 0.06), (nf("A7") * 2.0, 0.25, 0.03)]), 0.07, 0.3)   # 一顆亮點
    return reverb(b, 0.1, 0.12)


@sfx("reveal_2", fo=0.15)
def s_reveal_2(r):
    b = buf(0.9)
    put(b, strum(("G5", "B5", "D6", "G6"), 0.9, 0.32, 0.028))
    n = len(b)
    pad = (osc("tri", nf("G4"), n) + osc("tri", nf("D5"), n)) * 0.5
    put(b, pad * adsr(n, 0.01, 0.3, 0.4, 0.3), 0.0, 0.25)
    put(b, sparkles(r, 0.5, 4, SPK_G), 0.12, 0.3)
    return reverb(b, 0.16, 0.16)


@sfx("reveal_3", fo=0.25, drive=1.2)
def s_reveal_3(r):
    b = buf(1.6)
    put(b, boom(r, 0.4, 110.0, 52.0, 0.13), 0.0, 0.45)
    for i, nm in enumerate(("D6", "G6", "B6")):                      # 三音上行動機
        put(b, chime(sec(0.5), nf(nm), 0.14), i * 0.11, 0.7)
        put(b, i_pluck(nf(nm) * 0.5, 0.09, 1.2), i * 0.11, 0.35)
    t0 = 0.36
    put(b, stab(("G4", "D5", "G5", "B5", "D6"), 1.1), t0, 0.8)
    put(b, strum(("G6", "B6", "D7"), 1.1, 0.4, 0.02), t0, 0.55)
    put(b, sparkles(r, 0.95, 9, SPK_G), t0 + 0.08, 0.3)
    return reverb(b, 0.2, 0.2)


@sfx("reveal_4", fo=0.3, drive=1.4)
def s_reveal_4(r):
    b = buf(2.3)
    put(b, boom(r, 0.7, 125.0, 46.0, 0.22), 0.0, 0.7)
    put(b, riser(r, 0.26, "G3", "D5"), 0.02, 0.4)
    for i, nm in enumerate(("D6", "G6", "B6", "D7")):                # 四音動機＋下方和聲
        at = 0.28 + i * 0.1
        put(b, chime(sec(0.5), nf(nm), 0.14), at, 0.7)
        put(b, chime(sec(0.5), nf(nm) * 2.0 ** (-4 / 12.0 if i % 2 else -5 / 12.0), 0.12, 0.6), at, 0.3)
        put(b, i_pluck(nf(nm) * 0.5, 0.08, 1.2), at, 0.35)
    put(b, stab(("C4", "G4", "C5", "E5", "G5", "D6"), 0.34), 0.70, 0.8)          # IVadd9
    put(b, strum(("E6", "G6", "D7"), 0.34, 0.16, 0.018), 0.70, 0.5)
    t0 = 1.0                                                         # 盛大收在主和弦
    put(b, boom(r, 0.5, 110.0, 50.0, 0.16), t0, 0.45)
    put(b, stab(("G3", "D4", "G4", "B4", "D5", "G5", "B5"), 1.25, 0.4), t0, 0.9)
    put(b, strum(("G6", "B6", "D7", "G7"), 1.25, 0.45, 0.02), t0, 0.6)
    put(b, gong(sec(1.2), nf("G3"), 0.5, bend=0.02), t0, 0.35)
    put(b, d_ding(), t0, 0.18)
    put(b, d_crash(r, 0.8), t0, 0.2)
    put(b, sparkles(r, 1.3, 24, SPK_G, 0.06), t0 + 0.05, 0.34)
    return reverb(b, 0.24, 0.25)


def finish_sfx(x, peak_db, fo, drive=0.0):
    """音效收尾：去直流、柔化高頻、（可選）軟飽和、頭尾淡入淡出、峰值正規化。"""
    x = lp(hp(x - np.mean(x), 30.0), 9000.0)
    if drive:                                   # 大場面音效：壓一點峰值，讓本體更飽滿
        x = np.tanh(drive * nrm(x))
    n = len(x)
    w = ramp(n, 0.002) * tail(n, max(fo, 0.010))
    x = x * w
    x -= w * (np.sum(x) / np.sum(w))            # 扣掉殘餘直流，同時保持頭尾為零
    x *= 10.0 ** (peak_db / 20.0) / np.max(np.abs(x))
    rms = np.sqrt(np.mean(x * x))               # 持續音太響時，以 RMS −12 dBFS 為上限
    return x * min(1.0, 10.0 ** (-12.0 / 20.0) / rms)


# ============================================================ 音樂引擎

def circ_filter(x, hp_fc=None, lp_fc=None, lp_order=2):
    """頻域的循環濾波（零相位），不破壞首尾相接。"""
    n = len(x)
    f = np.fft.rfftfreq(n, 1.0 / SR)
    g = np.ones_like(f)
    if hp_fc:
        q = (f / hp_fc) ** 2
        g *= q / np.sqrt(1.0 + q * q)
    if lp_fc:
        g *= 1.0 / np.sqrt(1.0 + (f / lp_fc) ** (2 * lp_order))
    return np.fft.irfft(np.fft.rfft(x) * g, n)


def circ_conv(x, ir):
    """循環摺積：殘響尾巴會繞回開頭。"""
    n = len(x)
    return np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(ir, n), n)


def act_rms(x):
    """只算有聲音的部分的 RMS（讓稀疏的聲部也能合理配音量）。"""
    a = np.abs(x)
    return float(np.sqrt(np.mean(x[a > a.max() * 1e-3] ** 2)))


def soft_limit(x, th, ceil):
    """軟膝限幅：門檻以下不動，以上用 tanh 壓到 ceil 以內。"""
    a = np.abs(x)
    over = a > th
    y = x.copy()
    y[over] = np.sign(x[over]) * (th + (ceil - th) * np.tanh((a[over] - th) / (ceil - th)))
    return y


_CACHE = {}


def cached(fn, f, dur, **kw):
    key = (fn.__name__, round(f, 3), round(dur, 5), tuple(sorted(kw.items())))
    x = _CACHE.get(key)
    if x is None:
        x = _CACHE[key] = fn(f, dur, **kw)
    return x


VEL = {"x": 1.0, "o": 0.45, "X": 1.2}


class Song:
    """整數小節的循環樂曲；所有音符、回音、殘響的尾巴都繞回開頭。"""

    def __init__(self, name, bpm, bars):
        self.rng = seed_rng(name)
        self.bpm = bpm
        self.beat = 60.0 / bpm                    # 一拍秒數
        self.spb = self.beat * SR                 # 一拍取樣數
        self.n = int(round(bars * 4 * self.spb))
        self.bus = {}

    def put(self, bus, x, beat, g=1.0):
        b = self.bus.get(bus)
        if b is None:
            b = self.bus[bus] = np.zeros(self.n)
        i = int(round(beat * self.spb)) % self.n
        k = min(len(x), self.n - i)
        b[i:i + k] += g * x[:k]
        if k < len(x):                            # 超出結尾 → 疊回開頭
            b[:len(x) - k] += g * x[k:]

    def line(self, bus, inst, bar, text, g=1.0, gate=0.92, tr=0, **kw):
        """從第 bar 小節開始排一段旋律（必須剛好是整數小節）。"""
        ev, total = notes(text)
        assert total > 0 and abs(total / 4 - round(total / 4)) < 1e-9, text
        for t, d, m in ev:
            self.put(bus, cached(inst, hz(m + tr), d * self.beat * gate, **kw), (bar - 1) * 4 + t, g)

    def hits(self, hit, bar, pattern, g=1.0):
        """鼓的節奏型：16 格字串，x 一般、o 輕、X 重；力度微幅隨機。"""
        for i, ch in enumerate(pattern):
            v = VEL.get(ch)
            if v:
                self.put("drums", hit, (bar - 1) * 4 + i * 0.25, g * v * (0.94 + 0.12 * self.rng.random()))

    def mix(self, levels, echo=(), sends=None, rev_tau=0.2, rev_mix=0.22, rms_db=-18.5):
        """levels：各旋律聲部的相對音量（以有聲 RMS 為準）；鼓組已是絕對音量。"""
        sends = sends or {}
        out = np.zeros(self.n)
        send = np.zeros(self.n)
        for name, g in levels.items():
            b = self.bus[name] / act_rms(self.bus[name]) * g
            if name in echo:                      # 附點八分音符的循環回音
                wet = circ_filter(b, lp_fc=3200.0)
                d = int(round(0.75 * self.spb))
                for k in range(1, 5):
                    b = b + 0.42 * 0.4 ** (k - 1) * np.roll(wet, k * d)
            out += b
            send += b * sends.get(name, 0.0)
        if "drums" in self.bus:
            out += self.bus["drums"]
            send += self.bus["drums"] * sends.get("drums", 0.0)
        out += rev_mix * circ_conv(send, make_ir(rev_tau))
        # 母帶：去直流＋柔化高頻（循環式），定 RMS，再軟限幅到 -6 dBFS 以內
        out = circ_filter(out, 30.0, 9000.0)
        ceil = 10.0 ** (-6.1 / 20.0)
        for _ in range(2):
            out = soft_limit(out * (10.0 ** (rms_db / 20.0) / np.sqrt(np.mean(out * out))), ceil * 0.7, ceil)
        return out


def bars_of(text):
    return [c.split(",") for c in text.replace("|", " ").split()]


def fifth_of(m, top):
    return m + 7 if m + 7 <= top else m - 5


# ---------------------------------------------------------------- 選單：夜市散步

def music_menu():
    """G 大調五聲，92 BPM，16 小節：A1 A2（加小鐘對旋律）B（高音域、打擊變少）A3。"""
    S = Song("music_menu", 92, 16)
    r = S.rng
    CH = {"G": ("G2", ("G3", "B3", "D4", "G4")), "Em": ("E2", ("E3", "G3", "B3", "E4")),
          "C": ("C3", ("E3", "G3", "C4", "E4")), "D": ("D3", ("D3", "A3", "D4", "E4"))}
    prog = bars_of("G Em C D | G Em C,D G | Em C G D | G Em C,D G,D")

    head = "B4:.5 D5:1 G5:.5 E5:1.5 D5:.5"
    S.line("lead", i_lead, 1, head + " | B4:.5 A4:.5 B4:1.5 -:.5 G4:.5 A4:.5 | "
           "B4:.5 D5:1 A5:.5 G5:1.5 E5:.5 | D5:.5 E5:.5 D5:2 -:1")
    S.line("lead", i_lead, 5, head + " | B4:.5 A4:.5 B4:1 E5:1 D5:.5 B4:.5 | "
           "E5:1 G5:.5 A5:.5 G5:.5 E5:.5 D5:1 | B4:.5 A4:.5 G4:2 -:1")
    S.line("lead", i_lead, 9, "B5:2 A5:.5 G5:.5 E5:1 | G5:1.5 E5:.5 D5:1 E5:1 | "
           "D5:.5 E5:.5 G5:1 B5:1.5 A5:.5 | A5:2 -:.5 D5:.5 E5:.5 G5:.5")
    S.line("lead", i_lead, 13, head + " | B4:.5 A4:.5 B4:1.5 -:.5 B4:.5 D5:.5 | "
           "E5:1 D5:.5 E5:.5 G5:1 A5:.5 G5:.5 | E5:.5 D5:.5 G5:1.5 -:1.5")
    # 對旋律：在主旋律換氣的地方接話
    S.line("bell", i_bell, 5, "-:2 B5:1 A5:1 | G5:2 -:2 | -:2 B5:1 D6:1 | -:1 B5:.5 D6:.5 G6:1.5 -:.5")
    S.line("bell", i_bell, 13, "-:2 G5:1 A5:1 | B5:2 -:2 | -:2 D6:1 B5:1 | -:2 B5:.5 A5:.5 B5:.5 D6:.5")

    kit = {"hi": d_block(1180.0), "lo": d_block(790.0), "sh": d_shaker(r), "dr": d_softdrum(r), "ding": d_ding()}
    for bi, chs in enumerate(prog):
        bar = bi + 1
        mid = 9 <= bar <= 12
        arp = (0, 1, 2, 3, None, 2, 3, None) if mid else (0, 2, 3, 2, 1, 2, 3, 2)
        for k in range(8):                                           # 撥弦分解和弦
            tones = CH[chs[k * len(chs) // 8]][1]
            if arp[k] is not None:
                S.put("pluck", cached(i_pluck, nf(tones[arp[k]]), S.beat * 0.5), bi * 4 + k * 0.5, 1.0 if k % 2 == 0 else 0.72)
        if len(chs) == 1:                                            # 低音：根音、根音、五度、根音
            m = midi(CH[chs[0]][0])
            for t, d, mm in ((0, 1.5, m), (1.5, 0.5, m), (2, 1, fifth_of(m, midi("D3"))), (3, 1, m)):
                S.put("bass", cached(i_bass, hz(mm), d * S.beat * 0.85, style="soft"), bi * 4 + t)
        else:
            for j, c in enumerate(chs):
                for t, d in ((0, 1.5), (1.5, 0.5)):
                    S.put("bass", cached(i_bass, nf(CH[c][0]), d * S.beat * 0.85, style="soft"), bi * 4 + j * 2 + t)
        span = 4.0 / len(chs)
        for j, c in enumerate(chs):                                  # 鋪底長音
            for nm in CH[c][1][1:]:
                S.put("pad", cached(i_pad, nf(nm), span * S.beat), bi * 4 + j * span)
        # 打擊：木魚＋沙鈴＋小手鼓；B 段前兩小節只留木魚，每四小節一個小過門
        S.hits(kit["hi"], bar, "....x.......x...", 2.0)
        S.hits(kit["lo"], bar, "......x.......o." if bar % 2 else "..........x.....", 1.8)
        if bar not in (9, 10):
            S.hits(kit["sh"], bar, "o.x.o.x.o.x.o.x.", 0.9)
            S.hits(kit["dr"], bar, "x.........o.....", 1.4)
        if bar in (4, 12):
            S.hits(kit["hi"], bar, "..............x.", 1.9)
            S.hits(kit["lo"], bar, ".............x.x", 1.7)
        if bar in (8, 16):
            S.hits(kit["hi"], bar, "..........x...xx", 1.9)
            S.hits(kit["lo"], bar, "...........x.x..", 1.7)
            S.hits(kit["dr"], bar, "..............x.", 1.5)
        if bar in (1, 9, 13):
            S.put("drums", kit["ding"], bi * 4, 1.0)
    return S.mix({"lead": 1.0, "bell": 0.42, "pluck": 0.6, "bass": 0.7, "pad": 0.25}, echo=("lead",),
                 sends={"lead": 0.9, "bell": 1.0, "pluck": 0.5, "drums": 0.25}, rev_tau=0.22, rev_mix=0.24, rms_db=-19.5)


# ---------------------------------------------------------------- 戰鬥／魔王共用動機

MOTIF_1 = "E5:.5 G5:.5 A5:1 G5:.25 E5:.25 D5:.5 E5:1"       # 呼喚句（魔王曲移低五度沿用）
MOTIF_2 = "G5:.5 A5:.5 C6:1 A5:.5 G5:.5 -:1"
MOTIF_2B = "G5:.5 A5:.5 C6:.5 D6:.5 C6:.5 A5:.5 G5:.5 E5:.5"


def music_battle():
    """A 小調五聲，132 BPM，24 小節：A（呼喚／回應）B（長音、半拍子鼓、第 16 小節抽鼓）A'（加和聲）。"""
    S = Song("music_battle", 132, 24)
    r = S.rng
    CH = {"Am": ("A2", ("A3", "C4", "E4", "A4")), "C": ("C3", ("C4", "E4", "G4", "C5")),
          "G": ("G2", ("G3", "B3", "D4", "G4")), "F": ("F2", ("F3", "A3", "C4", "F4")),
          "Em": ("E2", ("E3", "G3", "B3", "E4")), "E4": ("E2", ("E3", "A3", "B3", "E4"))}
    prog = bars_of("Am Am C G | Am Am F,G Am | F G Am Am | F G Em E4 | Am Am C G | Am Am F,G Am")
    ans1 = "C5:.5 D5:.5 E5:.5 G5:.5 E5:.5 D5:.5 C5:1"
    ans3 = "A5:.5 G5:.5 E5:.5 D5:.5 C5:.5 D5:.5 E5:.5 G5:.5"

    # 主奏（呼喚）
    S.line("lead", i_lead, 1, MOTIF_1 + " | " + MOTIF_2, style="bright")
    S.line("lead", i_lead, 5, MOTIF_1 + " | " + MOTIF_2B, style="bright")
    S.line("lead", i_lead, 8, "A5:2 -:2", style="bright")
    S.line("lead", i_lead, 9, "A5:2 C6:1 A5:1 | G5:1.5 D5:.5 G5:1 A5:1 | E5:.5 G5:.5 A5:2 -:1", style="bright")
    S.line("lead", i_lead, 13, "A5:2 C6:1 D6:1 | D6:1.5 C6:.5 A5:1 G5:1 | E5:1 G5:1 E5:.5 D5:.5 E5:1 | E5:2 -:2", style="bright")
    S.line("lead", i_lead, 17, MOTIF_1 + " | " + MOTIF_2, style="bright")
    S.line("lead", i_lead, 21, MOTIF_1 + " | " + MOTIF_2B, style="bright")
    S.line("lead", i_lead, 24, "A5:1.5 E5:.5 A5:1 -:1", style="bright")
    # 撥弦（回應）
    S.line("ans", i_koto, 3, ans1 + " | D5:1 G4:.5 A4:.5 G4:1 -:1")
    S.line("ans", i_koto, 7, ans3 + " | -:2 A4:.5 C5:.5 E5:.5 G5:.5")
    S.line("ans", i_koto, 12, "A4:.5 C5:.5 D5:.5 E5:.5 G5:.5 E5:.5 D5:.5 C5:.5")
    S.line("ans", i_koto, 19, ans1 + " | D5:1 G4:.5 A4:.5 C5:.5 D5:.5 E5:.5 G5:.5")
    S.line("ans", i_koto, 23, ans3)
    # A' 的下方和聲
    harm1 = "C5:.5 E5:.5 E5:1 E5:.25 C5:.25 A4:.5 C5:1"
    S.line("harm", i_lead, 17, harm1 + " | E5:.5 E5:.5 G5:1 E5:.5 D5:.5 -:1", style="harm")
    S.line("harm", i_lead, 21, harm1 + " | E5:.5 E5:.5 G5:.5 A5:.5 G5:.5 E5:.5 D5:.5 C5:.5", style="harm")

    kit = {"k": d_kick(r), "s": d_snare(r), "h": d_hat(r), "oh": d_hat(r, True), "th": d_tom(r, 175.0),
           "tl": d_tom(r, 120.0), "wb": d_block(1180.0), "sh": d_shaker(r), "cr": d_crash(r),
           "gong": nrm(gong(sec(1.4), nf("A4"), 0.45, bend=-0.03))}
    for bi, chs in enumerate(prog):
        bar = bi + 1
        odd = bar % 2 == 1
        sec_b = 9 <= bar <= 16
        # 低音
        if bar == 16:
            S.put("bass", cached(i_bass, nf("E2"), 3.6 * S.beat, style="drive"), bi * 4)
        elif sec_b:
            m = midi(CH[chs[0]][0])
            for t, d, mm in ((0, 1.5, m), (1.5, 1.5, m), (3, 1, fifth_of(m, midi("E3")))):
                S.put("bass", cached(i_bass, hz(mm), d * S.beat * 0.8, style="drive"), bi * 4 + t)
        else:
            for k in range(8):                                       # 八分音符驅動：根、根、高八度…
                m = midi(CH[chs[k * len(chs) // 8]][0])
                if len(chs) == 1:
                    mm = (m, m, m + 12, m, m, m + 12, m, fifth_of(m, midi("E3")))[k]
                else:
                    mm = (m, m, m + 12, m)[k % 4]
                S.put("bass", cached(i_bass, hz(mm), 0.5 * S.beat * 0.8, style="drive"), bi * 4 + k * 0.5,
                      1.0 if k % 2 == 0 else 0.8)
        # 撥弦固定音型
        if bar != 16:
            arp = (0, None, 2, 3, None, 2, 1, None) if sec_b else (0, 2, 3, 2, 1, 2, 3, 2)
            for k in range(8):
                tones = CH[chs[k * len(chs) // 8]][1]
                if arp[k] is not None:
                    S.put("pluck", cached(i_pluck, nf(tones[arp[k]]), S.beat * 0.4), bi * 4 + k * 0.5,
                          1.0 if k % 2 == 0 else 0.7)
        if sec_b:                                                    # B 段才有鋪底
            for nm in CH[chs[0]][1][1:]:
                S.put("pad", cached(i_pad, nf(nm), 4 * S.beat), bi * 4)
        # 鼓
        if bar == 16:                                                # 抽鼓：只剩小鼓滾奏漸強
            S.hits(kit["k"], bar, "x...............", 2.8)
            for i in range(4, 16):
                S.put("drums", kit["s"], bi * 4 + i * 0.25, 2.6 * (0.2 + 0.8 * (i - 4) / 11.0) ** 1.3)
            S.put("drums", whoosh(r, sec(2 * S.beat), 800.0, 6000.0, q=1.2, peak=0.95), bi * 4 + 2, 1.1)
        elif sec_b:
            S.hits(kit["k"], bar, "x.........x.....", 2.8)
            S.hits(kit["s"], bar, "........x.......", 2.6)
            S.hits(kit["h"], bar, "x...x...x...x...", 1.2)
            S.hits(kit["sh"], bar, "..x...x...x...x.", 1.0)
            S.hits(kit["wb"], bar, "......x........." if odd else "......x..x......", 1.3)
            if bar == 12:
                S.hits(kit["th"], bar, "............x...", 2.2)
                S.hits(kit["tl"], bar, "..............x.", 2.2)
        else:
            last = bar in (8, 24)
            S.hits(kit["k"], bar, "x.....x.x......." if odd or last else "x.....x.x.....x.", 2.8)
            S.hits(kit["s"], bar, "....x..........." if last else ("....x.......x..." if odd else "....x..o....x..."), 2.6)
            S.hits(kit["h"], bar, "x.o.x.o.x.o.xoxo" if bar >= 17 else "x.o.x.o.x.o.x.o.", 1.2)
            if not odd and not last:
                S.hits(kit["oh"], bar, "..............x.", 1.0)
            if bar >= 17:
                S.hits(kit["wb"], bar, "...x..x......x..", 1.1)
            if bar in (4, 20):
                S.hits(kit["s"], bar, "..............oo", 2.6)
            if last:                                                 # 筒鼓過門
                S.hits(kit["th"], bar, "..........x.x...", 2.3)
                S.hits(kit["tl"], bar, "............x.xx", 2.3)
        if bar in (1, 9, 17):                                        # 段落開頭的小鑼
            S.put("drums", kit["gong"], bi * 4, 1.7)
            S.put("drums", kit["cr"], bi * 4, 0.9)
    return S.mix({"lead": 1.0, "ans": 0.7, "harm": 0.45, "pluck": 0.4, "bass": 0.8, "pad": 0.25},
                 echo=("lead", "ans"), sends={"lead": 0.8, "ans": 0.8, "harm": 0.6, "pluck": 0.4, "drums": 0.12},
                 rev_tau=0.18, rev_mix=0.2)


def music_boss():
    """D 小調五聲＋降二級(Eb)與三全音(Ab)，150 BPM，24 小節；沿用戰鬥曲動機（移低五度），鼓與低音更重。"""
    S = Song("music_boss", 150, 24)
    r = S.rng
    CH = {"Dm": ("D2", ("D3", "F3", "A3", "D4")), "Bb": ("Bb2", ("D3", "F3", "Bb3", "D4")),
          "Gm": ("G2", ("D3", "G3", "Bb3", "D4")), "Eb": ("Eb2", ("Eb3", "G3", "Bb3", "Eb4")),
          "A": ("A2", ("E3", "A3", "E4", "A4")), "C": ("C3", ("E3", "G3", "C4", "E4"))}
    prog = bars_of("Dm Dm Bb Gm | Dm Dm Eb A | Gm Gm Bb C | Gm Gm Eb A | Dm Dm Bb Gm | Dm Dm Eb A")
    dark1 = "D5:.5 Eb5:.5 D5:.5 C5:.5 A4:.5 Ab4:.5 G4:1"             # 帶降二級與三全音的回應句
    nea = "Bb4:.5 G4:.5 Bb4:.5 Eb5:1 D5:.5 Bb4:.5 G4:.5"

    # 主奏：A 段用原動機移低五度；A' 再高八度並加和聲
    S.line("lead", i_lead, 1, MOTIF_1 + " | " + MOTIF_2, tr=-7, style="boss")
    S.line("lead", i_lead, 5, MOTIF_1 + " | " + MOTIF_2B, tr=-7, style="boss")
    S.line("lead", i_lead, 8, "A4:1.5 -:.5 A4:.25 A4:.25 A4:.5 E5:1", style="boss")
    S.line("lead", i_lead, 9, "G5:2 F5:.5 D5:.5 F5:1 | G5:1.5 A5:.5 G5:1 D5:1 | F5:2 D5:1 F5:1 | G5:1.5 C5:.5 G5:1 A5:1", style="boss")
    S.line("lead", i_lead, 13, "A5:.5 G5:.5 D5:1 A5:.5 G5:.5 D5:1 | A5:.5 G5:.5 D5:.5 F5:.5 G5:1 A5:1 | "
           "Bb5:1.5 G5:.5 Eb5:1 G5:1 | A5:2 -:2", style="boss")
    S.line("lead", i_lead, 17, MOTIF_1 + " | " + MOTIF_2, tr=5, style="boss")
    S.line("lead", i_lead, 21, MOTIF_1 + " | " + MOTIF_2B, tr=5, style="boss")
    S.line("lead", i_lead, 24, "A5:1 -:.5 A5:.5 -:.5 A5:.5 E5:.5 A5:.5", style="boss")
    S.line("ans", i_koto, 3, dark1 + " | F4:.5 G4:.5 A4:1 Ab4:.5 G4:.5 -:1")
    S.line("ans", i_koto, 7, nea)
    S.line("ans", i_koto, 16, "-:2 A4:.5 Ab4:.5 A4:.5 Ab4:.5")
    S.line("ans", i_koto, 19, dark1 + " | F4:.5 G4:.5 A4:.5 C5:.5 D5:.5 Eb5:.5 D5:1")
    S.line("ans", i_koto, 23, "Eb5:.5 G5:.5 Bb5:.5 Eb6:.5 D6:.5 Bb5:.5 G5:.5 Eb5:.5")
    harm1 = "F5:.5 A5:.5 A5:1 A5:.25 F5:.25 D5:.5 F5:1"
    S.line("harm", i_lead, 17, harm1 + " | A5:.5 A5:.5 C6:1 A5:.5 G5:.5 -:1", style="harm")
    S.line("harm", i_lead, 21, harm1 + " | A5:.5 A5:.5 C6:.5 D6:.5 C6:.5 A5:.5 G5:.5 F5:.5", style="harm")

    kit = {"k": d_kick(r, True), "s": d_snare(r, True), "h": d_hat(r), "oh": d_hat(r, True),
           "th": d_tom(r, 200.0), "tm": d_tom(r, 150.0), "tl": d_tom(r, 112.0), "cr": d_crash(r, 1.1),
           "gong": nrm(gong(sec(2.0), nf("D3"), 0.7, bend=0.025))}
    for bi, chs in enumerate(prog):
        bar = bi + 1
        odd = bar % 2 == 1
        sec_b = 9 <= bar <= 16
        ch = chs[0]
        m = midi(CH[ch][0])
        # 低音
        if bar == 16:
            S.put("bass", cached(i_bass, hz(m), 3.7 * S.beat, style="boss"), bi * 4, 0.9)
        elif sec_b:                                                  # B 段：八度跳動
            for k in range(8):
                mm = (m, m, m + 12, m, m, m + 12, m, m + 12)[k]
                S.put("bass", cached(i_bass, hz(mm), 0.5 * S.beat * 0.8, style="boss"), bi * 4 + k * 0.5,
                      1.0 if k % 2 == 0 else 0.8)
        else:                                                        # A 段：急促的「噠.噠噠」＋半音逼近
            if ch == "Dm":
                tail_notes = (m + 3, m + 1) if odd else (m + 6, m + 5)
            else:
                tail_notes = (fifth_of(m, midi("E3")), m)
            for st in (0, 2, 3, 4, 6, 7, 8, 10, 11):
                on = st % 4 == 0
                S.put("bass", cached(i_bass, hz(m), (0.5 if on else 0.25) * S.beat * 0.8, style="boss"),
                      bi * 4 + st * 0.25, 1.0 if on else 0.72)
            for st, mm in zip((12, 14), tail_notes):
                S.put("bass", cached(i_bass, hz(mm), 0.5 * S.beat * 0.8, style="boss"), bi * 4 + st * 0.25)
        # 撥弦：A 段八分音符、A' 十六分音符；B 段改成反拍和弦
        tones = CH[ch][1]
        if bar == 16:
            pass
        elif sec_b:
            for k in (1, 3, 5, 7):
                for nm in tones[1:]:
                    S.put("pluck", cached(i_pluck, nf(nm) * 2.0, S.beat * 0.2, bright=1.3), bi * 4 + k * 0.5, 0.8)
        elif bar >= 17:
            for k in range(16):
                S.put("pluck", cached(i_pluck, nf(tones[(0, 2, 3, 2)[k % 4]]) * 2.0, S.beat * 0.2), bi * 4 + k * 0.25,
                      1.0 if k % 4 == 0 else 0.6)
        else:
            for k in range(8):
                S.put("pluck", cached(i_pluck, nf(tones[(0, 2, 3, 2, 1, 2, 3, 2)[k]]), S.beat * 0.4), bi * 4 + k * 0.5,
                      1.0 if k % 2 == 0 else 0.7)
        if sec_b:
            for nm in tones[1:]:
                S.put("pad", cached(i_pad, nf(nm), 4 * S.beat), bi * 4)
        # 鼓
        if bar == 16:                                                # 抽鼓：滾奏漸強＋上升噪音
            S.hits(kit["k"], bar, "x...............", 2.7)
            for i in range(16):
                S.put("drums", kit["s"], bi * 4 + i * 0.25, 3.0 * (0.15 + 0.85 * i / 15.0) ** 1.4)
            S.hits(kit["tm"], bar, "............x.x.", 2.4)
            S.hits(kit["tl"], bar, ".............x.x", 2.4)
            S.put("drums", whoosh(r, sec(3 * S.beat), 600.0, 6500.0, q=1.2, peak=0.95), bi * 4 + 1, 1.2)
        elif sec_b:                                                  # B 段：切分大鼓＋半拍子小鼓＋筒鼓
            S.hits(kit["k"], bar, "x..x..x....x..x.", 2.7)
            S.hits(kit["s"], bar, "........x.......", 2.8)
            S.hits(kit["h"], bar, "x.x.x.x.x.x.x.x.", 1.1)
            S.hits(kit["tl"], bar, "..............x." if odd else "............x.x.", 2.2)
            if bar == 12:
                S.hits(kit["th"], bar, "..........x.x...", 2.4)
        else:
            last = bar in (8, 24)
            S.hits(kit["k"], bar, "x...x...x......." if last else ("x...x...x...x..." if odd else "x...x...x...x.x."), 2.7)
            S.hits(kit["s"], bar, "....x.....x....." if last else ("....x.......x..." if odd else "....x..o....x..o"), 2.8)
            S.hits(kit["h"], bar, "x.xxx.xxx.xxx.xx" if bar >= 17 else "x.oxx.oxx.oxx.ox", 1.1)
            if not odd and not last:
                S.hits(kit["oh"], bar, "..............x.", 1.0)
            if bar in (4, 20):
                S.hits(kit["tm"], bar, "..............xx", 2.2)
            if last:                                                 # 高中低筒鼓一路滾下來
                S.hits(kit["th"], bar, "...........xx...", 2.6)
                S.hits(kit["tm"], bar, ".............xx.", 2.6)
                S.hits(kit["tl"], bar, "...............x", 2.6)
        if bar in (1, 9, 17):                                        # 段落開頭的大鑼
            S.put("drums", kit["gong"], bi * 4, 1.7)
            S.put("drums", kit["cr"], bi * 4, 1.1)
        if bar == 21:
            S.put("drums", kit["cr"], bi * 4, 0.9)
    return S.mix({"lead": 1.0, "ans": 0.7, "harm": 0.42, "pluck": 0.4, "bass": 0.85, "pad": 0.25},
                 echo=("lead", "ans"), sends={"lead": 0.8, "ans": 0.8, "harm": 0.6, "pluck": 0.4, "drums": 0.12},
                 rev_tau=0.18, rev_mix=0.2, rms_db=-18.3)


# ---------------------------------------------------------------- 夜市黑白切：巷子裡東挑西揀

def music_cut():
    """D 多利亞調式，112 BPM，16 小節：A A'（走路低音、搖擺的鈸）B（長音、鼓變少）A''（加小鐘）。"""
    S = Song("music_cut", 112, 16)
    r = S.rng
    CH = {"Dm": ("D2", ("D3", "F3", "A3", "C4")), "G": ("G2", ("G3", "B3", "D4", "F4")),
          "F": ("F2", ("F3", "A3", "C4", "E4")), "C": ("C3", ("C3", "E3", "G3", "C4")),
          "Am": ("A2", ("A3", "C4", "E4", "G4")), "As": ("A2", ("A3", "D4", "E4", "A4"))}
    WALK = {"Dm": (0, 7, 9, 10), "G": (0, 7, 9, 10), "F": (0, 7, 9, 7), "C": (0, 7, 9, 7), "Am": (0, 7, 10, 7), "As": (0, 7, 10, 7)}
    prog = bars_of("Dm G Dm G | Dm G F,C Dm | F C Dm Am | Dm G F,As Dm,As")
    head = "D5:.5 F5:.5 -:.5 A5:.5 G5:.5 F5:.5 D5:1"
    # 主奏：撥弦，句子中間故意空半拍（東張西望）
    S.line("lead", i_koto, 1, head + " | B4:.5 D5:.5 -:.5 G5:.5 F5:1 D5:1 | "
           "D5:.5 F5:.5 -:.5 A5:.5 C6:.5 A5:.5 G5:1 | F5:.5 G5:.5 F5:.5 D5:.5 B4:1 -:1")
    S.line("lead", i_koto, 5, head + " | B4:.5 D5:.5 -:.5 G5:.5 A5:1 B5:1 | "
           "C6:1 A5:.5 F5:.5 G5:1 E5:.5 C5:.5 | D5:1.5 A4:.5 D5:1 -:1")
    S.line("lead", i_koto, 13, head + " | B4:.5 D5:.5 -:.5 G5:.5 F5:.5 G5:.5 A5:1 | "
           "C6:.5 A5:.5 F5:.5 A5:.5 E5:1 A5:1 | D5:1.5 -:.5 A4:.5 C5:.5 E5:1")
    # B 段換成笛子的長音
    S.line("flute", i_lead, 9, "A5:1.5 C6:.5 A5:1 F5:1 | G5:1.5 E5:.5 G5:1 C6:1 | "
           "A5:1 F5:.5 D5:.5 F5:1 A5:1 | E5:2 -:1 A4:.5 C5:.5")
    S.line("flute", i_lead, 4, "-:2.5 A5:.5 B5:.5 D6:.5", g=0.8)                # A 段句尾接話
    S.line("flute", i_lead, 8, "-:2.5 D6:.5 C6:.5 A5:.5", g=0.8)
    S.line("bell", i_bell, 13, "-:2 A5:1 F5:1 | D5:2 -:2 | -:2 C6:1 A5:1 | -:1 A5:.5 C6:.5 D6:1.5 -:.5")

    kit = {"k": d_kick(r), "s": d_snare(r), "h": d_hat(r), "oh": d_hat(r, True), "hi": d_block(1180.0), "lo": d_block(790.0),
           "sh": d_shaker(r), "dr": d_softdrum(r), "ding": d_ding()}
    top = midi("G3")
    for bi, chs in enumerate(prog):
        bar = bi + 1
        sec_b = 9 <= bar <= 12
        # 低音：一拍一個音地走（根音、五度、六度、七度）
        for k in range(4):
            c = chs[k * len(chs) // 4]
            m = midi(CH[c][0])
            mm = m + (WALK[c][k] if len(chs) == 1 else (0, 7)[k % 2])
            if mm > top:
                mm -= 12
            if sec_b and k in (1, 3):
                continue                                                 # B 段只踩一、三拍
            S.put("bass", cached(i_bass, hz(mm), S.beat * (1.7 if sec_b else 0.8), style="soft"), bi * 4 + k)
            if not sec_b and k in (1, 3):                                # 走路低音的小墊步
                S.put("bass", cached(i_bass, hz(mm), S.beat * 0.2, style="soft"), bi * 4 + k + 0.75, 0.55)
        # 反拍的撥弦和弦
        for k in range(4):
            tones = CH[chs[k * len(chs) // 4]][1]
            if sec_b:
                S.put("pluck", cached(i_pluck, nf(tones[(1, 2, 3, 2)[k]]), S.beat * 0.6), bi * 4 + k, 0.8)
            else:
                for j in (1, 2, 3):
                    S.put("pluck", cached(i_pluck, nf(tones[j]), S.beat * 0.22), bi * 4 + k + 0.5, 0.8 if k % 2 == 0 else 1.0)
        if sec_b or bar >= 13:
            for nm in CH[chs[0]][1][1:]:
                S.put("pad", cached(i_pad, nf(nm), 4 * S.beat), bi * 4)
        # 鼓：搖擺的鈸，木魚接話
        if sec_b:
            S.hits(kit["dr"], bar, "x.........x.....", 1.6)
            S.hits(kit["sh"], bar, "x..ox..ox..ox..o", 0.9)
            S.hits(kit["hi"], bar, "....x.......x...", 1.7)
            if bar == 12:
                S.hits(kit["lo"], bar, "..........x.xx.x", 1.8)
                S.hits(kit["s"], bar, "..............oo", 2.2)
        else:
            last = bar in (8, 16)
            S.hits(kit["k"], bar, "x.........x....." if bar % 2 else "x......x..x.....", 2.5)
            S.hits(kit["s"], bar, "....x.......x..." if not last else "....x.......x.oo", 2.2)
            S.hits(kit["h"], bar, "x..ox..ox..ox..o", 1.1)
            S.hits(kit["hi"], bar, "......x........." if bar % 2 else "......x..x......", 1.5)
            if bar % 4 == 0:
                S.hits(kit["lo"], bar, ".............x.x", 1.6)
                S.hits(kit["oh"], bar, "..............x.", 0.9)
        if bar in (1, 9, 13):
            S.put("drums", kit["ding"], bi * 4, 1.0)
    return S.mix({"lead": 1.0, "flute": 0.75, "bell": 0.4, "pluck": 0.42, "bass": 0.85, "pad": 0.22},
                 echo=("lead", "flute"), sends={"lead": 0.7, "flute": 0.9, "bell": 1.0, "pluck": 0.4, "drums": 0.15},
                 rev_tau=0.2, rev_mix=0.2, rms_db=-19.0)


# ---------------------------------------------------------------- 無盡夜市車輪戰（原本是夜市巡迴的曲子）：一攤接一攤的遊行

def music_tour():
    """D 大調五聲，126 BPM，16 小節：A A'（進行曲小鼓、跳動的低音）B（靜一點、鋪底）A''（撥弦高八度一起唱）。"""
    S = Song("music_tour", 126, 16)
    r = S.rng
    CH = {"D": ("D2", ("D3", "F#3", "A3", "D4")), "G": ("G2", ("G3", "B3", "D4", "G4")),
          "A": ("A2", ("A3", "C#4", "E4", "A4")), "Bm": ("B2", ("B3", "D4", "F#4", "B4"))}
    prog = bars_of("D D G A | D Bm G,A D | Bm G D A | D Bm G,A D,A")
    head = "F#5:.5 A5:.5 B5:1 A5:.5 F#5:.5 E5:.5 F#5:.5"
    a1 = head + " | A5:1 D6:1 B5:.5 A5:.5 F#5:1 | B5:.5 D6:.5 B5:.5 A5:.5 G5:1 B5:1 | A5:.5 B5:.5 A5:.5 E5:.5 E5:1 -:1"
    a2 = head + " | D6:1 B5:.5 A5:.5 F#5:1 B5:1 | B5:.5 A5:.5 G5:.5 B5:.5 A5:.5 C#6:.5 E6:1 | D6:2 -:1 A5:.5 B5:.5"
    a3 = head + " | D6:.5 B5:.5 D6:.5 E6:.5 D6:1 B5:1 | B5:.5 D6:.5 D6:1 C#6:.5 A5:.5 E5:1 | D6:1.5 A5:.5 E5:.5 F#5:.5 A5:1"
    S.line("lead", i_lead, 1, a1, style="bright")
    S.line("lead", i_lead, 5, a2, style="bright")
    S.line("lead", i_lead, 9, "D6:1.5 B5:.5 F#5:1 B5:1 | D6:1.5 B5:.5 G5:1 B5:1 | "
           "A5:1 F#5:.5 A5:.5 D6:1 E6:1 | E6:1.5 C#6:.5 A5:1 -:1", style="mellow")
    S.line("lead", i_lead, 13, a3, style="bright")
    S.line("koto", i_koto, 13, a3, tr=-12)                                       # 最後一段：撥弦低八度一起唱
    S.line("koto", i_koto, 4, "-:2.5 E5:.5 A5:.5 C#6:.5")
    S.line("koto", i_koto, 12, "-:2 A4:.5 C#5:.5 E5:.5 A5:.5")
    S.line("bell", i_bell, 5, "-:2 D6:1 A5:1 | F#5:2 -:2 | -:2 B5:1 C#6:1 | -:1 F#5:.5 A5:.5 D6:1.5 -:.5")

    kit = {"k": d_kick(r), "s": d_snare(r), "h": d_hat(r), "oh": d_hat(r, True), "th": d_tom(r, 175.0), "tl": d_tom(r, 120.0),
           "hi": d_block(1180.0), "sh": d_shaker(r), "cr": d_crash(r), "ding": d_ding()}
    top = midi("E3")
    for bi, chs in enumerate(prog):
        bar = bi + 1
        sec_b = 9 <= bar <= 12
        # 低音：根音和高八度跳來跳去
        for k in range(8):
            m = midi(CH[chs[k * len(chs) // 8]][0])
            if sec_b:
                if k % 2:
                    continue
                mm = (m, m, fifth_of(m, top), m)[k // 2]
                S.put("bass", cached(i_bass, hz(mm), S.beat * 0.8, style="soft"), bi * 4 + k * 0.5)
            else:
                mm = (m, m + 12, m, m + 12, m, m + 12, fifth_of(m, top), m + 12)[k]
                S.put("bass", cached(i_bass, hz(mm), S.beat * 0.36, style="drive"), bi * 4 + k * 0.5, 1.0 if k % 2 == 0 else 0.7)
        # 撥弦：反拍的兩個音
        for k in range(4):
            tones = CH[chs[k * len(chs) // 4]][1]
            if sec_b:
                for j, t in ((0, 0.0), (2, 0.5)):
                    S.put("pluck", cached(i_pluck, nf(tones[(j + k) % 4]), S.beat * 0.45), bi * 4 + k + t, 0.8)
            else:
                for j in (2, 3):
                    S.put("pluck", cached(i_pluck, nf(tones[j]), S.beat * 0.25), bi * 4 + k + 0.5)
        if sec_b:
            for nm in CH[chs[0]][1][1:]:
                S.put("pad", cached(i_pad, nf(nm), 4 * S.beat), bi * 4)
        # 鼓：進行曲
        if sec_b:
            S.hits(kit["k"], bar, "x.......x.......", 2.4)
            S.hits(kit["sh"], bar, "x.x.x.x.x.x.x.x.", 0.9)
            S.hits(kit["hi"], bar, "....x.......x.x.", 1.6)
            if bar == 12:                                                # 小鼓滾奏接回主題
                for i in range(8, 16):
                    S.put("drums", kit["s"], bi * 4 + i * 0.25, 2.3 * (0.25 + 0.75 * (i - 8) / 7.0))
        else:
            last = bar in (8, 16)
            S.hits(kit["k"], bar, "x.......x.....x." if bar % 2 == 0 else "x.......x.......", 2.7)
            S.hits(kit["s"], bar, "....x.oo....x.o." if bar % 2 else "....x.oo....xoxo", 2.3)
            S.hits(kit["h"], bar, "x.x.x.x.x.x.x.x.", 1.0)
            if bar % 2 == 0 and not last:
                S.hits(kit["oh"], bar, "..............x.", 0.9)
            if bar >= 13:
                S.hits(kit["hi"], bar, "..x...x...x...x.", 1.2)
            if last:
                S.hits(kit["th"], bar, "........x.x.....", 2.1)
                S.hits(kit["tl"], bar, "............x.xx", 2.1)
        if bar in (1, 5, 13):
            S.put("drums", kit["cr"], bi * 4, 0.8)
        if bar in (1, 9, 13):
            S.put("drums", kit["ding"], bi * 4, 1.0)
    return S.mix({"lead": 1.0, "koto": 0.6, "bell": 0.4, "pluck": 0.45, "bass": 0.8, "pad": 0.16},
                 echo=("lead",), sends={"lead": 0.8, "koto": 0.7, "bell": 1.0, "pluck": 0.4, "drums": 0.12},
                 rev_tau=0.19, rev_mix=0.2)


# ---------------------------------------------------------------- 攤販踢館：上門討教

def music_story():
    """E 小調，120 BPM，16 小節：A A'（馬蹄節奏、胡琴感的長句）B（大調轉亮、鼓變少）C（最高潮，加和聲，停在屬和弦）。"""
    S = Song("music_story", 120, 16)
    r = S.rng
    CH = {"Em": ("E2", ("E3", "G3", "B3", "E4")), "D": ("D2", ("D3", "F#3", "A3", "D4")), "C": ("C3", ("C3", "E3", "G3", "C4")),
          "G": ("G2", ("G3", "B3", "D4", "G4")), "Bm": ("B2", ("B3", "D4", "F#4", "B4")), "B": ("B2", ("B3", "D#4", "F#4", "B4"))}
    prog = bars_of("Em Em C D | Em Em C,D Em | G D C Bm | Em C D B")
    head = "E5:1.5 G5:.5 B5:2"
    S.line("lead", i_lead, 1, head + " | A5:.5 B5:.5 A5:.5 G5:.5 E5:2 | E5:1.5 G5:.5 C6:1.5 B5:.5 | A5:1 F#5:.5 A5:.5 D5:1 -:1")
    S.line("lead", i_lead, 5, head + " | D6:.5 E6:.5 D6:.5 B5:.5 G5:1 B5:1 | C6:1 E6:1 D6:1 A5:1 | B5:2.5 -:.5 E5:.5 G5:.5")
    S.line("lead", i_lead, 9, "B5:1 D6:1 B5:.5 A5:.5 G5:1 | A5:1 F#5:1 A5:.5 B5:.5 A5:1 | "
           "G5:1 E5:1 G5:.5 A5:.5 C6:1 | B5:2 F#5:1 B5:1")
    S.line("lead", i_lead, 13, "E6:1.5 D6:.5 B5:1 G5:1 | C6:1.5 B5:.5 G5:1 E5:1 | "
           "D5:.5 F#5:.5 A5:.5 D6:.5 E6:1 D6:1 | B5:1.5 D#6:.5 B5:1 F#5:1")
    S.line("harm", i_lead, 13, "G5:1.5 G5:.5 G5:1 E5:1 | E5:1.5 E5:.5 E5:1 C5:1 | -:2 A5:1 A5:1 | F#5:1.5 F#5:.5 F#5:1 D#5:1", style="harm")
    S.line("ans", i_koto, 2, "-:2 B4:.5 E5:.5 G5:.5 B5:.5")                      # 撥弦在長音後面接話
    S.line("ans", i_koto, 4, "-:3 D5:.5 F#5:.5")
    S.line("ans", i_koto, 8, "-:1 B4:.5 E5:.5 G5:.5 E5:.5 -:1")
    S.line("ans", i_koto, 12, "-:2 F#5:.25 B5:.25 D6:.5 F#5:.5 B5:.5")

    kit = {"k": d_kick(r), "s": d_snare(r, True), "h": d_hat(r), "th": d_tom(r, 165.0), "tl": d_tom(r, 105.0),
           "sh": d_shaker(r), "wb": d_block(940.0), "cr": d_crash(r), "gong": nrm(gong(sec(1.6), nf("E4"), 0.5, bend=-0.03))}
    for bi, chs in enumerate(prog):
        bar = bi + 1
        sec_b = 9 <= bar <= 12
        for k in range(4):
            c = chs[k * len(chs) // 4]
            m = midi(CH[c][0])
            tones = CH[c][1]
            if sec_b:                                                    # B 段：一拍一個長一點的音
                if k in (0, 2):
                    S.put("bass", cached(i_bass, hz(m), S.beat * 1.6, style="soft"), bi * 4 + k)
                for j, t in ((0, 0.0), (2, 0.5)):
                    S.put("pluck", cached(i_pluck, nf(tones[(j + k) % 4]), S.beat * 0.45), bi * 4 + k + t, 0.8)
            else:                                                        # 馬蹄：長、短短
                for t, d, g in ((0.0, 0.42, 1.0), (0.5, 0.2, 0.7), (0.75, 0.2, 0.8)):
                    S.put("bass", cached(i_bass, hz(m if not (k == 3 and t > 0) else fifth_of(m, midi("E3"))), S.beat * d, style="drive"),
                          bi * 4 + k + t, g)
                for t, j, g in ((0.0, 3, 1.0), (0.5, 1, 0.65), (0.75, 2, 0.75)):
                    S.put("pluck", cached(i_pluck, nf(tones[j]), S.beat * 0.22), bi * 4 + k + t, g)
        if sec_b or bar >= 13:
            for nm in CH[chs[0]][1][1:]:
                S.put("pad", cached(i_pad, nf(nm), 4 * S.beat), bi * 4)
        # 鼓：大鼓一樣踩馬蹄，小鼓在二、四拍
        if sec_b:
            S.hits(kit["tl"], bar, "x.....x.x.......", 2.2)
            S.hits(kit["sh"], bar, "x.xxx.xxx.xxx.xx", 0.8)
            S.hits(kit["wb"], bar, "....x.......x...", 1.5)
            if bar == 12:
                S.hits(kit["th"], bar, "........x.xx....", 2.2)
                S.hits(kit["tl"], bar, "............x.xx", 2.3)
        elif bar == 16:                                                  # 最後一小節：小鼓越打越大聲，接回開頭
            S.hits(kit["k"], bar, "x.......x.......", 2.8)
            S.hits(kit["tl"], bar, "x.xxx.xx........", 2.0)
            for i in range(8, 16):
                S.put("drums", kit["s"], bi * 4 + i * 0.25, 2.5 * (0.25 + 0.75 * (i - 8) / 7.0) ** 1.2)
        else:
            S.hits(kit["k"], bar, "x.....x.x.x....." if bar % 2 else "x.....x.x.....x.", 2.8)
            S.hits(kit["s"], bar, "....x.......x...", 2.5)
            S.hits(kit["tl"], bar, "..xx..........xx" if bar % 4 == 0 else "..xx....", 1.6)
            S.hits(kit["h"], bar, "x.xxx.xxx.xxx.xx", 1.0)
            if bar >= 13:
                S.hits(kit["wb"], bar, "...x..x......x..", 1.1)
            if bar == 8:
                S.hits(kit["th"], bar, "..........x.x...", 2.2)
        if bar in (1, 9, 13):
            S.put("drums", kit["gong"], bi * 4, 1.7)
        if bar in (1, 5, 13):
            S.put("drums", kit["cr"], bi * 4, 0.85)
    return S.mix({"lead": 1.0, "harm": 0.5, "ans": 0.6, "pluck": 0.4, "bass": 0.85, "pad": 0.26},
                 echo=("lead", "ans"), sends={"lead": 0.9, "harm": 0.7, "ans": 0.8, "pluck": 0.4, "drums": 0.14},
                 rev_tau=0.22, rev_mix=0.22)


MUSIC = [("music_menu", music_menu), ("music_battle", music_battle), ("music_boss", music_boss),
         ("music_cut", music_cut), ("music_tour", music_tour), ("music_story", music_story)]


# ============================================================ 輸出與檢查

def to_i16(x):
    return np.clip(np.round(x * 32767.0), -32768, 32767).astype("<i2")


def render_all():
    """回傳 [(名稱, int16 資料, 是否為音樂)]。"""
    out = []
    for name, fn, peak, fo, drive in SFX:
        out.append((name, to_i16(finish_sfx(fn(seed_rng(name)), peak, fo, drive)), False))
    for name, fn in MUSIC:
        out.append((name, to_i16(fn()), True))
    return out


def report(items):
    print("%-18s %8s %9s %9s" % ("name", "sec", "peak dB", "RMS dB"))
    for name, d, is_music in items:
        x = d.astype(np.float64) / 32768.0
        line = "%-18s %8.3f %9.2f %9.2f" % (name, len(d) / SR, db(np.max(np.abs(x))), db(np.sqrt(np.mean(x * x))))
        if is_music:      # 循環接點：尾→頭的落差應該跟一般相鄰取樣差不多
            adj = np.abs(np.diff(d.astype(np.int64)))
            line += "   loop Δ=%d LSB (adjacent: median %d, p99 %d, max %d)" % (
                abs(int(d[0]) - int(d[-1])), np.median(adj), np.percentile(adj, 99), adj.max())
        print(line)


def main():
    check = "--check" in sys.argv[1:]
    items = render_all()
    if check:
        report(items)
        return
    os.makedirs(OUT, exist_ok=True)
    total = 0
    for name, d, _ in items:
        path = os.path.join(OUT, name + ".wav")
        with wave.open(path, "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes(d.tobytes())
        total += os.path.getsize(path)
    print("wrote %d files, %.0f KB -> %s" % (len(items), total / 1024.0, OUT))


if __name__ == "__main__":
    main()
