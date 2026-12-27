extends Node
## 帳號和雲端存檔。後端是 Supabase：Auth 管帳號和密碼，一張 saves 資料表放每個帳號的整份遊戲進度
## （資料表、權限規則的 SQL 在 tools/supabase.sql，換一個 Supabase 專案時照著跑一次）。
##
## 帳號是玩家自己取的英文名字。Supabase 的 Auth 一定要信箱，所以拿「帳號@MAIL_DOMAIN」當信箱；
## 不會真的寄信，後台的 Authentication → Sign In / Providers → Email 要把「Confirm email」關掉。
## 密碼只送給 Supabase，遊戲和這台裝置都不會存；這台裝置只記得「重新整理用的憑證」（refresh token），下次開遊戲不用再登入。
##
## KEY 是公開金鑰（publishable／anon）：本來就是放在網頁裡給所有人用的，不是秘密。
## 誰能讀寫哪些資料由資料表的 RLS 規則管：每個人只碰得到自己那一列。千萬不要把 secret／service_role 金鑰放進來。
##
## 存檔的版本：每一列有一個 rev，每存一次加一。上傳時指定「雲端現在要是我上次看到的那一版」，
## 不是的話（別台裝置存過）就不寫，回報 conflict，由 main.gd 改拿雲端那一份。

const URL := "https://vimfssymthzsqhujnkxj.supabase.co"   # https://<專案代號>.supabase.co
const KEY := "sb_publishable_Cv3sP6sqjARrhIurX8dblA_Q3hVRGdh"   # 公開金鑰
const MAIL_DOMAIN := "players.hanbao-saga.app"
const NAME_MIN := 3
const NAME_MAX := 16
const PASS_MIN := 6
const PASS_MAX := 64
const TIMEOUT := 15.0

var url := URL            # 測試可以換成別的
var key := KEY
var fake := Callable()    # 測試用：不連線，改問這個函式（method, path, body, token）→ {code, body}
var keep := true          # 要不要把登入狀態寫進檔案（測試時關掉）
var skip := false         # 玩家按過「先不登入」：開遊戲不用再問
var uid := ""             # 登入中的帳號（Supabase 的使用者代號）；空的＝訪客
var acct := ""            # 帳號名稱
var access := ""          # 存取用的憑證（一小時過期，只放在記憶體）
var refresh := ""         # 重新整理用的憑證
var expires := 0.0        # access 什麼時候過期（unix 秒）
var rev := -1             # 這台裝置上次跟雲端對齊的版本；-1＝還不知道，0＝雲端還沒有存檔
var dirty := false        # 這台裝置有還沒傳上去的進度
var last_uid := ""        # 上一次登入的是誰（登出或登入過期後還記著，rev／dirty 才接得回去）
var sent := ""            # 上一次上傳的內容的指紋（digest）：傳成功了卻沒收到回音時，下次認得出雲端那一版是自己傳的
var sent_rev := -1        # 那一次上傳成功的話，雲端會變成第幾版
var last_err := ""        # 最近一次請求怎麼失敗的（給帳號畫面顯示，方便回報問題）；成功就是空的


func enabled() -> bool:
	return (url != "" and key != "") or fake.is_valid()


func signed_in() -> bool:
	return uid != ""


## 一份存檔內容的指紋。先轉成文字再讀回來一次，數字的寫法才會跟雲端拿下來的一樣。
static func digest(data) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(data))).md5_text()


static func mail_of(nm: String) -> String:
	return nm.to_lower() + "@" + MAIL_DOMAIN


