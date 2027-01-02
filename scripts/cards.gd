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
	spell_power = {name = "重口味", tip = "你的法術傷害增加。"},
	on_flip = {name = "暗招翻開", tip = "你的暗招翻開時觸發（這時候是對手的回合）。"},
	freeze = {name = "凍結", tip = "被凍結的手下，下一個回合不能攻擊；英雄被凍結則不能用攤販能力。"},
	stealth = {name = "躲攤下", tip = "敵人不能攻擊它，也不能用法術或能力指定它，直到它自己出手攻擊。範圍和隨機效果還是打得到。"},
	poison = {name = "有毒", tip = "被它造成傷害的手下直接陣亡（鍋蓋擋得住）。"},
	lifesteal = {name = "吸血", tip = "它造成多少傷害，你的英雄就回多少血。"},
	reborn = {name = "九條命", tip = "第一次陣亡時，以 1 點生命復活（身上的強化會消失）。"},
	luck = {name = "手氣", tip = "打出時擲一顆骰子（1～6 點）。「手氣 4」就是擲到 4 點以上才有獎。"},
	field = {name = "領域", tip = "雙方都受影響，場上只有一個。被新的領域蓋掉就失效，洗回主人的牌庫。"},
	doll = {name = "布偶", tip = "小布偶、大布偶、絨毛布偶都算布偶，有些卡會強化它們。"},
	pick = {name = "三選一", tip = "亮出三張卡，挑一張放進手牌。"},
	secret = {name = "暗招", tip = "蓋著放，對手看不到是哪一張。對手的回合做了那件事就自動翻開。最多蓋 6 張，同名的只能蓋一張。"},
	quest = {name = "任務", tip = "一副牌只能帶一張，開場一定在手上。打出後開始累積，完成就拿獎勵。"},
	secret_now = {name = "暗招直接發動", tip = "它在場上時，你打出的暗招不用蓋，馬上發動效果（不佔暗招的位置）。要對象的效果隨機挑一個敵方手下，要複製的牌從對手的手牌隨機複製一張。"},
	ghost = {name = "好兄弟", tip = "1/1 的小幽靈。不能放進牌組，只能靠別的卡召喚出來。"},
	joss = {name = "冥紙", tip = "洗進牌庫的壞牌。抽到的人攤販受到 2 點傷害，然後再抽一張；冥紙不會進手牌，偷牌和三選一也拿不到。"},
	night = {name = "深夜", tip = "第 6 回合起就是深夜（雙方各輪一次算一回合，兩邊同時進入深夜）。寫著【深夜】的效果，深夜才會發動。"},
	count = {name = "本場紀錄", tip = "看這一局你做過幾次那件事。正在打出的這張牌自己不算。"},
	hero = {name = "角色卡", tip = "打出後你變成這個角色：頭像、名字和英雄能力都換掉，生命和牌組不變。這場對戰一直有效。\n換上的能力這一回合就能用（原本的能力用過了也可以）。讓能力變便宜的招牌加持照樣有效，改原本能力效果的加持就沒有了。"},
}
## 手下可以帶的關鍵字（卡牌工作室的勾選框也照這個順序）。
const MINION_KW := ["taunt", "charge", "shield", "stealth", "poison", "lifesteal", "reborn"]

## 稀有度由低到高。rate：抽卡機率（%）；limit：一副牌組最多放幾張；dust：多出來放不進牌組的卡換成多少金幣。
const RARITY := [
	{name = "普通憨包", color = "b9b9c6", rate = 50, limit = 2, dust = 10},
	{name = "稀有憨包", color = "4aa3ff", rate = 28, limit = 2, dust = 25},
	{name = "罕見憨包", color = "b46bff", rate = 14, limit = 2, dust = 60},
	{name = "傳說憨包", color = "ffa22e", rate = 6, limit = 1, dust = 150},
	{name = "頂級憨包", color = "ff3b5c", rate = 2, limit = 1, dust = 400},
]
const DECK_SIZE := 30
## 夜市怪談的機制（2026-12-30）。【深夜】：第 NIGHT_ROUND 回合起，效果寫了 night = true 的要到深夜才發動。
## 【冥紙】（卡片 joss，curse = true）：用 curse 效果洗進對手的牌庫，抽到的人受到 CURSE_DMG 點傷害、再抽一張。【好兄弟】是衍生物 ghost。
const NIGHT_ROUND := 6
const CURSE_DMG := 2
const CURSE_CARD := "joss"

const CLS_COLOR := {
	neutral = "c9d6df",
	chicken = "ffb38a",
	boba = "dcc1a0",
	tofu = "c8e6b0",
	ice = "b5d9ff",
	goldfish = "f5b5c8",
	wok = "f2d76b",
}

