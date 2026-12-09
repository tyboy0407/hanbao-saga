extends Control
## 憨包戰紀 — 夜市擂台卡牌對戰雛型。
## 整個畫面用程式碼建立；規則引擎、AI 與介面都在這支腳本裡。

signal never   # 永遠不會發出：被放棄的對局流程會停在這個訊號上（見 wait）

const DB = preload("res://scripts/cards.gd")
const NET = preload("res://scripts/net.gd")

## 場上手下的小狀態圖示（像素點陣）。k=外框 w=白 y=黃 b=藍
const ICONS := {
	skull = ["..kkkkk..", ".kwwwwwk.", "kwwwwwwwk", "kwkkwkkwk", "kwkkwkkwk", "kwwwkwwwk", ".kwwwwwk.", ".kwkwkwk.", "..kkkkk.."],
	hourglass = ["kkkkkkkkk", ".kwwwwwk.", ".kyyyyyk.", "..kyyyk..", "...kyk...", "..kwywk..", ".kwwywwk.", ".kyyyyyk.", "kkkkkkkkk"],
	spark = ["....k....", "...kyk...", "...kyk...", ".kkyyykk.", "kyyyyyyyk", ".kkyyykk.", "...kyk...", "...kyk...", "....k...."],
	sleep = ["kkkkkkkkk", "kbbbbbbbk", "kkkkkbbbk", "...kbbbk.", "..kbbbk..", ".kbbbk...", "kbbbkkkkk", "kbbbbbbbk", "kkkkkkkkk"],
	snow = ["....k....", ".k.kbk.k.", "kbkkbkkbk", ".kkbbbkk.", "kbbbwbbbk", ".kkbbbkk.", "kbkkbkkbk", ".k.kbk.k.", "....k...."],
}
const ICON_COLORS := {"k": "2a1a12", "w": "fff4dc", "y": "ffd23f", "b": "8fd3ff"}

const W := 1280.0
const H := 720.0
const INK := Color("3a2416")
const CREAM := Color("fff4dc")
const PAPER := Color("fffaf0")
const GOLD := Color("d9a441")
const COIN := Color("f2c035")
const GREEN := Color("7cfc8a")
const PICK := Color("ffd23f")
const ATK_C := Color("f08a1c")
const HP_C := Color("e0335e")
const ICE := Color("8fd3ff")
const NO_COLOR := Color(0, 0, 0, 0)
const BOARD_RECT := Rect2(96, 136, 1000, 320)
const HAND_RECT := Rect2(330, 600, 620, 120)  # 手牌露出來的範圍
const CARD_SIZE := Vector2(124, 176)
const MINION_SIZE := Vector2(104, 112)
const HERO_SIZE := 108.0
const HERO_CARD_W := 196.0        # 夜市備攤裡一張攤販介紹卡的寬度（六張排一排）
const HERO_Y := [462.0, 22.0]     # [玩家, 對手] 英雄頭像的 y
const MAX_BOARD := 7
const MAX_HAND := 10
const MAX_COINS := 10

const SAVE_PATH := "user://save.json"
const START_COINS := 1000                              # 新玩家的金幣
const PACK_COST := 500                                 # 一包卡的價錢
const PACK_SIZE := 6                                   # 一包幾張
## 電腦對戰的難度。win：打贏的獎金（平手拿一半）。前三級是公平的：只差在電腦聰不聰明、牌組強不強。
## 最後一級擺明作弊（見 BOSS_*），要先打贏一次「困難」才會開放。
const LEVELS := [
	{name = "簡單", win = 50, color = "9be38a", desc = "電腦常常失誤，牌組也比較弱。適合熟悉玩法。"},
	{name = "普通", win = 100, color = "f2c035", desc = "電腦出牌中規中矩，牌組強度跟你的牌組差不多。"},
	{name = "困難", win = 200, color = "ff9a5c", desc = "電腦每一步都會先在腦中試打一遍再出手，牌組也比你的強一截。"},
	{name = "引趴斯波", win = 500, color = "ff5c7a", desc = "擺明不公平：電腦有 45 點生命、起手多兩張牌、銅板永遠比你多一枚，還用上整副強牌。"},
]
const LV_HARD := 2
const LV_BOSS := 3
const SOLO_LOSE := 20     # 打輸電腦的安慰獎
const HARD_EXTRA := 3     # 困難：電腦比玩家多幾張強卡
const BOSS_HP := 45       # 引趴斯波：電腦英雄的生命
const BOSS_CARDS := 2     # 引趴斯波：電腦起手多拿幾張牌
# 簡單的電腦會犯的錯（每次要做那件事之前擲一次骰子）
const EASY_SKIP_CARD := 0.15      # 還有牌能出卻不出了
const EASY_SKIP_POWER := 0.3      # 忘了用攤販能力
const EASY_SKIP_ATTACK := 0.08    # 還有手下能攻擊卻不打了
const EASY_RANDOM_ATTACK := 0.3   # 不挑目標隨便打
# 困難的電腦幫局面打分數時的比重（用 --simlv 量過幾組，這組最會贏）
const W_FACE := 0.45    # 對手英雄每一點生命
const W_SELF := 0.3     # 自己英雄每一點生命
const W_HAND := 1.5     # 每一張手牌
const W_ENEMY := 1.1    # 對手的手下比自己的手下多算一點（清場優先）
const STAKE_MIN := 100                                 # 連線對戰押注的範圍
const STAKE_MAX := 500
const MONEY := Color("ffd23f")
const GRID_K := 0.9                                    # 收藏格子裡卡片的縮放
const GRID_DX := 130.0
const GRID_DY := 196.0

var G: Dictionary = {}
var busy := false
var sel: Dictionary = {}      # {type: card|minion|power|drag, uid, targets: Array 或 null}
var press: Dictionary = {}    # 手牌按下／拖曳狀態
var speed := 1.0
var sim := false
var fast_sim := false   # 模擬對戰：不畫畫面，跑得快很多
var dry := false        # 電腦正在腦中試打（見 think）：不畫畫面、不發獎金、不送網路訊息
var uid_seq := 0
var seen: Dictionary = {}
var nodes: Dictionary = {}    # uid -> 目前畫面上的節點
var mull_set: Dictionary = {}
var log_count := -1
var tex_cache: Dictionary = {}
var text_size_cache: Dictionary = {}
var mouse_pos := Vector2.ZERO  # 滑鼠位置（畫布座標），由 _input 更新

var font: Font
var font_bold: Font
var stage: Control
var rows: Array = [null, null]
var hero_boxes: Array = [null, null]
var info_boxes: Array = [null, null]
var hand_box: Control
var enemy_hand_box: Control
var history_box: Control
var deck_boxes: Array = [null, null]
var end_btn: Button
var turn_lbl: Label
var board_tip: Label
var arrow: Control
var fx: Control
var preview: Control
var reveal_box: Control
var banner_lbl: Label
var hint_lbl: Label
var start_layer: Control
var mull_layer: Control
var over_layer: Control
var power_node: Control
var hint_tween: Tween
var quit_btn: Button
var quit_armed_ms := 0
var game_id := 0              # 每開一局／離開一局就加一，讓上一局還在跑的流程停下來

# ---- 連線對戰 ----
var net: Node
var net_mode := ""            # ""：單人對電腦｜"host"：房主（跑規則）｜"guest"：訪客（只顯示房主傳來的畫面）
var room_code := ""
var peer_id := ""             # 房主記住的對手連線代號
var peer_seen_ms := 0
var net_was_open := false
var host_broker := 0
var retry_count := 0
var my_hero := "chicken"
var invite_code := ""         # 從網址 ?room= 帶進來的房號
var join_digits := ""
var join_start_ms := 0
var join_sent_ms := 0
var joined := false
var mull_sent := false
var pending_ms := 0           # 訪客送出動作後，等房主回應的起始時間
var last_snap_hash := 0
var last_snap_ms := 0
var snap_dirty := false       # 房主：局面有變、還沒傳給訪客
var peer_act_n := 0           # 房主：已經處理到訪客的第幾個動作
var act_seq := 0              # 訪客：自己送出的動作編號
var pending_act: Dictionary = {}
var last_applied_hash := 0
var hb_ms := 0
var over_shown := false
var lobby_layer: Control
var lobby_status: Label
var net_lbl: Label
var rotate_lbl: Label

# ---- 觸控 ----
var touch_mode := false
var hold_token := 0
var hold_shown := false
var debug_input := false      # 網址加上 ?debug=1 時，把觸控／滑鼠事件印到瀏覽器主控台

# ---- 玩家資料與選單 ----
var prof: Dictionary = {}     # {coins 金幣, cards {卡片: 張數}, decks {攤販: [卡片…]}, hero 出戰攤販}
var save_enabled := true      # 開發用的測試模式不讀寫存檔
var stake_paid := 0           # 這一局已經付出去的押注
var settled := true           # 這一局的金幣結算過了沒
var result_note := ""         # 結算說明，顯示在結束畫面
var menu_note := ""           # 回主選單時要顯示一次的訊息
var dev_brain := 1            # 測試時代替玩家出牌的電腦用哪一級的腦袋
var screen := "menu"          # 目前在哪個選單畫面
var edit_hero := ""           # 正在編誰的牌組
var grid_tab := "neutral"     # 收藏格子顯示哪一類："neutral"＝共用，或攤販代號
var grid_page := 0
var cell_press: Dictionary = {}
var last_pack: Array = []
var toast_lbl: Label
var album_from := "shop"      # 圖鑑是從哪裡打開的，按返回就回那裡
var shop_series := 0          # 夜市服務處正在看第幾個卡包系列
var custom_warnings: Array = []


# ============================================================ 啟動

func _ready() -> void:
	randomize()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = mk_font(500)
	font_bold = mk_font(800)
	net = NET.new()
	add_child(net)
	net.opened.connect(_on_net_opened)
	net.closed.connect(_on_net_closed)
	net.message.connect(_on_net_message)
	if not OS.get_cmdline_user_args().has("--uitest"):   # 介面測試用自己的假卡，結果才不會跟著工作室的內容變
		custom_warnings = DB.load_custom()   # 卡牌工作室做的自訂卡
	for w in custom_warnings:
		push_warning(w)
	save_enabled = OS.get_cmdline_user_args().is_empty()   # 帶測試參數啟動時，用全新的資料、不動到玩家的存檔
	load_profile()
	if OS.has_feature("web"):
		var q = JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('room') || ''")
		if q is String and q.length() == 6 and q.is_valid_int():
			invite_code = q
		debug_input = str(JavaScriptBridge.eval("window.location.search")).contains("debug=1")
	build_stage()
	resized.connect(_layout_stage)
	_layout_stage()
	show_start()
	dev_mode.call_deferred()


## 優先用專案內附的字型（網頁版和手機沒有系統字型可用）；沒有才退回系統字型。
func mk_font(weight: int) -> Font:
	var path := "res://fonts/hanbao-%s.ttf" % ("bold" if weight >= 700 else "regular")
	if ResourceLoader.exists(path):
		return load(path)
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Microsoft JhengHei UI", "Microsoft JhengHei", "PingFang TC", "Noto Sans CJK TC", "Noto Sans TC"])
	f.font_weight = weight
	f.allow_system_fallback = true
	return f


func _layout_stage() -> void:
	stage.position = ((size - Vector2(W, H)) / 2).floor()
	if rotate_lbl != null:
		rotate_lbl.visible = size.y > size.x * 1.05   # 直拿手機：提醒轉成橫向
		rotate_lbl.position = Vector2(0, maxf(0.0, stage.position.y - 250))
		rotate_lbl.size = Vector2(size.x, 230)


func _process(_dt: float) -> void:
	if arrow != null and sel.get("targets") != null:
		arrow.queue_redraw()
	if quit_armed_ms > 0 and Time.get_ticks_msec() - quit_armed_ms >= 3000:
		quit_armed_ms = 0
		quit_btn.text = "離開"
	if net_mode != "":
		net_tick()


# ============================================================ 介面小工具

func sb(bg: Color, border: Color = NO_COLOR, bw: int = 0, radius: int = 0, shadow: Color = NO_COLOR, shadow_size: int = 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.shadow_color = shadow
	s.shadow_size = shadow_size
	s.anti_aliasing = true
	return s


func panel(parent: Node, rect: Rect2, style: StyleBox) -> Panel:
	var p := Panel.new()
	p.position = rect.position
	p.size = rect.size
	p.add_theme_stylebox_override("panel", style)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p


func label(parent: Node, rect: Rect2, text: String, fsize: int, color: Color, bold: bool = false, align: int = HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", fsize)
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_override("font", font_bold if bold else font)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	l.position = rect.position
	l.size = rect.size
	return l


func wrap_label(parent: Node, rect: Rect2, text: String, fsize: int, color: Color, align: int = HORIZONTAL_ALIGNMENT_CENTER, valign: int = VERTICAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(rect.size.x, 0)
	l.size = rect.size
	l.text = text
	l.horizontal_alignment = align
	l.vertical_alignment = valign
	l.add_theme_font_size_override("font_size", fsize)
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_override("font", font)
	l.add_theme_constant_override("line_spacing", 0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	l.position = rect.position
	l.size = rect.size
	return l


func badge(parent: Node, center: Vector2, r: float, text: String, bg: Color, fcolor: Color, fsize: int, round_shape: bool = true) -> Label:
	var rr := Vector2(r, r)
	panel(parent, Rect2(center - rr, rr * 2), sb(bg, INK, maxi(2, roundi(r * 0.17)), roundi(r) if round_shape else roundi(r * 0.35)))
	var l := label(parent, Rect2(center - rr * 1.5, rr * 3), text, fsize, fcolor, true)
	l.add_theme_constant_override("outline_size", maxi(3, roundi(fsize * 0.3)))
	l.add_theme_color_override("font_outline_color", INK)
	return l


func mk_button(parent: Node, rect: Rect2, text: String, fsize: int, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_override("font", font_bold)
	b.add_theme_font_size_override("font_size", fsize)
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(key, INK)
	b.add_theme_color_override("font_disabled_color", Color("8a8296"))
	style_button(b, COIN)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	parent.add_child(b)
	b.position = rect.position
	b.size = rect.size
	return b


func style_button(b: Button, base: Color) -> void:
	b.add_theme_stylebox_override("normal", sb(base, INK, 3, 14, Color(0, 0, 0, 0.4), 4))
	b.add_theme_stylebox_override("hover", sb(base.lightened(0.25), INK, 3, 14, Color(0, 0, 0, 0.4), 4))
	b.add_theme_stylebox_override("pressed", sb(base.darkened(0.15), INK, 3, 14))
	b.add_theme_stylebox_override("disabled", sb(Color("4a4260"), Color("2a2440"), 3, 14))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


func art_tex(img: String) -> Texture2D:
	if not tex_cache.has(img):
		var path := "res://art/%s.png" % img
		tex_cache[img] = load(path) if ResourceLoader.exists(path) else null
	return tex_cache[img]


## 放一張像素圖（res://art/<img>.png）；找不到圖時退回用 emoji。
func art_node(parent: Node, rect: Rect2, img: String, fallback: String, fsize: int) -> Control:
	var tex := art_tex(img)
	if tex == null and DB.CARDS.has(img):
		tex = art_tex("placeholder")   # 還沒畫圖的自訂卡：先用暫代圖
	if tex == null:
		return label(parent, rect, fallback, fsize, Color.WHITE)
	var t := TextureRect.new()
	t.texture = tex
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t)
	t.position = rect.position
	t.size = rect.size
	return t


func clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()


func plain(parent: Node, rect: Rect2, filter: int = Control.MOUSE_FILTER_IGNORE) -> Control:
	var c := Control.new()
	c.mouse_filter = filter
	parent.add_child(c)
	c.position = rect.position
	c.size = rect.size
	return c


func overlay() -> Control:
	var o := plain(stage, Rect2(0, 0, W, H), Control.MOUSE_FILTER_STOP)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.04, 0.11, 0.93)
	bg.size = Vector2(W, H)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	o.add_child(bg)
	o.visible = false
	return o


# ============================================================ 建立舞台

func build_stage() -> void:
	var back := ColorRect.new()
	back.color = Color("0b0818")
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)

	stage = Control.new()
	stage.size = Vector2(W, H)
	stage.clip_contents = true
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stage)

	# 夜空漸層
	var g := Gradient.new()
	g.set_color(0, Color("17123a"))
	g.set_color(1, Color("160f30"))
	g.add_point(0.55, Color("2c1b50"))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 8
	gt.height = 256
	var tr := TextureRect.new()
	tr.texture = gt
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.size = Vector2(W, H)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(tr)

	# 燈串
	var lights := plain(stage, Rect2(0, 0, W, 20))
	lights.draw.connect(func() -> void:
		var cols := [Color("ffd166"), Color("ff6b6b"), Color("6bdcff"), Color("9dff9d")]
		for i in 33:
			var p := Vector2(i * 40.0, 7.0 + 3.0 * sin(i * 1.3))
			var col: Color = cols[i % 4]
			lights.draw_circle(p, 9.0, Color(col, 0.22))
			lights.draw_circle(p, 4.0, col))

	# 擂台（場地）：上排對手、下排玩家
	panel(stage, BOARD_RECT, sb(Color("5c1b28"), Color("2a0b12"), 3, 18, Color(0, 0, 0, 0.5), 12))
	var inner := sb(NO_COLOR, Color(GOLD, 0.55), 2, 13)
	inner.draw_center = false
	panel(stage, BOARD_RECT.grow(-8), inner)
	var mid := BOARD_RECT.get_center()
	panel(stage, Rect2(BOARD_RECT.position.x + 24, mid.y - 1, BOARD_RECT.size.x - 48, 2), sb(Color(GOLD, 0.3)))
	var chars := ["憨", "包", "擂", "台"]
	for i in 4:
		var cx := mid.x + (i - 1.5) * 220.0
		panel(stage, Rect2(cx - 16, mid.y - 12, 32, 24), sb(Color("5c1b28")))
		label(stage, Rect2(cx - 20, mid.y - 14, 40, 28), chars[i], 16, Color(GOLD, 0.7), true)
	rows[1] = plain(stage, Rect2(BOARD_RECT.position.x, BOARD_RECT.position.y + 4, BOARD_RECT.size.x, 152))
	rows[0] = plain(stage, Rect2(BOARD_RECT.position.x, BOARD_RECT.position.y + 164, BOARD_RECT.size.x, 152))
	board_tip = label(stage, Rect2(mid.x - 170, mid.y - 15, 340, 30), "▼ 點一下場地，把牌打出去", 15, PICK, true)
	board_tip.add_theme_stylebox_override("normal", sb(Color(0.08, 0.06, 0.16, 0.92), Color(GOLD, 0.6), 2, 10))
	board_tip.visible = false

	# 左側：最近的出牌紀錄（小圖示）
	panel(stage, Rect2(8, 124, 76, 344), sb(Color(0, 0, 0, 0.3), Color(GOLD, 0.25), 2, 12))
	history_box = plain(stage, Rect2(14, 130, 64, 332))

	# 右側：牌庫、回合、結束回合
	deck_boxes[1] = plain(stage, Rect2(1104, 136, 168, 92))
	deck_boxes[0] = plain(stage, Rect2(1104, 364, 168, 92))
	turn_lbl = label(stage, Rect2(1104, 238, 168, 24), "", 15, CREAM, true)
	end_btn = mk_button(stage, Rect2(1112, 266, 152, 60), "結束回合", 22, _on_end_pressed)
	net_lbl = label(stage, Rect2(1100, 332, 176, 22), "", 12, Color(CREAM, 0.8))
	quit_btn = mk_button(stage, Rect2(8, 34, 76, 34), "離開", 14, _on_quit_pressed)
	style_button(quit_btn, Color("c9c2dd"))

	# 銅板：對手在右上、玩家在右下
	for pi in 2:
		var iy := 648.0 if pi == 0 else 14.0
		panel(stage, Rect2(980, iy, 288, 60), sb(Color(0, 0, 0, 0.4), Color(GOLD, 0.35), 2, 14))
		info_boxes[pi] = plain(stage, Rect2(980, iy, 288, 60))

	# 英雄在上下正中間；對手手牌壓在對手英雄後面，玩家手牌疊在最前面
	enemy_hand_box = plain(stage, Rect2(340, -58, 600, 90))
	for pi in 2:
		hero_boxes[pi] = plain(stage, Rect2(400, HERO_Y[pi], 480, HERO_SIZE))
	hand_box = plain(stage, Rect2(0, 0, W, H))

	arrow = plain(stage, Rect2(0, 0, W, H))
	arrow.draw.connect(_draw_arrow)
	fx = plain(stage, Rect2(0, 0, W, H))
	preview = plain(stage, Rect2(0, 0, 10, 10))
	preview.visible = false
	reveal_box = plain(stage, Rect2(112, 168, 186, 264))
	reveal_box.visible = false

	banner_lbl = label(stage, Rect2(0, 246, W, 100), "", 68, PICK, true)
	banner_lbl.add_theme_constant_override("outline_size", 18)
	banner_lbl.add_theme_color_override("font_outline_color", Color("7a1d2a"))
	banner_lbl.visible = false

	hint_lbl = label(stage, Rect2(410, mid.y - 20, 460, 40), "", 16, CREAM, true)
	var hs := sb(Color(0.08, 0.06, 0.16, 0.94), GOLD, 2, 12)
	hs.set_content_margin_all(8)
	hint_lbl.add_theme_stylebox_override("normal", hs)
	hint_lbl.visible = false

	start_layer = overlay()
	mull_layer = overlay()
	over_layer = overlay()
	lobby_layer = overlay()
	stage.move_child(preview, -1)   # 放大的卡面要蓋在選單上面

	rotate_lbl = label(self, Rect2(0, 0, 100, 100), "請把手機轉成橫向\n畫面會比較大", 80, PICK, true)
	rotate_lbl.visible = false


# ============================================================ 玩家資料：金幣、收藏、牌組

func new_profile() -> Dictionary:
	var cards := {}
	var decks := {}
	for hid in DB.HEROES:
		decks[hid] = DB.starter_of(hid)
		for id in DB.HEROES[hid].starter:
			cards[id] = 2
	return {coins = START_COINS, cards = cards, decks = decks, hero = str(DB.HEROES.keys()[0]),
		level = 1, solo_wins = [0, 0, 0, 0]}   # level：上次選的難度；solo_wins：每個難度贏過幾場


## 讀存檔。存檔壞掉或缺東西時，用新玩家的資料補上，不會讓遊戲開不起來。
func load_profile() -> void:
	prof = new_profile()
	if save_enabled and FileAccess.file_exists(SAVE_PATH):
		var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
		var data = JSON.parse_string(f.get_as_text()) if f != null else null
		if data is Dictionary:
			var coins = data.get("coins")
			if coins is float or coins is int:
				prof.coins = maxi(0, int(coins))
			var cards = data.get("cards")
			if cards is Dictionary:
				for id in cards:
					var n = cards[id]
					if DB.CARDS.has(id) and DB.CARDS[id].has("rar") and (n is float or n is int):
						prof.cards[id] = maxi(owned(id), clampi(int(n), 0, DB.limit_of(id)))
			var decks = data.get("decks")
			if decks is Dictionary:
				for hid in DB.HEROES:
					if decks.get(hid) is Array:
						prof.decks[hid] = clean_deck(hid, decks[hid])
			var h := str(data.get("hero", ""))
			if DB.HEROES.has(h):
				prof.hero = h
			var sw = data.get("solo_wins")
			if sw is Array:
				for i in mini(sw.size(), LEVELS.size()):
					if sw[i] is float or sw[i] is int:
						prof.solo_wins[i] = maxi(0, int(sw[i]))
			var lv = data.get("level")
			if (lv is float or lv is int) and level_open(clampi(int(lv), 0, LEVELS.size() - 1)):
				prof.level = clampi(int(lv), 0, LEVELS.size() - 1)
	my_hero = prof.hero


func save_profile() -> void:
	prof.hero = my_hero
	if not save_enabled:
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(prof))
		f.close()


func owned(id: String) -> int:
	return int(prof.cards.get(id, 0))


## 把一串卡片整理成合法的牌組：只留這位攤販能用、沒超過張數上限的卡。
## need_owned：還要是自己擁有的（檢查對手送來的牌組時不查這項，因為看不到對方的收藏）。
func clean_deck(hid: String, arr: Array, need_owned: bool = true) -> Array:
	var out: Array = []
	var cnt := {}
	for x in arr:
		var id := str(x)
		if out.size() >= DB.DECK_SIZE or not DB.usable(id, hid):
			continue
		var cap: int = DB.limit_of(id)
		if need_owned:
			cap = mini(cap, owned(id))
		if cnt.get(id, 0) < cap:
			cnt[id] = cnt.get(id, 0) + 1
			out.append(id)
	return out


func deck_ready(hid: String) -> bool:
	return prof.decks[hid].size() == DB.DECK_SIZE


func need_deck_msg() -> String:
	return "「%s」的牌組還沒排滿 %d 張，先補齊才能出戰。" % [DB.HEROES[my_hero].name, DB.DECK_SIZE]


func add_coins(n: int) -> void:
	prof.coins = maxi(0, prof.coins + n)
	save_profile()


