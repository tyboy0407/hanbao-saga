# -*- coding: utf-8 -*-
"""憨包戰紀 — 卡牌工作室的本機小伺服器。

    python tools/studio/server.py

啟動後會自動打開瀏覽器。只接受這台電腦自己的連線（127.0.0.1），不會開放給網路上的其他人。
工作室存檔時會：
  1. 把自訂系列和卡片寫進 data/custom.json（遊戲啟動時會讀它）
  2. 重新產生字型（新卡用到的字才顯示得出來）
  3. 請遊戲把檔案讀一遍，回報有沒有哪張卡有問題
"""
import json
import os
import re
import shutil
import subprocess
import sys
import threading
import webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
CUSTOM = os.path.join(ROOT, "data", "custom.json")
BASE = os.path.join(HERE, "base.json")
CONFIG = os.path.join(HERE, "config.json")   # 這台電腦自己的設定（Godot 放在哪裡），不會進版本庫
PORT = 8765
HOSTS = {"127.0.0.1:%d" % PORT, "localhost:%d" % PORT}

ID_RE = {"series": re.compile(r"^s_[a-z0-9_]{1,22}$"), "card": re.compile(r"^c_[a-z0-9_]{1,22}$")}
COLOR_RE = re.compile(r"^[0-9a-f]{6}$")
ART_RE = re.compile(r"^/art/([a-z0-9_]{1,24})\.png$")
TRIGGERS = ("battlecry", "deathrattle", "end_turn", "on_roll", "on_flip", "play", "power")
DICE_OPS = ("roll", "duel", "triple")   # 手氣：擲骰子
NAME_MAX, TEXT_MAX, DESC_MAX = 10, 60, 60
save_lock = threading.Lock()


class Invalid(Exception):
    pass


def read_json(path, default):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return default


def find_godot():
    """回傳 (跑檢查用的主控台版, 開遊戲視窗用的一般版)；找不到就是 (None, None)。"""
    cand = [read_json(CONFIG, {}).get("godot"), os.environ.get("GODOT"), shutil.which("godot")]
    for path in cand:
        if path and os.path.isfile(path):
            console, gui = path, path
            if path.lower().endswith("_console.exe"):
                other = path[:-len("_console.exe")] + ".exe"
                gui = other if os.path.isfile(other) else path
            elif path.lower().endswith(".exe"):
                other = path[:-len(".exe")] + "_console.exe"
                console = other if os.path.isfile(other) else path
            return console, gui
    return None, None


def as_int(v, lo, hi, what):
    if isinstance(v, bool) or not isinstance(v, (int, float)):
        raise Invalid("%s要是數字" % what)
    return max(lo, min(hi, int(v)))


def as_text(v, limit, what, required=False):
    if v is None:
        v = ""
    if not isinstance(v, str):
        raise Invalid("%s要是文字" % what)
    v = v.strip()
    if required and not v:
        raise Invalid("%s不能空白" % what)
    if len(v) > limit:
        raise Invalid("%s太長了（最多 %d 個字）" % (what, limit))
    return v


