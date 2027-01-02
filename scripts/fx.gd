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


## 稱號的開場演出：滿場飛的圖和彩色方塊。t 從 0 走到 1.8 秒左右，位置都用時間算。
## move：rain 從天上掉｜rise 往上飄｜burst 一朵一朵炸開｜swirl 繞著中心轉出去｜dash 整排衝過去
class Parade extends Control:
	var move := "rain"
	var tex: Texture2D = null
	var cols: Array = [Color("ffd23f")]
	var center := Vector2(640, 360)   # swirl 和 burst 的中心（頭像那邊）
	var dir := 1.0                    # dash 往哪邊衝：1 往右、-1 往左
	var t := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func _process(dt: float) -> void:
		t += dt
		queue_redraw()

	func _pic(p: Vector2, s: float, rot: float, a: float) -> void:
		if a <= 0.0:
			return
		draw_set_transform(p, rot, Vector2.ONE)
		draw_texture_rect(tex, Rect2(-s / 2, -s / 2, s, s), false, Color(1, 1, 1, a))
		draw_set_transform(Vector2.ZERO)

	func _draw() -> void:
		var fade := clampf(t / 0.2, 0.0, 1.0) * clampf((2.3 - t) / 0.35, 0.0, 1.0)
		var dots := 70
		var pics := 16 if tex != null else 0
		for i in dots + pics:
			var big := i >= dots
			var h1 := Ambient._h(i, 1.0)
			var h2 := Ambient._h(i, 2.0)
			var h3 := Ambient._h(i, 3.0)
			var c: Color = cols[i % cols.size()]
			var p := Vector2.ZERO
			var a := fade
			var s := 5.0 + h3 * 9.0
			var rot := (h2 - 0.5) * 5.0 * t
			match move:
				"rise":
					p = Vector2(h1 * size.x + sin(t * 3.0 + i) * 16.0, size.y * (1.15 + h2 * 0.5) - t * size.y * (0.55 + h3 * 0.5))
					s *= 1.0 + 0.3 * sin(t * 9.0 + i)
					rot *= 0.25
				"burst":
					var wave := i % 5
					var age := t - wave * 0.32
					if age < 0.0:
						continue
					var mid := Vector2(size.x * (0.12 + 0.19 * ((wave * 2) % 5)), size.y * (0.2 + 0.14 * ((wave * 3) % 4)))
					var r := (1.0 - pow(1.0 - minf(age / 0.8, 1.0), 3.0)) * (110.0 + h2 * 130.0)
					p = mid + Vector2.from_angle(h1 * TAU) * r + Vector2(0, age * age * 60.0)
					a *= clampf(1.3 - age, 0.0, 1.0)
				"swirl":
					var r2 := 60.0 + t * (150.0 + h2 * 330.0)
					p = center + Vector2.from_angle(h1 * TAU + t * (2.6 - h3)) * Vector2(r2 * 1.25, r2 * 0.75)
				"dash":
					var go := t * size.x * (0.75 + h3 * 0.7) - h1 * size.x * 1.1
					p = Vector2(go if dir > 0.0 else size.x - go, size.y * (0.08 + 0.84 * h2) + sin(t * 10.0 + i) * 10.0)
					rot = sin(t * 10.0 + i) * 0.2
					if not big:   # 小方塊拖成長條，看起來更快
						draw_rect(Rect2(p - Vector2(s * 2.5, s * 0.2), Vector2(s * 5.0, s * 0.4)), Color(c, a * 0.8))
						continue
				_:
					p = Vector2(h1 * size.x + sin(t * 2.0 + i) * 20.0, -size.y * (0.1 + h2 * 0.7) + t * size.y * (0.6 + h3 * 0.5))
			if big:
				_pic(p, 56.0 + h3 * 40.0, rot, a)
			else:
				draw_set_transform(p, rot, Vector2.ONE)
				draw_rect(Rect2(-s / 2, -s / 2, s, s), Color(c, a * 0.9))
				draw_set_transform(Vector2.ZERO)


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