func money(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


# ---- 抽卡 ----

func roll_rarity(min_rar: int = 0) -> int:
	var total := 0
	for r in range(min_rar, DB.RARITY.size()):
		total += DB.RARITY[r].rate
	var x := randi() % total
	for r in range(min_rar, DB.RARITY.size()):
		x -= DB.RARITY[r].rate
		if x < 0:
			return r
	return min_rar


## 抽一包：先照機率決定每張的稀有度，再從那個稀有度裡挑一張還沒收滿的卡。
## 那個稀有度全部收滿了，才會抽到重複的卡，並自動換成金幣。整包都是普通卡時，最後一張保底稀有以上。
## 回傳 [{id, rar, new, dust}]；金幣不夠時回傳空陣列。
## series：抽哪個卡包系列，只會開出那個系列的卡（系列有設定時，再加上基本包的普通卡，見 DB.pack_pool）。
## 卡包裡沒有某個稀有度的卡時，改開最接近的稀有度。
func open_pack(series: String = "base") -> Array:
	var by_rar: Array = [[], [], [], [], []]
	for id in DB.pack_pool(series):
		by_rar[DB.rar_of(id)].append(id)
	var avail: Array = []
	for r in by_rar.size():
		if not by_rar[r].is_empty():
			avail.append(r)
	if prof.coins < PACK_COST or avail.is_empty():
		return []
	prof.coins -= PACK_COST
	var out: Array = []
	var best := 0
	for i in PACK_SIZE:
		var r := roll_rarity(1 if (i == PACK_SIZE - 1 and best == 0) else 0)
		if not avail.has(r):
			var want := r
			r = avail[0]
			for a in avail:
				if absi(a - want) < absi(r - want):
					r = a
		best = maxi(best, r)
		var bag: Array = by_rar[r].filter(func(c: String) -> bool: return owned(c) < DB.limit_of(c))
		if bag.is_empty():
			bag = by_rar[r]
		var pick: String = bag.pick_random()
		var have := owned(pick)
		var e := {id = pick, rar = r, new = have == 0, dust = 0}
		if have >= DB.limit_of(pick):
			e.dust = DB.RARITY[r].dust
			prof.coins += e.dust
		else:
			prof.cards[pick] = have + 1
		out.append(e)
	last_pack = out
	save_profile()
	return out


# ---- 對戰獎金與押注 ----

func pay_stake(n: int) -> void:
	stake_paid = clampi(n, 0, prof.coins)
	prof.coins -= stake_paid
	save_profile()


## 分出勝負時結算一次。電腦對戰：發獎金；連線對戰：贏家拿走雙方的押注，平手各自拿回。
func settle_game() -> void:
	if settled or G.is_empty() or G.over == "":
		return
	settled = true
	var gain := 0
	if net_mode == "":
		var li := game_level()
		var lv_win: int = LEVELS[li].win
		gain = lv_win if G.over == "win" else (lv_win / 2 if G.over == "draw" else SOLO_LOSE)
		result_note = "獲得 %d 金幣" % gain
		if G.over == "win":
			var was_open := level_open(LV_BOSS)
			prof.solo_wins[li] = int(prof.solo_wins[li]) + 1
			if not was_open and level_open(LV_BOSS):
				result_note += "　新難度「%s」開放了！" % LEVELS[LV_BOSS].name
	else:
		var st: int = int(G.get("stake", 0))
		if st <= 0:
			result_note = "友誼賽，沒有押注"
		elif G.over == "win":
			gain = stake_paid + st
			result_note = "贏得押注 %d 金幣" % gain
		elif G.over == "draw":
			gain = stake_paid
			result_note = "平手，押注 %d 金幣退還" % gain
		else:
			result_note = "輸掉押注 %d 金幣" % stake_paid
	stake_paid = 0
	add_coins(gain)


## 連線對戰沒打完就結束。how："refund" 退還｜"win" 對手認輸、押注全拿｜"lose" 自己離開、押注沒收。
func settle_abort(how: String) -> String:
	if settled or G.is_empty() or net_mode == "":
		settled = true
		return ""
	settled = true
	var st: int = int(G.get("stake", 0))
	var paid := stake_paid
	stake_paid = 0
	if st <= 0 or paid <= 0:
		return ""
	match how:
		"refund":
			add_coins(paid)
			return "押注 %d 金幣已退還。" % paid
		"win":
			add_coins(paid + st)
			return "對手認輸，你贏得押注 %d 金幣！" % (paid + st)
	return "你中途離開，輸掉押注 %d 金幣。" % paid


# ============================================================ 主選單與夜市

func refresh_screen() -> void:
	match screen:
		"online":
			render_online()
		"prep":
			render_prep()
		"editor":
			render_editor()
		"shop":
			render_shop()
		"album":
			render_album()
		_:
			render_menu()


## 每個選單畫面的共同開頭：清空、標題、金幣、返回鈕。
func screen_begin(id: String, title: String, back: Callable = Callable(), back_text: String = "返回") -> void:
	screen = id
	clear_keep_bg(start_layer)
	hide_preview()
	lobby_layer.visible = false
	start_layer.visible = true
	if title != "":
		var t := label(start_layer, Rect2(0, 10, W, 58), title, 40, PICK, true)
		t.add_theme_constant_override("outline_size", 12)
		t.add_theme_color_override("font_outline_color", Color("7a1d2a"))
	coin_chip(start_layer, Vector2(1064, 18))
	if back.is_valid():
		style_button(mk_button(start_layer, Rect2(20, 16, 120, 46), back_text, 19, back), Color("c9c2dd"))


func coin_chip(parent: Node, pos: Vector2) -> void:
	panel(parent, Rect2(pos, Vector2(196, 42)), sb(Color(0, 0, 0, 0.45), Color(GOLD, 0.6), 2, 21))
	badge(parent, pos + Vector2(22, 21), 14, "金", MONEY, Color.WHITE, 15)
	label(parent, Rect2(pos + Vector2(40, 0), Vector2(148, 42)), "%s 金幣" % money(prof.coins), 19, MONEY, true)


## 稀有度的菱形小寶石。
func gem(parent: Node, center: Vector2, r: float, rar: int) -> Panel:
	var rc := Color(DB.RARITY[rar].color)
	var shiny := rar >= 3
	var g := panel(parent, Rect2(center - Vector2(r, r), Vector2(r, r) * 2),
		sb(rc, INK, maxi(1, roundi(r * 0.3)), roundi(r * 0.35), Color(rc, 0.85) if shiny else NO_COLOR, roundi(r * 0.9) if shiny else 0))
	g.pivot_offset = Vector2(r, r)
	g.rotation = PI / 4
	return g


func toast(text: String) -> void:
	if toast_lbl != null and is_instance_valid(toast_lbl):
		toast_lbl.queue_free()
	toast_lbl = label(start_layer, Rect2(290, 330, 700, 46), text, 18, CREAM, true)
	toast_lbl.add_theme_stylebox_override("normal", sb(Color(0.08, 0.06, 0.16, 0.96), GOLD, 2, 12))
	var tw := toast_lbl.create_tween()
	tw.tween_interval(1.4)
	tw.tween_property(toast_lbl, "modulate:a", 0.0, 0.4)
	tw.tween_callback(toast_lbl.queue_free)


func render_menu() -> void:
	screen_begin("menu", "")
	var t := label(start_layer, Rect2(0, 14, W, 100), "憨包戰紀", 76, PICK, true)
	t.add_theme_constant_override("outline_size", 20)
	t.add_theme_color_override("font_outline_color", Color("7a1d2a"))
	label(start_layer, Rect2(0, 112, W, 26), "夜市擂台卡牌對戰 · 雛型 v0.3", 17, Color("d8cfee"))
	var items := [
		["電腦對戰", "四種難度任你挑：越難獎金越多，最多 %d 金幣" % LEVELS[LV_BOSS].win, COIN, render_solo],
		["連線對戰", "開房間和朋友對打，押注 %d～%d 金幣，贏家全拿" % [STAKE_MIN, STAKE_MAX], Color("7bd0ff"), render_online],
		["夜市備攤", "選擇出戰攤販，編排 %d 張牌組" % DB.DECK_SIZE, Color("9be38a"), render_prep],
		["夜市服務處", "花 %d 金幣抽卡包，一包 %d 張" % [PACK_COST, PACK_SIZE], Color("ffb3d1"), render_shop],
	]
	for i in items.size():
		var it: Array = items[i]
		var b := mk_button(start_layer, Rect2(400, 160.0 + i * 98.0, 480, 84), "", 20, it[3])
		style_button(b, it[2])
		label(b, Rect2(0, 8, 480, 42), it[0], 31, INK, true)
		label(b, Rect2(0, 50, 480, 24), it[1], 14, Color(INK, 0.85))
	# 左：目前出戰的攤販
	var h: Dictionary = DB.HEROES[my_hero]
	var vp := plain(start_layer, Rect2(92, 170, 250, 300), Control.MOUSE_FILTER_STOP)
	panel(vp, Rect2(0, 0, 250, 300), sb(Color(0, 0, 0, 0.4), Color(GOLD, 0.45), 2, 16))
	label(vp, Rect2(0, 12, 250, 24), "出戰攤販", 16, CREAM, true)
	panel(vp, Rect2(71, 44, 108, 108), sb(Color(DB.CLS_COLOR[my_hero]), INK, 4, 18))
	art_node(vp, Rect2(77, 50, 96, 96), "hero_" + my_hero, h.art, 58)
	label(vp, Rect2(0, 158, 250, 34), h.name, 25, Color.WHITE, true)
	wrap_label(vp, Rect2(20, 192, 210, 44), h.style, 13, Color("d8cfee"))
	var n: int = prof.decks[my_hero].size()
	label(vp, Rect2(0, 240, 250, 24), "牌組 %d／%d 張" % [n, DB.DECK_SIZE], 16, GREEN if n == DB.DECK_SIZE else Color("ff8a8a"), true)
	label(vp, Rect2(0, 266, 250, 22), "點這裡更換攤販", 13, Color(CREAM, 0.7))
	vp.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			render_prep.call_deferred())
	# 右下角：圖鑑
	style_button(mk_button(start_layer, Rect2(1100, 638, 160, 62), "圖鑑", 24, open_album.bind("menu")), Color("ffb3d1"))
	if menu_note != "":
		label(start_layer, Rect2(0, 548, W, 26), menu_note, 17, MONEY, true)
		menu_note = ""
	if invite_code != "":
		label(start_layer, Rect2(0, 576, W, 26), "收到邀請房號 %s：按「連線對戰」再按「加入房間」" % invite_code, 16, GREEN, true)
	wrap_label(start_layer, Rect2(140, 610, 950, 90),
		"每回合多一枚銅板（最多 10 枚），用銅板打出手牌。點手牌再點場地（或直接拖上去）出牌；點自己的手下再點目標來攻擊。把對手英雄的生命打到 0 就贏了。\n金幣用來抽卡包和連線押注；抽到的新卡到「夜市備攤」放進牌組。",
		13, Color("d8cfee"))


## 收藏進度：總數，以及每個稀有度收了幾種。
func draw_progress(rect: Rect2, all: Array, title: String = "卡片收藏") -> void:
	var box := plain(start_layer, rect)
	panel(box, Rect2(Vector2.ZERO, rect.size), sb(Color(0, 0, 0, 0.4), Color(GOLD, 0.45), 2, 16))
	var have := 0
	var got: Array = [0, 0, 0, 0, 0]
	var total: Array = [0, 0, 0, 0, 0]
	for id in all:
		var r: int = DB.rar_of(id)
		total[r] += 1
		if owned(id) > 0:
			got[r] += 1
			have += 1
	label(box, Rect2(0, 12, rect.size.x, 24), title, 16, CREAM, true)
	label(box, Rect2(0, 38, rect.size.x, 40), "%d／%d 種" % [have, all.size()], 28, Color.WHITE, true)
	for r in DB.RARITY.size():
		var y := 92.0 + r * 38.0
		gem(box, Vector2(34, y + 14), 8, r)
		label(box, Rect2(54, y, 120, 28), DB.RARITY[r].name, 17, Color(DB.RARITY[r].color), true, HORIZONTAL_ALIGNMENT_LEFT)
		label(box, Rect2(rect.size.x - 96, y, 76, 28), "%d／%d" % [got[r], total[r]], 16, CREAM, false, HORIZONTAL_ALIGNMENT_RIGHT)


## 這個難度現在能不能選（引趴斯波要先打贏一次困難）。
func level_open(i: int) -> bool:
	return i != LV_BOSS or int(prof.solo_wins[LV_HARD]) > 0


## 這一局的難度（連線對戰沒有難度，當成普通）。
func game_level() -> int:
	return clampi(int(G.get("level", 1)), 0, LEVELS.size() - 1)


## 電腦對戰：選難度。
func render_solo() -> void:
	if not deck_ready(my_hero):
		render_prep(need_deck_msg())
		return
	screen_begin("solo", "電腦對戰", render_menu)
	label(start_layer, Rect2(0, 84, W, 28), "出戰攤販：%s　　選一個難度就開打" % DB.HEROES[my_hero].name, 18, CREAM)
	for i in LEVELS.size():
		var lv: Dictionary = LEVELS[i]
		var open := level_open(i)
		var b := mk_button(start_layer, Rect2(64.0 + i * 292.0, 132, 276, 400), "", 20, start_solo.bind(i))
		style_button(b, Color(lv.color))
		b.disabled = not open
		var ink := INK if open else Color("9a93ad")
		label(b, Rect2(0, 20, 276, 56), lv.name, 40, ink, true)
		label(b, Rect2(0, 78, 276, 30), "★".repeat(i + 1) + "☆".repeat(LEVELS.size() - 1 - i), 22, ink)
		wrap_label(b, Rect2(24, 118, 228, 132), lv.desc, 16, ink)
		if open:
			panel(b, Rect2(28, 262, 220, 50), sb(Color(INK, 0.88), NO_COLOR, 0, 12))
			label(b, Rect2(28, 262, 220, 50), "打贏 +%d 金幣" % lv.win, 22, MONEY, true)
			label(b, Rect2(0, 318, 276, 24), "輸了也有 %d 金幣" % SOLO_LOSE, 14, Color(INK, 0.8))
			var won: int = int(prof.solo_wins[i])
			label(b, Rect2(0, 346, 276, 26), ("已經贏過 %d 場" % won) if won > 0 else "還沒贏過", 16, ink, true)
			if i == int(prof.level):
				label(b, Rect2(0, 372, 276, 22), "上次選的難度", 13, Color(INK, 0.75))
		else:
			wrap_label(b, Rect2(24, 262, 228, 110), "還沒開放\n先打贏一次「%s」" % LEVELS[LV_HARD].name, 19, CREAM)
	wrap_label(start_layer, Rect2(140, 552, 1000, 60),
		"前三種難度電腦和你的條件一樣，只差在它聰不聰明、牌組強不強。電腦會從其他攤販裡隨機挑一位出戰。",
		15, Color("d8cfee"))


## level：0～3；不給就用上次選的。
func start_solo(level: int = -1) -> void:
	if not deck_ready(my_hero):
		render_prep(need_deck_msg())
		return
	if level < 0 or level >= LEVELS.size() or not level_open(level):
		level = int(prof.level) if level_open(int(prof.level)) else 1
	prof.level = level
	save_profile()
	leave_room()
	var others: Array = DB.HEROES.keys()
	others.erase(my_hero)
	var foe: String = others.pick_random()
	new_game(my_hero, foe, prof.decks[my_hero], ai_deck(foe, prof.decks[my_hero], level), 0, 0, level)


## 電腦對手的牌組。簡單：只用基本牌組。
## 普通：強度跟著玩家走——玩家的牌組裡有幾張罕見以上的卡，電腦就把基本牌組裡的幾張換成它自己的強卡。
## 困難：比玩家再多 HARD_EXTRA 張強卡。引趴斯波：整副完整牌組。
func ai_deck(hid: String, player_deck: Array, level: int = 1) -> Array:
	if level >= LV_BOSS:
		return DB.deck_of(hid)
	var strong := 0
	for id in player_deck:
		if DB.rar_of(id) >= 2:
			strong += 1
	if level == 0:
		strong = 0
	elif level == LV_HARD:
		strong += HARD_EXTRA
	var deck: Array = DB.starter_of(hid)
	var ups: Array = DB.deck_of(hid).filter(func(id: String) -> bool: return DB.rar_of(id) >= 2)
	if strong >= ups.size():
		return DB.deck_of(hid)   # 強卡全換上去了：直接用它設計好的完整牌組
	deck.shuffle()
	ups.shuffle()
	for i in mini(strong, mini(ups.size(), deck.size())):
		deck[i] = ups[i]
	return deck


func render_online(msg: String = "") -> void:
	screen_begin("online", "連線對戰", render_menu)
	label(start_layer, Rect2(0, 86, W, 28), "出戰攤販：%s（到「夜市備攤」可以更換）" % DB.HEROES[my_hero].name, 18, CREAM)
	var box := panel(start_layer, Rect2(240, 136, 800, 176), sb(Color(0, 0, 0, 0.4), Color(GOLD, 0.45), 2, 16))
	label(box, Rect2(0, 12, 800, 30), "本局獎金", 22, MONEY, true)
	wrap_label(box, Rect2(36, 46, 728, 120),
		"開打前系統會隨機開出 %d～%d 金幣當作押注，雙方各付一份，贏家全拿。\n金幣不夠時，押注會降到兩邊都付得起的金額。\n對戰中途按「離開」算認輸，押注歸對手。" % [STAKE_MIN, STAKE_MAX],
		17, CREAM)
	var hb := mk_button(start_layer, Rect2(W / 2 - 260, 346, 250, 66), "建立房間", 24, host_room)
	var jb := mk_button(start_layer, Rect2(W / 2 + 10, 346, 250, 66), "加入房間", 24, open_join)
	style_button(hb, Color("7bd0ff"))
	style_button(jb, Color("7bd0ff"))
	if invite_code != "":
		label(start_layer, Rect2(0, 426, W, 26), "收到邀請房號 %s：按「加入房間」" % invite_code, 16, GREEN, true)
	label(start_layer, Rect2(0, 458, W, 28), msg, 18, Color("ff8a8a"), true)
	wrap_label(start_layer, Rect2(190, 506, 900, 60), "一個人「建立房間」，把房號告訴另一個人；對方「加入房間」輸入房號，就會自動開打。", 15, Color("d8cfee"))


## 攤販介紹卡。
func hero_card(pos: Vector2, hid: String, picked: bool) -> Control:
	var h: Dictionary = DB.HEROES[hid]
	var cw := HERO_CARD_W
	var card := plain(start_layer, Rect2(pos, Vector2(cw, 330)), Control.MOUSE_FILTER_STOP)
	var normal_style := sb(PAPER, INK, 4, 18, GREEN if picked else Color(0, 0, 0, 0.5), 20 if picked else 8)
	var hover_style := sb(PAPER, INK, 4, 18, GREEN if picked else Color.WHITE, 20 if picked else 14)
	var body := panel(card, Rect2(0, 0, cw, 330), normal_style)
	if not picked:
		body.modulate = Color(0.8, 0.8, 0.85)
	else:
		label(card, Rect2(cw - 92, -14, 100, 28), "出戰中", 15, INK, true).add_theme_stylebox_override("normal", sb(GREEN, INK, 3, 12))
	panel(card, Rect2((cw - 108) / 2, 12, 108, 108), sb(Color(DB.CLS_COLOR[hid]), INK, 4, 18))
	art_node(card, Rect2((cw - 96) / 2, 18, 96, 96), "hero_" + hid, h.art, 58)
	label(card, Rect2(0, 122, cw, 32), h.name, 24, INK, true)
	wrap_label(card, Rect2(12, 152, cw - 24, 56), h.style, 13, INK)
	panel(card, Rect2(14, 210, cw - 28, 2), sb(Color(INK, 0.25)))
	label(card, Rect2(0, 215, cw, 22), "英雄能力（%d 銅板）" % h.power.cost, 13, Color("8a5a2a"), true)
	var pname: String = h.power.name
	var px := (cw - (38.0 + pname.length() * 21.0)) / 2
	art_node(card, Rect2(px, 238, 32, 32), h.power.get("img", ""), h.power.art, 20)
	label(card, Rect2(px + 38, 240, 140, 30), pname, 20, INK, true, HORIZONTAL_ALIGNMENT_LEFT)
	wrap_label(card, Rect2(12, 274, cw - 24, 46), h.power.text, 13, INK)
	card.mouse_entered.connect(func() -> void: body.add_theme_stylebox_override("panel", hover_style))
	card.mouse_exited.connect(func() -> void: body.add_theme_stylebox_override("panel", normal_style))
	return card


## 夜市備攤：選出戰攤販，進去編排每位攤販的牌組。
func render_prep(msg: String = "") -> void:
	screen_begin("prep", "夜市備攤", render_menu)
	label(start_layer, Rect2(0, 70, W, 26), "點攤販卡決定誰出戰；按下面的「編排牌組」調整他帶的 %d 張牌。" % DB.DECK_SIZE, 16, Color("d8cfee"))
	var ids: Array = DB.HEROES.keys()
	for i in ids.size():
		var hid: String = ids[i]
		var x := (W - ids.size() * HERO_CARD_W - (ids.size() - 1) * 12.0) / 2 + i * (HERO_CARD_W + 12.0)
		var card := hero_card(Vector2(x, 118), hid, hid == my_hero)
		card.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and my_hero != hid:
				my_hero = hid
				save_profile()
				render_prep.call_deferred())
		var n: int = prof.decks[hid].size()
		label(start_layer, Rect2(x, 454, HERO_CARD_W, 26), "牌組 %d／%d 張" % [n, DB.DECK_SIZE], 17, GREEN if n == DB.DECK_SIZE else Color("ff8a8a"), true)
		style_button(mk_button(start_layer, Rect2(x + 10, 486, HERO_CARD_W - 20, 52), "編排牌組", 20, open_editor.bind(hid)), Color("9be38a"))
	label(start_layer, Rect2(0, 556, W, 28), msg, 18, Color("ff8a8a"), true)
	wrap_label(start_layer, Rect2(190, 596, 900, 60),
		"牌組可以放【共用】卡和這位攤販的【專用】卡，同一張最多 2 張（傳說、頂級最多 1 張）。\n新卡到「夜市服務處」抽。", 15, Color("d8cfee"))


# ---- 牌組編輯 ----

func open_editor(hid: String) -> void:
	edit_hero = hid
	grid_tab = "neutral"
	grid_page = 0
	render_editor()


func render_editor() -> void:
	screen_begin("editor", "", render_prep, "完成")
	var h: Dictionary = DB.HEROES[edit_hero]
	label(start_layer, Rect2(156, 14, 340, 50), "編排牌組 · " + h.name, 25, PICK, true, HORIZONTAL_ALIGNMENT_LEFT)
	var tabs := [["neutral", "共用卡"], [edit_hero, h.name + "專用"]]
	for i in tabs.size():
		var tb := mk_button(start_layer, Rect2(500.0 + i * 180.0, 18, 170, 42), tabs[i][1], 17, _set_tab.bind(tabs[i][0]))
		style_button(tb, COIN if grid_tab == tabs[i][0] else Color("8f88a8"))
	draw_grid(DB.pool(grid_tab), Vector2(22, 76), 7, _editor_caption, deck_add)
	wrap_label(start_layer, Rect2(22, 664, 270, 40), "點卡片放進牌組；點右邊的牌可以拿掉。", 12, Color("d8cfee"), HORIZONTAL_ALIGNMENT_LEFT)
	wrap_label(start_layer, Rect2(650, 664, 282, 40), "同一張最多 2 張；傳說、頂級最多 1 張。", 12, Color("d8cfee"), HORIZONTAL_ALIGNMENT_RIGHT)
	draw_deck_list()


func _set_tab(tab: String) -> void:
	grid_tab = tab
	grid_page = 0
	refresh_screen.call_deferred()


func _grid_turn(d: int) -> void:
	grid_page += d
	refresh_screen.call_deferred()


func _editor_caption(id: String) -> Array:
	var have := owned(id)
	if have == 0:
		return ["還沒抽到", Color("8a8296"), 0.38]
	var cap := mini(have, DB.limit_of(id))
	var used: int = prof.decks[edit_hero].count(id)
	return ["已放 %d／%d" % [used, cap], GREEN if used > 0 else CREAM, 0.62 if used >= cap else 1.0]


func _album_caption(id: String) -> Array:
	var have := owned(id)
	if have == 0:
		return ["還沒抽到", Color("8a8296"), 0.38]
	var cap: int = DB.limit_of(id)
	return ["擁有 %d／%d" % [have, cap], GREEN if have >= cap else CREAM, 1.0]


## 卡片格子（牌組編輯和圖鑑共用），一頁三排。caption(id) 回傳 [說明文字, 文字顏色, 卡面亮度]。
func draw_grid(ids: Array, origin: Vector2, cols: int, caption: Callable, on_click: Callable) -> void:
	var per := cols * 3
	var pages := maxi(1, ceili(ids.size() / float(per)))
	grid_page = clampi(grid_page, 0, pages - 1)
	var cs := CARD_SIZE * GRID_K
	for i in range(grid_page * per, mini(ids.size(), (grid_page + 1) * per)):
		var id: String = ids[i]
		var j := i - grid_page * per
		var pos := origin + Vector2((j % cols) * GRID_DX, floorf(j / float(cols)) * GRID_DY)
		var cell := plain(start_layer, Rect2(pos, Vector2(cs.x, cs.y + 26)), Control.MOUSE_FILTER_STOP)
		var cap: Array = caption.call(id)
		var card := make_card(id, GRID_K)
		cell.add_child(card)
		card.modulate = Color(cap[2], cap[2], cap[2])
		label(cell, Rect2(-8, cs.y + 3, cs.x + 16, 22), cap[0], 13, cap[1], true)
		cell.mouse_entered.connect(_on_cell_hover.bind(id, cell))
		cell.mouse_exited.connect(hide_preview)
		cell.gui_input.connect(_on_cell_input.bind(id, cell, on_click))
	if pages > 1:
		var py := origin.y + 3 * GRID_DY - 2
		var cx := origin.x + cols * GRID_DX / 2 - 9
		var prev := mk_button(start_layer, Rect2(cx - 170, py, 110, 38), "上一頁", 16, _grid_turn.bind(-1))
		prev.disabled = grid_page == 0
		label(start_layer, Rect2(cx - 50, py, 100, 38), "%d / %d" % [grid_page + 1, pages], 17, CREAM, true)
		var next := mk_button(start_layer, Rect2(cx + 60, py, 110, 38), "下一頁", 16, _grid_turn.bind(1))
		next.disabled = grid_page >= pages - 1


func _on_cell_hover(id: String, cell: Control) -> void:
	if not touch_mode:
		show_preview(id, cell, "side")


## 滑鼠：點一下就執行。觸控：短按執行，長按只是放大來看。
func _on_cell_input(ev: InputEvent, id: String, cell: Control, on_click: Callable) -> void:
	if not (ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT):
		return
	var now := Time.get_ticks_msec()
	if ev.pressed:
		cell_press = {id = id, ms = now}
		if touch_mode:
			show_preview(id, cell, "side")
		return
	var quick: bool = cell_press.get("id", "") == id and (not touch_mode or now - int(cell_press.ms) < 350)
	cell_press = {}
	if touch_mode:
		hide_preview()
	if quick and on_click.is_valid():
		on_click.call(id)