def clean(data, base):
    """檢查瀏覽器送來的資料，只留下認得的欄位。有問題就丟 Invalid（訊息會顯示給使用者）。"""
    if not isinstance(data, dict) or not isinstance(data.get("series"), list) or not isinstance(data.get("cards"), list):
        raise Invalid("資料格式不對")
    if len(data["series"]) > 40 or len(data["cards"]) > 400:
        raise Invalid("系列或卡片太多了")
    ops, ranges = base["ops"], base["arg_range"]
    heroes = {h["id"] for h in base["heroes"]}
    builtin = {c["id"] for c in base["cards"]}
    series, seen = [], {"base"}
    for s in data["series"]:
        if not isinstance(s, dict):
            raise Invalid("系列資料格式不對")
        sid = s.get("id")
        name = as_text(s.get("name"), 10, "系列名稱", True)
        if not isinstance(sid, str) or not ID_RE["series"].match(sid) or sid in seen:
            raise Invalid("系列「%s」的代號有問題" % name)
        seen.add(sid)
        color = s.get("color") if isinstance(s.get("color"), str) and COLOR_RE.match(s["color"]) else "b3261e"
        entry = {"id": sid, "name": name, "desc": as_text(s.get("desc"), DESC_MAX, "系列說明"), "color": color,
                 "base_commons": s.get("base_commons") is True}
        if s.get("cover") in {c["id"] for c in base.get("covers", [])}:   # 卡包封面：沒選就讓遊戲自己挑
            entry["cover"] = s["cover"]
        series.append(entry)
    cards, ids = [], set()
    for c in data["cards"]:
        if not isinstance(c, dict):
            raise Invalid("卡片資料格式不對")
        name = as_text(c.get("name"), NAME_MAX, "卡片名稱", True)
        what = "卡片「%s」" % name
        cid = c.get("id")
        if not isinstance(cid, str) or not ID_RE["card"].match(cid) or cid in ids or cid in builtin:
            raise Invalid("%s的代號有問題" % what)
        ids.add(cid)
        kind = c.get("type")
        if kind not in ("minion", "spell", "field", "secret", "quest", "hero"):
            raise Invalid("%s的類型要是手下、法術、領域、暗招、任務或角色卡" % what)
        out = {
            "id": cid, "series": c.get("series") if c.get("series") in seen else "base", "name": name, "type": kind,
            "cost": as_int(c.get("cost"), 0, 10, what + "的費用"), "rar": as_int(c.get("rar"), 0, len(base["rarity"]) - 1, what + "的稀有度"),
            "cls": c.get("cls") if c.get("cls") in heroes else "neutral",
            "text": as_text(c.get("text"), TEXT_MAX, what + "的描述"), "auto_text": bool(c.get("auto_text", True)),
            "art_desc": as_text(c.get("art_desc"), 200, what + "的卡圖描述"),
        }
        triggers = ("battlecry",) if kind == "field" else ("play",)
        if c.get("token") is True:
            out["token"] = True   # 不放進卡包，只能用效果拿到
        if kind == "hero":      # 角色卡：變身時的效果（play）和換上的英雄能力（power）
            triggers = ("play", "power")
            out["power_name"] = as_text(c.get("power_name"), 8, what + "的英雄能力名字", True)
            out["power_cost"] = as_int(c.get("power_cost", 2), 0, 10, what + "的英雄能力費用")
            out["power_text"] = as_text(c.get("power_text"), TEXT_MAX, what + "的英雄能力說明")
        when = {}   # 暗招：翻開的時機，決定能用哪些效果
        if kind == "secret":
            f = c.get("secret") if isinstance(c.get("secret"), dict) else {}
            when = base.get("secrets", {}).get(f.get("k"))
            if not when:
                raise Invalid("%s是暗招，要選一個翻開的時機" % what)
            out["secret"] = {"k": f["k"]}
        if kind == "quest":
            f = c.get("quest") if isinstance(c.get("quest"), dict) else {}
            if f.get("k") not in base.get("quests", {}):
                raise Invalid("%s是任務，要選一個目標" % what)
            out["quest"] = {"k": f["k"], "n": as_int(f.get("n"), 1, 40, what + "的任務次數")}
        if kind == "field":   # 領域：一條規則，加上它的數字和要召喚的手下
            f = c.get("field") if isinstance(c.get("field"), dict) else {}
            rule = base.get("fields", {}).get(f.get("k"))
            if not rule:
                raise Invalid("%s是領域，要選一條規則" % what)
            out["field"] = {"k": f["k"]}
            if "n" in rule["args"]:
                out["field"]["n"] = as_int(f.get("n", 1), 1, rule["max"], what + "的規則數字")
            if rule.get("id"):
                out["field"]["id"] = str(f.get("id", ""))
        if kind == "minion":
            triggers = ("battlecry", "deathrattle", "end_turn", "on_roll", "on_flip")
            cheap = as_int(c.get("secret_cheap") or 0, 0, 3, what + "的暗招便宜")
            if cheap:
                out["secret_cheap"] = cheap
            if c.get("secret_now") is True:
                out["secret_now"] = True
            out["atk"] = as_int(c.get("atk"), 0, 20, what + "的攻擊力")
            out["hp"] = as_int(c.get("hp"), 1, 30, what + "的生命")
            kw = c.get("kw") if isinstance(c.get("kw"), list) else []
            out["kw"] = [k for k in base.get("minion_kw", ("taunt", "charge", "shield")) if k in kw]
            out["spell_power"] = as_int(c.get("spell_power", 0), 0, 5, what + "的重口味")
            luck = as_int(c.get("luck_up") or 0, 0, 5, what + "的骰子點數")
            if luck:
                out["luck_up"] = luck
            if c.get("reroll") is True:
                out["reroll"] = True
            down = as_int(c.get("luck_down") or 0, 0, 5, what + "的對手骰子點數")
            if down:
                out["luck_down"] = down
            if c.get("doll") is True:
                out["doll"] = True
        targeted = False
        for key in triggers:
            steps = c.get(key) if isinstance(c.get(key), list) else []
            if len(steps) > base["max_steps"]:
                raise Invalid("%s同一個時機最多 %d 個效果" % (what, base["max_steps"]))
            clean_steps = []
            rolled = key == "on_roll"   # 前面擲過骰子了沒
            for e in steps:
                if not isinstance(e, dict) or e.get("op") not in ops:
                    raise Invalid("%s有不認得的效果" % what)
                spec = ops[e["op"]]
                if spec.get("trig") and not when.get("stop" if e["op"] == "negate" else "card"):
                    raise Invalid("%s：這個效果要配合的暗招時機不對" % what)
                if e["op"] == "pick" and key not in ("battlecry", "play", "power"):
                    raise Invalid("%s：三選一只能放在登場、法術、暗招、任務獎勵或角色卡" % what)
                if "target" in spec:
                    if key not in ("battlecry", "play") or kind in ("field", "quest", "hero") or (kind == "secret" and not when.get("minion")):
                        raise Invalid("%s：要指定目標的效果只能放在登場或法術" % what)
                    targeted = kind != "secret"
                if e["op"] in DICE_OPS:
                    if key == "on_roll":
                        raise Invalid("%s：擲骰時的效果裡不能再擲骰子" % what)
                    rolled = True
                step = {"op": e["op"]}
                for a in spec["args"]:
                    step[a] = as_int(e.get(a), ranges[a][0], ranges[a][1], what + "的效果數字")
                if spec.get("id"):
                    if not isinstance(e.get("id"), str) or not re.match(r"^[a-z0-9_]{2,24}$", e["id"]):
                        raise Invalid("%s要召喚的手下沒有選" % what)
                    step["id"] = e["id"]
                if spec.get("card"):
                    if not isinstance(e.get("id"), str) or not re.match(r"^[a-z0-9_]{2,24}$", e["id"]) or e["id"] == cid:
                        raise Invalid("%s要拿的卡沒有選" % what)
                    step["id"] = e["id"]
                if spec.get("from"):
                    if e.get("from") not in base.get("picks", {}):
                        raise Invalid("%s的三選一沒有選要挑哪一種" % what)
                    step["from"] = e["from"]
                    if e["from"] == "list":   # 指定的卡：名單（最多 12 張）和這組卡的名字
                        picked = []
                        for x in e.get("ids") if isinstance(e.get("ids"), list) else []:
                            if not isinstance(x, str) or not re.match(r"^[a-z0-9_]{2,24}$", x) or x == cid:
                                raise Invalid("%s三選一的名單裡有不認得的卡" % what)
                            if x not in picked:
                                picked.append(x)
                        if not picked or len(picked) > 12:
                            raise Invalid("%s的三選一選了「指定的卡」，名單要有 1～12 張" % what)
                        step["ids"] = picked
                        pname = as_text(e.get("pname", ""), 8, what + "三選一那組卡的名字")
                        if pname:
                            step["pname"] = pname
                if spec.get("cond"):
                    if e.get("cond") not in base.get("conds", {}):
                        raise Invalid("%s的條件沒有選" % what)
                    step["cond"] = e["cond"]
                if rolled and e["op"] not in DICE_OPS:
                    lo, hi = as_int(e.get("lo", 1), 1, 6, what + "的點數"), as_int(e.get("hi", 6), 1, 6, what + "的點數")
                    if lo > 1:
                        step["lo"] = lo
                    if hi < 6:
                        step["hi"] = max(lo, hi)
                    if e.get("dice") in ("n", "count", "times") and e["dice"] in spec["args"]:
                        step["dice"] = e["dice"]
                if e.get("night") is True and e["op"] not in base.get("no_cnt_ops", ()):   # 【深夜】（第 6 回合起）才發動
                    step["night"] = True
                if e["op"] in base.get("shot_ops", ()):   # 演出時丟出去的東西：小圖、這張卡的圖，全體效果還可以是橫掃的波
                    sh = e.get("shot")
                    if sh in base.get("shots", {}) or sh == "self" or (sh in base.get("waves", {}) and e["op"] in base.get("wave_ops", ())):
                        step["shot"] = sh
                if e.get("cnt"):   # 看本場紀錄：每做過 N 次多一份（per、cap），或做過 N 次以上才發動（need）
                    rng = base.get("cnt_range", {})
                    if e["cnt"] not in base.get("counts", {}) or e["op"] in base.get("no_cnt_ops", ()):
                        raise Invalid("%s：這個效果不能看本場紀錄" % what)
                    step["cnt"] = e["cnt"]
                    if e.get("need"):
                        step["need"] = as_int(e["need"], rng["need"][0], rng["need"][1], what + "的本場紀錄次數")
                    elif e["op"] not in base.get("per_args", {}):
                        raise Invalid("%s：這個效果沒有數字可以加倍，只能用「做過 N 次以上才發動」" % what)
                    else:
                        step["per"] = as_int(e.get("per", 1), rng["per"][0], rng["per"][1], what + "的本場紀錄次數")
                        cap = as_int(e.get("cap") or 0, rng["cap"][0], rng["cap"][1], what + "的本場紀錄上限")
                        if cap:
                            step["cap"] = cap
                clean_steps.append(step)
            if clean_steps:
                out[key] = clean_steps
        if kind in ("spell", "secret", "quest") and "play" not in out:
            raise Invalid("%s至少要有一個效果" % what)
        if kind == "hero" and "power" not in out:
            raise Invalid("%s是角色卡，要有英雄能力" % what)
        if targeted:
            out["target"] = c.get("target") if c.get("target") in base["targets"] else "any"
        cards.append(out)
    minions = {c["id"] for c in base["cards"] if c["type"] == "minion"} | {c["id"] for c in cards if c["type"] == "minion"}
    quests = {c["id"] for c in base["cards"] if c["type"] == "quest"} | {c["id"] for c in cards if c["type"] == "quest"}
    for c in cards:
        if c.get("field", {}).get("id", "lil") not in minions:
            raise Invalid("領域「%s」要召喚的手下不存在" % c["name"])
        for key in TRIGGERS:
            for e in c.get(key, []):
                if e["op"] == "summon" and e["id"] not in minions:
                    raise Invalid("卡片「%s」要召喚的手下不存在" % c["name"])
                if e["op"] == "give_card" and e["id"] not in builtin | ids:
                    raise Invalid("卡片「%s」要拿的卡不存在" % c["name"])
                if e["op"] == "pick" and any(x not in builtin | ids or x in quests for x in e.get("ids", [])):
                    raise Invalid("卡片「%s」三選一的名單裡有不存在的卡或任務卡" % c["name"])
    return {"series": series, "cards": cards}


