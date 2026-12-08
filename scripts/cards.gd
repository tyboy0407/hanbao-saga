extends RefCounted
## 憨包戰紀 — 卡牌、英雄與關鍵字資料。
## 效果用小型資料描述（op），由 main.gd 的 run_effect() 解讀。
## 卡圖：res://art/<卡牌 id>.png（32x32 像素圖，由 tools/gen_art.py 產生）；art 欄位的 emoji 只是找不到圖時的備用。

const KW := {
	taunt = {name = "擋路", tip = "敵人必須先攻擊有「擋路」的手下。"},
	charge = {name = "衝衝衝", tip = "上場的那一回合就能攻擊。"},
	shield = {name = "鍋蓋", tip = "擋下第一次受到的傷害。"},
	battlecry = {name = "登場", tip = "從手牌打出時觸發。"},
	deathrattle = {name = "收攤", tip = "這個手下陣亡時觸發。"},
	end_turn = {name = "打烊", tip = "在你的回合結束時觸發。"},
	spell_power = {name = "重口味", tip = "你的法術傷害 +1。"},
}

const CLS_COLOR := {
	neutral = "c9d6df",
	chicken = "ffb38a",
	boba = "dcc1a0",
	tofu = "c8e6b0",
}

const CARDS := {
	# ---- 衍生物 ----
	pearl = {name = "珍珠", art = "⚫", cost = 0, type = "minion", atk = 1, hp = 1, cls = "boba"},
	lil = {name = "鍋貼小弟", art = "🥟", cost = 1, type = "minion", atk = 1, hp = 1},
	coin = {name = "紅包", art = "🧧", cost = 0, type = "spell", text = "本回合多得到 1 枚銅板。",
		play = {op = "gain_coin", n = 1}},

	# ---- 中立手下 ----
	cat = {name = "夜市野貓", art = "🐈", cost = 1, type = "minion", atk = 1, hp = 1, kw = ["charge"]},
	oyster = {name = "蚵仔小兵", art = "🦪", cost = 1, type = "minion", atk = 1, hp = 3},
	fish = {name = "撈金魚小弟", art = "🐟", cost = 2, type = "minion", atk = 1, hp = 2,
		text = "【登場】抽一張牌。", battlecry = {op = "draw", n = 1}},
	egg = {name = "滷蛋衛兵", art = "🥚", cost = 2, type = "minion", atk = 1, hp = 4, kw = ["taunt"]},
	corn = {name = "烤玉米戰士", art = "🌽", cost = 2, type = "minion", atk = 3, hp = 2},
	bomb = {name = "地瓜球炸彈", art = "🍠", cost = 2, type = "minion", atk = 2, hp = 1,
		text = "【收攤】對一個隨機敵人造成 2 點傷害。", deathrattle = {op = "damage_random_enemy", n = 2}},
	dumpling = {name = "鍋貼兄弟", art = "🥟", cost = 3, type = "minion", atk = 2, hp = 3,
		text = "【登場】召喚一個 1/1 的鍋貼小弟。", battlecry = {op = "summon", id = "lil", count = 1}},
	sausage = {name = "香腸伯", art = "🌭", cost = 3, type = "minion", atk = 3, hp = 2,
		text = "【登場】造成 1 點傷害。", target = "any", ai = {kind = "damage", n = 1},
		battlecry = {op = "damage_target", n = 1}},
	teppan = {name = "鐵板燒師傅", art = "🥘", cost = 3, type = "minion", atk = 2, hp = 4,
		text = "【打烊】對敵方英雄造成 1 點傷害。", end_turn = {op = "damage_enemy_hero", n = 1}},
	stick = {name = "糖葫蘆刺客", art = "🍡", cost = 3, type = "minion", atk = 3, hp = 1, kw = ["charge"]},
	mochi = {name = "麻糬力士", art = "🍙", cost = 4, type = "minion", atk = 4, hp = 5},
	ring = {name = "套圈圈老闆", art = "🎯", cost = 4, type = "minion", atk = 3, hp = 5, kw = ["taunt"]},
	guard = {name = "夜市管理員", art = "👮", cost = 5, type = "minion", atk = 3, hp = 3,
		text = "【登場】你的其他手下 +1/+1。", battlecry = {op = "buff_others", a = 1, h = 1}},
	omelet = {name = "蚵仔煎盾衛", art = "🍳", cost = 5, type = "minion", atk = 4, hp = 4, kw = ["taunt", "shield"]},
	steak = {name = "牛排大胃王", art = "🥩", cost = 6, type = "minion", atk = 6, hp = 7},
	bao = {name = "巨無霸割包", art = "🍔", cost = 7, type = "minion", atk = 6, hp = 8, kw = ["taunt"]},
	dragon = {name = "舞龍舞獅", art = "🐲", cost = 8, type = "minion", atk = 7, hp = 7,
		text = "【登場】對所有敵方手下造成 2 點傷害。", battlecry = {op = "damage_enemy_minions", n = 2}},

	# ---- 中立法術 ----
	bigger = {name = "加大份量", art = "🍚", cost = 2, type = "spell", text = "使一個手下 +2/+2。",
		target = "minion", ai = {kind = "buff"}, play = {op = "buff_target", a = 2, h = 2}},
	sample = {name = "試吃大會", art = "🍢", cost = 3, type = "spell", text = "抽 2 張牌。",
		play = {op = "draw", n = 2}},
	sale = {name = "跳樓大拍賣", art = "📢", cost = 4, type = "spell", text = "對所有敵方手下造成 2 點傷害。",
		ai_cond = "enemy_min2", play = {op = "damage_enemy_minions", n = 2, spell = true}},
	takeout = {name = "打包帶走", art = "🥡", cost = 5, type = "spell", text = "消滅一個手下。",
		target = "minion", ai = {kind = "destroy"}, play = {op = "destroy_target"}},

	# ---- 雞排阿伯 ----
	pepper = {name = "撒胡椒", art = "🧂", cost = 1, type = "spell", cls = "chicken", text = "造成 2 點傷害。",
		target = "any", ai = {kind = "damage", n = 2, spell = true}, play = {op = "damage_target", n = 2, spell = true}},
	apprentice = {name = "雞排學徒", art = "🐣", cost = 2, type = "minion", atk = 2, hp = 2, cls = "chicken",
		text = "【重口味】你的法術傷害 +1。", spell_power = 1},
	cutlet = {name = "爆漿雞排", art = "🍗", cost = 4, type = "spell", cls = "chicken", text = "造成 5 點傷害。",
		target = "any", ai = {kind = "damage", n = 5, spell = true}, play = {op = "damage_target", n = 5, spell = true}},
	chili = {name = "噴火辣椒王", art = "🌶", cost = 5, type = "minion", atk = 4, hp = 4, cls = "chicken",
		text = "【登場】造成 3 點傷害。", target = "any", ai = {kind = "damage", n = 3},
		battlecry = {op = "damage_target", n = 3}},
	fryer = {name = "油鍋大爆炸", art = "💥", cost = 6, type = "spell", cls = "chicken", text = "對所有敵人造成 3 點傷害。",
		ai_cond = "fryer", play = {op = "damage_all_enemies", n = 3, spell = true}},

	# ---- 珍奶女王 ----
	shaker = {name = "搖搖杯店員", art = "🥤", cost = 2, type = "minion", atk = 2, hp = 2, cls = "boba",
		text = "【登場】召喚一顆 1/1 的珍珠。", battlecry = {op = "summon", id = "pearl", count = 1}},
	army = {name = "珍珠大軍", art = "🧋", cost = 3, type = "spell", cls = "boba", text = "召喚三顆 1/1 的珍珠。",
		ai_cond = "board_room", play = {op = "summon", id = "pearl", count = 3}},
	sugar = {name = "全糖加持", art = "🍬", cost = 3, type = "spell", cls = "boba", text = "你的所有手下 +1/+1。",
		ai_cond = "own_min2", play = {op = "buff_all", a = 1, h = 1}},
	bouncer = {name = "波霸保鑣", art = "😎", cost = 3, type = "minion", atk = 2, hp = 5, cls = "boba", kw = ["taunt"]},
	giant = {name = "黑糖巨人", art = "🗿", cost = 6, type = "minion", atk = 4, hp = 4, cls = "boba",
		text = "【登場】你每有一個其他手下，就 +1/+1。", battlecry = {op = "buff_self_per_other"}},

	# ---- 豆花阿嬤 ----
	grandkid = {name = "粉圓孫子", art = "👶", cost = 2, type = "minion", atk = 2, hp = 3, cls = "tofu",
		text = "【打烊】你的英雄回復 2 點生命。", end_turn = {op = "heal_hero", n = 2}},
	douhua = {name = "愛心豆花", art = "🍮", cost = 2, type = "spell", cls = "tofu", text = "回復 5 點生命，並抽一張牌。",
		target = "any", ai = {kind = "heal", n = 5}, play = [{op = "heal_target", n = 5}, {op = "draw", n = 1}]},
	nag = {name = "阿嬤碎碎念", art = "💬", cost = 2, type = "spell", cls = "tofu", text = "把一個手下的攻擊力變成 1。",
		target = "minion", ai = {kind = "debuff"}, play = {op = "set_atk_target", n = 1}},
	ginger = {name = "薑汁護衛", art = "🍵", cost = 4, type = "minion", atk = 3, hp = 6, cls = "tofu", kw = ["taunt"],
		text = "【登場】你的英雄回復 3 點生命。", battlecry = {op = "heal_hero", n = 3}},
	cane = {name = "阿嬤的藤條", art = "🎋", cost = 5, type = "spell", cls = "tofu", text = "消滅所有攻擊力 4 以上的手下。",
		ai_cond = "cane", play = {op = "destroy_atk_ge", n = 4}},
}