func draw_deck_list() -> void:
	var deck: Array = prof.decks[edit_hero]
	var x0 := 944.0
	panel(start_layer, Rect2(x0, 70, 322, 642), sb(Color(0, 0, 0, 0.4), Color(GOLD, 0.35), 2, 14))
	var full := deck.size() == DB.DECK_SIZE
	label(start_layer, Rect2(x0, 74, 322, 32), "牌組 %d／%d" % [deck.size(), DB.DECK_SIZE], 21, GREEN if full else PICK, true)
	var cnt := {}
	for id in deck:
		cnt[id] = cnt.get(id, 0) + 1
	var ids: Array = cnt.keys()
	ids.sort_custom(func(a, b): return [DB.CARDS[a].cost, a] < [DB.CARDS[b].cost, b])
	var rh := clampf(546.0 / maxi(1, ids.size()), 18.0, 27.0)
	var fs := roundi(clampf(rh * 0.6, 11.0, 15.0))
	var y := 110.0
	for id in ids:
		var d: Dictionary = DB.CARDS[id]
		var row := plain(start_layer, Rect2(x0 + 8, y, 306, rh - 2), Control.MOUSE_FILTER_STOP)
		panel(row, Rect2(0, 0, 306, rh - 2), sb(Color(DB.CLS_COLOR[d.get("cls", "neutral")]), INK, 2, 6))
		panel(row, Rect2(0, 0, 10, rh - 2), sb(Color(DB.RARITY[d.rar].color), INK, 2, 4))
		var cl := label(row, Rect2(12, 0, 26, rh - 2), str(d.cost), fs + 1, Color.WHITE, true)
		cl.add_theme_constant_override("outline_size", 5)
		cl.add_theme_color_override("font_outline_color", Color("a0541a"))
		label(row, Rect2(42, 0, 200, rh - 2), d.name, fs, INK, true, HORIZONTAL_ALIGNMENT_LEFT)
		label(row, Rect2(246, 0, 50, rh - 2), "× %d" % cnt[id], fs, INK, true, HORIZONTAL_ALIGNMENT_RIGHT)
		row.mouse_entered.connect(_on_cell_hover.bind(id, row))
		row.mouse_exited.connect(hide_preview)
		row.gui_input.connect(_on_cell_input.bind(id, row, deck_remove))
		y += rh
	style_button(mk_button(start_layer, Rect2(x0 + 8, 664, 150, 40), "自動補滿", 16, deck_autofill), Color("9be38a"))
	style_button(mk_button(start_layer, Rect2(x0 + 164, 664, 150, 40), "清空", 16, deck_clear), Color("c9c2dd"))


func deck_add(id: String) -> void:
	var deck: Array = prof.decks[edit_hero]
	var have := owned(id)
	if not DB.usable(id, edit_hero):
		toast("這位攤販不能用這張卡。")
	elif have == 0:
		toast("還沒抽到這張卡，到「夜市服務處」試試手氣。")
	elif deck.count(id) >= DB.limit_of(id):
		toast("這張卡在牌組裡最多放 %d 張。" % DB.limit_of(id))
	elif deck.count(id) >= have:
		toast("你只有 %d 張，已經都放進去了。" % have)
	elif deck.size() >= DB.DECK_SIZE:
		toast("牌組已經滿 %d 張了，先從右邊拿掉一張。" % DB.DECK_SIZE)
	else:
		deck.append(id)
		save_profile()
		refresh_screen.call_deferred()


func deck_remove(id: String) -> void:
	var deck: Array = prof.decks[edit_hero]
	if deck.has(id):
		deck.erase(id)
		save_profile()
		refresh_screen.call_deferred()


func deck_clear() -> void:
	prof.decks[edit_hero] = []
	save_profile()
	refresh_screen.call_deferred()


## 用手上有的卡把牌組補到滿：優先放專用卡和稀有度高的卡。
func deck_autofill() -> void:
	var deck: Array = prof.decks[edit_hero]
	var cand: Array = []
	for id in DB.pool("neutral") + DB.pool(edit_hero):
		for i in mini(owned(id), DB.limit_of(id)) - deck.count(id):
			cand.append([DB.rar_of(id) * 2.0 + (3.0 if DB.CARDS[id].has("cls") else 0.0) + randf() * 3.0, id])
	cand.sort_custom(func(a, b): return a[0] > b[0])
	for c in cand:
		if deck.size() >= DB.DECK_SIZE:
			break
		deck.append(c[1])
	save_profile()
	refresh_screen.call_deferred()


# ---- 夜市服務處：抽卡包、圖鑑 ----

func render_shop() -> void:
	screen_begin("shop", "夜市服務處", render_menu)
	var all: Array = DB.open_series()
	shop_series = clampi(shop_series, 0, all.size() - 1)
	var ser: Dictionary = all[shop_series]
	var ids: Array = DB.pack_pool(ser.id)
	var own_n: int = DB.pool("", ser.id).size()
	var extra_n: int = ids.size() - own_n          # 從基本包借來的普通卡
	label(start_layer, Rect2(0, 70, W, 26), "金幣從對戰賺來：打贏電腦領獎金，連線對戰贏走押注。", 16, Color("d8cfee"))
	# 中：卡包（有好幾個系列時可以左右切換）
	var pack := plain(start_layer, Rect2(540, 108, 200, 280))
	panel(pack, Rect2(0, 0, 200, 280), sb(Color(ser.color), INK, 4, 16, Color(MONEY, 0.45), 18))
	var inner := sb(NO_COLOR, Color(GOLD, 0.8), 3, 10)
	inner.draw_center = false
	panel(pack, Rect2(12, 12, 176, 256), inner)
	label(pack, Rect2(0, 28, 200, 110), "憨", 84, GOLD, true).add_theme_constant_override("outline_size", 8)
	var sname: String = ser.name
	var nl := label(pack, Rect2(14, 148, 172, 38), sname, clampi(roundi(160.0 / maxi(1, sname.length())), 14, 27), CREAM, true)
	nl.add_theme_constant_override("outline_size", 6)
	nl.add_theme_color_override("font_outline_color", INK)
	label(pack, Rect2(0, 190, 200, 26), "一包 %d 張" % PACK_SIZE, 17, CREAM).add_theme_constant_override("outline_size", 5)
	if extra_n > 0:
		label(pack, Rect2(0, 214, 200, 22), "這個系列共 %d 種卡" % own_n, 13, GOLD, true).add_theme_constant_override("outline_size", 5)
		label(pack, Rect2(0, 234, 200, 22), "＋基本包的普通卡 %d 種" % extra_n, 13, GOLD, true).add_theme_constant_override("outline_size", 5)
	else:
		label(pack, Rect2(0, 220, 200, 24), "這個系列共 %d 種卡" % own_n, 14, GOLD, true).add_theme_constant_override("outline_size", 5)
	if all.size() > 1:
		style_button(mk_button(start_layer, Rect2(466, 214, 58, 68), "◀", 26, _shop_turn.bind(-1)), Color("c9c2dd"))
		style_button(mk_button(start_layer, Rect2(756, 214, 58, 68), "▶", 26, _shop_turn.bind(1)), Color("c9c2dd"))
		label(start_layer, Rect2(540, 390, 200, 22), "系列 %d／%d" % [shop_series + 1, all.size()], 14, Color("d8cfee"))
	wrap_label(start_layer, Rect2(440, 412, 400, 40), ser.desc, 14, CREAM)
	var b := mk_button(start_layer, Rect2(480, 456, 320, 66), "抽一包　%d 金幣" % PACK_COST, 25, buy_pack)
	b.disabled = prof.coins < PACK_COST
	if b.disabled:
		label(start_layer, Rect2(380, 528, 520, 26), "金幣不夠，先去打幾場對戰再來。", 16, Color("ff8a8a"), true)
	# 左：機率
	var lp := plain(start_layer, Rect2(96, 124, 330, 398))
	panel(lp, Rect2(0, 0, 330, 398), sb(Color(0, 0, 0, 0.4), Color(GOLD, 0.45), 2, 16))
	label(lp, Rect2(0, 12, 330, 26), "每張卡的抽中機率", 17, CREAM, true)
	for r in DB.RARITY.size():
		var y := 52.0 + r * 38.0
		var rar: Dictionary = DB.RARITY[r]
		gem(lp, Vector2(40, y + 14), 8, r)
		label(lp, Rect2(62, y, 130, 28), rar.name, 18, Color(rar.color), true, HORIZONTAL_ALIGNMENT_LEFT)
		label(lp, Rect2(190, y, 110, 28), "%d%%" % rar.rate, 18, CREAM, true, HORIZONTAL_ALIGNMENT_RIGHT)
	wrap_label(lp, Rect2(22, 246, 286, 146),
		("每包會開出這個系列的卡，再加上「%s」的普通卡，至少一張稀有以上。" % DB.SERIES[0].name if extra_n > 0
			else "每包只會開出這個系列的卡，【共用】卡和【攤販專用】卡都在裡面，至少一張稀有以上。")
			+ "\n同一個稀有度裡，還沒收滿的卡會先出現；全部收滿後才會抽到重複的，並自動換成金幣（%d／%d／%d／%d／%d）。\n系列裡沒有的稀有度，會改開最接近的。" % [
			DB.RARITY[0].dust, DB.RARITY[1].dust, DB.RARITY[2].dust, DB.RARITY[3].dust, DB.RARITY[4].dust],
		13, Color("d8cfee"), HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_TOP)
	# 右：這個系列的收藏進度
	draw_progress(Rect2(854, 124, 330, 300), ids, ("「%s」開得出的卡" if extra_n > 0 else "「%s」的收藏") % sname)
	style_button(mk_button(start_layer, Rect2(894, 446, 250, 60), "卡片圖鑑", 22, open_album.bind("shop")), Color("ffb3d1"))


func _shop_turn(d: int) -> void:
	var n: int = DB.open_series().size()
	shop_series = posmod(shop_series + d, n)
	refresh_screen.call_deferred()


func buy_pack() -> void:
	var all: Array = DB.open_series()
	var r := open_pack(all[clampi(shop_series, 0, all.size() - 1)].id)
	if r.is_empty():
		toast("金幣不夠，先去打幾場對戰再來。")
		return
	render_pack(r)


func render_pack(result: Array) -> void:
	screen_begin("shop", "開卡包！")
	var k := 1.25
	var cs := CARD_SIZE * k
	var gap := 26.0
	var x0 := (W - (result.size() * cs.x + (result.size() - 1) * gap)) / 2
	var best := 0
	var dust := 0
	for i in result.size():
		var e: Dictionary = result[i]
		var rar: Dictionary = DB.RARITY[e.rar]
		var rc := Color(rar.color)
		best = maxi(best, e.rar)
		dust += e.dust
		var slot := plain(start_layer, Rect2(x0 + i * (cs.x + gap), 132, cs.x, cs.y + 66), Control.MOUSE_FILTER_STOP)
		var card := make_card(e.id, k, Color(rc, 0.95) if e.rar >= 1 else NO_COLOR)
		slot.add_child(card)
		label(slot, Rect2(-13, cs.y + 12, cs.x + 26, 26), rar.name, 18, rc, true)
		var note := "擁有 %d 張" % owned(e.id)
		var note_col := CREAM
		if e.dust > 0:
			note = "收滿了，換成 %d 金幣" % e.dust
			note_col = MONEY
		elif e.new:
			note = "新卡！"
			note_col = GREEN
		label(slot, Rect2(-13, cs.y + 38, cs.x + 26, 22), note, 14, note_col, true)
		slot.mouse_entered.connect(_on_cell_hover.bind(e.id, slot))
		slot.mouse_exited.connect(hide_preview)
		if speed > 0.0:
			slot.modulate.a = 0.0
			var tw := slot.create_tween()
			tw.tween_interval(0.15 + i * 0.22)
			tw.tween_property(slot, "modulate:a", 1.0, 0.05)
			tw.tween_callback(pop_in.bind(card))
	var summary := "這包換回 %d 金幣。" % dust if dust > 0 else ""
	if best >= 3:
		summary = "手氣真好，抽到%s！" % DB.RARITY[best].name + summary
	label(start_layer, Rect2(0, 440, W, 30), summary, 19, Color(DB.RARITY[best].color) if best >= 3 else CREAM, true)
	var again := mk_button(start_layer, Rect2(W / 2 - 270, 500, 260, 62), "再抽一包　%d 金幣" % PACK_COST, 21, buy_pack)
	again.disabled = prof.coins < PACK_COST
	style_button(mk_button(start_layer, Rect2(W / 2 + 10, 500, 260, 62), "回服務處", 21, render_shop), Color("c9c2dd"))


func open_album(from: String = "shop") -> void:
	album_from = from
	grid_tab = "neutral"
	grid_page = 0
	render_album()


func render_album() -> void:
	screen_begin("album", "", render_menu if album_from == "menu" else render_shop)
	label(start_layer, Rect2(156, 14, 170, 50), "卡片圖鑑", 25, PICK, true, HORIZONTAL_ALIGNMENT_LEFT)
	var tabs: Array = [["neutral", "共用卡"]]
	for hid in DB.HEROES:
		tabs.append([hid, DB.HEROES[hid].name])
	for i in tabs.size():
		var tb := mk_button(start_layer, Rect2(318.0 + i * 136.0, 18, 130, 42), tabs[i][1], 15, _set_tab.bind(tabs[i][0]))
		style_button(tb, COIN if grid_tab == tabs[i][0] else Color("8f88a8"))
	var ids: Array = DB.pool(grid_tab)
	draw_grid(ids, Vector2(64, 76), 9, _album_caption, Callable())
	var have: int = ids.filter(func(id: String) -> bool: return owned(id) > 0).size()
	var kind: String = "共用卡：所有攤販都能用" if grid_tab == "neutral" else "%s專用卡" % DB.HEROES[grid_tab].name
	label(start_layer, Rect2(64, 664, 380, 38), "%s　已收集 %d／%d 種" % [kind, have, ids.size()], 16, CREAM, true, HORIZONTAL_ALIGNMENT_LEFT)
	label(start_layer, Rect2(836, 664, 380, 38), "滑鼠移上去（手機按住）可以放大看", 14, Color("d8cfee"), false, HORIZONTAL_ALIGNMENT_RIGHT)


func _on_quit_pressed() -> void:
	var now := Time.get_ticks_msec()
	if quit_armed_ms > 0 and now - quit_armed_ms < 3000:
		quit_armed_ms = 0
		quit_btn.text = "離開"
		show_start()
		return
	quit_armed_ms = now
	# 再按一次才真的離開，避免誤觸
	quit_btn.text = "離開算輸？" if (net_mode != "" and stake_paid > 0 and not G.is_empty() and G.over == "") else "確定離開？"


# ============================================================ 房間大廳與連線對戰

func net_send(d: Dictionary) -> void:
	if net_mode == "host":
		d["to"] = peer_id   # 房主的訊息只給已經加入的那一位
	net.send(d)


func leave_room() -> void:
	if net_mode != "":
		net_send({t = "bye", paid = net_mode == "host" or joined})
	net.stop()
	net_mode = ""
	room_code = ""
	peer_id = ""
	joined = false
	pending_ms = 0
	retry_count = 0
	if net_lbl != null:
		net_lbl.text = ""


func host_room() -> void:
	if not deck_ready(my_hero):
		render_prep(need_deck_msg())
		return
	leave_room()
	net_mode = "host"
	host_broker = 0
	_host_connect()


func _host_connect() -> void:
	net_was_open = false
	room_code = "%d%05d" % [host_broker + 1, randi() % 100000]
	net.start(host_broker, room_code, true)
	show_lobby("host")


func open_join() -> void:
	if not deck_ready(my_hero):
		render_prep(need_deck_msg())
		return
	leave_room()
	if invite_code != "" and join_digits == "":
		join_digits = invite_code
	show_lobby("join")


func join_room() -> void:
	if join_digits.length() != 6:
		return
	var idx := int(join_digits.substr(0, 1)) - 1
	if idx < 0 or idx >= NET.BROKERS.size():
		show_lobby("join", "房號不正確，請再確認一次。")
		return
	leave_room()
	game_id += 1
	net_mode = "guest"
	room_code = join_digits
	net_was_open = false
	mull_sent = false
	act_seq = 0
	last_applied_hash = 0
	join_start_ms = Time.get_ticks_msec()
	join_sent_ms = 0
	net.start(idx, room_code, false)
	show_lobby("wait", "正在連線…")


func _numpad(key: String) -> void:
	if key == "清除":
		join_digits = ""
	elif key == "刪除":
		join_digits = join_digits.substr(0, maxi(0, join_digits.length() - 1))
	elif join_digits.length() < 6:
		join_digits += key
	show_lobby("join")


func copy_invite() -> void:
	var text := room_code
	if OS.has_feature("web"):
		var base = JavaScriptBridge.eval("window.location.origin + window.location.pathname")
		if base is String:
			text = "%s?room=%s" % [base, room_code]
	DisplayServer.clipboard_set(text)
	if lobby_status != null and is_instance_valid(lobby_status):
		lobby_status.text = "已複製。如果貼不出來，直接把房號告訴對方也可以。"


func show_lobby(kind: String, msg: String = "") -> void:
	clear_keep_bg(lobby_layer)
	lobby_status = null
	start_layer.visible = false
	lobby_layer.visible = true
	match kind:
		"host":
			label(lobby_layer, Rect2(0, 96, W, 60), "建立房間", 44, PICK, true)
			if net.is_open():
				label(lobby_layer, Rect2(0, 190, W, 30), "房間號碼", 20, CREAM)
				var code := label(lobby_layer, Rect2(0, 222, W, 130), " ".join(room_code.split("")), 100, Color.WHITE, true)
				code.add_theme_constant_override("outline_size", 16)
				code.add_theme_color_override("font_outline_color", Color("7a1d2a"))
				wrap_label(lobby_layer, Rect2(240, 366, 800, 60), "把這組號碼傳給朋友，請對方按「加入房間」後輸入。\n對方一加入就會自動開打。", 18, CREAM)
				lobby_status = label(lobby_layer, Rect2(0, 436, W, 30), "等待對手加入…", 18, GREEN, true)
				mk_button(lobby_layer, Rect2(W / 2 - 250, 500, 240, 58), "複製邀請連結" if OS.has_feature("web") else "複製房號", 20, copy_invite)
				mk_button(lobby_layer, Rect2(W / 2 + 10, 500, 240, 58), "取消", 20, show_start)
			else:
				lobby_status = label(lobby_layer, Rect2(0, 300, W, 30), "正在連線…", 20, CREAM)
				mk_button(lobby_layer, Rect2(W / 2 - 120, 400, 240, 58), "取消", 20, show_start)
		"join":
			label(lobby_layer, Rect2(0, 60, W, 60), "加入房間", 44, PICK, true)
			label(lobby_layer, Rect2(0, 122, W, 26), "輸入對方給你的 6 位數房號", 17, CREAM)
			for i in 6:
				var bx := W / 2 - 217 + i * 74.0
				panel(lobby_layer, Rect2(bx, 160, 64, 80), sb(Color(0, 0, 0, 0.45), GOLD if i == join_digits.length() else Color(GOLD, 0.4), 3, 10))
				if i < join_digits.length():
					label(lobby_layer, Rect2(bx, 160, 64, 80), join_digits.substr(i, 1), 46, Color.WHITE, true)
			var keys: Array[String] = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "清除", "0", "刪除"]
			for i in keys.size():
				var key := keys[i]
				var kb := mk_button(lobby_layer, Rect2(W / 2 - 175 + (i % 3) * 120.0, 262 + floorf(i / 3.0) * 66.0, 110, 58), key, 24 if key.length() == 1 else 18, _numpad.bind(key))
				style_button(kb, Color("e9dcc0"))
			var ok := mk_button(lobby_layer, Rect2(W / 2 - 250, 548, 240, 58), "加入", 22, join_room)
			ok.disabled = join_digits.length() != 6
			mk_button(lobby_layer, Rect2(W / 2 + 10, 548, 240, 58), "取消", 22, show_start)
			lobby_status = label(lobby_layer, Rect2(0, 620, W, 30), msg, 17, Color("ff8a8a"), true)
		"wait":
			label(lobby_layer, Rect2(0, 200, W, 60), "加入房間 " + room_code, 40, PICK, true)
			lobby_status = label(lobby_layer, Rect2(0, 290, W, 30), msg, 20, CREAM)
			mk_button(lobby_layer, Rect2(W / 2 - 120, 380, 240, 58), "取消", 20, show_start)
		_:
			wrap_label(lobby_layer, Rect2(190, 230, 900, 90), msg, 30, CREAM)
			mk_button(lobby_layer, Rect2(W / 2 - 120, 380, 240, 58), "回主選單", 20, show_start)


## 連線出狀況或對手離開：如果這局已經打完就不打擾，否則回到訊息畫面。
## how：押注怎麼處理（見 settle_abort）。連線中斷是退還，對手自己離開算對手認輸。
func show_net_error(msg: String, how: String = "refund") -> void:
	var finished: bool = not G.is_empty() and G.over != ""
	if not finished:
		var note := settle_abort(how)
		if note != "":
			msg += "\n" + note
	leave_room()
	if finished:
		return
	game_id += 1
	G = {}
	sel = {}
	press = {}
	busy = false
	mull_layer.visible = false
	over_layer.visible = false
	hide_preview()
	show_lobby("msg", msg)


func in_net_game() -> bool:
	return not G.is_empty() and (joined if net_mode == "guest" else peer_id != "")


func _on_net_opened() -> void:
	net_was_open = true
	retry_count = 0
	peer_seen_ms = Time.get_ticks_msec()
	if in_net_game():
		# 斷線後重新連上：把局面對齊
		if net_mode == "host":
			push_snapshot(true)
		else:
			net_send({t = "sync"})
	elif net_mode == "host":
		show_lobby("host")
	elif net_mode == "guest":
		join_start_ms = Time.get_ticks_msec()
		show_lobby("wait", "已連上，正在找房間…")


func _on_net_closed(_reason: String) -> void:
	if net_mode == "":
		return
	if in_net_game():
		if G.over != "":
			return   # 已經打完了，不需要再連
		retry_count += 1
		if retry_count > 6:
			show_net_error("連線中斷了。")
			return
		net_lbl.text = "重新連線中…"
		net_lbl.add_theme_color_override("font_color", Color("ff8a8a"))
		var room := room_code
		await get_tree().create_timer(1.0).timeout
		if net_mode != "" and room_code == room and net.state == "idle":
			net.start(int(room.substr(0, 1)) - 1, room, net_mode == "host")
		return
	if net_mode == "host" and not net_was_open:
		host_broker += 1
		if host_broker < NET.BROKERS.size():
			_host_connect()   # 換下一個連線伺服器再試
			return
	if not net_was_open:
		show_net_error("連不上連線伺服器，請檢查網路後再試一次。")
	else:
		show_net_error("連線中斷了。")


func net_tick() -> void:
	var now := Time.get_ticks_msec()
	if not net.is_open():
		return
	if net_mode == "guest" and now - hb_ms > 4000:
		hb_ms = now
		net_send({t = "hb"})
	if net_mode == "host" and in_net_game():
		# 局面有變就傳（最快每 80 毫秒一次）；沒變也每 2.5 秒重傳一次。
		# 公開伺服器偶爾會掉訊息，這樣掉了也會自己對齊回來。
		if snap_dirty and now - last_snap_ms >= 80:
			push_snapshot()
		elif now - last_snap_ms >= 2500:
			push_snapshot(true)
	if net_mode == "guest":
		if not joined:
			if now - join_start_ms > 14000:
				show_net_error("找不到這個房間，請確認房號，或請對方重新建立房間。")
				return
			if now - join_sent_ms > 1500:
				join_sent_ms = now
				net_send({t = "join", hero = my_hero, deck = prof.decks[my_hero], coins = prof.coins, v = DB.signature()})
		elif pending_ms > 0 and now - pending_ms > 3000:
			pending_ms = now
			net_send(pending_act.duplicate())   # 沒收到回應：同一個動作再送一次（房主會略過重複的）
	if not in_net_game():
		return
	if now - peer_seen_ms > 12000:
		net_lbl.text = "對手沒有回應…"
		net_lbl.add_theme_color_override("font_color", Color("ff8a8a"))
	else:
		net_lbl.text = "房號 %s · 押注 %d" % [room_code, int(G.get("stake", 0))]
		net_lbl.add_theme_color_override("font_color", Color(CREAM, 0.8))


func _on_net_message(msg: Dictionary) -> void:
	var t := str(msg.get("t", ""))
	var cid := str(msg.get("cid", ""))
	var now := Time.get_ticks_msec()
	if net_mode == "host":
		if t == "join":
			var hero := str(msg.get("hero", ""))
			var ver = msg.get("v")
			if peer_id == "" and ver != null and str(ver) != str(DB.signature()):
				net.send({t = "ver", to = cid})   # 兩邊的卡牌不是同一版，打起來會出錯
				return
			if peer_id == "" and DB.HEROES.has(hero):
				peer_id = cid
				peer_seen_ms = now
				lobby_layer.visible = false
				# 對手的牌組：檢查合不合規則（看不到對方的收藏，所以只查張數和能不能用）；有問題就用基本牌組
				var sent = msg.get("deck")
				var deck1: Array = clean_deck(hero, sent if sent is Array else [], false)
				if deck1.size() != DB.DECK_SIZE:
					deck1 = DB.starter_of(hero)
				# 押注：系統隨機開出 100～500，再降到兩邊都付得起
				var their = msg.get("coins", 0)
				var roll := randi_range(STAKE_MIN / 10, STAKE_MAX / 10) * 10
				var stake := mini(roll, mini(prof.coins, maxi(0, int(their)) if (their is int or their is float) else 0))
				new_game(my_hero, hero, prof.decks[my_hero], deck1, stake, roll)
			elif cid == peer_id:
				peer_seen_ms = now
				push_snapshot(true)
			else:
				net.send({t = "full", to = cid})
			return
		if cid != peer_id or peer_id == "":
			return
		peer_seen_ms = now
		match t:
			"mull":
				if not G.is_empty() and G.phase == "mulligan" and not G.mull_done[1]:
					var swap = msg.get("swap", [])
					G.mull_swap = swap if swap is Array else []
					G.mull_done[1] = true
					if G.mull_done[0]:
						begin_play()
					else:
						push_snapshot(true)
			"act":
				var n := int(msg.get("n", 0))
				if n <= peer_act_n:
					push_snapshot(true)   # 重複送來的動作：不再執行，只回報目前局面
				else:
					peer_act_n = n
					remote_action(str(msg.get("k", "")), int(msg.get("u", 0)), int(msg.get("x", 0)))
			"sync":
				push_snapshot(true)
			"bye":
				show_net_error("對手離開了。", "win" if msg.get("paid", true) else "refund")
	elif net_mode == "guest":
		if str(msg.get("to", "")) != net.client_id:
			return
		peer_seen_ms = now
		match t:
			"snap":
				if msg.get("g") is Dictionary:
					apply_snapshot(msg.g)
			"fx":
				if joined:
					apply_fx(msg)
			"full":
				show_net_error("這個房間已經有人了。")
			"ver":
				show_net_error("兩邊的遊戲版本不一樣。\n請雙方都重新整理網頁（或更新到最新版）再試一次。")
			"bye":
				show_net_error("對手離開了。", "win")


