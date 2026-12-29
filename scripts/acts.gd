extends Control
## 頂級憨包的專屬登場動畫：直接畫在牌桌上，一張卡一段（參考卡牌遊戲傳說卡出場的做法：角色本尊在場上演一段跟它效果有關的動作，
## 最後落到自己的位置；不切畫面、不寫名字和台詞）。
##
## 每一段都是「時間 t 的函式」：_draw() 依照現在演到第幾秒，把那一格整個畫出來（_a_<代號>()）。這樣可以隨時跳到任何一秒截圖檢查，
## 也不怕被跳過之後留下沒收掉的節點。聲音、震動這種不能每格重複的事寫在 CUES（第幾秒、做什麼），由 main.gd 接 cue 訊號去做。
##
## 新增一張卡的動畫：在 KEYS 填「卡片代號 → 動畫代號」，寫一個 _a_<動畫代號>()，要用到的小圖填在 PICS，聲音填在 CUES。
## 沒有填的頂級卡（之後在工作室做的）會演 _a_generic()。

signal cue(kind: String, a, b)

const Z := 192.0     # 主角大圖的基本大小（32 像素的卡圖放大 6 倍）
const HOME := 0.32   # 最後這幾秒主角縮回自己的位置
const FULL := Rect2(0, 0, 1280, 720)

## 卡片代號 → 動畫代號
const KEYS := {
	fortune = "fortune", inferno = "inferno", flood = "flood", sage = "sage", icelord = "icelord", koi = "koi", wokking = "wokking",
	c_mxepwetuuo = "roach", c_mxg2dwsbdp = "idol", c_mxg2ipzhmn = "thirty", c_mxg2n7qfb1 = "twins", c_mxh8cf04yy = "monkey",
	c_mxh8lxo306 = "scoop", c_mxh8rfsgh5 = "steam", c_mxlj8o1dmb = "luckycat", c_mxoo5c3rr4 = "notroach",
	c_game_jackpot = "jackpot", c_game_crane = "crane", c_game_wheel = "wheel", c_game_leopard = "leopard", c_fd_gamble = "gamble",
	c_mxxbd9o8fu = "wanted", c_mxxbp3g0za = "goldnet", c_th_thief = "phantom", c_hero_liao = "liao", c_th_rigger = "rigger",
	c_my05a42ri1 = "cutlet", c_my06odqh10 = "bean", nx_chef = "banquet", bk_snake = "snake", nj_captain = "airshow", gg_prez = "exam", jm_grandpa = "heirloom", bt_ferryman = "ferry", ty_chief = "parade", zl_sergeant = "mess", hc_mifen = "gale", ml_granny = "jars",
}
## 每一段演幾秒（沒寫的是 4 秒）
const DUR := {sage = 4.3, fortune = 4.2, generic = 3.2}
## 用到的小圖（art/<名字>.png）
const PICS := {
	fortune = ["coin"], inferno = ["chili"], flood = ["pearl"], sage = ["douhua"], icelord = ["snowball"], wokking = ["power_lid"],
	idol = ["apprentice"], twins = ["pearl"], monkey = ["c_mxh8f7i11n"], scoop = ["fish", "blackfish", "c_mxh7ps1bnh"], steam = ["power_lid"],
	notroach = ["c_mxepwetuuo"], jackpot = ["big_doll"], crane = ["doll"], wanted = ["c_hero_liao"],
	banquet = ["oyster", "egg", "stinky", "eggcake"], snake = ["bk_viper"], airshow = ["nj_plane"], exam = ["gg_member"], heirloom = ["jm_dad", "jm_girl"],
}
## 聲音、震動、閃光：[第幾秒, 種類, 參數…]。種類：snd（音效名字、音高）、shake（0～1）、flash（顏色、濃度）、stop（頓住幾毫秒）
const CUES := {
	generic = [[0.9, "snd", "minion_land_big", 1.0], [0.9, "shake", 0.6, 0]],
	fortune = [[0.3, "snd", "coins_many", 1.0], [1.3, "snd", "buff", 1.0], [1.7, "snd", "coin_gain", 1.0], [2.2, "snd", "coin_gain", 1.1], [2.7, "snd", "coins_many", 1.1]],
	inferno = [[0.1, "snd", "debuff", 0.7], [0.8, "snd", "hit_big", 0.8], [0.8, "shake", 0.8, 0], [0.8, "flash", "ff7a2a", 0.3], [1.9, "snd", "spell_cast", 0.8], [2.6, "snd", "hit_big", 1.0], [3.2, "shake", 0.5, 0]],
	flood = [[0.1, "snd", "spell_cast", 1.0], [0.6, "snd", "summon", 0.8], [1.4, "snd", "summon", 1.0], [2.2, "snd", "summon", 1.2], [3.1, "snd", "buff", 1.0]],
	sage = [[0.2, "snd", "shield_up", 0.7], [2.6, "snd", "heal", 1.0], [3.2, "snd", "heal", 1.2]],
	icelord = [[0.1, "snd", "freeze", 0.8], [1.2, "snd", "freeze", 1.0], [1.5, "snd", "freeze", 1.2], [2.8, "snd", "shatter", 1.0], [2.8, "shake", 0.6, 0], [2.8, "flash", "bfe8ff", 0.25]],
	koi = [[0.2, "snd", "summon", 0.8], [1.0, "snd", "attack_swing", 0.8], [1.7, "snd", "buff", 1.2], [2.4, "snd", "summon", 1.0], [2.4, "shake", 0.3, 0], [2.8, "snd", "buff", 1.0], [3.2, "snd", "buff", 1.2]],
	wokking = [[0.5, "snd", "attack_swing", 0.8], [0.5, "snd", "hit_small", 1.0], [1.4, "snd", "attack_swing", 0.9], [1.4, "snd", "hit_small", 1.1], [2.3, "snd", "attack_swing", 1.0], [2.3, "snd", "hit_big", 1.0], [2.3, "shake", 0.4, 0], [3.4, "snd", "shield_up", 1.0]],
	roach = [[0.1, "snd", "debuff", 0.6], [1.7, "snd", "summon", 0.7], [2.2, "shake", 0.4, 0], [3.0, "snd", "steal", 1.0]],
	idol = [[0.2, "snd", "buff", 1.3], [1.2, "snd", "card_flip", 1.4], [1.6, "snd", "card_flip", 1.5], [2.0, "snd", "quest_done", 1.2], [2.4, "snd", "card_flip", 1.4], [2.8, "snd", "summon", 1.2]],
	thirty = [[0.6, "snd", "minion_land_big", 0.9], [0.6, "shake", 0.6, 0], [1.0, "snd", "hit_hero", 1.0], [1.0, "shake", 0.4, 0], [1.6, "snd", "attack_swing", 1.0], [2.0, "snd", "hit_big", 1.0], [2.8, "snd", "heal", 1.0]],
	twins = [[0.3, "snd", "bounce", 0.9], [0.7, "snd", "bounce", 1.1], [1.1, "snd", "minion_land_big", 1.1], [1.1, "shake", 0.4, 0], [1.5, "snd", "attack_swing", 1.3], [1.9, "snd", "attack_swing", 1.4], [2.3, "snd", "attack_swing", 1.3], [2.7, "snd", "attack_swing", 1.4], [3.05, "snd", "hit_small", 1.0]],
	monkey = [[0.3, "snd", "attack_swing", 0.7], [1.2, "snd", "summon", 1.2], [1.6, "snd", "summon", 1.3], [2.1, "snd", "minion_land_big", 1.0], [2.1, "shake", 0.5, 0], [2.5, "snd", "hit_small", 0.8], [2.8, "snd", "hit_small", 0.8], [3.1, "snd", "hit_small", 0.8]],
	scoop = [[0.1, "snd", "spell_cast", 0.8], [1.0, "snd", "summon", 0.8], [2.2, "snd", "summon", 1.0], [2.2, "shake", 0.3, 0]],
	steam = [[0.4, "snd", "spell_cast", 1.1], [0.8, "snd", "spell_cast", 1.2], [1.2, "snd", "spell_cast", 1.3], [2.9, "snd", "shield_up", 1.0], [3.1, "snd", "buff", 1.0]],
	luckycat = [[0.5, "snd", "coin_gain", 0.9], [1.2, "snd", "coin_gain", 1.0], [1.9, "snd", "coins_many", 1.0], [2.4, "snd", "quest_done", 1.0], [2.4, "shake", 0.5, 0]],
	notroach = [[0.3, "snd", "card_hover", 0.7], [0.9, "snd", "card_hover", 0.7], [1.5, "snd", "card_hover", 0.7], [2.0, "snd", "ui_error", 1.0], [2.0, "stop", 90, 0], [2.7, "snd", "emote", 1.0]],
	jackpot = [[0.3, "snd", "quest_done", 1.0], [0.5, "shake", 0.3, 0], [1.3, "snd", "minion_land", 1.0], [1.7, "snd", "minion_land", 1.1], [2.1, "snd", "minion_land", 1.2], [2.5, "snd", "minion_land_big", 1.0], [2.9, "snd", "coins_many", 1.0]],
	crane = [[0.8, "snd", "minion_land_big", 1.0], [0.8, "shake", 0.4, 0], [1.0, "snd", "dice_roll", 0.6], [1.8, "snd", "card_pick", 0.8], [2.6, "snd", "ui_error", 0.8], [2.95, "snd", "minion_land", 0.8]],
	wheel = [[0.2, "snd", "dice_roll", 0.8], [0.9, "snd", "dice_roll", 0.9], [1.6, "snd", "dice_roll", 1.0], [2.4, "snd", "dice_roll", 1.1], [3.2, "snd", "dice_stop", 1.0], [3.2, "flash", "ffffff", 0.25], [3.2, "shake", 0.3, 0]],
	leopard = [[0.2, "snd", "dice_roll", 1.0], [0.8, "snd", "dice_roll", 1.1], [1.4, "snd", "dice_stop", 1.0], [1.4, "shake", 0.4, 0], [1.8, "snd", "attack_swing", 0.7], [1.9, "snd", "hit_big", 1.0], [1.9, "shake", 0.7, 0], [1.9, "stop", 70, 0], [2.8, "snd", "minion_land_big", 1.0]],
	gamble = [[0.1, "snd", "card_flip", 0.7], [0.9, "snd", "coins_many", 0.9], [1.6, "snd", "minion_land_big", 1.0], [1.6, "shake", 0.4, 0], [1.9, "snd", "dice_roll", 1.0], [2.8, "snd", "dice_stop", 1.0]],
	wanted = [[0.2, "snd", "card_flip", 0.8], [1.0, "snd", "attack_swing", 1.2], [1.5, "snd", "attack_swing", 1.3], [2.0, "snd", "attack_swing", 1.4], [2.9, "snd", "minion_land", 1.3], [2.9, "shake", 0.2, 0]],
	goldnet = [[0.2, "snd", "attack_swing", 0.7], [1.2, "snd", "buff", 1.2], [2.8, "snd", "steal", 0.9], [3.3, "snd", "coins_many", 1.0]],
	phantom = [[0.1, "snd", "debuff", 0.7], [1.0, "snd", "minion_land", 1.4], [1.2, "snd", "attack_swing", 0.6], [2.0, "snd", "secret_flip", 1.0], [2.6, "snd", "card_play", 1.0], [2.9, "snd", "card_play", 1.1]],
	liao = [[0.9, "snd", "attack_swing", 1.0], [1.4, "snd", "attack_swing", 1.1], [1.9, "snd", "attack_swing", 1.2], [1.2, "snd", "coin_gain", 1.0], [1.7, "snd", "coin_gain", 1.1], [2.4, "snd", "minion_land_big", 1.0], [2.4, "shake", 0.3, 0]],
	rigger = [[0.3, "snd", "hit_small", 1.3], [0.6, "snd", "hit_small", 1.4], [0.9, "snd", "hit_small", 1.2], [1.2, "snd", "hit_small", 1.5], [1.5, "snd", "hit_small", 1.3], [1.8, "snd", "hit_big", 1.2], [2.3, "snd", "secret_flip", 1.0], [2.6, "snd", "secret_flip", 1.1], [2.9, "snd", "secret_flip", 1.2]],
	cutlet = [[0.2, "snd", "attack_swing", 0.6], [1.5, "snd", "minion_land", 1.0], [1.9, "snd", "card_play", 1.3], [2.1, "snd", "card_play", 1.4], [2.3, "snd", "card_play", 1.5], [2.5, "snd", "hit_small", 1.2], [2.8, "snd", "hit_small", 1.3]],
	banquet = [[0.1, "snd", "attack_swing", 0.6], [0.5, "snd", "minion_land_big", 0.9], [0.5, "shake", 0.4, 0], [0.8, "snd", "summon", 0.9], [1.3, "snd", "summon", 1.0], [1.8, "snd", "summon", 1.1],
		[2.3, "snd", "summon", 1.2], [2.75, "snd", "quest_done", 1.0], [2.95, "snd", "attack_swing", 1.2], [3.45, "snd", "minion_land", 1.0]],
	snake = [[0.1, "snd", "minion_land_big", 0.8], [0.1, "shake", 0.3, 0], [0.7, "snd", "summon", 0.7], [1.2, "snd", "debuff", 1.2], [1.5, "snd", "attack_swing", 1.3], [1.9, "snd", "attack_swing", 1.4],
		[2.3, "snd", "debuff", 1.4], [2.9, "snd", "attack_swing", 0.8], [3.35, "snd", "minion_land", 1.1], [3.45, "snd", "minion_land", 1.2]],
	airshow = [[0.1, "snd", "attack_swing", 0.5], [0.9, "snd", "minion_land_big", 1.0], [0.9, "shake", 0.4, 0], [1.3, "snd", "attack_swing", 1.2], [1.5, "snd", "attack_swing", 1.3], [1.7, "snd", "attack_swing", 1.4],
		[2.6, "snd", "buff", 1.2], [3.0, "snd", "attack_swing", 0.9], [3.45, "snd", "minion_land", 1.2], [3.55, "snd", "minion_land", 1.3], [3.65, "snd", "minion_land", 1.4]],
	exam = [[0.15, "snd", "attack_swing", 0.6], [0.5, "snd", "minion_land", 0.8], [1.0, "snd", "minion_land_big", 1.0], [1.0, "shake", 0.3, 0], [1.3, "snd", "spell_cast", 1.2],
		[1.62, "snd", "buff", 1.3], [1.62, "flash", "ff4a4a", 0.14], [1.95, "snd", "attack_swing", 1.1], [2.2, "snd", "attack_swing", 1.2], [2.7, "snd", "minion_land", 1.1], [2.95, "snd", "minion_land", 1.2], [2.8, "snd", "summon", 1.2]],
	jars = [[0.2, "snd", "minion_land", 0.7], [1.0, "snd", "minion_land_big", 0.9], [1.3, "snd", "summon", 0.9], [1.3, "flash", "ffe9a8", 0.08],
		[1.55, "snd", "summon", 1.0], [1.8, "snd", "summon", 1.1], [2.05, "snd", "summon", 1.2], [2.4, "snd", "buff", 1.0]],
	gale = [[0.1, "snd", "attack_swing", 0.6], [0.5, "snd", "minion_land", 0.8], [1.0, "snd", "minion_land_big", 0.9], [1.1, "snd", "attack_swing", 0.5], [1.1, "flash", "e8f6ff", 0.1],
		[1.5, "snd", "attack_swing", 0.7], [1.9, "snd", "summon", 1.2], [2.3, "snd", "buff", 1.0]],
	mess = [[0.3, "snd", "minion_land", 0.8], [0.9, "snd", "minion_land_big", 0.9], [1.1, "snd", "attack_swing", 1.6], [1.1, "flash", "ffe9a8", 0.1],
		[1.5, "snd", "summon", 1.0], [1.7, "snd", "summon", 1.1], [1.9, "snd", "summon", 1.2], [2.3, "snd", "buff", 1.0]],
	parade = [[0.1, "snd", "coin_gain", 0.8], [0.5, "snd", "minion_land", 0.8], [1.1, "snd", "minion_land_big", 0.9], [1.3, "snd", "attack_swing", 1.0], [1.48, "snd", "attack_swing", 1.1],
		[1.66, "snd", "attack_swing", 1.2], [1.84, "snd", "attack_swing", 1.3], [2.1, "snd", "buff", 1.0], [2.1, "flash", "ffd23f", 0.12], [2.3, "snd", "coins_many", 1.0]],
	ferry = [[0.2, "snd", "attack_swing", 0.5], [0.7, "snd", "attack_swing", 0.6], [1.25, "snd", "minion_land_big", 0.8], [1.3, "snd", "spell_cast", 0.9], [1.3, "flash", "9fe0ff", 0.12], [1.65, "snd", "buff", 0.9]],
	heirloom = [[0.15, "snd", "attack_swing", 0.6], [0.5, "snd", "minion_land", 0.8], [1.0, "snd", "minion_land_big", 0.9], [1.0, "shake", 0.25, 0], [1.35, "snd", "attack_swing", 1.2],
		[1.8, "snd", "buff", 0.9], [2.4, "snd", "buff", 1.1], [2.55, "snd", "spell_cast", 1.0], [2.6, "flash", "ffd9a0", 0.14]],
	bean = [[0.2, "snd", "attack_swing", 0.6], [0.9, "snd", "bounce", 1.0], [0.9, "shake", 0.4, 0], [1.5, "snd", "bounce", 1.2], [1.9, "snd", "bounce", 1.4], [2.6, "snd", "emote", 1.2], [3.1, "snd", "steal", 1.0]],
}

var key := "generic"
var t := 0.0
var dur := 4.0
var rate := 1.0          # 時間走多快（快速模式比 1 大）
var playing := false
var kind := "minion"     # minion：最後縮到場上的位置；hero：縮到自己的頭像；other：淡掉
var tex: Texture2D       # 主角的卡圖
var pic := {}            # 小圖：名字 → Texture2D
var font: Font
var rc := Color("ff3b5c")
var mid := Vector2(596, 298)       # 牌桌正中間
var goal := Vector2(596, 378)      # 主角最後要去的地方
var own_y := 378.0                 # 自己那一排手下的 y
var foe_y := 218.0                 # 對手那一排
var own_hero := Vector2(640, 516)
var foe_hero := Vector2(640, 76)
var own_hand := Vector2(640, 660)
var foe_hand := Vector2(640, 10)
var coin_at := Vector2(1130, 676)  # 自己的銅板欄
var quest_at := Vector2(825, 518)  # 自己的任務牌
var secret_at := Vector2(546, 516) # 自己的暗招小圓牌
var foes: Array = []               # 對手手下的位置
var mine: Array = []               # 自己手下的位置
var up := -1.0                     # 從自己這邊往對手那邊是往上（-1）還是往下（1）
var num := {}                      # 動畫會用到的數字：hand 手牌張數、flips 翻開過幾個暗招
var cue_i := 0
var star_n := 0                    # 這一格畫到第幾個主角（有的動畫會畫兩個）
var trails: Array = []             # 每個主角前幾格的樣子 [t, 位置, 大小, 角度, 擠壓]，拿來算速度、畫殘影
var vels: Array = []               # 每個主角現在的速度
var imps: Array = []               # 每個主角最近一次急停（落地）：[t, 腳的位置, 力道]
var hits: Array = []               # 重擊的時間點（CUES 裡的 shake）：[t, 力道, 位置]

## ── 質感（做法參考 gamedev-skills/awesome-gamedev-agent-skills 的 game-feel，只取規則、沒有用它的程式）──
## 擠壓：落地時壓扁成 (1.25, 0.8)，0.18～0.22 秒內用「衝過頭再彈回來」的曲線回到原樣。
## 重擊分級：中（震動 0.3～0.5）頓 0.05 秒、粒子 6～12 顆；大（0.7 以上）頓 0.1 秒、粒子 20～40 顆，再加一下閃光。
## 頓住不超過 0.15 秒；大片的閃光一秒不超過 3 次。
const SQUASH := Vector2(1.25, 0.8)
const SQUASH_SEC := 0.22
const TRAIL_SPEED := 700.0   # 主角移動比這個快（像素／秒）才有殘影
const STOP_SPEED := 620.0    # 原本比這個快、突然慢下來：當成落地
const HIT_SEC := 0.5

## 每一段飄在場上的小東西（分前後兩層，後面的小而淡、前面的大而快）
const AMB := {
	generic = "spark", fortune = "coin", inferno = "ember", flood = "bubble", sage = "petal", icelord = "snow", koi = "bubble", wokking = "ember",
	roach = "dust", idol = "spark", thirty = "dust", twins = "bubble", monkey = "snow", scoop = "bubble", steam = "steam", luckycat = "coin",
	notroach = "dust", jackpot = "confetti", crane = "spark", wheel = "confetti", leopard = "firefly", gamble = "spark", wanted = "dust",
	goldnet = "coin", phantom = "spark", liao = "dust", rigger = "confetti", cutlet = "spark", bean = "leaf", banquet = "steam", snake = "firefly",
	airshow = "dust", exam = "paper", heirloom = "steam", ferry = "firefly", parade = "confetti", mess = "steam", gale = "leaf", jars = "dust",
}
## 種類：v 飄的方向和速度、cols 顏色、shape 形狀、size 大小、sway 左右晃多少、n 顆數
const AMB_KIND := {
	ember = {v = Vector2(18, -96), cols = ["ffb03a", "ff6a2a", "ffe08a"], shape = "dot", size = 6.0, sway = 26.0, n = 30},
	snow = {v = Vector2(-22, 72), cols = ["ffffff", "d8f0ff"], shape = "dot", size = 6.0, sway = 30.0, n = 32},
	bubble = {v = Vector2(0, -64), cols = ["e8fbff", "a8e8f8"], shape = "ring", size = 10.0, sway = 18.0, n = 22},
	coin = {v = Vector2(0, 28), cols = ["ffe890", "fff6c8", "f2b838"], shape = "spark", size = 13.0, sway = 6.0, n = 20},
	spark = {v = Vector2(0, -14), cols = ["ffffff", "fff0a8"], shape = "spark", size = 12.0, sway = 8.0, n = 20},
	confetti = {v = Vector2(12, 116), cols = ["ff6a8a", "ffe04a", "6ae0ff", "9be38a", "ffffff"], shape = "chip", size = 10.0, sway = 34.0, n = 34},
	paper = {v = Vector2(-16, 84), cols = ["ffffff", "f4efe2"], shape = "chip", size = 12.0, sway = 40.0, n = 22},
	steam = {v = Vector2(6, -52), cols = ["ffffff"], shape = "puff", size = 17.0, sway = 16.0, n = 12},
	leaf = {v = Vector2(170, 36), cols = ["6ab85a", "9be38a", "e8d88a"], shape = "chip", size = 10.0, sway = 30.0, n = 20},
	petal = {v = Vector2(-38, 46), cols = ["ffd8e4", "ffffff"], shape = "chip", size = 9.0, sway = 30.0, n = 20},
	dust = {v = Vector2(12, -9), cols = ["fff0c8", "ffffff"], shape = "dot", size = 4.0, sway = 20.0, n = 24},
	firefly = {v = Vector2(9, -7), cols = ["e8ff8a", "b8ffa0"], shape = "glow", size = 7.0, sway = 40.0, n = 16},
}
## 顏色跟預設不一樣的
const AMB_COL := {
	idol = ["ff9ac8", "ffffff", "ffd8e8"], crane = ["ff4ad8", "4af0ff", "ffe04a"], roach = ["8af06a", "c8f0a0"], flood = ["fbf0d8", "e4bc84"],
	twins = ["fbf0d8", "e4bc84"], ferry = ["a8e8ff", "e8fbff"], snake = ["6af09a", "c8ffb0"], cutlet = ["ff5a6a", "ffffff"], notroach = ["c8c8e0"],
	wanted = ["c8c8e0", "ffe08a"], thirty = ["ffe8c0"], phantom = ["c8d8ff", "ffffff"], gamble = ["ffe04a", "ffffff", "ff6a6a"],
}
const AMB_RECT := Rect2(70, 96, 1060, 400)   # 只飄在牌桌附近，不蓋到手牌和按鈕


