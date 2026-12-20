extends RefCounted
## 憨包戰紀 — 玩家的長期進度：每日任務、簽到、連勝、攤販熟練度、成就、食物屑屑與動態卡面。
## 這裡只放資料表和不碰畫面的計算；存檔本身是 main.gd 的 prof。

const DB = preload("res://scripts/cards.gd")

# ---- 食物屑屑：抽到重複的卡會掉一點，用來兌換「會動的」頭像和卡面（純收藏展示，不影響對戰）
const CRUMBS_DUP := [2, 4, 10, 25, 60]          # 重複的卡掉多少屑屑（依稀有度）
const FANCY_CARD_COST := [20, 30, 50, 90, 150]  # 兌換動態卡面的價錢（依稀有度）
const FANCY_HERO_COST := 200                    # 兌換動態頭像的價錢
# 用屑屑直接換一張還沒有的卡（依稀有度）。大約是重複卡掉的屑屑的 10～15 倍，而且一定比同稀有度的動態卡面貴。
# 模擬過：照這個價錢，收齊全部的卡從大約 140 包降到 100 包左右，省下來的大多是最難湊的頂級。
const CARD_COST := [30, 60, 120, 300, 600]
const PITY_PACKS := 10                          # 連續幾包沒開到傳說以上，這一包就保底

# ---- 每日簽到：七天一輪，漏掉一天不會歸零
const LOGIN_REWARDS := [
	{coins = 100}, {coins = 100, crumbs = 5}, {coins = 150}, {coins = 150, crumbs = 10},
	{coins = 200}, {coins = 200, crumbs = 15}, {coins = 500, crumbs = 30},
]
const FIRST_WIN_BONUS := 100   # 每天第一場勝利的加碼
const STREAK_STEP := 0.1       # 電腦對戰每多連勝一場，獎金多一成
const STREAK_MAX := 5          # 最多加到五成

# ---- 每日任務：每天三個，可以換掉一個。ev 是對戰中會回報的事件（見 main.gd 的 meta_event）
const QUEST_COUNT := 3
const QUESTS := {
	win2 = {text = "贏得 2 場對戰", goal = 2, ev = "win", coins = 150, crumbs = 10},
	play3 = {text = "打完 3 場對戰", goal = 3, ev = "game", coins = 100, crumbs = 5},
	minion12 = {text = "打出 12 個手下", goal = 12, ev = "minion", coins = 100, crumbs = 5},
	spell6 = {text = "打出 6 張法術", goal = 6, ev = "spell", coins = 100, crumbs = 5},
	power5 = {text = "使用攤販能力 5 次", goal = 5, ev = "power", coins = 100, crumbs = 5},
	face40 = {text = "對敵方英雄造成 40 點傷害", goal = 40, ev = "face", coins = 120, crumbs = 8},
	kill10 = {text = "消滅 10 個敵方手下", goal = 10, ev = "kill", coins = 120, crumbs = 8},
	pack1 = {text = "開 1 包卡包", goal = 1, ev = "pack", coins = 80, crumbs = 5},
	hard1 = {text = "打贏「困難」以上的電腦", goal = 1, ev = "win_hard", coins = 200, crumbs = 15},
	hero = {text = "用「%s」贏 1 場", goal = 1, ev = "win_hero", coins = 150, crumbs = 10},
	special1 = {text = "打贏 1 場「今日特別場」", goal = 1, ev = "win_special", coins = 150, crumbs = 10},
	tour2 = {text = "在「夜市巡迴」過 2 攤", goal = 2, ev = "win_tour", coins = 180, crumbs = 12},
}

# ---- 今日特別場：每天換一條特別規則（雙方都適用），當天第一次打贏有加碼。規則的效果寫在 main.gd（搜尋 rule(）
const SPECIAL_BONUS := {coins = 150, crumbs = 15}
const RULES := {
	rich = {name = "財神到", text = "雙方一開始就有 3 枚銅板，大牌更早上場。"},
	crowd = {name = "人擠人", text = "每個回合開始時多抽一張牌。"},
	spicy = {name = "加辣之夜", text = "所有手下上場時攻擊力 +1。"},
	feast = {name = "吃到飽", text = "雙方攤販的生命都是 40。"},
	rush = {name = "趕場", text = "雙方攤販的生命只有 20，速戰速決。"},
	redpack = {name = "發紅包", text = "每個回合開始時，手上多一個「紅包」。"},
	sturdy = {name = "加量不加價", text = "所有手下上場時生命 +2。"},
}

