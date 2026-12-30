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

# ---- 招牌加持：夜市黑白切和無盡夜市車輪戰裡挑來帶著走的加成
## 招牌加持。max：最多疊幾個；img：圖示用哪張卡面圖。效果寫在 main.gd（搜尋 boon(）
const BOONS := {
	hp = {name = "多一碗", text = "你的攤販生命 +6。", max = 3, img = "bao"},
	redpack = {name = "零錢包", text = "每場開打時，手上多一個紅包。", max = 2, img = "coin"},
	card = {name = "備料充足", text = "每場起手多拿一張牌。", max = 2, img = "takeout"},
	atk = {name = "重口味", text = "你的手下上場時攻擊力 +1。", max = 1, img = "pepper"},
	sturdy = {name = "加大份", text = "你的手下上場時生命 +1。", max = 2, img = "bigger"},
	heal = {name = "養生湯", text = "你的每個回合開始時，攤販回復 2 點生命。", max = 2, img = "power_bowl"},
	helper = {name = "工讀生", text = "每場開打時，場上先站一個「鍋貼小弟」。", max = 2, img = "lil"},
	sec_start = {name = "暗巷埋伏", text = "每場開打時，先隨機蓋下一張暗招。", max = 2, img = "c_th_lookout"},
	sec_cheap = {name = "熟門熟路", text = "你的暗招少 1 費。", max = 1, img = "c_th_advisor", need = "secret"},   # need：牌組裡有暗招才會出現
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
const CUT_ALLEY_PRICE := [15, 30, 45, 70, 100]   # 神秘攤「暗巷交易」賣暗招的價錢（照稀有度）
const CUT_ALLEY_CARDS := 3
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
## level 電腦難度；hp／cards／coin 對手多幾點生命、起手多幾張牌、多幾枚銅板；secrets 頭目開場先蓋著幾個隨機暗招（2026-12-22 加上暗招時，頭目的生命和起手牌調少，過關率才不變）。數值是用 --simcut 量出來的。
const CUT_ACTS := [
	{fights = [{level = 0, hp = 0, cards = 0, coin = 0}, {level = 0, hp = 4, cards = 0, coin = 0}, {level = 1, hp = 0, cards = 0, coin = 0}],
		boss = {level = 2, hp = 6, cards = 0, coin = 0, secrets = 1}, change = 18, boss_change = 60},
	{fights = [{level = 2, hp = 0, cards = 0, coin = 0}, {level = 2, hp = 6, cards = 1, coin = 0}, {level = 2, hp = 10, cards = 1, coin = 0}],
		boss = {level = 2, hp = 10, cards = 1, coin = 1, secrets = 2}, change = 24, boss_change = 80},
	{fights = [{level = 3, hp = 0, cards = 0, coin = 0}, {level = 3, hp = 8, cards = 1, coin = 0}, {level = 3, hp = 14, cards = 1, coin = 1}],
		boss = {level = 3, hp = 22, cards = 1, coin = 2, secrets = 3}, change = 30, boss_change = 0},
]

# ---- 無盡夜市車輪戰：付 WHEEL_FEE 入場，自己挑一位攤販，帶他在夜市備攤排好的那副牌組上場（2026-12-29 起不再現場選牌，
#      跟夜市黑白切才不會重複，收來的卡也有地方用），再從三個招牌加持裡挑一個。
#      接著一關一關打隨機的對手，打到輸為止，攤販的生命一路帶著走。每 WHEEL_STRONG 關是強力攤販，每 WHEEL_BOSS 關是夜市大魔王
#      （明星夜市戰役的頭目，帶著自己那一章的規則）。每過 WHEEL_SUPPLY 關補給一次，三樣挑一樣：生命回滿、加一張卡、招牌加持。
#      過關的金幣當場發：WHEEL_PAY。
const WHEEL_FEE := 1000
const WHEEL_DECK := 30            # 一開始的牌組張數（玩家自己那一副，跟一般牌組一樣）
const WHEEL_DECK_MIN := 20        # 讀回進度時牌組至少要有幾張（以前現場選牌的那幾趟是 20 張起跳），不夠就換成玩家現在的牌組
const WHEEL_DECK_MAX := 40        # 牌組最多幾張（滿了再加卡，要換掉一張）
const WHEEL_HP := 30              # 攤販一開始的生命上限
const WHEEL_WIN_HEAL := 3         # 每打贏一場回幾點生命
const WHEEL_SUPPLY := 2           # 每過幾關補給一次
const WHEEL_STRONG := 3           # 每幾關是強力攤販
const WHEEL_BOSS := 10            # 每幾關是夜市大魔王
const WHEEL_PAY := {small = 100, strong = 300, boss = 1000}
const WHEEL_BOSS_CRUMBS := 40     # 打倒大魔王另外給的屑屑
## 過關加碼（2026-12-30 使用者定第 10、20 關，其他照我列的表）：過了這一關另外再給，每一趟都給。
## coins 金幣、tickets 卡包券、crumbs 屑屑。第 WHEEL_BONUS_LOOP_FROM 關起每個大魔王都給 WHEEL_BONUS_LOOP，不再往上加。
const WHEEL_BONUS := {
	5: {tickets = 1},
	10: {tickets = 3},
	20: {coins = 1000},
	30: {tickets = 5, crumbs = 200},
	40: {coins = 2000, tickets = 5},
	50: {tickets = 10, crumbs = 500},
}
const WHEEL_BONUS_LOOP := {coins = 1000, tickets = 3}
const WHEEL_BONUS_LOOP_FROM := 60
## 第一次打倒第 WHEEL_BACK_AT 關的大魔王送的卡背（外觀編號 WHEEL_BACK_N）。第 50 關的稱號「夜市傳說」在 TITLES（wheel50）。
const WHEEL_BACK_AT := 30
const WHEEL_BACK_N := 400
const WHEEL_BACK := {name = "無盡夜市", a = "2a1a52", b = "ffd23f", img = "wh_endless"}
const WHEEL_NOCAP := ["hp", "heal", "sturdy", "redpack"]   # 在車輪戰裡沒有數量上限的招牌加持
const WHEEL_NOCAP_MAX := 99
const WHEEL_KINDS := {
	small = {name = "一般攤販", short = "", col = "d8cfee"},
	strong = {name = "強力攤販", short = "強", col = "ffb84a"},
	boss = {name = "夜市大魔王", short = "王", col = "ff6a5a"},
}
## 第 1～10 關的對手。level 電腦難度；hp／cards／coin 對手多幾點生命（負的是比較少）、起手多幾張牌、多幾枚銅板。
## pow：基本牌組換上幾張強卡，99 是整副完整牌組；沒寫的一般攤販用基本牌組。第一輪的對手不跟著玩家的牌組變強。
## 數值是用 --simwheel 量出來的（2026-12-29 改成帶自己的牌組之後重量，困難腦袋各 240 趟）：
##   帶基本牌組平均過 5.6 關（46% 過第 6 關回本、5% 打倒第 10 關的大魔王）；
##   基本牌組換 8 張強卡平均 6.8 關（63%、15%）；整副完整牌組平均 7.9 關（73%、25%）。
##   換 8 張強卡時每一關的過關率大約 99／98／92／98／88／82／87／74／87／42%。
## 「普通」的電腦比「簡單」強很多（同樣條件過關率差 15 點以上），所以前四關用簡單的腦袋，第 5 關起才換普通、第 9 關起困難。
const WHEEL_STAGES := [
	{level = 0, hp = 0, cards = 0, coin = 0},
	{level = 0, hp = 3, cards = 0, coin = 0},
	{level = 0, hp = 8, cards = 1, coin = 0, pow = 8},     # 3 強
	{level = 0, hp = 8, cards = 1, coin = 0, pow = 4},
	{level = 1, hp = 0, cards = 0, coin = 0, pow = 4},
	{level = 1, hp = 4, cards = 0, coin = 0, pow = 10},     # 6 強
	{level = 1, hp = 4, cards = 0, coin = 0, pow = 8},
	{level = 1, hp = 6, cards = 1, coin = 0, pow = 10},
	{level = 2, hp = 4, cards = 0, coin = 0, pow = 12},    # 9 強
	{level = 2, hp = 8, cards = 0, coin = 0, pow = 99},    # 10 大魔王
]
## 第 11 關以後：每多一輪（十關）對手再多 WHEEL_LAP_HP 點生命；第二輪起至少是「困難」，第三輪起是「引趴斯波」。
## 起手牌每兩輪多一張（第二輪先加一張），銅板每兩輪多一枚。
const WHEEL_LAP_HP := 8
## 大魔王照這個順序輪流登場，十位都出過了就從頭再來。war：戰役哪一章的頭目；text：規則的說明（沒寫就用戰役那一關的）。
const WHEEL_BOSSES := [
	{war = "ningxia", text = "每四個回合端出一個滷蛋衛兵；生命剩一半以下時，再端出一個蚵仔煎盾衛和一個蚵仔小兵。"},
	{war = "bangka", text = "每五個回合爬出一條有毒的小青蛇；生命剩一半以下時，再爬出兩條。"},
	{war = "airfield", text = "每兩個回合飛來一架紙飛機（1/1，上場就能攻擊）；生命剩一半以下時，再飛來三架。"},
	{war = "gongguan", text = "場上先坐著兩位社員（1/2【擋路】），每三個回合再來一位；生命剩一半以下時，再來三位。"},
	{war = "jingmei", text = "這一攤傳了三代：阿公倒下後阿爸接手（24 點生命），阿爸倒下後孫女接手（20 點生命），接手時各帶兩個滷蛋衛兵。"},
	{war = "bitan"},
	{war = "taoyuan"},
	{war = "zhongli"},
	{war = "hsinchu"},
	{war = "miaoli"},
]


## 第 n 關（1 起算）是哪一種對手：small 一般攤販、strong 強力攤販、boss 夜市大魔王。
static func wheel_kind(n: int) -> String:
	if n % WHEEL_BOSS == 0:
		return "boss"
	return "strong" if n % WHEEL_STRONG == 0 else "small"


static func wheel_pay(n: int) -> int:
	return int(WHEEL_PAY[wheel_kind(n)])


## 第 n 關的過關加碼：{coins, tickets, crumbs}（沒有就是空的）。
static func wheel_bonus(n: int) -> Dictionary:
	if WHEEL_BONUS.has(n):
		return WHEEL_BONUS[n]
	if n >= WHEEL_BONUS_LOOP_FROM and n % WHEEL_BOSS == 0:
		return WHEEL_BONUS_LOOP
	return {}


## 第 n 關之後（不含）最近的一個有加碼的關卡。
static func wheel_bonus_next(n: int) -> int:
	for k in range(n + 1, n + WHEEL_BOSS * 2 + 1):
		if not wheel_bonus(k).is_empty():
			return k
	return 0


## 第 n 關（1 起算）的對手：{kind, level, hp, cards, coin}。
static func wheel_stage(n: int) -> Dictionary:
	n = maxi(1, n)
	var lap := (n - 1) / WHEEL_STAGES.size()
	var s: Dictionary = WHEEL_STAGES[(n - 1) % WHEEL_STAGES.size()].duplicate()
	s["kind"] = wheel_kind(n)
	if lap > 0:
		s.level = 3 if lap >= 2 else maxi(int(s.level), 2)
		s.erase("pow")   # 第二輪起，強力攤販和大魔王都是整副完整牌組
		s.hp = int(s.hp) + WHEEL_LAP_HP * lap
		s.cards = int(s.cards) + (lap + 1) / 2
		s.coin = int(s.coin) + lap / 2
	return s


## 這個招牌加持在車輪戰裡最多疊幾個。
static func wheel_boon_max(id: String) -> int:
	if not BOONS.has(id):
		return 0
	return WHEEL_NOCAP_MAX if WHEEL_NOCAP.has(id) else int(BOONS[id].max)


## 第 act 段（0 起算）第 col 個路口的打架攤對手；col == CUT_COLS 是頭目。
static func cut_foe_stage(act: int, col: int) -> Dictionary:
	var a: Dictionary = CUT_ACTS[clampi(act, 0, CUT_ACTS.size() - 1)]
	if col >= CUT_COLS:
		return a.boss
	return a.fights[clampi(col * 3 / CUT_COLS, 0, 2)]


## 神秘攤的事件。每個選項的 fx：
##   cost 先付零錢（不夠就不能選）、change 拿零錢、hp 回／扣生命、max_hp 生命上限、full 回滿生命、
##   boon 挑一個招牌加持、up 隨機升級一張卡、remove 刪一張卡、gamble [機率, 零錢] 賭一把、alley 打開只賣暗招的小攤、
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
	{id = "alley", name = "暗巷交易", img = "c_th_deal", text = "巷子裡有人壓低聲音叫住你：「要不要看看好貨？都是道上的暗招，別處買不到。」",
		opts = [{text = "看看貨", note = "從三張暗招裡花零錢買，比小吃攤便宜", fx = {alley = true}},
			{text = "快步走開", note = "沒事發生", fx = {}}]},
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

# ---- 每月夜市季：每個月一個主題，打完一場就有積分，每 SEASON_STEP 分升一級，獎勵自動入帳（全部免費）。
#      過了那個月，沒拿到的限定外觀和稱號可以到「屑屑兌換所」用屑屑換。月份換了積分就重算。
const SEASON_FIRST := 2026 * 12 + 11   # 第一季：2026 年 12 月（年 × 12 ＋ 月 － 1）
const SEASON_STEP := 100
const SEASON_MAX := 10
const SEASON_PTS := {win = 30, draw = 20, lose = 15, level = 5, online = 10, quest = 20}   # level：難度每高一級；quest：每日任務領獎
const SEASON_HERO := 1.5               # 用本月主打的攤販，積分多五成
const SEASON_REWARDS := [   # 第 1～10 級。look：那一季限定的外觀；title：那一季限定的稱號
	{coins = 100}, {crumbs = 20}, {look = "table"}, {coins = 150}, {title = true},
	{crumbs = 30}, {coins = 200}, {look = "back"}, {coins = 300}, {look = "frame"},
]
const SEASON_OVER := {coins = 50}      # 滿級之後，每多 SEASON_STEP 分
const SEASON_AGAIN := {crumbs = 40}    # 去年已經拿過同一季的外觀：改給屑屑
const SEASON_PRICE := {table = 200, title = 150, back = 250, frame = 400}   # 過季之後用屑屑換的價錢
## 一月到十二月。hero 是本月主打的攤販；back、table 的格式跟 LOOKS 一樣；frame 的 a／b／gem 是外框、亮邊、角落寶石的顏色；
## show 是稱號的開場演出（move 見 fx.gd 的 Parade）。
const SEASONS := [
	{name = "年貨大街", text = "整條街都是糖果、春聯和喊破喉嚨的老闆。", col = "c62828", hero = "goldfish", title = "年貨掃街王", say = "讓一讓！這條街我包了！",
		back = {name = "大吉大利", a = "b3261e", b = "ffd23f", img = "sn_01"}, table = {name = "滿地紅包", pat = "dots", a = "6e1418", b = "ffb84a", img = "sn_01"},
		frame = {name = "春聯紅框", a = "c62828", b = "ffd9a0", gem = "ffd23f"}, show = {move = "rain", img = "coin", cols = ["ffd23f", "ff6b4a", "fff2b0"]}},
	{name = "元宵燈會", text = "提著燈籠逛夜市，猜對燈謎多送一顆湯圓。", col = "e0702a", hero = "tofu", title = "提燈小隊長", say = "燈籠舉高，跟緊我！",
		back = {name = "花燈高掛", a = "7a2a1a", b = "ffb84a", img = "sn_02"}, table = {name = "燈籠長街", pat = "wave", a = "3a1a2a", b = "ff8a4a", img = "sn_02"},
		frame = {name = "竹編燈籠框", a = "e0702a", b = "ffe0a0", gem = "ff5a3a"}, show = {move = "rise", img = "sn_02", cols = ["ffb84a", "ff7a3a", "ffe9a8"]}},
	{name = "春天花市", text = "買蔥送花、買花送笑容，夜市飄著花香。", col = "e87aa8", hero = "boba", title = "花市小霸王", say = "花開了，生意也開了！",
		back = {name = "花開滿盆", a = "f7c8d8", b = "c8406a", img = "sn_03"}, table = {name = "落花小徑", pat = "dots", a = "4a6a3a", b = "ffb3d1", img = "sn_03"},
		frame = {name = "花圈框", a = "e87aa8", b = "ffe6f0", gem = "7ad06a"}, show = {move = "rain", img = "sn_03", cols = ["ffb3d1", "ff7ab8", "ffffff"]}},
	{name = "童玩節", text = "彈珠台、風車、捏麵人，大人比小孩還認真。", col = "2f9fd0", hero = "goldfish", title = "永遠的囝仔王", say = "玩輸的人要請客喔！",
		back = {name = "彩色風車", a = "bfe6f7", b = "e0503a", img = "sn_04"}, table = {name = "跳格子", pat = "tile", a = "1f5a7a", b = "ffd23f", img = "sn_04"},
		frame = {name = "積木框", a = "2f9fd0", b = "ffe14d", gem = "ff5a6a"}, show = {move = "swirl", img = "sn_04", cols = ["ffd23f", "5ae0ff", "ff6b8a"]}},
	{name = "媽媽的灶腳", text = "今天媽媽不煮飯，全家來夜市吃到飽。", col = "d8507a", hero = "tofu", title = "灶腳總司令", say = "吃飽了沒？沒有就坐下！",
		back = {name = "康乃馨卡片", a = "ffe6ec", b = "d8406a", img = "sn_05"}, table = {name = "碎花圍裙", pat = "check", a = "8a2f4e", b = "f0a0b8", img = "sn_05"},
		frame = {name = "蕾絲框", a = "f0a0b8", b = "fff5f8", gem = "d8406a"}, show = {move = "rise", img = "sn_05", cols = ["ff8ab0", "ffd0e0", "ffffff"]}},
	{name = "端午粽香", text = "南部粽、北部粽，今天不吵架，通通來一顆。", col = "3f8f4a", hero = "wok", title = "包粽狀元", say = "這顆包得紮實，請慢用！",
		back = {name = "粽葉包好", a = "2f6a3a", b = "e8d08a", img = "sn_06"}, table = {name = "龍舟水花", pat = "wave", a = "1a4a4a", b = "6ad0a0", img = "sn_06"},
		frame = {name = "竹葉框", a = "3f8f4a", b = "d8f0a0", gem = "e8c04a"}, show = {move = "dash", img = "sn_06", cols = ["7ad06a", "e8d08a", "bff0c8"]}},
	{name = "盛夏冰品祭", text = "熱到柏油路會黏腳，每一攤都在賣冰。", col = "2fb0c8", hero = "ice", title = "消暑大隊長", say = "熱？站我後面就不熱了。",
		back = {name = "西瓜切片", a = "2f8f4a", b = "ff6b6b", img = "sn_07"}, table = {name = "沙灘條紋", pat = "stripe", a = "1a6a8a", b = "9fe8f0", img = "sn_07"},
		frame = {name = "西瓜皮框", a = "2f9f4a", b = "c8ffb0", gem = "ff5a6a"}, show = {move = "burst", img = "sn_07", cols = ["5ae0ff", "c8f4ff", "ff6b6b"]}},
	{name = "普渡大拜拜", text = "供桌排滿整條街，好兄弟今天也來逛夜市。", col = "4a5ac8", hero = "goldfish", title = "好兄弟的好兄弟", say = "後面那位…也是客人，請坐。",
		back = {name = "水燈順流", a = "1c2a5a", b = "ffd98a", img = "sn_08"}, table = {name = "夜河水燈", pat = "wave", a = "141c3c", b = "7a9aff", img = "sn_08"},
		frame = {name = "水燈框", a = "4a5ac8", b = "c8d8ff", gem = "ffd98a"}, show = {move = "rise", img = "sn_08", cols = ["7a9aff", "ffd98a", "c8d8ff"]}},
	{name = "中秋烤肉", text = "月亮圓圓，烤肉香香，整條街都是炭火味。", col = "e0a02a", hero = "chicken", title = "烤肉值星官", say = "肉還沒熟，誰都不准夾！",
		back = {name = "柚子與月亮", a = "1f2a4a", b = "ffe08a", img = "sn_09"}, table = {name = "烤肉網", pat = "mesh", a = "2e2224", b = "ff9a3a", img = "sn_09"},
		frame = {name = "滿月框", a = "e0a02a", b = "fff6c8", gem = "8ad06a"}, show = {move = "rise", img = "", cols = ["ff8a3a", "ffd23f", "ff5a2a"]}},
	{name = "廟會遶境", text = "鑼鼓一響，神轎來了，夜市自動讓出一條路。", col = "b8860b", hero = "chicken", title = "遶境開路先鋒", say = "鑼鼓陣，跟我走！",
		back = {name = "獅頭開道", a = "8f1f2a", b = "ffc83d", img = "sn_10"}, table = {name = "金磚廟埕", pat = "brick", a = "5a2a1a", b = "e0a84a", img = "sn_10"},
		frame = {name = "廟頂金框", a = "d89a1a", b = "fff0a8", gem = "e0335e"}, show = {move = "dash", img = "sn_10", cols = ["ffc83d", "ff5a4a", "fff0a8"]}},
	{name = "進補藥燉", text = "天氣一涼，藥燉排骨的大鍋就咕嚕咕嚕響。", col = "8a5a3a", hero = "wok", title = "藥燉老師傅", say = "先喝湯，再說話。",
		back = {name = "陶甕封口", a = "6a3a22", b = "f0c88a", img = "sn_11"}, table = {name = "藥材抽屜", pat = "tile", a = "4a2c1e", b = "c8925a", img = "sn_11"},
		frame = {name = "老木頭框", a = "8a5a3a", b = "f0d0a0", gem = "c83a2a"}, show = {move = "swirl", img = "sn_11", cols = ["f0c88a", "ffffff", "ff9a5a"]}},
	{name = "跨年倒數", text = "五、四、三、二、一！煙火把整條夜市照亮。", col = "5a4ad0", hero = "boba", title = "跨年倒數王", say = "五、四、三、二、一，開打！",
		back = {name = "午夜煙火", a = "1a1440", b = "ffd23f", img = "sn_12"}, table = {name = "煙火夜空", pat = "dots", a = "120e30", b = "b08aff", img = "sn_12"},
		frame = {name = "星光框", a = "7a5af0", b = "e8dcff", gem = "ffe14d"}, show = {move = "burst", img = "", cols = ["ffd23f", "ff7ab8", "7bd0ff"]}},
]

## 現在是哪一季：「2026-12」。day 是「2026-12-20」這種日期。
static func season_id(day: String = "") -> String:
	return (today() if day == "" else day).substr(0, 7)


static func season_month(sid: String) -> int:
	return clampi(int(sid.get_slice("-", 1)), 1, 12)


static func season(m: int) -> Dictionary:
	return SEASONS[clampi(m, 1, 12) - 1]


## 已經過季、可以用屑屑換的月份（從第一季開始算，這個月的不算）。
static func seasons_past(sid: String) -> Array:
	var now := int(sid.get_slice("-", 0)) * 12 + season_month(sid) - 1
	var out: Array = []
	for k in range(SEASON_FIRST, now):
		var m := k % 12 + 1
		if not out.has(m) and m != season_month(sid):
			out.append(m)
	return out


## 這個月還剩幾天（含今天）。
static func season_left(day: String = "") -> int:
	var d := Time.get_datetime_dict_from_datetime_string(today() if day == "" else day, false)
	var ny: int = int(d.year) + (1 if int(d.month) == 12 else 0)
	var nm: int = int(d.month) % 12 + 1
	var t0 := Time.get_unix_time_from_datetime_string("%04d-%02d-%02d" % [d.year, d.month, d.day])
	return int((Time.get_unix_time_from_datetime_string("%04d-%02d-01" % [ny, nm]) - t0) / 86400)


# ---- 外觀的編號：0 沒有、1～3 熟練度、100＋月份 夜市季、MASTER_N 全收藏的框、WAR_N 起 明星夜市戰役的卡背、WHEEL_BACK_N 車輪戰的卡背、
#      1000 以上 集滿某個系列的卡背
const MASTER_N := 200
## 明星夜市戰役的限定卡背（編號 WAR_N＋第幾款；哪一關送寫在 story.gd 的 prize.back）。
const WAR_N := 300
const WAR_BACKS := [
	{name = "寧夏紅燈籠", a = "9c1f2b", b = "ffd23f", img = "fd_crowd"},
	{name = "艋舺紅牌樓", a = "5a1420", b = "ffb84a", img = "bk_arch"},
	{name = "南機場紙飛機", a = "1f3a5a", b = "9fd8ff", img = "nj_plane"},
	{name = "公館水源地", a = "0f4a5a", b = "8ff0e0", img = "gg_tap"},
	{name = "景美老水梘", a = "4a2f1a", b = "9fe0ff", img = "jm_flume"},
	{name = "碧潭吊橋", a = "0e3f4f", b = "ffe9a8", img = "bt_bridge"},
	{name = "桃園大廟", a = "7a1a14", b = "ffd23f", img = "ty_roof"},
	{name = "眷村紅門", a = "2f4a3a", b = "ffe9a8", img = "zl_gate"},
	{name = "新竹風車", a = "1f3d5c", b = "ffe9a8", img = "hc_wheel"},
	{name = "苗栗桐花", a = "24402f", b = "ffe9a8", img = "ml_tung"},
]
## 卡片造型：把一張卡的圖換成另一張（名字和效果不變）。card 是哪張卡、img 換成哪張圖；拿到之後記在 prof.extras 的「skin:代號」，
## 正在用的記在 prof.skins（卡片代號 → 造型代號）。對戰時跟著外觀一起帶進去，對手也看得到。
const SKINS := {
	nx_inspector = {card = "guard", name = "寧夏環保稽查員", img = "nx_inspector"},
	bk_pomp = {card = "mochi", name = "艋舺油頭力士", img = "bk_pomp"},
	nj_pilot = {card = "eggcake", name = "南機場小飛官", img = "nj_pilot"},
	gg_grad = {card = "egg", name = "公館畢業滷蛋", img = "gg_grad"},
	jm_hiker = {card = "corn", name = "景美登山玉米", img = "jm_hiker"},
	bt_rower = {card = "squid", name = "碧潭划船魷魚", img = "bt_rower"},
	ty_lace = {card = "dumpling", name = "桃園冰花鍋貼", img = "ty_lace"},
	zl_wallcat = {card = "cat", name = "中壢眷村貓", img = "zl_wallcat"},
	hc_marble = {card = "ramune", name = "新竹玻璃彈珠槍手", img = "hc_marble"},
	ml_firedragon = {card = "dragon", name = "苗栗炸龍", img = "ml_firedragon"},
}
const MASTER_FRAME := {name = "圖鑑大師框", a = "e0335e", b = "ffe9a8", gem = "5ae0ff"}

static func col_n(sid: String) -> int:
	return 1000 + int(sid.hash() % 1000000)


## 系列的短名字：「夜市擴充包-經典攤位」→「經典攤位」。
static func col_name(s: Dictionary) -> String:
	var n := str(s.name)
	return n.get_slice("-", n.get_slice_count("-") - 1).strip_edges()


## 100 以上的外觀長什麼樣子；沒有這一款就回傳空的。
static func look_extra(kind: String, n: int) -> Dictionary:
	if n > 100 and n <= 112 and kind in ["frame", "back", "table"]:
		return SEASONS[n - 101][kind]
	if n == MASTER_N and kind == "frame":
		return MASTER_FRAME
	if n >= WAR_N and n < WAR_N + WAR_BACKS.size() and kind == "back":
		return WAR_BACKS[n - WAR_N]
	if n == WHEEL_BACK_N and kind == "back":
		return WHEEL_BACK
	if n >= 1000 and kind == "back":
		for s in DB.SERIES:
			if col_n(str(s.id)) == n:
				var c := Color(str(s.color))
				var star: Array = DB.pool("", str(s.id)).filter(func(id: String) -> bool: return not DB.CARDS[id].has("cls") or DB.CARDS[id].cls == "neutral")
				star.sort_custom(func(a: String, b: String) -> bool: return DB.rar_of(a) > DB.rar_of(b) or (DB.rar_of(a) == DB.rar_of(b) and a < b))
				return {name = col_name(s) + "卡背", a = c.lerp(Color("1a1030"), 0.45).to_html(false), b = c.lerp(Color("ffe08a"), 0.6).to_html(false), img = star[0] if not star.is_empty() else "coin"}
	return {}


static func look_data(hid: String, kind: String, n: int) -> Dictionary:
	if n > 100:
		return look_extra(kind, n)
	if n <= 0 or kind == "frame" or not LOOKS.has(hid):
		return {}
	return LOOKS[hid][kind][mini(n, LOOKS[hid][kind].size()) - 1]


# ---- 收藏家：把一個系列的卡收集齊全，拿那個系列限定的卡背和稱號；每個系列都集滿再多一個頭像框
const COL_HALF := {crumbs = 30}                  # 收集到一半
const COL_FULL := {coins = 500, crumbs = 50}     # 收集齊全（另外加卡背和稱號）
const COL_MASTER := {coins = 2000, crumbs = 200} # 全部系列（另外加頭像框和稱號）

# ---- 稱號：自己挑一個掛在名字下面，對手看得到。stat／goal 對應 main.gd 的 stat_value()；hero：那位攤販熟練度滿級；extra：要另外拿到的。
#      有 show 的是特殊稱號：開打前會有一段自己的開場演出。
const TITLES := [
	{id = "new", name = "夜市新鮮人", how = "打完第一場對戰", stat = "games", goal = 1},
	{id = "win10", name = "生意興隆", how = "累積贏得 10 場對戰", stat = "wins", goal = 10},
	{id = "win50", name = "排隊名攤", how = "累積贏得 50 場對戰", stat = "wins", goal = 50},
	{id = "win100", name = "夜市傳奇", how = "累積贏得 100 場對戰", stat = "wins", goal = 100, say = "這條夜市，我說了算。",
		show = {move = "burst", img = "", cols = ["ffd23f", "fff2b0", "ff8a3a"]}},
	{id = "login7", name = "天天報到", how = "累積簽到 7 天", stat = "logins", goal = 7},
	{id = "online", name = "以牌會友", how = "打完一場連線對戰", stat = "online_games", goal = 1},
	{id = "streak5", name = "勢如破竹", how = "電腦對戰連勝 5 場", stat = "best_streak", goal = 5},
	{id = "heroes", name = "六攤通吃", how = "每一位攤販都贏過一場", stat = "heroes_won", goal = 6},
	{id = "boss", name = "斯波剋星", how = "打贏「引趴斯波」的電腦", stat = "boss_wins", goal = 1, say = "不公平？我也贏過。",
		show = {move = "dash", img = "champion", cols = ["ff5a5a", "ffd23f", "ffffff"]}},
	{id = "tales", name = "夜市說書人", how = "六篇攤販外傳全部打完", stat = "tales", goal = 6, say = "話說那一夜，燈火通明…",
		show = {move = "swirl", img = "c_al_recipe", cols = ["ffe9a8", "c9a7ff", "ffffff"]}},
	# 夜市巡迴已經收攤（跟無盡夜市車輪戰太像）。gone：絕版，以前拿到的人留著，沒拿到的人在清單裡看不到
	{id = "tour", name = "巡迴霸主", how = "完成過一次夜市巡迴（這個模式已經收攤，稱號絕版）", stat = "tour_clears", goal = 1, gone = true, say = "八攤都吃遍了，換你這攤。",
		show = {move = "dash", img = "coin", cols = ["ffd23f", "ff7ab8", "7bd0ff"]}},
	{id = "quest10", name = "使命必達", how = "在對戰中完成 10 次任務卡", stat = "quest_cards", goal = 10},
	{id = "secret30", name = "老謀深算", how = "在對戰中翻開 30 次暗招", stat = "secret_flips", goal = 30, say = "你每一步，都在我的算盤裡。",
		show = {move = "swirl", img = "abacus", cols = ["b06bff", "5ae0ff", "ffd23f"]}},
	{id = "spice1", name = "黑白切常客", how = "夜市黑白切全破「原味」", stat = "spice", goal = 1},
	{id = "spice2", name = "小辣達人", how = "夜市黑白切全破「小辣」", stat = "spice", goal = 2},
	{id = "spice3", name = "中辣老饕", how = "夜市黑白切全破「中辣」", stat = "spice", goal = 3},
	{id = "spice4", name = "大辣傳說", how = "夜市黑白切全破「大辣」", stat = "spice", goal = 4, say = "不辣，不叫夜市。",
		show = {move = "rise", img = "chili", cols = ["ff4a2a", "ff9a3a", "ffe14d"]}},
	{id = "wheel10", name = "車輪戰好手", how = "無盡夜市車輪戰打倒第 10 關的大魔王", stat = "wheel_best", goal = 10},
	{id = "wheel20", name = "夜市不倒翁", how = "無盡夜市車輪戰打倒第 20 關的大魔王", stat = "wheel_best", goal = 20, say = "下一位。",
		show = {move = "dash", img = "champion", cols = ["ff8fb0", "ffd23f", "ffffff"]}},
	{id = "wheel30", name = "無盡夜市之王", how = "無盡夜市車輪戰打倒第 30 關的大魔王", stat = "wheel_best", goal = 30, say = "這條夜市沒有盡頭，我也沒有。",
		show = {move = "burst", img = "champion", cols = ["ff5a8a", "ffd23f", "7bd0ff"]}},
	{id = "wheel50", name = "夜市傳說", how = "無盡夜市車輪戰打倒第 50 關的大魔王", stat = "wheel_best", goal = 50, say = "逛了五十攤，才剛熱身。",
		show = {move = "rise", img = "wh_endless", cols = ["ffd23f", "ff5a2a", "b06bff"]}},
	{id = "h_chicken", name = "油鍋宗師", hero = "chicken", say = "油溫到了，客官小心。", show = {move = "rise", img = "cutlet", cols = ["ffb03a", "ff6a2a", "ffe08a"]}},
	{id = "h_boba", name = "珍珠女皇", hero = "boba", say = "珍珠聽令，全軍出動！", show = {move = "rain", img = "pearl", cols = ["d9a878", "b08aff", "ffffff"]}},
	{id = "h_tofu", name = "手路菜國寶", hero = "tofu", say = "六十年的手藝，慢慢來。", show = {move = "swirl", img = "douhua", cols = ["ffd0e0", "fff5e0", "9be38a"]}},
	{id = "h_ice", name = "萬年寒冰", hero = "ice", say = "氣溫驟降，請穿外套。", show = {move = "rain", img = "snowball", cols = ["c8f4ff", "7bd0ff", "ffffff"]}},
	{id = "h_goldfish", name = "紙網仙人", hero = "goldfish", say = "一張紙網，撈遍天下。", show = {move = "dash", img = "koi", cols = ["ff9a4a", "5ad0d0", "ffffff"]}},
	{id = "h_wok", name = "火爆總鋪師", hero = "wok", say = "開大火！上菜！", show = {move = "burst", img = "highfire", cols = ["ff5a2a", "ffb03a", "ffe14d"]}},
	{id = "war_ningxia", name = "寧夏明星攤", how = "打完明星夜市戰役「寧夏夜市篇」", extra = true, say = "千歲宴上，有我一張椅子。",
		show = {move = "rise", img = "nx_chef", cols = ["ff5a4a", "ffd23f", "fff2b0"]}},
	{id = "war_bangka", name = "艋舺明星攤", how = "打完明星夜市戰役「艋舺夜市篇」", extra = true, say = "三條街，我都走透了。",
		show = {move = "rise", img = "bk_snake", cols = ["3fbf6a", "ffb84a", "fff2b0"]}},
	{id = "war_airfield", name = "南機場明星攤", how = "打完明星夜市戰役「南機場夜市篇」", extra = true, say = "半夜肚子餓，就知道下樓找我。",
		show = {move = "rise", img = "nj_captain", cols = ["9fd8ff", "ffffff", "ffe14d"]}},
	{id = "war_gongguan", name = "公館明星攤", how = "打完明星夜市戰役「公館夜市篇」", extra = true, say = "期末考？我每一科都滿分。",
		show = {move = "rise", img = "gg_prez", cols = ["8ff0e0", "ffffff", "ffe14d"]}},
	{id = "war_jingmei", name = "景美明星攤", how = "打完明星夜市戰役「景美夜市篇」", extra = true, say = "這個味道，我們家傳了三代。",
		show = {move = "rise", img = "jm_grandpa", cols = ["ffd9a0", "ffffff", "ffe14d"]}},
	{id = "war_bitan", name = "碧潭明星攤", how = "打完明星夜市戰役「新店碧潭篇」", extra = true, say = "過了河，還認得出自己是誰。",
		show = {move = "rise", img = "bt_ferryman", cols = ["9fe0ff", "ffffff", "ffe14d"]}},
	{id = "war_taoyuan", name = "桃園明星攤", how = "打完明星夜市戰役「桃園夜市篇」", extra = true, say = "外地來的，這裡也算你的夜市。",
		show = {move = "rise", img = "ty_chief", cols = ["ffd23f", "ffffff", "ff8a5c"]}},
	{id = "war_zhongli", name = "中壢明星攤", how = "打完明星夜市戰役「中壢夜市篇」", extra = true, say = "吃飽了沒？吃飽了，就不是外人。",
		show = {move = "rise", img = "zl_sergeant", cols = ["ffe9a8", "ffffff", "8fd18a"]}},
	{id = "war_hsinchu", name = "新竹明星攤", how = "打完明星夜市戰役「新竹城隍廟篇」", extra = true, say = "味道有一半是風給的，另一半是你肯不肯等。",
		show = {move = "rise", img = "hc_mifen", cols = ["e8f6ff", "ffffff", "ffd23f"]}},
	{id = "war_miaoli", name = "苗栗明星攤", how = "打完明星夜市戰役「苗栗英才夜市篇」", extra = true, say = "菜沒有變，變的是時間。",
		show = {move = "rise", img = "ml_granny", cols = ["ffe9a8", "ffffff", "c98a4a"]}},
	{id = "master", name = "行走的圖鑑", how = "把每一個系列都收集齊全", extra = true, say = "你的每一張牌，我都有兩張。",
		show = {move = "swirl", img = "c_al_menu", cols = ["ff7ab8", "5ae0ff", "ffe14d"]}},
]
## 電腦用的稱號（玩家不能選）。
const AI_TITLES := {
	ai_hard = {id = "ai_hard", name = "踢館老手"},
	ai_boss = {id = "ai_boss", name = "引趴斯波本尊", say = "公平？夜市沒有這一味。", show = {move = "burst", img = "bomb", cols = ["ff3b5a", "b06bff", "ffd23f"]}},
}

## 稱號的資料：固定的、夜市季的（s01～s12）、收藏家的（c_系列代號）。沒有這個稱號就回傳空的。
static func title(id: String) -> Dictionary:
	for t in TITLES:
		if t.id == id:
			return t
	if id.length() == 3 and id[0] == "s" and id.substr(1).is_valid_int():
		var m := int(id.substr(1))
		if m >= 1 and m <= 12:
			var s: Dictionary = SEASONS[m - 1]
			return {id = id, name = s.title, how = "%s「%s」夜市季第 5 級" % [MONTHS[m - 1], s.name], extra = true, say = s.say, show = s.show}
	if id.begins_with("c_"):
		for s in DB.SERIES:
			if str(s.id) == id.substr(2):
				return {id = id, name = col_name(s) + "收藏家", how = "把「%s」的卡收集齊全" % s.name, extra = true}
	return {}


const MONTHS := ["一月", "二月", "三月", "四月", "五月", "六月", "七月", "八月", "九月", "十月", "十一月", "十二月"]

static func title_ids() -> Array:
	var out: Array = TITLES.map(func(t: Dictionary) -> String: return str(t.id))
	for s in DB.open_series():
		out.append("c_" + str(s.id))
	for m in 12:
		out.append("s%02d" % (m + 1))
	return out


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
	{id = "tale1", name = "說完一篇", text = "打完任何一篇攤販外傳", stat = "tales", goal = 1, coins = 300, crumbs = 30},
	{id = "tale6", name = "夜市說書人", text = "六篇攤販外傳全部打完", stat = "tales", goal = 6, coins = 1000, crumbs = 100},
	{id = "spice2", name = "敢吃一點辣", text = "夜市黑白切全破「小辣」", stat = "cut_spice", goal = 2, coins = 800, crumbs = 80},
	{id = "spice4", name = "嘴巴噴火", text = "夜市黑白切全破「大辣」", stat = "cut_spice", goal = 4, coins = 2000, crumbs = 200},
	{id = "quest1", name = "接單成功", text = "在對戰中完成一張任務卡", stat = "quest_cards", goal = 1, coins = 200, crumbs = 20},
	{id = "secret10", name = "笑裡藏刀", text = "在對戰中翻開 10 次暗招", stat = "secret_flips", goal = 10, coins = 300, crumbs = 30},
	{id = "pick20", name = "選擇困難", text = "在對戰中三選一 20 次", stat = "picks", goal = 20, coins = 200, crumbs = 20},
	{id = "season10", name = "逛好逛滿", text = "任何一個月的夜市季升到 10 級", stat = "season_best", goal = 10, coins = 500, crumbs = 60},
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
## deck：給了的話，要求牌組裡有某種卡的加持（need）只在有那種卡時才會出現。nocap：這幾個不管疊了幾個都還會出現（車輪戰）。
static func roll_boons(have: Dictionary, hero: String = "", n: int = 3, deck = null, nocap: Array = []) -> Array:
	var ids: Array = []
	for id in BOONS:
		if deck is Array and BOONS[id].has("need") and not deck.any(func(c) -> bool: return DB.CARDS.has(str(c)) and DB.CARDS[str(c)].type == str(BOONS[id].need)):
			continue
		if (int(have.get(str(id), 0)) < int(BOONS[id].max) or (nocap.has(str(id)) and int(have.get(str(id), 0)) < WHEEL_NOCAP_MAX)) and boon_for(str(id), hero):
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
	if n > 100:
		return str(look_extra(kind, n).get("name", "？"))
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
