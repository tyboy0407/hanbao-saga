"""產生遊戲內附的字型（fonts/hanbao-regular.ttf、fonts/hanbao-bold.ttf）。

網頁版和手機上沒有系統字型可用，所以把 Noto Sans TC（SIL Open Font License 1.1）
裡「遊戲實際用到的字」抽出來，做成兩個小檔案跟著遊戲一起發佈。

用法：
    python tools/make_fonts.py            重新產生字型（需要 Noto Sans TC 可變字型，Windows 11 內建）
    python tools/make_fonts.py --check    只檢查現有字型有沒有缺字（給自動部署用，不需要來源字型）

在程式或卡牌裡加了新的字之後，請重新跑一次第一個指令。
需要：pip install fonttools
"""
import glob
import json
import os
import re
import subprocess
import sys

from fontTools import subset
from fontTools.ttLib import TTFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SOURCES = [
    r"C:\Windows\Fonts\NotoSansTC-VF.ttf",
    "/usr/share/fonts/truetype/noto/NotoSansTC-VF.ttf",
]
OUTPUTS = {"hanbao-regular.ttf": 500, "hanbao-bold.ttf": 800}
# 畫面上一定會用到、但不一定出現在程式字串裡的字
ALWAYS = (
    "".join(chr(c) for c in range(0x20, 0x7F))
    + "，。、！？：；「」『』（）【】《》…—·　％＋－×÷▼▲◀▶●○★☆"
)


def string_literals(line: str) -> str:
    """回傳一行 GDScript 裡所有 "字串" 的內容（註解不算，因為不會顯示在畫面上）。"""
    out = []
    in_str = False
    i = 0
    while i < len(line):
        ch = line[i]
        if in_str:
            if ch == "\\" and i + 1 < len(line):
                out.append(line[i + 1])
                i += 2
                continue
            if ch == '"':
                in_str = False
            else:
                out.append(ch)
        elif ch == '"':
            in_str = True
        elif ch == "#":
            break
        i += 1
    return "".join(out)


def used_chars() -> set:
    text = ALWAYS
    for path in glob.glob(os.path.join(ROOT, "scripts", "*.gd")):
        src = open(path, encoding="utf-8").read()
        src = re.sub(r'\bart = "[^"]*"', "", src)   # 卡牌的 emoji 備用圖不會顯示（有像素圖）
        for line in src.splitlines():
            text += string_literals(line)
    # 卡牌工作室做的自訂卡：名稱、描述、系列名稱（「想要的圖」是寫給畫圖的人看的，不會出現在遊戲裡）
    custom = os.path.join(ROOT, "data", "custom.json")
    sources = []
    if os.path.exists(custom):
        sources.append(open(custom, encoding="utf-8").read())
    # 工作室正在改、還沒提交的 custom.json 可能已經拿掉某些字，但線上版用的是提交進去的那一份：
    # 兩份的字都收，字型才不會在自動部署的檢查那一關缺字。
    try:
        sources.append(subprocess.run(["git", "show", "HEAD:data/custom.json"], cwd=ROOT, capture_output=True, check=True).stdout.decode("utf-8"))
    except (OSError, subprocess.CalledProcessError):
        pass
    for raw in sources:
        try:
            data = json.loads(raw)
        except ValueError:
            continue
        for item in data.get("series", []) + data.get("cards", []):
            for key in ("name", "desc", "text"):
                if isinstance(item.get(key), str):
                    text += item[key]
    return {c for c in text if c >= " "}


def missing_in(font_path: str, chars: set) -> list:
    cmap = TTFont(font_path).getBestCmap()
    return sorted(c for c in chars if ord(c) not in cmap)


def main() -> int:
    sys.stdout.reconfigure(encoding="utf-8")
    chars = used_chars()
    out_dir = os.path.join(ROOT, "fonts")
    if "--check" in sys.argv:
        bad = False
        for name in OUTPUTS:
            path = os.path.join(out_dir, name)
            if not os.path.exists(path):
                print("缺少字型檔：", path)
                bad = True
                continue
            miss = missing_in(path, chars)
            if miss:
                print("%s 缺 %d 個字：%s" % (name, len(miss), "".join(miss)))
                bad = True
        if bad:
            print("請在有 Noto Sans TC 的電腦上執行：python tools/make_fonts.py")
            return 1
        print("字型檢查通過（%d 個字）" % len(chars))
        return 0

    src = next((p for p in SOURCES if os.path.exists(p)), None)
    if src is None:
        print("找不到 Noto Sans TC 可變字型：", SOURCES)
        return 1
    from fontTools.varLib import instancer
    os.makedirs(out_dir, exist_ok=True)
    for name, weight in OUTPUTS.items():
        font = TTFont(src)
        opts = subset.Options()
        opts.name_IDs = ["*"]          # 保留版權與授權說明
        opts.name_languages = ["*"]
        opts.notdef_outline = True
        opts.layout_features = ["*"]
        sub = subset.Subsetter(opts)
        sub.populate(text="".join(sorted(chars)))
        sub.subset(font)
        font = instancer.instantiateVariableFont(font, {"wght": weight})
        path = os.path.join(out_dir, name)
        font.save(path)
        miss = missing_in(path, chars)
        print("%s：%d KB，字重 %d，%d 個字" % (name, os.path.getsize(path) // 1024, weight, len(chars) - len(miss)))
        if miss:
            print("  來源字型沒有這些字（畫面上會顯示成方框）：", "".join(miss), [hex(ord(c)) for c in miss])
    return 0


if __name__ == "__main__":
    sys.exit(main())