# ---- 夜市巡迴：付 TOUR_FEE 入場，連闖八攤，對手一攤比一攤強（第五攤起明顯變難）。每過一攤獎金往上疊：
#      可以帶著獎金收攤，也可以繼續賭下一攤；輸一場就收攤、獎金全沒。每過一攤還能挑一個「招牌加持」帶著走。
const TOUR_FEE := 500
const TOUR_HARD_FROM := 4   # 從第幾攤（0 起算）開始明顯變難
const TOUR_STAGES := [   # level：電腦的難度；hp／cards／coin：對手攤販多幾點生命、起手多幾張牌、多幾枚銅板；pot：過了這一攤累積的獎金
	# 數值是用 --simtour 量出來的（困難腦袋、完整牌組、加持隨機挑）：每一攤的過關率大約 99／99／84／86／74／61／60／50%，全過約一成
	{name = "第一攤", level = 0, hp = 0, cards = 0, coin = 0, pot = 150},
	{name = "第二攤", level = 0, hp = 6, cards = 0, coin = 0, pot = 350},
	{name = "第三攤", level = 1, hp = 3, cards = 0, coin = 0, pot = 600},
	{name = "第四攤", level = 2, hp = 3, cards = 0, coin = 0, pot = 900},
	{name = "第五攤", level = 2, hp = 15, cards = 2, coin = 0, pot = 1400},
	{name = "第六攤", level = 2, hp = 18, cards = 2, coin = 1, pot = 2100},
	{name = "第七攤", level = 3, hp = 25, cards = 2, coin = 0, pot = 3000},   # 引趴斯波本來就有 45 生命、起手多 2 張、多 1 枚銅板，這裡是再加上去的
	{name = "夜市霸主", level = 3, hp = 35, cards = 2, coin = 1, pot = 4200},
]
const TOUR_CLEAR := {crumbs = 60}
## 招牌加持。max：最多疊幾個；img：圖示用哪張卡面圖。效果寫在 main.gd（搜尋 boon(）
const BOONS := {
	hp = {name = "多一碗", text = "你的攤販生命 +6。", max = 3, img = "bao"},
	redpack = {name = "零錢包", text = "每場開打時，手上多一個紅包。", max = 2, img = "coin"},
	card = {name = "備料充足", text = "每場起手多拿一張牌。", max = 2, img = "takeout"},
	atk = {name = "重口味", text = "你的手下上場時攻擊力 +1。", max = 1, img = "pepper"},
	sturdy = {name = "加大份", text = "你的手下上場時生命 +1。", max = 2, img = "bigger"},
	heal = {name = "養生湯", text = "你的每個回合開始時，攤販回復 2 點生命。", max = 2, img = "power_bowl"},
	helper = {name = "工讀生", text = "每場開打時，場上先站一個「鍋貼小弟」。", max = 2, img = "lil"},
	# 攤販專屬（hero：只有用這位攤販時才會抽到）
	ck_spell = {name = "老油條", text = "你的法術傷害 +1。", max = 1, img = "chili", hero = "chicken"},
	ck_oil = {name = "大火快炸", text = "攤販能力「彈油」改成造成 2 點傷害。", max = 1, img = "power_oil", hero = "chicken"},
	ck_cutlet = {name = "炸物拼盤", text = "每場開打時，手上多一張「爆漿雞排」。", max = 1, img = "cutlet", hero = "chicken"},
	bb_pearl = {name = "加量不加價", text = "攤販能力「加料」一次召喚兩顆珍珠。", max = 1, img = "pearl", hero = "boba"},
	bb_floor = {name = "珍珠鋪底", text = "每場開打時，場上先站兩顆珍珠。", max = 1, img = "army", hero = "boba"},
	bb_sweet = {name = "全糖", text = "你的珍珠上場時 +1/+1。", max = 1, img = "sugar", hero = "boba"},
	tf_heal = {name = "呷補", text = "攤販能力「呷飽未」改成回復 4 點生命。", max = 1, img = "douhua", hero = "tofu"},
	tf_taunt = {name = "老主顧", text = "你有【擋路】的手下上場時生命 +2。", max = 1, img = "ginger", hero = "tofu"},
	tf_soup = {name = "阿嬤的湯", text = "你的回合結束時，你的所有手下回復 2 點生命。", max = 1, img = "redbean", hero = "tofu"},
	ic_cheap = {name = "冰鎮特價", text = "攤販能力「冰鎮」少 1 枚銅板。", max = 1, img = "power_ice", hero = "ice"},
	ic_brick = {name = "冰磚", text = "被凍結的敵人受到的傷害 +1。", max = 1, img = "shatter", hero = "ice"},
	ic_breeze = {name = "冷氣團", text = "你的回合結束時，隨機凍結一個敵方手下。", max = 1, img = "coldwave", hero = "ice"},
	gf_cheap = {name = "便宜撈", text = "攤販能力「撈一把」少 1 枚銅板。", max = 1, img = "power_net", hero = "goldfish"},
	gf_tank = {name = "金魚缸", text = "每場開打時，複製對手牌庫裡的兩張牌放進手牌。", max = 1, img = "koi", hero = "goldfish"},
	gf_lucky = {name = "招財金魚", text = "你的手牌比對手多時，你的手下上場時 +1/+1。", max = 1, img = "abacus", hero = "goldfish"},
	wk_rice = {name = "開店備料", text = "每場開打時，場上先站一個「蛋炒飯小兵」。", max = 2, img = "friedrice", hero = "wok"},
	wk_fire = {name = "大火快炒", text = "你有【衝衝衝】的手下上場時攻擊力 +1。", max = 1, img = "highfire", hero = "wok"},
	wk_lid = {name = "熱鍋蓋", text = "攤販能力「蓋鍋蓋」也讓那個手下攻擊力 +1。", max = 1, img = "power_lid", hero = "wok"},
}