# ---- 房主：把目前局面（換成對手的視角）傳給訪客 ----

func net_fx(d: Dictionary) -> void:
	if net_mode == "host" and peer_id != "" and not dry:
		if snap_dirty:
			push_snapshot()   # 先把局面傳過去，特效才會演在對的畫面上
		d["t"] = "fx"
		net_send(d)


func player_view(p: Dictionary, own: bool) -> Dictionary:
	var now := Time.get_ticks_msec()
	var board: Array = []
	for m in p.board:
		var c: Dictionary = m.duplicate()
		c.owner = 1 - m.owner
		c.hit = now - m.hit_at < 350
		c.hit_at = 0
		board.append(c)
	var hero: Dictionary = p.hero.duplicate()
	hero.owner = 1 - hero.owner
	hero.hit = now - p.hero.hit_at < 350
	hero.hit_at = 0
	var hand: Array = []
	for c in p.hand:
		hand.append(c.duplicate() if own else {uid = 0, id = ""})   # 對手的手牌只給張數
	var deck: Array = []
	deck.resize(p.deck.size())                                       # 牌庫只給張數
	return {pi = 1 - p.pi, hero_id = p.hero_id, hero = hero, coins = p.coins, max_coins = p.max_coins,
		deck = deck, hand = hand, board = board, fatigue = p.fatigue, power_used = p.power_used}


func snapshot_for_guest() -> Dictionary:
	var flip := {"": "", "win": "lose", "lose": "win", "draw": "draw"}
	var hist: Array = []
	for h in G.history.slice(maxi(0, G.history.size() - 5)):
		var e: Dictionary = h.duplicate(true)
		e.pi = 1 - e.pi
		if not e.tgt.is_empty():
			e.tgt.owner = 1 - e.tgt.owner
		hist.append(e)
	return {
		active = (1 - G.active) if G.active >= 0 else -1, turn = G.turn, phase = G.phase, over = flip[G.over],
		first = 1 - G.first, history = hist, hist_n = G.hist_n, log = [], busy = busy, ack = peer_act_n,
		mull_done = [G.mull_done[1], G.mull_done[0]], stake = G.stake, roll = G.roll,
		players = [player_view(P(1), true), player_view(P(0), false)],
	}


func push_snapshot(force: bool = false) -> void:
	if net_mode != "host" or peer_id == "" or G.is_empty() or not net.is_open():
		return
	snap_dirty = false
	var snap := snapshot_for_guest()
	var h := hash(var_to_bytes(snap))
	if not force and h == last_snap_hash:
		return
	last_snap_hash = h
	last_snap_ms = Time.get_ticks_msec()
	net_send({t = "snap", g = snap})


## 房主：執行訪客送來的動作（先檢查合不合法；不合法就把正確局面再傳一次）。
func remote_action(k: String, u: int, x: int) -> void:
	if G.is_empty() or G.phase != "play" or G.active != 1 or busy or G.over != "":
		push_snapshot(true)
		return
	var target = find_char(x) if x != 0 else null
	var ok := false
	match k:
		"play":
			if why_unplayable(1, u) == "":
				var d: Dictionary = DB.CARDS[hand_card(1, u).id]
				var v: Array = uids(valid_targets(1, d.target)) if d.has("target") else []
				if v.is_empty():
					target = null
					ok = true
				else:
					ok = target != null and v.has(x)
				if ok:
					act(play_card.bind(1, u, target))
		"attack":
			var m = find_char(u)
			if m != null and not m.is_hero and m.owner == 1 and can_attack(m) and target != null and uids(attack_targets(1)).has(x):
				ok = true
				act(attack.bind(m, target))
		"power":
			var p := P(1)
			var pw: Dictionary = DB.HEROES[p.hero_id].power
			if power_ready(1):
				if pw.has("target"):
					ok = target != null and uids(valid_targets(1, pw.target)).has(x)
				else:
					target = null
					ok = not (pw.eff.op == "summon" and p.board.size() >= MAX_BOARD)
				if ok:
					act(use_power.bind(1, target))
		"end":
			ok = true
			act(remote_end_flow)
	if not ok:
		push_snapshot(true)


func remote_end_flow() -> void:
	await end_turn(1)
	if G.over != "":
		return
	await start_turn(0)


# ---- 訪客：套用房主傳來的局面與特效 ----

func apply_snapshot(g: Dictionary) -> void:
	var now := Time.get_ticks_msec()
	var acked: bool = int(g.get("ack", 0)) >= act_seq   # 房主處理到我最後送出的動作了嗎
	if acked:
		pending_ms = 0
	var h := hash(var_to_bytes(g))
	if joined and h == last_applied_hash:
		return   # 定時重傳、內容沒變：不用重畫
	last_applied_hash = h
	for p in g.players:
		p.hero.hit_at = now if p.hero.get("hit", false) else -9999
		for m in p.board:
			m.hit_at = now if m.get("hit", false) else -9999
	G = g
	busy = g.busy if acked else true
	if not joined:
		joined = true
		settled = false
		result_note = ""
		pay_stake(int(G.get("stake", 0)))   # 加入對局：付押注
		seen.clear()
		log_count = -1
		over_shown = false
		lobby_layer.visible = false
		start_layer.visible = false
		over_layer.visible = false
		clear(fx)
		hide_preview()
	if mull_sent:
		G.mull_done[0] = true
	if not idle():
		sel = {}
		press = {}
	if G.phase == "mulligan":
		if not G.mull_done[0] and not mull_layer.visible:
			show_mulligan()
	else:
		mull_layer.visible = false
	render()
	if G.over != "" and not over_shown:
		over_shown = true
		settle_game()
		show_game_over()


func apply_fx(m: Dictionary) -> void:
	match str(m.get("k", "")):
		"float":
			float_text(int(m.get("u", 0)), str(m.get("s", "")), Color(str(m.get("c", "ffffff"))))
		"lunge":
			lunge(int(m.get("a", 0)), int(m.get("b", 0)))
		"banner":
			banner("你的回合" if int(m.get("pi", 1)) == 0 else "對手的回合")
		"reveal":
			if DB.CARDS.has(str(m.get("id", ""))):
				reveal(str(m.id))


func show_start() -> void:
	if not G.is_empty() and G.over == "" and net_mode != "" and not settled:
		# 連線對戰打到一半自己離開：算認輸。對手早就沒回應的話，就只是退還押注。
		var gone: bool = not net.is_open() or Time.get_ticks_msec() - peer_seen_ms > 12000
		menu_note = settle_abort("refund" if gone else "lose")
	leave_room()
	game_id += 1
	G = {}
	sel = {}
	press = {}
	busy = false
	over_layer.visible = false
	mull_layer.visible = false
	lobby_layer.visible = false
	hide_preview()
	render_menu()


# ============================================================ 規則引擎

func next_uid() -> int:
	uid_seq += 1
	return uid_seq


func P(pi: int) -> Dictionary:
	return G.players[pi]


func who(pi: int) -> String:
	return "你" if pi == 0 else "對手"


func log_msg(text: String) -> void:
	G.log.append(text)


func wait(t: float) -> void:
	if speed <= 0.0:
		return
	var gid := game_id
	await get_tree().create_timer(t * speed).timeout
	if gid != game_id:
		await never   # 這一局已經結束或被放棄：還沒跑完的流程就停在這裡，不會動到新的一局


func mk_player(pi: int, hero_id: String, ids: Array) -> Dictionary:
	var deck: Array = []
	for id in ids:
		deck.append({uid = next_uid(), id = id})
	deck.shuffle()
	return {
		pi = pi, hero_id = hero_id,
		hero = {uid = next_uid(), is_hero = true, owner = pi, hp = 30, max_hp = 30, atk = 0, hit_at = -9999, frozen = 0},
		coins = 0, max_coins = 0, deck = deck, hand = [], board = [], fatigue = 0, power_used = false,
	}


func mk_minion(id: String, pi: int) -> Dictionary:
	var d: Dictionary = DB.CARDS[id]
	var kw: Array = d.get("kw", [])
	return {
		uid = next_uid(), id = id, is_hero = false, owner = pi,
		atk = d.atk, hp = d.hp, max_hp = d.hp,
		taunt = kw.has("taunt"), shield = kw.has("shield"),
		sick = not kw.has("charge"), attacks_left = 1, hit_at = -9999, frozen = 0,
	}


func all_minions() -> Array:
	return P(0).board + P(1).board


func find_char(uid: int):
	for pi in 2:
		if P(pi).hero.uid == uid:
			return P(pi).hero
		for m in P(pi).board:
			if m.uid == uid:
				return m
	return null


func hand_card(pi: int, uid: int):
	for c in P(pi).hand:
		if c.uid == uid:
			return c
	return null


func erase_uid(arr: Array, uid: int) -> void:
	for i in arr.size():
		if arr[i].uid == uid:
			arr.remove_at(i)
			return


func uids(arr: Array) -> Array:
	var out: Array = []
	for x in arr:
		out.append(x.uid)
	return out


func valid_targets(pi: int, spec: String) -> Array:
	var my := P(pi)
	var en := P(1 - pi)
	match spec:
		"any":
			return [my.hero] + my.board + [en.hero] + en.board
		"minion":
			return my.board + en.board
		"enemy_minion":
			return en.board.duplicate()
		"friendly_minion":
			return my.board.duplicate()
		"enemy":
			return [en.hero] + en.board
		"frozen_enemy_minion":
			return en.board.filter(is_frozen)
	return []


func attack_targets(pi: int) -> Array:
	var en := P(1 - pi)
	var taunts: Array = []
	for m in en.board:
		if m.taunt and m.hp > 0:
			taunts.append(m)
	if not taunts.is_empty():
		return taunts
	return [en.hero] + en.board


func can_attack(m: Dictionary) -> bool:
	return not m.sick and m.attacks_left > 0 and m.atk > 0 and m.hp > 0 and not is_frozen(m)


func is_frozen(t) -> bool:
	return t != null and t.get("frozen", 0) > 0


## 這位玩家現在能不能用攤販能力（不管目標）。
func power_ready(pi: int) -> bool:
	var p := P(pi)
	return not p.power_used and p.coins >= DB.HEROES[p.hero_id].power.cost and not is_frozen(p.hero)


## 凍結：frozen 是「還要凍過幾個自己的回合結束」。
## 通常是 1（對手凍我 → 我的下一個回合不能動）。如果是在自己的回合被凍、而且這回合本來就不能再出手，
## 就算 2，不然回合一結束就解凍，等於沒凍到。
func freeze(t) -> void:
	if t == null or t.hp <= 0:
		return
	var spent: bool = P(t.owner).power_used if t.is_hero else not can_attack(t)
	var turns := 2 if (G.active == t.owner and spent and not is_frozen(t)) else 1
	t.frozen = maxi(int(t.get("frozen", 0)), turns)
	float_text(t.uid, "凍結", ICE)


## 回合結束時解凍。
func thaw(pi: int) -> void:
	var p := P(pi)
	for t in [p.hero] + p.board:
		if is_frozen(t):
			t.frozen = int(t.frozen) - 1


## 偷對手的牌（from_deck：從牌庫偷；不然從手牌偷），放進自己的手牌。回傳有沒有偷到。
func steal(pi: int, from_deck: bool) -> bool:
	var my := P(pi)
	var en := P(1 - pi)
	var src: Array = en.deck if from_deck else en.hand
	var place := "牌庫" if from_deck else "手牌"
	if src.is_empty():
		log_msg("%s想偷牌，但%s的%s是空的" % [who(pi), who(1 - pi), place])
		float_text(en.hero.uid, "沒牌可偷", CREAM)
		return false
	var c = src.pick_random()
	erase_uid(src, c.uid)
	float_text(en.hero.uid, "被偷走一張牌！", Color("c9a6ff"))   # 不寫是哪一張：對手不該看到
	if my.hand.size() >= MAX_HAND:
		log_msg("%s偷到【%s】，但手牌滿了，只好丟掉" % [who(pi), DB.CARDS[c.id].name])
		return true
	my.hand.append(c)
	log_msg("%s從%s的%s偷走一張牌" % [who(pi), who(1 - pi), place])
	return true


## 把場上的手下撈回主人的手牌（身上的強化和傷害都會消失；手牌滿了就丟掉）。
func bounce(m) -> void:
	if m == null or m.is_hero or m.hp <= 0:
		return
	var p := P(m.owner)
	var cname: String = DB.CARDS[m.id].name
	erase_uid(p.board, m.uid)
	float_text(p.hero.uid, "【%s】被撈回手牌" % cname, Color("c9a6ff"))
	if p.hand.size() >= MAX_HAND:
		log_msg("【%s】被撈回%s的手牌，但手牌滿了，只好丟掉" % [cname, who(m.owner)])
		return
	p.hand.append({uid = next_uid(), id = m.id})
	log_msg("【%s】被撈回%s的手牌" % [cname, who(m.owner)])


func give_shield(m) -> void:
	if m == null or m.is_hero or m.hp <= 0 or m.shield:
		return
	m.shield = true
	float_text(m.uid, "鍋蓋", PICK)


func live_count(pi: int) -> int:
	var n := 0
	for m in P(pi).board:
		if m.hp > 0:
			n += 1
	return n


## coin_if 的條件（清單在 cards.gd 的 CONDS）。me：發動效果的手下（法術是 null）。
func cond_ok(cond: String, pi: int, me) -> bool:
	var my := P(pi)
	var en := P(1 - pi)
	match cond:
		"enemy_frozen":
			for t in [en.hero] + en.board:
				if is_frozen(t) and t.hp > 0:
					return true
			return false
		"enemy_no_minion":
			return live_count(1 - pi) == 0
		"more_minions":
			return live_count(pi) > live_count(1 - pi)
		"fewer_minions":
			return live_count(pi) < live_count(1 - pi)
		"no_other":
			for m in my.board:
				if m.hp > 0 and (me == null or m.uid != me.uid):
					return false
			return true
		"own_hurt":
			for m in my.board:
				if m.hp > 0 and m.hp < m.max_hp:
					return true
			return false
		"hand_fewer":
			return my.hand.size() < en.hand.size()
		"hand_more":
			return my.hand.size() > en.hand.size()
		"hp_lower":
			return my.hero.hp < en.hero.hp
	return false


func why_unplayable(pi: int, uid: int) -> String:
	var c = hand_card(pi, uid)
	if c == null:
		return "找不到這張牌"
	var d: Dictionary = DB.CARDS[c.id]
	var p := P(pi)
	if d.cost > p.coins:
		return "銅板不夠！"
	if d.type == "minion" and p.board.size() >= MAX_BOARD:
		return "場上已經滿了！"
	if d.type == "spell" and d.has("target") and valid_targets(pi, d.target).is_empty():
		return "沒有可以指定的目標"
	return ""


func sdmg(pi: int, n: int) -> int:
	for m in P(pi).board:
		if m.hp > 0:
			n += DB.CARDS[m.id].get("spell_power", 0)
	return n


func damage(t, n: int) -> int:
	if t == null or n <= 0:
		return 0
	if not t.is_hero:
		if t.hp <= 0:
			return 0
		if t.shield:
			t.shield = false
			float_text(t.uid, "鍋蓋！", PICK)
			return 0
	t.hp -= n
	t.hit_at = Time.get_ticks_msec()
	float_text(t.uid, "-%d" % n, Color("ff4d4d"))
	return n


func heal(t, n: int) -> int:
	if t == null:
		return 0
	var v: int = mini(n, t.max_hp - t.hp)
	if v > 0:
		t.hp += v
		float_text(t.uid, "+%d" % v, Color("7dff8f"))
	return v


func buff(m, a: int, h: int) -> void:
	if m == null or m.is_hero:
		return
	m.atk += a
	m.hp += h
	m.max_hp += h
	float_text(m.uid, "+%d/+%d" % [a, h], PICK)


func destroy(m) -> void:
	if m == null or m.is_hero:
		return
	m.shield = false
	m.hp = 0
	float_text(m.uid, "消滅", Color("ff4d4d"))


func summon(pi: int, id: String):
	var p := P(pi)
	if p.board.size() >= MAX_BOARD:
		return null
	var m := mk_minion(id, pi)
	p.board.append(m)
	return m


func draw_card(pi: int) -> void:
	var p := P(pi)
	if p.deck.is_empty():
		p.fatigue += 1
		log_msg("%s的牌庫空了，餓肚子受到 %d 點傷害" % [who(pi), p.fatigue])
		damage(p.hero, p.fatigue)
		return
	var c = p.deck.pop_back()
	if p.hand.size() >= MAX_HAND:
		log_msg("%s手牌滿了，【%s】被丟掉" % [who(pi), DB.CARDS[c.id].name])
		return
	p.hand.append(c)


func run_effect(eff, pi: int, me, target) -> void:
	var list: Array = eff if eff is Array else [eff]
	var my := P(pi)
	var en := P(1 - pi)
	for e in list:
		var n: int = e.get("n", 0)
		if e.get("spell", false):
			n = sdmg(pi, n)
		match e.op:
			"gain_coin":
				my.coins += n
			"draw":
				for i in n:
					draw_card(pi)
			"damage_target":
				damage(target, n)
			"damage_enemy_minions":
				for m in en.board.duplicate():
					damage(m, n)
			"damage_all_enemies":
				damage(en.hero, n)
				for m in en.board.duplicate():
					damage(m, n)
			"damage_enemy_hero":
				damage(en.hero, n)
			"damage_random_enemy":
				for i in e.get("times", 1):
					var pool: Array = [en.hero]
					for m in en.board:
						if m.hp > 0:
							pool.append(m)
					damage(pool.pick_random(), n)
			"damage_all_minions":
				for m in all_minions():
					damage(m, n)
			"max_coins":
				if my.max_coins < mini(n, MAX_COINS):
					my.max_coins = mini(n, MAX_COINS)
					float_text(my.hero.uid, "銅板上限 %d" % my.max_coins, PICK)
			"give_shield_all":
				for m in my.board:
					give_shield(m)
			"give_shield_target":
				give_shield(target)
			"shield_self":
				give_shield(me)
			"buff_shielded":
				for m in my.board:
					if m.shield and m.hp > 0:
						buff(m, e.a, e.h)
			"draw_per_shield":
				var lids := 0
				for m in my.board:
					if m.shield and m.hp > 0:
						lids += 1
				for i in lids:
					draw_card(pi)
			"freeze_random":
				var warm: Array = en.board.filter(func(m: Dictionary) -> bool: return m.hp > 0 and not is_frozen(m))
				if not warm.is_empty():
					freeze(warm.pick_random())
			"damage_frozen_enemies":
				for t in [en.hero] + en.board.duplicate():
					if is_frozen(t):
						damage(t, n)
			"thaw_target":
				if is_frozen(target):
					target.frozen = 0
					float_text(target.uid, "解凍", PICK)
			"bounce_target":
				bounce(target)
			"bounce_enemies":
				for m in en.board.duplicate():
					bounce(m)
			"buff_self_if":
				if cond_ok(str(e.get("cond", "")), pi, me):
					buff(me, e.a, e.h)
			"buff_self_per_hand":
				if not my.hand.is_empty():
					buff(me, my.hand.size(), my.hand.size())
			"steal_minion":
				var small: Array = en.board.filter(func(m: Dictionary) -> bool: return m.hp > 0 and m.atk <= n)
				if not small.is_empty() and my.board.size() < MAX_BOARD:
					var got: Dictionary = small.pick_random()
					erase_uid(en.board, got.uid)
					got.owner = pi
					got.sick = true
					got.attacks_left = 1
					my.board.append(got)
					float_text(got.uid, "被撈走了！", Color("c9a6ff"))
					log_msg("%s把【%s】撈了過去" % [who(pi), DB.CARDS[got.id].name])
			"heal_target":
				heal(target, n)
			"heal_hero":
				heal(my.hero, n)
			"summon":
				for i in e.get("count", 1):
					summon(pi, e.id)
			"buff_target":
				buff(target, e.a, e.h)
			"buff_others":
				for m in my.board:
					if me == null or m.uid != me.uid:
						buff(m, e.a, e.h)
			"buff_all":
				for m in my.board:
					buff(m, e.a, e.h)
			"buff_self_per_other":
				var k: int = my.board.size() - 1
				if k > 0:
					buff(me, k, k)
			"destroy_target":
				destroy(target)
			"destroy_atk_ge":
				for m in all_minions():
					if m.atk >= n:
						destroy(m)
			"set_atk_target":
				if target != null and not target.is_hero:
					target.atk = n
					float_text(target.uid, "攻擊力變 %d" % n, Color("c9a6ff"))
			"steal_hand":
				for i in n:
					if not steal(pi, false):
						break
			"steal_deck":
				for i in n:
					if not steal(pi, true):
						break
			"freeze_target":
				freeze(target)
			"freeze_enemies":
				for t in [en.hero] + en.board:
					freeze(t)
			"coin_if":
				if cond_ok(str(e.get("cond", "")), pi, me):
					my.coins += n
					float_text(my.hero.uid, "銅板 +%d" % n, PICK)
			_:
				push_warning("未知的效果：%s" % str(e.op))


func resolve_deaths() -> void:
	for guard in 20:
		var dead: Array = []
		for m in all_minions():
			if m.hp <= 0:
				dead.append(m)
		if dead.is_empty():
			break
		render()
		if speed > 0.0:
			for m in dead:
				if nodes.has(m.uid):
					var n: Control = nodes[m.uid]
					var tw := create_tween().set_parallel(true)
					tw.tween_property(n, "modulate:a", 0.0, 0.34 * speed)
					tw.tween_property(n, "scale", Vector2(0.6, 0.6), 0.34 * speed)
		await wait(0.4)
		for m in dead:
			erase_uid(P(m.owner).board, m.uid)
			log_msg("【%s】陣亡" % DB.CARDS[m.id].name)
		render()
		for m in dead:
			var d: Dictionary = DB.CARDS[m.id]
			if d.has("deathrattle"):
				run_effect(d.deathrattle, m.owner, m, null)
				render()
				await wait(0.35)
	render()
	check_over()


func check_over() -> bool:
	if G.over != "":
		return true
	var a: bool = P(0).hero.hp <= 0
	var b: bool = P(1).hero.hp <= 0
	if not a and not b:
		return false
	G.over = "draw" if (a and b) else ("lose" if a else "win")
	if dry:
		return true   # 只是試打：知道會分出勝負就好
	log_msg("對戰結束")
	settle_game()
	if not sim:
		show_game_over()
	return true


func play_card(pi: int, uid: int, target) -> void:
	if G.over != "":
		return
	var card = hand_card(pi, uid)
	if card == null:
		return
	var p := P(pi)
	var d: Dictionary = DB.CARDS[card.id]
	p.coins -= d.cost
	erase_uid(p.hand, uid)
	log_msg("%s打出【%s】" % [who(pi), d.name])
	add_history({pi = pi, kind = "play", img = card.id, card = card.id, bg = DB.CLS_COLOR[d.get("cls", "neutral")],
		name = d.name, tgt = target_desc(target)})
	render()
	if pi == 1:
		await reveal(card.id)
	else:
		net_fx({k = "reveal", id = card.id})
	if d.type == "minion":
		var m := mk_minion(card.id, pi)
		p.board.append(m)
		render()
		await wait(0.35)
		if d.has("battlecry"):
			run_effect(d.battlecry, pi, m, target)
			render()
			await wait(0.4)
	else:
		run_effect(d.play, pi, null, target)
		render()
		await wait(0.45)
	await resolve_deaths()


func attack(att: Dictionary, tgt: Dictionary) -> void:
	if G.over != "" or att.hp <= 0:
		return
	att.attacks_left -= 1
	var tname: String = "英雄" if tgt.is_hero else "【%s】" % DB.CARDS[tgt.id].name
	log_msg("%s的【%s】攻擊%s" % [who(att.owner), DB.CARDS[att.id].name, tname])
	add_history({pi = att.owner, kind = "attack", img = att.id, img2 = char_img(tgt), card = "", bg = DB.CLS_COLOR[DB.CARDS[att.id].get("cls", "neutral")],
		name = DB.CARDS[att.id].name, tgt = target_desc(tgt)})
	render()
	await lunge(att.uid, tgt.uid)
	var back: int = 0 if tgt.is_hero else tgt.atk
	damage(tgt, att.atk)
	damage(att, back)
	render()
	await wait(0.35)
	await resolve_deaths()


func use_power(pi: int, target) -> void:
	if G.over != "":
		return
	var p := P(pi)
	var pw: Dictionary = DB.HEROES[p.hero_id].power
	p.coins -= pw.cost
	p.power_used = true
	log_msg("%s使用能力【%s】" % [who(pi), pw.name])
	add_history({pi = pi, kind = "power", img = pw.get("img", ""), card = "", bg = DB.CLS_COLOR[p.hero_id],
		name = pw.name, text = pw.text, tgt = target_desc(target)})
	run_effect(pw.eff, pi, null, target)
	render()
	await wait(0.45)
	await resolve_deaths()