## 所有卡片。內建的寫在這裡；卡牌工作室做的自訂卡在啟動時由 load_custom() 加進來，所以這是變數不是常數。
static var CARDS: Dictionary = {
	# ---- 衍生物（沒有 rar：抽不到，也不能放進牌組） ----
	pearl = {name = "珍珠", art = "⚫", cost = 0, type = "minion", atk = 1, hp = 1, cls = "boba"},
	lil = {name = "鍋貼小弟", art = "🥟", cost = 1, type = "minion", atk = 1, hp = 1},
	doll = {name = "小布偶", art = "🧸", cost = 1, type = "minion", atk = 1, hp = 1, doll = true},
	big_doll = {name = "大布偶", art = "🧸", cost = 3, type = "minion", atk = 3, hp = 3, doll = true},
	ghost = {name = "好兄弟", art = "👻", cost = 0, type = "minion", atk = 1, hp = 1},
	joss = {name = "冥紙", art = "📜", cost = 0, type = "spell", curse = true, play = [],
		text = "抽到時自動發動：你的攤販受到 2 點傷害，然後再抽 1 張牌。"},
	coin = {name = "紅包", art = "🧧", cost = 0, type = "spell", text = "本回合多得到 1 枚銅板。",
		play = {op = "gain_coin", n = 1}},

	# ---- 領域：打出後留在場上，改變雙方的規則（規則清單在 FIELDS；一副牌組只能帶一張） ----
	fd_crowd = {name = "人潮洶湧", art = "🏮", rar = 0, cost = 3, type = "field", field = {k = "draw", n = 1},
		text = "雙方在自己的回合開始時，多抽 1 張牌。"},
	fd_blackout = {name = "夜市大停電", art = "🕯", rar = 1, cost = 2, type = "field", field = {k = "no_power"},
		text = "雙方都不能使用攤販能力。"},
	# 攤販專用的領域：只有那位攤販能帶，規則一樣對雙方有效。
	# 【登場】只有打出來的人拿得到：規則是對手的回合先享受到，沒有這個小好處，模擬起來跟廢牌一樣（2026-12-20 量過）。
	fd_smoke = {name = "油煙瀰漫", art = "💨", rar = 2, cost = 2, type = "field", cls = "chicken", field = {k = "spell_burn", n = 1},
		battlecry = {op = "draw", n = 1}, text = "【登場】抽一張牌。\n每打出一張法術，對對方攤販造成 1 點傷害（紅包不算）。"},
	fd_twin = {name = "買一送一", art = "🧋", rar = 2, cost = 2, type = "field", cls = "boba", field = {k = "twin", n = 2},
		battlecry = {op = "summon", id = "pearl", count = 2}, text = "【登場】召喚兩顆珍珠。\n雙方每回合打出的第一個 2 費以下手下，再多召喚一個。"},
	fd_kitchen = {name = "阿嬤的灶腳", art = "🍲", rar = 2, cost = 2, type = "field", cls = "tofu", field = {k = "heal_up", n = 2},
		text = "雙方每次回復生命時，多回復 2 點。"},
	fd_frost = {name = "零下夜市", art = "🧊", rar = 2, cost = 4, type = "field", cls = "ice", field = {k = "brittle", n = 2},
		text = "被【凍結】的手下受到的傷害 +2。"},
	fd_pond = {name = "水池大亂", art = "🐟", rar = 3, cost = 3, type = "field", cls = "goldfish", field = {k = "swap_draw"},
		battlecry = {op = "copy_deck", n = 1}, text = "【登場】複製對手牌庫裡的一張牌。\n雙方回合開始抽的牌，改從對方的牌庫抽。"},
	fd_lids = {name = "人手一鍋", art = "🥘", rar = 2, cost = 2, type = "field", cls = "wok", field = {k = "lid"},
		battlecry = {op = "summon", id = "friedrice", count = 1}, text = "【登場】召喚一個蛋炒飯小兵。\n所有手下上場時獲得【鍋蓋】。"},

	# ---- 中立手下 ----
	cat = {name = "夜市野貓", art = "🐈", rar = 0, cost = 1, type = "minion", atk = 1, hp = 1, kw = ["charge"]},
	oyster = {name = "蚵仔小兵", art = "🦪", rar = 0, cost = 1, type = "minion", atk = 1, hp = 3},
	fish = {name = "撈金魚小弟", art = "🐟", rar = 0, cost = 2, type = "minion", atk = 1, hp = 2,
		text = "【登場】抽一張牌。", battlecry = {op = "draw", n = 1}},
	egg = {name = "滷蛋衛兵", art = "🥚", rar = 0, cost = 2, type = "minion", atk = 1, hp = 4, kw = ["taunt"]},
	corn = {name = "烤玉米戰士", art = "🌽", rar = 0, cost = 2, type = "minion", atk = 3, hp = 2},
	bomb = {name = "地瓜球炸彈", art = "🍠", rar = 1, cost = 2, type = "minion", atk = 2, hp = 1,
		text = "【收攤】對一個隨機敵人造成 2 點傷害。", deathrattle = {op = "damage_random_enemy", n = 2, shot = "ball"}},
	dumpling = {name = "鍋貼兄弟", art = "🥟", rar = 0, cost = 3, type = "minion", atk = 2, hp = 3,
		text = "【登場】召喚一個 1/1 的鍋貼小弟。", battlecry = {op = "summon", id = "lil", count = 1}},
	sausage = {name = "香腸伯", art = "🌭", rar = 1, cost = 3, type = "minion", atk = 3, hp = 2,
		text = "【登場】造成 1 點傷害。", target = "any", ai = {kind = "damage", n = 1},
		battlecry = {op = "damage_target", n = 1, shot = "sausage"}},
	teppan = {name = "鐵板燒師傅", art = "🥘", rar = 1, cost = 3, type = "minion", atk = 2, hp = 4,
		text = "【打烊】對敵方英雄造成 1 點傷害。", end_turn = {op = "damage_enemy_hero", n = 1, shot = "fire"}},
	stick = {name = "糖葫蘆刺客", art = "🍡", rar = 0, cost = 3, type = "minion", atk = 3, hp = 1, kw = ["charge"]},
	mochi = {name = "麻糬力士", art = "🍙", rar = 0, cost = 4, type = "minion", atk = 4, hp = 5},
	ring = {name = "套圈圈老闆", art = "🎯", rar = 1, cost = 4, type = "minion", atk = 3, hp = 5, kw = ["taunt"]},
	guard = {name = "夜市管理員", art = "👮", rar = 2, cost = 5, type = "minion", atk = 3, hp = 3,
		text = "【登場】你的其他手下 +1/+1。", battlecry = {op = "buff_others", a = 1, h = 1}},
	omelet = {name = "蚵仔煎盾衛", art = "🍳", rar = 2, cost = 5, type = "minion", atk = 4, hp = 4, kw = ["taunt", "shield"]},
	steak = {name = "牛排大胃王", art = "🥩", rar = 1, cost = 6, type = "minion", atk = 6, hp = 7},
	bao = {name = "巨無霸割包", art = "🍔", rar = 2, cost = 7, type = "minion", atk = 6, hp = 8, kw = ["taunt"]},
	dragon = {name = "舞龍舞獅", art = "🐲", rar = 3, cost = 8, type = "minion", atk = 7, hp = 7,
		text = "【登場】對所有敵方手下造成 2 點傷害。", battlecry = {op = "damage_enemy_minions", n = 2, shot = "wave_quake"}},

	stinky = {name = "臭豆腐小兵", art = "🧈", rar = 0, cost = 2, type = "minion", atk = 2, hp = 3},
	eggcake = {name = "雞蛋糕寶寶", art = "🧁", rar = 0, cost = 1, type = "minion", atk = 2, hp = 1},
	ramune = {name = "彈珠汽水槍手", art = "🍾", rar = 0, cost = 3, type = "minion", atk = 2, hp = 2,
		text = "【登場】對一個隨機敵人造成 2 點傷害。", battlecry = {op = "damage_random_enemy", n = 2, shot = "marble"}},
	lottery = {name = "抽獎機", art = "🎰", rar = 1, cost = 3, type = "minion", atk = 0, hp = 4,
		text = "【打烊】抽一張牌。", end_turn = {op = "draw", n = 1}},
	squid = {name = "烤魷魚船長", art = "🦑", rar = 2, cost = 5, type = "minion", atk = 5, hp = 4, kw = ["charge"]},
	elder = {name = "臭豆腐長老", art = "🧙", rar = 3, cost = 6, type = "minion", atk = 4, hp = 6, kw = ["taunt"],
		text = "【打烊】對所有敵人造成 1 點傷害。", end_turn = {op = "damage_all_enemies", n = 1, shot = "wave_stink"}},
	fortune = {name = "財神爺", art = "🤑", rar = 4, cost = 7, type = "minion", atk = 5, hp = 7,
		text = "【登場】你的銅板上限變成 10，並抽 2 張牌。", battlecry = [{op = "max_coins", n = 10}, {op = "draw", n = 2}]},

	# ---- 明星夜市戰役限定（series = "war"：卡包抽不到、屑屑換不到，只能打戰役拿到；only 是哪一章，見 story.gd 的 WARS） ----
	nx_yolk = {name = "鹹蛋黃", art = "🟠", cost = 1, type = "minion", atk = 1, hp = 1},
	nx_taro = {name = "蛋黃芋餅", art = "🟣", rar = 1, cost = 3, type = "minion", atk = 2, hp = 3, kw = ["shield"], series = "war", only = "ningxia",
		text = "【收攤】召喚一個 1/1 的鹹蛋黃。", deathrattle = {op = "summon", id = "nx_yolk", count = 1}},
	nx_belt = {name = "迴轉蚵仔煎", art = "🍳", rar = 2, cost = 4, type = "minion", atk = 3, hp = 4, series = "war", only = "ningxia",
		text = "【登場】你這場每打出過 3 個手下，召喚一個蚵仔小兵（最多 3 個）。",
		battlecry = {op = "summon", id = "oyster", count = 1, cnt = "minion", per = 3, cap = 3}},
	nx_chef = {name = "千歲宴總舖師", art = "👨‍🍳", rar = 4, cost = 8, type = "minion", atk = 5, hp = 5, series = "war", only = "ningxia",
		text = "【登場】上菜！召喚蚵仔小兵、滷蛋衛兵、臭豆腐小兵和雞蛋糕寶寶各一個。",
		battlecry = [{op = "summon", id = "oyster", count = 1}, {op = "summon", id = "egg", count = 1},
			{op = "summon", id = "stinky", count = 1}, {op = "summon", id = "eggcake", count = 1}]},
	# 艋舺夜市篇
	bk_viper = {name = "小青蛇", art = "🐍", cost = 1, type = "minion", atk = 1, hp = 1, kw = ["poison"]},
	bk_tea = {name = "青草茶", art = "🍵", rar = 1, cost = 2, type = "minion", atk = 2, hp = 3, kw = ["lifesteal"], series = "war", only = "bangka"},
	bk_stew = {name = "藥燉排骨", art = "🍲", rar = 2, cost = 4, type = "minion", atk = 3, hp = 4, series = "war", only = "bangka",
		text = "【登場】補一補：你的其他手下 +0/+2。", battlecry = {op = "buff_others", a = 0, h = 2}},
	bk_snake = {name = "老蛇王", art = "🐍", rar = 4, cost = 7, type = "minion", atk = 5, hp = 6, series = "war", only = "bangka",
		text = "【登場】召喚兩條 1/1【有毒】的小青蛇。", battlecry = {op = "summon", id = "bk_viper", count = 2}},
	# 南機場夜市篇
	nj_dump = {name = "水餃", art = "🥟", cost = 1, type = "minion", atk = 1, hp = 1},
	nj_plane = {name = "紙飛機", art = "✈", cost = 1, type = "minion", atk = 1, hp = 1, kw = ["charge"]},
	nj_jiaozi = {name = "手工水餃", art = "🥟", rar = 1, cost = 2, type = "minion", atk = 2, hp = 2, series = "war", only = "airfield",
		text = "【登場】現包一顆：召喚一顆 1/1 的水餃。", battlecry = {op = "summon", id = "nj_dump", count = 1}},
	nj_stinky = {name = "現蒸臭豆腐", art = "♨", rar = 2, cost = 3, type = "minion", atk = 1, hp = 4, kw = ["taunt"], series = "war", only = "airfield",
		text = "【打烊】越蒸越香：獲得 +1 攻擊力。", end_turn = {op = "buff_self", a = 1, h = 0}},
	nj_captain = {name = "老機長", art = "🛩", rar = 4, cost = 6, type = "minion", atk = 4, hp = 5, series = "war", only = "airfield",
		text = "【登場】召喚三架 1/1【衝衝衝】的紙飛機。", battlecry = {op = "summon", id = "nj_plane", count = 3}},
	# 公館夜市篇
	gg_member = {name = "宵夜社社員", art = "🧑‍🎓", cost = 1, type = "minion", atk = 1, hp = 2, kw = ["taunt"]},
	gg_statue = {name = "裝置藝術", art = "🗿", cost = 2, type = "minion", atk = 0, hp = 5, kw = ["taunt"]},
	gg_pancake = {name = "蔥抓餅", art = "🫓", rar = 1, cost = 2, type = "minion", atk = 2, hp = 2, series = "war", only = "gongguan",
		text = "【收攤】趁熱吃：抽一張牌。", deathrattle = {op = "draw", n = 1}},
	gg_cat = {name = "舊書店的貓", art = "🐈", rar = 2, cost = 3, type = "minion", atk = 3, hp = 3, series = "war", only = "gongguan",
		text = "【登場】翻別人的書：複製對手牌庫裡的一張牌。", battlecry = {op = "copy_deck", n = 1}},
	gg_prez = {name = "萬年社長", art = "🎓", rar = 4, cost = 6, type = "minion", atk = 4, hp = 5, series = "war", only = "gongguan",
		text = "【登場】開社員大會：召喚兩位 1/2【擋路】的社員，抽 2 張牌。", battlecry = [{op = "summon", id = "gg_member", count = 2}, {op = "draw", n = 2}]},
	# 苗栗英才夜市篇
	ml_berry = {name = "大湖草莓", art = "🍓", rar = 1, cost = 2, type = "minion", atk = 3, hp = 2, kw = ["stealth"], series = "war", only = "miaoli",
		text = "【收攤】甜在心裡：你的英雄回復 2 點生命。", deathrattle = {op = "heal_hero", n = 2}},
	ml_woodlion = {name = "木雕小獅", art = "🦁", rar = 2, cost = 3, type = "minion", atk = 2, hp = 2, kw = ["taunt", "shield"], series = "war", only = "miaoli"},
	ml_granny = {name = "守甕阿婆", art = "🏺", rar = 4, cost = 6, type = "minion", atk = 4, hp = 5, series = "war", only = "miaoli",
		text = "【登場】開甕：之前的回合就在場上的其他友方手下，各 +2/+2。", battlecry = {op = "age", a = 2, h = 2}},
	# 新竹城隍廟篇
	hc_gongwan = {name = "摔貢丸", art = "🍡", rar = 1, cost = 2, type = "minion", atk = 2, hp = 2, series = "war", only = "hsinchu",
		text = "【登場】用力摔：造成 1 點傷害。", target = "any", ai = {kind = "damage", n = 1},
		battlecry = {op = "damage_target", n = 1, shot = "meatball"}},
	hc_persimmon = {name = "風乾柿餅", art = "🍊", rar = 2, cost = 3, type = "minion", atk = 2, hp = 4, series = "war", only = "hsinchu",
		text = "【打烊】越曬越甜：自己的攻擊力 +1。", end_turn = {op = "buff_self", a = 1, h = 0}},
	hc_mifen = {name = "米粉當家", art = "🌬", rar = 4, cost = 6, type = "minion", atk = 4, hp = 5, series = "war", only = "hsinchu",
		text = "【登場】起風了：把一個隨機的敵方手下吹回對手的手牌，然後抽一張牌。", battlecry = {op = "gust", n = 1}},
	# 中壢夜市篇
	zl_caibao = {name = "客家菜包", art = "🥟", rar = 1, cost = 2, type = "minion", atk = 2, hp = 3, kw = ["taunt"], series = "war", only = "zhongli",
		text = "【登場】包得飽飽的：你的英雄回復 2 點生命。", battlecry = {op = "heal_hero", n = 2}},
	zl_beefnoodle = {name = "加湯牛肉麵", art = "🍜", rar = 2, cost = 3, type = "minion", atk = 3, hp = 4, series = "war", only = "zhongli",
		text = "【打烊】加湯不加價：你的英雄回復 2 點生命。", end_turn = {op = "heal_hero", n = 2}},
	zl_sergeant = {name = "米干老班長", art = "🍲", rar = 4, cost = 5, type = "minion", atk = 4, hp = 5, series = "war", only = "zhongli",
		text = "【登場】吃飽了沒：你的其他手下生命 +2，你的英雄回復 4 點生命。", battlecry = {op = "feed", n = 2}},
	# 桃園夜市篇
	ty_shrimpcake = {name = "煎蝦餅", art = "🍤", rar = 1, cost = 2, type = "minion", atk = 2, hp = 2, series = "war", only = "taoyuan",
		text = "【登場】又酸又辣：讓一個友方手下攻擊力 +2。", target = "friendly_minion", ai = {kind = "buff"},
		battlecry = {op = "buff_target", a = 2, h = 0}},
	ty_scooter = {name = "外送機車", art = "🛵", rar = 2, cost = 4, type = "minion", atk = 4, hp = 4, kw = ["charge"], series = "war", only = "taoyuan"},
	ty_chief = {name = "夜市會長", art = "🚶", rar = 4, cost = 6, type = "minion", atk = 4, hp = 6, series = "war", only = "taoyuan",
		text = "【登場】每一攤我都認得：從別家攤販的牌裡拿 2 張到手上。", battlecry = {op = "guest", n = 2}},
	# 新店碧潭篇
	bt_rice = {name = "光明街油飯", art = "🍚", rar = 1, cost = 2, type = "minion", atk = 2, hp = 2, series = "war", only = "bitan",
		text = "【登場】補給：讓一個友方手下生命 +2。", target = "friendly_minion", ai = {kind = "buff"},
		battlecry = {op = "buff_target", a = 0, h = 2}},
	bt_boat = {name = "天鵝船", art = "🦢", rar = 2, cost = 3, type = "minion", atk = 2, hp = 2, series = "war", only = "bitan",
		text = "【登場】成雙成對：再召喚一艘 2/2 的天鵝船。", battlecry = {op = "summon", id = "bt_boat", count = 1}},
	bt_ferryman = {name = "擺渡人", art = "🚣", rar = 4, cost = 6, type = "minion", atk = 4, hp = 5, series = "war", only = "bitan",
		text = "【登場】送你過河：把一個敵方手下送回對手的手牌。", target = "enemy_minion", ai = {kind = "bounce"},
		battlecry = {op = "bounce_target", shot = "wind"}},
	# 景美夜市篇
	jm_girl = {name = "米粉湯孫女", art = "👧", cost = 2, type = "minion", atk = 2, hp = 2},
	jm_dad = {name = "米粉湯阿爸", art = "👨", cost = 3, type = "minion", atk = 3, hp = 3,
		text = "【收攤】女兒接手：召喚 2/2 的米粉湯孫女。", deathrattle = {op = "summon", id = "jm_girl", count = 1}},
	jm_bao = {name = "生煎包", art = "🥟", rar = 1, cost = 2, type = "minion", atk = 2, hp = 2, kw = ["shield"], series = "war", only = "jingmei"},
	jm_skewer = {name = "炭烤雞腿串", art = "🍢", rar = 2, cost = 3, type = "minion", atk = 2, hp = 3, series = "war", only = "jingmei",
		text = "【登場】炭火噴濺：造成 2 點傷害。", target = "any", ai = {kind = "damage", n = 2},
		battlecry = {op = "damage_target", n = 2, shot = "fire"}},
	jm_grandpa = {name = "米粉湯阿公", art = "👴", rar = 4, cost = 5, type = "minion", atk = 4, hp = 5, series = "war", only = "jingmei",
		text = "【收攤】兒子接手：召喚 3/3 的米粉湯阿爸。阿爸收攤後，換 2/2 的孫女接手。", deathrattle = {op = "summon", id = "jm_dad", count = 1}},
	# 戰役關卡用的領域（沒有 rar：不能收藏，只會出現在關卡裡）
	fd_glass = {name = "玻璃工坊", art = "🔥", cost = 2, type = "field", field = {k = "lid"},
		text = "所有手下上場時獲得【鍋蓋】。"},
	fd_sweetsoup = {name = "甜湯鍋", art = "🍲", cost = 2, type = "field", field = {k = "heal_up", n = 2},
		text = "雙方每次回復生命時，多回復 2 點。"},
	fd_bigpot = {name = "大鼎", art = "🥘", cost = 2, type = "field", field = {k = "lid"},
		text = "所有手下上場時獲得【鍋蓋】。"},
	fd_poe = {name = "擲筊", art = "🌙", cost = 3, type = "field", field = {k = "gamble", n = 2},
		text = "自己的回合開始時擲骰子。1～2：英雄受到 2 點傷害；3～4：抽 1 張牌；5～6：獲得 2 枚銅板。"},
	fd_twobowl = {name = "兩種湯頭", art = "🥣", cost = 2, type = "field", field = {k = "twin", n = 2},
		text = "雙方每回合打出的第一個 2 費以下手下，再多召喚一個。"},
	fd_smokehouse = {name = "煙燻爐", art = "♨", cost = 2, type = "field", field = {k = "spell_burn", n = 1},
		text = "每打出一張法術，對對方攤販造成 1 點傷害（紅包不算）。"},
	fd_books = {name = "舊書店", art = "📚", cost = 2, type = "field", field = {k = "no_power"},
		text = "雙方都不能使用攤販能力。"},
	fd_stairs = {name = "旋轉樓梯", art = "🌀", cost = 3, type = "field", field = {k = "swap_draw"},
		text = "雙方回合開始抽的牌，改從對方的牌庫抽。"},
	fd_pinball = {name = "懷舊彈珠台", art = "🎱", cost = 3, type = "field", field = {k = "gamble", n = 2},
		text = "自己的回合開始時擲骰子。1～2：英雄受到 2 點傷害；3～4：抽 1 張牌；5～6：獲得 2 枚銅板。"},

	# ---- 中立法術 ----
	bigger = {name = "加大份量", art = "🍚", rar = 0, cost = 2, type = "spell", text = "使一個手下 +2/+2。",
		target = "minion", ai = {kind = "buff"}, play = {op = "buff_target", a = 2, h = 2}},
	sample = {name = "試吃大會", art = "🍢", rar = 1, cost = 3, type = "spell", text = "抽 2 張牌。",
		play = {op = "draw", n = 2}},
	sale = {name = "跳樓大拍賣", art = "📢", rar = 2, cost = 4, type = "spell", text = "對所有敵方手下造成 2 點傷害。",
		ai_cond = "enemy_min2", play = {op = "damage_enemy_minions", n = 2, spell = true, shot = "wave_flyer"}},
	takeout = {name = "打包帶走", art = "🥡", rar = 2, cost = 5, type = "spell", text = "消滅一個手下。",
		target = "minion", ai = {kind = "destroy"}, play = {op = "destroy_target", shot = "@takeout"}},

	fireworks = {name = "夜市煙火秀", art = "🎆", rar = 3, cost = 7, type = "spell", text = "對所有手下造成 4 點傷害。",
		ai_cond = "fireworks", play = {op = "damage_all_minions", n = 4, spell = true, shot = "wave_boom"}},

	# ---- 雞排阿伯 ----
	pepper = {name = "撒胡椒", art = "🧂", rar = 0, cost = 1, type = "spell", cls = "chicken", text = "造成 2 點傷害。",
		target = "any", ai = {kind = "damage", n = 2, spell = true}, play = {op = "damage_target", n = 2, spell = true, shot = "pepper"}},
	apprentice = {name = "雞排學徒", art = "🐣", rar = 0, cost = 2, type = "minion", atk = 2, hp = 3, cls = "chicken",
		text = "【重口味】你的法術傷害 +1。", spell_power = 1},
	cutlet = {name = "爆漿雞排", art = "🍗", rar = 1, cost = 4, type = "spell", cls = "chicken", text = "造成 6 點傷害。",
		target = "any", ai = {kind = "damage", n = 6, spell = true}, play = {op = "damage_target", n = 6, spell = true, shot = "@cutlet"}},
	chili = {name = "噴火辣椒王", art = "🌶", rar = 1, cost = 4, type = "minion", atk = 4, hp = 4, cls = "chicken",
		text = "【登場】造成 3 點傷害。", target = "any", ai = {kind = "damage", n = 3},
		battlecry = {op = "damage_target", n = 3, shot = "fire"}},
	fryer = {name = "油鍋大爆炸", art = "💥", rar = 2, cost = 5, type = "spell", cls = "chicken", text = "對所有敵人造成 3 點傷害。",
		ai_cond = "fryer", play = {op = "damage_all_enemies", n = 3, spell = true, shot = "wave_fire"}},

	nugget = {name = "香雞塊小隊", art = "🍗", rar = 1, cost = 3, type = "minion", atk = 3, hp = 3, cls = "chicken",
		text = "【登場】對敵方英雄造成 2 點傷害。", battlecry = {op = "damage_enemy_hero", n = 2, shot = "ball"}},
	sparks = {name = "油花四濺", art = "✨", rar = 2, cost = 2, type = "spell", cls = "chicken", text = "隨機對敵人造成 1 點傷害，共 4 次。",
		play = {op = "damage_random_enemy", n = 1, times = 4, spell = true, shot = "oil"}},
	master = {name = "鹹酥雞大師", art = "👨‍🍳", rar = 3, cost = 5, type = "minion", atk = 4, hp = 5, cls = "chicken",
		text = "【重口味】你的法術傷害 +2。", spell_power = 2},
	inferno = {name = "地獄辣雞排王", art = "👹", rar = 4, cost = 8, type = "minion", atk = 7, hp = 7, cls = "chicken",
		text = "【登場】對所有敵人造成 3 點傷害。", battlecry = {op = "damage_all_enemies", n = 3, shot = "wave_fire"}},

	# ---- 珍奶女王 ----
	shaker = {name = "搖搖杯店員", art = "🥤", rar = 0, cost = 2, type = "minion", atk = 2, hp = 2, cls = "boba",
		text = "【登場】召喚一顆 1/1 的珍珠。", battlecry = {op = "summon", id = "pearl", count = 1}},
	army = {name = "珍珠大軍", art = "🧋", rar = 1, cost = 2, type = "spell", cls = "boba", text = "召喚三顆 1/1 的珍珠。",
		ai_cond = "board_room", play = {op = "summon", id = "pearl", count = 3}},
	sugar = {name = "全糖加持", art = "🍬", rar = 1, cost = 2, type = "spell", cls = "boba", text = "你的所有手下 +1/+1。",
		ai_cond = "own_min2", play = {op = "buff_all", a = 1, h = 1}},
	bouncer = {name = "波霸保鑣", art = "😎", rar = 0, cost = 3, type = "minion", atk = 3, hp = 5, cls = "boba", kw = ["taunt"]},
	giant = {name = "黑糖巨人", art = "🗿", rar = 2, cost = 5, type = "minion", atk = 4, hp = 4, cls = "boba",
		text = "【登場】你每有一個其他手下，就 +1/+1。抽一張牌。", battlecry = [{op = "buff_self_per_other"}, {op = "draw", n = 1}]},

	coconut = {name = "椰果小妹", art = "🧊", rar = 1, cost = 1, type = "minion", atk = 1, hp = 2, cls = "boba",
		text = "【登場】使一個友方手下 +1/+1。", target = "friendly_minion", ai = {kind = "buff"},
		battlecry = {op = "buff_target", a = 1, h = 1}},
	robot = {name = "手搖杯機器人", art = "🤖", rar = 2, cost = 4, type = "minion", atk = 3, hp = 4, cls = "boba",
		text = "【打烊】召喚一顆 1/1 的珍珠。", end_turn = {op = "summon", id = "pearl", count = 1}},
	general = {name = "珍珠將軍", art = "🎖", rar = 3, cost = 5, type = "minion", atk = 4, hp = 4, cls = "boba",
		text = "【登場】你的其他手下 +2/+2。", ai_cond = "own_min2", battlecry = {op = "buff_others", a = 2, h = 2}},
	flood = {name = "千珠齊發", art = "🌊", rar = 4, cost = 8, type = "spell", cls = "boba", text = "召喚珍珠直到場上放滿，然後你的所有手下 +2/+2。",
		play = [{op = "summon", id = "pearl", count = 7}, {op = "buff_all", a = 2, h = 2}]},

	# ---- 豆花阿嬤 ----
	grandkid = {name = "粉圓孫子", art = "👶", rar = 0, cost = 2, type = "minion", atk = 2, hp = 3, cls = "tofu",
		text = "【打烊】你的英雄回復 2 點生命。", end_turn = {op = "heal_hero", n = 2}},
	douhua = {name = "愛心豆花", art = "🍮", rar = 0, cost = 2, type = "spell", cls = "tofu", text = "回復 4 點生命，並抽一張牌。",
		target = "any", ai = {kind = "heal", n = 4}, play = [{op = "heal_target", n = 4}, {op = "draw", n = 1}]},
	nag = {name = "阿嬤碎碎念", art = "💬", rar = 1, cost = 2, type = "spell", cls = "tofu", text = "把一個手下的攻擊力變成 1。",
		target = "minion", ai = {kind = "debuff"}, play = {op = "set_atk_target", n = 1, shot = "talk"}},
	ginger = {name = "薑汁護衛", art = "🍵", rar = 1, cost = 4, type = "minion", atk = 3, hp = 5, cls = "tofu", kw = ["taunt"],
		text = "【登場】你的英雄回復 2 點生命。", battlecry = {op = "heal_hero", n = 2}},
	cane = {name = "阿嬤的藤條", art = "🎋", rar = 2, cost = 7, type = "spell", cls = "tofu", text = "消滅所有攻擊力 4 以上的手下。",
		ai_cond = "cane", play = {op = "destroy_atk_ge", n = 4, shot = "wave_slash"}},
	redbean = {name = "紅豆湯圓", art = "🍡", rar = 1, cost = 3, type = "minion", atk = 2, hp = 4, cls = "tofu", kw = ["taunt"],
		text = "【收攤】你的英雄回復 3 點生命。", deathrattle = {op = "heal_hero", n = 3}},
	jelly = {name = "仙草凍結界", art = "🛡", rar = 2, cost = 3, type = "spell", cls = "tofu", text = "你的所有手下獲得【鍋蓋】。",
		ai_cond = "own_min2", play = {op = "give_shield_all"}},
	protector = {name = "粉圓大護法", art = "💂", rar = 3, cost = 6, type = "minion", atk = 5, hp = 7, cls = "tofu", kw = ["taunt"],
		text = "【登場】你的英雄回復 4 點生命。", battlecry = {op = "heal_hero", n = 4}},
	sage = {name = "豆花宗師", art = "🧓", rar = 4, cost = 8, type = "minion", atk = 5, hp = 8, cls = "tofu", kw = ["taunt", "shield"],
		text = "【打烊】你的英雄回復 3 點生命。", end_turn = {op = "heal_hero", n = 3}},

	# ---- 剉冰小妹：凍住對手，再收拾動不了的敵人 ----
	snowball = {name = "雪球", art = "⚪", rar = 0, cost = 1, type = "spell", cls = "ice", text = "造成 1 點傷害，並凍結目標。",
		target = "enemy", ai = {kind = "freeze", min = 2}, play = [{op = "damage_target", n = 1, spell = true, shot = "snow"}, {op = "freeze_target"}]},
	slushie = {name = "冰沙小弟", art = "🥤", rar = 0, cost = 2, type = "minion", atk = 2, hp = 2, cls = "ice",
		text = "【登場】凍結一個敵方手下。", target = "enemy_minion", ai = {kind = "freeze"}, battlecry = {op = "freeze_target", shot = "ice"}},
	shatter = {name = "敲冰塊", art = "🔨", rar = 1, cost = 2, type = "spell", cls = "ice", text = "消滅一個被凍結的敵方手下。",
		target = "frozen_enemy_minion", ai = {kind = "shatter"}, play = {op = "destroy_target", shot = "hammer"}},
	popsicle = {name = "冰棒衛兵", art = "🍦", rar = 1, cost = 3, type = "minion", atk = 2, hp = 4, cls = "ice", kw = ["taunt"],
		text = "【收攤】凍結一個隨機敵方手下。", deathrattle = {op = "freeze_random"}},
	coldwave = {name = "寒流來襲", art = "❄", rar = 2, cost = 4, type = "spell", cls = "ice", text = "對所有敵方手下造成 1 點傷害，然後凍結所有敵人。",
		ai_cond = "freeze_all", play = [{op = "damage_enemy_minions", n = 1, spell = true, shot = "wave_cold"}, {op = "freeze_enemies"}]},
	mangoice = {name = "芒果冰騎士", art = "🥭", rar = 1, cost = 4, type = "minion", atk = 4, hp = 4, cls = "ice",
		text = "【登場】對所有被凍結的敵人造成 2 點傷害。", battlecry = {op = "damage_frozen_enemies", n = 2, shot = "ice"}},
	icemachine = {name = "剉冰機", art = "⚙", rar = 2, cost = 3, type = "minion", atk = 2, hp = 4, cls = "ice",
		text = "【打烊】凍結一個隨機敵方手下。", end_turn = {op = "freeze_random"}},
	snowgiant = {name = "雪花冰巨人", art = "⛄", rar = 3, cost = 6, type = "minion", atk = 5, hp = 6, cls = "ice", kw = ["taunt"],
		text = "【登場】凍結所有敵人。抽一張牌。", battlecry = [{op = "freeze_enemies"}, {op = "draw", n = 1}]},
	icelord = {name = "八寶冰大帝", art = "👑", rar = 4, cost = 8, type = "minion", atk = 6, hp = 7, cls = "ice",
		text = "【登場】凍結所有敵人。\n【打烊】被凍結的敵人受到 2 點傷害。",
		battlecry = {op = "freeze_enemies"}, end_turn = {op = "damage_frozen_enemies", n = 2, shot = "ice"}},

	# ---- 撈金魚老闆：把對手的牌和手下撈過來 ----
	scoopkid = {name = "撈魚小鬼", art = "🧒", rar = 0, cost = 2, type = "minion", atk = 2, hp = 2, cls = "goldfish",
		text = "【登場】從對手的牌庫撈走一張牌。", battlecry = {op = "steal_deck", n = 1}},
	papernet = {name = "紙網", art = "🥅", rar = 0, cost = 2, type = "spell", cls = "goldfish", text = "把一個手下撈回主人的手牌。",
		target = "minion", ai = {kind = "bounce"}, play = {op = "bounce_target", shot = "net"}},
	bigscoop = {name = "大撈特撈", art = "🪣", rar = 1, cost = 4, type = "spell", cls = "goldfish", text = "從對手的手牌和牌庫各撈走一張牌。",
		ai_cond = "steal_hand", play = [{op = "steal_hand", n = 1}, {op = "steal_deck", n = 1}]},
	blackfish = {name = "黑金魚打手", art = "🐡", rar = 1, cost = 4, type = "minion", atk = 3, hp = 4, cls = "goldfish",
		text = "【登場】如果你的手牌比對手多，獲得 +1/+1。", battlecry = {op = "buff_self_if", a = 1, h = 1, cond = "hand_more"}},
	sweepnet = {name = "一網打盡", art = "🕸", rar = 2, cost = 5, type = "spell", cls = "goldfish", text = "把所有敵方手下撈回對手的手牌。",
		ai_cond = "bounce_all", play = {op = "bounce_enemies", shot = "net"}},
	abacus = {name = "算盤金魚", art = "🧮", rar = 1, cost = 2, type = "minion", atk = 2, hp = 3, cls = "goldfish",
		text = "【登場】如果你的手牌比對手多，本回合多得到 1 枚銅板。", battlecry = {op = "coin_if", n = 1, cond = "hand_more"}},
	dragoneye = {name = "龍睛金魚", art = "🐠", rar = 2, cost = 4, type = "minion", atk = 4, hp = 5, cls = "goldfish",
		text = "【登場】複製對手牌庫裡的一張牌，放進你的手牌。", battlecry = {op = "copy_deck", n = 1}},
	champion = {name = "撈魚冠軍", art = "🏆", rar = 3, cost = 5, type = "minion", atk = 4, hp = 4, cls = "goldfish",
		text = "【登場】隨機把一個攻擊力 3 以下的敵方手下撈過來，變成你的。", battlecry = {op = "steal_minion", n = 3}},
	koi = {name = "黃金錦鯉王", art = "🎏", rar = 4, cost = 7, type = "minion", atk = 4, hp = 4, cls = "goldfish", kw = ["taunt"],
		text = "【登場】你每有一張手牌，就 +1/+1。", battlecry = {op = "buff_self_per_hand"}},

	# ---- 熱炒大哥：手下蓋著鍋蓋衝出去 ----
	friedrice = {name = "蛋炒飯小兵", art = "🍛", rar = 0, cost = 1, type = "minion", atk = 2, hp = 1, cls = "wok", kw = ["shield"]},
	highfire = {name = "大火快炒", art = "🔥", rar = 0, cost = 1, type = "spell", cls = "wok", text = "使一個友方手下 +2 攻擊力，並解除凍結。",
		target = "friendly_minion", ai = {kind = "buff"}, play = [{op = "buff_target", a = 2, h = 0}, {op = "thaw_target"}]},
	kungpao = {name = "宮保辣子兵", art = "🌶", rar = 1, cost = 3, type = "minion", atk = 3, hp = 2, cls = "wok", kw = ["charge", "shield"]},
	noodle = {name = "炒麵打手", art = "🍜", rar = 1, cost = 2, type = "minion", atk = 2, hp = 2, cls = "wok",
		text = "【登場】使一個友方手下獲得【鍋蓋】。", target = "friendly_minion", ai = {kind = "shield"},
		battlecry = {op = "give_shield_target"}},
	stirfry = {name = "爆炒", art = "🍳", rar = 2, cost = 3, type = "spell", cls = "wok", text = "你有【鍋蓋】的手下 +2/+2。",
		ai_cond = "shield2", play = {op = "buff_shielded", a = 2, h = 2}},
	waitress = {name = "點菜小妹", art = "📝", rar = 1, cost = 3, type = "minion", atk = 3, hp = 3, cls = "wok",
		text = "【登場】你每有一個有【鍋蓋】的手下，就抽一張牌。", battlecry = {op = "draw_per_shield"}},
	ironwok = {name = "鐵鍋師傅", art = "🥘", rar = 2, cost = 4, type = "minion", atk = 3, hp = 5, cls = "wok", kw = ["shield"],
		text = "【打烊】重新獲得【鍋蓋】。", end_turn = {op = "shield_self"}},
	bosslady = {name = "熱炒店老闆娘", art = "👩‍🍳", rar = 3, cost = 6, type = "minion", atk = 5, hp = 5, cls = "wok",
		text = "【登場】你的所有手下獲得【鍋蓋】，其他手下再 +1/+1。", battlecry = [{op = "give_shield_all"}, {op = "buff_others", a = 1, h = 1}]},
	wokking = {name = "鑊氣之王", art = "🤴", rar = 4, cost = 8, type = "minion", atk = 6, hp = 6, cls = "wok", kw = ["charge", "shield"],
		text = "【打烊】你的所有手下獲得【鍋蓋】。", end_turn = {op = "give_shield_all"}},
}