# ---- 夜市黑白切：付 CUT_FEE 入場，系統隨機派一位攤販；兩張卡挑一張，挑滿一副牌組，再兩個加持挑一個、挑 CUT_BOONS 次。
#      接著走三段夜市地圖，每段 CUT_COLS 個路口、最後是頭目攤。攤販的生命會一路帶著走，生命歸零就結束。
#      每打倒一個頭目（過完一段）拿 CUT_PRIZES 的金幣，越後面越多。地圖上的小吃攤、備料市集花的是這一趟專用的「零錢」。
const CUT_FEE := 500
const CUT_PRIZES := [500, 1500, 3500]   # 打倒第一、二、三段的頭目各拿多少金幣
const CUT_CLEAR_CRUMBS := 60      # 三段全破另外給的屑屑（原味；加辣的寫在 CUT_SPICE）
## 辣度：全破一級才開放下一級。rule 是這一級多出來的不利條件，前面幾級的也都算；mult 是頭目獎金的倍數；title 是全破的稱號。
const CUT_SPICE := [
	{name = "原味", rule = "", mult = 1.0, crumbs = 60, title = "黑白切常客"},
	{name = "小辣", rule = "所有對手的生命 +6", mult = 1.3, crumbs = 80, title = "小辣達人"},
	{name = "中辣", rule = "打贏不回血，廟口只回兩成", mult = 1.7, crumbs = 110, title = "中辣老饕"},
	{name = "大辣", rule = "頭目多一枚銅板，半血叫兩個幫手", mult = 2.2, crumbs = 160, title = "大辣傳說"},
]
const CUT_SPICE_HP := 6           # 小辣以上：對手多幾點生命
const CUT_SPICE_SHRINE := 0.2     # 中辣以上：廟口回幾成
const CUT_SPICE_HELP := ["chili", "chili"] # 大辣：頭目叫誰來幫忙
const CUT_BOONS := 3
const CUT_CLASS_WEIGHT := 3       # 選牌時，攤販專用卡比共用卡多幾倍機會出現
const CUT_HP := 30                # 攤販一開始的生命上限
const CUT_WIN_HEAL := 2           # 每打贏一場回幾點生命
const CUT_START_CHANGE := 60      # 一開始身上的零錢
const CUT_COLS := 12              # 每段夜市幾個路口（不含頭目）
const CUT_LANES := 5              # 地圖有幾條直排
const CUT_PATHS := 6              # 產生地圖時畫幾條路
const CUT_MIN_DECK := 20          # 刪卡最少要留幾張
const CUT_PRICE := [30, 45, 65, 95, 140]   # 小吃攤賣卡的價錢（照稀有度）
const CUT_REMOVE := 40            # 刪一張卡的價錢（每刪一次 +20）
const CUT_UP := 35                # 升級一張卡的價錢（每升一次 +10）
const CUT_SHRINE_HEAL := 0.3     # 廟口回生命上限的幾成
const CUT_SHOP_CARDS := 5         # 小吃攤一次擺幾張卡
## 路口種類：fight 打架攤、shop 小吃攤、upgrade 備料市集、shrine 廟口、event 神秘攤、boss 頭目攤。
const CUT_NODES := {
	fight = {name = "打架攤", img = "map_fight", col = "ff8a7a", tip = "打一場。打贏拿零錢，生命會一路帶著走。"},
	shop = {name = "小吃攤", img = "map_shop", col = "ffd36b", tip = "花零錢買卡，或付錢刪掉一張卡。牌組最多 30 張。"},
	upgrade = {name = "備料市集", img = "map_up", col = "9be38a", tip = "花零錢升級一張卡：便宜一點、加量，或多一個特性三選一。"},
	shrine = {name = "廟口", img = "map_shrine", col = "c9a7ff", tip = "拜拜：回一些生命，或拿一個招牌加持（二選一）。"},
	event = {name = "神秘攤", img = "map_event", col = "7bd0ff", tip = "不知道會遇到什麼，可能是好事也可能是壞事。"},
	boss = {name = "頭目攤", img = "", col = "ff5a5a", tip = "這一段夜市的頭目。打倒它就過完這一段。"},
}
const CUT_NODE_W := {fight = 42, event = 22, shop = 12, upgrade = 14, shrine = 10}
const CUT_ACT_NAMES := ["入口小吃區", "廟口大街", "夜市霸主的地盤"]
## 每一段夜市：fights 是一般打架攤的對手（照路口分成前、中、後三組），boss 是頭目；change 是打贏拿的零錢。
## level 電腦難度；hp／cards／coin 對手多幾點生命、起手多幾張牌、多幾枚銅板。數值是用 --simcut 量出來的。
const CUT_ACTS := [
	{fights = [{level = 0, hp = 0, cards = 0, coin = 0}, {level = 0, hp = 4, cards = 0, coin = 0}, {level = 1, hp = 0, cards = 0, coin = 0}],
		boss = {level = 2, hp = 10, cards = 1, coin = 0}, change = 18, boss_change = 60},
	{fights = [{level = 2, hp = 0, cards = 0, coin = 0}, {level = 2, hp = 6, cards = 1, coin = 0}, {level = 2, hp = 10, cards = 1, coin = 0}],
		boss = {level = 2, hp = 16, cards = 2, coin = 1}, change = 24, boss_change = 80},
	{fights = [{level = 3, hp = 0, cards = 0, coin = 0}, {level = 3, hp = 8, cards = 1, coin = 0}, {level = 3, hp = 14, cards = 1, coin = 1}],
		boss = {level = 3, hp = 30, cards = 2, coin = 2}, change = 30, boss_change = 0},
]