func start_turn(pi: int) -> void:
	G.active = pi
	G.turn += 1
	var p := P(pi)
	p.max_coins = mini(MAX_COINS, p.max_coins + 1)
	p.coins = p.max_coins
	p.power_used = false
	for m in p.board:
		m.sick = false
		m.attacks_left = 1
	render()
	net_fx({k = "banner", pi = 1 - pi})
	await banner("你的回合" if pi == 0 else "對手的回合")
	draw_card(pi)
	render()
	await wait(0.35)
	await resolve_deaths()


func end_turn(pi: int) -> void:
	for m in P(pi).board.duplicate():
		var d: Dictionary = DB.CARDS[m.id]
		if d.has("end_turn") and m.hp > 0:
			run_effect(d.end_turn, pi, m, null)
			render()
			await wait(0.35)
	thaw(pi)
	await resolve_deaths()


## 玩家（0）結束回合。單人：接著跑電腦的回合；連線：換對手操作，房主在這裡等。
func end_turn_flow() -> void:
	await end_turn(0)
	if G.over != "":
		return
	await start_turn(1)
	if G.over != "" or net_mode == "host":
		return
	await ai_turn(1)
	if G.over != "":
		return
	await end_turn(1)
	if G.over != "":
		return
	await start_turn(0)


# ============================================================ 電腦對手

func mval(m: Dictionary) -> int:
	return m.atk + m.hp + (1 if m.taunt else 0)


## 這一邊的電腦用哪一級的腦袋：0 簡單（會失誤）、1 普通、2 以上是困難（更會算）。
func brain(pi: int) -> int:
	if pi == 1 and net_mode == "":
		return game_level()
	return dev_brain


func ai_turn(pi: int) -> void:
	await wait(0.6)
	var lv := brain(pi)
	if lv >= LV_HARD:
		await ai_turn_think(pi)
		return
	for round_i in (1 if lv == 0 else 2):
		for guard in 15:
			if G.over != "":
				return
			if lv == 0 and randf() < EASY_SKIP_CARD:
				break   # 簡單：有時候還有牌能出就不出了
			var ch = ai_pick_card(pi)
			if ch == null:
				break
			await play_card(pi, ch.uid, ch.target)
			await wait(0.3)
		if G.over != "":
			return
		var pw = ai_power(pi)
		if pw != null and not (lv == 0 and randf() < EASY_SKIP_POWER):
			await use_power(pi, pw.target)
			await wait(0.3)
		for guard in 20:
			if G.over != "":
				return
			if lv == 0 and randf() < EASY_SKIP_ATTACK:
				break   # 簡單：有時候忘了攻擊
			var mv = ai_pick_attack(pi)
			if mv == null:
				break
			await attack(mv.a, mv.t)
			await wait(0.2)
	if G.over == "":
		await wait(0.3)


# ---- 困難以上：每一步都把能做的動作試打一遍
# 電腦只看得到它該看到的東西：評分只用雙方的場面、生命、銅板和「手牌張數」，不看對手手上是什麼牌。

func ai_turn_think(pi: int) -> void:
	for guard in 40:
		if G.over != "":
			return
		var a = await think(pi)
		if a == null:
			break
		await do_act(pi, a)
		await wait(0.3)
	if G.over == "":
		await wait(0.3)


## 執行一個動作。k："play" 出牌｜"attack" 攻擊｜"power" 攤販能力；u：哪張牌／哪個手下；t：目標（0 是沒有）。
func do_act(pi: int, a: Dictionary) -> void:
	var target = find_char(a.t) if a.t != 0 else null
	match a.k:
		"play":
			await play_card(pi, a.u, target)
		"attack":
			var m = find_char(a.u)
			if m != null and target != null:
				await attack(m, target)
		"power":
			await use_power(pi, target)


## 現在所有合法的動作（同名的牌打同一個目標只算一次）。
func legal_actions(pi: int) -> Array:
	var p := P(pi)
	var out: Array = []
	var tried := {}
	for c in p.hand:
		if c.id == "coin" or why_unplayable(pi, c.uid) != "":
			continue
		var d: Dictionary = DB.CARDS[c.id]
		var tids: Array = [0]
		if d.has("target"):
			var v := uids(valid_targets(pi, d.target))
			if not v.is_empty():
				tids = v
		for t in tids:
			var key := "%s>%d" % [c.id, t]
			if not tried.has(key):
				tried[key] = true
				out.append({k = "play", u = c.uid, t = t})
	var targets := uids(attack_targets(pi))
	for m in p.board:
		if can_attack(m):
			for t in targets:
				out.append({k = "attack", u = m.uid, t = t})
	if power_ready(pi):
		var pw: Dictionary = DB.HEROES[p.hero_id].power
		if pw.has("target"):
			for t in uids(valid_targets(pi, pw.target)):
				out.append({k = "power", u = 0, t = t})
		elif not (pw.eff.op == "summon" and p.board.size() >= MAX_BOARD):
			out.append({k = "power", u = 0, t = 0})
	return out


## 挑下一步：每個動作都在複製出來的局面上打打看，回傳打完局面最好的那個；
## 沒有任何動作比「什麼都不做」好的時候回傳 null（結束回合）。
func think(pi: int):
	var p := P(pi)
	for c in p.hand:   # 紅包：剛好差一枚銅板就能出某張牌的時候才用
		if c.id == "coin":
			for x in p.hand:
				if x.id != "coin" and DB.CARDS[x.id].cost == p.coins + 1:
					return {k = "play", u = c.uid, t = 0}
	var acts := legal_actions(pi)
	if acts.is_empty():
		return null
	var real: Dictionary = G
	var real_uid := uid_seq
	var real_speed := speed
	var base: Dictionary = real.duplicate(false)   # 很長又不影響決定的紀錄不用每次都複製
	base.log = []
	base.history = []
	var best = null
	var best_v := eval_state(pi) + 0.05
	dry = true
	speed = 0.0
	for a in acts:
		G = base.duplicate(true)
		uid_seq = real_uid
		await do_act(pi, a)
		var v := eval_state(pi)
		if v > best_v:
			best_v = v
			best = a
	G = real
	uid_seq = real_uid
	speed = real_speed
	dry = false
	return best


func minion_value(m: Dictionary) -> float:
	var d: Dictionary = DB.CARDS[m.id]
	var v: float = m.atk * (0.5 if is_frozen(m) else 1.0) + m.hp + 1.0
	if m.taunt:
		v += 1.5
	if m.shield:
		v += maxf(1.0, m.atk * 0.5)
	if d.has("deathrattle"):
		v += 1.0
	if d.has("end_turn"):
		v += 2.0
	v += d.get("spell_power", 0) * 1.5
	return v


## 從 pi 的角度幫現在的局面打分數，越高越好。
func eval_state(pi: int) -> float:
	var my := P(pi)
	var en := P(1 - pi)
	if en.hero.hp <= 0:
		return 100000.0 if my.hero.hp > 0 else 0.0
	if my.hero.hp <= 0:
		return -100000.0
	var v := 0.0
	var threat := 0
	for m in my.board:
		if m.hp > 0:
			v += minion_value(m)
	for m in en.board:
		if m.hp > 0:
			v -= minion_value(m) * W_ENEMY
			if not is_frozen(m):
				threat += m.atk
	v += (my.hand.size() - en.hand.size()) * W_HAND
	v += (my.max_coins - en.max_coins) * 2.0 + my.coins * 0.15
	v += my.hero.hp * W_SELF
	v -= en.hero.hp * W_FACE
	v += maxi(0, 12 - en.hero.hp) * 0.35   # 對手血越少，每一點傷害越值錢
	if threat >= my.hero.hp:
		v -= 25.0   # 對手場上的攻擊力下回合就能打死我
	if is_frozen(en.hero):
		v += 1.0
	return v


func ai_cond(cond: String, pi: int) -> bool:
	var my := P(pi)
	var en := P(1 - pi)
	match cond:
		"enemy_min2":
			return en.board.size() >= 2
		"own_min2":
			return my.board.size() >= 2
		"board_room":
			return my.board.size() <= MAX_BOARD - 2
		"fryer":
			return en.board.size() >= 2 or en.hero.hp <= sdmg(pi, 3)
		"fireworks":
			return en.board.size() >= my.board.size() + 2
		"freeze_all":
			var hot := 0
			for m in en.board:
				if m.atk > 0 and not is_frozen(m):
					hot += 1
			return hot >= 2
		"steal_hand":
			return not en.hand.is_empty() and my.hand.size() < MAX_HAND
		"steal_deck":
			return not en.deck.is_empty() and my.hand.size() < MAX_HAND
		"shield2":
			return my.board.filter(func(m: Dictionary) -> bool: return m.shield).size() >= 2
		"bounce_all":
			var worth := 0
			for m in en.board:
				worth += mval(m)
			return en.board.size() >= 3 or worth >= 14
		"cane":
			var mine := 0
			var theirs := 0
			for m in my.board:
				if m.atk >= 4:
					mine += 1
			for m in en.board:
				if m.atk >= 4:
					theirs += 1
			return theirs > mine
	return true


func ai_pick_card(pi: int):
	var p := P(pi)
	var cands: Array = []
	for c in p.hand:
		var d: Dictionary = DB.CARDS[c.id]
		if d.cost > p.coins:
			continue
		if c.id == "coin":
			var useful := false
			for x in p.hand:
				if x.id != "coin" and DB.CARDS[x.id].cost == p.coins + 1:
					useful = true
			if useful:
				return {uid = c.uid, target = null, score = 99.0}
			continue
		if d.type == "minion" and p.board.size() >= MAX_BOARD:
			continue
		if d.has("ai_cond") and not ai_cond(d.ai_cond, pi):
			continue
		var target = null
		if d.has("target"):
			var v := valid_targets(pi, d.target)
			if v.is_empty():
				if d.type == "spell":
					continue
			else:
				target = ai_target(pi, d.get("ai", {}), v, d.type == "minion")
				if target == null:
					continue
		cands.append({uid = c.uid, target = target, score = d.cost + (0.5 if d.type == "minion" else 0.0), cost = d.cost})
	var best = null
	for c in cands:
		if best == null or c.score > best.score:
			best = c
	return best


func ai_target(pi: int, ai: Dictionary, v: Array, force: bool):
	var en_i := 1 - pi
	var enemy_min: Array = []
	var own_min: Array = []
	var enemy_hero = null
	var own_hero = null
	for t in v:
		if t.is_hero:
			if t.owner == en_i:
				enemy_hero = t
			else:
				own_hero = t
		elif t.owner == en_i:
			enemy_min.append(t)
		else:
			own_min.append(t)
	enemy_min.sort_custom(func(a, b): return mval(a) > mval(b))
	match ai.get("kind", ""):
		"damage":
			var n: int = ai.get("n", 1)
			if ai.get("spell", false):
				n = sdmg(pi, n)
			if enemy_hero != null and enemy_hero.hp <= n:
				return enemy_hero
			for m in enemy_min:
				if m.hp <= n and not m.shield and (mval(m) >= n - 1 or enemy_hero == null):
					return m
			if enemy_hero != null:
				return enemy_hero
			if not enemy_min.is_empty():
				return enemy_min[0]
		"buff":
			own_min.sort_custom(func(a, b): return a.atk > b.atk)
			if not own_min.is_empty():
				return own_min[0]
		"heal":
			var n2: int = ai.get("n", 2)
			var cands: Array = own_min.duplicate()
			if own_hero != null:
				cands.append(own_hero)
			cands = cands.filter(func(t): return t.max_hp - t.hp >= mini(n2, 2))
			cands.sort_custom(func(a, b): return (a.max_hp - a.hp) > (b.max_hp - b.hp))
			if not cands.is_empty():
				return cands[0]
			if force and own_hero != null:
				return own_hero
		"destroy":
			if not enemy_min.is_empty() and (mval(enemy_min[0]) >= 7 or force):
				return enemy_min[0]
		"debuff":
			var strong: Array = enemy_min.filter(func(m): return m.atk >= 4)
			strong.sort_custom(func(a, b): return a.atk > b.atk)
			if not strong.is_empty():
				return strong[0]
		"freeze":
			var cold_min: int = 1 if force else int(ai.get("min", 3))
			var hot: Array = enemy_min.filter(func(m): return m.atk >= cold_min and not is_frozen(m))
			hot.sort_custom(func(a, b): return a.atk > b.atk)
			if not hot.is_empty():
				return hot[0]
		"shatter":   # 敲碎被凍住的手下：太小隻的不值得
			if not enemy_min.is_empty() and mval(enemy_min[0]) >= 5:
				return enemy_min[0]
		"bounce":    # 撈回手牌：挑對手最大隻的
			if not enemy_min.is_empty() and mval(enemy_min[0]) >= 7:
				return enemy_min[0]
		"shield":    # 蓋鍋蓋：給還沒有鍋蓋、攻擊力最高的自己人
			var bare: Array = own_min.filter(func(m): return not m.shield)
			bare.sort_custom(func(a, b): return a.atk > b.atk)
			if not bare.is_empty():
				return bare[0]
			return null
	if force and not v.is_empty():
		return enemy_hero if enemy_hero != null else v[0]
	return null


func ai_power(pi: int):
	var p := P(pi)
	var pw: Dictionary = DB.HEROES[p.hero_id].power
	if not power_ready(pi):
		return null
	if pw.has("target"):
		var t = ai_target(pi, pw.get("ai", {}), valid_targets(pi, pw.target), false)
		if t == null:
			return null
		return {target = t}
	if pw.eff.op == "summon" and p.board.size() >= MAX_BOARD:
		return null
	if pw.has("ai_cond") and not ai_cond(pw.ai_cond, pi):
		return null
	return {target = null}


func ai_pick_attack(pi: int):
	var p := P(pi)
	var e := P(1 - pi)
	var atts: Array = p.board.filter(can_attack)
	if atts.is_empty():
		return null
	var targets := attack_targets(pi)
	var face_ok := false
	for t in targets:
		if t.is_hero:
			face_ok = true
	var lv := brain(pi)
	if lv == 0 and randf() < EASY_RANDOM_ATTACK:
		return {a = atts.pick_random(), t = targets.pick_random()}   # 簡單：有時候隨便打
	var total := 0
	for a in atts:
		total += a.atk
	if face_ok and total >= e.hero.hp:
		return {a = atts[0], t = e.hero}
	var best = null
	for a in atts:
		for t in targets:
			var s: float
			if t.is_hero:
				s = 2.0 + a.atk * 0.3
			else:
				var kills: bool = a.atk >= t.hp and not t.shield
				var dies: bool = t.atk >= a.hp and not a.shield
				if kills and not dies:
					s = 10.0 + mval(t) - a.atk * 0.1
				elif kills and dies:
					s = mval(t) - mval(a) + 3.0
				elif not dies:
					s = 2.5 if t.shield else 1.0
				else:
					s = -5.0 + (2.0 if t.shield else 0.0)
			if best == null or s > best.s:
				best = {a = a, t = t, s = s}
	return best


# ============================================================ 開局流程

## deck0／deck1：兩邊的牌組（留空就用電腦的預設牌組）。stake：連線對戰的押注；roll：系統原本開出的數字。
func new_game(hero_id: String, ai_hero: String = "", deck0: Array = [], deck1: Array = [], stake: int = 0, roll: int = 0, level: int = 1) -> void:
	if ai_hero == "":
		var others: Array = DB.HEROES.keys()
		others.erase(hero_id)
		ai_hero = others.pick_random()
	game_id += 1
	uid_seq = 0
	seen.clear()
	sel = {}
	press = {}
	busy = false
	log_count = -1
	over_shown = false
	last_snap_hash = 0
	peer_act_n = 0
	settled = false
	stake_paid = 0
	result_note = ""
	G = {active = -1, turn = 0, phase = "mulligan", over = "", log = [], history = [], hist_n = 0, first = randi() % 2, players = [],
		mull_done = [false, net_mode != "host"], mull_swap = [], stake = stake, roll = maxi(roll, stake),
		level = level if net_mode == "" else 1}
	G.players = [
		mk_player(0, hero_id, DB.deck_of(hero_id) if deck0.is_empty() else deck0),
		mk_player(1, ai_hero, DB.deck_of(ai_hero) if deck1.is_empty() else deck1)]
	if net_mode == "host":
		pay_stake(stake)
	var boss: bool = net_mode == "" and level == LV_BOSS
	if boss:   # 引趴斯波：電腦生命比較多、銅板永遠多一枚、起手多拿幾張
		P(1).hero.hp = BOSS_HP
		P(1).hero.max_hp = BOSS_HP
		P(1).max_coins = 1
	for pi in 2:
		var n := 3 if pi == G.first else 4
		if boss and pi == 1:
			n += BOSS_CARDS
		for i in n:
			P(pi).hand.append(P(pi).deck.pop_back())
	log_msg("%s 對上 %s" % [DB.HEROES[hero_id].name, DB.HEROES[ai_hero].name])
	log_msg("你是先手" if G.first == 0 else "對手先手，你多拿一張牌和紅包")
	start_layer.visible = false
	over_layer.visible = false
	hide_preview()
	clear(fx)
	render()
	show_mulligan()


func show_mulligan() -> void:
	clear_keep_bg(mull_layer)
	mull_set.clear()
	label(mull_layer, Rect2(0, 80, W, 60), "起手換牌", 46, PICK, true)
	var info := "你是先手。" if G.first == 0 else "你是後手：多拿一張牌，開打後還會拿到一個「紅包」。"
	label(mull_layer, Rect2(0, 146, W, 28), info + "點一下想換掉的牌，再按下開打。", 17, CREAM)
	if net_mode != "":
		var st: int = int(G.get("stake", 0))
		var line := "友誼賽：這一局沒有押注。"
		if st > 0:
			line = "本局押注 %d 金幣，雙方各付一份，贏家拿走 %d 金幣。" % [st, st * 2]
		if int(G.get("roll", 0)) > st:
			line += "（系統開出 %d，金幣不夠所以調低）" % int(G.roll)
		label(mull_layer, Rect2(0, 180, W, 28), line, 17, MONEY, true)
	else:
		var li := game_level()
		var note := "難度：%s　打贏可得 %d 金幣" % [LEVELS[li].name, LEVELS[li].win]
		if li == LV_BOSS:
			note += "　（電腦 %d 點生命、多 %d 張起手牌、多一枚銅板）" % [BOSS_HP, BOSS_CARDS]
		label(mull_layer, Rect2(0, 180, W, 28), note, 17, MONEY, true)
	var hand: Array = P(0).hand
	var k := 1.5
	var cw := CARD_SIZE.x * k
	var total := hand.size() * cw + (hand.size() - 1) * 34.0
	var x := (W - total) / 2
	for c in hand:
		var card := make_card(c.id, k)
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		mull_layer.add_child(card)
		card.position = Vector2(x, 220)
		var mark := label(card, Rect2(0, 0, cw, CARD_SIZE.y * k), "換掉", 40, Color("ff4d4d"), true)
		mark.add_theme_constant_override("outline_size", 12)
		mark.add_theme_color_override("font_outline_color", Color.WHITE)
		mark.visible = false
		card.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				if mull_set.has(c.uid):
					mull_set.erase(c.uid)
				else:
					mull_set[c.uid] = true
				mark.visible = mull_set.has(c.uid)
				card.modulate = Color(0.6, 0.6, 0.6) if mull_set.has(c.uid) else Color.WHITE)
		x += cw + 34.0
	mk_button(mull_layer, Rect2(W / 2 - 130, 520, 260, 64), "就這樣，開打！", 24, confirm_mulligan)
	mull_layer.visible = true


func clear_keep_bg(layer: Control) -> void:
	var kids := layer.get_children()
	for i in range(1, kids.size()):
		layer.remove_child(kids[i])
		kids[i].queue_free()


func do_mulligan(pi: int, swap: Dictionary) -> void:
	var p := P(pi)
	var out: Array = p.hand.filter(func(c): return swap.has(c.uid))
	if out.is_empty():
		return
	p.hand = p.hand.filter(func(c): return not swap.has(c.uid))
	var fresh: Array = []
	for i in out.size():
		fresh.append(p.deck.pop_back())
	p.deck.append_array(out)
	p.deck.shuffle()
	p.hand.append_array(fresh)
	log_msg("%s換了 %d 張牌" % [who(pi), out.size()])


func confirm_mulligan() -> void:
	if G.is_empty() or G.phase != "mulligan" or G.mull_done[0]:
		return
	mull_layer.visible = false
	G.mull_done[0] = true
	if net_mode == "guest":
		mull_sent = true
		net_send({t = "mull", swap = mull_set.keys()})
		render()
	elif G.mull_done[1]:
		begin_play()
	else:
		render()   # 連線：等對手也換完牌


func begin_play() -> void:
	if G.is_empty() or G.phase != "mulligan":
		return
	mull_layer.visible = false
	do_mulligan(0, mull_set)
	var other_swap: Dictionary = {}
	if net_mode == "host":
		for u in G.mull_swap:
			other_swap[int(u)] = true
	else:
		for c in P(1).hand:
			if brain(1) > 0 and DB.CARDS[c.id].cost >= 5:   # 簡單的電腦不換牌
				other_swap[c.uid] = true
	do_mulligan(1, other_swap)
	P(1 - G.first).hand.append({uid = next_uid(), id = "coin"})
	G.phase = "play"
	busy = true
	render()
	await start_turn(G.first)
	if G.first == 1 and G.over == "" and net_mode != "host":
		await ai_turn(1)
		if G.over == "":
			await end_turn(1)
		if G.over == "":
			await start_turn(0)
	busy = false
	render()


func show_game_over() -> void:
	await wait(0.9)
	var texts := {win = "你贏了！", lose = "你輸了…", draw = "平手"}
	var subs := {win = "對手的攤位被你掀了。", lose = "今天先收攤，明天再來。", draw = "兩邊同時倒下。"}
	if G.is_empty() or not texts.has(G.over):
		return
	clear_keep_bg(over_layer)
	var t := label(over_layer, Rect2(0, 200, W, 120), texts[G.over], 96, PICK if G.over == "win" else Color("c9c2dd"), true)
	t.add_theme_constant_override("outline_size", 20)
	t.add_theme_color_override("font_outline_color", Color("7a1d2a"))
	label(over_layer, Rect2(0, 330, W, 34), "%s（共 %d 回合）" % [subs[G.over], int((G.turn + 1) / 2.0)], 20, CREAM)
	if result_note != "":
		label(over_layer, Rect2(0, 374, W, 36), result_note, 25, MONEY, true)
		label(over_layer, Rect2(0, 410, W, 26), "現在有 %s 金幣" % money(prof.coins), 16, CREAM)
	if net_mode == "":
		mk_button(over_layer, Rect2(W / 2 - 250, 456, 240, 64), "再來一局", 24, start_solo)
		style_button(mk_button(over_layer, Rect2(W / 2 + 10, 456, 240, 64), "回主選單", 24, show_start), Color("c9c2dd"))
	else:
		mk_button(over_layer, Rect2(W / 2 - 120, 456, 240, 64), "回主選單", 24, show_start)
	over_layer.visible = true


# ============================================================ 繪製

func idle() -> bool:
	return not G.is_empty() and G.phase == "play" and G.active == 0 and not busy and G.over == ""


func is_target(uid: int) -> bool:
	var t = sel.get("targets")
	return t != null and t.has(uid)


func card_text(d: Dictionary) -> String:
	var names: Array = []
	for k in d.get("kw", []):
		names.append(DB.KW[k].name)
	var parts: Array = []
	if not names.is_empty():
		parts.append("、".join(names))
	if d.has("text"):
		parts.append(d.text)
	return "\n".join(parts)


## 卡面說明的字級：放不進說明欄（108×49）就一級一級縮小，最小到 7。
func card_text_size(text: String, k: float) -> int:
	var key := "%s|%.3f" % [text, k]
	if text_size_cache.has(key):
		return text_size_cache[key]
	var fs := roundi(11 * k)
	var lowest := mini(fs, roundi(7 * k))
	while fs > lowest and font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, 108 * k, fs).y > 49 * k:
		fs -= 1
	text_size_cache[key] = fs
	return fs


func tips_for(d: Dictionary) -> Array:
	var out: Array = []
	for k in d.get("kw", []):
		out.append(DB.KW[k])
	for k in ["battlecry", "deathrattle", "end_turn", "spell_power"]:
		if d.has(k):
			out.append(DB.KW[k])
	if DB.has_freeze(d):
		out.append(DB.KW.freeze)
	for k in DB.KW:   # 文字裡提到的關鍵字（例如「獲得【鍋蓋】」）也要解釋
		if str(d.get("text", "")).contains("【%s】" % DB.KW[k].name) and not out.has(DB.KW[k]):
			out.append(DB.KW[k])
	return out


func make_card(id: String, k: float = 1.0, glow: Color = NO_COLOR) -> Control:
	var d: Dictionary = DB.CARDS[id]
	var c := Control.new()
	c.size = CARD_SIZE * k
	c.custom_minimum_size = CARD_SIZE * k
	c.pivot_offset = CARD_SIZE * k / 2
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var spell: bool = d.type == "spell"
	var body_style := sb(PAPER, INK, roundi(3 * k), roundi(12 * k), Color(0, 0, 0, 0.45), 6)
	if glow.a > 0.0:
		body_style = sb(PAPER, INK, roundi(3 * k), roundi(12 * k), glow, 14)
	panel(c, Rect2(Vector2.ZERO, CARD_SIZE * k), body_style)
	var cls_col := Color(DB.CLS_COLOR[d.get("cls", "neutral")])
	panel(c, Rect2(9 * k, 17 * k, 106 * k, 68 * k), sb(cls_col, INK, roundi(2 * k), roundi((34 if spell else 8) * k)))
	art_node(c, Rect2(30 * k, 19 * k, 64 * k, 64 * k), id, d.art, roundi(36 * k))
	label(c, Rect2(0, 85 * k, 124 * k, 20 * k), d.name, roundi(14 * k), INK, true)
	var body_text := card_text(d)
	wrap_label(c, Rect2(8 * k, 104 * k, 108 * k, 49 * k), body_text, card_text_size(body_text, k), INK)
	badge(c, Vector2(9, 9) * k, 17 * k, str(d.cost), COIN, Color.WHITE, roundi(19 * k))
	if d.has("rar"):
		gem(c, Vector2(113, 10) * k, 6.5 * k, d.rar)
	if spell:
		panel(c, Rect2(40 * k, 156 * k, 44 * k, 16 * k), sb(Color("6b4fa3"), INK, maxi(1, roundi(1.5 * k)), roundi(8 * k)))
		label(c, Rect2(40 * k, 155 * k, 44 * k, 17 * k), "法術", roundi(10 * k), Color.WHITE, true)
	else:
		badge(c, Vector2(11, 165) * k, 15 * k, str(d.atk), ATK_C, Color.WHITE, roundi(18 * k), false)
		badge(c, Vector2(113, 165) * k, 15 * k, str(d.hp), HP_C, Color.WHITE, roundi(18 * k))
	return c