def run(cmd, timeout):
    try:
        p = subprocess.run(cmd, cwd=ROOT, capture_output=True, timeout=timeout)
        return p.returncode, (p.stdout + p.stderr).decode("utf-8", "replace")
    except (OSError, subprocess.TimeoutExpired) as err:
        return -1, str(err)


def art_ids(custom):
    return [c["id"] for c in custom.get("cards", []) if os.path.isfile(os.path.join(ROOT, "art", c["id"] + ".png"))]


def state():
    custom = read_json(CUSTOM, {"series": [], "cards": []})
    console, _gui = find_godot()
    return {"base": read_json(BASE, {}), "custom": custom, "art": art_ids(custom), "godot": bool(console),
            "limits": {"name": NAME_MAX, "text": TEXT_MAX, "desc": DESC_MAX}}


def do_save(data):
    base = read_json(BASE, None)
    if not base:
        raise Invalid("找不到 tools/studio/base.json（內建卡牌的參考資料）")
    custom = clean(data, base)
    os.makedirs(os.path.dirname(CUSTOM), exist_ok=True)
    tmp = CUSTOM + ".tmp"
    with open(tmp, "w", encoding="utf-8", newline="\n") as f:
        json.dump(custom, f, ensure_ascii=False, indent="\t")
        f.write("\n")
    os.replace(tmp, CUSTOM)
    notes = []
    code, out = run([sys.executable, os.path.join(ROOT, "tools", "make_fonts.py")], 180)
    if code != 0:
        notes.append("字型沒有更新成功，新卡裡的字在遊戲中可能顯示成方框。（%s）" % out.strip().splitlines()[-1:])
    elif "來源字型沒有這些字" in out:
        line = [ln for ln in out.splitlines() if "來源字型沒有這些字" in ln][0]
        notes.append("有些字字型裡沒有，遊戲中會顯示成方框：" + line.split("：", 1)[-1])
    console, _gui = find_godot()
    checked = False
    if console:
        code, out = run([console, "--headless", "--path", ROOT, "--", "--checkdb"], 90)
        checked = "DB OK" in out
        notes += ["遊戲讀取時的提醒：" + ln[5:] for ln in out.splitlines() if ln.startswith("WARN ")]
        if not checked:
            notes.append("遊戲沒辦法讀取這份資料，請把這個訊息告訴 Claude。")
    return {"ok": True, "custom": custom, "art": art_ids(custom), "notes": notes, "checked": checked}