static var HEROES: Dictionary = {
	chicken = {
		name = "雞排阿伯", art = "👴", style = "火力型：用法術和直接傷害把對手烤熟。",
		power = {name = "彈油", art = "🔥", img = "power_oil", cost = 2, text = "造成 1 點傷害。", target = "any",
			ai = {kind = "damage", n = 1}, eff = {op = "damage_target", n = 1}},
		deck = [["pepper", 2], ["apprentice", 2], ["cutlet", 2], ["chili", 2], ["fryer", 2],
			["nugget", 2], ["sparks", 2], ["corn", 2], ["fish", 2], ["sausage", 2], ["stick", 2],
			["mochi", 2], ["teppan", 2], ["steak", 1], ["master", 1], ["inferno", 1], ["dragon", 1]],
		starter = ["pepper", "apprentice", "cutlet", "chili", "cat", "corn", "fish", "stick", "bomb", "sausage",
			"mochi", "teppan", "steak", "eggcake", "dumpling"],
	},
	boba = {
		name = "珍奶女王", art = "👸", style = "鋪場型：用滿場的珍珠配上強化淹沒對手。",
		power = {name = "加料", art = "⚫", img = "pearl", cost = 2, text = "召喚一顆 1/1 的珍珠。",
			eff = {op = "summon", id = "pearl", count = 1}},
		deck = [["shaker", 2], ["army", 2], ["sugar", 2], ["bouncer", 2], ["giant", 2],
			["coconut", 2], ["oyster", 2], ["egg", 2], ["dumpling", 2], ["bigger", 2], ["guard", 2],
			["ring", 2], ["fish", 2], ["omelet", 1], ["robot", 1], ["general", 1], ["dragon", 1]],
		starter = ["shaker", "bouncer", "army", "sugar", "oyster", "cat", "egg", "dumpling", "bigger", "fish",
			"ring", "mochi", "eggcake", "stick", "steak"],
	},
	tofu = {
		name = "豆花阿嬤", art = "👵", style = "續戰型：靠回血、擋路和清場把比賽拖到後期。",
		power = {name = "呷飽未", art = "🥣", img = "power_bowl", cost = 2, text = "回復 2 點生命。", target = "any",
			ai = {kind = "heal", n = 2}, eff = {op = "heal_target", n = 2}},
		deck = [["grandkid", 2], ["douhua", 2], ["nag", 2], ["ginger", 2], ["cane", 2],
			["egg", 2], ["fish", 2], ["sausage", 2], ["sample", 2], ["sale", 2], ["ring", 2],
			["takeout", 2], ["omelet", 2], ["steak", 1], ["protector", 1], ["sage", 1], ["dragon", 1]],
		starter = ["grandkid", "douhua", "nag", "ginger", "egg", "fish", "sausage", "sample", "ring", "oyster",
			"mochi", "steak", "teppan", "cat", "eggcake"],
	},
	ice = {
		name = "剉冰小妹", art = "🍧", style = "冰凍型：把對手的手下凍住，再收拾動不了的敵人。",
		power = {name = "冰鎮", art = "❄", img = "power_ice", cost = 2, text = "凍結一個敵人。", target = "enemy",
			ai = {kind = "freeze", min = 2}, eff = {op = "freeze_target"}},
		deck = [["snowball", 2], ["slushie", 2], ["shatter", 2], ["popsicle", 2], ["coldwave", 2], ["mangoice", 2], ["icemachine", 2],
			["egg", 2], ["fish", 2], ["sausage", 2], ["teppan", 2], ["ring", 2],
			["omelet", 1], ["steak", 1], ["takeout", 1], ["snowgiant", 1], ["icelord", 1], ["dragon", 1]],
		starter = ["snowball", "slushie", "shatter", "popsicle", "oyster", "egg", "fish", "eggcake", "sausage", "teppan",
			"ramune", "mochi", "ring", "steak", "sample"],
	},
	goldfish = {
		name = "撈金魚老闆", art = "🐟", style = "撈牌型：把對手的牌和手下撈過來，手牌永遠比對手多。",
		power = {name = "撈一把", art = "🥅", img = "power_net", cost = 3, text = "複製對手牌庫裡的一張牌，放進你的手牌。",
			ai_cond = "steal_deck", eff = {op = "copy_deck", n = 1}},
		deck = [["scoopkid", 2], ["papernet", 2], ["bigscoop", 1], ["blackfish", 2], ["abacus", 2], ["dragoneye", 2], ["sweepnet", 1],
			["oyster", 2], ["egg", 2], ["stinky", 2], ["sausage", 2], ["mochi", 2], ["ring", 2],
			["omelet", 1], ["steak", 1], ["takeout", 1], ["champion", 1], ["koi", 1], ["dragon", 1]],
		starter = ["scoopkid", "papernet", "bigscoop", "blackfish", "oyster", "egg", "eggcake", "stinky", "dumpling", "sausage",
			"ramune", "mochi", "ring", "steak", "cat"],
	},
	wok = {
		name = "熱炒大哥", art = "🧑‍🍳", style = "快攻型：手下蓋著鍋蓋衝出去，換血永遠佔便宜。",
		power = {name = "蓋鍋蓋", art = "🛡", img = "power_lid", cost = 2, text = "使一個友方手下獲得【鍋蓋】。", target = "friendly_minion",
			ai = {kind = "shield"}, eff = {op = "give_shield_target"}},
		deck = [["friedrice", 2], ["highfire", 2], ["kungpao", 2], ["noodle", 2], ["stirfry", 2], ["waitress", 2], ["ironwok", 2],
			["cat", 2], ["eggcake", 2], ["corn", 2], ["stick", 2], ["dumpling", 2], ["bigger", 2],
			["squid", 1], ["omelet", 1], ["bosslady", 1], ["wokking", 1]],
		starter = ["friedrice", "highfire", "kungpao", "noodle", "cat", "eggcake", "corn", "stinky", "fish", "dumpling",
			"stick", "bigger", "mochi", "sausage", "steak"],
	},
}