## 場上的手下：頭像式（像素圖 + 攻擊／生命），完整卡面用滑鼠移上去看。
func make_minion(m: Dictionary) -> Control:
	var d: Dictionary = DB.CARDS[m.id]
	var c := Control.new()
	c.size = MINION_SIZE
	c.pivot_offset = MINION_SIZE / 2
	var glow := Color(0, 0, 0, 0.45)
	var gs := 5
	if is_target(m.uid):
		glow = PICK
		gs = 16
	elif sel.get("type", "") == "minion" and sel.uid == m.uid:
		glow = Color.WHITE
		gs = 16
	elif idle() and m.owner == 0 and can_attack(m):
		glow = GREEN
		gs = 13
	var cls_col := Color(DB.CLS_COLOR[d.get("cls", "neutral")]).lerp(PAPER, 0.3)
	if m.taunt:
		# 擋路：外面多一圈方正的鐵框
		panel(c, Rect2(-4, -6, 112, 112), sb(Color("8d99ae"), INK, 3, 10, glow, gs))
		panel(c, Rect2(-1, -3, 106, 106), sb(Color("6b7488"), NO_COLOR, 0, 8))
		panel(c, Rect2(4, 2, 96, 96), sb(cls_col, INK, 3, 14))
	else:
		panel(c, Rect2(2, 0, 100, 100), sb(cls_col, INK, 3, 22, glow, gs))
	art_node(c, Rect2(4, 2, 96, 96), m.id, d.art, 56)
	var icons: Array[String] = []
	if d.has("deathrattle"):
		icons.append("skull")
	if d.has("end_turn"):
		icons.append("hourglass")
	if d.has("spell_power"):
		icons.append("spark")
	for i in icons.size():
		pix_icon(c, Vector2(88 - i * 20.0, -10), icons[i], 2.0)
	if m.sick:
		pix_icon(c, Vector2(-8, -12), "sleep", 3.0)
	if m.shield:
		panel(c, Rect2(-8, -10, 120, 120), sb(Color(1.0, 0.85, 0.3, 0.2), Color("ffe08a"), 3, 60))
	if is_frozen(m):
		panel(c, Rect2(2, 0, 100, 100), sb(Color(0.56, 0.83, 1.0, 0.42), Color("d6f1ff"), 3, 14 if m.taunt else 22))
		pix_icon(c, Vector2(38, -16), "snow", 3.0)
	var atk_col := Color.WHITE
	if m.atk > d.atk:
		atk_col = Color("9dff9d")
	elif m.atk < d.atk:
		atk_col = Color("ffb0b0")
	var hp_col := Color.WHITE
	if m.hp < m.max_hp:
		hp_col = Color("ffe14d")
	elif m.max_hp > d.hp:
		hp_col = Color("9dff9d")
	badge(c, Vector2(12, 96), 17, str(m.atk), ATK_C, atk_col, 20, false)
	badge(c, Vector2(92, 96), 17, str(maxi(m.hp, 0)), HP_C, hp_col, 20)
	return c


## 用程式畫的小像素圖示（見 ICONS），px 是每一格的大小。
func pix_icon(parent: Node, pos: Vector2, icon: String, px: float) -> Control:
	var grid: Array = ICONS[icon]
	var c := plain(parent, Rect2(pos, Vector2(9, 9) * px))
	c.draw.connect(func() -> void:
		for y in grid.size():
			var line: String = grid[y]
			for x in line.length():
				var ch := line[x]
				if ch != ".":
					c.draw_rect(Rect2(x * px, y * px, px, px), Color(ICON_COLORS[ch])))
	return c


func pop_in(c: Control) -> void:
	if speed <= 0.0:
		return
	c.scale = Vector2(0.3, 0.3)
	create_tween().tween_property(c, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func shake(c: Control) -> void:
	if speed <= 0.0:
		return
	var x := c.position.x
	var tw := create_tween()
	tw.tween_property(c, "position:x", x - 6, 0.05)
	tw.tween_property(c, "position:x", x + 6, 0.08)
	tw.tween_property(c, "position:x", x, 0.05)


func render() -> void:
	if G.is_empty() or fast_sim or dry:
		return
	nodes.clear()
	power_node = null
	for pi in 2:
		render_hero(pi)
		render_info(pi)
		render_deck(pi)
		render_row(pi)
	render_hand()
	render_enemy_hand()
	if log_count != G.hist_n:
		log_count = G.hist_n
		render_history()
	turn_lbl.text = "第 %d 回合" % maxi(1, int((G.turn + 1) / 2.0))
	var mine := idle()
	end_btn.disabled = not mine
	end_btn.text = "結束回合" if (mine or G.active == 0) else "對手回合"
	style_button(end_btn, Color("69d86f") if (mine and not has_moves()) else COIN)
	if G.phase == "mulligan" and G.mull_done[0]:
		board_tip.text = "等待對手換牌…"
		board_tip.visible = true
	else:
		board_tip.text = "▼ 點一下場地，把牌打出去"
		board_tip.visible = sel.get("type", "") == "card" and sel.get("targets") == null
	arrow.queue_redraw()
	snap_dirty = true


func has_moves() -> bool:
	var p := P(0)
	for c in p.hand:
		if why_unplayable(0, c.uid) == "":
			return true
	for m in p.board:
		if can_attack(m):
			return true
	return power_ready(0)


func render_row(pi: int) -> void:
	var row: Control = rows[pi]
	clear(row)
	var b: Array = P(pi).board
	var total := b.size() * MINION_SIZE.x + maxi(0, b.size() - 1) * 10.0
	var x := (BOARD_RECT.size.x - total) / 2
	for m in b:
		var c := make_minion(m)
		row.add_child(c)
		c.position = Vector2(x, 22)
		if sel.get("type", "") == "minion" and sel.uid == m.uid:
			c.position.y -= 8
		nodes[m.uid] = c
		c.gui_input.connect(_on_char_input.bind(m.uid))
		c.mouse_entered.connect(_on_minion_hover.bind(m.uid, m.id))
		c.mouse_exited.connect(hide_preview)
		if not seen.has(m.uid):
			seen[m.uid] = true
			pop_in(c)
		elif Time.get_ticks_msec() - m.hit_at < 350:
			shake(c)
		x += MINION_SIZE.x + 10.0


## 英雄列：名字（左）、頭像（正中間）、英雄能力（右）。
func render_hero(pi: int) -> void:
	var box: Control = hero_boxes[pi]
	clear(box)
	var p := P(pi)
	var h: Dictionary = DB.HEROES[p.hero_id]
	var pw: Dictionary = h.power
	var name_lbl := label(box, Rect2(0, 40, 176, 28), h.name, 17, CREAM, true, HORIZONTAL_ALIGNMENT_RIGHT)
	name_lbl.add_theme_constant_override("outline_size", 6)
	name_lbl.add_theme_color_override("font_outline_color", Color("160f30"))
	# 頭像
	var port := plain(box, Rect2(186, 0, HERO_SIZE, HERO_SIZE), Control.MOUSE_FILTER_STOP)
	var glow := Color(GOLD, 0.7)
	var gs := 4
	if is_target(p.hero.uid):
		glow = PICK
		gs = 18
	panel(port, Rect2(0, 0, HERO_SIZE, HERO_SIZE), sb(Color(DB.CLS_COLOR[p.hero_id]), INK, 4, 22, glow, gs))
	art_node(port, Rect2(6, 6, 96, 96), "hero_" + p.hero_id, h.art, 60)
	var cold := is_frozen(p.hero)
	if cold:
		panel(port, Rect2(0, 0, HERO_SIZE, HERO_SIZE), sb(Color(0.56, 0.83, 1.0, 0.42), Color("d6f1ff"), 4, 22))
		pix_icon(port, Vector2(40, -18), "snow", 3.0)
	badge(port, Vector2(98, 98), 20, str(p.hero.hp), HP_C, Color("ffe14d") if p.hero.hp < p.hero.max_hp else Color.WHITE, 22)
	nodes[p.hero.uid] = port
	port.gui_input.connect(_on_char_input.bind(p.hero.uid))
	if Time.get_ticks_msec() - p.hero.hit_at < 350:
		shake(port)
	# 英雄能力
	var pbox := plain(box, Rect2(306, 16, 76, 76), Control.MOUSE_FILTER_STOP)
	var usable: bool = pi == 0 and idle() and power_ready(pi)
	var pglow := Color(0, 0, 0, 0.45)
	var pgs := 4
	if pi == 0 and sel.get("type", "") == "power":
		pglow = Color.WHITE
		pgs = 14
	elif usable:
		pglow = GREEN
		pgs = 12
	var off: bool = p.power_used or cold
	panel(pbox, Rect2(0, 0, 76, 76), sb(Color("3a2a6b") if not off else Color("2a2538"), GOLD if not off else Color("5a5470"), 3, 38, pglow, pgs))
	var picon := art_node(pbox, Rect2(6, 6, 64, 64), pw.get("img", ""), pw.art, 34)
	if off:
		picon.modulate = Color(1, 1, 1, 0.35)
	badge(pbox, Vector2(38, 2), 12, str(pw.cost), COIN, Color.WHITE, 14)
	var pnote := ""
	if cold:
		pnote = "\n被凍結了，這回合不能用。"
	elif p.power_used:
		pnote = "\n這回合已經用過了。"
	pbox.mouse_entered.connect(show_tip.bind(pbox, "%s（%d 銅板）" % [pw.name, pw.cost], pw.text + pnote))
	pbox.mouse_exited.connect(hide_preview)
	if pi == 0:
		power_node = pbox
		pbox.gui_input.connect(_on_power_input)


func render_info(pi: int) -> void:
	var box: Control = info_boxes[pi]
	clear(box)
	var p := P(pi)
	label(box, Rect2(14, 6, 110, 24), "銅板 %d / %d" % [p.coins, p.max_coins], 17, PICK, true, HORIZONTAL_ALIGNMENT_LEFT)
	for i in maxi(MAX_COINS, p.coins):
		var col := Color(0, 0, 0, 0.35)
		var border := Color(1, 1, 1, 0.15)
		if i < p.coins:
			col = COIN
			border = INK
		elif i < p.max_coins:
			col = Color("6b5a2a")
			border = INK
		panel(box, Rect2(14 + i * 26.0, 32, 20, 20), sb(col, border, 2, 10))


func card_back(parent: Node, pos: Vector2) -> Control:
	var b := plain(parent, Rect2(pos, Vector2(58, 84)))
	b.pivot_offset = Vector2(29, 42)
	panel(b, Rect2(0, 0, 58, 84), sb(Color("b3261e"), INK, 3, 8, Color(0, 0, 0, 0.4), 3))
	var inner := sb(NO_COLOR, Color(GOLD, 0.8), 2, 5)
	inner.draw_center = false
	panel(b, Rect2(6, 6, 46, 72), inner)
	label(b, Rect2(0, 20, 58, 44), "憨", 22, GOLD, true)
	return b


func render_deck(pi: int) -> void:
	var box: Control = deck_boxes[pi]
	clear(box)
	var p := P(pi)
	var n: int = p.deck.size()
	if n > 0:
		for i in mini(3, int(ceil(n / 10.0))):
			card_back(box, Vector2(14 - i * 3.0, 6 - i * 2.0))
	else:
		var empty := sb(NO_COLOR, Color(1, 1, 1, 0.25), 2, 8)
		empty.draw_center = false
		panel(box, Rect2(14, 6, 58, 84), empty)
	label(box, Rect2(82, 8, 80, 20), "牌庫", 13, Color(CREAM, 0.8), false, HORIZONTAL_ALIGNMENT_LEFT)
	label(box, Rect2(82, 26, 80, 36), str(n), 28, CREAM, true, HORIZONTAL_ALIGNMENT_LEFT)
	label(box, Rect2(82, 64, 84, 20), "手牌 %d 張" % p.hand.size(), 12, Color(CREAM, 0.7), false, HORIZONTAL_ALIGNMENT_LEFT)


## 左側小圖示列：最近 5 個動作，最新的在最上面。
func render_history() -> void:
	clear(history_box)
	var items: Array = G.history.slice(maxi(0, G.history.size() - 5))
	items.reverse()
	for i in items.size():
		var h: Dictionary = items[i]
		var tile := plain(history_box, Rect2(0, i * 67.0, 64, 64), Control.MOUSE_FILTER_STOP)
		panel(tile, Rect2(0, 0, 64, 64), sb(Color(h.bg), Color("69d86f") if h.pi == 0 else Color("ff6b6b"), 3, 10))
		art_node(tile, Rect2(0, 0, 64, 64), h.img, "?", 30)
		if h.has("img2"):
			panel(tile, Rect2(33, 33, 34, 34), sb(Color("2a2438"), INK, 2, 8))
			art_node(tile, Rect2(34, 34, 32, 32), h.img2, "", 14)
			badge(tile, Vector2(11, 53), 10, "攻", HP_C, Color.WHITE, 11)
		tile.modulate.a = 1.0 - i * 0.1
		tile.mouse_entered.connect(_on_history_hover.bind(h, tile))
		tile.gui_input.connect(func(ev: InputEvent) -> void:
			if touch_mode and ev is InputEventMouseButton and ev.pressed:
				_on_history_hover(h, tile))
		tile.mouse_exited.connect(hide_preview)


func _on_history_hover(h: Dictionary, tile: Control) -> void:
	if not is_instance_valid(tile):
		return
	var who_s := who(h.pi)
	var body := ""
	if not h.tgt.is_empty():
		body = "目標：" + (("你的英雄" if h.tgt.owner == 0 else "對手的英雄") if h.tgt.hero else "【%s】" % h.tgt.name)
	match h.kind:
		"play":
			show_preview(h.card, tile, "side", NO_COLOR, who_s + "打出" + ("　" + body if body != "" else ""))
		"attack":
			show_tip(tile, "%s的【%s】攻擊" % [who_s, h.name], body)
		_:
			show_tip(tile, "%s使用【%s】" % [who_s, h.name], str(h.get("text", "")) + ("\n" + body if body != "" else ""))


func add_history(entry: Dictionary) -> void:
	G.history.append(entry)
	G.hist_n += 1


func target_desc(t) -> Dictionary:
	if t == null:
		return {}
	return {hero = t.is_hero, owner = t.owner, name = "" if t.is_hero else DB.CARDS[t.id].name}


func char_name(t) -> String:
	if t == null:
		return ""
	if t.is_hero:
		return "你的英雄" if t.owner == 0 else "對手的英雄"
	return "【%s】" % DB.CARDS[t.id].name


func char_img(t) -> String:
	return ("hero_" + P(t.owner).hero_id) if t.is_hero else t.id


## 玩家手牌：扇形排在最底下、只露出上半截；滑鼠移上去會升起放大。
func render_hand() -> void:
	clear(hand_box)
	if G.phase == "mulligan":
		return
	var hand: Array = P(0).hand
	var n := hand.size()
	var step := 100.0
	if n > 1:
		step = minf(step, (HAND_RECT.size.x - CARD_SIZE.x) / (n - 1))
	var spread := minf(4.5, 28.0 / maxf(1.0, n - 1.0))
	var can_act := idle()
	for i in n:
		var c = hand[i]
		var off := i - (n - 1) / 2.0
		var slot := plain(hand_box, Rect2(W / 2 - CARD_SIZE.x / 2 + off * step, HAND_RECT.position.y, CARD_SIZE.x, HAND_RECT.size.y), Control.MOUSE_FILTER_STOP)
		var picked: bool = sel.get("type", "") in ["card", "drag"] and sel.uid == c.uid
		var glow := NO_COLOR
		if picked:
			glow = Color.WHITE
		elif can_act and why_unplayable(0, c.uid) == "":
			glow = GREEN
		var card := make_card(c.id, 1.0, glow)
		slot.add_child(card)
		if picked:
			card.position = Vector2(0, -70)
			slot.z_index = 4
		else:
			card.position = Vector2(0, 6 + off * off * 1.5)
			card.rotation_degrees = off * spread
		nodes[c.uid] = card
		slot.gui_input.connect(_on_hand_input.bind(c.uid))
		slot.mouse_entered.connect(_on_hand_hover.bind(c.uid, c.id, slot, card, glow))
		slot.mouse_exited.connect(_on_hand_exit.bind(c.uid, slot, card))
		if not seen.has(c.uid):
			seen[c.uid] = true
			pop_in(card)


func render_enemy_hand() -> void:
	clear(enemy_hand_box)
	var n: int = P(1).hand.size()
	var step := 40.0
	if n > 1:
		step = minf(step, 400.0 / (n - 1))
	for i in n:
		var off := i - (n - 1) / 2.0
		var b := card_back(enemy_hand_box, Vector2(300 - 29 + off * step, -absf(off) * absf(off) * 1.2))
		b.rotation_degrees = -off * 3.0


# ============================================================ 特效

func float_text(uid: int, text: String, color: Color) -> void:
	if dry:
		return
	net_fx({k = "float", u = uid, s = text, c = color.to_html()})
	if speed <= 0.0 or not nodes.has(uid):
		return
	var n: Control = nodes[uid]
	if not is_instance_valid(n):
		return
	var c := n.global_position - stage.global_position + n.size / 2
	var l := label(fx, Rect2(c.x - 110 + randf_range(-14, 14), c.y - 30 + randf_range(-8, 8), 220, 52), text, 34 if text.length() <= 4 else 22, color, true)
	l.add_theme_constant_override("outline_size", 10)
	l.add_theme_color_override("font_outline_color", Color("1a1020"))
	var tw := create_tween()
	tw.tween_property(l, "position:y", l.position.y - 46, 0.9).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.9).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(l.queue_free)


func lunge(a_uid: int, t_uid: int) -> void:
	net_fx({k = "lunge", a = a_uid, b = t_uid})
	if speed <= 0.0 or not nodes.has(a_uid) or not nodes.has(t_uid):
		return
	var a: Control = nodes[a_uid]
	var t: Control = nodes[t_uid]
	if not is_instance_valid(a) or not is_instance_valid(t):
		return
	a.z_index = 20
	var delta := (t.global_position + t.size / 2 - a.global_position - a.size / 2) * 0.8
	create_tween().tween_property(a, "position", a.position + delta, 0.2 * speed).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await wait(0.21)


func banner(text: String) -> void:
	if speed <= 0.0:
		return
	banner_lbl.text = text
	banner_lbl.modulate.a = 0.0
	banner_lbl.visible = true
	var tw := create_tween()
	tw.tween_property(banner_lbl, "modulate:a", 1.0, 0.2)
	tw.tween_interval(0.45)
	tw.tween_property(banner_lbl, "modulate:a", 0.0, 0.25)
	await wait(0.95)
	banner_lbl.visible = false


func reveal(id: String) -> void:
	if speed <= 0.0:
		return
	clear(reveal_box)
	panel(reveal_box, Rect2(-8, -36, 202, 312), sb(Color(0.08, 0.06, 0.16, 0.96), GOLD, 2, 12))
	label(reveal_box, Rect2(0, -32, 186, 24), "對手打出", 15, PICK, true)
	reveal_box.add_child(make_card(id, 1.5))
	reveal_box.visible = true
	await wait(1.0)
	reveal_box.visible = false


func hint(text: String) -> void:
	if speed <= 0.0:
		return
	hint_lbl.text = text
	hint_lbl.visible = true
	hint_lbl.modulate.a = 1.0
	if hint_tween != null:
		hint_tween.kill()
	hint_tween = create_tween()
	hint_tween.tween_interval(1.2)
	hint_tween.tween_property(hint_lbl, "modulate:a", 0.0, 0.4)


## 放大卡面。mode = "hand"：貼齊畫面底部、蓋在手牌上；"side"：放在來源旁邊。
func show_preview(id: String, src: Control, mode: String = "side", glow: Color = NO_COLOR, header: String = "") -> void:
	if press.get("on", false):
		return
	clear(preview)
	var k := 2.0 if touch_mode else 1.5   # 手機螢幕小，放大一點
	var f := k / 1.5
	var cs := CARD_SIZE * k
	preview.add_child(make_card(id, k, glow))
	if header != "":
		var hl := label(preview, Rect2(-20, -34, cs.x + 40, 26), header, 14, PICK, true)
		hl.add_theme_stylebox_override("normal", sb(Color(0.08, 0.06, 0.16, 0.96), GOLD, 2, 10))
	var total_w := cs.x
	var tips := tips_for(DB.CARDS[id])
	if not tips.is_empty():
		var tp := panel(preview, Rect2(cs.x + 10, 0, 196 * f, 10), sb(Color(0.08, 0.06, 0.16, 0.96), GOLD, 2, 10))
		var y := 8.0
		for t in tips:
			label(tp, Rect2(12, y, 172 * f, 22 * f), t.name, roundi(15 * f), PICK, true, HORIZONTAL_ALIGNMENT_LEFT)
			wrap_label(tp, Rect2(12, y + 22 * f, 172 * f, 38 * f), t.tip, roundi(13 * f), CREAM, HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_TOP)
			y += 66.0 * f
		tp.size.y = y + 2
		total_w += 196 * f + 10
	var sp := src.global_position - stage.global_position
	var pos: Vector2
	if mode == "hand":
		# 觸控時放在手牌上方，才不會被手指擋住
		pos = Vector2(sp.x + src.size.x / 2 - cs.x / 2, (HAND_RECT.position.y - cs.y - 8) if touch_mode else (H - cs.y - 12))
	else:
		pos = Vector2(sp.x + src.size.x + 16, sp.y + src.size.y / 2 - cs.y / 2)
		if pos.x + total_w > W - 6:
			pos.x = sp.x - 16 - total_w
	pos.x = clampf(pos.x, 6, W - total_w - 6)
	pos.y = clampf(pos.y, 40.0 if header != "" else 6.0, H - cs.y - 6)
	preview.position = pos
	preview.visible = true


## 小說明框（英雄能力、沒有卡面的紀錄）。
func show_tip(src: Control, title: String, body: String) -> void:
	if press.get("on", false) or not is_instance_valid(src):
		return
	clear(preview)
	var tp := panel(preview, Rect2(0, 0, 236, 96), sb(Color(0.08, 0.06, 0.16, 0.96), GOLD, 2, 10))
	label(tp, Rect2(12, 8, 212, 22), title, 15, PICK, true, HORIZONTAL_ALIGNMENT_LEFT)
	wrap_label(tp, Rect2(12, 34, 212, 54), body, 13, CREAM, HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_TOP)
	var sp := src.global_position - stage.global_position
	var pos := Vector2(sp.x + src.size.x + 12, sp.y + src.size.y / 2 - 48)
	if pos.x + 236 > W - 6:
		pos.x = sp.x - 248
	pos.y = clampf(pos.y, 6, H - 102)
	preview.position = pos
	preview.visible = true


func hide_preview() -> void:
	if preview != null:
		preview.visible = false


func _draw_arrow() -> void:
	if sel.get("targets") == null or sel.get("type", "") == "drag":
		return
	var src = power_node if sel.type == "power" else nodes.get(sel.uid)
	if src == null or not is_instance_valid(src):
		return
	var a: Vector2 = src.global_position - stage.global_position + src.size / 2
	var b: Vector2 = (mouse_pos - stage.global_position)
	if a.distance_to(b) < 30:
		return
	var c := (a + b) / 2 + Vector2(0, -70)
	var pts := PackedVector2Array()
	for i in 25:
		var t := i / 24.0
		pts.append(a.lerp(c, t).lerp(c.lerp(b, t), t))
	var dir := (pts[24] - pts[22]).normalized()
	var nrm := Vector2(-dir.y, dir.x)
	pts[24] = b - dir * 16
	var col := Color("ff5a5a")
	arrow.draw_polyline(pts, Color("3a0b12"), 12.0, true)
	arrow.draw_polyline(pts, col, 7.0, true)
	arrow.draw_colored_polygon(PackedVector2Array([b + dir * 6, b - dir * 22 + nrm * 15, b - dir * 22 - nrm * 15]), col)


# ============================================================ 玩家操作

func act(fn: Callable) -> void:
	if busy:
		return
	busy = true
	sel = {}
	hide_preview()
	render()
	await fn.call()
	busy = false
	render()


func cancel_sel() -> void:
	press = {}
	if not sel.is_empty():
		sel = {}
	render()


## 玩家的動作統一從這裡送出：單人／房主直接執行，訪客則傳給房主。
func do_action(k: String, u: int = 0, target = null) -> void:
	if net_mode == "guest":
		if busy:
			return
		sel = {}
		busy = true
		pending_ms = Time.get_ticks_msec()
		act_seq += 1
		pending_act = {t = "act", n = act_seq, k = k, u = u, x = (target.uid if target != null else 0)}
		hide_preview()
		render()
		net_send(pending_act.duplicate())
		return
	match k:
		"play":
			act(play_card.bind(0, u, target))
		"attack":
			var m = find_char(u)
			if m != null:
				act(attack.bind(m, target))
		"power":
			act(use_power.bind(0, target))
		"end":
			act(end_turn_flow)


func exec_sel(t) -> void:
	var s := sel
	sel = {}
	match s.type:
		"card":
			do_action("play", s.uid, t)
		"minion":
			do_action("attack", s.uid, t)
		"power":
			do_action("power", 0, t)


func _on_end_pressed() -> void:
	if idle():
		do_action("end")


func _on_char_input(ev: InputEvent, uid: int) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		click_char.call_deferred(uid)
		if touch_mode:
			hold_start(uid)


func _on_power_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		click_power.call_deferred()


func _on_hand_input(ev: InputEvent, uid: int) -> void:
	if not (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT):
		return
	if idle():
		press = {uid = uid, pos = mouse_pos, on = false, off = Vector2.ZERO}
	if touch_mode:
		touch_peek(uid)