## 第 act 段（0 起算）第 col 個路口的打架攤對手；col == CUT_COLS 是頭目。
static func cut_foe_stage(act: int, col: int) -> Dictionary:
	var a: Dictionary = CUT_ACTS[clampi(act, 0, CUT_ACTS.size() - 1)]
	if col >= CUT_COLS:
		return a.boss
	return a.fights[clampi(col * 3 / CUT_COLS, 0, 2)]


## 神秘攤的事件。每個選項的 fx：
##   cost 先付零錢（不夠就不能選）、change 拿零錢、hp 回／扣生命、max_hp 生命上限、full 回滿生命、
##   boon 挑一個招牌加持、up 隨機升級一張卡、remove 刪一張卡、gamble [機率, 零錢] 賭一把、
##   next 下一場打架的條件（foe_hp 對手生命、foe_cards 對手起手牌、my_cards 你的起手牌、bonus 打贏多拿零錢）。
const CUT_EVENTS := [
	{id = "fortune", name = "算命仙", img = "fortune", text = "算命仙瞇著眼睛說：「你下一場會走運……不過手會有點慢。」",
		opts = [{text = "就照你說的", note = "下一場對手少 10 點生命，你起手少一張牌", fx = {next = {foe_hp = -10, my_cards = -1}}},
			{text = "不信這個", note = "沒事發生", fx = {}}]},
	{id = "ring", name = "套圈圈", img = "ring", text = "老闆把圈圈遞給你：「套中那瓶彈珠汽水，就給你一大包零錢！」",
		opts = [{text = "套一次", note = "付 25 零錢，一半機會拿到 70 零錢", fx = {cost = 25, gamble = [0.5, 70]}},
			{text = "路過就好", note = "沒事發生", fx = {}}]},
	{id = "taste", name = "試吃攤", img = "sample", text = "新開的攤子在發試吃，老闆還說不吃也可以打包。",
		opts = [{text = "吃一口", note = "回復 8 點生命", fx = {hp = 8}}, {text = "打包去賣", note = "拿 30 零錢", fx = {change = 30}}]},
	{id = "eating", name = "大胃王比賽", img = "steak", text = "「十分鐘吃完三斤滷肉飯，獎品隨你挑！」",
		opts = [{text = "報名參加", note = "扣 6 點生命，挑一個招牌加持", fx = {hp = -6, boon = true}},
			{text = "在旁邊看", note = "沒事發生", fx = {}}]},
	{id = "redpack", name = "撿到紅包", img = "coin", text = "人擠人的時候，地上掉了一個紅包，四周都沒人在找。",
		opts = [{text = "收下", note = "拿 40 零錢", fx = {change = 40}}]},
	{id = "cat", name = "夜市野貓", img = "cat", text = "一隻野貓一直跟著你，好像想幫你看攤。",
		opts = [{text = "餵牠吃飯", note = "付 20 零錢，隨機升級牌組裡一張卡", fx = {cost = 20, up = true}},
			{text = "摸摸頭就走", note = "回復 2 點生命", fx = {hp = 2}}]},
	{id = "tonic", name = "藥燉排骨", img = "power_bowl", text = "一碗熱騰騰的藥燉排骨，喝完整個人都有精神了。",
		opts = [{text = "來一碗", note = "付 45 零錢，生命上限 +5 並回復 5 點", fx = {cost = 45, max_hp = 5, hp = 5}},
			{text = "不用了", note = "沒事發生", fx = {}}]},
	{id = "parade", name = "廟會遶境", img = "fireworks", text = "神轎經過，大家跟著走一圈，福氣滿滿，可是人也多到不行。",
		opts = [{text = "跟著走一圈", note = "生命回滿，但下一場對手多 8 點生命", fx = {full = true, next = {foe_hp = 8}}},
			{text = "繞路", note = "沒事發生", fx = {}}]},
	{id = "sale", name = "清倉大拍賣", img = "takeout", text = "收攤前的跳樓大拍賣，連你的貨都有人要收。",
		opts = [{text = "賣掉一張卡", note = "從牌組刪掉一張卡，拿 15 零錢", fx = {remove = true, change = 15}},
			{text = "不賣", note = "沒事發生", fx = {}}]},
	{id = "rival", name = "隔壁攤搶生意", img = "champion", text = "隔壁攤老闆下戰帖：「下一場讓你見識我的厲害！」",
		opts = [{text = "接受挑戰", note = "下一場對手起手多一張牌，打贏多拿 50 零錢", fx = {next = {foe_cards = 1, bonus = 50}}},
			{text = "不理他", note = "沒事發生", fx = {}}]},
]