static func key_of(id: String) -> String:
	return str(KEYS.get(id, "generic"))


static func dur_of(id: String) -> float:
	return float(DUR.get(key_of(id), 4.0))


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	size = FULL.size


func _process(dt: float) -> void:
	if not playing:
		return
	t += dt * rate
	var list: Array = CUES.get(key, [])
	while cue_i < list.size() and float(list[cue_i][0]) <= t:
		cue.emit(str(list[cue_i][1]), list[cue_i][2], list[cue_i][3])
		if str(list[cue_i][1]) == "shake":   # 重擊：照力道頓一下，大的再閃一下
			var power := float(list[cue_i][2])
			if power >= 0.3:
				cue.emit("stop", 100 if power >= 0.7 else 50, 0)
			if power >= 0.7 and not flash_near(float(list[cue_i][0])):
				cue.emit("flash", "ffffff", 0.14)
		cue_i += 1
	queue_redraw()


## 這個時間點前後有沒有已經排好的閃光（有的話就不再多閃一次：大片的閃光一秒不超過 3 次）
func flash_near(at: float) -> bool:
	for c in CUES.get(key, []):
		if str(c[1]) == "flash" and absf(float(c[0]) - at) < 0.34:
			return true
	return false


func _draw() -> void:
	if t <= 0.0 and not playing:
		return
	if hits.is_empty():
		hits = [[-9.0, 0.0, mid]]   # 佔一格，表示已經整理過
		for c in CUES.get(key, []):
			if str(c[1]) == "shake" and float(c[2]) >= 0.3:
				hits.append([float(c[0]), float(c[2]), Vector2.INF])
	star_n = 0
	edges()
	ambient(false)
	call("_a_" + key)
	ambient(true)
	impacts()


# ============================================================ 質感：每一段都會套上

## 畫面四邊壓暗一點，視線留在牌桌中間
func edges() -> void:
	var a := 0.42 * fade(0.0, 0.4, dur - 0.5, dur - 0.1)
	if a <= 0.0:
		return
	var dark := Color(0.02, 0.01, 0.06, a)
	var none := Color(0.02, 0.01, 0.06, 0.0)
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(1280, 0), Vector2(1280, 150), Vector2(0, 150)]), PackedColorArray([dark, dark, none, none]))
	draw_polygon(PackedVector2Array([Vector2(0, 570), Vector2(1280, 570), Vector2(1280, 720), Vector2(0, 720)]), PackedColorArray([none, none, dark, dark]))
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(190, 0), Vector2(190, 720), Vector2(0, 720)]), PackedColorArray([dark, none, none, dark]))
	draw_polygon(PackedVector2Array([Vector2(1090, 0), Vector2(1280, 0), Vector2(1280, 720), Vector2(1090, 720)]), PackedColorArray([none, dark, dark, none]))


## 飄在場上的小東西。near：前面那一層（在主角前面，比較大、比較快、比較少）
func ambient(near: bool) -> void:
	var kd: Dictionary = AMB_KIND.get(str(AMB.get(key, "spark")), AMB_KIND.spark)
	var env := fade(0.15, 0.7, dur - 0.7, dur - 0.25)
	if env <= 0.0:
		return
	var cols: Array = AMB_COL.get(key, kd.cols)
	var n: int = int(kd.n) / 3 if near else int(kd.n)
	var depth := 1.7 if near else 0.75
	var v: Vector2 = kd.v * depth
	for i in n:
		var sd := 31.0 if near else 7.0
		var life := 0.6 + h(i, sd + 4.0)          # 每一顆閃爍的快慢不一樣
		var x := fposmod(h(i, sd) * AMB_RECT.size.x + v.x * t + sin(t * (0.8 + life) + i) * float(kd.sway), AMB_RECT.size.x)
		var y := fposmod(h(i, sd + 1.0) * AMB_RECT.size.y + v.y * t, AMB_RECT.size.y)
		var edge := minf(minf(x, AMB_RECT.size.x - x), minf(y, AMB_RECT.size.y - y)) / 46.0   # 到邊上淡掉，不會突然冒出來
		var a := env * clampf(edge, 0.0, 1.0) * (0.75 if near else 0.5) * (0.6 + 0.4 * sin(t * 3.0 * life + i * 1.7))
		if a <= 0.02:
			continue
		var p := AMB_RECT.position + Vector2(x, y)
		var col := Color(str(cols[i % cols.size()]))
		col.a = a
		var sz: float = float(kd.size) * depth * (0.7 + 0.6 * h(i, sd + 2.0))
		match str(kd.shape):
			"dot":
				draw_rect(Rect2(p - Vector2(sz, sz) / 2, Vector2(sz, sz)), col)
			"chip":
				box(p, sz, sz * 0.55 * absf(cos(t * 4.0 * life + i)) + 2.0, col, t * 2.0 * life + i)
			"ring":
				rng(p, sz, col, 2.5)
				draw_rect(Rect2(p + Vector2(-sz * 0.45, -sz * 0.5), Vector2(3, 3)), Color(1, 1, 1, a))
			"spark":
				spark(p, sz * (0.5 + 0.5 * absf(sin(t * 2.4 * life + i))), col)
			"puff":
				puff(p, sz, a * 0.45)
			"glow":
				glow(p, sz * 2.2, Color(col.r, col.g, col.b, a * 0.8))
				draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), Color(1, 1, 1, a))


## 重擊的那一下：衝擊波、往外噴的火花、四周往中間收的速度線
func impacts() -> void:
	for i in range(1, hits.size()):
		var age: float = t - float(hits[i][0])
		if age < 0.0 or age > HIT_SEC:
			continue
		var power: float = hits[i][1]
		if hits[i][2] == Vector2.INF:   # 記下這一下打在哪：主角當時的位置
			hits[i][2] = (trails[0][-1][1] + Vector2(0, trails[0][-1][2] * 0.3)) if not trails.is_empty() and not trails[0].is_empty() else mid
		var c: Vector2 = hits[i][2]
		var q := age / HIT_SEC
		rng(c, 40.0 + (260.0 + 340.0 * power) * eo(q), Color(1, 1, 1, (1.0 - q) * 0.75 * power), 3.0 + 12.0 * (1.0 - q))
		rng(c, 20.0 + (180.0 + 260.0 * power) * eo(u2(age, 0.08, HIT_SEC)), Color(rc.r, rc.g, rc.b, (1.0 - q) * 0.6 * power), 2.0 + 6.0 * (1.0 - q))
		var count := 30 if power >= 0.7 else 10
		for j in count:
			var ang := h(j, 3.0 + i) * TAU
			var far := (120.0 + 380.0 * h(j, 5.0 + i)) * power * eo(q)
			var p := c + Vector2(cos(ang), sin(ang) * 0.7) * far + Vector2(0, 260.0 * q * q)
			spark(p, (8.0 + 14.0 * h(j, 7.0 + i)) * (1.0 - q), Color(1.0, 0.95, 0.72, 1.0 - q))
		if age < 0.2:   # 速度線：從畫面四周指向打中的地方
			var la := (1.0 - age / 0.2) * 0.5 * power
			for j in 22:
				var ang2 := TAU * j / 22.0 + h(j, 9.0 + i) * 0.2
				var dir := Vector2.from_angle(ang2)
				var a0 := c + dir * (430.0 + 120.0 * h(j, 11.0 + i) + 200.0 * age)
				var a1 := c + dir * 900.0
				var side := dir.orthogonal() * (5.0 + 9.0 * h(j, 13.0 + i))
				tri(a0, a1 + side, a1 - side, Color(1, 1, 1, la))


func u2(x: float, a: float, b: float) -> float:
	return clampf((x - a) / maxf(b - a, 0.001), 0.0, 1.0)


static func ebi(x: float) -> float:   # 先往反方向縮一下再衝出去（預備動作）
	var c := 1.4
	return x * x * ((c + 1.0) * x - c)


## 主角的殘影、照移動方向拉長、急停時壓扁彈回來。回傳這一格要畫的變形。
func star_feel(p: Vector2, s: float, rot: float, sq: Vector2, a: float) -> Transform2D:
	var i := star_n
	star_n += 1
	while trails.size() <= i:
		trails.append([])
		vels.append(Vector2.ZERO)
		imps.append([-9.0, Vector2.ZERO, 0.0])
	var tr: Array = trails[i]
	if not tr.is_empty() and (t < float(tr[-1][0]) - 0.0001 or t - float(tr[-1][0]) > 0.3):
		tr.clear()   # 時間往回跳、或隔太久沒畫：前面的不算
		vels[i] = Vector2.ZERO
	var before: Vector2 = vels[i]
	if not tr.is_empty() and t > float(tr[-1][0]) + 0.0005:
		var back: Array = tr[maxi(0, tr.size() - 3)]   # 跟前面第三格比，速度比較不會抖
		var v: Vector2 = (p - back[1]) / maxf(t - float(back[0]), 0.001)
		if v.length() > 7000.0:   # 瞬間換位置（不是移動）：重新開始
			tr.clear()
			v = Vector2.ZERO
		vels[i] = v
		if a > 0.4 and before.length() > STOP_SPEED and v.length() < before.length() * 0.4:
			imps[i] = [t, p + Vector2(0, s * 0.42), clampf(before.length() / 1800.0, 0.45, 1.0)]
	if tr.is_empty() or t > float(tr[-1][0]) + 0.0005:
		tr.append([t, p, s, rot, sq])
		if tr.size() > 9:
			tr.pop_front()
	var vel: Vector2 = vels[i]
	var speed := vel.length()
	# 殘影
	if speed > TRAIL_SPEED and a > 0.3 and tex != null:
		for j in [6, 4, 2]:
			if tr.size() > j:
				var g: Array = tr[tr.size() - 1 - j]
				draw_set_transform(g[1], g[3], g[4])
				draw_texture_rect(tex, Rect2(-float(g[2]) / 2, -float(g[2]) / 2, g[2], g[2]), false, Color(rc.r * 0.5 + 0.5, rc.g * 0.5 + 0.5, rc.b * 0.5 + 0.5, a * 0.34 * (1.0 - j / 8.0)))
		draw_set_transform(Vector2.ZERO)
	# 落地：灰塵、一圈衝擊波
	var imp: Array = imps[i]
	var age: float = t - float(imp[0])
	var squash := Vector2.ONE
	var sink := 0.0
	if age >= 0.0 and age < 0.5:
		var foot: Vector2 = imp[1]
		var pw: float = imp[2]
		var q := age / 0.5
		draw_set_transform(foot, 0.0, Vector2(1.0, 0.26))
		draw_arc(Vector2.ZERO, (30.0 + 200.0 * eo(q)) * pw, 0.0, TAU, 40, Color(1, 1, 1, (1.0 - q) * 0.7), 9.0 * (1.0 - q) + 1.0)
		draw_set_transform(Vector2.ZERO)
		for j in 8:
			var sd := -1.0 if j % 2 == 0 else 1.0
			puff(foot + Vector2(sd * (24.0 + (60.0 + 26.0 * j) * eo(q)) * pw, -18.0 * sin(q * PI) - 2.0 * j), (9.0 + 3.0 * (j % 3)) * (1.0 - q * 0.4), (1.0 - q) * 0.55)
		if age < SQUASH_SEC:
			var k := (1.0 - eb(age / SQUASH_SEC)) * pw
			squash = Vector2(1.0 + (SQUASH.x - 1.0) * k, 1.0 + (SQUASH.y - 1.0) * k)
			sink = s * (1.0 - squash.y) * 0.5   # 腳踩在原地，往下壓
	# 照移動方向拉長
	var st := clampf((speed - 260.0) / 2000.0, 0.0, 0.26) if a > 0.3 else 0.0
	var ang := vel.angle() if speed > 1.0 else 0.0
	var m := Transform2D(ang, Vector2.ZERO) * Transform2D(0.0, Vector2(1.0 + st, 1.0 - st * 0.55), 0.0, Vector2.ZERO) * Transform2D(-ang, Vector2.ZERO)
	m = m * Transform2D(0.0, squash, 0.0, Vector2.ZERO) * Transform2D(rot, sq, 0.0, Vector2.ZERO)
	m.origin = p + Vector2(0, sink)
	return m


# ============================================================ 畫圖的小工具

## 現在在 a 秒到 b 秒之間的進度（0～1）
func u(a: float, b: float) -> float:
	return clampf((t - a) / maxf(b - a, 0.001), 0.0, 1.0)


func on(a: float, b: float) -> bool:
	return t >= a and t < b


static func eo(x: float) -> float:   # 先快後慢
	return 1.0 - pow(1.0 - x, 3.0)


static func ei(x: float) -> float:   # 先慢後快
	return x * x * x


static func eb(x: float) -> float:   # 衝過頭再彈回來
	var c := 1.70158
	return 1.0 + (c + 1.0) * pow(x - 1.0, 3.0) + c * pow(x - 1.0, 2.0)


static func bn(x: float) -> float:   # 落地彈兩下
	if x < 0.36:
		return 7.5625 * x * x
	if x < 0.73:
		x -= 0.545
		return 7.5625 * x * x + 0.75
	if x < 0.91:
		x -= 0.82
		return 7.5625 * x * x + 0.9375
	x -= 0.955
	return 7.5625 * x * x + 0.984


static func h(i: int, s: float) -> float:   # 固定的亂數（0～1）
	return fposmod(sin(i * 12.9898 + s * 78.233) * 43758.5453, 1.0)


func fade(a: float, b: float, c: float, d: float) -> float:   # a～b 淡入、c～d 淡出
	return u(a, b) * (1.0 - u(c, d))


func spr(p: Vector2, s: float, rot: float = 0.0, a: float = 1.0, tx: Texture2D = null, sq: Vector2 = Vector2.ONE, col: Color = Color.WHITE) -> void:
	var x: Texture2D = tx if tx != null else tex
	if x == null or a <= 0.0 or s <= 0.5:
		return
	draw_set_transform(p, rot, sq)
	draw_texture_rect(x, Rect2(-s / 2, -s / 2, s, s), false, Color(col.r, col.g, col.b, col.a * a))
	draw_set_transform(Vector2.ZERO)


func pc(pname: String, p: Vector2, s: float, rot: float = 0.0, a: float = 1.0, sq: Vector2 = Vector2.ONE, col: Color = Color.WHITE) -> void:
	if pic.get(pname) != null:
		spr(p, s, rot, a, pic[pname], sq, col)


## 主角：最後 HOME 秒自己縮回該去的地方（手下回場上、角色卡回頭像、其他的淡掉）
func star(p: Vector2, s: float = Z, rot: float = 0.0, sq: Vector2 = Vector2.ONE, a: float = 1.0, col: Color = Color.WHITE) -> void:
	var x := u(dur - HOME, dur)
	var e := ei(x)
	if kind == "other":
		s = s * (1.0 + 0.25 * e)
		a = a * (1.0 - e)
	else:
		var w := ebi(x)   # 回自己的位置之前先往反方向縮一下（預備動作），再衝過去
		p = p + (goal - p) * w
		s = lerpf(s, 92.0, clampf(w, -0.12, 1.0))
		rot = rot * (1.0 - e)
		sq = sq.lerp(Vector2.ONE, e)
	if tex == null or a <= 0.0 or s <= 0.5:
		star_n += 1
		return
	var m := star_feel(p, s, rot, sq, a)
	draw_set_transform_matrix(m)
	draw_texture_rect(tex, Rect2(-s / 2, -s / 2, s, s), false, Color(col.r, col.g, col.b, col.a * a))
	draw_set_transform_matrix(Transform2D.IDENTITY)


func ell(p: Vector2, rx: float, ry: float, col: Color, rot: float = 0.0) -> void:
	if rx <= 0.2 or ry <= 0.2 or col.a <= 0.0:
		return
	draw_set_transform(p, rot, Vector2(1.0, ry / rx))
	draw_circle(Vector2.ZERO, rx, col)
	draw_set_transform(Vector2.ZERO)


func shd(p: Vector2, w: float, a: float = 0.35) -> void:
	ell(p, w, w * 0.26, Color(0, 0, 0, a))


func glow(p: Vector2, r: float, col: Color) -> void:
	for i in 4:
		ell(p, r * (1.0 - i * 0.2), r * (1.0 - i * 0.2), Color(col.r, col.g, col.b, col.a * 0.3))


func dim(a: float, col: Color = Color(0.02, 0.01, 0.06)) -> void:
	if a > 0.0:
		draw_rect(FULL, Color(col.r, col.g, col.b, a))


func box(p: Vector2, w: float, hh: float, col: Color, rot: float = 0.0) -> void:   # 以 p 為中心的長方形
	if col.a <= 0.0:
		return
	draw_set_transform(p, rot, Vector2.ONE)
	draw_rect(Rect2(-w / 2, -hh / 2, w, hh), col)
	draw_set_transform(Vector2.ZERO)


func rng(p: Vector2, r: float, col: Color, w: float = 6.0) -> void:
	if r > 1.0 and col.a > 0.0:
		draw_arc(p, r, 0.0, TAU, 48, col, w)


func tri(a: Vector2, b: Vector2, c: Vector2, col: Color) -> void:
	if col.a > 0.0 and absf((b - a).cross(c - a)) > 1.0:
		draw_colored_polygon(PackedVector2Array([a, b, c]), col)


func quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, col: Color) -> void:
	tri(a, b, c, col)
	tri(a, c, d, col)


func fan(p: Vector2, r: float, col: Color, count: int = 12, rot: float = 0.0, spread: float = 0.1) -> void:   # 放射的光芒
	if r <= 1.0 or col.a <= 0.0:   # 太小的光芒畫不出三角形，Godot 會印錯誤訊息
		return
	var tip := Color(col.r, col.g, col.b, 0.0)
	for i in count:
		var a := rot + TAU * i / count
		var len_i := r * (1.0 if i % 2 == 0 else 0.7)
		draw_polygon(PackedVector2Array([p, p + Vector2.from_angle(a - spread) * len_i, p + Vector2.from_angle(a + spread) * len_i]), PackedColorArray([col, tip, tip]))


func spark(p: Vector2, r: float, col: Color) -> void:   # 四角星
	if r <= 0.5 or col.a <= 0.0:
		return
	tri(p + Vector2(0, -r), p + Vector2(r * 0.22, 0), p + Vector2(-r * 0.22, 0), col)
	tri(p + Vector2(0, r), p + Vector2(r * 0.22, 0), p + Vector2(-r * 0.22, 0), col)
	tri(p + Vector2(-r, 0), p + Vector2(0, r * 0.22), p + Vector2(0, -r * 0.22), col)
	tri(p + Vector2(r, 0), p + Vector2(0, r * 0.22), p + Vector2(0, -r * 0.22), col)