## 電腦對手用的牌組。
static func deck_of(hero_id: String) -> Array:
	var out: Array = []
	for e in HEROES[hero_id].deck:
		for i in e[1]:
			out.append(e[0])
	return out


## 新玩家的基本牌組（每張 2 張）。
static func starter_of(hero_id: String) -> Array:
	var out: Array = []
	for id in HEROES[hero_id].starter:
		out.append(id)
		out.append(id)
	return out


## 2026-12-29 基本牌組多放了 1 費的卡。明星夜市戰役和攤販外傳每一關的難度是照原本那一副量出來的，
## 對手一變強整章都要重調，所以那兩個模式沿用原本的：這裡記著新卡 → 原本那一張。
const STARTER_WAS := {
	chicken = {eggcake = "ramune"},
	boba = {eggcake = "corn"},
	tofu = {cat = "bomb", eggcake = "bigger"},
	ice = {eggcake = "stinky"},
	goldfish = {eggcake = "corn", cat = "bigger"},
}


## 戰役和外傳用的基本牌組（2026-12-29 之前的那一副）。
static func starter_story(hero_id: String) -> Array:
	var was: Dictionary = STARTER_WAS.get(hero_id, {})
	var out: Array = []
	for id in HEROES[hero_id].starter:
		var old := str(was.get(id, id))
		out.append(old)
		out.append(old)
	return out