# ---- 攤販熟練度：用哪位攤販打就累積哪位的經驗
const HERO_MAX_LV := 10
const XP_WIN := 50
const XP_DRAW := 30
const XP_LOSE := 20
const XP_PER_LEVEL := 10       # 難度每高一級多給的經驗
const XP_ONLINE := 20          # 連線對戰多給的經驗
const LV_COINS := 100          # 每升一級的獎勵
const LV_CRUMBS := 10
const HERO_TITLES := ["", "新手攤販", "新手攤販", "熟手攤販", "熟手攤販", "人氣攤販", "人氣攤販", "排隊名店", "排隊名店", "夜市達人", "夜市傳奇"]

## 熟練度解鎖的外觀（只是好看，不影響勝負）。kind：frame 頭像框、back 卡背、table 桌布、emote 喊話；n 是第幾款。
const MASTERY := [
	{lv = 2, kind = "emote", key = "m1"},
	{lv = 3, kind = "frame", n = 1},
	{lv = 4, kind = "back", n = 1},
	{lv = 5, kind = "table", n = 1},
	{lv = 6, kind = "emote", key = "m2"},
	{lv = 7, kind = "frame", n = 2},
	{lv = 8, kind = "back", n = 2},
	{lv = 9, kind = "table", n = 2},
	{lv = 10, kind = "frame", n = 3},
	{lv = 10, kind = "emote", key = "m3"},
]
const LOOK_KINDS := {frame = "頭像框", back = "卡背", table = "桌布", emote = "喊話"}
const FRAMES := ["沒有框", "木頭招牌框", "不鏽鋼框", "夜市傳奇金框"]
## 每位攤販的卡背和桌布各兩款：name 名稱、a 底色、b 花紋的顏色、img 中間的圖
const LOOKS := {
	chicken = {
		back = [{name = "雞排紙袋", a = "e8c48a", b = "b3261e", img = "cutlet"}, {name = "金黃酥脆", a = "c8741a", b = "ffd23f", img = "inferno"}],
		table = [{name = "紅白格子", pat = "check", a = "7a2420", b = "b85a50", img = "cutlet"}, {name = "炭火鐵網", pat = "mesh", a = "3a2320", b = "e0702a", img = "chili"}]},
	boba = {
		back = [{name = "奶茶封膜", a = "d9a878", b = "6b3f2a", img = "pearl"}, {name = "女王御用", a = "7a3f8f", b = "ffd23f", img = "general"}],
		table = [{name = "奶茶波浪", pat = "wave", a = "6b4632", b = "9c6b4a", img = "pearl"}, {name = "黑糖星空", pat = "dots", a = "2e1c3a", b = "b98a5a", img = "army"}]},
	tofu = {
		back = [{name = "花布包巾", a = "f0dcc8", b = "c8506a", img = "douhua"}, {name = "紅豆湯圓", a = "8f2f3f", b = "ffe9c8", img = "redbean"}],
		table = [{name = "阿嬤的花布", pat = "dots", a = "8a3a4e", b = "c8788a", img = "douhua"}, {name = "灶腳紅磚", pat = "brick", a = "5a2a22", b = "a8604a", img = "fd_kitchen"}]},
	ice = {
		back = [{name = "剉冰紙碗", a = "cfeaff", b = "3a8fd0", img = "mangoice"}, {name = "萬年冰晶", a = "24508f", b = "c8f4ff", img = "icelord"}],
		table = [{name = "清涼條紋", pat = "stripe", a = "2c5f8a", b = "5f9cc8", img = "snowball"}, {name = "極地夜空", pat = "dots", a = "14284a", b = "7fd8e8", img = "snowgiant"}]},
	goldfish = {
		back = [{name = "紙網十塊", a = "bfe6df", b = "e0702a", img = "papernet"}, {name = "錦鯉大旗", a = "b5341f", b = "ffd23f", img = "koi"}],
		table = [{name = "水池磁磚", pat = "tile", a = "1f6a72", b = "4aa0a0", img = "scoopkid"}, {name = "夜光水面", pat = "wave", a = "123a4a", b = "ff9a4a", img = "koi"}]},
	wok = {
		back = [{name = "熱炒菜單", a = "f2d98a", b = "b3261e", img = "friedrice"}, {name = "黑鐵鍋底", a = "2c2a34", b = "ff8a3a", img = "wokking"}],
		table = [{name = "塑膠紅桌巾", pat = "check", a = "8f2a2a", b = "c05a4a", img = "friedrice"}, {name = "大火快炒", pat = "wave", a = "33201c", b = "ff8a3a", img = "ironwok"}]},
}
const STAR_XP := 500      # 滿級之後，每累積這麼多經驗升一顆星
const STAR_COINS := 100   # 每顆星的獎勵
const STAR_CRUMBS := 20