const HEROES := {
	chicken = {
		name = "雞排阿伯", art = "👴", style = "火力型：用法術和直接傷害把對手烤熟。",
		power = {name = "彈油", art = "🔥", img = "power_oil", cost = 2, text = "造成 1 點傷害。", target = "any",
			ai = {kind = "damage", n = 1}, eff = {op = "damage_target", n = 1}},
		deck = [["pepper", 2], ["apprentice", 2], ["cutlet", 2], ["chili", 2], ["fryer", 2],
			["cat", 2], ["corn", 2], ["bomb", 2], ["fish", 2], ["sausage", 2], ["stick", 2],
			["mochi", 2], ["teppan", 2], ["steak", 2], ["ring", 1], ["dragon", 1]],
	},
	boba = {
		name = "珍奶女王", art = "👸", style = "鋪場型：用滿場的珍珠配上強化淹沒對手。",
		power = {name = "加料", art = "⚫", img = "pearl", cost = 2, text = "召喚一顆 1/1 的珍珠。",
			eff = {op = "summon", id = "pearl", count = 1}},
		deck = [["shaker", 2], ["army", 2], ["sugar", 2], ["bouncer", 2], ["giant", 2],
			["oyster", 2], ["cat", 2], ["egg", 2], ["dumpling", 2], ["bigger", 2], ["guard", 2],
			["ring", 2], ["fish", 2], ["omelet", 2], ["bao", 1], ["dragon", 1]],
	},
	tofu = {
		name = "豆花阿嬤", art = "👵", style = "續戰型：靠回血、擋路和清場把比賽拖到後期。",
		power = {name = "呷飽未", art = "🥣", img = "power_bowl", cost = 2, text = "回復 2 點生命。", target = "any",
			ai = {kind = "heal", n = 2}, eff = {op = "heal_target", n = 2}},
		deck = [["grandkid", 2], ["douhua", 2], ["nag", 2], ["ginger", 2], ["cane", 2],
			["egg", 2], ["fish", 2], ["sausage", 2], ["sample", 2], ["sale", 2], ["ring", 2],
			["takeout", 2], ["omelet", 2], ["steak", 2], ["bao", 1], ["dragon", 1]],
	},
}


static func deck_of(hero_id: String) -> Array:
	var out: Array = []
	for e in HEROES[hero_id].deck:
		for i in e[1]:
			out.append(e[0])
	return out