func txt(s: String, p: Vector2, fs: int, col: Color, rot: float = 0.0, sc: float = 1.0, outline: Color = Color("2a0f1e")) -> void:   # 以 p 為中心的字
	if font == null or col.a <= 0.0 or sc <= 0.01 or fs < 6:
		return
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_set_transform(p, rot, Vector2(sc, sc))
	var at := Vector2(-w / 2, fs * 0.36)
	draw_string_outline(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(4, fs / 5), Color(outline.r, outline.g, outline.b, col.a))
	draw_string(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	draw_set_transform(Vector2.ZERO)


func cardlet(p: Vector2, w: float, rot: float, col: Color, mark: String = "?", flip: float = 1.0) -> void:   # 一張小卡
	if col.a <= 0.0:
		return
	draw_set_transform(p, rot, Vector2(maxf(absf(flip), 0.04), 1.0))
	draw_rect(Rect2(-w / 2 - 3, -w * 0.7 - 3, w + 6, w * 1.4 + 6), Color(0.1, 0.07, 0.14, col.a))
	draw_rect(Rect2(-w / 2, -w * 0.7, w, w * 1.4), col)
	draw_set_transform(Vector2.ZERO)
	if mark != "" and absf(flip) > 0.5:
		txt(mark, p, int(w * 0.8), Color(1, 1, 1, col.a), rot, 1.0, Color(0.1, 0.07, 0.14))


func die(p: Vector2, s: float, rot: float, face: int, a: float = 1.0) -> void:   # 一顆骰子
	if a <= 0.0:
		return
	draw_set_transform(p, rot, Vector2.ONE)
	draw_rect(Rect2(-s / 2 - 4, -s / 2 - 4, s + 8, s + 8), Color(0.1, 0.07, 0.14, a))
	draw_rect(Rect2(-s / 2, -s / 2, s, s), Color(1, 0.98, 0.94, a))
	var g := s * 0.27
	var spots: Array = [[Vector2.ZERO], [Vector2(-g, -g), Vector2(g, g)], [Vector2(-g, -g), Vector2.ZERO, Vector2(g, g)],
		[Vector2(-g, -g), Vector2(g, -g), Vector2(-g, g), Vector2(g, g)], [Vector2(-g, -g), Vector2(g, -g), Vector2.ZERO, Vector2(-g, g), Vector2(g, g)],
		[Vector2(-g, -g), Vector2(g, -g), Vector2(-g, 0), Vector2(g, 0), Vector2(-g, g), Vector2(g, g)]][clampi(face, 1, 6) - 1]
	for q in spots:
		draw_circle(q, s * 0.09, Color(0.75, 0.12, 0.16, a) if face == 1 or face == 6 else Color(0.12, 0.09, 0.16, a))
	draw_set_transform(Vector2.ZERO)


func heart(p: Vector2, s: float, col: Color) -> void:
	if col.a <= 0.0:
		return
	draw_circle(p + Vector2(-s * 0.25, -s * 0.15), s * 0.3, col)
	draw_circle(p + Vector2(s * 0.25, -s * 0.15), s * 0.3, col)
	tri(p + Vector2(-s * 0.52, 0), p + Vector2(s * 0.52, 0), p + Vector2(0, s * 0.6), col)


func flame(p: Vector2, w: float, hh: float, k: float, a: float = 1.0) -> void:   # 一簇火：外橘內黃，k 讓每一簇晃得不一樣
	if hh <= 1.0 or a <= 0.0:
		return
	var lean := sin(t * 9.0 + k) * w * 0.25
	tri(p + Vector2(-w / 2, 0), p + Vector2(w / 2, 0), p + Vector2(lean, -hh), Color(1.0, 0.42, 0.12, a))
	tri(p + Vector2(-w * 0.3, 0), p + Vector2(w * 0.3, 0), p + Vector2(lean * 0.6, -hh * 0.62), Color(1.0, 0.8, 0.25, a))


func puff(p: Vector2, r: float, a: float, col: Color = Color(0.92, 0.9, 0.86)) -> void:   # 一團煙或灰塵
	if a <= 0.0:
		return
	ell(p, r, r * 0.8, Color(col.r, col.g, col.b, a))
	ell(p + Vector2(r * 0.7, r * 0.15), r * 0.65, r * 0.55, Color(col.r, col.g, col.b, a))
	ell(p + Vector2(-r * 0.7, r * 0.2), r * 0.6, r * 0.5, Color(col.r, col.g, col.b, a))


func spots(arr: Array, y: float, count: int = 3) -> Array:   # 那一排的手下位置；沒有手下就給幾個預設的位置
	if not arr.is_empty():
		return arr
	var out: Array = []
	for i in count:
		out.append(Vector2(mid.x + (i - (count - 1) / 2.0) * 200.0, y))
	return out


func row7(i: int, y: float) -> Vector2:   # 一排七個位置的第 i 個
	return Vector2(254.0 + i * 114.0, y)


func arc_at(a: Vector2, b: Vector2, q: float, lift: float) -> Vector2:   # 從 a 拋到 b，q 是進度，lift 是拋多高
	return a.lerp(b, q) + Vector2(0, -lift * sin(q * PI))


# ============================================================ 通用版（還沒有專屬動畫的頂級卡）

func _a_generic() -> void:
	var a := fade(0.0, 0.3, dur - 0.5, dur - 0.1)
	quad(Vector2(mid.x - 50, 0), Vector2(mid.x + 50, 0), Vector2(mid.x + 170, 720), Vector2(mid.x - 170, 720), Color(rc.r, rc.g, rc.b, 0.22 * a))
	fan(mid, 420.0 * eo(u(0.9, 1.3)), Color(rc.r, rc.g, rc.b, 0.5 * (1.0 - u(2.2, 2.8))), 16, t * 0.6)
	var d := bn(u(0.2, 1.3))
	var p := Vector2(mid.x, lerpf(-160.0, mid.y, d))
	shd(Vector2(mid.x, mid.y + 92.0), 90.0 * d)
	rng(mid, 60.0 + 420.0 * eo(u(0.9, 1.6)), Color(1, 1, 1, 1.0 - u(0.9, 1.6)), 10.0)
	for i in 14:
		var q := u(0.9, 1.9)
		spark(mid + Vector2.from_angle(h(i, 1.0) * TAU) * (80.0 + 300.0 * eo(q) * (0.5 + h(i, 2.0))), 16.0 * (1.0 - q), Color(1, 0.95, 0.7, 1.0 - q))
	star(p, Z * (1.0 + 0.08 * sin(t * 5.0) * u(1.3, 1.6)))


# ============================================================ 內建的七張

## 財神爺：踩著金元寶從金光裡降下來，紅包和銅板灑滿全場，再把銅板一枚一枚拋進自己的銅板欄。
func _a_fortune() -> void:
	var c := mid + Vector2(0, -14)
	var sh := fade(0.0, 0.5, 3.5, 3.9)
	quad(Vector2(c.x - 60, 0), Vector2(c.x + 60, 0), Vector2(c.x + 220, 720), Vector2(c.x - 220, 720), Color(1.0, 0.86, 0.35, 0.2 * sh))
	fan(c, 380.0 * sh, Color(1.0, 0.85, 0.3, 0.22 * sh), 14, t * 0.4)
	for i in 34:
		var age := t - (0.4 + h(i, 1.0) * 2.5)
		if age < 0.0 or age > 1.7:
			continue
		var p := Vector2(90.0 + h(i, 2.0) * 1100.0, -50.0 + age * 150.0 + age * age * 230.0)
		var a := clampf((1.7 - age) * 3.0, 0.0, 1.0)
		if i % 3 == 0:
			pc("coin", p, 46.0, sin(age * 5.0 + i) * 0.6, a)
		else:
			ell(p, 10.0, 10.0 * absf(cos(age * 9.0 + i)) + 2.0, Color(0.55, 0.36, 0.05, a))
			ell(p, 8.0, 8.0 * absf(cos(age * 9.0 + i)) + 1.0, Color(1.0, 0.84, 0.28, a))
	var d := eo(u(0.2, 1.3))
	var y := lerpf(-180.0, c.y, d) + sin(t * 2.6) * 7.0 * d
	glow(Vector2(c.x, y + 96.0), 130.0 * d, Color(1.0, 0.8, 0.25, 0.8 * sh))
	ell(Vector2(c.x, y + 100.0), 118.0 * d, 30.0 * d, Color(0.62, 0.4, 0.06, sh))
	ell(Vector2(c.x, y + 98.0), 112.0 * d, 26.0 * d, Color(1.0, 0.78, 0.2, sh))
	ell(Vector2(c.x, y + 90.0), 70.0 * d, 17.0 * d, Color(1.0, 0.93, 0.6, sh))
	for i in 10:
		var q := u(1.6 + i * 0.16, 2.25 + i * 0.16)
		if q <= 0.0 or q >= 1.0:
			continue
		var p2 := arc_at(Vector2(c.x + 40.0, y - 50.0), coin_at, q, 170.0)
		ell(p2, 13.0, 13.0 * absf(cos(q * 14.0)) + 3.0, Color(0.55, 0.36, 0.05))
		ell(p2, 11.0, 11.0 * absf(cos(q * 14.0)) + 2.0, Color(1.0, 0.86, 0.3))
	for i in 10:   # 銅板進袋的亮點
		var q2 := u(2.25 + i * 0.16, 2.6 + i * 0.16)
		if q2 > 0.0 and q2 < 1.0:
			spark(coin_at + Vector2((i - 5) * 9.0, 0), 22.0 * (1.0 - q2), Color(1, 0.95, 0.6, 1.0 - q2))
	var toss := sin(u(1.6, 3.3) * PI * 10.0) * 0.07 if on(1.6, 3.3) else 0.0
	star(Vector2(c.x, y), Z * 1.08, 0.0, Vector2(1.0 - toss, 1.0 + toss))


## 地獄辣雞排王：地面裂開、火柱噴出來，他從火裡升起；一道火牆從左燒到右掃過對手那一排，最後重重落地。
func _a_inferno() -> void:
	var g := Vector2(mid.x, own_y + 40.0)
	dim(0.25 * fade(0.0, 0.4, 3.2, 3.8), Color(0.25, 0.02, 0.0))
	var crack := eo(u(0.0, 0.8))
	glow(g, 150.0 * crack, Color(1.0, 0.35, 0.05, 0.9 * (1.0 - u(2.6, 3.4))))
	for i in 9:
		var a := -PI * (0.08 + 0.84 * i / 8.0) if i % 2 == 0 else PI * (0.1 + 0.8 * i / 8.0)
		var tip := g + Vector2.from_angle(a) * (60.0 + 150.0 * h(i, 1.0)) * crack * Vector2(1.3, 0.45)
		draw_line(g, tip, Color(0.12, 0.02, 0.0, 1.0 - u(2.8, 3.4)), 7.0)
		draw_line(g, tip, Color(1.0, 0.6, 0.1, 1.0 - u(2.8, 3.4)), 3.0)
	var pil := eo(u(0.8, 1.05)) * (1.0 - eo(u(1.7, 2.1)))
	for i in 7:
		flame(g + Vector2((i - 3) * 30.0, 10.0), 70.0, (300.0 + 150.0 * h(i, 3.0) + sin(t * 12.0 + i) * 30.0) * pil, float(i), 0.95)
	var rise := eo(u(0.9, 1.6))
	var p := Vector2(g.x, lerpf(g.y + 40.0, mid.y - 30.0, rise) + sin(t * 4.0) * 5.0)
	# 火牆掃過對手那一排
	var front := lerpf(40.0, 1240.0, u(1.9, 2.9))
	if on(1.9, 3.3):
		var out := 1.0 - u(2.9, 3.3)
		for i in 30:
			var x := 60.0 + i * 39.0
			if x > front:
				continue
			var age := (front - x) / 1200.0
			flame(Vector2(x, foe_y + 58.0), 54.0, (150.0 + 60.0 * h(i, 5.0)) * clampf(1.0 - age * 1.6, 0.25, 1.0) * out, float(i), out)
		for i in 6:
			var q := u(2.0 + i * 0.12, 2.7 + i * 0.12)
			if q > 0.0 and q < 1.0:
				pc("chili", Vector2(lerpf(0.0, 1280.0, q), foe_y - 20.0 - 60.0 * sin(q * PI) + (i % 3) * 22.0), 54.0, q * 9.0, 1.0)
	for f in spots(foes, foe_y):
		var hit := u(1.95 + (f.x - 40.0) / 1200.0, 2.5 + (f.x - 40.0) / 1200.0)
		if hit > 0.0 and hit < 1.0:
			rng(f, 30.0 + 80.0 * hit, Color(1.0, 0.8, 0.3, 1.0 - hit), 8.0)
	for i in 26:   # 火星
		var age2 := fposmod(t * (0.5 + h(i, 6.0) * 0.5) + h(i, 7.0), 1.0)
		ell(Vector2(g.x - 380.0 + h(i, 8.0) * 760.0 + sin(t * 3.0 + i) * 12.0, g.y + 60.0 - age2 * 420.0), 4.0, 4.0, Color(1.0, 0.7, 0.2, (1.0 - age2) * fade(0.5, 0.9, 3.0, 3.6)))
	star(p, Z * lerpf(0.5, 1.25, rise), 0.0, Vector2.ONE, u(0.9, 1.1), Color(1.0, lerpf(0.55, 1.0, u(1.4, 2.0)), lerpf(0.3, 1.0, u(1.4, 2.0))))


## 千珠齊發：奶茶浪從左邊灌進來，珍珠在浪頭上彈跳，浪退了之後珍珠排滿自己那一排，一起變壯。
func _a_flood() -> void:
	var front := lerpf(-200.0, 1500.0, u(0.5, 2.6))
	var tail := lerpf(-200.0, 1500.0, u(1.7, 3.2))
	var pts := PackedVector2Array()
	var base := own_y + 70.0
	var n := 26
	for i in n + 1:
		var x := lerpf(tail, front, float(i) / n)
		var crest := 150.0 * sin(clampf(float(i) / n, 0.0, 1.0) * PI * 0.5 + 0.2) + sin(x * 0.03 + t * 7.0) * 12.0
		pts.append(Vector2(x, base - maxf(crest, 10.0)))
	pts.append(Vector2(front, base))
	pts.append(Vector2(tail, base))
	if front - tail > 40.0:
		draw_colored_polygon(pts, Color(0.72, 0.5, 0.3, 0.82))
		for i in n:
			draw_line(pts[i], pts[i + 1], Color(1.0, 0.95, 0.85, 0.9), 5.0)
	for i in 22:
		var x2 := lerpf(tail, front, h(i, 1.0)) - 20.0
		var hop := absf(sin(t * (5.0 + h(i, 2.0) * 3.0) + i)) * (40.0 + 70.0 * h(i, 3.0))
		if front - tail > 60.0 and x2 > -40.0 and x2 < 1320.0:
			pc("pearl", Vector2(x2, base - 60.0 - hop), 40.0 + 16.0 * h(i, 4.0), t * 3.0 + i)
	for i in 7:
		var q := u(2.3 + i * 0.1, 2.9 + i * 0.1)
		if q <= 0.0:
			continue
		var p := row7(i, own_y)
		pc("pearl", p + Vector2(0, -150.0 * (1.0 - bn(q))), 66.0 * (1.0 + 0.25 * u(3.1, 3.35) * (1.0 - u(3.35, 3.6))), 0.0, 1.0 - u(dur - 0.3, dur))
		rng(p, 30.0 + 60.0 * u(3.1, 3.5), Color(0.6, 1.0, 0.5, fade(3.1, 3.15, 3.2, 3.5)), 6.0)
	star(Vector2(mid.x, mid.y - 40.0 + sin(t * 3.0) * 8.0), Z * eb(u(0.0, 0.5)))


## 豆花宗師：地上浮出一個慢慢轉的太極，霧氣貼著地面飄；宗師從上面緩緩降下來，一圈綠色的氣往外散，飄向自己的英雄。
func _a_sage() -> void:
	var g := Vector2(mid.x, own_y + 30.0)
	var grow := eo(u(0.0, 0.9)) * (1.0 - u(3.7, 4.2))
	var r := 190.0 * grow
	var rot := t * 0.8
	ell(g, r + 8.0, (r + 8.0) * 0.34, Color(0.16, 0.24, 0.14, 0.9 * grow))
	for half in 2:
		var pts := PackedVector2Array()
		for i in 17:
			var a := rot + half * PI + PI * i / 16.0
			pts.append(g + Vector2(cos(a) * r, sin(a) * r * 0.34))
		if r > 8.0:
			draw_colored_polygon(pts, Color(1.0, 0.98, 0.9, 0.95) if half == 0 else Color(0.5, 0.78, 0.42, 0.95))
	ell(g + Vector2(cos(rot + PI * 0.5) * r * 0.5, sin(rot + PI * 0.5) * r * 0.17), r * 0.13, r * 0.05, Color(0.5, 0.78, 0.42, grow))
	ell(g + Vector2(cos(rot - PI * 0.5) * r * 0.5, sin(rot - PI * 0.5) * r * 0.17), r * 0.13, r * 0.05, Color(1.0, 0.98, 0.9, grow))
	for i in 9:   # 貼地的霧
		var x := fposmod(h(i, 1.0) * 1400.0 + t * (30.0 + 40.0 * h(i, 2.0)), 1400.0) - 60.0
		puff(Vector2(x, own_y + 50.0 + 26.0 * h(i, 3.0)), 46.0 + 30.0 * h(i, 4.0), 0.16 * fade(0.2, 1.0, 3.5, 4.1), Color(1, 1, 1))
	var d := u(0.4, 2.4)
	var p := Vector2(mid.x + sin(t * 1.3) * 16.0, lerpf(-150.0, g.y - 130.0, 1.0 - pow(1.0 - d, 2.0)) + sin(t * 2.0) * 6.0)
	for i in 14:   # 繞著他轉的葉子
		var a2 := h(i, 5.0) * TAU + t * (1.2 + h(i, 6.0))
		var rr := 120.0 + 60.0 * h(i, 7.0)
		ell(p + Vector2(cos(a2) * rr, sin(a2) * rr * 0.4 + 30.0), 7.0, 3.5, Color(0.55, 0.82, 0.45, 0.9 * fade(0.8, 1.4, 3.5, 4.0)), a2)
	for i in 3:
		var a3 := t * 0.9 + i * TAU / 3.0
		pc("douhua", p + Vector2(cos(a3) * 170.0, sin(a3) * 56.0 + 20.0), 50.0, 0.0, fade(1.4, 1.9, 3.4, 3.9))
	for k in 3:   # 回復的氣
		var q := u(2.6 + k * 0.3, 3.5 + k * 0.3)
		if q > 0.0 and q < 1.0:
			rng(p + Vector2(0, 20), 70.0 + 260.0 * eo(q), Color(0.55, 1.0, 0.55, 0.8 * (1.0 - q)), 8.0)
	for i in 10:
		var q2 := u(2.7 + i * 0.07, 3.5 + i * 0.07)
		if q2 > 0.0 and q2 < 1.0:
			ell(arc_at(p, own_hero, q2, 60.0 * up * -1.0) + Vector2(sin(i * 2.0) * 16.0, 0), 7.0, 7.0, Color(0.6, 1.0, 0.6, 1.0 - q2 * 0.5))
	shd(g, 70.0 * d, 0.3 * grow)
	star(p, Z, sin(t * 1.3) * 0.04)


## 八寶冰大帝：暴風雪從左邊吹過來，霜沿著對手那一排爬過去，每個敵人腳下竄出冰柱；大帝踩著冰道滑進場，一跺腳全部結凍。
func _a_icelord() -> void:
	dim(0.3 * fade(0.0, 0.5, 3.3, 3.9), Color(0.1, 0.25, 0.45))
	var wind := fade(0.0, 0.3, 2.6, 3.4)
	for i in 46:
		var x := fposmod(h(i, 1.0) * 1500.0 + t * (700.0 + 500.0 * h(i, 2.0)), 1500.0) - 110.0
		var y := h(i, 3.0) * 720.0 + sin(t * 2.0 + i) * 12.0
		draw_line(Vector2(x, y), Vector2(x - 50.0 - 60.0 * h(i, 4.0), y - 8.0), Color(1, 1, 1, 0.5 * wind), 2.0 + 2.0 * h(i, 5.0))
	var frost := eo(u(0.4, 1.6))
	draw_rect(Rect2(96, foe_y - 76.0, 1000.0 * frost, 152.0), Color(0.75, 0.92, 1.0, 0.34 * (1.0 - u(3.4, 3.9))))
	for i in 30:
		var fx := 96.0 + h(i, 6.0) * 1000.0
		if fx < 96.0 + 1000.0 * frost:
			spark(Vector2(fx, foe_y - 70.0 + h(i, 7.0) * 140.0), 8.0 + 6.0 * sin(t * 6.0 + i), Color(1, 1, 1, 0.8 * (1.0 - u(3.4, 3.9))))
	var k := 0
	for f in spots(foes, foe_y):
		var grow := eb(u(1.2 + k * 0.15, 1.6 + k * 0.15)) * (1.0 - u(3.5, 3.9))
		var glint := fade(2.8, 2.85, 2.9, 3.2)
		for j in 3:
			var bx: float = f.x + (j - 1) * 30.0
			var hh := (150.0 - absf(j - 1.0) * 50.0) * grow
			tri(Vector2(bx - 20.0, f.y + 56.0), Vector2(bx + 20.0, f.y + 56.0), Vector2(bx + (j - 1) * 10.0, f.y + 56.0 - hh), Color(0.55, 0.8, 1.0, 0.92))
			tri(Vector2(bx - 8.0, f.y + 56.0), Vector2(bx + 6.0, f.y + 56.0), Vector2(bx + (j - 1) * 10.0, f.y + 56.0 - hh), Color(lerpf(0.86, 1.0, glint), lerpf(0.96, 1.0, glint), 1.0, 0.95))
		k += 1
	var sl := eo(u(1.6, 2.7))
	var p := Vector2(lerpf(1420.0, mid.x, sl), mid.y + 10.0)
	quad(Vector2(p.x, mid.y + 92.0), Vector2(1300.0, mid.y + 82.0), Vector2(1300.0, mid.y + 112.0), Vector2(p.x, mid.y + 104.0), Color(0.8, 0.94, 1.0, 0.75 * fade(1.6, 1.8, 3.2, 3.8)))
	for i in 8:
		var age := fposmod(t * 2.0 + h(i, 8.0), 1.0)
		puff(Vector2(p.x + 70.0 + age * 150.0, mid.y + 96.0 - age * 30.0), 14.0 + 16.0 * age, 0.6 * (1.0 - age) * fade(1.6, 1.8, 2.6, 2.9), Color(1, 1, 1))
	var stomp := u(2.8, 3.5)
	if stomp > 0.0 and stomp < 1.0:
		rng(Vector2(mid.x, mid.y + 96.0), 60.0 + 520.0 * eo(stomp), Color(0.8, 0.95, 1.0, 1.0 - stomp), 12.0)
		fan(Vector2(mid.x, mid.y + 96.0), 520.0 * eo(stomp), Color(0.85, 0.96, 1.0, 0.5 * (1.0 - stomp)), 14, 0.2)
	for i in 24:   # 雪花
		spark(Vector2(h(i, 9.0) * 1280.0 + sin(t + i) * 30.0, fposmod(h(i, 10.0) * 720.0 + t * 90.0, 720.0)), 7.0, Color(1, 1, 1, 0.8 * fade(2.6, 3.0, 3.5, 3.95)))
	var lean := -0.16 * (1.0 - sl)
	var jump := -40.0 * sin(u(2.55, 2.8) * PI)
	shd(Vector2(p.x, mid.y + 100.0), 80.0)
	star(p + Vector2(0, jump), Z * 1.1, lean)


## 黃金錦鯉王：水面起漣漪、龍門立起來；錦鯉從自己手牌那邊一躍而起跳過龍門、全身變成金色，落水濺起水花，手上每一張牌送一顆金光給牠。
func _a_koi() -> void:
	var g := Vector2(mid.x, mid.y + 96.0)
	for i in 4:
		var q := fposmod(t * 0.7 + i * 0.25, 1.0)
		draw_set_transform(g, 0.0, Vector2(1.0, 0.24))
		draw_arc(Vector2.ZERO, 60.0 + 330.0 * q, 0.0, TAU, 48, Color(0.55, 0.82, 1.0, 0.7 * (1.0 - q) * fade(0.0, 0.3, 3.5, 3.95)), 5.0)
		draw_set_transform(Vector2.ZERO)
	var gate := fade(0.3, 0.8, 3.3, 3.8)
	var gy := g.y - 10.0
	for sx in [-1.0, 1.0]:
		draw_rect(Rect2(mid.x + sx * 150.0 - 13.0, gy - 250.0 * gate, 26.0, 250.0 * gate), Color(0.72, 0.13, 0.13, gate))
	draw_rect(Rect2(mid.x - 205.0, gy - 262.0 * gate, 410.0, 24.0), Color(0.72, 0.13, 0.13, gate))
	draw_rect(Rect2(mid.x - 225.0, gy - 286.0 * gate, 450.0, 16.0), Color(1.0, 0.78, 0.2, gate))
	draw_rect(Rect2(mid.x - 170.0, gy - 212.0 * gate, 340.0, 14.0), Color(0.72, 0.13, 0.13, gate))
	var q2 := u(1.0, 2.4)
	var a := Vector2(mid.x - 420.0, own_hand.y)
	var b := Vector2(mid.x + 150.0, g.y - 80.0)
	var top := Vector2(mid.x - 60.0, mid.y - 330.0)
	var p := a.lerp(top, q2).lerp(top.lerp(b, q2), q2)
	var p_next := a.lerp(top, q2 + 0.02).lerp(top.lerp(b, q2 + 0.02), q2 + 0.02)
	var gold := u(1.55, 1.9)
	if on(1.0, 2.7):
		for i in 16:   # 金色的鱗片拖在後面
			var qq := q2 - 0.02 * i - 0.02
			if qq > 0.42 and qq < 1.0:
				var tp := a.lerp(top, qq).lerp(top.lerp(b, qq), qq)
				spark(tp + Vector2(sin(i * 3.0) * 20.0, cos(i * 2.0) * 20.0), 16.0 - i * 0.7, Color(1.0, 0.85, 0.3, 1.0 - i / 16.0))
	if on(1.55, 2.0):
		fan(top + Vector2(40, 90), 260.0 * eo(u(1.55, 2.0)), Color(1.0, 0.88, 0.4, 0.7 * (1.0 - u(1.55, 2.0))), 12, t)
	var sp := u(2.4, 3.1)
	if sp > 0.0 and sp < 1.0:
		for i in 18:
			var ang := -PI * (0.1 + 0.8 * h(i, 1.0))
			var v := 220.0 + 240.0 * h(i, 2.0)
			ell(Vector2(b.x, g.y) + Vector2(cos(ang), sin(ang)) * v * sp + Vector2(0, 420.0 * sp * sp), 9.0, 12.0, Color(0.6, 0.85, 1.0, 1.0 - sp))
	var nh := clampi(int(num.get("hand", 3)), 1, 8)
	var grow := 0.0
	for i in nh:
		var q3 := u(2.6 + i * 0.1, 3.1 + i * 0.1)
		if q3 > 0.0 and q3 < 1.0:
			var from := own_hand + Vector2((i - (nh - 1) / 2.0) * 60.0, 0)
			var op := arc_at(from, Vector2(b.x, b.y), q3, 80.0)
			glow(op, 22.0, Color(1.0, 0.85, 0.3, 0.9))
			ell(op, 9.0, 9.0, Color(1, 1, 0.8))
		grow += 0.03 * u(3.05 + i * 0.1, 3.15 + i * 0.1)
	var rot := (p_next - p).angle() + PI * 0.5 if q2 > 0.0 and q2 < 1.0 else 0.0
	var tint := Color(1.0, lerpf(1.0, 0.9, gold), lerpf(1.0, 0.55, gold))
	if q2 > 0.0:
		star(p if q2 < 1.0 else b + Vector2(0, sin(t * 4.0) * 6.0), Z * (0.9 + grow), rot * (1.0 - u(2.3, 2.5)), Vector2.ONE, 1.0, tint)


## 鑊氣之王：一口大鍋架在火上，他被連拋三次、一次比一次高，火星和配料跟著飛；最後一圈鍋蓋飛出來，蓋到自己每個手下頭上。
func _a_wokking() -> void:
	var g := Vector2(mid.x, mid.y + 120.0)
	var a := fade(0.0, 0.4, 3.3, 3.8)
	for i in 9:
		flame(g + Vector2((i - 4) * 36.0, 78.0), 50.0, (70.0 + 50.0 * h(i, 1.0) + 26.0 * sin(t * 11.0 + i)) * a, float(i), a)
	var tossing := 0.0
	var lift := 0.0
	var spin := 0.0
	for k in 3:
		var q := u(0.5 + k * 0.9, 1.3 + k * 0.9)
		if q > 0.0 and q < 1.0:
			lift = sin(q * PI) * (190.0 + k * 60.0)
			spin = q * TAU
			tossing = sin(q * PI)
	var tilt := -0.22 * tossing
	var pts := PackedVector2Array()
	for i in 21:
		var ang := PI * i / 20.0
		pts.append(g + Vector2(cos(ang) * 230.0, sin(ang) * 90.0).rotated(tilt))
	if a > 0.02:
		draw_colored_polygon(pts, Color(0.14, 0.12, 0.2, a))
		draw_line(g + Vector2(-230, 0).rotated(tilt), g + Vector2(230, 0).rotated(tilt), Color(0.5, 0.48, 0.6, a), 8.0)
		draw_line(g + Vector2(225, 0).rotated(tilt), g + Vector2(340, -26).rotated(tilt), Color(0.35, 0.22, 0.12, a), 16.0)
	for i in 30:   # 配料和火星
		var k2 := i % 3
		var q2 := u(0.5 + k2 * 0.9, 1.5 + k2 * 0.9)
		if q2 <= 0.0 or q2 >= 1.0:
			continue
		var ang2 := -PI * (0.15 + 0.7 * h(i, 2.0))
		var v := 260.0 + 300.0 * h(i, 3.0)
		var pp := g + Vector2(cos(ang2) * v * q2, sin(ang2) * v * q2 + 520.0 * q2 * q2)
		var bit: Color = [Color(0.4, 0.8, 0.3), Color(0.95, 0.3, 0.2), Color(1.0, 0.85, 0.3), Color(1.0, 0.6, 0.15)][i % 4]
		box(pp, 12.0, 12.0, Color(bit.r, bit.g, bit.b, 1.0 - q2), q2 * 9.0 + i)
	var lids := u(3.0, 3.75)
	var home: Array = spots(mine, own_y, 4)
	for i in (mini(home.size(), 6) if lids > 0.0 else 0):
		var orbit := Vector2(mid.x, mid.y - 60.0) + Vector2.from_angle(t * 3.0 + i * TAU / maxf(home.size(), 1.0)) * Vector2(230.0, 80.0)
		var dest: Vector2 = home[i] + Vector2(0, -46.0)
		var q3 := eo(u(3.35, 3.75))
		pc("power_lid", orbit.lerp(dest, q3), 62.0, t * 6.0 * (1.0 - q3), eo(u(3.0, 3.15)) * (1.0 - u(dur - 0.2, dur)))
	shd(g + Vector2(0, 10), 70.0 * (1.0 - tossing * 0.5), 0.3 * a)
	star(g + Vector2(0, -40.0 - lift), Z * (1.0 + 0.12 * tossing), spin)


# ============================================================ 自訂卡用到的小工具

func coin(p: Vector2, r: float, ph: float, a: float = 1.0) -> void:   # 一枚翻轉中的銅板
	if a <= 0.0:
		return
	var w := r * absf(cos(ph)) + r * 0.15
	ell(p, w + 2.0, r + 2.0, Color(0.55, 0.36, 0.05, a))
	ell(p, w, r, Color(1.0, 0.84, 0.28, a))
	ell(p + Vector2(-w * 0.25, -r * 0.25), w * 0.35, r * 0.35, Color(1.0, 0.96, 0.7, a))


func bug(p: Vector2, s: float, rot: float, a: float = 1.0) -> void:   # 一隻小蟑螂（頭朝 rot - 90 度的方向）
	if a <= 0.0:
		return
	var wig := sin(t * 30.0 + p.x) * 2.0
	draw_set_transform(p, rot, Vector2(s, s))
	for k in 3:
		draw_line(Vector2(-8, -5 + k * 5), Vector2(8, -5 + k * 5 + wig), Color(0.2, 0.1, 0.05, a), 1.5)
	draw_line(Vector2(0, -8), Vector2(-5, -16 + wig), Color(0.2, 0.1, 0.05, a), 1.2)
	draw_line(Vector2(0, -8), Vector2(5, -16 - wig), Color(0.2, 0.1, 0.05, a), 1.2)
	draw_set_transform(p, rot, Vector2(s * 0.62, s))
	draw_circle(Vector2.ZERO, 8.0, Color(0.36, 0.2, 0.1, a))
	draw_circle(Vector2(0, -2), 5.0, Color(0.58, 0.34, 0.15, a))
	draw_set_transform(Vector2.ZERO)


func confetti(a: float, n: int = 40) -> void:   # 滿天的彩色紙片
	var pal: Array = [Color("ff5a7a"), Color("ffd23f"), Color("5ad1ff"), Color("7be36a"), Color("c58bff")]
	for i in n:
		var y := fposmod(h(i, 31.0) * 800.0 + t * (160.0 + 140.0 * h(i, 32.0)), 800.0) - 40.0
		var x := h(i, 33.0) * 1280.0 + sin(t * 2.0 + i) * 24.0
		var col: Color = pal[i % pal.size()]
		box(Vector2(x, y), 10.0, 16.0 * absf(cos(t * 6.0 + i)) + 3.0, Color(col.r, col.g, col.b, a), t * 3.0 + i)


func beam(a: Vector2, b: Vector2, w0: float, w1: float, col: Color) -> void:   # 一道光柱
	var n := (b - a).normalized().orthogonal()
	quad(a - n * w0, a + n * w0, b + n * w1, b - n * w1, col)


# ============================================================ 自訂的二十一張

## 蟑螂帝王：燈暗下來，小蟑螂從四面八方爬到場中央堆成一堆，帝王從蟲堆裡站起來、蟲群四散；一隊小蟑螂爬去對手的手牌，扛一張牌回來。
func _a_roach() -> void:
	dim(0.4 * fade(0.0, 0.4, 3.3, 3.9))
	var c := mid + Vector2(0, 14)
	var gather := u(0.1, 1.7)
	var burst := u(1.7, 2.5)
	for i in 46:
		var ang := h(i, 1.0) * TAU
		var from := c + Vector2.from_angle(ang) * Vector2(760.0, 470.0)
		var q := clampf(gather * (1.2 + 0.6 * h(i, 2.0)) - 0.25 * h(i, 3.0), 0.0, 1.0)
		var pile := c + Vector2.from_angle(ang) * Vector2(80.0, 36.0) * h(i, 4.0) + Vector2(0, 60)
		var p := from.lerp(pile, eo(q)) + Vector2.from_angle(ang + PI * 0.5) * sin(q * 14.0 + i) * 14.0 * (1.0 - q)
		var rot := ang + PI * 1.5
		if burst > 0.0:
			p = pile + Vector2.from_angle(ang) * Vector2(820.0, 520.0) * eo(burst)
			rot = ang + PI * 0.5
		bug(p, 1.6 + h(i, 5.0), rot, 1.0 - u(2.3, 2.5))
	var rise := eb(u(1.6, 2.2))
	rng(c + Vector2(0, 60), 40.0 + 380.0 * eo(u(1.7, 2.5)), Color(0.8, 0.55, 0.2, fade(1.7, 1.75, 1.8, 2.5)), 10.0)
	shd(c + Vector2(0, 96), 90.0 * rise)
	if t >= 1.6:
		star(c + Vector2(0, 80.0 - 80.0 * rise + sin(t * 3.0) * 4.0), Z * 1.15 * rise, sin(t * 20.0) * 0.03 * (1.0 - u(2.0, 2.4)))
	var q2 := u(2.3, 3.5)
	if q2 > 0.0 and q2 < 1.0:   # 去偷牌的那一隊
		var a := foe_hand + Vector2(60, 0)
		var b := own_hand + Vector2(60, 0)
		var side := Vector2(330.0, 0)
		for k in 5:
			var qq := clampf(q2 - 0.03 * (k - 2), 0.0, 1.0)
			bug(a.lerp(b, qq) + side * sin(qq * PI) + Vector2((k - 2) * 12.0, 14.0), 1.5, PI if up < 0.0 else 0.0)
		cardlet(a.lerp(b, q2) + side * sin(q2 * PI), 38.0, sin(t * 16.0) * 0.12, Color(0.55, 0.3, 0.6), "?")


## 雞排妹：兩道聚光燈掃到她身上，她從旁邊滑進舞台，鎂光燈閃個不停、愛心滿天飛；兩個雞排學徒從她兩邊蹦出來。
func _a_idol() -> void:
	dim(0.35 * fade(0.0, 0.3, 3.4, 3.9))
	var c := mid
	var a := fade(0.0, 0.3, 3.3, 3.8)
	for k in 2:
		var sx := -1.0 if k == 0 else 1.0
		var foot := c + Vector2(sx * 150.0 * cos(t * 2.2 + k) * (1.0 - u(1.2, 1.8)), 80.0)
		beam(Vector2(c.x + sx * 420.0, -20.0), foot, 16.0, 130.0, Color(1.0, 0.75, 0.9, 0.2 * a))
	ell(c + Vector2(0, 100), 250.0 * a, 46.0 * a, Color(1.0, 0.5, 0.7, 0.4 * a))
	ell(c + Vector2(0, 100), 200.0 * a, 34.0 * a, Color(1.0, 0.8, 0.9, 0.4 * a))
	for i in 12:   # 鎂光燈
		var ph := fposmod(t * 1.7 + h(i, 1.0), 1.0)
		if t > 0.9 and t < 3.4 and ph < 0.25:
			var turn := floorf(t * 1.7 + h(i, 1.0))
			spark(Vector2(120.0 + h(i, 2.0 + turn) * 1040.0, 110.0 + 520.0 * h(i, 3.0 + turn)), 38.0 * (1.0 - ph * 4.0), Color(1, 1, 1, 1.0 - ph * 4.0))
	for i in 14:   # 愛心
		var q := fposmod(t * (0.35 + 0.2 * h(i, 4.0)) + h(i, 5.0), 1.0)
		heart(Vector2(c.x - 420.0 + h(i, 6.0) * 840.0 + sin(t * 2.0 + i) * 16.0, c.y + 150.0 - q * 420.0), 22.0 + 14.0 * h(i, 7.0), Color(1.0, 0.45, 0.65, (1.0 - q) * fade(1.0, 1.4, 3.2, 3.7)))
	var ent := eo(u(0.2, 1.0))
	var p := Vector2(lerpf(1420.0, c.x, ent), c.y - 6.0 - absf(sin(t * 5.0)) * 12.0 * u(1.0, 1.2))
	for k in 2:   # 兩個學徒從兩邊蹦出來
		var q2 := u(2.0 + k * 0.8, 2.5 + k * 0.8)
		if q2 > 0.0:
			var at := c + Vector2((-1.0 if k == 0 else 1.0) * 200.0, 34.0)
			rng(at, 20.0 + 90.0 * q2, Color(1, 1, 1, 1.0 - q2), 6.0)
			pc("apprentice", at + Vector2(0, 60.0 * (1.0 - eb(q2))), 110.0 * eb(q2), 0.0, 1.0 - u(dur - 0.3, dur))
	shd(Vector2(p.x, c.y + 96.0), 80.0, 0.3)
	star(p, Z * 1.05, sin(t * 5.0) * 0.06 * u(1.0, 1.2), Vector2(1.0 + 0.04 * sin(t * 10.0), 1.0 - 0.04 * sin(t * 10.0)))


## 我的豆花30塊：一大碗豆花從天上砸下來，蓋上一個「30」的大印章；豆花潑向對手每一個，最後一股綠色的氣回到自己的英雄身上。
func _a_thirty() -> void:
	var c := mid
	var d := ei(u(0.25, 0.6))
	var sq := 1.0 + (0.3 * (1.0 - u(0.6, 0.9)) if t >= 0.6 else 0.0)
	rng(c + Vector2(0, 70), 60.0 + 460.0 * eo(u(0.6, 1.2)), Color(1, 0.97, 0.88, fade(0.6, 0.62, 0.65, 1.2)), 12.0)
	for i in 16:
		var q := u(0.6, 1.4)
		if q > 0.0 and q < 1.0:
			var ang := -PI * (0.05 + 0.9 * h(i, 1.0))
			ell(c + Vector2(cos(ang), sin(ang)) * (200.0 + 220.0 * h(i, 2.0)) * q + Vector2(0, 60.0 + 380.0 * q * q), 10.0, 13.0, Color(1.0, 0.97, 0.88, 1.0 - q))
	shd(c + Vector2(0, 96), 100.0 * d, 0.35)
	star(Vector2(c.x, lerpf(-200.0, c.y, d)), Z * 1.15, 0.0, Vector2(sq, 2.0 - sq))
	var st := u(0.95, 1.1)
	if st > 0.0:   # 印章
		var a := 1.0 - u(2.9, 3.4)
		var sc := lerpf(3.0, 1.0, eo(st))
		var at := c + Vector2(200.0, -100.0)
		draw_set_transform(at, -0.22, Vector2(sc, sc))
		draw_arc(Vector2.ZERO, 74.0, 0.0, TAU, 40, Color(0.9, 0.15, 0.15, a), 9.0)
		draw_arc(Vector2.ZERO, 60.0, 0.0, TAU, 40, Color(0.9, 0.15, 0.15, a), 3.0)
		draw_set_transform(Vector2.ZERO)
		txt("30", at, 76, Color(0.95, 0.2, 0.2, a), -0.22, sc, Color(1, 0.96, 0.9))
	var targets: Array = spots(foes, foe_y).duplicate()
	targets.append(foe_hero)
	var k := 0
	for f in targets:   # 豆花潑過去
		var q2 := u(1.6 + k * 0.07, 2.05 + k * 0.07)
		if q2 > 0.0 and q2 < 1.0:
			var pp: Vector2 = arc_at(c, f, q2, 120.0)
			ell(pp, 20.0, 16.0, Color(1.0, 0.97, 0.88))
			ell(pp + Vector2(6, -4), 8.0, 6.0, Color(0.85, 0.6, 0.3))
		var hit := u(2.05 + k * 0.07, 2.5 + k * 0.07)
		if hit > 0.0 and hit < 1.0:
			var fp: Vector2 = f
			rng(fp, 20.0 + 70.0 * hit, Color(1.0, 0.4, 0.3, 1.0 - hit), 8.0)
			for j in 6:
				ell(fp + Vector2.from_angle(j * TAU / 6.0 + k) * 70.0 * hit, 7.0, 7.0, Color(1, 0.97, 0.88, 1.0 - hit))
		k += 1
	for i in 8:   # 回復
		var q3 := u(2.7 + i * 0.06, 3.4 + i * 0.06)
		if q3 > 0.0 and q3 < 1.0:
			var gp := arc_at(c, own_hero, q3, 50.0) + Vector2(sin(i * 2.4) * 24.0, 0)
			glow(gp, 18.0, Color(0.5, 1.0, 0.5, 0.8))
			ell(gp, 7.0, 7.0, Color(0.85, 1.0, 0.85))


## 雙粉兄弟：兩兄弟勾肩搭背從左邊一路滾進來，站定之後左右開弓、你一顆我一顆把四顆粉圓彈向敵人，每彈一顆就被後座力震得一歪。
func _a_twins() -> void:
	var c := mid + Vector2(0, 10)
	var roll := eo(u(0.2, 1.1))
	var x := lerpf(-160.0, c.x, roll)
	var hop := absf(sin(roll * PI * 3.0)) * 70.0 * (1.0 - roll)
	for i in 5:   # 滾進來揚起的灰塵
		var q0 := fposmod(t * 2.5 + i * 0.2, 1.0)
		puff(Vector2(x - 70.0 - q0 * 120.0, c.y + 92.0 - q0 * 20.0), 16.0 + 18.0 * q0, 0.5 * (1.0 - q0) * fade(0.2, 0.3, 0.9, 1.2))
	var clash := u(1.1, 1.5)
	if clash > 0.0 and clash < 1.0:
		fan(c, 300.0 * eo(clash), Color(1, 0.95, 0.6, 0.8 * (1.0 - clash)), 12, 0.3)
		rng(c + Vector2(0, 80), 30.0 + 240.0 * clash, Color(1, 1, 1, 1.0 - clash), 8.0)
	var targets: Array = spots(foes, foe_y)
	var kick := 0.0
	var kside := 1.0
	for k in 4:
		var s0 := 1.5 + k * 0.4
		var side := -1.0 if k % 2 == 0 else 1.0
		var q := u(s0, s0 + 0.32)
		var f: Vector2 = targets[(k * 2 + 1) % targets.size()]
		var src := c + Vector2(side * 70.0, -40.0)
		if q > 0.0 and q < 1.0:
			kick = sin(q * PI)
			kside = side
			for j in 5:
				pc("pearl", src.lerp(f, clampf(q - j * 0.05, 0.0, 1.0)), 50.0 - j * 6.0, t * 12.0, 1.0 - j * 0.2)
			rng(src, 10.0 + 60.0 * q, Color(1, 1, 1, 1.0 - q), 5.0)
		var hit := u(s0 + 0.32, s0 + 0.7)
		if hit > 0.0 and hit < 1.0:
			rng(f, 16.0 + 70.0 * hit, Color(1, 0.9, 0.5, 1.0 - hit), 8.0)
			spark(f, 60.0 * (1.0 - hit), Color(1, 1, 1, 1.0 - hit))
	shd(Vector2(x, c.y + 96.0), 86.0, 0.3)
	star(Vector2(x - kside * kick * 14.0, c.y - hop), Z * 1.1, (roll * TAU * 2.0 if roll < 1.0 else 0.0) - kside * kick * 0.14, Vector2(1.0 + 0.06 * kick, 1.0 - 0.06 * kick))


## 刨冰吱吱猴王：抓著藤蔓從上面盪進來，來回盪兩趟、碎冰甩得到處都是，放手重重落地；四隻小猴各自吊著繩子降到牠兩邊。
func _a_monkey() -> void:
	var c := mid + Vector2(0, 10)
	var pivot := Vector2(c.x, -260.0)
	var sw := u(0.2, 2.0)
	var ang := PI * 0.5 + cos(sw * PI * 2.5) * 0.95 * (1.0 - sw * 0.6)
	var hang := pivot + Vector2.from_angle(ang) * 500.0
	var drop := u(2.0, 2.15)
	var p := hang.lerp(c, ei(drop))
	if t < 2.5:
		var top := pivot.lerp(hang + Vector2(0, -60), 1.0 - u(2.05, 2.5))
		draw_line(pivot, top, Color(0.2, 0.45, 0.15), 9.0)
		draw_line(pivot, top, Color(0.45, 0.75, 0.3), 4.0)
	for i in 24:   # 甩出來的碎冰
		var q := fposmod(t * 1.3 + h(i, 1.0), 1.0)
		if t > 0.3 and t < 2.3:
			box(hang + Vector2((h(i, 2.0) - 0.5) * 300.0 * q, 60.0 + 300.0 * q * q), 9.0, 9.0, Color(0.8, 0.95, 1.0, 1.0 - q), q * 8.0 + i)
	rng(c + Vector2(0, 90), 40.0 + 380.0 * eo(u(2.1, 2.8)), Color(0.8, 0.95, 1.0, fade(2.1, 2.12, 2.15, 2.8)), 10.0)
	for k in 4:
		var q2 := u(2.3 + k * 0.25, 2.85 + k * 0.25)
		if q2 <= 0.0:
			continue
		var ox: float = [-330.0, -190.0, 190.0, 330.0][k]
		var y := lerpf(-80.0, c.y + 40.0, bn(q2))
		draw_line(Vector2(c.x + ox, -10.0), Vector2(c.x + ox, y - 30.0), Color(0.45, 0.75, 0.3, 1.0 - u(3.3, 3.6)), 3.0)
		pc("c_mxh8f7i11n", Vector2(c.x + ox, y), 88.0, sin(t * 6.0 + k) * 0.12 * (1.0 - u(3.2, 3.5)), 1.0 - u(dur - 0.3, dur))
	shd(Vector2(p.x, c.y + 98.0), 80.0 * (0.6 + 0.4 * drop), 0.3)
	var squash := 0.25 * (1.0 - u(2.15, 2.5)) if t >= 2.15 else 0.0
	star(p, Z * 1.05, (ang - PI * 0.5) * -0.7 * (1.0 - drop), Vector2(1.0 + squash, 1.0 - squash))


## 海底撈：水從自己那一排漲起來、魚在裡面游；一支大漁網從上面伸進水裡，撈起武蝦和黑金魚打手，一甩把牠們甩到場上。
func _a_scoop() -> void:
	var lvl := eo(u(0.1, 1.0)) * (1.0 - eo(u(3.2, 3.8)))
	var top := own_y + 76.0 - 190.0 * lvl
	var pts := PackedVector2Array()
	for i in 33:
		pts.append(Vector2(96.0 + i * 1000.0 / 32.0, top + sin(i * 0.7 + t * 5.0) * 8.0))
	pts.append(Vector2(1096.0, own_y + 80.0))
	pts.append(Vector2(96.0, own_y + 80.0))
	if lvl > 0.06:
		draw_colored_polygon(pts, Color(0.2, 0.55, 0.9, 0.55))
		for i in 32:
			draw_line(pts[i], pts[i + 1], Color(0.8, 0.95, 1.0, 0.9), 4.0)
	for i in 7:   # 水裡游來游去的魚
		var way := 1.0 if i % 2 == 0 else -1.0
		var x := fposmod(h(i, 1.0) * 1000.0 + t * (120.0 + 80.0 * h(i, 2.0)) * way, 1000.0) + 96.0
		pc("fish", Vector2(x, own_y + 20.0 + 40.0 * h(i, 3.0)), 44.0, 0.0, 0.7 * lvl * (1.0 - u(1.6, 1.9)), Vector2(way, 1.0))
	var net := Vector2(mid.x + 40.0 * sin(t * 2.0), lerpf(-160.0, own_y + 10.0, eo(u(1.0, 1.7))) - 170.0 * eo(u(1.9, 2.5)))
	var na := 1.0 - u(3.2, 3.6)
	draw_line(net + Vector2(120, -10), net + Vector2(430, -210), Color(0.5, 0.33, 0.16, na), 14.0)
	if na > 0.02:
		var bag := PackedVector2Array()
		for i in 13:
			bag.append(net + Vector2(cos(PI * i / 12.0) * 130.0, sin(PI * i / 12.0) * 110.0))
		draw_colored_polygon(bag, Color(1.0, 0.95, 0.8, 0.25 * na))
		for i in 7:
			draw_line(net + Vector2(-130.0 + i * 43.3, 0), net + Vector2((-130.0 + i * 43.3) * 0.5, 105.0 - absf(i - 3.0) * 12.0), Color(1, 0.95, 0.8, 0.8 * na), 2.0)
		for j in 3:
			var wy := 30.0 + j * 28.0
			var wx := 130.0 * sqrt(maxf(1.0 - pow(wy / 110.0, 2.0), 0.0))
			draw_line(net + Vector2(-wx, wy), net + Vector2(wx, wy), Color(1, 0.95, 0.8, 0.8 * na), 2.0)
	draw_set_transform(net, 0.0, Vector2(1.0, 0.22))
	draw_arc(Vector2.ZERO, 130.0, 0.0, TAU, 40, Color(0.75, 0.6, 0.3, na), 10.0)
	draw_set_transform(Vector2.ZERO)
	var fling := u(2.6, 3.2)
	for k in 2:   # 撈上來的兩隻
		var inbag := net + Vector2(-50.0 + k * 100.0, 40.0 + sin(t * 14.0 + k) * 6.0)
		if t >= 1.75:
			var pp := inbag if fling <= 0.0 else arc_at(inbag, Vector2(mid.x + (-70.0 if k == 0 else 70.0), own_y), fling, 150.0)
			pc("c_mxh7ps1bnh" if k == 0 else "blackfish", pp, 92.0, sin(t * 14.0 + k) * 0.2 * (1.0 - fling), u(1.75, 1.9) * (1.0 - u(dur - 0.3, dur)))
	for i in 16:   # 出水的水花
		var q := u(1.9, 2.6)
		if q > 0.0 and q < 1.0:
			var ang := -PI * (0.15 + 0.7 * h(i, 5.0))
			ell(Vector2(mid.x, top) + Vector2(cos(ang), sin(ang)) * (160.0 + 200.0 * h(i, 6.0)) * q + Vector2(0, 360.0 * q * q), 8.0, 11.0, Color(0.7, 0.9, 1.0, 1.0 - q))
	star(Vector2(mid.x - 340.0, foe_y + sin(t * 3.0) * 6.0), Z * 0.75 * eb(u(0.0, 0.4)))


## 熱氣沖天：自己每個手下腳下一個接一個噴出蒸氣柱，鍋蓋被噴上天轉個不停，最後「鏘」一聲全部蓋回每個手下頭上。
func _a_steam() -> void:
	var home: Array = spots(mine, own_y, 4)
	var n := mini(home.size(), 7)
	dim(0.15 * fade(0.0, 0.4, 3.3, 3.8), Color(0.4, 0.1, 0.0))
	star(Vector2(mid.x, mid.y - 20.0 - 30.0 * eo(u(0.0, 1.0)) + sin(t * 3.0) * 6.0), Z * eb(u(0.0, 0.5)))
	for i in 12:   # 整排都在冒熱氣
		var q0 := fposmod(t * 0.9 + h(i, 4.0), 1.0)
		puff(Vector2(140.0 + h(i, 5.0) * 920.0, own_y + 70.0 - q0 * 260.0), 26.0 + 30.0 * q0, 0.22 * (1.0 - q0) * fade(0.3, 0.8, 2.8, 3.4), Color(1, 1, 1))
	for k in n:
		var seat: Vector2 = home[k]
		var g := seat + Vector2(0, 52)
		var s0 := 0.4 + k * 1.2 / maxf(n, 3.0)
		var on_a := fade(s0, s0 + 0.15, 2.7, 3.2)
		quad(g + Vector2(-26, 0), g + Vector2(26, 0), g + Vector2(44, -520), g + Vector2(-44, -520), Color(1, 1, 1, 0.3 * on_a))
		for j in 7:
			var q := fposmod(t * 1.6 + j / 7.0 + h(k, 1.0), 1.0)
			puff(g + Vector2(sin(q * 9.0 + j) * 18.0, -q * 500.0), 20.0 + 26.0 * q, 0.5 * (1.0 - q) * on_a, Color(1, 1, 1))
		var upq := u(s0, s0 + 0.5)
		var dn := u(2.6, 3.0)
		var ly := -(300.0 + 30.0 * (k % 3)) * eo(upq) * (1.0 - bn(dn)) + sin(t * 8.0 + k) * 10.0 * (1.0 - dn)
		if upq > 0.0:
			pc("power_lid", seat + Vector2(0, -46.0 + ly), 66.0, t * 9.0 * (1.0 - dn), 1.0 - u(dur - 0.25, dur))
		var clank := u(2.95, 3.4)
		if clank > 0.0 and clank < 1.0:
			rng(seat, 30.0 + 60.0 * clank, Color(1.0, 0.6, 0.3, 1.0 - clank), 7.0)


## 夜市招財貓神：帶著一輪金光從地上升起來，招三下手，每招一下銅板就從四面八方被吸過來；最後「噹」一聲金光炸開。
func _a_luckycat() -> void:
	var c := mid + Vector2(0, 6)
	var a := fade(0.0, 0.4, 3.3, 3.8)
	var rise := eo(u(0.0, 0.7))
	fan(c, 420.0 * a, Color(1.0, 0.82, 0.3, 0.3 * a), 16, t * 0.5)
	glow(c, 190.0 * a, Color(1.0, 0.8, 0.3, 0.6 * a))
	for k in 3:   # 往內縮的圈：把財氣招進來
		var q := u(0.5 + k * 0.63, 1.3 + k * 0.63)
		if q > 0.0 and q < 1.0:
			rng(c, 420.0 * (1.0 - eo(q)) + 60.0, Color(1.0, 0.85, 0.3, q * 0.8), 6.0)
	for i in 36:
		var s0 := 0.5 + h(i, 1.0) * 1.5
		var q2 := u(s0, s0 + 0.7)
		if q2 <= 0.0 or q2 >= 1.0:
			continue
		coin(c + Vector2.from_angle(h(i, 2.0) * TAU + q2 * 1.6) * Vector2(700.0, 420.0) * (1.0 - ei(q2)), 13.0, q2 * 12.0 + i)
	var boom := u(2.4, 3.1)
	if boom > 0.0 and boom < 1.0:
		rng(c, 60.0 + 500.0 * eo(boom), Color(1, 0.95, 0.6, 1.0 - boom), 14.0)
		for i in 20:
			coin(c + Vector2.from_angle(i * TAU / 20.0) * 380.0 * eo(boom) + Vector2(0, 200.0 * boom * boom), 12.0, boom * 10.0 + i, 1.0 - boom)
	shd(c + Vector2(0, 100), 96.0 * rise, 0.3)
	star(c + Vector2(0, 260.0 * (1.0 - rise)), Z * (1.15 + 0.1 * u(2.4, 2.5) * (1.0 - u(2.5, 2.9))), sin(u(0.5, 2.4) * PI * 6.0) * 0.09)


## 喔不素嘎抓：全場暗下來，它踮著腳尖三小步溜進來；探照燈「啪」地照到它，牆上的影子卻是一隻大蟑螂，它僵在原地冒冷汗。
func _a_notroach() -> void:
	dim(0.5 * fade(0.0, 0.3, 3.3, 3.8))
	var c := mid + Vector2(0, 10)
	var x := 1380.0
	var hopy := 0.0
	for k in 3:
		var q := u(0.3 + k * 0.6, 0.7 + k * 0.6)
		x = lerpf(x, lerpf(1380.0, c.x, (k + 1) / 3.0), eo(q))
		hopy -= sin(q * PI) * 46.0
	var caught := t >= 2.0
	var roam := Vector2(c.x - 300.0 + 280.0 * sin(t * 2.3), c.y + 40.0 * cos(t * 3.1))
	var lamp := roam.lerp(Vector2(x, c.y), eo(u(1.8, 2.0)))
	var la := fade(0.2, 0.5, 3.3, 3.7)
	beam(Vector2(120.0, -20.0), lamp + Vector2(0, 60), 14.0, 150.0, Color(1.0, 0.98, 0.75, 0.16 * la))
	ell(lamp + Vector2(0, 80), 170.0, 50.0, Color(1.0, 0.98, 0.75, 0.28 * la))
	if caught:
		var sa := fade(2.0, 2.3, 3.2, 3.6)
		pc("c_mxepwetuuo", Vector2(x + 220.0, c.y - 60.0), 380.0 * (0.9 + 0.1 * u(2.0, 2.4)), 0.0, 0.62 * sa, Vector2.ONE, Color(0, 0, 0))
		txt("!", Vector2(x - 30.0, c.y - 150.0), 96, Color(1.0, 0.85, 0.2, fade(2.0, 2.05, 2.6, 2.8)), 0.0, eb(u(2.0, 2.2)))
		for i in 3:   # 冷汗
			var q2 := fposmod(t * 1.8 + i * 0.33, 1.0)
			ell(Vector2(x + 70.0 + i * 16.0, c.y - 70.0 + q2 * 60.0), 5.0, 8.0, Color(0.6, 0.85, 1.0, (1.0 - q2) * sa))
	shd(Vector2(x, c.y + 96.0), 80.0, 0.35)
	star(Vector2(x, c.y + hopy), Z * 1.05, sin(t * 40.0) * 0.03 * fade(2.0, 2.05, 2.5, 2.7) + (0.0 if caught else -0.08), Vector2(1.0, 1.08 if on(2.0, 2.6) else 1.0))


## 頭獎通通給你：彩帶和煙火滿天，獎品在中間跳個不停，大布偶一個接一個從裡面蹦出來，落到自己那一排。
func _a_jackpot() -> void:
	var c := mid + Vector2(0, -10)
	var a := fade(0.0, 0.3, 3.4, 3.9)
	fan(c, 520.0 * a, Color(1.0, 0.85, 0.3, 0.28 * a), 18, t * 0.8)
	fan(c, 380.0 * a, Color(1.0, 0.4, 0.6, 0.22 * a), 18, -t * 0.6)
	confetti(a, 56)
	for k in 5:   # 煙火
		var q := u(0.3 + k * 0.6, 1.1 + k * 0.6)
		if q > 0.0 and q < 1.0:
			var at := Vector2(180.0 + h(k, 1.0) * 920.0, 110.0 + h(k, 2.0) * 180.0)
			var col: Color = [Color("ff5a7a"), Color("ffd23f"), Color("5ad1ff")][k % 3]
			for j in 14:
				ell(at + Vector2.from_angle(j * TAU / 14.0) * 120.0 * eo(q) + Vector2(0, 60.0 * q * q), 6.0 * (1.0 - q) + 1.0, 6.0 * (1.0 - q) + 1.0, Color(col.r, col.g, col.b, 1.0 - q))
	var hop := absf(sin(u(0.5, 3.3) * PI * 7.0)) * 50.0
	shd(c + Vector2(0, 100), 80.0 - hop * 0.4, 0.3 * a)
	star(c + Vector2(0, -hop), Z * eb(u(0.2, 0.6)), sin(t * 9.0) * 0.07, Vector2(1.0 + 0.05 * sin(t * 14.0), 1.0 - 0.05 * sin(t * 14.0)))
	for k in 6:   # 布偶一個一個蹦出來
		var q2 := u(1.2 + k * 0.3, 1.9 + k * 0.3)
		if q2 <= 0.0:
			continue
		var pp := arc_at(c, Vector2(c.x + (k - 2.5) * 150.0, own_y + 6.0), q2, 240.0)
		pc("big_doll", pp + Vector2(0, -absf(sin(t * 8.0 + k)) * 12.0 * (1.0 if q2 >= 1.0 else 0.0)), 88.0 * eb(minf(q2 * 2.0, 1.0)), (1.0 - q2) * 6.0, 1.0 - u(dur - 0.35, dur))


## 永遠夾不起來的娃娃機：機台從天上掉下來；一支大爪子降下來、夾住旁邊的布偶、吊到半空中……然後滑掉了，布偶彈回地上，爪子空著手回去。
func _a_crane() -> void:
	var c := mid + Vector2(-150.0, 10.0)
	var d := bn(u(0.2, 1.0))
	rng(c + Vector2(0, 90), 40.0 + 300.0 * eo(u(0.8, 1.4)), Color(1, 1, 1, fade(0.8, 0.82, 0.85, 1.4)), 8.0)
	shd(c + Vector2(0, 100), 90.0 * d, 0.35)
	star(Vector2(c.x, lerpf(-180.0, c.y, d)), Z * 1.1)
	var seat := mid + Vector2(230.0, 62.0)
	var down := eo(u(1.0, 1.7))
	var slip := u(2.6, 2.95)
	var hub := Vector2(seat.x + sin(t * 3.0) * 6.0 * (1.0 - down), lerpf(-60.0, seat.y - 86.0, down) - 190.0 * eo(u(1.9, 2.6)) - 400.0 * eo(u(3.0, 3.5)))
	var dp := seat
	if t >= 1.9 and t < 2.6:
		dp = hub + Vector2(0, 86.0 + sin(t * 10.0) * 3.0)
	elif t >= 2.6:
		dp = Vector2(seat.x, seat.y - 190.0).lerp(seat, bn(slip))
	var da := u(0.9, 1.1) * (1.0 - u(dur - 0.5, dur - 0.2))
	shd(seat + Vector2(0, 44), 40.0, 0.3 * da)
	pc("doll", dp, 92.0 * eb(u(0.9, 1.2)), (sin(t * 10.0) * 0.1 if on(1.9, 2.6) else 0.0) + slip * (1.0 - slip) * 3.0, da)
	draw_line(Vector2(hub.x, -20.0), hub, Color(0.75, 0.75, 0.82), 5.0)
	var open := lerpf(1.5, 0.56, u(1.7, 1.9)) + 0.6 * slip
	for sx in [-1.0, 1.0]:
		var elbow: Vector2 = hub + Vector2(sx * 46.0 * open, 44.0)
		var tip: Vector2 = hub + Vector2(sx * 30.0 * open, 92.0)
		draw_line(hub + Vector2(sx * 14.0, 10.0), elbow, Color(0.16, 0.1, 0.22), 11.0)
		draw_line(elbow, tip, Color(0.16, 0.1, 0.22), 11.0)
		draw_line(hub + Vector2(sx * 14.0, 10.0), elbow, Color(0.82, 0.82, 0.9), 6.0)
		draw_line(elbow, tip, Color(0.82, 0.82, 0.9), 6.0)
	box(hub, 60.0, 32.0, Color(0.16, 0.1, 0.22))
	box(hub, 54.0, 26.0, Color(0.85, 0.25, 0.35))
	box(hub + Vector2(0, -4), 40.0, 8.0, Color(1.0, 0.6, 0.65))
	txt("?", hub + Vector2(70, 50), 54, Color(1, 0.9, 0.4, fade(2.65, 2.75, 3.0, 3.3)))


## 命運大轉盤：一個六格的大轉盤在場中央轉個不停，邊上的燈泡輪流閃、指針答答答地彈；最後整個炸成六色的碎片（結果交給接下來的骰子）。
func _a_wheel() -> void:
	var c := mid
	var grow := eb(u(0.0, 0.5))
	var burst := u(3.2, 3.8)
	var r := 185.0 * grow * (1.0 + 0.5 * eo(burst))
	var a := 1.0 - burst
	var ang := t * 9.0 * (1.0 - 0.45 * u(0.2, 3.2))
	dim(0.3 * fade(0.0, 0.3, 3.3, 3.8))
	fan(c, 420.0 * grow, Color(1.0, 0.85, 0.4, 0.22 * a), 12, -t * 0.4)
	ell(c, r + 16.0, r + 16.0, Color(0.16, 0.1, 0.22, a))
	ell(c, r + 10.0, r + 10.0, Color(1.0, 0.8, 0.25, a))
	var cols: Array = [Color("ff5a7a"), Color("ffd23f"), Color("5ad1ff"), Color("7be36a"), Color("c58bff"), Color("ff9a3c")]
	for i in 6:
		var a0 := ang + i * TAU / 6.0
		var pts := PackedVector2Array([c])
		for j in 9:
			pts.append(c + Vector2.from_angle(a0 + j * TAU / 48.0) * r)
		var col: Color = cols[i]
		if r > 6.0 and a > 0.02:
			draw_colored_polygon(pts, Color(col.r, col.g, col.b, a))
			draw_line(c, c + Vector2.from_angle(a0) * r, Color(0.16, 0.1, 0.22, a), 4.0)
			txt(str(i + 1), c + Vector2.from_angle(a0 + TAU / 12.0) * r * 0.68, 44, Color(1, 1, 1, a), a0 + TAU / 12.0 + PI * 0.5, grow)
	for i in 12:   # 邊上的燈泡
		var lit := int(t * 8.0 + i) % 2 == 0
		ell(c + Vector2.from_angle(i * TAU / 12.0) * (r + 10.0), 7.0, 7.0, Color(1.0, 1.0, 0.8 if lit else 0.3, a if lit else 0.5 * a))
	ell(c, 30.0 * grow, 30.0 * grow, Color(0.16, 0.1, 0.22, a))
	ell(c, 22.0 * grow, 22.0 * grow, Color(1.0, 0.85, 0.3, a))
	if a > 0.02:   # 指針：每過一格彈一下
		draw_set_transform(c + Vector2(0, -r - 18.0), -absf(sin(ang * 3.0)) * 0.35, Vector2.ONE)
		draw_colored_polygon(PackedVector2Array([Vector2(-18, -22), Vector2(18, -22), Vector2(0, 30)]), Color(0.95, 0.2, 0.25, a))
		draw_set_transform(Vector2.ZERO)
	if burst > 0.0:
		rng(c, r * 1.2 + 300.0 * eo(burst), Color(1, 1, 1, 1.0 - burst), 12.0)
		for i in 18:
			var col2: Color = cols[i % 6]
			box(c + Vector2.from_angle(i * TAU / 18.0) * (120.0 + 420.0 * eo(burst)), 22.0, 22.0, Color(col2.r, col2.g, col2.b, 1.0 - burst), burst * 9.0 + i)
	star(c + Vector2(-350.0, -30.0 + sin(t * 3.0) * 6.0), Z * 0.7 * grow)


## 豹子通殺：三顆大骰子從三個方向滾進來、在中間撞成一團；豹子從骰子中間撲出來，三道爪痕劃過對手那一排，再重重落地。
func _a_leopard() -> void:
	var c := mid
	dim(0.3 * fade(0.0, 0.3, 3.2, 3.8))
	var roll := u(0.2, 1.4)
	var fly := u(1.8, 2.6)
	for k in 3:
		var dirv := Vector2.from_angle(-PI * 0.5 + k * TAU / 3.0)
		var rest := c + dirv * 96.0 + Vector2(sin(t * 50.0 + k), cos(t * 43.0 + k)) * (4.0 if on(1.4, 1.8) else 0.0)
		var p := arc_at(c + dirv.rotated(0.5) * Vector2(820.0, 520.0), rest, eo(roll), 120.0)
		if fly > 0.0:
			p = rest + dirv * 700.0 * eo(fly) + Vector2(0, 300.0 * fly * fly)
		die(p, 92.0, (1.0 - roll) * 14.0 + fly * 10.0 + k, int(t * 14.0 + k * 2) % 6 + 1, 1.0 - fly)
	var clash := u(1.4, 1.9)
	if clash > 0.0 and clash < 1.0:
		fan(c, 340.0 * eo(clash), Color(1.0, 0.9, 0.5, 0.8 * (1.0 - clash)), 14, 0.2)
	if t >= 1.9:   # 三道爪痕
		var sa := 1.0 - u(2.5, 3.1)
		var sl := eo(u(1.9, 2.15))
		for k in 3:
			var a0 := Vector2(mid.x - 330.0 + k * 90.0, foe_y - 100.0)
			var b0 := a0 + Vector2(480.0, 200.0) * sl
			var n := Vector2(480.0, 200.0).normalized().orthogonal() * 11.0
			quad(a0, a0.lerp(b0, 0.5) - n, b0, a0.lerp(b0, 0.5) + n, Color(1.0, 0.25, 0.2, sa))
			quad(a0, a0.lerp(b0, 0.5) - n * 0.4, b0, a0.lerp(b0, 0.5) + n * 0.4, Color(1.0, 0.95, 0.85, sa))
	if t >= 1.8:
		shd(c + Vector2(0, 100), 90.0, 0.3)
		rng(c + Vector2(0, 90), 40.0 + 340.0 * eo(u(2.8, 3.4)), Color(1, 0.9, 0.6, fade(2.8, 2.82, 2.85, 3.4)), 10.0)
		star(Vector2(c.x, c.y - 90.0 * sin(u(1.8, 2.85) * PI)), Z * 1.2 * eb(u(1.8, 2.2)), -0.12 * (1.0 - u(2.6, 2.85)))


## 賭一把：一張綠色的賭桌從中間攤開，兩邊的籌碼越疊越高；領域的圖「啪」地蓋在桌上，一顆大骰子摔上來轉個不停。
func _a_gamble() -> void:
	var c := mid
	var a := 1.0 - u(3.5, 3.9)
	var w := 760.0 * eo(u(0.1, 0.8))
	dim(0.25 * fade(0.0, 0.3, 3.3, 3.8))
	box(c + Vector2(0, 8), w + 28.0, 268.0, Color(0.45, 0.28, 0.1, a))
	box(c + Vector2(0, 8), w + 14.0, 254.0, Color(1.0, 0.8, 0.3, a))
	box(c + Vector2(0, 8), w, 240.0, Color(0.08, 0.42, 0.26, a))
	if w > 300.0:
		draw_arc(c + Vector2(0, 8), 104.0, 0.0, TAU, 40, Color(1, 1, 1, 0.25 * a), 3.0)
		draw_line(c + Vector2(-w / 2 + 20.0, 8), c + Vector2(w / 2 - 20.0, 8), Color(1, 1, 1, 0.18 * a), 3.0)
	for sx in [-1.0, 1.0]:   # 兩邊的籌碼越疊越高
		for s in 3:
			var col: Color = [Color("e84a5f"), Color("3fa7ff"), Color("ffd23f")][s]
			for j in int(clampf((t - 0.9 - s * 0.12) * 14.0, 0.0, 6.0 + s * 2)):
				var at: Vector2 = c + Vector2(sx * (250.0 + s * 46.0), 96.0 - j * 9.0 - s * 14.0)
				ell(at + Vector2(0, 3), 22.0, 8.0, Color(0.1, 0.07, 0.14, a))
				ell(at, 22.0, 8.0, Color(col.r, col.g, col.b, a))
				ell(at, 14.0, 5.0, Color(1, 1, 1, 0.35 * a))
	var st := u(1.35, 1.6)
	rng(c + Vector2(-60, 0), 60.0 + 300.0 * eo(u(1.6, 2.2)), Color(1, 0.9, 0.5, fade(1.6, 1.62, 1.65, 2.2)), 10.0)
	star(c + Vector2(-60.0, 0), Z * lerpf(2.6, 1.0, eo(st)), 0.0, Vector2.ONE, st)
	if t >= 1.9:
		die(c + Vector2(190.0, lerpf(-420.0, 30.0, bn(u(1.9, 2.7)))), 78.0, t * 7.0, int(t * 12.0) % 6 + 1, a)


## 挖西廖添丁：四張懸賞海報「啪啪啪啪」貼滿牌桌；一道黑影來回閃過三次，每閃一次就有一張海報被劃成兩半掉下去，最後一張被釘上一張預告函。
func _a_wanted() -> void:
	var c := mid
	dim(0.35 * fade(0.0, 0.3, 3.3, 3.8))
	star(c + Vector2(0, -6.0 + sin(t * 3.0) * 5.0), Z * 0.9 * eb(u(0.0, 0.4)))
	var places: Array = [Vector2(-370, -50), Vector2(-200, 50), Vector2(200, -60), Vector2(370, 40)]
	var cuts: Array = [1.1, 1.6, 2.1, 99.0]
	for k in 4:
		var at: Vector2 = c + places[k]
		var slap := u(0.2 + k * 0.18, 0.36 + k * 0.18)
		if slap <= 0.0:
			continue
		var sc := lerpf(2.2, 1.0, eo(slap))
		var rot := (h(k, 1.0) - 0.5) * 0.5
		var ct: float = cuts[k]
		var fall := u(ct, ct + 0.7)
		var a := (1.0 - fall) * (1.0 - u(3.3, 3.7))
		for half in 2:   # 一張海報分左右兩半畫，被劃開之後各自掉下去
			var way := -1.0 if half == 0 else 1.0
			draw_set_transform(at + Vector2(way * 60.0 * fall, 260.0 * fall * fall), rot + way * 0.6 * fall, Vector2(sc, sc))
			var x0 := -56.0 if half == 0 else 0.0
			draw_rect(Rect2(x0, -74.0, 56.0, 148.0), Color(0.93, 0.86, 0.68, a))
			draw_rect(Rect2(x0, -74.0, 56.0, 26.0), Color(0.7, 0.16, 0.14, a))
			draw_rect(Rect2(x0 + (12.0 if half == 0 else 0.0), 46.0, 44.0, 7.0), Color(0.3, 0.22, 0.16, a))
			draw_rect(Rect2(x0 + (12.0 if half == 0 else 0.0), 58.0, 28.0, 7.0), Color(0.3, 0.22, 0.16, a))
			draw_set_transform(Vector2.ZERO)
		if fall <= 0.0:
			pc("c_hero_liao", at + Vector2(0, -2).rotated(rot), 84.0 * sc, rot, a, Vector2.ONE, Color(0.12, 0.08, 0.1))
	for k in 3:   # 黑影閃過
		var q := u(1.0 + k * 0.5, 1.25 + k * 0.5)
		var tgt: Vector2 = c + places[k]
		if q > 0.0 and q < 1.0:
			var dirv := Vector2(1.0 if k % 2 == 0 else -1.0, 0.25 * (k - 1))
			for j in 6:
				pc("c_hero_liao", tgt + dirv * (lerpf(-760.0, 760.0, q) - j * 46.0), 150.0, 0.0, 0.5 - j * 0.08, Vector2(dirv.x, 1.0), Color(0.05, 0.03, 0.1))
			draw_line(tgt - dirv * 420.0 * q, tgt + dirv * 420.0 * q, Color(1, 1, 1, 0.9), 5.0)
		var cut := u(1.1 + k * 0.5, 1.4 + k * 0.5)
		if cut > 0.0 and cut < 1.0:
			spark(tgt, 90.0 * (1.0 - cut), Color(1, 1, 1, 1.0 - cut))
	var pin := u(2.8, 2.95)
	if pin > 0.0:   # 預告函
		var at2: Vector2 = c + places[3] + Vector2(14, -14)
		cardlet(at2 + Vector2(300.0, -300.0) * (1.0 - eo(pin)), 34.0, 0.4 + (1.0 - pin) * 6.0, Color(0.14, 0.1, 0.22, 1.0 - u(3.3, 3.7)), "?")
		spark(at2, 70.0 * (1.0 - u(2.95, 3.3)), Color(1, 0.9, 0.5, fade(2.95, 2.96, 2.97, 3.3)))


## 傳說金漁網：一張金色的大網從自己的英雄那邊撒出來、罩住整個牌桌，網結閃閃發亮；六張牌從對手的手上被網住，跟著網子一起收回來。
func _a_goldnet() -> void:
	var c := mid
	var cast := eo(u(0.2, 1.2))
	var pull := ei(u(2.6, 3.4))
	var a := fade(0.2, 0.4, 3.3, 3.7)
	star(c + Vector2(0, sin(t * 3.0) * 5.0), Z * 0.9 * eb(u(0.0, 0.4)))
	var org := own_hero.lerp(c, cast).lerp(own_hero, pull)
	var r := 400.0 * cast * (1.0 - pull * 0.85)
	var gold := Color(1.0, 0.84, 0.3, a)
	draw_line(own_hero, org, Color(0.8, 0.6, 0.2, a), 4.0)
	for i in 16:
		draw_line(org, org + Vector2.from_angle(i * TAU / 16.0 + t * 0.15) * Vector2(r, r * 0.55), gold, 2.0)
	for j in 5:
		draw_set_transform(org, 0.0, Vector2(1.0, 0.55))
		draw_arc(Vector2.ZERO, maxf(r * (j + 1) / 5.0, 1.0), 0.0, TAU, 48, gold, 4.0 if j == 4 else 2.0)
		draw_set_transform(Vector2.ZERO)
	for i in 16:   # 網結上的亮點
		spark(org + Vector2.from_angle(i * TAU / 16.0 + t * 0.15) * Vector2(r, r * 0.55), 10.0 + 6.0 * sin(t * 7.0 + i), Color(1, 1, 0.8, a * u(1.1, 1.4)))
	for k in 6:   # 六張牌被網住、拖回來
		var s0 := 1.3 + k * 0.1
		if t < s0:
			continue
		var hold := c + Vector2((k - 2.5) * 84.0, up * 70.0 + sin(t * 5.0 + k) * 6.0)
		var pp := (foe_hand + Vector2((k - 2.5) * 70.0, 0)).lerp(hold, eo(u(s0, s0 + 0.7))).lerp(own_hand + Vector2((k - 2.5) * 40.0, 0), pull)
		cardlet(pp, 36.0, sin(t * 4.0 + k) * 0.25, Color(0.55, 0.3, 0.6, 1.0 - u(3.3, 3.5)), "?")


## 夜市怪盜：全場熄燈；月亮亮起來，只看得到他的黑影站在月亮前面；披風一甩掃過整個畫面，他才現出真面目，兩張預告函飛出去蓋成暗招。
func _a_phantom() -> void:
	var c := mid + Vector2(0, -6)
	dim(0.72 * fade(0.0, 0.25, 3.2, 3.8))
	var moon := fade(0.9, 1.1, 3.2, 3.7)
	ell(c + Vector2(0, -20), 180.0 * moon, 180.0 * moon, Color(1.0, 0.95, 0.7, 0.9 * moon))
	ell(c + Vector2(50, -60), 60.0 * moon, 60.0 * moon, Color(1.0, 0.99, 0.88, 0.5 * moon))
	var shown := u(1.5, 1.65)
	star(c, Z * 1.2, 0.0, Vector2.ONE, u(0.95, 1.05), Color(shown, shown, shown))
	var sw := u(1.2, 1.9)
	if sw > 0.0 and sw < 1.0:   # 披風
		var x := lerpf(-500.0, 1900.0, sw)
		quad(Vector2(x - 760.0, 760.0), Vector2(x - 220.0, -40.0), Vector2(x + 120.0, -40.0), Vector2(x + 40.0, 760.0), Color(0.1, 0.04, 0.16, 0.97))
		tri(Vector2(x - 760.0, 760.0), Vector2(x - 380.0, 200.0), Vector2(x - 560.0, 760.0), Color(0.7, 0.12, 0.2, 0.97))
	for i in 12:   # 玫瑰花瓣
		var q := fposmod(t * 0.5 + h(i, 1.0), 1.0)
		ell(Vector2(c.x - 360.0 + h(i, 2.0) * 720.0 + sin(t * 2.0 + i) * 30.0, c.y - 200.0 + q * 420.0), 9.0, 5.0, Color(0.9, 0.15, 0.25, (1.0 - q) * fade(1.6, 2.0, 3.2, 3.7)), t * 3.0 + i)
	for k in 2:   # 兩張預告函飛去蓋成暗招
		var q2 := u(2.5 + k * 0.3, 3.1 + k * 0.3)
		if q2 > 0.0 and q2 < 1.0:
			cardlet(arc_at(c + Vector2(40, -20), secret_at + Vector2(k * 34.0, 0), q2, 120.0), 34.0, q2 * 12.0, Color(0.5, 0.2, 0.6), "?")


## 廖添丁：一輪大月亮升起來，屋頂連成一片；他在月光下的屋頂上連跳三下、一路撒下銅板，最後翻個身落在月亮前面，三張暗招在他面前攤開。
func _a_liao() -> void:
	var c := mid + Vector2(0, -6)
	var a := fade(0.0, 0.4, 3.3, 3.8)
	dim(0.55 * a, Color(0.03, 0.04, 0.14))
	var mr := eo(u(0.0, 0.8))
	ell(c + Vector2(0, 60.0 - 90.0 * mr), 170.0, 170.0, Color(1.0, 0.93, 0.6, 0.95 * a))
	ell(c + Vector2(-50, 20.0 - 90.0 * mr), 40.0, 40.0, Color(0.95, 0.85, 0.5, 0.6 * a))
	var ry := c.y + 130.0
	for i in 9:   # 屋頂
		var x0 := 36.0 + i * 125.0
		var peak := Vector2(x0 + 75.0, ry - 30.0 - 40.0 * h(i, 1.0))
		tri(Vector2(x0, ry + 40.0), Vector2(x0 + 150.0, ry + 40.0), peak, Color(0.1, 0.1, 0.24, a))
		box(Vector2(x0 + 75.0, ry + 60.0), 150.0, 44.0, Color(0.1, 0.1, 0.24, a))
		draw_line(Vector2(x0, ry + 40.0), peak, Color(0.45, 0.48, 0.8, a), 3.0)
		draw_line(peak, Vector2(x0 + 150.0, ry + 40.0), Color(0.3, 0.32, 0.6, a), 3.0)
	var xs: Array = [-80.0, 230.0, 420.0, c.x]
	var p := Vector2(-200.0, ry - 100.0)
	var rot := 0.0
	for k in 3:
		var q := u(0.9 + k * 0.5, 1.3 + k * 0.5)
		if q <= 0.0:
			continue
		var x1: float = xs[k]
		var x2: float = xs[k + 1]
		p = Vector2(lerpf(x1, x2, q), ry - 100.0 - sin(q * PI) * (150.0 + k * 40.0))
		rot = q * TAU if (k == 2 and q < 1.0) else 0.0
		for j in 4:   # 撒下來的銅板
			var cq := u(0.9 + k * 0.5 + j * 0.06, 1.9 + k * 0.5 + j * 0.06)
			if cq > 0.0 and cq < 1.0:
				coin(Vector2(lerpf(x1, x2, 0.3 + j * 0.15), ry - 220.0 + 420.0 * cq * cq), 11.0, cq * 14.0 + j, 1.0 - cq)
	rng(p + Vector2(0, 90), 30.0 + 260.0 * eo(u(2.3, 2.9)), Color(1, 0.95, 0.7, fade(2.3, 2.32, 2.35, 2.9)), 8.0)
	var lit := u(2.3, 2.6)
	star(p, Z * 1.1, rot, Vector2.ONE, 1.0, Color(lerpf(0.45, 1.0, lit), lerpf(0.5, 1.0, lit), lerpf(0.85, 1.0, lit)))
	for k in 3:   # 三選一
		var s0 := 2.7 + k * 0.12
		if t >= s0:
			cardlet(p + Vector2((k - 1) * 130.0 * eb(u(s0, s0 + 0.3)), 120.0 + absf(k - 1.0) * 14.0), 44.0, (k - 1) * 0.25, Color(0.5, 0.2, 0.6, 1.0 - u(3.4, 3.7)), "?")


## 夜市樁腳俠：一串鞭炮從上面垂下來，由下往上一顆一顆炸開；他從硝煙和紅紙屑裡走出來，身邊三張蓋著的暗招一張一張自己翻開。
func _a_rigger() -> void:
	var c := mid + Vector2(0, 6)
	var n := 12
	if t < 0.3 + n * 0.13:
		draw_line(Vector2(c.x, -10.0), Vector2(c.x, 20.0 + (n - 1) * 30.0 * (1.0 - u(0.3, 0.3 + n * 0.13))), Color(0.6, 0.5, 0.3), 3.0)
	for i in n:
		var at := Vector2(c.x + sin(i * 1.3) * 16.0, 20.0 + i * 30.0)
		var boom_t := 0.3 + (n - 1 - i) * 0.13
		if t < boom_t:
			box(at, 16.0, 30.0, Color(0.85, 0.12, 0.12), 0.5 if i % 2 == 0 else -0.5)
			box(at, 16.0, 6.0, Color(1.0, 0.8, 0.25), 0.5 if i % 2 == 0 else -0.5)
			continue
		var q := u(boom_t, boom_t + 0.4)
		if q < 1.0:
			spark(at, 70.0 * (1.0 - q) + 10.0, Color(1.0, 0.95, 0.6, 1.0 - q))
			for j in 6:
				box(at + Vector2.from_angle(j * TAU / 6.0 + i) * 90.0 * eo(q), 8.0, 8.0, Color(0.9, 0.15, 0.15, 1.0 - q), q * 9.0)
		puff(at + Vector2(sin(i * 2.0) * 30.0, -20.0 * u(boom_t, boom_t + 2.0)), 40.0 + 50.0 * u(boom_t, boom_t + 1.2), 0.45 * (1.0 - u(boom_t + 0.6, boom_t + 1.8)), Color(0.9, 0.88, 0.85))
	for i in 40:   # 紅紙屑
		var q2 := fposmod(t * (0.4 + 0.3 * h(i, 1.0)) + h(i, 2.0), 1.0)
		box(Vector2(c.x - 300.0 + h(i, 3.0) * 600.0 + sin(t * 3.0 + i) * 20.0, -20.0 + q2 * 560.0), 8.0, 12.0 * absf(cos(t * 5.0 + i)) + 2.0, Color(0.9, 0.15, 0.15, fade(0.5, 1.0, 2.6, 3.4)), t * 2.0 + i)
	var ent := eo(u(1.3, 2.0))
	shd(c + Vector2(0, 100), 84.0 * ent, 0.3)
	star(c + Vector2(0, 30.0 * (1.0 - ent)), Z * 1.1 * lerpf(0.85, 1.0, ent), 0.0, Vector2.ONE, ent)
	for k in 3:   # 三張蓋著的暗招一張一張自己翻開
		var at2 := c + Vector2((k - 1) * 220.0, 40.0 - (1.0 - absf(k - 1.0)) * 200.0 + sin(t * 4.0 + k) * 5.0)
		var pop := eb(u(1.9 + k * 0.1, 2.2 + k * 0.1))
		var fl := u(2.3 + k * 0.3, 2.6 + k * 0.3)
		if pop > 0.0:
			var ca := 1.0 - u(3.3, 3.6)
			cardlet(at2, 50.0 * pop, (k - 1) * 0.15, Color(0.5, 0.2, 0.6, ca) if fl < 0.5 else Color(1.0, 0.75, 0.25, ca), "?" if fl < 0.5 else "!", cos(fl * PI))
			if fl > 0.5 and fl < 1.0:
				rng(at2, 30.0 + 80.0 * (fl - 0.5) * 2.0, Color(1, 0.95, 0.6, 1.0 - (fl - 0.5) * 2.0), 6.0)


## 怪盜雞排：倒吊著順著一條繩子從上面滑下來，翻個身落地；手上「唰」地攤開一把牌，一張一張像飛鏢射向敵人（這場翻開過幾個暗招就射幾張）。
func _a_cutlet() -> void:
	var c := mid + Vector2(0, 6)
	dim(0.3 * fade(0.0, 0.3, 3.2, 3.8))
	var down := eo(u(0.2, 1.3))
	var flipq := u(1.3, 1.55)
	var hang := Vector2(c.x, lerpf(-180.0, c.y - 50.0, down) + sin(t * 3.0) * 6.0 * (1.0 - flipq))
	draw_line(Vector2(c.x, -20.0), hang, Color(0.75, 0.68, 0.5, 1.0 - u(1.5, 1.9)), 5.0)
	var p := Vector2(c.x, lerpf(hang.y + 90.0, c.y, flipq))
	shd(c + Vector2(0, 100), 84.0 * down, 0.3)
	rng(c + Vector2(0, 90), 30.0 + 240.0 * eo(u(1.5, 2.0)), Color(1, 1, 1, fade(1.5, 1.52, 1.55, 2.0)), 7.0)
	star(p, Z * 1.1, PI * (1.0 - eo(flipq)) + sin(t * 2.0) * 0.08 * (1.0 - flipq))
	var n := clampi(int(num.get("flips", 5)), 4, 8)
	var targets: Array = spots(foes, foe_y).duplicate()
	targets.append(foe_hero)
	for k in n:
		var s0 := 1.9 + k * (0.9 / n)
		var lean := (k - (n - 1) / 2.0) * 0.26
		var held := p + Vector2.from_angle(-PI * 0.5 + lean) * 140.0 * eb(u(1.55, 1.85)) * Vector2(1.0, -up)
		var f: Vector2 = targets[k % targets.size()]
		var q := u(s0, s0 + 0.3)
		if t >= 1.55 and q < 1.0:
			if q > 0.0:
				draw_line(held.lerp(f, ei(q) * 0.6), held.lerp(f, ei(q)), Color(1, 1, 1, 0.6), 3.0)
			cardlet(held.lerp(f, ei(q)), 30.0, lean + q * 14.0, Color(0.96, 0.9, 0.78), "")
		var hit := u(s0 + 0.3, s0 + 0.65)
		if hit > 0.0 and hit < 1.0:
			rng(f, 14.0 + 60.0 * hit, Color(1.0, 0.85, 0.4, 1.0 - hit), 7.0)
			spark(f, 50.0 * (1.0 - hit), Color(1, 1, 1, 1.0 - hit))


## 豆豆先生：從天上轉著掉下來、「啪」地整個扁掉，彈兩下滑到聚光燈下；左看右看沒人注意，伸手從對手的手牌摸走一張。
func _a_bean() -> void:
	var c := mid + Vector2(0, 6)
	var g := c.y + 10.0
	var a := fade(0.0, 0.3, 3.3, 3.8)
	ell(Vector2(c.x, g + 92.0), 210.0 * a, 46.0 * a, Color(1.0, 0.98, 0.8, 0.22 * a))
	beam(Vector2(c.x + 260.0, -20.0), Vector2(c.x, g + 92.0), 12.0, 190.0, Color(1.0, 0.98, 0.8, 0.12 * a))
	var p := Vector2(c.x - 140.0, g)
	var rot := 0.0
	var sq := Vector2.ONE
	if t < 0.9:   # 從天上轉著掉下來
		p.y = lerpf(-200.0, g, ei(u(0.2, 0.9)))
		rot = t * 12.0
	elif t < 1.2:   # 啪，整個扁掉
		var q1 := u(0.9, 1.2)
		sq = Vector2(1.0 + 0.6 * (1.0 - q1), 1.0 - 0.55 * (1.0 - q1))
		p.y = g + 50.0 * (1.0 - q1)
	elif t < 2.0:   # 彈兩下，一邊彈一邊滑到中間
		var q2 := u(1.2, 2.0)
		p = Vector2(lerpf(c.x - 140.0, c.x, q2), g - absf(sin(q2 * PI * 2.0)) * (120.0 - 60.0 * q2))
		sq = Vector2(1.0 - 0.14 * cos(q2 * PI * 4.0), 1.0 + 0.14 * cos(q2 * PI * 4.0))
	else:
		p = Vector2(c.x, g)
		if t < 2.6:   # 左看右看
			sq = Vector2(-1.0 if int((t - 2.0) * 5.0) % 2 == 0 else 1.0, 1.0)
		elif t < 3.2:   # 伸手
			sq = Vector2(1.0 + 0.1 * sin(u(2.6, 3.2) * PI), 1.0 - 0.1 * sin(u(2.6, 3.2) * PI))
	if on(0.9, 1.5):
		for i in 6:
			puff(Vector2(c.x - 140.0 + (i - 2.5) * 50.0 * u(0.9, 1.5), g + 96.0), 22.0, 0.5 * (1.0 - u(0.9, 1.5)))
		rng(Vector2(c.x - 140.0, g + 90.0), 30.0 + 260.0 * eo(u(0.9, 1.5)), Color(1, 1, 1, 1.0 - u(0.9, 1.5)), 8.0)
	shd(Vector2(p.x, g + 96.0), 84.0, 0.3 * a)
	star(p, Z * 1.1, rot, sq)
	var steal := u(2.6, 3.1)
	if steal > 0.0:   # 從對手手上摸一張牌
		var from := foe_hand + Vector2(-40.0, 0)
		var hold := p + Vector2(120.0, -100.0)
		var pp := arc_at(from, hold, eo(steal), 60.0)
		if steal < 1.0:
			for j in 8:
				ell(from.lerp(pp, j / 8.0), 4.0, 4.0, Color(1, 1, 1, 0.5))
		cardlet(pp, 40.0, sin(t * 6.0) * 0.15, Color(0.55, 0.3, 0.6, 1.0 - u(3.4, 3.65)), "?")
		spark(hold + Vector2(34, -44), 34.0 * fade(3.1, 3.2, 3.3, 3.6), Color(1, 1, 0.7, fade(3.1, 3.2, 3.3, 3.6)))


## 千歲宴總舖師：紅桌巾的大圓桌從桌面升起來，總舖師落在桌子後面；轉盤一圈一圈轉，四道招牌菜一道一道端上桌，
## 最後一起飛到場上他旁邊的位置（跟登場效果召喚的四個手下對得上）。
func _a_banquet() -> void:
	var g := Vector2(mid.x, mid.y + 104.0)
	var a := fade(0.0, 0.45, 3.35, 3.8)
	var rise := eo(u(0.0, 0.5))
	glow(g + Vector2(0, -50), 430.0, Color(1.0, 0.5, 0.18, 0.2 * a))
	for i in 5:   # 後面一排紅燈籠
		var lx := mid.x + (i - 2) * 150.0
		var ly := mid.y - 150.0 + 10.0 * sin(t * 2.0 + i)
		draw_line(Vector2(lx, ly - 60.0), Vector2(lx, ly - 22.0), Color(0.25, 0.1, 0.08, a), 3.0)
		ell(Vector2(lx, ly), 22.0, 26.0, Color(0.86, 0.14, 0.14, a))
		ell(Vector2(lx, ly), 9.0, 26.0, Color(1.0, 0.45, 0.25, 0.8 * a))
		box(Vector2(lx, ly - 24.0), 22.0, 6.0, Color(1.0, 0.82, 0.3, a))
		box(Vector2(lx, ly + 24.0), 22.0, 6.0, Color(1.0, 0.82, 0.3, a))
	# 總舖師：從上面落到桌子後面，每上一道菜就點一下頭
	var drop := bn(u(0.05, 0.6))
	var nod := 0.0
	for k in 4:
		nod = maxf(nod, sin(u(0.75 + k * 0.5, 1.05 + k * 0.5) * PI))
	var cheer := sin(u(2.7, 3.2) * PI)
	shd(g + Vector2(0, 30), 100.0 * drop, 0.3 * a)
	star(Vector2(g.x, lerpf(-170.0, g.y - 104.0, drop) + nod * 10.0 - cheer * 34.0), Z * (1.0 + 0.05 * nod + 0.1 * cheer), sin(t * 3.0) * 0.03)
	# 圓桌：紅桌巾、白桌面、中間的轉盤
	var top := g + Vector2(0, 44.0 + (1.0 - rise) * 300.0)
	if a > 0.02:
		ell(top + Vector2(0, 40), 336.0, 98.0, Color(0.5, 0.07, 0.1, a))
		ell(top + Vector2(0, 8), 336.0, 98.0, Color(0.86, 0.16, 0.16, a))
		for i in 14:   # 桌巾的金色流蘇
			var fa := PI * (i + 0.5) / 14.0
			ell(top + Vector2(cos(fa) * 330.0, 16.0 + sin(fa) * 96.0), 7.0, 7.0, Color(1.0, 0.84, 0.3, a))
		ell(top, 310.0, 86.0, Color(0.98, 0.95, 0.88, a))
		ell(top + Vector2(0, -4), 208.0, 56.0, Color(0.86, 0.68, 0.36, a))
		ell(top + Vector2(0, -9), 200.0, 52.0, Color(1.0, 0.9, 0.62, a))
		for i in 8:   # 轉盤上的花紋，看得出來在轉
			var sa := t * 1.6 + i * TAU / 8.0
			ell(top + Vector2(cos(sa) * 176.0, -9.0 + sin(sa) * 45.0), 7.0, 4.0, Color(0.86, 0.68, 0.36, a))
	# 四道菜：先在轉盤上轉，再飛到場上
	var dishes := ["oyster", "egg", "stinky", "eggcake"]
	for step in 2:   # 轉到後面的先畫，才不會蓋住前面的
		for k in 4:
			var born := 0.8 + k * 0.5
			var pop := eb(u(born, born + 0.3))
			var ang := t * 1.6 + k * TAU / 4.0
			if u(born, born + 0.3) <= 0.0 or (sin(ang) < 0.0) != (step == 0):
				continue
			var at_table := top + Vector2(cos(ang) * 150.0, -44.0 + sin(ang) * 38.0)
			var fly := u(2.95 + k * 0.07, 3.45 + k * 0.07)
			var dx := (k + 1) * 114.0
			var dest := Vector2(goal.x + dx if goal.x + dx < 1050.0 else goal.x - (k + 1) * 114.0, goal.y)
			var p := at_table if fly <= 0.0 else arc_at(at_table, dest, eo(fly), 170.0)
			var sz := 84.0 * pop * (1.0 + 0.12 * sin(ang))
			var da := a if fly <= 0.0 else 1.0 - u(dur - 0.22, dur)
			ell(p + Vector2(0, sz * 0.36), sz * 0.6, sz * 0.17, Color(1, 1, 1, 0.92 * da))
			ell(p + Vector2(0, sz * 0.36), sz * 0.46, sz * 0.12, Color(0.86, 0.9, 0.96, 0.92 * da))
			pc(dishes[k], p, sz, 0.0, da)
			if on(born, born + 0.35):
				rng(p, 20.0 + 70.0 * u(born, born + 0.35), Color(1.0, 0.92, 0.6, 1.0 - u(born, born + 0.35)), 5.0)
	for i in 7:   # 熱氣
		var q := fposmod(t * 0.6 + h(i, 1.0), 1.0)
		puff(top + Vector2((h(i, 2.0) - 0.5) * 380.0, -70.0 - q * 170.0), 18.0 + 26.0 * q, 0.26 * (1.0 - q) * a * rise)
	for i in 12:   # 上完四道菜：金光一閃
		var q2 := u(2.7, 3.3)
		if q2 > 0.0 and q2 < 1.0:
			spark(g + Vector2(0, -120) + Vector2.from_angle(h(i, 3.0) * TAU) * (90.0 + 260.0 * eo(q2) * (0.5 + h(i, 4.0))), 18.0 * (1.0 - q2), Color(1.0, 0.9, 0.5, 1.0 - q2))


## 老蛇王：紅牌樓從地上升起來、燈籠亮了，老蛇王從牌樓下走出來；兩條小青蛇從柱子後面游出來，繞著他轉幾圈，
## 留下一圈一圈的綠光，最後游到場上他兩邊的位置（跟登場效果召喚的兩條小青蛇對得上）。
func _a_snake() -> void:
	var g := Vector2(mid.x, mid.y + 96.0)
	var a := fade(0.0, 0.4, 3.3, 3.8)
	var rise := eo(u(0.0, 0.55))
	dim(0.3 * a, Color(0.02, 0.08, 0.05))
	glow(g + Vector2(0, -70), 400.0, Color(0.3, 0.9, 0.45, 0.14 * a))
	# 牌樓：兩根紅柱子、兩層屋頂、金色的匾
	var base := g.y + 70.0
	var topy := base - 330.0 * rise
	if a > 0.02:
		for sx in [-1.0, 1.0]:
			var px: float = g.x + sx * 250.0
			draw_rect(Rect2(px - 22.0, topy + 70.0, 44.0, base - topy - 70.0), Color(0.72, 0.1, 0.1, a))
			draw_rect(Rect2(px - 22.0, topy + 70.0, 12.0, base - topy - 70.0), Color(0.9, 0.22, 0.18, a))
			draw_rect(Rect2(px - 30.0, base - 20.0, 60.0, 20.0), Color(0.4, 0.38, 0.42, a))
			quad(Vector2(px - 76.0, topy + 74.0), Vector2(px + 76.0, topy + 74.0), Vector2(px + 54.0, topy + 44.0), Vector2(px - 54.0, topy + 44.0), Color(0.12, 0.5, 0.32, a))
			tri(Vector2(px + sx * 76.0, topy + 74.0), Vector2(px + sx * 54.0, topy + 56.0), Vector2(px + sx * 104.0, topy + 38.0), Color(0.12, 0.5, 0.32, a))
			draw_rect(Rect2(px - 60.0, topy + 70.0, 120.0, 7.0), Color(1.0, 0.8, 0.3, a))
		draw_rect(Rect2(g.x - 250.0, topy + 96.0, 500.0, 26.0), Color(0.72, 0.1, 0.1, a))
		draw_rect(Rect2(g.x - 250.0, topy + 96.0, 500.0, 6.0), Color(1.0, 0.8, 0.3, a))
		quad(Vector2(g.x - 180.0, topy + 44.0), Vector2(g.x + 180.0, topy + 44.0), Vector2(g.x + 140.0, topy - 6.0), Vector2(g.x - 140.0, topy - 6.0), Color(0.12, 0.5, 0.32, a))
		for sx2 in [-1.0, 1.0]:
			tri(Vector2(g.x + sx2 * 180.0, topy + 44.0), Vector2(g.x + sx2 * 150.0, topy + 12.0), Vector2(g.x + sx2 * 222.0, topy - 14.0), Color(0.12, 0.5, 0.32, a))
		draw_rect(Rect2(g.x - 176.0, topy + 40.0, 352.0, 8.0), Color(1.0, 0.8, 0.3, a))
		box(Vector2(g.x, topy + 70.0), 150.0, 40.0, Color(0.2, 0.08, 0.06, a))
		box(Vector2(g.x, topy + 70.0), 138.0, 28.0, Color(1.0, 0.82, 0.35, a))
		for sx3 in [-1.0, 1.0]:   # 燈籠
			var lp := Vector2(g.x + sx3 * 150.0, topy + 150.0 + 6.0 * sin(t * 2.4 + sx3))
			draw_line(Vector2(lp.x, topy + 122.0), lp + Vector2(0, -24.0), Color(0.25, 0.1, 0.08, a), 3.0)
			glow(lp, 70.0, Color(1.0, 0.5, 0.2, 0.3 * a * u(0.5, 0.9)))
			ell(lp, 24.0, 28.0, Color(0.9, 0.16, 0.14, a))
			ell(lp, 10.0, 28.0, Color(1.0, 0.5, 0.28, 0.8 * a))
			box(lp + Vector2(0, -27.0), 24.0, 6.0, Color(1.0, 0.82, 0.3, a))
			box(lp + Vector2(0, 27.0), 24.0, 6.0, Color(1.0, 0.82, 0.3, a))
	# 老蛇王：從牌樓下走出來，蛇繞到身邊時抬一下手
	var walk := eo(u(0.35, 1.1))
	var hail := sin(u(2.55, 3.05) * PI)
	shd(g + Vector2(0, 62), 96.0 * walk, 0.32 * a)
	star(Vector2(g.x, g.y - 60.0 - (1.0 - walk) * 46.0 + 5.0 * sin(t * 9.0) * (1.0 - walk) - hail * 22.0), Z * lerpf(0.62, 1.0, walk) * (1.0 + 0.07 * hail), sin(t * 2.6) * 0.03, Vector2.ONE, u(0.3, 0.6))
	# 兩條小青蛇：從柱子後面出來，繞著老蛇王轉，再游到場上
	for k in 2:
		var sx4 := -1.0 if k == 0 else 1.0
		var born := 0.7 + k * 0.15
		var q := u(born, 2.9)
		if q <= 0.0:
			continue
		var from := Vector2(g.x + sx4 * 250.0, base - 30.0)
		var dest := Vector2(goal.x + sx4 * 114.0, goal.y)
		var out := u(2.9 + k * 0.1, 3.4 + k * 0.1)
		for seg in 12:   # 尾巴的綠光：沿著剛剛游過的路
			var back := q - seg * 0.022
			if back <= 0.0 or out > 0.0:
				continue
			var ang0 := sx4 * (PI * 0.5 - eo(back) * TAU * 1.6)
			var r0 := lerpf(250.0, 150.0, eo(minf(back * 2.0, 1.0)))
			var p0 := g + Vector2(sin(ang0) * r0, -40.0 + cos(ang0) * r0 * 0.36 + 10.0 * sin(back * 40.0))
			if back < 0.12:
				p0 = from.lerp(p0, back / 0.12)
			ell(p0, 13.0 - seg * 0.8, 13.0 - seg * 0.8, Color(0.3, 0.95, 0.45, 0.4 * (1.0 - seg / 12.0) * a))
		var ang := sx4 * (PI * 0.5 - eo(q) * TAU * 1.6)
		var r := lerpf(250.0, 150.0, eo(minf(q * 2.0, 1.0)))
		var p := g + Vector2(sin(ang) * r, -40.0 + cos(ang) * r * 0.36 + 10.0 * sin(q * 40.0))
		if q < 0.12:
			p = from.lerp(p, q / 0.12)
		var front := cos(ang) > 0.0
		var sz := 78.0 * eb(u(born, born + 0.25)) * (1.08 if front else 0.86)
		if out > 0.0:
			p = arc_at(p, dest, eo(out), 110.0)
			sz = lerpf(sz, 84.0, out)
		var facing := Vector2(-1.0 if sin(ang) * sx4 > 0.0 and out <= 0.0 else 1.0, 1.0)
		pc("bk_viper", p, sz, 0.12 * sin(t * 12.0 + k), (a if out <= 0.0 else 1.0 - u(dur - 0.22, dur)) * (1.0 if front or out > 0.0 else 0.75), facing)
		if out > 0.0 and out < 1.0:
			rng(dest, 14.0 + 50.0 * out, Color(0.4, 1.0, 0.55, (1.0 - out) * 0.8), 5.0)
	for i in 10:   # 抬手的時候：綠色的星光
		var q2 := u(2.55, 3.2)
		if q2 > 0.0 and q2 < 1.0:
			spark(g + Vector2(0, -100) + Vector2.from_angle(h(i, 5.0) * TAU) * (80.0 + 240.0 * eo(q2) * (0.5 + h(i, 6.0))), 16.0 * (1.0 - q2), Color(0.6, 1.0, 0.6, 1.0 - q2))


## 老機長：桌面亮起兩排跑道燈，老機長踩著一架大紙飛機從左上方滑下來、落地；三架紙飛機排成一隊從他背後飛出來，
## 在場上繞一個大圈、拖著白色的尾巴，最後降落在他旁邊的位置（跟登場效果召喚的三架紙飛機對得上）。
func _a_airshow() -> void:
	var g := Vector2(mid.x, mid.y + 70.0)
	var a := fade(0.0, 0.4, 3.35, 3.8)
	dim(0.34 * a, Color(0.02, 0.05, 0.12))
	# 跑道：兩排往遠處收的燈，一顆一顆亮過去
	for i in 9:
		var q0 := i / 8.0
		var yy := lerpf(g.y + 150.0, g.y - 170.0, q0)
		var half := lerpf(330.0, 120.0, q0)
		var lit := 0.35 + 0.65 * maxf(0.0, sin(t * 7.0 - i * 0.8))
		for sx in [-1.0, 1.0]:
			glow(Vector2(g.x + sx * half, yy), lerpf(26.0, 12.0, q0), Color(1.0, 0.85, 0.4, 0.5 * lit * a * u(0.0 + i * 0.03, 0.3 + i * 0.03)))
			ell(Vector2(g.x + sx * half, yy), lerpf(7.0, 3.5, q0), lerpf(7.0, 3.5, q0), Color(1.0, 0.95, 0.7, lit * a))
	for i in 5:   # 跑道中線
		var q1 := i / 4.0
		box(Vector2(g.x, lerpf(g.y + 140.0, g.y - 150.0, q1)), lerpf(12.0, 5.0, q1), lerpf(34.0, 14.0, q1), Color(1, 1, 1, 0.3 * a))
	for i in 5:   # 飄過去的雲
		var cx := fposmod(h(i, 1.0) * 1500.0 - t * (50.0 + 40.0 * h(i, 2.0)), 1500.0) - 110.0
		puff(Vector2(cx, 90.0 + 70.0 * h(i, 3.0)), 34.0 + 22.0 * h(i, 4.0), 0.2 * a)
	# 老機長：踩著大紙飛機滑下來，落地彈一下
	var land := u(0.1, 0.9)
	var from := Vector2(g.x - 560.0, -120.0)
	var p := from.lerp(g + Vector2(0, -40.0), eo(land)) + Vector2(0, -80.0 * sin(land * PI))
	if land >= 1.0:
		p = g + Vector2(0, -40.0 - 14.0 * absf(sin(u(0.9, 1.3) * PI * 2.0)) * (1.0 - u(0.9, 1.3)))
	var tilt := lerpf(0.5, 0.0, eo(land))
	for i in 8:   # 滑下來的白色尾巴
		var back := land - i * 0.03
		if back > 0.0 and land < 1.0:
			var bp := from.lerp(g + Vector2(0, -40.0), eo(back)) + Vector2(0, -80.0 * sin(back * PI))
			ell(bp + Vector2(0, 70.0), 16.0 - i * 1.6, 6.0, Color(1, 1, 1, 0.4 * (1.0 - i / 8.0)))
	var ride := 1.0 - u(0.9, 1.25)
	if ride > 0.0:   # 腳下的大紙飛機，落地後往前滑走、淡掉
		pc("nj_plane", p + Vector2(40.0 * u(0.9, 1.25) * 6.0, 84.0), 150.0, tilt * 0.6, ride * u(0.05, 0.2))
	shd(g + Vector2(0, 62), 96.0 * eo(land), 0.3 * a)
	var salute := sin(u(2.5, 3.0) * PI)
	star(p + Vector2(0, -salute * 18.0), Z * (1.0 + 0.06 * salute), tilt + sin(t * 2.4) * 0.025 * u(1.0, 1.4))
	if on(0.9, 1.5):
		rng(g + Vector2(0, 50), 40.0 + 260.0 * eo(u(0.9, 1.5)), Color(1, 1, 1, 0.7 * (1.0 - u(0.9, 1.5))), 6.0)
		for i in 8:
			puff(g + Vector2((h(i, 5.0) - 0.5) * 300.0 * eo(u(0.9, 1.5)), 58.0 - 20.0 * u(0.9, 1.5)), 20.0 + 14.0 * h(i, 6.0), 0.5 * (1.0 - u(0.9, 1.5)))
	# 三架紙飛機：排成一隊繞一個大圈，再降落到旁邊的位置
	for k in 3:
		var born := 1.3 + k * 0.2
		var q := u(born, 3.0 + k * 0.08)
		if q <= 0.0:
			continue
		var out := u(3.0 + k * 0.08, 3.5 + k * 0.08)
		var dx := (k + 1) * 114.0 * (1.0 if k != 1 else -1.0)
		if k == 2:
			dx = 228.0
		var dest := Vector2(clampf(goal.x + dx, 260.0, 940.0), goal.y)
		var ang := -PI * 0.5 + eo(q) * TAU * 1.25
		var pp := Vector2(mid.x, mid.y - 6.0) + Vector2(cos(ang) * 400.0, sin(ang) * 150.0)
		if q < 0.15:
			pp = (g + Vector2(0, -60.0)).lerp(pp, q / 0.15)
		for seg in 10:   # 白色的尾巴
			var bq := q - seg * 0.018
			if bq <= 0.02 or out > 0.0:
				continue
			var ba := -PI * 0.5 + eo(bq) * TAU * 1.25
			var bp2 := Vector2(mid.x, mid.y - 6.0) + Vector2(cos(ba) * 400.0, sin(ba) * 150.0)
			if bq < 0.15:
				bp2 = (g + Vector2(0, -60.0)).lerp(bp2, bq / 0.15)
			ell(bp2, 9.0 - seg * 0.7, 9.0 - seg * 0.7, Color(1, 1, 1, 0.42 * (1.0 - seg / 10.0) * a))
		var heading := -1.0 if sin(ang) > 0.0 else 1.0   # 圖是往右上飛的：繞到下半圈往左飛時翻過來
		var sz := 80.0 * eb(u(born, born + 0.22)) * (1.0 + 0.22 * sin(ang))
		var rot := 0.25 * cos(ang) * heading
		if out > 0.0:
			pp = arc_at(pp, dest, eo(out), 90.0)
			sz = lerpf(sz, 84.0, out)
			rot *= 1.0 - out
			heading = lerpf(heading, 1.0, out)
		pc("nj_plane", pp, sz, rot, a if out <= 0.0 else 1.0 - u(dur - 0.22, dur), Vector2(1.0 if heading >= 0.0 else -1.0, 1.0))
		if out > 0.0 and out < 1.0:
			rng(dest, 14.0 + 46.0 * out, Color(1, 1, 1, (1.0 - out) * 0.8), 5.0)
	for i in 10:   # 敬禮的時候：一圈星光
		var q2 := u(2.5, 3.15)
		if q2 > 0.0 and q2 < 1.0:
			spark(g + Vector2(0, -90) + Vector2.from_angle(h(i, 7.0) * TAU) * (80.0 + 250.0 * eo(q2) * (0.5 + h(i, 8.0))), 16.0 * (1.0 - q2), Color(0.8, 0.95, 1.0, 1.0 - q2))


## 萬年社長：桌面變成黑板的墨綠色，考卷從上面一張一張飄下來；一張書桌推上來，社長從疊得高高的考卷後面站起來，
## 用紅筆畫一個大圈、打出一百分；兩位社員從左右兩邊翻著跟斗進場，落在他旁邊的位置（跟登場效果召喚的兩位社員對得上），
## 最後兩張考卷飛進手牌（抽 2 張牌）。
func _a_exam() -> void:
	var g := Vector2(mid.x, mid.y + 70.0)
	var a := fade(0.0, 0.4, 3.35, 3.8)
	var red := Color(0.95, 0.16, 0.2)
	dim(0.42 * a, Color(0.03, 0.13, 0.1))
	for i in 7:   # 黑板上淡淡的粉筆橫線
		box(Vector2(640.0, 60.0 + i * 100.0), 1280.0, 2.0, Color(1, 1, 1, 0.05 * a))
	for i in 16:   # 飄下來的考卷
		var yy := fposmod(h(i, 2.0) * 800.0 + t * (90.0 + 80.0 * h(i, 1.0)), 800.0) - 40.0
		var xx := 60.0 + h(i, 3.0) * 1160.0 + sin(t * 2.0 + i) * 26.0
		var rr := sin(t * 1.6 + i * 1.3) * 0.5
		box(Vector2(xx, yy), 26.0, 34.0, Color(1, 1, 0.94, 0.42 * a), rr)
		box(Vector2(xx, yy), 14.0, 3.0, Color(red, 0.5 * a), rr)
	# 社長：從書桌後面站起來，畫圈的時候點一下頭
	var rise := u(0.55, 1.0)
	var nod := sin(u(1.25, 1.6) * PI)
	if rise > 0.0:
		star(g + Vector2(0, lerpf(170.0, -34.0, eb(rise)) + nod * 10.0), Z, sin(t * 2.2) * 0.02 * u(1.0, 1.4))
	# 書桌和一疊越堆越高的考卷（畫在社長前面）
	var dy := lerpf(280.0, 0.0, eo(u(0.1, 0.5)))
	box(g + Vector2(0, 98.0 + dy), 340.0, 28.0, Color(0.45, 0.28, 0.14, a))
	box(g + Vector2(0, 84.0 + dy), 360.0, 10.0, Color(0.66, 0.44, 0.22, a))
	for sx in [-1.0, 1.0]:
		box(g + Vector2(sx * 146.0, 134.0 + dy), 16.0, 48.0, Color(0.36, 0.22, 0.1, a))
	for i in int(12.0 * u(0.2, 0.9)):
		box(g + Vector2(-122.0 + sin(i * 2.1) * 4.0, 76.0 - i * 6.0 + dy), 62.0, 5.0, Color(1, 1, 0.94 - 0.05 * (i % 2), a))
	if on(1.0, 1.5):
		for i in 6:
			puff(g + Vector2((h(i, 5.0) - 0.5) * 320.0, 80.0 - 30.0 * u(1.0, 1.5)), 18.0 + 12.0 * h(i, 6.0), 0.45 * (1.0 - u(1.0, 1.5)))
	# 紅筆畫圈、一百分、底下兩條線
	var c := g + Vector2(214.0, -124.0)
	var mark := u(1.25, 1.65)
	if mark > 0.0:
		for i in int(30.0 * eo(mark)):
			var ang := -PI * 0.6 + i / 30.0 * TAU * 1.08
			ell(c + Vector2(cos(ang) * 96.0, sin(ang) * 62.0), 5.0, 5.0, Color(red, a))
		txt("100", c, 64, Color(red, a * u(1.55, 1.7)), -0.12, eb(u(1.55, 1.9)), Color(1, 1, 0.94))
		for k in 2:
			var w := 120.0 * eo(u(1.85 + k * 0.08, 2.05 + k * 0.08))
			if w > 1.0:
				box(c + Vector2(4.0, 50.0 + k * 9.0), w, 4.0, Color(red, a), -0.12)
		var q3 := u(1.62, 2.2)
		if q3 > 0.0 and q3 < 1.0:
			for i in 10:
				spark(c + Vector2.from_angle(h(i, 7.0) * TAU) * (70.0 + 190.0 * eo(q3) * (0.5 + h(i, 8.0))), 16.0 * (1.0 - q3), Color(1.0, 0.9, 0.4, 1.0 - q3))
	# 兩位社員：從兩邊翻著跟斗進場，落在旁邊的位置
	for k in 2:
		var born := 1.9 + k * 0.25
		var q := u(born, born + 0.8)
		if q <= 0.0:
			continue
		var sx := 1.0 if k == 0 else -1.0
		var dest := Vector2(clampf(goal.x + sx * 114.0, 260.0, 940.0), goal.y)
		var pp := arc_at(Vector2(640.0 + sx * 720.0, g.y + 40.0), dest, eo(q), 150.0)
		pc("gg_member", pp, 84.0, -sx * TAU * 2.0 * (1.0 - eo(q)), a if q < 1.0 else 1.0 - u(dur - 0.22, dur), Vector2(-sx, 1.0))
		var landed := u(born + 0.8, born + 1.1)
		if landed > 0.0 and landed < 1.0:
			rng(dest, 14.0 + 46.0 * landed, Color(1, 1, 1, (1.0 - landed) * 0.8), 5.0)
	# 兩張考卷飛進手牌
	for k in 2:
		var q2 := u(2.75 + k * 0.15, 3.3 + k * 0.15)
		if q2 > 0.0 and q2 < 1.0:
			cardlet(arc_at(g + Vector2(-122.0, 10.0), own_hand + Vector2((k - 0.5) * 90.0, 0.0), eo(q2), 130.0), 34.0, q2 * TAU, Color(1, 1, 0.94, a), "")


## 米粉湯阿公：桌面暗成暖暖的咖啡色，一口大湯鍋推上來、冒著蒸氣；阿公從蒸氣後面站起來，
## 阿爸和孫女的身影一左一右出現在他背後，一點金色的光從阿公傳給阿爸、再傳給孫女（一代傳一代），
## 三個人一起亮一下，然後兩個晚輩淡掉（他們要等阿公收攤才會上場）。
func _a_heirloom() -> void:
	var g := Vector2(mid.x, mid.y + 70.0)
	var a := fade(0.0, 0.4, 3.35, 3.8)
	var gold := Color(1.0, 0.85, 0.45)
	dim(0.42 * a, Color(0.14, 0.07, 0.03))
	var glowup := sin(u(2.5, 3.2) * PI)
	fan(g + Vector2(0, -30.0), 420.0 * glowup, Color(gold, 0.22 * glowup * a), 14, t * 0.3)
	# 背後的兩代人
	var dad_p := g + Vector2(-176.0, -62.0)
	var girl_p := g + Vector2(176.0, -62.0)
	for it in [["jm_dad", dad_p, 1.3], ["jm_girl", girl_p, 1.8]]:
		var qa := u(float(it[2]), float(it[2]) + 0.45)
		if qa > 0.0:
			var kp: Vector2 = it[1] + Vector2(0, 16.0 * (1.0 - eo(qa)) - glowup * 8.0)
			glow(kp, 86.0, Color(gold, 0.25 * qa * a))
			pc(str(it[0]), kp, 132.0, 0.0, 0.85 * qa * a)
	# 阿公：從湯鍋後面站起來
	var rise := u(0.55, 1.0)
	if rise > 0.0:
		star(g + Vector2(0, lerpf(170.0, -34.0, eb(rise)) - glowup * 10.0), Z, sin(t * 2.0) * 0.02 * u(1.0, 1.4))
	# 大湯鍋（畫在阿公前面）
	var pot := g + Vector2(0, 112.0 + lerpf(280.0, 0.0, eo(u(0.1, 0.5))))
	for sx in [-1.0, 1.0]:
		box(pot + Vector2(sx * 150.0, -22.0), 30.0, 12.0, Color(0.2, 0.2, 0.24, a))
	box(pot, 270.0, 70.0, Color(0.34, 0.35, 0.4, a))
	box(pot + Vector2(0, 20.0), 270.0, 30.0, Color(0.25, 0.26, 0.31, a))
	ell(pot + Vector2(0, -35.0), 140.0, 20.0, Color(0.5, 0.52, 0.58, a))
	ell(pot + Vector2(0, -35.0), 126.0, 14.0, Color(0.95, 0.9, 0.78, a))
	for i in 9:   # 蒸氣
		var life := fposmod(t * 0.55 + h(i, 1.0), 1.0)
		puff(pot + Vector2((h(i, 2.0) - 0.5) * 220.0 + sin(t * 1.5 + i) * 10.0, -40.0 - life * 190.0), 18.0 + 26.0 * life, 0.4 * (1.0 - life) * a * u(0.3, 0.6))
	# 一點金光：阿公 → 阿爸 → 孫女
	var q1 := u(1.35, 1.8)
	var q2 := u(1.85, 2.4)
	if q1 > 0.0 and q1 < 1.0:
		var lp := arc_at(g + Vector2(0, -60.0), dad_p, eo(q1), 120.0)
		glow(lp, 34.0, Color(gold, 0.8))
		spark(lp, 22.0, Color(1, 1, 0.85))
	elif q2 > 0.0 and q2 < 1.0:
		var lp2 := arc_at(dad_p, girl_p, eo(q2), 170.0)
		glow(lp2, 34.0, Color(gold, 0.8))
		spark(lp2, 22.0, Color(1, 1, 0.85))
	for it in [[dad_p, 1.8], [girl_p, 2.4]]:
		var qr := u(float(it[1]), float(it[1]) + 0.35)
		if qr > 0.0 and qr < 1.0:
			rng(it[0], 20.0 + 70.0 * qr, Color(gold, 0.8 * (1.0 - qr)), 5.0)
	var q3 := u(2.5, 3.2)
	if q3 > 0.0 and q3 < 1.0:
		for i in 12:
			spark(g + Vector2(0, -60.0) + Vector2.from_angle(h(i, 7.0) * TAU) * (90.0 + 260.0 * eo(q3) * (0.5 + h(i, 8.0))), 16.0 * (1.0 - q3), Color(1.0, 0.92, 0.6, 1.0 - q3))


## 擺渡人：桌面暗成碧潭的藍綠色，月亮升起、水面一道一道的波紋；一艘木船從左邊划進來，擺渡人站在船上搖槳，
## 船頭掛著一盞燈；船到位後水面盪開一圈一圈的漣漪。
func _a_ferry() -> void:
	var g := Vector2(mid.x, mid.y + 60.0)
	var a := fade(0.0, 0.4, 2.9, 3.3)
	dim(0.46 * a, Color(0.02, 0.12, 0.16))
	# 月亮
	var moon := Vector2(mid.x + 300.0, mid.y - 190.0 + 30.0 * (1.0 - eo(u(0.0, 0.6))))
	glow(moon, 90.0, Color(1.0, 0.95, 0.7, 0.25 * a))
	ell(moon, 30.0, 30.0, Color(1.0, 0.96, 0.78, 0.9 * a))
	# 水面的波紋
	for i in 7:
		box(Vector2(mid.x + sin(t * 1.3 + i * 1.7) * 26.0, g.y + 70.0 + i * 16.0), 620.0 - i * 40.0, 2.0, Color(0.55, 0.9, 0.95, (0.34 - i * 0.035) * a))
	# 船從左邊划進來
	var q := eo(u(0.2, 1.25))
	var bob := sin(t * 3.0) * 4.0
	var bx := lerpf(mid.x - 560.0, g.x, q)
	var boat := Vector2(bx, g.y + 62.0 + bob)
	ell(boat + Vector2(0, 26.0), 150.0, 10.0, Color(0, 0, 0, 0.3 * a))
	if u(0.2, 0.3) > 0.0:
		star(Vector2(bx, g.y - 40.0 + bob), Z, sin(t * 2.4) * 0.03)
	# 船身（畫在人的前面）
	box(boat, 250.0, 34.0, Color(0.45, 0.28, 0.14, a))
	box(boat + Vector2(0, -12.0), 270.0, 10.0, Color(0.6, 0.4, 0.2, a))
	box(boat + Vector2(0, 12.0), 210.0, 10.0, Color(0.32, 0.19, 0.1, a))
	# 槳
	var sw := sin(t * 2.4) * 0.35
	box(boat + Vector2(110.0, -30.0), 150.0, 6.0, Color(0.72, 0.52, 0.3, a), 1.1 + sw)
	# 船頭的燈
	var lamp := boat + Vector2(-130.0, -46.0 + sin(t * 3.0 + 1.0) * 3.0)
	box(lamp + Vector2(0, 18.0), 4.0, 34.0, Color(0.3, 0.2, 0.12, a))
	glow(lamp, 46.0, Color(1.0, 0.8, 0.4, 0.5 * a))
	ell(lamp, 9.0, 11.0, Color(1.0, 0.88, 0.5, a))
	# 划過的水花
	if q < 1.0:
		for i in 6:
			var life := fposmod(t * 0.9 + h(i, 3.0), 1.0)
			puff(boat + Vector2(150.0 + life * 120.0, 20.0 - life * 10.0), 8.0 + 14.0 * life, 0.35 * (1.0 - life) * a)
	# 到岸：漣漪一圈一圈盪開
	for k in 3:
		var qr := u(1.3 + k * 0.28, 2.3 + k * 0.28)
		if qr > 0.0 and qr < 1.0:
			rng(boat + Vector2(0, 24.0), 60.0 + 380.0 * eo(qr), Color(0.7, 0.95, 1.0, 0.7 * (1.0 - qr)), 4.0)
	var q3 := u(1.3, 1.9)
	if q3 > 0.0 and q3 < 1.0:
		for i in 10:
			spark(boat + Vector2((h(i, 5.0) - 0.5) * 300.0, -20.0 - 120.0 * eo(q3) * h(i, 6.0)), 14.0 * (1.0 - q3), Color(0.8, 0.97, 1.0, 1.0 - q3))


## 夜市會長：桌面暗成暖暖的夜色，一串彩色燈泡從左到右亮起來；會長從左邊走進來站定，
## 四張別家攤販顏色的牌從四個角落飛進手牌（每一攤他都認得），最後灑一陣彩色紙片。
func _a_parade() -> void:
	var g := Vector2(mid.x, mid.y + 40.0)
	var a := fade(0.0, 0.4, 2.9, 3.3)
	dim(0.44 * a, Color(0.16, 0.06, 0.05))
	var cols: Array[Color] = [Color("ff5c5c"), Color("ffd23f"), Color("6fe08a"), Color("6fc3ff"), Color("ff9de0")]
	# 一串燈泡
	var lit := eo(u(0.0, 0.7))
	for i in 15:
		var f := i / 14.0
		if f > lit:
			continue
		var c: Color = cols[i % 5]
		var bp := Vector2(mid.x - 560.0 + 1120.0 * f, mid.y - 250.0 + sin(f * PI) * 46.0 + sin(t * 2.0 + i) * 3.0)
		var tw := 0.6 + 0.4 * sin(t * 6.0 + i * 1.9)
		glow(bp, 26.0, Color(c.r, c.g, c.b, 0.35 * tw * a))
		ell(bp, 7.0, 9.0, Color(c.r, c.g, c.b, a))
	# 會長從左邊走進來
	var walk := u(0.5, 1.1)
	if walk > 0.0:
		var still := u(1.1, 1.4)
		ell(g + Vector2(lerpf(-420.0, 0.0, eo(walk)), 118.0), 110.0, 14.0, Color(0, 0, 0, 0.35 * a * walk))
		star(g + Vector2(lerpf(-420.0, 0.0, eo(walk)), -20.0 + sin(t * 7.0) * 5.0 * (1.0 - still)), Z, sin(t * 7.0) * 0.03 * (1.0 - still))
	# 四張別家的牌飛進手牌
	var corners: Array[Vector2] = [Vector2(mid.x - 520.0, mid.y - 200.0), Vector2(mid.x + 520.0, mid.y - 200.0), Vector2(mid.x - 520.0, mid.y + 60.0), Vector2(mid.x + 520.0, mid.y + 60.0)]
	for i in 4:
		var q := u(1.3 + i * 0.18, 2.1 + i * 0.18)
		if q > 0.0 and q < 1.0:
			var cc: Color = cols[i]
			var cp := arc_at(corners[i], own_hand, eo(q), 140.0)
			glow(cp, 40.0, Color(cc.r, cc.g, cc.b, 0.4))
			cardlet(cp, 46.0, lerpf(-0.6, 0.0, q) * (1.0 if i % 2 == 0 else -1.0), cc)
	if u(2.0, 2.9) > 0.0:
		confetti(a * (1.0 - u(2.5, 3.2)), 30)


## 米干老班長：桌面暗成清晨的灰藍，一大鍋湯的熱氣往上冒；老班長從右邊走進來站定，吹一聲哨子（三圈光環散開），
## 四碗熱湯從他手上送到左右兩邊，綠色的加號往上飄：大家都吃飽了。
func _a_mess() -> void:
	var g := Vector2(mid.x, mid.y + 40.0)
	var a := fade(0.0, 0.4, 2.9, 3.3)
	dim(0.46 * a, Color(0.05, 0.08, 0.12))
	glow(g + Vector2(0, 60.0), 300.0, Color(1.0, 0.85, 0.5, 0.22 * a))
	# 鍋子的熱氣
	for i in 9:
		var q := fposmod(t * 0.45 + h(i, 3.0), 1.0)
		puff(g + Vector2(-200.0 + 50.0 * i + sin(t * 1.3 + i) * 14.0, 130.0 - 300.0 * q), 20.0 + 26.0 * q, 0.2 * a * (1.0 - q))
	# 老班長從右邊走進來
	var walk := u(0.3, 0.9)
	if walk > 0.0:
		var still := u(0.9, 1.2)
		var px := lerpf(420.0, 0.0, eo(walk))
		ell(g + Vector2(px, 118.0), 110.0, 14.0, Color(0, 0, 0, 0.35 * a * walk))
		star(g + Vector2(px, -20.0 + sin(t * 7.0) * 5.0 * (1.0 - still)), Z, sin(t * 7.0) * 0.03 * (1.0 - still))
	# 哨音
	for i in 3:
		var q := u(1.1 + i * 0.16, 1.8 + i * 0.16)
		if q > 0.0 and q < 1.0:
			rng(g + Vector2(0, -50.0), 70.0 + 330.0 * eo(q), Color(1.0, 0.93, 0.66, (1.0 - q) * a), 7.0 - 4.0 * q)
	# 四碗熱湯送出去
	var seats: Array[Vector2] = [Vector2(-380.0, 70.0), Vector2(-200.0, 100.0), Vector2(200.0, 100.0), Vector2(380.0, 70.0)]
	for i in 4:
		var q := u(1.5 + i * 0.14, 2.1 + i * 0.14)
		if q > 0.0:
			var bp := arc_at(g + Vector2(0, -10.0), g + seats[i], eo(q), 110.0)
			var ba := a * (1.0 - u(2.8, 3.2))
			ell(bp, 42.0, 18.0, Color(0.95, 0.95, 0.9, ba))
			ell(bp + Vector2(0, -4.0), 34.0, 11.0, Color(0.93, 0.8, 0.52, ba))
			if q >= 1.0:
				var up := fposmod(t * 0.8 + i * 0.27, 1.0)
				var cp := bp + Vector2(0, -30.0 - 70.0 * up)
				var ca := (1.0 - up) * ba
				box(cp, 44.0, 7.0, Color(0.49, 1.0, 0.56, ca))
				box(cp, 14.0, 22.0, Color(0.49, 1.0, 0.56, ca))


## 米粉當家：桌面暗成傍晚的灰藍，上面三排掛著的米粉被風吹得斜斜的；當家從左邊走進來站定，手一舉，
## 一陣大風橫掃過去（白色的風線變密、風車轉得飛快），幾片竹葉跟著飛。
func _a_gale() -> void:
	var g := Vector2(mid.x, mid.y + 40.0)
	var a := fade(0.0, 0.4, 2.9, 3.3)
	dim(0.44 * a, Color(0.04, 0.09, 0.13))
	var gust := u(1.0, 1.4) * (1.0 - u(2.5, 3.0))
	# 掛著曬的米粉
	var lean := 0.12 + sin(t * 3.0) * 0.06 + gust * 0.5
	for r in 3:
		box(Vector2(mid.x, mid.y - 262.0 + r * 46.0), 1120.0, 2.5, Color(0.62, 0.45, 0.25, 0.7 * a))
		for i in 40:
			var x := mid.x - 546.0 + 28.0 * i
			var rot := lean + sin(t * 4.0 + i * 0.7 + r) * 0.07
			box(Vector2(x + sin(rot) * 17.0, mid.y - 262.0 + r * 46.0 + 17.0), 2.5, 17.0, Color(0.97, 0.95, 0.86, 0.6 * a), -rot)
	# 風
	for i in 18:
		var q := fposmod(t * (0.6 + 0.6 * h(i, 5.0)) * (1.0 + gust) + h(i, 6.0), 1.0)
		box(Vector2(mid.x - 760.0 + 1520.0 * q, mid.y - 300.0 + 600.0 * h(i, 7.0)), 80.0 + 160.0 * h(i, 8.0), 1.5, Color(1, 1, 1, a * (0.12 + 0.4 * gust)))
	# 當家從左邊走進來
	var walk := u(0.4, 1.0)
	if walk > 0.0:
		var still := u(1.0, 1.3)
		var px := lerpf(-420.0, 0.0, eo(walk))
		ell(g + Vector2(px, 118.0), 110.0, 14.0, Color(0, 0, 0, 0.35 * a * walk))
		star(g + Vector2(px + gust * sin(t * 20.0) * 3.0, -20.0 + sin(t * 7.0) * 5.0 * (1.0 - still)), Z, sin(t * 7.0) * 0.03 * (1.0 - still) + gust * 0.04)
	# 風車
	var wp := g + Vector2(210.0, -120.0)
	var spin := t * 2.0 + u(1.0, 3.0) * 22.0 * gust + u(1.0, 3.3) * 9.0
	var blades: Array[Color] = [Color("ff5c5c"), Color("ffd23f"), Color("6fe08a"), Color("6fc3ff")]
	box(wp + Vector2(0, 60.0), 5.0, 60.0, Color(0.62, 0.45, 0.25, a))
	for i in 4:
		var ang := spin + i * PI * 0.5
		var c: Color = blades[i]
		box(wp + Vector2(cos(ang), sin(ang)) * 26.0, 52.0, 9.0, Color(c.r, c.g, c.b, a), ang)
	ell(wp, 8.0, 8.0, Color(1, 1, 1, a))
	# 竹葉
	for i in 12:
		var q := u(1.1 + h(i, 11.0) * 0.6, 2.3 + h(i, 11.0) * 0.6)
		if q > 0.0 and q < 1.0:
			var lp := Vector2(mid.x - 700.0 + 1400.0 * q, mid.y - 200.0 + 420.0 * h(i, 12.0) + sin(q * 9.0 + i) * 40.0)
			ell(lp, 14.0, 5.0, Color(0.55, 0.82, 0.45, a * (1.0 - q * 0.5)), q * 9.0 + i)


## 守甕阿婆：桌面暗成老屋子裡的暖褐色，上面一條竹竿掛著曬乾的芥菜，下面一整排封著紅布的陶甕；
## 阿婆從右邊慢慢走進來站定，手一抬，甕一個接一個掀開，金黃色的香氣一縷一縷往上飄。
func _a_jars() -> void:
	var g := Vector2(mid.x, mid.y + 40.0)
	var a := fade(0.0, 0.4, 2.9, 3.3)
	dim(0.46 * a, Color(0.13, 0.08, 0.04))
	# 竹竿上曬乾的芥菜
	box(Vector2(mid.x, mid.y - 268.0), 1180.0, 3.0, Color(0.72, 0.56, 0.30, 0.8 * a))
	for i in 22:
		var x := mid.x - 560.0 + 53.0 * i
		var sway := sin(t * 1.6 + i * 0.9) * 0.08
		var ln := 38.0 + 22.0 * h(i, 3.0)
		box(Vector2(x + sin(sway) * ln, mid.y - 268.0 + ln), 10.0 + 6.0 * h(i, 4.0), ln, Color(0.42, 0.40, 0.18, 0.75 * a), -sway)
		box(Vector2(x + 5.0 + sin(sway) * ln * 0.8, mid.y - 268.0 + ln * 0.8), 5.0, ln * 0.8, Color(0.55, 0.50, 0.24, 0.6 * a), -sway + 0.1)
	# 一整排陶甕：1.3 秒起一個接一個開
	for i in 7:
		var jp := Vector2(mid.x - 480.0 + 160.0 * i, mid.y + 205.0)
		var open := u(1.3 + 0.25 * absi(i - 3), 1.6 + 0.25 * absi(i - 3))
		var shake := sin(t * 30.0 + i) * 3.0 * (1.0 if open > 0.0 and open < 1.0 else 0.0)
		ell(jp + Vector2(0, 46.0), 58.0, 9.0, Color(0, 0, 0, 0.35 * a))
		ell(jp + Vector2(shake, 0), 50.0, 46.0, Color(0.36, 0.21, 0.12, a))
		ell(jp + Vector2(shake - 14.0, -10.0), 14.0, 22.0, Color(0.55, 0.34, 0.20, 0.7 * a))
		ell(jp + Vector2(shake, -40.0), 30.0, 8.0, Color(0.22, 0.12, 0.07, a))
		# 封口的紅布：掀開以後往上跳、往旁邊掉
		var lid := jp + Vector2(shake + 60.0 * open * (1.0 if i % 2 == 0 else -1.0), -46.0 - sin(open * PI) * 90.0 + 80.0 * open * open)
		ell(lid, 34.0, 11.0, Color(0.85, 0.22, 0.18, a * (1.0 - open * 0.7)), open * 2.5)
		# 香氣
		if open > 0.0:
			for k in 5:
				var q := fposmod(t * 0.55 + k * 0.2 + h(i, 9.0), 1.0)
				var wp := jp + Vector2(sin(q * 6.0 + k + i) * 22.0, -50.0 - 300.0 * q)
				ell(wp, 12.0 + 16.0 * q, 7.0 + 10.0 * q, Color(1.0, 0.86, 0.45, a * open * 0.45 * (1.0 - q)))
	# 阿婆從右邊慢慢走進來
	var walk := u(0.3, 1.1)
	if walk > 0.0:
		var still := u(1.1, 1.3)
		var px := lerpf(430.0, 0.0, eo(walk))
		ell(g + Vector2(px, 118.0), 110.0, 14.0, Color(0, 0, 0, 0.35 * a * walk))
		star(g + Vector2(px, -20.0 + abs(sin(t * 5.0)) * 5.0 * (1.0 - still)), Z, sin(t * 5.0) * 0.025 * (1.0 - still))
	# 開甕的金光
	var glow := u(1.3, 1.7) * (1.0 - u(2.4, 3.0))
	if glow > 0.0:
		for i in 14:
			var q := fposmod(t * (0.5 + 0.5 * h(i, 21.0)) + h(i, 22.0), 1.0)
			var sp := Vector2(mid.x - 620.0 + 1240.0 * h(i, 23.0), mid.y + 180.0 - 420.0 * q)
			box(sp, 14.0, 2.0, Color(1.0, 0.92, 0.6, a * glow * (1.0 - q)))
			box(sp, 4.0, 7.0, Color(1.0, 0.92, 0.6, a * glow * (1.0 - q)))