func _on_hand_hover(uid: int, id: String, slot: Control, card: Control, glow: Color) -> void:
	if press.get("on", false) or not is_instance_valid(card):
		return
	if not (sel.get("type", "") == "card" and sel.uid == uid):
		card.modulate.a = 0.0   # 放大的那張取代它，看起來像整張升起來
	show_preview(id, slot, "hand", glow)


func _on_hand_exit(_uid: int, _slot: Control, card: Control) -> void:
	if press.get("on", false) or not is_instance_valid(card):
		return
	card.modulate.a = 1.0
	hide_preview()


func _on_minion_hover(uid: int, id: String) -> void:
	if touch_mode:
		return   # 觸控沒有「滑過」，改成按住不放看卡面
	if nodes.has(uid) and is_instance_valid(nodes[uid]):
		show_preview(id, nodes[uid], "side", NO_COLOR, frozen_note(find_char(uid)))


func frozen_note(t) -> String:
	return "凍結中：輪到它時不能攻擊" if is_frozen(t) else ""


## 觸控：按住場上的手下不放，顯示完整卡面。
func hold_start(uid: int) -> void:
	hold_token += 1
	var tok := hold_token
	var pos := mouse_pos
	await get_tree().create_timer(0.4).timeout
	if tok != hold_token or mouse_pos.distance_to(pos) > 16 or G.is_empty():
		return
	var t = find_char(uid)
	if t == null or t.is_hero or not nodes.has(uid) or not is_instance_valid(nodes[uid]):
		return
	hold_shown = true
	show_preview(t.id, nodes[uid], "side", NO_COLOR, frozen_note(t))


## 觸控：手指按在手牌上時，在手牌上方顯示放大的卡面。
func touch_peek(uid: int) -> void:
	var c = hand_card(0, uid)
	var card = nodes.get(uid)
	if c == null or card == null or not is_instance_valid(card):
		return
	_on_hand_hover(uid, c.id, card.get_parent(), card, NO_COLOR)


func click_char(uid: int) -> void:
	if not idle():
		return
	var t = find_char(uid)
	if t == null:
		return
	if not sel.is_empty():
		if sel.get("targets") != null:
			if sel.targets.has(uid):
				exec_sel(t)
				return
			if sel.type == "minion" and t.owner == 1:
				hint("必須先攻擊有「擋路」的手下！")
				return
		elif sel.type == "card" and not t.is_hero:
			exec_sel(null)
			return
	if not t.is_hero and t.owner == 0:
		if sel.get("type", "") == "minion" and sel.uid == uid:
			sel = {}
		elif can_attack(t):
			sel = {type = "minion", uid = uid, targets = uids(attack_targets(0))}
		else:
			sel = {}
			if is_frozen(t):
				hint("這個手下被凍結了，這回合不能攻擊")
			elif t.sick:
				hint("剛上場的手下要等下一回合才能攻擊")
			elif t.atk <= 0:
				hint("攻擊力是 0，沒辦法攻擊")
			else:
				hint("這個手下這回合已經攻擊過了")
		render()
		return
	if not sel.is_empty():
		sel = {}
		render()


func click_hand(uid: int) -> void:
	if not idle():
		return
	if sel.get("type", "") == "card" and sel.uid == uid:
		sel = {}
		render()
		return
	var why := why_unplayable(0, uid)
	if why != "":
		sel = {}
		render()
		hint(why)
		return
	var d: Dictionary = DB.CARDS[hand_card(0, uid).id]
	var targets = null
	if d.has("target"):
		var v := valid_targets(0, d.target)
		if not v.is_empty():
			targets = uids(v)
	sel = {type = "card", uid = uid, targets = targets}
	render()


func click_power() -> void:
	if not idle():
		return
	var p := P(0)
	var pw: Dictionary = DB.HEROES[p.hero_id].power
	if p.power_used:
		hint("這回合已經用過英雄能力了")
		return
	if is_frozen(p.hero):
		hint("被凍結了，這回合不能用攤販能力")
		return
	if p.coins < pw.cost:
		hint("銅板不夠！")
		return
	if pw.has("target"):
		if sel.get("type", "") == "power":
			sel = {}
		else:
			var pts := uids(valid_targets(0, pw.target))
			if pts.is_empty():
				hint("沒有可以指定的目標")
				return
			sel = {type = "power", uid = 0, targets = pts}
		render()
		return
	if pw.eff.op == "summon" and p.board.size() >= MAX_BOARD:
		hint("場上已經滿了！")
		return
	do_action("power", 0, null)


func char_under_mouse(cands: Array) -> int:
	var mp := mouse_pos
	for uid in cands:
		if nodes.has(uid) and is_instance_valid(nodes[uid]):
			var n: Control = nodes[uid]
			if Rect2(n.global_position, n.size).has_point(mp):
				return uid
	return 0


func drag_move() -> void:
	var mp := mouse_pos
	if not press.on:
		if mp.distance_to(press.pos) < 12:
			return
		if not idle():
			press = {}
			return
		var why := why_unplayable(0, press.uid)
		if why != "":
			press = {}
			hint(why)
			return
		var d: Dictionary = DB.CARDS[hand_card(0, press.uid).id]
		var targets = null
		if d.has("target"):
			var v := valid_targets(0, d.target)
			if not v.is_empty():
				targets = uids(v)
		press.on = true
		hide_preview()
		sel = {type = "drag", uid = press.uid, targets = targets}
		render()
		var fresh: Control = nodes[press.uid]
		fresh.position = Vector2.ZERO
		fresh.rotation = 0.0
		fresh.get_parent().z_index = 50
		press.off = fresh.global_position - press.pos
	var card = nodes.get(press.uid)
	if card != null and is_instance_valid(card):
		card.global_position = mp + press.off


func drop_card(uid: int) -> void:
	sel = {}
	var c = hand_card(0, uid)
	if not idle() or c == null:
		render()
		return
	var d: Dictionary = DB.CARDS[c.id]
	var on_board: bool = (mouse_pos - stage.global_position).y < HAND_RECT.position.y - 6
	var targets: Array = []
	if d.has("target"):
		targets = uids(valid_targets(0, d.target))
	if not targets.is_empty():
		# 法術：直接拖到目標上。有登場目標的手下：先拖上場，再點目標（避免誤傷自己人）。
		var t_uid := char_under_mouse(targets) if d.type == "spell" else 0
		if t_uid != 0:
			do_action("play", uid, find_char(t_uid))
		elif d.type == "minion" and on_board:
			sel = {type = "card", uid = uid, targets = targets}
			render()
			hint("選擇【登場】的目標")
		else:
			render()
		return
	if on_board:
		do_action("play", uid, null)
	else:
		render()


func _input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch:
		touch_mode = true
	if debug_input and (ev is InputEventScreenTouch or ev is InputEventMouseButton):
		print("INPUT ", ev.as_text(), " @", ev.position, " device=", ev.device)
	if ev is InputEventMouse:
		mouse_pos = ev.position
	if G.is_empty():
		if touch_mode and ev is InputEventMouseButton and not ev.pressed:
			hide_preview()   # 選單裡：手指放開就收起放大的卡面
		return
	if ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
		cancel_sel()
	elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
		cancel_sel()
	elif ev is InputEventMouseMotion and not press.is_empty():
		drag_move()
	elif ev is InputEventMouseButton and not ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		hold_token += 1
		var was_hold := hold_shown
		hold_shown = false
		if not press.is_empty():
			var p := press
			press = {}
			if p.on:
				drop_card(p.uid)
			else:
				click_hand(p.uid)
		if touch_mode or was_hold:
			hide_preview()   # 觸控：手指放開就收起放大的卡面
			if touch_mode:
				render()


func _unhandled_input(ev: InputEvent) -> void:
	if not (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT):
		return
	if sel.is_empty() or not idle():
		return
	if sel.type == "card" and sel.get("targets") == null and BOARD_RECT.has_point((mouse_pos - stage.global_position)):
		exec_sel(null)
	else:
		sel = {}
		render()


# ============================================================ 開發用：自動對戰與截圖
# 例：godot --path . -- --sim=30          （跑 30 場電腦互打，檢查規則有沒有出錯）
#     godot --path . -- --shots=C:/tmp    （存幾張畫面截圖）

func dev_mode() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sim="):
			await dev_sim(int(a.get_slice("=", 1)))
			get_tree().quit()
			return
		if a.begins_with("--shots="):
			await dev_shots(a.get_slice("=", 1))
			get_tree().quit()
			return
		if a.begins_with("--simlv="):
			var parts: PackedStringArray = a.get_slice("=", 1).split(":")   # 場數[:難度[:牌組種類]]
			await dev_simlv(int(parts[0]), int(parts[1]) if parts.size() > 1 else -1, int(parts[2]) if parts.size() > 2 else -1)
			get_tree().quit()
			return
		if a.begins_with("--simhero="):
			var hp: PackedStringArray = a.get_slice("=", 1).split(":")   # 每組對戰幾場[:腦袋[:牌組種類]]
			await dev_simhero(int(hp[0]), int(hp[1]) if hp.size() > 1 else 1, int(hp[2]) if hp.size() > 2 else -1)
			get_tree().quit()
			return
		if a == "--uitest":
			await dev_uitest()
			get_tree().quit()
			return
		if a.begins_with("--dumpdb="):
			dev_dumpdb(a.get_slice("=", 1))
			get_tree().quit()
			return
		if a == "--checkdb":
			for w in custom_warnings:
				print("WARN " + str(w))
			var custom_n := 0
			for id in DB.CARDS:
				if DB.CARDS[id].has("custom"):
					custom_n += 1
			print("DB OK cards=%d custom=%d series=%d" % [DB.CARDS.size(), custom_n, DB.SERIES.size()])
			get_tree().quit()
			return
		if a == "--nethost" or a.begins_with("--netjoin="):
			await dev_net("" if a == "--nethost" else a.get_slice("=", 1))
			get_tree().quit()
			return


## 量每個難度的勝率：讓「普通腦袋的電腦」代替玩家，分別拿新玩家的基本牌組、收集齊全的完整牌組去打四種難度。
func dev_simlv(count: int, only_lv: int = -1, only_kind: int = -1) -> void:
	sim = true
	fast_sim = true
	speed = 0.0
	var ids: Array = DB.HEROES.keys()
	for li in LEVELS.size():
		if only_lv >= 0 and li != only_lv:
			continue
		var line := "LV %d %s：" % [li, LEVELS[li].name]
		for kind in 2:
			if only_kind >= 0 and kind != only_kind:
				continue
			var won := 0
			var turns := 0
			for i in count:
				var h0: String = ids[i % ids.size()]
				var h1: String = ids[(i / ids.size() + i + 1) % ids.size()]
				var d0: Array = DB.starter_of(h0) if kind == 0 else DB.deck_of(h0)
				new_game(h0, h1, d0, ai_deck(h1, d0, li), 0, 0, li)
				for c in P(0).hand:
					if DB.CARDS[c.id].cost >= 5:
						mull_set[c.uid] = true
				await begin_play()
				var guard := 0
				while G.over == "" and guard < 200:
					guard += 1
					await dev_auto_round()
					if guard % 5 == 0:
						await get_tree().process_frame
				if G.over == "win":
					won += 1
				turns += G.turn
				await get_tree().process_frame
			line += "　%s 玩家贏 %d/%d（平均 %.0f 回合）" % ["基本牌組" if kind == 0 else "完整牌組", won, count, float(turns) / maxi(1, count)]
		print(line)
	print("SIMLV OK")


## 量攤販之間的平衡：每一組攤販互打 count 場（兩邊用同一級的腦袋、同一種牌組），印出每位攤販的勝率。
## lv：1 普通腦袋、2 困難腦袋；kind：0 基本牌組互打、1 完整牌組互打（-1 兩種都跑）。
func dev_simhero(count: int, lv: int = 1, only_kind: int = -1) -> void:
	sim = true
	fast_sim = true
	speed = 0.0
	dev_brain = lv
	var ids: Array = DB.HEROES.keys()
	for kind in 2:
		if only_kind >= 0 and kind != only_kind:
			continue
		var won := {}    # [a][b]：a 對 b 贏了幾場
		var total := {}
		var turns := 0
		var games := 0
		for a in ids:
			won[a] = {}
			total[a] = {}
			for b in ids:
				won[a][b] = 0.0
				total[a][b] = 0
		for ai in ids.size():
			for bi in range(ai + 1, ids.size()):
				var a: String = ids[ai]
				var b: String = ids[bi]
				for i in count:
					var h0: String = a if i % 2 == 0 else b   # 輪流坐兩邊
					var h1: String = b if i % 2 == 0 else a
					new_game(h0, h1, DB.starter_of(h0) if kind == 0 else DB.deck_of(h0),
						DB.starter_of(h1) if kind == 0 else DB.deck_of(h1), 0, 0, lv)
					for c in P(0).hand:
						if DB.CARDS[c.id].cost >= 5:
							mull_set[c.uid] = true
					await begin_play()
					var guard := 0
					while G.over == "" and guard < 200:
						guard += 1
						await dev_auto_round()
						if guard % 5 == 0:
							await get_tree().process_frame
					var w0 := 0.5
					if G.over == "win":
						w0 = 1.0
					elif G.over == "lose":
						w0 = 0.0
					won[h0][h1] += w0
					won[h1][h0] += 1.0 - w0
					total[h0][h1] += 1
					total[h1][h0] += 1
					turns += G.turn
					games += 1
					await get_tree().process_frame
		print("== %s互打，%s腦袋，每組 %d 場（平均 %.1f 回合）" % ["基本牌組" if kind == 0 else "完整牌組", LEVELS[lv].name, count, float(turns) / maxi(1, games)])
		for a in ids:
			var w := 0.0
			var n := 0
			var line := ""
			for b in ids:
				if a == b:
					continue
				w += won[a][b]
				n += total[a][b]
				line += "　對%s %2.0f%%" % [DB.HEROES[b].name, 100.0 * won[a][b] / maxi(1, total[a][b])]
			print("%s　總勝率 %4.1f%%｜%s" % [DB.HEROES[a].name, 100.0 * w / maxi(1, n), line])
	print("SIMHERO OK")


## 把內建的卡牌、攤販、稀有度寫成 JSON，給卡牌工作室當參考資料（tools/studio/base.json）。
func dev_dumpdb(path: String) -> void:
	var cards: Array = []
	for id in DB.CARDS:
		var d: Dictionary = DB.CARDS[id]
		if d.has("custom"):
			continue
		cards.append({id = str(id), name = d.name, type = d.type, cost = d.cost, atk = d.get("atk", 0), hp = d.get("hp", 0),
			cls = d.get("cls", "neutral"), rar = d.get("rar", -1), kw = d.get("kw", []), text = d.get("text", "")})
	var heroes: Array = []
	for hid in DB.HEROES:
		heroes.append({id = str(hid), name = DB.HEROES[hid].name, color = DB.CLS_COLOR[hid]})
	var data := {cards = cards, heroes = heroes, rarity = DB.RARITY, kw = DB.KW, neutral_color = DB.CLS_COLOR.neutral,
		ops = DB.OPS, conds = DB.CONDS, arg_range = DB.ARG_RANGE, targets = DB.TARGET_SPECS, max_steps = DB.MAX_STEPS,
		series = [DB.SERIES[0]], pack_cost = PACK_COST, pack_size = PACK_SIZE}
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		printerr("寫不進去：" + path)
		return
	f.store_string(JSON.stringify(data, "\t", false))   # 不排序：條件和效果照 cards.gd 裡寫的順序
	f.close()
	print("DUMP OK ", path)


func dev_auto_round() -> void:
	await ai_turn(0)
	if G.over == "":
		await end_turn_flow()


## 隨機湊一副合法的牌組（不管有沒有抽到），讓模擬對戰把每張卡都用到。
func random_deck(hid: String) -> Array:
	var ids: Array = DB.pool("neutral") + DB.pool(hid)
	var out: Array = []
	while out.size() < DB.DECK_SIZE:
		var id: String = ids.pick_random()
		if out.count(id) < DB.limit_of(id):
			out.append(id)
	return out


func dev_sim(count: int) -> void:
	sim = true
	fast_sim = true
	speed = 0.0
	var ids: Array = DB.HEROES.keys()
	# 先檢查資料：每副牌組都要合法，每張卡都要有圖
	for id in DB.pool():
		if art_tex(id) == null and not DB.CARDS[id].has("custom"):
			printerr("缺少卡圖：%s" % id)
	for hid in ids:
		if clean_deck(hid, DB.deck_of(hid), false).size() != DB.DECK_SIZE:
			printerr("電腦牌組不合規則：%s" % hid)
		if clean_deck(hid, DB.starter_of(hid), false).size() != DB.DECK_SIZE:
			printerr("基本牌組不合規則：%s" % hid)
		for id in DB.starter_of(hid):
			if DB.rar_of(id) > 1:
				printerr("基本牌組只能放普通和稀有卡：%s / %s" % [hid, id])
	var wins := {}
	var turns := 0
	var stats := [[0, 0], [0, 0], [0, 0]]   # 三種對戰各自的 [先手方勝場, 場數]
	for i in count:
		var h0: String = ids[i % ids.size()]
		var h1: String = ids[(i / ids.size() + i + 1) % ids.size()]
		var kind := i % 3   # 0：電腦的完整牌組互打｜1：新玩家的基本牌組對上電腦｜2：隨機牌組互打
		if kind == 1:
			new_game(h0, h1, DB.starter_of(h0), ai_deck(h1, DB.starter_of(h0)))
		elif kind == 2:
			var d0 := random_deck(h0)
			new_game(h0, h1, d0, ai_deck(h1, d0) if i % 2 == 0 else random_deck(h1))
		else:
			new_game(h0, h1)
		for c in P(0).hand:   # 兩邊用同樣的換牌方式，勝率才比得準
			if DB.CARDS[c.id].cost >= 5:
				mull_set[c.uid] = true
		await begin_play()
		var guard := 0
		while G.over == "" and guard < 200:
			guard += 1
			await dev_auto_round()
			if guard % 5 == 0:
				await get_tree().process_frame
		stats[kind][1] += 1
		if G.over == "win":
			stats[kind][0] += 1
		var key := "%s vs %s -> %s" % [h0, h1, G.over if G.over != "" else "未分勝負"]
		wins[key] = wins.get(key, 0) + 1
		turns += G.turn
		await get_tree().process_frame
	for k in wins:
		print("%s x%d" % [k, wins[k]])
	print("先手方勝場：完整牌組互打 %d/%d｜基本牌組對電腦 %d/%d｜隨機牌組 %d/%d" % (stats[0] + stats[1] + stats[2]))
	print("SIM OK：%d 場，平均 %.1f 個回合，金幣 %d" % [count, float(turns) / maxi(1, count), prof.coins])


func shot(path: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path)


func dev_shots(dir: String) -> void:
	sim = true
	await shot(dir + "/1_start.png")
	render_solo()
	await shot(dir + "/12_solo.png")
	prof.solo_wins = [3, 5, 1, 0]
	prof.level = LV_HARD
	render_solo()
	await shot(dir + "/13_solo_open.png")
	prof.solo_wins = [0, 0, 0, 0]
	prof.level = 1
	render_online()
	await shot(dir + "/6_online.png")
	render_prep()
	await shot(dir + "/7_prep.png")
	open_editor("chicken")
	await shot(dir + "/8_editor.png")
	render_shop()
	await shot(dir + "/9_shop.png")
	if DB.open_series().size() > 1:
		shop_series = 1
		render_shop()
		await shot(dir + "/14_shop_series.png")
		shop_series = 0
	render_pack(open_pack())
	await get_tree().create_timer(1.8).timeout
	await shot(dir + "/10_pack.png")
	open_album()
	await shot(dir + "/11_album.png")
	show_start()
	new_game("boba", "tofu")
	await shot(dir + "/2_mulligan.png")
	speed = 0.0
	# 找一個場上和手上都有東西的局面
	for attempt in 8:
		await begin_play()
		for i in 10:
			if G.over != "":
				break
			if i >= 3 and P(0).board.size() >= 2 and P(0).hand.size() >= 4 and P(1).board.size() >= 2:
				break
			await dev_auto_round()
		if G.over == "" and P(0).hand.size() >= 3 and not P(0).board.is_empty():
			break
		new_game("boba", "tofu")
		mull_layer.visible = false
	speed = 1.0
	mull_layer.visible = false
	for m in all_minions():
		seen[m.uid] = true
	for c in P(0).hand:
		seen[c.uid] = true
	render()
	await shot(dir + "/3_board.png")
	for m in P(0).board:
		if can_attack(m):
			sel = {type = "minion", uid = m.uid, targets = uids(attack_targets(0))}
			break
	render()
	if not P(1).board.is_empty():
		var m = P(1).board[0]
		show_preview(m.id, nodes[m.uid], "side")
	await shot(dir + "/4_select.png")
	sel = {}
	render()
	var hc = P(0).hand[P(0).hand.size() / 2]
	var hcard: Control = nodes[hc.uid]
	_on_hand_hover(hc.uid, hc.id, hcard.get_parent(), hcard, GREEN)
	await shot(dir + "/5_hand_hover.png")
	# 三位新攤販：圖鑑裡的專用卡，還有一場對戰
	hide_preview()
	show_start()
	for nh in ["ice", "goldfish", "wok"]:
		open_album("menu")
		grid_tab = nh
		render_album()
		await shot(dir + "/15_album_%s.png" % nh)
	show_start()
	new_game("ice", "wok")
	speed = 0.0
	await begin_play()
	for i in 12:
		if G.over != "" or (i >= 4 and P(0).board.size() >= 2 and P(1).board.size() >= 2):
			break
		await dev_auto_round()
	speed = 1.0
	mull_layer.visible = false
	for m in all_minions():
		seen[m.uid] = true
	for c in P(0).hand:
		seen[c.uid] = true
	if G.over == "":
		if not P(1).board.is_empty():
			freeze(P(1).board[0])
		if not P(0).board.is_empty():
			give_shield(P(0).board[0])
		render()
		await shot(dir + "/16_new_heroes.png")
	# 說明最長的六張卡：檢查文字有沒有壓到數值
	var lt_ids: Array = DB.CARDS.keys()
	lt_ids.sort_custom(func(a, b):
		return font.get_multiline_string_size(card_text(DB.CARDS[a]), HORIZONTAL_ALIGNMENT_CENTER, 108, 11).y \
			> font.get_multiline_string_size(card_text(DB.CARDS[b]), HORIZONTAL_ALIGNMENT_CENTER, 108, 11).y)
	var lt_bg := ColorRect.new()
	lt_bg.color = Color("2b2440")
	lt_bg.size = Vector2(W, H)
	stage.add_child(lt_bg)
	for lt_i in mini(6, lt_ids.size()):
		var lt_card := make_card(lt_ids[lt_i], 1.6)
		lt_card.position = Vector2(22 + lt_i * 208, 200)
		lt_bg.add_child(lt_card)
	for lt_i in mini(8, lt_ids.size()):
		var lt_small := make_card(lt_ids[lt_i], 1.0)
		lt_small.position = Vector2(22 + lt_i * 132, 8)
		lt_bg.add_child(lt_small)
	await shot(dir + "/17_long_text.png")
	lt_bg.queue_free()


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func dev_mouse(pos: Vector2, pressed = null) -> void:
	var ev: InputEventMouse
	if pressed == null:
		ev = InputEventMouseMotion.new()
	else:
		ev = InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
	ev.position = pos
	ev.global_position = pos
	Input.parse_input_event(ev)
	await frames(2)


func dev_click(pos: Vector2) -> void:
	await dev_mouse(pos)
	await dev_mouse(pos, true)
	await dev_mouse(pos, false)
	await frames(2)


func dev_center(uid: int) -> Vector2:
	var n: Control = nodes[uid]
	var par := n.get_parent() as Control
	if par != null and par.get_parent() == hand_box:
		return par.global_position + Vector2(par.size.x / 2, 50)   # 手牌：點露出來的上半截
	return n.get_global_transform() * (n.size / 2)


func dev_wait_idle() -> void:
	for i in 2000:
		if idle() or G.over != "":
			return
		await frames(1)


func dev_check(label_text: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label_text)


