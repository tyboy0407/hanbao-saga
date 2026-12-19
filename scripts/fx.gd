extends RefCounted
## 憨包戰紀 — 演出用的小節點：全部用程式畫（沒有圖檔），由 main.gd 建立、用 Tween 推動。


## 擴散的圓環（衝擊波、鎖定目標的準星）。
class Ring extends Control:
	var radius := 10.0:
		set(v):
			radius = v
			queue_redraw()
	var width := 6.0:
		set(v):
			width = v
			queue_redraw()
	var color := Color.WHITE

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if radius > 0.5 and width > 0.2:
			draw_arc(Vector2.ZERO, radius, 0.0, TAU, 56, color, width, true)


## 從中心往外的放射光芒，會慢慢旋轉（傳說卡登場、開出稀有卡）。
class Rays extends Control:
	var color := Color(1, 0.85, 0.3)
	var count := 14
	var length := 420.0
	var spin := 0.5
	var spread := 0.11      # 每一道光的半寬（弧度）

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(dt: float) -> void:
		rotation += spin * dt

	func _draw() -> void:
		var tip := Color(color, 0.0)
		for i in count:
			var a := TAU * i / count
			var len_i := length * (1.0 if i % 2 == 0 else 0.72)
			var pts := PackedVector2Array([Vector2.ZERO, Vector2.from_angle(a - spread) * len_i, Vector2.from_angle(a + spread) * len_i])
			draw_polygon(pts, PackedColorArray([color, tip, tip]))


## 傷害數字後面的爆炸形（鋸齒星）。
class Splat extends Control:
	var color := Color("e0335e")
	var edge := Color("3a2416")
	var r := 34.0
	var spikes := 9
	var shape_seed := 0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = shape_seed
		var outer := PackedVector2Array()
		var inner := PackedVector2Array()
		for i in spikes * 2:
			var a := TAU * i / (spikes * 2) + rng.randf_range(-0.08, 0.08)
			var rr := r * (rng.randf_range(0.92, 1.12) if i % 2 == 0 else rng.randf_range(0.56, 0.68))
			outer.append(Vector2.from_angle(a) * (rr + 4.0))
			inner.append(Vector2.from_angle(a) * rr)
		draw_colored_polygon(outer, edge)
		draw_colored_polygon(inner, color)


## 四角星的閃光（打擊點、稀有卡的亮點）。
class Glint extends Control:
	var color := Color.WHITE
	var r := 30.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var pts := PackedVector2Array()
		for i in 8:
			var a := TAU * i / 8.0
			pts.append(Vector2.from_angle(a) * (r if i % 2 == 0 else r * 0.22))
		draw_colored_polygon(pts, color)


## 拖著尾巴飛行的光球（法術、攤販能力飛向目標）。位置由外面的 Tween 推動，尾巴自己記錄走過的路。
class Orb extends Control:
	var color := Color(1, 0.8, 0.3)
	var r := 11.0
	var trail: Array = []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(_dt: float) -> void:
		trail.append(global_position)
		if trail.size() > 10:
			trail.pop_front()
		queue_redraw()

	func _draw() -> void:
		var inv := get_global_transform().affine_inverse()
		for i in trail.size():
			var k := (i + 1.0) / trail.size()
			var p: Vector2 = inv * trail[i]
			var s := r * (0.35 + 0.65 * k)
			draw_rect(Rect2(p - Vector2(s, s) * 0.5, Vector2(s, s)), Color(color, 0.12 + 0.4 * k))
		draw_circle(Vector2.ZERO, r * 1.5, Color(color, 0.3))
		draw_circle(Vector2.ZERO, r, color)
		draw_circle(Vector2.ZERO, r * 0.5, Color(1, 1, 1, 0.9))