def do_play():
    console, gui = find_godot()
    if not gui:
        raise Invalid("還沒設定 Godot 的位置（tools/studio/config.json）")
    run([console, "--headless", "--path", ROOT, "--import"], 240)   # 讓新的字型和卡圖生效
    subprocess.Popen([gui, "--path", ROOT], cwd=ROOT)
    return {"ok": True}


class Handler(BaseHTTPRequestHandler):
    server_version = "HanbaoStudio/1.0"

    def log_message(self, fmt, *args):
        pass

    def local_only(self):
        """只處理這個頁面自己發出的請求：擋掉別的網站偷偷呼叫這台電腦上的工作室。"""
        if self.headers.get("Host", "") not in HOSTS:
            return False
        origin = self.headers.get("Origin")
        return origin is None or origin in {"http://" + h for h in HOSTS}

    def send(self, code, body, ctype="application/json; charset=utf-8"):
        if not isinstance(body, bytes):
            body = json.dumps(body, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if not self.local_only():
            return self.send(403, {"error": "只能從這台電腦使用"})
        path = self.path.split("?", 1)[0]
        if path in ("/", "/index.html"):
            with open(os.path.join(HERE, "index.html"), "rb") as f:
                return self.send(200, f.read(), "text/html; charset=utf-8")
        if path == "/api/state":
            return self.send(200, state())
        m = ART_RE.match(path)
        if m:
            file = os.path.join(ROOT, "art", m.group(1) + ".png")
            if os.path.isfile(file):
                with open(file, "rb") as f:
                    return self.send(200, f.read(), "image/png")
        self.send(404, {"error": "找不到"})

    def do_POST(self):
        if not self.local_only() or "application/json" not in self.headers.get("Content-Type", ""):
            return self.send(403, {"error": "只能從這台電腦使用"})
        try:
            size = int(self.headers.get("Content-Length", "0"))
            if size > 2_000_000:
                raise Invalid("資料太大了")
            data = json.loads(self.rfile.read(size).decode("utf-8") or "{}")
            if self.path == "/api/save":
                with save_lock:
                    return self.send(200, do_save(data))
            if self.path == "/api/play":
                return self.send(200, do_play())
            self.send(404, {"error": "找不到"})
        except Invalid as err:
            self.send(400, {"error": str(err)})
        except ValueError:
            self.send(400, {"error": "資料格式不對"})


def main():
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    url = "http://127.0.0.1:%d/" % PORT
    try:
        httpd = ThreadingHTTPServer(("127.0.0.1", PORT), Handler)
    except OSError:
        print("卡牌工作室好像已經開著了，直接打開瀏覽器：", url)
        webbrowser.open(url)
        return 0
    print("憨包戰紀 · 卡牌工作室")
    print("網址：", url)
    print("要關掉工作室：關閉這個視窗，或按 Ctrl+C。")
    if "--no-browser" not in sys.argv:
        threading.Timer(0.6, webbrowser.open, [url]).start()
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