# ---- 成就：達成後到「夜市紀錄」領獎。stat 對應 main.gd 的 stat_value()
const ACHS := [
	{id = "win1", name = "開張大吉", text = "贏得第一場對戰", stat = "wins", goal = 1, coins = 100, crumbs = 10},
	{id = "win10", name = "生意興隆", text = "累積贏得 10 場對戰", stat = "wins", goal = 10, coins = 300, crumbs = 20},
	{id = "win50", name = "夜市名店", text = "累積贏得 50 場對戰", stat = "wins", goal = 50, coins = 800, crumbs = 60},
	{id = "win100", name = "夜市傳奇", text = "累積贏得 100 場對戰", stat = "wins", goal = 100, coins = 1500, crumbs = 120},
	{id = "streak3", name = "手感發燙", text = "電腦對戰連勝 3 場", stat = "best_streak", goal = 3, coins = 150, crumbs = 10},
	{id = "streak5", name = "勢如破竹", text = "電腦對戰連勝 5 場", stat = "best_streak", goal = 5, coins = 300, crumbs = 25},
	{id = "hard", name = "踢館成功", text = "打贏「困難」的電腦", stat = "hard_wins", goal = 1, coins = 300, crumbs = 20},
	{id = "boss", name = "不公平也贏", text = "打贏「引趴斯波」的電腦", stat = "boss_wins", goal = 1, coins = 600, crumbs = 50},
	{id = "heroes", name = "六攤通吃", text = "每一位攤販都贏過一場", stat = "heroes_won", goal = 6, coins = 400, crumbs = 40},
	{id = "col60", name = "小小收藏家", text = "卡片收藏達到 60%", stat = "col_pct", goal = 60, coins = 200, crumbs = 15},
	{id = "col80", name = "大收藏家", text = "卡片收藏達到 80%", stat = "col_pct", goal = 80, coins = 400, crumbs = 40},
	{id = "col100", name = "全圖鑑", text = "卡片收藏達到 100%", stat = "col_pct", goal = 100, coins = 1000, crumbs = 150},
	{id = "legend", name = "歐氣爆發", text = "抽到一張傳說以上的卡", stat = "legends", goal = 1, coins = 100, crumbs = 20},
	{id = "pack10", name = "老主顧", text = "開 10 包卡包", stat = "packs", goal = 10, coins = 200, crumbs = 15},
	{id = "pack50", name = "包場", text = "開 50 包卡包", stat = "packs", goal = 50, coins = 600, crumbs = 50},
	{id = "online", name = "以牌會友", text = "打完一場連線對戰", stat = "online_games", goal = 1, coins = 200, crumbs = 15},
	{id = "fancy", name = "會動的收藏", text = "兌換第一個動態頭像或卡面", stat = "fancy_n", goal = 1, coins = 100, crumbs = 0},
	{id = "lv5", name = "熟門熟路", text = "任何一位攤販的熟練度到 5 級", stat = "max_hero_lv", goal = 5, coins = 300, crumbs = 30},
	{id = "quest10", name = "勤勞的攤販", text = "完成 10 個每日任務", stat = "quests_done", goal = 10, coins = 300, crumbs = 30},
	{id = "login7", name = "天天報到", text = "累積簽到 7 天", stat = "logins", goal = 7, coins = 300, crumbs = 30},
	{id = "special5", name = "嚐鮮派", text = "累積打贏 5 場今日特別場", stat = "special_wins", goal = 5, coins = 300, crumbs = 30},
	{id = "tour3", name = "逛到第三攤", text = "夜市巡迴一次過 3 攤", stat = "tour_best", goal = 3, coins = 200, crumbs = 20},
	{id = "tale1", name = "說完一篇", text = "打完任何一篇攤販踢館故事", stat = "tales", goal = 1, coins = 300, crumbs = 30},
	{id = "tale6", name = "夜市說書人", text = "六篇攤販踢館故事全部打完", stat = "tales", goal = 6, coins = 1000, crumbs = 100},
	{id = "spice2", name = "敢吃一點辣", text = "夜市黑白切全破「小辣」", stat = "cut_spice", goal = 2, coins = 800, crumbs = 80},
	{id = "spice4", name = "嘴巴噴火", text = "夜市黑白切全破「大辣」", stat = "cut_spice", goal = 4, coins = 2000, crumbs = 200},
	{id = "tour", name = "巡迴霸主", text = "完成一次夜市巡迴（八攤全過）", stat = "tour_clears", goal = 1, coins = 500, crumbs = 60},
]

