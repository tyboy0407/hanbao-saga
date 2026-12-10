#!/usr/bin/env python3
"""量攤販之間的平衡：每一組對戰各開一個 Godot 同時跑，最後拼成勝率表。

比直接跑 `--simhero` 快好幾倍（它是一組一組排隊跑），所以可以把場數開大、把雜訊壓下來。

用法：
    python tools/balance.py                 # 每組 400 場；普通、困難兩種腦袋 × 基本、完整兩種牌組
    python tools/balance.py 200             # 每組 200 場
    python tools/balance.py 400 試.json     # 先把 json 裡的數值蓋到卡片上再量（不用改 cards.gd）
                                            # json 例：{"chili": {"hp": 3}, "@goldfish": {"cost": 2}}（@＝攤販能力）

Godot 的位置：環境變數 GODOT，或 tools/studio/config.json 的 "godot"（要用檔名有 console 的那個）。
每組 400 場時，單一格的誤差大約 ±5 個百分點，每位攤販的總勝率大約 ±2。
"""
import itertools
import json
import os
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HEROES = ["chicken", "boba", "tofu", "ice", "goldfish", "wok"]
NAMES = {"雞排阿伯": "chicken", "珍奶女王": "boba", "豆花阿嬤": "tofu", "剉冰小妹": "ice", "撈金魚老闆": "goldfish", "熱炒大哥": "wok"}
SHORT = {"chicken": "雞排", "boba": "珍奶", "tofu": "豆花", "ice": "剉冰", "goldfish": "金魚", "wok": "熱炒"}
BRAINS = {1: "普通", 2: "困難"}
KINDS = {0: "基本", 1: "完整"}


def find_godot():
    path = os.environ.get("GODOT", "")
    if not path:
        cfg = os.path.join(ROOT, "tools", "studio", "config.json")
        if os.path.exists(cfg):
            path = json.load(open(cfg, encoding="utf-8")).get("godot", "")
    if not path or not os.path.exists(path):
        sys.exit("找不到 Godot：請設定環境變數 GODOT，或在 tools/studio/config.json 寫上 \"godot\" 的位置。")
    return path


def main():
    count = int(sys.argv[1]) if len(sys.argv) > 1 else 400
    tweak = os.path.abspath(sys.argv[2]) if len(sys.argv) > 2 else ""
    godot = find_godot()

    def run(job):
        brain, kind, a, b = job
        args = [godot, "--headless", "--path", ROOT, "--"]
        if tweak:
            args.append("--tweak=" + tweak)
        args.append("--simhero=%d:%d:%d:%s+%s" % (count, brain, kind, a, b))
        text = subprocess.run(args, capture_output=True).stdout.decode("utf-8", "replace")
        m = re.search(r"^(\S+?)　總勝率 ([\d.]+)%", text, re.M)
        if not m:
            return job, None
        p = float(m.group(2))
        return job, (p if NAMES[m.group(1)] == a else 100.0 - p)

    jobs = [(br, k, a, b) for br in BRAINS for k in KINDS for a, b in itertools.combinations(HEROES, 2)]
    res = {}
    workers = max(2, (os.cpu_count() or 4) - 2)
    with ThreadPoolExecutor(max_workers=workers) as pool:
        for (br, k, a, b), p in pool.map(run, jobs):
            if p is None:
                print("這一組沒有跑出結果：", br, k, a, b)
                continue
            res[(br, k, a, b)] = p
            res[(br, k, b, a)] = 100.0 - p

    total = {}
    for br in BRAINS:
        for k in KINDS:
            print("== %s腦袋｜%s牌組｜每組 %d 場（橫列對直行的勝率）" % (BRAINS[br], KINDS[k], count))
            print("      " + " ".join("%5s" % SHORT[h] for h in HEROES) + "     總")
            for a in HEROES:
                row = [res.get((br, k, a, b)) for b in HEROES]
                vals = [x for x in row if x is not None]
                total[(br, k, a)] = sum(vals) / max(1, len(vals))
                print("%s  " % SHORT[a] + " ".join("%6s" % ("  -" if x is None else "%.0f" % x) for x in row) + "   %5.1f" % total[(br, k, a)])
    print("== 兩種腦袋平均的總勝率")
    for k in KINDS:
        print(KINDS[k] + "  " + "  ".join("%s %.1f" % (SHORT[h], sum(total[(br, k, h)] for br in BRAINS) / len(BRAINS)) for h in HEROES))


if __name__ == "__main__":
    main()
