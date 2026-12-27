# -*- coding: utf-8 -*-
"""本機的假 Supabase：只有憨包戰紀用到的那幾個網址，帳號和存檔都放在記憶體裡，關掉就沒了。
拿來測 scripts/cloud.gd 真正的連線程式，不用動到正式的 Supabase 專案。

    python tools/fake_supabase.py [port]        預設 8770
    Godot -- --cloudtest=http://127.0.0.1:8770  跑一輪註冊、登入、存檔、衝突、刪帳號

規則照真的：密碼不對回 400、帳號重複回 422、只讀得到自己那一列、改存檔要指定現在是第幾版。
資料表（/rest/v1）的回應也照真的：用 gzip 壓縮，而且讓網頁讀得到 Content-Encoding 這個標頭
（網頁版的 Godot 看到它會想自己再解壓縮一次，瀏覽器其實已經解過了；cloud.gd 在網頁版要關掉 accept_gzip）。
"""
import gzip
import json
import sys
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse, parse_qs

LOCK = threading.Lock()
USERS = {}      # id -> {email, pw, name}
TOKENS = {}     # access token -> id
REFRESH = {}    # refresh token -> id
SAVES = {}      # id -> {data, rev, name}
SEQ = [0]
KEY = "test-key"


def grant(uid):
    SEQ[0] += 1
    n = SEQ[0]
    TOKENS["tok%d" % n] = uid
    REFRESH["ref%d" % n] = uid
    return 200, {"access_token": "tok%d" % n, "refresh_token": "ref%d" % n, "expires_in": 3600,
                 "user": {"id": uid, "user_metadata": {"name": USERS[uid]["name"]}}}


class H(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def out(self, code, body=None):
        raw = b"" if body is None else json.dumps(body).encode("utf-8")
        zipped = raw and self.path.startswith("/rest/") and "gzip" in (self.headers.get("Accept-Encoding") or "")
        if zipped:
            raw = gzip.compress(raw)
        self.send_response(code)
        if zipped:
            self.send_header("Content-Encoding", "gzip")
            self.send_header("Access-Control-Expose-Headers", "Content-Encoding, Content-Location, Content-Range, Content-Type, Date, Location, Server, Transfer-Encoding, Range-Unit")
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Headers", "apikey, authorization, content-type, prefer")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, PATCH, PUT, DELETE, OPTIONS")
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def do_OPTIONS(self):
        self.out(200, {})

    def handle_any(self, method):
        n = int(self.headers.get("Content-Length") or 0)
        raw = self.rfile.read(n) if n else b""
        try:
            b = json.loads(raw.decode("utf-8")) if raw else {}
        except ValueError:
            return self.out(400, {"message": "bad json"})
        if self.headers.get("apikey") != KEY:
            return self.out(401, {"message": "Invalid API key"})
        u = urlparse(self.path)
        q = {k: v[0] for k, v in parse_qs(u.query).items()}
        auth = self.headers.get("Authorization") or ""
        with LOCK:
            code, body = route(method, u.path, q, b, auth[7:] if auth.startswith("Bearer ") else "")
        self.out(code, body)

    def do_GET(self):
        self.handle_any("GET")

    def do_POST(self):
        self.handle_any("POST")

    def do_PATCH(self):
        self.handle_any("PATCH")

    def do_PUT(self):
        self.handle_any("PUT")


def route(method, path, q, b, token):
    if path == "/auth/v1/signup":
        if len(str(b.get("password", ""))) < 6:
            return 422, {"error_code": "weak_password", "msg": "Password should be at least 6 characters"}
        for uid in USERS:
            if USERS[uid]["email"] == b.get("email"):
                return 422, {"error_code": "user_already_exists", "msg": "User already registered"}
        SEQ[0] += 1
        uid = "00000000-0000-0000-0000-%012d" % SEQ[0]
        USERS[uid] = {"email": b.get("email"), "pw": b.get("password"), "name": (b.get("data") or {}).get("name", "")}
        return grant(uid)
    if path == "/auth/v1/token" and q.get("grant_type") == "password":
        for uid in USERS:
            if USERS[uid]["email"] == b.get("email") and USERS[uid]["pw"] == b.get("password"):
                return grant(uid)
        return 400, {"error_code": "invalid_credentials", "msg": "Invalid login credentials"}
    if path == "/auth/v1/token" and q.get("grant_type") == "refresh_token":
        uid = REFRESH.pop(b.get("refresh_token"), None)
        if uid is None or uid not in USERS:
            return 400, {"error_code": "refresh_token_not_found", "msg": "Invalid Refresh Token"}
        return grant(uid)
    me = TOKENS.get(token)
    if me is None or me not in USERS:
        return 401, {"message": "JWT expired"}
    if path == "/auth/v1/logout":
        TOKENS.pop(token, None)
        return 204, None
    if path == "/auth/v1/user" and method == "PUT":
        if USERS[me]["pw"] == b.get("password"):
            return 422, {"error_code": "same_password", "msg": "New password should be different"}
        USERS[me]["pw"] = b.get("password")
        return 200, {"id": me}
    if path == "/rest/v1/rpc/delete_account":
        USERS.pop(me, None)
        SAVES.pop(me, None)
        return 204, None
    if path == "/rest/v1/saves":
        want = q.get("user_id", "")
        if method == "GET":   # 權限規則：不管怎麼問，只看得到自己那一列
            if me not in SAVES or (want and want != "eq." + me):
                return 200, []
            return 200, [{"data": SAVES[me]["data"], "rev": SAVES[me]["rev"]}]
        if method == "POST":
            if b.get("user_id") != me:
                return 403, {"code": "42501", "message": "new row violates row-level security policy"}
            if me in SAVES:
                return 409, {"code": "23505", "message": "duplicate key"}
            SAVES[me] = {"data": b.get("data"), "rev": int(b.get("rev", 0)), "name": b.get("name", "")}
            return 201, None
        if method == "PATCH":
            if want != "eq." + me or me not in SAVES or q.get("rev") != "eq.%d" % SAVES[me]["rev"]:
                return 200, []
            SAVES[me]["data"] = b.get("data")
            SAVES[me]["rev"] = int(b.get("rev", 0))
            return 200, [{"rev": SAVES[me]["rev"]}]
    return 404, {"message": "not found"}


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8770
    print("fake supabase on http://127.0.0.1:%d  (apikey: %s)" % (port, KEY), flush=True)
    ThreadingHTTPServer(("127.0.0.1", port), H).serve_forever()