## 橫掃整排的波（全體效果的演出）。原點在這一排的左端、高度在手下中間，往右掃 length 這麼長。
## prog：浪頭走到哪（0～1，外面的 Tween 推）；fade：掃完之後淡掉（1→0）。
## kind：fire 火浪｜cold 寒氣｜water 水花｜quake 震波｜slash 刀光｜grudge 怨氣｜stink 臭氣｜boom 煙火｜flyer 特價傳單
class Wave extends Control:
	const H := 58.0   # 一排手下的半高
	var kind := "fire"
	var length := 400.0
	var prog := 0.0
	var fade := 1.0
	var t := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(dt: float) -> void:
		t += dt
		queue_redraw()

	## 固定的亂數：同一格每次畫都一樣，畫面才不會亂跳。
	func rnd(i: int, k: float = 1.0) -> float:
		return fposmod(sin(i * 12.9898 + k * 78.233) * 43758.5453, 1.0)

	func flame(base: Vector2, h: float, a: float) -> void:
		var lean := sin(t * 16.0 + base.x * 0.05) * h * 0.12
		for layer in 3:
			var k: float = [1.0, 0.68, 0.38][layer]
			var col: Color = [Color("ff5a1f"), Color("ffb62e"), Color("fff2a8")][layer]
			var w := h * 0.3 * k
			draw_colored_polygon(PackedVector2Array([base + Vector2(-w, 0), base + Vector2(-w * 0.7, -h * k * 0.45),
				base + Vector2(lean * k, -h * k), base + Vector2(w * 0.7, -h * k * 0.45), base + Vector2(w, 0)]), Color(col, a))

	func mist(x: float, main: Color, lite: Color) -> void:
		var n := int(length / 44.0) + 1
		for i in n:   # 掃過的地方留著淡淡的霧，慢慢往上散
			var px := i * 44.0 + 10.0
			if px > x:
				break
			draw_circle(Vector2(px, (rnd(i, 5.0) * 2.0 - 1.0) * H * 0.6 - (1.0 - fade) * 16.0), 20.0 + rnd(i, 6.0) * 10.0, Color(main, 0.24 * fade))
		if prog < 1.0:   # 浪頭：一大團滾過去
			for i in 10:
				var p := Vector2(x - 6.0 - rnd(i) * 76.0, (rnd(i, 2.0) * 2.0 - 1.0) * H * 0.85 + sin(t * 7.0 + i) * 5.0)
				draw_circle(p, 16.0 + rnd(i, 3.0) * 16.0, Color(main, 0.34))
			for i in 4:
				draw_circle(Vector2(x + sin(t * 9.0 + i) * 4.0, (i - 1.5) * H * 0.5), 15.0, Color(lite, 0.55))

	func _draw() -> void:
		var x := prog * length
		match kind:
			"fire":
				for i in int(length / 26.0) + 1:   # 掃過的地面留一排小火苗
					var px := (i + 0.5) * 26.0
					if px > x:
						break
					flame(Vector2(px, H - 4.0), (26.0 + 22.0 * rnd(i)) * fade * (0.75 + 0.25 * sin(t * 18.0 + i)), 0.9 * fade)
				if prog < 1.0:   # 浪頭：一道火牆
					for i in range(5, -1, -1):
						flame(Vector2(x - i * 14.0, H), H * 1.9 * (1.0 - i * 0.13) * (0.84 + 0.16 * sin(t * 22.0 + i * 1.7)), 1.0 - i * 0.1)
			"cold":
				mist(x, Color("a8dcf5"), Color("ffffff"))
				draw_line(Vector2(0, H - 4.0), Vector2(x, H - 4.0), Color(0.75, 0.92, 1.0, 0.75 * fade), 4.0)
				for i in int(length / 30.0) + 1:   # 結出來的冰晶
					var px := i * 30.0 + 14.0
					if px > x:
						break
					var c := Vector2(px, (rnd(i, 7.0) * 2.0 - 1.0) * H * 0.7)
					var s := 4.0 + rnd(i, 8.0) * 5.0
					draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 1.5), c + Vector2(s, 0), c + Vector2(0, s * 1.5), c + Vector2(-s, 0)]), Color(1, 1, 1, 0.9 * fade))
			"grudge":
				mist(x, Color("5a2a8a"), Color("2a1640"))
				if prog < 1.0:   # 霧裡的幾張臉
					for i in 3:
						var c := Vector2(x - 14.0 - i * 26.0, (i - 1) * H * 0.55 + sin(t * 8.0 + i * 2.0) * 6.0)
						draw_circle(c, 15.0, Color("1c0f2c", 0.9))
						draw_circle(c + Vector2(-5, -2), 2.6, Color("ff5a6e"))
						draw_circle(c + Vector2(5, -2), 2.6, Color("ff5a6e"))
						draw_rect(Rect2(c + Vector2(-3, 5), Vector2(6, 3)), Color("ff5a6e", 0.8))
			"stink":
				mist(x, Color("8fbf4a"), Color("d6e88a"))
				for i in int(length / 52.0) + 1:   # 冒上來的臭氣線
					var px := i * 52.0 + 26.0
					if px > x:
						break
					var pts := PackedVector2Array()
					for k in 6:
						pts.append(Vector2(px + sin(t * 6.0 + k * 1.3 + i) * 7.0, H * 0.5 - k * 16.0 - (1.0 - fade) * 14.0))
					draw_polyline(pts, Color("5f8f2a", 0.8 * fade), 3.0)
			"water":
				draw_line(Vector2(0, H - 4.0), Vector2(x, H - 4.0), Color("7cc8ff", 0.7 * fade), 6.0)
				for i in int(length / 26.0) + 1:   # 濺起來又落下的水珠
					var px := i * 26.0 + 12.0
					if px > x:
						break
					var ph := fposmod(t * 1.9 + rnd(i), 1.0)
					draw_circle(Vector2(px, H - 8.0 - sin(ph * PI) * (30.0 + rnd(i, 2.0) * 46.0)), 4.0, Color("bfe6ff", fade))
				if prog < 1.0:   # 浪頭：一道捲起來的水牆
					draw_colored_polygon(PackedVector2Array([Vector2(x - 70, H), Vector2(x - 26, -H * 0.45), Vector2(x + 4, -H * 0.85),
						Vector2(x + 26, -H * 0.4), Vector2(x + 8, -H * 0.3), Vector2(x + 12, H)]), Color("3fa0e8", 0.82))
					draw_colored_polygon(PackedVector2Array([Vector2(x - 48, H), Vector2(x - 18, -H * 0.2), Vector2(x + 2, -H * 0.5), Vector2(x - 2, H)]), Color("8fd3ff", 0.8))
					for i in 6:
						draw_circle(Vector2(x + rnd(i) * 26.0, -H * 0.85 + rnd(i, 2.0) * 22.0 + sin(t * 14.0 + i) * 3.0), 5.0 + rnd(i, 3.0) * 4.0, Color(1, 1, 1, 0.92))
			"quake":
				var pts := PackedVector2Array()   # 地上的裂縫，從左邊一路裂到浪頭
				var px := 0.0
				var k := 0
				while px < x:
					pts.append(Vector2(px, H - 6.0 + (rnd(k) * 2.0 - 1.0) * 10.0))
					px += 18.0
					k += 1
				pts.append(Vector2(x, H - 6.0))
				if pts.size() >= 2:
					draw_polyline(pts, Color("3a2416", fade), 7.0)
					draw_polyline(pts, Color("f8c832", 0.9 * fade), 2.5)
				if prog < 1.0:   # 浪頭：地面拱起來，石頭往上噴
					draw_colored_polygon(PackedVector2Array([Vector2(x - 38, H), Vector2(x - 8, H - 34), Vector2(x + 8, H - 24), Vector2(x + 28, H)]), Color("8a5a34"))
					draw_colored_polygon(PackedVector2Array([Vector2(x - 24, H), Vector2(x - 6, H - 22), Vector2(x + 4, H - 14), Vector2(x + 14, H)]), Color("c89a5a"))
					for i in 7:
						var ph := fposmod(t * 2.6 + rnd(i), 1.0)
						var p := Vector2(x - 34.0 + rnd(i, 2.0) * 56.0 - ph * 22.0, H - 22.0 - sin(ph * PI) * (44.0 + rnd(i, 3.0) * 56.0))
						var s := 5.0 + rnd(i, 4.0) * 7.0
						draw_rect(Rect2(p - Vector2(s, s) / 2.0, Vector2(s, s)), Color("6b4526"))
			"slash":
				var tail := maxf(0.0, x - 300.0) if prog < 1.0 else lerpf(maxf(0.0, length - 300.0), length, 1.0 - fade)
				var a := Vector2(tail, lerpf(-H * 0.3, H * 0.3, tail / maxf(length, 1.0)))
				var b := Vector2(x, lerpf(-H * 0.3, H * 0.3, prog))
				draw_colored_polygon(PackedVector2Array([a, b + Vector2(-6, -13), b + Vector2(16, 2), b + Vector2(-6, 13)]), Color("9fe8ff", 0.55 * fade))
				draw_colored_polygon(PackedVector2Array([a, b + Vector2(-4, -6), b + Vector2(12, 1), b + Vector2(-4, 6)]), Color(1, 1, 1, fade))
			"flyer":
				var tags := [Color("e0335e"), Color("ffd23f"), Color("ffffff")]
				var lead := x + 46.0   # 傳單撒在浪頭前面一點，一張張從上面飄下來
				for i in int(length / 20.0) + 2:
					var px := i * 20.0 + 6.0
					if px > lead:
						break
					var age := clampf((lead - px) / 230.0 + (1.0 - fade) * 0.5, 0.0, 1.0)
					var at := Vector2(px + sin(t * 5.0 + i * 1.3) * 7.0, lerpf(-H * 1.15, H * 0.85, age) + (rnd(i) - 0.5) * 22.0)
					draw_set_transform(at, sin(t * 7.0 + i * 1.9) * 0.7 + rnd(i, 2.0) * 3.0, Vector2.ONE)
					draw_rect(Rect2(-9, -12, 18, 24), Color("3a2416", 0.5 * fade))
					draw_rect(Rect2(-8, -11, 16, 22), Color(tags[i % 3], fade))
					draw_rect(Rect2(-8, -3, 16, 6), Color(tags[(i + 1) % 3], fade))
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			"boom":
				var cols := [Color("ff5a6e"), Color("ffd23f"), Color("7ce2d2"), Color("c9a6ff")]
				for i in int(length / 64.0) + 1:   # 一朵一朵接著開
					var px := i * 64.0 + 32.0
					if px > x:
						break
					var q := clampf((x - px) / 150.0, 0.0, 1.0)
					var c := Vector2(px, (rnd(i, 3.0) * 2.0 - 1.0) * H * 0.55)
					var col: Color = cols[i % cols.size()]
					for ray in 12:
						var dir := Vector2.from_angle(ray * TAU / 12.0 + rnd(i) * 3.0)
						for step in 3:
							var rr := (12.0 + 44.0 * q) * (1.0 - step * 0.26)
							var s := 8.0 - step * 1.8
							draw_rect(Rect2(c + dir * rr + Vector2(0, q * q * 10.0) - Vector2(s, s) / 2.0, Vector2(s, s)), Color(col, (1.0 - q * 0.2) * fade * (1.0 - step * 0.2)))
					draw_circle(c, 10.0 * (1.0 - q * 0.7), Color(1, 1, 1, fade))
				if prog < 1.0:
					draw_rect(Rect2(Vector2(x - 3, H * 0.2), Vector2(6, H * 0.8)), Color("fff2a8", 0.8))