# ---- 攤販的台詞：開場、喊話（讚、哎呀、謝謝）、血量低、打出招牌大卡、贏、輸
const EMOTES := [["hi", "打招呼"], ["good", "讚啦"], ["oops", "哎呀"], ["thanks", "謝謝"]]
const EMOTES_MORE := {m1 = "叫賣", m2 = "吐槽", m3 = "絕招"}   # 熟練度解鎖的喊話（台詞在 LINES）
const LINES := {
	chicken = {hi = "來喔來喔！現炸的雞排！", good = "這招有夠味！", oops = "哎唷，油太燙了…", thanks = "多謝捧場啦！",
		low = "火…火快熄了…", big = "看我的招牌！", win = "下次再來光顧啊！", lose = "今天提早收攤…",
		m1 = "現炸現賣，燙嘴不負責！", m2 = "你這塊還沒浮起來喔。", m3 = "四十年的老油，不是開玩笑的！"},
	boba = {hi = "歡迎光臨，要幾分甜？", good = "這杯我請！", oops = "珍珠撒了一地…", thanks = "謝謝惠顧～",
		low = "本宮的珍珠快用完了…", big = "見識女王的招牌！", win = "下一位～", lose = "今日售完…",
		m1 = "全糖全冰，快樂加倍！", m2 = "這杯…搖得不夠用心。", m3 = "珍珠全軍，聽本宮號令！"},
	tofu = {hi = "呷飽未？來碗豆花啦！", good = "乖孫，打得好！", oops = "唉唷喂呀…", thanks = "真乖，阿嬤疼你。",
		low = "阿嬤腰有點痠…", big = "阿嬤的手路菜來囉！", win = "有空再來看阿嬤喔！", lose = "阿嬤老了啦…",
		m1 = "豆花一碗，煩惱減半喔。", m2 = "囝仔，你衣服穿太少了。", m3 = "阿嬤煮過的豆花，比你走過的路還長。"},
	ice = {hi = "要加什麼料？通通有！", good = "透心涼，讚啦！", oops = "哇，冰化掉了啦！", thanks = "謝謝光臨～",
		low = "冰快融光了…", big = "超大碗的來囉！", win = "涼快了吧？", lose = "融化了…",
		m1 = "今天的芒果超甜的啦！", m2 = "你是不是快融化了？", m3 = "冰到你忘記夏天！"},
	goldfish = {hi = "來來來，一支網子十塊！", good = "哦？有兩下子嘛！", oops = "網子破了…", thanks = "撈到都算你的！",
		low = "魚快被撈光了啦…", big = "看我的鎮店之寶！", win = "願賭服輸，哈哈！", lose = "這次算你撈到…",
		m1 = "破了沒關係，再買一支！", m2 = "你這個手勢，一看就知道會破。", m3 = "整個池子都是我的！"},
	wok = {hi = "裡面坐！要炒什麼？", good = "夠鑊氣！", oops = "火太大，燒焦了…", thanks = "感謝啦，兄弟！",
		low = "瓦斯快沒了…", big = "這盤招牌菜請你！", win = "吃飽再來啊！", lose = "今天鍋子不順…",
		m1 = "大火快炒，三分鐘上菜！", m2 = "你這盤沒有鑊氣喔。", m3 = "鍋蓋一掀，通通站好！"},
}
## 動態頭像旁邊飄的小粒子（見 fx.gd 的 Ambient）
const HERO_AMBIENT := {chicken = "fire", boba = "pearl", tofu = "heart", ice = "snow", goldfish = "bubble", wok = "flame"}