## 動態頭像／動態卡面旁邊飄的小粒子。位置用時間算，畫面重畫也不會跳。
## kind：fire 油花｜pearl 珍珠｜heart 愛心｜snow 雪花｜bubble 泡泡｜flame 爐火｜star 星星
class Ambient extends Control:
	var kind := "star"
	var count := 7
	var px := 3.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(_dt: float) -> void:
		if is_visible_in_tree():
			queue_redraw()

	static func _h(i: int, salt: float) -> float:
		return fposmod(sin(i * 127.1 + salt * 311.7) * 43758.5453, 1.0)

	func _draw() -> void:
		var t := Time.get_ticks_msec() / 1000.0
		for i in count:
			var speed := 0.25 + _h(i, 1.0) * 0.3
			var prog := fposmod(t * speed + _h(i, 2.0), 1.0)       # 0→1：這顆粒子的一生
			var x := _h(i, 3.0) * size.x + sin(t * (1.0 + _h(i, 4.0)) + i) * 4.0
			var alpha := sin(prog * PI)
			var y := size.y * (1.0 - prog)                          # 預設：由下往上飄
			match kind:
				"snow":
					y = size.y * prog
					_dot(Vector2(x, y), px, Color(0.92, 0.97, 1.0, alpha))
				"fire":
					_dot(Vector2(x, y), px, Color(1.0, 0.55 + 0.4 * _h(i, 5.0), 0.15, alpha))
				"flame":
					y = size.y - prog * size.y * 0.55
					_dot(Vector2(x, y), px * (1.6 - prog), Color(1.0, 0.35 + 0.5 * prog, 0.1, alpha))
				"pearl":
					y = size.y - absf(sin(prog * PI)) * size.y * 0.8
					draw_circle(Vector2(x, y), px * 1.3, Color(0.2, 0.12, 0.08, 0.9 * alpha))
					draw_circle(Vector2(x - 1, y - 1), px * 0.45, Color(1, 1, 1, 0.7 * alpha))
				"bubble":
					draw_arc(Vector2(x, y), px * 1.6, 0.0, TAU, 12, Color(0.75, 0.92, 1.0, alpha), 1.5)
				"heart":
					var c := Color(1.0, 0.55, 0.7, alpha)
					_dot(Vector2(x - px * 0.5, y), px, c)
					_dot(Vector2(x + px * 0.5, y), px, c)
					_dot(Vector2(x, y + px * 0.8), px, c)
				_:
					var tw := absf(sin(t * 2.2 + i * 1.9))
					var s := px * (0.6 + tw)
					var p := Vector2(_h(i, 6.0) * size.x, _h(i, 7.0) * size.y)
					var col := Color(1.0, 0.97, 0.75, 0.25 + 0.75 * tw)
					draw_rect(Rect2(p - Vector2(s * 1.5, s * 0.25), Vector2(s * 3.0, s * 0.5)), col)
					draw_rect(Rect2(p - Vector2(s * 0.25, s * 1.5), Vector2(s * 0.5, s * 3.0)), col)

	func _dot(p: Vector2, s: float, c: Color) -> void:
		draw_rect(Rect2(p - Vector2(s, s) * 0.5, Vector2(s, s)), c)


## 選單背景：慢慢往上飄的燈籠光點。
class Lanterns extends Control:
	var count := 26

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(_dt: float) -> void:
		if is_visible_in_tree():
			queue_redraw()

	func _draw() -> void:
		var t := Time.get_ticks_msec() / 1000.0
		var cols := [Color("ffd166"), Color("ff8a5c"), Color("ff6b6b"), Color("ffe9a8")]
		for i in count:
			var speed := 0.012 + Ambient._h(i, 1.0) * 0.02
			var prog := fposmod(t * speed + Ambient._h(i, 2.0), 1.0)
			var x := Ambient._h(i, 3.0) * size.x + sin(t * 0.4 + i * 2.1) * 18.0
			var y := size.y * (1.08 - prog * 1.16)
			var r := 2.0 + Ambient._h(i, 4.0) * 3.0
			var col: Color = cols[i % cols.size()]
			var a := 0.08 + 0.12 * absf(sin(t * 0.8 + i))
			draw_circle(Vector2(x, y), r * 3.0, Color(col, a * 0.3))
			draw_circle(Vector2(x, y), r, Color(col, a + 0.1))


## 一顆骰子（手氣）。face 是朝上的點數，hot 是擲到最大的時候發金光。中心在 (0, 0)。
class Die extends Control:
	const SPOTS := {1: [4], 2: [0, 8], 3: [0, 4, 8], 4: [0, 2, 6, 8], 5: [0, 2, 4, 6, 8], 6: [0, 2, 3, 5, 6, 8]}
	var face := 1:
		set(v):
			face = clampi(v, 1, 6)
			queue_redraw()
	var hot := false:
		set(v):
			hot = v
			queue_redraw()
	var side := 78.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var st := StyleBoxFlat.new()
		st.bg_color = Color("fffaf0")
		st.border_color = Color("e8a317") if hot else Color("3a2416")
		st.set_border_width_all(5)
		st.set_corner_radius_all(16)
		st.shadow_color = Color(1.0, 0.82, 0.25, 0.8) if hot else Color(0, 0, 0, 0.5)
		st.shadow_size = 20 if hot else 9
		draw_style_box(st, Rect2(-side / 2, -side / 2, side, side))
		for i in SPOTS[face]:
			var p := Vector2(i % 3 - 1, i / 3 - 1) * side * 0.27
			# 一點是紅色的大圓點，跟夜市攤子上的骰子一樣；四點也是紅的
			draw_circle(p, side * (0.15 if face == 1 else 0.092), Color("d9303e") if face == 1 or face == 4 else Color("3a2416"), true, -1.0, true)