## 可以收藏的卡（不含衍生物）。group："neutral"＝共用，或攤販 id；series：卡包系列；留空＝全部。
## gifts：要不要包含戰役限定卡（只有圖鑑和編牌組要看到它們；卡包、兌換、三選一、黑白切、電腦的牌組都不會出現）。
## 依費用、稀有度、代號排序。
static func pool(group: String = "", series: String = "", gifts: bool = false) -> Array:
	var out: Array = []
	for id in CARDS:
		var d: Dictionary = CARDS[id]
		if not d.has("rar") or d.has("up") or d.get("token", false) or (d.has("only") and not gifts):
			continue
		if (group == "" or d.get("cls", "neutral") == group) and (series == "" or d.get("series", "base") == series):
			out.append(str(id))
	out.sort_custom(func(a: String, b: String) -> bool:
		var da: Dictionary = CARDS[a]
		var db: Dictionary = CARDS[b]
		if da.cost != db.cost:
			return da.cost < db.cost
		if da.rar != db.rar:
			return da.rar < db.rar
		return a < b)
	return out


## 戰役限定卡：只能打明星夜市戰役拿到（回傳哪一章；不是限定卡就是空字串）。
static func only_of(id: String) -> String:
	return str(CARDS[id].get("only", "")) if CARDS.has(id) else ""


static func rar_of(id: String) -> int:
	return CARDS[id].get("rar", 0)


## 一副牌組裡，這張卡最多能放幾張（領域卡和任務卡只要一張，收藏也收一張就算收滿）。
static func limit_of(id: String) -> int:
	if is_solo(id):
		return 1
	return RARITY[rar_of(id)].limit


static func is_field(id: String) -> bool:
	return CARDS.has(id) and CARDS[id].type == "field"


## 這副牌組裡的領域卡（沒有就是空字串）。
static func field_in(deck: Array) -> String:
	for id in deck:
		if is_field(str(id)):
			return str(id)
	return ""


## 一副牌組總共只能帶一張的類型：領域、任務和角色卡。
static func is_solo(id: String) -> bool:
	return CARDS.has(id) and ["field", "quest", "hero"].has(CARDS[id].type)


## 這副牌組裡，類型是 type 的第一張卡（沒有就是空字串）。
static func type_in(deck: Array, type: String) -> String:
	for id in deck:
		if CARDS.has(str(id)) and CARDS[str(id)].type == type:
			return str(id)
	return ""


## 這張卡是領域卡（或任務卡），而牌組裡已經有一張了：不管哪一張，一副牌組總共只能帶一張。
static func solo_full(deck: Array, id: String) -> bool:
	return is_solo(id) and type_in(deck, CARDS[id].type) != ""


## 這位攤販能不能用這張卡（共用卡大家都能用，專用卡只有指定的攤販能用）。
static func usable(id: String, hero_id: String) -> bool:
	if not CARDS.has(id) or not CARDS[id].has("rar"):
		return false
	var cls: String = CARDS[id].get("cls", "neutral")
	return cls == "neutral" or cls == hero_id


# ============================================================ 自訂卡片與卡包系列
# data/custom.json 由「卡牌工作室」（tools/studio）產生。
# 這裡負責讀進來、檢查每個欄位、補上電腦對手出牌需要的提示；有問題的卡會被跳過，不會讓遊戲壞掉。

## 卡包系列。第一個是內建的，其他由卡牌工作室定義。
static var SERIES: Array = [
	{id = "base", name = "夜市基本包", desc = "夜市裡最常見的攤販和小吃。", color = "b3261e", cover = "lantern"},
]

## 卡包封面的款式（圖在 art/pack，由 tools/gen_packs.py 畫）。系列沒指定時，先看名字裡有沒有對得上的字，再不然用代號挑一款。
const PACK_COVERS := [
	{id = "lantern", name = "憨燈籠"}, {id = "stall", name = "小吃攤"}, {id = "goldfish", name = "金魚池"},
	{id = "ice", name = "剉冰山"}, {id = "wok", name = "快炒鍋"}, {id = "firework", name = "夜空煙火"},
	{id = "animals", name = "動物幫"}, {id = "game", name = "遊戲攤"}, {id = "alley", name = "暗巷"},
	{id = "thief", name = "神偷幫"}, {id = "ghost", name = "怪談"},
]
const COVER_WORDS := [
	["ghost", "鬼怪談魂靈"],
	["thief", "偷盜賊"],
	["alley", "巷暗密"],
	["game", "戲骰獎"],
	["firework", "煙慶祭節"], ["goldfish", "魚撈水"], ["ice", "冰雪涼凍"], ["wok", "炒鍋辣火炸"], ["stall", "攤吃經典"], ["lantern", "燈廟"], ["animals", "動物貓狗鼠鴿"],
]


static func is_cover(id: String) -> bool:
	for c in PACK_COVERS:
		if c.id == id:
			return true
	return false


static func cover_of(ser: Dictionary) -> String:
	var want := str(ser.get("cover", ""))
	if is_cover(want):
		return want
	var sname := str(ser.get("name", ""))
	for row in COVER_WORDS:
		for ch in str(row[1]):
			if sname.contains(ch):
				return row[0]
	return PACK_COVERS[1 + absi(hash(str(ser.get("id", "")))) % (PACK_COVERS.size() - 1)].id

## 領域卡的規則（卡片的 field 欄位：k 是哪一條、n 是數字、id 是召喚誰）。text 裡的 {n}、{m} 會換成數字和手下。
## 加新的規則：這裡加一條，再到 main.gd 找 fld(" 補上效果、到 field_value() 補上電腦怎麼估它值多少。
const FIELDS := {
	draw = {label = "回合開始多抽牌", args = ["n"], max = 3, color = "8a3b1f", text = "雙方在自己的回合開始時，多抽 {n} 張牌。"},
	no_power = {label = "不能用攤販能力", args = [], color = "14131f", text = "雙方都不能使用攤販能力。"},
	cheap = {label = "每回合第一個手下比較便宜", args = ["n"], max = 3, color = "7a5a16", text = "雙方每回合打出的第一個手下，費用 -{n}。"},
	burn = {label = "回合結束時，所有手下受傷", args = ["n"], max = 5, color = "8a2a10", text = "每個回合結束時，所有手下受到 {n} 點傷害。"},
	chill = {label = "手下一上場就被凍結", args = [], color = "23508a", text = "所有手下一上場就被【凍結】。"},
	haste = {label = "手下上場時獲得衝衝衝", args = [], color = "a03a0c", text = "所有手下上場時獲得【衝衝衝】。"},
	spawn = {label = "回合結束時，召喚手下", args = ["n"], max = 3, id = true, color = "2f5a34", text = "雙方在自己的回合結束時，召喚 {n} 個 {m}。"},
	garbage = {label = "回合結束時，消滅生命最低的手下", args = [], color = "3c4a2a", text = "每個回合結束時，消滅場上生命最低的一個手下。"},
	luck = {label = "所有骰子點數增加", args = ["n"], max = 5, color = "5a2a86", text = "雙方擲的骰子點數 +{n}（最多 6 點）。"},
	gamble = {label = "回合開始擲骰子賭運氣", args = ["n"], max = 5, color = "6a1240",
		text = "自己的回合開始時擲骰子。1～2：英雄受到 {n} 點傷害；3～4：抽 1 張牌；5～6：獲得 {n} 枚銅板。"},
	spell_burn = {label = "打出法術時，對方攤販受傷", args = ["n"], max = 5, color = "6b5230", text = "每打出一張法術，對對方攤販造成 {n} 點傷害（紅包不算）。"},
	twin = {label = "每回合第一個便宜手下，多召喚一個", args = ["n"], max = 5, color = "8a5a34", text = "雙方每回合打出的第一個 {n} 費以下手下，再多召喚一個。"},
	heal_up = {label = "回復生命時，多回復一些", args = ["n"], max = 5, color = "8a4a3a", text = "雙方每次回復生命時，多回復 {n} 點。"},
	brittle = {label = "被凍結的手下更怕痛", args = ["n"], max = 5, color = "1d3f6e", text = "被【凍結】的手下受到的傷害 +{n}。"},
	swap_draw = {label = "回合開始改抽對方的牌庫", args = [], color = "0f5a66", text = "雙方回合開始抽的牌，改從對方的牌庫抽。"},
	lid = {label = "手下上場時獲得鍋蓋", args = [], color = "4a4f5c", text = "所有手下上場時獲得【鍋蓋】。"},
}