func dev_uitest() -> void:
	sim = true
	speed = 0.05
	await frames(3)
	var o := stage.global_position
	dev_check("新玩家有 1000 金幣，每位攤販都有排好的牌組", prof.coins == START_COINS
		and DB.HEROES.keys().all(func(hid: String) -> bool: return deck_ready(hid)))
	# 主選單 → 夜市備攤：換出戰攤販、編牌組
	await dev_click(o + Vector2(640, 398))
	dev_check("主選單可以進夜市備攤", screen == "prep")
	await dev_click(o + Vector2(328, 280))
	dev_check("點攤販卡會換出戰攤販", my_hero == DB.HEROES.keys()[1])
	await dev_click(o + Vector2(120, 512))
	dev_check("可以打開牌組編輯", screen == "editor" and edit_hero == "chicken")
	deck_remove("cat")
	await frames(3)
	dev_check("拿掉一張後牌組不完整", prof.decks.chicken.size() == 29 and not deck_ready("chicken"))
	await dev_click(o + Vector2(78, 155))
	dev_check("點收藏的卡放回牌組", prof.decks.chicken.size() == 30 and prof.decks.chicken.count("cat") == 2)
	await dev_click(o + Vector2(78, 155))
	dev_check("同一張卡不能超過上限", prof.decks.chicken.size() == 30 and prof.decks.chicken.count("cat") == 2)
	edit_hero = "boba"
	deck_remove("cat")
	deck_add("pepper")
	dev_check("不能放別的攤販的專用卡", prof.decks.boba.size() == 29 and not prof.decks.boba.has("pepper"))
	deck_autofill()
	await frames(3)
	dev_check("自動補滿會把牌組補到 30 張", deck_ready("boba") and clean_deck("boba", prof.decks.boba).size() == 30)
	await dev_click(o + Vector2(80, 39))
	await dev_click(o + Vector2(80, 39))
	dev_check("按返回回到主選單", screen == "menu")
	# 主選單右下角的圖鑑
	await dev_click(o + Vector2(1180, 669))
	dev_check("主選單可以打開圖鑑", screen == "album" and album_from == "menu")
	await dev_click(o + Vector2(655, 39))
	dev_check("圖鑑可以切到攤販的專用卡", grid_tab == DB.HEROES.keys()[1])
	await dev_click(o + Vector2(80, 39))
	dev_check("從圖鑑按返回回到主選單", screen == "menu")
	# 主選單 → 夜市服務處：抽一包
	await dev_click(o + Vector2(640, 496))
	dev_check("主選單可以進夜市服務處", screen == "shop")
	var cards_before := 0
	for id in prof.cards:
		cards_before += owned(id)
	await dev_click(o + Vector2(640, 463))
	var dust := 0
	var kept := 0
	var best := 0
	for e in last_pack:
		dust += e.dust
		kept += 0 if e.dust > 0 else 1
		best = maxi(best, e.rar)
	var cards_after := 0
	for id in prof.cards:
		cards_after += owned(id)
	dev_check("抽一包花 500 金幣、拿到 6 張", last_pack.size() == PACK_SIZE and prof.coins == START_COINS - PACK_COST + dust and cards_after == cards_before + kept)
	dev_check("每包至少一張稀有以上", best >= 1)
	prof.coins = 100
	dev_check("金幣不夠不能抽", open_pack().is_empty() and prof.coins == 100)
	# 主選單 → 電腦對戰
	render_menu()
	await frames(2)
	await dev_click(o + Vector2(640, 202))
	dev_check("按電腦對戰會先選難度", screen == "solo" and start_layer.visible)
	await dev_click(o + Vector2(64 + 292 * 3 + 138, 332))
	dev_check("引趴斯波一開始是鎖住的", screen == "solo" and start_layer.visible and not level_open(LV_BOSS))
	await dev_click(o + Vector2(64 + 292 * 2 + 138, 332))
	dev_check("選好難度後進入換牌", not G.is_empty() and G.phase == "mulligan" and game_level() == 2 and prof.level == 2
		and P(0).hero_id == my_hero and P(0).deck.size() + P(0).hand.size() == 30)
	new_game("chicken", "tofu")
	while G.first != 0:
		new_game("chicken", "tofu")
	await frames(2)
	await dev_click(stage.global_position + Vector2(640, 552))
	await dev_wait_idle()
	dev_check("按下開打後輪到玩家", idle() and G.turn == 1)
	var p := P(0)
	var e := P(1)
	p.hand = [{uid = next_uid(), id = "cat"}, {uid = next_uid(), id = "corn"}, {uid = next_uid(), id = "pepper"}, {uid = next_uid(), id = "sausage"}]
	p.coins = 10
	p.max_coins = 10
	render()
	await frames(2)
	# 點選出牌
	await dev_click(dev_center(p.hand[0].uid))
	dev_check("點手牌會選取", sel.get("type", "") == "card")
	await dev_click(stage.global_position + BOARD_RECT.get_center())
	await dev_wait_idle()
	dev_check("點場地打出手下", p.board.size() == 1 and p.board[0].id == "cat" and p.coins == 9)
	# 拖曳出牌
	var from := dev_center(p.hand[0].uid)
	var to: Vector2 = stage.global_position + BOARD_RECT.get_center() + Vector2(100, 60)
	await dev_mouse(from)
	await dev_mouse(from, true)
	for i in 6:
		await dev_mouse(from.lerp(to, (i + 1) / 6.0))
	await dev_mouse(to, false)
	await dev_wait_idle()
	dev_check("拖曳打出手下", p.board.size() == 2 and p.board[1].id == "corn" and p.coins == 7)
	# 衝衝衝手下攻擊英雄
	await dev_click(dev_center(p.board[0].uid))
	dev_check("點手下會選為攻擊者", sel.get("type", "") == "minion")
	await dev_click(dev_center(e.hero.uid))
	await dev_wait_idle()
	dev_check("攻擊敵方英雄", e.hero.hp == 29)
	await dev_click(dev_center(p.board[1].uid))
	dev_check("剛上場的手下不能攻擊", sel.is_empty())
	# 指定目標的法術
	await dev_click(dev_center(p.hand[0].uid))
	await dev_click(dev_center(e.hero.uid))
	await dev_wait_idle()
	dev_check("法術指定敵方英雄", e.hero.hp == 27 and p.coins == 6)
	# 有登場目標的手下：拖到場上再選目標
	from = dev_center(p.hand[0].uid)
	await dev_mouse(from)
	await dev_mouse(from, true)
	for i in 6:
		await dev_mouse(from.lerp(to, (i + 1) / 6.0))
	await dev_mouse(to, false)
	dev_check("拖出登場手下後進入選目標", sel.get("type", "") == "card" and sel.get("targets") != null)
	await dev_click(dev_center(e.hero.uid))
	await dev_wait_idle()
	dev_check("登場效果打中目標", e.hero.hp == 26 and p.board.size() == 3)
	# 英雄能力
	await dev_click(power_node.global_position + power_node.size / 2)
	dev_check("點英雄能力會選取", sel.get("type", "") == "power")
	await dev_click(dev_center(e.hero.uid))
	await dev_wait_idle()
	dev_check("英雄能力造成傷害", e.hero.hp == 25 and p.power_used and p.coins == 1)
	# 右鍵取消
	await dev_click(dev_center(p.board[0].uid))
	sel = {type = "power", uid = 0, targets = []}
	cancel_sel()
	dev_check("取消選取", sel.is_empty())
	# 結束回合
	var turn_before: int = G.turn
	await dev_click(end_btn.global_position + end_btn.size / 2)
	await frames(3)
	dev_check("按結束回合後換對手", G.active == 1 or G.turn > turn_before)
	await dev_wait_idle()
	dev_check("對手回合結束後回到玩家", G.over != "" or (idle() and G.turn == turn_before + 2))
	speed = 1.0
	render()
	await shot(OS.get_user_data_dir() + "/uitest.png")
	await dev_click(quit_btn.global_position + quit_btn.size / 2)
	dev_check("離開鈕按一下只會先確認", not G.is_empty())
	await dev_click(quit_btn.global_position + quit_btn.size / 2)
	dev_check("離開鈕再按一下回主選單", G.is_empty() and start_layer.visible)
	# 金幣結算
	var c1: int = prof.coins
	new_game("chicken", "tofu")
	P(1).hero.hp = 0
	check_over()
	dev_check("打贏電腦領 100 金幣", prof.coins == c1 + 100)
	check_over()
	dev_check("同一局不會重複領獎", prof.coins == c1 + 100)
	new_game("chicken", "tofu")
	P(0).hero.hp = 0
	check_over()
	dev_check("打輸電腦領 20 金幣", prof.coins == c1 + 120)
	new_game("chicken", "tofu", [], [], 0, 0, 0)
	P(1).hero.hp = 0
	check_over()
	dev_check("打贏簡單領 50 金幣", prof.coins == c1 + 170 and not level_open(LV_BOSS))
	new_game("chicken", "tofu", [], [], 0, 0, LV_HARD)
	P(1).hero.hp = 0
	check_over()
	dev_check("打贏困難領 200 金幣，引趴斯波開放", prof.coins == c1 + 370 and level_open(LV_BOSS) and result_note.contains("開放"))
	new_game("chicken", "tofu", [], [], 0, 0, LV_BOSS)
	dev_check("引趴斯波的電腦生命、起手牌、銅板都比較多", P(1).hero.hp == BOSS_HP and P(1).max_coins == 1
		and P(1).hand.size() == (3 if G.first == 1 else 4) + BOSS_CARDS and P(0).hero.hp == 30)
	P(1).hero.hp = 0
	check_over()
	dev_check("打贏引趴斯波領 500 金幣", prof.coins == c1 + 870 and prof.solo_wins == [1, 1, 1, 1])
	var strong_n := func(deck: Array) -> int: return deck.filter(func(id): return DB.rar_of(id) >= 2).size()
	var sd: Array = DB.starter_of("chicken")
	dev_check("各難度的電腦牌組強度不同", strong_n.call(ai_deck("tofu", sd, 0)) == 0 and strong_n.call(ai_deck("tofu", sd, 1)) == 0
		and strong_n.call(ai_deck("tofu", sd, LV_HARD)) == HARD_EXTRA and ai_deck("tofu", sd, LV_BOSS) == DB.deck_of("tofu"))
	# 困難的電腦會在腦中試打每一步：試完之後真正的局面、速度、金幣都不能被動到
	new_game("chicken", "tofu", [], [], 0, 0, LV_HARD)
	mull_layer.visible = false
	G.phase = "play"
	G.active = 1
	P(1).coins = 10
	P(1).max_coins = 10
	var think_g: Dictionary = G
	var think_coins: int = prof.coins
	speed = 0.05
	await ai_turn(1)
	dev_check("困難的電腦會出牌，而且試打不會動到真正的局面", is_same(G, think_g) and not dry and is_equal_approx(speed, 0.05)
		and prof.coins == think_coins and not settled and P(1).coins < 10)
	speed = 1.0
	show_start()
	prof.coins = c1 + 120
	net_mode = "host"
	peer_id = "test"
	new_game("chicken", "tofu", [], [], 200, 300)
	dev_check("連線開局先付押注", prof.coins == c1 + 120 - 200 and stake_paid == 200)
	P(1).hero.hp = 0
	check_over()
	dev_check("連線打贏拿走雙方押注", prof.coins == c1 + 120 + 200)
	new_game("chicken", "tofu", [], [], 200, 200)
	dev_check("對手認輸時押注全拿", settle_abort("win") != "" and prof.coins == c1 + 120 + 400)
	new_game("chicken", "tofu", [], [], 200, 200)
	dev_check("連線中斷時退還押注", settle_abort("refund") != "" and prof.coins == c1 + 120 + 400)
	new_game("chicken", "tofu", [], [], 200, 200)
	dev_check("自己中途離開輸掉押注", settle_abort("lose") != "" and prof.coins == c1 + 120 + 200)
	net_mode = ""
	peer_id = ""
	# 自訂卡片與卡包系列
	var warn: Array = DB.add_custom({series = [{id = "s_test", name = "測試包", desc = "", color = "2f7fd1"}], cards = [
		{id = "c_test1", series = "s_test", name = "測試兵", type = "minion", cost = 2.0, atk = 2.0, hp = 3.0, rar = 0.0,
			kw = ["taunt", "fly"], battlecry = [{op = "damage_target", n = 2.0}], deathrattle = [{op = "destroy_target"}]},
		{id = "c_test2", series = "s_test", name = "測試術", type = "spell", cost = 1.0, rar = 1.0, cls = "boba",
			play = [{op = "draw", n = 2.0}, {op = "nonsense"}, {op = "damage_enemy_hero", n = 99.0}]},
		{id = "c_bad", name = "壞掉的法術", type = "spell", cost = 1.0, rar = 0.0},
		{id = "cat", name = "冒牌野貓", type = "minion", cost = 1.0, atk = 9.0, hp = 9.0, rar = 0.0},
	]})
	var t1: Dictionary = DB.CARDS.get("c_test1", {})
	var t2: Dictionary = DB.CARDS.get("c_test2", {})
	dev_check("自訂卡片會讀進來，有問題的會被跳過", not t1.is_empty() and not t2.is_empty() and not DB.CARDS.has("c_bad") and DB.CARDS.cat.atk == 1 and warn.size() == 2)
	dev_check("自訂卡片的欄位會被檢查和修正", t1.get("kw") == ["taunt"] and t1.get("target") == "any" and not t1.has("deathrattle")
		and t2.play.size() == 2 and t2.play[1].n == 30 and t2.play[1].spell and t1.ai.kind == "damage")
	dev_check("攤販專用的自訂卡只有那位攤販能用", DB.usable("c_test2", "boba") and not DB.usable("c_test2", "tofu") and DB.usable("c_test1", "tofu"))
	prof.coins = 2000
	var pk := open_pack("s_test")
	var only := pk.size() == PACK_SIZE
	for got in pk:
		if DB.CARDS[got.id].get("series", "") != "s_test":
			only = false
	dev_check("系列卡包只開出那個系列的卡", only and owned("c_test1") + owned("c_test2") >= 2)
	var bc_list: Array = DB.base_commons()
	var bc_before: int = DB.pack_pool("s_test").size()
	for bc_ser in DB.SERIES:
		if bc_ser.id == "s_test":
			bc_ser.base_commons = true
	var bc_mix: Array = DB.pack_pool("s_test")
	var bc_ok: bool = bc_before == 2 and bc_mix.size() == 2 + bc_list.size() and not bc_list.is_empty()
	for bc_id in bc_mix:
		if DB.CARDS[bc_id].get("series", "base") != "s_test" and (DB.rar_of(bc_id) != 0 or DB.CARDS[bc_id].get("series", "base") != "base"):
			bc_ok = false
	dev_check("系列可以把基本包的普通卡一起放進卡包", bc_ok and bc_mix.has(bc_list[0]) and bc_mix.has("c_test2")
		and DB.pack_pool("base").size() == DB.pool("", "base").size() and DB.pool("", "s_test").size() == 2)
	prof.coins = 5000
	var bc_got := 0
	for bc_i in 6:
		for bc_e in open_pack("s_test"):
			if DB.CARDS[bc_e.id].get("series", "base") == "base":
				bc_got += 1
				if bc_e.rar != 0:
					bc_ok = false
	dev_check("勾了以後，卡包真的開得出基本包的普通卡", bc_ok and bc_got > 0)
	for bc_ser in DB.SERIES:
		if bc_ser.id == "s_test":
			bc_ser.base_commons = false
	show_start()
	render_shop()
	await frames(2)
	await dev_click(o + Vector2(785, 248))
	await frames(3)
	dev_check("夜市服務處可以切換卡包系列", DB.open_series().size() == 2 and shop_series == 1)
	new_game("chicken", "tofu", random_deck("chicken"), random_deck("tofu"))
	mull_layer.visible = false
	G.phase = "play"
	G.active = 0
	P(0).coins = 10
	P(0).hand = [{uid = next_uid(), id = "c_test1"}]
	var hp0: int = P(1).hero.hp
	await play_card(0, P(0).hand[0].uid, P(1).hero)
	dev_check("自訂卡片打得出來，效果會發動", P(0).board.size() == 1 and P(0).board[0].taunt and P(1).hero.hp == hp0 - 2)
	# 偷牌、凍結、達成條件拿銅板
	DB.add_custom({cards = [
		{id = "c_fx1", name = "測試偷", type = "spell", cost = 1.0, rar = 0.0, play = [{op = "steal_hand", n = 1.0}, {op = "steal_deck", n = 2.0}]},
		{id = "c_fx2", name = "測試冰", type = "spell", cost = 1.0, rar = 0.0, target = "enemy",
			play = [{op = "freeze_target"}, {op = "coin_if", n = 1.0, cond = "enemy_frozen"}]},
		{id = "c_fx3", name = "測試寒", type = "minion", cost = 1.0, atk = 1.0, hp = 1.0, rar = 0.0,
			battlecry = [{op = "freeze_enemies"}, {op = "coin_if", n = 2.0, cond = "hp_lower"}, {op = "coin_if", n = 3.0, cond = "亂寫"}]},
	]})
	var fx2: Dictionary = DB.CARDS.get("c_fx2", {})
	dev_check("新效果的自訂卡讀得進來", DB.CARDS.has("c_fx1") and fx2.get("target") == "enemy" and fx2.ai.kind == "freeze"
		and DB.CARDS.c_fx3.battlecry[2].cond == "enemy_frozen" and tips_for(fx2).has(DB.KW.freeze))
	var me := P(0)
	var foe_p := P(1)
	me.coins = 10
	me.hand = [{uid = next_uid(), id = "c_fx1"}, {uid = next_uid(), id = "c_fx2"}, {uid = next_uid(), id = "c_fx3"}]
	foe_p.hand = [{uid = next_uid(), id = "cat"}]
	var foe := mk_minion("cat", 1)
	foe.sick = false
	foe_p.board = [foe]
	foe_p.coins = 10
	var deck_n: int = foe_p.deck.size()
	await play_card(0, me.hand[0].uid, null)
	var got_cat := false
	for hc in me.hand:
		if hc.id == "cat":
			got_cat = true
	dev_check("偷走對手的手牌和牌庫的牌", foe_p.hand.is_empty() and foe_p.deck.size() == deck_n - 2 and me.hand.size() == 5 and got_cat)
	me.hand = me.hand.slice(0, 2)
	await play_card(0, me.hand[0].uid, foe)
	dev_check("凍結指定的敵人，被凍結的手下不能攻擊", is_frozen(foe) and not can_attack(foe))
	dev_check("達成條件時拿到銅板", me.coins == 9)
	await play_card(0, me.hand[0].uid, null)
	dev_check("凍結所有敵人，英雄被凍結不能用能力", is_frozen(foe_p.hero) and not power_ready(1) and foe.frozen == 1)
	dev_check("條件沒達成就拿不到銅板", me.coins == 9 - 1 + 3)
	await end_turn(0)
	dev_check("自己的回合結束不會幫對手解凍", is_frozen(foe) and is_frozen(foe_p.hero))
	G.active = 1
	await end_turn(1)
	dev_check("被凍結的一方回合結束後解凍", not is_frozen(foe) and not is_frozen(foe_p.hero) and can_attack(foe) and power_ready(1))
	foe.attacks_left = 0
	freeze(foe)
	dev_check("在自己回合、已經出過手時被凍結，會凍到下一個回合", foe.frozen == 2)
	freeze(foe_p.hero)
	G.active = 0
	render()
	await shot(OS.get_user_data_dir() + "/uitest_freeze.png")
	# 三位新攤販：剉冰小妹、撈金魚老闆、熱炒大哥
	var nh_ok := true
	for nh_id in ["ice", "goldfish", "wok"]:
		var nh_cls := 0
		for nh_c in DB.HEROES[nh_id].starter:
			if DB.CARDS[nh_c].get("cls", "neutral") == nh_id:
				nh_cls += 1
			if DB.rar_of(nh_c) > 1:
				nh_ok = false
		if nh_cls < 4 or DB.pool(nh_id).size() != 9 or not deck_ready(nh_id) \
				or clean_deck(nh_id, DB.starter_of(nh_id), false).size() != DB.DECK_SIZE \
				or clean_deck(nh_id, DB.deck_of(nh_id), false).size() != DB.DECK_SIZE:
			nh_ok = false
	dev_check("三位新攤販各有 9 張專用卡和排好的基本牌組", nh_ok and DB.HEROES.size() == 6)
	dev_check("卡片文字提到的關鍵字會附上說明", tips_for(DB.CARDS.noodle).has(DB.KW.shield) and tips_for(DB.CARDS.popsicle).has(DB.KW.freeze))
	# 剉冰小妹
	new_game("ice", "wok")
	mull_layer.visible = false
	G.phase = "play"
	G.active = 0
	var nh_me := P(0)
	var nh_foe := P(1)
	nh_me.coins = 20
	var nh_big := mk_minion("steak", 1)
	var nh_small := mk_minion("cat", 1)
	nh_foe.board = [nh_big, nh_small]
	await use_power(0, nh_big)
	dev_check("剉冰小妹的能力會凍結指定的敵人", is_frozen(nh_big) and not is_frozen(nh_small) and nh_me.power_used
		and nh_me.coins == 20 - DB.HEROES.ice.power.cost)
	dev_check("敲冰塊只能指定被凍結的敵方手下", uids(valid_targets(0, "frozen_enemy_minion")) == [nh_big.uid])
	nh_me.hand = [{uid = next_uid(), id = "mangoice"}, {uid = next_uid(), id = "shatter"}]
	await play_card(0, nh_me.hand[0].uid, null)
	dev_check("芒果冰騎士只打被凍結的敵人", nh_big.hp == 5 and nh_small.hp == 1 and nh_foe.hero.hp == 30)
	await play_card(0, nh_me.hand[0].uid, nh_big)
	dev_check("敲冰塊消滅被凍結的手下", nh_foe.board.size() == 1 and nh_foe.board[0].uid == nh_small.uid)
	# 撈金魚老闆
	new_game("goldfish", "ice")
	mull_layer.visible = false
	G.phase = "play"
	G.active = 0
	nh_me = P(0)
	nh_foe = P(1)
	nh_me.coins = 30
	nh_me.hand = []
	var nh_deck: int = nh_foe.deck.size()
	await use_power(0, null)
	dev_check("撈金魚老闆的能力從對手牌庫撈走一張牌", nh_me.hand.size() == 1 and nh_foe.deck.size() == nh_deck - 1)
	var nh_m := mk_minion("steak", 1)
	nh_m.atk = 9
	nh_foe.board = [nh_m, mk_minion("oyster", 1)]
	nh_foe.hand = []
	nh_me.hand = [{uid = next_uid(), id = "papernet"}, {uid = next_uid(), id = "champion"}, {uid = next_uid(), id = "blackfish"},
		{uid = next_uid(), id = "cat"}, {uid = next_uid(), id = "cat"}]
	await play_card(0, nh_me.hand[0].uid, nh_m)
	dev_check("紙網把手下撈回主人的手牌", nh_foe.board.size() == 1 and nh_foe.hand.size() == 1 and nh_foe.hand[0].id == "steak")
	await play_card(0, nh_me.hand[0].uid, null)
	dev_check("撈魚冠軍把攻擊力低的敵方手下撈過來", nh_foe.board.is_empty() and nh_me.board.size() == 2
		and nh_me.board[1].id == "oyster" and nh_me.board[1].owner == 0 and nh_me.board[1].sick)
	var nh_bf: Dictionary = DB.CARDS.blackfish
	await play_card(0, nh_me.hand[0].uid, null)
	dev_check("手牌比對手多時黑金魚打手變強", nh_me.board.size() == 3 and nh_me.board[2].atk == nh_bf.atk + nh_bf.battlecry.a
		and nh_me.board[2].hp == nh_bf.hp + nh_bf.battlecry.h)
	# 熱炒大哥
	new_game("wok", "ice")
	mull_layer.visible = false
	G.phase = "play"
	G.active = 0
	nh_me = P(0)
	nh_me.coins = 30
	var nh_a := mk_minion("corn", 0)
	nh_me.board = [nh_a]
	await use_power(0, nh_a)
	dev_check("熱炒大哥的能力讓手下獲得鍋蓋", nh_a.shield)
	damage(nh_a, 5)
	dev_check("鍋蓋擋下一次傷害", nh_a.hp == 2 and not nh_a.shield)
	nh_me.hand = [{uid = next_uid(), id = "ironwok"}, {uid = next_uid(), id = "stirfry"}, {uid = next_uid(), id = "waitress"}]
	await play_card(0, nh_me.hand[0].uid, null)
	var nh_iron: Dictionary = nh_me.board[1]
	var nh_iron_atk: int = nh_iron.atk
	await play_card(0, nh_me.hand[0].uid, null)
	dev_check("爆炒只強化有鍋蓋的手下", nh_a.atk == 3 and nh_iron.atk == nh_iron_atk + DB.CARDS.stirfry.play.a)
	give_shield(nh_a)
	await play_card(0, nh_me.hand[0].uid, null)
	dev_check("點菜小妹依鍋蓋數量抽牌", nh_me.hand.size() == 2)
	damage(nh_iron, 1)
	await end_turn(0)
	dev_check("鐵鍋師傅打烊時重新蓋上鍋蓋", nh_iron.shield and nh_iron.hp > 0)
	var tf_bad: Array = []
	for tf_id in DB.CARDS:
		var tf_text := card_text(DB.CARDS[tf_id])
		for tf_k in [1.0, 2.0]:
			if font.get_multiline_string_size(tf_text, HORIZONTAL_ALIGNMENT_CENTER, 108 * tf_k, card_text_size(tf_text, tf_k)).y > 49 * tf_k:
				tf_bad.append(DB.CARDS[tf_id].name)
	if not tf_bad.is_empty():
		print("說明放不下的卡：", tf_bad)
	dev_check("每張卡的說明都放得進說明欄", tf_bad.is_empty())
	show_start()


## 連線測試用的自動玩家：輪到自己就照電腦的邏輯出一步。
func dev_bot_step() -> void:
	if not idle():
		return
	var ch = ai_pick_card(0)
	if ch != null:
		do_action("play", ch.uid, ch.target)
		return
	var pw = ai_power(0)
	if pw != null:
		do_action("power", 0, pw.target)
		return
	var mv = ai_pick_attack(0)
	if mv != null:
		do_action("attack", mv.a.uid, mv.t)
		return
	do_action("end")


## --nethost：建立房間並印出房號；--netjoin=房號：加入。兩邊都自動打到分出勝負。
func dev_net(code: String) -> void:
	speed = 0.15
	var stall_ms := 30000
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--netspeed="):
			speed = float(a.get_slice("=", 1))
		if a.begins_with("--netstall="):
			stall_ms = int(a.get_slice("=", 1)) * 1000
	if code == "":
		my_hero = "boba"
		host_room()
	else:
		my_hero = "tofu"
		join_digits = code
		join_room()
	net.debug = OS.get_cmdline_user_args().has("--netdebug")
	var t0 := Time.get_ticks_msec()
	var printed := false
	var steps := 0
	var progress := ""
	var progress_ms := t0
	while Time.get_ticks_msec() - t0 < 600000:
		await frames(2)
		var mark := "" if G.is_empty() else "%d/%d/%s/%s" % [G.turn, steps, G.phase, str(busy)]
		if mark != progress:
			progress = mark
			progress_ms = Time.get_ticks_msec()
		elif Time.get_ticks_msec() - progress_ms > stall_ms:
			print("NET STALL（太久沒有進展）active=%s busy=%s" % [str(G.get("active", "?")), str(busy)])
			break
		if net_mode == "":
			print("NET ABORT（連線結束）")
			break
		if net_mode == "host" and net.is_open() and not printed:
			printed = true
			print("ROOM ", room_code)
		if G.is_empty():
			continue
		if G.phase == "mulligan":
			if not G.mull_done[0]:
				confirm_mulligan()
			continue
		if G.over != "":
			break
		if idle():
			steps += 1
			dev_bot_step()
	if not G.is_empty():
		print("NET RESULT mode=%s over=%s turn=%d my_hp=%d opp_hp=%d steps=%d stake=%d coins=%d" % [
			net_mode, G.over, G.turn, P(0).hero.hp, P(1).hero.hp, steps, int(G.get("stake", 0)), prof.coins])
	else:
		print("NET RESULT 沒有進入對局")
	await get_tree().create_timer(2.0).timeout   # 讓最後的訊息送出去