static func today() -> String:
	return Time.get_date_string_from_system()


## 這一天的特別規則：七條輪流，連續兩天不會一樣。
static func daily_rule(day: String = "") -> String:
	var ids: Array = RULES.keys()
	var n := int(Time.get_unix_time_from_datetime_string(today() if day == "" else day) / 86400.0)
	return ids[posmod(n * 3 + 1, ids.size())]


## 給玩家挑的 n 個加持（已經疊滿的、別位攤販專屬的不會出現）。hero：這次用的攤販。
static func roll_boons(have: Dictionary, hero: String = "", n: int = 3) -> Array:
	var ids: Array = []
	for id in BOONS:
		if int(have.get(str(id), 0)) < int(BOONS[id].max) and boon_for(str(id), hero):
			ids.append(str(id))   # 存成一般字串：之後要跟存檔讀回來的比
	ids.shuffle()
	return ids.slice(0, n)


## 這個加持這位攤販能不能用（一般加持大家都能用）。
static func boon_for(id: String, hero: String) -> bool:
	return BOONS.has(id) and (not BOONS[id].has("hero") or str(BOONS[id].hero) == hero)


## 升到下一級需要多少經驗。
static func xp_need(lv: int) -> int:
	return 60 + lv * 40


## 把累積的經驗換算成 {lv 等級, cur 這一級已經累積的, need 這一級總共要多少, star 滿級之後的星星}。
static func hero_level(xp: int) -> Dictionary:
	var lv := 1
	while lv < HERO_MAX_LV and xp >= xp_need(lv):
		xp -= xp_need(lv)
		lv += 1
	if lv >= HERO_MAX_LV:
		return {lv = HERO_MAX_LV, cur = xp % STAR_XP, need = STAR_XP, star = floori(xp / float(STAR_XP))}
	return {lv = lv, cur = xp, need = xp_need(lv), star = 0}


## 「7 級」，滿級之後加上星星：「10 級 ★3」。
static func level_text(lv: Dictionary) -> String:
	return "%d 級" % lv.lv + (" ★%d" % int(lv.star) if int(lv.star) > 0 else "")


## 這個等級的頭像框／卡背／桌布解鎖到第幾款。
static func unlocked(kind: String, lv: int) -> int:
	var n := 0
	for m in MASTERY:
		if m.kind == kind and m.has("n") and int(m.lv) <= lv:
			n = maxi(n, int(m.n))
	return n


## 這個等級能用的喊話：[[代號, 按鈕文字]...]
static func emotes_at(lv: int) -> Array:
	var out: Array = EMOTES.duplicate()
	for m in MASTERY:
		if m.kind == "emote" and int(m.lv) <= lv:
			out.append([m.key, EMOTES_MORE[m.key]])
	return out


## 這個獎勵叫什麼名字。
static func look_name(hid: String, kind: String, n: int) -> String:
	if kind == "frame":
		return FRAMES[clampi(n, 0, FRAMES.size() - 1)]
	return "原本的" + str(LOOK_KINDS[kind]) if n <= 0 else str(LOOKS[hid][kind][n - 1].name)


static func line(hid: String, key: String) -> String:
	return str(LINES.get(hid, {}).get(key, ""))


## 任務顯示的文字（指定攤販的任務要帶入名字）。
static func quest_text(q: Dictionary) -> String:
	var def: Dictionary = QUESTS[q.id]
	if q.id == "hero":
		return def.text % DB.HEROES[q.get("hero", DB.HEROES.keys()[0])].name
	return def.text


## 抽一個新任務（不跟 taken 裡已經有的重複）。
static func roll_quest(taken: Array) -> Dictionary:
	var ids: Array = QUESTS.keys().filter(func(id: String) -> bool: return not taken.has(id))
	var id: String = ids.pick_random()
	var q := {id = id, n = 0, got = false}
	if id == "hero":
		q["hero"] = str(DB.HEROES.keys().pick_random())
	return q


static func roll_quests() -> Array:
	var out: Array = []
	var taken: Array = []
	for i in QUEST_COUNT:
		var q := roll_quest(taken)
		taken.append(q.id)
		out.append(q)
	return out


## 這個事件會讓這個任務前進多少。hero：這一局玩家用的攤販。
static func quest_gain(q: Dictionary, ev: String, n: int, hero: String) -> int:
	if q.get("got", false) or not QUESTS.has(q.id):
		return 0
	var def: Dictionary = QUESTS[q.id]
	if q.n >= def.goal:
		return 0
	if def.ev == ev or (def.ev == "win_hero" and ev == "win" and q.get("hero", "") == hero):
		return mini(n, def.goal - int(q.n))
	return 0