## 效果積木。args：需要的數字；target：要指定目標（"any" 誰都行、"minion" 只能指定手下）；
## dmg：是傷害（放在法術裡會吃到【重口味】加成）；id：要指定召喚哪個手下；card：要指定一張卡（放進 id）；cond：要選一個條件（見 CONDS）。
const OPS := {
	damage_target = {args = ["n"], target = "any", dmg = true},
	heal_target = {args = ["n"], target = "any"},
	buff_target = {args = ["a", "h"], target = "minion"},
	destroy_target = {args = [], target = "minion"},
	set_atk_target = {args = ["n"], target = "minion"},
	damage_enemy_hero = {args = ["n"], dmg = true},
	damage_enemy_minions = {args = ["n"], dmg = true},
	damage_all_enemies = {args = ["n"], dmg = true},
	damage_all_minions = {args = ["n"], dmg = true},
	damage_random_enemy = {args = ["n", "times"], dmg = true},
	heal_hero = {args = ["n"]},
	draw = {args = ["n"]},
	gain_coin = {args = ["n"]},
	max_coins = {args = ["n"]},
	summon = {args = ["count"], id = true},
	buff_others = {args = ["a", "h"]},
	buff_all = {args = ["a", "h"]},
	buff_self_per_other = {args = []},
	destroy_atk_ge = {args = ["n"]},
	give_shield_all = {args = []},
	steal_hand = {args = ["n"]},
	steal_deck = {args = ["n"]},
	copy_deck = {args = ["n"]},
	freeze_target = {args = [], target = "any"},
	freeze_enemies = {args = []},
	coin_if = {args = ["n"], cond = true},
	buff_self = {args = ["a", "h"]},
	damage_random_minion = {args = ["n"], dmg = true},
	damage_own_others = {args = ["n"], dmg = true},
	steal_minion = {args = ["n"]},
	roll = {args = []},
	duel = {args = []},
	triple = {args = []},
	load_dice = {args = ["n"]},
	buff_dolls = {args = ["a", "h"]},
	destroy_random = {args = ["n"]},
	destroy_enemies = {args = []},
	pick = {args = [], from = true},
	copy_trig = {args = [], trig = true},
	negate = {args = [], trig = true},
	discard_all = {args = []},
	discard = {args = ["n"]},
	burn_deck = {args = ["n"]},
	give_card = {args = [], card = true},
	set_secret = {args = ["n"]},
	random_secret = {args = ["n"]},
	secret_buff = {args = ["a", "h"]},
	curse = {args = ["n"]},
}
## 三選一（pick）可以從哪裡挑（順序就是工作室選單的順序）。候選名單在 main.gd 的 pick_pool()。
const PICKS := {
	minion = "手下卡", spell = "法術卡", own = "你的攤販專用卡", foe = "對手的攤販專用卡", secret = "暗招卡",
	cheap = "2 費以下的卡", big = "6 費以上的卡", rare = "罕見以上的卡", deck = "你牌庫裡的卡", list = "指定的卡",
}
## 三選一「指定的卡」：那個效果自己帶一份名單（ids），可以取一個名字（pname，寫在說明和挑卡的畫面上）。
## 名單裡的卡勾了「不放進卡包」，就是只有這個三選一才拿得到的特殊卡。
const PICK_LIST_MAX := 12
const PICK_NAME_MAX := 8
const PICK_NAME := "特別的卡"
## 暗招：對手在他自己的回合做了什麼事，就自動翻開。trig：那件事是哪個手下或哪張牌做的（「那個手下」「那張牌」）；
## minion 可以對「那個手下」使用指定目標的效果，card 可以複製那張牌，stop 可以讓那件事失效。發動的地方在 main.gd，找 spring(" 就看得到。
const SECRETS := {
	atk_hero = {label = "對手攻擊你的英雄時", minion = true, stop = true},
	atk_minion = {label = "對手攻擊你的手下時", minion = true, stop = true},
	foe_minion = {label = "對手打出手下時", minion = true, card = true},
	foe_spell = {label = "對手打出法術時", card = true, stop = true},
	foe_power = {label = "對手使用攤販能力時"},
	foe_third = {label = "對手在一回合內打出第 3 張牌時"},
	my_death = {label = "對手的回合，你的手下陣亡時", card = true},
	low_hp = {label = "你的英雄要倒下時，留下 1 點生命並"},
	foe_first = {label = "對手打出這回合的第一張牌之後", card = true},
	foe_big = {label = "對手打出 5 費以上的牌之後", card = true},
	foe_swarm = {label = "對手打出手下後，場上有 3 個以上手下時", minion = true, card = true},
	foe_end = {label = "對手的回合結束時"},
}
const MAX_SECRETS := 6
## 任務：打出之後開始累積，{n} 是要做幾次。累積的地方在 main.gd，找 quest_tick(" 就看得到。
const QUESTS := {
	spell = {label = "打出法術", text = "打出 {n} 張法術", unit = "張"},
	minion = {label = "打出手下", text = "打出 {n} 個手下", unit = "個"},
	summon = {label = "手下上場（打出或召喚都算）", text = "讓 {n} 個手下上場", unit = "個"},
	attack = {label = "用手下攻擊", text = "用手下攻擊 {n} 次", unit = "次"},
	face = {label = "對敵方英雄造成傷害", text = "對敵方英雄造成 {n} 點傷害", unit = "點"},
	heal = {label = "回復生命", text = "回復 {n} 點生命", unit = "點"},
	freeze = {label = "凍結敵人", text = "凍結 {n} 個敵人", unit = "個"},
	steal = {label = "從對手那裡拿到牌（偷或複製）", text = "從對手那裡拿到 {n} 張牌", unit = "張"},
	dice = {label = "擲骰子", text = "擲 {n} 次骰子", unit = "次"},
	secret = {label = "設下暗招", text = "設下 {n} 個暗招", unit = "個"},
}
## 手氣：roll 擲一顆骰子；duel 雙方各擲一顆，自己比較大或平手算 6 點、輸了算 1 點；
## triple 擲三顆，點數算「最多有幾顆一樣」（都不一樣 1、兩顆同點 2、三顆同點 3）。
## 排在它們後面的效果可以多寫 lo、hi（點數在這個範圍才發動，沒寫就是都發動），
## 還有 dice（哪一個數字直接用骰子的點數，例如 dice = "n"）。一直算到下一次擲骰子為止。
const DICE_OPS := ["roll", "duel", "triple"]
const DICE_ARGS := ["n", "count", "times"]   # 可以改用點數的數字
const TRIGGER_KEYS := ["battlecry", "deathrattle", "end_turn", "on_roll", "on_flip", "play", "power"]   # power：角色卡換上的英雄能力
## coin_if 可以選的條件（順序就是工作室選單的順序）。判斷寫在 main.gd 的 cond_ok()。
const CONDS := {
	enemy_frozen = "有敵人被凍結",
	enemy_no_minion = "對手場上沒有手下",
	more_minions = "你的手下比對手多",
	fewer_minions = "你的手下比對手少",
	no_other = "你場上沒有其他手下",
	own_hurt = "你有受傷的手下",
	hand_fewer = "你的手牌比對手少",
	hand_more = "你的手牌比對手多",
	hp_lower = "你的英雄生命比對手低",
	has_secret = "你有蓋著的暗招",
	foe_secret = "對手有蓋著的暗招",
}
## 本場紀錄：這一局裡「你」做過幾次某件事（一局從頭算到尾，不會歸零）。label：這項紀錄的名字；did：說明文字用的句子，{n} 是次數。
## 效果可以多寫 cnt（看哪一項紀錄），再選一種用法：
##   per = N：每做過 N 次，效果就多一份（PER_ARGS 裡的數字乘上份數；一次都沒做過就沒有效果），cap 是最多算幾份；
##   need = N：做過 N 次以上才發動（數字不變）。
## 正在打出的這張牌、正在用的能力自己不算。累積的地方在 main.gd，找 note_did(" 就看得到；怎麼算份數看 cnt_times()。
const COUNTS := {
	secret = {label = "設下的暗招", unit = "個", did = "設下過 {n} 個暗招"},
	flip = {label = "翻開的暗招", unit = "個", did = "翻開過 {n} 個暗招"},
	spell = {label = "打出的法術", unit = "張", did = "打出過 {n} 張法術"},
	minion = {label = "打出的手下", unit = "個", did = "打出過 {n} 個手下"},
	power = {label = "用過的能力", unit = "次", did = "用過 {n} 次攤販能力"},
	dice = {label = "擲過的骰子", unit = "次", did = "擲過 {n} 次骰子"},
	pick = {label = "三選一", unit = "次", did = "做過 {n} 次三選一"},
	discard = {label = "捨棄的手牌", unit = "張", did = "捨棄過 {n} 張手牌"},
	steal = {label = "拿到對手的牌", unit = "張", did = "從對手那裡拿過 {n} 張牌"},
	freeze = {label = "凍結的敵人", unit = "個", did = "凍結過 {n} 個敵人"},
	attack = {label = "手下攻擊", unit = "次", did = "用手下攻擊過 {n} 次"},
	heal = {label = "回復的生命", unit = "點", did = "回復過 {n} 點生命"},
	died = {label = "陣亡的友方手下", unit = "個", did = "有 {n} 個友方手下陣亡"},
	kill = {label = "陣亡的敵方手下", unit = "個", did = "有 {n} 個敵方手下陣亡"},
	quest = {label = "完成的任務", unit = "個", did = "完成過 {n} 個任務"},
}
## 「每做過 N 次多一份」時，哪個效果的哪些數字要乘上份數。不在這裡的效果只能用「做過 N 次以上才發動」。
const PER_ARGS := {
	damage_target = ["n"], heal_target = ["n"], buff_target = ["a", "h"], damage_enemy_hero = ["n"], damage_enemy_minions = ["n"],
	damage_all_enemies = ["n"], damage_all_minions = ["n"], damage_random_enemy = ["times"], heal_hero = ["n"], draw = ["n"],
	gain_coin = ["n"], summon = ["count"], buff_others = ["a", "h"], buff_all = ["a", "h"], buff_self = ["a", "h"],
	damage_random_minion = ["n"], damage_own_others = ["n"], load_dice = ["n"], buff_dolls = ["a", "h"], destroy_random = ["n"],
	steal_hand = ["n"], steal_deck = ["n"], copy_deck = ["n"], discard = ["n"], burn_deck = ["n"], set_secret = ["n"], random_secret = ["n"],
	curse = ["n"],
}
const CNT_RANGE := {per = [1, 10], need = [1, 30], cap = [0, 30]}   # cap 0 是不設上限
## 效果演出的投擲物（2026-12-31）：效果步驟可以帶 shot = "<代號>"，演出時丟出去的就是它（圖在 art/shot，由 tools/gen_shots.py 畫）。
## 沒帶的：SHOT_DEFAULT 有寫的用預設，其他照舊飛一顆光球。
const SHOTS := {
	card = "撲克牌", marble = "彈珠", dice = "骰子", token = "代幣", dart = "飛鏢", cork = "軟木塞", knife = "飛刀",
	fire = "火球", oil = "油滴", pepper = "胡椒粉", food = "熱炒", ball = "地瓜球", roach = "蟑螂",
	ice = "冰晶", snow = "雪球", wisp = "鬼火", joss = "冥紙", net = "漁網", claw = "夾爪", hand = "水鬼的手", wind = "一陣風",
	heart = "愛心", star = "星星", coin = "銅板", sausage = "香腸", meatball = "貢丸",
	hammer = "槌子", talk = "碎碎念", douhua = "豆花", snail = "蝸牛", hotwater = "熱水", stamp = "印章", grab = "人群的手", leaf = "樹葉",
}
## 橫掃整排的波：全體效果用的（WAVE_OPS），一樣寫在 shot。圖是 scripts/fx.gd 的 Wave 畫的。
const WAVES := {
	wave_fire = "火浪", wave_cold = "寒氣", wave_water = "水花", wave_quake = "震波", wave_slash = "刀光",
	wave_grudge = "怨氣", wave_stink = "臭氣", wave_boom = "煙火", wave_flyer = "特價傳單",
}
const WAVE_OPS := ["damage_enemy_minions", "bounce_enemies", "destroy_enemies", "damage_all_enemies", "freeze_enemies", "damage_all_minions",
	"destroy_atk_ge", "damage_frozen_enemies", "damage_own_others", "buff_dolls", "buff_others", "buff_all", "give_shield_all", "buff_shielded"]
const SHOT_DEFAULT := {
	damage_random_enemy = "fire", damage_random_minion = "fire", destroy_random = "knife", freeze_random = "ice",
	steal_minion = "net", gust = "wind", curse = "joss", freeze_enemies = "wave_cold",
}
## 可以指定投擲物的效果：會飛向某個角色（或對手牌庫）的那些。
const SHOT_OPS := ["damage_target", "heal_target", "buff_target", "destroy_target", "set_atk_target", "freeze_target", "give_shield_target", "bounce_target",
	"damage_enemy_minions", "bounce_enemies", "destroy_enemies", "damage_all_enemies", "freeze_enemies", "damage_enemy_hero", "damage_all_minions",
	"destroy_atk_ge", "damage_frozen_enemies", "damage_own_others", "buff_dolls", "heal_hero", "buff_others", "buff_all", "give_shield_all", "buff_shielded",
	"damage_random_enemy", "damage_random_minion", "destroy_random", "freeze_random", "steal_minion", "curse"]
const NO_CNT_OPS := ["roll", "duel", "triple", "coin_if"]   # 骰子本身、已經有條件的效果，不能再看本場紀錄
const FREEZE_OPS := ["freeze_target", "freeze_enemies", "freeze_random"]
const ARG_RANGE := {n = [0, 30], a = [0, 20], h = [0, 20], count = [1, 7], times = [1, 10], lo = [1, 6], hi = [1, 6]}
const TARGET_SPECS := ["any", "enemy", "minion", "enemy_minion", "friendly_minion"]
const MAX_STEPS := 6   # 一個時機最多幾個效果


static func has_series(sid: String) -> bool:
	for s in SERIES:
		if s.id == sid:
			return true
	return false


## 這個系列的卡包開得出哪些卡：系列自己的卡，加上（系列有勾 base_commons 時）「夜市基本包」的普通卡。
static func pack_pool(sid: String) -> Array:
	var out: Array = pool("", sid)
	for s in SERIES:
		if s.id == sid and sid != "base" and s.get("base_commons", false):
			out.append_array(base_commons())
	return out


## 「夜市基本包」裡所有普通稀有度的卡。
static func base_commons() -> Array:
	return pool("", "base").filter(func(id: String) -> bool: return rar_of(id) == 0)


## 有卡可以抽的系列（空的系列不會出現在夜市服務處）。
static func open_series() -> Array:
	return SERIES.filter(func(s: Dictionary) -> bool: return not pool("", s.id).is_empty())


## 卡牌資料的指紋：連線對戰時用來確認兩邊的卡牌是同一版。
static func signature() -> int:
	var parts: Array = []
	for id in CARDS:
		var d: Dictionary = CARDS[id]
		if d.has("up"):
			continue   # 黑白切升級過的卡只在自己的電腦上，連線用不到
		parts.append("%s:%s:%s:%s:%s" % [id, d.cost, d.get("atk", 0), d.get("hp", 0), d.get("text", "")])
	parts.sort()
	return hash("|".join(parts))


static func load_custom(path: String = "res://data/custom.json") -> Array:
	if not FileAccess.file_exists(path):
		return []
	var f := FileAccess.open(path, FileAccess.READ)
	var data = JSON.parse_string(f.get_as_text()) if f != null else null
	if not (data is Dictionary):
		return ["自訂卡片的檔案讀不出來：%s" % path]
	return add_custom(data)