## 帳號和密碼合不合規定。合格回傳空字串，不合格回傳要給玩家看的話。
static func check(nm: String, pw: String) -> String:
	if nm.length() < NAME_MIN or nm.length() > NAME_MAX:
		return "帳號要 %d～%d 個字。" % [NAME_MIN, NAME_MAX]
	for ch in nm:
		var c := ch.unicode_at(0)
		if not ((c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 95):
			return "帳號只能用英文、數字和底線。"
	if pw.length() < PASS_MIN:
		return "密碼至少要 %d 個字。" % PASS_MIN
	if pw.length() > PASS_MAX:
		return "密碼最多 %d 個字。" % PASS_MAX
	return ""


# ---- 這台裝置的登入狀態

const SESSION_PATH := "user://account.json"


func load_session() -> void:
	uid = ""
	acct = ""
	access = ""
	refresh = ""
	expires = 0.0
	rev = -1
	dirty = false
	last_uid = ""
	skip = false
	sent = ""
	sent_rev = -1
	last_err = ""
	if not keep or not FileAccess.file_exists(SESSION_PATH):
		return
	var f := FileAccess.open(SESSION_PATH, FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text()) if f != null else null
	if not (d is Dictionary):
		return
	last_uid = str(d.get("last_uid", ""))
	skip = d.get("skip", false) == true
	sent = str(d.get("sent", ""))
	sent_rev = int(d.get("sent_rev", -1)) if (d.get("sent_rev") is float or d.get("sent_rev") is int) else -1
	rev = int(d.get("rev", -1)) if (d.get("rev") is float or d.get("rev") is int) else -1
	dirty = d.get("dirty", false) == true
	if str(d.get("uid", "")) != "" and str(d.get("refresh", "")) != "":
		uid = str(d.uid)
		acct = str(d.get("acct", ""))
		refresh = str(d.refresh)
		last_uid = uid


func save_session() -> void:
	if not keep:
		return
	var f := FileAccess.open(SESSION_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({uid = uid, acct = acct, refresh = refresh, rev = rev, dirty = dirty, last_uid = last_uid, skip = skip, sent = sent, sent_rev = sent_rev}))
		f.close()


## 有進度還沒傳上去。
func mark_dirty() -> void:
	if uid != "" and not dirty:
		dirty = true
		save_session()


## 這台裝置不再是登入狀態（登出、登入過期）。last_uid、rev、dirty 留著：同一個帳號再登入時接得回去。
func drop() -> void:
	uid = ""
	acct = ""
	access = ""
	refresh = ""
	expires = 0.0
	save_session()


# ---- 跟 Supabase 講話

## 送一個請求。回傳 {code, body}；code 0 是連不上。
func _call(method: int, path: String, body = null, as_user: bool = true, prefer: String = "") -> Dictionary:
	if fake.is_valid():
		await get_tree().process_frame
		var fr: Dictionary = fake.call(method, path, body, access if as_user else "")
		last_err = "" if (int(fr.code) >= 200 and int(fr.code) < 400) else "H%d" % int(fr.code)
		return fr
	var h := HTTPRequest.new()
	h.timeout = TIMEOUT
	# 網頁版：瀏覽器已經把壓縮過的回應解開了，但 Supabase 的資料表（/rest/v1）會讓網頁讀到「Content-Encoding: gzip」，
	# Godot 看到就想自己再解一次，結果失敗、整個請求算連不上。所以網頁版不讓 Godot 碰壓縮。
	h.accept_gzip = not OS.has_feature("web")
	add_child(h)
	var headers := PackedStringArray(["apikey: " + key, "Content-Type: application/json"])
	if as_user and access != "":
		headers.append("Authorization: Bearer " + access)
	if prefer != "":
		headers.append("Prefer: " + prefer)
	var err := h.request(url + path, headers, method, "" if body == null else JSON.stringify(body))
	if err != OK:
		h.queue_free()
		last_err = "E%d" % err
		return {code = 0, body = null}
	var r: Array = await h.request_completed
	h.queue_free()
	var text: String = (r[3] as PackedByteArray).get_string_from_utf8()
	var good: bool = int(r[0]) == HTTPRequest.RESULT_SUCCESS
	# R＝Godot 的 HTTPRequest 結果代號（沒連上、逾時、解壓縮失敗…），H＝伺服器回的狀態碼
	last_err = ("R%d" % int(r[0])) if not good else ("H%d" % int(r[1])) if int(r[1]) >= 400 else ""
	return {code = int(r[1]) if good else 0, body = JSON.parse_string(text) if text != "" else null}


## Supabase 回的錯誤換成給玩家看的話。
func _why(r: Dictionary, signing_up: bool) -> String:
	if int(r.code) == 0:
		return "連不上伺服器，請檢查網路後再試一次。"
	var b: Dictionary = r.body if r.body is Dictionary else {}
	var code := str(b.get("error_code", b.get("code", "")))
	var msg := str(b.get("msg", b.get("error_description", b.get("message", "")))).to_lower()
	if code == "user_already_exists" or code == "email_exists" or msg.contains("already registered"):
		return "這個帳號已經有人用了，換一個名字。"
	if code == "invalid_credentials" or msg.contains("invalid login"):
		return "帳號或密碼不對。"
	if code == "weak_password" or msg.contains("password should"):
		return "密碼太簡單了，至少要 %d 個字。" % PASS_MIN
	if int(r.code) == 429 or code.contains("rate_limit"):
		return "太多人在試了，請等一下再來。"
	if code == "signup_disabled":
		return "現在沒有開放註冊。"
	return ("註冊" if signing_up else "登入") + "沒有成功（%d %s），請再試一次。" % [int(r.code), code]


func _take(b: Dictionary, nm: String) -> bool:
	var user: Dictionary = b.get("user", {}) if b.get("user") is Dictionary else {}
	if str(b.get("access_token", "")) == "" or str(user.get("id", "")) == "":
		return false
	access = str(b.access_token)
	refresh = str(b.get("refresh_token", ""))
	expires = Time.get_unix_time_from_system() + float(b.get("expires_in", 3600))
	var meta: Dictionary = user.get("user_metadata", {}) if user.get("user_metadata") is Dictionary else {}
	uid = str(user.id)
	acct = str(meta.get("name", nm)) if str(meta.get("name", nm)) != "" else nm
	if uid != last_uid:   # 換了一個帳號：之前記的版本不算數
		rev = -1
		dirty = false
		sent = ""
		sent_rev = -1
	last_uid = uid
	save_session()
	return true


## 註冊新帳號，成功就直接是登入狀態。回傳 {ok, err}。
func signup(nm: String, pw: String) -> Dictionary:
	var r: Dictionary = await _call(HTTPClient.METHOD_POST, "/auth/v1/signup", {email = mail_of(nm), password = pw, data = {name = nm}}, false)
	if int(r.code) == 200 and r.body is Dictionary:
		if _take(r.body, nm):
			return {ok = true, err = ""}
		return {ok = false, err = "註冊了，但伺服器要求先驗證信箱（後台的 Confirm email 還開著）。"}
	return {ok = false, err = _why(r, true)}


func login(nm: String, pw: String) -> Dictionary:
	var r: Dictionary = await _call(HTTPClient.METHOD_POST, "/auth/v1/token?grant_type=password", {email = mail_of(nm), password = pw}, false)
	if int(r.code) == 200 and r.body is Dictionary and _take(r.body, nm):
		return {ok = true, err = ""}
	return {ok = false, err = _why(r, false)}


## 存取用的憑證還能用嗎？快過期就換一張新的。回傳 false：連不上，或這台裝置的登入已經失效（這時 uid 會被清掉）。
func alive() -> bool:
	if uid == "":
		return false
	if access != "" and Time.get_unix_time_from_system() < expires - 60.0:
		return true
	var nm := acct
	var r: Dictionary = await _call(HTTPClient.METHOD_POST, "/auth/v1/token?grant_type=refresh_token", {refresh_token = refresh}, false)
	if int(r.code) == 200 and r.body is Dictionary and _take(r.body, nm):
		return true
	if int(r.code) >= 400 and int(r.code) < 500:   # 憑證失效（太久沒開、在別的地方被登出）：要重新登入
		drop()
	return false


func logout() -> void:
	if uid != "" and access != "":
		await _call(HTTPClient.METHOD_POST, "/auth/v1/logout?scope=local", null, true)
	drop()


## 讀雲端的存檔。回傳 {ok, found, data, rev}。
func pull() -> Dictionary:
	if not await alive():
		return {ok = false, found = false, data = {}, rev = -1}
	var r: Dictionary = await _call(HTTPClient.METHOD_GET, "/rest/v1/saves?select=data,rev&user_id=eq." + uid)
	if int(r.code) != 200 or not (r.body is Array):
		return {ok = false, found = false, data = {}, rev = -1}
	if r.body.is_empty() or not (r.body[0] is Dictionary) or not (r.body[0].get("data") is Dictionary):
		return {ok = true, found = false, data = {}, rev = 0}
	return {ok = true, found = true, data = r.body[0].data, rev = int(r.body[0].get("rev", 0))}


## 把進度傳上雲端。回傳 {ok, conflict}。conflict：雲端已經不是我上次看到的那一版（別台裝置存過），沒有寫進去。
func push(data: Dictionary) -> Dictionary:
	if not await alive():
		return {ok = false, conflict = false}
	if rev < 0:
		return {ok = false, conflict = true}   # 還沒跟雲端對過：先 pull
	var was_dirty := dirty
	dirty = false
	sent = digest(data)
	sent_rev = rev + 1
	save_session()   # 先記下來：送出去之後網頁被關掉、或回音沒收到，下次還認得
	var r: Dictionary
	var ok := false
	var conflict := false
	if rev == 0:
		r = await _call(HTTPClient.METHOD_POST, "/rest/v1/saves", {user_id = uid, name = acct, data = data, rev = 1}, true, "return=minimal")
		ok = int(r.code) == 201
		conflict = int(r.code) == 409
	else:
		r = await _call(HTTPClient.METHOD_PATCH, "/rest/v1/saves?user_id=eq.%s&rev=eq.%d" % [uid, rev], {data = data, rev = rev + 1}, true, "return=representation")
		ok = int(r.code) == 200 and r.body is Array and r.body.size() == 1
		conflict = int(r.code) == 200 and r.body is Array and r.body.is_empty()
	if ok:
		rev += 1
	else:
		dirty = dirty or was_dirty
	save_session()
	return {ok = ok, conflict = conflict}


## 換密碼（要在登入狀態）。回傳 {ok, err}。
func set_password(pw: String) -> Dictionary:
	if not await alive():
		return {ok = false, err = "連不上伺服器，請檢查網路後再試一次。"}
	var r: Dictionary = await _call(HTTPClient.METHOD_PUT, "/auth/v1/user", {password = pw})
	if int(r.code) == 200:
		return {ok = true, err = ""}
	var b: Dictionary = r.body if r.body is Dictionary else {}
	if str(b.get("error_code", "")) == "same_password":
		return {ok = false, err = "新密碼跟原本的一樣。"}
	return {ok = false, err = _why(r, false).replace("登入", "換密碼")}


## 刪掉這個帳號和它的雲端存檔（資料庫的 delete_account 函式）。回傳成功沒有。
func delete_account() -> bool:
	if not await alive():
		return false
	var r: Dictionary = await _call(HTTPClient.METHOD_POST, "/rest/v1/rpc/delete_account", {})
	if int(r.code) != 200 and int(r.code) != 204:
		return false
	rev = -1
	dirty = false
	last_uid = ""
	drop()
	return true