## 把一批自訂系列和卡片加進資料庫，回傳警告訊息。
static func add_custom(data: Dictionary) -> Array:
	var warn: Array = []
	var series = data.get("series", [])
	if series is Array:
		for s in series:
			if not (s is Dictionary):
				continue
			var sid := str(s.get("id", ""))
			var sname := str(s.get("name", "")).strip_edges()
			if not _is_id(sid) or sname == "" or has_series(sid):
				warn.append("跳過系列「%s」：代號或名稱有問題" % sname)
				continue
			var col := str(s.get("color", ""))
			if col.length() != 6 or not col.is_valid_html_color():
				col = "b3261e"
			var cover := str(s.get("cover", ""))
			SERIES.append({id = sid, name = sname, desc = str(s.get("desc", "")), color = col,
				cover = cover if is_cover(cover) else "", base_commons = s.get("base_commons", false) == true})
	var cards = data.get("cards", [])
	var added: Array = []
	if cards is Array:
		for c in cards:
			if not (c is Dictionary):
				continue
			var id := str(c.get("id", ""))
			var why := ""
			if not _is_id(id):
				why = "代號只能用小寫英文、數字和底線"
			elif CARDS.has(id):
				why = "代號和別的卡重複"
			else:
				var built = _build_card(c)
				if built is String:
					why = built
				else:
					CARDS[id] = built
					added.append(id)
			if why != "":
				warn.append("跳過卡片「%s」：%s" % [str(c.get("name", id)), why])
	# 第二輪：所有卡都進來之後，才能檢查「召喚」的對象存不存在
	for id in added:
		var d: Dictionary = CARDS[id]
		for key in TRIGGER_KEYS:
			if not d.has(key):
				continue
			for e in d[key]:   # 三選一「指定的卡」：名單裡不存在的卡和任務卡先拿掉
				if e.op == "pick" and e.has("ids"):
					e.ids = e.ids.filter(func(x: String) -> bool: return CARDS.has(x) and CARDS[x].type != "quest")
			var keep: Array = d[key].filter(func(e: Dictionary) -> bool:
				if e.op == "pick" and e.has("ids"):
					return not e.ids.is_empty()
				if e.op == "give_card":
					return CARDS.has(e.id) and e.id != id
				return e.op != "summon" or (CARDS.has(e.id) and CARDS[e.id].type == "minion"))
			if keep.size() != d[key].size():
				warn.append("卡片「%s」要召喚的手下或要拿的卡不存在，已拿掉那個效果" % d.name)
			if keep.is_empty():
				d.erase(key)
			else:
				d[key] = keep
		if d.type == "field":
			if d.field.has("id") and not (CARDS.has(d.field.id) and CARDS[d.field.id].type == "minion"):
				CARDS.erase(id)
				warn.append("跳過卡片「%s」：領域要召喚的手下不存在" % d.name)
			continue
		if d.type == "hero":
			if not d.has("power"):
				CARDS.erase(id)
				warn.append("跳過卡片「%s」：角色卡要有英雄能力" % d.name)
			continue
		if not ["minion", "spell"].has(d.type) and d.has("play"):
			continue   # 暗招和任務：什麼時候打出來由 main.gd 自己判斷
		if d.type != "minion" and not d.has("play"):
			CARDS.erase(id)
			warn.append("跳過卡片「%s」：法術、暗招和任務至少要有一個效果" % d.name)
		else:
			_derive_ai(d)
	return warn


static func _is_id(s: String) -> bool:
	if s.length() < 2 or s.length() > 24:
		return false
	for ch in s:
		if not "abcdefghijklmnopqrstuvwxyz0123456789_".contains(ch):
			return false
	return true


static func _int(v, lo: int, hi: int, def: int = 0) -> int:
	if v is int or v is float:
		return clampi(int(v), lo, hi)
	return clampi(def, lo, hi)


## 把工作室存的一張卡整理成引擎用的格式；有問題時回傳原因（字串）。
static func _build_card(c: Dictionary):
	var cname := str(c.get("name", "")).strip_edges()
	if cname == "":
		return "沒有名稱"
	var type := str(c.get("type", ""))
	if not ["minion", "spell", "field", "secret", "quest", "hero"].has(type):
		return "類型要是手下、法術、領域、暗招、任務或角色卡"
	var d := {name = cname, art = "？", custom = true, type = type, series = "base",
		cost = _int(c.get("cost"), 0, 10), rar = _int(c.get("rar"), 0, RARITY.size() - 1)}
	var text := str(c.get("text", "")).strip_edges()
	if text != "":
		d.text = text
	var sid := str(c.get("series", "base"))
	if has_series(sid):
		d.series = sid
	var cls := str(c.get("cls", "neutral"))
	if HEROES.has(cls):
		d.cls = cls
	if c.get("token", false) == true:
		d.token = true   # 只能用效果拿到：不放進卡包、圖鑑和三選一
	var keys: Array = ["play"]
	if type == "hero":   # 角色卡：play 是變身時的效果，power 是換上的英雄能力
		keys = ["play", "power"]
		var pname := str(c.get("power_name", "")).strip_edges()
		d.power_name = pname if pname != "" else cname
		d.power_cost = _int(c.get("power_cost"), 0, 10, 2)
		var ptext := str(c.get("power_text", "")).strip_edges()
		if ptext != "":
			d.power_text = ptext   # 能力的說明（滑過英雄能力時顯示）
	if type == "field":
		var raw = c.get("field", {})
		var k := str(raw.get("k", "")) if raw is Dictionary else ""
		if not FIELDS.has(k):
			return "領域要選一條規則"
		d.field = {k = k}
		if FIELDS[k].args.has("n"):
			d.field.n = _int(raw.get("n"), 1, FIELDS[k].max, 1)
		if FIELDS[k].has("id"):
			d.field.id = str(raw.get("id", ""))
		keys = ["battlecry"]   # 【登場】：只有打出來的人拿得到，不能指定目標
	var spring := {}   # 暗招：哪一種時機，決定能用哪些效果
	if type == "secret":
		var raw = c.get("secret", {})
		var k := str(raw.get("k", "")) if raw is Dictionary else ""
		if not SECRETS.has(k):
			return "暗招要選一個翻開的時機"
		d.secret = {k = k}
		spring = SECRETS[k]
	if type == "quest":
		var raw = c.get("quest", {})
		var k := str(raw.get("k", "")) if raw is Dictionary else ""
		if not QUESTS.has(k):
			return "任務要選一個目標"
		d.quest = {k = k, n = _int(raw.get("n"), 1, 40, 1)}
	if type == "minion":
		keys = ["battlecry", "deathrattle", "end_turn", "on_roll", "on_flip"]   # on_roll：自己每擲一次骰子；on_flip：自己的暗招翻開
		var cheap := _int(c.get("secret_cheap"), 0, 3)
		if cheap > 0:
			d.secret_cheap = cheap   # 在場上時，你的暗招少 N 費
		if c.get("secret_now", false) == true:
			d.secret_now = true   # 在場上時，你打出的暗招直接發動（夜市樁腳俠）
		d.atk = _int(c.get("atk"), 0, 20)
		d.hp = _int(c.get("hp"), 1, 30, 1)
		var kw: Array = []
		var raw_kw = c.get("kw", [])
		if raw_kw is Array:
			for k in MINION_KW:
				if raw_kw.has(k):
					kw.append(k)
		if not kw.is_empty():
			d.kw = kw
		var sp := _int(c.get("spell_power"), 0, 5)
		if sp > 0:
			d.spell_power = sp
		var up := _int(c.get("luck_up"), 0, 5)
		if up > 0:
			d.luck_up = up      # 自己擲的骰子點數 +N
		if c.get("reroll", false) == true:
			d.reroll = true     # 每回合第一次擲出 3 點以下時重擲
		var down := _int(c.get("luck_down"), 0, 5)
		if down > 0:
			d.luck_down = down  # 對手擲的骰子點數 -N
		if c.get("doll", false) == true:
			d.doll = true       # 算是布偶（buff_dolls 會強化到它）
	var need := ""   # 這張卡需要哪一種目標
	for key in keys:
		var raw_list = c.get(key, [])
		if not (raw_list is Array):
			continue
		var list: Array = []
		var rolled: bool = key == "on_roll"   # 前面擲過骰子了沒（擲骰時的效果，用的就是剛擲出來的點數）
		for e in raw_list:
			if not (e is Dictionary) or not OPS.has(str(e.get("op", ""))) or list.size() >= MAX_STEPS:
				continue
			var op := str(e.op)
			var spec: Dictionary = OPS[op]
			if DICE_OPS.has(op):
				if key == "on_roll":
					continue   # 擲骰時再擲骰會沒完沒了
				rolled = true
			if op == "pick" and not ["battlecry", "play", "power"].has(key):
				continue   # 三選一要有人挑：只能放在登場、法術、暗招、任務獎勵和角色卡
			if spec.has("trig") and not (spring.get("stop", false) if op == "negate" else spring.get("card", false)):
				continue
			if spec.has("target"):
				if (key != "battlecry" and key != "play") or ["field", "quest", "hero"].has(type):
					continue   # 收攤和打烊發動時沒辦法讓玩家指定目標
				if type == "secret":
					if not spring.get("minion", false):
						continue   # 暗招的目標就是「那個手下」
				elif need != "minion":
					need = spec.target
			var step := {op = op}
			for a in spec.args:
				step[a] = _int(e.get(a), ARG_RANGE[a][0], ARG_RANGE[a][1], 1)
			if spec.has("id") or spec.has("card"):
				step.id = str(e.get("id", ""))
			if spec.has("from"):
				step.from = str(e.get("from", ""))
				if not PICKS.has(step.from):
					step.from = str(PICKS.keys()[0])
				if step.from == "list":   # 指定的卡：名單和名字跟著這個效果走（卡片存不存在，等全部讀完再檢查）
					var ids: Array = []
					var raw_ids = e.get("ids", [])
					for x in (raw_ids if raw_ids is Array else []):
						if x is String and _is_id(x) and x != str(c.get("id", "")) and not ids.has(x) and ids.size() < PICK_LIST_MAX:
							ids.append(x)
					if ids.is_empty():
						continue
					step.ids = ids
					var pname := str(e.get("pname", "")).strip_edges().left(PICK_NAME_MAX)
					if pname != "":
						step.pname = pname
			if spec.has("cond"):
				step.cond = str(e.get("cond", ""))
				if not CONDS.has(step.cond):
					step.cond = str(CONDS.keys()[0])
			if spec.get("dmg", false) and key == "play":
				step.spell = true
			var ck := str(e.get("cnt", ""))
			if COUNTS.has(ck) and not NO_CNT_OPS.has(op):   # 看本場紀錄：每 N 次多一份，或做過 N 次以上才發動
				step.cnt = ck
				if e.has("need") or not PER_ARGS.has(op):
					step.need = _int(e.get("need"), CNT_RANGE.need[0], CNT_RANGE.need[1], 1)
				else:
					step.per = _int(e.get("per"), CNT_RANGE.per[0], CNT_RANGE.per[1], 1)
					var cap := _int(e.get("cap"), CNT_RANGE.cap[0], CNT_RANGE.cap[1], 0)
					if cap > 0:
						step.cap = cap
			if e.get("night", false) == true and not NO_CNT_OPS.has(op):   # 【深夜】才發動
				step.night = true
			var sh := str(e.get("shot", ""))   # 演出時丟出去的東西：小圖、橫掃的波（全體效果才有），或這張卡自己的圖
			if SHOT_OPS.has(op):
				if SHOTS.has(sh) or (WAVES.has(sh) and WAVE_OPS.has(op)):
					step.shot = sh
				elif sh == "self":
					step.shot = "@" + str(c.get("id", ""))
			if rolled and not DICE_OPS.has(op):
				var lo := _int(e.get("lo"), 1, 6, 1)
				var hi := _int(e.get("hi"), 1, 6, 6)
				if lo > 1:
					step.lo = lo
				if hi < 6:
					step.hi = maxi(lo, hi)
				var by := str(e.get("dice", ""))
				if DICE_ARGS.has(by) and spec.args.has(by):
					step.dice = by
			list.append(step)
		if not list.is_empty():
			d[key] = list
	if need != "":
		var t := str(c.get("target", ""))
		if not TARGET_SPECS.has(t):
			t = "minion" if need == "minion" else "any"
		if need == "minion" and (t == "any" or t == "enemy"):
			t = "enemy_minion" if t == "enemy" else "minion"
		d.target = t
	return d


## 幫電腦對手補上出牌提示：指定目標的卡要怎麼挑目標、範圍效果什麼時候才值得出。
static func _derive_ai(d: Dictionary) -> void:
	var minion: bool = d.type == "minion"
	var ops: Array = []
	for e in d.get("battlecry" if minion else "play", []):
		if DICE_OPS.has(e.op):
			continue
		ops.append(e.op)
		if d.has("ai"):
			continue
		match e.op:
			"damage_target":
				d.ai = {kind = "damage", n = e.n, spell = e.get("spell", false)}
				if e.has("per"):
					d.ai.step = e   # 傷害要乘上本場紀錄的份數（main.gd 的 ai_target 會算）
			"heal_target":
				d.ai = {kind = "heal", n = e.n}
			"buff_target":
				d.ai = {kind = "buff"}
			"destroy_target":
				d.ai = {kind = "destroy"}
			"set_atk_target":
				d.ai = {kind = "debuff"}
			"freeze_target":
				d.ai = {kind = "freeze"}
	if not d.has("ai_cond") and (ops.has("discard_all") or ops.has("discard")):
		# 簡單和普通的電腦只看費用出牌：丟掉的牌比補回來的多兩張以上就先不出（見 main.gd 的 ai_cond）
		var draws := 0
		var lose := 0
		for e in d.get("battlecry" if minion else "play", []):
			if e.op == "draw" and e.get("dice", "") != "n":
				draws += int(e.n)
			elif e.op == "discard_all":
				lose = 99
			elif e.op == "discard":
				lose += 3 if e.get("dice", "") == "n" else int(e.n)
		d.ai_cond = "discard:%d:%d" % [draws, mini(lose, 99)]
		return
	if ops.is_empty() or d.has("target"):
		return
	if _all_in(ops, ["damage_enemy_minions", "destroy_atk_ge"]):
		d.ai_cond = "enemy_min2"
	elif _all_in(ops, ["damage_all_minions"]):
		d.ai_cond = "fireworks"
	elif _all_in(ops, ["buff_all", "buff_others", "give_shield_all"]):
		d.ai_cond = "own_min2"
	elif not minion and _all_in(ops, ["summon"]):
		d.ai_cond = "board_room"
	elif not minion and _all_in(ops, ["freeze_enemies"]):
		d.ai_cond = "freeze_all"
	elif not minion and _all_in(ops, ["steal_hand"]):
		d.ai_cond = "steal_hand"
	elif not minion and _all_in(ops, ["steal_deck", "copy_deck"]):
		d.ai_cond = "steal_deck"


## 這張卡有沒有「凍結」的效果（卡面旁邊要不要顯示凍結的說明）。
static func has_freeze(d: Dictionary) -> bool:
	for key in TRIGGER_KEYS:
		var eff = d.get(key, [])
		for e in (eff if eff is Array else [eff]):   # 內建卡只有一個效果時是直接寫成字典
			if FREEZE_OPS.has(e.op):
				return true
	return false


## 這張卡會不會回復生命（給電腦估「阿嬤的灶腳」用）。
static func has_heal(d: Dictionary) -> bool:
	for key in TRIGGER_KEYS:
		var eff = d.get(key, [])
		for e in (eff if eff is Array else [eff]):
			if str(e.op).begins_with("heal"):
				return true
	return false


## 這張卡跟骰子有沒有關係（會擲骰子，或會影響骰子）。
static func has_dice(d: Dictionary) -> bool:
	if dice_passive(d) or ["luck", "gamble"].has(d.get("field", {}).get("k", "")) or d.get("quest", {}).get("k", "") == "dice":
		return true
	for key in TRIGGER_KEYS:
		var eff = d.get(key, [])
		for e in (eff if eff is Array else [eff]):
			if DICE_OPS.has(e.op) or e.op == "load_dice":
				return true
	return false


## 這張卡有沒有「三選一」。
static func has_pick(d: Dictionary) -> bool:
	for key in TRIGGER_KEYS:
		var eff = d.get(key, [])
		for e in (eff if eff is Array else [eff]):
			if e.op == "pick":
				return true
	return false


## 這張卡的三選一「指定的卡」：[{name, ids}, …]（沒有就是空的）。
static func pick_lists(d: Dictionary) -> Array:
	var out: Array = []
	for key in TRIGGER_KEYS:
		var eff = d.get(key, [])
		for e in (eff if eff is Array else [eff]):
			if e is Dictionary and str(e.get("op", "")) == "pick" and e.has("ids"):
				out.append({name = str(e.get("pname", PICK_NAME)), ids = e.ids})
	return out


## 這個效果演出時丟什麼：自己指定的、那種效果預設的，都沒有就是空字串（飛光球）。
static func shot_of(e: Dictionary) -> String:
	var s := str(e.get("shot", ""))   # "@<卡片 id>" 是丟那張卡的圖
	return s if SHOTS.has(s) or WAVES.has(s) or s.begins_with("@") else str(SHOT_DEFAULT.get(str(e.get("op", "")), ""))


## 這張卡有沒有【深夜】才發動的效果。
static func has_night(d: Dictionary) -> bool:
	for key in TRIGGER_KEYS:
		var eff = d.get(key, [])
		for e in (eff if eff is Array else [eff]):
			if e is Dictionary and e.get("night", false):
				return true
	return false


## 這張卡會不會召喚 id 這個手下（效果或領域）。
static func summons(d: Dictionary, id: String) -> bool:
	if d.get("field") is Dictionary and str(d.field.get("id", "")) == id:
		return true
	for key in TRIGGER_KEYS:
		var eff = d.get(key, [])
		for e in (eff if eff is Array else [eff]):
			if e is Dictionary and str(e.get("op", "")) == "summon" and str(e.get("id", "")) == id:
				return true
	return false


## 是不是冥紙這一類「抽到就發動」的壞牌。
static func is_curse(id: String) -> bool:
	return CARDS.has(id) and CARDS[id].get("curse", false)


## 這張卡看哪幾項本場紀錄（COUNTS 的代號，不重複）。
static func count_keys(d: Dictionary) -> Array:
	var out: Array = []
	for key in TRIGGER_KEYS:
		var eff = d.get(key, [])
		for e in (eff if eff is Array else [eff]):
			if e.has("cnt") and not out.has(e.cnt):
				out.append(e.cnt)
	return out


## 站在場上就會影響骰子的手下。
static func dice_passive(d: Dictionary) -> bool:
	return d.has("luck_up") or d.has("luck_down") or d.has("reroll") or d.has("on_roll")


## 這張卡跟布偶有沒有關係（自己是布偶，或會強化布偶）。
static func has_dolls(d: Dictionary) -> bool:
	if d.has("doll"):
		return true
	for key in TRIGGER_KEYS:
		var eff = d.get(key, [])
		for e in (eff if eff is Array else [eff]):
			if e.op == "buff_dolls":
				return true
	return false


static func _all_in(ops: Array, allowed: Array) -> bool:
	for op in ops:
		if not allowed.has(op):
			return false
	return true


# ============================================================ 夜市黑白切：升級過的卡
# 備料市集升級一張卡時，會做出一張新的卡，代號是「原本的代號~升級種類」，例如 steak~cost。
# 這種卡有 up（原本的代號），不會出現在卡包、圖鑑和一般牌組裡，圖用原本那張的。

const UP_OPS := {   # 法術「加量」時，哪些效果的哪些數字要 +1
	damage_target = ["n"], heal_target = ["n"], damage_enemy_hero = ["n"], damage_enemy_minions = ["n"],
	damage_all_enemies = ["n"], damage_random_enemy = ["n"], heal_hero = ["n"], draw = ["n"],
	gain_coin = ["n"], buff_target = ["a", "h"], buff_others = ["a", "h"], buff_all = ["a", "h"],
	summon = ["count"], steal_hand = ["n"], steal_deck = ["n"], copy_deck = ["n"], coin_if = ["n"], load_dice = ["n"],
	burn_deck = ["n"],   # 捨棄手牌不加量：越多越虧
}
const CN_NUM := ["零", "一", "兩", "三", "四", "五", "六", "七", "八", "九", "十"]


static func base_of(id: String) -> String:
	return id.get_slice("~", 0)


static func is_up(id: String) -> bool:
	return id.contains("~")


## 這張卡可以怎麼升級（最多三種）：cost 費用 −1、more 手下 +1/+1／法術的數字 +1、kw_<特性> 手下多一個特性、draw 法術多抽一張牌。
## kw 是手下要多的那個特性（呼叫的人先隨機挑好，這樣同一次升級畫面看到的不會一直變）。
static func up_kinds(id: String, kw: String = "") -> Array:
	if not CARDS.has(id) or CARDS[id].has("up"):
		return []
	var d: Dictionary = CARDS[id]
	var out: Array = []
	if int(d.cost) > 0:
		out.append("cost")
	if _up_card(id, "more") != null:
		out.append("more")
	if d.type == "minion":
		if kw != "" and not d.get("kw", []).has(kw):
			out.append("kw_" + kw)
	elif d.type == "spell":
		out.append("draw")
	return out


## 手下還沒有的特性（升級「多一個特性」時從這裡挑）。
static func free_kw(id: String) -> Array:
	var have: Array = CARDS[id].get("kw", []) if CARDS.has(id) else []
	return MINION_KW.filter(func(k: String) -> bool: return not have.has(k))


## 拿到升級後那張卡的代號（第一次用到時才做出來）；不能這樣升級就回傳空字串。
static func upgrade(id: String, kind: String) -> String:
	var uid := "%s~%s" % [id, kind]
	if CARDS.has(uid):
		return uid
	var d = _up_card(id, kind)
	if d == null:
		return ""
	CARDS[uid] = d
	return uid


## 升級種類的說明（升級畫面的按鈕上用）。
static func up_note(kind: String) -> String:
	if kind == "cost":
		return "便宜一點：費用 −1"
	if kind == "more":
		return "加量：數值 +1"
	if kind == "draw":
		return "多一味：打出後多抽一張牌"
	if kind.begins_with("kw_"):
		var k := kind.substr(3)
		return "多一個特性：【%s】" % (KW[k].name if KW.has(k) else k)
	return kind


static func _up_card(id: String, kind: String):
	if not CARDS.has(id) or CARDS[id].has("up"):
		return null
	var d: Dictionary = CARDS[id].duplicate(true)
	d.up = id
	d.up_kind = kind
	d.name = str(d.name) + "＋"
	var minion: bool = d.type == "minion"
	if kind == "cost":
		if int(d.cost) <= 0:
			return null
		d.cost = int(d.cost) - 1
	elif kind == "more":
		if minion:
			d.atk = int(d.atk) + 1
			d.hp = int(d.hp) + 1
		else:
			if not d.has("play") or not d.has("text") or d.type == "quest":
				return null
			var list: Array = d.play if d.play is Array else [d.play]
			if list.any(func(e: Dictionary) -> bool: return e.has("cnt") or e.get("night", false)):
				return null   # 看本場紀錄的卡：說明裡多了「每做過 1 次」的數字，會換錯地方，不提供「加量」
			var text: String = d.text
			var at := 0
			var changed := false
			for e in list:
				for a in UP_OPS.get(e.op, []):
					if not e.has(a) or e.get("dice", "") == a:
						continue   # 數字是擲出來的就沒辦法加量
					var r: Array = _bump_text(text, int(e[a]), int(e[a]) + 1, at)
					if r.is_empty():
						return null   # 說明裡找不到這個數字，就不提供「加量」
					text = r[0]
					at = r[1]
					e[a] = int(e[a]) + 1
					changed = true
			if not changed:
				return null
			d.play = list
			d.text = text
			if d.has("ai") and d.ai.has("n"):
				d.ai.n = int(d.ai.n) + 1
	elif kind == "draw":
		if d.type != "spell":
			return null
		var list2: Array = (d.play if d.play is Array else [d.play]) if d.has("play") else []
		list2.append({op = "draw", n = 1})
		d.play = list2
		d.text = str(d.get("text", "")) + "抽一張牌。"
	elif kind.begins_with("kw_"):
		var k := kind.substr(3)
		if not minion or not MINION_KW.has(k) or d.get("kw", []).has(k):
			return null
		var kws: Array = d.get("kw", []).duplicate()
		kws.append(k)
		d.kw = kws
	else:
		return null
	return d


## 把說明裡（從 from 開始）第一個 old 換成 new：阿拉伯數字或國字（一、兩、三……）都找。回傳 [新說明, 換完的位置]；找不到回傳 []。
static func _bump_text(text: String, old: int, new: int, from: int) -> Array:
	var best := -1
	var blen := 0
	var i := from
	while i < text.length():
		var ch := text[i]
		if ch >= "0" and ch <= "9":
			var j := i
			while j < text.length() and text[j] >= "0" and text[j] <= "9":
				j += 1
			var odds: bool = text.substr(0, i).ends_with("手氣 ") or text.substr(0, i).ends_with("～") or text.substr(j, 1) == "～" or text.substr(j).begins_with(" 點：") or text.substr(j, 1) == "："
			if not odds and int(text.substr(i, j - i)) == old:   # 「手氣 4」「1～2 點」是骰子的點數，不是效果的數字
				best = i
				blen = j - i
				break
			i = j
			continue
		if old >= 1 and old < CN_NUM.size() and (ch == CN_NUM[old] or (old == 2 and ch == "二")):
			var nxt := text[i + 1] if i + 1 < text.length() else ""
			if nxt in ["張", "點", "個", "枚", "次", "顆", "隻", "位"]:
				best = i
				blen = 1
				break
		i += 1
	if best < 0:
		return []
	var rep := str(new)
	var cn := text[best] < "0" or text[best] > "9"
	if cn:
		rep = " %d " % new
	var out := text.substr(0, best) + rep + text.substr(best + blen)
	return [out, best + rep.length()]
