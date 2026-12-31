extends Control
## 憨包戰紀 — 夜市擂台卡牌對戰雛型。
## 整個畫面用程式碼建立；規則引擎、AI 與介面都在這支腳本裡。

signal never   # 永遠不會發出：被放棄的對局流程會停在這個訊號上（見 wait）

const DB = preload("res://scripts/cards.gd")
const NET = preload("res://scripts/net.gd")
const FX = preload("res://scripts/fx.gd")
const ACTS = preload("res://scripts/acts.gd")
const AUDIO = preload("res://scripts/audio.gd")
const META = preload("res://scripts/meta.gd")
const CLOUD := preload("res://scripts/cloud.gd")
const STORY := preload("res://scripts/story.gd")
const FANCY_SHADER = preload("res://shaders/fancy.gdshader")

## 場上手下的小狀態圖示（像素點陣）。k=外框 w=白 y=黃 b=藍
const ICONS := {
	skull = ["..kkkkk..", ".kwwwwwk.", "kwwwwwwwk", "kwkkwkkwk", "kwkkwkkwk", "kwwwkwwwk", ".kwwwwwk.", ".kwkwkwk.", "..kkkkk.."],
	hourglass = ["kkkkkkkkk", ".kwwwwwk.", ".kyyyyyk.", "..kyyyk..", "...kyk...", "..kwywk..", ".kwwywwk.", ".kyyyyyk.", "kkkkkkkkk"],
	spark = ["....k....", "...kyk...", "...kyk...", ".kkyyykk.", "kyyyyyyyk", ".kkyyykk.", "...kyk...", "...kyk...", "....k...."],
	sleep = ["kkkkkkkkk", "kbbbbbbbk", "kkkkkbbbk", "...kbbbk.", "..kbbbk..", ".kbbbk...", "kbbbkkkkk", "kbbbbbbbk", "kkkkkkkkk"],
	snow = ["....k....", ".k.kbk.k.", "kbkkbkkbk", ".kkbbbkk.", "kbbbwbbbk", ".kkbbbkk.", "kbkkbkkbk", ".k.kbk.k.", "....k...."],
	poison = ["....k....", "...kgk...", "..kgggk..", ".kgggggk.", "kgwgggggk", "kgwgggggk", "kgggggggk", ".kgggggk.", "..kkkkk.."],
	blood = ["....k....", "...krk...", "..krrrk..", ".krrrrrk.", "krwrrrrrk", "krwrrrrrk", "krrrrrrrk", ".krrrrrk.", "..kkkkk.."],
	cat = ["k.......k", "kok...kok", "kookkkook", "koooooook", "kokoookok", "koooooook", "koookoook", ".koooook.", "..kkkkk.."],
	dice = ["kkkkkkkkk", "kwwwwwwwk", "kwkwwwkwk", "kwwwwwwwk", "kwwwrwwwk", "kwwwwwwwk", "kwkwwwkwk", "kwwwwwwwk", "kkkkkkkkk"],
	eyes = [".kkk.kkk.", ".kyk.kyk.", ".kkk.kkk."],
}
const ICON_COLORS := {"k": "2a1a12", "w": "fff4dc", "y": "ffd23f", "b": "8fd3ff", "g": "8be04e", "r": "ff4d5e", "o": "ffa040"}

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
const PICK_HERO_Y := 100.0        # 開打前選攤販的畫面：攤販卡、牌組那一排、「下一步」的位置
const PICK_DECK_Y := 470.0
const PICK_GO_Y := 568.0
const HERO_Y := [462.0, 22.0]     # [玩家, 對手] 英雄頭像的 y
const MAX_BOARD := 7
const MAX_HAND := 10
const MAX_COINS := 10

const BUILD := "dev"                                   # 線上版是哪一次提交做出來的（部署的時候換成提交代號，見 .github/workflows/deploy.yml）
const SAVE_PATH := "user://save.json"
const SAVE_BACKUP_PATH := "user://save_before_cloud.json"   # 換成雲端的進度之前，這台裝置原本的那一份
const CLOUD_PUSH_MS := 3000                            # 存檔後過多久傳上雲端
const CLOUD_RETRY_MS := 30000                          # 傳不上去的話，多久後再試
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
const EASY_NUDGE := 3     # 簡單連贏幾場（普通還沒贏過）就提醒可以改打普通
const HARD_EXTRA := 3     # 困難：電腦比玩家多幾張強卡
## 電腦的牌組路線（普通以上的電腦對戰）：除了原本那一副，有時候改帶其中一條路線，對手才不會永遠是同樣六副牌。
##   base 一定會帶的卡（普通、稀有；每種照牌組上限放）；ups 罕見以上的卡，算在電腦「強卡」的張數裡；field 這條路線的領域。
## 路線的卡是卡牌工作室做的（data/custom.json）：哪張被刪掉或改了代號就跳過，base 剩不到 AI_ROUTE_MIN 種就不用這條路線。
## 強度是用 --simroute 量的：三條路線跟原本的牌組差不多（差距在幾個百分點以內）。
const AI_ROUTES := {
	animal = {name = "小動物幫", text = "鋪滿一場小動物，再一起加強",
		base = ["c_mxlisd1y4b", "c_mxliu40shx", "c_mxlixao16y", "c_mxlircn4z5", "c_mxlivnz9au"],
		ups = ["c_mxliyk0x6k", "c_mxlixw6pqa", "c_mxlj2z1fat"], field = ""},
	game = {name = "遊戲攤", text = "什麼都靠手氣，骰子越擲越旺",
		base = ["c_game_hoop", "c_game_dart", "c_game_token", "c_game_plush", "c_game_daruma", "c_game_mahjong"],
		ups = ["c_game_hot", "c_game_catcher", "c_game_claw", "c_game_arcade", "c_game_gacha"], field = "c_fd_luck"},
	thief = {name = "神偷幫", text = "蓋一堆暗招等你踩",
		base = ["c_th_rookie", "c_th_pocket", "c_th_flyer", "c_th_advisor", "c_th_night", "c_th_closing", "c_th_fence"],
		ups = ["c_th_masked", "c_th_guard", "c_th_net", "c_th_boss", "c_th_phantom"], field = ""},
}
const AI_ROUTE_ODDS := 0.6   # 普通以上：電腦有六成的機會帶其中一條路線（三條平分），四成用原本的牌組
const AI_ROUTE_MIN := 4
const AI_QUEST := 0.4    # 電腦帶任務卡的機會
const AI_SECRET := 0.3   # 電腦帶暗招的機會（暗招調強之後從 0.5 降下來）
const BOSS_HP := 45       # 引趴斯波：電腦英雄的生命
const BOSS_CARDS := 2     # 引趴斯波：電腦起手多拿幾張牌
# 簡單的電腦會犯的錯（每次要做那件事之前擲一次骰子）
const EASY_SKIP_CARD := 0.15      # 還有牌能出卻不出了
const EASY_SKIP_POWER := 0.3      # 忘了用攤販能力
const EASY_SKIP_ATTACK := 0.08    # 還有手下能攻擊卻不打了
const EASY_RANDOM_ATTACK := 0.3   # 不挑目標隨便打
# 困難的電腦幫局面打分數時的比重（用 --simlv 量過幾組，這組最會贏）
const SECRET_C := Color("a46bff")           # 暗招的紫色
const QUEST_AT := Rect2(392, 18, 66, 76)    # 任務進度牌：攤販能力的右邊
const W_FACE := 0.45    # 對手英雄每一點生命
const W_SELF := 0.3     # 自己英雄每一點生命
const W_HAND := 1.5     # 每一張手牌
const W_BURN := 0.6
const W_FORM := 4.0     # 對手牌庫的每一張（燒牌庫的效果用）：燒 3 張以上才比少一張手牌（W_HAND）划算
const W_CURSE := 0.7    # 對手牌庫裡的每一張冥紙（抽到扣 2 點生命，但不知道什麼時候抽到，比直接打 2 點便宜一點）
const W_LOADED := 1.2   # 灌鉛骰子每剩一次（兩次比一張手牌多一點，電腦才會用）
const W_ENEMY := 1.1    # 對手的手下比自己的手下多算一點（清場優先）
const STAKE_MIN := 100                                 # 連線對戰押注的範圍
const STAKE_MAX := 500
const MONEY := Color("ffd23f")
const SPECIAL_C := Color("c9a7ff")                     # 「特殊模式對戰」入口的代表色
const CUT_C := Color("ff9f7a")                         # 夜市黑白切的代表色
const WHEEL_C := Color("ff8fb0")                       # 無盡夜市車輪戰的代表色
const STORY_C := Color("8fd8c8")                       # 明星夜市戰役的代表色
const MAX_BOOK := 6                                    # 每位攤販最多幾副牌組
const NAME_MAX := 12                                   # 牌組名稱最多幾個字
const SPICE_C := [Color("e8dcc8"), Color("ffc27a"), Color("ff8a4a"), Color("ff4a3a")]   # 黑白切四種辣度的顏色
const MENU_Y := 160.0                                  # 主選單四個大按鈕：第一顆的位置和間距
const MENU_STEP := 86.0
const MENU_SIDE_X := 52.0                              # 主選單左邊那一排（每日任務、夜市紀錄）的 x；右邊的夜市季跟它對稱
const GRID_K := 0.9                                    # 收藏格子裡卡片的縮放
const GRID_DX := 130.0
const GRID_DY := 196.0
const DECK_COL_ROWS := 10                               # 編牌組右邊的清單：一欄最多幾列，超過就排兩欄

var G: Dictionary = {}
var busy := false
var sel: Dictionary = {}      # {type: card|minion|power|drag, uid, targets: Array 或 null}
var press: Dictionary = {}    # 手牌按下／拖曳狀態
var speed := 1.0
var sim := false
var fast_sim := false   # 模擬對戰：不畫畫面，跑得快很多
var dry := false        # 電腦正在腦中試打（見 think）：不畫畫面、不發獎金、不送網路訊息
var dry_case := 0       # 試打會擲骰子的動作時，六種點數各試一遍：現在試第幾種
var dry_rolls := 0      # 這次試打擲了幾顆骰子
var dev_dice: Array = []   # 測試用：指定接下來會擲出幾點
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
var field_box: Control         # 場地上的領域（桌面顏色、名字、牌子）
var field_node: Control        # 領域的牌子
var arrow: Control
var fx: Control
var preview: Control
var reveal_box: Control
var banner_lbl: Label
var hint_lbl: Label
var start_layer: Control
var mull_layer: Control
var pick_layer: Control      # 三選一
var intro_layer: Control     # 稱號的開場演出（點一下跳過）
var intro_seq := 0
var show_on := ""            # 正在演哪一張頂級憨包的專屬登場動畫（沒有就是空的）
var dev_show := false        # 自動測試：照樣演完整的專屬登場動畫
var pick_nodes: Array = []   # 三選一畫面上的卡（測試用）
var pick_cache := {}         # 三選一的候選名單
var pick_seq := 0
var pick_got := ""           # 玩家挑了哪一張
var pick_sent := 0           # 訪客：已經回覆過第幾次的三選一
var pick_peek := false       # 正在「先看一下場面」
var pick_clock_lbl: Label    # 三選一畫面上的倒數（連線對戰、對手回合才有）
var bot_turn := false        # 現在是電腦在操作（它的三選一不用跳畫面）
var trig_card := ""          # 觸發暗招的那張牌
var trig_stop := false       # 暗招把那件事破解了
var over_layer: Control
var power_node: Control
var hint_tween: Tween
var quit_btn: Button
var quit_armed_ms := 0
var hitstop_until := 0        # 打中的那一下畫面頓住到什麼時候（毫秒；0＝沒有在頓）
var ui_snd_frame := -1        # 哪一格響過介面自己的聲音（見 ui_snd）
## 特殊模式各有一首配樂：那個模式的頁面和對戰都放它（黑白切的頭目、引趴斯波還是放頭目的曲子）。
const MODE_MUSIC := {cut = "music_cut", wheel = "music_tour", story = "music_story", sides = "music_story", tale = "music_story", talk = "music_story"}
const BACK_WORDS := ["返回", "關閉", "取消", "完成", "跳過", "不用了", "放棄挑戰"]
var bg_glows: Array = []      # 夜市背景裡會閃的光暈（燈籠、燈泡、攤位的燈）：[節點, 相位]
var menu_tint: ColorRect      # 主選單背景上面那層暗色：選單頁淡一點看得到街景，卡片多的頁面濃一點
const BG_MENU_DIM := 0.46     # 主選單：背景壓暗多少
const BG_MODE_DIM := 0.68     # 選模式的那幾頁
const BG_PAGE_DIM := 0.84     # 其他頁（編牌組、服務處、紀錄…）：內容多，背景要更暗
const BG_ARENA_DIM := 0.36    # 對戰：擂台四周的背景壓暗多少
const BG_MODE_PAGES := ["normal", "special", "solo", "online", "pick"]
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
var pick_next := "solo"           # 開打前選完攤販和牌組之後去哪：solo 電腦對戰選難度、online 連線對戰
var edit_from := "prep"           # 編排牌組按「完成」回哪裡：prep 夜市備攤、pick 開打前選攤販的畫面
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
const NET_TURN_SEC := 60.0    # 連線對戰：每回合（和起手換牌）的時間，到了自動結束
const NET_PICK_SEC := 15.0    # 連線對戰：對手回合跳出來的三選一要在幾秒內挑，到了自動挑
const NET_IDLE_OUT := 3       # 連續幾回合都等到時間到、整回合沒有任何動作，就算認輸
const NET_DEAD_MS := 180000   # 訪客：房主這麼久完全沒消息，就當作他離開了
var clock_left := 0.0         # 這一回合還剩幾秒（房主在算；訪客照房主傳來的數字自己往下數）
var clock_idle := [0, 0]      # 房主：兩邊各連續掛機幾回合了
var clock_acted := false      # 房主：這一回合輪到的人有沒有做過任何動作
var pick_left := -1.0         # 對手回合的三選一還剩幾秒（-1：這次不限時）
var auto_me := false          # 開發用：玩家這一邊也交給電腦（對手回合的三選一就不停下來等真人）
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
var cloud: Node               # 帳號和雲端存檔（cloud.gd）
var acct_on := false          # 這次執行要不要用帳號功能（測試模式不用）
var cloud_busy := false       # 正在跟雲端對資料
var cloud_boot := false       # 開遊戲的那一次同步還沒做完
var cloud_push_at := 0        # 什麼時候要把進度傳上雲端（0＝沒有排）
var cloud_wait := {}          # 雲端有這台裝置沒看過的進度，等回主畫面處理 {data, rev}
var cloud_state := ""         # ok｜offline｜syncing
var cloud_ask: Control        # 「要用哪一份進度」的視窗
var acct_note := ""           # 帳號畫面上的一行訊息
var acct_note_c := GREEN
var acct_gate := false        # 帳號畫面是開遊戲時先出現的那一次
var acct_veil: Control        # 「連線中」的遮罩
var acct_box: Control         # 打帳號密碼的小視窗
var acct_edits: Array = []
var acct_js_cb                # 網頁版：表單送出時叫回來的函式（要留著，不然會被回收）
var acct_del_ms := 0          # 「刪除帳號」要在這之前再按一次
var dev_fk := {}              # 介面測試用的假 Supabase
var dev_brain := 1            # 測試時代替玩家出牌的電腦用哪一級的腦袋
var screen := "menu"          # 目前在哪個選單畫面
var pick_types := {}          # 編牌組的篩選：只看哪幾種（minion／spell／field），空的＝全部
var pick_costs := {}          # 編牌組的篩選：只看哪幾種費用（0～6，對應銅板曲線的七格），空的＝全部
var filter_btns := {}         # 篩選按鈕（測試用）
var look_hero := "chicken"    # 熟練度獎勵正在看哪位攤販
var look_from := "prep"       # 從哪個畫面打開熟練度獎勵
var tale_hero := "chicken"    # 正在看哪一篇故事：外傳是攤販的代號，主線（明星夜市戰役）是章節的代號
var war_hero := "chicken"     # 主線沒指定攤販的關卡，玩家挑了誰
var war_pick := {}            # 主線每位攤販挑了第幾副牌組（0 是預設牌組）
var war_view := ""            # 戰役首頁正在看哪一章（空的＝還沒過完的那一章）
var tale_at := 0              # 正在看第幾關（0 起算）
var talk := {}                # 正在播的對話：{lines, i, st, hero, done 播完做什麼, tw 正在跑字的 Tween}
var talk_lbl: Label
var deck_btns := {}           # 「我的牌組」畫面的按鈕（測試用，也用來改「真的刪除？」的字）
var deck_del := {}            # 按了一次刪除：{i, ms}
var decks_from := "prep"      # 從哪個畫面打開「我的牌組」
var code_deck := {}           # 剛貼上的牌組代碼讀出來的內容
var name_tex := {}            # 牌組名稱裡有字型沒有的字：瀏覽器畫好的圖
var ask_box: Control          # 打字、牌組代碼的小視窗
var ask_edit: LineEdit
var copied := ""              # 最後一次複製的牌組代碼
var cut_pick := 0             # 黑白切下一場要挑戰的辣度
var mood_flash: Array = [{}, {}]   # 攤販暫時的表情：{k, until}
var mood_shown: Array = ["", ""]
var mood_hp: Array = [[0, 0], [0, 0]]   # 上次畫的時候 [第幾局, 生命]：少了就是受傷
var face_boxes: Array = [null, null]
var table_box: Control        # 桌布：上半是對手的、下半是自己的
var edit_hero := ""           # 正在編誰的牌組
var grid_tab := "neutral"     # 收藏格子顯示哪一類："neutral"＝共用，或攤販代號
var grid_page := 0
var grid_find := ""           # 編牌組：搜尋卡名（空的＝不搜尋）
const EDIT_K := 1.2           # 編牌組的卡片比圖鑑的大，說明的字才看得清楚：一頁 6 張 × 2 排
const EDIT_DX := 151.6
const EDIT_DY := 290.0
var cell_press: Dictionary = {}
var last_pack: Array = []
var toast_lbl: Label
var album_from := "shop"      # 圖鑑是從哪裡打開的，按返回就回那裡
var album_packs := false      # 圖鑑的卡片下面寫的是「哪一包抽得到」（不是擁有幾張）
var quests_open := false      # 每日任務的視窗開著
var quest_msg := ""          # 每日任務視窗裡剛領到什麼
var shop_series := 0          # 夜市服務處正在看第幾個卡包系列
var shop_rules := false       # 右下角正在看抽卡規則（不是卡包介紹）
var shop_say: Array = []      # 服務處的大嘴鳥下次重畫時要說的話：[心情, 台詞]；空的就照狀況打招呼
var shop_pokes := 0           # 點了大嘴鳥幾下
var shelf_packs: Array = []   # 貨架上這一排的卡包（Control）
var clerk: Dictionary = {}    # 服務處的大嘴鳥：{tr 圖, at 動畫格, mood 心情, t0 從第幾拍開始播, label 台詞, bubble, tw}
var custom_warnings: Array = []

# ---- 音效與演出 ----
const POWER_SFX := {chicken = "power_fire", boba = "power_pearl", tofu = "power_bowl", ice = "power_ice", goldfish = "power_net", wok = "power_lid"}
const RAR_TITLE := ["", "", "", "傳說憨包　登場！", "頂級憨包　降臨！"]
const SHOW_RECT := Rect2(112, 168, 186, 264)   # 打出的牌先亮在這裡（1.5 倍卡面）
var audio: Node
var fancy_mat: ShaderMaterial
const ANIM_FPS := 8               # 動態卡面是一格一格畫的動畫：每秒 8 格、32 格一輪（圖在 art/anim，由 tools/gen_anim.py 產生）
const ANIM_FRAMES := 32
const ANIM_COLS := 8
var anim_cache: Dictionary = {}   # 圖名 -> AtlasTexture（沒有動畫圖的記成 null）
var anim_tick := -1
var opt_layer: Control
var banner_bg: Panel
var stage_base := Vector2.ZERO    # 舞台原本的位置（畫面震動時會暫時偏離）
var trauma := 0.0             # 畫面震動的「震度」0～1：每秒照實際時間掉 SHAKE_DECAY，震幅是它的平方（小事幾乎不晃，大事才晃得明顯）
var feel_usec := 0            # 上一格的實際時間（震動不受 hit-stop 放慢時間的影響）
## 回饋分三級（照 gamedev-skills 的 game-feel）：每一級固定配多少震度、頓多久、幾顆粒子。
## 小：1 點的小傷、回血、強化、擲骰、輕的手下落地——幾乎不晃、不頓。
## 中：一般的打中、鍋蓋擋下、重的手下落地、手下陣亡。
## 大：5 點以上的重擊、暗招翻開、傳說和頂級登場、蓋領域、開到傳說以上的卡。
const FB_S := 0
const FB_M := 1
const FB_L := 2
const FEEL := [
	{trauma = [0.10, 0.20], stop = [0, 0], bits = [2, 4], power = 130.0, life = 0.4, size = 4.5},
	{trauma = [0.30, 0.50], stop = [40, 60], bits = [6, 12], power = 240.0, life = 0.45, size = 6.0},
	{trauma = [0.70, 1.00], stop = [100, 150], bits = [20, 40], power = 440.0, life = 0.9, size = 8.0}]
const SHAKE_DECAY := 1.5              # 震度每秒掉多少
const SHAKE_MAX := Vector2(16, 10)    # 震度 1 的時候最多偏幾個像素
const SHAKE_STRENGTH := 0.8
var power_nodes: Array = [null, null]
var aim: Dictionary = {}          # 按住手下／攤販能力準備拖曳瞄準：{uid, pos, toggle}
var hover_uid := 0                # 瞄準中、滑鼠底下那個可以指定的目標
var lunge_off: Dictionary = {}    # 攻擊者衝出去的位移，重畫之後接著演回程
var float_stack: Dictionary = {}  # uid -> [時間, 第幾個]：同一個角色連續冒字時往上疊
var said: Dictionary = {}         # 這一局電腦對手已經講過的台詞
var emote_ms := 0
var emote_menu: Control
var dev_flags: Dictionary = {}    # --tweak 檔案裡的實驗開關

# ---- 卡包、屑屑、任務、成就 ----
const CRUMB := Color("f2a65a")    # 食物屑屑的顏色
const PACK_K := 1.25              # 開卡包時卡片的大小
const PACK_ART := Vector2(64, 90) # 卡包封面圖的大小（像素圖，畫面上放大 3～4 倍）
const SHELF_PER_PAGE := 5         # 服務處的貨架一排放幾包
const CLERK_ART := Vector2(64, 80) # 服務處的大嘴鳥的像素圖大小（art/clerk，由 tools/gen_clerk.py 畫）
const CLERK_K := 4
## 大嘴鳥的每種心情：[動畫有幾格, 播幾輪後回到待機（0＝一直播）]。格數要跟 tools/gen_clerk.py 的 MOODS 一樣。
const CLERK_MOODS := {idle = [32, 0], hello = [16, 2], talk = [8, 3], point = [16, 2], happy = [16, 2], wow = [16, 3], sorry = [16, 3], shy = [16, 2]}
const CLERK_HELLO := [
	"嘎！歡迎光臨夜市服務處～今天想抽哪一包呀？",
	"嘎嘎！貨架上的卡包都是剛到的，慢慢挑～",
	"來囉來囉！看中哪一包就點一下，我幫你介紹！",
]
const CLERK_TIPS := [
	"小撇步：同一種稀有度裡，還沒收滿的卡會先出現喔！",
	"重複的卡會自動換成金幣和食物屑屑，屑屑可以去兌換所換會動的卡面，也能直接換還沒有的卡！",
	"每一包至少有一張稀有以上，不會整包都是普通卡的！",
	"想知道還缺哪些卡？櫃台上的「卡片圖鑑」翻一翻就知道～",
	"我的嘴巴大，消息也靈通：我最喜歡看大家撕開卡包的那一瞬間了！",
]
var pack_items: Array = []        # 開卡包畫面的每一格：{slot, back, glow, e, open, home}
var pack_left := 0                # 還有幾張沒翻開
var pack_token := 0               # 每開一包加一：還在跑的翻牌動畫看到號碼不對就收手
var pack_all_btn: Button
var pack_box: Control             # 開卡包畫面中間那包還沒撕開的卡包（撕開之後是 null）
var pack_intro: Array = []        # 跟著那包卡包一起出現的光暈和提示字，撕開時收掉
var cut_note := ""               # 上一次黑白切怎麼結束的
var cut_quit_b: Button
var cut_quit_ms := 0
var cut_sim := false             # --simcut 正在跑：黑白切不存檔、不畫畫面、走到打架攤也不自己開打
var cut_view := ""               # 黑白切畫面上暫時打開的東西（"deck"＝看牌組）
var wheel_note := ""             # 上一次車輪戰怎麼結束的
var wheel_hero := ""             # 車輪戰說明畫面上挑的攤販
var wheel_view := ""             # 車輪戰畫面上暫時打開的東西（"deck"＝看牌組）
var wheel_quit_b: Button
var wheel_quit_ms := 0
var wheel_sim := false           # --simwheel 正在跑：車輪戰不存檔、不畫畫面
var wheel_actor: Control          # 路上那一格裡對手的頭像（走出攤位的那一個）
var wheel_seen := ""             # 上一次畫的是車輪戰的哪一站（"road:3"、"supply:2"）：換站的那一次才演走過來的動畫
const WHEEL_SCENE := Rect2(316, 132, 608, 280)     # 路上：中間那一格夜市街景
const WHEEL_INFO := Rect2(316, 420, 608, 100)      # 街景下面：這一關的對手和獎金
const WHEEL_STATION := Rect2(316, 132, 608, 400)   # 夜市補給站整張圖
const WHEEL_WALK := 700.0                           # 走到下一攤：街景捲多遠
const WHEEL_BOOTH := Rect2(306, 28, 288, 248)      # 對手的攤位在街景裡的位置（圖是 tools/gen_wheel.py 畫的，一格 4 px）
const WHEEL_GATE := Rect2(262, 14, 336, 264)       # 夜市大魔王的牌樓
var mode_lbl: Label               # 對戰畫面左上：這一局的特別規則／招牌加持
var coach_lbl: Label              # 對戰畫面左下：新手提示（每一種動作做過一次就不再出現）
var deck_tip: Control             # 滑鼠移到自己的牌庫上：列出牌庫裡還剩哪些牌
var deck_rows: Dictionary = {}    # 編牌組右邊的清單：卡片代號 -> 那一列在畫面上的範圍（測試用）
## 新手提示：[代號, 文字]。照順序挑第一個「還沒做過、現在做得到」的顯示。
const COACH := [
	["play", "把亮綠框的手牌拖到場上，或點一下牌、再點場地。\n左上角的數字是要花幾枚銅板；銅板每回合多一枚、會補滿。"],
	["attack", "亮綠框的手下可以出擊：按住它拖到目標上放開。\n左下角是攻擊力、右下角是生命；剛上場要等下一回合。"],
	["power", "頭像旁邊圓形的是攤販能力，銅板夠就點它。\n每回合可以用一次。"],
	["end", "沒事可做了，就按右邊的「結束回合」。\n下面是牌庫，每回合開始抽一張。把對手的生命打到 0 就贏了！"],
]
## 新手教學「夜市導覽」：[畫面, 要框起來的範圍（null＝不框）, 標題, 說明]。{N} 牌組張數、{COST} 卡包價錢、{SIZE} 一包幾張。
## 只看主畫面的兩個地方就去打練習賽；其他畫面的說明放在 TUT_PAGES，第一次進那個畫面才跳出來。
const TUT_TOUR := [
	["menu", null, "歡迎來到憨包戰紀！",
		"你是夜市裡的攤販，帶著一副 {N} 張的牌組上擂台，把對手攤販的生命打到 0 就贏了。\n先看主畫面的四個入口，接著直接打一場練習賽。\n其他畫面等你第一次進去的時候再說明。不想看可以按「跳過教學」。"],
	["menu", Rect2(394, 154, 492, 336), "四個入口",
		"一般對戰：電腦對戰（四種難度，每天還有一場特別場）和連線對戰（開房間和朋友對打），開打前挑出戰的攤販和牌組。\n特殊模式對戰：明星夜市戰役的故事，還有付入場費挑戰獎金的夜市黑白切、無盡夜市車輪戰。\n夜市備攤：排每位攤販的牌組。\n夜市服務處：抽卡包、看圖鑑。"],
	["menu", Rect2(12, 630, 176, 78), "來打一場！",
		"打一場練習賽：對手是簡單的電腦，由你先攻。擂台左下角的【新手提示】會帶著你出牌、攻擊、用攤販能力。\n打贏一樣有金幣。\n之後想再看一次，按左下角這顆「教學」。"],
]
## 各個畫面自己的說明：第一次進那個畫面才跳出來，看過（或跳過）就記在 prof.guides，不再出現。格式同上。
## menu 那一組等打過第一場才出現（一開始的導覽已經在主畫面講過了）。
const TUT_PAGES := {
	menu = [
		["menu", Rect2(46, 164, 302, 162), "每日任務",
			"按「每日任務」會跳出今天的三個任務，做完回來按「領取」拿金幣和食物屑屑；不喜歡的任務每天可以換一個。有獎勵可以領的時候，按鈕右上角會有紅色的數字。\n下面的「夜市紀錄」看戰績和成就。「夜市服務處」右邊的小齒輪是設定，可以調音量和對戰速度。"],
		["menu", Rect2(900, 10, 368, 58), "金幣和食物屑屑",
			"金幣：對戰、任務、每日簽到都會給，用來抽卡包和連線押注。\n食物屑屑：抽到重複的卡時會拿到，可以換還沒有的卡、會動的卡面和頭像。"],
	],
	prep = [
		["prep", Rect2(14, 100, 1252, 350), "六位攤販",
			"六位攤販打法都不一樣：有的靠法術燒、有的鋪滿場、有的拖到後期。卡片上寫著他的打法和攤販能力。\n要派誰出戰，等開打前再選。"],
		["prep", Rect2(14, 448, 1252, 146), "每位攤販的牌組",
			"每位攤販各有自己的牌組，要放滿 {N} 張才能出戰。一開始已經幫你排好了。\n按「編排牌組」進去調整。想多排幾副就按「換牌組」：可以取名字，也可以用代碼跟朋友交換牌組。"],
	],
	editor = [
		["editor", Rect2(12, 70, 928, 638), "卡片庫",
			"左邊是所有能放的卡。你有的排在前面，點一下就放進牌組；排在後面、暗暗的是還沒抽到的。\n卡片下面寫著已經放了幾張。想看清楚效果：滑鼠移上去，或用手指按住不放。\n最下面一排可以只看手下、法術或領域，也可以只看某幾種費用。"],
		["editor", Rect2(492, 10, 366, 58), "共用卡和專用卡",
			"共用卡每位攤販都能放；專用卡只有這位攤販能用，通常是他打法的核心。\n按這兩個鈕切換。"],
		["editor", Rect2(940, 66, 330, 650), "牌組裡的牌",
			"右邊是已經放進牌組的牌，點一列就拿掉一張。\n上面的長條是銅板曲線：便宜的牌太少，前幾回合會沒牌可出。\n同一張最多 2 張，傳說和頂級最多 1 張。懶得排就按「自動補滿」。排好按左上角的「完成」。"],
	],
	shop = [
		["shop", Rect2(450, 78, 808, 298), "卡包貨架",
			"所有的卡包系列都排在貨架上，點一包就選它。一包 {COST} 金幣、{SIZE} 張卡，至少一張稀有以上。\n買了之後點一下卡包把它撕開，再一張一張翻。\n抽到的新卡要到「夜市備攤」放進牌組才用得到。"],
		["shop", Rect2(450, 374, 808, 248), "稀有度、機率和抽卡",
			"這裡是選到那一包的介紹，還有五種稀有度的抽中機率和你收了幾種。越稀有越難抽到。\n同一種稀有度裡，還沒收滿的卡會先出現；全部收滿才會抽到重複的，重複的自動換成金幣和食物屑屑。\n連續好幾包沒出傳說會有保底。完整的說明按「抽卡規則」。"],
		["shop", Rect2(16, 66, 432, 558), "服務處的大嘴鳥",
			"大嘴鳥會跟你說現在的狀況：金幣夠不夠、快不快到保底、選到的那一包還差幾種。點點牠，牠會跟你說小撇步。\n櫃台上的「卡片圖鑑」可以看每一張卡；「屑屑兌換所」用食物屑屑換還沒有的卡、會動的卡面和攤販頭像。"],
	],
	solo = [
		["solo", Rect2(58, 118, 1164, 342), "電腦對戰：四種難度",
			"先從「簡單」開始熟悉。打贏拿金幣，輸了也有安慰獎；連勝的話獎金還會加成。\n最右邊的難度要先打贏一次「困難」才會開放。"],
		["solo", Rect2(58, 464, 1164, 116), "今日特別場",
			"每天換一條特別規則，雙方都一樣。當天第一次打贏有額外獎勵。"],
	],
}
const TUT_SCREEN := {menu = "主畫面", prep = "夜市備攤", editor = "編排牌組", shop = "抽卡包", solo = "電腦對戰"}
## 練習賽開打後的說明：只有一格，其他的靠左下角的新手提示（COACH）邊打邊教。格式同上（畫面那一格不用）。
const TUT_BATTLE := [
	["", null, "練習賽開始！",
		"把對手攤販的生命打到 0 就贏了。對手是簡單的電腦，輸了也沒關係。\n擂台左下角會出現【新手提示】，照著做一遍：出牌、攻擊、用攤販能力、結束回合。\n任何卡片或手下，滑鼠移上去（手機按住不放）都能放大看效果。想放棄可以按左上角的「離開」。"],
]
var tut_layer: Control            # 新手教學的暗幕和說明框，蓋在所有畫面上面
var tut: Dictionary = {}          # 正在進行的教學：{steps, i 第幾步, kind tour|battle, scr 目前畫的畫面, box 說明框的位置}
var tut_match := false            # 這一局是教學的練習賽
var tut_auto := false             # 第一次玩要不要自動開始教學（帶測試參數啟動時不要）
var crumb_need := false           # 屑屑兌換所只看還沒有的卡
var crumb_tab := "heroes"         # 屑屑兌換所正在看哪一頁
var fancy_arm: Dictionary = {}    # 兌換卡面要點兩下：第一下記在這裡
var result_lines: Array = []      # 結算畫面的獎勵明細：[[文字, 顏色], ...]
var nudge_up := false             # 這一局打完要提醒「可以改打普通了」
var xp_gain: Dictionary = {}      # 這一局拿到的熟練度：{hero, xp, before, after}
var ach_seen: Dictionary = {}     # 已經提示過「達成了」的成就
var ach_note := ""                # 回主選單時要顯示一次的成就提示
var rec_page := 0
var rec_tab := "ach"             # 夜市紀錄右邊正在看：ach 成就｜collect 收藏家｜titles 稱號
var rec_note := ""                # 領收藏獎勵之後顯示一次的提示
var look_page := {}               # 換外觀：每一排看到第幾頁
var peer_emote_ms := 0            # 連線對手上一次喊話的時間
var settling := false             # 正在結算：這時完成的任務不另外跳提示
var meta_on := true               # 任務、獎金加成算不算（開發用的測試模式預設不算，個別測試再打開）


# ============================================================ 啟動

func _ready() -> void:
	randomize()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = mk_font(500)
	font_bold = mk_font(800)
	net = NET.new()
	add_child(net)
	audio = AUDIO.new()
	add_child(audio)
	fancy_mat = ShaderMaterial.new()
	fancy_mat.shader = FANCY_SHADER
	net.opened.connect(_on_net_opened)
	net.closed.connect(_on_net_closed)
	net.message.connect(_on_net_message)
	if not OS.get_cmdline_user_args().has("--uitest"):   # 介面測試用自己的假卡，結果才不會跟著工作室的內容變
		custom_warnings = DB.load_custom()   # 卡牌工作室做的自訂卡
	for w in custom_warnings:
		push_warning(w)
	save_enabled = OS.get_cmdline_user_args().is_empty()   # 帶測試參數啟動時，用全新的資料、不動到玩家的存檔
	meta_on = save_enabled
	tut_auto = save_enabled
	load_profile()
	apply_options()
	check_achs(true)   # 之前就達成的成就不用再提示一次
	cloud = CLOUD.new()
	add_child(cloud)
	acct_on = save_enabled
	cloud.keep = save_enabled
	cloud.load_session()
	if cloud_on():
		cloud_boot = true
		cloud_boot_sync.call_deferred()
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
	stage_base = ((size - Vector2(W, H)) / 2).floor()
	stage.position = stage_base
	if rotate_lbl != null:
		rotate_lbl.visible = size.y > size.x * 1.05   # 直拿手機：提醒轉成橫向
		rotate_lbl.position = Vector2(0, maxf(0.0, stage.position.y - 250))
		rotate_lbl.size = Vector2(size.x, 230)


func _process(dt: float) -> void:
	var now_usec := Time.get_ticks_usec()
	var real_dt := clampf((now_usec - feel_usec) / 1000000.0, 0.0, 0.5)   # 實際經過的時間：頓住（time_scale 很小）或畫面更新變慢的時候，震動照常消退
	feel_usec = now_usec
	if cloud_push_at != 0 and Time.get_ticks_msec() >= cloud_push_at:
		cloud_push()
	bulbs_tick()
	soft_tick()
	if trauma > 0.0:
		trauma = maxf(0.0, trauma - SHAKE_DECAY * real_dt)
		var amp := trauma * trauma * SHAKE_STRENGTH
		stage.position = stage_base + (SHAKE_MAX * Vector2(randf_range(-1, 1), randf_range(-1, 1)) * amp).round()
	elif stage.position != stage_base:
		stage.position = stage_base
	if arrow != null and sel.get("targets") != null:
		var hu := char_under_mouse(sel.targets)
		if hu != hover_uid:
			hover_uid = hu
			if hu != 0:
				snd("card_hover", 0.7, 1.4)
		arrow.queue_redraw()
	elif hover_uid != 0:
		hover_uid = 0
	if hitstop_until > 0 and Time.get_ticks_msec() >= hitstop_until:
		hitstop_until = 0
		Engine.time_scale = 1.0
	if quit_armed_ms > 0 and Time.get_ticks_msec() - quit_armed_ms >= 3000:
		quit_armed_ms = 0
		quit_btn.text = "離開"
	var tick := Time.get_ticks_msec() * ANIM_FPS / 1000
	if tick != anim_tick:
		anim_tick = tick
		mood_frame()
		glow_frame()
		for at in anim_cache.values():
			if at != null:
				_anim_region(at)
		clerk_frame()
	if net_mode != "":
		net_tick()
		clock_tick(dt)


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


## 深色的大框會自動換成夜市招牌風的木框（見 ui_kind）；raw＝照給的樣式畫，不要換。
func panel(parent: Node, rect: Rect2, style: StyleBox, raw: bool = false) -> Panel:
	var p := Panel.new()
	p.position = rect.position
	p.size = rect.size
	var kind := "" if raw else ui_kind(rect.size, style)
	p.add_theme_stylebox_override("panel", ui_box(kind) if kind != "" else style)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	if kind == "window":
		for n in ui_bulbs(p, rect.size + Vector2(UI_GROW * 2, UI_GROW + UI_GROW_TOP), true):
			n.position = Vector2(-UI_GROW, -UI_GROW_TOP)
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


## ── 網頁版的中文換行 ──
## 網頁版沒有帶斷行的資料（帶的話每次更新要多下載 4MB），文字只會在空白的地方換行：
## 「（最多 10 枚），用銅板…」會在 10 後面就換行，後面一長串中文再硬切，版面很零碎。
## 所以在可以換行的地方自己塞看不見的零寬空白，換行的位置就跟電腦版差不多（標點不放行首、上引號不放行尾、數字不拆開）。
const ZW := "\u200b"
const NO_LINE_START := "，。、；：？！）」』】〉》…—～％／%,.;:?!)]}/"
const NO_LINE_END := "（「『【〈《([{"
var soft_wrap := OS.has_feature("web")


func soft_wide(c: String) -> bool:   # 中文字、注音、全形標點這一類
	return c.unicode_at(0) >= 0x2E80


func soft_breaks(text: String) -> String:
	var out := PackedStringArray()
	var n := text.length()
	for i in n:
		var c := text[i]
		if c == ZW:
			continue
		out.append(c)
		var j := i + 1
		while j < n and text[j] == ZW:
			j += 1
		if j >= n:
			break
		var d := text[j]
		if c == " " or d == " " or c == "\n" or d == "\n" or not (soft_wide(c) or soft_wide(d)):
			continue
		if NO_LINE_START.contains(d) or NO_LINE_END.contains(c):
			continue
		out.append(ZW)
	return "".join(out)


func soft_text(text: String) -> String:
	return soft_breaks(text) if soft_wrap else text


## 會換行的標籤後來被改了字：補上換行的位置。只有網頁版在跑。
func soft_tick() -> void:
	if not soft_wrap:
		return
	for l in get_tree().get_nodes_in_group("soft_wrap"):
		if l.text != l.get_meta("soft"):
			l.text = soft_breaks(l.text)
			l.set_meta("soft", l.text)


func wrap_label(parent: Node, rect: Rect2, text: String, fsize: int, color: Color, align: int = HORIZONTAL_ALIGNMENT_CENTER, valign: int = VERTICAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(rect.size.x, 0)
	l.size = rect.size
	l.text = soft_text(text)
	if soft_wrap:   # 之後有人改這個標籤的字，soft_tick() 會再補一次
		l.set_meta("soft", l.text)
		l.add_to_group("soft_wrap")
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


## 畫一個齒輪（設定的圖示）：八個齒加一個圓環，r 是齒尖到中心的距離。
func gear_icon(parent: Node, center: Vector2, r: float, col: Color) -> Control:
	var g := plain(parent, Rect2(center - Vector2(r, r), Vector2(r, r) * 2.0))
	g.draw.connect(func() -> void:
		var c := Vector2(r, r)
		for i in 8:
			var d := Vector2.from_angle(TAU * i / 8.0)
			var n := d.orthogonal()
			g.draw_colored_polygon(PackedVector2Array([c + d * r * 0.55 + n * r * 0.25, c + d * r + n * r * 0.16,
				c + d * r - n * r * 0.16, c + d * r * 0.55 - n * r * 0.25]), col)
		g.draw_arc(c, r * 0.5, 0.0, TAU, 40, col, r * 0.44, true))
	return g


func mk_button(parent: Node, rect: Rect2, text: String, fsize: int, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_override("font", font_bold)
	b.add_theme_font_size_override("font_size", fsize)
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(key, INK)
	b.add_theme_color_override("font_disabled_color", Color("8a8296"))
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	b.pressed.connect(_btn_sound.bind(b))   # 接在後面：按下去如果開了視窗、切了分頁，就改響那個聲音
	parent.add_child(b)
	b.position = rect.position
	b.size = rect.size
	style_button(b, COIN)   # 要先有大小：樣式看按鈕多大來挑
	return b


## 按鈕按下去的聲音：一般是「喀」；返回、關閉、取消這一類是往下掉的「咚」。
## 這一格已經響過開視窗、切分頁的聲音（ui_snd）就不再疊一聲。
func _btn_sound(b: Button) -> void:
	if ui_snd_frame == Engine.get_process_frames():
		return
	var back: bool = is_instance_valid(b) and (BACK_WORDS.has(b.text) or b.text.begins_with("離開") or b.text.begins_with("回"))
	snd("ui_back" if back else "ui_click")


## 介面自己的聲音（開視窗 ui_open、切分頁和翻頁 ui_tab）：記下這一格響過了，按鈕本來的「喀」就讓給它。
func ui_snd(sound: String) -> void:
	ui_snd_frame = Engine.get_process_frames()
	snd(sound)


## 按鈕的樣子：底色不變，加上像素的立體邊（上亮下暗、兩階圓角）。又寬又扁的大按鈕（主選單的入口）是木框裡一塊漆板。
## 太小、放不下立體邊的按鈕維持原本的圓角純色。
func style_button(b: Button, base: Color) -> void:
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	if b.size.x < 44.0 or b.size.y < 36.0 or base.a < 0.99 or ui_box_cache.size() > 900:   # 最後一項：顏色多到離譜（不該發生）就別再做新的圖
		b.add_theme_stylebox_override("normal", sb(base, INK, 3, 14, Color(0, 0, 0, 0.4), 4))
		b.add_theme_stylebox_override("hover", sb(base.lightened(0.25), INK, 3, 14, Color(0, 0, 0, 0.4), 4))
		b.add_theme_stylebox_override("pressed", sb(base.darkened(0.15), INK, 3, 14))
		b.add_theme_stylebox_override("disabled", sb(Color("4a4260"), Color("2a2440"), 3, 14))
		return
	# 木框漆板：又寬又扁的大按鈕（主選單的入口），和大塊的選項（難度、加持這一類）
	var kind := "face" if ((b.size.x >= 300.0 and b.size.y >= 56.0) or (b.size.x >= 150.0 and b.size.y >= 150.0)) else "btn"
	b.add_theme_stylebox_override("normal", ui_box(kind, base))
	b.add_theme_stylebox_override("hover", ui_box(kind, base.lightened(0.25)))
	b.add_theme_stylebox_override("pressed", ui_box(kind, base.darkened(0.15)))
	b.add_theme_stylebox_override("disabled", ui_box(kind, Color("4a4260")))


# ---- 夜市招牌風的邊框和底圖（圖在 art/ui，用 tools/gen_ui.py 產生）

## 九宮格的邊界：左、上、右、下（圖已經放大過，這裡是畫面上的像素）。btn、face 最下面 3 像素是影子，畫在按鈕的範圍外面。
const UI_BOX := {
	window = [15, 21, 15, 15], sign = [15, 21, 15, 15], bulbs_a = [15, 21, 15, 15], bulbs_b = [15, 21, 15, 15],
	board = [15, 15, 15, 15], board_soft = [15, 15, 15, 15], paper = [9, 9, 9, 9], plank = [12, 0, 12, 0], btn = [12, 12, 12, 15], face = [15, 15, 15, 18],
}
const UI_GROW := 6.0       # 木框往外長多少
const UI_GROW_TOP := 12.0  # 有燈泡的那一邊（上面）往外長多少
const BULB_MS := 600   # 招牌上的燈泡多久換一次邊（跑馬燈）
var ui_tex_cache := {}
var ui_box_cache := {}
var bulb_phase := -1


func ui_tex(name_: String) -> Texture2D:
	if not ui_tex_cache.has(name_):
		var path := "res://art/ui/%s.png" % name_
		ui_tex_cache[name_] = load(path) if ResourceLoader.exists(path) else null
	return ui_tex_cache[name_]


## 把圖上灰色的地方換成 col：200 是原色，比 200 亮的往白色靠，比 200 暗的變暗；木頭和墨線不動。
func ui_tinted(name_: String, col: Color) -> Texture2D:
	var key := "%s#%s" % [name_, col.to_html(false)]
	if not ui_tex_cache.has(key):
		var src := ui_tex(name_)
		if src == null:
			return null
		var im: Image = src.get_image()
		if im.is_compressed():
			im.decompress()
		im.convert(Image.FORMAT_RGBA8)
		for y in im.get_height():
			for x in im.get_width():
				var c := im.get_pixel(x, y)
				if c.a > 0.99 and absf(c.r - c.g) < 0.004 and absf(c.g - c.b) < 0.004 and c.r > 0.3:
					var v := c.r * 255.0
					var out := col.lerp(Color.WHITE, (v - 200.0) / 55.0 * 0.55) if v >= 200.0 else col.darkened(1.0 - v / 200.0)
					out.a = 1.0
					im.set_pixel(x, y, out)
		ui_tex_cache[key] = ImageTexture.create_from_image(im)
	return ui_tex_cache[key]


## 九宮格的樣式。tint：可以染色的圖（btn、face）要染成什麼顏色。同一種只做一份，大家共用。
func ui_box(name_: String, tint: Color = NO_COLOR) -> StyleBox:
	var key := name_ if tint.a == 0.0 else "%s#%s" % [name_, tint.to_html(false)]
	if not ui_box_cache.has(key):
		var tex := ui_tex(name_) if tint.a == 0.0 else ui_tinted(name_, tint)
		if tex == null:   # 圖不在：退回純色
			ui_box_cache[key] = sb(tint if tint.a > 0.0 else Color("241a3d"), INK, 3, 14)
		else:
			var s := StyleBoxTexture.new()
			s.texture = tex
			var m: Array = UI_BOX[name_]
			s.texture_margin_left = m[0]
			s.texture_margin_top = m[1]
			s.texture_margin_right = m[2]
			s.texture_margin_bottom = m[3]
			if name_ in ["btn", "face"]:
				s.expand_margin_bottom = 3.0
			else:
				# 木框比原本的細邊粗：往外長，裡面的東西才不會被框壓到
				s.set_expand_margin_all(UI_GROW)
				if name_ == "window":
					s.expand_margin_top = UI_GROW_TOP   # 中間的帆布紋是重複鋪的；有燈泡的要剛好鋪滿整數組
				# 中間的帆布紋照原本的大小重複鋪（拉寬的話一格一格的接縫看得出來）；燈泡另外疊一層，見 ui_bulbs
				s.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
				s.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
			ui_box_cache[key] = s
	return ui_box_cache[key]


## 一塊九宮格的圖（疊在別的東西上面用）。
func ui_patch(parent: Node, rect: Rect2, name_: String) -> NinePatchRect:
	var n := NinePatchRect.new()
	n.texture = ui_tex(name_)
	var m: Array = UI_BOX[name_]
	n.patch_margin_left = m[0]
	n.patch_margin_top = m[1]
	n.patch_margin_right = m[2]
	n.patch_margin_bottom = m[3]
	if name_ in ["sign", "bulbs_a", "bulbs_b"]:
		n.axis_stretch_horizontal = NinePatchRect.AXIS_STRETCH_MODE_TILE_FIT
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(n)
	n.position = rect.position
	n.size = rect.size
	return n


## 招牌上緣那一排會輪流亮的燈泡。回傳兩層（單數顆、雙數顆）。frame：先疊一層有燈泡的木框（彈出視窗的底沒有畫燈泡）。
func ui_bulbs(parent: Node, size: Vector2, frame: bool = false) -> Array:
	var out: Array = []
	if frame:
		ui_patch(parent, Rect2(Vector2.ZERO, size), "sign").position = Vector2(-UI_GROW, -UI_GROW_TOP)
	for i in 2:
		var n := ui_patch(parent, Rect2(Vector2.ZERO, size), "bulbs_" + "ab"[i])
		n.add_to_group("ui_bulbs_" + "ab"[i])
		n.modulate.a = bulb_alpha(i, n)
		out.append(n)
	return out


func bulb_alpha(which: int, n: Node) -> float:
	if n.has_meta("hot") or not prof.opt.anim:   # 滑鼠移上去：全亮；關掉動態：全亮不閃
		return 1.0
	return 1.0 if which == maxi(bulb_phase, 0) else 0.22


## 跑馬燈：每 BULB_MS 換一邊亮。
func bulbs_tick() -> void:
	var ph := int(Time.get_ticks_msec() / BULB_MS) % 2
	if ph == bulb_phase:
		return
	bulb_phase = ph
	for i in 2:
		for n in get_tree().get_nodes_in_group("ui_bulbs_" + "ab"[i]):
			n.modulate.a = bulb_alpha(i, n)


## 這塊框要不要換成招牌風：深色、有金邊或墨線邊、圓角的大框才換。有陰影的大視窗（彈出視窗）用有燈泡的 window，其他用 board。
func ui_kind(size: Vector2, style: StyleBox) -> String:
	if not (style is StyleBoxFlat) or size.x < 240.0 or size.y < 90.0:
		return ""
	var f: StyleBoxFlat = style
	var c := f.bg_color
	if c.a < 0.35 or c.v > 0.32 or f.border_width_left < 2 or f.corner_radius_top_left < 10:
		return ""
	var bc := f.border_color
	var goldish: bool = absf(bc.r - GOLD.r) < 0.06 and absf(bc.g - GOLD.g) < 0.06 and absf(bc.b - GOLD.b) < 0.06
	if not goldish and bc.v > 0.3:   # 邊的顏色有別的意思（哪一邊、選到了沒），不要蓋掉
		return ""
	if c.a < 0.6:   # 原本就半透明的說明框：金邊的才換，用淡一點的板子
		return "board_soft" if goldish else ""
	if f.border_width_left >= 3 and f.corner_radius_top_left >= 18 and size.x >= 300.0 and size.y >= 200.0:
		return "window"
	return "board"


func art_tex(img: String) -> Texture2D:
	img = DB.base_of(img)   # 黑白切升級過的卡用原本那張的圖
	if not tex_cache.has(img):
		var path := "res://art/%s.png" % img
		tex_cache[img] = load(path) if ResourceLoader.exists(path) else null
	return tex_cache[img]


## 頂級憨包的專屬背景（res://art/cardbg/，tools/gen_cardbg.py 畫的）。wide：鋪在牌桌上當登場舞台的寬版。
## 只有頂級卡有；還沒畫的頂級卡（之後在工作室做的）用通用的金光。
func scene_tex(id: String, wide: bool = false) -> Texture2D:
	id = DB.base_of(id)
	if not DB.CARDS.has(id) or DB.rar_of(id) < 4:
		return null
	var key := "cardbg/" + id + ("_wide" if wide else "")
	if not tex_cache.has(key):
		var path := "res://art/%s.png" % key
		if not ResourceLoader.exists(path):
			path = "res://art/cardbg/generic%s.png" % ("_wide" if wide else "")
		tex_cache[key] = load(path) if ResourceLoader.exists(path) else null
	return tex_cache[key]


## 登場動畫的舞台：把專屬背景的寬版鋪在牌桌上（桌布上面、手下下面），從中間往兩邊拉開。
func stage_open(id: String, k: float) -> Control:
	var tex := scene_tex(id, true)
	if tex == null:
		return null
	var inner := Rect2(12, 12, BOARD_RECT.size.x - 24, BOARD_RECT.size.y - 24)
	var clip := plain(table_box, inner)
	clip.clip_contents = true
	var pic := TextureRect.new()
	pic.texture = tex
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_SCALE
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.size = BOARD_RECT.size
	clip.add_child(pic)
	var lit := ColorRect.new()   # 拉開的那一下亮一下
	lit.color = Color(1, 0.96, 0.8, 0.55)
	lit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lit.set_anchors_preset(Control.PRESET_FULL_RECT)
	clip.add_child(lit)
	var edge := Panel.new()
	edge.add_theme_stylebox_override("panel", sb(NO_COLOR, Color(GOLD, 0.85), 3, 0))
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	edge.set_anchors_preset(Control.PRESET_FULL_RECT)
	clip.add_child(edge)
	clip.set_meta("inner", inner)
	stage_span(0.0, clip)
	var tw := clip.create_tween().set_parallel(true)
	tw.tween_method(stage_span.bind(clip), 0.0, 1.0, 0.45 * k).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(lit, "color:a", 0.0, 0.6 * k)
	return clip


## 舞台拉開到幾成（0～1；彈過頭的部分不超過牌桌）。
func stage_span(q: float, clip: Control) -> void:
	if not is_instance_valid(clip):
		return
	var inner: Rect2 = clip.get_meta("inner")
	var w := inner.size.x * clampf(q, 0.0, 1.0)
	clip.position.x = inner.get_center().x - w / 2
	clip.size.x = w
	(clip.get_child(0) as Control).position = Vector2(-clip.position.x, -inner.position.y)


func stage_close(clip: Control, k: float) -> void:
	if clip == null or not is_instance_valid(clip):
		return
	var tw := clip.create_tween()
	tw.tween_method(stage_span.bind(clip), 1.0, 0.0, 0.3 * k).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_callback(clip.queue_free)


## 動態卡面用的動畫圖（res://art/anim/<img>.png，8 欄 x 4 列、每格 32x32）。同一張圖共用一個 AtlasTexture，_process 每 1/8 秒換一格。
func anim_tex(img: String) -> AtlasTexture:
	img = DB.base_of(img)
	if not anim_cache.has(img):
		var path := "res://art/anim/%s.png" % img
		var at: AtlasTexture = null
		if ResourceLoader.exists(path):
			at = AtlasTexture.new()
			at.atlas = load(path)
			at.filter_clip = true
			at.set_meta("off", absi(hash(img)) % ANIM_FRAMES)   # 每張圖從不同格開始，整排卡片才不會同時眨眼
			_anim_region(at)
		anim_cache[img] = at
	return anim_cache[img]


func _anim_region(at: AtlasTexture) -> void:
	var f: int = (maxi(anim_tick, 0) + int(at.get_meta("off"))) % ANIM_FRAMES
	var fs: Vector2 = at.get_meta("fs", Vector2(32, 32))
	at.region = Rect2((f % ANIM_COLS) * fs.x, (f / ANIM_COLS) * fs.y, fs.x, fs.y)


## 卡包封面：一包夜市零食袋。袋身（灰階）用系列的顏色去染，上面疊一層會動的圖（art/pack，由 tools/gen_packs.py 畫）。
## k 是放大倍率（整數才不會糊）；回傳的 Control 大小是 PACK_ART * k，系列名寫在緞帶上。
func pack_node(parent: Node, pos: Vector2, ser: Dictionary, k: int = 3) -> Control:
	var box := plain(parent, Rect2(pos, PACK_ART * k))
	box.pivot_offset = PACK_ART * k / 2
	var cover: String = DB.cover_of(ser)
	var key := "pack/" + cover
	if not anim_cache.has(key):
		var path := "res://art/pack/%s.png" % cover
		var at: AtlasTexture = null
		if ResourceLoader.exists(path):
			at = AtlasTexture.new()
			at.atlas = load(path)
			at.filter_clip = true
			at.set_meta("off", 0)
			at.set_meta("fs", PACK_ART)
			_anim_region(at)
		anim_cache[key] = at
	var body_tex := art_tex("pack/body")
	if body_tex == null or anim_cache[key] == null:
		# 沒有封面圖（不該發生）：退回用色塊
		panel(box, Rect2(Vector2.ZERO, PACK_ART * k), sb(Color(ser.color), INK, 4, 16))
	else:
		for layer in [[body_tex, Color(ser.color).lerp(Color.WHITE, 0.12)], [anim_cache[key], Color.WHITE]]:
			var t := TextureRect.new()
			t.texture = layer[0]
			t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			t.stretch_mode = TextureRect.STRETCH_SCALE
			t.mouse_filter = Control.MOUSE_FILTER_IGNORE
			t.modulate = layer[1]
			box.add_child(t)
			t.position = Vector2.ZERO
			t.size = PACK_ART * k
	var sname: String = ser.name
	var nl := label(box, Rect2(4 * k, 64 * k, 56 * k, 10 * k), sname, clampi(roundi(52.0 * k / maxi(1, sname.length())), 11, 7 * k), CREAM, true)
	nl.add_theme_constant_override("outline_size", 4)
	nl.add_theme_color_override("font_outline_color", INK)
	return box


## 放一張像素圖（res://art/<img>.png）；找不到圖時退回用 emoji。
## fancy 不是空字串就播動畫；"plain" 以外的值另外在旁邊飄小粒子（值是粒子的種類）。
func art_node(parent: Node, rect: Rect2, img: String, fallback: String, fsize: int, fancy: String = "") -> Control:
	var tex := art_tex(img)
	if tex == null and DB.CARDS.has(img):
		tex = art_tex("placeholder")   # 還沒畫圖的自訂卡：先用暫代圖
	if tex == null:
		return label(parent, rect, fallback, fsize, Color.WHITE)
	var moving: AtlasTexture = anim_tex(img) if fancy != "" else null
	var t := TextureRect.new()
	t.texture = moving if moving != null else tex
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t)
	t.position = rect.position
	t.size = rect.size
	if fancy != "" and moving == null:
		t.material = fancy_mat   # 還沒有動畫圖的（例如剛做好的自訂卡）：退回用 shader 讓它呼吸、掃光
	if fancy != "" and fancy != "plain":
		# 動態卡面／頭像：旁邊飄著小粒子（見 fx.gd 的 Ambient）
		var amb := FX.Ambient.new()
		amb.kind = fancy
		amb.count = 5 if fancy == "star" else 8
		amb.px = maxf(2.0, rect.size.x / 30.0)
		parent.add_child(amb)
		amb.position = rect.position
		amb.size = rect.size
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

## 直接壓在夜市背景上的小字：加一圈深色的邊，燈火再亮也看得清楚。
func on_bg(l: Label) -> Label:
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color("120c24"))
	return l


## 這一場對戰放哪一首。
func battle_track(boss: bool, opts: Dictionary) -> String:
	if boss or opts.get("big", false) == true:
		return "music_boss"
	return str(MODE_MUSIC.get(str(G.get("mode", "")), "music_battle"))


## 鋪一張夜市背景：底圖、兩層各自會閃的光暈、最上面一層壓暗用的顏色（回傳這一層，要調濃淡就改它的透明度）。
## 圖是 320x180 的像素圖，放大四倍。沒有圖（還沒匯入）就什麼都不鋪。
func add_backdrop(parent: Node, name_: String, dim: float) -> ColorRect:
	var base_path := "res://art/bg/%s.png" % name_
	if ResourceLoader.exists(base_path):
		for suffix in ["", "_glow_a", "_glow_b"]:
			var path := "res://art/bg/%s%s.png" % [name_, suffix]
			if not ResourceLoader.exists(path):
				continue
			var t := TextureRect.new()
			t.texture = load(path)
			t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			t.stretch_mode = TextureRect.STRETCH_SCALE
			t.size = Vector2(W, H)
			t.mouse_filter = Control.MOUSE_FILTER_IGNORE
			parent.add_child(t)
			if suffix != "":
				bg_glows.append([t, bg_glows.size() * 2.3])
	var tint := ColorRect.new()
	tint.color = Color(0.05, 0.04, 0.11, dim)
	tint.size = Vector2(W, H)
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(tint)
	return tint


## 背景的燈一階一階地變亮變暗（每秒 8 格，跟動態卡面一樣不做平滑的淡入淡出）。
func glow_frame() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for g in bg_glows:
		var node: TextureRect = g[0]
		if node.is_visible_in_tree():
			var wave := sin(t * 1.7 + float(g[1])) * 0.6 + sin(t * 4.1 + float(g[1]) * 1.9) * 0.4
			node.modulate.a = [0.55, 0.7, 0.85, 1.0][clampi(int((wave + 1.0) * 2.0), 0, 3)]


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

	# 夜市：擂台四周的攤位和圍觀的人（圖由 tools/gen_bg.py 畫）
	add_backdrop(stage, "arena", BG_ARENA_DIM)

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
	table_box = plain(stage, BOARD_RECT)
	panel(stage, Rect2(BOARD_RECT.position.x + 24, mid.y - 1, BOARD_RECT.size.x - 48, 2), sb(Color(GOLD, 0.3)))
	var chars := ["憨", "包", "擂", "台"]
	for i in 4:
		var cx := mid.x + (i - 1.5) * 220.0
		panel(stage, Rect2(cx - 16, mid.y - 12, 32, 24), sb(Color("5c1b28")))
		label(stage, Rect2(cx - 20, mid.y - 14, 40, 28), chars[i], 16, Color(GOLD, 0.7), true)
	field_box = plain(stage, BOARD_RECT)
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
	mode_lbl = label(stage, Rect2(96, 34, 400, 34), "", 12, GREEN, true, HORIZONTAL_ALIGNMENT_LEFT)
	mode_lbl.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	mode_lbl.visible = false
	style_button(quit_btn, Color("c9c2dd"))
	style_button(mk_button(stage, Rect2(8, 76, 76, 34), "設定", 14, show_options), Color("c9c2dd"))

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

	coach_lbl = wrap_label(stage, Rect2(14, 464, 392, 104), "", 14, INK, HORIZONTAL_ALIGNMENT_LEFT)   # 場地和手牌中間的空位，不擋牌
	var cs := sb(Color("fff1b8"), INK, 3, 14, Color(0, 0, 0, 0.45), 6)
	cs.set_content_margin_all(12)
	coach_lbl.add_theme_stylebox_override("normal", cs)
	coach_lbl.visible = false
	deck_boxes[0].mouse_filter = Control.MOUSE_FILTER_STOP
	deck_boxes[0].mouse_entered.connect(show_deck_tip)
	deck_boxes[0].mouse_exited.connect(hide_deck_tip)
	deck_boxes[0].gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			if deck_tip.visible:
				hide_deck_tip()
			else:
				show_deck_tip())

	arrow = plain(stage, Rect2(0, 0, W, H))
	arrow.draw.connect(_draw_arrow)
	deck_tip = plain(stage, Rect2(806, 96, 290, 500))
	deck_tip.visible = false
	fx = plain(stage, Rect2(0, 0, W, H))
	preview = plain(stage, Rect2(0, 0, 10, 10))
	preview.visible = false
	reveal_box = plain(stage, Rect2(112, 168, 186, 264))
	reveal_box.visible = false

	banner_bg = panel(stage, Rect2(0, 256, W, 84), sb(Color(0.08, 0.05, 0.14, 0.88), GOLD, 3, 0))
	banner_bg.pivot_offset = Vector2(W / 2, 42)
	banner_bg.visible = false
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
	menu_tint = add_backdrop(start_layer.get_child(0), "menu", BG_MENU_DIM)   # 放在底色那一塊裡面：換頁清畫面的時候不會被清掉
	pick_layer = overlay()
	mull_layer = overlay()
	over_layer = overlay()
	lobby_layer = overlay()
	opt_layer = overlay()
	(start_layer.get_child(0) as ColorRect).color.a = 1.0   # 選單畫面不透出後面的牌桌
	stage.move_child(preview, -1)   # 放大的卡面要蓋在選單上面
	tut_layer = plain(stage, Rect2(0, 0, W, H), Control.MOUSE_FILTER_STOP)   # 教學進行中，底下的畫面看得到、點不到
	tut_layer.visible = false

	intro_layer = plain(stage, Rect2(0, 0, W, H), Control.MOUSE_FILTER_STOP)
	intro_layer.visible = false
	intro_layer.gui_input.connect(_intro_skip)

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
		level = 1, solo_wins = [0, 0, 0, 0],   # level：上次選的難度；solo_wins：每個難度贏過幾場
		crumbs = 0, fancy = {heroes = {}, cards = {}}, pity = 0,   # 食物屑屑、兌換過的動態頭像／卡面、幾包沒開到傳說
		opt = {music = 0.6, sfx = 0.8, fast = false, shake = true, anim = true, flash = true, show = true},
		login = {day = "", n = 0}, quests = {day = "", list = [], rerolled = false}, first_win = "", streak = 0,
		special_day = "", tips = {}, tutor = false,   # 今天的特別場贏過了沒；看過的新手提示；新手教學看過了沒
		guides = {},   # 哪幾個畫面自己的說明看過了（TUT_PAGES 的代號）
		tickets = 0,   # 卡包券：戰役第一次過關送的，到夜市服務處抽卡包時先用券、不花金幣
		cut = {on = false},   # 夜市黑白切的進度（開始時用 cut_blank() 填滿）
		wheel = {on = false},   # 無盡夜市車輪戰的進度（開始時用 wheel_blank() 填滿）
		stats = {games = 0, wins = 0, losses = 0, hard_wins = 0, boss_wins = 0, online_games = 0, packs = 0, legends = 0,
			quests_done = 0, best_streak = 0, logins = 0, special_wins = 0, tour_clears = 0,   # tour_clears：收攤的夜市巡迴留下的，只給絕版稱號「巡迴霸主」用
			cut_best = 0, cut_runs = 0, cut_clears = 0, cut_spice = 0,
			wheel_best = 0, wheel_runs = 0, wheel_bosses = 0,   # 車輪戰：最遠過了幾關、挑戰幾次、打倒幾次大魔王
			quest_cards = 0, secret_flips = 0, picks = 0, season_best = 0},   # cut_spice：黑白切全破過的最高辣度＋1
		hero_xp = {}, hero_wins = {}, hero_games = {}, ach = {},
		title = "", season = {id = "", pts = 0, lv = 0},   # 掛著的稱號；這個月的夜市季：積分、領到第幾級
		extras = {},   # 另外拿到的外觀和稱號：「back:112」「title:s12」「title:c_系列」，「half:系列」是收集一半的獎勵領過了
		books = {},   # 每位攤販的牌組本 {at, list [{name, deck}…]}，正在用的那一副在 decks
		looks = {}, look_seen = {}, star_paid = {},   # 每位攤販換上的外觀 {frame, back, table}；看過幾級的獎勵；領過幾顆星的獎金
		cards_kept = {},   # 這台裝置不認得的自訂卡（還沒發布的）有幾張：先留著，免得雲端存檔在不同裝置之間來回時弄丟
		skins = {},   # 換上的卡片造型：卡片代號 → 造型代號（拿到的造型記在 extras 的「skin:代號」）
		story = {done = {}, fails = {}}}   # 明星夜市戰役和攤販外傳：每篇過了幾關；每一關（「哪一篇:關」）輸了幾次


## 讀存檔。存檔壞掉或缺東西時，用新玩家的資料補上，不會讓遊戲開不起來。
func load_profile() -> void:
	var data = null
	if save_enabled and FileAccess.file_exists(SAVE_PATH):
		var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
		data = JSON.parse_string(f.get_as_text()) if f != null else null
	apply_profile(data)


## 把一份存檔的內容（這台裝置的檔案，或雲端拿下來的）變成現在的玩家資料。
func apply_profile(data) -> void:
	prof = new_profile()
	if data is Dictionary:
		var coins = data.get("coins")
		if coins is float or coins is int:
			prof.coins = maxi(0, int(coins))
		var cards = data.get("cards")
		if cards is Dictionary:
			if data.get("cards_kept") is Dictionary:   # 之前不認得、先留著的：現在認得的話就放回收藏
				cards = cards.duplicate()
				for id in data.cards_kept:
					if not cards.has(id):
						cards[id] = data.cards_kept[id]
			for id in cards:
				var n = cards[id]
				if DB.CARDS.has(id) and DB.CARDS[id].has("rar") and (n is float or n is int):
					prof.cards[id] = maxi(owned(id), clampi(int(n), 0, DB.limit_of(id)))
				elif not DB.CARDS.has(id) and str(id).begins_with("c_") and (n is float or n is int) and prof.cards_kept.size() < 600:
					prof.cards_kept[str(id)] = clampi(int(n), 0, 9)
		var decks = data.get("decks")
		if decks is Dictionary:
			for hid in DB.HEROES:
				if decks.get(hid) is Array:
					prof.decks[hid] = clean_deck(hid, decks[hid])
		load_books(data.get("books"))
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
		load_extras(data)
		if not data.has("tickets"):   # 加卡包券之前的存檔：已經過關的戰役和外傳，補發一次
			var owed := 0
			for tid in prof.story.done:
				owed += STORY.packs_upto(str(tid), int(prof.story.done[tid]))
			if owed > 0:
				prof.tickets = owed
				menu_note = "戰役過關現在會送卡包券：之前過的關補發 %d 張，到夜市服務處免費抽卡包" % owed
	my_hero = prof.hero


## 讀每位攤販的牌組本。正在用的那一副以 prof.decks 為準（舊存檔只有這個）。
func load_books(src) -> void:
	if not (src is Dictionary):
		return
	for hid in DB.HEROES:
		var b = src.get(hid)
		if not (b is Dictionary) or not (b.get("list") is Array):
			continue
		var list: Array = []
		for d in b.list:
			if d is Dictionary and d.get("deck") is Array and list.size() < MAX_BOOK:
				list.append({name = clean_name(str(d.get("name", "")), "牌組 %d" % (list.size() + 1)), deck = clean_deck(hid, d.deck)})
		if not list.is_empty():
			prof.books[str(hid)] = {at = clampi(_num(b.get("at")), 0, list.size() - 1), list = list}
			book(str(hid))


func save_profile() -> void:
	save_local()
	cloud_touch()   # 登入中：過幾秒把進度傳上雲端


## 只寫這台裝置的存檔。
func save_local() -> void:
	prof.hero = my_hero
	if not save_enabled:
		return
	for hid in DB.HEROES:
		book(str(hid))   # 正在用的那一副同步回牌組本
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(prof))
		f.close()


## 讀進度系統的資料（屑屑、設定、任務、成就…）。每一項都檢查型別，壞掉的就留著預設值。
func load_extras(data: Dictionary) -> void:
	prof.crumbs = _num(data.get("crumbs"))
	prof.pity = _num(data.get("pity"))
	prof.tickets = clampi(_num(data.get("tickets")), 0, 9999)
	prof.streak = _num(data.get("streak"))
	prof.first_win = str(data.get("first_win", ""))
	prof.special_day = str(data.get("special_day", ""))
	for id in _keys(data.get("tips")):
		prof.tips[str(id)] = true
	prof.tutor = data.get("tutor") == true
	if data.get("guides") is Dictionary:
		for id in data.guides:
			if TUT_PAGES.has(str(id)):
				prof.guides[str(id)] = true
	elif prof.tutor or (data.get("stats") is Dictionary and _num(data.stats.get("games")) > 0):
		for id in TUT_PAGES:   # 加這個功能之前就在玩的人：當作都看過了
			prof.guides[str(id)] = true
	tour_refund(data.get("tour"))
	load_cut(data.get("cut"))
	load_wheel(data.get("wheel"))
	var fancy = data.get("fancy")
	if fancy is Dictionary:
		for hid in _keys(fancy.get("heroes")):
			if DB.HEROES.has(hid):
				prof.fancy.heroes[hid] = true
		for id in _keys(fancy.get("cards")):
			if DB.CARDS.has(id):
				prof.fancy.cards[id] = true
	var opt = data.get("opt")
	if opt is Dictionary:
		for k in ["music", "sfx"]:
			if opt.get(k) is float or opt.get(k) is int:
				prof.opt[k] = clampf(float(opt[k]), 0.0, 1.0)
		for k in ["fast", "shake", "anim", "flash", "show"]:
			if opt.get(k) is bool:
				prof.opt[k] = opt[k]
	var login = data.get("login")
	if login is Dictionary:
		prof.login = {day = str(login.get("day", "")), n = _num(login.get("n"))}
	var st = data.get("stats")
	if st is Dictionary:
		for k in prof.stats:
			prof.stats[k] = _num(st.get(k))
	for key in ["hero_xp", "hero_wins", "hero_games"]:
		var src = data.get(key)
		if src is Dictionary:
			for hid in src:
				if DB.HEROES.has(hid):
					prof[key][hid] = _num(src[hid])
	for key in ["look_seen", "star_paid"]:
		for hid in _keys(data.get(key)):
			if DB.HEROES.has(hid):
				prof[key][str(hid)] = _num(data[key][hid])
	for hid in _keys(data.get("looks")):
		if DB.HEROES.has(hid) and data.looks[hid] is Dictionary:
			prof.looks[str(hid)] = {}
			for k in ["frame", "back", "table"]:
				prof.looks[str(hid)][k] = _num(data.looks[hid].get(k))
	var tale = data.get("story")
	if tale is Dictionary:
		for hid in _keys(tale.get("done")):
			if not STORY.tale(str(hid)).is_empty():
				prof.story.done[str(hid)] = mini(_num(tale.done[hid]), STORY.stages(str(hid)).size())
		for k in _keys(tale.get("fails")):
			if not STORY.tale(str(k).get_slice(":", 0)).is_empty():
				prof.story.fails[str(k)] = _num(tale.fails[k])
	for id in _keys(data.get("ach")):
		if META.ACHS.any(func(a: Dictionary) -> bool: return str(a.id) == str(id)):   # 已經拿掉的成就不留
			prof.ach[str(id)] = true
	for k in _keys(data.get("extras")):
		prof.extras[str(k)] = true
	for cid in _keys(data.get("skins")):
		prof.skins[str(cid)] = str(data.skins[cid])
	prof.skins = my_skins()   # 沒拿到的、對不上卡片的造型不留
	var sea = data.get("season")
	if sea is Dictionary:
		prof.season = {id = str(sea.get("id", "")), pts = maxi(0, _num(sea.get("pts"))), lv = maxi(0, _num(sea.get("lv")))}
	if data.get("title") is String:
		prof.title = str(data.title)
	elif spice_done() > 0:   # 以前黑白切全破會自動掛稱號：幫他留著
		prof.title = "spice%d" % spice_done()
	var qs = data.get("quests")
	if qs is Dictionary and qs.get("list") is Array:
		var list: Array = []
		for q in qs.list:
			if q is Dictionary and META.QUESTS.has(str(q.get("id", ""))) and list.size() < META.QUEST_COUNT:
				var item := {id = str(q.id), n = _num(q.get("n")), got = q.get("got", false) == true}
				if item.id == "hero":
					var qh := str(q.get("hero", ""))
					item["hero"] = qh if DB.HEROES.has(qh) else str(DB.HEROES.keys()[0])
				list.append(item)
		prof.quests = {day = str(qs.get("day", "")), list = list, rerolled = qs.get("rerolled", false) == true}


## 夜市巡迴已經收攤了。舊存檔裡有一趟打到一半的：把入場費或累積的獎金（挑多的那個）退給玩家。
## 讀完之後存檔裡就沒有巡迴的進度了，所以只會退一次。
const OLD_TOUR_FEE := 500
const OLD_TOUR_POTS := [0, 150, 350, 600, 900, 1400, 2100, 3000, 4200]   # 過了幾攤累積多少
func tour_refund(tour) -> void:
	if not (tour is Dictionary) or tour.get("on", false) != true:
		return
	var back := maxi(OLD_TOUR_FEE, int(OLD_TOUR_POTS[clampi(_num(tour.get("stage")), 0, OLD_TOUR_POTS.size() - 1)]))
	prof.coins = int(prof.coins) + back
	menu_note = "夜市巡迴收攤了。你打到一半的那一趟，退還 %s 金幣。" % money(back)


## 讀回夜市黑白切的進度：卡片、攤販、加持、地圖都要對得上，不然就當作沒在玩。舊版（還沒有地圖）的進度會接著走地圖。
func load_cut(cut) -> void:
	if not (cut is Dictionary) or cut.get("on", false) != true or not DB.HEROES.has(str(cut.get("hero", ""))):
		return
	cut = _ints(cut)   # 存檔裡的數字讀進來都是小數；地圖的路口編號要是整數，不然 has() 會找不到、重開後沒有路可以走
	var hid := str(cut.hero)
	var c := cut_blank(hid)
	if cut.get("deck") is Array:
		for id in cut.deck:
			var sid := str(id)
			if DB.is_up(sid):
				sid = DB.upgrade(DB.base_of(sid), sid.get_slice("~", 1))   # 升級過的卡：重新做出來
			if sid != "" and DB.usable(DB.base_of(sid), hid) and c.deck.size() < DB.DECK_SIZE:
				c.deck.append(sid)
	if cut.get("boons") is Dictionary:
		for b in cut.boons:
			if META.boon_for(str(b), hid) and _num(cut.boons[b]) > 0:
				c.boons[str(b)] = mini(_num(cut.boons[b]), int(META.BOONS[str(b)].max))
	for k in ["offer", "pick"]:
		if cut.get(k) is Array:
			for x in cut[k]:
				if (k == "offer" and DB.usable(str(x), hid)) or (k == "pick" and META.boon_for(str(x), hid) and c.pick.size() < 2):
					c[k].append(str(x))
	c.why = str(cut.get("why", "start"))
	var ph := str(cut.get("phase", ""))
	c.phase = ph if ph in ["draft", "boons", "map"] else ("draft" if c.deck.size() < DB.DECK_SIZE else ("boons" if cut_boon_n_of(c.boons) < META.CUT_BOONS else "map"))
	for k in ["act", "floor", "ups", "rms", "wins", "change", "spice"]:
		if cut.has(k):
			c[k] = _num(cut[k])
	c.act = clampi(int(c.act), 0, META.CUT_ACTS.size() - 1)
	c.spice = clampi(int(c.spice), 0, META.CUT_SPICE.size() - 1)
	c.max_hp = clampi(_num(cut.get("max_hp", META.CUT_HP)), 1, 200)
	c.hp = clampi(_num(cut.get("hp", c.max_hp)), 1, int(c.max_hp))
	if cut.get("map") is Array and cut_map_ok(cut.map):
		c.map = cut.map.duplicate(true)
		c.at = clampi(_num(cut.get("at", -1)) if int(cut.get("at", -1)) >= 0 else -1, -1, c.map.size() - 1)
		if cut.get("path") is Array:
			for i in cut.path:
				if int(i) >= 0 and int(i) < c.map.size():
					c.path.append(int(i))
		c.boss = str(cut.get("boss", ""))
		if not DB.HEROES.has(c.boss) or c.boss == hid:
			c.boss = str(other_heroes(hid).pick_random())
		c.fight = cut.get("fight", false) == true and c.at >= 0 and str(c.map[c.at].t) in ["fight", "boss"]
		c.foe = str(cut.get("foe", ""))
		if cut.get("node") is Dictionary and str(cut.node.get("t", "")) in ["shop", "upgrade", "shrine", "event"]:
			c.node = cut.node.duplicate(true)
	if cut.get("next") is Dictionary:
		for k in cut.next:
			c.next[str(k)] = _num(cut.next[k]) if int(cut.next[k]) >= 0 else int(cut.next[k])
	if cut.get("seen") is Array:
		c.seen = cut.seen.duplicate()
	prof.cut = c
	cut_fix()


func cut_boon_n_of(boons: Dictionary) -> int:
	var n := 0
	for id in boons:
		n += int(boons[id])
	return n


## 存檔裡的地圖看起來對不對（每個路口都要有欄、排、種類，往下走的路口要存在）。
func cut_map_ok(m: Array) -> bool:
	if m.is_empty():
		return false
	for n in m:
		if not (n is Dictionary) or not META.CUT_NODES.has(str(n.get("t", ""))) or not (n.get("nx") is Array):
			return false
		for j in n.nx:
			if int(j) < 0 or int(j) >= m.size():
				return false
	return true


func _num(v) -> int:
	return maxi(0, int(v)) if (v is float or v is int) else 0


func _keys(v) -> Array:
	return v.keys() if v is Dictionary else []


func owned(id: String) -> int:
	return int(prof.cards.get(id, 0))


## 這張卡／這位攤販現在要不要用「動態」的畫法（兌換過，而且設定裡沒關掉）。
func card_fancy(id: String) -> bool:
	return prof.opt.anim and prof.fancy.cards.has(DB.base_of(id))


func hero_fancy(hid: String) -> bool:
	return prof.opt.anim and prof.fancy.heroes.has(hid)


## 帶進對戰的外觀：{hero 頭像會不會動, cards 哪些卡面會動}。連線時對手也看得到。
func my_cos(hid: String = my_hero) -> Dictionary:
	return {hero = hero_fancy(hid), cards = prof.fancy.cards.duplicate() if prof.opt.anim else {}, look = look_of(hid), title = my_title(), skins = my_skins()}


## 這位攤販現在換上的外觀（還沒解鎖的不算）：{frame, back, table 各是第幾款, star 滿級後的星星}
func look_of(hid: String) -> Dictionary:
	var lv: Dictionary = hero_lv(hid)
	var on: Dictionary = prof.looks.get(hid, {})
	var out := {star = int(lv.star)}
	for k in ["frame", "back", "table"]:
		var n := int(on.get(k, 0))
		out[k] = n if look_open(hid, k, n) else 0
	return out


## 這一款外觀能不能用：前幾款看熟練度，其他的（夜市季、收藏家）要另外拿到，拿到了每位攤販都能用。
func look_open(hid: String, kind: String, n: int) -> bool:
	if n > 100:
		return prof.extras.has("%s:%d" % [kind, n]) and not META.look_extra(kind, n).is_empty()
	return n <= META.unlocked(kind, int(hero_lv(hid).lv))


## 另外拿到的外觀有哪幾款。
func look_extras(kind: String) -> Array:
	var out: Array = []
	for key in prof.extras:
		if str(key).begins_with(kind + ":"):
			var n := int(str(key).get_slice(":", 1))
			if not META.look_extra(kind, n).is_empty():
				out.append(n)
	out.sort()
	return out


func cos_look(pi: int) -> Dictionary:
	return P(pi).get("cos", {}).get("look", {})


## 檢查對手送來的外觀資料。
func clean_cos(v) -> Dictionary:
	var out := {hero = false, cards = {}, look = {}, title = "", skins = {}}
	if v is Dictionary and v.get("skins") is Dictionary:
		for cid in v.skins:
			var sid := str(v.skins[cid])
			if META.SKINS.has(sid) and str(META.SKINS[sid].card) == str(cid):
				out.skins[str(cid)] = sid
	if v is Dictionary and v.get("look") is Dictionary:
		out.look = {star = clampi(_num(v.look.get("star")), 0, 999)}
		for k in ["frame", "back", "table"]:
			var n := _num(v.look.get(k))
			out.look[k] = n if not META.look_extra(k, n).is_empty() else clampi(n, 0, 3 if k == "frame" else 2)
	if v is Dictionary:
		if not META.title(str(v.get("title", ""))).is_empty():
			out.title = str(v.title)
		out.hero = v.get("hero", false) == true
		var cs = v.get("cards")
		if cs is Dictionary:
			for id in cs:
				if DB.CARDS.has(str(id)) and out.cards.size() < 400:
					out.cards[str(id)] = true
	return out


func cos_card(pi: int, id: String) -> bool:
	var cos: Dictionary = P(pi).get("cos", {})
	return cos.get("all", false) or cos.get("cards", {}).has(id)


func cos_hero(pi: int) -> bool:
	var cos: Dictionary = P(pi).get("cos", {})
	return cos.get("all", false) or cos.get("hero", false)


## 對戰中發生了每日任務會計算的事（只算玩家自己的、真正的對局）。
func meta_event(ev: String, n: int = 1) -> void:
	if dry or not meta_on or n <= 0:
		return
	var hero: String = my_hero if G.is_empty() else str(P(0).hero_id)
	for q in prof.quests.list:
		var gain: int = META.quest_gain(q, ev, n, hero)
		if gain > 0:
			q.n = int(q.n) + gain
			if q.n >= META.QUESTS[q.id].goal:
				quest_note("任務完成：%s" % META.quest_text(q))


## 對戰中在畫面上方提示一下（任務完成）。
func quest_note(text: String) -> void:
	if settling:
		return   # 結算時完成的任務列在結算畫面上
	snd("quest_done")
	if quiet() or G.is_empty():
		return
	var l := label(fx, Rect2(872, 86, 396, 36), text, 15, INK, true)
	l.add_theme_stylebox_override("normal", sb(Color("9be38a"), INK, 3, 14, Color(0, 0, 0, 0.4), 6))
	l.z_index = 29
	l.modulate.a = 0.0
	var tw := l.create_tween()
	tw.tween_property(l, "modulate:a", 1.0, 0.2)
	tw.tween_interval(2.2)
	tw.tween_property(l, "modulate:a", 0.0, 0.4)
	tw.tween_callback(l.queue_free)


## 把一串卡片整理成合法的牌組：只留這位攤販能用、沒超過張數上限的卡。
## need_owned：還要是自己擁有的（檢查對手送來的牌組時不查這項，因為看不到對方的收藏）。
func clean_deck(hid: String, arr: Array, need_owned: bool = true) -> Array:
	var out: Array = []
	var cnt := {}
	for x in arr:
		var id := str(x)
		if out.size() >= DB.DECK_SIZE or not DB.usable(id, hid) or DB.solo_full(out, id):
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
## 那個稀有度全部收滿了，才會抽到重複的卡，並自動換成金幣和一點食物屑屑。整包都是普通卡時，最後一張保底稀有以上。
## 連續好幾包沒開到傳說以上時，有保底（見 META.PITY_PACKS）。
## 回傳 [{id, rar, new, dust, crumbs}]；金幣不夠時回傳空陣列。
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
	var free: bool = int(prof.tickets) > 0   # 有卡包券先用券，不花金幣
	if (not free and prof.coins < PACK_COST) or avail.is_empty():
		return []
	if free:
		prof.tickets = int(prof.tickets) - 1
	else:
		prof.coins -= PACK_COST
	# 保底：連續 PITY_PACKS - 1 包沒開到傳說以上，這一包的最後一張一定是傳說以上
	var pity_hit: bool = int(prof.pity) >= META.PITY_PACKS - 1 and (avail.has(3) or avail.has(4))
	var out: Array = []
	var best := 0
	for i in PACK_SIZE:
		var r := roll_rarity(1 if (i == PACK_SIZE - 1 and best == 0) else 0)
		if pity_hit and i == PACK_SIZE - 1 and best < 3:
			r = roll_rarity(3)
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
		var e := {id = pick, rar = r, new = have == 0, dust = 0, crumbs = 0}
		if have >= DB.limit_of(pick):
			# 重複的卡：換成金幣，外加一點食物屑屑
			e.dust = DB.RARITY[r].dust
			e.crumbs = META.CRUMBS_DUP[r]
			prof.coins += e.dust
			prof.crumbs = int(prof.crumbs) + int(e.crumbs)
		else:
			prof.cards[pick] = have + 1
		if r >= 3:
			prof.stats.legends = int(prof.stats.legends) + 1
		out.append(e)
	prof.pity = 0 if best >= 3 else int(prof.pity) + 1
	prof.stats.packs = int(prof.stats.packs) + 1
	last_pack = out
	meta_event("pack")
	check_achs()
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
	var first_lines: Array = []
	if net_mode == "" and str(G.get("mode", "")) == "cut":
		gain = cut_settle(first_lines)
	elif net_mode == "" and str(G.get("mode", "")) == "wheel":
		gain = wheel_settle(first_lines)
	elif net_mode == "" and str(G.get("mode", "")) == "story":
		gain = story_settle(first_lines)
	elif net_mode == "":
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
	gain += meta_settle(gain)
	result_lines = first_lines + result_lines
	add_coins(gain)


## 特殊模式某一關的對手比平常多了什麼：[多幾點生命, 起手多幾張牌, 多幾枚銅板]（引趴斯波等級本來就有的也算進去）。
func foe_edge(stg: Dictionary) -> Array:
	var boss: bool = int(stg.level) >= LV_BOSS
	return [int(stg.get("hp", 0)) + (BOSS_HP - 30 if boss else 0), int(stg.get("cards", 0)) + (BOSS_CARDS if boss else 0),
		int(stg.get("coin", 0)) + (1 if boss else 0)]


func foe_edge_text(stg: Dictionary) -> Array:
	var e := foe_edge(stg)
	var out: Array = []
	if int(e[0]) > 0:
		out.append("生命 +%d" % int(e[0]))
	if int(e[1]) > 0:
		out.append("起手 +%d" % int(e[1]))
	if int(e[2]) > 0:
		out.append("銅板 +%d" % int(e[2]))
	if int(stg.get("secrets", 0)) > 0:
		out.append("開場蓋著 %d 個暗招" % int(stg.secrets))
	return out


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
		"crumbs":
			render_crumbs()
		"records":
			render_records()
		"season":
			render_season()
		"solo":
			render_solo()
		"normal":
			render_normal()
		"pick":
			render_pick()
		"special":
			render_special()
		"cut":
			render_cut()
		"wheel":
			render_wheel()
		"decks":
			render_decks()
		"code":
			render_code()
		"looks":
			render_looks()
		"story":
			render_story()
		"sides":
			render_sides()
		"tale":
			render_tale()
		"talk":
			render_talk()
		_:
			render_menu()


## 每個選單畫面的共同開頭：清空、標題、金幣、返回鈕。
func screen_begin(id: String, title: String, back: Callable = Callable(), back_text: String = "返回") -> void:
	screen = id
	clear_keep_bg(start_layer)
	if menu_tint != null:
		menu_tint.color.a = BG_MENU_DIM if id == "menu" else BG_MODE_DIM if BG_MODE_PAGES.has(id) else BG_PAGE_DIM
	hide_preview()
	lobby_layer.visible = false
	start_layer.visible = true
	var lan := FX.Lanterns.new()
	lan.size = Vector2(W, H)
	start_layer.add_child(lan)
	music(str(MODE_MUSIC.get(id, "music_menu")))
	if title != "":
		var t := label(start_layer, Rect2(0, 10, W, 58), title, 40, PICK, true)
		t.add_theme_constant_override("outline_size", 12)
		t.add_theme_color_override("font_outline_color", Color("7a1d2a"))
	if id != "crumbs":   # 兌換所的分頁排到最右邊，金幣放不下
		coin_chip(start_layer, Vector2(1064, 18))
	if id in ["menu", "shop", "solo", "online", "prep", "pick", "normal", "special", "cut", "wheel", "looks", "story", "sides", "tale"]:
		crumb_chip(start_layer, Vector2(908, 18))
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
	if account_gate():   # 還沒登入、也還沒說過「先不登入」：先看登入畫面
		render_account(true)
		return
	ensure_daily()
	screen_begin("menu", "")
	if account_ready():   # 左上角：帳號
		var ab := mk_button(start_layer, Rect2(20, 16, 230, 46), "" if cloud.signed_in() else "登入／註冊", 19, open_account)
		style_button(ab, Color("7bd0ff"))
		ab.tooltip_text = cloud_status_text()
		if cloud.signed_in():
			var off: bool = cloud_state == "offline" or not cloud_wait.is_empty()
			panel(ab, Rect2(14, 16, 14, 14), sb(Color("ff8a8a") if off else Color("ffd23f") if cloud.dirty else Color("3fbf5f"), INK, 2, 7))
			name_label(ab, Rect2(36, 0, 184, 46), cloud.acct, 19, INK, HORIZONTAL_ALIGNMENT_CENTER)
	var t := label(start_layer, Rect2(0, 14, W, 100), "憨包戰紀", 76, PICK, true)
	t.add_theme_constant_override("outline_size", 20)
	t.add_theme_color_override("font_outline_color", Color("7a1d2a"))
	on_bg(label(start_layer, Rect2(0, 112, W, 26), "夜市擂台卡牌對戰 · v0.5" + ("" if BUILD == "dev" else "（%s）" % BUILD), 17, Color("d8cfee")))
	var special_sub := "四種難度＋今日特別場「%s」" % META.RULES[META.daily_rule()].name
	if prof.special_day != META.today():
		special_sub += "（首勝加碼還沒領）"
	var special_mode_sub := "明星夜市戰役、黑白切、無盡車輪戰"
	if prof.cut.on:
		special_mode_sub = "夜市黑白切進行中：第 %d 段，生命 %d／%d" % [int(prof.cut.act) + 1, int(prof.cut.hp), int(prof.cut.max_hp)]
	elif prof.wheel.on:
		special_mode_sub = "無盡夜市車輪戰進行中：過了 %d 關" % int(prof.wheel.get("stage", 0))
	var items := [
		["一般對戰", "電腦對戰（四種難度＋今日特別場）、連線對戰" + (("　%d 連勝中" % int(prof.streak)) if int(prof.streak) >= 2 else ""), COIN, render_normal],
		["特殊模式對戰", special_mode_sub, SPECIAL_C, render_special],
		["夜市備攤", "編排每位攤販的 %d 張牌組、換外觀" % DB.DECK_SIZE, Color("9be38a"), render_prep],
		["夜市服務處", ("有 %d 張卡包券可以免費抽卡包！" % int(prof.tickets)) if int(prof.tickets) > 0 else "抽卡包、看圖鑑、用食物屑屑換卡和動態卡面", Color("ffb3d1"), render_shop],
	]
	for i in items.size():
		var it: Array = items[i]
		var b := mk_button(start_layer, Rect2(400, MENU_Y + i * MENU_STEP, 480, 70), "", 20, it[3])
		style_button(b, it[2])
		label(b, Rect2(0, 7, 480, 34), it[0], 27, INK, true)
		label(b, Rect2(0, 39, 480, 20), it[1], 13, Color(INK, 0.85))
	# 「夜市服務處」右邊的小齒輪：設定
	var gear := mk_button(start_layer, Rect2(890, MENU_Y + 3 * MENU_STEP + 9, 52, 52), "", 14, show_options)
	style_button(gear, Color("c9c2dd"))
	gear.tooltip_text = "設定"
	gear_icon(gear, Vector2(26, 26), 17.0, INK)
	# 左：每日任務（點了跳出視窗）、夜市紀錄；右：今日首勝、夜市季。兩邊跟中間四顆大按鈕的距離一樣
	var side := [
		["每日任務", quest_summary(), Color("9fe0d8"), show_quests],
		["夜市紀錄", "成就、收藏家、選稱號", Color("ffe9a8"), open_records],
	]
	for i in side.size():
		var sbn := mk_button(start_layer, Rect2(MENU_SIDE_X, 170.0 + i * 79.0, 290, 70), "", 20, side[i][3])
		style_button(sbn, side[i][2])
		label(sbn, Rect2(0, 4, 290, 38), side[i][0], 26, INK, true)
		label(sbn, Rect2(0, 42, 290, 22), side[i][1], 13, Color(INK, 0.85))
	var quest_n := quests_ready()
	if quest_n > 0:
		badge(start_layer, Vector2(MENU_SIDE_X + 284, 176), 14, str(quest_n), HP_C, Color.WHITE, 15)
	var ready_n := ach_ready() + col_ready()
	if ready_n > 0:
		badge(start_layer, Vector2(MENU_SIDE_X + 284, 255), 14, str(ready_n), HP_C, Color.WHITE, 15)
	var got_first: bool = prof.first_win == META.today()
	on_bg(label(start_layer, Rect2(W - MENU_SIDE_X - 290, 280, 290, 22), "今日首勝加碼 +%d 金幣%s" % [META.FIRST_WIN_BONUS, "（已領）" if got_first else ""], 13,
		Color("b8b0c8") if got_first else MONEY, true))
	season_button(Rect2(W - MENU_SIDE_X - 284, 170, 278, 104))
	# 左下角：教學（第一次玩會自動開始，之後想再看按這裡）
	style_button(mk_button(start_layer, Rect2(20, 638, 160, 62), "教學", 24, tut_start), Color("9be38a"))
	# 右下角：圖鑑
	style_button(mk_button(start_layer, Rect2(1100, 638, 160, 62), "圖鑑", 24, open_album.bind("menu")), Color("ffb3d1"))
	var notes: Array = []
	if menu_note != "":
		notes.append([menu_note, MONEY])
		menu_note = ""
	if ach_note != "":
		notes.append([ach_note, GREEN])
		ach_note = ""
	if invite_code != "":
		notes.append(["收到邀請房號 %s：按「一般對戰」→「連線對戰」，再按「加入房間」" % invite_code, GREEN])
	for i in notes.size():
		on_bg(label(start_layer, Rect2(0, 546.0 + i * 24.0, W, 24), notes[i][0], 16, notes[i][1], true))
	panel(start_layer, Rect2(190, 622, 900, 68), sb(Color(0.07, 0.05, 0.14, 0.72), NO_COLOR, 0, 12))
	wrap_label(start_layer, Rect2(196, 612, 888, 88),
		"每回合多一枚銅板（最多 10 枚），用銅板打出手牌。點手牌再點場地（或直接拖上去）出牌；點自己的手下再點目標（或按住直接拖過去）來攻擊。把對手英雄的生命打到 0 就贏了。\n金幣用來抽卡包和連線押注；抽到的新卡到「夜市備攤」放進牌組。",
		13, Color("d8cfee"))
	if not tut.is_empty():
		return   # 教學正在帶著看主畫面：不跳簽到
	if cloud_boot:   # 開遊戲的同步還沒做完：先等一下，免得玩到一半進度被換掉
		account_wait_show("正在讀雲端的進度…")
		return
	if not cloud_wait.is_empty():
		cloud_settle.call_deferred()
		return
	if login_pending():
		show_login.call_deferred()
	elif tut_pending():
		tut_start.call_deferred()
	elif int(prof.stats.games) >= 1:
		page_guide("menu")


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


## 這位攤販以外的其他攤販（電腦對手從這裡挑）。
## DB.HEROES 的 key 是 StringName，直接拿 Array.erase(字串) 去刪會刪不掉，所以這裡一個一個比。
func other_heroes(hid: String) -> Array:
	var out: Array = []
	for k in DB.HEROES:
		if str(k) != hid:
			out.append(str(k))
	return out


## 這個難度現在能不能選（引趴斯波要先打贏一次困難）。
func level_open(i: int) -> bool:
	return i != LV_BOSS or int(prof.solo_wins[LV_HARD]) > 0


## 這一局的難度（連線對戰沒有難度，當成普通）。
func game_level() -> int:
	return clampi(int(G.get("level", 1)), 0, LEVELS.size() - 1)


## 電腦對戰：選難度。
func render_solo() -> void:
	if not deck_ready(my_hero) and tut.is_empty():   # 教學只是帶著看這個畫面，牌組沒排滿也照畫
		pick_next = "solo"
		render_pick(need_deck_msg())
		return
	screen_begin("solo", "電腦對戰", open_pick.bind("solo"))
	page_guide("solo")
	var streak_txt := ""
	if int(prof.streak) >= 1:
		streak_txt = "　　%d 連勝中，打贏的獎金加 %d 成" % [int(prof.streak), mini(int(prof.streak), META.STREAK_MAX)]
	label(start_layer, Rect2(0, 84, W, 28), "出戰攤販：%s（按「返回」可以換）　　選一個難度就開打%s" % [DB.HEROES[my_hero].name, streak_txt], 18, CREAM)
	for i in LEVELS.size():
		var lv: Dictionary = LEVELS[i]
		var open := level_open(i)
		var b := mk_button(start_layer, Rect2(64.0 + i * 292.0, 124, 276, 330), "", 20, start_solo.bind(i))
		style_button(b, Color(lv.color))
		b.disabled = not open
		var ink := INK if open else Color("9a93ad")
		label(b, Rect2(0, 12, 276, 52), lv.name, 38, ink, true)
		label(b, Rect2(0, 64, 276, 28), "★".repeat(i + 1) + "☆".repeat(LEVELS.size() - 1 - i), 21, ink)
		wrap_label(b, Rect2(22, 96, 232, 104), lv.desc, 15, ink)
		if open:
			panel(b, Rect2(28, 206, 220, 46), sb(Color(INK, 0.88), NO_COLOR, 0, 12))
			label(b, Rect2(28, 206, 220, 46), "打贏 +%d 金幣" % lv.win, 21, MONEY, true)
			label(b, Rect2(0, 256, 276, 22), "輸了也有 %d 金幣" % SOLO_LOSE, 13, Color(INK, 0.8))
			var won: int = int(prof.solo_wins[i])
			label(b, Rect2(0, 278, 276, 24), ("已經贏過 %d 場" % won) if won > 0 else "還沒贏過", 15, ink, true)
			if i == int(prof.level):
				label(b, Rect2(0, 302, 276, 20), "上次選的難度", 12, Color(INK, 0.75))
		else:
			wrap_label(b, Rect2(24, 206, 228, 100), "還沒開放\n先打贏一次「%s」" % LEVELS[LV_HARD].name, 19, CREAM)
	# 今日特別場：套用今天的特別規則，難度用上次選的
	var rid: String = META.daily_rule()
	var r: Dictionary = META.RULES[rid]
	var lvl: int = int(prof.level) if level_open(int(prof.level)) else 1
	var sp := mk_button(start_layer, Rect2(64, 470, 1152, 104), "", 20, start_solo.bind(lvl, true))
	style_button(sp, Color("ffe08a"))
	label(sp, Rect2(26, 12, 250, 40), "今日特別場", 30, INK, true, HORIZONTAL_ALIGNMENT_LEFT)
	label(sp, Rect2(26, 56, 250, 32), "【%s】" % r.name, 23, Color("b3261e"), true, HORIZONTAL_ALIGNMENT_LEFT)
	wrap_label(sp, Rect2(290, 12, 470, 80), "今天的特別規則：%s\n（雙方都一樣，每天換一條）" % r.text, 17, INK, HORIZONTAL_ALIGNMENT_LEFT)
	var bonus_done: bool = prof.special_day == META.today()
	panel(sp, Rect2(790, 14, 336, 40), sb(Color(INK, 0.88), NO_COLOR, 0, 12))
	label(sp, Rect2(790, 14, 336, 40), "今天的加碼已經領了" if bonus_done else "今日首勝 +%d 金幣＋%d 屑屑" % [META.SPECIAL_BONUS.coins, META.SPECIAL_BONUS.crumbs],
		17, Color("c9c2dd") if bonus_done else MONEY, true)
	label(sp, Rect2(790, 60, 336, 28), "點這裡，用「%s」難度開打" % LEVELS[lvl].name, 16, INK, true)
	wrap_label(start_layer, Rect2(140, 586, 1000, 50),
		"前三種難度電腦和你的條件一樣，只差在它聰不聰明、牌組強不強。電腦會從其他攤販裡隨機挑一位出戰。",
		14, Color("d8cfee"))


## 對戰開始前和對戰中提醒玩家這一局有什麼不一樣（特別規則、招牌加持）。沒有就是空字串。
func mode_note() -> String:
	if G.is_empty() or net_mode != "":
		return ""
	var parts: Array = []
	for rid in G.get("rules", []):
		if META.RULES.has(rid) and G.get("story", {}).is_empty():
			parts.append("特別規則【%s】%s" % [META.RULES[rid].name, META.RULES[rid].text])
	if str(G.get("mode", "")) == "cut" and cut_spice() > 0:
		parts.append("【%s】%s" % [META.CUT_SPICE[cut_spice()].name, spice_rules(cut_spice())])
	var wheel_rule: Array = G.get("wheel", {}).get("rule", [])
	if wheel_rule.size() == 2:
		parts.append("【%s】%s" % wheel_rule)
	if not G.get("story", {}).is_empty():
		var rule_is: Array = STORY.stages(str(G.story.hero))[int(G.story.i)].rule   # story.hero 是哪一篇的代號
		parts.append("【%s】%s" % rule_is)
	if AI_ROUTES.has(str(G.get("route", ""))):
		var rt: Dictionary = AI_ROUTES[str(G.route)]
		parts.append("對手這一場帶的是「%s」牌組：%s" % [rt.name, rt.text])
	var boons: Dictionary = P(0).get("boons", {})
	if not boons.is_empty():
		var names: Array = []
		for id in boons:
			names.append(str(META.BOONS[id].name) + ("x%d" % int(boons[id]) if int(boons[id]) > 1 else ""))
		parts.append("招牌加持：" + "、".join(names))
	return "　".join(parts)


# ---- 一般對戰、特殊模式對戰：主選單的兩個分類入口

## 大的模式按鈕：上面標題、中間一張圖、下面說明。cb 給空的就是「還沒開放」的灰色按鈕。
func mode_tile(rect: Rect2, title: String, img: String, desc: String, foot: String, col: Color, cb: Callable, scene: String = "") -> Button:
	var on := cb.is_valid()
	var b := mk_button(start_layer, rect, "", 20, cb if on else func() -> void: pass)
	# 按鈕自己只畫影子。裡面一層一層疊：底圖（沒有底圖就是這個模式顏色的棚布）→ 木牌標題、圖示、菜單紙 → 木框和燈泡
	for st in ["normal", "hover", "pressed", "disabled"]:
		b.add_theme_stylebox_override(st, sb(Color(0, 0, 0, 0.35), NO_COLOR, 0, 8, Color(0, 0, 0, 0.45), 8))
	b.disabled = not on
	var w := rect.size.x
	var h := rect.size.y
	var ink := INK if on else Color("8a8296")
	var inner := plain(b, Rect2(9, 15, w - 18, h - 24))
	inner.clip_contents = true
	var pic: Control
	var tex := ui_tex("mode_" + scene) if scene != "" else null
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(tr)
		tr.size = inner.size
		pic = tr
	else:   # 一條一條的棚布
		pic = plain(inner, Rect2(Vector2.ZERO, inner.size))
		panel(pic, Rect2(Vector2.ZERO, inner.size), sb(col), true)
		for i in ceili(inner.size.x / 96.0):
			panel(pic, Rect2(i * 96.0, 0, 48, inner.size.y), sb(col.lightened(0.28)), true)
		panel(pic, Rect2(0, inner.size.y * 0.52, inner.size.x, inner.size.y * 0.48), sb(Color(col.darkened(0.45), 0.55)), true)
	# 標題：掛著的木牌
	ui_patch(b, Rect2(30, 30, w - 60, 48), "plank")
	label(b, Rect2(30, 30, w - 60, 44), title, 30 if w >= 400.0 else 28, ink, true)
	# 圖示：有底圖的縮小放右邊（底圖才看得到），沒有的放中間
	if img != "":
		var ir := Rect2(w - 126, h - 280, 92, 92) if tex != null else Rect2(w / 2 - 64, 92, 128, 128)
		panel(b, ir, sb(Color(PAPER, 0.95), INK, 4, 18, Color(0, 0, 0, 0.4), 4), true)
		art_node(b, ir.grow(-12 if tex != null else -16), img, "", 40, "plain")
	# 說明：一張菜單紙
	var dr := Rect2(24, h - 178, w - 48, 100)
	var pp := ui_patch(b, dr, "paper")
	pp.axis_stretch_horizontal = NinePatchRect.AXIS_STRETCH_MODE_TILE
	pp.axis_stretch_vertical = NinePatchRect.AXIS_STRETCH_MODE_TILE
	wrap_label(b, dr.grow_individual(-12, -6, -12, -6), desc, 15 if w >= 400.0 else 14, ink)
	if foot != "":
		panel(b, Rect2(24, h - 70, w - 48, 44), sb(Color(INK, 0.94), Color(GOLD, 0.7), 2, 10), true)
		label(b, Rect2(24, h - 70, w - 48, 44), foot, 16 if w >= 400.0 else 15, MONEY, true)
	# 木框和燈泡蓋在最上面
	ui_patch(b, Rect2(0, 0, w, h), "sign")
	var bulbs := ui_bulbs(b, rect.size)
	if on:   # 滑鼠移上去：燈全亮、底圖亮一點；按下去暗一點
		var lit := func(hot: bool) -> void:
			for i in 2:
				if hot:
					bulbs[i].set_meta("hot", true)
				else:
					bulbs[i].remove_meta("hot")
				bulbs[i].modulate.a = bulb_alpha(i, bulbs[i])
			pic.modulate = Color(1.18, 1.18, 1.18) if hot else Color.WHITE
		b.mouse_entered.connect(lit.bind(true))
		b.mouse_exited.connect(lit.bind(false))
		b.button_down.connect(func() -> void: pic.modulate = Color(0.82, 0.82, 0.82))
		b.button_up.connect(func() -> void: pic.modulate = Color.WHITE)
	else:
		b.modulate = Color(0.62, 0.6, 0.68)
	return b


func render_normal() -> void:
	screen_begin("normal", "一般對戰", render_menu)
	label(start_layer, Rect2(0, 84, W, 28), "選一種對戰，下一步挑出戰的攤販和牌組。", 18, CREAM)
	var special_sub := "今日特別場「%s」" % META.RULES[META.daily_rule()].name
	if prof.special_day != META.today():
		special_sub += "：首勝加碼還沒領"
	var streak := ("　%d 連勝中，獎金加 %d 成" % [int(prof.streak), mini(int(prof.streak), META.STREAK_MAX)]) if int(prof.streak) >= 1 else ""
	mode_tile(Rect2(170, 132, 440, 430), "電腦對戰", "",
		"四種難度（簡單、普通、困難、引趴斯波），每天還有一場規則不一樣的特別場。" + streak, special_sub, COIN, open_pick.bind("solo"), "solo")
	mode_tile(Rect2(670, 132, 440, 430), "連線對戰", "",
		"開房間和朋友對打，或輸入房號加入朋友的房間。", "押注 %d～%d 金幣，贏家全拿" % [STAKE_MIN, STAKE_MAX], Color("7bd0ff"), open_pick.bind("online"), "online")


# ---- 熟練度獎勵：頭像框、卡背、桌布、喊話（清單在 meta.gd 的 MASTERY、LOOKS）

## 升級時解鎖的外觀：正在用前一款（或還沒換過）的就直接幫玩家換上。回傳解鎖了哪些（文字）。
func look_unlock(hid: String, from: int, to: int) -> Array:
	var out: Array = []
	if not prof.looks.has(hid):
		prof.looks[hid] = {frame = 0, back = 0, table = 0}
	for m in META.MASTERY:
		if int(m.lv) <= from or int(m.lv) > to:
			continue
		if m.kind == "emote":
			out.append("喊話「%s」" % META.EMOTES_MORE[m.key])
			continue
		out.append("%s「%s」" % [META.LOOK_KINDS[m.kind], META.look_name(hid, m.kind, int(m.n))])
		if int(prof.looks[hid].get(m.kind, 0)) == int(m.n) - 1:
			prof.looks[hid][m.kind] = int(m.n)
	return out


## 有沒有還沒看過的新獎勵（紅色驚嘆號）。
func look_new(hid: String) -> bool:
	return int(hero_lv(hid).lv) > int(prof.look_seen.get(hid, 1))


func _look_turn(kind: String, pg: int) -> void:
	look_page[kind] = pg
	refresh_screen.call_deferred()


func open_looks(hid: String, from: String = "prep") -> void:
	look_page = {}
	look_hero = hid
	look_from = from
	render_looks()


func set_look(kind: String, n: int) -> void:
	if not look_open(look_hero, kind, n):
		return
	if not prof.looks.has(look_hero):
		prof.looks[look_hero] = {frame = 0, back = 0, table = 0}
	prof.looks[look_hero][kind] = n
	save_profile()
	snd("buff")
	refresh_screen.call_deferred()


func render_looks() -> void:
	var hid := look_hero
	var lv: Dictionary = hero_lv(hid)
	if look_new(hid):
		prof.look_seen[hid] = int(lv.lv)
		save_profile()
	screen_begin("looks", "換外觀", {records = render_records, season = render_season}.get(look_from, render_prep))
	var ids: Array = DB.HEROES.keys()
	for i in ids.size():   # 上面一排：換看哪位攤販
		var h2 := str(ids[i])
		var tb := mk_button(start_layer, Rect2(40.0 + i * 201.0, 76, 195, 48), DB.HEROES[h2].name, 17, open_looks.bind(h2, look_from))
		style_button(tb, COIN if h2 == hid else Color("8f88a8"))
		if look_new(h2):
			badge(start_layer, Vector2(40.0 + i * 201.0 + 188, 80), 10, "!", HP_C, Color.WHITE, 13)
	# 左：現在的樣子
	var look := look_of(hid)
	var lp := plain(start_layer, Rect2(40, 138, 320, 562))
	panel(lp, Rect2(0, 0, 320, 562), sb(Color(0, 0, 0, 0.4), Color(GOLD, 0.45), 2, 16))
	label(lp, Rect2(0, 10, 320, 24), "對戰時的樣子", 15, CREAM, true)
	var demo := plain(lp, Rect2(20, 44, 280, 250))
	panel(demo, Rect2(0, 0, 280, 250), sb(Color("5c1b28"), Color("2a0b12"), 3, 14))
	draw_cloth(demo, Rect2(6, 6, 268, 238), hid, int(look.table), 1)
	var port := plain(demo, Rect2(30, 72, HERO_SIZE, HERO_SIZE))
	panel(port, Rect2(0, 0, HERO_SIZE, HERO_SIZE), sb(Color(DB.CLS_COLOR[hid]), INK, 4, 22))
	art_node(port, Rect2(6, 6, 96, 96), "hero_" + hid, DB.HEROES[hid].art, 60, META.HERO_AMBIENT[hid] if hero_fancy(hid) else "")
	draw_frame(port, HERO_SIZE, int(look.frame), int(lv.star))
	for i in 3:
		card_back(demo, Vector2(186 - i * 4.0, 86 - i * 3.0), hid, int(look.back))
	label(lp, Rect2(0, 304, 320, 34), DB.HEROES[hid].name, 26, Color.WHITE, true)
	label(lp, Rect2(0, 338, 320, 24), "%s　%s" % [META.level_text(lv), META.HERO_TITLES[lv.lv]], 17, PICK, true)
	bar(lp, Rect2(40, 370, 240, 12), float(lv.cur) / float(lv.need), COIN)
	label(lp, Rect2(0, 386, 320, 22), "再 %d 經驗%s" % [int(lv.need) - int(lv.cur), "多一顆星" if int(lv.lv) >= META.HERO_MAX_LV else "升級"], 13, CREAM)
	wrap_label(lp, Rect2(20, 414, 280, 138), "用這位攤販打完一場就有經驗，打贏比較多。\n每升一級 +%d 金幣、+%d 屑屑。\n10 級之後每 %d 經驗多一顆星：+%d 金幣、+%d 屑屑，星星會掛在發光的框上。\n夜市季和收藏家的外觀，每位攤販都能用。" % [
		META.LV_COINS, META.LV_CRUMBS, META.STAR_XP, META.STAR_COINS, META.STAR_CRUMBS], 14, Color("d8cfee"))
	# 右：每一種外觀，點一下換上
	var y := 138.0
	for kind in ["frame", "back", "table"]:
		panel(start_layer, Rect2(374, y, 866, 144), sb(Color(0, 0, 0, 0.4), Color(GOLD, 0.35), 2, 14))
		label(start_layer, Rect2(378, y, 84, 144), META.LOOK_KINDS[kind], 18, CREAM, true)
		var all: Array = range(4 if kind == "frame" else 3) + look_extras(kind)
		var pages := ceili(all.size() / 4.0)
		var pg: int = clampi(int(look_page.get(kind, floori(maxi(0, all.find(int(look[kind]))) / 4.0))), 0, pages - 1)
		for i in range(pg * 4, mini(all.size(), pg * 4 + 4)):
			look_tile(Rect2(466.0 + (i - pg * 4) * 192.0, y + 8, 184, 128), hid, kind, int(all[i]), int(lv.lv), int(look[kind]) == int(all[i]))
		if pages > 1:
			label(start_layer, Rect2(378, y + 88, 84, 18), "%d / %d" % [pg + 1, pages], 12, CREAM)
			mk_button(start_layer, Rect2(382, y + 108, 36, 28), "<", 14, _look_turn.bind(kind, posmod(pg - 1, pages)))
			mk_button(start_layer, Rect2(422, y + 108, 36, 28), ">", 14, _look_turn.bind(kind, posmod(pg + 1, pages)))
		y += 150.0
	panel(start_layer, Rect2(374, y, 866, 112), sb(Color(0, 0, 0, 0.4), Color(GOLD, 0.35), 2, 14))
	label(start_layer, Rect2(378, y, 84, 112), "喊話", 18, CREAM, true)
	var ex := 466.0
	for m in META.MASTERY:
		if m.kind != "emote":
			continue
		var open: bool = int(lv.lv) >= int(m.lv)
		var ink_c: Color = INK if open else CREAM
		panel(start_layer, Rect2(ex, y + 10, 248, 92), sb(PAPER if open else Color("5a5470"), INK, 3, 12))
		label(start_layer, Rect2(ex, y + 14, 248, 26), META.EMOTES_MORE[m.key], 18, ink_c, true)
		wrap_label(start_layer, Rect2(ex + 8, y + 40, 232, 56), META.line(hid, m.key) if open else "%d 級解鎖" % m.lv, 14, ink_c)
		ex += 256.0


## 一款外觀的按鈕：小樣、名稱、幾級解鎖或使用中。
func look_tile(rect: Rect2, hid: String, kind: String, n: int, lv: int, on: bool) -> void:
	var need := 1
	for m in META.MASTERY:
		if m.kind == kind and int(m.get("n", 0)) == n:
			need = int(m.lv)
	var open := lv >= need or n > 100
	var b := mk_button(start_layer, rect, "", 14, set_look.bind(kind, n))
	style_button(b, Color("d6f5c8") if on else (PAPER if open else Color("5a5470")))
	b.disabled = not open
	var pic := plain(b, Rect2(0, 6, rect.size.x, 76))
	match kind:
		"frame":
			var p := plain(pic, Rect2(rect.size.x / 2 - 30, 10, 60, 60))
			panel(p, Rect2(0, 0, 60, 60), sb(Color(DB.CLS_COLOR[hid]), INK, 2, 12))
			art_node(p, Rect2(6, 6, 48, 48), "hero_" + hid, "", 30)
			draw_frame(p, 60, n)
		"back":
			var cb := card_back(pic, Vector2(rect.size.x / 2 - 29, -2), hid, n)
			cb.scale = Vector2(0.88, 0.88)
		"table":
			panel(pic, Rect2(16, 4, rect.size.x - 32, 68), sb(Color("5c1b28"), INK, 2, 8))
			draw_cloth(pic, Rect2(19, 7, rect.size.x - 38, 62), hid, n, 1)
	if not open:
		pic.modulate = Color(0.55, 0.55, 0.6)
	label(b, Rect2(0, 82, rect.size.x, 22), META.look_name(hid, kind, n), 14, INK if open else CREAM, true)
	label(b, Rect2(0, 103, rect.size.x, 18), "使用中" if on else ("點一下換上" if open else "%d 級解鎖" % need), 12,
		Color("1f7a3a") if on else (Color(INK, 0.7) if open else PICK), on)


# ---- 明星夜市戰役：主線一個夜市一章，另外有六篇攤販外傳（劇情和關卡在 story.gd）。
#      「哪一篇」的代號放在 tale_hero：外傳是攤販的代號，主線是章節的代號。

func tale_done(hid: String) -> int:
	return int(prof.story.done.get(hid, 0))


## 主線的章節開放了沒：第一章一開始就有，後面的要前一章全破。
func war_open(wid: String) -> bool:
	var wars: Array = STORY.WARS.keys()
	var k := wars.find(wid)
	return k == 0 or (k > 0 and tale_done(str(wars[k - 1])) >= STORY.stages(str(wars[k - 1])).size())


## 主線現在打到哪一章：開放了、還沒全破的第一章；都全破了就是最後一章。
func war_now() -> String:
	var out := ""
	for wid in STORY.WARS:
		if not war_open(str(wid)):
			break
		out = str(wid)
		if tale_done(out) < STORY.stages(out).size():
			break
	return out


## 從特殊模式進來：停在現在打到的那一章。
func _open_war() -> void:
	war_view = ""
	render_story()


func _war_view(wid: String) -> void:
	war_view = wid
	refresh_screen.call_deferred()


const WAR_SLOTS := 6   # 首頁的巡迴路線一次排幾站

## 巡迴路線從第幾章開始排。站比格子多的時候，跟著正在看的章節移動（它排在第四格）；最後多留一格給「下一站準備中」。
func war_route_from() -> int:
	var wars: Array = STORY.WARS.keys()
	var at := 0
	for k in wars.size():
		if str(wars[k]) == war_view:
			at = k
	return clampi(at - (WAR_SLOTS - 3), 0, maxi(0, wars.size() + 1 - WAR_SLOTS))


## 巡迴路線上某一章的站現在畫在哪裡（相對於畫面左上角；測試點站名用）。
func war_stop_pos(wid: String) -> Vector2:
	var wars: Array = STORY.WARS.keys()
	for k in wars.size():
		if str(wars[k]) == wid:
			return Vector2(112.0 + (k - war_route_from()) * 129.0, 512)
	return Vector2.ZERO


## 攤販外傳一共過了幾關。
func tale_total() -> int:
	var n := 0
	for hid in STORY.TALES:
		n += tale_done(str(hid))
	return n


## 這一關輸過幾次，就送多少生命（過關之後就不送了）。
func tale_help(hid: String, i: int) -> int:
	if tale_done(hid) > i:
		return 0
	return mini(int(prof.story.fails.get("%s:%d" % [hid, i], 0)) * STORY.HELP_HP, STORY.HELP_MAX)


## 這一關的主角是哪位攤販：外傳就是那一篇的攤販；主線看劇情指定誰，沒指定就是玩家挑的那位。
func tale_me(tid: String = tale_hero, i: int = tale_at) -> String:
	if not STORY.is_war(tid):
		return tid
	var h := str(STORY.stages(tid)[i].get("hero", ""))
	return h if h != "" else war_hero


## 這一關的對手：{name, img, lines, hero 用哪位攤販的能力和牌組}。
func stage_foe(st: Dictionary, me: String) -> Dictionary:
	var fh: String = STORY.foe_hero(st, me)
	var out: Dictionary = STORY.CAST[st.npc].duplicate() if st.has("npc") else {name = str(DB.HEROES[fh].name), img = "hero_" + fh, lines = {}}
	out["hero"] = fh
	return out


## 主線可以挑的牌組：第 0 副是模式準備的（那位攤販的完整牌組，不用自己有卡），後面是玩家自己排的。[{name, deck, ok 排滿了沒}]
func war_decks(hid: String) -> Array:
	var out: Array = [{name = "預設牌組", deck = DB.deck_of(hid), ok = true}]
	for d in book(hid).list:
		out.append({name = str(d.name), deck = d.deck, ok = d.deck.size() == DB.DECK_SIZE})
	return out


## 這位攤販挑了第幾副（挑的那副不見了或沒排滿，就退回預設牌組）。
func war_deck_at(hid: String) -> int:
	var list := war_decks(hid)
	var k := int(war_pick.get(hid, 0))
	return k if k >= 0 and k < list.size() and list[k].ok else 0


func _war_pick_deck(hid: String, k: int) -> void:
	war_pick[hid] = k
	ui_snd("ui_tab")
	refresh_screen.call_deferred()


func _war_pick_hero(hid: String) -> void:
	war_hero = hid
	ui_snd("ui_tab")
	refresh_screen.call_deferred()


## 這一關玩家用的牌組。外傳：故事準備的，基本牌組裡換上幾張強卡，越後面越多，每次都一樣。主線：玩家挑的那一副。
func story_deck(hid: String, i: int) -> Array:
	if STORY.is_war(hid):
		var me := tale_me(hid, i)
		return war_decks(me)[war_deck_at(me)].deck.duplicate()
	return deck_mix(hid, int(STORY.STRONG[i]), true)


## 對手的牌組：每一關也是固定的強度（pow，沒寫就照 FOE_STRONG）。me：玩家用哪位攤販（主線的對手可能因此換人）。
func story_foe_deck(st: Dictionary, i: int, me: String = "") -> Array:
	return deck_mix(STORY.foe_hero(st, me), int(st.get("pow", STORY.FOE_STRONG[mini(i, STORY.FOE_STRONG.size() - 1)])), true)


## 基本牌組換上 n 張強卡；15 張以上就是那位攤販整副的完整牌組。
## story：戰役和外傳用原本的基本牌組（難度是照那一副量的，見 DB.STARTER_WAS）。
func deck_mix(hid: String, n: int, story := false) -> Array:
	if n >= 15:
		return DB.deck_of(hid)
	var ups: Array = DB.deck_of(hid).filter(func(id: String) -> bool: return DB.rar_of(id) >= 2)
	var deck: Array = DB.starter_story(hid) if story else DB.starter_of(hid)   # 每種兩張排在一起：換掉每種的第二張
	for k in mini(n, ups.size()):
		deck[k * 2 + 1] = ups[k]
	return deck


## 獎勵裡的限定品：[{kind, id, name}]。kind：back 卡背、card 限定卡、skin 卡片造型、title 稱號。
func prize_gifts(prize: Dictionary) -> Array:
	var out: Array = []
	if prize.has("back"):
		out.append({kind = "back", id = str(int(prize.back)), name = "卡背「%s」" % META.look_name("", "back", int(prize.back))})
	if prize.has("card"):
		out.append({kind = "card", id = str(prize.card), name = "限定卡【%s】" % DB.CARDS[prize.card].name})
	if prize.has("skin"):
		out.append({kind = "skin", id = str(prize.skin), name = "造型「%s」" % META.SKINS[prize.skin].name})
	if prize.has("title"):
		out.append({kind = "title", id = str(prize.title), name = "稱號「%s」" % META.title(str(prize.title)).name})
	return out


func gift_have(g: Dictionary) -> bool:
	if str(g.kind) == "card":
		return owned(str(g.id)) > 0
	return prof.extras.has("%s:%s" % [g.kind, g.id])


## 把限定品發給玩家。限定卡一次給到牌組放得下的張數；造型一拿到就先換上。
func gift_give(g: Dictionary) -> void:
	match str(g.kind):
		"card":
			prof.cards[str(g.id)] = DB.limit_of(str(g.id))
		"skin":
			prof.extras["skin:" + str(g.id)] = true
			prof.skins[str(META.SKINS[g.id].card)] = str(g.id)
		_:
			prof.extras["%s:%s" % [g.kind, g.id]] = true


## 第一次過關拿什麼（一行字）。
func prize_text(prize: Dictionary, packs: int = 0) -> String:
	var t := "+%d 金幣＋%d 屑屑" % [int(prize.coins), int(prize.crumbs)]
	if packs > 0:
		t += "＋卡包券 %d 張" % packs
	for g in prize_gifts(prize):
		t += "＋" + str(g.name)
	return t


# ---- 卡片造型（清單在 meta.gd 的 SKINS）

## 現在換上的造型（只留真的拿到的）：{卡片代號: 造型代號}。
func my_skins() -> Dictionary:
	var out := {}
	for cid in prof.skins:
		var sid := str(prof.skins[cid])
		if META.SKINS.has(sid) and str(META.SKINS[sid].card) == str(cid) and prof.extras.has("skin:" + sid):
			out[str(cid)] = sid
	return out


## 這張卡要畫哪張圖。對戰中看那一邊帶進來的造型（對手換了你也看得到），其他時候看自己的。
func card_img(id: String, pi: int = 0) -> String:
	var base := DB.base_of(id)
	var skins: Dictionary = my_skins() if G.is_empty() else P(pi).get("cos", {}).get("skins", {})
	var sid := str(skins.get(base, ""))
	return str(META.SKINS[sid].img) if META.SKINS.has(sid) and str(META.SKINS[sid].card) == base else id


func toggle_skin(sid: String) -> void:
	if not prof.extras.has("skin:" + sid):
		return
	var cid := str(META.SKINS[sid].card)
	if str(prof.skins.get(cid, "")) == sid:
		prof.skins.erase(cid)
	else:
		prof.skins[cid] = sid
	save_profile()
	snd("buff")
	refresh_screen.call_deferred()


## 明星印章：紅色的圓章，歪歪地蓋上去。
func stamp(parent: Node, pos: Vector2, text: String) -> Control:
	var st := plain(parent, Rect2(pos, Vector2(84, 84)))
	st.pivot_offset = Vector2(42, 42)
	st.rotation = -0.22
	var red := Color("c8281e")
	panel(st, Rect2(0, 0, 84, 84), sb(Color(1, 1, 1, 0.55), red, 5, 42))
	panel(st, Rect2(8, 8, 68, 68), sb(Color(1, 1, 1, 0.0), red, 2, 34))
	label(st, Rect2(0, 15, 84, 34), text, 24 if text.length() <= 2 else 19, red, true)
	label(st, Rect2(0, 47, 84, 20), "明星夜市", 12, red, true)
	return st


## 明星夜市戰役的首頁：這一站的章節、巡迴路線、攤販外傳的入口，右邊是這一章的限定獎勵。
func render_story() -> void:
	screen_begin("story", "明星夜市戰役", render_special)
	wrap_label(start_layer, Rect2(90, 68, 1100, 44), STORY.WAR_INTRO, 15, CREAM)
	var wars: Array = STORY.WARS.keys()
	if not STORY.WARS.has(war_view):
		war_view = war_now()
	var wid := war_view   # 下面「巡迴路線」的站名可以點，換看別的章節
	var war: Dictionary = STORY.WARS[wid]
	var done := tale_done(wid)
	var n: int = war.stages.size()
	var locked := not war_open(wid)
	var prev: Dictionary = STORY.WARS[wars[maxi(0, wars.find(wid) - 1)]]
	var b := mk_button(start_layer, Rect2(50, 120, 770, 318), "", 18,
		(func() -> void: toast("先拿到「%s」的明星印章，才能到%s。" % [prev.stamp, war.place])) if locked else open_tale.bind(wid))
	style_button(b, Color("ffe9a8") if done >= n else (Color("cfc8dc") if locked else PAPER))
	panel(b, Rect2(20, 20, 150, 150), sb(Color("7a2420"), INK, 4, 22))
	var boss_pic := art_node(b, Rect2(31, 31, 128, 128), str(war.boss), "", 70, "plain")
	if locked:
		boss_pic.modulate = Color(0.08, 0.06, 0.12)
	label(b, Rect2(190, 16, 560, 26), "第 %d 站　%s・%s　　難度 %s" % [int(war.stop), war.city, war.place, "★".repeat(int(war.get("stars", 1)))], 17, Color("8a5a2a"), true, HORIZONTAL_ALIGNMENT_LEFT)
	label(b, Rect2(182, 42, 560, 44), "《%s》" % war.title, 30, INK, true, HORIZONTAL_ALIGNMENT_LEFT)
	wrap_label(b, Rect2(192, 90, 556, 84), war.intro, 15, INK, HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_TOP)
	for k in n:
		var st: Dictionary = war.stages[k]
		var x := 20.0 + k * 92.0
		var ink := INK if k <= done else Color(INK, 0.5)
		panel(b, Rect2(x, 186, 84, 76), sb(GREEN if k < done else (COIN if k == done else Color(INK, 0.15)), INK, 2, 12))
		if str(st.hero) != "":
			var face := art_node(b, Rect2(x + 22, 190, 40, 40), "hero_" + str(st.hero), "", 22)
			face.modulate.a = 1.0 if k <= done else 0.55
		else:
			label(b, Rect2(x, 190, 84, 40), "自選", 18, ink, true)
		label(b, Rect2(x, 232, 84, 26), "✓ 過關" if k < done else "第 %d 關" % (k + 1), 14, ink, true)
	label(b, Rect2(20, 270, 500, 34), "每一關劇情會指定一位攤販；牌組自己挑，也可以用預設牌組。", 14, Color(INK, 0.75), false, HORIZONTAL_ALIGNMENT_LEFT)
	label(b, Rect2(450, 268, 300, 38), ("先打完%s篇" % prev.place) if locked else ("完結" if done >= n else ("開始" if done == 0 else "繼續第 %d 關" % (done + 1))),
		22, Color("b3261e"), true, HORIZONTAL_ALIGNMENT_RIGHT)
	if done >= n:
		stamp(b, Vector2(100, 92), str(war.stamp))
	# 巡迴路線：走過的站亮著，後面的還沒開
	panel(start_layer, Rect2(50, 448, 770, 100), sb(Color(0, 0, 0, 0.4), Color(GOLD, 0.45), 2, 16))
	label(start_layer, Rect2(70, 453, 400, 24), "巡迴路線：從北一路往南", 15, CREAM, true, HORIZONTAL_ALIGNMENT_LEFT)
	label(start_layer, Rect2(500, 453, 300, 24), "點站名可以換看別的章節", 13, Color("a8a0c0"), false, HORIZONTAL_ALIGNMENT_RIGHT)
	var from := war_route_from()
	if from > 0:   # 前面還有排不下的站
		var prev_b := mk_button(start_layer, Rect2(262, 452, 104, 26), "‹ 前面的站", 13, _war_view.bind(str(wars[from - 1])))
		style_button(prev_b, Color("3a3350"))
	if from + WAR_SLOTS < wars.size() + 1:   # 後面還有排不下的站
		var next_b := mk_button(start_layer, Rect2(374, 452, 104, 26), "後面的站 ›", 13, _war_view.bind(str(wars[mini(wars.size() - 1, from + WAR_SLOTS)])))
		style_button(next_b, Color("3a3350"))
	for slot in WAR_SLOTS:
		var k: int = from + slot
		var cx := 112.0 + slot * 129.0
		var open: bool = k < wars.size()
		if slot > 0:
			panel(start_layer, Rect2(cx - 129 + 16, 497, 97, 4), sb(Color(GOLD, 0.6 if open else 0.2), NO_COLOR, 0, 2))
		var here: bool = open and str(wars[k]) == wid
		var can: bool = open and war_open(str(wars[k]))
		if here:
			panel(start_layer, Rect2(cx - 62, 480, 124, 64), sb(Color(GOLD, 0.2), Color(GOLD, 0.9), 2, 12))
		panel(start_layer, Rect2(cx - 14, 485, 28, 28), sb((PICK if can else Color("8a7a5a")) if open else Color("5a5470"), INK, 3, 14))
		var stop_name: String = str(STORY.WARS[wars[k]].place) if open else ("下一站準備中" if k == wars.size() else "？")
		label(start_layer, Rect2(cx - 62, 516, 124, 24), stop_name, 14, CREAM if open else Color("a8a0c0"), open)
		if open and tale_done(str(wars[k])) >= STORY.stages(str(wars[k])).size():
			label(start_layer, Rect2(cx - 14, 485, 28, 28), "✓", 16, INK, true)
		elif open and not can:
			label(start_layer, Rect2(cx - 14, 485, 28, 28), "鎖", 13, INK, true)
		if open and not here:
			var hit := mk_button(start_layer, Rect2(cx - 62, 480, 124, 64), "", 12, _war_view.bind(str(wars[k])))
			hit.flat = true
			hit.modulate.a = 0.0
	# 攤販外傳
	var side := mk_button(start_layer, Rect2(50, 558, 770, 102), "", 18, render_sides)
	style_button(side, STORY_C)
	panel(side, Rect2(14, 11, 80, 80), sb(Color(PAPER, 0.85), INK, 3, 16))
	art_node(side, Rect2(22, 19, 64, 64), "bosslady", "", 36, "plain")
	label(side, Rect2(110, 12, 400, 36), "攤販外傳", 26, INK, true, HORIZONTAL_ALIGNMENT_LEFT)
	label(side, Rect2(110, 52, 470, 36), "六位攤販各自的小故事，每篇四關，用故事準備好的牌組。", 15, INK, false, HORIZONTAL_ALIGNMENT_LEFT)
	label(side, Rect2(570, 30, 180, 42), "過了 %d／%d 關" % [tale_total(), STORY.TALES.size() * STORY.PRIZES.size()], 18, Color("b3261e"), true, HORIZONTAL_ALIGNMENT_RIGHT)
	# 右：這一章的限定獎勵
	var rp := plain(start_layer, Rect2(840, 120, 390, 540))
	panel(rp, Rect2(0, 0, 390, 540), sb(Color(0, 0, 0, 0.4), Color(GOLD, 0.45), 2, 16))
	label(rp, Rect2(0, 10, 390, 28), "%s篇　限定獎勵" % war.place, 19, PICK, true)
	label(rp, Rect2(0, 38, 390, 20), "限定卡只有這裡拿得到：卡包抽不到，屑屑也換不到", 12, CREAM)
	var y := 64.0
	for k in n:
		for g in prize_gifts(war.stages[k].prize):
			gift_row(rp, Rect2(14, y, 362, 72), g, k)
			y += 78.0


## 限定獎勵的一列：小圖、名字、第幾關送（拿到了沒）。造型拿到之後可以在這裡換上、換回。
func gift_row(parent: Control, r: Rect2, g: Dictionary, stage_i: int) -> void:
	var have := gift_have(g)
	var row := plain(parent, r, Control.MOUSE_FILTER_STOP if str(g.kind) == "card" else Control.MOUSE_FILTER_IGNORE)
	panel(row, Rect2(Vector2.ZERO, r.size), sb(PAPER if have else Color("5a5470"), INK, 3, 12))
	var pic := plain(row, Rect2(6, 6, 60, 60))
	var sub := "已經拿到" if have else "過第 %d 關" % (stage_i + 1)
	match str(g.kind):
		"back":
			var cb := card_back(pic, Vector2(1, -12), my_hero, int(g.id))
			cb.scale = Vector2(0.62, 0.62)
			if have:
				sub += "　到夜市備攤的「熟練度」換上"
		"card":
			var d: Dictionary = DB.CARDS[g.id]
			panel(pic, Rect2(2, 2, 56, 56), sb(Color(DB.CLS_COLOR[d.get("cls", "neutral")]), Color(DB.RARITY[DB.rar_of(str(g.id))].color), 3, 10))
			art_node(pic, Rect2(8, 8, 44, 44), str(g.id), d.art, 26)
			sub += "　%s×%d" % [DB.RARITY[DB.rar_of(str(g.id))].name, DB.limit_of(str(g.id))]
			row.mouse_entered.connect(_on_cell_hover.bind(str(g.id), row))
			row.mouse_exited.connect(hide_preview)
			row.gui_input.connect(_on_cell_input.bind(str(g.id), row, Callable()))
		"skin":
			var sk: Dictionary = META.SKINS[g.id]
			panel(pic, Rect2(2, 2, 56, 56), sb(Color(DB.CLS_COLOR[DB.CARDS[sk.card].get("cls", "neutral")]), GOLD, 3, 10))
			art_node(pic, Rect2(8, 8, 44, 44), str(sk.img), "", 26)
			sub += "　【%s】的造型" % DB.CARDS[sk.card].name
		"title":
			panel(pic, Rect2(2, 14, 56, 32), sb(Color("7a1d2a"), GOLD, 2, 8))
			label(pic, Rect2(2, 14, 56, 32), "稱號", 15, PICK, true)
	if not have:
		pic.modulate = Color(0.62, 0.62, 0.68)
	label(row, Rect2(76, 9, 280, 26), str(g.name), 16, INK if have else CREAM, true, HORIZONTAL_ALIGNMENT_LEFT)
	label(row, Rect2(76, 38, 280, 24), sub, 12, Color("1f7a3a") if have else PICK, have, HORIZONTAL_ALIGNMENT_LEFT)
	if str(g.kind) == "skin" and have:
		var on: bool = str(my_skins().get(str(META.SKINS[g.id].card), "")) == str(g.id)
		style_button(mk_button(row, Rect2(r.size.x - 100, 6, 92, 30), "換回原本" if on else "換上", 13, toggle_skin.bind(str(g.id))), Color("c9c2dd") if on else Color("9be38a"))


## 攤販外傳：六位攤販各一篇。
func render_sides() -> void:
	screen_begin("sides", "攤販外傳", render_story)
	label(start_layer, Rect2(0, 76, W, 26), "選一位攤販，看他的故事。用故事準備好的牌組打，不用自己有卡；輸了可以馬上重來。", 17, CREAM)
	var ids: Array = STORY.TALES.keys()
	for i in ids.size():
		var hid := str(ids[i])
		var tale: Dictionary = STORY.TALES[hid]
		var done := tale_done(hid)
		var total: int = tale.stages.size()
		var r := Rect2(70.0 + (i % 3) * 386.0, 116.0 + floorf(i / 3.0) * 286.0, 368, 272)
		var b := mk_button(start_layer, r, "", 18, open_tale.bind(hid))
		style_button(b, Color("ffe9a8") if done >= total else PAPER)
		panel(b, Rect2(18, 18, 96, 96), sb(Color(DB.CLS_COLOR[hid]), INK, 4, 18))
		art_node(b, Rect2(24, 24, 84, 84), "hero_" + hid, DB.HEROES[hid].art, 50, META.HERO_AMBIENT[hid] if hero_fancy(hid) else "")
		label(b, Rect2(126, 20, 230, 26), DB.HEROES[hid].name, 17, Color("8a5a2a"), true, HORIZONTAL_ALIGNMENT_LEFT)
		wrap_label(b, Rect2(126, 46, 232, 62), tale.title, 24, INK, HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_TOP)
		wrap_label(b, Rect2(18, 120, 332, 92), tale.intro, 14, INK, HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_TOP)
		for k in total:
			panel(b, Rect2(18.0 + k * 44.0, 222, 38, 30), sb(GREEN if k < done else (COIN if k == done else Color(INK, 0.15)), INK, 2, 9))
			label(b, Rect2(18.0 + k * 44.0, 222, 38, 30), "✓" if k < done else str(k + 1), 16, INK if k <= done else Color(INK, 0.5), true)
		label(b, Rect2(200, 222, 152, 30), "完結" if done >= total else ("開始" if done == 0 else "繼續第 %d 關" % (done + 1)), 18, Color("b3261e"), true, HORIZONTAL_ALIGNMENT_RIGHT)


func open_tale(hid: String) -> void:
	if STORY.is_war(hid) and not war_open(hid):
		return
	tale_hero = hid
	if STORY.is_war(hid):
		war_view = hid
	tale_at = mini(tale_done(hid), STORY.stages(hid).size() - 1)
	if STORY.is_war(hid) and not DB.HEROES.has(war_hero):
		war_hero = my_hero
	render_tale()


func _pick_stage(i: int) -> void:
	tale_at = i
	refresh_screen.call_deferred()


## 一副牌組有哪些卡，排成小格子（移上去可以放大）。
func tale_deck_grid(rp: Control, deck: Array, origin: Vector2, per_row: int, cell_w: float, step: float) -> void:
	var kinds: Array = []
	for id in deck:
		if not kinds.has(id):
			kinds.append(id)
	kinds.sort_custom(func(a, b) -> bool: return [DB.CARDS[a].cost, a] < [DB.CARDS[b].cost, b])
	for k in kinds.size():
		var id: String = kinds[k]
		var cell := plain(rp, Rect2(origin.x + (k % per_row) * step, origin.y + floorf(float(k) / per_row) * step, cell_w, cell_w), Control.MOUSE_FILTER_STOP)
		panel(cell, Rect2(0, 0, cell_w, cell_w), sb(Color(DB.CLS_COLOR[DB.CARDS[id].get("cls", "neutral")]), Color(DB.RARITY[DB.rar_of(id)].color), 3, 9))
		art_node(cell, Rect2(5, 5, cell_w - 10, cell_w - 10), card_img(id), DB.CARDS[id].art, 24)
		if deck.count(id) > 1:
			badge(cell, Vector2(cell_w - 8, cell_w - 8), 9, str(deck.count(id)), COIN, Color.WHITE, 12)
		cell.mouse_entered.connect(_on_cell_hover.bind(id, cell))
		cell.mouse_exited.connect(hide_preview)
		cell.gui_input.connect(_on_cell_input.bind(id, cell, Callable()))


## 一篇故事的關卡畫面：左邊每一關，右邊選到的那一關（對手、特殊規則、牌組、獎勵）。主線還可以挑牌組。
func render_tale() -> void:
	var tale: Dictionary = STORY.tale(tale_hero)
	var war: bool = STORY.is_war(tale_hero)
	var done := tale_done(tale_hero)
	var n: int = tale.stages.size()
	var me := tale_me()
	screen_begin("tale", tale.title, render_story if war else render_sides)
	label(start_layer, Rect2(0, 72, W, 24), ("明星夜市戰役　第 %d 站　%s・%s　　難度 %s" % [int(tale.stop), tale.city, tale.place, "★".repeat(int(tale.get("stars", 1)))]) if war else "主角：%s" % DB.HEROES[tale_hero].name, 16, CREAM)
	# 左：每一關（關卡多就排緊一點）
	var small := n > 4
	var rh := 560.0 / n
	var bh := rh - (8.0 if small else 12.0)
	var ps := 46.0 if small else 92.0
	for i in n:
		var st: Dictionary = tale.stages[i]
		var foe := stage_foe(st, tale_me(tale_hero, i))
		var open: bool = i <= done
		var b := mk_button(start_layer, Rect2(50, 112.0 + i * rh, 400, bh), "", 18, _pick_stage.bind(i))
		style_button(b, (STORY_C if i == tale_at else PAPER) if open else Color("5a5470"))
		b.disabled = not open
		var px := 10.0 if small else 14.0
		var py := (bh - ps) / 2
		panel(b, Rect2(px, py, ps, ps), sb(Color(DB.CLS_COLOR[foe.hero]) if open else Color("3a3550"), INK, 3, 10 if small else 16))
		if open:
			art_node(b, Rect2(px + ps * 0.065, py + ps * 0.065, ps * 0.87, ps * 0.87), str(foe.img), DB.HEROES[foe.hero].art, 24 if small else 44)
		else:
			label(b, Rect2(px, py, ps, ps), "？", 24 if small else 44, CREAM, true)
		var tx := px + ps + (10.0 if small else 14.0)
		var tw := 400.0 - tx - 10.0
		var boss := "　頭目" if i == n - 1 else ""
		if small:
			label(b, Rect2(tx, 6, tw, 24), ("第 %d 關%s　%s" % [i + 1, boss, st.name]) if open else "第 %d 關　過了前一關就開放" % (i + 1), 16, INK if open else CREAM, true, HORIZONTAL_ALIGNMENT_LEFT)
			var who: String = "自選攤販" if str(st.get("hero", "")) == "" else str(DB.HEROES[st.hero].name)
			label(b, Rect2(tx, 31, tw, 22), (("已過關　%s" % who) if i < done else "%s　對　%s" % [who, foe.name]) if open else "", 13, Color("1f7a3a") if i < done else INK, i < done, HORIZONTAL_ALIGNMENT_LEFT)
		else:
			label(b, Rect2(tx, 20, tw, 24), "第 %d 關%s" % [i + 1, boss], 15, Color("b3261e") if open else CREAM, true, HORIZONTAL_ALIGNMENT_LEFT)
			label(b, Rect2(tx, 44, tw, 34), st.name if open else "過了前一關就開放", 22 if open else 17, INK if open else CREAM, true, HORIZONTAL_ALIGNMENT_LEFT)
			label(b, Rect2(tx, 80, tw, 24), ("已過關" if i < done else "對手：%s" % foe.name) if open else "", 15, Color("1f7a3a") if i < done else INK, i < done, HORIZONTAL_ALIGNMENT_LEFT)
	# 右：選到的那一關
	var s: Dictionary = tale.stages[tale_at]
	var who_is := stage_foe(s, me)
	var fh: String = who_is.hero
	var rp := plain(start_layer, Rect2(474, 112, 766, 548))
	panel(rp, Rect2(0, 0, 766, 548), sb(Color(0, 0, 0, 0.4), Color(GOLD, 0.45), 2, 16))
	panel(rp, Rect2(26, 24, 128, 128), sb(Color(DB.CLS_COLOR[fh]), INK, 4, 22))
	art_node(rp, Rect2(34, 32, 112, 112), str(who_is.img), DB.HEROES[fh].art, 60, "plain")
	label(rp, Rect2(176, 22, 560, 40), "第 %d 關　%s" % [tale_at + 1, s.name], 28, PICK, true, HORIZONTAL_ALIGNMENT_LEFT)
	label(rp, Rect2(176, 64, 560, 26), "對手：%s　　電腦：%s" % [who_is.name, LEVELS[int(s.level)].name], 18, Color.WHITE, true, HORIZONTAL_ALIGNMENT_LEFT)
	var edge: Array = []
	if int(s.hp) > 0:
		edge.append("生命 +%d" % int(s.hp))
	if int(s.cards) > 0:
		edge.append("起手多 %d 張牌" % int(s.cards))
	if int(s.coin) > 0:
		edge.append("銅板 +%d" % int(s.coin))
	var pw: Dictionary = DB.HEROES[fh].power
	wrap_label(rp, Rect2(176, 92, 560, 62 if war else 70), "攤販能力【%s】%s%s" % [pw.name, pw.text, ("\n對手" + "、".join(edge)) if not edge.is_empty() else ""], 15, CREAM, HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_TOP)
	var ry := 158.0 if war else 170.0
	var rule_h := 82.0 if war else 92.0
	panel(rp, Rect2(26, ry, 714, rule_h), sb(Color("ffe08a"), INK, 3, 14))
	label(rp, Rect2(42, ry + 5, 680, 26), "特殊規則：" + str(s.rule[0]), 18 if war else 19, Color("b3261e"), true, HORIZONTAL_ALIGNMENT_LEFT)
	wrap_label(rp, Rect2(42, ry + 31, 682, rule_h - 36), s.rule[1], 15 if war else 16, INK, HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_TOP)
	var deck := story_deck(tale_hero, tale_at)
	if war:
		# 上場的攤販：劇情指定的就寫出來，沒指定的六位挑一位
		label(rp, Rect2(26, 248, 96, 36), "上場攤販", 15, CREAM, true, HORIZONTAL_ALIGNMENT_LEFT)
		if str(s.hero) != "":
			panel(rp, Rect2(124, 248, 36, 36), sb(Color(DB.CLS_COLOR[me]), INK, 2, 9))
			art_node(rp, Rect2(127, 251, 30, 30), "hero_" + me, "", 18)
			label(rp, Rect2(170, 248, 560, 36), "%s（這一關劇情指定）" % DB.HEROES[me].name, 16, Color.WHITE, true, HORIZONTAL_ALIGNMENT_LEFT)
		else:
			var hk := 0
			for hid in DB.HEROES:
				var hb := mk_button(rp, Rect2(124.0 + hk * 44.0, 247, 38, 38), "", 12, _war_pick_hero.bind(str(hid)))
				style_button(hb, PICK if str(hid) == me else Color(DB.CLS_COLOR[hid]).darkened(0.25))
				art_node(hb, Rect2(4, 4, 30, 30), "hero_" + str(hid), "", 18)
				hk += 1
			label(rp, Rect2(124.0 + hk * 44.0 + 8, 248, 330, 36), "%s（這一關自己挑）" % DB.HEROES[me].name, 16, Color.WHITE, true, HORIZONTAL_ALIGNMENT_LEFT)
		# 牌組：模式準備的，或自己排好的
		label(rp, Rect2(26, 290, 96, 36), "用哪副牌", 15, CREAM, true, HORIZONTAL_ALIGNMENT_LEFT)
		var list := war_decks(me)
		var at := war_deck_at(me)
		var short := false
		for k in list.size():
			var db := mk_button(rp, Rect2(124.0 + k * 88.0, 290, 84, 36), str(list[k].name), 13, _war_pick_deck.bind(me, k))
			db.clip_text = true
			db.disabled = not list[k].ok
			short = short or not list[k].ok
			style_button(db, PICK if k == at else (Color("9be38a") if k == 0 else Color("7bd0ff")))
		label(rp, Rect2(26, 328, 714, 20), "「%s」%d 張（移上去、手機按住可以看）%s" % [list[at].name, deck.size(), ("　灰色的牌組還沒排滿 %d 張" % DB.DECK_SIZE) if short else ""], 13, CREAM, true, HORIZONTAL_ALIGNMENT_LEFT)
		tale_deck_grid(rp, deck, Vector2(26, 350), 15, 44.0, 47.8)
	else:
		label(rp, Rect2(26, 274, 714, 24), "故事準備的牌組 %d 張（移上去、手機按住可以看）" % deck.size(), 15, CREAM, true, HORIZONTAL_ALIGNMENT_LEFT)
		tale_deck_grid(rp, deck, Vector2(26, 302), 13, 50.0, 55.0)
	var py2 := 444.0 if war else 420.0
	label(rp, Rect2(26, py2, 714, 24 if war else 26), ("再打贏一次：+%d 金幣" % STORY.AGAIN) if tale_at < done else "第一次過關：" + prize_text(STORY.prize(tale_hero, tale_at), STORY.packs(tale_hero, tale_at)), 15 if war else 18, MONEY, true)
	if tale_help(tale_hero, tale_at) > 0:
		label(rp, Rect2(26, py2 + (22 if war else 26), 714, 20 if war else 22), "阿嬤端來一碗補湯：這一關你多 %d 點生命" % tale_help(tale_hero, tale_at), 13 if war else 14, GREEN, true)
	var by := 488.0 if war else 474.0
	var bh2 := 50.0 if war else 60.0
	style_button(mk_button(rp, Rect2(120, by, 300, bh2), "開始這一關", 26, tale_start), STORY_C)
	style_button(mk_button(rp, Rect2(440, by, 206, bh2), "跳過對話開打", 18, tale_fight), Color("c9c2dd"))


func tale_start() -> void:
	play_talk(STORY.stages(tale_hero)[tale_at].before, tale_fight)


## 開一關要帶進對戰的設定。story.hero 是「哪一篇」的代號（主線是章節代號），story.me 才是玩家用的攤販。
func tale_opts(hid: String, i: int) -> Dictionary:
	var st: Dictionary = STORY.stages(hid)[i]
	var o := {mode = "story", story = {hero = hid, i = i, me = tale_me(hid, i)}, rules = st.get("rules", []).duplicate(), sr = st.get("sr", {}), field = st.get("field", ""),
		foe_board = st.get("foe_board", []), foe_hp = int(st.hp), foe_cards = int(st.cards), foe_coin = int(st.coin), my_hp = tale_help(hid, i)}
	if st.has("npc"):
		o["alias"] = STORY.CAST[st.npc]
	return o


func tale_fight() -> void:
	if tale_at > tale_done(tale_hero):
		render_tale()
		return
	talk = {}
	leave_room()
	var st: Dictionary = STORY.stages(tale_hero)[tale_at]
	var me := tale_me()
	var deck := story_deck(tale_hero, tale_at)
	new_game(me, STORY.foe_hero(st, me), deck, story_foe_deck(st, tale_at, me), 0, 0, int(st.level), tale_opts(tale_hero, tale_at))


## 打完一關：第一次過關給獎勵、開放下一關；沒過關就記一次，下次多一點生命。回傳這一場發的金幣。
func story_settle(lines: Array) -> int:
	var hid := str(G.story.hero)
	var i := int(G.story.i)
	if G.over != "win":
		result_note = "沒有過關，可以馬上再試一次"
		if tale_done(hid) <= i:
			var key := "%s:%d" % [hid, i]
			prof.story.fails[key] = int(prof.story.fails.get(key, 0)) + 1
			lines.append(["阿嬤端來一碗補湯：下次這一關你多 %d 點生命" % tale_help(hid, i), GREEN])
		return 0
	if tale_done(hid) > i:
		result_note = "又過了一次！獲得 %d 金幣" % STORY.AGAIN
		return STORY.AGAIN
	prof.story.done[hid] = i + 1
	prof.story.fails.erase("%s:%d" % [hid, i])
	var prize: Dictionary = STORY.prize(hid, i)
	prof.crumbs = int(prof.crumbs) + int(prize.crumbs)
	result_note = "過關！獲得 %d 金幣＋%d 屑屑" % [prize.coins, prize.crumbs]
	var pk := STORY.packs(hid, i)
	if pk > 0:
		prof.tickets = int(prof.tickets) + pk
		lines.append(["拿到卡包券 %d 張（到夜市服務處免費抽卡包）" % pk, PICK])
	for g in prize_gifts(prize):
		if not gift_have(g):
			gift_give(g)
			lines.append(["拿到%s" % g.name, PICK])
	if i == STORY.stages(hid).size() - 1:
		var tale: Dictionary = STORY.tale(hid)
		lines.append([("《%s》完結！蓋上「%s」的明星印章" % [tale.title, tale.stamp]) if STORY.is_war(hid) else "《%s》完結！" % tale.title, PICK])
	return int(prize.coins)


## 過關後：播結尾的對話，然後回到這一篇（停在下一關）。
func tale_after() -> void:
	var hid := str(G.story.hero)
	var i := int(G.story.i)
	show_start()
	tale_hero = hid
	tale_at = i
	play_talk(STORY.stages(hid)[i].after, open_tale.bind(hid))


func tale_back() -> void:
	show_start()
	render_tale()


## 播一段對話：點一下把字顯示完，再點換下一句；播完執行 done。
func play_talk(lines: Array, done: Callable) -> void:
	talk = {lines = lines, i = 0, st = STORY.stages(tale_hero)[tale_at], hero = tale_me(), done = done}
	render_talk()


func render_talk() -> void:
	if talk.is_empty():
		render_story()
		return
	screen_begin("talk", "")
	var ln: Array = talk.lines[int(talk.i)]
	var foe: Dictionary = stage_foe(talk.st, str(talk.hero))
	var who := str(ln[0])
	# 同行的夥伴（寫攤販的代號）站在主角這一邊；剛好是這一關對手的那位攤販就站對面
	var ally: bool = DB.HEROES.has(who) and (talk.st.has("npc") or who != str(foe.hero))
	var mine: bool = who == "me" or ally
	var left: String = who if ally else str(talk.hero)
	var other: Dictionary = STORY.CAST[who] if STORY.CAST.has(who) else foe
	label(start_layer, Rect2(0, 70, W, 30), "第 %d 關　%s" % [tale_at + 1, talk.st.name], 20, CREAM, true)
	panel(start_layer, Rect2(0, 408, W, 312), sb(Color("3a2036"), Color(GOLD, 0.5), 3, 0))   # 攤位的桌面
	for side in 2:
		var on: bool = mine == (side == 0)
		var img: String = "hero_" + left if side == 0 else str(other.img)
		var cls: String = left if side == 0 else str(foe.hero)
		var p := plain(start_layer, Rect2(150 if side == 0 else 874, 150, 256, 256))
		p.pivot_offset = Vector2(128, 256)
		panel(p, Rect2(0, 0, 256, 256), sb(Color(DB.CLS_COLOR[cls]), INK, 5, 36, Color(1.0, 0.85, 0.4, 0.7) if on else NO_COLOR, 18 if on else 0))
		art_node(p, Rect2(16, 16, 224, 224), img, "", 120, "plain" if on else "")
		if not on:
			p.modulate = Color(0.45, 0.42, 0.55)
			p.scale = Vector2(0.9, 0.9)
		elif speed > 0.0 and not sim:
			p.scale = Vector2(0.96, 0.96)
			p.create_tween().tween_property(p, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var nm: String = DB.HEROES[left].name if mine else str(other.name)
	panel(start_layer, Rect2(90, 448, 1100, 190), sb(PAPER, INK, 4, 22, Color(0, 0, 0, 0.5), 10))
	label(start_layer, Rect2(126 if mine else 934, 426, 220, 44), nm, 22, INK, true).add_theme_stylebox_override("normal", sb(STORY_C if mine else Color("ffb3a0"), INK, 4, 14))
	talk_lbl = wrap_label(start_layer, Rect2(130, 478, 1020, 130), ln[1], 28, INK, HORIZONTAL_ALIGNMENT_LEFT)
	label(start_layer, Rect2(90, 648, 1100, 28), "點一下繼續　%d／%d" % [int(talk.i) + 1, talk.lines.size()], 16, CREAM)
	if speed > 0.0 and not sim:
		talk_lbl.visible_ratio = 0.0
		talk["tw"] = talk_lbl.create_tween()
		talk.tw.tween_property(talk_lbl, "visible_ratio", 1.0, 0.1 + str(ln[1]).length() * 0.028)
	snd("emote", 0.7, 1.1 if mine else 0.9)
	var hit := plain(start_layer, Rect2(0, 0, W, H), Control.MOUSE_FILTER_STOP)
	hit.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			talk_next.call_deferred())
	style_button(mk_button(start_layer, Rect2(1110, 72, 140, 46), "跳過", 19, talk_skip), Color("c9c2dd"))


func talk_next() -> void:
	if talk.is_empty() or screen != "talk":
		return
	if is_instance_valid(talk_lbl) and talk_lbl.visible_ratio < 1.0:   # 字還沒跑完就點：直接顯示整句
		talk.tw.kill()
		talk_lbl.visible_ratio = 1.0
		return
	talk.i = int(talk.i) + 1
	if int(talk.i) >= talk.lines.size():
		talk_skip()
	else:
		render_talk()


func talk_skip() -> void:
	if talk.is_empty():
		return
	var done: Callable = talk.done
	talk = {}
	done.call()


func render_special() -> void:
	screen_begin("special", "特殊模式對戰", render_menu)
	label(start_layer, Rect2(0, 84, W, 28), "規則跟平常不一樣的玩法。明星夜市戰役不用錢，其他兩種要付入場費。", 18, CREAM)
	var c: Dictionary = prof.cut
	var cut_foot := "入場費 %d 金幣" % META.CUT_FEE
	if c.on:
		cut_foot = "挑戰中：第 %d 段，生命 %d／%d" % [int(c.act) + 1, int(c.hp), int(c.max_hp)]
	mode_tile(Rect2(40, 132, 380, 430), "夜市黑白切", "",
		"隨機派一位攤販，兩張卡挑一張現場組牌，再挑三個加持，走過三段夜市地圖。三個頭目各給 %d／%d／%d 金幣。" % META.CUT_PRIZES, cut_foot, CUT_C, render_cut, "cut")
	var wh: Dictionary = prof.wheel
	var wheel_foot := "入場費 %s 金幣" % money(META.WHEEL_FEE)
	if wh.on:
		wheel_foot = "挑戰中：過了 %d 關，生命 %d／%d" % [int(wh.stage), int(wh.hp), int(wh.max_hp)]
	mode_tile(Rect2(450, 132, 380, 430), "無盡夜市車輪戰", "",
		"挑一位攤販，帶你自己排的牌組上場，一關一關打到倒下為止。每 %d 關是強力攤販，每 %d 關是夜市大魔王；每過 %d 關補給一次。過關的金幣當場入袋。" % [
			META.WHEEL_STRONG, META.WHEEL_BOSS, META.WHEEL_SUPPLY], wheel_foot, WHEEL_C, render_wheel, "wheel")
	var war1 := war_now()
	mode_tile(Rect2(860, 132, 380, 430), "明星夜市戰役", "",
		"六位攤販一路往南，挑戰全台的明星夜市。一座夜市一章、每章八關，每關劇情指定一位攤販，牌組自己挑。還有只在這裡拿得到的限定卡。不用入場費。",
		"第 %d 站 %s篇 %d／%d 關" % [int(STORY.WARS[war1].stop), STORY.WARS[war1].place, tale_done(war1), STORY.stages(war1).size()], STORY_C, _open_war, "story")


# ---- 無盡夜市車輪戰（規則和數值在 meta.gd 的 WHEEL_*）

## 車輪戰的進度變了：存檔、重畫畫面（--simwheel 模擬的時候都不用）。
func wheel_refresh() -> void:
	if wheel_sim:
		return
	save_profile()
	render_wheel()


## 新的一趟：牌組是玩家幫這位攤販排好的那一副（複製一份，路上加的卡只算這一趟的）。
func wheel_blank(hid: String) -> Dictionary:
	return {on = true, hero = hid, phase = "boon", deck = wheel_own_deck(hid), boons = {}, pick = [], why = "start", cards = [], take = "",
		hp = META.WHEEL_HP, max_hp = META.WHEEL_HP, stage = 0, foe = "", last = "", earned = 0}


## 玩家現在幫這位攤販排的牌組；還沒排滿就用基本牌組。
func wheel_own_deck(hid: String) -> Array:
	var deck: Array = prof.decks.get(hid, [])
	return deck.duplicate() if deck.size() == DB.DECK_SIZE else DB.starter_of(hid)


## 現在要打第幾關（1 起算）。
func wheel_n() -> int:
	return int(prof.wheel.get("stage", 0)) + 1


## 第 n 關的大魔王：戰役哪一章的頭目、那一關的資料、規則的名稱和說明。
func wheel_boss(n: int) -> Dictionary:
	var b: Dictionary = META.WHEEL_BOSSES[(maxi(n, META.WHEEL_BOSS) / META.WHEEL_BOSS - 1) % META.WHEEL_BOSSES.size()]
	var st: Dictionary = STORY.stages(str(b.war)).back()
	return {war = str(b.war), st = st, npc = str(st.npc), rule = [str(st.rule[0]), str(b.get("text", st.rule[1]))]}


## 下一關的對手是哪位攤販：大魔王照戰役頭目用的牌組（跟玩家同一位就換人）；其他隨機挑，不會連續兩關遇到同一位。
func wheel_next_foe() -> String:
	var w: Dictionary = prof.wheel
	var n := wheel_n()
	if META.wheel_kind(n) == "boss":
		var f := STORY.foe_hero(wheel_boss(n).st, str(w.hero))
		if DB.HEROES.has(f) and f != str(w.hero):
			return f
	var pool: Array = other_heroes(str(w.hero)).filter(func(h: String) -> bool: return h != str(w.get("last", "")))
	if pool.is_empty():
		pool = other_heroes(str(w.hero))
	return str(pool.pick_random())


## 下一關的對手叫什麼、長什麼樣子：{name, img, hero, kind, rule, place}
func wheel_foe_info() -> Dictionary:
	var w: Dictionary = prof.wheel
	var n := wheel_n()
	var kind := META.wheel_kind(n)
	var foe := str(w.foe)
	if kind == "boss":
		var b := wheel_boss(n)
		var cast: Dictionary = STORY.CAST[b.npc]
		return {name = str(cast.name), img = str(cast.img), hero = foe, kind = kind, rule = b.rule, place = str(STORY.WARS[b.war].place)}
	return {name = str(DB.HEROES[foe].name), img = "hero_" + foe, hero = foe, kind = kind, rule = [], place = ""}


func wheel_roll_boons() -> Array:
	var w: Dictionary = prof.wheel
	return META.roll_boons(w.boons, str(w.hero), 3, w.deck, META.WHEEL_NOCAP)


## 進度缺了什麼就補上：牌組不見了、該挑加持卻沒有選項、該加卡卻沒有三張、下一關還沒有對手。
func wheel_fix() -> void:
	var w: Dictionary = prof.wheel
	if not w.on:
		return
	if w.deck.size() < META.WHEEL_DECK_MIN:
		w.deck = wheel_own_deck(str(w.hero))
	if not DB.HEROES.has(str(w.foe)) or str(w.foe) == str(w.hero):
		w.foe = wheel_next_foe()
	if str(w.phase) == "boon":
		if w.pick.is_empty():
			w.pick = wheel_roll_boons()
		if not w.pick.is_empty():
			return
		w.phase = "road"
	if str(w.phase) == "swap" and (not DB.CARDS.has(str(w.take)) or w.deck.size() < META.WHEEL_DECK_MAX):
		w.take = ""
		w.phase = "card"
	if str(w.phase) == "card":
		if w.cards.is_empty():
			w.cards = cut_roll_cards(str(w.hero), w.deck, 3)
		if w.cards.is_empty():
			w.phase = "road"
	if not str(w.phase) in ["supply", "card", "swap"]:
		w.phase = "road"


## 讀回車輪戰的進度：攤販、卡片、加持都要對得上，不然就當作沒在玩。
func load_wheel(d) -> void:
	if not (d is Dictionary) or d.get("on", false) != true or not DB.HEROES.has(str(d.get("hero", ""))):
		return
	var hid := str(d.hero)
	if str(d.get("phase", "")) == "draft":   # 以前「兩張挑一張」選到一半的那一趟：現在不選牌了，入場費退回去
		prof.coins = int(prof.coins) + META.WHEEL_FEE
		menu_note = "無盡夜市車輪戰改成帶自己的牌組上場。你選牌選到一半的那一趟，退還 %s 金幣。" % money(META.WHEEL_FEE)
		return
	var w := wheel_blank(hid)
	w.deck = []
	if d.get("deck") is Array:
		for id in d.deck:
			if DB.CARDS.has(str(id)) and DB.usable(str(id), hid) and w.deck.size() < META.WHEEL_DECK_MAX:
				w.deck.append(str(id))
	if d.get("boons") is Dictionary:
		for b in d.boons:
			if META.boon_for(str(b), hid) and _num(d.boons[b]) > 0:
				w.boons[str(b)] = mini(_num(d.boons[b]), META.wheel_boon_max(str(b)))
	if d.get("cards") is Array:
		for id in d.cards:
			if DB.CARDS.has(str(id)) and DB.usable(str(id), hid) and w.cards.size() < 3:
				w.cards.append(str(id))
	if d.get("pick") is Array:
		for b in d.pick:
			if META.boon_for(str(b), hid) and w.pick.size() < 3:
				w.pick.append(str(b))
	w.take = str(d.get("take", ""))
	w.why = str(d.get("why", "start"))
	w.stage = _num(d.get("stage", 0))
	w.earned = _num(d.get("earned", 0))
	w.max_hp = clampi(_num(d.get("max_hp", META.WHEEL_HP)), 1, 999)
	w.hp = clampi(_num(d.get("hp", w.max_hp)), 1, int(w.max_hp))
	w.foe = str(d.get("foe", ""))
	w.last = str(d.get("last", ""))
	var ph := str(d.get("phase", ""))
	w.phase = ph if ph in ["boon", "road", "supply", "card", "swap"] else "road"
	prof.wheel = w
	wheel_fix()


func render_wheel() -> void:
	var w: Dictionary = prof.wheel
	if wheel_back_give():   # 加這個獎勵之前就打倒過第 30 關大魔王的人：補發
		if wheel_note == "":
			wheel_note = "你打倒過第 %d 關的大魔王：補送卡背「%s」，到夜市備攤就能換上！" % [META.WHEEL_BACK_AT, META.WHEEL_BACK.name]
		save_profile()
	screen_begin("wheel", "無盡夜市車輪戰", render_special)
	if not w.on:
		draw_wheel_intro()
	elif wheel_view == "deck":
		draw_cut_grid("你的牌組（%d 張）" % w.deck.size(), "最多 %d 張。" % META.WHEEL_DECK_MAX, Callable(), Callable(), w.deck)
		style_button(mk_button(start_layer, Rect2(W / 2 - 120, 640, 240, 56), "回去", 20, wheel_show_deck.bind(false)), Color("c9c2dd"))
	else:
		match str(w.phase):
			"boon":
				draw_wheel_boons()
			"supply":
				draw_wheel_supply()
			"card":
				draw_wheel_cards()
			"swap":
				draw_wheel_swap()
			_:
				draw_wheel_road()


func draw_wheel_intro() -> void:
	label(start_layer, Rect2(0, 76, W, 28), wheel_note if wheel_note != "" else "付 %s 金幣入場，挑一位攤販、帶你自己排的牌組，一關一關打到倒下為止。" % money(META.WHEEL_FEE), 19,
		MONEY if wheel_note != "" else CREAM, true)
	var steps := [
		["挑一位攤販", "hero_" + (wheel_hero if DB.HEROES.has(wheel_hero) else my_hero), "六位攤販自己挑一位，用你在夜市備攤幫他排好的牌組。"],
		["帶自己的牌組", "takeout", "就是你平常那副 %d 張的牌組：收的卡越好，走得越遠。開始前再從三個招牌加持裡挑一個。" % META.WHEEL_DECK],
		["一關一關打", "map_fight", "對手隨機出現，越後面越強。每 %d 關是強力攤販，每 %d 關是帶著特殊規則的夜市大魔王。生命一路帶著走，打贏只回 %d 點。" % [META.WHEEL_STRONG, META.WHEEL_BOSS, META.WHEEL_WIN_HEAL]],
		["每 %d 關補給" % META.WHEEL_SUPPLY, "bigger", "三樣挑一樣：生命回滿、加一張卡（三選一，牌組最多 %d 張）、招牌加持（三選一，有些沒有上限）。" % META.WHEEL_DECK_MAX],
	]
	for i in steps.size():
		var tile := plain(start_layer, Rect2(64.0 + i * 292.0, 110, 276, 204))
		panel(tile, Rect2(0, 0, 276, 204), sb(PAPER, INK, 4, 16, Color(0, 0, 0, 0.5), 6))
		badge(tile, Vector2(30, 28), 18, str(i + 1), WHEEL_C, INK, 20)
		label(tile, Rect2(0, 10, 276, 32), steps[i][0], 22, INK, true)
		panel(tile, Rect2(106, 46, 64, 64), sb(WHEEL_C, INK, 3, 12))
		art_node(tile, Rect2(112, 52, 52, 52), steps[i][1], "", 30, "plain")
		wrap_label(tile, Rect2(14, 112, 248, 88), steps[i][2], 14, INK)
	# 挑攤販
	if not DB.HEROES.has(wheel_hero):
		wheel_hero = my_hero
	var ids: Array = DB.HEROES.keys()
	for i in ids.size():
		var hid := str(ids[i])
		var h: Dictionary = DB.HEROES[hid]
		var hb := mk_button(start_layer, Rect2(64.0 + i * 194.0, 324, 182, 108), "", 16, _wheel_hero.bind(hid))
		style_button(hb, Color(DB.CLS_COLOR[hid]))
		if hid == wheel_hero:
			var ring := sb(NO_COLOR, Color.WHITE, 4, 14, Color(1, 1, 1, 0.6), 10)
			ring.draw_center = false
			panel(hb, Rect2(-4, -4, 190, 116), ring)
		art_node(hb, Rect2(10, 10, 60, 60), "hero_" + hid, h.art, 34)
		wrap_label(hb, Rect2(72, 8, 106, 44), h.name, 17, INK)
		label(hb, Rect2(72, 52, 106, 20), "「%s」" % h.power.name, 13, INK, true)
		label(hb, Rect2(0, 80, 182, 22), "就用這位　✓" if hid == wheel_hero else "點一下換這位", 13, INK, hid == wheel_hero)
	label(start_layer, Rect2(0, 442, W, 24), "過一關 +%d 金幣　強力攤販 +%d　夜市大魔王 +%s 金幣和 %d 屑屑　　過關的金幣當場入袋，輸了也不會收回" % [int(META.WHEEL_PAY.small),
		int(META.WHEEL_PAY.strong), money(int(META.WHEEL_PAY.boss)), META.WHEEL_BOSS_CRUMBS], 16, MONEY, true)
	var plus: Array = []
	for k in [5, 10, 20, 30]:
		plus.append("第 %d 關 %s" % [k, wheel_bonus_full(k)])
	label(start_layer, Rect2(0, 467, W, 22), "過關加碼　" + "　".join(plus) + "　再往後還有更多", 14, Color("ffe08a"), true)
	label(start_layer, Rect2(0, 490, W, 22), "最遠過了 %d 關　　挑戰過 %d 次　　打倒大魔王 %d 次" % [int(prof.stats.wheel_best), int(prof.stats.wheel_runs), int(prof.stats.wheel_bosses)],
		14, Color("d8cfee"))
	var enough: bool = prof.coins >= META.WHEEL_FEE
	var ready: bool = deck_ready(wheel_hero)
	label(start_layer, Rect2(0, 516, W, 24), ("帶%s的牌組「%s」上場（%d 張）。想換牌，先到主畫面的「夜市備攤」排好。" % [DB.HEROES[wheel_hero].name, deck_name(wheel_hero), DB.DECK_SIZE]) if ready
		else "%s的牌組還沒排滿 %d 張：先到主畫面的「夜市備攤」排好，或換一位攤販。" % [DB.HEROES[wheel_hero].name, DB.DECK_SIZE], 16, CREAM if ready else Color("ff8a8a"), true)
	var b := mk_button(start_layer, Rect2(W / 2 - 290, 552, 580, 70),
		"牌組還沒排滿，不能開始" if not ready else ("付 %s 金幣，用%s開始挑戰" % [money(META.WHEEL_FEE), DB.HEROES[wheel_hero].name]) if enough else "金幣不夠：入場費要 %s 金幣" % money(META.WHEEL_FEE), 25, wheel_begin)
	style_button(b, WHEEL_C)
	b.disabled = not enough or not ready


func _wheel_hero(hid: String) -> void:
	wheel_hero = hid
	ui_snd("ui_tab")
	refresh_screen.call_deferred()


## 左邊的攤販資訊：生命、過了幾關、招牌加持。
func draw_wheel_hero(rect: Rect2) -> void:
	var w: Dictionary = prof.wheel
	var hid: String = w.hero
	var h: Dictionary = DB.HEROES[hid]
	var box := plain(start_layer, rect)
	panel(box, Rect2(Vector2.ZERO, rect.size), sb(Color(0, 0, 0, 0.4), Color(GOLD, 0.45), 2, 16))
	panel(box, Rect2(rect.size.x / 2 - 50, 14, 100, 100), sb(Color(DB.CLS_COLOR[hid]), INK, 4, 16))
	art_node(box, Rect2(rect.size.x / 2 - 44, 20, 88, 88), "hero_" + hid, h.art, 50)
	label(box, Rect2(0, 118, rect.size.x, 32), h.name, 24, Color.WHITE, true)
	wrap_label(box, Rect2(14, 150, rect.size.x - 28, 40), "攤販能力「%s」：%s" % [h.power.name, h.power.text], 13, PICK)
	var f := clampf(float(w.hp) / maxf(1.0, float(w.max_hp)), 0.0, 1.0)
	panel(box, Rect2(20, 196, rect.size.x - 40, 28), sb(Color("3a2030"), INK, 2, 8))
	if f > 0.0:
		panel(box, Rect2(23, 199, (rect.size.x - 46) * f, 22), sb(HP_C if f > 0.35 else Color("ff5a5a"), NO_COLOR, 0, 6))
	var hl := label(box, Rect2(20, 196, rect.size.x - 40, 28), "生命 %d／%d" % [int(w.hp), int(w.max_hp)], 16, Color.WHITE, true)
	hl.add_theme_constant_override("outline_size", 4)
	hl.add_theme_color_override("font_outline_color", INK)
	label(box, Rect2(0, 228, rect.size.x, 22), "過了 %d 關　已經拿到 %s 金幣" % [int(w.stage), money(int(w.earned))], 14, MONEY, true)
	var y := 256.0
	if not w.boons.is_empty():
		label(box, Rect2(0, y - 2, rect.size.x, 22), "招牌加持", 14, CREAM, true)
		y += 22.0
		var step := minf(40.0, (rect.size.y - y - 6) / maxf(1.0, w.boons.size()))
		for id in w.boons:
			var bd: Dictionary = META.BOONS[id]
			var cell := plain(box, Rect2(14, y, rect.size.x - 28, minf(36.0, step)), Control.MOUSE_FILTER_STOP)
			cell.tooltip_text = bd.text
			art_node(cell, Rect2(0, 1, minf(34.0, step - 2), minf(34.0, step - 2)), bd.img, "", 16)
			label(cell, Rect2(42, 0, rect.size.x - 70, minf(36.0, step)), bd.name + ("　x%d" % int(w.boons[id]) if int(w.boons[id]) > 1 else ""), 15 if step >= 30.0 else 13, Color.WHITE, true, HORIZONTAL_ALIGNMENT_LEFT)
			y += step


## 中間三格的位置（挑加持、補給、挑卡都用這個）。
func wheel_slot(i: int) -> Rect2:
	return Rect2(316.0 + i * 206.0, 124, 198, 396)


func draw_wheel_boons() -> void:
	var w: Dictionary = prof.wheel
	var hd := label(start_layer, Rect2(0, 78, W, 36), "牌組完成！挑一個招牌加持，整趟都有效" if str(w.why) == "start" else "補給：三個招牌加持挑一個", 23, GOLD, true)
	hd.add_theme_constant_override("outline_size", 6)
	hd.add_theme_color_override("font_outline_color", INK)
	draw_wheel_hero(Rect2(30, 122, 270, 470))
	for i in w.pick.size():
		var id: String = w.pick[i]
		var bd: Dictionary = META.BOONS[id]
		var btn := mk_button(start_layer, wheel_slot(i), "", 20, wheel_boon.bind(id))
		style_button(btn, PAPER)
		panel(btn, Rect2(49, 22, 100, 100), sb(Color(DB.CLS_COLOR[bd.hero]) if bd.has("hero") else WHEEL_C, INK, 4, 18))
		art_node(btn, Rect2(61, 34, 76, 76), bd.img, "", 34, "plain")
		label(btn, Rect2(0, 132, 198, 34), bd.name, 24, INK, true)
		wrap_label(btn, Rect2(14, 170, 170, 130), bd.text, 15, INK)
		if bd.has("hero"):
			label(btn, Rect2(0, 306, 198, 22), "%s專屬" % DB.HEROES[bd.hero].name, 14, Color("b3261e"), true)
		var have := int(w.boons.get(id, 0))
		if META.WHEEL_NOCAP.has(id):
			label(btn, Rect2(0, 334, 198, 22), ("已經有 %d 個，" % have if have > 0 else "") + "沒有上限", 13, Color("b3261e"), true)
		elif have > 0:
			label(btn, Rect2(0, 334, 198, 22), "已經有 %d 個（最多 %d 個）" % [have, int(bd.max)], 13, Color(INK, 0.7))
	draw_cut_deck(Rect2(940, 122, 310, 470), w.deck, META.WHEEL_DECK_MAX)
	wheel_quit_btn(start_layer, Rect2(30, 610, 170, 46))


## 補給站三個窗口下面的選項。
func wheel_supply_slot(i: int) -> Rect2:
	return Rect2(WHEEL_STATION.position + Vector2(10.0 + i * 202.0, 244), Vector2(184, 148))


func draw_wheel_supply() -> void:
	var w: Dictionary = prof.wheel
	var hd := label(start_layer, Rect2(0, 78, W, 36), "過了第 %d 關！走進夜市補給站：三樣挑一樣" % int(w.stage), 23, GOLD, true)
	hd.add_theme_constant_override("outline_size", 6)
	hd.add_theme_color_override("font_outline_color", INK)
	draw_wheel_hero(Rect2(30, 122, 270, 470))
	# 整座補給站：一進來從右邊滑進畫面（像走到它面前）
	var live := wheel_live("supply:%d" % int(w.stage))
	var sc := plain(start_layer, WHEEL_STATION)
	sc.clip_contents = true
	var street := wheel_street(sc, int(w.stage) + 3)
	var hold := plain(sc, Rect2(Vector2.ZERO, WHEEL_STATION.size))
	wheel_pic(hold, Vector2.ZERO, "supply")
	var sign := label(hold, Rect2(160, 6, 288, 50), "夜市補給站", 30, GOLD, true)
	sign.add_theme_constant_override("outline_size", 6)
	sign.add_theme_color_override("font_outline_color", Color("2a0b12"))
	wheel_frame(WHEEL_STATION)
	if live:
		var x1 := street.position.x
		street.position.x = x1 + WHEEL_WALK
		hold.position.x = WHEEL_WALK
		var tw := sc.create_tween().set_parallel(true)
		tw.tween_property(street, "position:x", x1, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_property(hold, "position:x", 0.0, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		snd("ui_open")
	var full: bool = int(w.hp) >= int(w.max_hp)
	var opts := [
		["heal", "生命回滿", "power_bowl", "攤販的生命回到滿。現在 %d／%d。" % [int(w.hp), int(w.max_hp)], "生命已經是滿的" if full else "回復 %d 點" % (int(w.max_hp) - int(w.hp)), not full],
		["card", "加一張卡", "takeout", "隨機三張卡挑一張放進牌組。牌組最多 %d 張，滿了要換掉一張。" % META.WHEEL_DECK_MAX, "現在 %d 張" % w.deck.size(), true],
		["boon", "招牌加持", "bigger", "三個招牌加持挑一個，整趟都有效。有些加持在這裡沒有上限。", "現在 %d 個" % cut_boon_n_of(w.boons), true],
	]
	for i in opts.size():
		var r := wheel_supply_slot(i)
		var btn := mk_button(hold, Rect2(r.position - WHEEL_STATION.position, r.size), "", 20, wheel_supply.bind(str(opts[i][0])))
		style_button(btn, PAPER if opts[i][5] else Color("8a8296"))
		btn.disabled = not opts[i][5]
		label(btn, Rect2(0, 8, r.size.x, 30), str(opts[i][1]), 22, INK, true)
		wrap_label(btn, Rect2(12, 40, r.size.x - 24, 76), str(opts[i][3]), 13, INK)
		label(btn, Rect2(0, 120, r.size.x, 22), str(opts[i][4]), 14, Color("b3261e"), true)
		if live:   # 三張選項跟著補給站到了才一張一張掉下來
			var y1 := btn.position.y
			btn.position.y = y1 - 40.0
			btn.modulate.a = 0.0
			var bt := btn.create_tween()
			bt.tween_interval(0.75 + i * 0.12)
			bt.tween_property(btn, "modulate:a", 1.0, 0.12)
			bt.parallel().tween_property(btn, "position:y", y1, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	draw_cut_deck(Rect2(940, 122, 310, 470), w.deck, META.WHEEL_DECK_MAX)
	wheel_quit_btn(start_layer, Rect2(30, 610, 170, 46))
	label(start_layer, Rect2(220, 618, 700, 30), "選了就不能反悔。下一關：第 %d 關 %s" % [wheel_n(), META.WHEEL_KINDS[META.wheel_kind(wheel_n())].name], 14, Color("d8cfee"), false, HORIZONTAL_ALIGNMENT_LEFT)


func draw_wheel_cards() -> void:
	var w: Dictionary = prof.wheel
	var full: bool = w.deck.size() >= META.WHEEL_DECK_MAX
	label(start_layer, Rect2(0, 78, W, 32), "補給：三張卡挑一張" + ("（牌組滿了，挑完要換掉一張）" if full else "，放進牌組"), 24, GOLD, true)
	draw_wheel_hero(Rect2(30, 122, 270, 470))
	for i in w.cards.size():
		var id: String = w.cards[i]
		var b := mk_button(start_layer, wheel_slot(i), "", 20, wheel_card.bind(id))
		style_button(b, Color(DB.RARITY[DB.rar_of(id)].color))
		var card := make_card(id, 1.5, NO_COLOR, card_fancy(id))
		card.position = Vector2(6, 8)
		b.add_child(card)
		label(b, Rect2(0, 282, 198, 24), DB.RARITY[DB.rar_of(id)].name + ("　專用卡" if DB.CARDS[id].get("cls", "neutral") != "neutral" else ""), 15, INK, true)
		var have: int = w.deck.count(id)
		if have > 0:
			label(b, Rect2(0, 308, 198, 22), "牌組裡已經有 %d 張" % have, 13, INK, true)
	draw_cut_deck(Rect2(940, 122, 310, 470), w.deck, META.WHEEL_DECK_MAX)
	wheel_quit_btn(start_layer, Rect2(30, 610, 170, 46))


func draw_wheel_swap() -> void:
	var w: Dictionary = prof.wheel
	draw_cut_grid("牌組滿 %d 張了：點一張，換成【%s】" % [META.WHEEL_DECK_MAX, DB.CARDS[str(w.take)].name], "被換掉的那張會離開牌組。", wheel_swap, Callable(), w.deck)
	style_button(mk_button(start_layer, Rect2(W / 2 - 120, 640, 240, 56), "重新挑卡", 20, wheel_swap_cancel), Color("c9c2dd"))


## 上面那一排：這一輪十關，過了的打勾，現在這一關框起來。
func draw_wheel_strip(n: int) -> void:
	var base := (n - 1) / 10 * 10
	for i in 10:
		var k := base + i + 1
		var kd: Dictionary = META.WHEEL_KINDS[META.wheel_kind(k)]
		var done: bool = k < n
		var chip := label(start_layer, Rect2(316.0 + i * 61.0, 78, 58, 34), ("✓" if done else str(kd.short) + str(k)), 15, INK, true)
		chip.add_theme_stylebox_override("normal", sb(Color(Color(kd.col), 0.45 if done else 1.0), Color.WHITE if k == n else INK, 4 if k == n else 2, 10))
		chip.mouse_filter = Control.MOUSE_FILTER_STOP
		chip.tooltip_text = "第 %d 關：%s，打贏 +%s 金幣" % [k, kd.name, money(META.wheel_pay(k))]


## 車輪戰場景的圖（res://art/wheel/，tools/gen_wheel.py 畫的）。
func wheel_tex(name_: String) -> Texture2D:
	var key := "wheel:" + name_
	if not ui_tex_cache.has(key):
		var path := "res://art/wheel/%s.png" % name_
		ui_tex_cache[key] = load(path) if ResourceLoader.exists(path) else null
	return ui_tex_cache[key]


func wheel_pic(parent: Node, pos: Vector2, name_: String) -> TextureRect:
	var t := TextureRect.new()
	t.texture = wheel_tex(name_)
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t)
	t.position = pos
	if t.texture != null:
		t.size = t.texture.get_size()
	return t


## 捲動的夜市街景（左右接得起來）。seed：每一站停在街上不一樣的地方。
func wheel_street(parent: Node, seed: int) -> TextureRect:
	var t := wheel_pic(parent, Vector2.ZERO, "street")
	t.stretch_mode = TextureRect.STRETCH_TILE
	if t.texture != null:
		t.size = Vector2(t.texture.get_width() * 2.0, t.texture.get_height())
	t.position = Vector2(-WHEEL_WALK - float((seed * 173) % 500), parent.size.y - t.size.y)
	return t


## 場景外面那一圈木框，上緣一排跑馬燈的燈泡。
## （不用九宮格的 sign：它的中間會留下一條一條很淡的接縫，蓋在街景上看得出來。）
func wheel_frame(rect: Rect2) -> void:
	var fr := plain(start_layer, rect.grow_individual(12, 18, 12, 12))
	var sz := fr.size
	for it in [[Rect2(Vector2.ZERO, sz), Color("3a2416"), 3], [Rect2(3, 3, sz.x - 6, sz.y - 6), Color("a0683a"), 9],
			[Rect2(3, 3, sz.x - 6, sz.y - 6), Color("d9a066"), 2], [Rect2(9, 15, sz.x - 18, sz.y - 24), Color("3a2416"), 3]]:
		var st := sb(NO_COLOR, it[1], int(it[2]), 0)
		st.draw_center = false
		panel(fr, it[0], st, true)
	panel(fr, Rect2(3, 5, sz.x - 6, 10), sb(Color("a0683a")), true)   # 上緣比較厚：放燈泡
	panel(fr, Rect2(3, 3, sz.x - 6, 2), sb(Color("d9a066")), true)
	var n := int((sz.x - 24.0) / 46.0)
	var step := (sz.x - 24.0) / float(n)
	for g in 2:
		var row := plain(fr, Rect2(Vector2.ZERO, sz))
		row.add_to_group("ui_bulbs_" + "ab"[g])
		row.modulate.a = bulb_alpha(g, row)
		for i in range(g, n + 1, 2):
			var x := 12.0 + i * step
			panel(row, Rect2(x - 8, 1, 16, 16), sb(Color(1.0, 0.82, 0.25, 0.28), NO_COLOR, 0, 8), true)
			panel(row, Rect2(x - 4, 5, 8, 8), sb(Color("fff6c0"), Color("d9a441"), 1, 4), true)
	for i in n + 1:   # 沒亮的燈泡
		var socket := panel(fr, Rect2(12.0 + i * step - 4, 5, 8, 8), sb(Color("a8782a"), Color("3a2416"), 1, 4), true)
		fr.move_child(socket, 6)


## 這一站是不是剛走到（換站之後第一次畫）：是的話演走過來的動畫。關掉動態、測試、模擬都直接畫演完的樣子。
func wheel_live(key: String) -> bool:
	var fresh := key != wheel_seen
	wheel_seen = key
	return fresh and not sim and not wheel_sim and not quiet() and bool(prof.opt.anim)


## 對手從攤位裡走出來的路線（攤位自己的座標）：t 0～1。先在櫃台後面往左走，繞出攤位，再往前走到攤位前面。
func wheel_walk_out(foe: Control, t: float) -> void:
	var a := Vector2(100, 104)
	var b := Vector2(-96, 110)
	var c := Vector2(-128, 132)
	var k := clampf(t / 0.5, 0.0, 1.0)
	var k2 := clampf((t - 0.5) / 0.5, 0.0, 1.0)
	var s := lerpf(84.0, 104.0, k2)
	foe.size = Vector2(s, s)
	foe.position = (a.lerp(b, k) if t < 0.5 else b.lerp(c, k2)) - Vector2(0, absf(sin(t * PI * 7.0)) * 5.0 * (1.0 if t < 1.0 else 0.0))


## 路上那一格：夜市街景、對手的攤位（大魔王是牌樓）、站在左邊的自己。live：演走過來、對手走出攤位（大魔王另外有登場特效）。
func draw_wheel_scene(n: int, stg: Dictionary, info: Dictionary, live: bool) -> void:
	var w: Dictionary = prof.wheel
	var boss := str(stg.kind) == "boss"
	var kd: Dictionary = META.WHEEL_KINDS[str(stg.kind)]
	var sc := plain(start_layer, WHEEL_SCENE)
	sc.clip_contents = true
	var street := wheel_street(sc, n)
	var veil := ColorRect.new()   # 大魔王登場：四周暗下來
	veil.color = Color(0.03, 0.0, 0.06, 0.34 if boss else 0.0)
	veil.size = WHEEL_SCENE.size
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sc.add_child(veil)
	var me := art_node(sc, Rect2(30, 168, 96, 96), "hero_" + str(w.hero), DB.HEROES[str(w.hero)].art, 50)
	var spot := WHEEL_GATE if boss else WHEEL_BOOTH
	var booth := plain(sc, spot)
	var rays: FX.Rays = null
	wheel_pic(booth, Vector2.ZERO, "gate_back" if boss else "stall_%s_back" % str(info.hero))
	if boss:
		rays = FX.Rays.new()
		rays.color = Color(1.0, 0.45, 0.15, 0.55)
		rays.count = 12
		rays.length = 250.0
		rays.spin = 0.35 if prof.opt.anim else 0.0
		booth.add_child(rays)
		rays.position = Vector2(166, 150)
	var foe := art_node(booth, Rect2(118, 128, 96, 96) if boss else Rect2(100, 104, 84, 84), str(info.img), DB.HEROES[str(info.hero)].art, 50)
	wheel_actor = foe
	wheel_pic(booth, Vector2.ZERO, "gate_front" if boss else "stall_%s_front" % str(info.hero))
	var fires: Array = []
	if boss:
		for fx0 in [0.0, 284.0]:
			var fl := wheel_pic(booth, Vector2(fx0, 112), "fire_a")
			fl.pivot_offset = Vector2(24, 64)
			fires.append(fl)
			if prof.opt.anim and not sim:   # 火一直跳
				var ft := fl.create_tween().set_loops()
				ft.tween_callback(func() -> void: fl.texture = wheel_tex("fire_b")).set_delay(0.13)
				ft.tween_callback(func() -> void: fl.texture = wheel_tex("fire_a")).set_delay(0.13)
	var tag := label(sc, Rect2(12, 12, 220, 32), "第 %d 關　%s" % [n, kd.name], 18, INK, true)
	tag.add_theme_stylebox_override("normal", sb(Color(kd.col), INK, 3, 12))
	wheel_frame(WHEEL_SCENE)
	var out_rect := Rect2(-112, 112, 120, 120) if boss else Rect2(-128, 132, 104, 104)
	if not live:   # 已經走到了：對手站在攤位前面
		booth.move_child(foe, booth.get_child_count() - 1)
		foe.position = out_rect.position
		foe.size = out_rect.size
		return
	# 走過去：街景和攤位一起從右邊捲進來，自己一顛一顛地走
	var x1 := street.position.x
	var me_y := me.position.y
	street.position.x = x1 + WHEEL_WALK
	booth.position.x = spot.position.x + WHEEL_WALK
	if boss:
		veil.color.a = 0.0
		rays.modulate.a = 0.0
		foe.modulate = Color(0, 0, 0, 0)
	var tw := sc.create_tween()
	tw.tween_property(street, "position:x", x1, 1.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(booth, "position:x", spot.position.x, 1.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_method(func(t: float) -> void: me.position.y = me_y - absf(sin(t * PI * 6.0)) * 6.0, 0.0, 1.0, 1.1)
	if not boss:   # 一般攤販：從櫃台後面繞出來，走到攤位前面
		tw.tween_interval(0.2)
		tw.tween_callback(func() -> void: snd("card_pick", 0.7))
		tw.tween_method(func(t: float) -> void:
			if t >= 0.5 and foe.get_index() != booth.get_child_count() - 1:
				booth.move_child(foe, booth.get_child_count() - 1)
			wheel_walk_out(foe, t), 0.0, 1.0, 1.0)
		tw.tween_callback(func() -> void:
			foe.position = out_rect.position
			snd("minion_land", 0.8)
			burst(WHEEL_BOOTH.position + out_rect.position + Vector2(52, 104), Color("d8cfee"), 8, 90.0, 0.35, 5.0, 300.0, sc))
		if str(stg.kind) == "strong":   # 強力攤販：站定之後亮一下
			tw.tween_callback(func() -> void:
				snd("buff", 0.8)
				wheel_ring(sc, WHEEL_BOOTH.position + out_rect.get_center(), Color("ffd23f"), 90.0))
		return
	# 夜市大魔王：四周暗下來、鼓聲、門裡透出紅光，黑影走下台階，落地一震才看清楚是誰
	var center := spot.position + out_rect.get_center()
	tw.tween_property(veil, "color:a", 0.62, 0.3)
	for k in 2:
		tw.tween_callback(func() -> void:
			snd("hit_big", 0.9, 0.62 + k * 0.08)
			wheel_quake(sc)
			for fl in fires:
				fl.scale = Vector2(1.5, 1.7)
				fl.create_tween().tween_property(fl, "scale", Vector2.ONE, 0.3))
		tw.tween_interval(0.38)
	tw.tween_property(rays, "modulate:a", 1.0, 0.35)
	tw.parallel().tween_property(foe, "modulate", Color(0, 0, 0, 1), 0.35)
	tw.tween_callback(func() -> void:
		booth.move_child(foe, booth.get_child_count() - 1)
		snd("minion_land_big", 0.9, 0.8))
	tw.tween_method(func(t: float) -> void:
		var s := lerpf(96.0, out_rect.size.x, t)
		foe.size = Vector2(s, s)
		foe.position = Vector2(118, 128).lerp(out_rect.position, t) - Vector2(0, absf(sin(t * PI * 3.0)) * 10.0 * (1.0 - t)), 0.0, 1.0, 0.85).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		snd("top_enter")
		flash(Color("ff5a2a"), 0.3, 0.4)
		wheel_quake(sc)
		wheel_ring(sc, center + Vector2(0, 40), Color("ffd23f"), 210.0)
		wheel_ring(sc, center + Vector2(0, 40), Color("ff5a2a"), 150.0)
		burst(center + Vector2(0, 50), Color("ffb03a"), 26, 320.0, 0.7, 7.0, 420.0, sc)
		burst(center + Vector2(0, 50), Color("ff5a2a"), 16, 220.0, 0.6, 6.0, 300.0, sc))
	tw.tween_property(foe, "modulate", Color(2.2, 1.6, 1.2, 1), 0.08)
	tw.tween_property(foe, "modulate", Color.WHITE, 0.3)
	tw.parallel().tween_property(veil, "color:a", 0.34, 0.5)
	tw.parallel().tween_property(rays, "modulate:a", 0.75, 0.5)
	tw.tween_callback(func() -> void: wheel_embers(booth))


## 擴散的光圈。
func wheel_ring(parent: Node, pos: Vector2, col: Color, to: float) -> void:
	var r := FX.Ring.new()
	r.color = col
	r.radius = 12.0
	r.width = 10.0
	parent.add_child(r)
	r.position = pos
	var tw := r.create_tween().set_parallel(true)
	tw.tween_property(r, "radius", to, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(r, "width", 0.5, 0.5)
	tw.tween_property(r, "modulate:a", 0.0, 0.5)
	tw.chain().tween_callback(r.queue_free)


## 整格街景震一下。
func wheel_quake(c: Control) -> void:
	var p := WHEEL_SCENE.position
	var tw := c.create_tween()
	for d in [Vector2(-7, 3), Vector2(6, -4), Vector2(-4, 2), Vector2(2, -1)]:
		tw.tween_property(c, "position", p + d, 0.04)
	tw.tween_property(c, "position", p, 0.04)


## 火盆飄起來的火星（大魔王站定之後一直飄）。
func wheel_embers(booth: Control) -> void:
	for x in [24.0, 308.0]:
		var p := CPUParticles2D.new()
		p.position = Vector2(x, 150)
		p.amount = 10
		p.lifetime = 1.4
		p.direction = Vector2(0, -1)
		p.spread = 24.0
		p.gravity = Vector2(0, -30)
		p.initial_velocity_min = 30.0
		p.initial_velocity_max = 70.0
		p.scale_amount_min = 3.0
		p.scale_amount_max = 5.0
		p.color = Color("ffb03a")
		var ramp := Gradient.new()
		ramp.set_color(0, Color(1, 0.8, 0.3, 1))
		ramp.set_color(1, Color(1, 0.3, 0.1, 0))
		p.color_ramp = ramp
		booth.add_child(p)


## 兩關之間：逛到下一攤。中間是夜市街景和對手的攤位，下面寫他強在哪裡、打贏拿多少。
func draw_wheel_road() -> void:
	var w: Dictionary = prof.wheel
	var n := wheel_n()
	var stg: Dictionary = META.wheel_stage(n)
	var info := wheel_foe_info()
	var boss := str(stg.kind) == "boss"
	draw_wheel_strip(n)
	draw_wheel_hero(Rect2(30, 122, 270, 470))
	draw_wheel_scene(n, stg, info, wheel_live("road:%d" % n))
	# 街景下面：一張菜單紙。左邊是誰、多強；右邊打贏拿多少、大魔王的規則
	var box := plain(start_layer, WHEEL_INFO)
	panel(box, Rect2(Vector2.ZERO, WHEEL_INFO.size), sb(PAPER, INK, 4, 14, Color(0, 0, 0, 0.5), 6))
	label(box, Rect2(12, 4, 290, 34), str(info.name), 25, INK, true)
	var hname: String = DB.HEROES[str(info.hero)].name
	var sub := "隨機遇到的攤販"
	if boss:
		sub = "%s的頭目，用的是%s的完整牌組" % [info.place, hname]
	elif str(stg.kind) == "strong":
		sub = "牌組裡的強卡比一般攤販多" if int(stg.get("pow", 99)) < 15 else "用的是整副完整牌組"
	label(box, Rect2(12, 38, 290, 20), sub, 13, Color(INK, 0.75))
	var edge: Array = wheel_edge_text(stg)
	wrap_label(box, Rect2(12, 58, 290, 38), "電腦：%s%s" % [LEVELS[clampi(int(stg.level), 0, LEVELS.size() - 1)].name, ("　對手 " + "、".join(edge)) if not edge.is_empty() else ""], 14, INK)
	panel(box, Rect2(306, 10, 2, WHEEL_INFO.size.y - 20), sb(Color(INK, 0.25)))
	var pay := "打贏 +%s 金幣" % money(META.wheel_pay(n))
	if boss:
		pay += "，再加 %d 屑屑" % META.WHEEL_BOSS_CRUMBS
	label(box, Rect2(314, 4, 282, 28), pay, 18, Color("a85a00"), true)
	var plus := wheel_bonus_full(n)
	var top := 32.0
	if plus != "":   # 這一關有加碼：一條金色的布條
		var tag := label(box, Rect2(318, 31, 276, 22), "過關加碼　" + plus, 13, INK, true)
		tag.add_theme_stylebox_override("normal", sb(Color("ffd23f"), INK, 2, 8))
		top = 55.0
	if not info.rule.is_empty():
		wrap_label(box, Rect2(316, top, 280, 96 - top), "【%s】%s" % info.rule, 12 if plus == "" else 11, Color("b3261e"))
	else:
		var nxt := META.wheel_bonus_next(n)
		wrap_label(box, Rect2(316, top + 4, 280, 92 - top), ("打贏之後有補給站。" if n % META.WHEEL_SUPPLY == 0 else "再過 %d 關有補給站。" % (META.WHEEL_SUPPLY - int(w.stage) % META.WHEEL_SUPPLY))
			+ (("\n下一個加碼在第 %d 關：%s。" % [nxt, wheel_bonus_full(nxt)]) if plus == "" and nxt > 0 else "\n生命一路帶著走，打贏回 %d 點。" % META.WHEEL_WIN_HEAL), 13, Color(INK, 0.8))
	var go := mk_button(start_layer, Rect2(420, 528, 400, 60), "第 %d 關，開打！" % n, 24, wheel_fight)
	style_button(go, WHEEL_C)
	draw_cut_deck(Rect2(940, 122, 310, 470), w.deck, META.WHEEL_DECK_MAX)
	wheel_quit_btn(start_layer, Rect2(30, 610, 170, 46))
	style_button(mk_button(start_layer, Rect2(220, 610, 170, 46), "看牌組", 16, wheel_show_deck.bind(true)), Color("ffd36b"))
	var left := META.WHEEL_SUPPLY - int(w.stage) % META.WHEEL_SUPPLY
	label(start_layer, Rect2(410, 618, 520, 30), "再過 %d 關有補給　　收攤不會收回已經拿到的金幣" % left, 14, Color("d8cfee"), false, HORIZONTAL_ALIGNMENT_LEFT)


func wheel_show_deck(on: bool) -> void:
	wheel_view = "deck" if on else ""
	render_wheel()


func wheel_quit_btn(parent: Node, rect: Rect2) -> void:
	wheel_quit_b = mk_button(parent, rect, "收攤不打了", 16, wheel_quit)
	style_button(wheel_quit_b, Color("c9c2dd"))
	wheel_quit_ms = 0


func wheel_quit() -> void:
	var now := Time.get_ticks_msec()
	if wheel_quit_ms == 0 or now - wheel_quit_ms > 3000:
		wheel_quit_ms = now
		if wheel_quit_b != null and is_instance_valid(wheel_quit_b):
			wheel_quit_b.text = "真的收攤？"
		return
	wheel_end("上次車輪戰自己收攤：過了 %d 關，拿到 %s 金幣。" % [int(prof.wheel.stage), money(int(prof.wheel.earned))])
	render_wheel()


## 這一趟結束（輸了或自己收攤）：記錄最遠過了幾關。
func wheel_end(note: String) -> void:
	prof.stats.wheel_best = maxi(int(prof.stats.wheel_best), int(prof.wheel.stage))
	prof.wheel.on = false
	prof.wheel.pick = []
	prof.wheel.cards = []
	wheel_note = note
	wheel_view = ""
	if not wheel_sim:
		save_profile()


func wheel_begin() -> void:
	if prof.wheel.on or prof.coins < META.WHEEL_FEE or not DB.HEROES.has(wheel_hero) or not deck_ready(wheel_hero):
		render_wheel()
		return
	prof.coins -= META.WHEEL_FEE   # 入場費：不管打到哪裡都不退
	wheel_note = ""
	wheel_view = ""
	prof.wheel = wheel_blank(wheel_hero)
	prof.stats.wheel_runs = int(prof.stats.wheel_runs) + 1
	wheel_fix()
	snd("buy")
	wheel_refresh()


func wheel_boon(id: String) -> void:
	var w: Dictionary = prof.wheel
	if not w.on or str(w.phase) != "boon" or not w.pick.has(id):
		return
	w.boons[id] = int(w.boons.get(id, 0)) + 1
	if id == "hp":   # 多一碗：生命上限和現在的生命都 +6
		w.max_hp = int(w.max_hp) + 6
		w.hp = int(w.hp) + 6
	w.pick = []
	w.phase = "road"
	wheel_fix()
	if not wheel_sim:
		snd("buff")
	wheel_refresh()


## 補給站三樣挑一樣：heal 生命回滿、card 加一張卡、boon 招牌加持。
func wheel_supply(what: String) -> void:
	var w: Dictionary = prof.wheel
	if not w.on or str(w.phase) != "supply":
		return
	match what:
		"heal":
			if int(w.hp) >= int(w.max_hp):
				return
			w.hp = int(w.max_hp)
			w.phase = "road"
			if not wheel_sim:
				snd("heal")
		"card":
			w.cards = []
			w.take = ""
			w.phase = "card"
		"boon":
			w.pick = []
			w.why = "supply"
			w.phase = "boon"
		_:
			return
	wheel_fix()
	if not wheel_sim and what != "heal":
		snd("ui_click")
	wheel_refresh()


func wheel_card(id: String) -> void:
	var w: Dictionary = prof.wheel
	if not w.on or str(w.phase) != "card" or not w.cards.has(id):
		return
	if w.deck.size() >= META.WHEEL_DECK_MAX:   # 滿了：先挑要換掉哪一張
		w.take = id
		w.phase = "swap"
	else:
		w.deck.append(id)
		w.cards = []
		w.phase = "road"
	wheel_fix()
	if not wheel_sim:
		snd("card_pick")
	wheel_refresh()


func wheel_swap(out: String) -> void:
	var w: Dictionary = prof.wheel
	if not w.on or str(w.phase) != "swap" or not w.deck.has(out) or not DB.CARDS.has(str(w.take)):
		return
	w.deck.erase(out)
	w.deck.append(str(w.take))
	w.take = ""
	w.cards = []
	w.phase = "road"
	wheel_fix()
	if not wheel_sim:
		snd("card_pick")
	wheel_refresh()


func wheel_swap_cancel() -> void:
	var w: Dictionary = prof.wheel
	if not w.on or str(w.phase) != "swap":
		return
	w.take = ""
	w.phase = "card"
	wheel_refresh()


## 這一關的對手比平常多了（或少了）什麼，寫成一串字。
func wheel_edge_text(stg: Dictionary) -> Array:
	var out: Array = foe_edge_text(stg)
	var e := foe_edge(stg)
	if int(e[0]) < 0:
		out.push_front("生命 −%d" % absi(int(e[0])))
	return out


## 這一關的設定（玩家帶著走的生命、對手的優勢、大魔王的規則）。
func wheel_fight_opts() -> Dictionary:
	var w: Dictionary = prof.wheel
	var n := wheel_n()
	var stg: Dictionary = META.wheel_stage(n)
	var o := {mode = "wheel", boons = w.boons, level = int(stg.level), foe_hp = int(stg.hp), foe_cards = int(stg.cards), foe_coin = int(stg.coin),
		hero_hp = int(w.hp), hero_max = int(w.max_hp), big = str(stg.kind) == "boss", wheel = {n = n, kind = str(stg.kind), rule = []}}
	if str(stg.kind) == "boss":
		var b := wheel_boss(n)
		o["sr"] = b.st.get("sr", {})
		o["foe_board"] = b.st.get("foe_board", [])
		o["alias"] = STORY.CAST[b.npc]
		o.wheel.rule = b.rule
	return o


## 對手的牌組：關卡有寫 pow 的，是基本牌組換上 pow 張強卡（強力攤販和大魔王沒寫就是整副完整牌組）。
## 一般攤販沒寫 pow 的：第一輪是簡單的電腦，用基本牌組；第二輪起照玩家牌組的強度配（跟電腦對戰一樣）。
## 第一輪不跟著玩家的牌組變強：帶自己的牌組來，收的卡越好就該走得越遠。
func wheel_foe_deck(kind: String, level: int) -> Array:
	var w: Dictionary = prof.wheel
	var foe := str(w.foe)
	var stg: Dictionary = META.wheel_stage(wheel_n())
	if kind == "small" and not stg.has("pow"):
		return ai_deck(foe, w.deck, level)
	return ai_tricks(foe, ai_field(foe, deck_mix(foe, int(stg.get("pow", 99)))))


func wheel_fight() -> void:
	var w: Dictionary = prof.wheel
	if not w.on or str(w.phase) != "road":
		render_wheel()
		return
	wheel_fix()
	var o := wheel_fight_opts()
	leave_room()
	new_game(str(w.hero), str(w.foe), w.deck, wheel_foe_deck(str(o.wheel.kind), int(o.level)), 0, 0, int(o.level), o)


## 車輪戰的一關打完了。贏了：生命帶著走、金幣當場發，每 WHEEL_SUPPLY 關進補給站。輸了：這一趟結束。平手：這一關再打一次。
## 回傳這一場發的金幣。
func wheel_after_fight(result: String, hp: int, lines: Array) -> int:
	var w: Dictionary = prof.wheel
	if not w.on:
		return 0
	if result == "draw":
		result_note = "平手：這一關再打一次（生命照打之前）"
		return 0
	if result != "win":
		result_note = "車輪戰結束：過了 %d 關，這一趟一共拿到 %s 金幣" % [int(w.stage), money(int(w.earned))]
		wheel_end("上次車輪戰倒在第 %d 關：過了 %d 關，拿到 %s 金幣。" % [int(w.stage) + 1, int(w.stage), money(int(w.earned))])
		return 0
	var n := wheel_n()
	var kind := META.wheel_kind(n)
	var bonus: Dictionary = META.wheel_bonus(n)
	var base := META.wheel_pay(n)
	var pay := base + int(bonus.get("coins", 0))   # 加碼的金幣跟過關獎金一起入袋
	w.stage = n
	w.earned = int(w.earned) + pay
	w.hp = clampi(hp + META.WHEEL_WIN_HEAL, 1, int(w.max_hp))
	w.last = str(w.foe)
	w.foe = ""
	prof.stats.wheel_best = maxi(int(prof.stats.wheel_best), n)
	result_note = "第 %d 關過關！+%s 金幣" % [n, money(pay)]
	if kind == "boss":
		prof.crumbs = int(prof.crumbs) + META.WHEEL_BOSS_CRUMBS
		prof.stats.wheel_bosses = int(prof.stats.wheel_bosses) + 1
		result_note = "打倒夜市大魔王！+%s 金幣" % money(pay)
		lines.append(["第 %d 關的大魔王倒了！　再加 %d 食物屑屑" % [n, META.WHEEL_BOSS_CRUMBS], PICK])
	if not bonus.is_empty():   # 過關加碼：卡包券、屑屑當場給，金幣已經算在 pay 裡
		prof.tickets = int(prof.tickets) + int(bonus.get("tickets", 0))
		prof.crumbs = int(prof.crumbs) + int(bonus.get("crumbs", 0))
		lines.append(["第 %d 關過關加碼：%s" % [n, wheel_bonus_text(bonus)], MONEY])
	if wheel_back_give():
		lines.append(["第一次打倒第 %d 關的大魔王：拿到卡背「%s」（到夜市備攤換上）" % [META.WHEEL_BACK_AT, META.WHEEL_BACK.name], PICK])
	lines.append(["生命 %d／%d%s　這一趟已經拿到 %s 金幣" % [int(w.hp), int(w.max_hp), ("（打贏回 %d 點）" % META.WHEEL_WIN_HEAL) if META.WHEEL_WIN_HEAL > 0 else "",
		money(int(w.earned))], GREEN])
	if n % META.WHEEL_SUPPLY == 0:
		w.phase = "supply"
		lines.append(["補給站到了：生命回滿、加一張卡、招牌加持，三樣挑一樣", Color("ff8a4a")])
	else:
		w.phase = "road"
	wheel_fix()
	return pay


## 加碼寫成一行字：「1,000 金幣＋3 張卡包券＋200 屑屑」。
func wheel_bonus_text(bonus: Dictionary) -> String:
	var parts: Array = []
	if int(bonus.get("coins", 0)) > 0:
		parts.append("%s 金幣" % money(int(bonus.coins)))
	if int(bonus.get("tickets", 0)) > 0:
		parts.append("%d 張卡包券" % int(bonus.tickets))
	if int(bonus.get("crumbs", 0)) > 0:
		parts.append("%d 屑屑" % int(bonus.crumbs))
	return "＋".join(parts)


## 第 n 關的加碼連同只送一次的東西（還沒拿到才寫）：「5 張卡包券＋200 屑屑＋卡背」。沒有加碼就是空字串。
func wheel_bonus_full(n: int) -> String:
	var t := wheel_bonus_text(META.wheel_bonus(n))
	if t == "":
		return ""
	if n == META.WHEEL_BACK_AT and not prof.extras.has("back:%d" % META.WHEEL_BACK_N):
		t += "＋卡背"
	var tt: Dictionary = META.title("wheel%d" % n)
	if n >= 50 and not tt.is_empty() and not title_have(tt):
		t += "＋稱號"
	return t


## 最遠打倒過第 WHEEL_BACK_AT 關的大魔王、還沒拿卡背：發給他。回傳這一次有沒有發（加這個獎勵之前就打到的人，進車輪戰畫面時補發）。
func wheel_back_give() -> bool:
	var key := "back:%d" % META.WHEEL_BACK_N
	if wheel_sim or int(prof.stats.wheel_best) < META.WHEEL_BACK_AT or prof.extras.has(key):
		return false
	prof.extras[key] = true
	return true


func wheel_settle(lines: Array) -> int:
	return wheel_after_fight(str(G.over), int(P(0).hero.hp), lines)


func back_to_wheel() -> void:
	show_start()
	clear(fx)   # 上一場的喊話泡泡、飄字別留在畫面上
	render_wheel()


# ---- 夜市黑白切

## 黑白切的進度變了：存檔、重畫畫面（--simcut 模擬的時候都不用）。
func cut_refresh() -> void:
	if cut_sim:
		return
	save_profile()
	render_cut()


func render_cut() -> void:
	var c: Dictionary = prof.cut
	screen_begin("cut", "夜市黑白切", render_special)
	if not c.on:
		draw_cut_intro()
	elif str(c.phase) == "draft":
		draw_cut_draft()
	elif not c.pick.is_empty():
		draw_cut_boons()
	elif cut_view == "deck":
		draw_cut_grid("你的牌組", "金色外框的是升級過的卡。", Callable(), Callable())
		var back := mk_button(start_layer, Rect2(W / 2 - 120, 530, 240, 56), "回去", 20, cut_show_deck.bind(false))
		style_button(back, Color("c9c2dd"))
		draw_cut_bar()
	elif not c.node.is_empty():
		match str(c.node.t):
			"shop":
				draw_cut_shop()
			"upgrade":
				draw_cut_upgrade()
			"shrine":
				draw_cut_shrine()
			_:
				draw_cut_event()
	else:
		draw_cut_map()


## 這個辣度一共有哪些不利條件（一層一層疊上去）。
func spice_rules(sp: int) -> String:
	var out: Array = []
	for i in range(1, sp + 1):
		out.append(str(META.CUT_SPICE[i].rule))
	return "、".join(out)


func draw_cut_intro() -> void:
	label(start_layer, Rect2(0, 80, W, 28), cut_note if cut_note != "" else "付 %d 金幣入場，系統隨機派一位攤販，現場挑一副牌組，走過三段夜市。" % META.CUT_FEE, 19,
		MONEY if cut_note != "" else CREAM, true)
	var steps := [
		["隨機攤販", "hero_" + str(DB.HEROES.keys()[0]), "系統從六位攤販裡隨機派一位給你，不用自己有收藏。"],
		["兩張挑一張", "takeout", "每次出現兩張卡，挑一張放進牌組，連挑 %d 次。所有卡都可能出現，越稀有越少見。" % DB.DECK_SIZE],
		["挑三個加持", "bigger", "每次兩個招牌加持挑一個，共挑 %d 個。這位攤販的專屬加持也可能出現。" % META.CUT_BOONS],
		["走夜市地圖", "map_event", "三段夜市，每段最後是頭目攤。每個路口自己選路：打架、買卡、升級、拜拜、碰運氣。生命會一路帶著走。"],
	]
	for i in steps.size():
		var tile := plain(start_layer, Rect2(64.0 + i * 292.0, 116, 276, 232))
		panel(tile, Rect2(0, 0, 276, 232), sb(PAPER, INK, 4, 16, Color(0, 0, 0, 0.5), 6))
		badge(tile, Vector2(30, 28), 18, str(i + 1), CUT_C, INK, 20)
		label(tile, Rect2(0, 12, 276, 32), steps[i][0], 23, INK, true)
		panel(tile, Rect2(98, 50, 80, 80), sb(CUT_C, INK, 3, 14))
		art_node(tile, Rect2(106, 58, 64, 64), steps[i][1], "", 36, "plain")
		wrap_label(tile, Rect2(16, 134, 244, 92), steps[i][2], 15, INK)
	# 辣度：全破一級才開放下一級
	var open := spice_open()
	cut_pick = clampi(cut_pick, 0, open)
	for i in META.CUT_SPICE.size():
		var sp: Dictionary = META.CUT_SPICE[i]
		var can: bool = i <= open
		var sbn := mk_button(start_layer, Rect2(64.0 + i * 292.0, 360, 276, 92), "", 18, _pick_spice.bind(i))
		style_button(sbn, SPICE_C[i] if can else Color("5a5470"))
		sbn.disabled = not can
		if i == cut_pick:
			var ring := sb(NO_COLOR, Color.WHITE, 4, 14, Color(1, 1, 1, 0.6), 10)
			ring.draw_center = false
			panel(sbn, Rect2(-4, -4, 284, 100), ring)
		var tc: Color = INK if can else CREAM
		label(sbn, Rect2(0, 5, 276, 30), str(sp.name) + ("　✓" if i < spice_done() else ""), 22, tc, true)
		wrap_label(sbn, Rect2(12, 34, 252, 34), ("沒有額外條件" if i == 0 else "再加：" + str(sp.rule)) if can else "全破「%s」之後開放" % META.CUT_SPICE[i - 1].name, 13, tc)
		label(sbn, Rect2(0, 67, 276, 20), "獎金 %s 倍" % String.num(float(sp.mult), 1), 13, tc, true)
	label(start_layer, Rect2(0, 462, W, 24), "%s：打倒頭目 +%s、+%s、+%s 金幣；三段全破再加 %d 屑屑，稱號「%s」" % [META.CUT_SPICE[cut_pick].name, money(cut_prize(0, cut_pick)),
		money(cut_prize(1, cut_pick)), money(cut_prize(2, cut_pick)), int(META.CUT_SPICE[cut_pick].crumbs), META.CUT_SPICE[cut_pick].title], 17, MONEY, true)
	label(start_layer, Rect2(0, 490, W, 22), "最遠走到第 %d 個路口　　三段全破 %d 次　　挑戰過 %d 次%s" % [int(prof.stats.cut_best), int(prof.stats.cut_clears),
		int(prof.stats.cut_runs), ("　　目前稱號「%s」" % spice_title(spice_done())) if spice_done() > 0 else ""], 15, Color("d8cfee"))
	var enough: bool = prof.coins >= META.CUT_FEE
	var b := mk_button(start_layer, Rect2(W / 2 - 290, 552, 580, 70),
		("付 %d 金幣開始挑戰" % META.CUT_FEE) if enough else "金幣不夠：入場費要 %d 金幣" % META.CUT_FEE, 25, cut_begin)
	style_button(b, CUT_C)
	b.disabled = not enough


## 左邊的攤販資訊（選牌、挑加持時顯示）。
func draw_cut_hero(rect: Rect2) -> void:
	var c: Dictionary = prof.cut
	var hid: String = c.hero
	var h: Dictionary = DB.HEROES[hid]
	var box := plain(start_layer, rect)
	panel(box, Rect2(Vector2.ZERO, rect.size), sb(Color(0, 0, 0, 0.4), Color(GOLD, 0.45), 2, 16))
	label(box, Rect2(0, 10, rect.size.x, 22), "這次的攤販", 15, CREAM, true)
	panel(box, Rect2(rect.size.x / 2 - 50, 38, 100, 100), sb(Color(DB.CLS_COLOR[hid]), INK, 4, 16))
	art_node(box, Rect2(rect.size.x / 2 - 44, 44, 88, 88), "hero_" + hid, h.art, 50)
	label(box, Rect2(0, 142, rect.size.x, 32), h.name, 24, Color.WHITE, true)
	wrap_label(box, Rect2(14, 176, rect.size.x - 28, 44), h.style, 13, Color("d8cfee"))
	wrap_label(box, Rect2(14, 222, rect.size.x - 28, 40), "攤販能力「%s」：%s" % [h.power.name, h.power.text], 13, PICK)
	var y := 270.0
	if str(c.phase) == "map":
		label(box, Rect2(0, 262, rect.size.x, 22), "生命 %d／%d　　零錢 %d" % [int(c.hp), int(c.max_hp), int(c.change)], 15, MONEY, true)
		y = 292.0
	if not c.boons.is_empty():
		label(box, Rect2(0, y - 2, rect.size.x, 22), "招牌加持", 14, CREAM, true)
		y += 22.0
		var step := minf(44.0, (rect.size.y - y - 6) / maxf(1.0, c.boons.size()))
		for id in c.boons:
			var bd: Dictionary = META.BOONS[id]
			var cell := plain(box, Rect2(14, y, rect.size.x - 28, minf(40.0, step)), Control.MOUSE_FILTER_STOP)
			cell.tooltip_text = bd.text
			art_node(cell, Rect2(0, 2, 36, 36), bd.img, "", 16)
			label(cell, Rect2(42, 0, rect.size.x - 70, 40), bd.name + ("　x%d" % int(c.boons[id]) if int(c.boons[id]) > 1 else ""), 15, Color.WHITE, true, HORIZONTAL_ALIGNMENT_LEFT)
			y += step


## 右邊：已經挑進牌組的卡（費用曲線＋清單）。
func draw_cut_deck(rect: Rect2, deck: Array = [], cap: int = 0) -> void:
	if cap <= 0:   # 沒指定：黑白切的牌組。車輪戰會把自己的牌組和張數上限傳進來。
		deck = prof.cut.deck
		cap = DB.DECK_SIZE
	var box := plain(start_layer, rect)
	panel(box, Rect2(Vector2.ZERO, rect.size), sb(Color(0, 0, 0, 0.4), Color(GOLD, 0.45), 2, 16))
	label(box, Rect2(0, 8, rect.size.x, 24), "牌組 %d／%d 張" % [deck.size(), cap], 17, GREEN if deck.size() == cap else CREAM, true)
	var curve: Array = [0, 0, 0, 0, 0, 0, 0, 0]
	for id in deck:
		curve[mini(int(DB.CARDS[id].cost), 7)] += 1
	var top: int = maxi(1, int(curve.max()))
	for i in 8:
		var bh: float = 54.0 * curve[i] / top
		var x := 22.0 + i * ((rect.size.x - 44) / 8.0)
		panel(box, Rect2(x + 4, 96 - bh, (rect.size.x - 44) / 8.0 - 8, maxf(bh, 2.0)), sb(COIN, NO_COLOR, 0, 3))
		label(box, Rect2(x, 98, (rect.size.x - 44) / 8.0, 16), ("%d+" % i) if i == 7 else str(i), 12, CREAM, true)
	var ids: Array = []
	for id in deck:
		if not ids.has(id):
			ids.append(id)
	ids.sort_custom(cut_card_order)
	var rows := int((rect.size.y - 130) / 16)
	for i in ids.size():
		var col := i / rows
		var row := i % rows
		var cw := (rect.size.x - 24) / 2.0
		var n: int = deck.count(ids[i])
		var line := "%d　%s%s" % [int(DB.CARDS[ids[i]].cost), DB.CARDS[ids[i]].name, (" x%d" % n) if n > 1 else ""]
		label(box, Rect2(12 + col * cw, 122 + row * 16.0, cw, 16), line, 12, Color(DB.RARITY[DB.rar_of(ids[i])].color), false, HORIZONTAL_ALIGNMENT_LEFT)


func cut_card_order(a: String, b: String) -> bool:
	var ca := int(DB.CARDS[a].cost)
	var cb := int(DB.CARDS[b].cost)
	return ca < cb if ca != cb else a < b


func draw_cut_draft() -> void:
	var c: Dictionary = prof.cut
	label(start_layer, Rect2(0, 78, W, 32), "第 %d／%d 張：兩張挑一張，放進牌組" % [c.deck.size() + 1, DB.DECK_SIZE], 24, GOLD, true)
	draw_cut_hero(Rect2(30, 122, 270, 470))
	for i in c.offer.size():
		var id: String = c.offer[i]
		var b := mk_button(start_layer, Rect2(330.0 + i * 300.0, 120, 268, 400), "", 20, cut_take.bind(id))
		style_button(b, Color(DB.RARITY[DB.rar_of(id)].color))
		var card := make_card(id, 2.0, NO_COLOR, card_fancy(id))
		card.position = Vector2(10, 10)
		b.add_child(card)
		label(b, Rect2(0, 366, 268, 26), DB.RARITY[DB.rar_of(id)].name + ("　專用卡" if DB.CARDS[id].get("cls", "neutral") != "neutral" else ""), 16, INK, true)
		var have: int = c.deck.count(id)
		if have > 0:
			label(b, Rect2(0, 340, 268, 22), "牌組裡已經有 %d 張" % have, 13, INK, true)
	draw_cut_deck(Rect2(940, 122, 310, 470))
	cut_quit_btn(start_layer, Rect2(30, 610, 170, 46))
	label(start_layer, Rect2(220, 618, 700, 30), "所有卡都可能出現，越稀有越少見；同一張卡照牌組上限（傳說和頂級 1 張，其他 2 張）。", 14, Color("d8cfee"), false, HORIZONTAL_ALIGNMENT_LEFT)


func draw_cut_boons() -> void:
	var c: Dictionary = prof.cut
	var why := {start = "牌組完成！挑一個招牌加持（第 %d／%d 個），整場挑戰都有效" % [cut_boon_n() + 1, META.CUT_BOONS],
		shrine = "廟口的神明保佑：挑一個招牌加持", event = "比賽的獎品：挑一個招牌加持", boss = "打倒頭目！挑一個招牌加持帶去下一段"}
	var hd := label(start_layer, Rect2(0, 78, W, 36), str(why.get(str(c.why), why.start)), 23, GOLD, true)
	hd.add_theme_constant_override("outline_size", 6)
	hd.add_theme_color_override("font_outline_color", INK)
	draw_cut_hero(Rect2(30, 122, 270, 470))
	for i in c.pick.size():
		var id: String = c.pick[i]
		var bd: Dictionary = META.BOONS[id]
		var btn := mk_button(start_layer, Rect2(340.0 + i * 300.0, 130, 280, 380), "", 20, cut_boon.bind(id))
		style_button(btn, PAPER)
		panel(btn, Rect2(76, 26, 128, 128), sb(Color(DB.CLS_COLOR[bd.hero]) if bd.has("hero") else CUT_C, INK, 4, 20))
		art_node(btn, Rect2(92, 42, 96, 96), bd.img, "", 40, "plain")
		label(btn, Rect2(0, 168, 280, 40), bd.name, 30, INK, true)
		wrap_label(btn, Rect2(24, 214, 232, 96), bd.text, 17, INK)
		if bd.has("hero"):
			label(btn, Rect2(0, 318, 280, 24), "%s專屬" % DB.HEROES[bd.hero].name, 15, Color("b3261e"), true)
		var have := int(c.boons.get(id, 0))
		if have > 0:
			label(btn, Rect2(0, 344, 280, 22), "已經有 %d 個（最多 %d 個）" % [have, int(bd.max)], 13, Color(INK, 0.7))
	draw_cut_deck(Rect2(940, 122, 310, 470))
	cut_quit_btn(start_layer, Rect2(30, 610, 170, 46))


## 地圖、小吃攤、備料市集……底下那一條：攤販、生命、零錢、加持、看牌組、放棄。
func draw_cut_bar() -> void:
	var c: Dictionary = prof.cut
	var hid: String = c.hero
	var bar := plain(start_layer, Rect2(30, 604, 1220, 104))
	panel(bar, Rect2(0, 0, 1220, 104), sb(Color(0, 0, 0, 0.5), Color(GOLD, 0.45), 2, 16))
	panel(bar, Rect2(14, 14, 76, 76), sb(Color(DB.CLS_COLOR[hid]), INK, 3, 14))
	art_node(bar, Rect2(18, 18, 68, 68), "hero_" + hid, DB.HEROES[hid].art, 40)
	label(bar, Rect2(102, 8, 260, 30), DB.HEROES[hid].name, 20, Color.WHITE, true, HORIZONTAL_ALIGNMENT_LEFT)
	var f := clampf(float(c.hp) / maxf(1.0, float(c.max_hp)), 0.0, 1.0)
	panel(bar, Rect2(102, 42, 250, 28), sb(Color("3a2030"), INK, 2, 8))
	if f > 0.0:
		panel(bar, Rect2(105, 45, 244 * f, 22), sb(HP_C if f > 0.35 else Color("ff5a5a"), NO_COLOR, 0, 6))
	var hl := label(bar, Rect2(102, 42, 250, 28), "生命 %d／%d" % [int(c.hp), int(c.max_hp)], 16, Color.WHITE, true)
	hl.add_theme_constant_override("outline_size", 4)
	hl.add_theme_color_override("font_outline_color", INK)
	var ups: int = c.deck.filter(func(id: String) -> bool: return DB.is_up(id)).size()
	label(bar, Rect2(102, 74, 300, 22), "牌組 %d 張%s" % [c.deck.size(), ("　升級過 %d 張" % ups) if ups > 0 else ""], 13, CREAM, false, HORIZONTAL_ALIGNMENT_LEFT)
	label(bar, Rect2(384, 6, 300, 32), "零錢 %d" % int(c.change), 24, MONEY, true, HORIZONTAL_ALIGNMENT_LEFT)
	if cut_spice() > 0:
		var sp: Dictionary = META.CUT_SPICE[cut_spice()]
		var sl := label(bar, Rect2(560, 8, 84, 28), sp.name, 16, INK, true)
		sl.add_theme_stylebox_override("normal", sb(SPICE_C[cut_spice()], INK, 2, 10))
		sl.mouse_filter = Control.MOUSE_FILTER_STOP
		sl.tooltip_text = spice_rules(cut_spice())
	var ids: Array = c.boons.keys()
	var step := minf(44.0, 480.0 / maxf(1.0, ids.size()))
	for i in ids.size():
		var bd: Dictionary = META.BOONS[ids[i]]
		var cell := plain(bar, Rect2(384 + i * step, 44, 40, 40), Control.MOUSE_FILTER_STOP)
		cell.tooltip_text = "%s%s：%s" % [bd.name, ("（x%d）" % int(c.boons[ids[i]])) if int(c.boons[ids[i]]) > 1 else "", bd.text]
		panel(cell, Rect2(0, 0, 40, 40), sb(Color(PAPER, 0.9), INK, 2, 8))
		art_node(cell, Rect2(4, 4, 32, 32), bd.img, "", 16)
	var nt: String = cut_next_text()
	if nt != "":
		label(bar, Rect2(384, 86, 500, 16), "下一場：" + nt, 12, GREEN, false, HORIZONTAL_ALIGNMENT_LEFT)
	var db := mk_button(bar, Rect2(894, 22, 150, 60), "看牌組", 18, cut_show_deck.bind(true))
	style_button(db, Color("ffd36b"))
	cut_quit_btn(bar, Rect2(1056, 22, 150, 60))


func cut_show_deck(on: bool) -> void:
	cut_view = "deck" if on else ""
	render_cut()


## 下一場打架攤的特別條件（神秘攤的事件給的）。
func cut_next_text() -> String:
	var nx: Dictionary = prof.cut.get("next", {})
	var out: Array = []
	if int(nx.get("foe_hp", 0)) != 0:
		out.append("對手生命 %+d" % int(nx.foe_hp))
	if int(nx.get("foe_cards", 0)) != 0:
		out.append("對手起手 %+d 張" % int(nx.foe_cards))
	if int(nx.get("my_cards", 0)) != 0:
		out.append("你的起手 %+d 張" % int(nx.my_cards))
	if int(nx.get("bonus", 0)) != 0:
		out.append("打贏多拿 %d 零錢" % int(nx.bonus))
	return "、".join(out)


func cut_node_pos(i: int) -> Vector2:
	var n: Dictionary = prof.cut.map[i]
	if str(n.t) == "boss":
		return Vector2(84 + META.CUT_COLS * 90, 172 + 2 * 80)
	var h := absi(hash(i * 31 + int(prof.cut.act) * 977))
	return Vector2(84 + int(n.c) * 90 + (h % 17) - 8, 172 + int(n.l) * 80 + ((h / 17) % 17) - 8)


func draw_cut_map() -> void:
	var c: Dictionary = prof.cut
	var act := int(c.act)
	label(start_layer, Rect2(0, 72, W, 32), "第 %d 段：%s　　頭目：%s（打倒 +%s 金幣）" % [act + 1, META.CUT_ACT_NAMES[act], DB.HEROES[c.boss].name, money(cut_prize(act, cut_spice()))], 23, GOLD, true)
	var types := ["fight", "event", "shop", "upgrade", "shrine", "boss"]
	var lx := W / 2 - types.size() * 128 / 2.0
	for i in types.size():
		var info: Dictionary = META.CUT_NODES[types[i]]
		var cell := plain(start_layer, Rect2(lx + i * 128, 106, 124, 26), Control.MOUSE_FILTER_STOP)
		cell.tooltip_text = info.tip
		panel(cell, Rect2(0, 0, 26, 26), sb(Color(info.col), INK, 2, 13))
		art_node(cell, Rect2(3, 3, 20, 20), info.img if info.img != "" else "hero_" + str(c.boss), "", 12)
		label(cell, Rect2(30, 0, 94, 26), info.name, 14, CREAM, false, HORIZONTAL_ALIGNMENT_LEFT)
	var nx: Array = cut_next_nodes()
	var path: Array = c.path
	for i in c.map.size():
		for j in c.map[i].nx:
			var on_path := false
			for k in path.size() - 1:
				if int(path[k]) == i and int(path[k + 1]) == int(j):
					on_path = true
			var ln := Line2D.new()
			ln.points = PackedVector2Array([cut_node_pos(i), cut_node_pos(j)])
			ln.width = 5.0 if on_path else 3.0
			ln.default_color = GOLD if on_path else Color(CREAM, 0.22)
			start_layer.add_child(ln)
	for i in c.map.size():
		var n: Dictionary = c.map[i]
		var boss: bool = str(n.t) == "boss"
		var info: Dictionary = META.CUT_NODES[n.t]
		var sz := 84.0 if boss else 58.0
		var p := cut_node_pos(i)
		var can: bool = nx.has(i)
		var done: bool = path.has(i)
		var col := Color(info.col)
		if not can and not done:
			col = col.darkened(0.55)
		var b := mk_button(start_layer, Rect2(p - Vector2(sz, sz) / 2, Vector2(sz, sz)), "", 14, cut_go.bind(i))
		var ring := GOLD if (can or int(c.at) == i) else INK
		for st in ["normal", "disabled", "focus"]:
			b.add_theme_stylebox_override(st, sb(col, ring, 4 if can else 3, int(sz / 2)))
		b.add_theme_stylebox_override("hover", sb(col.lightened(0.25), ring, 4, int(sz / 2)))
		b.add_theme_stylebox_override("pressed", sb(col.darkened(0.15), ring, 4, int(sz / 2)))
		b.disabled = not can
		b.tooltip_text = "%s：%s" % [info.name, info.tip]
		if boss:
			var stg: Dictionary = META.cut_foe_stage(act, META.CUT_COLS)
			b.tooltip_text = "頭目攤：%s（電腦：%s，開場蓋著 %d 個暗招）\n打倒它就過完這一段，+%d 金幣" % [DB.HEROES[c.boss].name, LEVELS[int(stg.level)].name, int(stg.get("secrets", 0)), cut_prize(act, cut_spice())]
		art_node(b, Rect2(7, 7, sz - 14, sz - 14), "hero_" + str(c.boss) if boss else str(info.img), "", 20)
		if done and int(c.at) != i:
			b.modulate = Color(1, 1, 1, 0.6)
		if can:
			b.pivot_offset = Vector2(sz, sz) / 2
			var tw := b.create_tween().set_loops()
			tw.tween_property(b, "scale", Vector2(1.12, 1.12), 0.5).set_trans(Tween.TRANS_SINE)
			tw.tween_property(b, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_SINE)
	if int(c.at) >= 0:
		var mp := cut_node_pos(int(c.at)) + Vector2(0, -44)
		panel(start_layer, Rect2(mp - Vector2(17, 17), Vector2(34, 34)), sb(Color(DB.CLS_COLOR[c.hero]), GOLD, 2, 17))
		art_node(start_layer, Rect2(mp - Vector2(14, 14), Vector2(28, 28)), "hero_" + str(c.hero), "", 14)
	if c.fight:
		var fb := mk_button(start_layer, Rect2(W / 2 - 200, 534, 400, 58), "繼續打這一場：%s" % DB.HEROES[c.foe].name, 21, cut_fight)
		style_button(fb, CUT_C)
	elif not nx.is_empty():
		label(start_layer, Rect2(0, 548, W, 26), "點一個會跳動的路口往前走。滑鼠移到路口上可以看說明。", 15, CREAM)
	draw_cut_bar()


## 現在可以走到哪些路口（還在打架、還有事沒處理完時一個都不行）。
func cut_next_nodes() -> Array:
	var c: Dictionary = prof.cut
	if not c.on or str(c.phase) != "map" or c.fight or not c.node.is_empty() or not c.pick.is_empty():
		return []
	var out: Array = []
	if int(c.at) < 0:
		for i in c.map.size():
			if int(c.map[i].c) == 0:
				out.append(i)
		return out
	return c.map[int(c.at)].nx.duplicate()


## 牌組的格子（小吃攤換卡、刪卡、備料市集、看牌組都用這個）。cb 給了就是可以點的；can 決定哪幾張能點。
func draw_cut_grid(title: String, sub: String, cb: Callable, can: Callable, deck: Array = []) -> void:
	label(start_layer, Rect2(0, 72, W, 32), title, 23, GOLD, true)
	if sub != "":
		label(start_layer, Rect2(0, 102, W, 24), sub, 15, CREAM)
	var ids: Array = (prof.cut.deck if deck.is_empty() else deck).duplicate()
	ids.sort_custom(cut_card_order)
	var k := 0.6
	var cw := CARD_SIZE.x * k + 6
	var chh := CARD_SIZE.y * k + 6
	var per := 12
	var x0 := (W - per * cw) / 2.0
	for i in ids.size():
		var id: String = ids[i]
		var pos := Vector2(x0 + (i % per) * cw, 134 + (i / per) * chh)
		var card := make_card(id, k)
		var ok: bool = cb.is_valid() and (not can.is_valid() or bool(can.call(id)))
		if cb.is_valid():
			var b := mk_button(start_layer, Rect2(pos - Vector2(2, 2), CARD_SIZE * k + Vector2(4, 4)), "", 12, cb.bind(id))
			for st in ["normal", "disabled", "focus"]:
				b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
			b.add_theme_stylebox_override("hover", sb(Color(GOLD, 0.35), GOLD, 2, 8))
			b.add_theme_stylebox_override("pressed", sb(Color(GOLD, 0.5), GOLD, 2, 8))
			b.disabled = not ok
			b.add_child(card)
			card.position = Vector2(2, 2)
			if not ok:
				card.modulate = Color(1, 1, 1, 0.4)
		else:
			start_layer.add_child(card)
			card.position = pos


func draw_cut_shop() -> void:
	var c: Dictionary = prof.cut
	var nd: Dictionary = c.node
	if str(nd.mode) == "swap":
		var it: Dictionary = nd.items[int(nd.buy)]
		draw_cut_grid("牌組已經 %d 張：選一張換成「%s」" % [DB.DECK_SIZE, DB.CARDS[it.id].name], "被換掉的卡會丟掉。", cut_swap, Callable())
		cut_cancel_btn()
		draw_cut_bar()
		return
	if str(nd.mode) == "remove":
		draw_cut_grid("選一張要刪掉的卡（%d 零錢）" % cut_rm_price(), "牌組最少要留 %d 張。" % META.CUT_MIN_DECK, cut_remove, Callable())
		cut_cancel_btn()
		draw_cut_bar()
		return
	var alley: bool = nd.get("alley", false) == true
	label(start_layer, Rect2(0, 72, W, 32), ("暗巷交易：花零錢買暗招（牌組最多 %d 張）" if alley else "小吃攤：花零錢買卡（牌組最多 %d 張）") % DB.DECK_SIZE, 23, GOLD, true)
	var items: Array = nd.items
	var k := 1.15
	var x0 := (W - items.size() * 176) / 2.0
	for i in items.size():
		var it: Dictionary = items[i]
		var r := Rect2(x0 + i * 176, 118, 166, 300)
		var full: bool = cut_full(c.deck, it.id)
		var ok: bool = not it.sold and not full and int(c.change) >= int(it.price)
		var b := mk_button(start_layer, r, "", 14, cut_buy.bind(i))
		style_button(b, Color(DB.RARITY[DB.rar_of(it.id)].color))
		b.disabled = not ok
		var card := make_card(it.id, k)
		card.position = Vector2((166 - CARD_SIZE.x * k) / 2, 8)
		b.add_child(card)
		if it.sold:
			card.modulate = Color(1, 1, 1, 0.3)
		var tag := "已經買了" if it.sold else ("牌組放滿這張了" if full else "%d 零錢" % int(it.price))
		panel(b, Rect2(14, 222, 138, 34), sb(Color(INK, 0.88), NO_COLOR, 0, 10))
		label(b, Rect2(14, 222, 138, 34), tag, 17, MONEY, true)
		label(b, Rect2(0, 262, 166, 26), DB.RARITY[DB.rar_of(it.id)].name, 14, INK, true)
	var rp := cut_rm_price()
	var can_rm: bool = not nd.rm and int(c.change) >= rp and c.deck.size() > META.CUT_MIN_DECK
	var rb := mk_button(start_layer, Rect2(W / 2 - 330, 440, 320, 60), "暗巷只賣暗招" if alley else (("刪一張卡：%d 零錢" % rp) if not nd.rm else "這攤已經刪過卡了"), 19, cut_remove_start)
	style_button(rb, Color("ffb3d1"))
	rb.disabled = not can_rm
	var lb := mk_button(start_layer, Rect2(W / 2 + 10, 440, 320, 60), "離開暗巷" if alley else "離開小吃攤", 20, cut_leave)
	style_button(lb, Color("c9c2dd"))
	label(start_layer, Rect2(0, 512, W, 24), ("牌組放滿 %d 張時再買，要選一張換掉。" if alley else "牌組放滿 %d 張時再買，要選一張換掉。刪卡每攤一次，每刪一次價錢多 20。") % DB.DECK_SIZE, 14, Color("d8cfee"))
	draw_cut_bar()


func cut_cancel_btn() -> void:
	var b := mk_button(start_layer, Rect2(W / 2 - 120, 530, 240, 56), "取消", 20, cut_cancel)
	style_button(b, Color("c9c2dd"))


func draw_cut_upgrade() -> void:
	var c: Dictionary = prof.cut
	var nd: Dictionary = c.node
	var price := cut_up_price()
	if str(nd.sel) == "":
		var sub := "每升級一張卡價錢多 10。金色外框的已經升級過，不能再升。"
		if int(c.change) < price:
			sub = "零錢不夠（要 %d），可以先離開。" % price
		draw_cut_grid("備料市集：挑一張卡升級（%d 零錢）" % price, sub, cut_up_pick,
			func(id: String) -> bool: return not DB.is_up(id) and int(c.change) >= price)
		var lb := mk_button(start_layer, Rect2(W / 2 - 160, 530, 320, 56), "離開備料市集", 20, cut_leave)
		style_button(lb, Color("c9c2dd"))
		draw_cut_bar()
		return
	var id: String = nd.sel
	label(start_layer, Rect2(0, 72, W, 32), "怎麼升級「%s」？（%d 零錢）" % [DB.CARDS[id].name, price], 23, GOLD, true)
	var k := 1.45
	var base := make_card(id, k)
	start_layer.add_child(base)
	base.position = Vector2(70, 150)
	label(start_layer, Rect2(70, 412, CARD_SIZE.x * k, 24), "現在", 16, CREAM, true)
	label(start_layer, Rect2(270, 250, 60, 50), "→", 40, GOLD, true)
	var kinds: Array = DB.up_kinds(id, str(nd.kw))
	for i in kinds.size():
		var uid := DB.upgrade(id, kinds[i])
		var r := Rect2(340 + i * 300, 124, 270, 390)
		var b := mk_button(start_layer, r, "", 14, cut_upgrade.bind(id, kinds[i]))
		style_button(b, Color("9be38a"))
		b.disabled = int(c.change) < price
		var card := make_card(uid, k)
		card.position = Vector2((270 - CARD_SIZE.x * k) / 2, 12)
		b.add_child(card)
		wrap_label(b, Rect2(10, 284, 250, 90), DB.up_note(kinds[i]), 18, INK)
	var back := mk_button(start_layer, Rect2(70, 450, 180, 56), "換一張", 18, cut_up_pick.bind(""))
	style_button(back, Color("c9c2dd"))
	draw_cut_bar()


func draw_cut_shrine() -> void:
	var c: Dictionary = prof.cut
	label(start_layer, Rect2(0, 72, W, 32), "廟口：拜拜求什麼？（二選一）", 23, GOLD, true)
	var heal := cut_shrine_amount()
	var full: bool = int(c.hp) >= int(c.max_hp)
	mode_tile(Rect2(190, 120, 420, 420), "求平安", "map_shrine", "回復 %d 點生命（生命上限的 %d 成）。現在 %d／%d。" % [heal,
		roundi(cut_shrine_rate() * 10), int(c.hp), int(c.max_hp)], "生命已經是滿的" if full else "回復 %d 點生命" % heal, Color("c9a7ff"),
		Callable() if full else cut_shrine_heal)
	var can_boon: bool = not META.roll_boons(c.boons, c.hero, 2, c.deck).is_empty()
	mode_tile(Rect2(670, 120, 420, 420), "求生意興隆", "bigger", "從兩個招牌加持裡挑一個，接下來每一場都有效。", "挑一個招牌加持" if can_boon else "加持都拿滿了",
		Color("ffd36b"), cut_shrine_boon if can_boon else Callable())
	draw_cut_bar()


func draw_cut_event() -> void:
	var c: Dictionary = prof.cut
	var nd: Dictionary = c.node
	if str(nd.mode) == "remove":
		draw_cut_grid("選一張要賣掉的卡", "牌組最少要留 %d 張。" % META.CUT_MIN_DECK, cut_remove, Callable())
		draw_cut_bar()
		return
	var ev: Dictionary = cut_event_def(str(nd.ev))
	var box := plain(start_layer, Rect2(190, 92, 900, 498))
	panel(box, Rect2(0, 0, 900, 498), sb(PAPER, INK, 4, 18, Color(0, 0, 0, 0.5), 8))
	panel(box, Rect2(36, 40, 150, 150), sb(Color("7bd0ff"), INK, 4, 20))
	art_node(box, Rect2(47, 51, 128, 128), ev.img, "", 50, "plain")
	label(box, Rect2(220, 30, 640, 44), "神秘攤：" + str(ev.name), 30, INK, true, HORIZONTAL_ALIGNMENT_LEFT)
	wrap_label(box, Rect2(220, 80, 640, 100), ev.text, 19, INK, HORIZONTAL_ALIGNMENT_LEFT)
	if nd.done:
		panel(box, Rect2(220, 210, 640, 150), sb(Color(INK, 0.08), Color(INK, 0.3), 2, 12))
		wrap_label(box, Rect2(240, 220, 600, 130), str(nd.res), 19, INK, HORIZONTAL_ALIGNMENT_LEFT)
		var go := mk_button(box, Rect2(340, 396, 220, 60), "繼續往前走", 20, cut_leave)
		style_button(go, CUT_C)
	else:
		var opts: Array = ev.opts
		for i in opts.size():
			var o: Dictionary = opts[i]
			var b := mk_button(box, Rect2(220, 210 + i * 96, 640, 82), "", 14, cut_event.bind(i))
			style_button(b, Color("ffe08a") if i == 0 else Color("e6e0f2"))
			label(b, Rect2(20, 8, 600, 34), str(o.text), 23, INK, true, HORIZONTAL_ALIGNMENT_LEFT)
			var cost := int(o.fx.get("cost", 0))
			var bad: bool = cost > int(c.change) or (o.fx.has("remove") and c.deck.size() <= META.CUT_MIN_DECK)
			var note := str(o.note)
			if bad:
				b.disabled = true
				note += "　（零錢不夠）" if cost > int(c.change) else "　（牌組太少了）"
			label(b, Rect2(20, 44, 600, 28), note, 16, Color("b3261e") if bad else Color(INK, 0.8), false, HORIZONTAL_ALIGNMENT_LEFT)
	draw_cut_bar()


func cut_event_def(id: String) -> Dictionary:
	for e in META.CUT_EVENTS:
		if e.id == id:
			return e
	return META.CUT_EVENTS[0]


## 放棄挑戰（要按兩下，避免誤觸）。已經拿到的獎金不會收回，入場費不退。
func cut_quit_btn(parent: Node, rect: Rect2) -> void:
	cut_quit_b = mk_button(parent, rect, "放棄挑戰", 16, cut_quit)
	style_button(cut_quit_b, Color("c9c2dd"))
	cut_quit_ms = 0


func cut_quit() -> void:
	var now := Time.get_ticks_msec()
	if cut_quit_ms == 0 or now - cut_quit_ms > 3000:
		cut_quit_ms = now
		if cut_quit_b != null and is_instance_valid(cut_quit_b):
			cut_quit_b.text = "真的放棄？"
		return
	cut_end("上次黑白切中途放棄，走過 %d 個路口。" % int(prof.cut.floor))
	render_cut()


## 這次挑戰結束（輸了、放棄或全破）：記錄最遠走到哪裡。
func cut_end(note: String) -> void:
	prof.stats.cut_best = maxi(int(prof.stats.cut_best), int(prof.cut.floor))
	prof.cut.on = false
	prof.cut.offer = []
	prof.cut.pick = []
	prof.cut.node = {}
	prof.cut.fight = false
	cut_note = note
	cut_view = ""
	if not cut_sim:
		save_profile()


## 這一趟的辣度；打倒第 act 段頭目的獎金；能挑戰的最高辣度；稱號。
func cut_spice() -> int:
	return int(prof.cut.get("spice", 0))


func cut_prize(act: int, sp: int) -> int:
	return roundi(META.CUT_PRIZES[act] * float(META.CUT_SPICE[sp].mult))


func spice_done() -> int:   # 全破過的最高辣度＋1；以前就全破過的算原味
	return maxi(int(prof.stats.cut_spice), 1 if int(prof.stats.cut_clears) > 0 else 0)


func spice_open() -> int:
	return mini(spice_done(), META.CUT_SPICE.size() - 1)


func spice_title(done: int) -> String:
	return "" if done <= 0 else str(META.CUT_SPICE[clampi(done, 1, META.CUT_SPICE.size()) - 1].title)


func _pick_spice(i: int) -> void:
	cut_pick = i
	refresh_screen.call_deferred()


func cut_win_heal() -> int:
	return 0 if cut_spice() >= 2 else META.CUT_WIN_HEAL


func cut_shrine_rate() -> float:
	return META.CUT_SPICE_SHRINE if cut_spice() >= 2 else META.CUT_SHRINE_HEAL


func cut_boon_n() -> int:
	var n := 0
	for id in prof.cut.boons:
		n += int(prof.cut.boons[id])
	return n


func cut_blank(hid: String) -> Dictionary:
	return {on = true, hero = hid, phase = "draft", deck = [], offer = [], boons = {}, pick = [], why = "",
		hp = META.CUT_HP, max_hp = META.CUT_HP, change = META.CUT_START_CHANGE, act = 0, map = [], at = -1, path = [],
		fight = false, foe = "", boss = "", node = {}, next = {}, floor = 0, ups = 0, rms = 0, wins = 0, seen = [], spice = 0}


## 進度缺了什麼就補上：該選牌卻沒有兩張可選、該挑加持卻沒有選項、該走地圖卻沒有地圖。
func cut_fix() -> void:
	var c: Dictionary = prof.cut
	if not c.on:
		return
	if str(c.phase) == "draft":
		if c.deck.size() < DB.DECK_SIZE:
			if c.offer.size() < 2:
				c.offer = cut_offer(c.hero, c.deck)
			if c.offer.size() >= 2:
				return
		c.offer = []
		c.phase = "boons"
	if str(c.phase) == "boons":
		if cut_boon_n() < META.CUT_BOONS:
			if c.pick.is_empty():
				c.pick = META.roll_boons(c.boons, c.hero, 2, c.deck)
				c.why = "start"
			if not c.pick.is_empty():
				return
		c.pick = []
		c.phase = "map"
	if c.map.is_empty():
		cut_new_act()
	if c.fight and not DB.HEROES.has(str(c.foe)):
		c.foe = cut_next_foe()


func cut_new_act() -> void:
	var c: Dictionary = prof.cut
	c.map = cut_make_map()
	c.at = -1
	c.path = []
	c.boss = str(other_heroes(str(c.hero)).pick_random())


## 這副牌組裡有幾張「這張卡」（升級過的也算同一張）。
func cut_count(deck: Array, id: String) -> int:
	return deck.filter(func(x: String) -> bool: return DB.base_of(x) == id).size()


## 這副牌組還能不能再放這張卡（張數上限，加上領域卡總共只能一張）。
func cut_full(deck: Array, id: String) -> bool:
	return cut_count(deck, id) >= DB.limit_of(id) or DB.solo_full(deck, id)


## 隨機幾張卡：先照抽卡包的機率抽稀有度，再從那個稀有度裡挑一張（專用卡機會比較大）。放滿上限的卡不會再出現，也不會重複。
## 任務卡不會出現：要整副牌配合才做得完，隨機選牌時只會佔掉選項（實測第二段的過關率會從 38% 掉到 32%）。
func cut_roll_cards(hid: String, deck: Array, count: int) -> Array:
	var by_rar: Array = []
	for r in DB.RARITY.size():
		by_rar.append([])
	for id in DB.pool():
		if DB.CARDS[id].type != "quest" and DB.usable(id, hid) and not cut_full(deck, id):
			by_rar[DB.rar_of(id)].append(id)
	var out: Array = []
	for guard in 30 * count:
		if out.size() >= count:
			break
		var roll := randf() * 100.0
		var r := DB.RARITY.size() - 1
		var acc := 0.0
		for i in DB.RARITY.size():
			acc += float(DB.RARITY[i].rate)
			if roll < acc:
				r = i
				break
		var cands: Array = by_rar[r].filter(func(id: String) -> bool: return not out.has(id))
		if cands.is_empty():
			continue
		var total := 0
		for id in cands:
			total += META.CUT_CLASS_WEIGHT if DB.CARDS[id].get("cls", "neutral") == hid else 1
		var k := randi() % total
		for id in cands:
			k -= META.CUT_CLASS_WEIGHT if DB.CARDS[id].get("cls", "neutral") == hid else 1
			if k < 0:
				out.append(id)
				break
	return out


func cut_offer(hid: String, deck: Array) -> Array:
	return cut_roll_cards(hid, deck, 2)


## 打架攤的對手：其他攤販隨機挑，不會連續兩場遇到同一位，也不會是這一段的頭目。
func cut_next_foe() -> String:
	var c: Dictionary = prof.cut
	var pool: Array = other_heroes(str(c.hero)).filter(func(h: String) -> bool: return h != str(c.get("foe", "")) and h != str(c.get("boss", "")))
	if pool.is_empty():
		pool = other_heroes(str(c.hero))
	return str(pool.pick_random())


## 產生一段夜市的地圖：CUT_PATHS 條路從左走到右，每一步往上、平走或往下一格（不會和別條路交叉），最後都通到頭目攤。
func cut_make_map() -> Array:
	var key := {}
	var nodes: Array = []
	var first := -1
	for p in META.CUT_PATHS:
		var l := randi() % META.CUT_LANES
		if p == 1:
			while l == first:
				l = randi() % META.CUT_LANES
		if p == 0:
			first = l
		var prev := cut_map_node(nodes, key, 0, l)
		for col in range(1, META.CUT_COLS):
			var opts: Array = [l - 1, l, l + 1].filter(func(x: int) -> bool: return x >= 0 and x < META.CUT_LANES)
			opts.shuffle()
			var nl: int = l
			for cand in opts:
				var ak := "%d:%d" % [col - 1, cand]
				var bk := "%d:%d" % [col, l]
				if cand != l and key.has(ak) and key.has(bk) and nodes[key[ak]].nx.has(key[bk]):
					continue   # 會和別條路交叉
				nl = cand
				break
			var cur := cut_map_node(nodes, key, col, nl)
			if not nodes[prev].nx.has(cur):
				nodes[prev].nx.append(cur)
			prev = cur
			l = nl
	var boss := nodes.size()
	nodes.append({c = META.CUT_COLS, l = META.CUT_LANES / 2, t = "boss", nx = []})
	var parents := {}
	for i in nodes.size():
		if int(nodes[i].c) == META.CUT_COLS - 1:
			nodes[i].nx.append(boss)
		for j in nodes[i].nx:
			if not parents.has(j):
				parents[j] = []
			parents[j].append(i)
	for col in META.CUT_COLS:
		for i in nodes.size():
			if int(nodes[i].c) != col:
				continue
			var pt: Array = []
			for q in parents.get(i, []):
				pt.append(str(nodes[q].t))
			nodes[i].t = cut_node_type(col, pt)
	return nodes


func cut_map_node(nodes: Array, key: Dictionary, col: int, lane: int) -> int:
	var k := "%d:%d" % [col, lane]
	if not key.has(k):
		key[k] = nodes.size()
		nodes.append({c = col, l = lane, t = "fight", nx = []})
	return int(key[k])


## 路口的種類：第一排都是打架攤、中間一排是小吃攤或備料市集、頭目前一排都是廟口；前三排沒有商店和廟口；同一種店不會連著出現。
func cut_node_type(col: int, parent_types: Array) -> String:
	if col == 0:
		return "fight"
	if col == META.CUT_COLS - 1:
		return "shrine"
	if col == META.CUT_COLS / 2:   # 中間那一排一定是小吃攤或備料市集
		return "upgrade" if parent_types.has("shop") or (not parent_types.has("upgrade") and randi() % 2 == 0) else "shop"
	var w: Dictionary = META.CUT_NODE_W.duplicate()
	if col <= 2:
		w.shop = 0
		w.upgrade = 0
		w.shrine = 0
	if col >= META.CUT_COLS - 3:
		w.shrine = 0
	for t in parent_types:
		if t in ["shop", "upgrade", "shrine"]:
			w[t] = 0
	var total := 0
	for t in w:
		total += int(w[t])
	var k := randi() % maxi(1, total)
	for t in w:
		k -= int(w[t])
		if k < 0:
			return str(t)
	return "fight"


func cut_begin() -> void:
	if prof.cut.on or prof.coins < META.CUT_FEE:
		render_cut()
		return
	prof.coins -= META.CUT_FEE   # 入場費：不管打到哪裡都不退
	cut_note = ""
	cut_view = ""
	prof.cut = cut_blank(str(DB.HEROES.keys().pick_random()))
	prof.cut.spice = clampi(cut_pick, 0, spice_open())
	prof.stats.cut_runs = int(prof.stats.cut_runs) + 1
	cut_fix()
	snd("buy")
	cut_refresh()


func cut_take(id: String) -> void:
	var c: Dictionary = prof.cut
	if not c.on or str(c.phase) != "draft" or not c.offer.has(id) or c.deck.size() >= DB.DECK_SIZE:
		return
	c.deck.append(id)
	c.offer = []
	cut_fix()
	if not cut_sim:
		snd("card_pick")
	cut_refresh()


func cut_boon(id: String) -> void:
	var c: Dictionary = prof.cut
	if not c.on or not c.pick.has(id):
		return
	c.boons[id] = int(c.boons.get(id, 0)) + 1
	if id == "hp":   # 多一碗：生命上限和現在的生命都 +6
		c.max_hp = int(c.max_hp) + 6
		c.hp = int(c.hp) + 6
	c.pick = []
	c.why = ""
	cut_fix()
	if not cut_sim:
		snd("buff")
	cut_refresh()


## 走到第 i 個路口。
func cut_go(i: int) -> void:
	var c: Dictionary = prof.cut
	if not cut_next_nodes().has(i):
		return
	c.at = i
	c.path.append(i)
	c.floor = int(c.floor) + 1
	cut_view = ""
	match str(c.map[i].t):
		"fight", "boss":
			c.fight = true
			c.foe = str(c.boss) if str(c.map[i].t) == "boss" else cut_next_foe()
			if not cut_sim:
				save_profile()
				cut_fight()
			return
		"shop":
			var items: Array = []
			for id in cut_roll_cards(c.hero, [], META.CUT_SHOP_CARDS):
				items.append({id = id, price = int(META.CUT_PRICE[DB.rar_of(id)]), sold = false})
			c.node = {t = "shop", items = items, rm = false, mode = "", buy = -1}
		"upgrade":
			c.node = {t = "upgrade", sel = "", kw = ""}
		"shrine":
			c.node = {t = "shrine"}
		_:
			c.node = {t = "event", ev = cut_pick_event(), done = false, res = "", mode = ""}
	if not cut_sim:
		snd("ui_click")
	cut_refresh()


## 這一場打架攤／頭目攤的設定（玩家的生命、對手的優勢、神秘攤給的條件）。
func cut_fight_opts() -> Dictionary:
	var c: Dictionary = prof.cut
	var col := int(c.map[int(c.at)].c) if int(c.at) >= 0 and int(c.at) < c.map.size() else 0
	var stg: Dictionary = META.cut_foe_stage(int(c.act), col)
	var nx: Dictionary = c.next
	var sp := cut_spice()
	return {mode = "cut", boons = c.boons, level = int(stg.level), sr = {rage = META.CUT_SPICE_HELP} if sp >= 3 and col >= META.CUT_COLS else {},
		foe_hp = int(stg.hp) + int(nx.get("foe_hp", 0)) + (META.CUT_SPICE_HP if sp >= 1 else 0), foe_cards = int(stg.cards) + int(nx.get("foe_cards", 0)),
		foe_coin = int(stg.coin) + (1 if sp >= 3 and col >= META.CUT_COLS else 0), hero_hp = int(c.hp), hero_max = int(c.max_hp), my_cards = int(nx.get("my_cards", 0)),
		foe_secrets = int(stg.get("secrets", 0)), big = col >= META.CUT_COLS}


func cut_fight() -> void:
	var c: Dictionary = prof.cut
	if not c.on or not c.fight:
		render_cut()
		return
	cut_fix()
	var o := cut_fight_opts()
	leave_room()
	new_game(str(c.hero), str(c.foe), c.deck, ai_deck(str(c.foe), c.deck, int(o.level)), 0, 0, int(o.level), o)


## 黑白切的一場打完了。贏了：生命帶著走、拿零錢；打倒頭目再拿金幣、進下一段。輸了：挑戰結束。平手：這一場再打一次。
## 回傳這一場發的金幣。
func cut_after_fight(result: String, hp: int, lines: Array) -> int:
	var c: Dictionary = prof.cut
	if not c.on:
		return 0
	if result == "draw":
		result_note = "平手：這一場再打一次（生命照打之前）"
		return 0
	c.fight = false
	if result != "win":
		result_note = "黑白切結束：走到第 %d 段" % (int(c.act) + 1)
		cut_end("上次黑白切走到第 %d 段，一共過了 %d 個路口。" % [int(c.act) + 1, int(c.floor)])
		return 0
	c.wins = int(c.wins) + 1
	var a: Dictionary = META.CUT_ACTS[int(c.act)]
	var boss: bool = str(c.map[int(c.at)].t) == "boss"
	c.hp = clampi(hp + cut_win_heal(), 1, int(c.max_hp))
	var ch := int(a.boss_change if boss else a.change) + int(c.next.get("bonus", 0))
	c.next = {}
	c.change = int(c.change) + ch
	if not boss:
		result_note = "打贏了！+%d 零錢" % ch
		lines.append([("生命 %d／%d" % [int(c.hp), int(c.max_hp)]) + (("（打贏回 %d 點）" % cut_win_heal()) if cut_win_heal() > 0 else "（%s：打贏不回血）" % META.CUT_SPICE[cut_spice()].name), GREEN])
		return 0
	var prize: int = cut_prize(int(c.act), cut_spice())
	c.act = int(c.act) + 1
	prof.stats.cut_best = maxi(int(prof.stats.cut_best), int(c.floor))
	if int(c.act) >= META.CUT_ACTS.size():
		prof.stats.cut_clears = int(prof.stats.cut_clears) + 1
		var sp := cut_spice()
		var crumbs: int = META.CUT_SPICE[sp].crumbs
		prof.crumbs = int(prof.crumbs) + crumbs
		result_note = "三段夜市全破！+%d 金幣" % prize
		lines.append(["黑白切（%s）完成！　再加 %d 食物屑屑" % [META.CUT_SPICE[sp].name, crumbs], PICK])
		if sp + 1 > int(prof.stats.cut_spice):
			prof.stats.cut_spice = sp + 1
			lines.append(["得到稱號「%s」%s" % [META.CUT_SPICE[sp].title, ("，可以挑戰「%s」了！" % META.CUT_SPICE[sp + 1].name) if sp + 1 < META.CUT_SPICE.size() else ""], Color("ff8a4a")])
			cut_pick = mini(sp + 1, META.CUT_SPICE.size() - 1)
		cut_end("上次黑白切（%s）三段全破！" % META.CUT_SPICE[sp].name)
		return prize
	c.hp = int(c.max_hp)
	cut_new_act()
	c.pick = META.roll_boons(c.boons, c.hero, 2, c.deck)
	c.why = "boss"
	result_note = "打倒頭目！+%d 金幣" % prize
	lines.append(["生命回滿，下一段：%s" % META.CUT_ACT_NAMES[int(c.act)], GREEN])
	return prize


func cut_settle(lines: Array) -> int:
	return cut_after_fight(str(G.over), int(P(0).hero.hp), lines)


func back_to_cut() -> void:
	show_start()
	clear(fx)   # 上一場的喊話泡泡、飄字別留在地圖上
	render_cut()


## 離開小吃攤、備料市集、神秘攤，回到地圖。
func cut_leave() -> void:
	prof.cut.node = {}
	cut_refresh()


func cut_cancel() -> void:
	if not prof.cut.node.is_empty():
		prof.cut.node.mode = ""
	cut_refresh()


func cut_buy(i: int) -> void:
	var c: Dictionary = prof.cut
	var nd: Dictionary = c.node
	if str(nd.get("t", "")) != "shop" or i < 0 or i >= nd.items.size():
		return
	var it: Dictionary = nd.items[i]
	if it.sold or int(c.change) < int(it.price) or cut_full(c.deck, it.id):
		return
	if c.deck.size() >= DB.DECK_SIZE:
		nd.mode = "swap"
		nd.buy = i
		cut_refresh()
		return
	c.deck.append(it.id)
	c.change = int(c.change) - int(it.price)
	it.sold = true
	if not cut_sim:
		snd("buy")
	cut_refresh()


## 牌組滿了：用剛買的卡換掉 out 這張。
func cut_swap(out: String) -> void:
	var c: Dictionary = prof.cut
	var nd: Dictionary = c.node
	if str(nd.get("mode", "")) != "swap" or not c.deck.has(out):
		return
	var it: Dictionary = nd.items[int(nd.buy)]
	if it.sold or int(c.change) < int(it.price):
		return
	c.deck.erase(out)
	c.deck.append(it.id)
	c.change = int(c.change) - int(it.price)
	it.sold = true
	nd.mode = ""
	if not cut_sim:
		snd("buy")
	cut_refresh()


func cut_rm_price() -> int:
	return META.CUT_REMOVE + 20 * int(prof.cut.rms)


func cut_remove_start() -> void:
	var c: Dictionary = prof.cut
	var nd: Dictionary = c.node
	if str(nd.get("t", "")) != "shop" or nd.rm or int(c.change) < cut_rm_price() or c.deck.size() <= META.CUT_MIN_DECK:
		return
	nd.mode = "remove"
	cut_refresh()


## 刪一張卡：小吃攤要付錢，神秘攤「清倉大拍賣」不用。
func cut_remove(id: String) -> void:
	var c: Dictionary = prof.cut
	var nd: Dictionary = c.node
	if str(nd.get("mode", "")) != "remove" or not c.deck.has(id) or c.deck.size() <= META.CUT_MIN_DECK:
		return
	if str(nd.t) == "shop":
		if int(c.change) < cut_rm_price():
			return
		c.change = int(c.change) - cut_rm_price()
		c.rms = int(c.rms) + 1
		nd.rm = true
	else:
		nd.res = str(nd.res) + "\n賣掉了「%s」。" % DB.CARDS[id].name
	c.deck.erase(id)
	nd.mode = ""
	cut_refresh()


func cut_up_price() -> int:
	return META.CUT_UP + 10 * int(prof.cut.ups)


## 備料市集：選好要升級哪一張（空字串＝回去重選）。手下的「多一個特性」這時候就先抽好。
func cut_up_pick(id: String) -> void:
	var nd: Dictionary = prof.cut.node
	if str(nd.get("t", "")) != "upgrade":
		return
	nd.sel = id
	var free: Array = DB.free_kw(id) if id != "" else []
	nd.kw = str(free.pick_random()) if not free.is_empty() else ""
	cut_refresh()


func cut_upgrade(id: String, kind: String) -> void:
	var c: Dictionary = prof.cut
	var price := cut_up_price()
	if int(c.change) < price or not c.deck.has(id) or DB.is_up(id):
		return
	var uid := DB.upgrade(id, kind)
	if uid == "":
		return
	c.deck[c.deck.find(id)] = uid
	c.change = int(c.change) - price
	c.ups = int(c.ups) + 1
	if str(c.node.get("t", "")) == "upgrade":
		c.node.sel = ""
	if not cut_sim:
		snd("buff")
	cut_refresh()


func cut_shrine_amount() -> int:
	return ceili(int(prof.cut.max_hp) * cut_shrine_rate())


func cut_shrine_heal() -> void:
	var c: Dictionary = prof.cut
	c.hp = mini(int(c.max_hp), int(c.hp) + cut_shrine_amount())
	c.node = {}
	if not cut_sim:
		snd("buff")
	cut_refresh()


func cut_shrine_boon() -> void:
	var c: Dictionary = prof.cut
	var pk: Array = META.roll_boons(c.boons, c.hero, 2, c.deck)
	if pk.is_empty():
		return
	c.pick = pk
	c.why = "shrine"
	c.node = {}
	cut_refresh()


## 神秘攤要出哪個事件：這一趟還沒遇過的先出。
func cut_pick_event() -> String:
	var c: Dictionary = prof.cut
	var ids: Array = []
	for e in META.CUT_EVENTS:
		if not c.seen.has(e.id):
			ids.append(e.id)
	if ids.is_empty():
		c.seen = []
		for e in META.CUT_EVENTS:
			ids.append(e.id)
	var id: String = str(ids.pick_random())
	c.seen.append(id)
	return id


## 暗巷交易擺出來的暗招：這位攤販能用、牌組還放得下的，隨機 CUT_ALLEY_CARDS 張。
func cut_alley_cards(hid: String, deck: Array) -> Array:
	var ids: Array = DB.pool().filter(func(id: String) -> bool: return DB.CARDS[id].type == "secret" and DB.usable(id, hid) and not cut_full(deck, id))
	ids.shuffle()
	return ids.slice(0, META.CUT_ALLEY_CARDS)


## 神秘攤選了第 k 個選項。
func cut_event(k: int) -> void:
	var c: Dictionary = prof.cut
	var nd: Dictionary = c.node
	if str(nd.get("t", "")) != "event" or nd.done:
		return
	var ev: Dictionary = cut_event_def(str(nd.ev))
	if k < 0 or k >= ev.opts.size():
		return
	var fx: Dictionary = ev.opts[k].fx
	if int(fx.get("cost", 0)) > int(c.change) or (fx.has("remove") and c.deck.size() <= META.CUT_MIN_DECK):
		return
	if fx.get("alley", false):   # 暗巷交易：變成一個只賣暗招的小攤（買法和小吃攤一樣，牌組滿了要換掉一張）
		var items: Array = []
		for id in cut_alley_cards(c.hero, c.deck):
			items.append({id = id, price = int(META.CUT_ALLEY_PRICE[DB.rar_of(id)]), sold = false})
		c.node = {t = "shop", items = items, rm = true, mode = "", buy = -1, alley = true}
		if not cut_sim:
			snd("ui_click")
		cut_refresh()
		return
	var res: Array = []
	c.change = int(c.change) - int(fx.get("cost", 0))
	if fx.has("gamble"):
		if randf() < float(fx.gamble[0]):
			c.change = int(c.change) + int(fx.gamble[1])
			res.append("成功了！拿到 %d 零錢。" % int(fx.gamble[1]))
		else:
			res.append("可惜，什麼都沒有……")
	if int(fx.get("change", 0)) > 0:
		c.change = int(c.change) + int(fx.change)
		res.append("拿到 %d 零錢。" % int(fx.change))
	if int(fx.get("max_hp", 0)) > 0:
		c.max_hp = int(c.max_hp) + int(fx.max_hp)
		res.append("生命上限 +%d。" % int(fx.max_hp))
	if int(fx.get("hp", 0)) > 0:
		var before := int(c.hp)
		c.hp = mini(int(c.max_hp), int(c.hp) + int(fx.hp))
		res.append("回復 %d 點生命。" % (int(c.hp) - before))
	elif int(fx.get("hp", 0)) < 0:
		c.hp = maxi(1, int(c.hp) + int(fx.hp))
		res.append("扣了 %d 點生命。" % -int(fx.hp))
	if fx.get("full", false):
		c.hp = int(c.max_hp)
		res.append("生命回滿了。")
	if fx.has("next"):
		for key in fx.next:
			c.next[key] = int(c.next.get(key, 0)) + int(fx.next[key])
		res.append("下一場：" + cut_next_text() + "。")
	if fx.get("up", false):
		var cands: Array = c.deck.filter(func(id: String) -> bool: return not DB.is_up(id))
		if not cands.is_empty():
			var id: String = cands.pick_random()
			var free: Array = DB.free_kw(id)
			var kinds: Array = DB.up_kinds(id, str(free.pick_random()) if not free.is_empty() else "")
			if not kinds.is_empty():
				var kind: String = kinds.pick_random()
				c.deck[c.deck.find(id)] = DB.upgrade(id, kind)
				res.append("「%s」升級了（%s）。" % [DB.CARDS[id].name, DB.up_note(kind)])
	nd.done = true
	nd.res = "\n".join(res) if not res.is_empty() else "什麼事都沒發生，你繼續往前走。"
	if fx.get("remove", false):
		nd.mode = "remove"
	if fx.get("boon", false):
		var pk: Array = META.roll_boons(c.boons, c.hero, 2, c.deck)
		if not pk.is_empty():
			c.pick = pk
			c.why = "event"
			c.node = {}
	if not cut_sim:
		snd("ui_click")
	cut_refresh()


## level：0～3；不給就用上次選的。special：套用今天的特別規則（今日特別場）。
func start_solo(level: int = -1, special: bool = false) -> void:
	if not deck_ready(my_hero):
		render_prep(need_deck_msg())
		return
	if level < 0 or level >= LEVELS.size() or not level_open(level):
		level = int(prof.level) if level_open(int(prof.level)) else 1
	prof.level = level
	save_profile()
	leave_room()
	var foe: String = other_heroes(my_hero).pick_random()
	var opts := {rules = [META.daily_rule()], mode = "special"} if special else {}
	var route := ai_route_pick(foe, level)
	opts["route"] = route
	new_game(my_hero, foe, prof.decks[my_hero], ai_deck(foe, prof.decks[my_hero], level, route), 0, 0, level, opts)


## 這條路線這位攤販能不能用（卡還在、湊得到 AI_ROUTE_MIN 種）。
func ai_route_ok(route: String, hid: String) -> bool:
	return AI_ROUTES.has(route) and AI_ROUTES[route].base.filter(func(id: String) -> bool: return DB.usable(id, hid) and not DB.is_solo(id)).size() >= AI_ROUTE_MIN


## 這一場電腦帶哪條路線（空字串＝原本的牌組）。簡單的電腦只用基本牌組，不帶路線。
func ai_route_pick(hid: String, level: int) -> String:
	if level <= 0 or randf() >= AI_ROUTE_ODDS:
		return ""
	var ok: Array = AI_ROUTES.keys().filter(func(r: String) -> bool: return ai_route_ok(r, hid))
	return "" if ok.is_empty() else str(ok.pick_random())


## 路線的卡攤開來（每種照牌組上限的張數）。key：base 或 ups。
func ai_route_cards(hid: String, route: String, key: String) -> Array:
	var out: Array = []
	for id in AI_ROUTES[route][key]:
		if DB.usable(str(id), hid) and not DB.is_solo(str(id)):
			for k in DB.limit_of(str(id)):
				out.append(str(id))
	return out


## 把路線的卡換進牌組：隨機換掉共用的、不是罕見以上的卡（前 keep 張是剛換上去的強卡，不動）。
## full：整副完整牌組的時候，連路線的強卡一起放，共用卡不管稀有度都可以換掉。strong：牌組裡有沒有強卡（決定帶不帶罕見以上的領域）。
func ai_route_mix(hid: String, deck: Array, route: String, keep: int, full: bool, strong: bool = true) -> Array:
	if route == "":
		return deck
	var add: Array = (ai_route_cards(hid, route, "ups") if full else []) + ai_route_cards(hid, route, "base")
	var slots: Array = []
	for j in range(keep, deck.size()):
		var d: Dictionary = DB.CARDS[deck[j]]
		if str(d.get("cls", "neutral")) == "neutral" and not DB.is_solo(deck[j]) and (full or DB.rar_of(deck[j]) <= 1):
			slots.append(j)
	slots.shuffle()
	for k in mini(add.size(), slots.size()):
		deck[slots[k]] = add[k]
	var fid := str(AI_ROUTES[route].get("field", ""))
	if fid != "" and DB.usable(fid, hid) and DB.is_field(fid) and (strong or DB.rar_of(fid) <= 1):
		var old := DB.field_in(deck)
		if old != "":
			deck[deck.find(old)] = fid
		elif slots.size() > add.size():
			deck[slots[add.size()]] = fid
	return deck


## 電腦對手的牌組。簡單：只用基本牌組。
## 普通：強度跟著玩家走——玩家的牌組裡有幾張罕見以上的卡，電腦就把基本牌組裡的幾張換成它自己的強卡。
## 困難：比玩家再多 HARD_EXTRA 張強卡。引趴斯波：整副完整牌組。領域卡是另外多的，不算在這些張數裡。
## route：這一場改帶哪條路線（AI_ROUTES 的代號；空字串＝原本的牌組）。路線的強卡算在強卡的張數裡，所以強度的算法不變。
func ai_deck(hid: String, player_deck: Array, level: int = 1, route: String = "") -> Array:
	if level <= 0 or not ai_route_ok(route, hid):
		route = ""
	if level >= LV_BOSS:
		return ai_tricks(hid, ai_field(hid, ai_route_mix(hid, DB.deck_of(hid), route, 0, true)))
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
		return ai_tricks(hid, ai_field(hid, ai_route_mix(hid, DB.deck_of(hid), route, 0, true)))   # 強卡全換上去了：直接用它設計好的完整牌組
	deck.shuffle()
	ups.shuffle()
	if route != "":   # 路線的強卡和攤販自己的強卡輪流放：強卡的總張數跟原本一樣
		var mine: Array = ai_route_cards(hid, route, "ups")
		mine.shuffle()
		var both: Array = []
		for i in maxi(mine.size(), ups.size()):
			if i < mine.size():
				both.append(mine[i])
			if i < ups.size():
				both.append(ups[i])
		ups = both
	var n := mini(strong, mini(ups.size(), deck.size()))
	for i in n:
		deck[i] = ups[i]
	deck = ai_route_mix(hid, deck, route, n, false, n > 0)
	return deck if level == 0 else ai_tricks(hid, ai_field(hid, deck))


## 電腦有時候會帶自己攤販的任務，和一、兩張暗招（一樣換掉稀有度最低的，強度才不會變太多）。
## 牌組裡沒有罕見以上的卡時（新手對上普通的電腦）不帶任務，暗招只帶普通和稀有的。
func ai_tricks(hid: String, deck: Array) -> Array:
	if sim and OS.get_cmdline_user_args().has("--notricks"):   # 量難度時比較用：電腦不帶任務和暗招
		return deck
	var strong: bool = deck.any(func(x: String) -> bool: return DB.rar_of(x) >= 2 and not DB.is_field(x))
	var add: Array = []
	if strong and DB.type_in(deck, "quest") == "" and randf() < AI_QUEST:
		add += DB.pool().filter(func(id: String) -> bool: return DB.CARDS[id].type == "quest" and DB.usable(id, hid)).slice(0, 1)
	if randf() < AI_SECRET:
		var sly: Array = DB.pool().filter(func(id: String) -> bool: return DB.CARDS[id].type == "secret" and DB.usable(id, hid) and not deck.has(id) and (strong or DB.rar_of(id) <= 1))
		sly.shuffle()
		add += sly.slice(0, 1 + randi() % 2)
	for id in add:
		var rest: Array = deck.filter(func(x: String) -> bool: return not DB.is_solo(x) and not add.has(x))
		if rest.is_empty():
			break
		var low: int = rest.map(func(x: String) -> int: return DB.rar_of(x)).min()
		deck.erase(rest.filter(func(x: String) -> bool: return DB.rar_of(x) == low).pick_random())
		deck.append(id)
	return deck


## 電腦也帶一張領域卡（普通以上的難度），換掉牌組裡稀有度最低的一張：拿強卡去換的話電腦會變弱。
## 牌組裡沒有罕見以上的卡時（新手對上普通的電腦），只帶普通和稀有的領域。只加強骰子的領域對它沒用，不帶。
func ai_field(hid: String, deck: Array) -> Array:
	if DB.field_in(deck) != "":
		return deck
	var strong: bool = deck.any(func(x: String) -> bool: return DB.rar_of(x) >= 2)
	var ids: Array = DB.pool().filter(func(id: String) -> bool:
		return DB.is_field(id) and DB.usable(id, hid) and DB.CARDS[id].field.k != "luck" and (strong or DB.rar_of(id) <= 1))
	if ids.is_empty():
		return deck
	var mine: Array = ids.filter(func(id: String) -> bool: return DB.CARDS[id].get("cls", "") == hid)
	var low: int = deck.map(func(x: String) -> int: return DB.rar_of(x)).min()
	deck.erase(deck.filter(func(x: String) -> bool: return DB.rar_of(x) == low).pick_random())
	deck.append(mine.pick_random() if not mine.is_empty() and randf() < 0.5 else ids.pick_random())   # 一半的機會帶自己的專用領域
	return deck


func render_online(msg: String = "") -> void:
	screen_begin("online", "連線對戰", open_pick.bind("online"))
	label(start_layer, Rect2(0, 86, W, 28), "出戰攤販：%s（按「返回」可以換攤販和牌組）" % DB.HEROES[my_hero].name, 18, CREAM)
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
	art_node(card, Rect2((cw - 96) / 2, 18, 96, 96), "hero_" + hid, h.art, 58, META.HERO_AMBIENT[hid] if hero_fancy(hid) else "")
	draw_frame(plain(card, Rect2((cw - 108) / 2, 12, 108, 108)), 108, int(look_of(hid).frame))
	label(card, Rect2(6, 6, 46, 22), "%d 級" % hero_lv(hid).lv, 12, INK, true).add_theme_stylebox_override("normal", sb(Color("ffe9a8"), INK, 2, 8))
	label(card, Rect2(0, 125, cw, 32), h.name, 24, INK, true)
	wrap_label(card, Rect2(12, 152, cw - 24, 56), h.style, 13, INK)
	panel(card, Rect2(14, 210, cw - 28, 2), sb(Color(INK, 0.25)))
	label(card, Rect2(0, 215, cw, 22), "英雄能力（%d 銅板）" % h.power.cost, 13, Color("8a5a2a"), true)
	var pname: String = h.power.name
	var px := (cw - (38.0 + pname.length() * 21.0)) / 2
	art_node(card, Rect2(px, 238, 32, 32), h.power.get("img", ""), h.power.art, 20, "plain" if hero_fancy(hid) else "")
	label(card, Rect2(px + 38, 240, 140, 30), pname, 20, INK, true, HORIZONTAL_ALIGNMENT_LEFT)
	wrap_label(card, Rect2(12, 274, cw - 24, 46), h.power.text, 13, INK)
	card.mouse_entered.connect(func() -> void: body.add_theme_stylebox_override("panel", hover_style))
	card.mouse_exited.connect(func() -> void: body.add_theme_stylebox_override("panel", normal_style))
	return card


## 開打前（電腦對戰、連線對戰）：選出戰的攤販，和他要帶的那一副牌組。next：選好之後去哪（solo 選難度、online 開房間）。
func open_pick(next: String) -> void:
	pick_next = next
	render_pick()


func render_pick(msg: String = "") -> void:
	screen_begin("pick", "選出戰攤販", render_normal)
	label(start_layer, Rect2(0, 68, W, 26), "點攤販卡決定誰出戰，再挑他要帶的那一副牌組。", 16, Color("d8cfee"))
	var ids: Array = DB.HEROES.keys()
	for i in ids.size():
		var hid: String = ids[i]
		var card := hero_card(Vector2(pick_x(i, ids.size()), PICK_HERO_Y), hid, hid == my_hero)
		card.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and my_hero != hid:
				_pick_hero.call_deferred(hid))
	var b := book(my_hero)
	label(start_layer, Rect2(0, PICK_DECK_Y - 30, W, 26), "%s帶哪一副牌組" % DB.HEROES[my_hero].name, 17, CREAM, true)
	for i in b.list.size():
		var d: Dictionary = b.list[i]
		var on: bool = i == int(b.at)
		var n: int = d.deck.size()
		var bt := mk_button(start_layer, Rect2(pick_x(i, b.list.size()), PICK_DECK_Y, HERO_CARD_W, 62), "", 16, _pick_deck.bind(i))
		style_button(bt, Color("9be38a") if on else PAPER)
		name_label(bt, Rect2(8, 5, HERO_CARD_W - 16, 28), str(d.name), 19, INK, HORIZONTAL_ALIGNMENT_CENTER)
		label(bt, Rect2(0, 34, HERO_CARD_W, 22), "%d／%d 張%s" % [n, DB.DECK_SIZE, "　出戰" if on else ""], 13,
			Color("1f7a3a") if n == DB.DECK_SIZE else Color("b3261e"), true)
	var ok := deck_ready(my_hero)
	label(start_layer, Rect2(0, PICK_DECK_Y + 68, W, 26), msg if msg != "" else ("" if ok else need_deck_msg()), 16, Color("ff8a8a"), true)
	var go := mk_button(start_layer, Rect2(W / 2 - 190, PICK_GO_Y, 380, 70), "下一步：選難度" if pick_next != "online" else "下一步：開房間", 26, _pick_go)
	style_button(go, COIN)
	go.disabled = not ok
	style_button(mk_button(start_layer, Rect2(W / 2 + 210, PICK_GO_Y + 10, 170, 50), "編排牌組", 18, open_editor.bind(my_hero, "pick")), Color("9be38a"))
	label(start_layer, Rect2(0, PICK_GO_Y + 78, W, 22), "想多排幾副牌組、幫牌組取名字，到主畫面的「夜市備攤」。", 13, Color("d8cfee"))


## 選攤販畫面第 i 個（一排 n 個置中）的 x。
func pick_x(i: int, n: int) -> float:
	return (W - n * HERO_CARD_W - (n - 1) * 12.0) / 2 + i * (HERO_CARD_W + 12.0)


func _pick_hero(hid: String) -> void:
	my_hero = hid
	save_profile()
	ui_snd("ui_tab")
	render_pick()


func _pick_deck(i: int) -> void:
	book_use(my_hero, i)
	ui_snd("ui_tab")
	render_pick.call_deferred()


func _pick_go() -> void:
	if not deck_ready(my_hero):
		render_pick(need_deck_msg())
	elif pick_next == "online":
		render_online()
	else:
		render_solo()


## 夜市備攤：編排每位攤販的牌組（要派誰出戰，開打前在 render_pick 選）。
func render_prep(msg: String = "") -> void:
	screen_begin("prep", "夜市備攤", render_menu)
	page_guide("prep")
	label(start_layer, Rect2(0, 70, W, 26), "按「編排牌組」調整每位攤販帶的 %d 張牌。要派誰出戰、帶哪一副，開打前再選。" % DB.DECK_SIZE, 16, Color("d8cfee"))
	var ids: Array = DB.HEROES.keys()
	for i in ids.size():
		var hid: String = ids[i]
		var x := (W - ids.size() * HERO_CARD_W - (ids.size() - 1) * 12.0) / 2 + i * (HERO_CARD_W + 12.0)
		hero_card(Vector2(x, 118), hid, false)
		var n: int = prof.decks[hid].size()
		var dc: Color = GREEN if n == DB.DECK_SIZE else Color("ff8a8a")
		name_label(start_layer, Rect2(x + 6, 454, 126, 26), deck_name(hid), 16, dc, HORIZONTAL_ALIGNMENT_CENTER)
		label(start_layer, Rect2(x + 132, 454, 58, 26), "%d／%d" % [n, DB.DECK_SIZE], 15, dc, true)
		style_button(mk_button(start_layer, Rect2(x + 10, 486, HERO_CARD_W - 20, 52), "編排牌組", 20, open_editor.bind(hid)), Color("9be38a"))
		style_button(mk_button(start_layer, Rect2(x + 102, 546, 84, 42), "熟練度", 16, open_looks.bind(hid, "prep")), Color("ffe9a8"))
		style_button(mk_button(start_layer, Rect2(x + 10, 546, 84, 42), "換牌組", 16, open_decks.bind(hid, "prep")), Color("7bd0ff"))
		if look_new(hid):
			badge(start_layer, Vector2(x + HERO_CARD_W - 12, 548), 11, "!", HP_C, Color.WHITE, 14)
	label(start_layer, Rect2(0, 598, W, 28), msg, 18, Color("ff8a8a"), true)
	wrap_label(start_layer, Rect2(190, 632, 900, 60),
		"牌組可以放【共用】卡和這位攤販的【專用】卡，同一張最多 2 張（傳說、頂級最多 1 張）。\n新卡到「夜市服務處」抽。", 15, Color("d8cfee"))


# ---- 多副牌組：每位攤販最多 MAX_BOOK 副，正在用的那一副就是 prof.decks[攤販]（其他地方都只看它）

## 這位攤販的牌組本：{at 正在用第幾副, list [{name, deck}…]}。每次拿都會先把正在用的那一副同步回去。
func book(hid: String) -> Dictionary:
	if not prof.books.has(hid):
		prof.books[hid] = {at = 0, list = [{name = "牌組 1", deck = prof.decks[hid]}]}
	var b: Dictionary = prof.books[hid]
	b.list[int(b.at)].deck = prof.decks[hid]
	return b


func deck_name(hid: String) -> String:
	var b := book(hid)
	return str(b.list[int(b.at)].name)


func book_use(hid: String, i: int) -> void:
	var b := book(hid)
	if i < 0 or i >= b.list.size():
		return
	b.at = i
	prof.decks[hid] = b.list[i].deck
	save_profile()


## 加一副並換成用它。滿了就回傳 false。
func book_add(hid: String, title: String, deck: Array) -> bool:
	var b := book(hid)
	if b.list.size() >= MAX_BOOK:
		return false
	b.list.append({name = clean_name(title, new_deck_name(hid)), deck = deck.duplicate()})
	book_use(hid, b.list.size() - 1)
	return true


func book_delete(hid: String, i: int) -> void:
	var b := book(hid)
	if b.list.size() <= 1 or i < 0 or i >= b.list.size():
		return
	var at := int(b.at)
	b.list.remove_at(i)
	if i < at or at >= b.list.size():
		at -= 1
	b.at = at
	prof.decks[hid] = b.list[at].deck
	save_profile()


func book_rename(hid: String, i: int, title: String) -> void:
	var b := book(hid)
	b.list[i].name = clean_name(title, str(b.list[i].name))
	save_profile()


## 還沒用過的「牌組 N」。
func new_deck_name(hid: String) -> String:
	var used: Array = book(hid).list.map(func(d: Dictionary) -> String: return str(d.name))
	var n := 1
	while used.has("牌組 %d" % n):
		n += 1
	return "牌組 %d" % n


## 整理玩家取的名字：去掉換行和看不見的字，最多 NAME_MAX 個字；空的就用 fallback。
func clean_name(text: String, fallback: String) -> String:
	var out := ""
	for ch in text.strip_edges():
		if ch.unicode_at(0) >= 32 and ch.unicode_at(0) != 127 and out.length() < NAME_MAX:
			out += ch
	out = out.strip_edges()
	return out if out != "" else fallback


## 玩家自己打的字（牌組名稱）：遊戲內附的字型只有遊戲用到的字，網頁版遇到沒有的字就請瀏覽器用手機、電腦的字型畫成圖。
func name_label(parent: Node, rect: Rect2, text: String, fsize: int, color: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Control:
	var known := true
	for ch in text:
		known = known and font_bold.has_char(ch.unicode_at(0))
	if known or not OS.has_feature("web"):
		var w := maxf(1.0, font_bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x)
		var l := label(parent, rect, text, clampi(floori(fsize * rect.size.x / w), 10, fsize), color, true, align)
		l.clip_text = true
		return l
	var key := "%s|%s" % [text, color.to_html(false)]
	if not name_tex.has(key):
		var js := "(function(t,c){var k=document.createElement('canvas'),x=k.getContext('2d'),f='800 44px \"Noto Sans TC\",\"PingFang TC\",\"Microsoft JhengHei\",sans-serif';x.font=f;k.width=Math.ceil(x.measureText(t).width)+8;k.height=64;x=k.getContext('2d');x.font=f;x.fillStyle=c;x.textBaseline='middle';x.fillText(t,4,34);return k.toDataURL('image/png').split(',')[1];})(%s,'#%s')"
		var raw = JavaScriptBridge.eval(js % [JSON.stringify(text), color.to_html(false)])
		var im := Image.new()
		if raw is String and im.load_png_from_buffer(Marshalls.base64_to_raw(raw)) == OK:
			name_tex[key] = ImageTexture.create_from_image(im)
		else:
			name_tex[key] = null
	if name_tex[key] == null:
		return label(parent, rect, text, fsize, color, true, align)
	var tex: Texture2D = name_tex[key]
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t)
	var tw := minf(rect.size.x, tex.get_width() * fsize / 44.0)
	t.position = rect.position + Vector2((rect.size.x - tw) / 2 if align == HORIZONTAL_ALIGNMENT_CENTER else 0.0, 0)
	t.size = Vector2(tw, rect.size.y)
	return t


## 請玩家打字。網頁版用瀏覽器的輸入框（手機才叫得出鍵盤，也才能打注音、拼音和貼上），電腦版用遊戲裡的輸入框。
func ask_text(title: String, value: String, max_len: int, done: Callable) -> void:
	if OS.has_feature("web"):
		var got = JavaScriptBridge.eval("window.prompt(%s,%s)" % [JSON.stringify(title), JSON.stringify(value)])
		if got is String:
			done.call(got)
		return
	var veil := plain(start_layer, Rect2(0, 0, W, H), Control.MOUSE_FILTER_STOP)
	ask_box = veil
	panel(veil, Rect2(0, 0, W, H), sb(Color(0, 0, 0, 0.65)))
	panel(veil, Rect2(290, 240, 700, 230), sb(Color("2a1840"), GOLD, 3, 18))
	label(veil, Rect2(290, 254, 700, 40), title, 22, PICK, true)
	var le := LineEdit.new()
	le.max_length = max_len
	le.text = value
	le.add_theme_font_override("font", font)
	le.add_theme_font_size_override("font_size", 22)
	veil.add_child(le)
	le.position = Vector2(330, 310)
	le.size = Vector2(620, 50)
	le.grab_focus()
	le.select_all()
	ask_edit = le
	var ok := func() -> void:
		var text := le.text
		veil.queue_free()
		done.call(text)
	le.text_submitted.connect(func(_t: String) -> void: ok.call())
	style_button(mk_button(veil, Rect2(420, 388, 210, 56), "確定", 22, ok), Color("9be38a"))
	style_button(mk_button(veil, Rect2(650, 388, 210, 56), "取消", 22, veil.queue_free), Color("c9c2dd"))


func open_decks(hid: String, from: String) -> void:
	edit_hero = hid
	decks_from = from
	render_decks()


func render_decks() -> void:
	var hid := edit_hero
	var b := book(hid)
	screen_begin("decks", "%s的牌組" % DB.HEROES[hid].name, render_editor if decks_from == "editor" else render_prep)
	deck_btns = {}
	for i in b.list.size():
		var d: Dictionary = b.list[i]
		var on: bool = i == int(b.at)
		var y: float = 84.0 + i * 84.0
		var row := mk_button(start_layer, Rect2(60, y, 1160, 76), "", 16, deck_pick.bind(i))
		style_button(row, Color("d6f5c8") if on else PAPER)
		panel(row, Rect2(10, 10, 56, 56), sb(Color(DB.CLS_COLOR[hid]), INK, 3, 12))
		art_node(row, Rect2(14, 14, 48, 48), "hero_" + hid, "", 24)
		name_label(row, Rect2(80, 8, 300, 34), str(d.name), 24, INK)
		var n: int = d.deck.size()
		label(row, Rect2(80, 42, 300, 24), "%d／%d 張%s" % [n, DB.DECK_SIZE, "　使用中" if on else ("　還不能出戰" if n < DB.DECK_SIZE else "")], 15,
			Color("1f7a3a") if n == DB.DECK_SIZE else Color("b3261e"), true, HORIZONTAL_ALIGNMENT_LEFT)
		deck_curve(row, Vector2(400, 10), d.deck)
		var x := 640.0
		for it in [["edit", "編排", Color("9be38a"), 96], ["name", "改名", Color("ffe9a8"), 96], ["code", "牌組代碼", Color("7bd0ff"), 130], ["del", "刪除", Color("ffb3a0"), 130]]:
			var bt := mk_button(row, Rect2(x, 14, it[3], 48), it[1], 17, deck_act.bind(it[0], i))
			style_button(bt, it[2])
			bt.disabled = it[0] == "del" and b.list.size() <= 1
			deck_btns["%s%d" % [it[0], i]] = bt
			x += float(it[3]) + 10.0
	var full: bool = b.list.size() >= MAX_BOOK
	var tools := [["new", "新增一副空的", Color("c9a7ff"), 250], ["copy", "複製正在用的這副", Color("ffd36b"), 290], ["paste", "貼上牌組代碼", Color("7bd0ff"), 250]]
	var tx := 205.0
	for it in tools:
		var bt := mk_button(start_layer, Rect2(tx, 600, it[3], 56), it[1], 20, deck_tool.bind(it[0]))
		style_button(bt, it[2])
		bt.disabled = full and it[0] != "paste"
		deck_btns[it[0]] = bt
		tx += float(it[3]) + 40.0
	label(start_layer, Rect2(0, 668, W, 26), "點一列就換成用那一副。每位攤販最多 %d 副%s。" % [MAX_BOOK, "，現在已經滿了" if full else ""], 15, Color("d8cfee"))


## 小小的銅板曲線：七格費用各有幾張。
func deck_curve(parent: Control, pos: Vector2, deck: Array) -> void:
	var curve: Array = [0, 0, 0, 0, 0, 0, 0]
	for id in deck:
		curve[clampi(int(DB.CARDS[id].cost) - 1, 0, 6)] += 1
	var top: int = maxi(1, int(curve.max()))
	for i in 7:
		var h := 40.0 * int(curve[i]) / top
		panel(parent, Rect2(pos + Vector2(i * 30.0, 0), Vector2(26, 40)), sb(Color(INK, 0.1), NO_COLOR, 0, 4))
		if h > 0:
			panel(parent, Rect2(pos + Vector2(i * 30.0, 40.0 - maxf(4.0, h)), Vector2(26, maxf(4.0, h))), sb(COIN, INK, 2, 4))
		label(parent, Rect2(pos + Vector2(i * 30.0, 40), Vector2(26, 16)), ["0-1", "2", "3", "4", "5", "6", "7+"][i], 11, Color(INK, 0.7))


func deck_pick(i: int) -> void:
	book_use(edit_hero, i)
	snd("card_pick")
	refresh_screen.call_deferred()


func deck_act(what: String, i: int) -> void:
	var hid := edit_hero
	match what:
		"edit":
			book_use(hid, i)
			open_editor.call_deferred(hid)
		"name":
			ask_text("幫這副牌組取個名字（最多 %d 個字）" % NAME_MAX, str(book(hid).list[i].name), NAME_MAX, func(t: String) -> void:
				book_rename(hid, i, t)
				refresh_screen.call_deferred())
		"code":
			show_deck_code(hid, i)
		"del":   # 按兩次才會真的刪掉
			var now := Time.get_ticks_msec()
			if int(deck_del.get("i", -1)) != i or now - int(deck_del.get("ms", 0)) > 3000:
				deck_del = {i = i, ms = now}
				deck_btns["del%d" % i].text = "真的刪除？"
				return
			deck_del = {}
			book_delete(hid, i)
			refresh_screen.call_deferred()


func deck_tool(what: String) -> void:
	var hid := edit_hero
	match what:
		"new":
			book_add(hid, "", [])
		"copy":
			var nm := deck_name(hid)   # 「牌組 3」這種預設名字就換下一個號碼，自己取的名字後面加 2
			book_add(hid, "" if nm.begins_with("牌組 ") else nm.left(NAME_MAX - 2) + " 2", prof.decks[hid])
		"paste":
			var clip := "" if OS.has_feature("web") else DisplayServer.clipboard_get()
			ask_text("把朋友給的牌組代碼貼在這裡", clip if find_code(clip) != "" else "", 600, paste_code)
			return
	refresh_screen.call_deferred()


# ---- 牌組代碼：HB1 ＋ 攤販（一個字母）＋ 每種卡四個字 ＋ 檢查碼兩個字。卡片用代號算出來的號碼記，不怕以後加新卡。

const CODE_ABC := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"

func _fnv(text: String) -> int:
	var h := 2166136261
	for b in text.to_utf8_buffer():
		h = ((h ^ b) * 16777619) & 0xFFFFFFFF
	return h


func card_no(id: String) -> int:
	var h := _fnv(id)
	return (h ^ (h >> 23)) & 0x7FFFFF


func _b64n(v: int, n: int) -> String:
	var out := ""
	for i in n:
		out = CODE_ABC[v & 63] + out
		v >>= 6
	return out


func deck_code(hid: String, deck: Array) -> String:
	var ids: Array = []
	for id in deck:
		if not ids.has(id):
			ids.append(id)
	ids.sort()
	var body := CODE_ABC[DB.HEROES.keys().map(func(k) -> String: return str(k)).find(hid)]
	for id in ids:
		body += _b64n(card_no(id) * 2 + clampi(deck.count(id), 1, 2) - 1, 4)
	return "HB1" + body + _b64n(_fnv(body) & 4095, 2)


## 在一大段文字裡找出牌組代碼（朋友貼過來的通常還有別的字）。
func find_code(text: String) -> String:
	var re := RegEx.create_from_string("HB1[A-Z](?:[A-Za-z0-9_-]{4})*[A-Za-z0-9_-]{2}")
	var m := re.search(text)
	return m.get_string() if m != null else ""


## 讀牌組代碼。回傳 {err 看不懂的原因, hid, deck（照規則整理過，還沒看收藏）, unknown 這個版本沒有的卡幾張, name}。
func read_code(text: String) -> Dictionary:
	var code := find_code(text)
	if code == "":
		return {err = "找不到牌組代碼。代碼是 HB1 開頭的一串英文和數字。"}
	var body := code.substr(3, code.length() - 5)
	if _b64n(_fnv(body) & 4095, 2) != code.right(2):
		return {err = "這串代碼不完整，請朋友重新複製一次。"}
	var heroes: Array = DB.HEROES.keys()
	var hi := CODE_ABC.find(body[0])
	if hi >= heroes.size():
		return {err = "這副牌組的攤販在這個版本還沒有，更新遊戲再試試。"}
	var by_no := {}
	for id in DB.CARDS:
		if DB.CARDS[id].has("rar"):
			by_no[card_no(str(id))] = str(id)
	var raw: Array = []
	var unknown := 0
	for i in range(1, body.length(), 4):
		var v := 0
		for ch in body.substr(i, 4):
			v = v * 64 + CODE_ABC.find(ch)
		for k in (v & 1) + 1:
			if by_no.has(v >> 1):
				raw.append(by_no[v >> 1])
			else:
				unknown += 1
	var hid := str(heroes[hi])
	var deck := clean_deck(hid, raw, false)
	var named := RegEx.create_from_string("「([^「」]{1,%d})」" % NAME_MAX).search(text)
	return {err = "", hid = hid, deck = deck, unknown = unknown + raw.size() - deck.size(), name = named.get_string(1) if named != null else ""}


func show_deck_code(hid: String, i: int) -> void:
	var d: Dictionary = book(hid).list[i]
	if d.deck.is_empty():
		toast("這副牌組還是空的，沒有代碼。")
		return
	var text := "【憨包戰紀】%s「%s」\n%s" % [DB.HEROES[hid].name, d.name, deck_code(hid, d.deck)]
	copied = text
	DisplayServer.clipboard_set(text)
	var ok := OS.has_feature("web") or find_code(DisplayServer.clipboard_get()) == find_code(text)   # 剪貼簿偶爾會被別的程式佔住
	var veil := plain(start_layer, Rect2(0, 0, W, H), Control.MOUSE_FILTER_STOP)
	ask_box = veil
	panel(veil, Rect2(0, 0, W, H), sb(Color(0, 0, 0, 0.65)))
	panel(veil, Rect2(240, 190, 800, 330), sb(Color("2a1840"), GOLD, 3, 18))
	label(veil, Rect2(240, 204, 800, 40), "已複製牌組代碼" if ok else "剪貼簿正在被別的程式使用，請關掉再按一次", 26 if ok else 20, PICK if ok else Color("ff8a8a"), true)
	label(veil, Rect2(240, 246, 800, 26), "貼給朋友，他到「夜市備攤」按「換牌組」，再按「貼上牌組代碼」就能用。", 16, CREAM)
	panel(veil, Rect2(270, 284, 740, 136), sb(PAPER, INK, 3, 12))
	var cl := wrap_label(veil, Rect2(286, 290, 708, 124), deck_code(hid, d.deck), 18, INK)
	cl.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	if OS.has_feature("web"):   # 瀏覽器不讓網頁直接寫剪貼簿時，用選得到字的視窗讓玩家自己複製
		style_button(mk_button(veil, Rect2(350, 440, 280, 56), "貼不出來？自己複製", 18, func() -> void:
			JavaScriptBridge.eval("window.prompt(%s,%s)" % [JSON.stringify("長按或按 Ctrl+C 複製"), JSON.stringify(text.replace("\n", " "))])), Color("7bd0ff"))
	style_button(mk_button(veil, Rect2(650 if OS.has_feature("web") else 530, 440, 220, 56), "好", 22, veil.queue_free), Color("9be38a"))


func paste_code(text: String) -> void:
	var r := read_code(text)
	if r.err != "":
		toast.call_deferred(r.err)
		return
	code_deck = r
	render_code.call_deferred()


## 貼上代碼之後：先看清楚是什麼牌、自己缺哪些，再決定要不要存。
func render_code() -> void:
	if code_deck.is_empty():
		render_decks()
		return
	var hid: String = code_deck.hid
	var deck: Array = code_deck.deck
	var have := clean_deck(hid, deck)
	screen_begin("code", "朋友的牌組", render_decks)
	panel(start_layer, Rect2(60, 90, 1160, 500), sb(Color(0, 0, 0, 0.4), Color(GOLD, 0.45), 2, 16))
	panel(start_layer, Rect2(84, 112, 96, 96), sb(Color(DB.CLS_COLOR[hid]), INK, 4, 18))
	art_node(start_layer, Rect2(90, 118, 84, 84), "hero_" + hid, DB.HEROES[hid].art, 50)
	var nm: String = str(code_deck.name)
	name_label(start_layer, Rect2(200, 112, 420, 44), nm if nm != "" else "沒有名字的牌組", 28, PICK)
	label(start_layer, Rect2(200, 156, 520, 26), "%s　%d 張，你有其中 %d 張" % [DB.HEROES[hid].name, deck.size(), have.size()], 18, Color.WHITE, true, HORIZONTAL_ALIGNMENT_LEFT)
	if int(code_deck.unknown) > 0:
		label(start_layer, Rect2(200, 184, 520, 22), "還有 %d 張在這個版本裡沒有，略過了。" % int(code_deck.unknown), 14, Color("ffb3a0"), false, HORIZONTAL_ALIGNMENT_LEFT)
	var curve_bg := panel(start_layer, Rect2(960, 112, 236, 76), sb(PAPER, INK, 3, 12))
	deck_curve(curve_bg, Vector2(14, 8), deck)
	var kinds: Array = []
	for id in deck:
		if not kinds.has(id):
			kinds.append(id)
	kinds.sort_custom(func(a, b) -> bool: return [DB.CARDS[a].cost, a] < [DB.CARDS[b].cost, b])
	for k in kinds.size():
		var id: String = kinds[k]
		var got: int = have.count(id)
		var cell := plain(start_layer, Rect2(84.0 + (k % 10) * 112.0, 222.0 + floorf(k / 10.0) * 118.0, 104, 112), Control.MOUSE_FILTER_STOP)
		panel(cell, Rect2(22, 0, 60, 60), sb(Color(DB.CLS_COLOR[DB.CARDS[id].get("cls", "neutral")]), Color(DB.RARITY[DB.rar_of(id)].color), 3, 10))
		var a := art_node(cell, Rect2(28, 6, 48, 48), id, DB.CARDS[id].art, 28)
		if got == 0:
			a.modulate = Color(0.35, 0.35, 0.42)
		badge(cell, Vector2(22, 4), 11, str(DB.CARDS[id].cost), COIN, Color.WHITE, 14)
		label(cell, Rect2(0, 62, 104, 20), DB.CARDS[id].name, 13, Color.WHITE if got > 0 else Color("a8a0bc"), true).clip_text = true
		label(cell, Rect2(0, 81, 104, 18), "×%d" % deck.count(id) if got == deck.count(id) else "缺 %d 張" % (deck.count(id) - got), 13,
			CREAM if got == deck.count(id) else Color("ff8a8a"), true)
		cell.mouse_entered.connect(_on_cell_hover.bind(id, cell))
		cell.mouse_exited.connect(hide_preview)
		cell.gui_input.connect(_on_cell_input.bind(id, cell, Callable()))
	if have.size() < deck.size():
		label(start_layer, Rect2(0, 596, W, 24), "缺的卡會先空著。可以到「屑屑兌換所」換，或用「自動補滿」先頂著。", 15, Color("d8cfee"))
	var b := book(hid)
	var full: bool = b.list.size() >= MAX_BOOK
	deck_btns = {}
	var sv := mk_button(start_layer, Rect2(240, 630, 390, 62), "牌組已經滿 %d 副" % MAX_BOOK if full else "存成新的一副", 22, save_code.bind(false))
	style_button(sv, Color("9be38a"))
	sv.disabled = full or deck.is_empty()
	deck_btns["save"] = sv
	var rp := mk_button(start_layer, Rect2(650, 630, 390, 62), "", 20, save_code.bind(true))
	style_button(rp, Color("ffd36b"))
	rp.disabled = deck.is_empty()
	label(rp, Rect2(10, 6, 370, 22), "取代正在用的這一副", 15, INK, true)
	name_label(rp, Rect2(20, 28, 350, 28), deck_name(hid), 18, INK, HORIZONTAL_ALIGNMENT_CENTER)
	deck_btns["replace"] = rp


func save_code(replace: bool) -> void:
	if code_deck.is_empty():
		return
	var hid: String = code_deck.hid
	var have := clean_deck(hid, code_deck.deck)
	if replace:
		prof.decks[hid] = have
		if str(code_deck.name) != "":
			book_rename(hid, int(book(hid).at), str(code_deck.name))
	elif not book_add(hid, str(code_deck.name), have):
		return
	save_profile()
	code_deck = {}
	snd("buff")
	open_editor.call_deferred(hid)


# ---- 牌組編輯 ----

func open_editor(hid: String, from: String = "prep") -> void:
	edit_hero = hid
	edit_from = from
	pick_types.clear()
	pick_costs.clear()
	grid_find = ""
	grid_tab = "neutral"
	grid_page = 0
	render_editor()


func render_editor() -> void:
	screen_begin("editor", "", render_pick if edit_from == "pick" else render_prep, "完成")
	page_guide("editor")
	var h: Dictionary = DB.HEROES[edit_hero]
	var nb := mk_button(start_layer, Rect2(152, 12, 336, 52), "", 18, open_decks.bind(edit_hero, "editor"))
	style_button(nb, Color("ffe9a8"))
	label(nb, Rect2(14, 2, 200, 20), h.name + "的牌組", 12, Color("8a5a2a"), true, HORIZONTAL_ALIGNMENT_LEFT)
	name_label(nb, Rect2(14, 20, 220, 28), deck_name(edit_hero), 20, INK)
	label(nb, Rect2(236, 0, 92, 52), "換一副 ▼", 15, Color("b3261e"), true)
	var tabs := [["neutral", "共用卡"], [edit_hero, h.name + "專用"]]
	for i in tabs.size():
		var tb := mk_button(start_layer, Rect2(500.0 + i * 180.0, 18, 170, 42), tabs[i][1], 17, _set_tab.bind(tabs[i][0]))
		style_button(tb, COIN if grid_tab == tabs[i][0] else Color("8f88a8"))
	# 搜尋卡名的時候，共用卡和專用卡一起找
	var ids: Array = owned_first((DB.pool(grid_tab, "", true) if grid_find == "" else DB.pool("neutral", "", true) + DB.pool(edit_hero, "", true)).filter(filter_ok))
	draw_grid(ids, Vector2(22, 84), 6, _editor_caption, deck_add, 2, EDIT_K, EDIT_DX, EDIT_DY)
	draw_filters(ids.size())
	draw_deck_list()


## 編牌組的篩選：種類和費用各自可以複選，同一排裡「符合任一個」，兩排之間「都要符合」。
## 編牌組的卡片庫：自己有的卡排前面（各自照原來費用、稀有度的順序），還沒抽到的排後面，第一頁才不會全是暗的。
func owned_first(ids: Array) -> Array:
	return ids.filter(func(id: String) -> bool: return owned(id) > 0) + ids.filter(func(id: String) -> bool: return owned(id) <= 0)


func filter_ok(id: String) -> bool:
	var d: Dictionary = DB.CARDS[id]
	if grid_find != "" and not str(d.name).to_lower().contains(grid_find.to_lower()):
		return false
	return (pick_types.is_empty() or pick_types.has(d.type)) and (pick_costs.is_empty() or pick_costs.has(clampi(int(d.cost) - 1, 0, 6)))


## 卡片格子下面那一排：左邊選種類，右邊選費用（分格和右邊的銅板曲線一樣）。
func draw_filters(n: int) -> void:
	filter_btns = {}
	var all: bool = pick_types.is_empty() and pick_costs.is_empty() and grid_find == ""
	var kinds := [["minion", "手下", Color("ffd9a0")], ["spell", "法術", Color("c9a7ff")], ["secret", "暗招", Color("a98be0")], ["field", "領域", Color("8fd8a0")],
		["quest", "任務", Color("f3cf6a")]]
	for i in kinds.size():
		var k: String = kinds[i][0]
		var b := mk_button(start_layer, Rect2(22.0 + i * 55.0, 663, 52, 38), kinds[i][1], 15, _toggle_filter.bind(pick_types, k))
		style_button(b, kinds[i][2] if pick_types.is_empty() or pick_types.has(k) else Color("6f6888"))
		filter_btns[k] = b
	for i in 7:
		var b := mk_button(start_layer, Rect2(644.0 + i * 41.5, 663, 38, 38), ["0-1", "2", "3", "4", "5", "6", "7+"][i], 13 if i == 0 else 17, _toggle_filter.bind(pick_costs, i))
		style_button(b, COIN if pick_costs.is_empty() or pick_costs.has(i) else Color("6f6888"))
		b.tooltip_text = "只看費用 %s 的卡" % ["0～1", "2", "3", "4", "5", "6", "7 以上"][i]
		filter_btns[i] = b
	var fb := mk_button(start_layer, Rect2(862, 18, 196 if all else 118, 42), "搜尋卡名" if grid_find == "" else "找：" + grid_find, 16 if grid_find.length() <= 4 else 12, _ask_find)
	style_button(fb, Color("bfe3ff") if grid_find == "" else COIN)
	fb.tooltip_text = "打卡片名字裡的幾個字，共用卡和專用卡一起找"
	filter_btns["find"] = fb
	if all:
		return
	var cb := mk_button(start_layer, Rect2(984, 18, 74, 42), "清除\n%d 種" % n, 12, _clear_filter)
	style_button(cb, Color("ffb3a0"))
	cb.tooltip_text = "清除篩選和搜尋"
	filter_btns["clear"] = cb
	if n == 0:
		wrap_label(start_layer, Rect2(22, 300, 910, 80), "沒有符合的卡。\n換一個名字、費用或種類，或按上面的「清除」。", 20, CREAM)


func _ask_find() -> void:
	ask_text("搜尋卡名（打名字裡的幾個字；留空白＝全部）", grid_find, 12, _set_find)


func _set_find(text: String) -> void:
	grid_find = text.strip_edges()
	grid_page = 0
	refresh_screen.call_deferred()


func _toggle_filter(picked: Dictionary, k) -> void:
	ui_snd("ui_tab")
	if picked.has(k):
		picked.erase(k)
	else:
		picked[k] = true
	grid_page = 0
	refresh_screen.call_deferred()


func _clear_filter() -> void:
	pick_types.clear()
	pick_costs.clear()
	grid_find = ""
	grid_page = 0
	refresh_screen.call_deferred()


func _set_tab(tab: String) -> void:
	ui_snd("ui_tab")
	grid_tab = tab
	grid_page = 0
	refresh_screen.call_deferred()


func _grid_turn(d: int) -> void:
	ui_snd("ui_tab")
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


## 卡片格子（牌組編輯和圖鑑共用），圖鑑一頁三排。caption(id) 回傳 [說明文字, 文字顏色, 卡面亮度]，第四個可以給字級。
## 編牌組用大一號的卡片（rows、k、dx、dy 另外給）。
func draw_grid(ids: Array, origin: Vector2, cols: int, caption: Callable, on_click: Callable, rows: int = 3, k: float = GRID_K,
		dx: float = GRID_DX, dy: float = GRID_DY) -> void:
	var per := cols * rows
	var pages := maxi(1, ceili(ids.size() / float(per)))
	grid_page = clampi(grid_page, 0, pages - 1)
	var cs := CARD_SIZE * k
	for i in range(grid_page * per, mini(ids.size(), (grid_page + 1) * per)):
		var id: String = ids[i]
		var j := i - grid_page * per
		var pos := origin + Vector2((j % cols) * dx, floorf(j / float(cols)) * dy)
		var cell := plain(start_layer, Rect2(pos, Vector2(cs.x, cs.y + 26)), Control.MOUSE_FILTER_STOP)
		var cap: Array = caption.call(id)
		var card := make_card(id, k, NO_COLOR, card_fancy(id))
		cell.add_child(card)
		card.modulate = Color(cap[2], cap[2], cap[2])
		label(cell, Rect2(-8, cs.y + 3, cs.x + 16, 22), cap[0], int(cap[3]) if cap.size() > 3 else (15 if k > 1.0 else 13), cap[1], true)
		cell.mouse_entered.connect(_on_cell_hover.bind(id, cell))
		cell.mouse_exited.connect(hide_preview)
		cell.gui_input.connect(_on_cell_input.bind(id, cell, on_click))
	if pages > 1:
		var py := origin.y + rows * dy - 2
		var cx := origin.x + cols * dx / 2 - 9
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
	var cnt := {}
	var curve: Array = [0, 0, 0, 0, 0, 0, 0]   # 0～1、2、3、4、5、6、7 以上
	var cost_sum := 0
	var minions := 0
	var others := {}   # 領域、暗招、任務各有幾張
	for id in deck:
		cnt[id] = cnt.get(id, 0) + 1
		var cost: int = DB.CARDS[id].cost
		curve[clampi(cost - 1, 0, 6)] += 1
		cost_sum += cost
		if DB.CARDS[id].type == "minion":
			minions += 1
		elif DB.CARDS[id].type != "spell":
			var kind: String = DB.CARDS[id].type
			others[kind] = int(others.get(kind, 0)) + 1
	label(start_layer, Rect2(x0, 72, 322, 28), "牌組 %d／%d" % [deck.size(), DB.DECK_SIZE], 20, GREEN if full else PICK, true)
	# 銅板曲線：每個花費有幾張牌，一眼看出牌組偏快還是偏慢
	var top: int = maxi(1, int(curve.max()))
	for i in curve.size():
		var bx := x0 + 20.0 + i * 41.0
		var bh: float = 34.0 * int(curve[i]) / top
		panel(start_layer, Rect2(bx, 102, 34, 36), sb(Color(1, 1, 1, 0.06), NO_COLOR, 0, 4))
		if curve[i] > 0:
			panel(start_layer, Rect2(bx, 138.0 - maxf(4.0, bh), 34, maxf(4.0, bh)), sb(COIN, INK, 2, 4))
			label(start_layer, Rect2(bx, 102, 34, 18), str(curve[i]), 11, Color.WHITE, true).add_theme_constant_override("outline_size", 4)
		label(start_layer, Rect2(bx, 139, 34, 16), ["0-1", "2", "3", "4", "5", "6", "7+"][i], 11, Color("d8cfee"))
	if not deck.is_empty():
		label(start_layer, Rect2(x0, 155, 322, 16), "手下 %d　法術 %d%s　平均 %.1f 銅板" % [minions, deck.size() - minions - others.values().reduce(func(a, b): return a + b, 0),
			"".join([["secret", "暗招"], ["field", "領域"], ["quest", "任務"]].map(func(k: Array) -> String: return "　%s %d" % [k[1], others[k[0]]] if others.has(k[0]) else "")), float(cost_sum) / deck.size()], 11, CREAM)
	var ids: Array = cnt.keys()
	ids.sort_custom(func(a, b): return [DB.CARDS[a].cost, a] < [DB.CARDS[b].cost, b])
	deck_rows.clear()
	# 每一列都要夠高才點得準：種類多到一欄放不下（超過 10 種）就排成兩欄，不把列壓扁
	var cols := 1 if ids.size() <= DECK_COL_ROWS else 2
	var per := maxi(1, ceili(ids.size() / float(cols)))
	var rh := clampf(484.0 / per, 30.0, 60.0)
	var gap := 5.0
	var rw := (306.0 - (cols - 1) * 6.0) / cols
	var name_w := rw - 40.0 - 38.0
	for i in ids.size():
		var id: String = ids[i]
		var d: Dictionary = DB.CARDS[id]
		@warning_ignore("integer_division")
		var rect := Rect2(x0 + 8 + (i / per) * (rw + 6.0), 174.0 + (i % per) * rh, rw, rh - gap)
		var row := plain(start_layer, rect, Control.MOUSE_FILTER_STOP)
		var hh := rect.size.y
		panel(row, Rect2(0, 0, rw, hh), sb(Color(DB.CLS_COLOR[d.get("cls", "neutral")]), INK, 2, 8))
		panel(row, Rect2(0, 0, 10, hh), sb(Color(DB.RARITY[d.rar].color), INK, 2, 5))
		badge(row, Vector2(24, hh / 2), 12, str(d.cost), COIN, Color.WHITE, 16)
		# 名字太長就縮字，不擠到右邊的張數
		var nm: String = d.name
		var fs := clampi(floori(name_w / maxi(1, nm.length())), 10, 17 if cols == 1 else 15)
		label(row, Rect2(40, 0, name_w, hh), nm, fs, INK, true, HORIZONTAL_ALIGNMENT_LEFT).clip_text = true
		label(row, Rect2(rw - 40, 0, 34, hh), "×%d" % cnt[id], 15, INK, true, HORIZONTAL_ALIGNMENT_RIGHT)
		row.mouse_entered.connect(_on_cell_hover.bind(id, row))
		row.mouse_exited.connect(hide_preview)
		row.gui_input.connect(_on_cell_input.bind(id, row, deck_remove))
		deck_rows[id] = rect
	style_button(mk_button(start_layer, Rect2(x0 + 8, 664, 150, 40), "自動補滿", 16, deck_autofill), Color("9be38a"))
	style_button(mk_button(start_layer, Rect2(x0 + 164, 664, 150, 40), "清空", 16, deck_clear), Color("c9c2dd"))


func deck_add(id: String) -> void:
	var deck: Array = prof.decks[edit_hero]
	var have := owned(id)
	if not DB.usable(id, edit_hero):
		toast("這位攤販不能用這張卡。")
	elif have == 0:
		toast("還沒抽到這張卡，到「夜市服務處」試試手氣。")
	elif deck.count(id) >= DB.limit_of(id) and not DB.is_solo(id):
		toast("這張卡在牌組裡最多放 %d 張。" % DB.limit_of(id))
	elif DB.solo_full(deck, id):
		var kind: String = DB.CARDS[id].type
		toast("一副牌組只能帶一張%s卡，先拿掉【%s】。" % ["領域" if kind == "field" else "任務", DB.CARDS[DB.type_in(deck, kind)].name])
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
	for id in DB.pool("neutral", "", true) + DB.pool(edit_hero, "", true):
		for i in mini(owned(id), DB.limit_of(id)) - deck.count(id):
			cand.append([DB.rar_of(id) * 2.0 + (3.0 if DB.CARDS[id].has("cls") else 0.0) + randf() * 3.0, id])
	cand.sort_custom(func(a, b): return a[0] > b[0])
	for c in cand:
		if deck.size() >= DB.DECK_SIZE:
			break
		if not DB.solo_full(deck, c[1]):
			deck.append(c[1])
	save_profile()
	refresh_screen.call_deferred()


# ---- 夜市服務處：抽卡包、圖鑑 ----

func render_shop() -> void:
	screen_begin("shop", "夜市服務處", render_menu)
	page_guide("shop")
	var all: Array = DB.open_series()
	shop_series = clampi(shop_series, 0, all.size() - 1)
	var ser: Dictionary = all[shop_series]
	var ids: Array = DB.pack_pool(ser.id)
	var own_n: int = DB.pool("", ser.id).size()
	var extra_n: int = ids.size() - own_n          # 從基本包借來的普通卡
	var say: Array = shop_say if not shop_say.is_empty() else clerk_greeting()
	shop_say = []
	draw_clerk(say)
	draw_shelf(all)
	# 右下：選到的那一包（介紹、機率和收藏、抽卡）
	panel(start_layer, Rect2(456, 380, 796, 236), sb(Color(0, 0, 0, 0.4), Color(GOLD, 0.45), 2, 16))
	panel(start_layer, Rect2(966, 398, 2, 200), sb(Color(GOLD, 0.3)))
	var sname: String = ser.name
	if shop_rules:
		label(start_layer, Rect2(480, 390, 470, 32), "抽卡規則", 22, PICK, true, HORIZONTAL_ALIGNMENT_LEFT)
		wrap_label(start_layer, Rect2(480, 426, 470, 182),
			("每包會開出這個系列的卡，再加上「%s」的普通卡，至少一張稀有以上。" % DB.SERIES[0].name if extra_n > 0
				else "每包只會開出這個系列的卡，【共用】卡和【攤販專用】卡都在裡面，至少一張稀有以上。")
				+ "\n同一個稀有度裡，還沒收滿的卡會先出現；全部收滿後才會抽到重複的，並自動換成金幣（%d／%d／%d／%d／%d）和食物屑屑。\n系列裡沒有的稀有度，會改開最接近的。\n連續好幾包沒出傳說以上的卡會有保底。" % [
				DB.RARITY[0].dust, DB.RARITY[1].dust, DB.RARITY[2].dust, DB.RARITY[3].dust, DB.RARITY[4].dust],
			14, Color("e6def5"), HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_TOP)
	else:
		var info := "一包 %d 張・這個系列共 %d 種卡" % [PACK_SIZE, own_n]
		if extra_n > 0:
			info += "＋基本包的普通卡 %d 種" % extra_n
		label(start_layer, Rect2(480, 388, 470, 34), sname, 23, PICK, true, HORIZONTAL_ALIGNMENT_LEFT)
		label(start_layer, Rect2(480, 422, 470, 20), info, 13, GOLD, false, HORIZONTAL_ALIGNMENT_LEFT)
		wrap_label(start_layer, Rect2(480, 446, 470, 40), ser.desc, 14, CREAM, HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_TOP)
		# 五種稀有度：抽中機率和這一包收了幾種
		var got: Array = [0, 0, 0, 0, 0]
		var total: Array = [0, 0, 0, 0, 0]
		var have := 0
		for id in ids:
			var cr: int = DB.rar_of(id)
			total[cr] += 1
			if owned(id) > 0:
				got[cr] += 1
				have += 1
		for r in DB.RARITY.size():
			var cx := 480.0 + r * 94.0
			var rar: Dictionary = DB.RARITY[r]
			gem(start_layer, Vector2(cx + 47, 503), 7, r)
			label(start_layer, Rect2(cx, 514, 94, 22), rar.name, 14, Color(rar.color), true)
			label(start_layer, Rect2(cx, 536, 94, 20), "機率 %d%%" % rar.rate, 13, CREAM)
			label(start_layer, Rect2(cx, 556, 94, 20), "收 %d／%d" % [got[r], total[r]] if total[r] > 0 else "這包沒有", 13,
				GOLD if total[r] > 0 and got[r] >= total[r] else Color("d8cfee"))
		label(start_layer, Rect2(480, 582, 470, 24), ("這包開得出的卡：已收 %d／%d 種" if extra_n > 0 else "這個系列：已收 %d／%d 種") % [have, ids.size()],
			14, CREAM, true, HORIZONTAL_ALIGNMENT_LEFT)
	var tk := int(prof.tickets)
	var b := mk_button(start_layer, Rect2(984, 398, 250, 72), ("用卡包券抽一包\n還有 %d 張券" % tk) if tk > 0 else "抽一包　%d 金幣" % PACK_COST, 19 if tk > 0 else 23, buy_pack)
	if tk > 0:
		style_button(b, Color("9be38a"))
	b.disabled = tk <= 0 and prof.coins < PACK_COST
	if b.disabled:
		label(start_layer, Rect2(972, 474, 274, 22), "金幣不夠，先去打幾場對戰再來。", 13, Color("ff8a8a"), true)
		# 按不下去的按鈕上面蓋一塊看不見的：點了大嘴鳥會跟你說還差多少
		hit_area(start_layer, Rect2(984, 398, 250, 72), func() -> void:
			snd("ui_error", 0.8)
			clerk_say("sorry", "金幣還差 %s 個…打幾場對戰、領個簽到就有了，我在這裡等你！" % money(PACK_COST - int(prof.coins))))
	wrap_label(start_layer, Rect2(984, 498, 250, 40), pity_text(), 13, Color("d8cfee"))
	style_button(mk_button(start_layer, Rect2(1024, 548, 170, 46), "回卡包介紹" if shop_rules else "抽卡規則", 17, _shop_rules), Color("c9c2dd"))


## 一塊看不見、可以點的區域（蓋在畫好的東西上面）。
func hit_area(parent: Node, rect: Rect2, cb: Callable) -> Button:
	var h := Button.new()
	for key in ["normal", "hover", "pressed", "disabled", "focus"]:
		h.add_theme_stylebox_override(key, StyleBoxEmpty.new())
	h.focus_mode = Control.FOCUS_NONE
	h.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	h.pressed.connect(cb)
	parent.add_child(h)
	h.position = rect.position
	h.size = rect.size
	return h


## 右上：卡包貨架。所有開放的系列排成一排，點一包就選它；一排放不下（超過 SHELF_PER_PAGE 包）就分頁。
func draw_shelf(all: Array) -> void:
	var box := Rect2(456, 84, 796, 286)
	panel(start_layer, box, sb(Color(0, 0, 0, 0.4), Color(GOLD, 0.45), 2, 16))
	label(start_layer, Rect2(480, 92, 90, 26), "卡包貨架", 17, CREAM, true, HORIZONTAL_ALIGNMENT_LEFT)
	label(start_layer, Rect2(562, 92, 300, 26), "點一包，看它的介紹", 14, Color("d8cfee"), false, HORIZONTAL_ALIGNMENT_LEFT)
	var pages: int = (all.size() + SHELF_PER_PAGE - 1) / SHELF_PER_PAGE
	var page: int = shop_series / SHELF_PER_PAGE
	if pages > 1:
		label(start_layer, Rect2(1000, 92, 228, 26), "第 %d／%d 排" % [page + 1, pages], 14, GOLD, true, HORIZONTAL_ALIGNMENT_RIGHT)
		style_button(mk_button(start_layer, Rect2(464, 188, 40, 68), "◀", 20, _shop_page.bind(-1)), Color("c9c2dd"))
		style_button(mk_button(start_layer, Rect2(1204, 188, 40, 68), "▶", 20, _shop_page.bind(1)), Color("c9c2dd"))
	# 層板
	panel(start_layer, Rect2(514 if pages > 1 else 474, 312, 680 if pages > 1 else 760, 14), sb(Color("905a34"), INK, 3, 5, Color(0, 0, 0, 0.4), 4))
	var first := page * SHELF_PER_PAGE
	var n: int = mini(SHELF_PER_PAGE, all.size() - first)
	var slot := 136.0 if n >= SHELF_PER_PAGE else 150.0
	var x0 := box.position.x + (box.size.x - n * slot) / 2
	shelf_packs.clear()
	for j in n:
		var i := first + j
		var s: Dictionary = all[i]
		var on := i == shop_series
		var px := x0 + j * slot + (slot - PACK_ART.x * 2) / 2
		var py := 122.0 if on else 132.0      # 選到的那一包被拿起來一點
		if on:
			var glow := panel(start_layer, Rect2(px + 16, py + 24, 96, 132), sb(Color(MONEY, 0.5), NO_COLOR, 0, 30, Color(MONEY, 0.5), 28))
			glow.modulate.a = 0.6
		var pk := pack_node(start_layer, Vector2(px, py), s, 2)
		shelf_packs.append(pk)
		if not on:
			pk.modulate = Color(0.74, 0.74, 0.84)
		elif speed > 0.0:
			var ft := pk.create_tween().set_loops()
			ft.tween_property(pk, "position:y", py - 5.0, 1.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			ft.tween_property(pk, "position:y", py, 1.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		var pool: Array = DB.pack_pool(s.id)
		var have := 0
		for id in pool:
			if owned(id) > 0:
				have += 1
		var full := have >= pool.size()
		label(start_layer, Rect2(x0 + j * slot, 334, slot, 24), "已收滿" if full else "收藏 %d／%d" % [have, pool.size()], 14,
			PICK if on else (GOLD if full else Color("d8cfee")), on)
		var hit := hit_area(start_layer, Rect2(x0 + j * slot, 118, slot, 244), _shop_pick.bind(i))
		if not on:
			hit.mouse_entered.connect(func() -> void:
				if is_instance_valid(pk):
					pk.modulate = Color.WHITE
					pk.scale = Vector2(1.05, 1.05)
					snd("card_hover", 0.5, 1.3))
			hit.mouse_exited.connect(func() -> void:
				if is_instance_valid(pk):
					pk.modulate = Color(0.74, 0.74, 0.84)
					pk.scale = Vector2.ONE)


## 左邊：服務台和大嘴鳥。say 是 [心情, 台詞]。
## 大嘴鳥是 64x80 的像素圖放大 4 倍（art/clerk，由 tools/gen_clerk.py 畫），下半身被櫃台擋住；對話框在牠頭上。
func draw_clerk(say: Array) -> void:
	# 攤位的後牆和一串小燈泡
	panel(start_layer, Rect2(36, 188, 392, 262), sb(Color("f2cf8f"), INK, 3, 18, Color("ffd98a", 0.35), 14))
	for stripe in 6:
		panel(start_layer, Rect2(63 + stripe * 62, 191, 28, 256), sb(Color("f8dca6")))
	var bulbs := ["f4705c", "f8c832", "7ce2d2", "ffb4cc"]
	for i in 9:
		var bx := 60.0 + i * 43.0
		var by := 204.0 - (4.0 - absf(i - 4.0)) * 1.5
		var bulb := panel(start_layer, Rect2(bx - 5, by - 5, 10, 10), sb(Color(bulbs[i % bulbs.size()]), INK, 2, 5, Color(bulbs[i % bulbs.size()], 0.7), 6))
		bulb.modulate.a = 1.0 if i % 3 != 1 else 0.6
	var at := AtlasTexture.new()
	at.filter_clip = true
	var tr := TextureRect.new()
	tr.texture = at
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	start_layer.add_child(tr)
	tr.position = Vector2(104, 188)
	tr.size = CLERK_ART * CLERK_K
	tr.pivot_offset = Vector2(tr.size.x / 2, tr.size.y)
	# 櫃台：檯面和正面，正面放看收藏、換獎勵的兩個按鈕
	panel(start_layer, Rect2(30, 452, 404, 164), sb(Color("6a3e26"), INK, 3, 10, Color(0, 0, 0, 0.4), 6))
	panel(start_layer, Rect2(22, 438, 420, 22), sb(Color("c68c56"), INK, 3, 8))
	label(start_layer, Rect2(30, 464, 404, 24), "看收藏、換獎勵，都在這裡", 14, Color("f8d48e"), true)
	style_button(mk_button(start_layer, Rect2(46, 496, 182, 58), "卡片圖鑑", 21, open_album.bind("shop")), Color("ffb3d1"))
	style_button(mk_button(start_layer, Rect2(236, 496, 182, 58), "屑屑兌換所", 21, open_crumbs), CRUMB)
	label(start_layer, Rect2(30, 570, 404, 28), "你開過 %d 包卡包・抽到 %d 張傳說以上" % [int(prof.stats.packs), int(prof.stats.legends)], 14, Color("e8c9a0"))
	# 對話框
	var tail := panel(start_layer, Rect2(196, 160, 22, 22), sb(CREAM, INK, 3, 3))
	tail.pivot_offset = Vector2(11, 11)
	tail.rotation = PI / 4
	var bubble := panel(start_layer, Rect2(40, 84, 384, 90), sb(CREAM, INK, 3, 18))
	panel(start_layer, Rect2(198, 169, 18, 5), sb(CREAM))
	panel(start_layer, Rect2(56, 72, 96, 26), sb(Color("f272a2"), INK, 3, 13))
	label(start_layer, Rect2(56, 72, 96, 26), "大嘴鳥", 14, Color.WHITE, true)
	var bl := wrap_label(start_layer, Rect2(60, 98, 344, 72), "", 16, INK, HORIZONTAL_ALIGNMENT_LEFT)
	clerk = {tr = tr, at = at, mood = "idle", t0 = anim_tick, label = bl, bubble = bubble, tw = null}
	hit_area(start_layer, Rect2(120, 204, 232, 234), clerk_poke)
	clerk_say(str(say[0]), str(say[1]), false)


## 大嘴鳥換一個心情、說一句話。心情播完會自己回到待機（clerk_frame）。
func clerk_say(mood: String, text: String, pop: bool = true) -> void:
	if clerk.is_empty() or not is_instance_valid(clerk.get("tr")):
		return
	clerk.mood = mood if CLERK_MOODS.has(mood) and art_tex("clerk/" + mood) != null else "idle"
	clerk.t0 = anim_tick
	clerk.at.atlas = art_tex("clerk/" + str(clerk.mood))
	clerk_frame()
	var l: Label = clerk.label
	l.add_theme_font_size_override("font_size", 16 if text.length() <= 60 else 14)
	l.text = text
	if clerk.tw != null and clerk.tw.is_valid():
		clerk.tw.kill()
	clerk.tw = null
	l.visible_ratio = 1.0
	if speed > 0.0 and not sim:
		# 字一個一個冒出來，大嘴鳥彈一下
		l.visible_ratio = 0.0
		var tw := l.create_tween()
		tw.tween_property(l, "visible_ratio", 1.0, clampf(text.length() * 0.028, 0.25, 1.1))
		clerk.tw = tw
		if pop:
			var tr: TextureRect = clerk.tr
			tr.scale = Vector2(1.05, 0.95)
			tr.create_tween().tween_property(tr, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## 大嘴鳥的動畫換到現在該播的那一格（_process 每 1/8 秒叫一次）。
func clerk_frame() -> void:
	if clerk.is_empty() or not is_instance_valid(clerk.get("tr")):
		return
	var info: Array = CLERK_MOODS.get(clerk.mood, CLERK_MOODS.idle)
	var f: int = maxi(anim_tick - int(clerk.t0), 0)
	if int(info[1]) > 0 and f >= int(info[0]) * int(info[1]):
		clerk.mood = "idle"
		clerk.t0 = anim_tick
		clerk.at.atlas = art_tex("clerk/idle")
		info = CLERK_MOODS.idle
		f = 0
	f %= int(info[0])
	clerk.at.region = Rect2((f % ANIM_COLS) * CLERK_ART.x, (f / ANIM_COLS) * CLERK_ART.y, CLERK_ART.x, CLERK_ART.y)


## 走進服務處時大嘴鳥說的話：金幣不夠、快到保底，不然就打招呼。
func clerk_greeting() -> Array:
	if int(prof.tickets) > 0:
		return ["wow", "你有 %d 張卡包券耶！是打戰役拿到的吧？挑一包喜歡的，用券抽不用花金幣～" % int(prof.tickets)]
	if int(prof.coins) < PACK_COST:
		return ["sorry", "啊…金幣還差 %s 個才夠抽一包。去打幾場對戰、領個簽到再回來，我等你！" % money(PACK_COST - int(prof.coins))]
	var left: int = maxi(1, META.PITY_PACKS - int(prof.pity))
	if left <= 3:
		return ["point", "偷偷跟你說…再 %d 包以內，一定會出傳說以上的卡喔！" % left]
	return ["hello", CLERK_HELLO.pick_random()]


## 選了一包卡包：大嘴鳥介紹它（收了幾種、還差幾種）。
func clerk_intro(ser: Dictionary) -> Array:
	var pool: Array = DB.pack_pool(ser.id)
	var have := 0
	for id in pool:
		if owned(id) > 0:
			have += 1
	if have >= pool.size():
		return ["wow", "「%s」你全部收滿了耶，太強了吧！再抽只會換到金幣和屑屑喔。" % ser.name]
	if have == 0:
		return ["point", "「%s」你還沒開過呢！%d 種卡都是新的，第一包最有驚喜～" % [ser.name, pool.size()]]
	return ["point", "「%s」有 %d 種卡，你收了 %d 種，再 %d 種就收滿囉！" % [ser.name, pool.size(), have, pool.size() - have]]


## 點大嘴鳥：前幾下有固定的反應，之後輪流講小提醒。
func clerk_poke() -> void:
	snd("card_hover", 0.7, 1.5)
	var k := shop_pokes % (3 + CLERK_TIPS.size())
	shop_pokes += 1
	match k:
		0:
			clerk_say("happy", "嘿嘿，找我嗎？想知道什麼儘管問！")
		1:
			clerk_say("talk", "卡包的事問我就對了！再點我一下，我跟你說小撇步。")
		2:
			clerk_say("shy", "嘎…不、不要一直戳我的羽毛啦～會癢耶！")
		_:
			clerk_say("point" if k % 2 == 1 else "talk", CLERK_TIPS[k - 3])


## 開完卡包按「回服務處」：大嘴鳥看你抽到什麼。
func shop_return() -> void:
	var best := -1
	var top := ""
	var fresh := 0
	var dust := 0
	for e in last_pack:
		if int(e.rar) > best:
			best = int(e.rar)
			top = str(e.id)
		fresh += 1 if e.new else 0
		dust += int(e.dust)
	if best >= 3 and DB.CARDS.has(top):
		shop_say = ["wow", "嘎啊啊！是%s「%s」！今天手氣也太旺了吧！" % [DB.RARITY[best].name, DB.CARDS[top].name]]
	elif fresh > 0:
		shop_say = ["happy", "抽到 %d 種新卡！記得去「夜市備攤」把它們放進牌組喔～" % fresh]
	elif dust > 0:
		shop_say = ["sorry", "這包都是你有的卡…不過換回了 %d 金幣，下一包一定更好！" % dust]
	elif best >= 0:
		shop_say = ["happy", "卡又變多了！牌組可以排得更厲害囉～"]
	render_shop()


func _shop_pick(i: int) -> void:
	var all: Array = DB.open_series()
	if i < 0 or i >= all.size():
		return
	snd("ui_click")
	shop_series = i
	shop_rules = false
	shop_say = clerk_intro(all[i])
	refresh_screen.call_deferred()


func _shop_page(d: int) -> void:
	var all: Array = DB.open_series()
	var pages: int = (all.size() + SHELF_PER_PAGE - 1) / SHELF_PER_PAGE
	_shop_pick(mini(posmod(shop_series / SHELF_PER_PAGE + d, pages) * SHELF_PER_PAGE, all.size() - 1))


func _shop_rules() -> void:
	shop_rules = not shop_rules
	shop_say = ["point", "規則都寫在右邊囉！簡單說：沒收滿的卡會先出現，重複的會換成金幣和屑屑。"] if shop_rules else ["talk", "看好了嗎？挑一包喜歡的吧！"]
	refresh_screen.call_deferred()


func buy_pack() -> void:
	var all: Array = DB.open_series()
	var r := open_pack(all[clampi(shop_series, 0, all.size() - 1)].id)
	if r.is_empty():
		toast("金幣不夠，先去打幾場對戰再來。")
		return
	snd("buy")
	render_pack(r)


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
	var ids: Array = DB.pool(grid_tab, "", true)
	draw_grid(ids, Vector2(64, 76), 9, _album_pack_caption if album_packs else _album_caption, _album_goto_pack if album_packs else Callable())
	var have: int = ids.filter(func(id: String) -> bool: return owned(id) > 0).size()
	var kind: String = "共用卡：所有攤販都能用" if grid_tab == "neutral" else "%s專用卡" % DB.HEROES[grid_tab].name
	label(start_layer, Rect2(64, 664, 380, 38), "%s　已收集 %d／%d 種" % [kind, have, ids.size()], 16, CREAM, true, HORIZONTAL_ALIGNMENT_LEFT)
	label(start_layer, Rect2(816, 664, 196, 38), "點卡片去服務處看那一包" if album_packs else "移上去（手機按住）可放大", 12, PICK if album_packs else Color("d8cfee"), album_packs,
		HORIZONTAL_ALIGNMENT_RIGHT)
	style_button(mk_button(start_layer, Rect2(1022, 664, 196, 38), "改看擁有幾張" if album_packs else "看哪一包抽得到", 15, _album_toggle),
		Color("c9c2dd") if album_packs else Color("ffb3d1"))


func _album_toggle() -> void:
	ui_snd("ui_tab")
	album_packs = not album_packs
	refresh_screen.call_deferred()


## 這張卡在哪些卡包抽得到（只看服務處有上架的系列；卡片自己的系列排最前面）。
func card_packs(id: String) -> Array:
	var out: Array = DB.open_series().filter(func(s: Dictionary) -> bool: return DB.pack_pool(s.id).has(id))
	var own: String = DB.CARDS[id].get("series", "base")
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.id == own and b.id != own)
	return out


## 圖鑑切到「看哪一包抽得到」時，卡片下面寫卡包的名字（用系列的顏色）。
func _album_pack_caption(id: String) -> Array:
	var dim := 1.0 if owned(id) > 0 else 0.38
	var packs := card_packs(id)
	if DB.only_of(id) != "":
		return ["戰役限定", Color("8fd8c8"), dim, 13]
	if packs.is_empty():
		return ["目前抽不到", Color("8a8296"), dim, 13]
	var text: String = packs[0].name
	if packs.size() > 1:
		text += " 等%d包" % packs.size()
	var n := text.length()
	return [text, Color(packs[0].color).lerp(Color.WHITE, 0.5), dim, 13 if n <= 9 else (12 if n <= 10 else (11 if n <= 11 else 10))]


## 圖鑑切到「看哪一包抽得到」時點卡片：直接去服務處，貨架上選好那一包。
func _album_goto_pack(id: String) -> void:
	var packs := card_packs(id)
	if DB.only_of(id) != "":
		toast("【%s】是明星夜市戰役的限定卡：到特殊模式對戰打「%s篇」拿。" % [DB.CARDS[id].name, STORY.WARS[DB.only_of(id)].place])
		return
	if packs.is_empty():
		toast("這張卡目前沒有卡包抽得到。")
		return
	var all: Array = DB.open_series()
	for i in all.size():
		if all[i].id == packs[0].id:
			shop_series = i
	shop_rules = false
	var have := owned(id)
	shop_say = ["point", "想要「%s」嗎？它在「%s」裡，%s" % [DB.CARDS[id].name, packs[0].name,
		"抽抽看吧！" if have == 0 else "你已經有 %d 張囉！" % have]]
	hide_preview()
	render_shop()


func _on_quit_pressed() -> void:
	var now := Time.get_ticks_msec()
	if quit_armed_ms > 0 and now - quit_armed_ms < 3000:
		quit_armed_ms = 0
		quit_btn.text = "離開"
		show_start()
		return
	quit_armed_ms = now
	# 再按一次才真的離開，避免誤觸
	var costly: bool = not G.is_empty() and G.over == "" and ((net_mode != "" and stake_paid > 0)
		or (net_mode == "" and str(G.get("mode", "")) in ["cut", "wheel"] and G.phase == "play"))
	quit_btn.text = "離開算輸？" if costly else "確定離開？"


# ============================================================ 帳號與雲端存檔（跟 Supabase 講話的部分在 cloud.gd）
# 訪客：進度只存在這台裝置。登入之後：每次存檔過幾秒自動傳上雲端；開遊戲時先看雲端有沒有比較新的。
# 兩邊都改過（別台裝置也玩過）的時候不自己決定，跳出視窗讓玩家挑一份。

## 這次執行要不要用帳號功能（測試模式不用；還沒填 Supabase 的網址和金鑰時也不用）。
func account_ready() -> bool:
	return acct_on and cloud != null and cloud.enabled()


func cloud_on() -> bool:
	return account_ready() and cloud.signed_in()


## 開遊戲要不要先看到登入畫面：還沒登入、也還沒按過「先不登入」。
func account_gate() -> bool:
	return account_ready() and not cloud.signed_in() and not cloud.skip and G.is_empty() and tut.is_empty()


## 這份進度還是全新的（沒打過、沒開過包、金幣沒動過）：被雲端的蓋掉也沒差。
func prof_fresh() -> bool:
	return int(prof.stats.games) == 0 and int(prof.stats.packs) == 0 and int(prof.coins) == START_COINS


## 一份存檔的大概內容（給玩家挑「用哪一份」的時候看）。
func prof_brief(d: Dictionary) -> Array:
	var kinds := 0
	if d.get("cards") is Dictionary:
		for id in d.cards:
			if _num(d.cards[id]) > 0 and DB.CARDS.has(id):
				kinds += 1
	var st: Dictionary = d.stats if d.get("stats") is Dictionary else {}
	var war := 0
	if d.get("story") is Dictionary and d.story.get("done") is Dictionary:
		for k in d.story.done:
			war += _num(d.story.done[k])
	return ["金幣 %s" % money(_num(d.get("coins"))), "卡片 %d 種" % kinds, "打過 %d 場，贏 %d 場" % [_num(st.get("games")), _num(st.get("wins"))],
		"戰役和外傳過了 %d 關" % war]


func cloud_status_text() -> String:
	if not cloud_on():
		return "訪客：進度只存在這台裝置"
	if cloud_busy:
		return "正在跟雲端對資料…"
	if not cloud_wait.is_empty():
		return "雲端有另一份進度，回主畫面挑要用哪一份"
	if cloud_state == "offline":
		return "連不上雲端：進度先存在這台裝置，等一下會再試"
	if cloud.dirty:
		return "有進度還沒傳上雲端，幾秒後會自動上傳"
	return "進度已經存到雲端"


## 存檔之後：記下「有東西還沒上傳」，排幾秒後傳一次（連續存很多次也只傳一次）。
func cloud_touch() -> void:
	if not cloud_on():
		return
	cloud.mark_dirty()
	if cloud_push_at == 0:
		cloud_push_at = Time.get_ticks_msec() + CLOUD_PUSH_MS


## 登入過期（太久沒開，或憑證失效）：變回訪客，請玩家再登入一次。進度留在這台裝置。
func cloud_lost_check(was_on: bool) -> void:
	if was_on and account_ready() and not cloud.signed_in():
		cloud_state = ""
		cloud_wait = {}
		menu_note = "帳號的登入過期了，進度先存在這台裝置。請再登入一次。"
		if screen == "account":
			render_account(acct_gate)
		elif screen == "menu" and G.is_empty() and tut.is_empty():
			render_menu()


func cloud_push() -> void:
	cloud_push_at = 0
	if not cloud_on() or cloud_busy or not cloud_wait.is_empty():
		return
	if int(cloud.rev) < 0 or (cloud_state == "offline" and not cloud.dirty):   # 還沒跟雲端對過，或上次沒對成功：先對一次
		await cloud_sync()
		return
	cloud_busy = true
	var r: Dictionary = await cloud.push(prof)
	cloud_busy = false
	if r.ok:
		cloud_state = "ok"
		if cloud.dirty:   # 上傳的時候又存了一次
			cloud_touch()
	elif r.conflict:
		await cloud_sync()
	else:
		cloud_state = "offline"
		cloud_push_at = (Time.get_ticks_msec() + CLOUD_RETRY_MS) if cloud.signed_in() else 0
		cloud_lost_check(true)
	if screen == "account":
		render_account(acct_gate)


## 跟雲端對一次：雲端沒有存檔就把這台裝置的傳上去；雲端比較新就拿下來（兩邊都改過就問玩家）。
func cloud_sync() -> void:
	if not cloud_on() or cloud_busy:
		return
	cloud_busy = true
	cloud_state = "syncing"
	var r: Dictionary = await cloud.pull()
	cloud_busy = false
	if not r.ok:
		cloud_state = "offline"
		if cloud.signed_in():   # 等一下自己再試一次（不用等到下一次存檔）
			cloud_push_at = Time.get_ticks_msec() + CLOUD_RETRY_MS
		cloud_lost_check(true)
		return
	if not r.found:   # 新帳號：這台裝置的進度帶進帳號
		cloud.rev = 0
		cloud.dirty = true
		await cloud_push()
		return
	if int(r.rev) == int(cloud.rev):   # 雲端就是這台裝置上次看到的那一版
		cloud_state = "ok"
		if cloud.dirty:
			await cloud_push()
		return
	if cloud.sent != "" and int(r.rev) == int(cloud.sent_rev) and CLOUD.digest(r.data) == cloud.sent:
		# 雲端這一版就是這台裝置上次傳的：其實傳成功了，只是沒收到回音。接著往下走，不用問玩家
		cloud.rev = int(r.rev)
		cloud.dirty = CLOUD.digest(prof) != cloud.sent
		cloud.save_session()
		cloud_state = "ok"
		if cloud.dirty:
			await cloud_push()
		return
	if CLOUD.digest(r.data) == CLOUD.digest(prof):   # 兩邊內容一模一樣：沒有什麼好挑的
		cloud.rev = int(r.rev)
		cloud.dirty = false
		cloud.save_session()
		cloud_state = "ok"
		return
	cloud_wait = {data = r.data, rev = int(r.rev)}
	cloud_state = "ok"
	cloud_settle()


## 雲端有這台裝置沒看過的進度：這台裝置沒有改過就直接用雲端的；有改過就讓玩家挑。對戰中先不動，回主畫面再處理。
func cloud_settle() -> void:
	if cloud_wait.is_empty() or cloud_asking() or not G.is_empty() or not tut.is_empty() or not (screen in ["menu", "account"]):
		return
	if not cloud_on():
		cloud_wait = {}
		return
	if prof_fresh() or (int(cloud.rev) >= 0 and not cloud.dirty):
		cloud_take()
		return
	var veil := plain(start_layer, Rect2(0, 0, W, H), Control.MOUSE_FILTER_STOP)
	cloud_ask = veil
	panel(veil, Rect2(0, 0, W, H), sb(Color(0, 0, 0, 0.72)))
	panel(veil, Rect2(190, 96, 900, 528), sb(Color("241a3d"), GOLD, 3, 20, Color(0, 0, 0, 0.6), 16))
	label(veil, Rect2(190, 110, 900, 46), "要用哪一份進度？", 32, PICK, true)
	wrap_label(veil, Rect2(240, 160, 800, 50), "帳號「%s」在雲端的進度，跟這台裝置上的不一樣。挑一份留下來，另一份會被蓋掉。" % cloud.acct, 16, CREAM)
	var sides := [["雲端的進度", prof_brief(cloud_wait.data), Color("7bd0ff"), "用雲端的", cloud_take],
		["這台裝置的進度", prof_brief(prof), Color("9be38a"), "用這台裝置的", cloud_keep_local]]
	for i in sides.size():
		var x := 240.0 + i * 410.0
		panel(veil, Rect2(x, 224, 390, 300), sb(Color(0.07, 0.05, 0.14, 0.9), Color(sides[i][2], 0.7), 2, 16))
		label(veil, Rect2(x, 236, 390, 36), sides[i][0], 24, sides[i][2], true)
		for j in sides[i][1].size():
			label(veil, Rect2(x, 284.0 + j * 34.0, 390, 30), sides[i][1][j], 18, CREAM)
		style_button(mk_button(veil, Rect2(x + 55, 446, 280, 60), sides[i][3], 24, sides[i][4]), sides[i][2])
	label(veil, Rect2(190, 540, 900, 26), "通常選雲端的：那是你在別台裝置上最後玩到的地方。", 15, Color("d8cfee"))
	label(veil, Rect2(190, 568, 900, 24), "選了雲端的，這台裝置原本的進度會另外留一份備份檔。", 13, Color("b8b0c8"))


func cloud_asking() -> bool:
	return cloud_ask != null and is_instance_valid(cloud_ask) and cloud_ask.is_inside_tree()


## 開遊戲時已經是登入狀態：先跟雲端對一次，對完才讓玩家開始（主畫面上蓋著「正在讀雲端的進度」）。
func cloud_boot_sync() -> void:
	await cloud_sync()
	cloud_boot = false
	account_wait_hide()
	if screen == "menu" and G.is_empty() and not cloud_asking():
		render_menu()


func cloud_ask_close() -> void:
	if cloud_ask != null and is_instance_valid(cloud_ask):
		cloud_ask.queue_free()
	cloud_ask = null


## 用雲端的進度：換掉這台裝置的（原本的另存一份備份）。
func cloud_take() -> void:
	cloud_ask_close()
	if cloud_wait.is_empty():
		return
	if save_enabled and FileAccess.file_exists(SAVE_PATH) and not prof_fresh():
		DirAccess.copy_absolute(SAVE_PATH, SAVE_BACKUP_PATH)
	apply_profile(cloud_wait.data)
	cloud.rev = int(cloud_wait.rev)
	cloud.dirty = false
	cloud.save_session()
	cloud_wait = {}
	cloud_push_at = 0
	save_local()
	apply_options()
	check_achs(true)
	menu_note = "接上帳號「%s」在雲端的進度了。" % cloud.acct
	render_menu()


## 用這台裝置的進度：蓋掉雲端的。
func cloud_keep_local() -> void:
	cloud_ask_close()
	if cloud_wait.is_empty():
		return
	cloud.rev = int(cloud_wait.rev)
	cloud.dirty = true
	cloud.save_session()
	cloud_wait = {}
	menu_note = "留下這台裝置的進度，正在傳上雲端。"
	render_menu()
	cloud_push()


# ---- 帳號畫面

func open_account() -> void:
	acct_note = ""
	render_account()


## 帳號畫面。gate：開遊戲時先出現的那一次（多一個「先不登入」，沒有返回鍵）。
func render_account(gate: bool = false) -> void:
	acct_gate = gate
	var signed: bool = cloud.signed_in()
	screen_begin("account", "帳號", Callable() if (gate and not signed) else render_menu)
	panel(start_layer, Rect2(340, 100, 600, 536), sb(Color(0.07, 0.05, 0.14, 0.9), Color(GOLD, 0.45), 2, 18))
	if not signed:
		label(start_layer, Rect2(340, 116, 600, 44), "登入之後，進度跟著帳號走", 28, PICK, true)
		wrap_label(start_layer, Rect2(390, 164, 500, 82),
			"金幣、卡片、牌組和各種紀錄都會存到雲端。換電腦、換手機，登入同一個帳號就能接著玩。這台裝置上現在的進度，註冊的時候會一起帶進帳號。", 16, CREAM)
		if acct_note != "":
			label(start_layer, Rect2(340, 252, 600, 28), acct_note, 16, acct_note_c, true)
		style_button(mk_button(start_layer, Rect2(440, 288, 400, 66), "登入", 28, account_form.bind("login", "", "")), Color("9be38a"))
		style_button(mk_button(start_layer, Rect2(440, 366, 400, 66), "註冊新帳號", 28, account_form.bind("signup", "", "")), Color("7bd0ff"))
		if gate:
			style_button(mk_button(start_layer, Rect2(440, 444, 400, 58), "先不登入，用訪客玩", 22, account_skip), Color("c9c2dd"))
		wrap_label(start_layer, Rect2(390, 514, 500, 110),
			"帳號用英文、數字和底線，%d～%d 個字；密碼至少 %d 個字。不用填信箱。\n忘記密碼沒辦法自己找回，請記好。\n訪客的進度只存在這台裝置，之後隨時可以從主畫面左上角註冊。" % [CLOUD.NAME_MIN, CLOUD.NAME_MAX, CLOUD.PASS_MIN],
			14, Color("d8cfee"))
		return
	label(start_layer, Rect2(340, 118, 600, 28), "登入中的帳號", 16, Color("d8cfee"), true)
	label(start_layer, Rect2(340, 148, 600, 54), cloud.acct, 40, Color.WHITE, true)
	var bad: bool = cloud_state == "offline" or not cloud_wait.is_empty()
	label(start_layer, Rect2(340, 206, 600, 28), cloud_status_text() + ("（代碼 %s）" % cloud.last_err if (cloud_state == "offline" and cloud.last_err != "") else ""),
		17, Color("ff8a8a") if bad else GREEN, true)
	if acct_note != "":
		label(start_layer, Rect2(340, 240, 600, 28), acct_note, 16, acct_note_c, true)
	style_button(mk_button(start_layer, Rect2(440, 280, 400, 60), "馬上同步一次", 24, account_sync_now), Color("7bd0ff"))
	style_button(mk_button(start_layer, Rect2(440, 352, 400, 60), "換密碼", 24, account_form.bind("pass", "", "")), Color("ffe9a8"))
	style_button(mk_button(start_layer, Rect2(440, 424, 400, 60), "登出", 24, account_logout), Color("c9c2dd"))
	var del_now: bool = Time.get_ticks_msec() < acct_del_ms
	style_button(mk_button(start_layer, Rect2(440, 496, 400, 52), "再按一次：永久刪除帳號和雲端進度" if del_now else "刪除帳號", 17, account_delete), Color("ff8a8a"))
	wrap_label(start_layer, Rect2(390, 556, 500, 72),
		"登出後這台裝置會留著目前的進度，用訪客身分繼續玩。\n刪除帳號會把雲端的進度一起刪掉，沒辦法復原；這台裝置上的進度不會動。", 14, Color("d8cfee"))
	if BUILD != "dev":
		label(start_layer, Rect2(340, 640, 600, 22), "遊戲版本 " + BUILD, 13, Color("b8b0c8"))


func account_say(text: String, good: bool = false) -> void:
	acct_note = text
	acct_note_c = GREEN if good else Color("ff8a8a")


## 「先不登入」：記起來，之後開遊戲不再問（主畫面左上角隨時可以登入）。
func account_skip() -> void:
	cloud.skip = true
	cloud.save_session()
	render_menu()


func account_wait_show(text: String) -> void:
	account_wait_hide()
	acct_veil = plain(start_layer, Rect2(0, 0, W, H), Control.MOUSE_FILTER_STOP)
	panel(acct_veil, Rect2(0, 0, W, H), sb(Color(0, 0, 0, 0.6)))
	panel(acct_veil, Rect2(440, 310, 400, 100), sb(Color("2a1840"), GOLD, 3, 18))
	label(acct_veil, Rect2(440, 310, 400, 100), text, 24, PICK, true)


func account_wait_hide() -> void:
	if acct_veil != null and is_instance_valid(acct_veil):
		acct_veil.queue_free()
	acct_veil = null


## 打帳號和密碼的小視窗。mode：login 登入、signup 註冊、pass 換密碼。
## 網頁版用瀏覽器自己的輸入框（手機才叫得出鍵盤，密碼管理員也認得）；電腦版用遊戲裡的輸入框。
func account_form(mode: String, nm: String, err: String) -> void:
	var title: String = {"login": "登入", "signup": "註冊新帳號", "pass": "換密碼"}[mode]
	var rows: Array = []   # [欄位名稱, 是不是密碼, 提示]
	if mode != "pass":
		rows.append(["帳號", false, "英文、數字、底線，%d～%d 個字" % [CLOUD.NAME_MIN, CLOUD.NAME_MAX]])
	rows.append(["新密碼" if mode == "pass" else "密碼", true, "至少 %d 個字" % CLOUD.PASS_MIN])
	if mode != "login":
		rows.append(["再打一次", true, "跟上面一樣的密碼"])
	if OS.has_feature("web"):
		account_form_web(mode, title, rows, nm, err)
		return
	account_form_close()
	var veil := plain(start_layer, Rect2(0, 0, W, H), Control.MOUSE_FILTER_STOP)
	acct_box = veil
	acct_edits = []
	panel(veil, Rect2(0, 0, W, H), sb(Color(0, 0, 0, 0.65)))
	var ph := 214.0 + rows.size() * 78.0
	var top := floorf((H - ph) / 2.0)
	panel(veil, Rect2(340, top, 600, ph), sb(Color("2a1840"), GOLD, 3, 18))
	label(veil, Rect2(340, top + 14, 600, 44), title, 30, PICK, true)
	for i in rows.size():
		var y := top + 72.0 + i * 78.0
		label(veil, Rect2(380, y, 130, 50), rows[i][0], 20, CREAM, true, HORIZONTAL_ALIGNMENT_LEFT)
		var le := LineEdit.new()
		le.max_length = CLOUD.PASS_MAX if rows[i][1] else CLOUD.NAME_MAX
		le.secret = rows[i][1]
		le.placeholder_text = rows[i][2]
		le.add_theme_font_override("font", font)
		le.add_theme_font_size_override("font_size", 21)
		veil.add_child(le)
		le.position = Vector2(510, y)
		le.size = Vector2(390, 50)
		if not rows[i][1]:
			le.text = nm
		le.text_submitted.connect(func(_t: String) -> void: account_form_ok(mode))
		acct_edits.append(le)
	var by := top + 72.0 + rows.size() * 78.0
	label(veil, Rect2(340, by, 600, 28), err, 16, Color("ff8a8a"), true)
	style_button(mk_button(veil, Rect2(420, by + 44, 210, 60), title if mode != "signup" else "註冊", 24, account_form_ok.bind(mode)), Color("9be38a"))
	style_button(mk_button(veil, Rect2(650, by + 44, 210, 60), "取消", 24, account_form_close), Color("c9c2dd"))
	label(veil, Rect2(340, by + 110, 600, 24), "密碼只會送到帳號伺服器，遊戲和這台裝置都不會存。", 13, Color("b8b0c8"))
	acct_edits[1 if (nm != "" and acct_edits.size() > 1 and mode != "pass") else 0].grab_focus()


func account_form_close() -> void:
	if acct_box != null and is_instance_valid(acct_box):
		acct_box.queue_free()
	acct_box = null
	acct_edits = []


func account_form_ok(mode: String) -> void:
	var vals: Array = []
	for le in acct_edits:
		vals.append((le as LineEdit).text)
	account_form_close()
	if mode == "pass":
		account_submit(mode, "", str(vals[0]), str(vals[1]))
	else:
		account_submit(mode, str(vals[0]), str(vals[1]), str(vals[2]) if vals.size() > 2 else str(vals[1]))


## 網頁版：在頁面上疊一個真的表單，送出後把值交回來。
func account_form_web(mode: String, title: String, rows: Array, nm: String, err: String) -> void:
	if acct_js_cb == null:
		acct_js_cb = JavaScriptBridge.create_callback(_account_js_done)
		JavaScriptBridge.get_interface("window").hbAcctDone = acct_js_cb
	var cfg := {mode = mode, title = title, rows = rows, name = nm, err = err, ok = title if mode != "signup" else "註冊", name_max = CLOUD.NAME_MAX, pass_max = CLOUD.PASS_MAX,
		foot = "密碼只會送到帳號伺服器，遊戲和這台裝置都不會存。"}
	JavaScriptBridge.eval(ACCT_FORM_JS.replace("__CFG__", JSON.stringify(cfg)))


func _account_js_done(args: Array) -> void:
	var d = JSON.parse_string(str(args[0])) if args.size() > 0 else null
	if not (d is Dictionary) or d.get("ok") != true:
		return
	var vals: Array = d.vals if d.get("vals") is Array else []
	var mode := str(d.get("mode", "login"))
	if mode == "pass" and vals.size() >= 2:
		account_submit(mode, "", str(vals[0]), str(vals[1]))
	elif mode != "pass" and vals.size() >= 2:
		account_submit(mode, str(vals[0]), str(vals[1]), str(vals[2]) if vals.size() > 2 else str(vals[1]))


## 檢查、送出。失敗就把視窗再打開，留著帳號和錯在哪裡。
func account_submit(mode: String, nm: String, pw: String, pw2: String) -> void:
	nm = nm.strip_edges()
	var err: String = CLOUD.check("abc" if mode == "pass" else nm, pw)
	if err == "" and mode != "login" and pw != pw2:
		err = "兩次打的密碼不一樣。"
	if err != "":
		account_form(mode, nm, err)
		return
	account_wait_show("連線中…")
	var r: Dictionary
	match mode:
		"signup":
			r = await cloud.signup(nm, pw)
		"login":
			r = await cloud.login(nm, pw)
		_:
			r = await cloud.set_password(pw)
	if not r.ok:
		account_wait_hide()
		cloud_lost_check(mode == "pass")
		if screen == "account" and (mode != "pass" or cloud.signed_in()):
			account_form(mode, nm, str(r.err))
		return
	if mode == "pass":
		account_wait_hide()
		account_say("密碼換好了。", true)
		render_account(acct_gate)
		return
	cloud.skip = true   # 有過帳號的裝置，登出後開遊戲不用再跳登入畫面
	cloud.save_session()
	account_say("註冊好了，這台裝置的進度已經帶進帳號。" if mode == "signup" else "登入了。", true)
	menu_note = "歡迎，%s！%s" % [cloud.acct, "帳號註冊好了，之後進度會自動存到雲端。" if mode == "signup" else "已經登入。"]
	account_wait_show("正在讀雲端的進度…")
	await cloud_sync()
	account_wait_hide()
	if cloud_state == "offline" and cloud.signed_in():   # 帳號沒問題，但雲端的進度還沒對上：照實說，不要說已經存好了
		account_say("%s了，但現在連不上雲端。進度先存在這台裝置，等一下會自動再試。" % ("註冊好" if mode == "signup" else "登入"))
		menu_note = "歡迎，%s！現在連不上雲端，進度先存在這台裝置，等一下會自動再試。" % cloud.acct
	if screen != "account" or cloud_asking():
		return
	if acct_gate:
		render_menu()
	else:
		render_account(acct_gate)


func account_sync_now() -> void:
	if cloud_busy:
		return
	account_wait_show("正在跟雲端對資料…")
	cloud.dirty = true
	await cloud_sync()
	account_wait_hide()
	if screen == "account" and not cloud_asking():
		if cloud_state == "offline":
			account_say("連不上雲端，等一下再試。")
		elif cloud.signed_in():
			account_say("同步好了。", true)
		render_account(acct_gate)


## 登出。還有進度沒傳上去就先傳；這台裝置的進度留著。
func account_logout() -> void:
	account_wait_show("登出中…")
	if cloud.dirty and int(cloud.rev) >= 0 and cloud_wait.is_empty() and not cloud_busy:
		await cloud_push()
	if cloud.signed_in():
		await cloud.logout()
	cloud_wait = {}
	cloud_state = ""
	cloud_push_at = 0
	account_wait_hide()
	account_say("已經登出。這台裝置留著目前的進度。", true)
	render_account(acct_gate)


## 刪除帳號：要連按兩次。
func account_delete() -> void:
	if Time.get_ticks_msec() >= acct_del_ms:
		acct_del_ms = Time.get_ticks_msec() + 4000
		render_account(acct_gate)
		return
	acct_del_ms = 0
	account_wait_show("刪除中…")
	var ok: bool = await cloud.delete_account()
	account_wait_hide()
	if ok:
		cloud_wait = {}
		cloud_state = ""
		cloud_push_at = 0
		account_say("帳號和雲端的進度都刪掉了。這台裝置上的進度還在。", true)
	else:
		account_say("刪除沒有成功，請檢查網路後再試一次。")
	render_account(acct_gate)


const ACCT_FORM_JS := """(function(c){
var old=document.getElementById('hb-acct');if(old)old.remove();
var w=document.createElement('div');w.id='hb-acct';
w.style.cssText='position:fixed;left:0;top:0;right:0;bottom:0;z-index:9999;background:rgba(10,8,22,.82);display:flex;align-items:center;justify-content:center;font-family:"Noto Sans TC","PingFang TC","Microsoft JhengHei",sans-serif';
var f=document.createElement('form');
f.style.cssText='background:#2a1840;border:3px solid #e8b84a;border-radius:18px;padding:18px 22px;width:380px;max-width:88vw;max-height:94vh;overflow:auto;box-sizing:border-box;color:#fff4dc';
var h=document.createElement('div');h.textContent=c.title;h.style.cssText='font-size:24px;font-weight:800;color:#ffd23f;text-align:center;margin-bottom:10px';f.appendChild(h);
var ins=[];
c.rows.forEach(function(r,i){
var l=document.createElement('label');l.textContent=r[0];l.style.cssText='display:block;font-size:15px;font-weight:700;margin:8px 0 4px';
var x=document.createElement('input');x.type=r[1]?'password':'text';x.placeholder=r[2];x.maxLength=r[1]?c.pass_max:c.name_max;
x.autocapitalize='off';x.autocorrect='off';x.spellcheck=false;
x.autocomplete=r[1]?(c.mode==='login'?'current-password':'new-password'):'username';
x.name=r[1]?'password'+i:'username';
if(!r[1])x.value=c.name;
x.style.cssText='display:block;width:100%;box-sizing:border-box;font-size:18px;padding:9px 10px;border-radius:10px;border:2px solid #6b5a8e;background:#fff;color:#221133';
l.appendChild(x);f.appendChild(l);ins.push(x);});
var e=document.createElement('div');e.textContent=c.err;e.style.cssText='min-height:20px;font-size:14px;font-weight:700;color:#ff8a8a;text-align:center;margin:8px 0 4px';f.appendChild(e);
var row=document.createElement('div');row.style.cssText='display:flex;gap:12px;margin-top:6px';
function btn(t,bg,type){var b=document.createElement('button');b.type=type;b.textContent=t;b.style.cssText='flex:1;font-size:19px;font-weight:800;padding:11px 0;border-radius:12px;border:3px solid #2b1b3a;color:#2b1b3a;cursor:pointer;background:'+bg;row.appendChild(b);return b;}
btn(c.ok,'#9be38a','submit');
var no=btn('取消','#c9c2dd','button');
f.appendChild(row);
var t=document.createElement('div');t.textContent=c.foot;t.style.cssText='font-size:12px;color:#b8b0c8;text-align:center;margin-top:10px';f.appendChild(t);
function done(ok){var v=ins.map(function(x){return x.value;});w.remove();var k=document.querySelector('canvas');if(k)k.focus();window.hbAcctDone(JSON.stringify({ok:ok,mode:c.mode,vals:v}));}
f.addEventListener('submit',function(ev){ev.preventDefault();done(true);});
no.addEventListener('click',function(){done(false);});
['keydown','keyup','keypress','mousedown','mouseup','touchstart','touchend','wheel'].forEach(function(n){w.addEventListener(n,function(ev){ev.stopPropagation();});});
w.appendChild(f);document.body.appendChild(w);
(c.name&&ins.length>1&&c.mode!=='pass'?ins[1]:ins[0]).focus();
})(__CFG__)"""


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
	pick_layer.visible = false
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
				net_send({t = "join", hero = my_hero, deck = prof.decks[my_hero], coins = prof.coins, v = DB.signature(), cos = my_cos()})
		elif pending_ms > 0 and now - pending_ms > 3000:
			pending_ms = now
			net_send(pending_act.duplicate())   # 沒收到回應：同一個動作再送一次（房主會略過重複的）
	if not in_net_game():
		return
	if net_mode == "guest" and G.over == "" and now - peer_seen_ms > NET_DEAD_MS:
		show_net_error("對手太久沒有回應，算對手認輸。", "win")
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
				P(1)["cos"] = clean_cos(msg.get("cos"))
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
			"emo":
				if not G.is_empty():
					peer_say(str(msg.get("k", "")))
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
			"emo":
				if joined and not G.is_empty():
					peer_say(str(msg.get("k", "")))
			"full":
				show_net_error("這個房間已經有人了。")
			"ver":
				show_net_error("兩邊的遊戲版本不一樣。\n請雙方都重新整理網頁（或更新到最新版）再試一次。")
			"bye":
				show_net_error("對手離開了。", "win")


# ---- 回合計時：只有連線對戰有。房主在算，訪客照著房主傳來的秒數顯示 ----

## 現在要不要顯示倒數（連線對戰、還沒分出勝負、在換牌或輪到某一邊）。
func clock_on() -> bool:
	return in_net_game() and G.over == "" and (G.phase == "mulligan" or (G.phase == "play" and int(G.active) >= 0))


## 把剩下的秒數寫在「第幾回合」那一行；最後 15 秒變紅。
func clock_show() -> void:
	if turn_lbl == null or G.is_empty():
		return
	var base := turn_lbl.text.get_slice("　", 0)
	if not clock_on():
		turn_lbl.text = base
		turn_lbl.add_theme_color_override("font_color", CREAM)
		return
	var sec := maxi(0, ceili(clock_left))
	turn_lbl.text = "%s　剩 %d 秒" % [base, sec]
	turn_lbl.add_theme_color_override("font_color", Color("ff8a8a") if sec <= 15 else CREAM)
	if pick_clock_lbl != null and is_instance_valid(pick_clock_lbl):
		pick_clock_lbl.text = ("%d 秒內沒挑，會自動幫你挑" % maxi(0, ceili(pick_left))) if pick_left >= 0.0 else ""


func clock_tick(dt: float) -> void:
	if not clock_on():
		return
	var off_pick: bool = G.has("offer") and pick_left >= 0.0   # 對手回合跳出來的三選一：另外限時，回合的時間先停著
	if net_mode == "guest":
		if off_pick:
			pick_left = maxf(0.0, pick_left - dt)
		elif not busy or G.has("offer") or G.phase == "mulligan":
			clock_left = maxf(0.0, clock_left - dt)
		clock_show()
		return
	if G.phase == "mulligan":
		clock_left -= dt
		clock_show()
		if clock_left <= 0.0:
			clock_left = NET_TURN_SEC
			if not G.mull_done[1]:   # 對手沒按：當作不換牌
				G.mull_swap = []
				G.mull_done[1] = true
			if not G.mull_done[0]:
				confirm_mulligan()
			elif G.phase == "mulligan":
				begin_play()
		return
	if off_pick:
		pick_left -= dt
		if pick_left <= 0.0:
			pick_left = -1.0
			pick_timeout()
		clock_show()
		return
	if busy and not G.has("offer"):
		return   # 在演出：不算時間
	clock_left -= dt
	clock_show()
	if clock_left > 0.0:
		return
	if G.has("offer"):   # 自己回合的三選一拖到時間到：幫忙挑，等這個動作跑完再結束回合
		pick_timeout()
		return
	var a := int(G.active)
	clock_idle[a] = 0 if clock_acted else int(clock_idle[a]) + 1
	if int(clock_idle[a]) >= NET_IDLE_OUT:
		finish_by("lose" if a == 0 else "win", "%s連續 %d 回合沒有動作，算認輸。" % [who(a), NET_IDLE_OUT])
		snap_dirty = true
		return
	clock_left = NET_TURN_SEC   # 馬上會被 start_turn 重設；先填著，免得這裡每一格都再進來
	hint("時間到！" if a == 0 else "對手時間到")
	sel = {}
	press = {}
	act(end_turn_flow if a == 0 else remote_end_flow)


## 三選一的時間到了：幫忙挑一張（電腦覺得最好的那張）。
func pick_timeout() -> void:
	var of: Dictionary = G.get("offer", {})
	if of.is_empty() or pick_got != "":
		return
	var got := str(of.ids[0])
	for id in of.ids:
		if pick_score(int(of.pi), str(id)) > pick_score(int(of.pi), got):
			got = str(id)
	pick_got = got
	pick_layer.visible = false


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
		deck = deck, hand = hand, board = board, fatigue = p.fatigue, power_used = p.power_used, loaded = int(p.get("loaded", 0)), mplay = int(p.get("mplay", 0)), tplay = int(p.get("tplay", 0)), cos = p.get("cos", {}),
		secrets = secrets_of(p.pi).map(func(c: Dictionary) -> Dictionary: return c.duplicate() if own else {uid = 0, id = ""}),   # 對手的暗招只給張數
		quest = p.get("quest", {}).duplicate(), qdone = int(p.get("qdone", 0)), cplay = int(p.get("cplay", 0)), form = str(p.get("form", "")),
		did = p.get("did", {}).duplicate()}


func snapshot_for_guest() -> Dictionary:
	var flip := {"": "", "win": "lose", "lose": "win", "draw": "draw"}
	var hist: Array = []
	for h in G.history.slice(maxi(0, G.history.size() - 5)):
		var e: Dictionary = h.duplicate(true)
		e.pi = 1 - e.pi
		if not e.tgt.is_empty():
			e.tgt.owner = 1 - e.tgt.owner
		if e.get("hide", false) and e.pi == 1:   # 房主設下的暗招：不能讓訪客知道是哪一張
			e.merge({img = "", card = "", name = "暗招", bg = "3b2163"}, true)
		hist.append(e)
	var fd: Dictionary = G.get("field", {})
	var of: Dictionary = G.get("offer", {})
	if not of.is_empty():
		of = {pi = 0, ids = of.ids.duplicate(), n = of.n, from = of.from} if int(of.pi) == 1 else {pi = 1, ids = [], n = of.n, from = ""}
	return {
		active = (1 - G.active) if G.active >= 0 else -1, turn = G.turn, phase = G.phase, over = flip[G.over],
		field = {} if fd.is_empty() else {id = fd.id, by = 1 - int(fd.by)}, offer = of,
		first = 1 - G.first, history = hist, hist_n = G.hist_n, log = [], busy = busy, ack = peer_act_n,
		mull_done = [G.mull_done[1], G.mull_done[0]], stake = G.stake, roll = G.roll,
		tally = [G.tally[1], G.tally[0]] if G.has("tally") else [{}, {}],
		players = [player_view(P(1), true), player_view(P(0), false)],
		clock = ceili(clock_left), pick_clock = ceili(pick_left),
	}


func push_snapshot(force: bool = false) -> void:
	if net_mode != "host" or peer_id == "" or G.is_empty() or not net.is_open():
		return
	snap_dirty = false
	var snap := snapshot_for_guest()
	var bare := snap.duplicate()
	bare.erase("clock")
	bare.erase("pick_clock")
	var h := hash(var_to_bytes(bare))
	if not force and h == last_snap_hash:
		return
	last_snap_hash = h
	last_snap_ms = Time.get_ticks_msec()
	net_send({t = "snap", g = snap})


## 房主：執行訪客送來的動作（先檢查合不合法；不合法就把正確局面再傳一次）。
func remote_action(k: String, u: int, x: int) -> void:
	if k == "pick":   # 回覆三選一：這時候房主正停在 ask_pick() 等
		var of: Dictionary = G.get("offer", {})
		if not of.is_empty() and int(of.pi) == 1 and int(of.n) == x and u >= 0 and u < of.ids.size():
			pick_got = str(of.ids[u])
		push_snapshot(true)
		return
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
			var pw: Dictionary = power_of(p.pi)
			if power_ready(1):
				if pw.has("target"):
					ok = target != null and uids(valid_targets(1, pw.target)).has(x)
				else:
					target = null
					ok = not (power_full(pw, p))
				if ok:
					act(use_power.bind(1, target))
		"end":
			ok = true
			clock_idle[1] = 0
			act(remote_end_flow)
	if ok and k != "end":
		clock_acted = true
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
	# 倒數的秒數每次都不一樣：先拿出來，不要讓它害畫面每 2.5 秒重畫一次
	if absf(clock_left - float(g.get("clock", 0))) > 1.5:
		clock_left = float(g.get("clock", 0))
	if absf(pick_left - float(g.get("pick_clock", -1))) > 1.5:
		pick_left = float(g.get("pick_clock", -1))
	g.erase("clock")
	g.erase("pick_clock")
	var h := hash(var_to_bytes(g))
	if joined and h == last_applied_hash:
		return   # 定時重傳、內容沒變：不用重畫
	last_applied_hash = h
	for p in g.players:
		p.hero.hit_at = now if p.hero.get("hit", false) else -9999
		for m in p.board:
			m.hit_at = now if m.get("hit", false) else -9999
	var was := "" if G.is_empty() else str(G.phase)
	G = g
	busy = g.busy if acked else true
	if not joined:
		joined = true
		pick_sent = 0
		settled = false
		result_note = ""
		pay_stake(int(G.get("stake", 0)))   # 加入對局：付押注
		said.clear()
		music("music_battle")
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
		if was == "mulligan" and int(G.turn) <= 1:
			title_intro()   # 訪客這邊自己演一次
	var of: Dictionary = G.get("offer", {})
	if of.is_empty() or int(of.pi) != 0 or int(of.n) == pick_sent:
		pick_layer.visible = false
	elif not pick_layer.visible:
		pick_peek = false
		show_pick()
	render()
	if G.over != "" and not over_shown:
		over_shown = true
		settle_game()
		show_game_over()


func apply_fx(m: Dictionary) -> void:
	match str(m.get("k", "")):
		"float":
			float_text(int(m.get("u", 0)), str(m.get("s", "")), Color(str(m.get("c", "ffffff"))), str(m.get("e", "")))
		"lunge":
			lunge(int(m.get("a", 0)), int(m.get("b", 0)))
		"toss":
			toss_fx(int(m.get("pi", 0)), Array(m.get("ids", [])), bool(m.get("deck", false)))
		"banner":
			banner("你的回合" if int(m.get("pi", 1)) == 0 else "對手的回合")
		"reveal":
			if DB.CARDS.has(str(m.get("id", ""))):
				reveal(str(m.id))
		"play":
			if DB.CARDS.has(str(m.get("id", ""))):
				guest_play(clampi(int(m.get("pi", 1)), 0, 1), str(m.id), m.get("full") == true)
		"power":
			var fpi := clampi(int(m.get("pi", 1)), 0, 1)
			var fx_t := int(m.get("x", 0))
			power_fx(fpi, power_of(fpi), find_char(fx_t) if fx_t != 0 else null)
		"dice":
			dice_fx(clampi(int(m.get("pi", 1)), 0, 1), clampi(int(m.get("r", 1)), 1, 6), clampi(int(m.get("v", 1)), 1, 6), m.get("a", false) == true)
		"field":
			if DB.is_field(str(m.get("id", ""))):
				field_fx(clampi(int(m.get("pi", 1)), 0, 1), str(m.id), m.old if m.get("old") is Dictionary else {}, null)
		"secret":
			var spi := clampi(int(m.get("pi", 1)), 0, 1)
			secret_set_fx(spi, str(m.get("id", "")), hand_origin(spi, 0))
		"flip":
			var tpi := clampi(int(m.get("pi", 1)), 0, 1)
			trick_stat(tpi, "secret_flips")
			trick_show(tpi, str(m.get("id", "")), "暗招發動！", SECRET_C, secret_spot(tpi, 0))
		"form":
			var fid := str(m.get("id", ""))
			if DB.CARDS.has(fid):
				form_fx(clampi(int(m.get("pi", 1)), 0, 1), fid)
		"qdone":
			var qpi := clampi(int(m.get("pi", 1)), 0, 1)
			trick_stat(qpi, "quest_cards")
			trick_show(qpi, str(m.get("id", "")), "任務完成！", GOLD, (hero_boxes[qpi] as Control).position + QUEST_AT.get_center())
		"fpulse":
			field_pulse()
		"die":
			death_fx(int(m.get("u", 0)), str(m.get("id", "")))
		"shot":
			var sa = m.get("a", 0)
			var sb = m.get("b", 0)
			var sn := str(m.get("s", ""))
			if spot_ok(sa) and spot_ok(sb) and (sn == "" or SHOT_COL.has(sn)):
				play_shot(sa if sa is String else int(sa), sb if sb is String else int(sb), sn, clampf(float(m.get("d", 0.3)), 0.1, 1.0),
					clampf(float(m.get("w", 0.0)), 0.0, 2.0), Color.from_string(str(m.get("c", "ff7a3d")), Color("ff7a3d")))


## 訪客：對手（或自己）打出一張牌的演出。
func guest_play(pi: int, id: String, full: bool = false) -> void:
	fade_free(await show_play(pi, id, hand_origin(pi, 0), full))


func show_start() -> void:
	if not G.is_empty() and G.over == "" and net_mode != "" and not settled:
		# 連線對戰打到一半自己離開：算認輸。對手早就沒回應的話，就只是退還押注。
		var gone: bool = not net.is_open() or Time.get_ticks_msec() - peer_seen_ms > 12000
		menu_note = settle_abort("refund" if gone else "lose")
	if not G.is_empty() and G.over == "" and net_mode == "" and str(G.get("mode", "")) == "cut" and G.phase == "play" and prof.cut.on:
		# 黑白切打到一半離開：算輸，挑戰結束（已經拿到的獎金不會收回）
		menu_note = "黑白切中途離開算輸，這次挑戰結束。"
		cut_end("上次黑白切中途離開，走過 %d 個路口。" % int(prof.cut.floor))
	if not G.is_empty() and G.over == "" and net_mode == "" and str(G.get("mode", "")) == "wheel" and G.phase == "play" and prof.wheel.on:
		# 車輪戰打到一半離開：算輸，這一趟結束（已經拿到的金幣不會收回）
		menu_note = "車輪戰中途離開算輸，這一趟結束。"
		wheel_end("上次車輪戰中途離開：過了 %d 關，拿到 %s 金幣。" % [int(prof.wheel.stage), money(int(prof.wheel.earned))])
	leave_room()
	game_id += 1
	G = {}
	sel = {}
	press = {}
	busy = false
	over_layer.visible = false
	mull_layer.visible = false
	lobby_layer.visible = false
	tut = {}
	tut_layer.visible = false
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
		coins = 0, max_coins = 0, deck = deck, hand = [], board = [], fatigue = 0, power_used = false, rerolls = 0, loaded = 0, mplay = 0, tplay = 0,
		secrets = [], quest = {}, qdone = 0, cplay = 0,   # 蓋著的暗招；進行中的任務 {id, n}；完成過幾個任務；這回合打了幾張牌
		did = {},   # 本場紀錄：這一局做過幾次某件事（代號見 cards.gd 的 COUNTS）
	}


## 這一局有沒有這條特別規則（今日特別場；見 meta.gd 的 RULES）。
func rule(id: String) -> bool:
	return not G.is_empty() and G.get("rules", []).has(id)


# ---- 領域：G.field = {id 哪一張卡, by 誰打出來的}；沒有領域就是空的 ----

## 場上的領域如果是這條規則，回傳它的數字（沒有數字的規則是 1）；不是就回傳 0。
func fld(k: String) -> int:
	var f: Dictionary = G.get("field", {})
	if f.is_empty() or not DB.is_field(str(f.id)):
		return 0
	var r: Dictionary = DB.CARDS[f.id].field
	return int(r.get("n", 1)) if r.k == k else 0


## 這張牌現在打出來要花幾枚銅板。
func card_cost(pi: int, id: String) -> int:
	var d: Dictionary = DB.CARDS[id]
	var cost := int(d.cost)
	if d.type == "minion" and int(P(pi).get("mplay", 0)) == 0:
		cost = maxi(0, cost - fld("cheap"))
	if srule("toll") > 0 and id != "coin" and int(P(pi).get("cplay", 0)) == 0:   # 戰役的「過橋費」：每回合的第一張牌多花幾枚
		cost += srule("toll")
	if srule("discount") > 0 and id != "coin" and int(P(pi).get("cplay", 0)) == 0:   # 戰役的「銅板價」：每回合的第一張牌少花幾枚
		cost = maxi(0, cost - srule("discount"))
	if d.type == "secret":   # 場上有【暗招便宜】的手下、招牌加持「熟門熟路」
		cost -= boon(pi, "sec_cheap")
		for m in P(pi).board:
			if m.hp > 0:
				cost -= int(DB.CARDS[m.id].get("secret_cheap", 0))
		cost = maxi(0, cost)
	return cost


## 這個角色現在受到的傷害要多加幾點（冰磚加持、零下夜市）。
func more_hurt(t: Dictionary) -> int:
	if not is_frozen(t):
		return 0
	return (1 if boon(1 - int(t.owner), "ic_brick") > 0 else 0) + (0 if t.is_hero else fld("brittle"))


## 換上新的領域：舊的失效，洗回當初打出它的人的牌庫。
func set_field(pi: int, id: String) -> void:
	var old: Dictionary = G.get("field", {})
	if not old.is_empty():
		if old.get("stage", false):   # 關卡一開場就擺好的領域不是誰的牌：蓋掉就沒了
			log_msg("【%s】被蓋掉了" % DB.CARDS[old.id].name)
		else:
			var back: Array = P(old.by).deck
			back.insert(randi_range(0, back.size()), {uid = next_uid(), id = old.id})
			log_msg("【%s】被蓋掉，洗回%s的牌庫" % [DB.CARDS[old.id].name, who(old.by)])
	G.field = {id = id, by = pi}


## 回合開始時的領域效果。
func field_turn_start(pi: int) -> void:
	var p := P(pi)
	var more := fld("draw")
	var bet := fld("gamble")
	if more + bet > 0:
		field_pulse()
	for i in more:
		draw_card(pi)
	if bet > 0:
		render()
		var v: int = await roll_die(pi)
		if v <= 2:
			damage(p.hero, bet)
		elif v <= 4:
			draw_card(pi)
		else:
			p.coins += bet
			float_text(p.hero.uid, "+%d 銅板" % bet, PICK, "coin")


## 回合結束時的領域效果（受傷和陣亡由 end_turn 最後一起結算）。
func field_turn_end(pi: int) -> void:
	var burn := fld("burn")
	var spawn := fld("spawn")
	if burn > 0:
		field_pulse()
		for m in all_minions():
			if m.hp > 0:
				damage(m, burn)
	if spawn > 0:
		field_pulse()
		for i in spawn:
			summon(pi, DB.CARDS[G.field.id].field.id)
	if fld("garbage") > 0:
		var live: Array = all_minions().filter(func(m: Dictionary) -> bool: return m.hp > 0)
		if not live.is_empty():
			field_pulse()
			live.shuffle()
			live.sort_custom(func(a, b): return a.hp < b.hp)
			destroy(live[0])
	if burn + spawn + fld("garbage") > 0:
		render()
		await wait(0.35)


## 這位玩家的攤販能力（攤販專屬的招牌加持會改它的費用和效果；沒有加持就是原本那一份）。
func power_of(pi: int) -> Dictionary:
	var form := form_of(pi)
	if form != "":
		# 變身之後：讓能力便宜的加持照樣有效；改原本能力效果的加持（大火快炸、加量不加價…）跟著原本的能力走，換了能力就沒有
		var fp := form_power(form)
		if int(fp.cost) > 0 and boon(pi, "ic_cheap") + boon(pi, "gf_cheap") > 0:
			fp.cost = maxi(0, int(fp.cost) - 1)
		return fp
	var base: Dictionary = DB.HEROES[P(pi).hero_id].power
	var mods := ["ck_oil", "bb_pearl", "tf_heal", "ic_cheap", "gf_cheap", "wk_lid"].filter(func(id: String) -> bool: return boon(pi, id) > 0)
	var free: bool = srule("free_power") > 0   # 戰役和外傳的「火力加碼」
	if mods.is_empty() and not free:
		return base
	var pw: Dictionary = base.duplicate(true)
	for id in mods:
		match id:
			"ck_oil":
				pw.eff.n = int(pw.eff.n) + 1
				pw.ai.n = int(pw.eff.n)
				pw.text = "造成 %d 點傷害。" % int(pw.eff.n)
			"bb_pearl":
				pw.eff.count = int(pw.eff.count) + 1
				pw.text = "召喚兩顆 1/1 的珍珠。"
			"tf_heal":
				pw.eff.n = int(pw.eff.n) + 2
				pw.ai.n = int(pw.eff.n)
				pw.text = "回復 %d 點生命。" % int(pw.eff.n)
			"ic_cheap", "gf_cheap":
				pw.cost = maxi(0, int(pw.cost) - 1)
			"wk_lid":
				pw.eff = [pw.eff, {op = "buff_target", a = 1, h = 0}]
				pw.text = "使一個友方手下獲得【鍋蓋】，攻擊力 +1。"
	if free:
		pw.cost = 0
	return pw


## 這一邊打出了哪張角色卡（沒有就是空字串）。
func form_of(pi: int) -> String:
	if G.is_empty():
		return ""
	var f := str(P(pi).get("form", ""))
	return f if DB.CARDS.has(f) else ""


## 角色卡換上的英雄能力。圖示有 pw_<卡片代號> 就用它，沒有就用卡圖。
func form_power(id: String) -> Dictionary:
	var d: Dictionary = DB.CARDS[id]
	var steps: Array = d.power
	var pimg := "pw_" + id
	var pw := {name = d.power_name, cost = int(d.power_cost), art = d.art, img = pimg if art_tex(pimg) != null else id,
		eff = steps[0] if steps.size() == 1 else steps, text = str(d.get("power_text", d.get("text", "")))}
	if srule("free_power") > 0:
		pw.cost = 0
	return pw


## 這個能力現在用了完全沒作用（場上滿了還要召喚、暗招蓋滿了還要蓋、手牌滿了還要三選一）。
func power_full(pw: Dictionary, p: Dictionary) -> bool:
	return dud_reason(int(p.pi), pw.eff, false) != ""


## 這串效果現在放出來會完全沒作用：回傳原因（給提示用），還有用就是空字串。只要有一步有用就算有用。
## from_hand：是從手牌打出來的（打出去手牌就少一張，所以三選一不會卡在手牌滿）。
func dud_reason(pi: int, eff, from_hand: bool) -> String:
	var p := P(pi)
	var why := ""
	for e in (eff if eff is Array else [eff]):
		if not (e is Dictionary):
			return ""
		if e.get("night", false) and not is_night():
			why = "還沒到【深夜】（第 %d 回合起），現在沒有效果" % DB.NIGHT_ROUND
			continue
		if e.has("cnt") and cnt_times(e, pi) <= 0:
			why = "「%s」還不夠，現在沒有效果" % DB.COUNTS[e.cnt].label
			continue
		match str(e.get("op", "")):
			"summon":
				if p.board.size() < MAX_BOARD:
					return ""
				why = "場上已經滿了！"
			"set_secret", "random_secret":
				if secrets_of(pi).size() < DB.MAX_SECRETS:
					return ""
				why = "暗招已經蓋滿了"
			"pick":
				if from_hand or p.hand.size() < MAX_HAND:
					return ""
				why = "手牌已經滿了"
			_:
				return ""
	return why


## 戰役和外傳的特殊規則的數字（沒有這條規則就是 0；見 story.gd）。
func srule(k: String) -> int:
	return 0 if G.is_empty() else int(G.get("sr", {}).get(k, 0))


## 現在不能用攤販能力的理由（領域「夜市大停電」、戰役的「十點以後不叫賣」）；可以用就是空字串。
func power_block() -> String:
	if fld("no_power") > 0:
		return "場上的【%s】讓攤販能力不能用" % DB.CARDS[G.field.id].name
	if srule("quiet") > 0 and round_no() >= srule("quiet"):
		return "十點以後不能叫賣，攤販能力不能用了"
	return ""


## 現在是第幾回合（雙方各輪一次算一回合）。
func round_no() -> int:
	return maxi(1, int((G.turn + 1) / 2.0))


## 有回合限制的關卡：輪到玩家時看看時間到了沒。時間到就分出勝負，回傳 true。
func story_clock() -> bool:
	if srule("survive") > 0 and round_no() > srule("survive"):
		finish_by("win", "撐過 %d 回合了！" % srule("survive"))
		return true
	if srule("deadline") > 0 and round_no() > srule("deadline"):
		finish_by("lose", "%d 回合到了，時間用完了。" % srule("deadline"))
		return true
	return false


## 不是因為生命歸零，而是規則分出勝負。
func finish_by(res: String, note: String) -> void:
	G.over = res
	G["over_note"] = note
	log_msg("對戰結束")
	settle_game()
	if not sim:
		show_game_over()


## 對手的回合開始時：定時來幫忙的手下、生命剩一半時叫來的幫手。
func story_foe_turn() -> void:
	var sr: Dictionary = G.get("sr", {})
	if sr.has("wave") and round_no() % maxi(1, int(sr.get("every", 1))) == 0 and summon(1, str(sr.wave)) != null:
		log_msg("【%s】來幫忙了" % DB.CARDS[str(sr.wave)].name)
		render()
		await wait(0.3)
	if sr.has("rage") and not G.get("raged", false) and P(1).hero.hp > 0 and P(1).hero.hp * 2 <= P(1).hero.max_hp:
		G["raged"] = true
		ai_say("big")
		for id in sr.rage:
			summon(1, str(id))
		log_msg("%s叫人來幫忙了" % hero_name(1))
		float_text(P(1).hero.uid, "來幫忙！", Color("ff8a5a"), "buff")
		render()
		await wait(0.5)


## 這一邊的攤販叫什麼、用哪張圖、說什麼（戰役和外傳的對手可能不是攤販）。
func hero_name(pi: int) -> String:
	if form_of(pi) != "":
		return str(DB.CARDS[form_of(pi)].name)
	return str(P(pi).get("alias", {}).get("name", DB.HEROES[P(pi).hero_id].name))


func hero_img(pi: int) -> String:
	if form_of(pi) != "":
		return form_of(pi)
	return str(P(pi).get("alias", {}).get("img", "hero_" + str(P(pi).hero_id)))


func hero_line(pi: int, key: String) -> String:
	return str(P(pi).alias.lines.get(key, "")) if P(pi).has("alias") else META.line(P(pi).hero_id, key)


## 這位玩家帶著幾個這種招牌加持（夜市黑白切、無盡夜市車輪戰；見 meta.gd 的 BOONS）。
func boon(pi: int, id: String) -> int:
	if G.is_empty():
		return 0
	return int(P(pi).get("boons", {}).get(id, 0))


func mk_minion(id: String, pi: int) -> Dictionary:
	var d: Dictionary = DB.CARDS[id]
	var kw: Array = d.get("kw", [])
	var more_atk := (1 if rule("spicy") else 0) + boon(pi, "atk")
	var more_hp := (2 if rule("sturdy") else 0) + boon(pi, "sturdy")
	if id == "pearl" and boon(pi, "bb_sweet") > 0:
		more_atk += 1
		more_hp += 1
	if kw.has("taunt"):
		more_hp += 2 * boon(pi, "tf_taunt")
	if kw.has("charge"):
		more_atk += boon(pi, "wk_fire")
	if boon(pi, "gf_lucky") > 0 and P(pi).hand.size() > P(1 - pi).hand.size():
		more_atk += 1
		more_hp += 1
	var sick: bool = not kw.has("charge") and fld("haste") == 0
	var cold := 0
	if fld("chill") > 0:
		cold = 2 if (G.active == pi and sick) else 1   # 和 freeze() 一樣：自己回合上場、本來就不能動的，要凍到下一個回合
	return {
		uid = next_uid(), id = id, is_hero = false, owner = pi,
		atk = d.atk + more_atk, hp = d.hp + more_hp, max_hp = d.hp + more_hp,
		taunt = kw.has("taunt"), shield = kw.has("shield") or fld("lid") > 0,
		sick = sick, attacks_left = 1, hit_at = -9999, frozen = cold,
		stealth = kw.has("stealth") or srule("fog") > 0, poison = kw.has("poison"), lifesteal = kw.has("lifesteal"), reborn = kw.has("reborn"),
		born = int(G.get("turn", 0)),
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
	var seen_en: Array = P(1 - pi).board.filter(func(m: Dictionary) -> bool: return not hidden(m))   # 躲攤下的敵人指定不到
	match spec:
		"any":
			return [my.hero] + my.board + [P(1 - pi).hero] + seen_en
		"minion":
			return my.board + seen_en
		"enemy_minion":
			return seen_en
		"friendly_minion":
			return my.board.duplicate()
		"enemy":
			return [P(1 - pi).hero] + seen_en
		"frozen_enemy_minion":
			return seen_en.filter(is_frozen)
	return []


## 躲攤下：敵人攻擊不到、指定不到（自己人還是可以指定它）。
func hidden(m) -> bool:
	return m != null and not m.is_hero and m.get("stealth", false)


func attack_targets(pi: int) -> Array:
	var en := P(1 - pi)
	var taunts: Array = []
	var open: Array = []
	for m in en.board:
		if hidden(m):
			continue   # 躲起來的「擋路」也不用先打
		open.append(m)
		if m.taunt and m.hp > 0:
			taunts.append(m)
	if not taunts.is_empty():
		return taunts
	return [en.hero] + open


func can_attack(m: Dictionary) -> bool:
	return not m.sick and m.attacks_left > 0 and m.atk > 0 and m.hp > 0 and not is_frozen(m)


func is_frozen(t) -> bool:
	return t != null and t.get("frozen", 0) > 0


## 這位玩家現在能不能用攤販能力（不管目標）。
func power_ready(pi: int) -> bool:
	var p := P(pi)
	return not p.power_used and power_block() == "" and p.coins >= int(power_of(p.pi).cost) and not is_frozen(p.hero)


## 凍結：frozen 是「還要凍過幾個自己的回合結束」。
## 通常是 1（對手凍我 → 我的下一個回合不能動）。如果是在自己的回合被凍、而且這回合本來就不能再出手，
## 就算 2，不然回合一結束就解凍，等於沒凍到。
func freeze(t, by: int = -1) -> void:
	if t == null or t.hp <= 0:
		return
	var spent: bool = P(t.owner).power_used if t.is_hero else not can_attack(t)
	var turns := 2 if (G.active == t.owner and spent and not is_frozen(t)) else 1
	var already := is_frozen(t)
	t.frozen = maxi(int(t.get("frozen", 0)), turns)
	float_text(t.uid, "凍結", ICE, "freeze")
	var who_did: int = by if by >= 0 else 1 - int(t.owner)
	if not already and who_did != int(t.owner):   # 任務是「凍結敵人」：凍自己人、凍已經凍住的都不算
		quest_tick(who_did, "freeze")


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
	if from_deck and G.get("jinx", false):   # 冥紙偷不走
		src = src.filter(func(x: Dictionary) -> bool: return not DB.is_curse(str(x.id)))
	if src.is_empty():
		log_msg("%s想偷牌，但%s的%s是空的" % [who(pi), who(1 - pi), place])
		float_text(en.hero.uid, "沒牌可偷", CREAM)
		return false
	var c = src.pick_random()
	erase_uid(en.deck if from_deck else en.hand, c.uid)
	float_text(en.hero.uid, "被偷走一張牌！", Color("c9a6ff"), "steal")   # 不寫是哪一張：對手不該看到
	quest_tick(pi, "steal")
	if my.hand.size() >= MAX_HAND:
		log_msg("%s偷到【%s】，但手牌滿了，只好丟掉" % [who(pi), DB.CARDS[c.id].name])
		return true
	my.hand.append(c)
	log_msg("%s從%s的%s偷走一張牌" % [who(pi), who(1 - pi), place])
	return true


## 隨機捨棄 pi 的 n 張手牌（正在打出的這張已經不在手上了）。丟掉的是哪幾張，兩邊都看得到。
func discard_cards(pi: int, n: int) -> int:
	var p := P(pi)
	var gone: Array = []
	for i in mini(n, p.hand.size()):
		var c = p.hand.pick_random()
		erase_uid(p.hand, c.uid)
		gone.append(str(c.id))
	if gone.is_empty():
		float_text(p.hero.uid, "沒有手牌可以丟", CREAM)
		return 0
	note_did(pi, "discard", gone.size())
	log_msg("%s捨棄了 %d 張手牌：%s" % [who(pi), gone.size(), card_names(gone)])
	float_text(p.hero.uid, "捨棄 %d 張手牌" % gone.size(), Color("ff9c6b"), "discard")
	toss_fx(pi, gone, false)
	return gone.size()


## 燒掉 pi 牌庫最上面的 n 張（就是接下來會抽到的那幾張）。牌庫燒光之後，抽牌就會餓肚子。
func burn_deck(pi: int, n: int) -> int:
	var p := P(pi)
	var gone: Array = []
	for i in mini(n, p.deck.size()):
		gone.append(str(p.deck.pop_back().id))
	if gone.is_empty():
		float_text(p.hero.uid, "牌庫已經空了", CREAM)
		return 0
	log_msg("%s的牌庫被燒掉 %d 張：%s" % [who(pi), gone.size(), card_names(gone)])
	float_text(p.hero.uid, "牌庫燒掉 %d 張" % gone.size(), Color("ff7a45"), "burn")
	toss_fx(pi, gone, true)
	return gone.size()


func card_names(ids: Array) -> String:
	return "、".join(ids.map(func(id: String) -> String: return "【%s】" % DB.CARDS[id].name))


## 被丟掉或燒掉的牌：一張一張從手牌（或牌庫）飛出來、往上飄走。
func toss_fx(pi: int, ids: Array, from_deck: bool) -> void:
	if dry:
		return
	net_fx({k = "toss", pi = 1 - pi, ids = ids, deck = from_deck})
	if quiet():
		return
	var src: Vector2 = center_of(deck_boxes[pi]) if from_deck else hand_origin(pi, 0)
	var col := Color("ff7a45") if from_deck else Color("ff9c6b")
	snd("spell_cast", 0.7)
	for i in ids.size():
		var off := Vector2((i - (ids.size() - 1) / 2.0) * 46.0, 0.0)
		var up := Vector2(0, -110) if pi == 0 or from_deck else Vector2(0, 90)
		get_tree().create_timer(0.08 * i * speed).timeout.connect(func() -> void:
			orb(src + off * 0.3, src + off + up, col, 0.45, art_tex(str(ids[i]))))
		if DB.is_curse(str(ids[i])):   # 冥紙：飛出來之後燒成一團火
			var at := src + off + up
			get_tree().create_timer((0.08 * i + 0.45) * speed).timeout.connect(func() -> void:
				burst(at, Color("ff8a3d"), 12, 190.0, 0.5, 6.0, -160.0)
				burst(at, Color("c9a6ff"), 8, 140.0, 0.6, 5.0, -220.0))


## 把場上的手下撈回主人的手牌（身上的強化和傷害都會消失；手牌滿了就丟掉）。
func bounce(m) -> void:
	if m == null or m.is_hero or m.hp <= 0:
		return
	var p := P(m.owner)
	var cname: String = DB.CARDS[m.id].name
	erase_uid(p.board, m.uid)
	float_text(p.hero.uid, "【%s】被撈回手牌" % cname, Color("c9a6ff"), "bounce")
	if p.hand.size() >= MAX_HAND:
		log_msg("【%s】被撈回%s的手牌，但手牌滿了，只好丟掉" % [cname, who(m.owner)])
		return
	p.hand.append({uid = next_uid(), id = m.id})
	log_msg("【%s】被撈回%s的手牌" % [cname, who(m.owner)])


func give_shield(m) -> void:
	if m == null or m.is_hero or m.hp <= 0 or m.shield:
		return
	m.shield = true
	float_text(m.uid, "鍋蓋", PICK, "shield")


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
		"has_secret":
			return not secrets_of(pi).is_empty()
		"foe_secret":
			return not secrets_of(1 - pi).is_empty()
	return false


func why_unplayable(pi: int, uid: int) -> String:
	var c = hand_card(pi, uid)
	if c == null:
		return "找不到這張牌"
	var d: Dictionary = DB.CARDS[c.id]
	var p := P(pi)
	if card_cost(pi, c.id) > p.coins:
		return "銅板不夠！"
	if d.type == "field" and DB.base_of(str(G.get("field", {}).get("id", ""))) == DB.base_of(c.id):
		return "場上已經是【%s】了" % d.name
	if d.type == "minion" and p.board.size() >= MAX_BOARD:
		return "場上已經滿了！"
	if d.type == "secret" and not secret_now(pi):   # 樁腳俠在場上就直接發動，不佔位置
		if secrets_of(pi).any(func(s: Dictionary) -> bool: return DB.base_of(str(s.id)) == DB.base_of(c.id)):
			return "已經蓋著一張【%s】了" % d.name
		if secrets_of(pi).size() >= DB.MAX_SECRETS:
			return "最多只能蓋 %d 個暗招" % DB.MAX_SECRETS
	if d.type == "quest" and not p.get("quest", {}).is_empty():
		return "先完成手上的任務"
	if d.type == "hero" and form_of(pi) != "" and DB.base_of(form_of(pi)) == DB.base_of(str(c.id)):
		return "你已經是【%s】了" % d.name
	if d.type == "spell" and d.has("target") and valid_targets(pi, d.target).is_empty():
		return "沒有可以指定的目標"
	if d.type == "spell" and d.has("play"):
		return dud_reason(pi, d.play, true)   # 打了完全沒作用的法術（暗招蓋滿了還要蓋…）先擋下來，不白扣銅板
	return ""


func sdmg(pi: int, n: int) -> int:
	n += boon(pi, "ck_spell")
	for m in P(pi).board:
		if m.hp > 0:
			n += DB.CARDS[m.id].get("spell_power", 0)
	return n


## src：造成傷害的手下（法術、攤販能力、餓肚子是 null）。它有「有毒」就毒死手下，有「吸血」就幫主人回血。
func damage(t, n: int, src = null) -> int:
	if t == null or n <= 0:
		return 0
	n += more_hurt(t)
	if not t.is_hero:
		if t.hp <= 0:
			return 0
		if t.shield:
			t.shield = false
			float_text(t.uid, "鍋蓋！", PICK, "block")
			return 0
	t.hp -= n
	t.hit_at = Time.get_ticks_msec()
	float_text(t.uid, "-%d" % n, Color("ff4d4d"), "hit")
	if src != null and not src.is_hero:
		if src.get("poison", false) and not t.is_hero and t.hp > 0:
			t.hp = 0
			float_text(t.uid, "中毒！", Color("8be04e"), "destroy")
		if src.get("lifesteal", false):
			heal(P(src.owner).hero, n)
	if t.is_hero:
		tally(1 - t.owner, "face", n)
		if G.active == 1 - t.owner:
			quest_tick(1 - t.owner, "face", n)
	if G.active == 1 - t.owner:
		tally(G.active, "big", n, true)
	if t.is_hero and t.owner == 0 and not dry and t.hp <= 10 and t.hp + n > 10 and t.hp > 0:
		my_say("low")
	if t.is_hero and t.owner == 1 and not dry:
		if G.active == 0:
			meta_event("face", n)
		if t.hp <= 10 and t.hp + n > 10 and t.hp > 0:
			ai_say("low")
	return n


## 這一局的小統計（結算畫面用）：face 對攤販的傷害、big 最大的一擊、kills 消滅的手下、cards 打出的牌、by 每種手下打出的傷害。
func tally(pi: int, key: String, n: int, as_max: bool = false) -> void:
	if dry or G.is_empty() or not G.has("tally") or pi < 0 or pi > 1:
		return
	var t: Dictionary = G.tally[pi]
	t[key] = maxi(int(t.get(key, 0)), n) if as_max else int(t.get(key, 0)) + n


## by：誰補的（沒給就當作是自己補自己）。任務「回復生命」只算補自己這一邊的。
func heal(t, n: int, by: int = -1) -> int:
	if t == null:
		return 0
	if n > 0:
		n += fld("heal_up")
	var v: int = mini(n, t.max_hp - t.hp)
	if v > 0:
		t.hp += v
		float_text(t.uid, "+%d" % v, Color("7dff8f"), "heal")
		if by < 0 or by == int(t.owner):
			quest_tick(t.owner, "heal", v)
	return v


func buff(m, a: int, h: int) -> void:
	if m == null or m.is_hero:
		return
	m.atk += a
	m.hp += h
	m.max_hp += h
	float_text(m.uid, "+%d/+%d" % [a, h], PICK, "buff")


func destroy(m) -> void:
	if m == null or m.is_hero:
		return
	m.shield = false
	m.hp = 0
	float_text(m.uid, "消滅", Color("ff4d4d"), "destroy")


func summon(pi: int, id: String):
	var p := P(pi)
	if p.board.size() >= MAX_BOARD:
		return null
	var m := mk_minion(id, pi)
	m["via"] = "summon"   # 第一次畫出來時用召喚的進場（見 summon_in）
	p.board.append(m)
	quest_tick(pi, "summon")
	return m


func draw_card(pi: int) -> void:
	var p := P(pi)
	if p.deck.is_empty():
		p.fatigue += 1
		log_msg("%s的牌庫空了，餓肚子受到 %d 點傷害" % [who(pi), p.fatigue])
		damage(p.hero, p.fatigue)
		return
	var c = p.deck.pop_back()
	if DB.is_curse(str(c.id)):   # 冥紙：抽到就發動，不進手牌，然後再抽一張
		log_msg("%s抽到【%s】：受到 %d 點傷害，再抽一張" % [who(pi), DB.CARDS[c.id].name, DB.CURSE_DMG])
		float_text(p.hero.uid, "抽到%s！" % DB.CARDS[c.id].name, Color("c9a6ff"), "burn")
		toss_fx(pi, [str(c.id)], true)
		damage(p.hero, DB.CURSE_DMG)
		if p.hero.hp > 0:
			draw_card(pi)
		return
	if p.hand.size() >= MAX_HAND:
		log_msg("%s手牌滿了，【%s】被丟掉" % [who(pi), DB.CARDS[c.id].name])
		return
	p.hand.append(c)


## 把 n 張冥紙洗進 pi 的牌庫（隨機的位置）。
func curse_deck(pi: int, n: int) -> void:
	var p := P(pi)
	if n <= 0:
		return
	for i in n:
		p.deck.insert(randi_range(0, p.deck.size()), {uid = next_uid(), id = DB.CURSE_CARD})
	G["jinx"] = true
	log_msg("%s的牌庫被塞進 %d 張【%s】" % [who(pi), n, DB.CARDS[DB.CURSE_CARD].name])
	float_text(p.hero.uid, "牌庫被塞了 %d 張%s" % [n, DB.CARDS[DB.CURSE_CARD].name], Color("c9a6ff"), "steal")


## pi 的牌庫裡有幾張冥紙。
func curse_n(pi: int) -> int:
	if not G.get("jinx", false):
		return 0
	var n := 0
	for c in P(pi).deck:
		if DB.is_curse(str(c.id)):
			n += 1
	return n


## 現在是不是【深夜】（第 DB.NIGHT_ROUND 回合起，兩邊一起算）。
func is_night() -> bool:
	return not G.is_empty() and round_no() >= DB.NIGHT_ROUND


## 水池大亂：從對方的牌庫抽一張。對方的牌庫空了就照常抽自己的。
func draw_other(pi: int) -> void:
	var theirs: Array = P(1 - pi).deck
	if not theirs.is_empty():
		P(pi).deck.append(theirs.pop_back())   # 先移到自己牌庫最上面，再照平常的規則抽（手牌滿了一樣會丟掉）
	draw_card(pi)


# ---- 手氣：擲骰子 ----

## 試打時固定用這幾組點數：六種情況各試一遍，每一顆骰子的 1～6 都剛好出現一次，平均起來就是期望值。
const DRY_DICE := [[1, 2, 3, 4, 5, 6], [4, 1, 6, 3, 2, 5], [5, 3, 1, 6, 4, 2], [2, 6, 4, 1, 3, 5]]


func raw_die() -> int:
	if dry:
		dry_rolls += 1
		return DRY_DICE[(dry_rolls - 1) % DRY_DICE.size()][dry_case]
	if not dev_dice.is_empty():
		return int(dev_dice.pop_front())
	return randi_range(1, 6)


## 這一邊場上有幾個還活著、帶著某個欄位的手下（數字欄位就加總）。
func field_sum(pi: int, key: String) -> int:
	var n := 0
	for m in P(pi).board:
		if m.hp > 0 and DB.CARDS[m.id].has(key):
			n += int(DB.CARDS[m.id][key])
	return n


## pi 擲一顆骰子，回傳最後的點數：先算點數加成，3 點以下有機會重擲，每擲一次都會發動「擲骰時」的效果。
func roll_die(pi: int) -> int:
	var again := false
	while true:
		var raw := 6
		var v := 6
		if int(P(pi).get("loaded", 0)) > 0:   # 灌鉛骰子：這一次一定是 6 點，對手怎麼出千都沒用
			P(pi)["loaded"] = int(P(pi).loaded) - 1
		else:
			raw = raw_die()
			v = clampi(raw + field_sum(pi, "luck_up") - field_sum(1 - pi, "luck_down") + fld("luck"), 1, 6)
		log_msg("%s%s %d 點" % [who(pi), "重擲，擲出" if again else "擲出", v])
		quest_tick(pi, "dice")
		await dice_fx(pi, raw, v, again)
		for m in P(pi).board.duplicate():
			if m.hp > 0 and DB.CARDS[m.id].has("on_roll"):
				await run_effect(DB.CARDS[m.id].on_roll, pi, m, null, v)
		if v > 3 or int(P(pi).get("rerolls", 0)) >= field_sum(pi, "reroll"):
			return v
		P(pi)["rerolls"] = int(P(pi).get("rerolls", 0)) + 1
		again = true
	return 1


## 這個效果在擲出 roll 點時會不會發動（0 是還沒擲骰子：都會）。
func step_hits(e: Dictionary, roll: int) -> bool:
	return roll == 0 or (roll >= int(e.get("lo", 1)) and roll <= int(e.get("hi", 6)))


## 骰子停下來之後的演出：只有真的中的效果才放光球。list[from] 開始、到下一次擲骰子為止。
func roll_shots(list: Array, from: int, roll: int, pi: int, me, target) -> void:
	if quiet():
		return
	var hits: Array = []
	for i in range(from, list.size()):
		if DB.DICE_OPS.has(list[i].op):
			break
		if step_hits(list[i], roll) and cnt_times(list[i], pi) > 0:
			hits.append(list[i])
	if not hits.is_empty():
		render()
		await effect_fx(pi, hits, me.uid if me != null else DICE_AT[pi], target, me.uid if me != null else 0)


# ---- 三選一：亮出三張卡，挑一張放進手牌 ----

## 可以挑的卡（代號）。from 是 cards.gd 的 PICKS。任務卡開場就要在手上，挑不到。
func pick_pool(pi: int, from: String, list: Array = []) -> Array:
	var my := P(pi)
	if from == "list":   # 指定的卡：那個效果自己帶的名單
		return list.filter(func(id) -> bool: return DB.CARDS.has(str(id)) and DB.CARDS[str(id)].type != "quest")
	if from == "deck":
		var mine: Array = []
		for c in my.deck:
			if not mine.has(c.id) and DB.CARDS[c.id].type != "quest" and not DB.is_curse(str(c.id)):
				mine.append(c.id)
		return mine
	var hid := str(my.hero_id)
	var foe := str(P(1 - pi).hero_id)
	var key := "%s|%s|%s|%d" % [from, hid, foe, DB.CARDS.size()]
	if not pick_cache.has(key):
		pick_cache[key] = DB.pool().filter(func(id: String) -> bool:
			var d: Dictionary = DB.CARDS[id]
			if d.type == "quest":
				return false
			if from == "foe":
				return d.get("cls", "") == foe
			if not DB.usable(id, hid):
				return false
			match from:
				"own":
					return d.get("cls", "") == hid
				"cheap":
					return int(d.cost) <= 2
				"big":
					return int(d.cost) >= 6
				"rare":
					return DB.rar_of(id) >= 2
			return d.type == from)
	return pick_cache[key]


## 電腦怎麼挑：稀有、費用高的比較強，但太貴、短時間出不了的要扣分。
func pick_score(pi: int, id: String) -> float:
	var d: Dictionary = DB.CARDS[id]
	var late := maxi(0, int(d.cost) - int(P(pi).max_coins) - 2)
	return DB.rar_of(id) * 0.9 + minf(d.cost, 7.0) * 0.55 - late * 0.8 - (2.0 if d.type == "field" else 0.0) + randf() * 0.5


## 這次的三選一是不是由真人來挑。對手的回合跳出來的（暗招翻開、手下陣亡、任務完成…）也是自己挑，
## 對手那邊停下來等；連線對戰限 NET_PICK_SEC 秒。
func pick_by_hand(pi: int) -> bool:
	if dry or fast_sim or G.phase != "play":
		return false
	if int(G.active) == pi:
		return not bot_turn and (pi == 0 or net_mode == "host")
	if pi == 0:
		return not auto_me and net_mode != "guest"
	return net_mode == "host"


func do_pick(pi: int, from: String, list: Array = [], pname: String = "") -> void:
	var my := P(pi)
	var ids: Array = pick_pool(pi, from, list).duplicate()
	if ids.is_empty() or my.hand.size() >= MAX_HAND:
		float_text(my.hero.uid, "沒有卡可以挑" if ids.is_empty() else "手牌滿了", CREAM)
		return
	var got: String = ids.pick_random()
	if not dry:
		ids.shuffle()
		ids = ids.slice(0, 3)
		if ids.size() > 1 and pick_by_hand(pi):
			got = await ask_pick(pi, ids, from, pname)
		else:
			got = ids[0]
			for id in ids:
				if pick_score(pi, id) > pick_score(pi, got):
					got = id
	var card: Dictionary = {uid = next_uid(), id = got}
	if from == "deck":
		for c in my.deck:
			if c.id == got:
				card = c
				break
		erase_uid(my.deck, card.uid)
	my.hand.append(card)
	note_did(pi, "pick")
	float_text(my.hero.uid, "挑到一張牌", PICK, "steal")
	log_msg("%s從三張卡裡挑了一張" % who(pi))


## 直接蓋下一張暗招：from_deck 從自己的牌庫拿，不然隨機挑一張這位攤販能用的。同名的和蓋滿了就不行。
func put_secret(pi: int, from_deck: bool) -> void:
	var p := P(pi)
	if not p.has("secrets"):
		p["secrets"] = []
	if p.secrets.size() >= DB.MAX_SECRETS:
		float_text(p.hero.uid, "暗招蓋滿了", CREAM)
		return
	var have: Array = p.secrets.map(func(s: Dictionary) -> String: return DB.base_of(str(s.id)))
	var ids: Array = []
	if from_deck:
		for c in p.deck:
			if DB.CARDS[c.id].type == "secret" and not have.has(DB.base_of(str(c.id))):
				ids.append(c)
	else:
		ids = pick_pool(pi, "secret").filter(func(id: String) -> bool: return not have.has(DB.base_of(id)))
	if ids.is_empty():
		float_text(p.hero.uid, "沒有暗招可以蓋", CREAM)
		return
	var got = ids.pick_random()
	var id := str(got if got is String else got.id)
	if not (got is String):
		erase_uid(p.deck, got.uid)
	p.secrets.append({uid = next_uid(), id = id})
	quest_tick(pi, "secret")
	note_did(pi, "secret")
	if not dry:
		log_msg("%s蓋下一張暗招" % who(pi))
		await secret_set_fx(pi, id, char_pos(p.hero.uid))
		render()


## 停下來等這一邊挑一張。對局被放棄的話，流程就停在這裡。
func ask_pick(pi: int, ids: Array, from: String, pname: String = "") -> String:
	var gid := game_id
	pick_seq += 1
	pick_got = ""
	pick_peek = false
	pick_left = NET_PICK_SEC if (net_mode == "host" and pi != int(G.active)) else -1.0
	G["offer"] = {pi = pi, ids = ids, n = pick_seq, from = from}
	if pname != "":
		G.offer["pname"] = pname
	render()
	if pi == 0:
		show_pick()
	while pick_got == "":
		await get_tree().process_frame
		if gid != game_id or G.is_empty():
			await never
		if G.over != "":
			pick_got = ids[0]
	G.erase("offer")
	pick_left = -1.0
	pick_layer.visible = false
	snap_dirty = true
	return pick_got


## 挑第 i 張。連線的訪客要把選擇傳給房主。
## 累積「翻開幾次暗招、完成幾張任務、三選一幾次」（成就和稱號用）。
func trick_stat(pi: int, key: String) -> void:
	if pi == 0 and meta_on and not dry and not sim and not bot_turn:
		prof.stats[key] = int(prof.stats[key]) + 1


func choose_pick(i: int) -> void:
	var of: Dictionary = G.get("offer", {})
	if of.is_empty() or int(of.pi) != 0 or i < 0 or i >= of.ids.size():
		return
	snd("card_pick")
	pick_layer.visible = false
	if net_mode == "guest":
		pick_sent = int(of.n)
		act_seq += 1
		pending_ms = Time.get_ticks_msec()
		pending_act = {t = "act", n = act_seq, k = "pick", u = i, x = int(of.n)}
		net_send(pending_act.duplicate())
	else:
		pick_got = str(of.ids[i])
	trick_stat(0, "picks")


func _pick_peek() -> void:
	pick_peek = not pick_peek
	show_pick()


func show_pick() -> void:
	var of: Dictionary = G.get("offer", {})
	if of.is_empty() or int(of.pi) != 0:
		pick_layer.visible = false
		return
	clear_keep_bg(pick_layer)
	(pick_layer.get_child(0) as ColorRect).color.a = 0.0 if pick_peek else 0.86
	style_button(mk_button(pick_layer, Rect2(W / 2 - 110, 560, 220, 52), "回來挑卡" if pick_peek else "先看一下場面", 19, _pick_peek),
		COIN if pick_peek else Color("c9c2dd"))
	pick_layer.visible = true
	if pick_peek:
		return
	label(pick_layer, Rect2(0, 92, W, 60), "三選一", 48, PICK, true)
	label(pick_layer, Rect2(0, 152, W, 28), "%s：點一張放進手牌%s" % [str(of.get("pname", DB.PICKS.get(str(of.get("from", "")), "挑一張卡"))),
		"（對手的回合先停著等你）" if int(G.active) != 0 else ""], 18, CREAM)
	pick_clock_lbl = label(pick_layer, Rect2(0, 178, W, 24), "", 15, Color("ff8a8a"))
	clock_show()
	var k := 1.85
	var sz := CARD_SIZE * k
	var n: int = of.ids.size()
	var x := (W - n * sz.x - (n - 1) * 44.0) / 2
	pick_nodes.clear()
	for i in n:
		var id := str(of.ids[i])
		var card := make_card(id, k, NO_COLOR, fancy_in_game(id))
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		pick_layer.add_child(card)
		card.position = Vector2(x, 204)
		pick_nodes.append(card)
		card.mouse_entered.connect(func() -> void:
			snd("card_hover", 0.6)
			card.scale = Vector2(1.06, 1.06))
		card.mouse_exited.connect(func() -> void: card.scale = Vector2.ONE)
		card.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				choose_pick.call_deferred(i))
		if speed > 0.0 and not sim:
			card.modulate.a = 0.0
			var tw := card.create_tween().set_parallel(true)
			tw.tween_property(card, "modulate:a", 1.0, 0.2).set_delay(i * 0.08)
			tw.tween_property(card, "position:y", 204.0, 0.28).from(250.0).set_delay(i * 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		x += sz.x + 44.0


# ---- 暗招：P(pi).secrets = [{uid, id}]，蓋著放，輪到對手時才會翻開 ----

func secrets_of(pi: int) -> Array:
	return P(pi).get("secrets", [])


## 現在輪到的人做了 k 這件事：另一邊有對應的暗招就翻開。trig 是做這件事的手下（沒有就是 null），card 是那張牌。
## 回傳這件事有沒有被破解。翻開之後的陣亡由呼叫的地方結算。電腦在心裡試打時不會翻（它不知道有什麼）。
func spring(k: String, trig = null, card: String = "") -> bool:
	if dry or G.is_empty() or G.over != "" or G.phase != "play" or int(G.active) < 0:
		return false
	var pi: int = 1 - int(G.active)
	var stopped := false
	for s in secrets_of(pi).duplicate():
		var d: Dictionary = DB.CARDS[s.id]
		if d.secret.k != k:
			continue
		if stopped or G.over != "" or (trig != null and (trig.hp <= 0 or find_char(trig.uid) == null)):
			break
		erase_uid(P(pi).secrets, s.uid)
		trick_stat(pi, "secret_flips")
		log_msg("%s的暗招【%s】翻開了" % [who(pi), d.name])
		add_history({pi = pi, kind = "flip", img = s.id, card = s.id, bg = DB.CLS_COLOR[d.get("cls", "neutral")], name = d.name, tgt = target_desc(trig)})
		render()
		net_fx({k = "flip", pi = 1 - pi, id = s.id})
		await trick_show(pi, s.id, "暗招發動！", SECRET_C, secret_spot(pi, 0))
		trig_stop = false
		trig_card = card
		await effect_fx(pi, d.play, "hero%d" % pi, trig)
		await run_effect(d.play, pi, null, trig)
		note_did(pi, "flip")
		stopped = stopped or trig_stop
		trig_stop = false
		render()
		await wait(0.4)
		await flip_followers(pi)
	return stopped


## 這一邊的暗招翻開（或直接發動）了：場上有【暗招翻開】的手下跟著發動。
func flip_followers(pi: int) -> void:
	for m in P(pi).board.duplicate():
		if m.hp > 0 and DB.CARDS[m.id].has("on_flip") and G.over == "":
			float_text(m.uid, "暗招翻開！", Color("d9c2ff"), "buff")
			await run_effect(DB.CARDS[m.id].on_flip, pi, m, null)
			render()
			await wait(0.3)


## 場上有沒有讓暗招直接發動的手下（夜市樁腳俠）。
func secret_now(pi: int) -> bool:
	return P(pi).board.any(func(m: Dictionary) -> bool: return m.hp > 0 and DB.CARDS[m.id].get("secret_now", false))


## 夜市樁腳俠在場上時打出的暗招：不用蓋，當作條件已經滿足，馬上發動。
## 要對象的效果（攻擊的手下、打出的手下）隨機挑一個敵方手下；要複製的牌從對手的手牌隨機複製一張；「讓那件事失效」沒有東西可以擋，就沒作用。
func instant_secret(pi: int, id: String) -> void:
	var d: Dictionary = DB.CARDS[id]
	var foes: Array = P(1 - pi).board.filter(func(m: Dictionary) -> bool: return m.hp > 0)
	var trig = null if foes.is_empty() else foes.pick_random()
	var foe_hand: Array = P(1 - pi).hand
	quest_tick(pi, "secret")
	if not dry:
		trick_stat(pi, "secret_flips")
		log_msg("%s的暗招【%s】直接發動" % [who(pi), d.name])
		render()
		net_fx({k = "flip", pi = 1 - pi, id = id})
		await trick_show(pi, id, "暗招直接發動！", SECRET_C, char_pos(P(pi).hero.uid))
	trig_stop = false
	trig_card = "" if foe_hand.is_empty() else str(foe_hand.pick_random().id)
	if not dry:
		await effect_fx(pi, d.play, "hero%d" % pi, trig)
	await run_effect(d.play, pi, null, trig)
	note_did(pi, "secret")   # 直接發動也算設下過、翻開過（這一張自己的效果不算自己）
	note_did(pi, "flip")
	trig_stop = false
	trig_card = ""
	render()
	if not dry:
		await wait(0.4)
	await flip_followers(pi)


## 英雄要倒下的時候，有對應的暗招就先留 1 點生命。
func last_stand() -> void:
	if dry or G.phase != "play" or int(G.active) < 0:
		return
	var pi: int = 1 - int(G.active)
	if P(pi).hero.hp <= 0 and secrets_of(pi).any(func(s: Dictionary) -> bool: return DB.CARDS[s.id].secret.k == "low_hp"):
		P(pi).hero.hp = 1
		await spring("low_hp")


## 暗招的小圓牌在畫面上的位置。
func secret_spot(pi: int, i: int) -> Vector2:
	return (hero_boxes[pi] as Control).position + Vector2(secret_x(maxi(secrets_of(pi).size(), i + 1), i) + 15.0, 19.0)


## 第 i 個暗招小圓牌的左邊（從頭像往左排）。蓋到 6 個時排密一點，才不會超出攤販名字那一欄。
func secret_x(count: int, i: int) -> float:
	return 146.0 - i * (34.0 if count <= 5 else 27.0)


func secret_set_fx(pi: int, id: String, from: Vector2) -> void:
	net_fx({k = "secret", pi = 1 - pi, id = id if pi == 1 else ""})   # 對手設下的不告訴他是哪一張
	if quiet():
		return
	snd("card_play", 0.9, 0.8, 0.06)
	var to := secret_spot(pi, maxi(0, secrets_of(pi).size() - 1))
	if pi == 0 and DB.CARDS.has(id):
		var card := fly_card(id, from, 1.0)
		await move_card(card, SHOW_RECT.get_center(), 1.4, 0.2)
		await wait(0.25)
		card.create_tween().tween_property(card, "modulate:a", 0.0, 0.1 * speed).set_delay(0.2 * speed)
		await move_card(card, to, 0.25, 0.28)
		if is_instance_valid(card):
			card.queue_free()
	else:
		var back := card_back(fx, from - Vector2(29, 42))
		back.z_index = 30
		var tw := back.create_tween().set_parallel(true)
		tw.tween_property(back, "position", to - Vector2(29, 42), 0.45 * speed).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(back, "scale", Vector2(0.4, 0.4), 0.45 * speed)
		tw.tween_property(back, "rotation", TAU, 0.45 * speed)
		await wait(0.45)
		if is_instance_valid(back):
			back.queue_free()
	ring(to, SECRET_C, 10.0, 60.0, 0.35, 6.0)
	burst(to, SECRET_C, feel_bits(FB_M, 0.5), 160.0, 0.5, 5.0, 60.0)
	fx_note("%s設下一個暗招" % who(pi), hero_boxes[pi].position.y + (-44.0 if pi == 0 else 116.0), Color("d9c2ff"))


## 畫面中間一行會自己消失的字。
func fx_note(text: String, y: float, col: Color) -> void:
	var note := label(fx, Rect2(0, y, W, 34), text, 22, col, true)
	note.add_theme_constant_override("outline_size", 10)
	note.add_theme_color_override("font_outline_color", Color("1a1020"))
	note.z_index = 31
	var tw := note.create_tween()
	tw.tween_interval(0.9 * maxf(speed, 0.2))
	tw.tween_property(note, "modulate:a", 0.0, 0.3)
	tw.tween_callback(note.queue_free)


## 暗招翻開、任務完成的大畫面：卡片從 from 飛到中間，標題蹦出來。
func trick_show(pi: int, id: String, title_text: String, col: Color, from: Vector2) -> void:
	if quiet() or not DB.CARDS.has(id):
		return
	var mid := Vector2(W / 2, H / 2 - 6)
	var veil := ColorRect.new()
	veil.color = Color(0.03, 0.02, 0.08, 0.0)
	veil.size = Vector2(W, H)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx.add_child(veil)
	veil.create_tween().tween_property(veil, "color:a", 0.6, 0.2 * speed)
	if col == SECRET_C:
		snd("secret_flip")           # 暗招翻開有自己的聲音
	else:
		snd("legend_enter", 0.8)     # 任務完成：大場面的亮相
	var card := fly_card(id, from, 0.25)
	card.rotation = -0.6
	card.create_tween().tween_property(card, "rotation", 0.0, 0.35 * speed).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await move_card(card, mid, 1.7, 0.35, Tween.TRANS_BACK)
	flash(col, 0.3, 0.3)
	ring(mid, col, 60.0, 420.0, 0.5, 12.0)
	feedback(FB_L, mid, col, 0.2, true, 220.0)
	var title := label(fx, Rect2(0, mid.y - 234, W, 60), title_text, 44, col.lightened(0.35), true)
	var sub := label(fx, Rect2(0, mid.y + 160, W, 40), "%s的【%s】" % [who(pi), DB.CARDS[id].name], 25, CREAM, true)
	for l in [title, sub]:
		l.add_theme_constant_override("outline_size", 13)
		l.add_theme_color_override("font_outline_color", Color("1a1020"))
		l.z_index = 31
	title.pivot_offset = Vector2(W / 2, 30)
	title.scale = Vector2(1.6, 1.6)
	title.create_tween().tween_property(title, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await wait(1.0)
	for n in [title, sub, veil, card]:
		fade_free(n)


# ---- 本場紀錄：P(pi).did = {代號: 這一局做過幾次}。代號和說明在 cards.gd 的 COUNTS ----

## 這幾項跟任務算的是同一件事，quest_tick() 會順便記。暗招、法術、手下、能力要等那張牌結算完才記（自己不算），所以另外記。
const DID_WITH_QUEST := ["attack", "heal", "freeze", "steal", "dice"]


## pi 做了 n 次 k 這件事。電腦在心裡試打時也照記（試打用的是複製出來的局面）。
func note_did(pi: int, k: String, n: int = 1) -> void:
	if n <= 0 or G.is_empty() or pi < 0 or pi > 1:
		return
	var p := P(pi)
	if not p.has("did"):
		p["did"] = {}
	p.did[k] = int(p.did.get(k, 0)) + n


func did_n(pi: int, k: String) -> int:
	return int(P(pi).get("did", {}).get(k, 0))


## 這個效果現在算幾份：沒寫 cnt 的固定 1 份；per 是每做過幾次算一份（cap 是上限）；need 是做過幾次以上才有 1 份。0 就是不發動。
func cnt_times(e: Dictionary, pi: int) -> int:
	if e.get("night", false) and not is_night():
		return 0   # 【深夜】才發動的效果
	if not e.has("cnt"):
		return 1
	var have := did_n(pi, str(e.cnt))
	if e.has("need"):
		return 1 if have >= int(e.need) else 0
	var k: int = have / maxi(1, int(e.get("per", 1)))
	return mini(k, int(e.cap)) if int(e.get("cap", 0)) > 0 else k


## 手牌上的小標：這張卡看本場紀錄的第一個效果現在算幾份（「×3」），或離門檻還差多少（「2/3」）。
## 回傳 [字, 現在有沒有效果]；不看紀錄的卡回傳空陣列。
func cnt_chip(id: String, pi: int) -> Array:
	var d: Dictionary = DB.CARDS[id]
	for key in DB.TRIGGER_KEYS:
		var eff = d.get(key, [])
		for e in (eff if eff is Array else [eff]):
			if e.has("cnt"):
				var text: String = ("%d/%d" % [mini(did_n(pi, str(e.cnt)), int(e.need)), int(e.need)]) if e.has("need") else "×%d" % cnt_times(e, pi)
				return [text, cnt_times(e, pi) > 0]
	if DB.has_night(d):   # 有【深夜】效果的卡：深夜了就亮起來
		return ["深夜", is_night()]
	return []


# ---- 任務：P(pi).quest = {id, n 累積了多少}；完成的次數記在 qdone ----

func quest_goal(id: String) -> int:
	return int(DB.CARDS[id].quest.n)


## pi 做了 n 次 k 這件事。獎勵等動作結算時（resolve_deaths）再發。
func quest_tick(pi: int, k: String, n: int = 1) -> void:
	if DID_WITH_QUEST.has(k):
		note_did(pi, k, n)
	var q: Dictionary = P(pi).get("quest", {})
	if n <= 0 or q.is_empty() or DB.CARDS[q.id].quest.k != k:
		return
	q.n = mini(int(q.n) + n, quest_goal(q.id))


func quest_pay() -> void:
	for i in 2:
		var pi: int = i if int(G.active) <= 0 else 1 - i   # 輪到的人先
		var q: Dictionary = P(pi).get("quest", {})
		if q.is_empty() or int(q.n) < quest_goal(q.id) or G.over != "":
			continue
		var d: Dictionary = DB.CARDS[q.id]
		P(pi)["quest"] = {}
		P(pi)["qdone"] = int(P(pi).get("qdone", 0)) + 1
		if not dry:
			trick_stat(pi, "quest_cards")
			log_msg("%s完成任務【%s】" % [who(pi), d.name])
			add_history({pi = pi, kind = "quest", img = q.id, card = q.id, bg = DB.CLS_COLOR[d.get("cls", "neutral")], name = d.name, tgt = {}})
			render()
			net_fx({k = "qdone", pi = 1 - pi, id = q.id})
			await trick_show(pi, q.id, "任務完成！", GOLD, (hero_boxes[pi] as Control).position + QUEST_AT.get_center())
			await effect_fx(pi, d.play, "hero%d" % pi, null)
		await run_effect(d.play, pi, null, null)
		note_did(pi, "quest")
		render()
		await wait(0.4)


## 開場的手牌裡一定有任務卡：牌庫裡有的話，換到手牌的第一張。
func quest_to_hand(pi: int) -> void:
	var p := P(pi)
	if p.hand.is_empty() or DB.type_in(p.hand.map(func(c: Dictionary) -> String: return str(c.id)), "quest") != "":
		return
	for i in p.deck.size():
		if DB.CARDS[p.deck[i].id].type == "quest":
			var c: Dictionary = p.deck[i]
			p.deck[i] = p.hand[0]
			p.hand[0] = c
			return


## 電腦怎麼估自己的暗招和任務：蓋著的暗招大概值它的費用再多一點；任務做得越多越值錢。
func trick_value(pi: int) -> float:
	var v := 0.0
	for s in secrets_of(pi):
		v += 1.7 + 1.15 * int(DB.CARDS[s.id].cost) if DB.CARDS.has(s.id) else 3.5
	var q: Dictionary = P(pi).get("quest", {})
	if not q.is_empty():
		v += 3.0 + 6.0 * int(q.n) / float(quest_goal(q.id))
	return v + 9.0 * int(P(pi).get("qdone", 0))


## 這個蓋著的暗招，畫面上能不能照著畫出來：只有自己的可以。
## 對手的只看得到有幾個（打電腦時這裡拿得到真的代號，不能照著畫）。
func secret_known(pi: int, id: String) -> bool:
	return pi == 0 and DB.CARDS.has(id)


## 攤販頭像左邊的暗招、能力右邊的任務進度。
func render_tricks(pi: int, box: Control) -> void:
	var list: Array = secrets_of(pi)
	for i in list.size():
		var id := str(list[i].id)
		var known: bool = secret_known(pi, id)
		var c := plain(box, Rect2(secret_x(list.size(), i), 4, 30, 30), Control.MOUSE_FILTER_STOP)
		panel(c, Rect2(0, 0, 30, 30), sb(Color("3b2163"), SECRET_C, 3, 15, Color(SECRET_C, 0.6), 6))
		if known:
			art_node(c, Rect2(4, 4, 22, 22), id, "", 12)
		else:
			label(c, Rect2(0, -1, 30, 30), "?", 20, Color("ecdcff"), true)
		var tip := func() -> void:
			if known:
				show_preview(id, c, "side", NO_COLOR, "你設下的暗招")
			else:
				show_tip(c, "對手的暗招", "蓋著的，看不到是哪一張。你做了那件事它就會翻開。")
		c.mouse_entered.connect(tip)
		c.mouse_exited.connect(hide_preview)
		c.gui_input.connect(func(ev: InputEvent) -> void:
			if touch_mode and ev is InputEventMouseButton and ev.pressed:
				tip.call())
	var q: Dictionary = P(pi).get("quest", {})
	if q.is_empty() or not DB.CARDS.has(str(q.id)):
		return
	var goal := quest_goal(q.id)
	var t := plain(box, QUEST_AT, Control.MOUSE_FILTER_STOP)
	panel(t, Rect2(Vector2.ZERO, QUEST_AT.size), sb(Color("f3dfa8"), Color("b8860b"), 3, 8, Color(0, 0, 0, 0.45), 5))
	art_node(t, Rect2(11, 4, 44, 44), q.id, "", 26)
	bar(t, Rect2(7, 49, QUEST_AT.size.x - 14, 6), float(q.n) / goal, Color("3fa34d"))
	label(t, Rect2(0, 54, QUEST_AT.size.x, 20), "%d/%d" % [int(q.n), goal], 13, INK, true)
	var show_q := func() -> void: show_preview(str(q.id), t, "side", NO_COLOR, "%s的任務　%d／%d" % [who(pi), int(q.n), goal])
	t.mouse_entered.connect(show_q)
	t.mouse_exited.connect(hide_preview)
	t.gui_input.connect(func(ev: InputEvent) -> void:
		if touch_mode and ev is InputEventMouseButton and ev.pressed:
			show_q.call())


## 執行一串效果。roll：已經擲出來的點數（0 是還沒擲）。只有擲骰子和三選一會停下來等，其他效果都是馬上完成。
func run_effect(eff, pi: int, me, target, roll: int = 0) -> void:
	var list: Array = eff if eff is Array else [eff]
	var my := P(pi)
	var en := P(1 - pi)
	var told: Array = []   # 這一串裡已經報過數字的本場紀錄
	for step_i in list.size():
		var e: Dictionary = list[step_i]
		if e.op == "roll":
			roll = await roll_die(pi)
			await roll_shots(list, step_i + 1, roll, pi, me, target)
			continue
		if e.op == "duel":
			var mine: int = await roll_die(pi)
			var theirs: int = await roll_die(1 - pi)
			roll = 6 if mine >= theirs else 1
			log_msg("%s比點數%s了（%d 比 %d）" % [who(pi), "贏" if roll == 6 else "輸", mine, theirs])
			float_text(my.hero.uid, "比贏了！" if roll == 6 else "比輸了…", PICK if roll == 6 else Color("c9b8d8"))
			await roll_shots(list, step_i + 1, roll, pi, me, target)
			continue
		if e.op == "triple":
			var faces: Array = []
			for k in 3:
				faces.append(await roll_die(pi))
			roll = 1
			for f in faces:
				roll = maxi(roll, faces.count(f))
			if dry and roll == 1:
				roll = [1, 1, 1, 2, 2, 2][dry_case]   # 固定的試擲點數湊不出同點：照真正的機率（大約一半）補上
			if not dry:
				log_msg("%s擲出 %d、%d、%d" % [who(pi), faces[0], faces[1], faces[2]])
				float_text(my.hero.uid, ["", "都不一樣…", "兩顆同點！", "豹子！"][roll], PICK if roll > 1 else Color("c9b8d8"))
			await roll_shots(list, step_i + 1, roll, pi, me, target)
			continue
		if not step_hits(e, roll):
			continue
		if e.get("night", false) and not is_night():
			continue   # 【深夜】才發動的效果：還沒到
		if e.has("cnt"):   # 看本場紀錄：算出幾份，數字乘上去；一份都沒有就跳過
			var k := cnt_times(e, pi)
			if not dry and (k > 0 or me == null) and not told.has(e.cnt):
				told.append(e.cnt)   # 同一項紀錄只報一次
				var info: Dictionary = DB.COUNTS[e.cnt]
				float_text(me.uid if me != null else my.hero.uid, "%s %d %s" % [info.label, did_n(pi, str(e.cnt)), info.unit], PICK if k > 0 else CREAM)
			if k <= 0:
				continue
			if e.has("per"):
				e = e.duplicate()
				var rolled_arg := str(e.get("dice", "")) if roll > 0 else ""
				if rolled_arg != "":   # 數字是擲出來的：先換成點數再乘
					e[rolled_arg] = roll
					e.erase("dice")
				for a in DB.PER_ARGS.get(e.op, []):
					e[a] = int(e[a]) * k
		var by_dice: String = e.get("dice", "") if roll > 0 else ""
		var n: int = roll if by_dice == "n" else int(e.get("n", 0))
		if e.get("spell", false):
			n = sdmg(pi, n)
		match e.op:
			"gain_coin":
				my.coins += n
			"draw":
				for i in n:
					draw_card(pi)
			"guest":
				for i in n:
					guest_card(pi)
			"age":   # 守甕阿婆：之前的回合就在場上的其他友方手下各 +a/+h（這回合才上場的不算）
				for m in my.board:
					if (me == null or m.uid != me.uid) and m.hp > 0 and int(m.get("born", -1)) < int(G.turn):
						buff(m, e.a, e.h)
			"gust":   # 米粉當家：一個隨機的敵方手下吹回手牌，再抽牌
				var blown: Array = en.board.filter(func(m: Dictionary) -> bool: return m.hp > 0)
				if not blown.is_empty():
					var gone_one: Dictionary = blown.pick_random()
					await shot_fx(fx_src(pi, me), gone_one.uid, DB.shot_of(e))
					bounce(gone_one)
				for i in n:
					draw_card(pi)
			"feed":   # 米干老班長：其他手下生命 +n，英雄回復 n 的兩倍
				for m in my.board:
					if me == null or m.uid != me.uid:
						buff(m, 0, n)
				heal(my.hero, n * 2)
			"damage_target":
				damage(target, n, me)
			"damage_enemy_minions":
				for m in en.board.duplicate():
					damage(m, n, me)
			"damage_all_enemies":
				damage(en.hero, n, me)
				for m in en.board.duplicate():
					damage(m, n, me)
			"damage_enemy_hero":
				damage(en.hero, n, me)
			"damage_random_enemy":
				var hits: int = roll if by_dice == "times" else int(e.get("times", 1))
				for i in hits:   # 一下一下丟：飛到了才扣血
					var pool: Array = [en.hero]
					for m in en.board:
						if m.hp > 0:
							pool.append(m)
					var prey: Dictionary = pool.pick_random()
					await shot_fx(fx_src(pi, me), prey.uid, DB.shot_of(e), 0.16 if hits > 6 else 0.24)
					damage(prey, n, me)
					if hits > 1 and not quiet():
						render()
			"damage_all_minions":
				for m in all_minions():
					damage(m, n, me)
			"damage_random_minion":
				var alive: Array = en.board.filter(func(m: Dictionary) -> bool: return m.hp > 0)
				if not alive.is_empty():
					var shot_at: Dictionary = alive.pick_random()
					await shot_fx(fx_src(pi, me), shot_at.uid, DB.shot_of(e))
					damage(shot_at, n, me)
			"damage_own_others":
				for m in my.board.duplicate():
					if me == null or m.uid != me.uid:
						damage(m, n, me)
			"buff_self":
				buff(me, e.a, e.h)
			"buff_dolls":
				for m in my.board:
					if m.hp > 0 and DB.CARDS[m.id].has("doll") and (me == null or m.uid != me.uid):
						buff(m, e.a, e.h)
			"load_dice":
				my["loaded"] = int(my.get("loaded", 0)) + n
				float_text(my.hero.uid, "接下來 %d 次必定 6 點" % my.loaded, PICK, "dice")
			"destroy_random":
				var prey: Array = en.board.filter(func(m: Dictionary) -> bool: return m.hp > 0)
				prey.shuffle()
				for m in prey.slice(0, n):
					await shot_fx(fx_src(pi, me), m.uid, DB.shot_of(e))
					destroy(m)
			"destroy_enemies":
				for m in en.board:
					if m.hp > 0:
						destroy(m)
			"pick":
				await do_pick(pi, str(e.get("from", "minion")), e.get("ids", []), str(e.get("pname", DB.PICK_NAME)) if e.has("ids") else "")
				render()
			"copy_trig":
				if DB.CARDS.has(trig_card) and my.hand.size() < MAX_HAND:
					my.hand.append({uid = next_uid(), id = trig_card})
					float_text(my.hero.uid, "複製了一張牌", Color("c9a6ff"), "steal")
					quest_tick(pi, "steal")
			"negate":
				trig_stop = true
				float_text(target.uid if target != null else en.hero.uid, "沒效！", Color("d9c2ff"), "block")
			"max_coins":
				if my.max_coins < mini(n, MAX_COINS):
					my.max_coins = mini(n, MAX_COINS)
					float_text(my.hero.uid, "銅板上限 %d" % my.max_coins, PICK, "coin")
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
					var cold_one: Dictionary = warm.pick_random()
					await shot_fx(fx_src(pi, me), cold_one.uid, DB.shot_of(e))
					freeze(cold_one, pi)
			"damage_frozen_enemies":
				for t in [en.hero] + en.board.duplicate():
					if is_frozen(t):
						damage(t, n, me)
			"thaw_target":
				if is_frozen(target):
					target.frozen = 0
					float_text(target.uid, "解凍", PICK, "thaw")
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
					await shot_fx(fx_src(pi, me), got.uid, DB.shot_of(e), 0.34)
					erase_uid(en.board, got.uid)
					got.owner = pi
					got.sick = true
					got.attacks_left = 1
					my.board.append(got)
					float_text(got.uid, "被撈走了！", Color("c9a6ff"), "steal")
					log_msg("%s把【%s】撈了過去" % [who(pi), DB.CARDS[got.id].name])
			"heal_target":
				heal(target, n, pi)
			"heal_hero":
				heal(my.hero, n)
			"summon":
				for i in (roll if by_dice == "count" else int(e.get("count", 1))):
					summon(pi, e.id)
				snd("summon", 0.9, 1.0, 0.08)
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
					float_text(target.uid, "攻擊力變 %d" % n, Color("c9a6ff"), "debuff")
			"steal_hand":
				for i in n:
					if not steal(pi, false):
						break
					await shot_fx("hand%d" % (1 - pi), "hand%d" % pi, "cardback", 0.24)   # 卡背飛過來：對手看不到是哪一張
			"steal_deck":
				for i in n:
					if not steal(pi, true):
						break
					await shot_fx("deck%d" % (1 - pi), "hand%d" % pi, "cardback", 0.24)
			"copy_deck":
				var real: Array = en.deck.filter(func(x: Dictionary) -> bool: return not DB.is_curse(str(x.id)))   # 冥紙複製不到
				for i in n:
					if real.is_empty() or my.hand.size() >= MAX_HAND:
						break
					my.hand.append({uid = next_uid(), id = real.pick_random().id})
					float_text(my.hero.uid, "撈到一張牌", Color("c9a6ff"), "steal")
					await shot_fx("deck%d" % (1 - pi), "hand%d" % pi, "copy", 0.24)   # 複製的是淡淡的分身
					quest_tick(pi, "steal")
					log_msg("%s複製了%s牌庫裡的一張牌" % [who(pi), who(1 - pi)])
			"discard_all":
				discard_cards(pi, my.hand.size())
			"discard":
				discard_cards(pi, n)
			"burn_deck":
				burn_deck(1 - pi, n)
			"curse":
				await curse_fx(pi, me, n, DB.shot_of(e))
				curse_deck(1 - pi, n)
			"give_card":
				var gid := str(e.get("id", ""))
				if DB.CARDS.has(gid):
					if my.hand.size() >= MAX_HAND:
						float_text(my.hero.uid, "手牌滿了", CREAM)
					else:
						my.hand.append({uid = next_uid(), id = gid})
						float_text(my.hero.uid, "拿到【%s】" % DB.CARDS[gid].name, PICK, "steal")
						log_msg("%s拿到一張【%s】" % [who(pi), DB.CARDS[gid].name])
			"set_secret":
				for i in n:
					await put_secret(pi, true)
			"random_secret":
				for i in n:
					await put_secret(pi, false)
			"secret_buff":
				var k := secrets_of(pi).size()
				if me != null and k > 0:
					buff(me, e.a * k, e.h * k)
			"freeze_target":
				freeze(target, pi)
			"freeze_enemies":
				for t in [en.hero] + en.board:
					freeze(t, pi)
			"coin_if":
				if cond_ok(str(e.get("cond", "")), pi, me):
					my.coins += n
					float_text(my.hero.uid, "銅板 +%d" % n, PICK, "coin")
			_:
				push_warning("未知的效果：%s" % str(e.op))


func resolve_deaths() -> void:
	for guard in 20:
		await last_stand()
		await quest_pay()
		var dead: Array = []
		for m in all_minions():
			if m.hp <= 0:
				dead.append(m)
		if dead.is_empty():
			break
		render()
		for m in dead:
			death_fx(m.uid, m.id)
			tally(1 - m.owner, "kills", 1)
			note_did(m.owner, "died")
			note_did(1 - m.owner, "kill")
			if m.owner == 1:
				meta_event("kill")
		if speed > 0.0:
			for m in dead:
				if nodes.has(m.uid):
					var n: Control = nodes[m.uid]
					var tw := create_tween().set_parallel(true)
					tw.tween_property(n, "modulate:a", 0.0, 0.34 * speed)
					tw.tween_property(n, "scale", Vector2(0.6, 0.6), 0.34 * speed)
		await wait(0.4)
		var spots := {}   # 九條命：記住原本站的位置，復活時站回去
		for m in dead:
			spots[m.uid] = P(m.owner).board.find(m)
			erase_uid(P(m.owner).board, m.uid)
			log_msg("【%s】陣亡" % DB.CARDS[m.id].name)
		render()
		for m in dead:
			var d: Dictionary = DB.CARDS[m.id]
			if d.has("deathrattle"):
				await run_effect(d.deathrattle, m.owner, m, null)
				render()
				await wait(0.35)
		for m in dead:
			if m.get("reborn", false):
				revive(m, spots[m.uid])
		for m in dead:
			if m.owner != G.active:
				await spring("my_death", null, str(m.id))
	render()
	check_over()


## 九條命：像剛打出來的新卡一樣回到場上，但只有 1 點生命，也不會再復活一次。
func revive(m: Dictionary, spot: int) -> void:
	var p := P(m.owner)
	if p.board.size() >= MAX_BOARD:
		return
	var r := mk_minion(m.id, m.owner)
	r.hp = 1
	r.max_hp = 1
	r.reborn = false
	r.reborn_used = true
	p.board.insert(clampi(spot, 0, p.board.size()), r)
	log_msg("【%s】用掉一條命，復活了" % DB.CARDS[m.id].name)
	render()
	float_text(r.uid, "九條命！", Color("ffd23f"), "buff")
	snd("summon", 1.1, 1.0, 0.08)


func check_over() -> bool:
	if G.over != "":
		return true
	var a: bool = P(0).hero.hp <= 0
	var b: bool = P(1).hero.hp <= 0
	if not a and not b:
		return false
	if b and not a and story_heir():
		return false
	G.over = "draw" if (a and b) else ("lose" if a else "win")
	if dry:
		return true   # 只是試打：知道會分出勝負就好
	log_msg("對戰結束")
	settle_game()
	if not sim:
		show_game_over()
	return true


## 戰役的「一代傳一代」：對手倒下時下一位接手（換名字、頭像和台詞，生命回到指定的點數）。還有人接手就回傳 true。
func story_heir() -> bool:
	var heirs: Array = G.get("sr", {}).get("heirs", [])
	var k := int(G.get("heir_at", 0))
	if k >= heirs.size():
		return false
	var h: Dictionary = heirs[k]
	var old_name := hero_name(1)
	G["heir_at"] = k + 1
	var hero: Dictionary = P(1).hero
	hero.max_hp = int(h.hp)
	hero.hp = int(h.hp)
	if STORY.CAST.has(str(h.get("npc", ""))):
		P(1)["alias"] = STORY.CAST[str(h.npc)]
	for id in h.get("help", []):   # 接手的人帶來的手下
		summon(1, str(id))
	if dry:
		return true   # 只是試打：不用演
	log_msg("%s倒下了，%s接手" % [old_name, hero_name(1)])
	said.erase("hi")
	said.erase("low")
	ai_say("hi")
	float_text(hero.uid, "換我接手！", Color("ffd23f"), "buff")
	snd("summon", 0.9, 1.0, 0.08)
	render()
	return true


## 戰役的「存進甕裡」：回合結束時沒花完的銅板，最多留幾枚到下個回合。回傳存了幾枚。
func story_jar_save(pi: int) -> int:
	if srule("jar") <= 0:
		return 0
	var p := P(pi)
	var n := mini(srule("jar"), int(p.coins))
	p["jar"] = n
	if n > 0:
		log_msg("%s把 %d 枚銅板存進甕裡" % [who(pi), n])
		float_text(p.hero.uid, "存 %d 枚" % n, Color("ffd23f"), "buff")
	return n


## 回合開始時把甕裡的銅板拿出來用。回傳拿出幾枚。
func story_jar_open(pi: int) -> int:
	var p := P(pi)
	var n := int(p.get("jar", 0))
	p["jar"] = 0
	if n > 0:
		log_msg("%s從甕裡拿出 %d 枚銅板" % [who(pi), n])
	return n


## 戰役的「九降風」：一陣大風，雙方最右邊（最晚上場）的手下被吹回手牌。
func story_wind() -> void:
	var go: Array = []
	for k in 2:
		var live: Array = P(k).board.filter(func(m: Dictionary) -> bool: return m.hp > 0)
		if not live.is_empty():
			go.append(live[-1])
	if go.is_empty():
		return
	log_msg("起風了：雙方最右邊的手下被吹回手牌")
	float_text(P(0).hero.uid, "起風了！", Color("e8f6ff"), "buff")
	snd("attack_swing", 0.6, 1.0, 0.08)
	for m in go:
		bounce(m)
	render()
	await wait(0.4)


## 戰役的「風乾」：輪到的人，他的手下攻擊力各加幾點。有手下就回傳 true。
func story_dry(pi: int) -> bool:
	var dried := false
	for m in P(pi).board:
		if m.hp > 0:
			buff(m, srule("dry"), 0)
			dried = true
	if dried:
		log_msg("風乾：%s的手下攻擊力 +%d" % [who(pi), srule("dry")])
	return dried


## 戰役的「加湯不加價」：輪到的人，他受傷的手下各回復幾點生命。有人回復就回傳 true。
func story_refill(pi: int) -> bool:
	var fed := false
	for m in P(pi).board:
		if m.hp > 0 and m.hp < m.max_hp and heal(m, srule("refill")) > 0:
			fed = true
	if fed:
		log_msg("加湯不加價：%s的手下回復了生命" % who(pi))
	return fed


## 戰役的「機車穿梭」：一台機車騎過去，雙方各有一個隨機的手下受到 2 點傷害。
func story_scooter() -> void:
	if all_minions().is_empty():
		return
	log_msg("機車騎進來了：雙方各有一個手下被擦到，受到 2 點傷害")
	float_text(P(0).hero.uid, "借過借過！", Color("ffd23f"), "buff")
	snd("attack_swing", 1.2, 1.0, 0.08)
	for k in 2:
		var live: Array = P(k).board.filter(func(m: Dictionary) -> bool: return m.hp > 0)
		if not live.is_empty():
			damage(live.pick_random(), 2)
	render()
	await wait(0.3)


## 拿一張別家攤販的牌到手上（戰役的「大家都是外地來的」、夜市會長）。只拿內建卡，手牌滿了就不拿。
func guest_card(pi: int) -> void:
	var p := P(pi)
	if p.hand.size() >= MAX_HAND:
		return
	var ids: Array = []
	for h in DB.HEROES.keys():
		if str(h) != str(p.hero_id):
			for id in DB.pool(str(h)):
				if not str(id).begins_with("c_"):
					ids.append(str(id))
	if ids.is_empty():
		return
	var got: String = ids.pick_random()
	p.hand.append({uid = next_uid(), id = got})
	log_msg("%s拿到一張別家的牌【%s】" % [who(pi), DB.CARDS[got].name])


## 戰役的「擺渡」：雙方最左邊（最早上場）的手下坐船到對岸，換邊站。只有一邊有手下就只過去一個。
func story_ferry() -> void:
	var go: Array = []
	for k in 2:
		var live: Array = P(k).board.filter(func(m: Dictionary) -> bool: return m.hp > 0)
		go.append(live[0] if not live.is_empty() else null)
	if go[0] == null and go[1] == null:
		return
	log_msg("渡船開了：雙方最左邊的手下坐船到對岸")
	float_text(P(1).hero.uid, "開船囉！", Color("9fd8ff"), "buff")
	for k in 2:
		if go[k] == null:
			continue
		var m: Dictionary = go[k]
		erase_uid(P(k).board, m.uid)
		m.owner = 1 - k
		m.sick = true
		m.attacks_left = 1
		P(1 - k).board.push_front(m)
		float_text(m.uid, "坐船過河", Color("c9a6ff"), "steal")
		log_msg("【%s】坐船到%s那一邊" % [DB.CARDS[m.id].name, who(1 - k)])
	snd("summon", 0.8, 1.0, 0.08)
	render()
	await wait(0.4)


## 還沒上場的接手人一共有幾點生命（只有對手那邊會有；電腦算局面時要算進去，不然會捨不得打倒現在這一位）。
func heir_left(pi: int) -> int:
	if pi != 1 or G.is_empty() or not G.has("sr"):
		return 0
	var heirs: Array = G.sr.get("heirs", [])
	var n := 0
	for k in range(int(G.get("heir_at", 0)), heirs.size()):
		n += int(heirs[k].hp)
	return n


func play_card(pi: int, uid: int, target) -> void:
	if G.over != "":
		return
	var card = hand_card(pi, uid)
	if card == null:
		return
	var p := P(pi)
	var d: Dictionary = DB.CARDS[card.id]
	var from := Vector2.ZERO if dry else hand_origin(pi, uid)
	p.coins -= card_cost(pi, card.id)
	if d.type == "minion":
		p["mplay"] = int(p.get("mplay", 0)) + 1
	erase_uid(p.hand, uid)
	var now: bool = d.type == "secret" and secret_now(pi)   # 夜市樁腳俠在場上：不用蓋，直接發動
	var sly: bool = d.type == "secret" and not now   # 暗招：不能讓對手知道是哪一張
	log_msg("對手設下一個暗招" if sly and pi == 1 else "%s打出【%s】" % [who(pi), d.name])
	add_history({pi = pi, kind = "play", img = card.id, card = card.id, bg = DB.CLS_COLOR[d.get("cls", "neutral")],
		name = d.name, tgt = target_desc(target), hide = sly})
	if pi == 0:
		meta_event(d.type)   # minion／spell 有每日任務，field 沒有
		coach_done("play")
	if card.id != "coin":
		tally(pi, "cards", 1)
		p["cplay"] = int(p.get("cplay", 0)) + 1
	if now:
		await instant_secret(pi, card.id)
		await resolve_deaths()
		await after_play(pi, card.id)
		return
	if sly:
		p.secrets.append({uid = next_uid(), id = card.id})
		quest_tick(pi, "secret")
		note_did(pi, "secret")
		await secret_set_fx(pi, card.id, from)
		render()
		await wait(0.3)
		await after_play(pi, card.id)
		return
	render()
	net_fx({k = "play", id = card.id, pi = 1 - pi, full = show_full()})   # 兩邊演一樣長的版本，後面的演出才對得上
	if pi == 1 and d.get("rar", 0) >= 3 and not (d.get("rar", 0) >= 4 and show_full()):
		ai_say("big")
	var flying = await show_play(pi, card.id, from)
	var landed = null   # 這次上場的手下
	if d.type == "minion":
		var m := mk_minion(card.id, pi)
		landed = m
		p.board.append(m)
		quest_tick(pi, "minion")
		quest_tick(pi, "summon")
		seen[m.uid] = true   # 落地的演出由 land() 負責，不用再彈一次
		render()
		await land(m, flying)
		if int(d.cost) <= fld("twin"):
			p["tplay"] = int(p.get("tplay", 0)) + 1
			if int(p.tplay) == 1:
				field_pulse()
				if summon(pi, card.id) != null:
					log_msg("買一送一！【%s】再來一個" % d.name)
				render()
				await wait(0.3)
		if d.has("battlecry"):
			await effect_fx(pi, d.battlecry, m.uid, target, m.uid)
			await run_effect(d.battlecry, pi, m, target)
			render()
			await wait(0.4)
	elif d.type == "quest":
		p["quest"] = {id = card.id, n = 0}
		if flying != null and is_instance_valid(flying):
			snd("quest_done", 0.8)
			flying.create_tween().tween_property(flying, "modulate:a", 0.0, 0.12 * speed).set_delay(0.22 * speed)
			await move_card(flying, (hero_boxes[pi] as Control).position + QUEST_AT.get_center(), 0.3, 0.32)
			if is_instance_valid(flying):
				flying.queue_free()
			fx_note("%s接下任務：%s" % [who(pi), DB.QUESTS[d.quest.k].text.replace("{n}", str(d.quest.n))], hero_boxes[pi].position.y + (-44.0 if pi == 0 else 116.0), PICK)
		render()
		await wait(0.3)
	elif d.type == "hero":
		p["form"] = card.id
		p.power_used = false   # 換了新的能力：這回合可以馬上用
		if flying != null and is_instance_valid(flying):
			flying.create_tween().tween_property(flying, "modulate:a", 0.0, 0.12 * speed).set_delay(0.22 * speed)
			await move_card(flying, char_pos(p.hero.uid), 0.3, 0.32)
			if is_instance_valid(flying):
				flying.queue_free()
		if not dry:
			log_msg("%s變成了【%s】" % [who(pi), d.name])
			form_fx(pi, card.id)
		render()
		await wait(0.5)
		if d.has("play"):
			await effect_fx(pi, d.play, "hero%d" % pi, null)
			await run_effect(d.play, pi, null, null)
		render()
		await wait(0.3)
	elif d.type == "field":
		var old: Dictionary = G.get("field", {})
		set_field(pi, card.id)
		await field_fx(pi, card.id, old, flying)
		if d.has("battlecry"):   # 有些領域另外有【登場】：只有打出來的人拿得到
			render()
			await effect_fx(pi, d.battlecry, BOARD_RECT.position + FIELD_AT.get_center(), target)
			await run_effect(d.battlecry, pi, null, target)
		render()
		await wait(0.45)
	else:
		var src := SHOW_RECT.get_center()
		if flying != null and is_instance_valid(flying):
			src = center_of(flying)
		if card.id != "coin":
			quest_tick(pi, "spell")
			if await spring("foe_spell", null, card.id):   # 被破解了：牌和銅板照樣花掉
				fade_free(flying)
				log_msg("【%s】沒有效果" % d.name)
				render()
				await resolve_deaths()
				await after_play(pi, card.id)
				return
			if G.over != "":
				return
		await effect_fx(pi, d.play, src, target, 0, true)
		fade_free(flying)
		await run_effect(d.play, pi, null, target)
		if fld("spell_burn") > 0 and card.id != "coin":
			field_pulse()
			damage(P(1 - pi).hero, fld("spell_burn"))
		render()
		await wait(0.45)
	await resolve_deaths()
	if landed != null and landed.hp > 0 and find_char(landed.uid) != null:
		await spring("foe_minion", landed, card.id)
		await resolve_deaths()
		if G.over == "" and landed.hp > 0 and find_char(landed.uid) != null and live_count(pi) >= 3:
			await spring("foe_swarm", landed, card.id)
			await resolve_deaths()
	await after_play(pi, card.id)


## 變身的演出：頭像閃一下、冒星星。
func form_fx(pi: int, id: String) -> void:
	net_fx({k = "form", pi = 1 - pi, id = id})
	if quiet():
		return
	var at := char_pos(P(pi).hero.uid)
	snd("quest_done", 1.15)
	ring(at, GOLD, 20.0, 110.0, 0.45, 8.0)
	burst(at, SECRET_C, feel_bits(FB_M, 1.0), 260.0, 0.7, 6.0, 120.0)
	set_mood(pi, "happy", 1400)
	fx_note("%s變成了%s！" % [who(pi), DB.CARDS[id].name], hero_boxes[pi].position.y + (-44.0 if pi == 0 else 116.0), GOLD)


## 一張牌完全結算之後：看看是不是這回合的第 1 張、5 費以上、第 3 張。
func after_play(_pi: int, id: String) -> void:
	if id != "coin" and DB.CARDS.has(id) and ["spell", "minion"].has(DB.CARDS[id].type):
		note_did(_pi, str(DB.CARDS[id].type))   # 本場紀錄：等這張牌結算完才記，所以它自己的效果不算自己
	if G.over == "" and id != "coin" and int(P(_pi).get("cplay", 0)) == 1:
		await spring("foe_first", null, id)
		await resolve_deaths()
	if G.over == "" and id != "coin" and DB.CARDS.has(id) and int(DB.CARDS[id].cost) >= 5:
		await spring("foe_big", null, id)
		await resolve_deaths()
	if G.over == "" and id != "coin" and int(P(_pi).get("cplay", 0)) == 3:
		await spring("foe_third")
		await resolve_deaths()


func attack(att: Dictionary, tgt: Dictionary) -> void:
	if G.over != "" or att.hp <= 0:
		return
	att.attacks_left -= 1
	if att.get("stealth", false):
		att.stealth = false   # 出手攻擊就從攤子底下現身
		float_text(att.uid, "現身！", CREAM)
	var tname: String = "英雄" if tgt.is_hero else "【%s】" % DB.CARDS[tgt.id].name
	log_msg("%s的【%s】攻擊%s" % [who(att.owner), DB.CARDS[att.id].name, tname])
	add_history({pi = att.owner, kind = "attack", img = att.id, img2 = char_img(tgt), card = "", bg = DB.CLS_COLOR[DB.CARDS[att.id].get("cls", "neutral")],
		name = DB.CARDS[att.id].name, tgt = target_desc(tgt)})
	render()
	if not secrets_of(1 - att.owner).is_empty() and not dry:
		var stopped: bool = await spring("atk_hero" if tgt.is_hero else "atk_minion", att, str(att.id))
		await resolve_deaths()
		# 攻擊的人不在了、動不了，或目標不在了：這次攻擊就算了
		if G.over != "" or stopped or att.hp <= 0 or find_char(att.uid) == null or is_frozen(att) or find_char(tgt.uid) == null:
			render()
			return
	quest_tick(att.owner, "attack")
	await lunge(att.uid, tgt.uid)
	var back: int = 0 if tgt.is_hero else tgt.atk
	var dealt := damage(tgt, att.atk, att)
	if dealt > 0 and not dry and G.has("tally"):
		var by: Dictionary = G.tally[att.owner].get("by", {})
		by[att.id] = int(by.get(att.id, 0)) + dealt
		G.tally[att.owner]["by"] = by
	damage(att, back, null if tgt.is_hero else tgt)
	if att.owner == 0:
		coach_done("attack")
	render()
	lunge_back(att.uid)
	await wait(0.35)
	await resolve_deaths()


func use_power(pi: int, target) -> void:
	if G.over != "":
		return
	var p := P(pi)
	var pw: Dictionary = power_of(p.pi)
	p.coins -= pw.cost
	p.power_used = true
	log_msg("%s使用能力【%s】" % [who(pi), pw.name])
	add_history({pi = pi, kind = "power", img = pw.get("img", ""), card = "", bg = DB.CLS_COLOR[p.hero_id],
		name = pw.name, text = pw.text, tgt = target_desc(target)})
	if pi == 0:
		meta_event("power")
		coach_done("power")
	await power_fx(pi, pw, target)
	await run_effect(pw.eff, pi, null, target)
	note_did(pi, "power")
	render()
	await wait(0.45)
	await resolve_deaths()
	await spring("foe_power")
	await resolve_deaths()


## 這一場有沒有人帶著【深夜】的卡（看雙方的手牌、牌庫和場上）。
func night_in_play() -> bool:
	for pi in 2:
		var p := P(pi)
		for c in p.hand + p.deck + p.board:
			if DB.has_night(DB.CARDS[c.id]):
				return true
	return false


func start_turn(pi: int) -> void:
	G.active = pi
	G.turn += 1
	clock_left = NET_TURN_SEC
	clock_acted = false
	P(0)["rerolls"] = 0
	P(1)["rerolls"] = 0
	if pi == 0 and story_clock():
		return
	if round_no() == DB.NIGHT_ROUND and pi == G.first and night_in_play():   # 有人帶著【深夜】的卡才報時
		log_msg("深夜了：寫著【深夜】的效果開始發動")
		float_text(P(0).hero.uid, "深夜了…", Color("b9a6ff"), "buff")
	if srule("quiet") > 0 and round_no() == srule("quiet") and pi == G.first:
		log_msg("十點了：雙方都不能再用攤販能力")
		float_text(P(0).hero.uid, "十點了，不能叫賣！", Color("9fd8ff"), "buff")
	var p := P(pi)
	p.max_coins = mini(MAX_COINS, p.max_coins + 1)
	p.coins = mini(MAX_COINS, p.max_coins + srule("bargain") + story_jar_open(pi))
	p.power_used = false
	p["mplay"] = 0
	p["tplay"] = 0
	p["cplay"] = 0
	for m in p.board:
		m.sick = false
		m.attacks_left = 1
	render()
	net_fx({k = "banner", pi = 1 - pi})
	await banner("你的回合" if pi == 0 else "對手的回合")
	var swap := fld("swap_draw") > 0
	if swap:
		field_pulse()
	for i in (2 if rule("crowd") else 1):
		if swap:
			draw_other(pi)
		else:
			draw_card(pi)
	await field_turn_start(pi)
	for i in srule("guest"):   # 戰役的「大家都是外地來的」
		guest_card(pi)
	if rule("redpack") and p.hand.size() < MAX_HAND:
		p.hand.append({uid = next_uid(), id = "coin"})
	if boon(pi, "heal") > 0:
		heal(p.hero, 2 * boon(pi, "heal"))
	if srule("splash") > 0 and pi == G.first and round_no() % srule("splash") == 0 and not all_minions().is_empty():   # 戰役的「定時放水」
		var splash_say: Array = G.sr.get("splash_say", ["放水了", "放水！"])   # 苗栗篇的「炸龍」用同一條規則，換個說法
		log_msg("%s：場上所有手下受到 1 點傷害" % str(splash_say[0]))
		float_text(P(pi).hero.uid, str(splash_say[1]), Color("9fd8ff"), "buff")
		for m in all_minions():
			damage(m, 1)
		render()
		await wait(0.3)
	if srule("ferry") > 0 and pi == G.first and round_no() % srule("ferry") == 0:   # 戰役的「擺渡」
		await story_ferry()
	if srule("scooter") > 0 and pi == G.first and round_no() % srule("scooter") == 0:   # 戰役的「機車穿梭」
		await story_scooter()
	if srule("refill") > 0 and story_refill(pi):   # 戰役的「加湯不加價」
		render()
		await wait(0.2)
	if srule("wind") > 0 and pi == G.first and round_no() % srule("wind") == 0:   # 戰役的「九降風」
		await story_wind()
	if srule("dry") > 0 and story_dry(pi):   # 戰役的「風乾」
		render()
		await wait(0.2)
	if pi == 1:
		await story_foe_turn()
	render()
	await wait(0.35)
	await resolve_deaths()


func end_turn(pi: int) -> void:
	if not secrets_of(1 - pi).is_empty():
		await spring("foe_end")
		await resolve_deaths()
		if G.over != "":
			return
	for m in P(pi).board.duplicate():
		var d: Dictionary = DB.CARDS[m.id]
		if d.has("end_turn") and m.hp > 0:
			await run_effect(d.end_turn, pi, m, null)
			render()
			await wait(0.35)
	if boon(pi, "tf_soup") > 0:
		for m in P(pi).board:
			if m.hp > 0:
				heal(m, 2)
	if boon(pi, "ic_breeze") > 0:
		await run_effect({op = "freeze_random"}, pi, null, null)
	await field_turn_end(pi)
	if srule("heat") > 0:
		damage(P(pi).hero, srule("heat"))
		render()
		await wait(0.25)
	if srule("tea") > 0 and P(pi).hero.hp > 0 and P(pi).hero.hp < P(pi).hero.max_hp:
		heal(P(pi).hero, srule("tea"))
		render()
		await wait(0.25)
	story_jar_save(pi)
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
	bot_turn = true
	await ai_moves(pi)
	bot_turn = false


func ai_moves(pi: int) -> void:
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
		var pw: Dictionary = power_of(p.pi)
		if pw.has("target"):
			for t in uids(valid_targets(pi, pw.target)):
				out.append({k = "power", u = 0, t = t})
		elif not (power_full(pw, p)):
			out.append({k = "power", u = 0, t = 0})
	return out


## 挑下一步：每個動作都在複製出來的局面上打打看，回傳打完局面最好的那個；
## 沒有任何動作比「什麼都不做」好的時候回傳 null（結束回合）。
func think(pi: int):
	var p := P(pi)
	for c in p.hand:   # 紅包：剛好差一枚銅板就能出某張牌的時候才用
		if c.id == "coin":
			for x in p.hand:
				if x.id != "coin" and card_cost(pi, x.id) == p.coins + 1:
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
	var risks: Array = acts.map(func(a: Dictionary) -> float: return secret_risk(pi, a))
	dry = true
	speed = 0.0
	for ai in acts.size():
		var a: Dictionary = acts[ai]
		dry_case = 0
		dry_rolls = 0
		G = base.duplicate(true)
		uid_seq = real_uid
		await do_act(pi, a)
		var v := eval_state(pi)
		if dry_rolls > 0:
			# 會擲骰子：六種點數各試一遍取平均，才不會以為自己每次都中大獎。
			# 分數先夾在一個範圍裡，免得「六分之一的機會直接贏」蓋過其他所有考慮。
			v = clampf(v, -DICE_CAP, DICE_CAP)
			for k in range(1, 6):
				dry_case = k
				dry_rolls = 0
				G = base.duplicate(true)
				uid_seq = real_uid
				await do_act(pi, a)
				v += clampf(eval_state(pi), -DICE_CAP, DICE_CAP)
			v /= 6.0
		if v < 50000.0:   # 這一下就贏了的話不用管暗招
			v -= float(risks[ai])
		if v > best_v:
			best_v = v
			best = a
	G = real
	uid_seq = real_uid
	speed = real_speed
	dry = false
	return best


const DICE_CAP := 300.0
const W_PROBE := 0.05   # 對手每蓋一個暗招，動用的東西每一點身材／費用扣這麼多分（最多算三個）
const W_RUSH := 0.4     # 對手的任務做完時，打臉的價值多這麼多（照進度比例）


func minion_value(m: Dictionary) -> float:
	var d: Dictionary = DB.CARDS[m.id]
	var v: float = m.atk * (0.5 if is_frozen(m) else 1.0) + m.hp + 1.0
	if m.taunt:
		v += 1.5
	if m.shield:
		v += maxf(1.0, m.atk * 0.5)
	if m.get("stealth", false) and srule("fog") == 0:   # 戰役的「起霧」：大家都躲著，躲著不算優勢，不然電腦會捨不得出手
		v += 0.4 + m.atk * 0.1
	if m.get("poison", false):
		v += 2.5 if m.atk > 0 else 0.5
	if m.get("lifesteal", false):
		v += m.atk * 0.5
	if m.get("reborn", false):
		v += 1.0 + m.atk * 0.5
	if d.has("deathrattle"):
		v += 1.0
	if d.has("end_turn"):
		v += 2.0
	v += d.get("spell_power", 0) * 1.5
	if DB.dice_passive(d):
		v += 1.5
	# 跟暗招搭配的手下：留在場上才有用（對手的也一樣，值得先解決）
	if d.has("on_flip"):
		v += 1.0 + 0.8 * mini(secrets_of(int(m.owner)).size(), 3)
	if d.get("secret_now", false):
		v += 3.0
	v += float(d.get("secret_cheap", 0))
	return v


## 這一邊的任務做到幾成了（0～1；沒接任務是 0）。任務進度兩邊都看得到。
func quest_near(pi: int) -> float:
	var q: Dictionary = P(pi).get("quest", {})
	if q.is_empty() or not DB.CARDS.has(str(q.id)):
		return 0.0
	return clampf(float(q.n) / maxi(1, quest_goal(str(q.id))), 0.0, 1.0)


## 對手蓋著暗招（看不到是哪一張，只知道有幾個）：先拿不心疼的去試。回傳這個動作要扣的分數，越值錢的東西扣越多。
func secret_risk(pi: int, a: Dictionary) -> float:
	var n := mini(secrets_of(1 - pi).size(), 3)
	if n == 0:
		return 0.0
	match str(a.k):
		"attack":
			var m = find_char(int(a.u))
			return 0.0 if m == null else W_PROBE * n * (m.atk + m.hp)
		"play":
			var c = hand_card(pi, int(a.u))
			return 0.0 if c == null else W_PROBE * n * float(DB.CARDS[c.id].cost)
	return 0.0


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
	var jinx_en := curse_n(1 - pi)
	v -= (en.deck.size() - jinx_en) * W_BURN + (4.0 if en.deck.is_empty() else 0.0)   # 燒掉對手的牌庫；只算對手那邊，其他動作的比較不受影響（冥紙不算牌）
	v += (jinx_en - curse_n(pi)) * W_CURSE
	v += (my.max_coins - en.max_coins) * 2.0 + my.coins * 0.15
	var my_hp: int = my.hero.hp + heir_left(pi)        # 戰役的「一代傳一代」：後面還有人接手，就還沒到最後
	var en_hp: int = en.hero.hp + heir_left(1 - pi)
	v += my_hp * W_SELF
	v -= en_hp * W_FACE * (1.0 + W_RUSH * quest_near(1 - pi))   # 對手的任務快做完了：搶在獎勵出來之前多打臉
	v += maxi(0, 12 - en_hp) * 0.35   # 對手血越少，每一點傷害越值錢
	if threat >= my_hp:
		v -= 25.0   # 對手場上的攻擊力下回合就能打死我
	if is_frozen(en.hero):
		v += 1.0
	v += field_value(pi)
	v += trick_value(pi)
	v += (W_FORM if form_of(pi) != "" else 0.0) - (W_FORM if form_of(1 - pi) != "" else 0.0)   # 變身了：每回合多一個好用的能力
	v += mini(int(my.get("loaded", 0)), 3) * W_LOADED - mini(int(en.get("loaded", 0)), 3) * W_LOADED
	return v


## 場上的領域對 pi 有多好（正的是對自己有利）。只用自己的手牌和看得到的東西估，對手手上有幾個手下用張數猜。
func field_value(pi: int) -> float:
	var f: Dictionary = G.get("field", {})
	if f.is_empty() or not DB.is_field(str(f.id)):
		return 0.0
	var my := P(pi)
	var en := P(1 - pi)
	var r: Dictionary = DB.CARDS[f.id].field
	var n := float(r.get("n", 1))
	var v := 1.9 if int(f.by) == pi else -0.4   # 是自己鋪的場：先佔著，對手要多花一張牌才能蓋掉
	var crew := 0                                # 自己手上快打得出來的手下
	for c in my.hand:
		if DB.CARDS.has(c.id) and DB.CARDS[c.id].type == "minion" and int(DB.CARDS[c.id].cost) <= my.max_coins + 1:
			crew += 1
	var foes: float = en.hand.size() * 0.55
	match r.k:
		"draw":
			v += n * (0.6 + clampf((en.hand.size() - my.hand.size()) * 0.35, -2.5, 2.5))
			if my.hand.size() >= 8:
				v -= 2.0
			if my.deck.size() <= 5:
				v -= 4.0
		"no_power":
			v += 0.8 if my.power_used else -0.6   # 這回合自己用過了，才換對手不能用
		"cheap":
			v += n * (crew * 0.5 - foes * 0.4)
		"burn":
			var lose := 0.0
			for m in all_minions():
				if m.hp > 0:
					var loss: float = 0.8 if m.shield else (minion_value(m) if m.hp <= n else n)
					lose += loss if m.owner == pi else -loss
			v -= clampf(lose * 1.2, -8.0, 8.0)
		"chill":
			var lead := 0.0
			for m in all_minions():
				if m.hp > 0:
					lead += minion_value(m) if m.owner == pi else -minion_value(m)
			v += clampf(lead * 0.3, -4.0, 4.0)
		"haste":
			v += crew * 0.9 - foes * 0.5
		"spawn":
			v += n * ((1.5 if my.board.size() < MAX_BOARD else 0.0) - (1.2 if en.board.size() < MAX_BOARD else 0.0))
		"garbage":
			var weak = null
			for m in all_minions():
				if m.hp > 0 and (weak == null or m.hp < weak.hp):
					weak = m
			if weak != null:
				v += minion_value(weak) * (-0.8 if weak.owner == pi else 0.8)
		"luck":
			v -= 0.5
			for c in my.hand:
				if DB.CARDS.has(c.id) and DB.has_dice(DB.CARDS[c.id]):
					v += 0.7 * n
			for c in my.deck:
				if DB.CARDS.has(c.id) and DB.has_dice(DB.CARDS[c.id]):
					v += 0.12 * n
		"gamble":
			v += 0.4 + (3.0 if en.hero.hp <= n * 2 else 0.0) - (4.0 if my.hero.hp <= n * 2 else 0.0)
		"spell_burn":
			var spells: int = my.hand.filter(func(c: Dictionary) -> bool:
				return c.id != "coin" and DB.CARDS.has(c.id) and DB.CARDS[c.id].type == "spell").size()
			v += n * (0.4 + spells * 0.7 - en.hand.size() * 0.15)
		"twin":
			var small: int = my.hand.filter(func(c: Dictionary) -> bool:
				return DB.CARDS.has(c.id) and DB.CARDS[c.id].type == "minion" and int(DB.CARDS[c.id].cost) <= int(n)).size()
			v += mini(small, 3) * 1.1 - en.hand.size() * 0.2
		"heal_up":
			var mends: int = my.hand.filter(func(c: Dictionary) -> bool: return DB.CARDS.has(c.id) and DB.has_heal(DB.CARDS[c.id])).size()
			mends += my.board.filter(func(m: Dictionary) -> bool: return m.lifesteal or DB.has_heal(DB.CARDS[m.id])).size()
			v += n * 0.5 * (mends + (1.0 if my.hero_id == "tofu" else 0.0) - (1.0 if en.hero_id == "tofu" else 0.2))
			if my.hero.hp >= my.hero.max_hp - 3:
				v -= 1.0
		"brittle":
			for m in all_minions():
				if m.hp > 0 and is_frozen(m):
					v += (0.7 if m.owner != pi else -0.7) * n
			for c in my.hand:
				if DB.CARDS.has(c.id) and DB.has_freeze(DB.CARDS[c.id]):
					v += 0.4 * n
			v += n * ((0.4 if my.hero_id == "ice" else 0.0) - (0.6 if en.hero_id == "ice" else 0.0))
		"swap_draw":
			v += 0.3
		"lid":
			v += crew * 0.9 - foes * 0.6
	return v


## 把場上的領域換成這張，對 pi 會好多少。
func field_gain(pi: int, id: String) -> float:
	var old: Dictionary = G.get("field", {})
	var before := field_value(pi)
	G.field = {id = id, by = pi}
	var after := field_value(pi)
	G.field = old
	return after - before + (2.0 if DB.CARDS[id].has("battlecry") else 0.0)


func ai_cond(cond: String, pi: int) -> bool:
	var my := P(pi)
	var en := P(1 - pi)
	if cond.begins_with("discard:"):   # discard:補幾張:丟幾張（99＝全部）。手上這張不算
		var lose := mini(int(cond.get_slice(":", 2)), my.hand.size() - 1)
		return lose - int(cond.get_slice(":", 1)) <= 1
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
		if card_cost(pi, c.id) > p.coins:
			continue
		if ["secret", "quest", "hero", "spell"].has(d.type) and why_unplayable(pi, c.uid) != "":
			continue
		if d.type == "field":   # 換上去之後對自己比較好才打
			if why_unplayable(pi, c.uid) != "" or field_gain(pi, c.id) < 2.0:
				continue
		if c.id == "coin":
			var useful := false
			for x in p.hand:
				if x.id != "coin" and card_cost(pi, x.id) == p.coins + 1:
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
		cands.append({uid = c.uid, target = target, score = 50.0 if d.type == "quest" else 45.0 if d.type == "hero" else d.cost + (0.5 if d.type == "minion" else 0.0), cost = d.cost})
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
			if ai.has("step"):
				n *= cnt_times(ai.step, pi)   # 傷害看本場紀錄：乘上現在的份數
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
	var pw: Dictionary = power_of(p.pi)
	if not power_ready(pi):
		return null
	if pw.has("target"):
		var t = ai_target(pi, pw.get("ai", {}), valid_targets(pi, pw.target), false)
		if t == null:
			return null
		return {target = t}
	if power_full(pw, p):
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
				var kills: bool = (a.atk >= t.hp or a.get("poison", false)) and not t.shield
				var dies: bool = t.atk > 0 and (t.atk >= a.hp or t.get("poison", false)) and not a.shield
				# 九條命：打倒的會再爬起來（只算一半），自己倒了也會回來（損失很小）
				var t_val: float = mval(t) * (0.5 if t.get("reborn", false) else 1.0)
				var a_val: float = 1.0 if a.get("reborn", false) else float(mval(a))
				if kills and not dies:
					s = 10.0 + t_val - a.atk * 0.1
				elif kills and dies:
					s = t_val - a_val + 3.0
				elif not dies:
					s = 2.5 if t.shield else 1.0
				else:
					s = -5.0 + (2.0 if t.shield else 0.0) + (4.0 if a.get("reborn", false) else 0.0)
			if best == null or s > best.s:
				best = {a = a, t = t, s = s}
	return best


# ============================================================ 開局流程

## deck0／deck1：兩邊的牌組（留空就用電腦的預設牌組）。stake：連線對戰的押注；roll：系統原本開出的數字。
## opts（只有電腦對戰會用）：rules 特別規則、mode "special"／"cut"／"wheel"／"story"、boons 玩家帶的招牌加持、foe_hp 對手多幾點生命、foe_cards 對手起手多幾張牌、foe_coin 對手多幾枚銅板。
func new_game(hero_id: String, ai_hero: String = "", deck0: Array = [], deck1: Array = [], stake: int = 0, roll: int = 0, level: int = 1,
		opts: Dictionary = {}) -> void:
	if ai_hero == "":
		ai_hero = other_heroes(hero_id).pick_random()
	game_id += 1
	uid_seq = 0
	clock_idle = [0, 0]
	clock_left = NET_TURN_SEC
	pick_left = -1.0
	seen.clear()
	sel = {}
	press = {}
	busy = false
	bot_turn = false
	pick_layer.visible = false
	log_count = -1
	over_shown = false
	last_snap_hash = 0
	peer_act_n = 0
	settled = false
	stake_paid = 0
	result_note = ""
	said.clear()
	lunge_off.clear()
	float_stack.clear()
	G = {active = -1, turn = 0, phase = "mulligan", over = "", log = [], history = [], hist_n = 0, first = randi() % 2, players = [],
		mull_done = [false, net_mode != "host"], mull_swap = [], stake = stake, roll = maxi(roll, stake),
		level = level if net_mode == "" else 1, rules = [], mode = "", tally = [{}, {}], field = {}}
	tut_match = net_mode == "" and opts.get("tutor", false) == true
	if net_mode == "":
		G.rules = opts.get("rules", []).duplicate()
		G.mode = str(opts.get("mode", ""))
		if opts.has("first"):
			G.first = clampi(int(opts.first), 0, 1)
		G["sr"] = opts.get("sr", {}).duplicate(true)      # 戰役和外傳的特殊規則（見 story.gd）
		G["story"] = opts.get("story", {}).duplicate()    # {hero, i}：哪一篇的第幾關
		G["foe_board"] = opts.get("foe_board", []).duplicate()
		G["foe_secrets"] = int(opts.get("foe_secrets", 0))   # 黑白切的頭目：開場先蓋著幾個暗招
		G["wheel"] = opts.get("wheel", {}).duplicate(true)   # 車輪戰：{n 第幾關, kind, rule 大魔王的規則}
		G["route"] = str(opts.get("route", ""))   # 電腦對戰：對手這一場帶的牌組路線（AI_ROUTES 的代號）
		if DB.CARDS.has(str(opts.get("field", ""))):
			G.field = {id = str(opts.field), by = 1, stage = true}
	G.players = [
		mk_player(0, hero_id, DB.deck_of(hero_id) if deck0.is_empty() else deck0),
		mk_player(1, ai_hero, DB.deck_of(ai_hero) if deck1.is_empty() else deck1)]
	P(0)["boons"] = opts.get("boons", {}).duplicate() if net_mode == "" else {}
	if net_mode == "host":
		pay_stake(stake)
	var boss: bool = net_mode == "" and level == LV_BOSS
	if net_mode == "" and opts.has("alias"):
		P(1)["alias"] = opts.alias   # 不是攤販的對手：換掉名字、頭像和台詞
	P(0)["cos"] = my_cos(hero_id)
	P(1)["cos"] = {}
	if boss:
		P(1)["cos"] = {all = true, look = {frame = 3, back = 2, table = 2}}   # 引趴斯波的電腦全身都是動態卡面（讓人眼饞）
	elif net_mode == "" and level == LV_HARD:
		P(1)["cos"] = {look = {frame = 2, back = 1, table = 1}}   # 困難的電腦也有一套外觀
	if net_mode == "" and level >= LV_HARD and not opts.has("alias") and not str(G.mode) in ["cut", "story", "wheel"]:
		P(1).cos["title"] = "ai_boss" if boss else "ai_hard"
	music(battle_track(boss, opts))
	if boss:   # 引趴斯波：電腦生命比較多、銅板永遠多一枚、起手多拿幾張
		P(1).hero.hp = BOSS_HP
		P(1).hero.max_hp = BOSS_HP
		P(1).max_coins = 1
	if P(1).has("alias"):
		P(1).cos["hero"] = true
	if rule("feast") or rule("rush"):
		for pi in 2:
			P(pi).hero.hp += 10 if rule("feast") else -10
	P(1).hero.hp += int(opts.get("foe_hp", 0)) if net_mode == "" else 0
	P(1).max_coins += int(opts.get("foe_coin", 0)) if net_mode == "" else 0
	P(0).hero.hp += boon(0, "hp") * 6 + (int(opts.get("my_hp", 0)) if net_mode == "" else 0)
	for pi in 2:
		P(pi).hero.max_hp = P(pi).hero.hp
		if rule("rich"):
			P(pi).max_coins += 2
	if net_mode == "" and opts.has("hero_max"):   # 黑白切：攤販的生命是一路帶過來的
		P(0).hero.max_hp = maxi(1, int(opts.hero_max))
		P(0).hero.hp = clampi(int(opts.get("hero_hp", opts.hero_max)), 1, P(0).hero.max_hp)
	for pi in 2:
		var n := 3 if pi == G.first else 4
		if boss and pi == 1:
			n += BOSS_CARDS
		if pi == 1 and net_mode == "":
			n += int(opts.get("foe_cards", 0))
		if pi == 0 and net_mode == "":
			n = maxi(1, n + int(opts.get("my_cards", 0)))
		n += boon(pi, "card")
		for i in mini(n, P(pi).deck.size()):
			P(pi).hand.append(P(pi).deck.pop_back())
	quest_to_hand(0)
	quest_to_hand(1)
	log_msg("%s 對上 %s" % [hero_name(0), hero_name(1)])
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
	label(mull_layer, Rect2(0, 64, W, 60), "起手換牌", 46, PICK, true)
	var info := "你是先手。" if G.first == 0 else "你是後手：多拿一張牌，開打後還會拿到一個「紅包」。"
	label(mull_layer, Rect2(0, 128, W, 28), info + "點一下想換掉的牌，再按下開打。", 17, CREAM)
	var extra := mode_note()
	if extra != "":
		label(mull_layer, Rect2(0, 186, W, 24), extra, 15, GREEN, true)
	elif tut_match:
		label(mull_layer, Rect2(0, 186, W, 24), "【練習賽】左上角數字大的牌前幾回合出不起，可以點一下換掉；不確定就直接開打。", 15, GREEN, true)
	mode_lbl.text = extra
	mode_lbl.visible = extra != ""
	if net_mode != "":
		var st: int = int(G.get("stake", 0))
		var line := "友誼賽：這一局沒有押注。"
		if st > 0:
			line = "本局押注 %d 金幣，雙方各付一份，贏家拿走 %d 金幣。" % [st, st * 2]
		if int(G.get("roll", 0)) > st:
			line += "（系統開出 %d，金幣不夠所以調低）" % int(G.roll)
		label(mull_layer, Rect2(0, 158, W, 28), line, 17, MONEY, true)
	else:
		var li := game_level()
		var note := "難度：%s　打贏可得 %d 金幣" % [LEVELS[li].name, LEVELS[li].win]
		if li == LV_BOSS:
			note += "　（電腦 %d 點生命、多 %d 張起手牌、多一枚銅板）" % [BOSS_HP, BOSS_CARDS]
		if str(G.get("mode", "")) == "cut" and prof.cut.on and int(prof.cut.at) >= 0:
			var cc: Dictionary = prof.cut
			var ccol := int(cc.map[int(cc.at)].c)
			note = "夜市黑白切%s 第 %d 段 %s　電腦：%s　你的生命 %d／%d" % ["" if cut_spice() == 0 else "（%s）" % META.CUT_SPICE[cut_spice()].name, int(cc.act) + 1, "頭目攤" if ccol >= META.CUT_COLS else "第 %d 個路口" % (ccol + 1),
				LEVELS[li].name, P(0).hero.hp, P(0).hero.max_hp]
			var cstg: Dictionary = META.cut_foe_stage(int(cc.act), ccol)
			var cedge: Array = foe_edge_text(cstg)
			var cnt: String = cut_next_text()
			if not cedge.is_empty():
				note += "　（對手 %s）" % "、".join(cedge)
			if cnt != "":
				note += "　" + cnt
		if str(G.get("mode", "")) == "wheel" and not G.get("wheel", {}).is_empty():
			var wn := int(G.wheel.n)
			var wstg: Dictionary = META.wheel_stage(wn)
			note = "無盡夜市車輪戰 第 %d 關（%s）　電腦：%s　你的生命 %d／%d　打贏 +%s 金幣" % [wn, META.WHEEL_KINDS[str(wstg.kind)].name, LEVELS[li].name,
				P(0).hero.hp, P(0).hero.max_hp, money(META.wheel_pay(wn))]
			var wedge: Array = wheel_edge_text(wstg)
			if not wedge.is_empty():
				note += "　（對手 %s）" % "、".join(wedge)
		if str(G.get("mode", "")) == "story":
			var th := str(G.story.hero)
			var ti := int(G.story.i)
			note = "%s《%s》第 %d 關　%s　電腦：%s" % ["明星夜市戰役" if STORY.is_war(th) else "攤販外傳", STORY.tale(th).title, ti + 1, STORY.stages(th)[ti].name, LEVELS[li].name]
			if tale_help(th, ti) > 0:
				note += "　（阿嬤的補湯：你多 %d 點生命）" % tale_help(th, ti)
		label(mull_layer, Rect2(0, 158, W, 28), note, 17, MONEY, true)
	var hand: Array = P(0).hand
	var k := 1.5
	var cw := CARD_SIZE.x * k
	var total := hand.size() * cw + (hand.size() - 1) * 34.0
	var x := (W - total) / 2
	for c in hand:
		var card := make_card(c.id, k, NO_COLOR, card_fancy(c.id))
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		mull_layer.add_child(card)
		card.position = Vector2(x, 220)
		var mark := label(card, Rect2(0, 0, cw, CARD_SIZE.y * k), "換掉", 40, Color("ff4d4d"), true)
		mark.add_theme_constant_override("outline_size", 12)
		mark.add_theme_color_override("font_outline_color", Color.WHITE)
		mark.visible = false
		if DB.CARDS[c.id].type == "quest":
			label(card, Rect2(0, -34, cw, 28), "任務一定在手上", 15, INK, true).add_theme_stylebox_override("normal", sb(GOLD, INK, 2, 10))
		card.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				if DB.CARDS[c.id].type == "quest":
					return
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
	var out: Array = p.hand.filter(func(c): return swap.has(c.uid) and DB.CARDS[c.id].type != "quest")   # 任務卡一定留在手上
	if out.is_empty():
		return
	p.hand = p.hand.filter(func(c): return not out.has(c))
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
	for i in boon(0, "redpack"):
		if P(0).hand.size() < MAX_HAND:
			P(0).hand.append({uid = next_uid(), id = "coin"})
	for i in boon(0, "helper"):
		summon(0, "lil")
	for i in boon(0, "wk_rice"):
		summon(0, "friedrice")
	if boon(0, "bb_floor") > 0:
		summon(0, "pearl")
		summon(0, "pearl")
	if boon(0, "ck_cutlet") > 0 and P(0).hand.size() < MAX_HAND:
		P(0).hand.append({uid = next_uid(), id = "cutlet"})
	if boon(0, "gf_tank") > 0:
		await run_effect({op = "copy_deck", n = 2}, 0, null, null)
	G.phase = "play"
	for id in G.get("foe_board", []):
		summon(1, str(id))
	busy = true
	render()
	await title_intro()
	for i in boon(0, "sec_start"):   # 招牌加持「暗巷埋伏」
		await put_secret(0, false)
	for i in int(G.get("foe_secrets", 0)):
		await put_secret(1, false)
	ai_say("hi")
	await start_turn(G.first)
	if G.first == 1 and G.over == "" and net_mode != "host":
		await ai_turn(1)
		if G.over == "":
			await end_turn(1)
		if G.over == "":
			await start_turn(0)
	busy = false
	render()
	tut_battle()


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
	if d.get("type", "") == "hero":
		parts.append("換上的能力這回合就能用。")
	return "\n".join(parts)


## 卡面說明的字級：放不進說明欄（108×49）就一級一級縮小，最小到 7。
func card_text_size(text: String, k: float) -> int:
	var key := "%s|%.3f" % [text, k]
	if text_size_cache.has(key):
		return text_size_cache[key]
	var fs := roundi(11 * k)
	var lowest := mini(fs, roundi(7 * k))
	text = soft_text(text)   # 網頁版：量的時候換行的位置要跟畫出來的一樣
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
	if ["field", "secret", "quest", "hero"].has(d.type):
		out.append(DB.KW[d.type])
	if d.has("on_flip"):
		out.append(DB.KW.on_flip)
	if d.get("secret_now", false):
		out.append(DB.KW.secret_now)
	if DB.has_pick(d):
		out.append(DB.KW.pick)
	for pl in DB.pick_lists(d):   # 指定的卡：把會出現哪幾張寫出來（那些卡多半不在圖鑑裡）
		out.append({name = "%s（%d 張）" % [pl.name, pl.ids.size()],
			tip = "每次從這幾張裡亮出三張：%s。" % "、".join(pl.ids.map(func(x: String) -> String: return str(DB.CARDS[x].name)))})
	if DB.has_freeze(d):
		out.append(DB.KW.freeze)
	if DB.has_dice(d):
		out.append(DB.KW.luck)
	if DB.has_dolls(d):
		out.append(DB.KW.doll)
	if DB.summons(d, "ghost"):
		out.append(DB.KW.ghost)
	if DB.has_night(d):
		out.append(DB.KW.night)
	for ck in DB.count_keys(d):   # 本場紀錄：對戰中順便寫出雙方現在各幾次
		var info: Dictionary = DB.COUNTS[ck]
		var live: bool = not G.is_empty() and G.get("phase", "") == "play" and not start_layer.visible   # 回到選單看圖鑑時不要寫上一場的數字
		out.append({name = "本場紀錄：%s" % info.label,
			tip = ("你 %d %s，對手 %d %s。正在打出的這張牌自己不算。" % [did_n(0, ck), info.unit, did_n(1, ck), info.unit]) if live else DB.KW.count.tip})
	for k in DB.KW:   # 文字裡提到的關鍵字（例如「獲得【鍋蓋】」）也要解釋
		if str(d.get("text", "")).contains("【%s】" % DB.KW[k].name) and not out.has(DB.KW[k]):
			out.append(DB.KW[k])
	return out


## 一張卡面。pi：對戰中這張卡是哪一邊的（換了造型的卡，圖跟著那一邊走）。
func make_card(id: String, k: float = 1.0, glow: Color = NO_COLOR, fancy: bool = false, pi: int = 0) -> Control:
	var d: Dictionary = DB.CARDS[id]
	var c := Control.new()
	c.size = CARD_SIZE * k
	c.custom_minimum_size = CARD_SIZE * k
	c.pivot_offset = CARD_SIZE * k / 2
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var spell: bool = d.type == "spell"
	var land_card: bool = d.type == "field"   # 領域：淡綠色的底、方正的金框
	var sly: bool = d.type == "secret"       # 暗招：紫色的底
	var task: bool = d.type == "quest"       # 任務：黃色的訂單紙
	var role: bool = d.type == "hero"        # 角色卡：淡紅色的底
	var paper := Color("e3efd2") if land_card else Color("e6d8f7") if sly else Color("f9e7b0") if task else Color("f7d9cf") if role else PAPER
	var body_style := sb(paper, INK, roundi(3 * k), roundi(12 * k), Color(0, 0, 0, 0.45), 6)
	if glow.a > 0.0:
		body_style = sb(paper, INK, roundi(3 * k), roundi(12 * k), glow, 14)
	elif d.has("up"):   # 黑白切升級過的卡：金色外框
		body_style = sb(Color("fff6d8"), Color("d9a520"), roundi(4 * k), roundi(12 * k), Color(GOLD, 0.55), 10)
	panel(c, Rect2(Vector2.ZERO, CARD_SIZE * k), body_style)
	var cls_col := Color(DB.CLS_COLOR[d.get("cls", "neutral")])
	if land_card:
		cls_col = Color("#" + str(DB.FIELDS[d.field.k].color)).lightened(0.25)
	var win_rect := Rect2(9 * k, 17 * k, 106 * k, 68 * k)
	var win_edge := Color("b8860b") if fancy or land_card else INK
	var win_bw := roundi((3 if fancy or land_card else 2) * k)
	var win_rad := roundi((34 if spell or sly else 2 if land_card or task else 8) * k)
	panel(c, win_rect, sb(cls_col.lerp(Color("fff1b8"), 0.45) if fancy else cls_col, win_edge, win_bw, win_rad))
	var scene := scene_tex(id)
	if scene != null:   # 頂級憨包：圖框裡是牠專屬的場景（角落已經照卡片類型切好），框線再疊一次蓋住接縫
		var bg := TextureRect.new()
		bg.texture = scene
		bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_SCALE
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(bg)
		bg.position = Vector2(10, 19) * k
		bg.size = Vector2(104, 64) * k
		panel(c, win_rect, sb(NO_COLOR, win_edge, win_bw, win_rad), true)
	art_node(c, Rect2(30 * k, 19 * k, 64 * k, 64 * k), card_img(id, pi), d.art, roundi(36 * k), "star" if fancy else "")
	# 卡名不用 label()：clip_text 要在放文字之前就開，不然名字長的標籤會被撐得比卡面寬，字就偏到右邊去
	var name_lbl := Label.new()
	name_lbl.clip_text = true
	name_lbl.text = d.name
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_lbl.add_theme_font_size_override("font_size", card_name_size(d.name, k))
	name_lbl.add_theme_color_override("font_color", INK)
	name_lbl.add_theme_font_override("font", font_bold)
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(name_lbl)
	name_lbl.position = Vector2(0, 85 * k)
	name_lbl.size = Vector2(124 * k, 20 * k)
	var body_text := card_text(d)
	wrap_label(c, Rect2(8 * k, 104 * k, 108 * k, 49 * k), body_text, card_text_size(body_text, k), INK)
	badge(c, Vector2(9, 9) * k, 17 * k, str(d.cost), COIN, Color.WHITE, roundi(19 * k))
	if d.has("rar"):
		gem(c, Vector2(113, 10) * k, 6.5 * k, d.rar)
	if spell:
		panel(c, Rect2(40 * k, 156 * k, 44 * k, 16 * k), sb(Color("6b4fa3"), INK, maxi(1, roundi(1.5 * k)), roundi(8 * k)))
		label(c, Rect2(40 * k, 155 * k, 44 * k, 17 * k), "法術", roundi(10 * k), Color.WHITE, true)
	elif land_card:
		panel(c, Rect2(40 * k, 156 * k, 44 * k, 16 * k), sb(Color("2f7a4a"), INK, maxi(1, roundi(1.5 * k)), roundi(3 * k)))
		label(c, Rect2(40 * k, 155 * k, 44 * k, 17 * k), "領域", roundi(10 * k), Color.WHITE, true)
	elif sly or task:
		panel(c, Rect2(40 * k, 156 * k, 44 * k, 16 * k), sb(Color("3b2163") if sly else Color("b07a10"), INK, maxi(1, roundi(1.5 * k)), roundi((8 if sly else 3) * k)))
		label(c, Rect2(40 * k, 155 * k, 44 * k, 17 * k), "暗招" if sly else "任務", roundi(10 * k), Color.WHITE, true)
	elif role:
		panel(c, Rect2(40 * k, 156 * k, 44 * k, 16 * k), sb(Color("a8322d"), GOLD, maxi(1, roundi(1.5 * k)), roundi(8 * k)))
		label(c, Rect2(40 * k, 155 * k, 44 * k, 17 * k), "角色", roundi(10 * k), Color.WHITE, true)
	else:
		badge(c, Vector2(11, 165) * k, 15 * k, str(d.atk), ATK_C, Color.WHITE, roundi(18 * k), false)
		badge(c, Vector2(113, 165) * k, 15 * k, str(d.hp), HP_C, Color.WHITE, roundi(18 * k))
	return c


## 卡名的字級：平常 14，名字太長就縮小到放得進卡面（最小 8）。
func card_name_size(text: String, k: float) -> int:
	var fs := roundi(14 * k)
	while fs > roundi(8 * k) and card_name_width(text, fs) > 114.0 * k:
		fs -= 1
	return fs


func card_name_width(text: String, fs: int) -> float:
	return font_bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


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
	art_node(c, Rect2(4, 2, 96, 96), card_img(m.id, m.owner), d.art, 56, "star" if cos_card(m.owner, m.id) else "")
	if m.get("stealth", false):
		# 躲攤下：頭上蓋著紅白條紋的攤位雨棚，底下暗暗的只看得到一雙眼睛
		panel(c, Rect2(4, 2, 96, 96), sb(Color(0.08, 0.05, 0.16, 0.6), NO_COLOR, 0, 14 if m.taunt else 20))
		var awning := plain(c, Rect2(10, 4, 84, 30))
		awning.draw.connect(func() -> void:
			for i in 7:
				var col := Color("d94a3a") if i % 2 == 0 else Color("fff4dc")
				awning.draw_rect(Rect2(i * 12, 0, 12, 18), col)
				awning.draw_circle(Vector2(i * 12 + 6, 18), 6.0, col)
			awning.draw_rect(Rect2(0, 0, 84, 3), INK))
		pix_icon(c, Vector2(38, 54), "eyes", 3.0)
	var icons: Array[String] = []
	if m.get("poison", false):
		icons.append("poison")
	if m.get("lifesteal", false):
		icons.append("blood")
	if m.get("reborn", false):
		icons.append("cat")
	if d.has("deathrattle"):
		icons.append("skull")
	if d.has("end_turn"):
		icons.append("hourglass")
	if d.has("spell_power"):
		icons.append("spark")
	if DB.dice_passive(d):
		icons.append("dice")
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


func shake(c: Control, move: bool = true) -> void:
	if speed <= 0.0:
		return
	var x := c.position.x
	c.modulate = Color(2.0, 1.5, 1.5)   # 閃白
	var tw := c.create_tween()
	if move:
		tw.tween_property(c, "position:x", x - 8, 0.04)
		tw.tween_property(c, "position:x", x + 8, 0.07)
		tw.tween_property(c, "position:x", x - 4, 0.05)
		tw.tween_property(c, "position:x", x, 0.04)
		tw.parallel().tween_property(c, "modulate", Color.WHITE, 0.18)
	else:
		tw.tween_property(c, "modulate", Color.WHITE, 0.25)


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
	render_table()
	render_field()
	render_hand()
	render_enemy_hand()
	if log_count != G.hist_n:
		log_count = G.hist_n
		render_history()
	var limit := maxi(srule("survive"), srule("deadline"))
	turn_lbl.text = ("第 %d／%d 回合" % [round_no(), limit]) if limit > 0 else "第 %d 回合" % round_no()
	if is_night() and (G.get("night_seen", false) or night_in_play()):   # 有【深夜】的卡在場：回合數後面掛一個「深夜」
		G["night_seen"] = true
		turn_lbl.text += "・深夜"
	clock_show()
	var mine := idle()
	end_btn.disabled = not mine
	end_btn.text = "結束回合" if (mine or G.active == 0) else "對手回合"
	style_button(end_btn, Color("69d86f") if (mine and not has_moves()) else COIN)
	if G.phase == "mulligan" and G.mull_done[0]:
		board_tip.text = "等待對手換牌…"
		board_tip.visible = true
	else:
		var of: Dictionary = G.get("offer", {})
		var waiting: bool = not of.is_empty() and int(of.pi) == 1
		board_tip.text = "對手正在三選一…" if waiting else "▼ 點一下場地，把牌打出去"
		board_tip.visible = waiting or (sel.get("type", "") == "card" and sel.get("targets") == null)
	arrow.queue_redraw()
	snap_dirty = true
	coach()
	if deck_tip.visible:
		show_deck_tip()


## 新手提示：第一次玩的人照著做一遍（出牌、攻擊、用能力、結束回合），做過的就不再提醒。
func coach() -> void:
	var text := ""
	if net_mode == "" and not sim and idle() and prof.tips.size() < COACH.size():
		var p := P(0)
		for tip in COACH:
			if prof.tips.has(tip[0]):
				continue
			var ok := false
			match tip[0]:
				"play":
					ok = p.hand.any(func(c: Dictionary) -> bool: return why_unplayable(0, c.uid) == "")
				"attack":
					ok = p.board.any(func(m: Dictionary) -> bool: return can_attack(m))
				"power":
					ok = power_ready(0)
				"end":
					ok = not has_moves()
			if ok:
				text = "【新手提示】\n" + str(tip[1])
				break
	coach_lbl.text = text
	coach_lbl.visible = text != ""


## 玩家做過這個動作了：之後不再提示。
func coach_done(id: String) -> void:
	if dry or sim or net_mode != "" or prof.tips.has(id):
		return
	prof.tips[id] = true
	save_profile()


## 自己牌庫裡還剩哪些牌（順序不透露，只列種類和張數）。
func show_deck_tip() -> void:
	clear(deck_tip)
	if G.is_empty() or G.phase != "play":
		deck_tip.visible = false
		return
	var cnt := {}
	var hidden := false   # 連線時加入房間的一方只收到牌庫張數，列不出明細
	for c in P(0).deck:
		if c is Dictionary and DB.CARDS.has(c.get("id", "")):
			cnt[c.id] = int(cnt.get(c.id, 0)) + 1
		else:
			hidden = true
	var ids: Array = cnt.keys()
	ids.sort_custom(func(a, b): return [DB.CARDS[a].cost, a] < [DB.CARDS[b].cost, b])
	var rh := clampf(440.0 / maxi(1, ids.size()), 15.0, 24.0)
	var h := 44.0 + maxi(1, ids.size()) * rh
	deck_tip.position = Vector2(806, clampf(410.0 - h / 2, 70.0, 700.0 - h))
	panel(deck_tip, Rect2(0, 0, 290, h), sb(Color(0.08, 0.06, 0.16, 0.97), GOLD, 2, 12, Color(0, 0, 0, 0.5), 8))
	label(deck_tip, Rect2(0, 6, 290, 26), "牌庫還剩 %d 張" % P(0).deck.size(), 16, PICK, true)
	if hidden:
		label(deck_tip, Rect2(0, 36, 290, 22), "加入房間的一方只看得到張數", 13, Color("d8cfee"))
	elif ids.is_empty():
		label(deck_tip, Rect2(0, 36, 290, 22), "抽完了，再抽會餓肚子受傷", 13, Color("ff8a8a"))
	var fs := roundi(clampf(rh * 0.62, 10.0, 14.0))
	var y := 36.0
	for id in ids:
		var d: Dictionary = DB.CARDS[id]
		panel(deck_tip, Rect2(8, y, 274, rh - 2), sb(Color(DB.CLS_COLOR[d.get("cls", "neutral")]), INK, 2, 5))
		var cl := label(deck_tip, Rect2(10, y, 24, rh - 2), str(d.cost), fs + 1, Color.WHITE, true)
		cl.add_theme_constant_override("outline_size", 5)
		cl.add_theme_color_override("font_outline_color", Color("a0541a"))
		label(deck_tip, Rect2(38, y, 190, rh - 2), d.name, fs, INK, true, HORIZONTAL_ALIGNMENT_LEFT)
		label(deck_tip, Rect2(226, y, 48, rh - 2), "× %d" % cnt[id], fs, INK, true, HORIZONTAL_ALIGNMENT_RIGHT)
		y += rh
	deck_tip.visible = true


func hide_deck_tip() -> void:
	deck_tip.visible = false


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
			if str(m.get("via", "")) == "summon":
				summon_in(c, str(m.id))
			else:
				pop_in(c)
		elif Time.get_ticks_msec() - m.hit_at < 350:
			shake(c, not lunge_off.has(m.uid))
		x += MINION_SIZE.x + 10.0


## 英雄列：名字（左）、頭像（正中間）、英雄能力（右）。
func render_hero(pi: int) -> void:
	var box: Control = hero_boxes[pi]
	clear(box)
	var p := P(pi)
	var h: Dictionary = DB.HEROES[p.hero_id]
	var pw: Dictionary = power_of(pi)
	var name_lbl := label(box, Rect2(0, 40, 168 if int(cos_look(pi).get("frame", 0)) > 0 else 176, 28), hero_name(pi), 17, CREAM, true, HORIZONTAL_ALIGNMENT_RIGHT)
	name_lbl.add_theme_constant_override("outline_size", 6)
	name_lbl.add_theme_color_override("font_outline_color", Color("160f30"))
	var tt := title_on(pi)
	if not tt.is_empty():
		var tw := 22.0 + str(tt.name).length() * 13.0 + (14.0 if tt.has("show") else 0.0)
		title_plate(box, Rect2(174 - tw, 70, tw, 22), str(tt.id), 12)
	if pi == 0 and G.phase == "play" and G.over == "":
		style_button(mk_button(box, Rect2(18, 38, 62, 32), "喊話", 14, toggle_emotes), Color("ffe9a8"))
	# 頭像
	var port := plain(box, Rect2(186, 0, HERO_SIZE, HERO_SIZE), Control.MOUSE_FILTER_STOP)
	var glow := Color(GOLD, 0.7)
	var gs := 4
	if is_target(p.hero.uid):
		glow = PICK
		gs = 18
	var showy := cos_hero(pi)
	if showy and gs < 10:
		glow = Color(1.0, 0.85, 0.3, 0.9)
		gs = 12
	panel(port, Rect2(0, 0, HERO_SIZE, HERO_SIZE), sb(Color(DB.CLS_COLOR[p.hero_id]), Color("b8860b") if showy else INK, 4, 22, glow, gs))
	var was: Array = mood_hp[pi]
	if int(was[0]) == game_id and p.hero.hp < int(was[1]):
		set_mood(pi, "hurt", 1100)
	elif int(was[0]) == game_id and p.hero.hp >= int(was[1]) + 2:
		set_mood(pi, "happy", 1100)
	mood_hp[pi] = [game_id, p.hero.hp]
	face_boxes[pi] = plain(port, Rect2(0, 0, HERO_SIZE, HERO_SIZE))
	draw_face(pi)
	draw_frame(port, HERO_SIZE, int(cos_look(pi).get("frame", 0)), int(cos_look(pi).get("star", 0)))
	var cold := is_frozen(p.hero)
	if cold:
		panel(port, Rect2(0, 0, HERO_SIZE, HERO_SIZE), sb(Color(0.56, 0.83, 1.0, 0.42), Color("d6f1ff"), 4, 22))
		pix_icon(port, Vector2(40, -18), "snow", 3.0)
	if p.hero.hp <= 10 and p.hero.hp > 0 and speed > 0.0 and not fast_sim:
		# 快沒血了：頭像外面一圈紅光一閃一閃
		var ws := sb(NO_COLOR, Color("ff3b3b"), 5, 24, Color(1, 0.2, 0.2, 0.6), 10)
		ws.draw_center = false
		var warn := panel(port, Rect2(-4, -4, HERO_SIZE + 8, HERO_SIZE + 8), ws)
		var wt := warn.create_tween().set_loops()
		wt.tween_property(warn, "modulate:a", 0.25, 0.45)
		wt.tween_property(warn, "modulate:a", 1.0, 0.45)
	badge(port, Vector2(98, 98), 20, str(p.hero.hp), HP_C, Color("ffe14d") if p.hero.hp < p.hero.max_hp else Color.WHITE, 22)
	if int(p.get("loaded", 0)) > 0:   # 灌鉛骰子還剩幾次
		var lead := plain(port, Rect2(-14, 78, 52, 30), Control.MOUSE_FILTER_PASS)
		panel(lead, Rect2(0, 0, 52, 30), sb(Color("2a1840"), GOLD, 2, 15))
		pix_icon(lead, Vector2(6, 6), "dice", 2.0)
		label(lead, Rect2(24, 0, 26, 30), "×%d" % int(p.loaded), 14, GOLD, true)
		lead.tooltip_text = "灌鉛骰子：接下來 %d 次一定擲出 6 點" % int(p.loaded)
	render_tricks(pi, box)
	nodes[p.hero.uid] = port
	port.gui_input.connect(_on_char_input.bind(p.hero.uid))
	if Time.get_ticks_msec() - p.hero.hit_at < 350:
		shake(port)
	# 英雄能力
	var pbox := plain(box, Rect2(306, 16, 76, 76), Control.MOUSE_FILTER_STOP)
	power_nodes[pi] = pbox
	var usable: bool = pi == 0 and idle() and power_ready(pi)
	var pglow := Color(0, 0, 0, 0.45)
	var pgs := 4
	if pi == 0 and sel.get("type", "") == "power":
		pglow = Color.WHITE
		pgs = 14
	elif usable:
		pglow = GREEN
		pgs = 12
	var off: bool = p.power_used or cold or power_block() != ""
	panel(pbox, Rect2(0, 0, 76, 76), sb(Color("3a2a6b") if not off else Color("2a2538"), GOLD if not off else Color("5a5470"), 3, 38, pglow, pgs))
	var picon := art_node(pbox, Rect2(6, 6, 64, 64), pw.get("img", ""), pw.art, 34, "plain" if showy and not off else "")
	if off:
		picon.modulate = Color(1, 1, 1, 0.35)
	badge(pbox, Vector2(38, 2), 12, str(pw.cost), COIN, Color.WHITE, 14)
	var pnote := ""
	if cold:
		pnote = "\n被凍結了，這回合不能用。"
	elif fld("no_power") > 0:
		pnote = "\n停電了，現在不能用。"
	elif power_block() != "":
		pnote = "\n十點以後不能叫賣，現在不能用。"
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


## 卡背。n：第幾款（0 是原本的），hid：哪位攤販的（花色在 meta.gd 的 LOOKS）。
func card_back(parent: Node, pos: Vector2, hid: String = "", n: int = 0) -> Control:
	var b := plain(parent, Rect2(pos, Vector2(58, 84)))
	b.pivot_offset = Vector2(29, 42)
	var look: Dictionary = META.look_data(hid, "back", n)
	panel(b, Rect2(0, 0, 58, 84), sb(Color(str(look.get("a", "b3261e"))), INK, 3, 8, Color(0, 0, 0, 0.4), 3))
	var inner := sb(NO_COLOR, Color(str(look.b)) if not look.is_empty() else Color(GOLD, 0.8), 2, 5)
	inner.draw_center = false
	panel(b, Rect2(6, 6, 46, 72), inner)
	if look.is_empty():
		label(b, Rect2(0, 20, 58, 44), "憨", 22, GOLD, true)
		return b
	var c := Color(str(look.b))
	if n >= 2:   # 第二款：再一圈內框、四個角有小方塊
		var in2 := sb(NO_COLOR, Color(c, 0.6), 1, 3)
		in2.draw_center = false
		panel(b, Rect2(10, 10, 38, 64), in2)
		for q in [Vector2(6, 6), Vector2(44, 6), Vector2(6, 70), Vector2(44, 70)]:
			panel(b, Rect2(q, Vector2(8, 8)), sb(c, INK, 1, 2))
	else:
		for k in 2:
			panel(b, Rect2(12, 14.0 + k * 52.0, 34, 4), sb(Color(c, 0.75), NO_COLOR, 0, 2))
	panel(b, Rect2(9, 22, 40, 40), sb(Color(c, 0.28), c, 2, 20))
	art_node(b, Rect2(11, 24, 36, 36), str(look.img), "", 16)
	return b


## 頭像框：1 木頭、2 不鏽鋼、3 金色。star：滿級之後的星星，掛在金框的上面。
func draw_frame(port: Control, sz: float, n: int, star: int = 0) -> void:
	var ex: Dictionary = META.look_extra("frame", n)
	if n <= 0 or (n > 3 and ex.is_empty()):
		return
	var main: Color = Color(str(ex.a)) if n > 3 else [Color("a5683a"), Color("b4c2cf"), Color("ffc83d")][n - 1]
	var lite: Color = Color(str(ex.b)) if n > 3 else [Color("d9a06a"), Color("f4fbff"), Color("fff2b0")][n - 1]
	var gem: Color = Color(str(ex.gem)) if n > 3 else Color("ff5a6a")
	var r := roundi(sz * 0.2)
	var rim := sb(NO_COLOR, INK, 2, r + 5, Color(main, 0.75) if n >= 3 else NO_COLOR, 10 if n >= 3 else 0)
	rim.draw_center = false
	panel(port, Rect2(-5, -5, sz + 10, sz + 10), rim)
	var body := sb(NO_COLOR, main, 6, r + 3)
	body.draw_center = false
	panel(port, Rect2(-3, -3, sz + 6, sz + 6), body)
	var line := sb(NO_COLOR, lite, 2, r + 1)
	line.draw_center = false
	panel(port, Rect2(-1, -1, sz + 2, sz + 2), line)
	var d := sz * 0.13   # 角落的釘子（木頭、鋼）或寶石（金）；右下角留給生命的數字
	for q in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1)]:
		var nail := panel(port, Rect2(Vector2(q.x * sz, q.y * sz) + Vector2(1 - 2 * q.x, 1 - 2 * q.y) * sz * 0.05 - Vector2(d, d) / 2, Vector2(d, d)),
			sb(gem if n >= 3 else lite, INK, 2, 3 if n >= 3 else roundi(d / 2)))
		if n >= 3:
			nail.pivot_offset = Vector2(d, d) / 2
			nail.rotation = PI / 4
	if star > 0 and n >= 3:
		var t := "★%d" % star
		var w := 26.0 + t.length() * 8.0
		label(port, Rect2((sz - w) / 2, -14, w, 20), t, 13, INK, true).add_theme_stylebox_override("normal", sb(GOLD, INK, 2, 9))


## 桌布：每個人的那半張桌子鋪自己的；場上有領域時會被領域蓋住。
func render_table() -> void:
	var key := ""
	for pi in 2:
		key += "%s%d|" % [P(pi).hero_id, int(cos_look(pi).get("table", 0))]
	if str(table_box.get_meta("key", "")) == key:
		return
	table_box.set_meta("key", key)
	clear(table_box)
	for pi in 2:
		draw_cloth(table_box, Rect2(10, 10.0 if pi == 1 else BOARD_RECT.size.y / 2, BOARD_RECT.size.x - 20, BOARD_RECT.size.y / 2 - 10),
			P(pi).hero_id, int(cos_look(pi).get("table", 0)), 3)


## 畫一塊桌布。motifs：上面淡淡地印幾個圖案。
func draw_cloth(parent: Control, rect: Rect2, hid: String, n: int, motifs: int) -> void:
	var look: Dictionary = META.look_data(hid, "table", n)
	if look.is_empty():
		return
	var c := plain(parent, rect)
	c.clip_contents = true
	panel(c, Rect2(Vector2.ZERO, rect.size), sb(Color(str(look.a)), NO_COLOR, 0, 9))
	var ink := Color(str(look.b))
	var pat := plain(c, Rect2(Vector2.ZERO, rect.size))
	pat.draw.connect(func() -> void: paint_cloth(pat, str(look.pat), ink))
	var m := minf(96.0, rect.size.y - 16.0)
	for i in motifs:
		var a := art_node(c, Rect2(rect.size.x * (i + 0.5) / motifs - m / 2, (rect.size.y - m) / 2, m, m), str(look.img), "", 40)
		a.modulate = Color(1, 1, 1, 0.2 if motifs > 1 else 0.6)


func paint_cloth(c: Control, pat: String, ink: Color) -> void:
	var w := c.size.x
	var h := c.size.y
	match pat:
		"check":
			for x in range(0, int(w), 48):
				c.draw_rect(Rect2(x, 0, 24, h), Color(ink, 0.3))
			for y in range(0, int(h), 48):
				c.draw_rect(Rect2(0, y, w, 24), Color(ink, 0.3))
		"stripe":
			for x in range(0, int(w), 56):
				c.draw_rect(Rect2(x, 0, 28, h), Color(ink, 0.35))
		"tile":
			for x in range(0, int(w), 40):
				c.draw_rect(Rect2(x, 0, 3, h), Color(ink, 0.45))
			for y in range(0, int(h), 40):
				c.draw_rect(Rect2(0, y, w, 3), Color(ink, 0.45))
		"brick":
			for row in ceili(h / 24.0):
				c.draw_rect(Rect2(0, row * 24, w, 3), Color(ink, 0.45))
				for x in range((row % 2) * 30, int(w), 60):
					c.draw_rect(Rect2(x, row * 24, 3, 24), Color(ink, 0.45))
		"mesh":
			for x in range(-int(h), int(w), 34):
				c.draw_line(Vector2(x, 0), Vector2(x + h, h), Color(ink, 0.3), 3.0)
				c.draw_line(Vector2(x + h, 0), Vector2(x, h), Color(ink, 0.3), 3.0)
		"wave":
			for y in range(8, int(h), 26):
				var pts := PackedVector2Array()
				for x in range(0, int(w) + 12, 12):
					pts.append(Vector2(x, y + 6.0 * sin(x * 0.05 + y)))
				c.draw_polyline(pts, Color(ink, 0.35), 4.0)
		"dots":
			for i in int(w * h / 900.0):   # 固定的「亂數」：每次畫出來都一樣
				var q := Vector2(fposmod(i * 137.5, w), fposmod(i * 71.3 + i * i * 0.37, h))
				c.draw_rect(Rect2(q, Vector2.ONE * (3.0 + i % 3 * 2.0)), Color(ink, 0.25 + 0.15 * (i % 3)))


func render_deck(pi: int) -> void:
	var box: Control = deck_boxes[pi]
	clear(box)
	var p := P(pi)
	var n: int = p.deck.size()
	if n > 0:
		for i in mini(3, int(ceil(n / 10.0))):
			card_back(box, Vector2(14 - i * 3.0, 6 - i * 2.0), str(p.hero_id), int(cos_look(pi).get("back", 0)))
	else:
		var empty := sb(NO_COLOR, Color(1, 1, 1, 0.25), 2, 8)
		empty.draw_center = false
		panel(box, Rect2(14, 6, 58, 84), empty)
	var jn := curse_n(pi)   # 牌庫裡被塞了幾張冥紙：兩邊都看得到
	label(box, Rect2(82, 8, 96, 20), ("牌庫・%s %d" % [DB.CARDS[DB.CURSE_CARD].name, jn]) if jn > 0 else "牌庫", 12 if jn > 0 else 13, Color("c9a6ff") if jn > 0 else Color(CREAM, 0.8),
		jn > 0, HORIZONTAL_ALIGNMENT_LEFT)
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
		if h.get("hide", false) and h.pi == 1:   # 對手設下的暗招
			panel(tile, Rect2(0, 0, 64, 64), sb(Color("3b2163"), SECRET_C, 3, 10))
			label(tile, Rect2(0, 0, 64, 62), "?", 36, Color("ecdcff"), true)
		else:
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
	if h.get("hide", false) and h.pi == 1:
		show_tip(tile, "對手設下一個暗招", "蓋著的，看不到是哪一張。你做了那件事它就會翻開。")
		return
	match h.kind:
		"play":
			show_preview(h.card, tile, "side", NO_COLOR, who_s + ("設下" if h.get("hide", false) else "打出") + ("　" + body if body != "" else ""))
		"flip", "quest":
			show_preview(h.card, tile, "side", NO_COLOR, who_s + ("的暗招翻開了" if h.kind == "flip" else "完成任務"))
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
	return hero_img(t.owner) if t.is_hero else t.id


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
	var fresh_n := 0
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
		var card := make_card(c.id, 1.0, glow, card_fancy(c.id))
		slot.add_child(card)
		if card_cost(0, c.id) != int(DB.CARDS[c.id].cost):   # 領域讓它變便宜：費用換成綠色
			badge(card, Vector2(9, 9), 17, str(card_cost(0, c.id)), COIN, Color("7dff6a"), 19)
		var chip := cnt_chip(c.id, 0)
		if not chip.is_empty():   # 看本場紀錄的卡：現在算幾份（或離門檻還差多少）；還沒有效果時是灰的。放左邊，手牌疊起來才不會被蓋住
			var chip_text := str(chip[0])
			badge(card, Vector2(14, 44), 14, chip_text, Color("4a2f7a") if chip[1] else Color("5c5566"), PICK if chip[1] else Color("d8cfee"), 14 if chip_text.length() <= 2 else 11, false)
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
			deal_in(card, fresh_n * 0.1)   # 新抽到的牌從牌庫飛進來
			fresh_n += 1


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

func float_text(uid: int, text: String, color: Color, kind: String = "") -> void:
	if dry:
		return
	net_fx({k = "float", u = uid, s = text, c = color.to_html(), e = kind})
	if speed <= 0.0 or fast_sim or not nodes.has(uid):
		return
	var n: Control = nodes[uid]
	if not is_instance_valid(n):
		return
	var c := center_of(n)
	# 同一個角色短時間內連續冒字：一個一個往上疊，才不會糊在一起
	var now := Time.get_ticks_msec()
	var st: Array = float_stack.get(uid, [0, 0])
	var slot: int = (int(st[1]) + 1) if now - int(st[0]) < 500 else 0
	float_stack[uid] = [now, slot]
	var big := kind == "hit"
	var holder := plain(fx, Rect2(c + Vector2(0, -slot * 32.0), Vector2.ZERO))
	holder.z_index = 28
	var fsize := 34 if text.length() <= 4 else 22
	if big:
		# 傷害：白色數字配紅色的爆炸形，數字越大爆得越大
		var sp := FX.Splat.new()
		sp.r = clampf(26.0 + absi(int(text)) * 2.2, 28.0, 50.0)
		sp.shape_seed = randi()
		holder.add_child(sp)
		color = Color.WHITE
		fsize = 40
	else:
		holder.position += Vector2(randf_range(-12, 12), randf_range(-6, 6))
	var l := label(holder, Rect2(-110, -27, 220, 52), text, fsize, color, true)
	l.add_theme_constant_override("outline_size", 10)
	l.add_theme_color_override("font_outline_color", Color("1a1020"))
	holder.scale = Vector2(0.4, 0.4)
	var tw := holder.create_tween()
	tw.tween_property(holder, "scale", Vector2(1.18, 1.18), 0.09)
	tw.tween_property(holder, "scale", Vector2.ONE, 0.08)
	tw.tween_interval(0.38 if big else 0.22)
	tw.tween_property(holder, "position:y", holder.position.y - 42, 0.5).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(holder, "modulate:a", 0.0, 0.5).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(holder.queue_free)
	char_fx(uid, kind, text, c)


func is_hero_uid(uid: int) -> bool:
	return not G.is_empty() and (int(P(0).hero.uid) == uid or int(P(1).hero.uid) == uid)


## 打中的那一下頓一下（hit-stop）：整個畫面幾乎停住幾十毫秒，再繼續。頓多久由回饋的等級決定（見 FEEL），最多 150 毫秒。
## 用實際時間算，由 _process 放開，所以就算對戰中途被放棄也不會卡在慢動作。
func hit_stop(ms: int) -> void:
	if quiet() or sim or ms <= 0:
		return
	if hitstop_until > 0:
		return   # 已經在頓了：共用同一個結束時間，不會一下接一下越頓越久
	if prof.opt.fast:
		ms = int(ms * 0.6)
	hitstop_until = Time.get_ticks_msec() + mini(ms, 150)
	Engine.time_scale = 0.05


func lunge(a_uid: int, t_uid: int) -> void:
	net_fx({k = "lunge", a = a_uid, b = t_uid})
	if quiet() or not nodes.has(a_uid) or not nodes.has(t_uid):
		return
	var a: Control = nodes[a_uid]
	var t: Control = nodes[t_uid]
	if not is_instance_valid(a) or not is_instance_valid(t):
		return
	# 先往後蓄力，再衝過去撞；撞完的回程在重畫之後由 lunge_back() 接著演
	a.z_index = 20
	var home := a.position
	var delta := (center_of(t) - center_of(a)) * 0.78
	var dirn := delta.normalized()
	snd("attack_swing", 0.9, 1.0, 0.1)
	var tw := a.create_tween()
	tw.tween_property(a, "position", home - dirn * 20.0, 0.11 * speed).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(a, "scale", Vector2(1.12, 1.12), 0.11 * speed)
	tw.tween_property(a, "position", home + delta, 0.12 * speed).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await wait(0.24)
	if net_mode != "guest":
		lunge_off[a_uid] = delta


func banner(text: String) -> void:
	if speed <= 0.0 or fast_sim:
		return
	var mine := text == "你的回合"
	var k := clampf(speed, 0.25, 1.0)
	snd("turn_start" if mine else "turn_enemy")
	banner_lbl.text = text
	banner_lbl.add_theme_color_override("font_color", PICK if mine else Color("ffb0a0"))
	banner_lbl.modulate.a = 0.0
	banner_lbl.pivot_offset = banner_lbl.size / 2
	banner_lbl.scale = Vector2(1.5, 1.5)
	banner_lbl.visible = true
	banner_bg.scale = Vector2(1.0, 0.0)
	banner_bg.modulate.a = 1.0
	banner_bg.visible = true
	var tw := create_tween()
	tw.tween_property(banner_bg, "scale:y", 1.0, 0.12 * k)
	tw.parallel().tween_property(banner_lbl, "modulate:a", 1.0, 0.15 * k)
	tw.parallel().tween_property(banner_lbl, "scale", Vector2.ONE, 0.2 * k).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.42 * k)
	tw.tween_property(banner_lbl, "modulate:a", 0.0, 0.2 * k)
	tw.parallel().tween_property(banner_bg, "modulate:a", 0.0, 0.2 * k)
	await wait(0.95)
	banner_lbl.visible = false
	banner_bg.visible = false


func reveal(id: String) -> void:
	if speed <= 0.0:
		return
	clear(reveal_box)
	panel(reveal_box, Rect2(-8, -36, 202, 312), sb(Color(0.08, 0.06, 0.16, 0.96), GOLD, 2, 12))
	label(reveal_box, Rect2(0, -32, 186, 24), "對手打出", 15, PICK, true)
	reveal_box.add_child(make_card(id, 1.5, NO_COLOR, false, 1))
	reveal_box.visible = true
	await wait(1.0)
	reveal_box.visible = false


func hint(text: String, err: bool = true) -> void:
	if speed <= 0.0:
		return
	if err:
		snd("ui_error", 0.8)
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
	preview.add_child(make_card(id, k, glow, fancy_in_game(id)))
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
	if sel.get("targets") == null:
		return
	var st: String = sel.get("type", "")
	var col := Color("ff5a5a")
	if st == "card" or st == "drag":
		col = Color("c98bff")
	elif st == "power":
		col = PICK
	# 滑鼠底下有可以指定的目標：畫一個跳動的準星，箭頭會吸過去
	var locked: bool = hover_uid != 0 and nodes.has(hover_uid) and is_instance_valid(nodes[hover_uid])
	var b: Vector2 = mouse_pos - stage.global_position
	if locked:
		b = center_of(nodes[hover_uid])
		var beat := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 80.0)
		var rr := 64.0 + beat * 5.0
		arrow.draw_arc(b, rr, 0.0, TAU, 44, Color("3a0b12"), 9.0, true)
		arrow.draw_arc(b, rr, 0.0, TAU, 44, col, 5.0, true)
		for i in 4:
			var dv := Vector2.from_angle(TAU * i / 4.0 + PI / 4)
			arrow.draw_line(b + dv * (rr - 12), b + dv * (rr + 12), col, 6.0, true)
		if st == "minion":
			_draw_trade(b)
	if st == "drag":
		return
	var src = power_node if st == "power" else nodes.get(sel.uid)
	if src == null or not is_instance_valid(src):
		return
	var a: Vector2 = center_of(src)
	if a.distance_to(b) < 30:
		return
	var c := (a + b) / 2 + Vector2(0, -minf(120.0, 40.0 + a.distance_to(b) * 0.2))
	var pts := PackedVector2Array()
	for i in 33:
		var t := i / 32.0
		pts.append(a.lerp(c, t).lerp(c.lerp(b, t), t))
	var dir := (pts[32] - pts[30]).normalized()
	var nrm := Vector2(-dir.y, dir.x)
	pts[32] = b - dir * 18
	arrow.draw_polyline(pts, Color("3a0b12"), 14.0, true)
	arrow.draw_polyline(pts, col, 8.0, true)
	# 沿著箭身往前流動的小箭頭
	var flow := fposmod(Time.get_ticks_msec() / 1000.0 * 1.8, 1.0)
	for j in 6:
		var u := (j + flow) / 6.0
		if u < 0.06 or u > 0.9:
			continue
		var idx := mini(31, int(u * 32))
		var p := pts[idx]
		var dj := (pts[idx + 1] - p).normalized()
		var nj := Vector2(-dj.y, dj.x)
		arrow.draw_colored_polygon(PackedVector2Array([p + dj * 9, p - dj * 5 + nj * 6, p - dj * 5 - nj * 6]), Color(1, 1, 1, 0.8))
	arrow.draw_colored_polygon(PackedVector2Array([b + dir * 10, b - dir * 30 + nrm * 24, b - dir * 30 - nrm * 24]), Color("3a0b12"))
	arrow.draw_colored_polygon(PackedVector2Array([b + dir * 4, b - dir * 25 + nrm * 17, b - dir * 25 - nrm * 17]), col)


## 瞄準攻擊目標時，先告訴玩家這一下的結果：目標會不會倒、自己的手下會不會陣亡。
func _draw_trade(at: Vector2) -> void:
	var att = find_char(int(sel.get("uid", 0)))
	var tgt = find_char(hover_uid)
	if att == null or tgt == null or att.is_hero:
		return
	var blocked: bool = not tgt.is_hero and tgt.get("shield", false)
	var hit: int = att.atk + more_hurt(tgt)    # 打出去、被反擊各是幾點
	var back: int = tgt.atk + more_hurt(att)
	var poisoned: bool = not tgt.is_hero and att.get("poison", false) and hit < tgt.hp
	var kill: bool = not blocked and (hit >= tgt.hp or poisoned)
	var text := ("毒死！" if poisoned else "擊倒！") if kill else ("被鍋蓋擋住" if blocked else "剩 %d 點生命" % (tgt.hp - hit))
	if kill and tgt.get("reborn", false):
		text += "（會復活）"
	_aim_tag(at + Vector2(0, -92), text, Color("ff4d4d") if kill else Color("3a2a6b"))
	if not tgt.is_hero and tgt.atk > 0:
		var mine: Vector2 = center_of(nodes[att.uid]) if nodes.has(att.uid) and is_instance_valid(nodes[att.uid]) else at
		var safe: bool = att.get("shield", false)
		var die: bool = not safe and (back >= att.hp or tgt.get("poison", false))
		_aim_tag(mine + Vector2(0, 76), "會陣亡" if die else ("鍋蓋擋下" if safe else "反擊 -%d" % back), Color("8a1c2c") if die else Color("3a2a6b"))


func _aim_tag(center: Vector2, text: String, bg: Color) -> void:
	var fs := 17
	var w: float = font_bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 22.0
	var r := Rect2(center.x - w / 2, center.y - 15, w, 30)
	arrow.draw_style_box(sb(bg, Color.WHITE, 2, 10, Color(0, 0, 0, 0.5), 4), r)
	arrow.draw_string(font_bold, Vector2(r.position.x, r.position.y + 21), text, HORIZONTAL_ALIGNMENT_CENTER, w, fs, Color.WHITE)


# ============================================================ 演出：音效、粒子、飛行的卡片

## 現在不演出（電腦在腦中試打、模擬對戰、速度歸零）。
func quiet() -> bool:
	return dry or fast_sim or speed <= 0.0


func snd(sound: String, vol: float = 1.0, pitch: float = 1.0, jitter: float = 0.0) -> void:
	if dry or sim or audio == null:
		return
	audio.play(sound, vol, pitch, jitter)


func music(track: String) -> void:
	if audio != null and not sim:
		audio.music(track)


## 加一點震度。好幾下疊在一起不會直接相加（不然範圍傷害打五個人就震到最大）：取大的那個，再加小的一成半，最多 1。
func add_trauma(amount: float) -> void:
	if quiet() or amount <= 0.0 or not prof.opt.shake:
		return
	trauma = minf(1.0, maxf(trauma, amount) + minf(trauma, amount) * 0.15)


## 這一級的數字。u（0～1）：在這一級裡偏輕還是偏重。
func feel(tier: int, u: float = 0.5) -> Dictionary:
	var f: Dictionary = FEEL[clampi(tier, FB_S, FB_L)]
	u = clampf(u, 0.0, 1.0)
	return {trauma = lerpf(f.trauma[0], f.trauma[1], u), stop = int(round(lerpf(f.stop[0], f.stop[1], u))),
		bits = int(round(lerpf(f.bits[0], f.bits[1], u))), power = f.power, life = f.life, size = f.size}


func feel_bits(tier: int, u: float = 0.5) -> int:
	return int(feel(tier, u).bits)


## 一個事件的回饋，一次給齊：震動、頓一下、一把粒子。stop = false：只震和噴粒子，不頓（不是「打中」的事）。
func feedback(tier: int, pos: Vector2, color: Color, u: float = 0.5, stop: bool = true, grav: float = 520.0, parent: Node = null) -> void:
	if quiet():
		return
	var f := feel(tier, u)
	add_trauma(f.trauma)
	if stop:
		hit_stop(int(f.stop))
	burst(pos, color, int(f.bits), float(f.power), float(f.life), float(f.size), grav, parent)


## 一下傷害算哪一級、在那一級裡多重：[等級, u]。
## 手下：1 點是小、2～4 點是中、5 點以上是大。打在攤販身上至少是中，5 點以上是大。
func hit_feel(amount: int, on_hero: bool) -> Array:
	if amount >= 5:
		return [FB_L, (amount - 5) / 5.0]
	if on_hero:
		return [FB_M, (amount - 1) / 3.0]
	if amount >= 2:
		return [FB_M, (amount - 2) / 2.0]
	return [FB_S, 0.5]


## 節點中心在舞台上的位置。
func center_of(n: Control) -> Vector2:
	return n.get_global_transform() * (n.size / 2) - stage.global_position


func char_pos(uid: int) -> Vector2:
	var n = nodes.get(uid)
	if n == null or not is_instance_valid(n):
		return Vector2(W / 2, H / 2)
	return center_of(n)


## 一次噴出一把方塊粒子（像素風）。grav 是負的就往上飄。
func burst(pos: Vector2, color: Color, n: int = 14, power: float = 240.0, life: float = 0.5, psize: float = 6.0, grav: float = 520.0, parent: Node = null) -> void:
	if quiet():
		return
	var p := CPUParticles2D.new()
	p.position = pos
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = maxi(1, n)
	p.lifetime = life
	p.direction = Vector2.UP
	p.spread = 180.0
	p.initial_velocity_min = power * 0.35
	p.initial_velocity_max = power
	p.gravity = Vector2(0, grav)
	p.scale_amount_min = psize * 0.5
	p.scale_amount_max = psize
	p.color = color
	p.hue_variation_min = -0.03
	p.hue_variation_max = 0.03
	var ramp := Gradient.new()
	ramp.set_color(0, Color.WHITE)
	ramp.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = ramp
	(parent if parent != null else fx).add_child(p)
	p.emitting = true
	get_tree().create_timer(life + 0.3).timeout.connect(p.queue_free)


## 擴散（或收攏）的圓環。
func ring(pos: Vector2, color: Color, r0: float, r1: float, dur: float = 0.35, width: float = 8.0, parent: Node = null) -> void:
	if quiet():
		return
	var r := FX.Ring.new()
	r.position = pos
	r.color = color
	r.radius = r0
	r.width = width
	(parent if parent != null else fx).add_child(r)
	var tw := r.create_tween().set_parallel(true)
	tw.tween_property(r, "radius", r1, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(r, "width", 0.5, dur)
	tw.tween_property(r, "modulate:a", 0.0, dur).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(r.queue_free)


## 一閃即逝的四角星。
func glint(pos: Vector2, color: Color, r: float = 34.0, parent: Node = null) -> void:
	if quiet():
		return
	var g := FX.Glint.new()
	g.position = pos
	g.color = color
	g.r = r
	g.scale = Vector2(0.2, 0.2)
	g.rotation = randf() * 0.6
	(parent if parent != null else fx).add_child(g)
	var tw := g.create_tween()
	tw.tween_property(g, "scale", Vector2.ONE, 0.07)
	tw.tween_property(g, "scale", Vector2.ZERO, 0.18)
	tw.parallel().tween_property(g, "rotation", g.rotation + 0.8, 0.18)
	tw.tween_callback(g.queue_free)


## 整個畫面閃一下。
func flash(color: Color, alpha: float = 0.35, dur: float = 0.3, parent: Node = null) -> void:
	if quiet() or not prof.opt.get("flash", true):   # 設定裡可以把整個畫面的閃光關掉
		return
	var c := ColorRect.new()
	c.color = Color(color, alpha)
	c.size = Vector2(W, H)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(parent if parent != null else fx).add_child(c)
	var tw := c.create_tween()
	tw.tween_property(c, "modulate:a", 0.0, dur)
	tw.tween_callback(c.queue_free)


## 一顆拖著尾巴的光球從 a 飛到 b（走一點弧線）。tex：讓一張小圖跟著飛（攤販能力的圖示）。
func orb(a: Vector2, b: Vector2, color: Color, dur: float = 0.26, tex: Texture2D = null) -> void:
	if quiet():
		return
	var o := FX.Orb.new()
	o.color = color
	o.position = a
	o.z_index = 26
	fx.add_child(o)
	if tex != null:
		var pic := TextureRect.new()
		pic.texture = tex
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.size = Vector2(48, 48)
		pic.position = Vector2(-24, -24)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		o.add_child(pic)
		o.r = 7.0
	var mid := (a + b) / 2 + Vector2(0, -minf(90.0, a.distance_to(b) * 0.25))
	var tw := o.create_tween()
	tw.tween_method(func(u: float) -> void: o.position = a.lerp(mid, u).lerp(mid.lerp(b, u), u), 0.0, 1.0, dur * speed).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(o.queue_free)


## 角色身上的效果（粒子＋音效）。kind 由 damage()、heal() 這些規則函式帶進來。
func char_fx(uid: int, kind: String, text: String, c: Vector2) -> void:
	var is_hero: bool = not G.is_empty() and (uid == P(0).hero.uid or uid == P(1).hero.uid)
	match kind:
		"hit":
			var amount := absi(int(text))
			var hf := hit_feel(amount, is_hero)
			feedback(int(hf[0]), c, Color("ff5a3d"), float(hf[1]))
			glint(c, Color.WHITE, 30.0 + amount * 3.0)
			if is_hero:
				snd("hit_hero", 1.0, 1.0, 0.05)
				if uid == P(0).hero.uid:
					flash(Color("ff2a2a"), 0.16, 0.3)
			elif amount >= 5:
				snd("hit_big", 1.0, 1.0, 0.06)
			else:
				snd("hit_small", 1.0, 1.0, 0.1)
		"block":
			glint(c, Color("ffe08a"), 46.0)
			ring(c, Color("ffe08a"), 30.0, 84.0, 0.3, 6.0)
			feedback(FB_M, c, Color("ffe08a"), 0.4)
			snd("shield_block")
		"heal":
			burst(c + Vector2(0, 20), Color("7dff8f"), feel_bits(FB_S, 1.0), 120.0, 0.7, 6.0, -260.0)
			snd("heal", 0.9, 1.0, 0.05)
		"buff":
			burst(c + Vector2(0, 26), PICK, feel_bits(FB_S, 1.0), 110.0, 0.6, 5.0, -300.0)
			ring(c, Color(PICK, 0.8), 20.0, 62.0, 0.3, 4.0)
			snd("buff", 0.9, 1.0, 0.06)
		"shield":
			ring(c, Color("ffe08a"), 78.0, 56.0, 0.28, 6.0)
			snd("shield_up", 0.9, 1.0, 0.06)
		"freeze":
			burst(c, ICE, feel_bits(FB_M, 0.7), 180.0, 0.55, 6.0, 300.0)
			ring(c, Color(ICE, 0.9), 16.0, 70.0, 0.3, 5.0)
			snd("freeze", 0.9, 1.0, 0.06)
		"thaw":
			burst(c, PICK, feel_bits(FB_S), 120.0, 0.4, 4.0)
		"destroy":
			feedback(FB_M, c, Color("9a5cff"), 1.0, false)
			glint(c, Color("d9b8ff"), 46.0)
			snd("shatter", 0.9, 0.9, 0.05)
		"debuff":
			burst(c, Color("c9a6ff"), feel_bits(FB_S, 1.0), 140.0, 0.5, 5.0, 400.0)
			snd("debuff")
		"steal":
			burst(c, Color("c9a6ff"), feel_bits(FB_S, 1.0), 160.0, 0.45, 5.0)
			snd("steal")
		"bounce":
			snd("bounce")
		"coin":
			burst(c, COIN, feel_bits(FB_S, 1.0), 180.0, 0.5, 5.0)
			snd("coin_gain", 0.9)


## 手下陣亡：噴一把碎屑。
func death_fx(uid: int, id: String) -> void:
	net_fx({k = "die", u = uid, id = id})
	if quiet() or not nodes.has(uid) or not is_instance_valid(nodes[uid]):
		return
	var c := center_of(nodes[uid])
	feedback(FB_M, c, Color("c9c2dd"), 0.0, false, 200.0)   # 陣亡：中級，不另外頓（打死它的那一下已經頓過）
	if DB.CARDS.has(id):
		burst(c, Color(DB.CLS_COLOR[DB.CARDS[id].get("cls", "neutral")]), feel_bits(FB_S, 1.0), 260.0, 0.5, 5.0)
	snd("death", 0.9, 1.0, 0.08)


## 攻擊者衝回自己的位置（render 之後呼叫：新畫出來的節點從撞擊點彈回去）。
func lunge_back(uid: int) -> void:
	if not lunge_off.has(uid):
		return
	var off: Vector2 = lunge_off[uid]
	lunge_off.erase(uid)
	if quiet() or not nodes.has(uid) or not is_instance_valid(nodes[uid]):
		return
	var n: Control = nodes[uid]
	var home := n.position
	n.position = home + off
	n.z_index = 20
	var tw := n.create_tween()
	tw.tween_property(n, "position", home, 0.22 * maxf(speed, 0.3)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void: n.z_index = 0)


## 手牌那張卡（或對手的手牌區）在舞台上的位置：打出的牌從這裡飛出來。
func hand_origin(pi: int, uid: int) -> Vector2:
	if pi == 0 and nodes.has(uid) and is_instance_valid(nodes[uid]):
		return center_of(nodes[uid])
	return Vector2(W / 2, 640.0) if pi == 0 else Vector2(W / 2, 4.0)


## 這張卡在對戰裡要不要用動態卡面（任何一方兌換過就算）。
func fancy_in_game(id: String) -> bool:
	if G.is_empty():
		return card_fancy(id) or (screen == "crumbs" and owned(id) > 0)   # 兌換所：放大看的時候可以先試看
	for pi in 2:
		var cos: Dictionary = P(pi).get("cos", {})
		if cos.get("all", false) or cos.get("cards", {}).has(id):
			return true
	return false


## 一張飛在特效層的卡面，中心在 from，大小是手牌的 k 倍。用兩倍大的卡面縮小來畫，放大時字才不會糊。
func fly_card(id: String, from: Vector2, k: float) -> Control:
	var card := make_card(id, 2.0, NO_COLOR, fancy_in_game(id))
	card.position = from - CARD_SIZE
	card.scale = Vector2(k, k) / 2.0
	card.z_index = 30
	fx.add_child(card)
	return card


func move_card(card: Control, to: Vector2, k: float, dur: float, trans: int = Tween.TRANS_CUBIC) -> void:
	var tw := card.create_tween().set_parallel(true)
	tw.tween_property(card, "position", to - CARD_SIZE, dur * speed).set_trans(trans).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "scale", Vector2(k, k) / 2.0, dur * speed).set_trans(trans).set_ease(Tween.EASE_OUT)
	await wait(dur)


func fade_free(n) -> void:
	if n == null or not is_instance_valid(n):
		return
	var tw: Tween = n.create_tween()
	tw.tween_property(n, "modulate:a", 0.0, 0.18)
	tw.tween_callback(n.queue_free)


## 出牌的演出。回傳飛在半空中的那張卡（法術從它身上放出光球；手下接著落到場上）；不演出時回傳 null。
func show_play(pi: int, id: String, from: Vector2, full = null):
	if DB.CARDS.has(id) and (DB.rar_of(id) >= 3 or int(DB.CARDS[id].cost) >= 6):
		set_mood(pi, "proud", 2200)
		if pi == 0 and DB.rar_of(id) >= 3 and not (DB.rar_of(id) >= 4 and (show_full() if full == null else bool(full))):
			my_say("big")   # 頂級憨包演專屬登場動畫的時候不喊：泡泡會擋到
	if quiet() or not DB.CARDS.has(id):
		return null
	var d: Dictionary = DB.CARDS[id]
	snd("card_play", 0.9, 1.0, 0.06)
	var card := fly_card(id, from, 0.6 if pi == 1 else 1.0)
	if d.get("rar", 0) >= 4 and (show_full() if full == null else bool(full)):
		return await top_act(card, id, pi)   # 頂級憨包：在牌桌上演一段專屬的登場動畫
	if d.get("rar", 0) >= 3:
		await grand_entrance(card, id, pi)
		return card
	var show_c := SHOW_RECT.get_center()
	if pi == 1:
		# 對手出的牌：先亮在左邊，讓玩家看清楚是什麼
		var tag := label(card, Rect2(0, -52, CARD_SIZE.x * 2, 42), "對手打出", 28, PICK, true)
		tag.add_theme_stylebox_override("normal", sb(Color(0.08, 0.06, 0.16, 0.96), GOLD, 3, 14))
		await move_card(card, show_c, 1.5, 0.25)
		await wait(0.75)
		if is_instance_valid(tag):
			tag.queue_free()
	elif d.type != "minion":
		await move_card(card, show_c, 1.5, 0.2)
		await wait(0.12)
	return card


## 頂級憨包要不要演專屬的登場動畫（設定裡可以改成簡短版；自動測試除非指定，一律走簡短版，時間才抓得準）。
func show_full() -> bool:
	return bool(prof.opt.get("show", true)) and (not sim or dev_show)


## 等 t 秒（照畫面的時間算，不乘對戰速度）。登場動畫被點掉（token 換了）就馬上回來，回傳 false。
func show_hold(t: float, token: int, gid: int) -> bool:
	while t > 0.0 and token == intro_seq and gid == game_id:
		await get_tree().process_frame
		t -= get_process_delta_time()
	if gid != game_id:
		if token == intro_seq:
			clear(intro_layer)
			intro_layer.visible = false
		await never
	return token == intro_seq


## 頂級憨包的專屬登場動畫，前後加起來大約 5 秒（快速模式 3.75 秒），直接在牌桌上演：
##   卡面先亮在左邊（跟平常對手出牌一樣，讓人看清楚是哪一張），牌桌暗一點；
##   接著那張卡自己的一段動畫畫在牌桌上（scripts/acts.gd，一張卡一段），主角最後縮到它要去的位置。
## 手下：演完回傳 null，由 land() 讓它重重落地；其他類型回傳停在左邊的卡面，後面照原本的流程走。
## 單機可以點一下跳過；連線對戰不能跳（兩邊要一起演完，後面的演出才不會疊在一起）。
func top_act(card: Control, id: String, pi: int):
	var d: Dictionary = DB.CARDS[id]
	var k := clampf(speed, 0.4, 1.0) * (0.75 if prof.opt.fast else 1.0)
	var can_skip := net_mode == ""
	intro_seq += 1
	var token := intro_seq
	var gid := game_id
	show_on = id
	clear(intro_layer)
	intro_layer.visible = true   # 這一層是空的，只用來接「點一下跳過」
	intro_layer.mouse_filter = Control.MOUSE_FILTER_STOP if can_skip else Control.MOUSE_FILTER_IGNORE
	if can_skip:
		label(intro_layer, Rect2(SHOW_RECT.position.x, SHOW_RECT.end.y + 10, SHOW_RECT.size.x, 24), "點一下跳過", 15, Color(CREAM, 0.75))
	var veil := ColorRect.new()
	veil.color = Color(0.03, 0.02, 0.08, 0.0)
	veil.size = Vector2(W, H)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx.add_child(veil)
	fx.move_child(veil, 0)
	var backdrop := stage_open(id, k)
	veil.create_tween().tween_property(veil, "color:a", 0.5 if backdrop == null else 0.34, 0.25 * k)   # 有舞台的時候別蓋太暗
	snd("top_enter")
	var tag := label(card, Rect2(0, -52, CARD_SIZE.x * 2, 42), "%s打出" % who(pi), 28, PICK, true)
	tag.add_theme_stylebox_override("normal", sb(Color(0.08, 0.06, 0.16, 0.96), GOLD, 3, 14))
	var at := SHOW_RECT.get_center()
	var ct := card.create_tween().set_parallel(true)
	ct.tween_property(card, "position", at - CARD_SIZE, 0.3 * k).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	ct.tween_property(card, "scale", Vector2(1.5, 1.5) / 2.0, 0.3 * k).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var act := act_node(id, pi)
	act.rate = 1.0 / k
	act.z_index = 26   # 蓋過場上的東西和喊話泡泡，壓在左邊那張卡面下面
	act.cue.connect(_on_act_cue)
	fx.add_child(act)
	var alive := await show_hold(0.35 * k, token, gid)
	if alive:
		act.playing = true
		alive = await show_hold(float(act.dur) * k, token, gid)
	# ---- 收掉（被跳過也走這裡）
	if ct.is_valid():
		ct.kill()
	if token == intro_seq:
		clear(intro_layer)
		intro_layer.visible = false
	intro_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	if is_instance_valid(act):
		act.queue_free()
	fade_free(veil)
	stage_close(backdrop, k)
	show_on = ""
	if not is_instance_valid(card):
		return null
	if is_instance_valid(tag):
		tag.queue_free()
	if d.type == "minion":
		fade_free(card)   # 主角已經縮到場上的位置了：卡面淡掉，接下來由 land() 讓它落地
		return null
	card.position = at - CARD_SIZE
	card.scale = Vector2(1.5, 1.5) / 2.0
	return card


## 幫一張卡準備它的登場動畫：把牌桌上各個位置（誰的英雄、哪一排、手下站哪裡、最後要落在哪）告訴它。
func act_node(id: String, pi: int) -> Control:
	var d: Dictionary = DB.CARDS[id]
	var act = ACTS.new()
	act.key = ACTS.key_of(DB.base_of(id))
	act.dur = ACTS.dur_of(DB.base_of(id))
	var pic_id := card_img(id, pi)
	act.tex = anim_tex(pic_id) if prof.opt.anim else null
	if act.tex == null:
		act.tex = art_tex(pic_id) if art_tex(pic_id) != null else art_tex("placeholder")
	for pname in ACTS.PICS.get(act.key, []):
		act.pic[pname] = art_tex(str(pname))
	act.font = font_bold
	act.rc = Color(DB.RARITY[DB.rar_of(id)].color)
	act.up = -1.0 if pi == 0 else 1.0
	act.own_y = 378.0 if pi == 0 else 218.0
	act.foe_y = 218.0 if pi == 0 else 378.0
	act.own_hero = Vector2(W / 2, HERO_Y[pi] + HERO_SIZE / 2)
	act.foe_hero = Vector2(W / 2, HERO_Y[1 - pi] + HERO_SIZE / 2)
	act.own_hand = Vector2(W / 2, 660.0) if pi == 0 else Vector2(W / 2, 10.0)
	act.foe_hand = Vector2(W / 2, 10.0) if pi == 0 else Vector2(W / 2, 660.0)
	act.coin_at = Vector2(1130, 676) if pi == 0 else Vector2(1130, 42)
	act.quest_at = (hero_boxes[pi] as Control).position + QUEST_AT.get_center()
	act.secret_at = secret_spot(pi, secrets_of(pi).size())
	for m in P(1 - pi).board:
		act.foes.append(char_pos(m.uid))
	for m in P(pi).board:
		act.mine.append(char_pos(m.uid))
	var n: int = P(pi).board.size()
	if d.type == "minion":   # 新手下排在最右邊；整排會重新置中，所以照「多一個之後」的排法算
		act.kind = "minion"
		act.goal = Vector2(BOARD_RECT.position.x + (BOARD_RECT.size.x - ((n + 1) * MINION_SIZE.x + n * 10.0)) / 2 + n * (MINION_SIZE.x + 10.0) + MINION_SIZE.x / 2, act.own_y)
	elif d.type == "hero":
		act.kind = "hero"
		act.goal = act.own_hero
	else:
		act.kind = "other"
		act.goal = act.mid
	act.num = {hand = P(pi).hand.size(), flips = did_n(pi, "flip")}
	return act


func _on_act_cue(kind: String, a, b) -> void:
	match kind:
		"snd":
			snd(str(a), 1.0, float(b))
		"shake":
			add_trauma(float(a))
		"flash":
			flash(Color(str(a)), float(b))
		"stop":
			hit_stop(int(a))


## 傳說、頂級卡的登場秀：畫面暗下來、放射的光芒、放大的卡面和標題。演完卡面停在正中間。
func grand_entrance(card: Control, id: String, pi: int) -> void:
	var d: Dictionary = DB.CARDS[id]
	var rar: int = d.get("rar", 3)
	var top := rar >= 4
	var rc := Color(DB.RARITY[rar].color)
	var mid := Vector2(W / 2, H / 2 - 6)
	var veil := ColorRect.new()
	veil.color = Color(0.03, 0.02, 0.08, 0.0)
	veil.size = Vector2(W, H)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx.add_child(veil)
	fx.move_child(veil, 0)
	var rays := FX.Rays.new()
	rays.position = mid
	rays.color = Color(rc, 0.5)
	rays.count = 18 if top else 12
	rays.length = 600.0 if top else 440.0
	rays.scale = Vector2(0.1, 0.1)
	rays.modulate.a = 0.0
	fx.add_child(rays)
	fx.move_child(rays, 1)
	snd("top_enter" if top else "legend_enter")
	var tw := veil.create_tween().set_parallel(true)
	tw.tween_property(veil, "color:a", 0.8, 0.25 * speed)
	tw.tween_property(rays, "scale", Vector2.ONE, 0.45 * speed).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(rays, "modulate:a", 1.0, 0.3 * speed)
	card.rotation = -0.5
	card.create_tween().tween_property(card, "rotation", 0.0, 0.4 * speed).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await move_card(card, mid, 1.9, 0.4, Tween.TRANS_BACK)
	flash(rc, 0.4, 0.35)
	ring(mid, rc, 60.0, 540.0, 0.6, 14.0)
	feedback(FB_L, mid, rc, 1.0 if top else 0.4, true, 260.0)
	burst(mid, Color.WHITE, feel_bits(FB_M, 1.0), 380.0, 0.8, 5.0, 200.0)
	var title := label(fx, Rect2(0, mid.y - 252, W, 64), RAR_TITLE[rar].replace("憨包", {field = "領域", quest = "任務"}.get(d.type, "憨包")), 46, rc, true)
	title.add_theme_constant_override("outline_size", 14)
	title.add_theme_color_override("font_outline_color", Color("1a1020"))
	title.pivot_offset = Vector2(W / 2, 32)
	title.scale = Vector2(1.7, 1.7)
	title.z_index = 31
	title.create_tween().tween_property(title, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var sub := label(fx, Rect2(0, mid.y + 176, W, 44), "%s打出【%s】" % [who(pi), d.name], 27, CREAM, true)
	sub.add_theme_constant_override("outline_size", 10)
	sub.add_theme_color_override("font_outline_color", Color("1a1020"))
	sub.z_index = 31
	if top:
		await wait(0.55)
		ring(mid, Color.WHITE, 60.0, 640.0, 0.7, 10.0)
		feedback(FB_L, mid, PICK, 0.7, false, 240.0)
		flash(Color.WHITE, 0.3, 0.4)
		rays.spin = -0.9
		await wait(0.95)
	else:
		await wait(1.0)
	for n in [title, sub]:
		if is_instance_valid(n):
			n.queue_free()
	for n in [veil, rays]:
		fade_free(n)


## 手下落到場上：卡面飛進它的位置、縮成場上的頭像，落地揚起灰塵。大隻的落地比較重。
func land(m: Dictionary, card) -> void:
	var flying: bool = card != null and is_instance_valid(card)
	if quiet():
		if flying:
			card.queue_free()
		return
	var d: Dictionary = DB.CARDS[m.id]
	var heavy: bool = d.cost >= 6 or d.get("rar", 0) >= 3
	var n = nodes.get(m.uid)
	if flying and n != null and is_instance_valid(n):
		n.modulate.a = 0.0
		var dest := center_of(n)
		var tw: Tween = card.create_tween().set_parallel(true)
		tw.tween_property(card, "position", dest - CARD_SIZE, 0.2 * speed).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(card, "scale", Vector2(0.42, 0.42), 0.2 * speed).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(card, "modulate:a", 0.0, 0.07 * speed).set_delay(0.13 * speed)
		await wait(0.2)
	if card != null and is_instance_valid(card):
		card.queue_free()
	n = nodes.get(m.uid)
	if n == null or not is_instance_valid(n):
		return
	n.modulate.a = 1.0
	var c := center_of(n)
	n.scale = Vector2(1.4, 1.4) if heavy else Vector2(1.22, 1.22)
	n.create_tween().tween_property(n, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	burst(c + Vector2(0, 44), Color("d8c9a8"), feel_bits(FB_M, 1.0) if heavy else feel_bits(FB_S, 1.0), 170.0 if heavy else 130.0, 0.45, 6.0, 120.0)
	if heavy:
		snd("minion_land_big")
		ring(c, Color(1, 1, 1, 0.7), 30.0, 140.0, 0.4, 8.0)
		add_trauma(float(feel(FB_M, 1.0).trauma))
		hit_stop(int(feel(FB_M, 0.0).stop))
	else:
		snd("minion_land", 0.9, 1.0, 0.08)
	await wait(0.3)


const FIELD_AT := Rect2(8, 116, 88, 88)   # 領域的牌子：場地左邊正中間，手下站滿七個也不會碰到

## 場地上的領域：桌面換顏色、正中間寫名字、左邊立一塊牌子（移上去看說明）。沒變就不重畫。
func render_field() -> void:
	var f: Dictionary = G.get("field", {})
	var key := "" if f.is_empty() else "%s|%d" % [f.id, int(f.by)]
	if field_box.get_meta("key", "") == key and (key == "" or field_box.get_child_count() > 0):
		return
	field_box.set_meta("key", key)
	clear(field_box)
	field_node = null
	if key == "" or not DB.is_field(str(f.id)):
		return
	var d: Dictionary = DB.CARDS[f.id]
	var col := Color("#" + str(DB.FIELDS[d.field.k].color))
	var sz := BOARD_RECT.size
	panel(field_box, Rect2(Vector2(10, 10), sz - Vector2(20, 20)), sb(Color(col, 0.92), NO_COLOR, 0, 11))
	var big := art_node(field_box, Rect2(sz.x / 2 - 150, sz.y / 2 - 150, 300, 300), f.id, d.art, 120)   # 桌面上大大的淡淡的圖案
	big.modulate = Color(1, 1, 1, 0.13)
	panel(field_box, Rect2(24, sz.y / 2 - 1, sz.x - 48, 2), sb(Color(GOLD, 0.35)))
	panel(field_box, Rect2(sz.x / 2 - 120, sz.y / 2 - 14, 240, 28), sb(col.darkened(0.35), Color(GOLD, 0.7), 2, 14))
	label(field_box, Rect2(sz.x / 2 - 120, sz.y / 2 - 14, 240, 28), "領域：" + str(d.name), 15, PICK, true)
	var sign_box := plain(field_box, FIELD_AT, Control.MOUSE_FILTER_PASS)
	sign_box.pivot_offset = FIELD_AT.size / 2
	var mine: bool = int(f.by) == 0
	panel(sign_box, Rect2(0, 0, 88, 88), sb(col.lightened(0.25), GOLD, 4, 6, Color(0, 0, 0, 0.5), 8))
	art_node(sign_box, Rect2(8, 4, 72, 72), f.id, d.art, 40)
	panel(sign_box, Rect2(14, 74, 60, 20), sb(Color("2f7a4a") if mine else Color("9a3434"), INK, 2, 8))
	label(sign_box, Rect2(14, 73, 60, 21), "你的" if mine else "對手的", 12, Color.WHITE, true)
	var tip := func() -> void: show_preview(str(f.id), sign_box, "side", NO_COLOR, "場上的領域")
	sign_box.mouse_entered.connect(tip)
	sign_box.mouse_exited.connect(hide_preview)
	sign_box.gui_input.connect(func(ev: InputEvent) -> void:
		if touch_mode and ev is InputEventMouseButton and ev.pressed:
			tip.call())
	field_node = sign_box


## 領域發動時，牌子跳一下。
func field_pulse() -> void:
	if dry:
		return
	net_fx({k = "fpulse"})
	if quiet() or field_node == null or not is_instance_valid(field_node):
		return
	var tw := field_node.create_tween()
	tw.tween_property(field_node, "scale", Vector2(1.2, 1.2), 0.1)
	tw.tween_property(field_node, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	ring(center_of(field_node), GOLD, 30.0, 90.0, 0.4, 6.0)


## 換領域的演出：舊的那張飛回主人的牌庫，新的落在場地左邊，桌面換上新的顏色。
func field_fx(pi: int, id: String, old: Dictionary, flying) -> void:
	net_fx({k = "field", pi = 1 - pi, id = id, old = {} if old.is_empty() else {id = old.id, by = 1 - int(old.by)}})
	var has_card: bool = flying != null and is_instance_valid(flying)
	if quiet():
		if has_card:
			flying.queue_free()
		return
	var spot := BOARD_RECT.position + FIELD_AT.get_center()
	if not old.is_empty() and DB.is_field(str(old.get("id", ""))):
		var gone := fly_card(str(old.id), spot, 0.5)
		var home: Control = deck_boxes[clampi(int(old.get("by", 0)), 0, 1)]
		move_card(gone, center_of(home), 0.3, 0.55)
		gone.create_tween().tween_property(gone, "rotation", TAU, 0.55 * speed)
		gone.create_tween().tween_property(gone, "modulate:a", 0.0, 0.2 * speed).set_delay(0.45 * speed)
		get_tree().create_timer(0.7 * speed).timeout.connect(func() -> void:
			if is_instance_valid(gone):
				gone.queue_free())
		snd("card_draw", 0.8)
	if has_card:
		await move_card(flying, spot, 0.5, 0.25, Tween.TRANS_QUAD)
		if is_instance_valid(flying):
			flying.queue_free()
	var col := Color("#" + str(DB.FIELDS[DB.CARDS[id].field.k].color)).lightened(0.4)
	if net_mode != "guest":
		render_field()
	flash(col, 0.28, 0.4)
	ring(spot, GOLD, 30.0, 420.0, 0.6, 12.0)
	feedback(FB_L, spot, PICK, 0.2, false, 120.0)
	snd("top_enter", 0.7)
	if field_node != null and is_instance_valid(field_node):
		field_node.scale = Vector2(1.5, 1.5)
		field_node.create_tween().tween_property(field_node, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	var note := label(fx, Rect2(0, BOARD_RECT.get_center().y - 66, W, 60), "%s換上領域【%s】" % [who(pi), DB.CARDS[id].name], 32, PICK, true)
	note.add_theme_constant_override("outline_size", 12)
	note.add_theme_color_override("font_outline_color", Color("1a1020"))
	note.z_index = 30
	var tw := note.create_tween()
	tw.tween_interval(0.9)
	tw.tween_property(note, "modulate:a", 0.0, 0.35)
	tw.tween_callback(note.queue_free)
	await wait(0.5)


func op_color(op: String) -> Color:
	if op.begins_with("damage"):
		return Color("ff7a3d")
	if op.begins_with("heal"):
		return Color("7dff8f")
	if op.begins_with("freeze"):
		return ICE
	if op.begins_with("buff") or op.begins_with("give_shield"):
		return PICK
	return Color("c9a6ff")


# ---- 效果演出的投擲物（2026-12-31）----
# 「位置」（spot）有三種寫法：角色的 uid（整數）；"deck0"、"hand1"、"hero0" 這種字串（數字是哪一邊，0 自己 1 對手）；直接給座標（Vector2，連線時不會傳給對手）。

const SHOT_COL := {card = "ffffff", marble = "a8dcf5", dice = "ffffff", token = "bdbbcf", dart = "f8c832", cork = "dca052", knife = "bdbbcf",
	fire = "ffb62e", oil = "f8c832", pepper = "f4e0ba", food = "4ca848", ball = "f6a02e", roach = "9c643a", ice = "a8dcf5", snow = "ffffff",
	wisp = "7ce2d2", joss = "dca052", net = "f272a2", claw = "bdbbcf", hand = "34a8a0", wind = "e8f8ff", heart = "f272a2", star = "f8c832", coin = "f8c832",
	cardback = "8050c2", copy = "a8dcf5"}
const SHOT_SPIN := ["card", "dice", "token", "coin", "marble", "ball", "snow", "joss", "star", "cardback", "copy", "pepper", "food", "cork"]   # 轉著飛的；其他的頭朝前
const SHOT_DROP := ["claw"]   # 從目標的正上方降下來
const SUMMON_RUN := ["cat", "c_mxeovnktiv", "c_mxlircn4z5", "c_mxoo3fzfkx", "c_mxoo8xuco3", "c_mxepwetuuo"]   # 被召喚時從旁邊跑進來的（貓狗蟲）

var shot_log: Array = []   # 最近丟過的投擲物（測試用）：[從哪裡, 到哪裡, 代號]


func shot_tex(shot: String) -> Texture2D:
	var key := "shot/" + shot
	if not tex_cache.has(key):
		var path := "res://art/shot/%s.png" % shot
		tex_cache[key] = load(path) if SHOT_COL.has(shot) and ResourceLoader.exists(path) else null
	return tex_cache[key]


func spot_pos(at) -> Vector2:
	if at is Vector2:
		return at
	if at is String:
		var side := clampi(int(at.right(1)), 0, 1)
		if at.begins_with("deck") and deck_boxes[side] != null and is_instance_valid(deck_boxes[side]):
			return center_of(deck_boxes[side])
		if at.begins_with("hand"):
			return hand_origin(side, 0)
		return char_pos(P(side).hero.uid)
	return char_pos(int(at))


## 換成對手那邊看到的寫法：uid 一樣，字串裡的「哪一邊」反過來。
func spot_flip(at):
	if at is String:
		return at.left(at.length() - 1) + str(1 - clampi(int(at.right(1)), 0, 1))
	return at


## 對手傳來的位置能不能用：只收 uid 和三種字串。
func spot_ok(at) -> bool:
	if at is String:
		return at.length() == 5 and ["deck", "hand", "hero"].has(at.left(4)) and ["0", "1"].has(at.right(1))
	return (at is int or at is float) and int(at) > 0


## 效果是從哪裡丟出來的：發動的手下還在場上就從它身上，不然從那一邊的攤販。
func fx_src(pi: int, me):
	if me != null and find_char(me.uid) != null:
		return me.uid
	return "hero%d" % pi


## 真的把東西畫出來丟過去。shot 是空的（或沒有那張圖）就飛一顆 col 顏色的光球。
func fly_shot(a: Vector2, b: Vector2, shot: String, dur: float, col: Color = Color("ff7a3d")) -> void:
	var tex := shot_tex(shot) if shot != "" else null
	if tex == null:
		orb(a, b, col, dur)
		return
	var spin := SHOT_SPIN.has(shot)
	var drop := SHOT_DROP.has(shot)
	if drop:
		a = b + Vector2(0, -250)
	var o := FX.Orb.new()
	o.color = Color(str(SHOT_COL[shot]))
	o.r = 6.0
	o.position = a
	o.z_index = 26
	fx.add_child(o)
	var pic := TextureRect.new()
	pic.texture = tex
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.size = Vector2(48, 48)
	pic.position = Vector2(-24, -24)
	pic.pivot_offset = Vector2(24, 24)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	o.add_child(pic)
	var dist := a.distance_to(b)
	var lift := 0.0 if drop else (minf(90.0, dist * 0.25) if spin else minf(26.0, dist * 0.08))
	var mid := (a + b) / 2 + Vector2(0, -lift)
	if not spin and not drop:
		pic.rotation = (b - a).angle()
		pic.flip_v = b.x < a.x   # 往左飛的時候上下翻回來，圖才不會倒著
	snd("attack_swing", 0.4, 1.3, 0.12)
	var tw := o.create_tween()
	tw.tween_method(func(u: float) -> void: o.position = a.lerp(mid, u).lerp(mid.lerp(b, u), u), 0.0, 1.0, dur * speed).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	if spin:
		tw.parallel().tween_property(pic, "rotation", TAU * (1.0 if b.x >= a.x else -1.0), dur * speed)
	var hit_col := o.color
	tw.tween_callback(func() -> void:
		burst(b, hit_col, 6, 150.0, 0.3, 4.0)
		o.queue_free())


## 這一台機器上演出一次丟東西。delay：晚一點才丟（一次丟好幾個的時候錯開）。
func play_shot(from, to, shot: String, dur: float, delay: float, col: Color) -> void:
	if quiet() or G.is_empty():
		return
	if delay <= 0.0:
		fly_shot(spot_pos(from), spot_pos(to), shot, dur, col)
		return
	var gid := game_id
	get_tree().create_timer(delay * speed).timeout.connect(func() -> void:
		if gid == game_id and not G.is_empty():
			fly_shot(spot_pos(from), spot_pos(to), shot, dur, col))


## 丟一個投擲物（不等它飛到）。連線對戰時對手那邊也會演（位置是座標的除外）。
func throw_shot(from, to, shot: String, dur: float = 0.3, delay: float = 0.0, col: Color = Color("ff7a3d")) -> void:
	if dry or fast_sim:
		return
	shot_log.append([from, to, shot])
	if shot_log.size() > 60:
		shot_log.pop_front()
	if not (from is Vector2 or to is Vector2):
		net_fx({k = "shot", a = spot_flip(from), b = spot_flip(to), s = shot, d = dur, w = delay, c = col.to_html(false)})
	play_shot(from, to, shot, dur, delay, col)


## 丟一個投擲物，等它飛到才回來（接著才扣血、凍結……）。
func shot_fx(from, to, shot: String, dur: float = 0.3) -> void:
	if dry or fast_sim:
		return
	throw_shot(from, to, shot, dur)
	if quiet():
		return
	await wait(dur + 0.02)


## 冥紙一張一張飛進對手的牌庫（最多演 5 張），牌庫晃一下。
func curse_fx(pi: int, me, n: int, shot: String) -> void:
	if dry or fast_sim or n <= 0:
		return
	var k := mini(n, 5)
	for i in k:
		throw_shot(fx_src(pi, me), "deck%d" % (1 - pi), shot, 0.34, 0.1 * i)
	if quiet():
		return
	await wait(0.34 + 0.1 * (k - 1))
	var box = deck_boxes[1 - pi]
	if box != null and is_instance_valid(box):
		shake(box, false)


## 被召喚出來的手下怎麼進場：好兄弟從地上浮出來、布偶從上面掉下來、貓狗從旁邊跑進來，其他的冒一團煙。
func summon_in(c: Control, id: String) -> void:
	if speed <= 0.0 or quiet():
		return
	var home := c.position
	var mid := home + MINION_SIZE / 2 + (c.get_parent() as Control).global_position
	var d: Dictionary = DB.CARDS.get(DB.base_of(id), {})
	if DB.base_of(id) == "ghost":
		c.position = home + Vector2(0, 30)
		c.modulate.a = 0.0
		var tw := c.create_tween().set_parallel(true)
		tw.tween_property(c, "position", home, 0.4 * speed).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_property(c, "modulate:a", 1.0, 0.4 * speed)
		burst(mid + Vector2(0, 40), Color(0.85, 0.95, 1.0, 0.9), 8, 90.0, 0.6, 5.0, -220.0)
	elif d.has("doll"):
		c.position = home + Vector2(0, -150)
		var tw2 := c.create_tween()
		tw2.tween_property(c, "position", home, 0.42 * speed).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tw2.tween_callback(func() -> void: burst(mid + Vector2(0, 50), Color("d8c8b0"), 8, 130.0, 0.4, 5.0, 300.0))
	elif SUMMON_RUN.has(DB.base_of(id)):
		var side := -1.0 if mid.x < W / 2.0 else 1.0
		c.position = home + Vector2(170.0 * side, 0)
		c.modulate.a = 0.0
		var tw3 := c.create_tween().set_parallel(true)
		tw3.tween_property(c, "position", home, 0.32 * speed).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw3.tween_property(c, "modulate:a", 1.0, 0.16 * speed)
		burst(mid + Vector2(60.0 * side, 50), Color("d8c8b0"), 6, 110.0, 0.35, 4.0, 200.0)
	else:
		burst(mid, Color(0.92, 0.9, 0.98, 0.9), 12, 170.0, 0.45, 7.0, -60.0)
		ring(mid, Color(1, 1, 1, 0.7), 18.0, 62.0, 0.28, 5.0)
		pop_in(c)


## 效果發動前的演出：從 src 飛出光球（或這個效果的投擲物）到每一個會被影響到的角色。src 是位置（見上面）。
## skip：發動效果的手下自己（「其他手下」不含它）。
func effect_fx(pi: int, eff, src, target, skip: int = 0, spell: bool = false) -> void:
	if quiet():
		return
	if spell:
		snd("spell_cast", 0.9, 1.0, 0.05)
	var my := P(pi)
	var en := P(1 - pi)
	var shots := {}   # uid -> [顏色, 投擲物]
	for e in (eff if eff is Array else [eff]):
		if DB.DICE_OPS.has(e.op):
			break   # 骰子還沒擲，不知道會中哪一個：等擲完再演（見 roll_shots）
		if cnt_times(e, pi) <= 0:
			continue   # 本場紀錄還不夠：這個效果不會發動
		var col := op_color(e.op)
		var hit: Array = []
		match e.op:
			"damage_target", "heal_target", "buff_target", "destroy_target", "set_atk_target", "freeze_target", "give_shield_target", "bounce_target":
				if target != null:
					hit = [target]
			"damage_enemy_minions", "bounce_enemies", "destroy_enemies":
				hit = en.board
			"damage_all_enemies", "freeze_enemies":
				hit = [en.hero] + en.board
			"damage_enemy_hero":
				hit = [en.hero]
			"damage_all_minions":
				hit = all_minions()
			"destroy_atk_ge":
				hit = all_minions().filter(func(m: Dictionary) -> bool: return m.atk >= int(e.get("n", 0)))
			"damage_frozen_enemies":
				hit = ([en.hero] + en.board).filter(is_frozen)
			"damage_own_others":
				hit = my.board
			"buff_dolls":
				hit = my.board.filter(func(m: Dictionary) -> bool: return DB.CARDS[m.id].has("doll"))
			"heal_hero":
				hit = [my.hero]
			"buff_others", "buff_all", "give_shield_all":
				hit = my.board
			"buff_shielded":
				hit = my.board.filter(func(m: Dictionary) -> bool: return m.shield)
		for t in hit:
			if t.uid != skip and not shots.has(t.uid) and nodes.has(t.uid):
				shots[t.uid] = [col, DB.shot_of(e)]
	if shots.is_empty():
		return
	for u in shots:
		throw_shot(src, u, str(shots[u][1]), 0.26, 0.0, shots[u][0])
	await wait(0.28)


const DICE_AT := [Vector2(884, 500), Vector2(884, 66)]   # 骰子停在誰那一邊：攤販能力的右邊，不會蓋到手下


## 擲骰子的演出：滾幾圈停在 raw 點；有點數加成的話再跳成 v 點。again：是耍賴重擲的那一次。
func dice_fx(pi: int, raw: int, v: int, again: bool) -> void:
	net_fx({k = "dice", pi = 1 - pi, r = raw, v = v, a = again})
	if quiet():
		return
	var box := plain(fx, Rect2(DICE_AT[pi], Vector2.ZERO))
	box.z_index = 30
	var die := FX.Die.new()
	box.add_child(die)
	panel(box, Rect2(-78, 49, 156, 34), sb(Color(0.07, 0.04, 0.12, 0.88), NO_COLOR, 0, 17))
	var tag := label(box, Rect2(-78, 49, 156, 34), "%s%s" % [who(pi), "重擲！" if again else "擲骰子…"], 19, CREAM, true)
	tag.add_theme_constant_override("outline_size", 10)
	tag.add_theme_color_override("font_outline_color", Color("1a1020"))
	snd("dice_roll")
	die.scale = Vector2(0.5, 0.5)
	var tw := die.create_tween().set_parallel(true)
	tw.tween_property(die, "scale", Vector2.ONE, 0.2 * speed).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(die, "rotation", TAU * 2.0, 0.55 * speed).from(0.0).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	for i in 8:
		die.face = 1 + (raw + 1 + i * 2 + i / 3) % 6   # 只是看起來在滾，不影響結果
		await wait(0.07)
	if not is_instance_valid(die):
		return
	die.face = raw
	snd("dice_stop")
	add_trauma(float(feel(FB_S, 1.0).trauma))
	if v != raw:
		tag.text = "點數 %+d" % (v - raw)
		await wait(0.28)
		if not is_instance_valid(die):
			return
		die.face = v
		snd("buff", 0.8)
	tag.text = "%d 點！" % v
	die.hot = v == 6
	die.scale = Vector2(1.25, 1.25)
	die.create_tween().tween_property(die, "scale", Vector2.ONE, 0.2 * speed).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if v == 6:
		feedback(FB_M, box.position, PICK, 1.0, false)
		ring(box.position, PICK, 30.0, 120.0, 0.35, 7.0)
	await wait(0.42)
	if is_instance_valid(box):
		var out := box.create_tween()
		out.tween_interval(0.25 * speed)
		out.tween_property(box, "modulate:a", 0.0, 0.2)
		out.tween_callback(box.queue_free)


## 攤販能力的演出：能力鈕彈一下，圖示飛向目標。
func power_fx(pi: int, pw: Dictionary, target) -> void:
	net_fx({k = "power", pi = 1 - pi, x = target.uid if target != null else 0})
	if quiet():
		return
	var p := P(pi)
	var pn = power_nodes[pi]
	var src := char_pos(p.hero.uid)
	if pn != null and is_instance_valid(pn):
		src = center_of(pn)
		pn.pivot_offset = pn.size / 2
		pn.scale = Vector2(1.4, 1.4)
		pn.create_tween().tween_property(pn, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var col := Color(DB.CLS_COLOR[p.hero_id])
	snd(POWER_SFX.get(p.hero_id, "spell_cast"))
	ring(src, col, 20.0, 80.0, 0.3, 6.0)
	if pi == 1:
		var tag := label(fx, Rect2(src.x - 90, src.y + 40, 180, 30), "【%s】" % pw.name, 19, PICK, true)
		tag.add_theme_stylebox_override("normal", sb(Color(0.08, 0.06, 0.16, 0.94), GOLD, 2, 10))
		var tt := tag.create_tween()
		tt.tween_interval(0.9)
		tt.tween_property(tag, "modulate:a", 0.0, 0.3)
		tt.tween_callback(tag.queue_free)
	var dest := char_pos(P(1 - pi).hero.uid)
	var op: String = str(pw.eff.op) if pw.eff is Dictionary else ""
	if target != null:
		dest = char_pos(target.uid)
	elif op == "summon":
		dest = center_of(rows[pi])
	elif op == "steal_deck" or op == "copy_deck":
		dest = center_of(deck_boxes[1 - pi])
	orb(src, dest, col, 0.3, art_tex(pw.get("img", "")))
	await wait(0.32)


## 新抽到的牌從牌庫飛進手牌。
func deal_in(card: Control, delay: float) -> void:
	if quiet():
		return
	var dest := card.position
	var rot := card.rotation
	card.rotation = 0.0
	card.global_position = deck_boxes[0].global_position + Vector2(43, 48) - CARD_SIZE / 2
	card.scale = Vector2(0.45, 0.45)
	card.modulate.a = 0.0
	var tw := card.create_tween()
	tw.tween_interval(delay)
	tw.tween_callback(func() -> void:
		card.modulate.a = 1.0
		snd("card_draw", 0.9, 1.0, 0.08))
	tw.tween_property(card, "position", dest, 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(card, "scale", Vector2.ONE, 0.32)
	tw.parallel().tween_property(card, "rotation", rot, 0.32)


# ---- 喊話 ----

## 攤販頭像旁邊冒出一個對話泡泡。
# ---- 攤販的表情（圖由 tools/gen_faces.py 畫在 art/face）

const EMO_MOOD := {hi = "happy", good = "happy", oops = "worry", thanks = "happy", m1 = "happy", m2 = "proud", m3 = "proud"}
## 戰役和外傳裡不是攤販的對手沒有表情圖：頭像旁邊畫一個小記號。每個字是一格，顏色在後面。
const MOOD_MARKS := {
	hurt = [["X...X", ".X.X.", "..X..", ".X.X.", "X...X"], "ff4d4d"],
	worry = [["..X..", ".XXX.", "XXXXX", "XXXXX", ".XXX."], "7bd0ff"],
	proud = [["..X..", "..X..", "XXXXX", "..X..", "..X.."], "ffd23f"],
	happy = [[".X.X.", "XXXXX", "XXXXX", ".XXX.", "..X.."], "ff7ab8"],
	sad = [["X...X", "X...X", "X...X", "X...X", "X...X"], "5a9cf0"],
}

## 換上一個暫時的表情 ms 毫秒。
func set_mood(pi: int, k: String, ms: int) -> void:
	if dry or fast_sim or G.is_empty():
		return
	mood_flash[pi] = {k = k, until = Time.get_ticks_msec() + ms, g = game_id}


## 這位攤販現在該是什麼表情：分出勝負 > 暫時的（受傷、放大招、喊話）> 快沒血了 > 平常（空字串）。
func mood_now(pi: int) -> String:
	if G.is_empty():
		return ""
	if G.over != "":
		return "worry" if G.over == "draw" else ("happy" if (G.over == "win") == (pi == 0) else "sad")
	var fl: Dictionary = mood_flash[pi]
	if int(fl.get("g", -1)) == game_id and Time.get_ticks_msec() < int(fl.get("until", 0)):
		return str(fl.k)
	return "worry" if P(pi).hero.hp <= 10 else ""


func draw_face(pi: int) -> void:
	var box: Control = face_boxes[pi]
	var p := P(pi)
	var mood := mood_now(pi)
	mood_shown[pi] = mood
	clear(box)
	var alias: bool = p.has("alias") or form_of(pi) != ""   # 換了別人的臉：沒有表情圖，改在角落畫記號
	var img := hero_img(pi)
	if mood != "" and not alias:
		img = "face/%s_%s" % [p.hero_id, mood]
	art_node(box, Rect2(6, 6, 96, 96), img, DB.HEROES[p.hero_id].art, 60, META.HERO_AMBIENT[p.hero_id] if cos_hero(pi) and form_of(pi) == "" else "")
	if mood != "" and alias:
		var mk: Array = MOOD_MARKS[mood]
		var c := plain(box, Rect2(78, 4, 25, 25))
		c.draw.connect(func() -> void:
			for pass_n in 2:   # 先畫一圈深色的邊，再畫記號
				for y in 5:
					for x in 5:
						if mk[0][y][x] == "X":
							c.draw_rect(Rect2(x * 5, y * 5, 5, 5).grow(2 if pass_n == 0 else 0), INK if pass_n == 0 else Color(str(mk[1]))))


## 每個動畫格看一次：表情時間到了，或生命、勝負變了，就換一張臉。
func mood_frame() -> void:
	if G.is_empty() or G.phase == "mulligan":
		return
	for pi in 2:
		var box = face_boxes[pi]
		if box == null or not is_instance_valid(box) or mood_now(pi) == mood_shown[pi]:
			continue
		draw_face(pi)
		if speed > 0.0:
			box.pivot_offset = box.size / 2
			box.scale = Vector2(0.9, 0.9)
			box.create_tween().tween_property(box, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## 自己的攤販也會在放大招、快沒血的時候喊一句（一局各一次，只有電腦對戰）。
func my_say(key: String) -> void:
	if net_mode != "" or G.is_empty() or quiet() or said.has("me_" + key):
		return
	said["me_" + key] = true
	say(0, META.line(P(0).hero_id, key))


func say(pi: int, text: String) -> void:
	if quiet() or G.is_empty() or text == "":
		return
	var w := 46.0 + text.length() * 21.0
	var b := plain(fx, Rect2(580 - w, HERO_Y[pi] + 22.0, w, 56))
	b.pivot_offset = Vector2(w, 28)
	b.z_index = 25
	panel(b, Rect2(0, 0, w, 56), sb(PAPER, INK, 3, 20, Color(0, 0, 0, 0.4), 6))
	var tail := Polygon2D.new()
	tail.polygon = PackedVector2Array([Vector2(w - 4, 16), Vector2(w + 14, 28), Vector2(w - 4, 40)])
	tail.color = PAPER
	b.add_child(tail)
	label(b, Rect2(0, 0, w, 56), text, 20, INK, true)
	b.scale = Vector2(0.2, 0.2)
	snd("emote")
	var tw := b.create_tween()
	tw.tween_property(b, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.0)
	tw.tween_property(b, "modulate:a", 0.0, 0.3)
	tw.tween_callback(b.queue_free)


## 電腦對手的台詞：同一句一局只講一次。
func ai_say(key: String, chance: float = 1.0) -> void:
	if net_mode != "" or G.is_empty() or quiet() or said.has(key) or randf() > chance:
		return
	said[key] = true
	say(1, hero_line(1, key))


func toggle_emotes() -> void:
	if emote_menu != null and is_instance_valid(emote_menu):
		emote_menu.queue_free()
		emote_menu = null
		return
	var list: Array = META.emotes_at(int(hero_lv(P(0).hero_id).lv))   # 熟練度解鎖的喊話接在後面，選單往上長
	var tall := ceilf(list.size() / 2.0) * 48.0
	emote_menu = plain(hero_boxes[0], Rect2(-256, 102.0 - tall, 250, tall - 4.0))
	for i in list.size():
		var b := mk_button(emote_menu, Rect2((i % 2) * 126.0, floorf(i / 2.0) * 48.0, 120, 42), list[i][1], 17, do_emote.bind(list[i][0]))
		style_button(b, Color("ffe9a8") if i < META.EMOTES.size() else COIN)


## 連線對手喊話：兩秒內最多一句，免得被洗版。
func peer_say(key: String) -> void:
	var now := Time.get_ticks_msec()
	if now - peer_emote_ms < 2000:
		return
	peer_emote_ms = now
	set_mood(1, EMO_MOOD.get(key, "happy"), 2200)
	say(1, hero_line(1, key))


func do_emote(key: String) -> void:
	if emote_menu != null and is_instance_valid(emote_menu):
		emote_menu.queue_free()
	emote_menu = null
	var now := Time.get_ticks_msec()
	if G.is_empty() or now - emote_ms < 2500:
		return
	emote_ms = now
	set_mood(0, EMO_MOOD.get(key, "happy"), 2200)
	say(0, META.line(P(0).hero_id, key))
	if net_mode != "":
		net_send({t = "emo", k = key})
		return
	# 電腦有時候會回話
	var reply: String = {hi = "hi", good = "thanks", oops = "good", thanks = "good", m1 = "hi", m2 = "oops", m3 = "good"}.get(key, "hi")
	var gid := game_id
	await get_tree().create_timer(randf_range(0.9, 1.4)).timeout
	if gid == game_id and not G.is_empty() and G.over == "" and randf() < 0.7:
		set_mood(1, EMO_MOOD.get(reply, "happy"), 2200)
		say(1, hero_line(1, reply))


# ---- 設定：音量、速度、震動、動態卡面 ----

func apply_options() -> void:
	audio.sfx_vol = float(prof.opt.sfx)
	audio.music_vol = float(prof.opt.music)
	audio.apply_volume()
	if not sim:
		speed = 0.6 if prof.opt.fast else 1.0


## 視窗（設定、每日任務、簽到…）打開的聲音：本來就開著、只是重畫的時候不響。
func window_sound() -> void:
	if not opt_layer.visible:
		ui_snd("ui_open")


func show_options() -> void:
	quests_open = false
	clear_keep_bg(opt_layer)
	window_sound()
	opt_layer.visible = true
	panel(opt_layer, Rect2(390, 92, 500, 536), sb(Color("241a3d"), GOLD, 3, 20, Color(0, 0, 0, 0.6), 16))
	label(opt_layer, Rect2(390, 104, 500, 46), "設定", 32, PICK, true)
	var bars := [["音樂音量", "music"], ["音效音量", "sfx"]]
	for i in bars.size():
		var y := 166.0 + i * 60.0
		var key: String = bars[i][1]
		label(opt_layer, Rect2(424, y, 150, 44), bars[i][0], 20, CREAM, true, HORIZONTAL_ALIGNMENT_LEFT)
		var v: int = roundi(float(prof.opt[key]) * 10.0)
		mk_button(opt_layer, Rect2(584, y, 50, 44), "－", 24, _opt_step.bind(key, -1))
		for j in 10:
			panel(opt_layer, Rect2(644 + j * 15.0, y + 8, 11, 28), sb(COIN if j < v else Color(1, 1, 1, 0.15), INK, 2, 3))
		mk_button(opt_layer, Rect2(804, y, 50, 44), "＋", 24, _opt_step.bind(key, 1))
	var toggles := [["對戰速度", "fast", "快速", "一般"], ["畫面震動", "shake", "開", "關"], ["畫面閃光", "flash", "開", "關"],
		["動態卡面與頭像", "anim", "顯示", "不顯示"], ["頂級憨包登場秀", "show", "完整", "簡短"]]
	for i in toggles.size():
		var y := 286.0 + i * 51.0
		var key: String = toggles[i][1]
		var on: bool = prof.opt[key]
		label(opt_layer, Rect2(424, y, 260, 44), toggles[i][0], 20, CREAM, true, HORIZONTAL_ALIGNMENT_LEFT)
		var b := mk_button(opt_layer, Rect2(704, y, 150, 44), toggles[i][2] if on else toggles[i][3], 19, _opt_toggle.bind(key))
		style_button(b, Color("9be38a") if on else Color("c9c2dd"))
	mk_button(opt_layer, Rect2(540, 552, 200, 54), "關閉", 22, close_options)


func _opt_step(key: String, d: int) -> void:
	prof.opt[key] = clampf((roundi(float(prof.opt[key]) * 10.0) + d) / 10.0, 0.0, 1.0)
	apply_options()
	save_profile()
	show_options.call_deferred()


func _opt_toggle(key: String) -> void:
	prof.opt[key] = not prof.opt[key]
	apply_options()
	save_profile()
	show_options.call_deferred()


func close_options() -> void:
	opt_layer.visible = false
	if G.is_empty():
		refresh_screen.call_deferred()
	else:
		render()


# ============================================================ 開卡包：一張一張翻開

## 卡背（開卡包時還沒翻開的卡）。
func pack_back(parent: Control, cs: Vector2) -> Control:
	var b := plain(parent, Rect2(Vector2.ZERO, cs))
	panel(b, Rect2(Vector2.ZERO, cs), sb(Color("4a2f7a"), INK, 4, 14, Color(0, 0, 0, 0.5), 8))
	var inner := sb(NO_COLOR, Color(GOLD, 0.85), 3, 9)
	inner.draw_center = false
	panel(b, Rect2(9, 9, cs.x - 18, cs.y - 18), inner)
	label(b, Rect2(0, cs.y / 2 - 50, cs.x, 100), "憨", 64, GOLD, true).add_theme_constant_override("outline_size", 8)
	return b


func pity_text() -> String:
	return "保底：再開 %d 包內必定出現傳說以上的卡" % maxi(1, META.PITY_PACKS - int(prof.pity))


## 開卡包的畫面：卡包掉下來等玩家點，點了就抖一抖炸開，六張卡背飛出來排好，玩家再一張一張點開。
## 卡背後面的光會透露稀有度；傳說以上翻開前會先憋一下。speed 是 0（測試、截圖）就直接全部攤開。
func render_pack(result: Array) -> void:
	screen_begin("shop", "開卡包！")
	pack_token += 1
	pack_items.clear()
	pack_left = result.size()
	pack_all_btn = null
	pack_box = null
	pack_intro = []
	var cs := CARD_SIZE * PACK_K
	var gap := 26.0
	var x0 := (W - (result.size() * cs.x + (result.size() - 1) * gap)) / 2
	var instant := speed <= 0.0
	for i in result.size():
		var e: Dictionary = result[i]
		var home := Vector2(x0 + i * (cs.x + gap), 132)
		var slot := plain(start_layer, Rect2(home, Vector2(cs.x, cs.y + 92)), Control.MOUSE_FILTER_STOP)
		slot.pivot_offset = cs / 2
		var rc := Color(DB.RARITY[e.rar].color)
		var glow := panel(slot, Rect2(6, 6, cs.x - 12, cs.y - 12), sb(Color(rc, 0.6), NO_COLOR, 0, 14, Color(rc, 0.95), 8 + e.rar * 7))
		glow.modulate.a = 0.35 + e.rar * 0.06
		var back := pack_back(slot, cs)
		pack_items.append({slot = slot, back = back, glow = glow, e = e, open = false, home = home})
		slot.gui_input.connect(_on_pack_input.bind(i))
		slot.mouse_entered.connect(_on_pack_hover.bind(i, true))
		slot.mouse_exited.connect(_on_pack_hover.bind(i, false))
		if instant:
			flip_now(i)
		else:
			slot.position = Vector2(W / 2 - cs.x / 2, 200)
			slot.scale = Vector2(0.3, 0.3)
			slot.modulate.a = 0.0
			slot.visible = false
	if instant:
		return
	# 卡包本體：從上面掉下來，浮在中間等玩家點
	var mid := Vector2(W / 2, 318)
	var all: Array = DB.open_series()
	var ser: Dictionary = all[clampi(shop_series, 0, all.size() - 1)]
	var halo := panel(start_layer, Rect2(mid.x - 110, mid.y - 150, 220, 300), sb(Color(MONEY, 0.45), NO_COLOR, 0, 60, Color(MONEY, 0.55), 46))
	halo.modulate.a = 0.0
	var box := pack_node(start_layer, mid - PACK_ART * 2, ser, 4)
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	box.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	pack_box = box
	pack_intro = [halo]
	var hint := label(start_layer, Rect2(0, 84, W, 34), "點一下卡包，把它撕開！", 22, GOLD, true)
	hint.add_theme_constant_override("outline_size", 6)
	hint.add_theme_color_override("font_outline_color", INK)
	var ht := hint.create_tween().set_loops()
	ht.tween_property(hint, "modulate:a", 0.45, 0.6)
	ht.tween_property(hint, "modulate:a", 1.0, 0.6)
	pack_intro.append(hint)
	var token := pack_token
	box.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			pack_tear(token))
	box.mouse_entered.connect(func() -> void:
		if pack_box == box:
			box.scale = Vector2(1.06, 1.06)
			snd("card_hover", 0.7, 0.8))
	box.mouse_exited.connect(func() -> void:
		if pack_box == box:
			box.scale = Vector2.ONE)
	box.position.y = -380.0
	var dt := box.create_tween()
	dt.tween_property(box, "position:y", mid.y - PACK_ART.y * 2, 0.42).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	dt.parallel().tween_property(halo, "modulate:a", 0.7, 0.5)
	dt.tween_callback(snd.bind("minion_land", 0.8, 0.8))
	if prof.opt.fast:
		dt.tween_interval(0.15)
		dt.tween_callback(pack_tear.bind(token))   # 「加快節奏」：不用點，自己撕開


## 撕開卡包：抖幾下、炸開，六張卡背飛到定位。
func pack_tear(token: int) -> void:
	if token != pack_token or pack_box == null or not is_instance_valid(pack_box):
		return
	var box := pack_box
	pack_box = null
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.scale = Vector2.ONE
	var halo: Control = pack_intro[0] if pack_intro.size() > 0 else null
	if pack_intro.size() > 1 and is_instance_valid(pack_intro[1]):
		pack_intro[1].queue_free()
	pack_intro = []
	label(start_layer, Rect2(0, 80, W, 28), "點卡背一張一張翻開——卡背的光越亮，裡面的卡越稀有", 17, CREAM, true)
	var mid := box.position + box.size / 2
	snd("pack_shake")
	var bt := box.create_tween()
	for j in 6:
		bt.tween_property(box, "rotation", (0.05 + j * 0.012) * (1 if j % 2 == 0 else -1), 0.07)
	bt.tween_property(box, "rotation", 0.0, 0.05)
	bt.tween_callback(_pack_burst.bind(mid))
	bt.tween_property(box, "scale", Vector2(1.6, 1.6), 0.16)
	bt.parallel().tween_property(box, "modulate:a", 0.0, 0.16)
	bt.tween_callback(box.queue_free)
	if halo != null and is_instance_valid(halo):
		var hl := halo.create_tween()
		hl.tween_property(halo, "modulate:a", 1.0, 0.45)
		hl.tween_property(halo, "modulate:a", 0.0, 0.2)
		hl.tween_callback(halo.queue_free)
	for i in pack_items.size():
		var slot: Control = pack_items[i].slot
		slot.visible = true
		var tw := slot.create_tween()
		tw.tween_interval(0.55 + i * 0.09)
		tw.tween_callback(_pack_deal_sound.bind(slot, i))
		tw.tween_property(slot, "position", pack_items[i].home, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(slot, "scale", Vector2.ONE, 0.3)
	pack_all_btn = mk_button(start_layer, Rect2(W / 2 - 130, 520, 260, 62), "全部翻開", 22, flip_all)
	style_button(pack_all_btn, Color("c9c2dd"))
	pack_all_btn.disabled = true
	var at := pack_all_btn.create_tween()
	at.tween_interval(0.55 + pack_items.size() * 0.09 + 0.32)
	at.tween_callback(_pack_ready.bind(pack_token))


func _pack_deal_sound(slot: Control, i: int) -> void:
	slot.modulate.a = 1.0
	snd("card_draw", 0.8, 1.0 + i * 0.05)


func _pack_burst(mid: Vector2) -> void:
	snd("pack_open")
	flash(Color.WHITE, 0.45, 0.3, start_layer)
	feedback(FB_L, mid, GOLD, 0.5, false, 300.0, start_layer)
	ring(mid, PICK, 40.0, 400.0, 0.5, 12.0, start_layer)


func _pack_ready(token: int) -> void:
	if token == pack_token and pack_all_btn != null and is_instance_valid(pack_all_btn):
		pack_all_btn.disabled = false


func _on_pack_input(ev: InputEvent, i: int) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		flip_pack_card(i)


func _on_pack_hover(i: int, on: bool) -> void:
	if i >= pack_items.size():
		return
	var it: Dictionary = pack_items[i]
	if not is_instance_valid(it.slot):
		return
	if it.open:
		if on:
			_on_cell_hover(it.e.id, it.slot)
		else:
			hide_preview()
		return
	if is_instance_valid(it.glow):
		it.glow.modulate.a = 1.0 if on else 0.35 + it.e.rar * 0.06
	if is_instance_valid(it.back):
		it.back.position.y = -10.0 if on else 0.0
	if on:
		snd("card_hover", 0.6, 1.0 + it.e.rar * 0.12)


## 把第 i 張換成正面，寫上稀有度和「新卡／擁有幾張／換成什麼」。
func pack_face(i: int) -> void:
	var it: Dictionary = pack_items[i]
	var slot: Control = it.slot
	var e: Dictionary = it.e
	var rar: Dictionary = DB.RARITY[e.rar]
	var rc := Color(rar.color)
	var cs := CARD_SIZE * PACK_K
	for old in [it.back, it.glow]:
		if is_instance_valid(old):
			old.queue_free()
	slot.add_child(make_card(e.id, PACK_K, Color(rc, 0.95) if e.rar >= 1 else NO_COLOR))
	label(slot, Rect2(-13, cs.y + 12, cs.x + 26, 26), rar.name, 18, rc, true)
	var note := "擁有 %d 張" % owned(e.id)
	var note_col := CREAM
	if e.dust > 0:
		note = "收滿了，換成"
		note_col = Color("c9c2dd")
	elif e.new:
		note = "新卡！"
		note_col = GREEN
	label(slot, Rect2(-13, cs.y + 38, cs.x + 26, 22), note, 14, note_col, true)
	if e.dust > 0:
		label(slot, Rect2(-20, cs.y + 60, cs.x + 40, 22), "%d 金幣＋%d 屑屑" % [e.dust, int(e.get("crumbs", 0))], 14, MONEY, true)


func flip_now(i: int) -> void:
	var it: Dictionary = pack_items[i]
	if it.open:
		return
	it.open = true
	pack_left -= 1
	pack_face(i)
	if pack_left == 0:
		pack_done()


## 翻開第 i 張。稀有度越高演得越大：傳說以上先讓卡背發抖、光圈往內收，翻開的瞬間才炸開。
func flip_pack_card(i: int) -> void:
	if i < 0 or i >= pack_items.size():
		return
	var it: Dictionary = pack_items[i]
	var slot: Control = it.slot
	if it.open or not is_instance_valid(slot) or slot.position.distance_to(it.home) > 3.0:
		return
	it.open = true
	pack_left -= 1
	hide_preview()
	var token := pack_token
	var e: Dictionary = it.e
	var rar: int = e.rar
	var rc := Color(DB.RARITY[rar].color)
	var cs := CARD_SIZE * PACK_K
	var c: Vector2 = it.home + cs / 2
	var veil: ColorRect = null
	start_layer.move_child(slot, -1)
	if rar >= 3:
		var top := rar >= 4
		if top:
			veil = ColorRect.new()
			veil.color = Color(0.03, 0.02, 0.08, 0.0)
			veil.size = Vector2(W, H)
			veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
			start_layer.add_child(veil)
			start_layer.move_child(slot, -1)
			veil.create_tween().tween_property(veil, "color:a", 0.78, 0.3)
		var n := 14 if top else 8
		snd("pack_shake", 1.0, 1.3 if top else 1.15)
		if is_instance_valid(it.glow):
			it.glow.modulate.a = 1.0
		var tw := slot.create_tween()
		for j in n:
			tw.tween_property(slot, "rotation", (0.03 + j * 0.006) * (1 if j % 2 == 0 else -1), 0.05)
		tw.tween_property(slot, "rotation", 0.0, 0.04)
		slot.create_tween().tween_property(slot, "scale", Vector2(1.16, 1.16), n * 0.05)
		ring(c, rc, 230.0, 70.0, n * 0.05, 5.0, start_layer)
		if top:
			ring(c, Color.WHITE, 340.0, 70.0, n * 0.05, 4.0, start_layer)
		await get_tree().create_timer(n * 0.05 + 0.06).timeout
		if token != pack_token or not is_instance_valid(slot):
			return
	snd("card_flip", 1.0, 1.0, 0.06)
	var t1 := slot.create_tween()
	t1.tween_property(slot, "scale:x", 0.0, 0.08)
	await t1.finished
	if token != pack_token or not is_instance_valid(slot):
		return
	pack_face(i)
	var t2 := slot.create_tween()
	t2.tween_property(slot, "scale", Vector2(1.14, 1.14) if rar >= 2 else Vector2(1.04, 1.04), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t2.tween_property(slot, "scale", Vector2.ONE, 0.18)
	snd("reveal_%d" % rar)
	match rar:
		0:
			burst(c, Color("c9c2dd"), feel_bits(FB_S, 1.0), 160.0, 0.4, 5.0, 300.0, start_layer)
		1:
			ring(c, rc, 40.0, 150.0, 0.35, 6.0, start_layer)
			burst(c, rc, feel_bits(FB_M, 0.3), 220.0, 0.5, 6.0, 300.0, start_layer)
		2:
			ring(c, rc, 40.0, 210.0, 0.4, 8.0, start_layer)
			feedback(FB_M, c, rc, 1.0, false, 300.0, start_layer)
			glint(c + Vector2(0, -cs.y / 2), Color.WHITE, 40.0, start_layer)
		_:
			var top2 := rar >= 4
			var rays := FX.Rays.new()
			rays.position = cs / 2
			rays.color = Color(rc, 0.55)
			rays.count = 18 if top2 else 12
			rays.length = 300.0 if top2 else 220.0
			slot.add_child(rays)
			slot.move_child(rays, 0)
			flash(Color.WHITE if top2 else rc, 0.5 if top2 else 0.35, 0.4, start_layer)
			ring(c, rc, 50.0, 380.0, 0.55, 12.0, start_layer)
			feedback(FB_L, c, rc, 1.0 if top2 else 0.5, false, 260.0, start_layer)
			burst(c, Color.WHITE, feel_bits(FB_M, 1.0), 340.0, 0.8, 5.0, 200.0, start_layer)
			var shout := label(slot, Rect2(-60, -44, cs.x + 120, 40), "頂級憨包！" if top2 else "傳說！", 30, rc, true)
			shout.add_theme_constant_override("outline_size", 10)
			shout.add_theme_color_override("font_outline_color", Color("1a1020"))
			if top2:
				await get_tree().create_timer(0.4).timeout
				if token != pack_token or not is_instance_valid(slot):
					return
				ring(c, Color.WHITE, 50.0, 520.0, 0.7, 10.0, start_layer)
				feedback(FB_L, c, PICK, 0.7, false, 240.0, start_layer)
	if veil != null and is_instance_valid(veil):
		var vt := veil.create_tween()
		vt.tween_interval(0.7)
		vt.tween_property(veil, "color:a", 0.0, 0.4)
		vt.tween_callback(veil.queue_free)
	if pack_left == 0 and token == pack_token:
		pack_done()


func flip_all() -> void:
	var token := pack_token
	if pack_all_btn != null and is_instance_valid(pack_all_btn):
		pack_all_btn.disabled = true
	for i in pack_items.size():
		if token != pack_token:
			return
		if pack_items[i].open:
			continue
		if pack_items[i].e.rar >= 3:
			await flip_pack_card(i)
			if token != pack_token:
				return
			await get_tree().create_timer(0.55).timeout
		else:
			flip_pack_card(i)
			await get_tree().create_timer(0.17).timeout
	if token == pack_token and pack_left > 0 and pack_all_btn != null and is_instance_valid(pack_all_btn):
		pack_all_btn.disabled = false


## 六張都翻開了：總結這一包，給「再抽一包／回服務處」。
func pack_done() -> void:
	if pack_all_btn != null and is_instance_valid(pack_all_btn):
		pack_all_btn.queue_free()
	pack_all_btn = null
	var best := 0
	var dust := 0
	var crumbs := 0
	for it in pack_items:
		best = maxi(best, it.e.rar)
		dust += int(it.e.dust)
		crumbs += int(it.e.get("crumbs", 0))
	var summary := "重複的卡換回 %d 金幣、%d 食物屑屑。" % [dust, crumbs] if dust > 0 else ""
	if best >= 3:
		summary = "手氣真好，抽到%s！" % DB.RARITY[best].name + summary
	label(start_layer, Rect2(0, 450, W, 30), summary, 19, Color(DB.RARITY[best].color) if best >= 3 else CREAM, true)
	label(start_layer, Rect2(0, 484, W, 24), pity_text(), 14, Color("d8cfee"))
	var tk := int(prof.tickets)
	var again := mk_button(start_layer, Rect2(W / 2 - 270, 520, 260, 62), ("再抽一包　用卡包券（剩 %d）" % tk) if tk > 0 else "再抽一包　%d 金幣" % PACK_COST, 17 if tk > 0 else 21, buy_pack)
	if tk > 0:
		style_button(again, Color("9be38a"))
	again.disabled = tk <= 0 and prof.coins < PACK_COST
	style_button(mk_button(start_layer, Rect2(W / 2 + 10, 520, 260, 62), "回服務處", 21, shop_return), Color("c9c2dd"))
	if dust > 0:
		snd("coins_many", 0.8)
	if crumbs > 0:
		snd("crumb_gain")


# ============================================================ 食物屑屑兌換所

func crumb_chip(parent: Node, pos: Vector2) -> void:
	panel(parent, Rect2(pos, Vector2(146, 42)), sb(Color(0, 0, 0, 0.45), Color(CRUMB, 0.6), 2, 21))
	badge(parent, pos + Vector2(22, 21), 14, "屑", CRUMB, INK, 15)
	label(parent, Rect2(pos + Vector2(40, 0), Vector2(100, 42)), "%s 屑屑" % money(int(prof.crumbs)), 17, CRUMB, true)


func open_crumbs() -> void:
	crumb_tab = "heroes"
	crumb_need = false
	grid_page = 0
	render_crumbs()


func _set_crumb_tab(tab: String) -> void:
	ui_snd("ui_tab")
	crumb_tab = tab
	grid_page = 0
	render_crumbs.call_deferred()


func _crumb_need_toggle() -> void:
	crumb_need = not crumb_need
	grid_page = 0
	render_crumbs.call_deferred()


# ============================================================ 每月夜市季（主題和獎勵在 meta.gd 的 SEASONS）

## 換月份就換季：積分歸零。每次回主選單、打完一場、打開夜市季畫面都會檢查。
func ensure_season() -> void:
	var sid: String = META.season_id()
	if str(prof.season.id) != sid:
		prof.season = {id = sid, pts = 0, lv = 0}


func season_lv() -> int:
	return int(prof.season.lv)


func extra_key(kind: String, m: int) -> String:
	return "title:s%02d" % m if kind == "title" else "%s:%d" % [kind, 100 + m]


## 加積分，升級的獎勵直接入帳。回傳這次拿到的東西（文字）。
func season_gain(pts: int) -> Array:
	ensure_season()
	var m: int = META.season_month(str(prof.season.id))
	prof.season.pts = int(prof.season.pts) + pts
	var got: Array = []
	var coins := 0
	var crumbs := 0
	while int(prof.season.pts) >= (season_lv() + 1) * META.SEASON_STEP:
		prof.season.lv = season_lv() + 1
		var r: Dictionary = META.SEASON_REWARDS[season_lv() - 1] if season_lv() <= META.SEASON_MAX else META.SEASON_OVER
		if r.has("look") or r.has("title"):
			var kind := str(r.get("look", "title"))
			var key := extra_key(kind, m)
			if prof.extras.has(key):
				r = META.SEASON_AGAIN
			else:
				prof.extras[key] = true
				got.append(season_item(kind, m))
		coins += int(r.get("coins", 0))
		crumbs += int(r.get("crumbs", 0))
	prof.stats.season_best = maxi(int(prof.stats.season_best), mini(season_lv(), META.SEASON_MAX))
	if coins + crumbs > 0:
		got.push_front(reward_text({coins = coins, crumbs = crumbs}))
		prof.crumbs = int(prof.crumbs) + crumbs
		add_coins(coins)
	return got


func season_item(kind: String, m: int) -> String:
	if kind == "title":
		return "稱號「%s」" % META.season(m).title
	return "%s「%s」" % [META.LOOK_KINDS[kind], META.season(m)[kind].name]


## 打完一場的積分：輸贏、難度，用本月主打的攤販多五成。
func season_points(won: bool, hid: String, solo: bool) -> int:
	var p: int = META.SEASON_PTS.win if won else (META.SEASON_PTS.draw if G.over == "draw" else META.SEASON_PTS.lose)
	p += game_level() * int(META.SEASON_PTS.level) if solo else int(META.SEASON_PTS.online)
	if META.season(META.season_month(META.season_id())).hero == hid:
		p = roundi(p * META.SEASON_HERO)
	return p


## 主選單右邊的夜市季小招牌。
func season_button(rect: Rect2) -> void:
	ensure_season()
	var m: int = META.season_month(str(prof.season.id))
	var s: Dictionary = META.season(m)
	var b := mk_button(start_layer, rect, "", 20, render_season)
	style_button(b, Color(str(s.col)).lerp(Color.WHITE, 0.35))
	art_node(b, Rect2(12, (rect.size.y - 72) / 2, 72, 72), "sn_%02d" % m, "", 40, "plain" if prof.opt.anim else "")
	label(b, Rect2(92, 8, rect.size.x - 100, 20), "%s夜市季" % META.MONTHS[m - 1], 13, Color(INK, 0.85), true, HORIZONTAL_ALIGNMENT_LEFT)
	label(b, Rect2(92, 26, rect.size.x - 100, 34), s.name, 23, INK, true, HORIZONTAL_ALIGNMENT_LEFT)
	var lv := season_lv()
	bar(b, Rect2(92, 66, rect.size.x - 116, 10), season_frac(), COIN)
	label(b, Rect2(92, 78, rect.size.x - 116, 20), "第 %d 級　還有 %d 天" % [lv, META.season_left()], 12, Color(INK, 0.85), true, HORIZONTAL_ALIGNMENT_LEFT)


func season_frac() -> float:
	return clampf((int(prof.season.pts) - season_lv() * META.SEASON_STEP) / float(META.SEASON_STEP), 0.0, 1.0)


func render_season() -> void:
	ensure_season()
	screen_begin("season", "", render_menu)
	var m: int = META.season_month(str(prof.season.id))
	var s: Dictionary = META.season(m)
	var tint := Color(str(s.col))
	crumb_chip(start_layer, Vector2(908, 18))
	label(start_layer, Rect2(156, 14, 560, 50), "%s夜市季・%s" % [META.MONTHS[m - 1], s.name], 30, PICK, true, HORIZONTAL_ALIGNMENT_LEFT)
	# 左：這個月的主題
	var lp := plain(start_layer, Rect2(40, 84, 330, 616))
	panel(lp, Rect2(0, 0, 330, 616), sb(Color(tint.lerp(Color("100a1e"), 0.72), 0.95), Color(tint.lerp(Color.WHITE, 0.3), 0.8), 3, 18))
	art_node(lp, Rect2(85, 18, 160, 160), "sn_%02d" % m, "", 90, "star" if prof.opt.anim else "")
	label(lp, Rect2(0, 184, 330, 40), s.name, 30, Color.WHITE, true)
	wrap_label(lp, Rect2(24, 226, 282, 62), s.text, 15, CREAM)
	label(lp, Rect2(0, 294, 330, 30), "第 %d 級" % season_lv(), 24, PICK, true)
	bar(lp, Rect2(40, 330, 250, 14), season_frac(), COIN)
	label(lp, Rect2(0, 348, 330, 22), "再 %d 分升級　這個月還有 %d 天" % [(season_lv() + 1) * META.SEASON_STEP - int(prof.season.pts), META.season_left()], 13, CREAM)
	panel(lp, Rect2(20, 384, 290, 68), sb(Color(0, 0, 0, 0.35), Color(GOLD, 0.4), 2, 14))
	panel(lp, Rect2(30, 392, 52, 52), sb(Color(DB.CLS_COLOR[s.hero]), INK, 3, 12))
	art_node(lp, Rect2(33, 395, 46, 46), "hero_" + str(s.hero), "", 26)
	label(lp, Rect2(94, 392, 210, 26), "本月主打：%s" % DB.HEROES[s.hero].name, 16, PICK, true, HORIZONTAL_ALIGNMENT_LEFT)
	label(lp, Rect2(94, 418, 210, 24), "用這位攤販，積分多五成", 13, CREAM, false, HORIZONTAL_ALIGNMENT_LEFT)
	wrap_label(lp, Rect2(22, 464, 286, 140), "每打完一場都有積分：贏 %d、輸 %d，難度越高越多，連線再 +%d。每日任務領獎 +%d。\n獎勵升級時直接入帳，全部免費。\n過了這個月，沒拿到的限定品會放進「屑屑兌換所」。" % [
		META.SEASON_PTS.win, META.SEASON_PTS.lose, META.SEASON_PTS.online, META.SEASON_PTS.quest], 13, Color("d8cfee"))
	# 右：十級獎勵
	for i in META.SEASON_MAX:
		var r: Dictionary = META.SEASON_REWARDS[i]
		var rect := Rect2(386.0 + (i % 5) * 172.0, 84.0 + floorf(i / 5.0) * 262.0, 164, 252)
		var done := season_lv() > i
		var next := season_lv() == i
		var c := plain(start_layer, rect)
		panel(c, Rect2(Vector2.ZERO, rect.size), sb(PAPER if done or next else Color("cfc6da"), PICK if next else INK, 4 if next else 3, 16, Color(PICK, 0.6) if next else Color(0, 0, 0, 0.4), 10 if next else 4))
		label(c, Rect2(0, 8, 164, 24), "第 %d 級" % (i + 1), 16, INK, true)
		var pic := plain(c, Rect2(0, 38, 164, 124))
		var note := ""
		if r.has("look") or r.has("title"):
			var kind := str(r.get("look", "title"))
			season_pic(pic, kind, m, my_hero)
			note = str(s.title if kind == "title" else s[kind].name)
			label(c, Rect2(0, 164, 164, 20), "限定稱號" if kind == "title" else "限定" + str(META.LOOK_KINDS[kind]), 12, Color("a03a5a"), true)
			if kind == "title":
				style_button(mk_button(c, Rect2(32, 112, 100, 32), "看演出", 14, title_demo.bind("s%02d" % m)), Color("ffb3d1"))
		elif int(r.get("coins", 0)) > 0:
			badge(pic, Vector2(82, 62), 34, "金", COIN, Color.WHITE, 34)
			note = "%d 金幣" % int(r.coins)
		else:
			badge(pic, Vector2(82, 62), 34, "屑", CRUMB, INK, 34)
			note = "%d 屑屑" % int(r.crumbs)
		label(c, Rect2(4, 184, 156, 26), note, 16, INK, true)
		label(c, Rect2(22, 216, 120, 26), "已入帳" if done else ("下一個" if next else "%d 分" % ((i + 1) * META.SEASON_STEP)), 13, INK if done or next else Color(INK, 0.6), true).add_theme_stylebox_override(
			"normal", sb(GREEN if done else (COIN if next else Color("b4aac4")), INK, 2, 10))
	label(start_layer, Rect2(386, 610, 560, 24), "10 級之後，每多 %d 分 +%d 金幣" % [META.SEASON_STEP, META.SEASON_OVER.coins], 14, CREAM, false, HORIZONTAL_ALIGNMENT_LEFT)
	label(start_layer, Rect2(386, 634, 560, 24), "拿到的外觀每一位攤販都能用，到「換外觀」換上。", 14, CREAM, false, HORIZONTAL_ALIGNMENT_LEFT)
	style_button(mk_button(start_layer, Rect2(842, 620, 124, 56), "換外觀", 18, open_looks.bind(my_hero, "season")), Color("9be38a"))
	style_button(mk_button(start_layer, Rect2(976, 620, 124, 56), "選稱號", 18, open_records.bind("titles")), Color("ffe9a8"))
	style_button(mk_button(start_layer, Rect2(1110, 620, 130, 56), "過季商品", 18, _open_old_seasons), Color("ffb3d1"))


func _open_old_seasons() -> void:
	crumb_tab = "season"
	grid_page = 0
	render_crumbs()


## 季節限定品的小圖：桌布、卡背、頭像框、稱號牌。
func season_pic(pic: Control, kind: String, m: int, hid: String) -> void:
	var w := pic.size.x
	var n := 100 + m
	match kind:
		"frame":
			var p := plain(pic, Rect2(w / 2 - 38, 22, 76, 76))
			panel(p, Rect2(0, 0, 76, 76), sb(Color(DB.CLS_COLOR[hid]), INK, 2, 14))
			art_node(p, Rect2(8, 8, 60, 60), "hero_" + hid, "", 30)
			draw_frame(p, 76, n)
		"back":
			var cb := card_back(pic, Vector2(w / 2 - 29, 18), hid, n)
			cb.scale = Vector2(1.25, 1.25)
		"table":
			panel(pic, Rect2(10, 14, w - 20, 96), sb(Color("5c1b28"), INK, 2, 8))
			draw_cloth(pic, Rect2(13, 17, w - 26, 90), hid, n, 1)
		_:
			title_plate(pic, Rect2(6, 26, w - 12, 36), "s%02d" % m, 15)


## 屑屑兌換所的「過季商品」分頁：過了的月份可以換，還沒輪到的先看看。
func render_old_seasons() -> void:
	var now: int = META.season_month(META.season_id())
	var past: Array = META.seasons_past(META.season_id())
	var kinds := ["table", "title", "back", "frame"]
	var per := 3
	var order: Array = past.duplicate()
	order.reverse()   # 剛過的排最前面
	for k in 12:
		var m2 := (now - 1 + k) % 12 + 1
		if not order.has(m2):
			order.append(m2)
	var pages := ceili(order.size() / float(per))
	grid_page = clampi(grid_page, 0, pages - 1)
	for i in range(grid_page * per, mini(order.size(), (grid_page + 1) * per)):
		var m: int = order[i]
		var s: Dictionary = META.season(m)
		var y := 78.0 + (i - grid_page * per) * 190.0
		var can := past.has(m)
		var tint := Color(str(s.col))
		panel(start_layer, Rect2(64, y, 1152, 180), sb(Color(tint.lerp(Color("100a1e"), 0.72), 0.95), Color(tint.lerp(Color.WHITE, 0.3), 0.7), 2, 16))
		art_node(start_layer, Rect2(84, y + 14, 84, 84), "sn_%02d" % m, "", 50)
		label(start_layer, Rect2(64, y + 100, 190, 28), s.name, 19, Color.WHITE, true)
		label(start_layer, Rect2(64, y + 128, 190, 36), "%s・%s" % [META.MONTHS[m - 1], "過季，可以換" if can else ("本季進行中" if m == now else "還沒輪到")], 13, GREEN if can else CREAM, can)
		for j in kinds.size():
			var kind: String = kinds[j]
			var x := 262.0 + j * 238.0
			var have: bool = prof.extras.has(extra_key(kind, m))
			panel(start_layer, Rect2(x, y + 10, 228, 160), sb(PAPER if can or have else Color("8f88a8"), INK, 3, 12))
			var pic := plain(start_layer, Rect2(x, y + 6, 124, 124))
			season_pic(pic, kind, m, my_hero)
			var nm := str(s.title if kind == "title" else s[kind].name)
			label(start_layer, Rect2(x + 8, y + 138, 212, 26), nm, 15, INK, true)
			wrap_label(start_layer, Rect2(x + 126, y + 18, 96, 24), "稱號" if kind == "title" else str(META.LOOK_KINDS[kind]), 13, Color("7a3a5a"))
			if kind == "title":
				style_button(mk_button(start_layer, Rect2(x + 130, y + 44, 88, 34), "看演出", 13, title_demo.bind("s%02d" % m)), Color("ffb3d1"))
			if have:
				label(start_layer, Rect2(x + 130, y + 88, 88, 38), "已擁有", 14, INK, true).add_theme_stylebox_override("normal", sb(GREEN, INK, 2, 10))
			else:
				var cost := int(META.SEASON_PRICE[kind])
				var b := mk_button(start_layer, Rect2(x + 130, y + 88, 88, 42), "%d 屑屑" % cost, 14, buy_season.bind(kind, m))
				b.disabled = not can or int(prof.crumbs) < cost
				style_button(b, CRUMB)
	wrap_label(start_layer, Rect2(226, 658, 560, 46), "每個月的限定品，當月打「夜市季」免費拿；過了那個月就放來這裡，隨時可以用屑屑換。", 13, Color("d8cfee"), HORIZONTAL_ALIGNMENT_LEFT)
	var prev := mk_button(start_layer, Rect2(866, 660, 110, 38), "上一頁", 16, _grid_turn.bind(-1))
	prev.disabled = grid_page == 0
	label(start_layer, Rect2(980, 660, 90, 38), "%d / %d" % [grid_page + 1, pages], 17, CREAM, true)
	var nxt := mk_button(start_layer, Rect2(1076, 660, 110, 38), "下一頁", 16, _grid_turn.bind(1))
	nxt.disabled = grid_page >= pages - 1


func buy_season(kind: String, m: int) -> void:
	var cost := int(META.SEASON_PRICE.get(kind, 0))
	var key := extra_key(kind, m)
	if cost <= 0 or prof.extras.has(key) or not META.seasons_past(META.season_id()).has(m) or int(prof.crumbs) < cost:
		return
	prof.crumbs = int(prof.crumbs) - cost
	prof.extras[key] = true
	save_profile()
	_after_fancy.call_deferred("換到%s！" % season_item(kind, m))


# ============================================================ 收藏家

## 一個系列收集了幾種：[有的, 全部]
func col_count(sid: String) -> Array:
	var ids: Array = DB.pool("", sid)
	return [ids.filter(func(id: String) -> bool: return owned(id) > 0).size(), ids.size()]


## 這個系列現在可以領什麼：「half」「full」，或空的。sid 是「*」代表全部系列。
func col_can(sid: String) -> String:
	if sid == "*":
		var all: Array = DB.open_series()
		return "full" if not prof.extras.has("title:master") and all.all(func(s: Dictionary) -> bool: return prof.extras.has("title:c_" + str(s.id))) else ""
	var c := col_count(sid)
	if int(c[1]) == 0:
		return ""
	if int(c[0]) >= int(c[1]) and not prof.extras.has("title:c_" + sid):
		return "full"
	return "half" if int(c[0]) * 2 >= int(c[1]) and not prof.extras.has("half:" + sid) else ""


func col_ready() -> int:
	var n := 1 if col_can("*") != "" else 0
	for s in DB.open_series():
		if col_can(str(s.id)) != "":
			n += 1
	return n


func claim_col(sid: String) -> void:
	var what := col_can(sid)
	if what == "":
		return
	if sid == "*":
		prof.extras["title:master"] = true
		prof.extras["frame:%d" % META.MASTER_N] = true
		give_reward(META.COL_MASTER)
		rec_note = "全部收集齊全！拿到頭像框「%s」和稱號「行走的圖鑑」" % META.MASTER_FRAME.name
	elif what == "full":
		prof.extras["title:c_" + sid] = true
		prof.extras["back:%d" % META.col_n(sid)] = true
		if not prof.extras.has("half:" + sid):   # 一口氣收齊：一半的獎勵一起給
			prof.extras["half:" + sid] = true
			give_reward(META.COL_HALF)
		give_reward(META.COL_FULL)
		rec_note = "收集齊全！拿到%s和稱號「%s」" % [META.look_name(my_hero, "back", META.col_n(sid)), META.title("c_" + sid).name]
	else:
		prof.extras["half:" + sid] = true
		give_reward(META.COL_HALF)
		rec_note = "收集到一半了，拿到 %s" % reward_text(META.COL_HALF)
	save_profile()
	snd("coins_many", 0.8)
	refresh_screen.call_deferred()


func render_collect(rp: Control) -> void:
	var all: Array = DB.open_series()
	var per := 5
	var pages := maxi(1, ceili(all.size() / float(per)))
	rec_page = clampi(rec_page, 0, pages - 1)
	for i in range(rec_page * per, mini(all.size(), (rec_page + 1) * per)):
		var s: Dictionary = all[i]
		var sid := str(s.id)
		var y := 50.0 + (i - rec_page * per) * 86.0
		var c := col_count(sid)
		var can := col_can(sid)
		var done: bool = prof.extras.has("title:c_" + sid)
		panel(rp, Rect2(12, y, 756, 80), sb(Color(1, 1, 1, 0.16 if can != "" else 0.07), Color(GOLD, 0.5) if can != "" else NO_COLOR, 2 if can != "" else 0, 12))
		var cb := card_back(rp, Vector2(20, y - 2), my_hero, META.col_n(sid))
		cb.scale = Vector2(0.84, 0.84)
		if not done:
			cb.modulate = Color(0.6, 0.6, 0.65)
		label(rp, Rect2(86, y + 4, 330, 26), s.name, 17, Color.WHITE, true, HORIZONTAL_ALIGNMENT_LEFT)
		bar(rp, Rect2(86, y + 36, 250, 12), float(c[0]) / maxf(1.0, float(c[1])), GREEN if int(c[0]) >= int(c[1]) else COIN)
		panel(rp, Rect2(210, y + 33, 3, 18), sb(Color.WHITE, NO_COLOR, 0, 1))   # 一半的地方
		label(rp, Rect2(346, y + 30, 80, 24), "%d／%d 種" % c, 13, CREAM, true, HORIZONTAL_ALIGNMENT_LEFT)
		label(rp, Rect2(86, y + 54, 340, 20), "一半：%s%s" % [reward_text(META.COL_HALF), "（已領）" if prof.extras.has("half:" + sid) else ""], 12, MONEY, false, HORIZONTAL_ALIGNMENT_LEFT)
		label(rp, Rect2(430, y + 6, 230, 22), "收齊：%s" % reward_text(META.COL_FULL), 12, MONEY, false, HORIZONTAL_ALIGNMENT_LEFT)
		label(rp, Rect2(430, y + 27, 230, 22), META.look_name(my_hero, "back", META.col_n(sid)), 13, CREAM, true, HORIZONTAL_ALIGNMENT_LEFT)
		label(rp, Rect2(430, y + 49, 230, 22), "稱號「%s」" % META.title("c_" + sid).name, 13, CREAM, true, HORIZONTAL_ALIGNMENT_LEFT)
		if can != "":
			style_button(mk_button(rp, Rect2(670, y + 18, 88, 44), "領取", 17, claim_col.bind(sid)), Color("9be38a"))
		elif done:
			label(rp, Rect2(670, y + 22, 88, 36), "已收齊", 14, INK, true).add_theme_stylebox_override("normal", sb(GREEN, INK, 2, 12))
		else:
			label(rp, Rect2(664, y + 22, 100, 36), "還差 %d 種" % (int(c[1]) - int(c[0])), 13, Color("b4aac4"), true)
	# 最下面：每個系列都收齊
	var y2 := 486.0
	var have: int = all.filter(func(s: Dictionary) -> bool: return prof.extras.has("title:c_" + str(s.id))).size()
	var got: bool = prof.extras.has("title:master")
	panel(rp, Rect2(12, y2, 756, 78), sb(Color("3a1a4a"), GOLD, 2, 12))
	var port := plain(rp, Rect2(28, y2 + 12, 54, 54))
	panel(port, Rect2(0, 0, 54, 54), sb(Color(DB.CLS_COLOR[my_hero]), INK, 2, 10))
	art_node(port, Rect2(5, 5, 44, 44), "hero_" + my_hero, "", 24)
	draw_frame(port, 54, META.MASTER_N)
	label(rp, Rect2(104, y2 + 6, 320, 26), "圖鑑大師", 18, PICK, true, HORIZONTAL_ALIGNMENT_LEFT)
	label(rp, Rect2(104, y2 + 32, 320, 20), "每一個系列都領到收齊的獎勵（%d／%d）" % [have, all.size()], 13, CREAM, false, HORIZONTAL_ALIGNMENT_LEFT)
	label(rp, Rect2(104, y2 + 52, 320, 20), reward_text(META.COL_MASTER), 12, MONEY, false, HORIZONTAL_ALIGNMENT_LEFT)
	label(rp, Rect2(430, y2 + 10, 150, 24), "頭像框「%s」" % META.MASTER_FRAME.name, 13, CREAM, true, HORIZONTAL_ALIGNMENT_LEFT)
	label(rp, Rect2(430, y2 + 36, 150, 24), "稱號「行走的圖鑑」", 13, CREAM, true, HORIZONTAL_ALIGNMENT_LEFT)
	style_button(mk_button(rp, Rect2(586, y2 + 18, 76, 42), "看演出", 13, title_demo.bind("master")), Color("ffb3d1"))
	if col_can("*") != "":
		style_button(mk_button(rp, Rect2(670, y2 + 17, 88, 44), "領取", 17, claim_col.bind("*")), Color("9be38a"))
	elif got:
		label(rp, Rect2(670, y2 + 21, 88, 36), "已達成", 14, INK, true).add_theme_stylebox_override("normal", sb(GREEN, INK, 2, 12))
	rec_pager(rp, pages)


func rec_pager(rp: Control, pages: int) -> void:
	if pages <= 1:
		return
	var prev := mk_button(rp, Rect2(250, 570, 100, 38), "上一頁", 15, _rec_turn.bind(-1))
	prev.disabled = rec_page == 0
	label(rp, Rect2(350, 570, 80, 38), "%d / %d" % [rec_page + 1, pages], 16, CREAM, true)
	var next := mk_button(rp, Rect2(430, 570, 100, 38), "下一頁", 15, _rec_turn.bind(1))
	next.disabled = rec_page >= pages - 1


# ============================================================ 稱號

func title_have(t: Dictionary) -> bool:
	if t.is_empty() or META.AI_TITLES.has(str(t.id)):
		return false
	if t.get("extra", false):
		return prof.extras.has("title:" + str(t.id))
	if t.has("hero"):
		return int(hero_lv(str(t.hero)).lv) >= META.HERO_MAX_LV
	return stat_value(str(t.stat)) >= int(t.goal)


## 現在掛著的稱號（沒掛、或條件不見了就是空字串）。
func my_title() -> String:
	var id := str(prof.title)
	return id if id != "" and title_have(META.title(id)) else ""


func set_title(id: String) -> void:
	if id != "" and not title_have(META.title(id)):
		return
	prof.title = id
	save_profile()
	snd("buff")
	refresh_screen.call_deferred()


## 某一邊掛的稱號（對戰中）。
func title_on(pi: int) -> Dictionary:
	var id := str(P(pi).get("cos", {}).get("title", ""))
	return META.AI_TITLES[id] if META.AI_TITLES.has(id) else META.title(id)


func title_how(t: Dictionary) -> String:
	return "%s的熟練度到 %d 級" % [DB.HEROES[t.hero].name, META.HERO_MAX_LV] if t.has("hero") else str(t.get("how", ""))


## 稱號牌：特殊稱號是金色亮框，普通的是紙色。
func title_plate(parent: Node, rect: Rect2, id: String, fsize: int, dim: bool = false) -> Label:
	var t: Dictionary = META.AI_TITLES[id] if META.AI_TITLES.has(id) else META.title(id)
	var showy := t.has("show")
	var col := Color(str(t.show.cols[0])) if showy else Color("e8dcc4")
	var l := label(parent, rect, ("★ " if showy else "") + str(t.get("name", "")), fsize, Color(INK, 0.5) if dim else INK, true)
	l.add_theme_stylebox_override("normal", sb(Color("8f88a8") if dim else col.lerp(Color.WHITE, 0.25), INK, 2, roundi(rect.size.y / 2), Color(col, 0.7) if showy and not dim else NO_COLOR, 6 if showy and not dim else 0))
	return l


func open_records(tab: String = "ach") -> void:
	rec_tab = tab
	rec_page = 0
	render_records()


func render_titles(rp: Control) -> void:
	var ids: Array = META.title_ids().filter(func(id: String) -> bool:   # 絕版的稱號：沒拿到的人看不到
		return not META.title(id).get("gone", false) or title_have(META.title(id)))
	var open: Array = ids.filter(func(id: String) -> bool: return title_have(META.title(id)))
	var order: Array = [""] + open + ids.filter(func(id: String) -> bool: return not open.has(id))
	var per := 10
	var pages := ceili(order.size() / float(per))
	rec_page = clampi(rec_page, 0, pages - 1)
	var now := my_title()
	for i in range(rec_page * per, mini(order.size(), (rec_page + 1) * per)):
		var id: String = order[i]
		var j := i - rec_page * per
		var x := 12.0 + (j % 2) * 380.0
		var y := 48.0 + floorf(j / 2.0) * 103.0
		var t: Dictionary = META.title(id)
		var have: bool = id == "" or open.has(id)
		var on := id == now
		panel(rp, Rect2(x, y, 374, 96), sb(Color(1, 1, 1, 0.18 if on else 0.07), Color(GREEN, 0.8) if on else NO_COLOR, 2 if on else 0, 12))
		if id == "":
			label(rp, Rect2(x + 14, y + 12, 250, 32), "不掛稱號", 18, Color.WHITE, true, HORIZONTAL_ALIGNMENT_LEFT)
			label(rp, Rect2(x + 14, y + 52, 250, 24), "名字下面什麼都不寫", 13, Color("d8cfee"), false, HORIZONTAL_ALIGNMENT_LEFT)
		else:
			title_plate(rp, Rect2(x + 12, y + 12, 246, 34), id, 17, not have)
			wrap_label(rp, Rect2(x + 14, y + 52, 250, 40), title_how(t), 13, Color("d8cfee"), HORIZONTAL_ALIGNMENT_LEFT)
		if t.has("show"):
			style_button(mk_button(rp, Rect2(x + 274, y + 8, 88, 34), "看演出", 13, title_demo.bind(id)), Color("ffb3d1"))
		if on:
			label(rp, Rect2(x + 274, y + 50, 88, 36), "使用中", 14, INK, true).add_theme_stylebox_override("normal", sb(GREEN, INK, 2, 12))
		elif have:
			style_button(mk_button(rp, Rect2(x + 274, y + 48, 88, 40), "掛上", 16, set_title.bind(id)), Color("9be38a"))
		elif t.has("goal") and int(t.goal) > 1:
			label(rp, Rect2(x + 274, y + 50, 88, 36), "%d／%d" % [mini(stat_value(str(t.stat)), int(t.goal)), int(t.goal)], 14, Color("b4aac4"), true)
		else:
			label(rp, Rect2(x + 274, y + 50, 88, 36), "還沒拿到", 13, Color("b4aac4"), true)
	rec_pager(rp, pages)


## 在選單裡先看一次演出。
func title_demo(id: String) -> void:
	title_play([{side = 0, img = "hero_" + my_hero, hero = my_hero, name = DB.HEROES[my_hero].name, title = id, frame = int(look_of(my_hero).frame)}])


## 對戰開始前：兩邊有特殊稱號的人輪流登場（先攻的先）。
func title_intro() -> void:
	if quiet() or sim or G.is_empty():
		return
	var acts: Array = []
	for k in 2:
		var pi: int = int(G.first) if k == 0 else 1 - int(G.first)
		var t := title_on(pi)
		if t.has("show"):
			acts.append({side = pi, img = hero_img(pi), hero = str(P(pi).hero_id), name = hero_name(pi), title = str(t.id), frame = int(cos_look(pi).get("frame", 0))})
	if not acts.is_empty():
		await title_play(acts)


## 一段一段演：底色壓暗、滿場飛的東西、頭像滑進來、稱號蓋下去、一句台詞。點一下跳過。
func title_play(acts: Array) -> void:
	intro_seq += 1
	var token := intro_seq
	var gid := game_id
	for a in acts:
		clear(intro_layer)
		intro_layer.visible = true
		var left: bool = int(a.side) == 0
		var t: Dictionary = META.AI_TITLES[a.title] if META.AI_TITLES.has(a.title) else META.title(a.title)
		var show: Dictionary = t.show
		var main := Color(str(show.cols[0]))
		var k := clampf(speed, 0.4, 1.0) * (0.75 if prof.opt.fast else 1.0)
		var bg := ColorRect.new()
		bg.color = Color(0.04, 0.02, 0.09, 0.0)
		bg.size = Vector2(W, H)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		intro_layer.add_child(bg)
		var band := panel(intro_layer, Rect2(-20, 220, W + 40, 280), sb(Color(main.lerp(Color("1a0f2e"), 0.72), 0.95), main, 6, 0))
		band.pivot_offset = Vector2(W / 2 + 20, 140)
		band.scale.y = 0.0
		var cx := 270.0 if left else W - 270.0
		var rays := FX.Rays.new()
		rays.color = Color(main, 0.4)
		rays.position = Vector2(cx, 360)
		rays.length = 560.0
		intro_layer.add_child(rays)
		var par := FX.Parade.new()
		par.move = str(show.move)
		par.tex = art_tex(str(show.img)) if str(show.img) != "" else null
		par.cols = show.cols.map(func(c: String) -> Color: return Color(c))
		par.center = Vector2(cx, 360)
		par.dir = 1.0 if left else -1.0
		par.size = Vector2(W, H)
		intro_layer.add_child(par)
		var port := plain(intro_layer, Rect2(cx - 110, 250, 220, 220))
		panel(port, Rect2(0, 0, 220, 220), sb(Color(DB.CLS_COLOR[a.hero]), INK, 6, 40, Color(main, 0.8), 24))
		art_node(port, Rect2(14, 14, 192, 192), str(a.img), "", 90, "plain")
		draw_frame(port, 220, int(a.frame))
		var tx := 430.0 if left else 70.0
		var nm := label(intro_layer, Rect2(tx, 246, 780, 40), str(a.name), 27, CREAM, true)
		nm.add_theme_constant_override("outline_size", 8)
		nm.add_theme_color_override("font_outline_color", INK)
		var big := label(intro_layer, Rect2(tx, 286, 780, 110), str(t.name), 84 if str(t.name).length() <= 6 else 72, main.lerp(Color.WHITE, 0.35), true)
		big.add_theme_constant_override("outline_size", 22)
		big.add_theme_color_override("font_outline_color", Color("2a0f1e"))
		big.pivot_offset = Vector2(390, 55)
		var line := label(intro_layer, Rect2(tx + 90, 416, 600, 50), "「%s」" % str(t.say), 22, INK, true)
		line.add_theme_stylebox_override("normal", sb(PAPER, INK, 3, 22))
		label(intro_layer, Rect2(0, H - 44, W, 26), "點一下跳過", 14, Color(CREAM, 0.6))
		snd("legend_enter", 0.8)
		if speed > 0.0:
			big.modulate.a = 0.0
			line.modulate.a = 0.0
			nm.modulate.a = 0.0
			var off := -420.0 if left else 420.0
			port.position.x += off
			var tw := intro_layer.create_tween().set_parallel(true)
			tw.tween_property(bg, "color:a", 0.82, 0.15 * k)
			tw.tween_property(band, "scale:y", 1.0, 0.18 * k).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(port, "position:x", cx - 110, 0.35 * k).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(nm, "modulate:a", 1.0, 0.2 * k).set_delay(0.3 * k)
			tw.tween_property(big, "modulate:a", 1.0, 0.1 * k).set_delay(0.42 * k)
			tw.tween_property(big, "scale", Vector2.ONE, 0.26 * k).from(Vector2(2.4, 2.4)).set_delay(0.42 * k).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(line, "modulate:a", 1.0, 0.2 * k).set_delay(0.85 * k)
		var left_t := 2.3 * k if speed > 0.0 else 0.6
		while left_t > 0.0 and token == intro_seq and gid == game_id:   # 點一下就換成別的 token，馬上跳出來
			await get_tree().process_frame
			left_t -= get_process_delta_time()
		if gid != game_id:
			if token == intro_seq:
				intro_layer.visible = false
			await never
		if token != intro_seq:
			return
	clear(intro_layer)
	intro_layer.visible = false


func _intro_skip(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		intro_seq += 1
		clear(intro_layer)
		intro_layer.visible = false


## 屑屑兌換所：用食物屑屑換還沒有的卡，或把攤販頭像、卡面換成「會動的」版本（動態版純收藏展示，不影響對戰）。
func render_crumbs() -> void:
	screen_begin("crumbs", "", render_shop)
	label(start_layer, Rect2(156, 14, 170, 50), "屑屑兌換所", 25, PICK, true, HORIZONTAL_ALIGNMENT_LEFT)
	var tabs: Array = [["heroes", "攤販頭像"], ["neutral", "共用卡"]]
	for hid in DB.HEROES:
		tabs.append([hid, DB.HEROES[hid].name])
	tabs.append(["season", "過季商品"])
	for i in tabs.size():
		var tb := mk_button(start_layer, Rect2(318.0 + i * 105.0, 18, 101, 42), tabs[i][1], 13, _set_crumb_tab.bind(tabs[i][0]))
		style_button(tb, COIN if crumb_tab == tabs[i][0] else Color("8f88a8"))
	crumb_chip(start_layer, Vector2(64, 660))
	if crumb_tab == "season":
		render_old_seasons()
	elif crumb_tab == "heroes":
		var cw := 190.0
		var x0 := (W - (DB.HEROES.size() * cw + (DB.HEROES.size() - 1) * 14.0)) / 2
		var hi := 0
		for hid in DB.HEROES:
			var h: Dictionary = DB.HEROES[hid]
			var have: bool = prof.fancy.heroes.has(hid)
			var tile := plain(start_layer, Rect2(x0 + hi * (cw + 14.0), 120, cw, 400))
			panel(tile, Rect2(0, 0, cw, 400), sb(PAPER, Color("b8860b") if have else INK, 4, 18, Color(1.0, 0.85, 0.3, 0.8) if have else Color(0, 0, 0, 0.5), 14 if have else 8))
			panel(tile, Rect2((cw - 108) / 2, 22, 108, 108), sb(Color(DB.CLS_COLOR[hid]), Color("b8860b"), 4, 18))
			art_node(tile, Rect2((cw - 96) / 2, 28, 96, 96), "hero_" + hid, h.art, 58, META.HERO_AMBIENT[hid])
			label(tile, Rect2(0, 140, cw, 32), h.name, 23, INK, true)
			var lv: Dictionary = META.hero_level(int(prof.hero_xp.get(hid, 0)))
			label(tile, Rect2(0, 172, cw, 22), "熟練度 %s　%s" % [META.level_text(lv), META.HERO_TITLES[lv.lv]], 13, Color("8a5a2a"), true)
			wrap_label(tile, Rect2(14, 204, cw - 28, 84), "動態頭像：一格一格畫的動畫，會呼吸、眨眼、有自己的小動作，攤販能力也跟著動。對戰時對手也看得到。", 13, INK)
			if have:
				label(tile, Rect2(20, 316, cw - 40, 44), "已兌換", 20, INK, true).add_theme_stylebox_override("normal", sb(GREEN, INK, 3, 12))
			else:
				var b := mk_button(tile, Rect2(14, 312, cw - 28, 52), "兌換　%d 屑屑" % META.FANCY_HERO_COST, 17, buy_fancy_hero.bind(hid))
				b.disabled = int(prof.crumbs) < META.FANCY_HERO_COST
				style_button(b, CRUMB)
			hi += 1
		wrap_label(start_layer, Rect2(140, 540, 1000, 90),
			"食物屑屑怎麼來：抽到重複的卡（%d／%d／%d／%d／%d）、每日任務、簽到、攤販升級、成就。\n上面換到卡片的分頁，可以直接換還沒有的卡，或把有的卡換成會動的卡面。動態效果可以在「設定」裡關掉。" % [
				META.CRUMBS_DUP[0], META.CRUMBS_DUP[1], META.CRUMBS_DUP[2], META.CRUMBS_DUP[3], META.CRUMBS_DUP[4]],
			14, Color("d8cfee"))
	else:
		var ids: Array = DB.pool(crumb_tab)
		var need: Array = ids.filter(func(id: String) -> bool: return owned(id) == 0)
		var done: int = ids.filter(func(id: String) -> bool: return prof.fancy.cards.has(id)).size()
		draw_grid(need if crumb_need else ids, Vector2(64, 76), 9, _fancy_caption, buy_with_crumbs)
		if crumb_need and need.is_empty():
			label(start_layer, Rect2(0, 320, W, 40), "這一類的卡你全部都有了！", 24, GREEN, true)
		label(start_layer, Rect2(226, 662, 250, 38), "已收集 %d／%d 種　動態 %d 張" % [ids.size() - need.size(), ids.size(), done], 14, CREAM, true,
			HORIZONTAL_ALIGNMENT_LEFT)
		wrap_label(start_layer, Rect2(826, 662, 200, 42), "沒有的卡：點兩下換卡片\n有的卡：點兩下換動態卡面", 12, Color("d8cfee"), HORIZONTAL_ALIGNMENT_RIGHT)
		style_button(mk_button(start_layer, Rect2(1042, 664, 174, 38), "看全部的卡" if crumb_need else "只看還沒有的", 15, _crumb_need_toggle),
			Color("c9c2dd") if crumb_need else Color("ffb3d1"))


func _fancy_caption(id: String) -> Array:
	if owned(id) == 0:
		var price: int = META.CARD_COST[DB.rar_of(id)]
		return ["換卡 %d 屑屑" % price, PICK if int(prof.crumbs) >= price else Color("ff8a8a"), 0.5]
	if prof.fancy.cards.has(id):
		return ["動態已兌換", GREEN, 1.0]
	var cost: int = META.FANCY_CARD_COST[DB.rar_of(id)]
	return ["動態 %d 屑屑" % cost, CRUMB if int(prof.crumbs) >= cost else Color("ff8a8a"), 1.0]


## 兌換所點一張卡：還沒有的換卡片，有的換動態卡面。
func buy_with_crumbs(id: String) -> void:
	if owned(id) == 0:
		buy_card(id)
	else:
		buy_fancy_card(id)


## 用屑屑換一張還沒有的卡（只給一張；第二張要從卡包抽）。一樣要點兩下才算。
func buy_card(id: String) -> void:
	if owned(id) > 0:
		toast("【%s】你已經有了。" % DB.CARDS[id].name)
		return
	var cost: int = META.CARD_COST[DB.rar_of(id)]
	if int(prof.crumbs) < cost:
		snd("ui_error", 0.8)
		toast("食物屑屑不夠：要 %d，你有 %d。" % [cost, int(prof.crumbs)])
		return
	var now := Time.get_ticks_msec()
	if fancy_arm.get("id", "") != id or now - int(fancy_arm.get("ms", 0)) > 4000:
		fancy_arm = {id = id, ms = now}
		toast("再點一次，用 %d 屑屑換一張【%s】。" % [cost, DB.CARDS[id].name])
		return
	fancy_arm = {}
	prof.crumbs = int(prof.crumbs) - cost
	prof.cards[id] = 1
	save_profile()
	check_achs()
	_after_fancy.call_deferred("換到【%s】了！可以放進牌組囉。" % DB.CARDS[id].name)


## 兌換卡面要點兩下（第一下只是確認），免得手滑把屑屑花掉。
func buy_fancy_card(id: String) -> void:
	if owned(id) == 0:
		toast("要先擁有這張卡，才能兌換它的動態卡面。")
		return
	if prof.fancy.cards.has(id):
		toast("【%s】已經兌換過了。" % DB.CARDS[id].name)
		return
	var cost: int = META.FANCY_CARD_COST[DB.rar_of(id)]
	if int(prof.crumbs) < cost:
		snd("ui_error", 0.8)
		toast("食物屑屑不夠：要 %d，你有 %d。" % [cost, int(prof.crumbs)])
		return
	var now := Time.get_ticks_msec()
	if fancy_arm.get("id", "") != id or now - int(fancy_arm.get("ms", 0)) > 4000:
		fancy_arm = {id = id, ms = now}
		toast("再點一次，用 %d 屑屑兌換【%s】的動態卡面。" % [cost, DB.CARDS[id].name])
		return
	fancy_arm = {}
	prof.crumbs = int(prof.crumbs) - cost
	prof.fancy.cards[id] = true
	save_profile()
	check_achs()
	_after_fancy.call_deferred("【%s】的卡面動起來了！" % DB.CARDS[id].name)


func buy_fancy_hero(hid: String) -> void:
	if prof.fancy.heroes.has(hid) or int(prof.crumbs) < META.FANCY_HERO_COST:
		return
	prof.crumbs = int(prof.crumbs) - META.FANCY_HERO_COST
	prof.fancy.heroes[hid] = true
	save_profile()
	check_achs()
	_after_fancy.call_deferred("%s的頭像動起來了！" % DB.HEROES[hid].name)


func _after_fancy(msg: String) -> void:
	render_crumbs()
	snd("unlock")
	flash(Color.WHITE, 0.3, 0.3, start_layer)
	toast(msg)


# ============================================================ 每日任務、簽到、成就

func reward_text(d: Dictionary) -> String:
	var parts: Array = []
	if int(d.get("coins", 0)) > 0:
		parts.append("%d 金幣" % d.coins)
	if int(d.get("crumbs", 0)) > 0:
		parts.append("%d 屑屑" % d.crumbs)
	return "＋".join(parts)


func give_reward(d: Dictionary) -> void:
	prof.crumbs = int(prof.crumbs) + int(d.get("crumbs", 0))
	add_coins(int(d.get("coins", 0)))   # 這裡面會存檔


func login_pending() -> bool:
	return meta_on and prof.login.day != META.today()


## 換日：發新的每日任務（昨天做完沒領的先自動入帳）。
func ensure_daily() -> void:
	if not meta_on:
		return
	var today: String = META.today()
	if prof.quests.day == today and not prof.quests.list.is_empty():
		return
	var coins := 0
	var crumbs := 0
	for q in prof.quests.list:
		if META.QUESTS.has(q.id) and not q.got and int(q.n) >= int(META.QUESTS[q.id].goal):
			coins += int(META.QUESTS[q.id].coins)
			crumbs += int(META.QUESTS[q.id].crumbs)
			prof.stats.quests_done = int(prof.stats.quests_done) + 1
	prof.quests = {day = today, list = META.roll_quests(), rerolled = false}
	if coins > 0:
		menu_note = "昨天完成的任務已經自動領獎：%s" % reward_text({coins = coins, crumbs = crumbs})
	give_reward({coins = coins, crumbs = crumbs})


## 還有幾個任務做完了沒領。
func quests_ready() -> int:
	var n := 0
	for q in prof.quests.list:
		if not q.got and int(q.n) >= int(META.QUESTS[q.id].goal):
			n += 1
	return n


## 主選單「每日任務」按鈕下面那一行。
func quest_summary() -> String:
	var list: Array = prof.quests.list
	if list.is_empty():
		return "每天三個任務，完成領獎勵"
	var ready := quests_ready()
	if ready > 0:
		return "有 %d 個獎勵可以領！" % ready
	var got := 0
	for q in list:
		if q.got:
			got += 1
	if got >= list.size():
		return "今天的任務都完成了，明天再來"
	return "今天完成 %d／%d，點開看任務" % [got, list.size()]


## 每日任務的彈出視窗：今天的三個任務、進度、領獎和換任務。點視窗外面或「關閉」收起來。
func show_quests() -> void:
	clear_keep_bg(opt_layer)
	window_sound()
	opt_layer.visible = true
	quests_open = true
	hit_area(opt_layer, Rect2(0, 0, W, H), close_quests).mouse_default_cursor_shape = Control.CURSOR_ARROW
	plain(opt_layer, Rect2(330, 104, 620, 512), Control.MOUSE_FILTER_STOP)
	panel(opt_layer, Rect2(330, 104, 620, 512), sb(Color("241a3d"), GOLD, 3, 20, Color(0, 0, 0, 0.6), 16))
	label(opt_layer, Rect2(330, 116, 620, 46), "每日任務", 32, PICK, true)
	label(opt_layer, Rect2(330, 162, 620, 24), "每天三個任務，完成就能領金幣和食物屑屑；不想做的每天可以換掉一個。", 14, Color("d8cfee"))
	if quest_msg != "":
		label(opt_layer, Rect2(330, 188, 620, 24), quest_msg, 15, GREEN, true)
	var list: Array = prof.quests.list
	if list.is_empty():
		wrap_label(opt_layer, Rect2(380, 260, 520, 120), "今天的任務還沒送到，回主選單再進來看看。", 16, Color("d8cfee"))
	for i in list.size():
		var q: Dictionary = list[i]
		var def: Dictionary = META.QUESTS[q.id]
		var y := 216.0 + i * 96.0
		var done: bool = int(q.n) >= int(def.goal)
		panel(opt_layer, Rect2(356, y, 568, 86), sb(Color(1, 1, 1, 0.16 if (done and not q.got) else 0.07), Color(GREEN, 0.6) if (done and not q.got) else NO_COLOR,
			2 if (done and not q.got) else 0, 12))
		label(opt_layer, Rect2(378, y + 7, 400, 26), META.quest_text(q), 18, Color("8a8296") if q.got else Color.WHITE, true, HORIZONTAL_ALIGNMENT_LEFT)
		panel(opt_layer, Rect2(378, y + 39, 300, 12), sb(Color(0, 0, 0, 0.5), NO_COLOR, 0, 6))
		var frac := clampf(float(q.n) / float(def.goal), 0.0, 1.0)
		if frac > 0.0:
			panel(opt_layer, Rect2(378, y + 39, maxf(12.0, 300.0 * frac), 12), sb(GREEN if done else COIN, NO_COLOR, 0, 6))
		label(opt_layer, Rect2(688, y + 32, 80, 26), "%d／%d" % [mini(int(q.n), int(def.goal)), def.goal], 15, CREAM, true, HORIZONTAL_ALIGNMENT_LEFT)
		label(opt_layer, Rect2(378, y + 55, 400, 24), "獎勵：" + reward_text(def), 14, MONEY, false, HORIZONTAL_ALIGNMENT_LEFT)
		if q.got:
			label(opt_layer, Rect2(790, y + 20, 116, 46), "已領", 17, Color("8a8296"), true)
		elif done:
			style_button(mk_button(opt_layer, Rect2(790, y + 20, 116, 46), "領取", 20, claim_quest.bind(i)), Color("9be38a"))
		elif not prof.quests.rerolled:
			style_button(mk_button(opt_layer, Rect2(800, y + 24, 96, 38), "換一個", 15, reroll_quest.bind(i)), Color("c9c2dd"))
	var got_first: bool = prof.first_win == META.today()
	label(opt_layer, Rect2(330, 508, 620, 24), "今日首勝加碼 +%d 金幣%s" % [META.FIRST_WIN_BONUS, "（已領）" if got_first else "：今天第一場勝利多拿"], 14,
		Color("8a8296") if got_first else MONEY, true)
	style_button(mk_button(opt_layer, Rect2(540, 546, 200, 52), "關閉", 21, close_quests), Color("c9c2dd"))


func close_quests() -> void:
	quests_open = false
	quest_msg = ""
	opt_layer.visible = false
	refresh_screen.call_deferred()


func claim_quest(i: int) -> void:
	if i < 0 or i >= prof.quests.list.size():
		return
	var q: Dictionary = prof.quests.list[i]
	var def: Dictionary = META.QUESTS[q.id]
	if q.got or int(q.n) < int(def.goal):
		return
	q.got = true
	prof.stats.quests_done = int(prof.stats.quests_done) + 1
	season_gain(META.SEASON_PTS.quest)
	give_reward(def)
	check_achs()
	snd("coins_many", 0.8)
	if quests_open:
		quest_msg = "領到了：%s" % reward_text(def)
		show_quests.call_deferred()
	else:
		menu_note = "任務獎勵：%s" % reward_text(def)
	refresh_screen.call_deferred()


func reroll_quest(i: int) -> void:
	if prof.quests.rerolled or i < 0 or i >= prof.quests.list.size():
		return
	var taken: Array = []
	for q in prof.quests.list:
		taken.append(q.id)
	prof.quests.list[i] = META.roll_quest(taken)
	prof.quests.rerolled = true
	save_profile()
	if quests_open:
		quest_msg = ""
		show_quests.call_deferred()
	refresh_screen.call_deferred()


## 每日簽到的彈出視窗（七天一輪）。
func show_login() -> void:
	if not login_pending():
		return
	quests_open = false
	clear_keep_bg(opt_layer)
	window_sound()
	opt_layer.visible = true
	panel(opt_layer, Rect2(190, 150, 900, 420), sb(Color("241a3d"), GOLD, 3, 20, Color(0, 0, 0, 0.6), 16))
	label(opt_layer, Rect2(190, 166, 900, 46), "每日簽到", 32, PICK, true)
	label(opt_layer, Rect2(190, 212, 900, 26), "每天來夜市逛一下就有獎勵，七天一輪；漏掉一天也不會歸零。", 15, Color("d8cfee"))
	var day_i: int = int(prof.login.n) % META.LOGIN_REWARDS.size()
	for i in META.LOGIN_REWARDS.size():
		var r: Dictionary = META.LOGIN_REWARDS[i]
		var x := 214.0 + i * 122.0
		var today: bool = i == day_i
		var past: bool = i < day_i
		var ink := INK if today else (Color("8a8296") if past else CREAM)
		panel(opt_layer, Rect2(x, 256, 112, 176), sb(COIN if today else Color(1, 1, 1, 0.05 if past else 0.1), GOLD if today else Color(GOLD, 0.3), 3 if today else 2, 14,
			Color(1.0, 0.85, 0.3, 0.7) if today else NO_COLOR, 14 if today else 0))
		label(opt_layer, Rect2(x, 264, 112, 24), "第 %d 天" % (i + 1), 15, ink, true)
		badge(opt_layer, Vector2(x + 56, 320), 22, "金", MONEY if not past else Color("6a6478"), INK, 20)
		label(opt_layer, Rect2(x, 350, 112, 26), "%d 金幣" % r.coins, 16, ink, true)
		if int(r.get("crumbs", 0)) > 0:
			label(opt_layer, Rect2(x, 376, 112, 22), "＋%d 屑屑" % r.crumbs, 13, ink, true)
		if past:
			label(opt_layer, Rect2(x, 402, 112, 22), "已領", 13, Color("8a8296"), true)
	mk_button(opt_layer, Rect2(500, 470, 280, 62), "領取今天的獎勵", 22, claim_login)


func claim_login() -> void:
	if not login_pending():
		opt_layer.visible = false
		return
	var r: Dictionary = META.LOGIN_REWARDS[int(prof.login.n) % META.LOGIN_REWARDS.size()]
	prof.login = {day = META.today(), n = int(prof.login.n) + 1}
	prof.stats.logins = int(prof.stats.logins) + 1
	give_reward(r)
	check_achs()
	snd("coins_many")
	opt_layer.visible = false
	menu_note = "簽到獎勵：%s" % reward_text(r)
	refresh_screen.call_deferred()


## 所有可以收藏的卡，收了百分之幾。
func collection_pct() -> int:
	var all: Array = DB.pool()
	if all.is_empty():
		return 0
	var have: int = all.filter(func(id: String) -> bool: return owned(id) > 0).size()
	return int(floor(have * 100.0 / all.size()))


func hero_lv(hid: String) -> Dictionary:
	return META.hero_level(int(prof.hero_xp.get(hid, 0)))


## 成就用的統計數字。
func stat_value(stat: String) -> int:
	match stat:
		"heroes_won":
			var n := 0
			for hid in DB.HEROES:
				if int(prof.hero_wins.get(hid, 0)) > 0:
					n += 1
			return n
		"col_pct":
			return collection_pct()
		"fancy_n":
			return prof.fancy.heroes.size() + prof.fancy.cards.size()
		"tales":
			var t := 0
			for hid in STORY.TALES:
				if tale_done(str(hid)) >= STORY.stages(str(hid)).size():
					t += 1
			return t
		"spice":
			return spice_done()
		"max_hero_lv":
			var best := 1
			for hid in DB.HEROES:
				best = maxi(best, hero_lv(hid).lv)
			return best
	return int(prof.stats.get(stat, 0))


## 看看有沒有新達成的成就（獎勵要到「夜市紀錄」領）。回傳這次新達成的名稱。
func check_achs(silent: bool = false) -> Array:
	var fresh: Array = []
	for a in META.ACHS:
		if prof.ach.has(a.id) or ach_seen.has(a.id):
			continue
		if stat_value(a.stat) >= int(a.goal):
			ach_seen[a.id] = true
			fresh.append(a.name)
	if not silent and not fresh.is_empty() and meta_on:
		ach_note = "成就達成：%s（到「夜市紀錄」領獎）" % ("、".join(fresh) if fresh.size() <= 3 else "%s 等 %d 個" % ["、".join(fresh.slice(0, 3)), fresh.size()])
		snd("quest_done")
	return fresh


## 達成了還沒領獎的成就有幾個。
func ach_ready() -> int:
	var n := 0
	for a in META.ACHS:
		if not prof.ach.has(a.id) and stat_value(a.stat) >= int(a.goal):
			n += 1
	return n


func claim_ach(id: String) -> void:
	for a in META.ACHS:
		if a.id == id and not prof.ach.has(id) and stat_value(a.stat) >= int(a.goal):
			prof.ach[id] = true
			give_reward(a)
			snd("coins_many", 0.8)
			check_achs(true)
			break
	refresh_screen.call_deferred()


func _rec_turn(d: int) -> void:
	ui_snd("ui_tab")
	rec_page += d
	refresh_screen.call_deferred()


## 一條進度條。
func bar(parent: Node, rect: Rect2, frac: float, color: Color) -> void:
	panel(parent, rect, sb(Color(0, 0, 0, 0.5), NO_COLOR, 0, int(rect.size.y / 2)))
	frac = clampf(frac, 0.0, 1.0)
	if frac > 0.0:
		panel(parent, Rect2(rect.position, Vector2(maxf(rect.size.y, rect.size.x * frac), rect.size.y)), sb(color, NO_COLOR, 0, int(rect.size.y / 2)))


## 夜市紀錄：戰績、每位攤販的熟練度、成就。
func _set_rec_tab(tab: String) -> void:
	ui_snd("ui_tab")
	rec_tab = tab
	rec_page = 0
	render_records.call_deferred()


func render_records() -> void:
	screen_begin("records", "夜市紀錄", render_menu)
	crumb_chip(start_layer, Vector2(908, 18))
	var st: Dictionary = prof.stats
	var lp := plain(start_layer, Rect2(40, 84, 400, 616))
	panel(lp, Rect2(0, 0, 400, 616), sb(Color(0, 0, 0, 0.4), Color(GOLD, 0.45), 2, 16))
	label(lp, Rect2(0, 10, 400, 26), "戰績" + (("　稱號：" + str(META.title(my_title()).name)) if my_title() != "" else ""), 17, CREAM, true)
	var games: int = int(st.games)
	var rows: Array = [
		["對戰場數", str(games)], ["勝場", str(int(st.wins))],
		["勝率", ("%d%%" % roundi(int(st.wins) * 100.0 / games)) if games > 0 else "－"], ["目前連勝", "%d 場" % int(prof.streak)],
		["最佳連勝", "%d 場" % int(st.best_streak)], ["開過的卡包", "%d 包" % int(st.packs)],
		["卡片收藏", "%d%%" % collection_pct()], ["累積簽到", "%d 天" % int(st.logins)],
	]
	for i in rows.size():
		var cx := 20.0 + (i % 2) * 186.0
		var cy := 42.0 + floorf(i / 2.0) * 46.0
		label(lp, Rect2(cx, cy, 90, 40), rows[i][0], 13, Color("d8cfee"), false, HORIZONTAL_ALIGNMENT_LEFT)
		label(lp, Rect2(cx + 84, cy, 90, 40), rows[i][1], 19, Color.WHITE, true, HORIZONTAL_ALIGNMENT_RIGHT)
	label(lp, Rect2(0, 232, 400, 26), "攤販熟練度（點一位看每一級的獎勵）", 14, CREAM, true)
	var hi := 0
	for hid in DB.HEROES:
		var h: Dictionary = DB.HEROES[hid]
		var y := 264.0 + hi * 57.0
		var lv: Dictionary = hero_lv(hid)
		panel(lp, Rect2(18, y, 48, 48), sb(Color(DB.CLS_COLOR[hid]), INK, 3, 10))
		art_node(lp, Rect2(21, y + 3, 42, 42), "hero_" + hid, h.art, 26, META.HERO_AMBIENT[hid] if hero_fancy(hid) else "")
		label(lp, Rect2(76, y, 130, 24), h.name, 16, Color.WHITE, true, HORIZONTAL_ALIGNMENT_LEFT)
		label(lp, Rect2(196, y, 186, 24), "%s　%s" % [META.level_text(lv), META.HERO_TITLES[lv.lv]], 13, PICK, true, HORIZONTAL_ALIGNMENT_RIGHT)
		bar(lp, Rect2(76, y + 28, 220, 10), float(lv.cur) / float(lv.need), COIN)
		label(lp, Rect2(300, y + 21, 82, 24), "%d/%d" % [lv.cur, lv.need], 12, CREAM, false, HORIZONTAL_ALIGNMENT_RIGHT)
		if look_new(hid):
			badge(lp, Vector2(64, y + 2), 8, "!", HP_C, Color.WHITE, 12)
		var hit := plain(lp, Rect2(12, y - 3, 376, 54), Control.MOUSE_FILTER_STOP)
		hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		hit.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				open_looks.call_deferred(hid, "records"))
		hi += 1
	# 右：成就（可以領的排最前面，領過的排最後）
	var rp := plain(start_layer, Rect2(460, 84, 780, 616))
	panel(rp, Rect2(0, 0, 780, 616), sb(Color(0, 0, 0, 0.4), Color(GOLD, 0.45), 2, 16))
	var tabs := [["ach", "成就　%d／%d" % [prof.ach.size(), META.ACHS.size()], ach_ready()], ["collect", "收藏家", col_ready()], ["titles", "稱號", 0]]
	for i in tabs.size():
		var tb := mk_button(rp, Rect2(12.0 + i * 254.0, 6, 248, 36), tabs[i][1], 16, _set_rec_tab.bind(tabs[i][0]))
		style_button(tb, COIN if rec_tab == tabs[i][0] else Color("8f88a8"))
		if int(tabs[i][2]) > 0:
			badge(rp, Vector2(12.0 + i * 254.0 + 240, 8), 11, str(tabs[i][2]), HP_C, Color.WHITE, 13)
	if rec_note != "":
		toast(rec_note)
		rec_note = ""
	if rec_tab == "collect":
		render_collect(rp)
		return
	if rec_tab == "titles":
		render_titles(rp)
		return
	var list: Array = META.ACHS.duplicate()
	var rank := func(a: Dictionary) -> int:
		if prof.ach.has(a.id):
			return 2
		return 0 if stat_value(a.stat) >= int(a.goal) else 1
	var order: Array = []
	for want in 3:
		for a in list:
			if rank.call(a) == want:
				order.append(a)
	var per := 10
	var pages := maxi(1, ceili(order.size() / float(per)))
	rec_page = clampi(rec_page, 0, pages - 1)
	for i in range(rec_page * per, mini(order.size(), (rec_page + 1) * per)):
		var a: Dictionary = order[i]
		var j := i - rec_page * per
		var x := 12.0 + (j % 2) * 380.0
		var y := 48.0 + floorf(j / 2.0) * 103.0
		var val: int = stat_value(a.stat)
		var got: bool = prof.ach.has(a.id)
		var ok: bool = val >= int(a.goal)
		panel(rp, Rect2(x, y, 374, 96), sb(Color(1, 1, 1, 0.16 if (ok and not got) else 0.07), Color(GOLD, 0.5) if (ok and not got) else NO_COLOR, 2 if (ok and not got) else 0, 12))
		label(rp, Rect2(x + 14, y + 6, 250, 26), a.name, 17, Color("8a8296") if got else (PICK if ok else Color.WHITE), true, HORIZONTAL_ALIGNMENT_LEFT)
		label(rp, Rect2(x + 14, y + 32, 270, 22), a.text, 13, Color("d8cfee"), false, HORIZONTAL_ALIGNMENT_LEFT)
		bar(rp, Rect2(x + 14, y + 60, 180, 10), float(val) / float(a.goal), GREEN if ok else COIN)
		label(rp, Rect2(x + 200, y + 53, 70, 24), "%d/%d" % [mini(val, int(a.goal)), a.goal], 12, CREAM, false, HORIZONTAL_ALIGNMENT_LEFT)
		label(rp, Rect2(x + 14, y + 72, 250, 20), reward_text(a), 12, MONEY, false, HORIZONTAL_ALIGNMENT_LEFT)
		if got:
			label(rp, Rect2(x + 290, y + 30, 70, 36), "已領", 15, Color("8a8296"), true)
		elif ok:
			style_button(mk_button(rp, Rect2(x + 284, y + 28, 78, 42), "領取", 17, claim_ach.bind(a.id)), Color("9be38a"))
	rec_pager(rp, pages)


## 一局結束時的長期進度：連勝加成、每日首勝、任務、攤販熟練度、紀錄。base 是這一局本來的獎金；回傳額外多給的金幣。
func meta_settle(base: int) -> int:
	result_lines.clear()
	xp_gain = {}
	nudge_up = false
	if not meta_on or G.is_empty():
		return 0
	var extra := 0
	var solo := net_mode == ""
	var won: bool = G.over == "win"
	var tale: bool = solo and str(G.get("mode", "")) == "story"   # 故事用準備好的牌組：不算連勝，也不算打贏困難
	var li := game_level()
	var hid: String = str(P(0).hero_id)
	var st: Dictionary = prof.stats
	var today: String = META.today()
	var had := {}   # 打之前就有的稱號
	for id in META.title_ids():
		if title_have(META.title(id)):
			had[id] = true
	var done_before: Array = []
	for q in prof.quests.list:
		done_before.append(int(q.n) >= int(META.QUESTS[q.id].goal))
	st.games = int(st.games) + 1
	prof.hero_games[hid] = int(prof.hero_games.get(hid, 0)) + 1
	if not solo:
		st.online_games = int(st.online_games) + 1
	if won:
		st.wins = int(st.wins) + 1
		prof.hero_wins[hid] = int(prof.hero_wins.get(hid, 0)) + 1
		if solo and not tale:
			if li >= LV_HARD:
				st.hard_wins = int(st.hard_wins) + 1
			if li >= LV_BOSS:
				st.boss_wins = int(st.boss_wins) + 1
			var k := mini(int(prof.streak), META.STREAK_MAX)
			prof.streak = int(prof.streak) + 1
			st.best_streak = maxi(int(st.best_streak), int(prof.streak))
			if k > 0 and not str(G.get("mode", "")) in ["cut", "wheel"]:   # 黑白切、車輪戰的獎金另外算，不吃連勝加成
				var bonus := roundi(base * META.STREAK_STEP * k)
				extra += bonus
				result_lines.append(["連勝 %d 場，獎金加 %d 成　+%d 金幣" % [int(prof.streak), k, bonus], MONEY])
			# 簡單已經連贏好幾場、普通還沒贏過：提醒可以往上打了（結束畫面多一顆「改打普通」）
			if li == 0 and str(G.get("mode", "")) == "" and int(prof.streak) >= EASY_NUDGE and int(prof.solo_wins[1]) == 0:
				nudge_up = true
				result_lines.append(["簡單已經 %d 連勝，可以試試「普通」了：打贏的獎金 %d → %d" % [int(prof.streak), int(LEVELS[0].win), int(LEVELS[1].win)], GREEN])
		if prof.first_win != today:
			prof.first_win = today
			extra += META.FIRST_WIN_BONUS
			result_lines.append(["今日首勝　+%d 金幣" % META.FIRST_WIN_BONUS, MONEY])
		if solo and str(G.get("mode", "")) == "special":
			st.special_wins = int(st.special_wins) + 1
			if prof.special_day != today:
				prof.special_day = today
				extra += int(META.SPECIAL_BONUS.coins)
				prof.crumbs = int(prof.crumbs) + int(META.SPECIAL_BONUS.crumbs)
				result_lines.append(["今日特別場首勝　+%d 金幣＋%d 屑屑" % [META.SPECIAL_BONUS.coins, META.SPECIAL_BONUS.crumbs], MONEY])
	elif G.over == "lose":
		st.losses = int(st.losses) + 1
		if solo and not tale:
			if int(prof.streak) >= 2:
				result_lines.append(["%d 連勝中斷了…" % int(prof.streak), Color("c9c2dd")])
			prof.streak = 0
	settling = true
	meta_event("game")
	if won:
		meta_event("win")
		if solo and not tale and li >= LV_HARD:
			meta_event("win_hard")
		if solo and str(G.get("mode", "")) == "special":
			meta_event("win_special")
	settling = false
	var q_done := 0
	for i in prof.quests.list.size():
		var q: Dictionary = prof.quests.list[i]
		if not done_before[i] and int(q.n) >= int(META.QUESTS[q.id].goal):
			q_done += 1
	if q_done > 0:
		result_lines.append(["完成 %d 個每日任務（回主選單領獎）" % q_done, GREEN])
	var xp: int = (META.XP_WIN if won else (META.XP_DRAW if G.over == "draw" else META.XP_LOSE)) + (li * META.XP_PER_LEVEL if solo else META.XP_ONLINE)
	var before: Dictionary = hero_lv(hid)
	prof.hero_xp[hid] = int(prof.hero_xp.get(hid, 0)) + xp
	var after: Dictionary = hero_lv(hid)
	xp_gain = {hero = hid, xp = xp, before = before, after = after}
	var ups: int = int(after.lv) - int(before.lv)
	if ups > 0:
		extra += ups * META.LV_COINS
		prof.crumbs = int(prof.crumbs) + ups * META.LV_CRUMBS
		result_lines.append(["%s熟練度升到 %d 級「%s」　+%d 金幣＋%d 屑屑" % [DB.HEROES[hid].name, after.lv, META.HERO_TITLES[after.lv],
			ups * META.LV_COINS, ups * META.LV_CRUMBS], GREEN])
	var got: Array = look_unlock(hid, int(before.lv), int(after.lv))
	if not got.is_empty():
		result_lines.append(["解鎖外觀：%s" % "、".join(got), PICK])
	var stars: int = int(after.star) - int(prof.star_paid.get(hid, 0))
	if stars > 0:
		prof.star_paid[hid] = int(after.star)
		extra += stars * META.STAR_COINS
		prof.crumbs = int(prof.crumbs) + stars * META.STAR_CRUMBS
		result_lines.append(["%s升到 ★%d　+%d 金幣＋%d 屑屑" % [DB.HEROES[hid].name, after.star, stars * META.STAR_COINS, stars * META.STAR_CRUMBS], MONEY])
	var sp := season_points(won, hid, solo)
	var sgot := season_gain(sp)
	result_lines.append(["夜市季 +%d 分" % sp + ("" if sgot.is_empty() else "，升到 %d 級：%s" % [season_lv(), "、".join(sgot)]), PICK if not sgot.is_empty() else CREAM])
	var tnew: Array = META.title_ids().filter(func(id: String) -> bool: return not had.has(id) and title_have(META.title(id)))
	if not tnew.is_empty():
		result_lines.append(["新稱號：%s（到「夜市紀錄」掛上）" % "、".join(tnew.map(func(id: String) -> String: return str(META.title(id).name))), GREEN])
	var fresh := check_achs(true)
	if not fresh.is_empty():
		result_lines.append(["成就達成：%s（到「夜市紀錄」領獎）" % ("、".join(fresh) if fresh.size() <= 3 else "%s 等 %d 個" % ["、".join(fresh.slice(0, 3)), fresh.size()]), PICK])
	return extra


func show_game_over() -> void:
	if G.over != "draw":
		ai_say("win" if G.over == "lose" else "lose")
	await wait(0.9)
	var texts := {win = "你贏了！", lose = "你輸了…", draw = "平手"}
	var subs := {win = "對手的攤位被你掀了。", lose = "今天先收攤，明天再來。", draw = "兩邊同時倒下。"}
	if G.is_empty() or not texts.has(G.over):
		return
	clear_keep_bg(over_layer)
	music("")
	snd({win = "victory", lose = "defeat", draw = "draw_game"}[G.over])
	var won: bool = G.over == "win"
	var t := label(over_layer, Rect2(0, 60, W, 120), texts[G.over], 96, PICK if won else Color("c9c2dd"), true)
	t.add_theme_constant_override("outline_size", 20)
	t.add_theme_color_override("font_outline_color", Color("7a1d2a"))
	t.pivot_offset = Vector2(W / 2, 60)
	if speed > 0.0:
		t.scale = Vector2(2.2, 2.2)
		t.modulate.a = 0.0
		var tt := t.create_tween().set_parallel(true)
		tt.tween_property(t, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tt.tween_property(t, "modulate:a", 1.0, 0.15)
		if won:
			for i in 5:
				burst(Vector2(240.0 + i * 200.0, 150), [PICK, Color("ff7ab8"), Color("7bd0ff"), GREEN, COIN][i], 22, 420.0, 1.3, 8.0, 420.0, over_layer)
	label(over_layer, Rect2(0, 186, W, 34), "%s（共 %d 回合）" % [str(G.get("over_note", subs[G.over])), int((G.turn + 1) / 2.0)], 20, CREAM)
	for pi in 2:   # 兩邊的攤販：贏的笑、輸的哭
		var fb := plain(over_layer, Rect2(104 if pi == 0 else 1026, 250, 150, 150))
		panel(fb, Rect2(0, 0, 150, 150), sb(Color(DB.CLS_COLOR[P(pi).hero_id]), INK, 5, 26))
		var fimg := hero_img(pi) if P(pi).has("alias") or form_of(pi) != "" else "face/%s_%s" % [P(pi).hero_id, mood_now(pi)]
		art_node(fb, Rect2(11, 11, 128, 128), fimg, "", 60)
		draw_frame(fb, 150, int(cos_look(pi).get("frame", 0)), int(cos_look(pi).get("star", 0)))
		label(over_layer, Rect2(54 if pi == 0 else 976, 410, 250, 28), hero_name(pi), 18, CREAM, true)
	if tut_match:
		tut_match = false
		tut = {}
		tut_layer.visible = false
		result_lines.append(["練習賽打完了！想再看一次教學，按主畫面左下角的「教學」。", GREEN])
	# 獎勵明細
	var n_lines := result_lines.size()
	var has_xp: bool = not xp_gain.is_empty()
	var ph := 24.0 + (44.0 if result_note != "" else 0.0) + n_lines * 28.0 + (30.0 if result_note != "" else 0.0) + (66.0 if has_xp else 0.0)
	var py := 236.0
	panel(over_layer, Rect2(300, py, 680, ph), sb(Color(0, 0, 0, 0.45), Color(GOLD, 0.5), 2, 18))
	var y := py + 12.0
	if result_note != "":
		label(over_layer, Rect2(300, y, 680, 36), result_note, 25, MONEY, true)
		y += 44.0
	for ln in result_lines:
		label(over_layer, Rect2(300, y, 680, 26), ln[0], 17, ln[1], true)
		y += 28.0
	if result_note != "":
		label(over_layer, Rect2(300, y, 680, 26), "現在有 %s 金幣　%s 食物屑屑" % [money(prof.coins), money(int(prof.crumbs))], 15, CREAM)
		y += 30.0
	if has_xp:
		var a: Dictionary = xp_gain.after
		var b: Dictionary = xp_gain.before
		var hname: String = DB.HEROES[xp_gain.hero].name
		label(over_layer, Rect2(330, y, 400, 26), "%s　熟練度 %s　%s" % [hname, META.level_text(a), META.HERO_TITLES[a.lv]], 16, Color.WHITE, true, HORIZONTAL_ALIGNMENT_LEFT)
		label(over_layer, Rect2(730, y, 220, 26), "+%d 經驗" % xp_gain.xp, 16, GREEN, true, HORIZONTAL_ALIGNMENT_RIGHT)
		var same: bool = a.lv == b.lv and a.star == b.star
		var f1 := float(a.cur) / float(a.need)
		var f0 := float(b.cur) / float(b.need) if same else 0.0
		panel(over_layer, Rect2(330, y + 32, 620, 14), sb(Color(0, 0, 0, 0.5), NO_COLOR, 0, 7))
		var fill := panel(over_layer, Rect2(330, y + 32, maxf(14.0, 620.0 * f0), 14), sb(COIN, NO_COLOR, 0, 7))
		if not same:
			snd("level_up")
		if speed > 0.0 and f1 > f0:
			var ft := fill.create_tween()
			ft.tween_interval(0.5)
			ft.tween_property(fill, "size:x", maxf(14.0, 620.0 * f1), 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		else:
			fill.size.x = maxf(14.0, 620.0 * f1)
		y += 66.0
	var by := maxf(y + 34.0, 470.0)
	draw_tally(by + 84.0)
	if net_mode == "" and str(G.get("mode", "")) == "cut":
		mk_button(over_layer, Rect2(W / 2 - 250, by, 240, 64), "回到地圖" if prof.cut.on else "看黑白切成績", 24, back_to_cut)
		style_button(mk_button(over_layer, Rect2(W / 2 + 10, by, 240, 64), "回主選單", 24, show_start), Color("c9c2dd"))
	elif net_mode == "" and str(G.get("mode", "")) == "wheel":
		var wnext := "看車輪戰成績"
		if prof.wheel.on:
			wnext = "去補給站" if str(prof.wheel.phase) == "supply" else ("再打一次" if G.over == "draw" else "下一關")
		mk_button(over_layer, Rect2(W / 2 - 250, by, 240, 64), wnext, 24, back_to_wheel)
		style_button(mk_button(over_layer, Rect2(W / 2 + 10, by, 240, 64), "回主選單", 24, show_start), Color("c9c2dd"))
	elif net_mode == "" and str(G.get("mode", "")) == "story":
		var passed: bool = G.over == "win"
		mk_button(over_layer, Rect2(W / 2 - 250, by, 240, 64), "繼續故事" if passed else "再試一次", 24, tale_after if passed else tale_fight)
		style_button(mk_button(over_layer, Rect2(W / 2 + 10, by, 240, 64), "回到關卡", 24, tale_back), Color("c9c2dd"))
	elif net_mode == "" and nudge_up:
		style_button(mk_button(over_layer, Rect2(W / 2 - 370, by, 240, 64), "改打普通", 24, start_solo.bind(1, false)), Color(LEVELS[1].color))
		mk_button(over_layer, Rect2(W / 2 - 120, by, 240, 64), "再來一局", 24, start_solo.bind(-1, false))
		style_button(mk_button(over_layer, Rect2(W / 2 + 130, by, 240, 64), "回主選單", 24, show_start), Color("c9c2dd"))
	elif net_mode == "":
		mk_button(over_layer, Rect2(W / 2 - 250, by, 240, 64), "再來一局", 24, start_solo.bind(-1, str(G.get("mode", "")) == "special"))
		style_button(mk_button(over_layer, Rect2(W / 2 + 10, by, 240, 64), "回主選單", 24, show_start), Color("c9c2dd"))
	else:
		mk_button(over_layer, Rect2(W / 2 - 120, by, 240, 64), "回主選單", 24, show_start)
	over_layer.visible = true


## 結算畫面底下的這一局小統計，和打出最多傷害的手下（最佳員工）。
func draw_tally(y: float) -> void:
	if G.is_empty() or not G.has("tally") or y > 640.0:
		return
	var t: Dictionary = G.tally[0]
	var items := [["對攤販的傷害", int(t.get("face", 0))], ["消滅的手下", int(t.get("kills", 0))], ["打出的牌", int(t.get("cards", 0))], ["最大的一擊", int(t.get("big", 0))]]
	var best := ""
	var by: Dictionary = t.get("by", {})
	for id in by:
		if best == "" or int(by[id]) > int(by[best]):
			best = str(id)
	var total := items.size() * 150.0 + (270.0 if best != "" else 0.0)
	var x := (W - total) / 2
	for it in items:
		panel(over_layer, Rect2(x, y, 142, 60), sb(Color(0, 0, 0, 0.45), Color(GOLD, 0.35), 2, 12))
		label(over_layer, Rect2(x, y + 4, 142, 30), str(it[1]), 24, Color.WHITE, true)
		label(over_layer, Rect2(x, y + 34, 142, 20), it[0], 12, Color("d8cfee"))
		x += 150.0
	if best != "":
		panel(over_layer, Rect2(x, y, 262, 60), sb(Color(0, 0, 0, 0.45), Color(PICK, 0.6), 2, 12))
		art_node(over_layer, Rect2(x + 8, y + 6, 48, 48), best, DB.CARDS[best].art, 26)
		label(over_layer, Rect2(x + 62, y + 6, 196, 22), "最佳員工", 12, PICK, true, HORIZONTAL_ALIGNMENT_LEFT)
		label(over_layer, Rect2(x + 62, y + 26, 196, 26), "%s　%d 點傷害" % [DB.CARDS[best].name, int(by[best])], 15, Color.WHITE, true, HORIZONTAL_ALIGNMENT_LEFT)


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
	if k == "end":
		clock_idle[0] = 0
	else:
		clock_acted = true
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
		snd("end_turn")
		coach_done("end")
		do_action("end")


func _on_char_input(ev: InputEvent, uid: int) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		# toggle：按下的時候它已經是選取中的攻擊者（原地放開就取消選取）
		aim = {uid = uid, pos = mouse_pos, toggle = sel.get("type", "") == "minion" and sel.get("uid", 0) == uid}
		click_char.call_deferred(uid)
		if touch_mode:
			hold_start(uid)


func _on_power_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		aim = {uid = -1, pos = mouse_pos, toggle = sel.get("type", "") == "power"}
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
	if not touch_mode:
		snd("card_hover", 0.6)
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
	if t == null or t.is_hero:
		return ""
	var notes: Array = []
	if is_frozen(t):
		notes.append("凍結中：輪到它時不能攻擊")
	if t.get("stealth", false):
		notes.append("躲在攤子下：攻擊後才現身")
	if t.get("reborn_used", false):
		notes.append("九條命已經用掉")
	return "・".join(notes)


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
			if hidden(t) and t.owner == 1:
				hint("它躲在攤子底下，打不到也指定不到！")
				return
			if sel.type == "minion" and t.owner == 1:
				hint("必須先攻擊有「擋路」的手下！")
				return
		elif sel.type == "card" and not t.is_hero:
			exec_sel(null)
			return
	if not t.is_hero and t.owner == 0:
		if sel.get("type", "") == "minion" and sel.uid == uid:
			return   # 已經選著它：按住可以直接拖去攻擊，原地放開才取消（見 aim_release）
		elif can_attack(t):
			sel = {type = "minion", uid = uid, targets = uids(attack_targets(0))}
			snd("card_pick")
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
	snd("card_pick")
	render()


## 放開滑鼠：如果是按住手下（或攤販能力）拖到目標上，就直接出手；拖到空的地方就取消。
func aim_release(a: Dictionary) -> void:
	if not idle() or sel.get("targets") == null:
		return
	var st: String = sel.get("type", "")
	if not ((st == "minion" and sel.uid == a.uid) or (st == "power" and a.uid == -1)):
		return
	if mouse_pos.distance_to(a.pos) > 24:
		var t_uid := char_under_mouse(sel.targets)
		if t_uid != 0:
			exec_sel(find_char(t_uid))
		else:
			cancel_sel()
	elif a.get("toggle", false):
		cancel_sel()


func click_power() -> void:
	if not idle():
		return
	var p := P(0)
	var pw: Dictionary = power_of(p.pi)
	if p.power_used:
		hint("這回合已經用過英雄能力了")
		return
	if is_frozen(p.hero):
		hint("被凍結了，這回合不能用攤販能力")
		return
	if power_block() != "":
		hint(power_block())
		return
	if p.coins < pw.cost:
		hint("銅板不夠！")
		return
	if pw.has("target"):
		if sel.get("type", "") == "power":
			return   # 已經選著：按住拖到目標上放開，或原地放開取消（見 aim_release）
		var pts := uids(valid_targets(0, pw.target))
		if pts.is_empty():
			hint("沒有可以指定的目標")
			return
		sel = {type = "power", uid = 0, targets = pts}
		snd("card_pick")
		render()
		return
	if power_full(pw, p):
		hint(dud_reason(int(p.pi), pw.eff, false))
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
			hint("選擇【登場】的目標", false)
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
		if not aim.is_empty():
			var a := aim
			aim = {}
			aim_release(a)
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


# ============================================================ 新手教學
# 兩段：①「夜市導覽」把真的畫面一個一個叫出來，框住要看的地方、旁邊放說明（看得到、點不到）；
#       ② 導覽最後接一場「練習賽」，開打前先把擂台上的東西框一遍，之後靠 coach() 的新手提示帶著做。
# 第一次玩會自動開始；之後按主畫面左下角的「教學」可以再看。

func tut_pending() -> bool:
	return tut_auto and tut.is_empty() and not prof.tutor and int(prof.stats.games) == 0


func tut_start() -> void:
	if not G.is_empty():
		return
	prof.guides = {}   # 重看教學：各個畫面自己的說明也重新出現一次
	tut = {steps = TUT_TOUR, i = 0, kind = "tour", scr = ""}
	tut_show()


## 這個畫面自己的說明該不該跳出來：第一次玩才會自動教（帶測試參數啟動時不要）、還沒看過、現在沒有別的教學在跑。
func page_due(name: String) -> bool:
	return tut_auto and tut.is_empty() and TUT_PAGES.has(name) and not prof.guides.has(name) and G.is_empty()


## 第一次進這個畫面：把它自己的說明框出來（畫面畫完之後呼叫）。
func page_guide(name: String) -> void:
	if not page_due(name):
		return
	tut = {steps = TUT_PAGES[name], i = 0, kind = "page", scr = name}
	tut_show.call_deferred()


## 畫出目前這一步：導覽的畫面換了就先把那個畫面畫出來，再蓋上暗幕、亮框和說明。
func tut_show() -> void:
	if tut.is_empty():
		return
	var st: Array = tut.steps[int(tut.i)]
	if str(tut.kind) == "tour" and str(st[0]) != str(tut.scr):
		tut.scr = str(st[0])
		match str(st[0]):
			"prep":
				render_prep()
			"editor":
				open_editor(my_hero)
			"shop":
				render_shop()
			"solo":
				render_solo()
			_:
				render_menu()
	hide_preview()
	clear(tut_layer)
	tut_layer.visible = true
	var dim := sb(Color(0.03, 0.02, 0.08, 0.76))
	var hole = st[1]
	if hole is Rect2:
		var r: Rect2 = hole
		panel(tut_layer, Rect2(0, 0, W, r.position.y), dim)
		panel(tut_layer, Rect2(0, r.end.y, W, H - r.end.y), dim)
		panel(tut_layer, Rect2(0, r.position.y, r.position.x, r.size.y), dim)
		panel(tut_layer, Rect2(r.end.x, r.position.y, W - r.end.x, r.size.y), dim)
		var ring := sb(NO_COLOR, PICK, 4, 14, Color(1.0, 0.85, 0.3, 0.75), 14)
		ring.draw_center = false
		var rp := panel(tut_layer, r, ring)
		if speed > 0.0:
			var rt := rp.create_tween().set_loops()
			rt.tween_property(rp, "modulate:a", 0.5, 0.6).set_trans(Tween.TRANS_SINE)
			rt.tween_property(rp, "modulate:a", 1.0, 0.6).set_trans(Tween.TRANS_SINE)
	else:
		panel(tut_layer, Rect2(0, 0, W, H), dim)
	# 說明框：先算要多高，再找亮框旁邊放得下的位置
	var text: String = str(st[3]).replace("{N}", str(DB.DECK_SIZE)).replace("{COST}", str(PACK_COST)).replace("{SIZE}", str(PACK_SIZE))
	var box := Rect2()
	for w in [500.0, 312.0, 0.0]:   # 先試寬的；旁邊放不下就改窄的；還是不行才壓在亮框上
		var try_w: float = w if w > 0.0 else 500.0
		box = tut_box_rect(hole, Vector2(try_w, tut_text_h(text, try_w) + 146.0), w == 0.0)
		if box.size.x > 0.0:
			break
	tut.box = box
	var bw := box.size.x
	var bh := box.size.y
	var th := bh - 146.0
	var b := plain(tut_layer, box)
	panel(b, Rect2(0, 0, bw, bh), sb(Color("241a3d"), GOLD, 3, 18, Color(0, 0, 0, 0.65), 16))
	var last: bool = int(tut.i) == tut.steps.size() - 1
	var battle: bool = str(tut.kind) == "battle"
	var page: bool = str(tut.kind) == "page"
	var head := "練習賽" if battle else (str(TUT_SCREEN.get(str(tut.scr), "")) + "說明" if page else "夜市導覽")
	label(b, Rect2(24, 12, bw - 48, 22), "%s　%d／%d" % [head, int(tut.i) + 1, tut.steps.size()], 13, Color("d8cfee"), true, HORIZONTAL_ALIGNMENT_LEFT)
	if not battle and not page and TUT_SCREEN.has(str(st[0])):
		label(b, Rect2(24, 12, bw - 48, 22), TUT_SCREEN[str(st[0])], 13, GREEN, true, HORIZONTAL_ALIGNMENT_RIGHT)
	label(b, Rect2(24, 36, bw - 48, 36), str(st[2]), 24, PICK, true, HORIZONTAL_ALIGNMENT_LEFT)
	wrap_label(b, Rect2(24, 74, bw - 48, th), text, 17, CREAM, HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_TOP)
	var by := bh - 62.0
	# 左：跳過；右：上一步、下一步
	var skip_text := "跳過教學"
	var next_text := "下一步"
	var next_cb: Callable = tut_next
	if last and battle:
		skip_text = ""
		next_text = "開始練習！"
	elif page:
		skip_text = "" if last else "跳過說明"
		next_text = "知道了" if last else "下一步"
	elif last:
		skip_text = "先不用"
		next_text = "打一場練習賽"
		next_cb = tut_practice
	var slim := bw < 400.0   # 窄的說明框：三個鈕都縮小一點才排得下
	if skip_text != "":
		style_button(mk_button(b, Rect2(18, by, 70.0 if slim else 116.0, 50), "跳過" if slim and not last else skip_text, 16, tut_skip), Color("c9c2dd"))
	var nw := 190.0 if last else (104.0 if slim else 136.0)
	style_button(mk_button(b, Rect2(bw - 18 - nw, by, nw, 50), next_text, 20, next_cb), Color("9be38a") if last else COIN)
	if int(tut.i) > 0:
		var pw := 86.0 if slim else 112.0
		style_button(mk_button(b, Rect2(bw - 18 - nw - pw - 8, by, pw, 50), "上一步", 17, tut_prev), Color("c9c2dd"))


## 說明文字在這個寬度的框裡要多高（中文一個字算一格，每行少算一個字當餘裕）。
func tut_text_h(text: String, bw: float) -> float:
	var per := maxi(4, floori((bw - 48.0) / 17.0) - 1)
	var lines := 0
	for par in text.split("\n"):
		lines += maxi(1, ceili(par.length() / float(per)))
	return lines * 26.0


## 說明框放哪裡：亮框的下面、上面、右邊、左邊，哪邊放得下就放哪邊。
## 都放不下時：force 是 false 就回傳空的（讓外面換窄一點的框再試），true 就壓在亮框裡靠下的地方。
func tut_box_rect(hole, bs: Vector2, force: bool = true) -> Rect2:
	if not (hole is Rect2):
		return Rect2((Vector2(W, H) - bs) / 2, bs)
	var r: Rect2 = hole
	var m := 14.0
	var cx := clampf(r.get_center().x - bs.x / 2, m, W - bs.x - m)
	var cy := clampf(r.get_center().y - bs.y / 2, m, H - bs.y - m)
	if r.end.y + m + bs.y <= H - m:
		return Rect2(Vector2(cx, r.end.y + m), bs)
	if r.position.y - m - bs.y >= m:
		return Rect2(Vector2(cx, r.position.y - m - bs.y), bs)
	if r.end.x + m + bs.x <= W - m:
		return Rect2(Vector2(r.end.x + m, cy), bs)
	if r.position.x - m - bs.x >= m:
		return Rect2(Vector2(r.position.x - m - bs.x, cy), bs)
	if not force:
		return Rect2()
	return Rect2(Vector2(cx, clampf(r.end.y - bs.y - 20, m, H - bs.y - m)), bs)


func tut_next() -> void:
	if tut.is_empty():
		return
	if int(tut.i) >= tut.steps.size() - 1:
		tut_close()
		return
	tut.i = int(tut.i) + 1
	tut_show.call_deferred()


func tut_prev() -> void:
	if tut.is_empty() or int(tut.i) <= 0:
		return
	tut.i = int(tut.i) - 1
	tut_show.call_deferred()


## 跳過：導覽中就回主畫面；練習賽裡只是收起說明，繼續打。
func tut_skip() -> void:
	var tour: bool = not tut.is_empty() and str(tut.kind) == "tour"
	if tour:
		for k in TUT_PAGES:   # 連導覽都不想看：各個畫面的說明也不要跳出來（按「教學」可以再看）
			prof.guides[str(k)] = true
		prof.tutor = false   # 讓 tut_close 存檔
	tut_close()
	if tour:
		render_menu.call_deferred()


## 收起教學（看完或跳過都算看過，之後不再自動跳出來）。
func tut_close() -> void:
	var page := ""
	if not tut.is_empty() and str(tut.kind) == "page":
		page = str(tut.scr)
	tut = {}
	clear(tut_layer)
	tut_layer.visible = false
	if page != "" and not prof.guides.has(page):
		prof.guides[page] = true
		prof.tutor = false   # 下面一起存檔
	if not prof.tutor:
		prof.tutor = true
		save_profile()


## 導覽的最後一步：打一場練習賽。對手是簡單的電腦，玩家先手，新手提示重新出現一輪。
func tut_practice() -> void:
	tut_close()
	prof.tips = {}
	save_profile()
	leave_room()
	var deck: Array = prof.decks[my_hero] if deck_ready(my_hero) else DB.starter_of(my_hero)
	var foe: String = other_heroes(my_hero).pick_random()
	new_game(my_hero, foe, deck, ai_deck(foe, deck, 0), 0, 0, 0, {first = 0, tutor = true})


## 練習賽開打後：把擂台上的東西一樣一樣框出來。
func tut_battle() -> void:
	if G.is_empty() or G.over != "" or not tut_match:
		return
	tut = {steps = TUT_BATTLE, i = 0, kind = "battle", scr = ""}
	tut_show()


# ============================================================ 開發用：自動對戰與截圖
# 例：godot --path . -- --sim=30          （跑 30 場電腦互打，檢查規則有沒有出錯）
#     godot --path . -- --shots=C:/tmp    （存幾張畫面截圖）

func dev_mode() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tweak="):
			dev_tweak(a.get_slice("=", 1))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sim="):
			await dev_sim(int(a.get_slice("=", 1)))
			get_tree().quit()
			return
		if a.begins_with("--shots="):
			await dev_shots(a.get_slice("=", 1))
			get_tree().quit()
			return
		if a.begins_with("--shotsnew="):   # 只截新系統的那幾十張（卡包、任務、演出、新模式）
			sim = true
			await dev_shots_new(a.get_slice("=", 1))
			get_tree().quit()
			return
		if a.begins_with("--shotstut="):   # 只截新手教學和編牌組的清單
			sim = true
			await frames(3)
			await dev_shots_tut(a.get_slice("=", 1))
			get_tree().quit()
			return
		if a.begins_with("--shotswheel="):   # 車輪戰逛夜市的動畫：一般攤販、強力攤販、大魔王、補給站各截幾格
			await dev_shots_wheel(a.get_slice("=", 1))
			get_tree().quit()
			return
		if a.begins_with("--shotsacts="):   # 頂級憨包的登場動畫，每一段各截六格
			sim = true
			await frames(3)
			await dev_shots_acts(a.get_slice("=", 1))
			return
		if a.begins_with("--shotstops="):   # 頂級憨包的卡面（看專屬背景）
			sim = true
			await frames(3)
			await dev_shots_tops(a.get_slice("=", 1))
			return
		if a.begins_with("--shotscards="):   # 只截自訂卡在遊戲裡的樣子
			sim = true
			await frames(3)
			await dev_shots_cards(a.get_slice("=", 1))
			get_tree().quit()
			return
		if a.begins_with("--simlv="):
			var parts: PackedStringArray = a.get_slice("=", 1).split(":")   # 場數[:難度[:牌組種類]]
			await dev_simlv(int(parts[0]), int(parts[1]) if parts.size() > 1 else -1, int(parts[2]) if parts.size() > 2 else -1)
			get_tree().quit()
			return
		if a.begins_with("--simstory="):   # 每一關幾場[:玩家那邊的腦袋[:只量哪位攤販[:只量第幾關]]]
			var yp: PackedStringArray = a.get_slice("=", 1).split(":")
			await dev_simstory(int(yp[0]), int(yp[1]) if yp.size() > 1 else 1, yp[2] if yp.size() > 2 else "", int(yp[3]) if yp.size() > 3 else 0)
			get_tree().quit()
			return
		if a.begins_with("--simcut="):   # 趟數[:玩家那邊的腦袋[:辣度]]
			var cp: PackedStringArray = a.get_slice("=", 1).split(":")
			await dev_simcut(int(cp[0]), int(cp[1]) if cp.size() > 1 else 2, int(cp[2]) if cp.size() > 2 else 0)
			get_tree().quit()
			return
		if a.begins_with("--simroute="):   # 每條路線幾場[:電腦的難度[:玩家的牌組 s｜m｜f]]：量電腦帶每條牌組路線時玩家的勝率
			var rp: PackedStringArray = a.get_slice("=", 1).split(":")
			await dev_simroute(int(rp[0]), int(rp[1]) if rp.size() > 1 else 1, str(rp[2]) if rp.size() > 2 else "m")
			get_tree().quit()
			return
		if a.begins_with("--simwheel="):   # 趟數[:玩家那邊的腦袋[:最多打到第幾關[:玩家的牌組 s 基本｜m 換 8 張強卡｜f 完整]]]
			var wp: PackedStringArray = a.get_slice("=", 1).split(":")
			await dev_simwheel(int(wp[0]), int(wp[1]) if wp.size() > 1 else 2, int(wp[2]) if wp.size() > 2 else 30, str(wp[3]) if wp.size() > 3 else "m")
			get_tree().quit()
			return
		if a.begins_with("--simhero="):
			var hp: PackedStringArray = a.get_slice("=", 1).split(":")   # 每組對戰幾場[:腦袋[:牌組種類]]
			await dev_simhero(int(hp[0]), int(hp[1]) if hp.size() > 1 else 1, int(hp[2]) if hp.size() > 2 else -1,
				hp[3].split("+") if hp.size() > 3 else PackedStringArray())
			get_tree().quit()
			return
		if a.begins_with("--simcard="):   # 場數:一副牌放幾張:卡片代號（用 + 隔開；@系列代號 是整副都用那個系列的卡）
			var kp: PackedStringArray = a.get_slice("=", 1).split(":")
			await dev_simcard(int(kp[0]), int(kp[1]), kp[2].split("+"))
			get_tree().quit()
			return
		if a == "--uitest":
			if OS.get_cmdline_user_args().has("--only=modes"):   # 只跑新模式那一段（比較快）
				sim = true
				await frames(3)
				await dev_uitest_modes()
			elif OS.get_cmdline_user_args().has("--only=dice"):   # 只跑手氣那一段
				sim = true
				await frames(3)
				await dev_uitest_dice()
			elif OS.get_cmdline_user_args().has("--only=field"):   # 只跑領域那一段
				sim = true
				await frames(3)
				await dev_uitest_field()
			elif OS.get_cmdline_user_args().has("--only=toss"):   # 只跑捨棄手牌和燒牌庫
				sim = true
				await frames(3)
				await dev_uitest_toss()
			elif OS.get_cmdline_user_args().has("--only=ghost"):   # 只跑夜市怪談的機制：好兄弟、冥紙、深夜
				sim = true
				await frames(3)
				await dev_uitest_ghost()
			elif OS.get_cmdline_user_args().has("--only=shot"):   # 只跑效果演出的投擲物
				sim = true
				await frames(3)
				await dev_uitest_shot()
			elif OS.get_cmdline_user_args().has("--only=count"):   # 只跑本場紀錄（依照這場做過幾次的效果）
				sim = true
				await frames(3)
				await dev_uitest_count()
			elif OS.get_cmdline_user_args().has("--only=show"):   # 只跑頂級憨包的專屬登場動畫
				sim = true
				await frames(3)
				await dev_uitest_show()
			elif OS.get_cmdline_user_args().has("--only=thief"):   # 只跑角色卡和夜市神偷幫
				sim = true
				await frames(3)
				await dev_uitest_thief()
			elif OS.get_cmdline_user_args().has("--only=alley"):   # 只跑三選一、暗招、任務、夜市季、收藏家、稱號那一段
				sim = true
				await frames(3)
				await dev_uitest_alley()
			elif OS.get_cmdline_user_args().has("--only=story"):   # 只跑篩選、熟練度獎勵、攤販踢館那一段
				sim = true
				await frames(3)
				await dev_uitest_story()
			elif OS.get_cmdline_user_args().has("--only=war"):   # 只跑明星夜市戰役（寧夏夜市篇）
				sim = true
				await frames(3)
				await dev_uitest_war()
				await dev_uitest_war2()
				await dev_uitest_war3()
				await dev_uitest_war4()
				await dev_uitest_war5()
				await dev_uitest_war6()
				await dev_uitest_war7()
				await dev_uitest_war8()
				await dev_uitest_war9()
				await dev_uitest_war10()
				await dev_uitest_war_route()
			elif OS.get_cmdline_user_args().has("--only=ui"):   # 只跑介面的邊框和底圖那一段
				sim = true
				await frames(3)
				await dev_uitest_ui()
			elif OS.get_cmdline_user_args().has("--only=account"):   # 只跑帳號和雲端存檔那一段
				sim = true
				await frames(3)
				await dev_uitest_account()
			elif OS.get_cmdline_user_args().has("--only=wheel"):   # 只跑無盡夜市車輪戰那一段
				sim = true
				await frames(3)
				await dev_uitest_wheel()
			elif OS.get_cmdline_user_args().has("--only=cut"):   # 只跑夜市黑白切那一段
				sim = true
				await frames(3)
				await dev_uitest_cut()
			elif OS.get_cmdline_user_args().has("--only=books"):   # 只跑表情、加辣、多副牌組、牌組代碼那一段
				sim = true
				await frames(3)
				await dev_uitest_books()
			elif OS.get_cmdline_user_args().has("--only=fix"):   # 只跑 2026-12-23 那一批修正（暗招不外洩、白扣銅板、任務算錯人、回合計時…）
				sim = true
				await frames(3)
				await dev_uitest_fix()
			elif OS.get_cmdline_user_args().has("--only=fun"):   # 只跑 2026-12-29 這一批：新手教學、升普通的提醒、卡包券、電腦的牌組路線
				sim = true
				speed = 0.05
				await frames(3)
				await dev_uitest_tut()
				await dev_uitest_fun()
			elif OS.get_cmdline_user_args().has("--only=pick"):   # 只跑開打前選攤販和牌組、主畫面和特殊模式拿掉的東西
				sim = true
				speed = 0.05
				await frames(3)
				await dev_uitest_pick()
			elif OS.get_cmdline_user_args().has("--only=cutsave"):   # 只跑黑白切關掉重開那一段（不用開視窗）
				sim = true
				dev_uitest_cut_save()
			else:
				await dev_uitest()
			get_tree().quit()
			return
		if a.begins_with("--dumpdb="):
			dev_dumpdb(a.get_slice("=", 1))
			get_tree().quit()
			return
		if a == "--cloudtest" or a.begins_with("--cloudtest="):   # 連伺服器跑一輪帳號和存檔（不給網址就用正式的 Supabase）
			var ckey := "test-key"
			for a2 in OS.get_cmdline_user_args():
				if a2.begins_with("--cloudkey="):
					ckey = a2.get_slice("=", 1)
			await dev_cloudtest(a.get_slice("=", 1) if a.contains("=") else "", ckey)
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


## 調平衡用：--tweak=檔案.json　先把檔案裡寫的卡片欄位蓋到卡片資料上，再跑後面的模擬。
## 格式 {"卡片代號": {"欄位": 值, ...}, ...}；不用改 cards.gd 就能一次試好幾種數值。
func dev_tweak(path: String) -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (data is Dictionary):
		print("TWEAK 讀不到 " + path)
		return
	for id in data:
		if str(id).begins_with("_"):
			dev_flags[str(id).substr(1)] = data[id]   # 底線開頭的是實驗開關
		if str(id).begins_with("@") and DB.HEROES.has(str(id).substr(1)) and data[id] is Dictionary:
			# @攤販代號：改攤販能力的欄位，例如 {"@goldfish": {"cost": 3}}
			for k in data[id]:
				DB.HEROES[str(id).substr(1)].power[k] = _ints(data[id][k])
		if DB.CARDS.has(id) and data[id] is Dictionary:
			for k in data[id]:
				DB.CARDS[id][k] = _ints(data[id][k])
	print("TWEAK " + JSON.stringify(data))


## JSON 讀進來的數字都是小數：把整數換回 int。
func _ints(v):
	if v is float and v == floorf(v):
		return int(v)
	if v is Array:
		return v.map(_ints)
	if v is Dictionary:
		var out := {}
		for k in v:
			out[k] = _ints(v[k])
		return out
	return v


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


## 故事每一關的過關率（沒有「輸了多幾點生命」的幫忙）。only 留空＝六篇攤販外傳；寫攤販的代號只量那一篇；
## 寫主線章節的代號（ningxia）量那一章：玩家用預設牌組，沒指定攤販的關卡六位輪流上。
func dev_simstory(count: int, lv: int = 1, only: String = "", stage_no: int = 0) -> void:
	sim = true
	fast_sim = true
	speed = 0.0
	dev_brain = lv
	var keep: Dictionary = prof.duplicate(true)
	var sums: Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var tales := 0
	var heroes: Array = DB.HEROES.keys()
	war_pick = {}
	for hid in (STORY.WARS if STORY.is_war(only) else STORY.TALES):
		if only != "" and str(hid) != only:
			continue
		tales += 1
		var line := "%-9s" % str(hid)
		for i in STORY.stages(str(hid)).size():
			if stage_no > 0 and i != stage_no - 1:
				continue
			var st: Dictionary = STORY.stages(str(hid))[i]
			var wins := 0
			var rounds := 0
			for n in count:
				prof.story = {done = {str(hid): i}, fails = {}}
				war_hero = str(heroes[n % heroes.size()])
				var me := tale_me(str(hid), i)
				var deck := story_deck(str(hid), i)
				new_game(me, STORY.foe_hero(st, me), deck, story_foe_deck(st, i, me), 0, 0, int(st.level), tale_opts(str(hid), i))
				for cc in P(0).hand:
					if DB.CARDS[cc.id].cost >= 5:
						mull_set[cc.uid] = true
				await begin_play()
				var g := 0
				while G.over == "" and g < 200:
					g += 1
					await dev_auto_round()
					if g % 5 == 0:
						await get_tree().process_frame
				await get_tree().process_frame
				wins += 1 if G.over == "win" else 0
				rounds += round_no()
			sums[i] += 100.0 * wins / count
			line += "　%d:%3.0f%%（%.1f 回合）" % [i + 1, 100.0 * wins / count, float(rounds) / count]
		print(line)
	prof = keep
	print("SIMSTORY OK：每關 %d 場，腦袋 %d　平均 %s" % [count, lv, "／".join(sums.slice(0, 8 if STORY.is_war(only) else 4).map(func(v: float) -> String: return "%.0f%%" % (v / maxi(1, tales))))])


## 量夜市黑白切的難度：照規則選牌（稀有度高的優先、低費卡補一下）、挑加持，然後走地圖：
## 生命少就去廟口、有錢就去買卡升級，一路打到輸或三段全破。印出每一段的過關率、平均走幾個路口。例：--simcut=150:2
func dev_simcut(count: int, lv: int = 2, spice: int = 0) -> void:
	sim = true
	fast_sim = true
	speed = 0.0
	dev_brain = lv
	cut_sim = true
	var keep: Dictionary = prof.duplicate(true)
	var cleared: Array = [0, 0, 0]
	var floors := 0
	var wins := 0
	var boss_hp: Array = [0, 0, 0]
	var boss_n: Array = [0, 0, 0]
	var died_in: Array = [0, 0, 0]
	var skip := ""   # --simskip=quest（或 secret、系列代號）：選牌時盡量不拿這種卡，看它對難度的影響
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--simskip="):
			skip = a.get_slice("=", 1)
	var ids: Array = DB.HEROES.keys()
	for run in count:
		prof.cut = cut_blank(str(ids[run % ids.size()]))
		prof.cut.spice = spice
		cut_fix()
		while prof.cut.on and str(prof.cut.phase) == "draft":
			var c0: Dictionary = prof.cut
			var cheap: int = c0.deck.filter(func(id: String) -> bool: return int(DB.CARDS[id].cost) <= 3).size()
			var best: String = c0.offer[0]
			var best_s := -99.0
			for id in c0.offer:
				var sc: float = DB.rar_of(id) + randf() * 1.2 + (0.8 if int(DB.CARDS[id].cost) <= 3 and cheap < 14 else 0.0)
				if skip != "" and (str(DB.CARDS[id].type) == skip or str(DB.CARDS[id].get("series", "")) == skip):
					sc -= 50.0
				if sc > best_s:
					best_s = sc
					best = id
			cut_take(best)
		var guard := 0
		var acts := 0
		while prof.cut.on and guard < 400:
			guard += 1
			var c: Dictionary = prof.cut
			if not c.pick.is_empty():
				cut_boon(str(c.pick.pick_random()))
				continue
			if not c.node.is_empty():
				acts += 1
				if acts > 6:
					c.node = {}
					continue
				dev_simcut_node()
				continue
			acts = 0
			if c.fight:
				var col := int(c.map[int(c.at)].c)
				if col >= META.CUT_COLS:
					boss_hp[int(c.act)] += int(c.hp)
					boss_n[int(c.act)] += 1
				var o := cut_fight_opts()
				new_game(str(c.hero), str(c.foe), c.deck, ai_deck(str(c.foe), c.deck, int(o.level)), 0, 0, int(o.level), o)
				for cc in P(0).hand:
					if DB.CARDS[cc.id].cost >= 5:
						mull_set[cc.uid] = true
				await begin_play()
				var g := 0
				while G.over == "" and g < 200:
					g += 1
					await dev_auto_round()
					if g % 5 == 0:
						await get_tree().process_frame
				await get_tree().process_frame
				if G.over == "":   # 打太久了：當作平手，重打
					continue
				if G.over == "win":
					wins += 1
				continue
			var nx: Array = cut_next_nodes()
			if nx.is_empty():
				break
			cut_go(dev_simcut_route(nx))
		var c1: Dictionary = prof.cut
		var done := int(c1.act) if c1.on else int(c1.act)
		for a in mini(done, 3):
			cleared[a] += 1
		if done < 3:
			died_in[done] += 1
		floors += int(c1.floor)
	prof = keep
	cut_sim = false
	var line := "SIMCUT OK（%s）：%d 趟，腦袋 %d　過完第一段 %.0f%%、第二段 %.0f%%、三段全破 %.0f%%　平均走 %.1f 個路口、打贏 %.1f 場" % [META.CUT_SPICE[spice].name, count, lv,
		100.0 * cleared[0] / count, 100.0 * cleared[1] / count, 100.0 * cleared[2] / count, float(floors) / count, float(wins) / count]
	print(line)
	for a in 3:
		print("　第 %d 段：倒在這一段 %.0f%%，走到頭目時平均生命 %.1f（%d 次）" % [a + 1, 100.0 * died_in[a] / count,
			float(boss_hp[a]) / maxi(1, boss_n[a]), boss_n[a]])


## 模擬時怎麼選路：生命少就找廟口，零錢夠就去買卡、升級。
func dev_simcut_route(nx: Array) -> int:
	var c: Dictionary = prof.cut
	var r := float(c.hp) / maxf(1.0, float(c.max_hp))
	var best: int = nx[0]
	var best_s := -1.0
	for i in nx:
		var t := str(c.map[i].t)
		var sc := randf()
		match t:
			"shrine":
				sc += 5.0 if r < 0.6 else 1.0
			"shop":
				sc += 3.0 if int(c.change) >= 60 else 0.5
			"upgrade":
				sc += 3.0 if int(c.change) >= cut_up_price() else 0.5
			"event":
				sc += 2.0
			"fight":
				sc += 2.0 if r > 0.5 else 1.0
			_:
				sc += 10.0
		if sc > best_s:
			best_s = sc
			best = int(i)
	return best


## 模擬時在小吃攤、備料市集、廟口、神秘攤怎麼做。
func dev_simcut_node() -> void:
	var c: Dictionary = prof.cut
	var nd: Dictionary = c.node
	var worst := func() -> String:
		var w: String = c.deck[0]
		for id in c.deck:
			if DB.rar_of(id) < DB.rar_of(w) or (DB.rar_of(id) == DB.rar_of(w) and not DB.is_up(id) and DB.is_up(w)):
				w = id
		return w
	match str(nd.t):
		"shop":
			if str(nd.mode) == "swap":
				cut_swap(worst.call())
				return
			if str(nd.mode) == "remove":
				cut_remove(worst.call())
				return
			var pick := -1
			for i in nd.items.size():
				var it: Dictionary = nd.items[i]
				if not it.sold and DB.rar_of(it.id) >= 1 and int(c.change) >= int(it.price) and not cut_full(c.deck, it.id):
					if pick < 0 or DB.rar_of(it.id) > DB.rar_of(nd.items[pick].id):
						pick = i
			if pick >= 0:
				cut_buy(pick)
			elif not nd.rm and int(c.change) >= cut_rm_price() and c.deck.size() > META.CUT_MIN_DECK:
				cut_remove_start()
			else:
				cut_leave()
		"upgrade":
			if str(nd.sel) != "":
				var kinds: Array = DB.up_kinds(str(nd.sel), str(nd.kw))
				cut_upgrade(str(nd.sel), "more" if kinds.has("more") else str(kinds[0]))
				return
			var best := ""
			for id in c.deck:
				if not DB.is_up(id) and (best == "" or DB.rar_of(id) > DB.rar_of(best)):
					best = id
			if best == "" or int(c.change) < cut_up_price():
				cut_leave()
			else:
				cut_up_pick(best)
		"shrine":
			if float(c.hp) / float(c.max_hp) < 0.7 or META.roll_boons(c.boons, c.hero, 2, c.deck).is_empty():
				cut_shrine_heal()
			else:
				cut_shrine_boon()
		_:
			if nd.done:
				if str(nd.mode) == "remove":
					cut_remove(worst.call())
				else:
					cut_leave()
				return
			var ev: Dictionary = cut_event_def(str(nd.ev))
			var k: int = ev.opts.size() - 1
			var fx0: Dictionary = ev.opts[0].fx
			if int(fx0.get("cost", 0)) <= int(c.change) and not (int(fx0.get("hp", 0)) < 0 and int(c.hp) <= 12) \
					and not (fx0.has("remove") and c.deck.size() <= META.CUT_MIN_DECK):
				k = 0
			cut_event(k)


## 量攤販之間的平衡：每一組攤販互打 count 場（兩邊用同一級的腦袋、同一種牌組），印出每位攤販的勝率。
## lv：1 普通腦袋、2 困難腦袋；kind：0 基本牌組互打、1 完整牌組互打（-1 兩種都跑）。
## 例：--simhero=200:2:1:goldfish+tofu　只量撈金魚老闆對豆花阿嬤（困難腦袋、完整牌組）。
func dev_simhero(count: int, lv: int = 1, only_kind: int = -1, only: PackedStringArray = PackedStringArray()) -> void:
	sim = true
	fast_sim = true
	speed = 0.0
	dev_brain = lv
	var ids: Array = DB.HEROES.keys()
	if not only.is_empty():   # 只量這幾位攤販之間的對戰（用 + 隔開）
		ids = ids.filter(func(hid: String) -> bool: return only.has(hid))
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
					if dev_flags.get("log", false):
						print("GAME %s vs %s %s t=%d hp=%d/%d deck=%d/%d hand=%d/%d board=%d/%d fat=%d/%d" % [h0, h1, G.over, G.turn,
							P(0).hero.hp, P(1).hero.hp, P(0).deck.size(), P(1).deck.size(), P(0).hand.size(), P(1).hand.size(),
							P(0).board.size(), P(1).board.size(), P(0).fatigue, P(1).fatigue])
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


## 量一張卡有多強：同一位攤販、兩副隨機牌組互打，其中一副塞進 copies 張這張卡（故意超過上限，差別才看得出來）。
## copies 寫 0：只放一張，但開打時保證在手上（領域卡一副只能帶一張，用這個量）。
## 50% 左右就是跟平均的卡差不多強。兩邊都用困難的腦袋，輪流坐兩邊。例：--simcard=600:6:steak+mochi
## 卡片代號後面加 @系列代號（例：c_game_hot@s_game_stall），兩邊就都用那個系列的牌組當底，量搭配型的卡用；
## 再多加一個 @（例：c_fd_luck@s_game_stall@）就只有自己用那個系列，對手用隨機牌組。
## 卡片@own_攤販（例：fd_smoke@own_chicken）：那位攤販的完整牌組，輪流打其他五位的完整牌組，量專用卡用。
func dev_simcard(count: int, copies: int, what: PackedStringArray) -> void:
	sim = true
	fast_sim = true
	speed = 0.0
	dev_brain = LV_HARD
	var heroes: Array = DB.HEROES.keys()
	for id in what:
		var card := id.get_slice("@", 0)
		var won := 0.0
		var turns := 0
		var did_end := {}   # 帶這張卡（這個系列）的那一邊，結束時的本場紀錄
		for i in count:
			var hid: String = heroes[i % heroes.size()]
			var fid := hid
			var own := id.get_slice("@", 1).trim_prefix("own_") if id.contains("@own_") else ""
			if own != "":
				hid = own
				fid = heroes.filter(func(h: String) -> bool: return h != own)[(i / 2) % (heroes.size() - 1)]
			var deck: Array = DB.deck_of(hid) if own != "" else dev_series_deck(hid, id.get_slice("@", 1)) if id.contains("@") else random_deck(hid)
			if card != "":
				deck.shuffle()
				if DB.is_solo(card):
					deck = deck.filter(func(x: String) -> bool: return DB.CARDS[x].type != DB.CARDS[card].type)
				deck = deck.slice(0, DB.DECK_SIZE - maxi(1, copies))
				for k in maxi(1, copies):
					deck.append(card)
			var foe: Array = DB.deck_of(fid) if own != "" else dev_series_deck(hid, id.get_slice("@", 1)) if card != "" and id.count("@") == 1 else random_deck(hid)
			var first: bool = (i % 2 == 0) if own != "" else (i / heroes.size()) % 2 == 0
			new_game(hid if first else fid, fid if first else hid, deck if first else foe, foe if first else deck, 0, 0, LV_HARD)
			for c in P(0).hand:
				if DB.CARDS[c.id].cost >= 5:
					mull_set[c.uid] = true
			await begin_play()
			if copies == 0 and card != "":   # 一開始就在手上：和手上隨便一張對調
				var pl := P(0 if first else 1)
				var at: int = pl.deck.find_custom(func(x: Dictionary) -> bool: return x.id == card)
				if at >= 0 and not pl.hand.is_empty():
					var hi: int = randi() % pl.hand.size()
					var swap: Dictionary = pl.hand[hi]
					pl.hand[hi] = pl.deck[at]
					pl.deck[at] = swap
			var guard := 0
			while G.over == "" and guard < 200:
				guard += 1
				await dev_auto_round()
				if guard % 5 == 0:
					await get_tree().process_frame
			if G.over == "win" or G.over == "lose":
				won += 1.0 if (G.over == "win") == first else 0.0
			else:
				won += 0.5
			turns += G.turn
			dev_did_add(did_end, 0 if first else 1)
			await get_tree().process_frame
		var d: Dictionary = DB.CARDS.get(card, {name = "整副", cost = 0, rar = 0})
		if OS.get_cmdline_user_args().has("--did"):
			print("  本場紀錄（這一邊結束時的平均）：" + dev_did_text(did_end))
		print("CARD %s %s 費%d 稀%d 勝率 %.1f%%（%d 場，平均 %.1f 回合）" % [id, d.name, int(d.cost), int(d.get("rar", 0)), 100.0 * won / maxi(1, count), count, float(turns) / maxi(1, count)])
	print("SIMCARD OK")


## 盡量用某個系列的卡組成的牌組，不夠的用隨機的補滿。
func dev_series_deck(hid: String, series: String) -> Array:
	var deck: Array = []
	for c in DB.pool("", series):
		if DB.usable(c, hid):
			for k in DB.limit_of(c):
				deck.append(c)
	deck.shuffle()
	deck = clean_deck(hid, deck, false)
	for c in random_deck(hid):
		if deck.size() < DB.DECK_SIZE and not DB.solo_full(deck, c):
			deck.append(c)
	return deck


## 把內建的卡牌、攤販、稀有度寫成 JSON，給卡牌工作室當參考資料（tools/studio/base.json）。
func dev_dumpdb(path: String) -> void:
	var cards: Array = []
	for id in DB.CARDS:
		var d: Dictionary = DB.CARDS[id]
		if d.has("custom") or d.has("up"):
			continue
		cards.append({id = str(id), name = d.name, type = d.type, cost = d.cost, atk = d.get("atk", 0), hp = d.get("hp", 0),
			cls = d.get("cls", "neutral"), rar = d.get("rar", -1), kw = d.get("kw", []), text = d.get("text", "")})
	var heroes: Array = []
	for hid in DB.HEROES:
		heroes.append({id = str(hid), name = DB.HEROES[hid].name, color = DB.CLS_COLOR[hid]})
	var data := {cards = cards, heroes = heroes, rarity = DB.RARITY, kw = DB.KW, minion_kw = DB.MINION_KW, neutral_color = DB.CLS_COLOR.neutral,
		ops = DB.OPS, conds = DB.CONDS, arg_range = DB.ARG_RANGE, targets = DB.TARGET_SPECS, max_steps = DB.MAX_STEPS, fields = DB.FIELDS, picks = DB.PICKS, secrets = DB.SECRETS, quests = DB.QUESTS,
		counts = DB.COUNTS, per_args = DB.PER_ARGS, cnt_range = DB.CNT_RANGE, no_cnt_ops = DB.NO_CNT_OPS,
		shots = DB.SHOTS, shot_ops = DB.SHOT_OPS, shot_default = DB.SHOT_DEFAULT,
		series = [DB.SERIES[0]], covers = DB.PACK_COVERS, pack_cost = PACK_COST, pack_size = PACK_SIZE}
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		printerr("寫不進去：" + path)
		return
	f.store_string(JSON.stringify(data, "\t", false))   # 不排序：條件和效果照 cards.gd 裡寫的順序
	f.close()
	print("DUMP OK ", path)


func dev_auto_round() -> void:
	auto_me = true
	await ai_turn(0)
	if G.over == "":
		await end_turn_flow()
	auto_me = false


## 隨機湊一副合法的牌組（不管有沒有抽到），讓模擬對戰把每張卡都用到。
func random_deck(hid: String) -> Array:
	var ids: Array = DB.pool("neutral") + DB.pool(hid)
	var out: Array = []
	while out.size() < DB.DECK_SIZE:
		var id: String = ids.pick_random()
		if out.count(id) < DB.limit_of(id) and not DB.solo_full(out, id):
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
	var did_mid := {}   # 本場紀錄的平均：第 6 回合打完時、對戰結束時（幫看紀錄的卡定價用）
	var did_end := {}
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
			if guard == 6 and G.over == "":   # 第 6 回合打完：中盤的本場紀錄
				dev_did_add(did_mid, 0)
				dev_did_add(did_mid, 1)
			if guard % 5 == 0:
				await get_tree().process_frame
		dev_did_add(did_end, 0)
		dev_did_add(did_end, 1)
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
	print("本場紀錄平均（每位玩家）第 6 回合打完｜結束時：" + dev_did_text(did_mid) + "｜" + dev_did_text(did_end))
	print("SIM OK：%d 場，平均 %.1f 個回合，金幣 %d" % [count, float(turns) / maxi(1, count), prof.coins])


## 把 pi 這一局的本場紀錄加進 acc（acc.n 是加了幾位玩家）。
func dev_did_add(acc: Dictionary, pi: int) -> void:
	acc["n"] = int(acc.get("n", 0)) + 1
	for k in DB.COUNTS:
		acc[k] = int(acc.get(k, 0)) + did_n(pi, k)


func dev_did_text(acc: Dictionary) -> String:
	var parts: Array = []
	for k in DB.COUNTS:
		parts.append("%s %.1f" % [DB.COUNTS[k].label, float(acc.get(k, 0)) / maxi(1, int(acc.get("n", 0)))])
	return "、".join(parts)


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
	speed = 0.0
	render_pack(open_pack())
	await shot(dir + "/10_pack.png")
	speed = 1.0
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
	await dev_shots_new(dir)


func pause(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


## 新系統的截圖：卡包、任務、簽到、設定、兌換所、紀錄、對戰中的演出、結算。
func dev_shots_new(dir: String) -> void:
	var today: String = META.today()
	meta_on = true
	speed = 1.0
	prof.login = {day = today, n = 2}
	show_start()
	# 卡包：蓋著 → 翻兩張 → 傳說登場 → 全部翻開
	prof.coins = 3000
	var pk := open_pack()
	var legends: Array = DB.pool().filter(func(id: String) -> bool: return DB.rar_of(id) == 3)
	var tops: Array = DB.pool().filter(func(id: String) -> bool: return DB.rar_of(id) == 4)
	pk[4] = {id = legends[0], rar = 3, new = true, dust = 0, crumbs = 0}
	pk[5] = {id = tops[0], rar = 4, new = true, dust = 0, crumbs = 0}
	pk[1].dust = 25
	pk[1].crumbs = 4
	render_pack(pk)
	await pause(0.9)
	await shot(dir + "/19_pack_cover.png")
	pack_tear(pack_token)
	await pause(1.7)
	await shot(dir + "/20_pack_closed.png")
	flip_pack_card(0)
	flip_pack_card(1)
	await pause(0.7)
	await shot(dir + "/21_pack_two.png")
	flip_pack_card(4)
	await pause(0.75)
	await shot(dir + "/22_pack_legend.png")
	await pause(0.8)
	flip_pack_card(5)
	await pause(0.5)
	await shot(dir + "/23_pack_top_charge.png")
	await pause(0.75)
	await shot(dir + "/24_pack_top.png")
	flip_all()
	await pause(2.2)
	await shot(dir + "/25_pack_done.png")
	# 主選單：任務、連勝、熟練度
	prof.login = {day = today, n = 2}
	prof.quests = {day = today, rerolled = false, list = [
		{id = "win2", n = 2, got = false}, {id = "minion12", n = 7, got = false}, {id = "hero", n = 0, got = false, hero = "tofu"}]}
	prof.streak = 3
	prof.hero_xp = {chicken = 430, boba = 120, tofu = 60, ice = 1900}
	prof.hero_wins = {chicken = 6, boba = 2}
	prof.stats.games = 14
	prof.stats.wins = 9
	prof.stats.best_streak = 4
	prof.stats.packs = 12
	prof.stats.logins = 3
	prof.crumbs = 480
	prof.fancy.heroes["chicken"] = true
	for id in DB.pool("neutral").slice(0, 5):
		prof.fancy.cards[id] = true
	for id in DB.pool("chicken"):
		prof.cards[id] = 2
		prof.fancy.cards[id] = true
	ach_seen.clear()
	check_achs(true)
	render_menu()
	await pause(0.3)
	await shot(dir + "/26_menu.png")
	show_quests()
	await shot(dir + "/26b_quests.png")
	quests_open = false
	opt_layer.visible = false
	album_packs = false
	open_album("menu")
	await shot(dir + "/57_album.png")
	album_packs = true
	render_album()
	await shot(dir + "/57b_album_packs.png")
	album_packs = false
	render_menu()
	prof.login = {day = "", n = 2}
	show_login()
	await shot(dir + "/27_login.png")
	prof.login = {day = today, n = 3}
	opt_layer.visible = false
	show_options()
	await shot(dir + "/28_options.png")
	opt_layer.visible = false
	open_crumbs()
	await pause(0.4)
	await shot(dir + "/29_crumbs_heroes.png")
	crumb_tab = "chicken"
	render_crumbs()
	await pause(0.4)
	await shot(dir + "/30_crumbs_cards.png")
	render_records()
	await shot(dir + "/31_records.png")
	render_prep()
	await shot(dir + "/32_prep.png")
	render_shop()
	await shot(dir + "/33_shop.png")
	shop_pokes = 2
	clerk_poke()
	await shot(dir + "/33b_shop_shy.png")
	shop_rules = true
	shop_say = ["point", "規則都寫在右邊囉！簡單說：沒收滿的卡會先出現，重複的會換成金幣和屑屑。"]
	render_shop()
	await shot(dir + "/33c_shop_rules.png")
	shop_rules = false
	var shot_coins: int = prof.coins
	prof.coins = 120
	if DB.open_series().size() > 1:
		shop_series = 1
		shop_say = clerk_intro(DB.open_series()[1])
	render_shop()
	await shot(dir + "/33d_shop_series.png")
	prof.coins = shot_coins
	var shot_many: Array = []
	for shot_i in 7:
		shot_many.append(DB.open_series()[shot_i % DB.open_series().size()])
	shop_series = 5
	screen_begin("shop", "夜市服務處", render_menu)
	page_guide("shop")
	draw_shelf(shot_many)
	await shot(dir + "/33e_shop_pages.png")
	shop_series = DB.open_series().size() - 1   # 最後一個系列（最新的卡包）：貨架翻到它那一排
	shop_say = clerk_intro(DB.open_series()[shop_series])
	render_shop()
	await shot(dir + "/33f_shop_last.png")
	shop_series = 0
	render_shop()
	# 對戰中的演出
	my_hero = "chicken"
	new_game("chicken", "tofu")
	while G.first != 0:
		new_game("chicken", "tofu")
	speed = 0.0
	await begin_play()
	for i in 4:
		if G.over == "":
			await dev_auto_round()
	speed = 1.0
	mull_layer.visible = false
	var me := P(0)
	var foe := P(1)
	me.hero.hp = 30
	foe.hero.hp = 24
	for id in ["cat", "chili"]:
		if me.board.size() < 3:
			var nm := mk_minion(id, 0)
			nm.sick = false
			me.board.append(nm)
	if foe.board.size() < 2:
		foe.board.append(mk_minion("ginger", 1))
		foe.board.append(mk_minion("grandkid", 1))
	me.hand = [{uid = next_uid(), id = "dragon"}, {uid = next_uid(), id = "fryer"}, {uid = next_uid(), id = "inferno"}, {uid = next_uid(), id = "pepper"}]
	me.coins = 10
	me.max_coins = 10
	me.power_used = false
	G.active = 0
	busy = false
	for m in all_minions():
		seen[m.uid] = true
		m.attacks_left = 1
	for c in me.hand:
		seen[c.uid] = true
	render()
	await pause(0.5)
	await shot(dir + "/34_board_fancy.png")
	# 瞄準箭頭
	var att: Dictionary = me.board[0]
	sel = {type = "minion", uid = att.uid, targets = uids(attack_targets(0))}
	render()
	var tgt = find_char(sel.targets[0])
	mouse_pos = stage.global_position + char_pos(tgt.uid)
	await frames(3)
	await shot(dir + "/35_aim.png")
	sel = {}
	hover_uid = 0
	# 攻擊：衝撞、傷害數字
	attack(att, tgt)
	await pause(0.30)
	await shot(dir + "/36_attack_hit.png")
	await pause(1.2)
	# 攤販能力
	busy = false
	use_power(0, foe.hero)
	await pause(0.2)
	await shot(dir + "/37_power.png")
	await pause(1.0)
	# 群體法術
	busy = false
	play_card(0, me.hand[1].uid, null)
	await pause(0.42)
	await shot(dir + "/38_spell.png")
	await pause(1.6)
	# 傳說登場
	busy = false
	me.coins = 10
	play_card(0, me.hand[0].uid, null)
	await pause(0.8)
	await shot(dir + "/39_legend_enter.png")
	await pause(2.4)
	await shot(dir + "/40_legend_landed.png")
	# 頂級登場
	busy = false
	me.coins = 10
	if hand_card(0, me.hand[0].uid) != null:
		play_card(0, me.hand[0].uid, null if DB.CARDS[me.hand[0].id].get("target", "") == "" else foe.hero)
		await pause(1.3)
		await shot(dir + "/41_top_enter.png")
		await pause(2.6)
	# 喊話
	busy = false
	render()
	say(0, META.line("chicken", "good"))
	say(1, META.line("tofu", "oops"))
	toggle_emotes()
	await pause(0.4)
	await shot(dir + "/42_emote.png")
	toggle_emotes()
	# 對手出牌的展示
	foe.hand.append({uid = next_uid(), id = "ginger"})
	foe.coins = 10
	play_card(1, foe.hand[-1].uid, null)
	await pause(0.7)
	await shot(dir + "/43_enemy_play.png")
	await pause(1.4)
	# 快沒血的警示、結算
	me.hero.hp = 6
	render()
	await pause(0.2)
	await shot(dir + "/44_low_hp.png")
	prof.first_win = ""
	prof.quests.list[0] = {id = "win2", n = 1, got = false}
	foe.hero.hp = 0
	G.tally[0] = {face = 30, kills = 7, cards = 14, big = 8, by = {pearl = 4, dragon = 12}}
	check_over()
	show_game_over()   # 截圖模式不會自己跳出結算畫面
	await pause(2.4)
	await shot(dir + "/45_gameover.png")
	show_start()
	# 新模式：主選單、今日特別場
	render_menu()
	await pause(0.3)
	await shot(dir + "/46_menu_modes.png")
	render_solo()
	await pause(0.3)
	await shot(dir + "/47_solo_special.png")
	prof.coins = maxi(prof.coins, 1000)
	meta_on = false
	# 新手提示、牌庫清單、編牌組的銅板曲線
	prof.tips = {}
	new_game("chicken", "tofu")
	G.first = 0
	confirm_mulligan()
	await pause(3.2)
	sim = false
	P(0).coins = 3
	P(0).max_coins = 3
	render()
	await pause(0.2)
	await shot(dir + "/54_coach.png")
	prof.tips = {play = true, attack = true, power = true}
	P(0).coins = 0
	render()
	show_deck_tip()
	await pause(0.2)
	await shot(dir + "/55_deck_tip.png")
	hide_deck_tip()
	sim = true
	show_start()
	open_editor("chicken")
	await pause(0.3)
	await shot(dir + "/56_editor_curve.png")
	show_start()


## 只截新手教學和編牌組清單（--shotstut=資料夾）。
## 自訂卡在遊戲裡的樣子：一頁 27 張，各截兩格（動態卡面會動，隔一下再截一次）。畫完新卡的圖之後看。
func dev_shots_cards(dir: String) -> void:
	speed = 1.0
	show_start()
	var ids: Array = []
	for id in DB.CARDS:
		if str(id).begins_with("c_") or DB.is_field(id):
			ids.append(str(id))
			prof.cards[str(id)] = 2
			prof.fancy.cards[str(id)] = true
	prof.opt.anim = true
	var per := 27
	for p in ceili(ids.size() / float(per)):
		screen_begin("album", "", render_menu)
		grid_page = 0
		draw_grid(ids.slice(p * per, (p + 1) * per), Vector2(64, 76), 9, _album_caption, Callable())
		await pause(0.4)
		await shot(dir + "/cards_%d_a.png" % p)
		await pause(1.0)
		await shot(dir + "/cards_%d_b.png" % p)
	print("CARDS SHOT：%d 張自訂卡和領域卡" % ids.size())


func dev_shots_tut(dir: String) -> void:
	speed = 1.0
	show_start()
	await pause(0.3)
	await shot(dir + "/t00_menu.png")
	open_editor("chicken")
	await pause(0.3)
	await shot(dir + "/t01_editor_15.png")
	var many: Array = []
	for id in DB.pool("neutral") + DB.pool("chicken"):
		if many.size() < DB.DECK_SIZE:
			many.append(id)
			prof.cards[id] = 2
	var keep_deck: Array = prof.decks.chicken
	prof.decks.chicken = many
	render_editor()
	await pause(0.3)
	await shot(dir + "/t02_editor_30.png")
	prof.decks.chicken = many.slice(0, 7)
	render_editor()
	await pause(0.3)
	await shot(dir + "/t03_editor_7.png")
	prof.decks.chicken = keep_deck
	show_start()
	tut_start()
	for i in TUT_TOUR.size():
		await pause(0.35)
		await shot(dir + "/t1%02d_tour.png" % i)
		if i < TUT_TOUR.size() - 1:
			tut_next()
	tut_practice()
	await pause(0.4)
	await shot(dir + "/t200_mulligan.png")
	confirm_mulligan()
	await dev_wait_idle()
	sim = false
	render()
	for i in TUT_BATTLE.size():
		await pause(0.35)
		await shot(dir + "/t2%02d_battle.png" % (i + 1))
		tut_next()
	await pause(0.4)
	await shot(dir + "/t210_after.png")
	P(1).hero.hp = 0
	check_over()
	await show_game_over()
	await pause(1.5)
	await shot(dir + "/t211_result.png")
	sim = true
	show_start()


## 新系統的自動測試：屑屑、保底、翻卡包、兌換、任務、連勝、熟練度、簽到、成就、拖曳攻擊、喊話、設定。
func dev_uitest_meta() -> void:
	var keep_prof: Dictionary = prof
	prof = new_profile()
	show_start()
	speed = 0.05
	var o := stage.global_position
	# 重複的卡：金幣＋屑屑
	for id in DB.pack_pool("base"):
		prof.cards[id] = DB.limit_of(id)
	prof.coins = 5000
	var pk := open_pack("base")
	var cr := 0
	var du := 0
	for e in pk:
		cr += int(e.crumbs)
		du += int(e.dust)
	dev_check("收滿後抽到重複的卡，換回金幣也給食物屑屑", pk.size() == PACK_SIZE and cr > 0 and prof.crumbs == cr and prof.coins == 5000 - PACK_COST + du)
	prof.pity = META.PITY_PACKS - 1
	pk = open_pack("base")
	dev_check("連續沒開到傳說，這一包保底傳說以上", pk.any(func(e: Dictionary) -> bool: return e.rar >= 3) and prof.pity == 0)
	# 一張一張翻
	speed = 1.0
	render_pack(pk)
	await pause(0.8)
	dev_check("卡包先掉下來等玩家點，還沒發牌", pack_box != null and pack_all_btn == null and not pack_items[0].slot.visible)
	await dev_click(pack_box.global_position + pack_box.size / 2)
	await pause(1.7)
	dev_check("點卡包撕開後卡片先蓋著", pack_box == null and pack_left == PACK_SIZE and not pack_items[0].open and pack_all_btn != null
		and pack_items[0].slot.visible)
	var first := 0
	for i in pack_items.size():
		if pack_items[i].e.rar < 3:
			first = i
			break
	await dev_click(pack_items[first].slot.global_position + Vector2(60, 80))
	await pause(0.4)
	dev_check("點卡背翻開一張", pack_items[first].open and pack_left == PACK_SIZE - 1)
	await dev_click(pack_all_btn.global_position + pack_all_btn.size / 2)
	for i in 900:
		if pack_left == 0:
			break
		await frames(1)
	await pause(3.2)
	await shot(OS.get_user_data_dir() + "/uitest_pack.png")
	dev_check("全部翻開後出現總結和再抽一包", pack_left == 0 and pack_all_btn == null and pack_items.all(func(it: Dictionary) -> bool: return it.open))
	speed = 0.05
	# 兌換動態卡面、頭像
	prof.crumbs = 100
	var fid: String = DB.pool("neutral")[0]
	var fcost: int = META.FANCY_CARD_COST[DB.rar_of(fid)]
	open_crumbs()
	await frames(2)
	dev_check("夜市服務處可以進屑屑兌換所", screen == "crumbs")
	buy_fancy_card(fid)
	dev_check("兌換卡面第一下只是確認", not prof.fancy.cards.has(fid) and prof.crumbs == 100)
	buy_fancy_card(fid)
	await frames(3)
	dev_check("第二下花屑屑換到動態卡面", prof.fancy.cards.has(fid) and prof.crumbs == 100 - fcost and card_fancy(fid))
	# 用屑屑換還沒有的卡
	var nid := ""
	for id in DB.pool("neutral"):
		if owned(id) == 0:
			nid = id
			break
	if nid == "":
		nid = DB.pool("neutral")[1]
		prof.cards.erase(nid)
	var ncost: int = META.CARD_COST[DB.rar_of(nid)]
	prof.crumbs = ncost - 1
	buy_with_crumbs(nid)
	buy_with_crumbs(nid)
	dev_check("屑屑差一點就換不到卡", owned(nid) == 0 and int(prof.crumbs) == ncost - 1)
	prof.crumbs = ncost + 5
	_set_crumb_tab("neutral")
	await frames(3)
	await shot(OS.get_user_data_dir() + "/uitest_crumbs.png")
	buy_with_crumbs(nid)
	dev_check("換卡第一下只是確認", owned(nid) == 0 and int(prof.crumbs) == ncost + 5)
	buy_with_crumbs(nid)
	await frames(3)
	dev_check("第二下花屑屑換到還沒有的卡，只給一張", owned(nid) == 1 and int(prof.crumbs) == 5 and not prof.fancy.cards.has(nid))
	buy_card(nid)
	buy_card(nid)
	dev_check("已經有的卡不能再用屑屑換", owned(nid) == 1 and int(prof.crumbs) == 5)
	_crumb_need_toggle()
	await frames(3)
	await shot(OS.get_user_data_dir() + "/uitest_crumbs_need.png")
	var dear := true
	for r in 5:
		if META.CARD_COST[r] <= META.FANCY_CARD_COST[r] or META.CARD_COST[r] <= META.CRUMBS_DUP[r] * 2:
			dear = false
	dev_check("換卡的價錢比同稀有度的動態卡面高，也比重複卡掉的屑屑多很多", dear)
	crumb_need = false
	prof.crumbs = 10
	buy_fancy_hero("chicken")
	dev_check("屑屑不夠換不到動態頭像", not prof.fancy.heroes.has("chicken") and prof.crumbs == 10)
	prof.crumbs = META.FANCY_HERO_COST
	buy_fancy_hero("chicken")
	await frames(3)
	dev_check("屑屑夠就換到動態頭像", hero_fancy("chicken") and prof.crumbs == 0)
	prof.opt.anim = false
	dev_check("設定可以關掉動態效果", not card_fancy(fid) and not hero_fancy("chicken"))
	prof.opt.anim = true
	# 每日任務
	meta_on = true
	prof.login = {day = META.today(), n = 0}
	ensure_daily()
	var qids: Array = []
	for q in prof.quests.list:
		if not qids.has(q.id):
			qids.append(q.id)
	dev_check("每天發三個不重複的任務", prof.quests.list.size() == 3 and qids.size() == 3 and prof.quests.day == META.today())
	prof.quests.list = [{id = "win2", n = 0, got = false}, {id = "minion12", n = 11, got = false}, {id = "hero", n = 0, got = false, hero = "tofu"}]
	my_hero = "chicken"
	var c0: int = prof.coins
	new_game("chicken", "tofu")
	meta_event("minion")
	meta_event("win")
	dev_check("對戰中的事件會推進任務", prof.quests.list[1].n == 12 and prof.quests.list[0].n == 1)
	dev_check("指定攤販的任務要用那位攤販才算", prof.quests.list[2].n == 0)
	prof.quests.list[0].n = 0
	P(1).hero.hp = 0
	check_over()
	dev_check("今日首勝加碼 100 金幣", prof.coins == c0 + 100 + META.FIRST_WIN_BONUS and prof.first_win == META.today() and prof.streak == 1)
	dev_check("打贏累積任務和攤販熟練度", prof.quests.list[0].n == 1 and int(prof.hero_xp.get("chicken", 0)) == META.XP_WIN + META.XP_PER_LEVEL
		and int(prof.stats.wins) == 1 and int(prof.hero_wins.get("chicken", 0)) == 1)
	c0 = prof.coins
	var cr0: int = prof.crumbs
	new_game("chicken", "tofu")
	P(1).hero.hp = 0
	check_over()
	dev_check("連勝第二場獎金多一成，熟練度升級有獎", prof.streak == 2 and hero_lv("chicken").lv == 2
		and prof.coins == c0 + 100 + 10 + META.LV_COINS and prof.crumbs == cr0 + META.LV_CRUMBS)
	show_game_over()   # 測試模式不會自己跳出結算畫面
	await pause(1.6)
	await shot(OS.get_user_data_dir() + "/uitest_gameover.png")
	dev_check("結算畫面列出獎勵明細", over_layer.visible and result_lines.size() >= 3 and not xp_gain.is_empty())
	c0 = prof.coins
	cr0 = prof.crumbs
	claim_quest(0)
	claim_quest(0)
	await frames(3)
	dev_check("任務完成可以領獎，只能領一次", prof.quests.list[0].got and prof.coins == c0 + 150 and prof.crumbs == cr0 + 10 and int(prof.stats.quests_done) == 1)
	var old_id: String = prof.quests.list[2].id
	reroll_quest(2)
	reroll_quest(1)
	await frames(3)
	dev_check("每天可以換掉一個任務", prof.quests.rerolled and prof.quests.list[2].id != old_id and prof.quests.list[1].id == "minion12"
		and prof.quests.list[2].id != "win2")
	new_game("chicken", "tofu")
	P(0).hero.hp = 0
	check_over()
	dev_check("打輸連勝歸零", prof.streak == 0 and int(prof.stats.best_streak) == 2)
	show_start()
	await frames(2)
	dev_check("回主選單會看到每日任務", screen == "menu" and start_layer.visible)
	# 每日任務收在按鈕裡，點了跳出視窗
	prof.quests = {day = META.today(), rerolled = false, list = [{id = "win2", n = 2, got = false}, {id = "minion12", n = 3, got = false},
		{id = "hero", n = 0, got = false, hero = "tofu"}]}
	render_menu()
	await frames(2)
	dev_check("主選單：有獎勵可以領時，每日任務按鈕會提醒", quests_ready() == 1 and quest_summary().contains("1 個獎勵"))
	await dev_click(o + Vector2(MENU_SIDE_X + 145, 205))
	dev_check("按「每日任務」跳出任務視窗", opt_layer.visible and quests_open)
	c0 = prof.coins
	await dev_click(o + Vector2(848, 259))
	await frames(3)
	dev_check("在視窗裡領獎，視窗不會關", prof.quests.list[0].got and prof.coins == c0 + 150 and quests_open and opt_layer.visible and quest_msg != "")
	await dev_click(o + Vector2(848, 355))
	await frames(3)
	dev_check("在視窗裡換任務", prof.quests.rerolled and prof.quests.list[1].id != "minion12" and quests_open)
	await dev_click(o + Vector2(640, 572))
	await frames(3)
	dev_check("按「關閉」收起視窗，回到主選單", not opt_layer.visible and not quests_open and screen == "menu")
	dev_check("都領完、還有沒做完的：按鈕寫今天完成幾個", quests_ready() == 0 and quest_summary().contains("1／3"))
	show_quests()
	await frames(2)
	await dev_click(o + Vector2(120, 400))
	await frames(3)
	dev_check("點視窗外面也會關", not opt_layer.visible and not quests_open)
	# 設定是「夜市服務處」右邊的小齒輪
	await dev_click(o + Vector2(916, MENU_Y + 3 * MENU_STEP + 35))
	dev_check("主選單：夜市服務處右邊的齒輪打開設定", opt_layer.visible and not quests_open and screen == "menu")
	close_options()
	await frames(3)
	dev_check("設定關掉後回到主選單", not opt_layer.visible and screen == "menu")
	# 簽到
	prof.login = {day = "", n = 6}
	c0 = prof.coins
	cr0 = prof.crumbs
	show_login()
	dev_check("今天還沒簽到會跳出簽到視窗", opt_layer.visible and login_pending())
	claim_login()
	await frames(3)
	dev_check("第七天簽到領 500 金幣和 30 屑屑", prof.coins == c0 + 500 and prof.crumbs == cr0 + 30 and prof.login.n == 7 and not login_pending() and not opt_layer.visible)
	# 成就
	c0 = prof.coins
	dev_check("贏過就達成「開張大吉」", ach_ready() >= 1 and stat_value("wins") >= 1)
	claim_ach("win1")
	claim_ach("win1")
	await frames(3)
	dev_check("成就獎勵只能領一次", prof.ach.has("win1") and prof.coins == c0 + 100)
	render_records()
	await frames(2)
	dev_check("夜市紀錄打得開", screen == "records")
	# 進度資料存檔讀檔
	var snap = JSON.parse_string(JSON.stringify(prof))
	var keep_cr: int = prof.crumbs
	prof = new_profile()
	load_extras(snap)
	dev_check("進度資料存得回來", prof.crumbs == keep_cr and prof.fancy.cards.has(fid) and prof.fancy.heroes.has("chicken") and prof.ach.has("win1")
		and prof.quests.list.size() == 3 and hero_lv("chicken").lv == 2 and prof.login.n == 7)
	prof = new_profile()
	load_extras({crumbs = "x", fancy = 3, opt = {music = "loud", fast = 1}, quests = {list = [{id = "nope"}, 5]}, stats = [], ach = 5, hero_xp = {nobody = 9}})
	dev_check("壞掉的進度資料不會讓遊戲壞掉", prof.crumbs == 0 and prof.quests.list.is_empty() and is_equal_approx(float(prof.opt.music), 0.6)
		and prof.opt.fast == false and prof.hero_xp.is_empty())
	meta_on = false
	# 設定
	show_options()
	dev_check("設定視窗打得開", opt_layer.visible)
	_opt_step("music", -1)
	_opt_toggle("shake")
	await frames(3)
	dev_check("設定可以調音量、關震動", is_equal_approx(float(prof.opt.music), 0.5) and is_equal_approx(audio.music_vol, 0.5) and prof.opt.shake == false)
	close_options()
	await frames(2)
	prof.opt.shake = true
	# 拖曳攻擊
	new_game("chicken", "tofu")
	while G.first != 0:
		new_game("chicken", "tofu")
	await dev_click(o + Vector2(640, 552))
	await dev_wait_idle()
	var dp := P(0)
	var de := P(1)
	var da := mk_minion("cat", 0)
	da.sick = false
	dp.board = [da]
	de.board = []
	dp.coins = 10
	render()
	await frames(2)
	var hp0: int = de.hero.hp
	var a_pos := dev_center(da.uid)
	var t_pos := dev_center(de.hero.uid)
	await dev_mouse(a_pos)
	await dev_mouse(a_pos, true)
	for i in 6:
		await dev_mouse(a_pos.lerp(t_pos, (i + 1) / 6.0))
	await frames(2)
	dev_check("按住手下拖曳會瞄準目標", sel.get("type", "") == "minion" and hover_uid == de.hero.uid)
	await dev_mouse(t_pos, false)
	await dev_wait_idle()
	dev_check("拖到敵方英雄身上放開就攻擊", de.hero.hp == hp0 - da.atk and sel.is_empty())
	hp0 = de.hero.hp
	var pw_pos: Vector2 = power_node.global_position + power_node.size / 2
	await dev_mouse(pw_pos)
	await dev_mouse(pw_pos, true)
	for i in 6:
		await dev_mouse(pw_pos.lerp(t_pos, (i + 1) / 6.0))
	await dev_mouse(t_pos, false)
	await dev_wait_idle()
	dev_check("攤販能力也可以拖到目標上放開", de.hero.hp == hp0 - 1 and dp.power_used)
	da.attacks_left = 1
	render()
	await frames(2)
	hp0 = de.hero.hp
	a_pos = dev_center(da.uid)
	var empty_pos: Vector2 = o + Vector2(240, 560)
	await dev_mouse(a_pos)
	await dev_mouse(a_pos, true)
	for i in 6:
		await dev_mouse(a_pos.lerp(empty_pos, (i + 1) / 6.0))
	await dev_mouse(empty_pos, false)
	await frames(3)
	dev_check("拖到空的地方放開就取消", sel.is_empty() and de.hero.hp == hp0 and da.attacks_left == 1)
	await dev_click(dev_center(da.uid))
	dev_check("點一下還是可以選取攻擊者", sel.get("type", "") == "minion")
	await dev_click(dev_center(da.uid))
	dev_check("再點一下取消選取", sel.is_empty())
	# 喊話
	speed = 1.0
	var bubbles := func() -> int:   # 只數對話泡泡（z_index 25），別的特效剛好消失也不會誤判
		return fx.get_children().filter(func(n: Node) -> bool: return n is Control and n.z_index == 25 and not n.is_queued_for_deletion()).size()
	var kids: int = bubbles.call()
	emote_ms = 0
	do_emote("hi")
	await frames(3)
	dev_check("喊話會冒出對話泡泡", bubbles.call() > kids)
	# 傳說卡的登場秀演得完
	busy = false
	dp.hand = [{uid = next_uid(), id = "dragon"}]
	dp.coins = 10
	var bn: int = dp.board.size()
	await play_card(0, dp.hand[0].uid, null)
	dev_check("傳說卡登場秀演完後手下在場上", dp.board.size() == bn + 1 and dp.board[-1].id == "dragon")
	speed = 0.05
	show_start()
	prof = keep_prof


## 卡包封面、動態卡面的動畫圖、今日特別場、收攤的夜市巡迴、新手提示、對戰小統計的自動測試。
func dev_uitest_modes() -> void:
	var keep_prof: Dictionary = prof
	prof = new_profile()
	show_start()
	speed = 0.05
	sim = true
	var o := stage.global_position
	# 卡包封面
	dev_check("每款卡包封面都有圖", art_tex("pack/body") != null
		and DB.PACK_COVERS.all(func(c: Dictionary) -> bool: return ResourceLoader.exists("res://art/pack/%s.png" % c.id)))
	dev_check("封面：基本包是憨燈籠，名字有「攤」的是小吃攤，有指定就照指定的",
		DB.cover_of(DB.SERIES[0]) == "lantern" and DB.cover_of({id = "s_x", name = "經典攤位"}) == "stall"
		and DB.cover_of({id = "s_x", name = "經典攤位", cover = "ice"}) == "ice" and DB.is_cover(DB.cover_of({id = "s_zz", name = "新系列"})))
	render_shop()
	await frames(2)
	dev_check("夜市服務處畫得出卡包封面", screen == "shop" and anim_cache.get("pack/lantern") != null)
	# 動態卡面：每張圖都有動畫，而且真的會換格
	var no_anim: Array = []
	for id in DB.CARDS:
		if art_tex(str(id)) != null and anim_tex(str(id)) == null:
			no_anim.append(str(id))
	for hid in DB.HEROES:
		if anim_tex("hero_" + str(hid)) == null or anim_tex(str(DB.HEROES[hid].power.get("img", ""))) == null:
			no_anim.append(str(hid))
	if not no_anim.is_empty():
		print("沒有動畫圖：", no_anim)
	dev_check("每張有圖的卡、每位攤販和攤販能力都有動畫圖", no_anim.is_empty())
	var at := anim_tex("pearl")
	var r0: Rect2 = at.region
	await pause(0.3)
	dev_check("動畫圖會自己換格", at.region != r0 and at.region.size == Vector2(32, 32))
	# 今日特別場
	var days := {}
	for d in 7:
		days[META.daily_rule("2026-12-%02d" % (10 + d))] = true
	dev_check("特別規則七條輪流，連續七天都不一樣", days.size() == META.RULES.size())
	new_game("chicken", "tofu", [], [], 0, 0, 1, {rules = ["feast", "rich", "spicy", "sturdy"], mode = "special"})
	dev_check("吃到飽：雙方攤販 40 點生命", P(0).hero.hp == 40 and P(1).hero.max_hp == 40 and str(G.mode) == "special")
	var rm := mk_minion("lil", 1)
	dev_check("加辣之夜＋加量不加價：手下上場 +1 攻擊、+2 生命", rm.atk == 2 and rm.hp == 3 and rm.max_hp == 3)
	G.first = 0
	confirm_mulligan()
	await dev_wait_idle()
	dev_check("財神到：第一回合就有 3 枚銅板", P(0).max_coins == 3 and P(0).coins == 3)
	dev_check("對戰畫面左上角寫著這一局的特別規則", mode_lbl.visible and mode_lbl.text.contains("財神到"))
	meta_on = true
	prof.first_win = META.today()
	var c0: int = prof.coins
	var cr0: int = int(prof.crumbs)
	P(1).hero.hp = 0
	check_over()
	dev_check("今日特別場首勝有加碼", prof.special_day == META.today() and int(prof.stats.special_wins) == 1
		and prof.coins == c0 + int(LEVELS[1].win) + int(META.SPECIAL_BONUS.coins) and int(prof.crumbs) == cr0 + int(META.SPECIAL_BONUS.crumbs))
	meta_on = false
	new_game("chicken", "tofu", [], [], 0, 0, 1, {rules = ["crowd", "redpack", "rush"], mode = "special"})
	dev_check("趕場：雙方攤販 20 點生命", P(0).hero.hp == 20 and P(1).hero.hp == 20)
	G.first = 0
	var h0: int = P(0).hand.size()
	confirm_mulligan()
	await dev_wait_idle()
	dev_check("人擠人＋發紅包：回合開始多抽一張、多一個紅包", P(0).hand.size() == h0 + 3
		and P(0).hand.filter(func(c: Dictionary) -> bool: return c.id == "coin").size() == 1)
	show_start()
	my_hero = "chicken"
	dev_check("電腦對手不會挑到跟玩家同一位攤販", other_heroes("chicken").size() == DB.HEROES.size() - 1 and not other_heroes("chicken").has("chicken"))
	prof.coins = 300
	render_menu()
	await dev_click(o + Vector2(640, MENU_Y + MENU_STEP + 35))
	dev_check("主選單的「特殊模式對戰」打得開", screen == "special")
	# 夜市巡迴收攤了（跟無盡夜市車輪戰太像）
	var sp_text: String = dev_texts(start_layer)
	dev_check("特殊模式對戰裡沒有「夜市巡迴」了，剩黑白切、車輪戰、戰役三個", not sp_text.contains("巡迴") and sp_text.contains("夜市黑白切")
		and sp_text.contains("無盡夜市車輪戰") and sp_text.contains("明星夜市戰役"))
	await shot(OS.get_user_data_dir() + "/uitest_special3.png")
	show_start()
	dev_check("每日任務和成就裡沒有巡迴的項目", not META.QUESTS.has("tour2") and not META.QUESTS.values().any(func(q: Dictionary) -> bool: return str(q.text).contains("巡迴"))
		and not META.ACHS.any(func(a: Dictionary) -> bool: return str(a.text).contains("巡迴")))
	prof = new_profile()
	menu_note = ""
	load_extras({tour = {on = true, hero = "chicken", stage = 3, ask = true, foes = ["boba", "tofu", "ice", "goldfish", "wok", "boba", "tofu", "ice"], boons = {hp = 2}, pick = []}})
	dev_check("舊存檔有一趟巡迴打到一半（過了三攤）：退還累積的 600 金幣，主畫面會說一聲", prof.coins == 1000 + 600 and not prof.has("tour") and menu_note.contains("退還 600"))
	var after = JSON.parse_string(JSON.stringify(prof))
	prof = new_profile()
	menu_note = ""
	apply_profile(after)
	dev_check("存起來再讀：不會再退一次", prof.coins == 1600 and menu_note == "")
	prof = new_profile()
	load_extras({tour = {on = true, hero = "chicken", stage = 0}})
	dev_check("還沒過任何一攤的：退還 500 入場費", prof.coins == 1500)
	prof = new_profile()
	menu_note = ""
	load_extras({tour = {on = false, hero = "chicken", stage = 5}, tips = 3, special_day = 7})
	dev_check("沒有在巡迴的舊存檔：不退錢，壞掉的資料也不會讓遊戲壞掉", prof.coins == 1000 and menu_note == "" and prof.tips.is_empty())
	load_extras({tour = "x", stats = {tour_clears = 1}, ach = {tour = true, tour3 = true, win10 = true}})
	dev_check("以前完成過巡迴的人：絕版稱號「巡迴霸主」還在；拿掉的成就不算在領過的裡面", title_have(META.title("tour")) and prof.coins == 1000
		and not prof.ach.has("tour") and not prof.ach.has("tour3") and prof.ach.size() <= 1)
	prof.stats.tour_clears = 0
	opt_layer.visible = false
	rec_tab = "titles"
	render_records()
	await frames(2)
	var all_t: String = ""
	for pg in 12:
		rec_page = pg
		render_records()
		await frames(1)
		all_t += dev_texts(start_layer)
	rec_page = 0
	dev_check("沒拿到的人在稱號清單裡看不到絕版稱號", not title_have(META.title("tour")) and not all_t.contains("巡迴霸主") and all_t.contains("夜市傳奇"))
	show_start()
	prof = new_profile()
	menu_note = ""
	# 新手提示、牌庫清單、對戰小統計
	new_game("chicken", "tofu")
	G.first = 0
	confirm_mulligan()
	await dev_wait_idle()
	sim = false
	P(0).coins = 10
	render()
	dev_check("第一次玩：左下角提示怎麼出牌", coach_lbl.visible and coach_lbl.text.contains("拖到場上"))
	var pc = null
	for c in P(0).hand:
		if DB.CARDS[c.id].type == "minion" and why_unplayable(0, c.uid) == "":
			pc = c
			break
	if pc != null:
		await play_card(0, pc.uid, null)
	render()
	dev_check("出過一次牌就不再提示出牌，改提示下一件事", pc != null and prof.tips.has("play") and coach_lbl.visible and not coach_lbl.text.contains("拖到場上"))
	show_deck_tip()
	dev_check("牌庫清單列得出還剩哪些牌", deck_tip.visible and deck_tip.get_child_count() > 3)
	var real_deck: Array = P(0).deck
	var shell: Array = []
	shell.resize(real_deck.size())
	P(0).deck = shell
	show_deck_tip()
	dev_check("連線加入的一方牌庫只有張數，清單不會出錯", deck_tip.visible and deck_tip.get_child_count() == 3)
	P(0).deck = real_deck
	hide_deck_tip()
	sim = true
	G.tally = [{}, {}]
	var tm = summon(0, "lil")
	tm.sick = false
	tm.atk = 3
	G.active = 0
	await attack(tm, P(1).hero)
	dev_check("對戰小統計：記下對攤販的傷害、最大的一擊和最佳員工", int(G.tally[0].get("face", 0)) == 3 and int(G.tally[0].get("big", 0)) == 3
		and int(G.tally[0].get("by", {}).get("lil", 0)) == 3)
	show_start()
	open_editor("chicken")
	await frames(2)
	dev_check("編牌組的畫面（含銅板曲線）畫得出來", screen == "editor")
	show_start()
	# 編牌組右邊的清單：每一列要夠高，點一列就拿掉那一張
	prof = new_profile()
	open_editor("chicken")
	await frames(2)
	var short_rows: Array = deck_rows.values().filter(func(r: Rect2) -> bool: return r.size.y < 50.0)
	dev_check("牌組清單：基本牌組（15 種）每一列至少 50 高（原本最高 25）", deck_rows.size() == 15 and short_rows.is_empty())
	var row_r: Rect2 = deck_rows["cat"]
	await dev_click(o + row_r.get_center())
	dev_check("牌組清單：點一列就拿掉那一張，別的牌沒動", prof.decks.chicken.count("cat") == 1 and prof.decks.chicken.size() == 29)
	var many: Array = []
	for id in DB.pool("neutral") + DB.pool("chicken"):
		if many.size() < DB.DECK_SIZE:
			many.append(id)
			prof.cards[id] = 2
	prof.decks.chicken = many
	render_editor()
	await frames(2)
	var rects: Array = deck_rows.values()
	var bad_rows := 0
	for i in rects.size():
		var ra: Rect2 = rects[i]
		if ra.size.y < 27.0 or ra.end.y > 660.0 or ra.position.x < 944.0 or ra.end.x > 1266.0:
			bad_rows += 1
		for j in range(i + 1, rects.size()):
			if ra.intersects(rects[j]):
				bad_rows += 1
	dev_check("牌組清單：30 張都不一樣時每一列還有 27 高，不重疊、不超出框", rects.size() == DB.DECK_SIZE and bad_rows == 0)
	show_start()
	# 新手教學
	await dev_uitest_tut()
	show_start()
	prof = keep_prof
	# 卡名太長會自動縮小，不超出卡面
	var wide: Array = []
	for id in DB.CARDS:
		for kk in [1.0, GRID_K, 1.7]:
			var nm: String = DB.CARDS[id].name
			if card_name_width(nm, card_name_size(nm, kk)) > 118.0 * kk:
				wide.append(nm)
	dev_check("卡名：每一張卡的名字都放得進卡面", wide.is_empty())
	var long_card: Dictionary = DB.CARDS["pearl"].duplicate(true)
	long_card.name = "一二三四五六七八九十"
	DB.CARDS["t_longname"] = long_card
	var centered := true
	for kk in [1.0, GRID_K, 1.7]:
		var probe := make_card("t_longname", kk)
		for ch in probe.get_children():
			if ch is Label and ch.text == long_card.name and (ch.size.x > probe.size.x + 0.5 or absf(ch.position.x) > 0.5):
				centered = false
		probe.free()
	DB.CARDS.erase("t_longname")
	dev_check("卡名：名字很長的卡，名字還是置中、不超出卡面", centered)
	dev_check("卡名：九個字的名字會縮小，四個字的維持原本大小", card_name_size("一二三四五六七八九", 1.0) < 14 and card_name_size("一二三四", 1.0) == 14)
	dev_check("卡名：再長也不會小於最小字級", card_name_size("一二三四五六七八九十一二三四五六七八九十", 1.0) == 8)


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
	await dev_click(o + Vector2(640, MENU_Y + 2 * MENU_STEP + 35))
	dev_check("主選單可以進夜市備攤", screen == "prep")
	await dev_click(o + Vector2(328, 280))
	dev_check("夜市備攤點攤販卡不會換出戰攤販（開打前才選）", my_hero == "chicken" and screen == "prep")
	my_hero = str(DB.HEROES.keys()[1])   # 後面的測試沿用第二位攤販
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
	await dev_click(o + Vector2(640, MENU_Y + 3 * MENU_STEP + 35))
	dev_check("主選單可以進夜市服務處", screen == "shop")
	var cards_before := 0
	for id in prof.cards:
		cards_before += owned(id)
	await dev_click(o + Vector2(1109, 434))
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
	await dev_click(o + Vector2(640, MENU_Y + 35))
	dev_check("主選單的「一般對戰」打得開", screen == "normal")
	await dev_click(o + Vector2(390, 347))
	dev_check("按電腦對戰會先選出戰的攤販和牌組", screen == "pick" and pick_next == "solo" and start_layer.visible)
	await dev_click(o + Vector2(640, PICK_GO_Y + 35))
	dev_check("選好攤販按下一步才選難度", screen == "solo" and start_layer.visible)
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
		and range(20).all(func(_i: int) -> bool:   # 領域卡是另外多的一張，可能剛好也是強卡
			return (strong_n.call(ai_deck("tofu", sd, LV_HARD)) - HARD_EXTRA) in [0, 1] and (strong_n.call(ai_deck("tofu", sd, LV_BOSS)) - strong_n.call(DB.deck_of("tofu"))) in [0, 1]))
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
			kw = ["taunt", "fly", "poison"], battlecry = [{op = "damage_target", n = 2.0}], deathrattle = [{op = "destroy_target"}]},
		{id = "c_test2", series = "s_test", name = "測試術", type = "spell", cost = 1.0, rar = 1.0, cls = "boba",
			play = [{op = "draw", n = 2.0}, {op = "nonsense"}, {op = "damage_enemy_hero", n = 99.0}]},
		{id = "c_bad", name = "壞掉的法術", type = "spell", cost = 1.0, rar = 0.0},
		{id = "cat", name = "冒牌野貓", type = "minion", cost = 1.0, atk = 9.0, hp = 9.0, rar = 0.0},
	]})
	var t1: Dictionary = DB.CARDS.get("c_test1", {})
	var t2: Dictionary = DB.CARDS.get("c_test2", {})
	dev_check("自訂卡片會讀進來，有問題的會被跳過", not t1.is_empty() and not t2.is_empty() and not DB.CARDS.has("c_bad") and DB.CARDS.cat.atk == 1 and warn.size() == 2)
	dev_check("自訂卡片的欄位會被檢查和修正", t1.get("kw") == ["taunt", "poison"] and t1.get("target") == "any" and not t1.has("deathrattle")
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
	await dev_click(o + Vector2(929, 220))
	await frames(3)
	dev_check("夜市服務處：點貨架上的卡包就切換系列", DB.open_series().size() == 2 and shop_series == 1 and shelf_packs.size() == 2)
	dev_check("選了卡包，大嘴鳥會介紹它", str(clerk.label.text).contains("測試包"))
	# 服務處的大嘴鳥
	var mood_ok := true
	for mood_k in CLERK_MOODS:
		var ct := art_tex("clerk/" + str(mood_k))
		var mood_rows: int = (int(CLERK_MOODS[mood_k][0]) + ANIM_COLS - 1) / ANIM_COLS
		if ct == null or ct.get_width() != int(CLERK_ART.x) * ANIM_COLS or ct.get_height() != int(CLERK_ART.y) * mood_rows:
			mood_ok = false
	dev_check("大嘴鳥的每種心情都有動畫圖", mood_ok)
	shop_pokes = 0
	var line0: String = clerk.label.text
	await dev_click(o + Vector2(232, 330))
	dev_check("點大嘴鳥，牠會換一句話、換個心情", shop_pokes == 1 and clerk.label.text != line0 and clerk.mood == "happy")
	await dev_click(o + Vector2(232, 330))
	await dev_click(o + Vector2(232, 330))
	dev_check("一直點牠會害羞", clerk.mood == "shy")
	clerk.t0 = anim_tick - 200
	clerk_frame()
	dev_check("心情播完會回到待機", clerk.mood == "idle" and clerk.at.atlas == art_tex("clerk/idle"))
	for poke_i in CLERK_TIPS.size() + 4:
		clerk_poke()
	dev_check("小撇步輪完會從頭再來，不會出錯", shop_pokes == CLERK_TIPS.size() + 7 and str(clerk.label.text) != "")
	await dev_click(o + Vector2(1109, 571))
	await frames(3)
	dev_check("按「抽卡規則」會換成規則說明，大嘴鳥也會講", shop_rules and screen == "shop" and str(clerk.label.text).contains("規則"))
	await dev_click(o + Vector2(1109, 571))
	await frames(3)
	dev_check("再按一次回到卡包介紹", not shop_rules)
	var coins_keep: int = prof.coins
	prof.coins = PACK_COST - 120
	render_shop()
	await frames(2)
	dev_check("金幣不夠：大嘴鳥一進門就說還差多少", clerk.mood == "sorry" and str(clerk.label.text).contains("120"))
	clerk_say("idle", "")
	await dev_click(o + Vector2(1109, 434))
	dev_check("金幣不夠時點抽卡按鈕：不會抽，大嘴鳥會提醒", screen == "shop" and prof.coins == PACK_COST - 120 and str(clerk.label.text).contains("120"))
	prof.coins = PACK_COST * 3
	prof.pity = META.PITY_PACKS - 2
	dev_check("快到保底：大嘴鳥會提醒", str(clerk_greeting()[1]).contains("2 包"))
	prof.pity = 0
	dev_check("平常：大嘴鳥打招呼", clerk_greeting()[0] == "hello" and CLERK_HELLO.has(clerk_greeting()[1]))
	last_pack = [{id = "c_test1", rar = 0, new = true, dust = 0, crumbs = 0}, {id = "c_test2", rar = 1, new = false, dust = 25, crumbs = 1}]
	shop_return()
	await frames(2)
	dev_check("開完卡包回服務處：抽到新卡，大嘴鳥替你開心", screen == "shop" and clerk.mood == "happy" and str(clerk.label.text).contains("1 種新卡"))
	last_pack = [{id = "c_test1", rar = 3, new = true, dust = 0, crumbs = 0}]
	shop_return()
	await frames(2)
	dev_check("抽到傳說以上：大嘴鳥嚇一跳，還會說是哪一張", clerk.mood == "wow" and str(clerk.label.text).contains("測試兵"))
	last_pack = [{id = "c_test1", rar = 0, new = false, dust = 10, crumbs = 1}]
	shop_return()
	await frames(2)
	dev_check("整包都是重複的：大嘴鳥安慰你", clerk.mood == "sorry" and str(clerk.label.text).contains("10 金幣"))
	# 貨架分頁：一排五包，超過就分排
	var many: Array = []
	for many_i in 7:
		many.append(DB.open_series()[many_i % 2])
	shop_series = 0
	draw_shelf(many)
	var first_row: int = shelf_packs.size()
	shop_series = 6
	draw_shelf(many)
	dev_check("貨架一排五包，第二排放剩下的", first_row == 5 and shelf_packs.size() == 2)
	shop_series = 1
	prof.coins = coins_keep
	render_shop()
	await frames(2)
	# 圖鑑：看哪一包抽得到
	var base_rare: String = DB.pool("", "base").filter(func(c: String) -> bool: return DB.rar_of(c) > 0)[0]
	dev_check("卡片在哪一包：基本包的卡在基本包，測試包的卡在測試包", card_packs("c_test1").size() == 1 and card_packs("c_test1")[0].id == "s_test"
		and card_packs(base_rare).size() == 1 and card_packs(base_rare)[0].id == "base")
	for pk_ser in DB.SERIES:
		if pk_ser.id == "s_test":
			pk_ser.base_commons = true
	var common_id: String = DB.base_commons()[0]
	dev_check("系列有借基本包的普通卡：那張卡兩包都抽得到，自己的系列排前面", card_packs(common_id).size() == 2 and card_packs(common_id)[0].id == "base"
		and str(_album_pack_caption(common_id)[0]).contains("等2包") and card_packs(base_rare).size() == 1)
	for pk_ser in DB.SERIES:
		if pk_ser.id == "s_test":
			pk_ser.base_commons = false
	album_packs = false
	open_album("menu")
	await frames(2)
	dev_check("圖鑑平常寫擁有幾張", str(_album_caption("c_test1")[0]) != str(_album_pack_caption("c_test1")[0]) and str(_album_pack_caption("c_test1")[0]) == "測試包")
	await dev_click(o + Vector2(1120, 683))
	await frames(3)
	dev_check("圖鑑按「看哪一包抽得到」會切換", album_packs and screen == "album")
	_album_goto_pack("c_test1")
	await frames(2)
	dev_check("切換後點卡片：去服務處、貨架選好那一包，大嘴鳥會說是哪張卡", screen == "shop" and DB.open_series()[shop_series].id == "s_test"
		and str(clerk.label.text).contains("測試兵"))
	album_packs = false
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
		if nh_cls < 4 or DB.pool(nh_id).size() != 10 or not deck_ready(nh_id) \
				or clean_deck(nh_id, DB.starter_of(nh_id), false).size() != DB.DECK_SIZE \
				or clean_deck(nh_id, DB.deck_of(nh_id), false).size() != DB.DECK_SIZE:
			nh_ok = false
	dev_check("三位新攤販各有 10 張專用卡和排好的基本牌組", nh_ok and DB.HEROES.size() == 6)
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
	dev_check("撈金魚老闆的能力複製對手牌庫裡的一張牌（對手的牌庫不會變少）", nh_me.hand.size() == 1 and nh_foe.deck.size() == nh_deck
		and nh_foe.deck.any(func(c: Dictionary) -> bool: return c.id == nh_me.hand[0].id))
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
	await dev_uitest_animal_kw()
	await dev_uitest_cut()
	dev_uitest_cut_save()
	await dev_uitest_wheel()
	await dev_uitest_account()
	await dev_uitest_ui()
	var tf_bad: Array = []
	for tf_id in DB.CARDS:
		var tf_text := card_text(DB.CARDS[tf_id])
		for tf_k in [1.0, 2.0]:
			if font.get_multiline_string_size(tf_text, HORIZONTAL_ALIGNMENT_CENTER, 108 * tf_k, card_text_size(tf_text, tf_k)).y > 49 * tf_k:
				tf_bad.append(DB.CARDS[tf_id].name)
	if not tf_bad.is_empty():
		print("說明放不下的卡：", tf_bad)
	dev_check("每張卡的說明都放得進說明欄", tf_bad.is_empty())
	await dev_uitest_meta()
	await dev_uitest_modes()
	await dev_uitest_story()
	await dev_uitest_war()
	await dev_uitest_war2()
	await dev_uitest_war3()
	await dev_uitest_war4()
	await dev_uitest_war5()
	await dev_uitest_war6()
	await dev_uitest_war7()
	await dev_uitest_war8()
	await dev_uitest_war9()
	await dev_uitest_war10()
	await dev_uitest_war_route()
	await dev_uitest_books()
	await dev_uitest_dice()   # 要放最後：這一段會把工作室的卡載進來
	await dev_uitest_field()
	await dev_uitest_alley()
	await dev_uitest_toss()
	await dev_uitest_thief()
	await dev_uitest_count()
	await dev_uitest_ghost()
	await dev_uitest_shot()
	await dev_uitest_show()
	await dev_uitest_fun()
	await dev_uitest_pick()
	show_start()


## 測試用：地圖長得對不對（第一排打架、頭目前一排廟口、每一步都往右一排、沒有死路、路不交叉）。
func dev_cut_map_ok(m: Array) -> bool:
	if m.is_empty() or str(m[-1].t) != "boss":
		return false
	var edges := {}
	for i in m.size():
		var n: Dictionary = m[i]
		var col := int(n.c)
		if str(n.t) == "boss":
			continue
		if n.nx.is_empty() or (col == 0 and str(n.t) != "fight") or (col == META.CUT_COLS - 1 and str(n.t) != "shrine"):
			return false
		for j in n.nx:
			if int(m[j].c) != col + 1:
				return false
			edges["%d:%d>%d" % [col, int(n.l), int(m[j].l)]] = true
	for k in edges:
		var parts: PackedStringArray = k.split(":")
		var lr: PackedStringArray = parts[1].split(">")
		if int(lr[0]) != int(lr[1]) and edges.has("%s:%s>%s" % [parts[0], lr[1], lr[0]]):
			return false   # 兩條路交叉
	return true


## 一般對戰／特殊模式對戰的入口、夜市黑白切、攤販專屬加持。
func dev_uitest_cut() -> void:
	var o: Vector2 = stage.global_position
	for n in fx.get_children():   # 上一個測試留下來的飄字，別擋到截圖
		n.queue_free()
	show_start()
	render_menu()
	await frames(2)
	await shot(OS.get_user_data_dir() + "/uitest_menu4.png")
	await dev_click(o + Vector2(640, MENU_Y + 35))
	dev_check("一般對戰：進得去", screen == "normal")
	await shot(OS.get_user_data_dir() + "/uitest_normal.png")
	await dev_click(o + Vector2(890, 347))
	dev_check("一般對戰：按連線對戰先選出戰的攤販和牌組", screen == "pick" and pick_next == "online")
	await dev_click(o + Vector2(640, PICK_GO_Y + 35))
	dev_check("一般對戰：選好攤販，連線對戰打得開", screen == "online")
	await dev_click(o + Vector2(80, 39))
	dev_check("連線對戰按返回回到選攤販", screen == "pick")
	await dev_click(o + Vector2(80, 39))
	dev_check("選攤販按返回回到一般對戰", screen == "normal")
	await dev_click(o + Vector2(80, 39))
	await dev_click(o + Vector2(640, MENU_Y + MENU_STEP + 35))
	await shot(OS.get_user_data_dir() + "/uitest_special.png")
	await dev_click(o + Vector2(1035, 347))
	dev_check("特殊模式對戰裡的「明星夜市戰役」打得開，返回回到特殊模式", screen == "story")
	await dev_click(o + Vector2(80, 39))
	dev_check("攤販踢館按返回回到特殊模式", screen == "special")
	prof.cut.on = false
	prof.coins = 300
	await dev_click(o + Vector2(230, 347))
	dev_check("特殊模式對戰裡的「夜市黑白切」打得開", screen == "cut" and not prof.cut.on)
	await shot(OS.get_user_data_dir() + "/uitest_cut_intro.png")
	await dev_click(o + Vector2(640, 586))
	dev_check("金幣不夠就不能開始黑白切", not prof.cut.on and prof.coins == 300)
	prof.coins = 1000
	var runs0 := int(prof.stats.cut_runs)
	render_cut()
	await dev_click(o + Vector2(640, 586))
	var c: Dictionary = prof.cut
	var hid: String = str(c.hero)
	dev_check("開始黑白切：扣 500，隨機派一位攤販，先出兩張不一樣的卡", c.on and prof.coins == 1000 - META.CUT_FEE and DB.HEROES.has(hid)
		and c.offer.size() == 2 and c.offer[0] != c.offer[1] and DB.usable(c.offer[0], hid) and DB.usable(c.offer[1], hid)
		and int(prof.stats.cut_runs) == runs0 + 1)
	await shot(OS.get_user_data_dir() + "/uitest_cut_draft.png")
	var first: String = c.offer[0]
	await dev_click(o + Vector2(464, 320))
	dev_check("點一張卡就放進牌組，再出下一組", c.deck == [first] and c.offer.size() == 2)
	var over_limit := false
	var bad_card := false
	var legend_n := 0
	for i in 200:
		if c.deck.size() >= DB.DECK_SIZE:
			break
		cut_take(c.offer[i % c.offer.size()])
	for id in c.deck:
		if c.deck.count(id) > DB.limit_of(id):
			over_limit = true
		if not DB.usable(id, hid):
			bad_card = true
		if DB.rar_of(id) >= 3:
			legend_n += 1
	dev_check("挑滿 30 張：牌組不會超過上限、都是這位攤販能用的卡，接著挑加持", c.deck.size() == DB.DECK_SIZE and not over_limit and not bad_card
		and c.offer.is_empty() and c.pick.size() == 2)
	var others_boon := false
	for k in 40:
		for b in META.roll_boons({}, hid, 3):
			if not META.boon_for(str(b), hid):
				others_boon = true
	dev_check("抽加持不會抽到別位攤販的專屬加持", not others_boon)
	render_cut()
	await frames(2)
	await shot(OS.get_user_data_dir() + "/uitest_cut_boons.png")
	var b0: String = c.pick[0]
	await dev_click(o + Vector2(480, 320))
	dev_check("點一個加持就拿到，再出下一組", int(c.boons.get(b0, 0)) == 1 and c.pick.size() == 2)
	cut_boon(c.pick[0])
	cut_boon(c.pick[0])
	dev_check("挑滿三個加持就走進夜市地圖：第一排都是打架攤、頭目前一排都是廟口、路不會交叉", cut_boon_n() == META.CUT_BOONS and c.pick.is_empty()
		and str(c.phase) == "map" and dev_cut_map_ok(c.map) and DB.HEROES.has(str(c.boss)) and str(c.boss) != hid and int(c.hp) == int(c.max_hp))
	var shape_ok := true
	for k in 30:
		if not dev_cut_map_ok(cut_make_map()):
			shape_ok = false
	dev_check("隨機產生 30 張地圖，每一張都走得到頭目", shape_ok)
	render_cut()
	await frames(2)
	await shot(OS.get_user_data_dir() + "/uitest_cut_map.png")
	var start: Array = cut_next_nodes()
	dev_check("一開始可以選第一排的任何一個路口", not start.is_empty() and start.all(func(i: int) -> bool: return int(c.map[i].c) == 0))
	c.hp = 25
	var saved: Dictionary = c.duplicate(true)
	prof.cut = {on = false}
	load_cut(JSON.parse_string(JSON.stringify(saved)))   # 真的轉成存檔的格式再讀（數字會變成小數）
	dev_check("黑白切的進度存檔讀回來還在（地圖、生命、牌組、加持）", prof.cut.on and prof.cut.deck == saved.deck and prof.cut.boons == saved.boons
		and prof.cut.map == saved.map and int(prof.cut.hp) == 25 and str(prof.cut.boss) == str(saved.boss))
	c = prof.cut
	render_cut()
	await frames(2)
	var n0: int = start[0]
	await dev_click(o + cut_node_pos(n0))
	dev_check("點路口就開打：攤販的生命是地圖上帶進來的", not G.is_empty() and str(G.mode) == "cut" and P(0).hero.hp == 25
		and P(0).hero.max_hp == int(c.max_hp) and c.fight and str(P(1).hero_id) == str(c.foe) and str(c.foe) != hid and P(0).boons == c.boons)
	G.first = 0
	confirm_mulligan()
	await dev_wait_idle()
	var ch0 := int(c.change)
	var coins0: int = int(prof.coins)
	P(0).hero.hp = 12
	P(1).hero.hp = 0
	check_over()
	dev_check("打贏一般的打架攤：生命帶著走（再回 4 點）、拿零錢、不發金幣", not c.fight and int(c.hp) == 12 + META.CUT_WIN_HEAL
		and int(c.change) == ch0 + int(META.CUT_ACTS[0].change) and c.on and int(prof.coins) - coins0 < META.CUT_PRIZES[0])
	back_to_cut()
	await frames(2)
	dev_check("打完回到地圖，可以往下一排走", screen == "cut" and cut_next_nodes() == c.map[n0].nx)
	# 小吃攤
	var nxt: int = cut_next_nodes()[0]
	c.map[nxt].t = "shop"
	c.change = 500
	cut_go(nxt)
	await frames(2)
	await shot(OS.get_user_data_dir() + "/uitest_cut_shop.png")
	dev_check("小吃攤擺 5 張卡", screen == "cut" and str(c.node.t) == "shop" and c.node.items.size() == META.CUT_SHOP_CARDS)
	var bi := -1
	for i in c.node.items.size():
		if not cut_full(c.deck, c.node.items[i].id):   # 牌組裡已經有領域卡時，也不能再買領域卡
			bi = i
			break
	if bi < 0:   # 五張剛好都放滿了（很少見）：換一張牌組裡沒有的上去
		for id in DB.pool():
			if DB.usable(id, hid) and cut_count(c.deck, id) == 0 and not cut_full(c.deck, id):
				c.node.items[0] = {id = id, price = 30, sold = false}
				bi = 0
				break
	var it: Dictionary = c.node.items[bi]
	var ch1 := int(c.change)
	cut_buy(bi)
	dev_check("牌組滿 30 張時買卡，要先選一張換掉", str(c.node.mode) == "swap" and c.deck.size() == DB.DECK_SIZE and int(c.change) == ch1)
	render_cut()
	await frames(1)
	var out_id: String = ""
	for id in c.deck:
		if DB.base_of(id) != it.id:
			out_id = id
			break
	cut_swap(out_id)
	dev_check("換好了：還是 30 張、扣零錢、那張卡標成已經買了", c.deck.size() == DB.DECK_SIZE and c.deck.has(it.id) and int(c.change) == ch1 - int(it.price) and it.sold)
	cut_remove_start()
	var ch2 := int(c.change)
	cut_remove(str(c.deck[1]))
	dev_check("刪一張卡：牌組 29 張、扣 40 零錢、這一攤不能再刪", c.deck.size() == DB.DECK_SIZE - 1 and int(c.change) == ch2 - META.CUT_REMOVE and c.node.rm)
	cut_leave()
	dev_check("離開小吃攤回到地圖", c.node.is_empty() and not cut_next_nodes().is_empty())
	# 備料市集
	var mid := ""
	for id in c.deck:
		if DB.CARDS[id].type == "minion" and not DB.is_up(id) and int(DB.CARDS[id].cost) > 0 and not DB.free_kw(id).is_empty() \
				and art_tex(id) != null:   # 測試用的自訂卡沒有圖，別挑到
			mid = id
			break
	nxt = cut_next_nodes()[0]
	c.map[nxt].t = "upgrade"
	cut_go(nxt)
	var sig0 := DB.signature()
	cut_up_pick(mid)
	await frames(2)
	await shot(OS.get_user_data_dir() + "/uitest_cut_upgrade.png")
	var kinds: Array = DB.up_kinds(mid, str(c.node.kw))
	dev_check("備料市集：手下升級有三種可以選（便宜、加量、多一個特性）", kinds.size() == 3 and kinds.has("cost") and kinds.has("more")
		and str(kinds[2]).begins_with("kw_"))
	var ch3 := int(c.change)
	cut_upgrade(mid, "more")
	var uid := mid + "~more"
	dev_check("升級成加量版：+1/+1、名字多一個＋、扣零錢", c.deck.has(uid) and int(DB.CARDS[uid].atk) == int(DB.CARDS[mid].atk) + 1
		and int(DB.CARDS[uid].hp) == int(DB.CARDS[mid].hp) + 1 and str(DB.CARDS[uid].name).ends_with("＋") and int(c.change) == ch3 - META.CUT_UP)
	var no_quest := true
	for i in 60:
		for id in cut_roll_cards("ice", [], 4):
			no_quest = no_quest and str(DB.CARDS[id].type) != "quest"
	dev_check("黑白切選牌和攤子上不會出現任務卡", no_quest)
	dev_check("升級過的卡不會跑進卡包和圖鑑，連線用的卡牌指紋也不變", not DB.pool().has(uid) and DB.signature() == sig0)
	dev_check("升級過的卡用原本那張的圖", art_tex(uid) == art_tex(mid) and art_tex(mid) != null)
	var cheap: String = DB.upgrade(mid, "cost")
	var kwid: String = DB.upgrade(mid, str(kinds[2]))
	dev_check("便宜一點：費用 −1；多一個特性：卡上多一個特性", int(DB.CARDS[cheap].cost) == int(DB.CARDS[mid].cost) - 1
		and DB.CARDS[kwid].kw.has(str(kinds[2]).substr(3)))
	var t1: Array = DB._bump_text("造成 2 點傷害，再抽一張牌。", 2, 3, 0)
	var t2: Array = DB._bump_text(t1[0], 1, 2, t1[1])
	dev_check("法術加量：說明裡的數字跟著改（國字也會改）", str(t2[0]) == "造成 3 點傷害，再抽 2 張牌。")
	cut_leave()
	# 廟口
	nxt = cut_next_nodes()[0]
	c.map[nxt].t = "shrine"
	cut_go(nxt)
	c.hp = 10
	render_cut()
	await frames(2)
	await shot(OS.get_user_data_dir() + "/uitest_cut_shrine.png")
	cut_shrine_heal()
	dev_check("廟口求平安：回生命上限的三成半", int(c.hp) == mini(int(c.max_hp), 10 + ceili(int(c.max_hp) * META.CUT_SHRINE_HEAL)) and c.node.is_empty())
	# 神秘攤：算命仙
	nxt = cut_next_nodes()[0]
	c.map[nxt].t = "event"
	cut_go(nxt)
	c.node.ev = "fortune"
	render_cut()
	await frames(2)
	await shot(OS.get_user_data_dir() + "/uitest_cut_event.png")
	cut_event(0)
	dev_check("算命仙：下一場對手少 10 點生命、你起手少一張", int(c.next.foe_hp) == -10 and int(c.next.my_cards) == -1 and c.node.done)
	cut_leave()
	c.boons = {}
	nxt = cut_next_nodes()[0]
	c.map[nxt].t = "fight"
	cut_go(nxt)
	var stg: Dictionary = META.cut_foe_stage(0, int(c.map[nxt].c))
	dev_check("下一場套用算命的結果", P(1).hero.hp == 30 + int(stg.hp) - 10 and P(0).hand.size() == (3 if G.first == 0 else 4) - 1)
	P(1).hero.hp = 0
	check_over()
	dev_check("打完這一場，算命的效果就用掉了", c.next.is_empty() and not c.fight)
	back_to_cut()
	# 頭目攤
	var last_col := -1
	for i in c.map.size():
		if int(c.map[i].c) == META.CUT_COLS - 1:
			last_col = i
			break
	c.at = last_col
	c.path.append(last_col)
	var boss_i: int = c.map.size() - 1
	cut_go(boss_i)
	dev_check("頭目攤：對手是這一段的頭目", str(P(1).hero_id) == str(c.boss) and c.fight and str(c.map[boss_i].t) == "boss")
	var coin1: int = int(prof.coins)
	P(0).hero.hp = 5
	P(1).hero.hp = 0
	check_over()
	dev_check("打倒頭目：+500 金幣、生命回滿、換新地圖進下一段、挑一個加持", int(c.act) == 1 and int(prof.coins) >= coin1 + 500 and int(prof.coins) < coin1 + 1500
		and int(c.hp) == int(c.max_hp) and c.pick.size() == 2 and str(c.why) == "boss" and int(c.at) == -1 and c.path.is_empty())
	back_to_cut()
	await frames(2)
	cut_boon(str(c.pick[0]))
	# 第二段的頭目：+1500；第三段的頭目：+3500、全破
	c.act = 1
	for i in c.map.size():
		if int(c.map[i].c) == META.CUT_COLS - 1:
			c.at = i
			break
	cut_go(c.map.size() - 1)
	coin1 = int(prof.coins)
	P(1).hero.hp = 0
	check_over()
	dev_check("打倒第二段的頭目：+1500 金幣", int(c.act) == 2 and int(prof.coins) >= coin1 + 1500 and int(prof.coins) < coin1 + 3500)
	back_to_cut()
	await frames(2)
	cut_boon(str(c.pick[0]))
	for i in c.map.size():
		if int(c.map[i].c) == META.CUT_COLS - 1:
			c.at = i
			break
	cut_go(c.map.size() - 1)
	dev_check("第三段的頭目是夜市霸主（最難的電腦）", game_level() == LV_BOSS)
	var cr0 := int(prof.crumbs)
	var cl0 := int(prof.stats.cut_clears)
	coin1 = int(prof.coins)
	P(1).hero.hp = 0
	check_over()
	dev_check("三段全破：+3500 金幣和 60 屑屑，挑戰結束", not prof.cut.on and int(prof.coins) >= coin1 + 3500 and int(prof.stats.cut_clears) == cl0 + 1
		and int(prof.crumbs) >= cr0 + META.CUT_CLEAR_CRUMBS)
	back_to_cut()
	# 輸了
	prof.coins = 1000
	cut_begin()
	while prof.cut.on and str(prof.cut.phase) == "draft":
		cut_take(str(prof.cut.offer[0]))
	while not prof.cut.pick.is_empty():
		cut_boon(str(prof.cut.pick[0]))
	c = prof.cut
	var n1: int = cut_next_nodes()[0]
	cut_go(n1)
	G.first = 0
	confirm_mulligan()
	await dev_wait_idle()
	P(0).hero.hp = 0
	check_over()
	dev_check("輸了一場：挑戰結束，記下最遠走到第幾個路口", not prof.cut.on and int(prof.stats.cut_best) >= 1)
	back_to_cut()
	await frames(2)
	dev_check("結束後回到黑白切的說明畫面，顯示上次的成績", screen == "cut" and cut_note != "")
	new_game("chicken", "boba", [], [], 0, 0, 1, {})
	dev_check("升級過的卡在對戰裡也是加量版", mk_minion(uid, 0).atk == int(DB.CARDS[mid].atk) + 1 and mk_minion(uid, 0).hp == int(DB.CARDS[mid].hp) + 1)
	# 攤販專屬加持
	new_game("chicken", "boba", [], [], 0, 0, 1, {boons = {ck_oil = 1, ck_spell = 1}})
	dev_check("大火快炸：彈油變成 2 點傷害；老油條：法術傷害 +1", int(power_of(0).eff.n) == 2 and power_of(0).text.contains("2")
		and int(DB.HEROES.chicken.power.eff.n) == 1 and sdmg(0, 3) == 4 and sdmg(1, 3) == 3)
	new_game("ice", "boba", [], [], 0, 0, 1, {boons = {ic_cheap = 1, ic_brick = 1}})
	var fz := mk_minion("steak", 1)
	P(1).board = [fz]
	freeze(fz)
	damage(fz, 2)
	dev_check("冰鎮特價：冰鎮少 1 枚銅板；冰磚：凍住的敵人多受 1 點傷害", int(power_of(0).cost) == int(DB.HEROES.ice.power.cost) - 1
		and fz.hp == DB.CARDS.steak.hp - 3)
	new_game("boba", "ice", [], [], 0, 0, 1, {boons = {bb_sweet = 1, bb_pearl = 1}})
	dev_check("全糖：自己的珍珠 +1/+1，對手的不會；加量不加價：一次兩顆", mk_minion("pearl", 0).atk == 2 and mk_minion("pearl", 0).hp == 2
		and mk_minion("pearl", 1).atk == 1 and int(power_of(0).eff.count) == 2)
	new_game("tofu", "ice", [], [], 0, 0, 1, {boons = {tf_soup = 1, tf_taunt = 1}})
	G.active = 0
	var hurt := mk_minion("steak", 0)
	hurt.hp -= 3
	P(0).board = [hurt]
	await end_turn(0)
	dev_check("阿嬤的湯：回合結束時自己的手下回 2 點；老主顧：擋路手下生命 +2", hurt.hp == DB.CARDS.steak.hp - 1
		and mk_minion("egg", 0).hp == DB.CARDS.egg.hp + 2)
	new_game("wok", "ice", [], [], 0, 0, 1, {boons = {wk_lid = 1, wk_fire = 1}})
	G.active = 0
	P(0).coins = 10
	var lid := mk_minion("corn", 0)
	P(0).board = [lid]
	await use_power(0, lid)
	dev_check("熱鍋蓋：蓋鍋蓋也讓手下攻擊力 +1；大火快炒：衝衝衝手下攻擊力 +1", lid.shield and lid.atk == DB.CARDS.corn.atk + 1
		and mk_minion("cat", 0).atk == DB.CARDS.cat.atk + 1)
	show_start()


## 動物特性：躲攤下、有毒、吸血、九條命。
func dev_uitest_animal_kw() -> void:
	new_game("chicken", "boba")
	mull_layer.visible = false
	G.phase = "play"
	G.active = 0
	var me := P(0)
	var foe := P(1)
	me.coins = 30
	var hid := mk_minion("cat", 1)
	hid.stealth = true
	var wall := mk_minion("egg", 1)
	wall.stealth = true
	foe.board = [hid, wall]
	dev_check("躲攤下的敵人攻擊不到、指定不到（躲起來的擋路也不用先打）", uids(attack_targets(0)) == [foe.hero.uid]
		and uids(valid_targets(0, "enemy")) == [foe.hero.uid] and valid_targets(0, "enemy_minion").is_empty())
	dev_check("自己的躲攤下手下還是可以指定", valid_targets(1, "friendly_minion").size() == 2)
	render()
	await shot(OS.get_user_data_dir() + "/uitest_stealth.png")
	run_effect([{op = "damage_enemy_minions", n = 1}], 0, null, null)
	await resolve_deaths()
	dev_check("範圍傷害打得到躲攤下的手下，打到也繼續躲著", foe.board.size() == 1 and wall.hp == 3 and wall.stealth)
	wall.sick = false
	G.active = 1
	await attack(wall, me.hero)
	G.active = 0
	dev_check("躲攤下的手下出手攻擊後現身", not wall.stealth and uids(attack_targets(0)) == [wall.uid])
	var snake := mk_minion("cat", 0)
	snake.poison = true
	snake.sick = false
	me.board = [snake]
	await attack(snake, wall)
	dev_check("有毒：攻擊打到就毒死對方", foe.board.is_empty())
	var lid := mk_minion("egg", 1)
	lid.shield = true
	foe.board = [lid]
	var toad := mk_minion("steak", 0)
	toad.poison = true
	me.board = [toad]
	run_effect([{op = "damage_target", n = 1}], 0, toad, lid)
	var lid_hp: int = lid.hp
	run_effect([{op = "damage_target", n = 1}], 0, toad, lid)
	await resolve_deaths()
	dev_check("有毒：鍋蓋擋得住；效果造成的傷害也會毒死", lid_hp == 4 and foe.board.is_empty())
	run_effect([{op = "damage_target", n = 1}], 0, null, foe.hero)
	dev_check("有毒不會毒死英雄", foe.hero.hp > 0)
	me.hero.hp = 15
	var bat := mk_minion("steak", 0)
	bat.lifesteal = true
	bat.atk = 3
	bat.sick = false
	me.board = [bat]
	await attack(bat, foe.hero)
	dev_check("吸血：攻擊造成多少傷害就回多少血", me.hero.hp == 18)
	run_effect([{op = "damage_enemy_hero", n = 2}], 0, bat, null)
	dev_check("吸血：效果造成的傷害也回血", me.hero.hp == 20)
	run_effect([{op = "damage_enemy_hero", n = 2}], 0, null, null)
	dev_check("沒有吸血的法術不回血", me.hero.hp == 20)
	var cat9 := mk_minion("steak", 0)
	cat9.reborn = true
	buff(cat9, 2, 2)
	give_shield(cat9)
	me.board = [mk_minion("cat", 0), cat9, mk_minion("cat", 0)]
	destroy(cat9)
	await resolve_deaths()
	var back: Dictionary = me.board[1] if me.board.size() == 3 else {}
	dev_check("九條命：以 1 點生命復活、站回原位，強化和鍋蓋都消失", not back.is_empty() and back.id == "steak" and back.uid != cat9.uid
		and back.hp == 1 and back.max_hp == 1 and back.atk == DB.CARDS.steak.atk and not back.shield and not back.reborn)
	dev_check("九條命用掉後會顯示在卡面說明上", frozen_note(back) == "九條命已經用掉")
	render()
	await shot(OS.get_user_data_dir() + "/uitest_reborn.png")
	destroy(back)
	await resolve_deaths()
	dev_check("九條命只有一次", me.board.size() == 2)
	me.board = []
	for i in MAX_BOARD:
		me.board.append(mk_minion("cat", 0))
	me.board[0].reborn = true
	foe.board = [mk_minion("cat", 1)]
	foe.board[0].reborn = true
	foe.board[0].poison = true
	var ai_pick = ai_pick_attack(0)
	dev_check("電腦會攻擊、九條命和有毒的手下也算得出來", ai_pick != null)
	G.active = -1


## 關掉遊戲再打開：把黑白切的進度轉成存檔的文字再讀回來。回傳讀回來的和原本的一不一樣（型別也要一樣）。
func dev_cut_reopen() -> bool:
	var before: Dictionary = prof.cut.duplicate(true)
	prof.cut = {on = false}
	load_cut(JSON.parse_string(JSON.stringify(before)))
	return JSON.stringify(before) == JSON.stringify(prof.cut)


## 黑白切走到哪裡關掉重開都要能繼續：走完整趟三段地圖，每一步前後都關掉重開一次。
func dev_uitest_cut_save() -> void:
	var old: Dictionary = prof.cut
	cut_sim = true
	var same := true
	var bad: Array = []
	var seen := {}
	var cleared := 0
	for run in 6:
		prof.cut = cut_blank(str(DB.HEROES.keys()[run % DB.HEROES.size()]))
		cut_fix()
		var guard := 0
		while prof.cut.on and guard < 400:
			guard += 1
			var want: Array = cut_next_nodes()
			same = dev_cut_reopen() and same
			var c: Dictionary = prof.cut
			var now: Array = cut_next_nodes()
			if not c.on or now != want:
				bad.append("第 %d 段第 %d 個路口：%s → %s" % [int(c.get("act", 0)) + 1, int(c.get("floor", 0)), want, now])
				break
			if str(c.phase) == "draft":
				cut_take(c.offer[0])
			elif not c.pick.is_empty():
				seen["pick"] = true
				cut_boon(c.pick[0])
			elif c.fight:
				seen[str(c.map[int(c.at)].t)] = true
				cut_after_fight("win", 20, [])
			elif not c.node.is_empty():
				seen[str(c.node.t)] = true
				match str(c.node.t):
					"shop":
						c.change = 500
						cut_buy(0)
						same = dev_cut_reopen() and same
						if str(prof.cut.node.mode) == "swap":
							cut_swap(prof.cut.deck[0])
					"upgrade":
						cut_up_pick(c.deck.filter(func(id: String) -> bool: return not DB.is_up(id))[0])
						same = dev_cut_reopen() and same
						cut_upgrade(str(prof.cut.node.sel), "cost")
					"shrine":
						cut_shrine_heal()
					"event":
						cut_event(0)
						same = dev_cut_reopen() and same
				if prof.cut.pick.is_empty():
					cut_leave()
			elif now.is_empty():
				bad.append("第 %d 段第 %d 個路口沒有路可以走" % [int(c.act) + 1, int(c.floor)])
				break
			else:
				var floor0 := int(c.floor)
				cut_go(now.pick_random())
				if int(c.floor) == floor0:
					bad.append("第 %d 段第 %d 個路口：點了走不過去" % [int(c.act) + 1, floor0])
					break
		if int(prof.cut.get("act", 0)) >= META.CUT_ACTS.size():
			cleared += 1
	cut_sim = false
	prof.cut = old
	for b in bad:
		print("卡住：", b)
	dev_check("黑白切每一步都關掉重開，六趟都走得完三段（%d 趟）" % cleared, bad.is_empty() and cleared == 6)
	dev_check("每一種路口和挑加持都關掉重開過", seen.size() == 7)
	dev_check("關掉重開後，進度跟原本一模一樣", same)


## 手氣：擲骰子的規則、加點數、耍賴重擲、比點數、電腦怎麼算機率，以及夜市遊戲攤每一種骰子效果。
func dev_uitest_dice() -> void:
	DB.load_custom()
	var pack: Array = DB.pool("", "s_game_stall")
	dev_check("夜市遊戲攤有 38 張卡，圖和動畫都在", pack.filter(func(id: String) -> bool: return not DB.is_field(id)).size() == 38 and pack.all(func(id: String) -> bool:
		return ResourceLoader.exists("res://art/%s.png" % id) and ResourceLoader.exists("res://art/anim/%s.png" % id)))
	var long: Array = []
	for id in pack:
		for k in [1.0, 2.0]:
			var txt := card_text(DB.CARDS[id])
			if font.get_multiline_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, 108 * k, card_text_size(txt, k)).y > 49 * k:
				long.append(DB.CARDS[id].name)
	if not long.is_empty():
		print("說明放不下的卡：", long)
	dev_check("夜市遊戲攤每張卡的說明都放得下", long.is_empty())
	new_game("chicken", "boba")
	mull_layer.visible = false
	G.phase = "play"
	G.active = 0
	var me := P(0)
	var foe := P(1)
	var cards := DB.CARDS
	me.coins = 30
	me.board = []
	foe.board = []
	var boy := mk_minion("c_game_hoop", 0)
	me.board = [boy]
	dev_dice = [3]
	await run_effect(cards.c_game_hoop.battlecry, 0, boy, null)
	var missed: bool = boy.atk == 1 and boy.hp == 2
	dev_dice = [4]
	await run_effect(cards.c_game_hoop.battlecry, 0, boy, null)
	dev_check("手氣 4：擲 3 沒事，擲 4 發動", missed and boy.atk == 2 and boy.hp == 3)
	me.board = [boy, mk_minion("c_game_daruma", 0)]
	dev_dice = [3, 6]
	await run_effect(cards.c_game_hoop.battlecry, 0, boy, null)
	var top: int = await roll_die(0)
	dev_check("招運達摩：點數 +1，最多 6 點", boy.atk == 3 and top == 6)
	dev_dice = [3]
	dev_check("招運達摩只幫自己，不幫對手", await roll_die(1) == 3)
	me.board = [mk_minion("c_game_cheat", 0)]
	me["rerolls"] = 0
	dev_dice = [2, 5]
	var r1: int = await roll_die(0)
	dev_dice = [1, 6]
	var r2: int = await roll_die(0)
	dev_check("耍賴小鬼：3 點以下自動重擲，一回合只有一次", r1 == 5 and r2 == 1 and dev_dice == [6])
	var hot := mk_minion("c_game_hot", 0)
	me.board = [hot, mk_minion("c_game_cheat", 0)]
	me["rerolls"] = 0
	dev_dice = [2, 5]
	await roll_die(0)
	dev_check("手氣正旺：每擲一次 +1/+1，重擲也算", hot.atk == int(cards.c_game_hot.atk) + 2 and hot.hp == int(cards.c_game_hot.hp) + 2)
	dev_dice = [5]
	await roll_die(1)
	dev_check("對手擲骰子不會讓手氣正旺變大", hot.atk == int(cards.c_game_hot.atk) + 2)
	me.board = []
	foe.hero.hp = 30
	dev_dice = [5]
	await run_effect(cards.c_game_pinball.play, 0, null, null)
	dev_check("彈珠亂彈：擲幾點就打幾下", foe.hero.hp == 25 and dev_dice.is_empty())
	dev_dice = [3]
	await run_effect(cards.c_game_jackpot.play, 0, null, null)
	dev_check("頭獎通通給你：擲幾點就來幾隻大布偶", me.board.size() == 3 and me.board.all(func(m: Dictionary) -> bool: return m.id == "big_doll"))
	render()
	await shot(OS.get_user_data_dir() + "/uitest_dice_doll.png")
	dev_dice = [6]
	await run_effect(cards.c_game_jackpot.play, 0, null, null)
	dev_check("場上滿了就不會再多", me.board.size() == MAX_BOARD)
	var mates: Array = [mk_minion("cat", 0), mk_minion("cat", 0)]
	me.board = mates
	dev_dice = [4]
	await run_effect(cards.c_game_bingo.play, 0, null, null)
	var small: int = mates[0].atk
	dev_dice = [5]
	await run_effect(cards.c_game_bingo.play, 0, null, null)
	dev_check("賓果：平常 +1/+1，手氣 5 改成 +2/+2（不會兩個都發動）", small == int(cards.cat.atk) + 1 and mates[1].atk == int(cards.cat.atk) + 3)
	me.hand = []
	var got: Array = []
	var coins0: int = me.coins
	for face in [2, 4, 5]:
		me.hand = []
		dev_dice = [face]
		await run_effect(cards.c_game_poke.play, 0, null, null)
		got.append(me.hand.size())
	dev_check("戳戳樂：1～2 點銅板、3～4 點抽兩張、5～6 點抽三張", got == [0, 2, 3] and me.coins == coins0 + int(cards.c_game_poke.play[1].n))
	var big := mk_minion("steak", 1)
	foe.board = [big]
	dev_dice = [2]
	await run_effect(cards.c_game_claw.play, 0, null, big)
	var grazed: bool = big.hp == big.max_hp - 3
	dev_dice = [3]
	await run_effect(cards.c_game_claw.play, 0, null, big)
	await resolve_deaths()
	dev_check("機台夾爪：手氣 3 消滅，沒中打 3 點", grazed and foe.board.is_empty())
	var boss := mk_minion("c_game_dealer", 0)
	var pal := mk_minion("steak", 0)
	me.board = [boss, pal]
	foe.board = [mk_minion("steak", 1)]
	dev_dice = [4, 4]
	await run_effect(cards.c_game_dealer.battlecry, 0, boss, null)
	var tie_ok: bool = foe.board[0].hp == foe.board[0].max_hp - 4 and pal.hp == pal.max_hp
	dev_dice = [2, 5]
	await run_effect(cards.c_game_dealer.battlecry, 0, boss, null)
	dev_check("骰子莊家：平手算贏；輸了換自己的其他手下受傷", tie_ok and pal.hp == pal.max_hp - 2 and boss.hp == boss.max_hp and foe.board[0].hp == foe.board[0].max_hp - 4)
	me.board = [mk_minion("c_game_crane", 0)]
	foe.board = [mk_minion("steak", 1)]
	dev_dice = [5]
	await run_effect(cards.c_game_crane.end_turn, 0, me.board[0], null)
	var kept: bool = foe.board.size() == 1
	dev_dice = [6]
	await run_effect(cards.c_game_crane.end_turn, 0, me.board[0], null)
	dev_check("永遠夾不起來的娃娃機：只有 6 點才偷得走", kept and foe.board.is_empty() and me.board.size() == 2 and me.board[1].owner == 0)
	# 真的從手上打出來
	me.board = []
	me.hand = [{uid = next_uid(), id = "c_game_plush"}]
	me.coins = 10
	dev_dice = [6]
	await do_act(0, {k = "play", u = me.hand[0].uid, t = 0})
	dev_check("從手上打出絨毛布偶，擲到 6 多一隻小布偶", me.board.size() == 2 and me.board[1].id == "doll" and not busy)
	# 電腦想事情的時候六種點數都試，不會動到真正的牌局和骰子
	me.hand = [{uid = next_uid(), id = "c_game_claw"}]
	me.coins = 10
	me.board = []
	foe.board = [mk_minion("steak", 1)]
	dev_dice = [1]
	var hp0: int = foe.board[0].hp
	var plan = await think(0)
	dev_check("電腦會打骰子卡，想的時候不會用掉真正的骰子", plan != null and plan.k == "play" and dev_dice == [1] and foe.board[0].hp == hp0 and not dry)
	var sums: Array = []
	for row in DRY_DICE:
		var sorted: Array = row.duplicate()
		sorted.sort()
		sums.append(sorted == [1, 2, 3, 4, 5, 6])
	dev_check("電腦試擲的每顆骰子 1～6 都各出現一次", sums == [true, true, true, true])
	# 第二批：灌鉛骰子、出千老手、布偶、三顆骰子比同點
	me.hand = []
	me.board = []
	foe.board = [mk_minion("c_game_cheater", 1)]
	me["loaded"] = 0
	foe["loaded"] = 0
	await run_effect(cards.c_game_loaded.play, 0, null, null)
	var lead_n := int(cards.c_game_loaded.play[0].n)
	var lead_set: bool = int(me.loaded) == lead_n
	dev_dice = [1, 5, 1]
	var fixed: Array = []
	for i in lead_n:
		fixed.append(await roll_die(0))
	var after: Array = [await roll_die(0), await roll_die(0), await roll_die(0)]
	dev_check("灌鉛骰子：接下來幾次一定 6 點（出千也沒用），用完就恢復", lead_set and fixed.all(func(v: int) -> bool: return v == 6) and int(me.loaded) == 0 and dev_dice.is_empty())
	dev_check("出千老手：對手點數 −1，最少 1 點", after == [1, 4, 1])
	dev_dice = [5]
	dev_check("出千老手不會害到自己人", await roll_die(1) == 5)
	me["loaded"] = 2
	dev_check("連線的客人看得到對方灌了幾次鉛", int(player_view(me, false).loaded) == 2)
	render()
	await shot(OS.get_user_data_dir() + "/uitest_dice_loaded.png")
	me["loaded"] = 0
	foe.board = [mk_minion("doll", 1)]
	var fixer := mk_minion("c_game_tailor", 0)
	me.board = [fixer, mk_minion("doll", 0), mk_minion("big_doll", 0), mk_minion("c_game_plush", 0), mk_minion("cat", 0)]
	await run_effect(cards.c_game_tailor.battlecry, 0, fixer, null)
	var sewn := int(cards.c_game_tailor.battlecry[0].a)
	var grew: Array = []
	for m in me.board:
		grew.append(m.atk - int(cards[m.id].atk))
	dev_check("布偶修補匠只強化自己場上的布偶", grew == [0, sewn, sewn, sewn, 0] and foe.board[0].atk == 1)
	var king := mk_minion("c_game_leopard", 0)
	me.board = [king]
	var left: Array = []
	for faces in [[1, 2, 3], [4, 2, 4], [5, 5, 5]]:
		foe.board = [mk_minion("steak", 1), mk_minion("egg", 1), mk_minion("cat", 1)]
		dev_dice = faces.duplicate()
		await run_effect(cards.c_game_leopard.battlecry, 0, king, null)
		await resolve_deaths()
		left.append(foe.board.size())
	dev_check("豹子通殺：都不一樣沒事、兩顆同點消滅幾個、三顆同點全部消滅", left == [3, 3 - int(cards.c_game_leopard.battlecry[1].n), 0] and me.board.size() == 1)
	foe.board = [mk_minion("steak", 1)]
	var hurt: Array = []
	for face in [2, 5]:
		foe.board[0].hp = foe.board[0].max_hp
		dev_dice = [face]
		await run_effect(cards.c_game_mole.play, 0, null, null)
		hurt.append(foe.board[0].max_hp - foe.board[0].hp)
	dev_check("打地鼠：擲幾點就打幾點", hurt == [2, 5])
	foe.board = []
	foe.hero.hp = 30
	dev_dice = [1, 2, 6]
	await run_effect(cards.c_game_eighteen.play, 0, null, null)
	dev_check("十八啦！：三次點數分開打", foe.hero.hp == 21)
	var champ := mk_minion("c_game_arcade", 0)
	me.board = [champ]
	foe.hero.hp = 30
	dev_dice = [1, 1]
	await roll_die(0)
	var zap := int(cards.c_game_arcade.on_roll.n if cards.c_game_arcade.on_roll is Dictionary else cards.c_game_arcade.on_roll[0].n)
	dev_check("爆機王：每擲一次打一下", foe.hero.hp == 30 - zap)
	var bear := mk_minion("c_game_bear", 0)
	me.board = [bear]
	dev_dice = [3]
	destroy(bear)
	await resolve_deaths()
	dev_check("鎮攤大熊：收攤擲幾點就留下幾隻小布偶", me.board.size() == 3 and me.board.all(func(m: Dictionary) -> bool: return m.id == "doll"))
	var spins: Array = []
	for face in 6:
		me.hand = []
		me.board = [mk_minion("cat", 0)]
		foe.board = [mk_minion("steak", 1)]
		foe.hero.hp = 30
		dev_dice = [face + 1]
		await run_effect(cards.c_game_wheel.play, 0, null, null)
		spins.append([me.hand.size() > 0, me.board[0].atk > int(cards.cat.atk), foe.board[0].hp < foe.board[0].max_hp, me.board.size() > 1, foe.hero.hp < 30].find(true))
	dev_check("命運大轉盤：每一種點數只發動自己那一格", spins == [0, 0, 1, 2, 3, 4])
	foe.board = []
	me.board = []
	me.hand = [{uid = next_uid(), id = "c_game_loaded"}, {uid = next_uid(), id = "c_game_jackpot"}]
	me["loaded"] = 0
	me.coins = 10
	var trick = await think(0)
	dev_check("電腦想事情不會動到灌鉛的次數", trick != null and int(me.loaded) == 0 and not dry)
	dev_check("布偶和灌鉛骰子有說明視窗", str(tips_for(cards.c_game_tailor)).contains("絨毛布偶都算") and str(tips_for(cards.c_game_loaded)).contains("手氣"))
	var lead_up := DB.upgrade("c_game_loaded", "more")
	dev_check("灌鉛骰子加量：多一次必定 6 點", lead_up != "" and int(cards[lead_up].play[0].n) == lead_n + 1 and str(cards[lead_up].text).contains("%d 次" % (lead_n + 1)))
	var wheel_up := DB.upgrade("c_game_wheel", "more")
	dev_check("大轉盤升級時不會改到點數", wheel_up == "" or (str(cards[wheel_up].text).contains("1～2：") and str(cards[wheel_up].text).contains("；6：")))
	if wheel_up != "":
		print("大轉盤加量：", cards[wheel_up].text)
	me.hand = []
	me.board = []
	# 說明、升級、骰子的畫面
	var tips := str(tips_for(cards.c_game_hoop)) + str(tips_for(cards.c_game_pinball))
	dev_check("手氣的卡有說明視窗", tips.count("手氣") >= 2 and not str(tips_for(cards.egg)).contains("手氣"))
	var up := DB.upgrade("c_game_bingo", "more")
	dev_check("升級骰子卡時，手氣的門檻不會被改掉", up != "" and str(cards[up].text).contains("手氣 5") and str(cards[up].text).contains("+2/+2"))
	var slow := speed
	speed = 1.0
	dev_dice = [6]
	me.hand = []
	me.board = [mk_minion("c_game_hot", 0), mk_minion("c_game_daruma", 0)]
	render()
	roll_die(0)
	await get_tree().create_timer(0.75).timeout
	await shot(OS.get_user_data_dir() + "/uitest_dice.png")
	await get_tree().create_timer(1.2).timeout
	for i in 60:   # 等上一顆骰子的碎花都飄完再開始數
		if fx.get_child_count() == 0:
			break
		await get_tree().create_timer(0.05).timeout
	var kids := fx.get_child_count()
	apply_fx({k = "dice", pi = 1, r = 4, v = 5, a = false})
	await get_tree().create_timer(1.15).timeout
	var shown := fx.get_child_count() > kids
	await shot(OS.get_user_data_dir() + "/uitest_dice_foe.png")
	await get_tree().create_timer(1.2).timeout
	dev_check("連線的客人也看得到對方擲的骰子，演完會收掉", shown and fx.get_child_count() <= kids)
	speed = slow
	dev_dice = []
	G.active = -1


## 模擬無盡夜市車輪戰：電腦自己選牌（跟 --simcut 一樣的挑法）、挑加持；補給時生命少就回滿，不然挑加持或加卡，一路打到輸（或過了 cap 關）。
## 印出平均過幾關、平均拿多少金幣、每一關的過關率和進場時的生命。例：--simwheel=300:2
func dev_simwheel(count: int, lv: int = 2, cap: int = 30, kind: String = "m") -> void:
	sim = true
	fast_sim = true
	speed = 0.0
	dev_brain = lv
	wheel_sim = true
	var keep: Dictionary = prof.duplicate(true)
	var tries: Array = []
	var wins: Array = []
	var hp_in: Array = []
	var reach: Array = []
	for i in cap + 2:
		tries.append(0)
		wins.append(0)
		hp_in.append(0)
		reach.append(0)
	var total := 0
	var coins := 0
	var ids: Array = DB.HEROES.keys()
	var by_hero := {}
	for run in count:
		var hid := str(ids[run % ids.size()])
		# 玩家帶來的牌組：s 基本牌組、m 換上 8 張強卡（收了一陣子）、f 整副完整牌組
		prof.decks[hid] = DB.starter_of(hid) if kind == "s" else (DB.deck_of(hid) if kind == "f" else deck_mix(hid, 8))
		prof.wheel = wheel_blank(hid)
		wheel_fix()
		var guard := 0
		while prof.wheel.on and guard < 3000 and int(prof.wheel.stage) < cap:
			guard += 1
			var w: Dictionary = prof.wheel
			match str(w.phase):
				"boon":
					wheel_boon(str(w.pick.pick_random()))
				"supply":
					if float(w.hp) <= float(w.max_hp) * 0.55:
						wheel_supply("heal")
					elif w.deck.size() < 34 and randf() < 0.3:
						wheel_supply("card")
					else:
						wheel_supply("boon")
				"card":
					var top: String = w.cards[0]
					for id in w.cards:
						if DB.rar_of(id) > DB.rar_of(top):
							top = id
					wheel_card(top)
				"swap":
					var low: String = w.deck[0]
					for id in w.deck:
						if DB.rar_of(id) < DB.rar_of(low):
							low = id
					wheel_swap(low)
				_:
					var n := wheel_n()
					var hp0 := int(w.hp)
					var o := wheel_fight_opts()
					new_game(str(w.hero), str(w.foe), w.deck, wheel_foe_deck(str(o.wheel.kind), int(o.level)), 0, 0, int(o.level), o)
					for cc in P(0).hand:
						if DB.CARDS[cc.id].cost >= 5:
							mull_set[cc.uid] = true
					await begin_play()
					var g := 0
					while G.over == "" and g < 200:
						g += 1
						await dev_auto_round()
						if g % 5 == 0:
							await get_tree().process_frame
					await get_tree().process_frame
					if G.over == "" or G.over == "draw":   # 打太久或平手：重打
						continue
					tries[n] += 1
					hp_in[n] += hp0
					if G.over == "win":
						wins[n] += 1
		var st := int(prof.wheel.stage)
		total += st
		coins += int(prof.wheel.earned)
		for k in mini(st, cap) + 1:
			reach[k] += 1
		by_hero[hid] = by_hero.get(hid, [0, 0])
		by_hero[hid][0] += st
		by_hero[hid][1] += 1
	prof = keep
	wheel_sim = false
	print("玩家的牌組：%s" % {s = "基本牌組", m = "基本牌組換 8 張強卡", f = "完整牌組"}.get(kind, kind))
	print("SIMWHEEL OK：%d 趟，腦袋 %d　平均過 %.2f 關　平均拿到 %.0f 金幣（入場費 %d）　過第 6 關 %.0f%%　過第 10 關 %.0f%%　過第 20 關 %.0f%%" % [count, lv,
		float(total) / count, float(coins) / count, META.WHEEL_FEE, 100.0 * reach[mini(6, cap)] / count, 100.0 * reach[mini(10, cap)] / count, 100.0 * reach[mini(20, cap)] / count])
	for n in range(1, cap + 1):
		if tries[n] > 0:
			print("　第 %d 關（%s）：過關率 %.0f%%（%d 次），進場平均生命 %.1f，走到這一關 %.0f%%" % [n, META.WHEEL_KINDS[META.wheel_kind(n)].name, 100.0 * wins[n] / tries[n], tries[n],
				float(hp_in[n]) / tries[n], 100.0 * reach[n - 1] / count])
	var hs: Array = []
	for hid in by_hero:
		hs.append("%s %.1f" % [DB.HEROES[hid].name, float(by_hero[hid][0]) / by_hero[hid][1]])
	print("　各攤販平均過幾關：" + "　".join(hs))


## 量電腦的牌組路線：玩家（困難腦袋）拿 kind 那種牌組，打 level 難度的電腦，電腦輪流帶原本的牌組和每一條路線。
## 每條路線玩家的勝率應該差不多；差太多就調那條路線的卡。例：--simroute=300:1:m
func dev_simroute(count: int, level: int = 1, kind: String = "m") -> void:
	sim = true
	fast_sim = true
	speed = 0.0
	dev_brain = LV_HARD
	var ids: Array = DB.HEROES.keys()
	for route in [""] + AI_ROUTES.keys():
		var won := 0.0
		var turns := 0
		for i in count:
			var h0 := str(ids[i % ids.size()])
			var h1 := str(ids[(i / ids.size() + i + 1) % ids.size()])
			if h1 == h0:
				h1 = str(ids[(i + 2) % ids.size()])
			var mine: Array = DB.starter_of(h0) if kind == "s" else (DB.deck_of(h0) if kind == "f" else deck_mix(h0, 8))
			new_game(h0, h1, mine, ai_deck(h1, mine, level, str(route)), 0, 0, level, {first = i % 2})
			for cc in P(0).hand:
				if DB.CARDS[cc.id].cost >= 5:
					mull_set[cc.uid] = true
			await begin_play()
			var g := 0
			while G.over == "" and g < 200:
				g += 1
				await dev_auto_round()
				if g % 5 == 0:
					await get_tree().process_frame
			won += 1.0 if G.over == "win" else (0.5 if G.over != "lose" else 0.0)
			turns += G.turn
			await get_tree().process_frame
		print("ROUTE %s　玩家勝率 %.1f%%（%d 場，平均 %.1f 回合）" % ["原本的牌組" if str(route) == "" else str(AI_ROUTES[route].name), 100.0 * won / maxi(1, count), count,
			float(turns) / maxi(1, count)])
	print("SIMROUTE OK　電腦難度 %d　玩家的牌組 %s" % [level, kind])


## 新手教學（--uitest --only=fun 也會跑）：四步的導覽、各個畫面第一次進去才出現的說明、練習賽。
func dev_uitest_tut() -> void:
	var o: Vector2 = stage.global_position
	var keep: Dictionary = prof
	var keep_auto := tut_auto
	tut_auto = false
	show_start()
	prof = new_profile()
	dev_check("新手教學：帶測試參數啟動時不會自動開始", not tut_pending() and tut.is_empty())
	tut_auto = true
	dev_check("新手教學：沒玩過、沒看過的新玩家要看", tut_pending())
	prof.stats.games = 3
	dev_check("新手教學：已經打過幾場的老玩家不會被打擾", not tut_pending())
	prof.stats.games = 0
	render_menu()
	await frames(3)
	dev_check("新手教學：第一次進主畫面自動開始", not tut.is_empty() and tut_layer.visible and str(tut.kind) == "tour" and int(tut.i) == 0)
	await dev_click(o + Vector2(640, 420))
	dev_check("新手教學：導覽中底下的畫面點不到", screen == "menu" and int(tut.i) == 0)
	var seen_scr := {}
	var bad_steps: Array = []
	var stage_rect := Rect2(0, 0, W, H)
	for i in TUT_TOUR.size():
		seen_scr[screen] = true
		var hole = TUT_TOUR[i][1]
		var box: Rect2 = tut.box
		if int(tut.i) != i or screen != str(TUT_TOUR[i][0]) or not stage_rect.encloses(box) or (hole is Rect2 and (not stage_rect.encloses(hole) or box.intersects(hole))):
			bad_steps.append(i)
		if i < TUT_TOUR.size() - 1:
			tut_next()
			await frames(2)
	if not bad_steps.is_empty():
		print("教學步驟有問題：", bad_steps)
	dev_check("新手教學：導覽最多四步、都在主畫面，說明框都在畫面內、不蓋住亮框",
		TUT_TOUR.size() <= 4 and bad_steps.is_empty() and seen_scr.size() == 1 and screen == "menu" and int(tut.i) == TUT_TOUR.size() - 1)
	tut_prev()
	await frames(2)
	dev_check("新手教學：可以回上一步", int(tut.i) == TUT_TOUR.size() - 2 and screen == "menu")
	tut_skip()
	await frames(2)
	dev_check("新手教學：跳過就回主畫面，之後不再自動跳出來", tut.is_empty() and not tut_layer.visible and screen == "menu" and prof.tutor and not tut_pending())
	render_prep()
	await frames(3)
	dev_check("新手教學：跳過導覽的人，進別的畫面也不會跳說明", tut.is_empty() and not tut_layer.visible and TUT_PAGES.keys().all(func(k: String) -> bool: return prof.guides.has(k)))
	render_menu()
	await frames(2)
	await dev_click(o + Vector2(100, 669))
	dev_check("主畫面左下角的「教學」可以再看一次，各畫面的說明也重來", not tut.is_empty() and int(tut.i) == 0 and tut_layer.visible and prof.guides.is_empty())
	tut_close()
	# 各個畫面自己的說明：第一次進去才跳出來
	var bad_pages: Array = []
	var page_steps := 0
	for name in ["prep", "editor", "shop", "solo"]:
		for round in 2:
			match name:
				"prep":
					render_prep()
				"editor":
					open_editor(my_hero)
				"shop":
					render_shop()
				_:
					render_solo()
			await frames(3)
			if round == 1:   # 第二次進來：不再出現
				if not tut.is_empty() or tut_layer.visible:
					bad_pages.append(name + ":again")
				continue
			if tut.is_empty() or str(tut.kind) != "page" or str(tut.scr) != name or not tut_layer.visible or screen != name:
				bad_pages.append(name + ":start")
				continue
			var steps: Array = TUT_PAGES[name]
			for i in steps.size():
				page_steps += 1
				var hole = steps[i][1]
				var box: Rect2 = tut.box
				if int(tut.i) != i or not stage_rect.encloses(box) or (hole is Rect2 and (not stage_rect.encloses(hole) or box.intersects(hole))):
					bad_pages.append("%s:%d" % [name, i])
				tut_next()
				await frames(2)
			if not tut.is_empty() or tut_layer.visible or not prof.guides.has(name) or screen != name:
				bad_pages.append(name + ":end")
	if not bad_pages.is_empty():
		print("畫面說明有問題：", bad_pages)
	dev_check("新手教學：選攤販、編牌組、抽卡包、電腦對戰第一次進去才跳說明，看完留在原畫面，第二次不再出現", bad_pages.is_empty() and page_steps == 10)
	render_menu()
	await frames(3)
	var menu_quiet: bool = tut.is_empty()
	prof.stats.games = 1
	render_menu()
	await frames(3)
	dev_check("新手教學：每日任務和金幣的說明，打過第一場回主畫面才出現", menu_quiet and not tut.is_empty() and str(tut.kind) == "page" and str(tut.scr) == "menu")
	tut_skip()
	await frames(2)
	dev_check("新手教學：畫面說明按跳過就收起來、留在原畫面，之後不再出現", tut.is_empty() and screen == "menu" and prof.guides.has("menu") and not page_due("menu"))
	# 舊存檔：加這個功能之前就在玩的人，當作都看過了
	var mig: Array = []
	for data in [{tutor = true}, {stats = {games = 5}}, {}, {tutor = true, guides = {editor = true}}]:
		prof = new_profile()
		load_extras(data)
		mig.append(prof.guides.size())
	dev_check("新手教學：舊存檔（看過教學或打過幾場）不會再被各畫面的說明打擾，新存檔照記錄", mig == [TUT_PAGES.size(), TUT_PAGES.size(), 0, 1])
	prof = new_profile()
	tut_auto = false
	show_start()
	tut_start()
	prof.tips = {play = true, attack = true}
	prof.decks[my_hero] = []
	tut.i = TUT_TOUR.size() - 1
	tut_show()
	await frames(2)
	tut_practice()
	dev_check("新手教學：練習賽是簡單的電腦、玩家先手，牌組沒排滿就用基本牌組，新手提示重來",
		not G.is_empty() and tut_match and G.first == 0 and game_level() == 0 and prof.tips.is_empty() and tut.is_empty()
		and P(0).deck.size() + P(0).hand.size() == DB.DECK_SIZE)
	confirm_mulligan()
	await dev_wait_idle()
	await frames(2)
	dev_check("新手教學：練習賽開打後只有一格說明", not tut.is_empty() and str(tut.kind) == "battle" and tut_layer.visible and idle() and TUT_BATTLE.size() == 1)
	var hand_n: int = P(0).hand.size()
	await dev_click(o + Vector2(640, 660))
	dev_check("新手教學：說明擂台時點不到手牌", P(0).hand.size() == hand_n and sel.is_empty())
	bad_steps = []
	for i in TUT_BATTLE.size():
		var hole = TUT_BATTLE[i][1]
		var box: Rect2 = tut.box
		if not stage_rect.encloses(box) or (hole is Rect2 and (not stage_rect.encloses(hole) or box.intersects(hole))):
			bad_steps.append(i)
		tut_next()
		await frames(2)
	if not bad_steps.is_empty():
		print("擂台說明有問題：", bad_steps)
	dev_check("新手教學：擂台說明看完就收起來，換玩家自己打", bad_steps.is_empty() and tut.is_empty() and not tut_layer.visible and idle() and tut_match)
	P(1).hero.hp = 0
	check_over()
	await show_game_over()
	dev_check("新手教學：練習賽打完，結算畫面提醒哪裡可以再看教學",
		result_lines.any(func(ln: Array) -> bool: return str(ln[0]).contains("教學")) and not tut_match)
	new_game("chicken", "tofu")
	dev_check("新手教學：一般對戰不會跳出擂台說明", not tut_match and G.first in [0, 1])
	show_start()
	tut = {}
	clear(tut_layer)
	tut_layer.visible = false
	prof = keep
	tut_auto = keep_auto


## 2026-12-29 這一批（--uitest --only=fun）：簡單連勝後提醒改打普通、卡包券、編牌組先排有的卡、電腦的牌組路線。
func dev_uitest_fun() -> void:
	var o: Vector2 = stage.global_position
	var keep: Dictionary = prof
	var keep_note := menu_note
	var keep_meta := meta_on
	DB.load_custom()   # 電腦的牌組路線用的是工作室的卡
	prof = new_profile()
	show_start()
	# 簡單連勝之後提醒改打普通
	meta_on = true
	prof.streak = EASY_NUDGE - 1
	new_game(my_hero, "", prof.decks[my_hero], [], 0, 0, 0)
	confirm_mulligan()
	await dev_wait_idle()
	P(1).hero.hp = 0
	check_over()
	await show_game_over()
	var up_btn: Button = null
	for n in over_layer.get_children():
		if n is Button and (n as Button).text == "改打普通":
			up_btn = n
	dev_check("簡單連贏 %d 場、普通還沒贏過：結算提醒可以改打普通，多一顆「改打普通」" % EASY_NUDGE, nudge_up and up_btn != null and int(prof.streak) == EASY_NUDGE
		and result_lines.any(func(ln: Array) -> bool: return str(ln[0]).contains("可以試試「普通」")))
	if up_btn != null:
		await dev_click(o + up_btn.position + up_btn.size / 2)
	dev_check("按「改打普通」就開一場普通的電腦對戰", not G.is_empty() and G.over == "" and game_level() == 1 and int(prof.level) == 1)
	prof.solo_wins[1] = 1
	new_game(my_hero, "", prof.decks[my_hero], [], 0, 0, 0)
	confirm_mulligan()
	await dev_wait_idle()
	P(1).hero.hp = 0
	check_over()
	await show_game_over()
	dev_check("普通贏過之後，打簡單不再提醒", not nudge_up and not result_lines.any(func(ln: Array) -> bool: return str(ln[0]).contains("可以試試「普通」")))
	meta_on = keep_meta
	show_start()
	# 卡包券：戰役第一次過關送、舊存檔補發一次、抽卡包先用券
	var w0 := str(STORY.WARS.keys()[0])
	var n_war: int = STORY.stages(w0).size()
	var sum_war := 0
	for i in n_war:
		sum_war += STORY.packs(w0, i)
	var t0 := str(STORY.TALES.keys()[0])
	dev_check("卡包券：主線每一關 1 張、每章最後一關 3 張（一章 10 張），外傳整篇打完 1 張", STORY.packs(w0, 0) == 1 and STORY.packs(w0, n_war - 1) == 3 and sum_war == 10
		and STORY.packs(t0, 0) == 0 and STORY.packs(t0, STORY.stages(t0).size() - 1) == 1 and STORY.packs_upto(w0, 99) == 10 and STORY.packs_upto(w0, 3) == 3)
	prof = new_profile()
	G = {over = "win", story = {hero = w0, i = 0}}
	var lines: Array = []
	var got := story_settle(lines)
	dev_check("卡包券：第一次過關拿到券，結算有寫", got > 0 and int(prof.tickets) == 1 and lines.any(func(ln: Array) -> bool: return str(ln[0]).contains("卡包券")))
	G = {over = "win", story = {hero = w0, i = 0}}
	story_settle(lines)
	dev_check("卡包券：過關的關卡再打贏不會再給", int(prof.tickets) == 1)
	G = {}
	dev_check("卡包券：關卡的獎勵說明有寫", prize_text(STORY.prize(w0, 1), STORY.packs(w0, 1)).contains("卡包券 1 張") and not prize_text(STORY.prize(w0, 1)).contains("卡包券"))
	var c0 := int(prof.coins)
	var pity0 := int(prof.pity)
	var pk := open_pack("base")
	dev_check("卡包券：有券先用券，不花金幣，保底照算", pk.size() == PACK_SIZE and int(prof.tickets) == 0 and int(prof.coins) >= c0 and (int(prof.pity) == pity0 + 1 or int(prof.pity) == 0))
	prof.coins = PACK_COST - 1
	dev_check("卡包券：沒有券、金幣又不夠就不能抽", open_pack("base").is_empty())
	prof.coins = 0
	prof.tickets = 2
	render_shop()
	await frames(2)
	await shot(OS.get_user_data_dir() + "/uitest_fun_ticket.png")
	await dev_click(o + Vector2(1109, 434))
	dev_check("卡包券：金幣是 0，服務處的按鈕照樣能用券抽", int(prof.tickets) == 1 and int(prof.coins) >= 0 and pack_left > 0)
	show_start()
	var old := JSON.parse_string(JSON.stringify(new_profile())) as Dictionary
	old.erase("tickets")
	old["story"] = {done = {w0: 3, t0: 99}, fails = {}}
	menu_note = ""
	apply_profile(old)
	dev_check("卡包券：加這個功能之前的存檔，過關的關補發一次，主畫面說一聲", int(prof.tickets) == STORY.packs_upto(w0, 3) + STORY.packs_upto(t0, 99) and menu_note.contains("補發"))
	var again := JSON.parse_string(JSON.stringify(prof)) as Dictionary
	again.tickets = 1
	menu_note = ""
	apply_profile(again)
	dev_check("卡包券：補發過的存檔不會再補一次", int(prof.tickets) == 1 and menu_note == "")
	# 編牌組：自己有的卡排前面
	prof = new_profile()
	var pool_n: Array = DB.pool("neutral", "", true)
	var sorted: Array = owned_first(pool_n)
	var n_own: int = pool_n.filter(func(id: String) -> bool: return owned(id) > 0).size()
	var ok_order := sorted.size() == pool_n.size() and n_own > 0
	for i in sorted.size():
		if (owned(sorted[i]) > 0) != (i < n_own):
			ok_order = false
	dev_check("編牌組：自己有的卡排前面，新玩家第一頁 12 張都是亮的", ok_order and n_own >= 12 and sorted.slice(0, n_own) == pool_n.filter(func(id: String) -> bool: return owned(id) > 0))
	# 基本牌組：每副至少三種 1 費的卡
	var thin: Array = []
	for hid in DB.HEROES:
		var ones := {}
		for id in DB.starter_of(str(hid)):
			if int(DB.CARDS[id].cost) <= 1:
				ones[id] = true
		if ones.size() < 3 or clean_deck(str(hid), DB.starter_of(str(hid)), false).size() != DB.DECK_SIZE:
			thin.append(str(hid))
	dev_check("基本牌組：每位攤販至少三種 1 費的卡，牌組合法 %s" % str(thin), thin.is_empty())
	var story_bad: Array = []
	for hid in DB.HEROES:
		var was: Array = DB.starter_story(str(hid))
		if was.size() != DB.DECK_SIZE or clean_deck(str(hid), was, false).size() != DB.DECK_SIZE or deck_mix(str(hid), 6, true).size() != DB.DECK_SIZE:
			story_bad.append(str(hid))
		for id in DB.STARTER_WAS.get(hid, {}):
			if not DB.HEROES[hid].starter.has(id) or DB.HEROES[hid].starter.has(DB.STARTER_WAS[hid][id]):
				story_bad.append("%s:%s" % [hid, id])
	var w1 := str(STORY.WARS.keys()[0])
	dev_check("基本牌組：戰役和外傳的對手沿用原本那一副（難度不變），一樣合法 %s" % str(story_bad), story_bad.is_empty()
		and DB.starter_story("chicken").has("ramune") and not DB.starter_story("chicken").has("eggcake") and DB.starter_story("wok") == DB.starter_of("wok")
		and not story_foe_deck(STORY.stages(w1)[0], 0, "chicken").has("cat") and not story_foe_deck(STORY.stages(w1)[0], 0, "chicken").has("eggcake"))
	# 電腦的牌組路線
	var bad: Array = []
	for route in AI_ROUTES:
		var r: Dictionary = AI_ROUTES[route]
		for id in r.base + r.ups + ([r.field] if str(r.field) != "" else []):
			if not DB.CARDS.has(str(id)) or not DB.CARDS[str(id)].has("rar") or str(DB.CARDS[str(id)].get("cls", "neutral")) != "neutral":
				bad.append("%s:%s" % [route, id])
		for id in r.base:
			if DB.rar_of(str(id)) > 1 or DB.is_solo(str(id)):
				bad.append("%s:base:%s" % [route, id])
	dev_check("電腦的牌組路線：三條路線的卡都在，都是共用卡，一定會帶的那幾張都是普通或稀有 %s" % str(bad), bad.is_empty() and AI_ROUTES.size() == 3)
	var illegal: Array = []
	var themed := 0
	var tries := 0
	var least := 99   # 最少的一副帶了幾張路線的卡（完整牌組的共用卡少，暗招和領域卡還會再佔掉一兩張）
	for hid in DB.HEROES:
		for route in AI_ROUTES:
			for lv in [1, 2, 3]:
				for mine in [DB.starter_of("chicken"), deck_mix("chicken", 8), DB.deck_of("chicken")]:
					var d: Array = ai_deck(str(hid), mine, lv, str(route))
					tries += 1
					if d.size() != DB.DECK_SIZE or clean_deck(str(hid), d, false).size() != DB.DECK_SIZE:
						illegal.append("%s:%s:%d" % [hid, route, lv])
					var series_n := 0
					for id in d:
						if AI_ROUTES[route].base.has(id) or AI_ROUTES[route].ups.has(id):
							series_n += 1
					least = mini(least, series_n)
					if series_n >= AI_ROUTE_MIN:
						themed += 1
	dev_check("電腦的牌組路線：六位攤販 × 三條路線 × 三種難度配出來的牌組都合法，而且真的帶了路線的卡（最少的一副 %d 張）%s" % [least, str(illegal.slice(0, 6))], illegal.is_empty() and themed == tries)
	var easy: Array = ai_deck("boba", DB.deck_of("chicken"), 0, "animal")
	easy.sort()
	var plain_starter: Array = DB.starter_of("boba")
	plain_starter.sort()
	var picks := {}
	for i in 200:
		picks[ai_route_pick("boba", 1)] = true
	dev_check("電腦的牌組路線：簡單的電腦只用基本牌組；普通以上有時候用原本的、有時候帶路線", easy == plain_starter and ai_route_pick("boba", 0) == ""
		and picks.has("") and picks.size() == AI_ROUTES.size() + 1 and not ai_route_ok("nope", "boba"))
	var strong_mine := 0
	var strong_ai := 0
	for i in 20:
		var mid: Array = deck_mix("chicken", 6)
		strong_mine += mid.filter(func(id: String) -> bool: return DB.rar_of(id) >= 2).size()
		strong_ai += ai_deck("boba", mid, 1, "game").filter(func(id: String) -> bool: return DB.rar_of(id) >= 2 and not DB.is_solo(id) and DB.CARDS[id].type != "secret").size()
	dev_check("電腦的牌組路線：帶路線時強卡的張數不會比原本多（%d／%d）" % [strong_ai, strong_mine], strong_ai <= strong_mine)
	prof = new_profile()
	new_game("chicken", "boba", prof.decks.chicken, ai_deck("boba", prof.decks.chicken, 1, "thief"), 0, 0, 1, {route = "thief"})
	await frames(2)
	dev_check("電腦的牌組路線：開打前和對戰畫面左上角都寫著對手帶哪一種牌組", str(G.route) == "thief" and mode_note().contains("神偷幫") and mode_lbl.visible and mode_lbl.text.contains("神偷幫"))
	await shot(OS.get_user_data_dir() + "/uitest_fun_route.png")
	new_game("chicken", "boba")
	dev_check("沒帶路線的時候不會多一行", not mode_note().contains("牌組："))
	G = {}
	show_start()
	prof = keep
	menu_note = keep_note


## 畫面上所有看得到的字（標籤和按鈕），測試用。
func dev_text_list(root: Node) -> Array:
	var out: Array = []
	var todo: Array = [root]
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		if n is Label:
			out.append((n as Label).text)
		elif n is Button:
			out.append((n as Button).text)
		todo.append_array(n.get_children())
	return out


## 主畫面上蓋住這一點的按鈕（start_layer 直接底下的）。
func dev_button_at(pos: Vector2) -> Button:
	for n in start_layer.get_children():
		if n is Button and Rect2((n as Button).position, (n as Button).size).has_point(pos):
			return n
	return null


## 畫面上這個位置（視窗座標）的按鈕，包在別的容器裡的也找得到。
func dev_button_deep(root: Node, pos: Vector2) -> Button:
	for n in root.get_children():
		if n is Button and (n as Button).get_global_rect().has_point(pos):
			return n
		var got := dev_button_deep(n, pos)
		if got != null:
			return got
	return null


## 找畫面上字開頭是 head 的按鈕。
func dev_button(root: Node, head: String) -> Button:
	for n in root.get_children():
		if n is Button and (n as Button).text.begins_with(head):
			return n
	return null


## 開打前選攤販和牌組；主畫面拿掉出戰攤販那一塊；特殊模式拿掉小圖框（--uitest --only=pick）
func dev_uitest_pick() -> void:
	var o: Vector2 = stage.global_position
	var keep: Dictionary = prof
	var keep_hero := my_hero
	prof = new_profile()
	my_hero = "chicken"
	G = {}
	show_start()
	render_menu()
	await frames(2)
	var seen: Array = dev_text_list(start_layer)
	dev_check("主畫面：沒有「出戰攤販」那一塊、連勝那一行和稱號按鈕了，四個入口都還在", not seen.any(func(t: String) -> bool:
		return t.contains("出戰攤販") or t.contains("更換攤販") or t == "選一個稱號") and seen.has("一般對戰") and seen.has("夜市備攤") and seen.has("夜市服務處"))
	dev_check("新手教學：導覽不再介紹主畫面的出戰攤販", TUT_TOUR.size() == 3 and not TUT_TOUR.any(func(s: Array) -> bool: return str(s[2]).contains("出戰攤販")))
	await shot(OS.get_user_data_dir() + "/uitest_pick_menu.png")
	var left_b := dev_button_at(Vector2(MENU_SIDE_X + 145, 205))
	var mid_b := dev_button_at(Vector2(640, MENU_Y + 35))
	var right_b := dev_button_at(Vector2(1083, 222))
	dev_check("主畫面：四顆大按鈕在正中間，左右兩排離它一樣遠", left_b != null and mid_b != null and right_b != null
		and is_equal_approx(mid_b.position.x + mid_b.size.x / 2, W / 2)
		and absf((mid_b.position.x - left_b.position.x - left_b.size.x) - (right_b.position.x - mid_b.position.x - mid_b.size.x)) <= 8.0)
	await dev_click(o + Vector2(MENU_SIDE_X + 145, 205))
	dev_check("主畫面：左邊的每日任務點得開", opt_layer.visible and quests_open)
	close_quests()
	render_menu()
	await frames(2)
	await dev_click(o + Vector2(MENU_SIDE_X + 145, 284))
	dev_check("主畫面：左邊的夜市紀錄點得開", screen == "records")
	render_menu()
	await frames(2)
	await dev_click(o + Vector2(1083, 222))
	dev_check("主畫面：右邊的夜市季點得開", screen == "season")
	render_menu()
	await frames(2)
	await dev_click(o + Vector2(640, MENU_Y + 35))
	await dev_click(o + Vector2(390, 347))
	dev_check("按電腦對戰：先到選攤販的畫面", screen == "pick" and pick_next == "solo" and dev_button(start_layer, "下一步：選難度") != null)
	var ids: Array = DB.HEROES.keys()
	await dev_click(o + Vector2(pick_x(2, ids.size()) + 98, PICK_HERO_Y + 165))
	await frames(2)
	var hid := str(ids[2])
	dev_check("點攤販卡就換他出戰", my_hero == hid and screen == "pick")
	book_add(hid, "第二副", DB.deck_of(hid))
	book_add(hid, "沒排滿", DB.starter_of(hid).slice(0, 10))
	render_pick()
	await frames(2)
	await shot(OS.get_user_data_dir() + "/uitest_pick.png")
	var go := dev_button(start_layer, "下一步")
	dev_check("這位攤販的每一副牌組都列出來；正在用的那副沒排滿就不能下一步，畫面有說", go != null and go.disabled
		and dev_text_list(start_layer).any(func(t: String) -> bool: return t.contains("還沒排滿")) and dev_text_list(start_layer).has("10／%d 張　出戰" % DB.DECK_SIZE))
	await dev_click(o + Vector2(640, PICK_GO_Y + 35))
	dev_check("沒排滿的時候按下一步沒反應", screen == "pick")
	await dev_click(o + Vector2(pick_x(0, 3) + 98, PICK_DECK_Y + 31))
	await frames(2)
	dev_check("點牌組就換成帶那一副", int(book(hid).at) == 0 and prof.decks[hid] == DB.starter_of(hid) and deck_ready(hid))
	await dev_click(o + Vector2(pick_x(1, 3) + 98, PICK_DECK_Y + 31))
	await frames(2)
	dev_check("再點第二副：換成第二副", int(book(hid).at) == 1 and prof.decks[hid] == DB.deck_of(hid) and not dev_button(start_layer, "下一步").disabled)
	await dev_click(o + Vector2(640, PICK_GO_Y + 35))
	dev_check("按下一步進選難度", screen == "solo")
	await dev_click(o + Vector2(80, 39))
	dev_check("選難度按返回：回到選攤販", screen == "pick" and my_hero == hid)
	await dev_click(o + Vector2(640, PICK_GO_Y + 35))
	await dev_click(o + Vector2(64 + 292 + 138, 332))
	var mine: Array = []
	if not G.is_empty():
		for c in P(0).deck + P(0).hand:
			if str(c.id) != "coin":
				mine.append(str(c.id))
	var want: Array = DB.deck_of(hid)
	mine.sort()
	want.sort()
	dev_check("開打：出戰的是剛才選的攤販，帶的是剛才選的那一副", not G.is_empty() and P(0).hero_id == hid and mine == want and game_level() == 1)
	G = {}
	show_start()
	render_normal()
	await frames(2)
	await dev_click(o + Vector2(890, 347))
	dev_check("按連線對戰：也先選攤販，下一步是開房間", screen == "pick" and pick_next == "online" and dev_button(start_layer, "下一步：開房間") != null)
	await dev_click(o + Vector2(640, PICK_GO_Y + 35))
	dev_check("連線對戰：下一步進開房間的畫面", screen == "online")
	await dev_click(o + Vector2(80, 39))
	dev_check("連線對戰按返回：回到選攤販", screen == "pick")
	await dev_click(o + Vector2(W / 2 + 295, PICK_GO_Y + 35))
	dev_check("選攤販畫面的「編排牌組」：進這位攤販的牌組", screen == "editor" and edit_hero == hid)
	await dev_click(o + Vector2(80, 39))
	dev_check("編排完按完成：回到選攤販，不是夜市備攤", screen == "pick")
	await dev_click(o + Vector2(80, 39))
	dev_check("選攤販按返回：回一般對戰", screen == "normal")
	render_prep()
	await frames(2)
	await dev_click(o + Vector2(328, 280))
	dev_check("夜市備攤：點攤販卡不會換出戰攤販", my_hero == hid and screen == "prep")
	await dev_click(o + Vector2(120, 512))
	await dev_click(o + Vector2(80, 39))
	dev_check("夜市備攤進去編排牌組，完成還是回夜市備攤", screen == "prep")
	# 特殊模式：三張大圖上的小圖框拿掉了
	var frames_n := func() -> int:
		var n := 0
		for b in start_layer.get_children():
			if b is Button:
				for p in b.get_children():
					if p is Panel and (p as Panel).size == Vector2(92, 92):
						n += 1
		return n
	render_normal()
	await frames(2)
	var normal_n: int = frames_n.call()
	await shot(OS.get_user_data_dir() + "/uitest_pick_normal.png")
	render_special()
	await frames(2)
	await shot(OS.get_user_data_dir() + "/uitest_pick_special.png")
	dev_check("特殊模式和一般對戰：大圖上都沒有小圖框了", int(frames_n.call()) == 0 and normal_n == 0
		and dev_text_list(start_layer).has("夜市黑白切") and dev_text_list(start_layer).has("無盡夜市車輪戰") and dev_text_list(start_layer).has("明星夜市戰役"))
	prof = keep
	my_hero = keep_hero
	show_start()


## 無盡夜市車輪戰（--uitest --only=wheel）：規則資料、挑攤販、選牌、招牌加持、對手和大魔王、補給三選一、牌組上限、存檔重開、收攤。
func dev_uitest_wheel() -> void:
	var o: Vector2 = stage.global_position
	for n in fx.get_children():   # 上一個測試留下來的飄字，別擋到截圖
		n.queue_free()
	var keep: Dictionary = prof.duplicate(true)
	var dir := OS.get_user_data_dir()
	# 規則資料
	dev_check("車輪戰：每 3 關強力攤販、每 10 關大魔王（30 的倍數也是大魔王）", META.wheel_kind(1) == "small" and META.wheel_kind(3) == "strong" and META.wheel_kind(9) == "strong"
		and META.wheel_kind(10) == "boss" and META.wheel_kind(30) == "boss" and META.wheel_kind(12) == "strong" and META.wheel_kind(11) == "small")
	var sum10 := 0
	var sum6 := 0
	for k in range(1, 11):
		sum10 += META.wheel_pay(k)
		if k <= 6:
			sum6 += META.wheel_pay(k)
	dev_check("車輪戰：過關獎金 100／300／1000，過 6 關剛好回本，前十關共 2500", META.wheel_pay(1) == 100 and META.wheel_pay(3) == 300 and META.wheel_pay(10) == 1000
		and sum6 == META.WHEEL_FEE and sum10 == 2500 and META.WHEEL_FEE == 1000)
	var s5: Dictionary = META.wheel_stage(5)
	var s15: Dictionary = META.wheel_stage(15)
	var s25: Dictionary = META.wheel_stage(25)
	dev_check("車輪戰：越後面的對手越強（第二輪至少困難，第三輪引趴斯波，生命越來越多）", int(s15.level) >= 2 and int(s25.level) == 3 and int(s15.hp) > int(s5.hp)
		and int(s25.hp) > int(s15.hp) and str(META.wheel_stage(20).kind) == "boss" and int(META.wheel_stage(1).level) == 0)
	var bad: Array = []
	for b in META.WHEEL_BOSSES:
		if not STORY.WARS.has(str(b.war)):
			bad.append(str(b.war))
			continue
		var bst: Dictionary = STORY.stages(str(b.war)).back()
		if not bst.has("npc") or not STORY.CAST.has(str(bst.npc)) or not bst.has("rule") or bst.get("sr", {}).is_empty() or str(b.get("text", bst.rule[1])).length() > 90:
			bad.append(str(b.war))
	dev_check("車輪戰：十位大魔王都是戰役的頭目，都有規則，說明放得下 %s" % str(bad), bad.is_empty() and META.WHEEL_BOSSES.size() == STORY.WARS.size())
	dev_check("第 10 關是寧夏的頭目，第 20 關艋舺，第 100 關苗栗，第 110 關又輪回寧夏", wheel_boss(10).war == "ningxia" and wheel_boss(20).war == "bangka"
		and wheel_boss(100).war == "miaoli" and wheel_boss(110).war == "ningxia" and str(wheel_boss(100).npc) == "ml_granny")
	dev_check("車輪戰的稱號：第 10、20、30 關", META.title("wheel10").get("goal", 0) == 10 and META.title("wheel30").get("stat", "") == "wheel_best")
	# 入口
	prof.wheel = {on = false}
	prof.coins = 500
	wheel_note = ""
	wheel_hero = ""
	show_start()
	render_special()
	await frames(2)
	await shot(dir + "/uitest_wheel_special.png")
	await dev_click(o + Vector2(792, 347))
	dev_check("特殊模式對戰裡的「無盡夜市車輪戰」打得開", screen == "wheel" and not prof.wheel.on)
	await dev_click(o + Vector2(640, 586))
	dev_check("金幣不夠就不能開始車輪戰", not prof.wheel.on and prof.coins == 500)
	prof.coins = 1500
	render_wheel()
	await frames(2)
	var hid := str(DB.HEROES.keys()[3])
	await dev_click(o + Vector2(64 + 3 * 194 + 91, 378))
	await frames(3)
	dev_check("說明畫面可以自己挑攤販", wheel_hero == hid)
	await shot(dir + "/uitest_wheel_intro.png")
	var runs0 := int(prof.stats.wheel_runs)
	var own_deck: Array = prof.decks[hid].duplicate()
	prof.decks[hid] = own_deck.slice(0, 12)
	render_wheel()
	await frames(2)
	await dev_click(o + Vector2(640, 586))
	dev_check("牌組還沒排滿的攤販不能開始車輪戰", not prof.wheel.on and prof.coins == 1500)
	prof.decks[hid] = own_deck
	render_wheel()
	await frames(2)
	await dev_click(o + Vector2(640, 586))
	var w: Dictionary = prof.wheel
	dev_check("付 1000 金幣開始：帶那位攤販自己排的牌組，不用選牌，先三個招牌加持挑一個", w.on and prof.coins == 500 and str(w.hero) == hid and str(w.phase) == "boon"
		and w.pick.size() == 3 and w.deck == own_deck and w.deck.size() == META.WHEEL_DECK and META.WHEEL_DECK == DB.DECK_SIZE and int(prof.stats.wheel_runs) == runs0 + 1)
	w.deck.append("cat")
	dev_check("車輪戰的牌組是複製的：路上加卡不會動到玩家原來的牌組", prof.decks[hid].size() == DB.DECK_SIZE)
	w.deck.pop_back()
	await frames(2)
	await shot(dir + "/uitest_wheel_boon.png")
	await dev_click(o + Vector2(415, 320))
	w = prof.wheel
	dev_check("挑了加持就上路：第 1 關是一般攤販，對手不是自己", cut_boon_n_of(w.boons) == 1 and str(w.phase) == "road" and DB.HEROES.has(str(w.foe)) and str(w.foe) != hid
		and wheel_n() == 1 and str(wheel_foe_info().kind) == "small")
	await frames(2)
	var art_ok := true
	for nm in ["street", "supply", "gate_back", "gate_front", "fire_a", "fire_b"]:
		art_ok = art_ok and wheel_tex(nm) != null
	for h in DB.HEROES:
		art_ok = art_ok and wheel_tex("stall_%s_back" % h) != null and wheel_tex("stall_%s_front" % h) != null
	dev_check("逛夜市的圖都在：街景、補給站、大魔王牌樓、每位攤販的攤位（前後兩層）", art_ok)
	sim = false   # 測試平常不演動畫：這幾步照玩家看到的樣子演一次
	wheel_seen = ""
	render_wheel()
	var act := wheel_actor
	dev_check("剛走到第 1 關：對手還在攤位的櫃台後面（要走出來）", wheel_seen == "road:1" and is_instance_valid(act) and act.get_index() < act.get_parent().get_child_count() - 1
		and act.position.x > 0.0)
	await get_tree().create_timer(2.7).timeout
	dev_check("對手從攤位裡走出來，站到攤位前面", is_instance_valid(act) and act.get_index() == act.get_parent().get_child_count() - 1
		and act.position.is_equal_approx(Vector2(-128, 132)) and act.size.is_equal_approx(Vector2(104, 104)))
	render_wheel()
	sim = true
	dev_check("同一關重畫不再演一次：對手直接站在攤位前面", wheel_actor != act and wheel_actor.position.is_equal_approx(Vector2(-128, 132))
		and wheel_actor.get_index() == wheel_actor.get_parent().get_child_count() - 1)
	prof.opt.anim = false
	sim = false
	wheel_seen = ""
	render_wheel()
	sim = true
	dev_check("關掉動態：不演走過來的動畫", wheel_seen == "road:1" and wheel_actor.position.is_equal_approx(Vector2(-128, 132)))
	prof.opt.anim = true
	await frames(2)
	await shot(dir + "/uitest_wheel_road.png")
	# 存檔重開：進度原封不動
	var saved: String = JSON.stringify(prof.wheel)
	prof.wheel = {on = false}
	load_wheel(JSON.parse_string(saved))
	dev_check("關掉重開：車輪戰的進度原封不動", JSON.stringify(prof.wheel) == saved)
	w = prof.wheel
	# 開打
	w.hp = 22
	render_wheel()
	await frames(2)
	await dev_click(o + Vector2(620, 562))
	dev_check("開打：攤販的生命是帶進來的，牌組是自己帶來的那 30 張", not G.is_empty() and str(G.mode) == "wheel" and P(0).hero.hp == 22 and P(0).hero.max_hp == int(w.max_hp)
		and P(0).deck.size() + P(0).hand.size() == META.WHEEL_DECK and str(P(1).hero_id) == str(w.foe) and P(0).boons == w.boons)
	G.first = 0
	confirm_mulligan()
	await dev_wait_idle()
	var coins0 := int(prof.coins)
	var foe1 := str(w.foe)
	P(0).hero.hp = 12
	P(1).hero.hp = 0
	check_over()
	dev_check("打贏第 1 關：生命帶著走、當場拿 100 金幣，還沒到補給", int(w.stage) == 1 and int(w.hp) == 12 + META.WHEEL_WIN_HEAL and int(w.earned) == 100
		and int(prof.coins) - coins0 >= 100 and int(prof.coins) - coins0 < 300 and str(w.phase) == "road" and str(w.foe) != foe1 and str(w.foe) != hid)
	await frames(2)
	await shot(dir + "/uitest_wheel_win.png")
	back_to_wheel()
	await frames(2)
	dev_check("打完回到車輪戰，下一關是第 2 關", screen == "wheel" and wheel_n() == 2)
	# 平手：重打
	wheel_fight()
	G.first = 0
	confirm_mulligan()
	await dev_wait_idle()
	P(0).hero.hp = 0
	P(1).hero.hp = 0
	check_over()
	dev_check("平手：這一關再打一次，生命照打之前", w.on and int(w.stage) == 1 and int(w.hp) == 12 + META.WHEEL_WIN_HEAL and str(w.phase) == "road")
	back_to_wheel()
	# 第 2 關打贏：補給三樣挑一樣
	var lines: Array = []
	var gain := wheel_after_fight("win", 9, lines)
	dev_check("過了第 2 關：進補給站（打贏回 3 點生命）", gain == 100 and int(w.stage) == 2 and str(w.phase) == "supply" and int(w.hp) == 9 + META.WHEEL_WIN_HEAL and META.WHEEL_WIN_HEAL == 3)
	sim = false
	render_wheel()
	sim = true
	dev_check("剛走進補給站：補給站還在畫面外，正要滑進來", dev_button_deep(start_layer, o + wheel_supply_slot(0).get_center()) == null)
	await get_tree().create_timer(1.6).timeout   # 補給站滑進來、三張選項掉下來
	dev_check("走進補給站：整座補給站和三個選項都在畫面裡", wheel_seen == "supply:2" and dev_button_deep(start_layer, o + wheel_supply_slot(0).get_center()) != null
		and dev_button_deep(start_layer, o + wheel_supply_slot(2).get_center()) != null and WHEEL_STATION.encloses(wheel_supply_slot(2)))
	await shot(dir + "/uitest_wheel_supply.png")
	await dev_click(o + wheel_supply_slot(0).get_center())
	dev_check("補給挑「生命回滿」", int(w.hp) == int(w.max_hp) and str(w.phase) == "road")
	gain = wheel_after_fight("win", int(w.max_hp), lines)
	dev_check("第 3 關是強力攤販：+300 金幣，單數關沒有補給", gain == 300 and int(w.stage) == 3 and str(w.phase) == "road")
	wheel_after_fight("win", int(w.max_hp), lines)
	dev_check("生命是滿的時候不能挑「生命回滿」", str(w.phase) == "supply")
	wheel_supply("heal")
	dev_check("滿血挑回滿沒有反應", str(w.phase) == "supply")
	wheel_supply("card")
	dev_check("補給挑「加一張卡」：三張挑一張", str(w.phase) == "card" and w.cards.size() == 3)
	render_wheel()
	await frames(2)
	await shot(dir + "/uitest_wheel_card.png")
	var add: String = str(w.cards[1])
	await dev_click(o + Vector2(316 + 206 + 99, 320))
	dev_check("挑的那張放進牌組，變成 31 張", w.deck.size() == 31 and w.deck.has(add) and str(w.phase) == "road" and w.cards.is_empty())
	# 牌組上限 40 張：滿了要換掉一張
	var fill: Array = cut_roll_cards(hid, w.deck, 30)
	for id in fill:
		if w.deck.size() < META.WHEEL_DECK_MAX and not cut_full(w.deck, id):
			w.deck.append(id)
	var guard := 0
	while w.deck.size() < META.WHEEL_DECK_MAX and guard < 20:
		guard += 1
		for id in cut_roll_cards(hid, w.deck, 5):
			if w.deck.size() < META.WHEEL_DECK_MAX and not cut_full(w.deck, id):
				w.deck.append(id)
	w.phase = "supply"
	wheel_supply("card")
	var take: String = str(w.cards[0])
	wheel_card(take)
	dev_check("牌組滿 40 張再加卡：先挑要換掉哪一張", w.deck.size() == META.WHEEL_DECK_MAX and str(w.phase) == "swap" and str(w.take) == take)
	render_wheel()
	await frames(2)
	await shot(dir + "/uitest_wheel_swap.png")
	wheel_swap_cancel()
	dev_check("可以回去重新挑卡（三張還是原來那三張）", str(w.phase) == "card" and w.cards.has(take) and w.cards.size() == 3)
	wheel_card(take)
	var out: String = str(w.deck[0])
	var out_n: int = w.deck.count(out)
	wheel_swap(out)
	dev_check("換掉一張：牌組還是 40 張，新卡進來、舊卡少一張", w.deck.size() == META.WHEEL_DECK_MAX and w.deck.has(take) and w.deck.count(out) == out_n - 1 + (1 if take == out else 0)
		and str(w.phase) == "road")
	wheel_view = "deck"
	render_wheel()
	await frames(2)
	await shot(dir + "/uitest_wheel_deck.png")
	wheel_show_deck(false)
	# 沒有上限的招牌加持
	w.boons = {hp = 3, heal = 2, atk = 1}
	var seen_hp := false
	var seen_atk := false
	for i in 40:
		var r: Array = META.roll_boons(w.boons, hid, 3, w.deck, META.WHEEL_NOCAP)
		seen_hp = seen_hp or r.has("hp") or r.has("heal")
		seen_atk = seen_atk or r.has("atk")
	dev_check("車輪戰：多一碗、養生湯疊滿了還會出現，重口味（上限 1）不會", seen_hp and not seen_atk and META.wheel_boon_max("hp") > 3 and META.wheel_boon_max("atk") == 1)
	var mh := int(w.max_hp)
	w.phase = "supply"
	wheel_supply("boon")
	w.pick = ["hp", "heal", "sturdy"]
	render_wheel()
	await frames(2)
	await shot(dir + "/uitest_wheel_boon2.png")
	wheel_boon("hp")
	dev_check("第四個多一碗：生命上限再 +6", int(w.boons.hp) == 4 and int(w.max_hp) == mh + 6 and str(w.phase) == "road")
	saved = JSON.stringify(prof.wheel)
	prof.wheel = {on = false}
	load_wheel(JSON.parse_string(saved))
	w = prof.wheel
	dev_check("存檔重開：超過一般上限的加持、40 張的牌組都還在", int(w.boons.get("hp", 0)) == 4 and w.deck.size() == META.WHEEL_DECK_MAX and JSON.stringify(w) == saved)
	new_game(hid, str(w.foe), w.deck, [], 0, 0, 1, wheel_fight_opts())
	dev_check("對戰裡四個多一碗不會重複加生命（生命照帶進來的算）", P(0).hero.max_hp == int(w.max_hp) and boon(0, "hp") == 4)
	show_start()
	# 大魔王
	w.stage = 9
	w.foe = ""
	w.last = ""
	wheel_fix()
	var info := wheel_foe_info()
	var bo := wheel_fight_opts()
	dev_check("第 10 關：寧夏的總舖師帶著千歲宴的規則", str(info.kind) == "boss" and str(info.name) == str(STORY.CAST.nx_chef.name) and not info.rule.is_empty()
		and str(w.foe) == STORY.foe_hero(wheel_boss(10).st, hid) and bo.get("big", false) == true and bo.has("alias") and str(bo.sr.get("wave", "")) == "egg")
	sim = false
	render_wheel()
	var boss_act := wheel_actor
	await frames(2)
	dev_check("大魔王登場：一開始是門裡的黑影", wheel_seen == "road:10" and boss_act.modulate.r < 0.1 and boss_act.get_index() < boss_act.get_parent().get_child_count() - 1)
	await get_tree().create_timer(1.9).timeout
	await shot(dir + "/uitest_wheel_boss_enter.png")
	await get_tree().create_timer(2.6).timeout
	dev_check("大魔王登場演完：走下台階、現出本尊，比一般攤販大", is_instance_valid(boss_act) and boss_act.modulate.is_equal_approx(Color.WHITE)
		and boss_act.position.is_equal_approx(Vector2(-112, 112)) and boss_act.size.is_equal_approx(Vector2(120, 120))
		and boss_act.get_index() >= boss_act.get_parent().get_child_count() - 3)
	sim = true
	await shot(dir + "/uitest_wheel_boss.png")
	dev_check("第 10 關的菜單紙寫著過關加碼：3 張卡包券", dev_text_list(start_layer).any(func(t: String) -> bool: return t.contains("過關加碼") and t.contains("3 張卡包券")))
	wheel_fight()
	dev_check("大魔王開打：名字是頭目的，規則帶進對戰，說明列在上面", str(G.mode) == "wheel" and hero_name(1) == str(STORY.CAST.nx_chef.name) and str(G.sr.get("wave", "")) == "egg"
		and mode_note().contains("千歲宴") and P(1).deck.size() + P(1).hand.size() >= DB.DECK_SIZE - 1)
	await frames(2)
	await shot(dir + "/uitest_wheel_boss_mull.png")
	G.first = 0
	confirm_mulligan()
	await dev_wait_idle()
	var crumbs0 := int(prof.crumbs)
	var bosses0 := int(prof.stats.wheel_bosses)
	var tickets0 := int(prof.tickets)
	coins0 = int(prof.coins)
	P(0).hero.hp = 20
	P(1).hero.hp = 0
	check_over()
	dev_check("打倒第 10 關的大魔王：另外加碼 3 張卡包券", int(prof.tickets) == tickets0 + 3 and int(META.wheel_bonus(10).tickets) == 3)
	dev_check("打倒大魔王：+1000 金幣、+40 屑屑，記一次，雙數關有補給，拿到稱號「車輪戰好手」", int(w.stage) == 10 and int(prof.coins) - coins0 >= 1000
		and int(prof.crumbs) - crumbs0 >= META.WHEEL_BOSS_CRUMBS and int(prof.stats.wheel_bosses) == bosses0 + 1 and str(w.phase) == "supply"
		and int(prof.stats.wheel_best) >= 10 and title_have(META.title("wheel10")))
	await frames(2)
	await shot(dir + "/uitest_wheel_boss_win.png")
	back_to_wheel()
	wheel_supply("heal")
	# 過關加碼
	dev_check("加碼表：第 5 關 1 張券、第 20 關 1,000 金幣、第 30 關 5 張券＋200 屑屑、第 40／50 關更多；第 60 關起每個大魔王 1,000 金幣＋3 張券", int(META.wheel_bonus(5).tickets) == 1
		and int(META.wheel_bonus(20).coins) == 1000 and int(META.wheel_bonus(30).tickets) == 5 and int(META.wheel_bonus(30).crumbs) == 200
		and int(META.wheel_bonus(40).coins) == 2000 and int(META.wheel_bonus(40).tickets) == 5 and int(META.wheel_bonus(50).tickets) == 10 and int(META.wheel_bonus(50).crumbs) == 500
		and META.wheel_bonus(60) == META.WHEEL_BONUS_LOOP and META.wheel_bonus(90) == META.WHEEL_BONUS_LOOP and int(META.WHEEL_BONUS_LOOP.coins) == 1000
		and META.wheel_bonus(7).is_empty() and META.wheel_bonus(15).is_empty() and META.wheel_bonus(55).is_empty() and META.wheel_bonus_next(1) == 5 and META.wheel_bonus_next(10) == 20
		and wheel_bonus_text(META.wheel_bonus(40)) == "2,000 金幣＋5 張卡包券")
	var bkeep: Dictionary = prof.duplicate(true)
	var bl: Array = []
	prof.extras.erase("back:%d" % META.WHEEL_BACK_N)
	prof.wheel.stage = 4
	prof.wheel.phase = "road"
	tickets0 = int(prof.tickets)
	var bgain := wheel_after_fight("win", 20, bl)
	dev_check("過第 5 關：照樣 100 金幣，另外送 1 張卡包券，結算有寫", bgain == 100 and int(prof.tickets) == tickets0 + 1 and int(prof.wheel.stage) == 5
		and bl.any(func(ln: Array) -> bool: return str(ln[0]).contains("加碼") and str(ln[0]).contains("1 張卡包券")))
	prof.wheel.stage = 19
	prof.wheel.phase = "road"
	prof.wheel.foe = ""
	wheel_fix()
	var earned0 := int(prof.wheel.earned)
	tickets0 = int(prof.tickets)
	bgain = wheel_after_fight("win", 20, bl)
	dev_check("打倒第 20 關的大魔王：1,000 獎金再加碼 1,000 金幣，一起入袋", bgain == 2000 and int(prof.wheel.earned) == earned0 + 2000 and int(prof.tickets) == tickets0)
	prof.wheel.stage = 29
	prof.wheel.phase = "road"
	prof.wheel.foe = ""
	wheel_fix()
	render_wheel()
	dev_check("第 30 關的菜單紙：加碼寫到卡背", dev_text_list(start_layer).any(func(t: String) -> bool: return t.contains("5 張卡包券＋200 屑屑＋卡背")))
	crumbs0 = int(prof.crumbs)
	tickets0 = int(prof.tickets)
	bl = []
	bgain = wheel_after_fight("win", 20, bl)
	dev_check("第一次打倒第 30 關的大魔王：5 張券、200 屑屑（加大魔王的 40），拿到卡背「無盡夜市」", bgain == 1000 and int(prof.tickets) == tickets0 + 5
		and int(prof.crumbs) == crumbs0 + 200 + META.WHEEL_BOSS_CRUMBS and look_open("ice", "back", META.WHEEL_BACK_N) and str(META.look_extra("back", META.WHEEL_BACK_N).name) == "無盡夜市"
		and art_tex(str(META.WHEEL_BACK.img)) != null and bl.any(func(ln: Array) -> bool: return str(ln[0]).contains("卡背「無盡夜市」")))
	dev_check("卡背只送一次：拿過之後第 30 關的加碼不再寫卡背", not wheel_back_give() and wheel_bonus_full(30) == "5 張卡包券＋200 屑屑")
	prof.extras.erase("back:%d" % META.WHEEL_BACK_N)
	wheel_note = ""
	render_wheel()
	dev_check("以前就打倒過第 30 關的人：進車輪戰畫面補發卡背", prof.extras.has("back:%d" % META.WHEEL_BACK_N))
	dev_check("第 50 關的稱號「夜市傳說」", str(META.title("wheel50").name) == "夜市傳說" and int(META.title("wheel50").goal) == 50 and not title_have(META.title("wheel50"))
		and wheel_bonus_full(50) == "10 張卡包券＋500 屑屑＋稱號" and art_tex(str(META.title("wheel50").show.img)) != null)
	prof = bkeep
	w = prof.wheel
	wheel_note = ""
	# 第 11 關：第二輪
	dev_check("第 11 關進第二輪：對手至少是困難，生命比第 1 關多 8 點，強力攤販改用完整牌組", wheel_n() == 11 and int(wheel_fight_opts().level) >= 2
		and int(wheel_fight_opts().foe_hp) == int(META.WHEEL_STAGES[0].hp) + META.WHEEL_LAP_HP and not META.wheel_stage(13).has("pow") and int(META.wheel_stage(3).pow) < 15
		and wheel_edge_text({level = 0, hp = -6, cards = 0, coin = 0}) == ["生命 −6"])
	render_wheel()
	await frames(2)
	await shot(dir + "/uitest_wheel_lap2.png")
	# 打到一半離開算輸
	wheel_fight()
	G.first = 0
	confirm_mulligan()
	await dev_wait_idle()
	coins0 = int(prof.coins)
	show_start()
	dev_check("打到一半離開：算輸，這一趟結束，拿到的金幣不會收回", not prof.wheel.on and int(prof.coins) == coins0 and wheel_note != "" and int(prof.stats.wheel_best) >= 10)
	render_wheel()
	await frames(2)
	await shot(dir + "/uitest_wheel_over.png")
	dev_check("結束後回到說明畫面，顯示上次的成績", screen == "wheel" and wheel_note.contains("10"))
	# 輸了
	prof.coins = 1000
	wheel_hero = "chicken"
	wheel_begin()
	wheel_boon(str(prof.wheel.pick[2]))
	wheel_fight()
	G.first = 0
	confirm_mulligan()
	await dev_wait_idle()
	P(0).hero.hp = 0
	check_over()
	dev_check("第 1 關就輸：這一趟結束，沒有金幣", not prof.wheel.on and int(prof.wheel.earned) == 0 and result_note.contains("車輪戰結束"))
	back_to_wheel()
	# 自己收攤
	prof.coins = 1000
	wheel_begin()
	wheel_quit()
	dev_check("收攤要按兩下：第一下只是問", prof.wheel.on)
	wheel_quit()
	dev_check("第二下才真的收攤", not prof.wheel.on and wheel_note.contains("收攤"))
	# 壞掉的存檔
	prof.wheel = {on = false}
	load_wheel({on = true, hero = "nobody"})
	load_wheel({on = true, hero = "chicken", phase = "road", deck = ["no_such_card"], stage = 4.0, hp = 500.0, boons = {hp = 500.0, no_such = 2.0}})
	w = prof.wheel
	dev_check("存檔怪怪的：沒有的攤販不讀；牌組不見了就換成玩家現在的牌組，數字拉回範圍內", w.on and str(w.phase) == "road" and w.deck == prof.decks.chicken
		and int(w.hp) <= int(w.max_hp) and int(w.boons.hp) == META.WHEEL_NOCAP_MAX and not w.boons.has("no_such") and int(w.stage) == 4)
	var old20: Array = DB.starter_of("chicken").slice(0, 22)
	prof.wheel = {on = false}
	load_wheel({on = true, hero = "chicken", phase = "road", deck = old20, stage = 2.0, hp = 20.0})
	dev_check("以前現場選牌、已經上路的那一趟：照原來的 20 幾張牌繼續打", prof.wheel.on and prof.wheel.deck == old20 and int(prof.wheel.stage) == 2)
	prof.wheel = {on = false}
	prof.coins = 300
	menu_note = ""
	load_wheel({on = true, hero = "chicken", phase = "draft", deck = old20.slice(0, 7), offer = ["cat", "corn"]})
	dev_check("以前選牌選到一半的那一趟：不讀，入場費退回來，主畫面說一聲", not prof.wheel.on and int(prof.coins) == 300 + META.WHEEL_FEE and menu_note.contains("退還"))
	menu_note = ""
	show_start()
	prof = keep
	wheel_note = ""
	wheel_view = ""


## 連伺服器跑一輪（--cloudtest：用 cloud.gd 裡填的 Supabase；--cloudtest=網址：用 tools/fake_supabase.py 那種本機的假伺服器）。
## 會註冊兩個測試帳號（hb_t 開頭），跑完自己刪掉。
func dev_cloudtest(url: String, key: String) -> void:
	if url != "":
		cloud.url = url
		cloud.key = key
	if not cloud.enabled():
		print("FAIL  還沒填 Supabase 的網址和金鑰（scripts/cloud.gd 的 URL 和 KEY）")
		return
	cloud.keep = false
	cloud.load_session()
	var tag := "t%d" % (randi() % 90000000 + 10000000)
	var a := "hb_" + tag + "a"
	var b := "hb_" + tag + "b"
	var pw := "pw-%d-%d" % [randi(), randi()]
	var r: Dictionary = await cloud.signup(a, pw)
	dev_check("註冊：成功就直接是登入狀態" + ("" if r.ok else "（%s）" % r.err), r.ok and cloud.signed_in() and cloud.acct == a)
	if not r.ok:
		return
	var uid_a: String = cloud.uid
	var p: Dictionary = await cloud.pull()
	dev_check("新帳號：雲端還沒有存檔", p.ok and not p.found and int(p.rev) == 0)
	cloud.rev = 0
	var u: Dictionary = await cloud.push({coins = 123, note = "憨包戰紀"})
	dev_check("第一次上傳", u.ok and int(cloud.rev) == 1)
	p = await cloud.pull()
	dev_check("讀回來一樣（中文也是）", p.ok and p.found and int(p.rev) == 1 and int(p.data.get("coins", 0)) == 123 and str(p.data.get("note", "")) == "憨包戰紀")
	u = await cloud.push({coins = 456})
	dev_check("再上傳：版本加一", u.ok and int(cloud.rev) == 2)
	cloud.rev = 1
	u = await cloud.push({coins = 1})
	dev_check("拿舊的版本上傳：不寫入，回報衝突", not u.ok and u.conflict)
	cloud.rev = 0
	u = await cloud.push({coins = 2})
	dev_check("已經有存檔還當成第一次上傳：不寫入，回報衝突", not u.ok and u.conflict)
	p = await cloud.pull()
	dev_check("雲端沒有被蓋掉", p.ok and p.found and int(p.data.get("coins", 0)) == 456 and int(p.rev) == 2)
	cloud.rev = 2
	var text: String = JSON.stringify(prof)
	u = await cloud.push(prof)
	p = await cloud.pull()
	dev_check("整份遊戲進度（%d KB）上傳再讀回來：內容和順序都一樣" % (text.to_utf8_buffer().size() / 1024), u.ok and p.ok and p.found and JSON.stringify(p.data) == JSON.stringify(JSON.parse_string(text)))
	cloud.expires = 0.0
	var fresh: bool = await cloud.alive()
	p = await cloud.pull()
	dev_check("存取憑證過期：換一張新的，照樣讀得到", fresh and p.ok and p.found and cloud.signed_in())
	r = await cloud.set_password(pw + "x")
	dev_check("換密碼" + ("" if r.ok else "（%s）" % r.err), r.ok)
	await cloud.logout()
	dev_check("登出", not cloud.signed_in())
	r = await cloud.login(a, pw)
	dev_check("舊密碼登不進去", not r.ok and str(r.err).contains("不對"))
	r = await cloud.login(a.to_upper(), pw + "x")
	dev_check("新密碼登入（帳號大小寫不同也可以），名字還是註冊時打的", r.ok and cloud.uid == uid_a and cloud.acct == a)
	r = await cloud.signup(a.to_upper(), "whatever-123")
	dev_check("重複的帳號不能註冊" + ("" if not r.ok else "（竟然成功了）"), not r.ok and str(r.err).contains("已經有人用了"))
	await cloud.logout()
	r = await cloud.signup(b, pw)
	dev_check("註冊第二個帳號", r.ok and cloud.uid != uid_a)
	var raw: Dictionary = await cloud._call(HTTPClient.METHOD_GET, "/rest/v1/saves?select=rev")
	dev_check("第二個帳號看不到別人的存檔", int(raw.code) == 200 and raw.body is Array and raw.body.is_empty())
	raw = await cloud._call(HTTPClient.METHOD_PATCH, "/rest/v1/saves?user_id=eq." + uid_a, {data = {coins = 666}, rev = 99}, true, "return=representation")
	dev_check("第二個帳號改不到別人的存檔", int(raw.code) >= 400 or (raw.body is Array and raw.body.is_empty()))
	raw = await cloud._call(HTTPClient.METHOD_POST, "/rest/v1/saves", {user_id = uid_a, name = "x", data = {}, rev = 1}, true, "return=minimal")
	dev_check("第二個帳號不能替別人新增存檔（回 %d）" % int(raw.code), int(raw.code) >= 400)
	raw = await cloud._call(HTTPClient.METHOD_GET, "/rest/v1/saves?select=rev", null, false)
	dev_check("沒登入的人（只有公開金鑰）讀不到任何存檔（回 %d）" % int(raw.code), int(raw.code) >= 400 or (raw.body is Array and raw.body.is_empty()))
	var gone: bool = await cloud.delete_account()
	dev_check("刪除第二個帳號", gone and not cloud.signed_in())
	r = await cloud.login(b, pw)
	dev_check("刪掉的帳號登不進去", not r.ok)
	r = await cloud.login(a, pw + "x")
	p = await cloud.pull()
	dev_check("第一個帳號的存檔沒有被動到", r.ok and p.ok and p.found and int(p.rev) == 3)
	gone = await cloud.delete_account()
	r = await cloud.login(a, pw + "x")
	dev_check("刪除第一個帳號，測試帳號都清掉了", gone and not r.ok)
	cloud.load_session()


## 介面測試用的假 Supabase：帳號、憑證、存檔都放在記憶體裡。規則照真的：密碼不對 400、帳號重複 422、
## 只讀得到自己那一列、改存檔要指定「現在是第幾版」。
func dev_fake_cloud(method: int, path: String, body, token: String) -> Dictionary:
	var fk: Dictionary = dev_fk
	fk.calls += 1
	if fk.down or (fk.get("rest_down", false) and path.begins_with("/rest/")):
		return {code = 0, body = null}
	var b: Dictionary = body if body is Dictionary else {}
	var me := str(fk.tokens.get(token, ""))
	var grant := func(id: String) -> Dictionary:
		fk.seq += 1
		var t := "tok%d" % fk.seq
		fk.tokens[t] = id
		fk.refresh["ref%d" % fk.seq] = id
		return {code = 200, body = {access_token = t, refresh_token = "ref%d" % fk.seq, expires_in = int(fk.ttl), user = {id = id, user_metadata = {name = fk.users[id].name}}}}
	if path == "/auth/v1/signup":
		for id in fk.users:
			if fk.users[id].email == str(b.email):
				return {code = 422, body = {error_code = "user_already_exists", msg = "User already registered"}}
		fk.seq += 1
		var nid := "user-%d" % fk.seq
		fk.users[nid] = {email = str(b.email), pw = str(b.password), name = str(b.data.name)}
		return grant.call(nid)
	if path == "/auth/v1/token?grant_type=password":
		for id in fk.users:
			if fk.users[id].email == str(b.email) and fk.users[id].pw == str(b.password):
				return grant.call(id)
		return {code = 400, body = {error_code = "invalid_credentials", msg = "Invalid login credentials"}}
	if path == "/auth/v1/token?grant_type=refresh_token":
		var rid := str(fk.refresh.get(str(b.get("refresh_token", "")), ""))
		if rid == "" or not fk.users.has(rid):
			return {code = 400, body = {error_code = "refresh_token_not_found", msg = "Invalid Refresh Token"}}
		return grant.call(rid)
	if me == "" or not fk.users.has(me):
		return {code = 401, body = {message = "JWT expired"}}
	if path.begins_with("/auth/v1/logout"):
		fk.tokens.erase(token)
		return {code = 204, body = null}
	if path == "/auth/v1/user" and method == HTTPClient.METHOD_PUT:
		if fk.users[me].pw == str(b.password):
			return {code = 422, body = {error_code = "same_password"}}
		fk.users[me].pw = str(b.password)
		return {code = 200, body = {id = me}}
	if path == "/rest/v1/rpc/delete_account":
		fk.users.erase(me)
		fk.saves.erase(me)
		return {code = 204, body = null}
	if path.begins_with("/rest/v1/saves"):
		if method == HTTPClient.METHOD_GET:
			if not path.ends_with("user_id=eq." + me) or not fk.saves.has(me):
				return {code = 200, body = []}
			return {code = 200, body = [JSON.parse_string(JSON.stringify({data = fk.saves[me].data, rev = fk.saves[me].rev}))]}
		if method == HTTPClient.METHOD_POST:
			if str(b.user_id) != me:
				return {code = 403, body = {code = "42501"}}
			if fk.saves.has(me):
				return {code = 409, body = {code = "23505"}}
			fk.saves[me] = {data = JSON.parse_string(JSON.stringify(b.data)), rev = int(b.rev), name = str(b.name)}
			return {code = 201, body = null}
		if method == HTTPClient.METHOD_PATCH:
			var want := int(path.get_slice("rev=eq.", 1))
			if not path.contains("user_id=eq.%s&" % me) or not fk.saves.has(me) or int(fk.saves[me].rev) != want:
				return {code = 200, body = []}
			fk.saves[me].data = JSON.parse_string(JSON.stringify(b.data))
			fk.saves[me].rev = int(b.rev)
			if fk.get("lost_reply", false):   # 寫進去了，但回音沒送到
				return {code = 0, body = null}
			return {code = 200, body = [{rev = int(b.rev)}]}
	return {code = 404, body = null}


## 畫面上（某一層）看得到的字全部接起來。
func dev_texts(n: Node) -> String:
	var out := ""
	if n is Label or n is Button:
		out += str(n.text) + "\n"
	for c in n.get_children():
		if not (c is CanvasItem) or c.visible:
			out += dev_texts(c)
	return out


## 介面測試：夜市招牌風的邊框和底圖（木框、燈泡、立體邊的按鈕、每個模式自己的底圖）。
func dev_uitest_ui() -> void:
	var dir := OS.get_user_data_dir()
	var keep_anim: bool = prof.opt.anim
	var names: Array = UI_BOX.keys() + ["mode_solo", "mode_online", "mode_cut", "mode_wheel", "mode_story"]
	dev_check("邊框和底圖的圖都在（art/ui）", names.all(func(n) -> bool: return ui_tex(str(n)) != null))
	# 哪些框會換
	var popup := sb(Color("241a3d"), GOLD, 3, 20, Color(0, 0, 0, 0.6), 16)
	var info := sb(Color(0, 0, 0, 0.4), Color(GOLD, 0.45), 2, 16)
	dev_check("深色金邊的大視窗換成有燈泡的木框，說明框換成木條板子（半透明的用淡的）", ui_kind(Vector2(500, 400), popup) == "window"
		and ui_kind(Vector2(250, 342), sb(Color(0.07, 0.05, 0.14, 0.9), Color(GOLD, 0.45), 2, 16)) == "board" and ui_kind(Vector2(800, 176), info) == "board_soft")
	dev_check("小的框、淺色的框、沒有邊的底、邊的顏色有別的意思的框都不換", ui_kind(Vector2(200, 60), popup) == "" and ui_kind(Vector2(400, 300), sb(PAPER, INK, 4, 18)) == ""
		and ui_kind(Vector2(900, 68), sb(Color(0.07, 0.05, 0.14, 0.72), NO_COLOR, 0, 12)) == "" and ui_kind(Vector2(390, 300), sb(Color(0.07, 0.05, 0.14, 0.9), Color("7bd0ff", 0.7), 2, 16)) == ""
		and ui_kind(Vector2(W, 312), sb(Color("3a2036"), Color(GOLD, 0.5), 3, 0)) == "")
	var host := plain(fx, Rect2(0, 0, 10, 10))
	var p1 := panel(host, Rect2(0, 0, 500, 400), popup)
	var p2 := panel(host, Rect2(0, 0, 500, 400), popup, true)
	dev_check("panel() 自己會換；指定照原樣畫的就不換", p1.get_theme_stylebox("panel") is StyleBoxTexture and p1.get_child_count() == 3
		and p2.get_theme_stylebox("panel") is StyleBoxFlat and p2.get_child_count() == 0)
	# 按鈕
	var b_small := mk_button(host, Rect2(0, 0, 160, 46), "小", 16, func() -> void: pass)
	var b_wide := mk_button(host, Rect2(0, 0, 480, 70), "寬", 16, func() -> void: pass)
	var b_big := mk_button(host, Rect2(0, 0, 200, 240), "大", 16, func() -> void: pass)
	var b_tiny := mk_button(host, Rect2(0, 0, 30, 24), "+", 12, func() -> void: pass)
	style_button(b_small, Color("9be38a"))
	var st_small: StyleBox = b_small.get_theme_stylebox("normal")
	dev_check("一般按鈕：底色照舊，加像素的立體邊；主選單那種寬的和大塊的選項是木框漆板；太小的維持原樣", st_small is StyleBoxTexture and st_small.texture_margin_left == 12.0
		and b_wide.get_theme_stylebox("normal").texture_margin_left == 15.0 and b_big.get_theme_stylebox("normal").texture_margin_left == 15.0
		and b_tiny.get_theme_stylebox("normal") is StyleBoxFlat)
	var im: Image = ui_tinted("btn", Color("9be38a")).get_image()
	var mid := im.get_pixel(im.get_width() / 2, im.get_height() / 2)
	var edge := im.get_pixel(im.get_width() / 2, 0)
	dev_check("染色：中間是按鈕自己的顏色，墨線不動；同一個顏色共用一份", mid.is_equal_approx(Color("9be38a")) and edge.is_equal_approx(INK)
		and b_small.get_theme_stylebox("normal") == ui_box("btn", Color("9be38a")) and b_small.get_theme_stylebox("hover") != st_small)
	host.queue_free()
	await frames(2)
	# 模式大圖
	var scenes := func() -> Array:
		var out: Array = []
		for t in start_layer.find_children("*", "TextureRect", true, false):
			if t.texture != null and str(t.texture.resource_path).contains("art/ui/mode_"):
				out.append(str(t.texture.resource_path).get_file().get_basename())
		return out
	opt_layer.visible = false
	render_special()
	await frames(2)
	dev_check("特殊模式對戰：黑白切、車輪戰、戰役各有自己的底圖", scenes.call() == ["mode_cut", "mode_wheel", "mode_story"])
	var lit_a: Array = get_tree().get_nodes_in_group("ui_bulbs_a").filter(func(n: Node) -> bool: return start_layer.is_ancestor_of(n))
	var lit_b: Array = get_tree().get_nodes_in_group("ui_bulbs_b").filter(func(n: Node) -> bool: return start_layer.is_ancestor_of(n))
	prof.opt.anim = true
	bulb_phase = -1
	bulbs_tick()
	var a0: float = lit_a[0].modulate.a
	var b0: float = lit_b[0].modulate.a
	bulb_phase = 1 - bulb_phase   # 假裝時間到了：換另一邊亮
	for i in 2:
		for n in get_tree().get_nodes_in_group("ui_bulbs_" + "ab"[i]):
			n.modulate.a = bulb_alpha(i, n)
	dev_check("招牌上的燈泡一顆隔一顆輪流亮", lit_a.size() == 3 and lit_b.size() == 3 and a0 != b0 and is_equal_approx(lit_a[0].modulate.a, b0) and is_equal_approx(lit_b[0].modulate.a, a0))
	var tile: Button = lit_a[0].get_parent()
	tile.mouse_entered.emit()
	dev_check("滑鼠移到模式大圖上：那一塊的燈全亮", is_equal_approx(lit_a[0].modulate.a, 1.0) and is_equal_approx(lit_b[0].modulate.a, 1.0)
		and (lit_a[1].modulate.a < 0.5 or lit_b[1].modulate.a < 0.5))
	tile.mouse_exited.emit()
	prof.opt.anim = false
	dev_check("關掉動態的時候燈不閃（全亮）", is_equal_approx(bulb_alpha(0, lit_a[1]), 1.0) and is_equal_approx(bulb_alpha(1, lit_b[1]), 1.0))
	prof.opt.anim = true
	await shot(dir + "/uitest_ui_special.png")
	render_normal()
	await frames(2)
	dev_check("一般對戰：電腦對戰、連線對戰各有自己的底圖", scenes.call() == ["mode_solo", "mode_online"])
	await shot(dir + "/uitest_ui_normal.png")
	render_solo()
	await frames(2)
	await shot(dir + "/uitest_ui_solo.png")
	render_menu()
	await frames(2)
	var faces := 0
	for c in start_layer.get_children():
		if c is Button and c.size == Vector2(480, 70) and c.get_theme_stylebox("normal") is StyleBoxTexture and c.get_theme_stylebox("normal").texture_margin_left == 15.0:
			faces += 1
	dev_check("主選單四個入口是木框漆板", faces == 4)
	await shot(dir + "/uitest_ui_menu.png")
	show_options()
	await frames(2)
	var win := 0
	for c in opt_layer.find_children("*", "Panel", true, false):
		if c.get_theme_stylebox("panel") == ui_box("window"):
			win += 1
	dev_check("設定視窗是有燈泡的木框", win == 1)
	# 網頁版的中文換行
	var sw := soft_breaks("（最多 10 枚），用銅板打出「手牌」。")
	dev_check("網頁版換行：中文字之間可以換行，標點不放行首、上引號不放行尾、數字和空白照舊", sw == "（最%s多 10 枚），%s用%s銅%s板%s打%s出%s「手%s牌」。".replace("%s", ZW)
		and soft_breaks("500／1500 金幣") == "500／" + ZW + "1500 金" + ZW + "幣" and soft_breaks("HB1abc 12") == "HB1abc 12" and soft_breaks(sw) == sw)
	dev_check("電腦版不動文字", not soft_wrap and soft_text("夜市黑白切") == "夜市黑白切")
	soft_wrap = true
	var sl := wrap_label(fx, Rect2(0, 0, 200, 60), "每回合多一枚銅板（最多 10 枚），用銅板打出手牌。", 14, CREAM)
	var sl_first: String = sl.text
	sl.text = "換一段字，看會不會補上"
	soft_tick()
	dev_check("網頁版換行：會換行的標籤自動補上換行的位置，後來改字也會補", sl_first.contains(ZW) and sl_first.replace(ZW, "") == "每回合多一枚銅板（最多 10 枚），用銅板打出手牌。"
		and sl.text == soft_breaks("換一段字，看會不會補上") and sl.text.contains(ZW))
	var raw := "每回合多一枚銅板（最多 10 枚），用銅板打出手牌。"
	dev_check("補了換行位置之後，字的寬度和行數跟原本一樣（塞進去的字看不見、不佔位置）", font.get_string_size(ZW, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x == 0.0
		and font.get_string_size(soft_breaks(raw), HORIZONTAL_ALIGNMENT_LEFT, -1, 14) == font.get_string_size(raw, HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
		and font.get_multiline_string_size(soft_breaks(raw), HORIZONTAL_ALIGNMENT_CENTER, 200, 14) == font.get_multiline_string_size(raw, HORIZONTAL_ALIGNMENT_CENTER, 200, 14))
	soft_wrap = false
	for n in fx.get_children():
		n.queue_free()
	await shot(dir + "/uitest_ui_options.png")
	opt_layer.visible = false
	prof.opt.anim = keep_anim
	show_start()
	print("UITEST UI DONE")


## 介面測試：帳號畫面、註冊登入、雲端存檔同步（用假的 Supabase，不連線）。
func dev_uitest_account() -> void:
	var o: Vector2 = stage.global_position
	for n in fx.get_children():
		n.queue_free()
	var keep: Dictionary = prof.duplicate(true)
	var dir := OS.get_user_data_dir()
	# 帳號和密碼的規定
	dev_check("帳號：只收英文、數字、底線，3～16 個字；密碼至少 6 個字", CLOUD.check("hanbao_01", "secret1") == "" and CLOUD.check("ab", "secret1") != ""
		and CLOUD.check("a".repeat(17), "secret1") != "" and CLOUD.check("憨包", "secret1") != "" and CLOUD.check("han bao", "secret1") != ""
		and CLOUD.check("hanbao", "12345") != "" and CLOUD.check("a@b.c", "secret1") != "" and CLOUD.check("abc", "123456") == "")
	dev_check("帳號不分大小寫（換成同一個信箱）", CLOUD.mail_of("HanBao") == CLOUD.mail_of("hanbao") and CLOUD.mail_of("abc").ends_with("@" + CLOUD.MAIL_DOMAIN))
	dev_check("還沒填 Supabase 的網址和金鑰、或是測試模式：沒有帳號功能，遊戲照舊", not account_ready() and not account_gate() and not cloud_on())
	# 存檔原封不動地來回（雲端拿下來的資料跟這台裝置的檔案走同一條路）
	prof.coins = 4321
	prof.crumbs = 77
	prof.stats.games = 12
	prof.stats.wins = 7
	# 先讀一次把用不到的東西清掉（前面的測試打完一趟黑白切，會留下已經結束的那一趟；讀檔本來就不收），再比來回一不一樣
	apply_profile(JSON.parse_string(JSON.stringify(prof)))
	var round1: String = JSON.stringify(prof)
	apply_profile(JSON.parse_string(round1))
	var round2: String = JSON.stringify(prof)
	if round2 != round1:   # 沒過的時候印出第一個不一樣的地方，才知道是哪一項
		var at := 0
		while at < mini(round1.length(), round2.length()) and round1[at] == round2[at]:
			at += 1
		print("  存檔來回不一樣：原本「%s」 讀回來「%s」" % [round1.substr(maxi(0, at - 60), 120), round2.substr(maxi(0, at - 60), 120)])
	dev_check("存檔轉成文字再讀回來，內容一樣", JSON.stringify(prof) == round1 and int(prof.coins) == 4321 and int(prof.crumbs) == 77)
	var odd: Dictionary = JSON.parse_string(round1)
	odd.cards["c_not_here_yet"] = 2
	apply_profile(odd)
	var kept1: bool = int(prof.cards_kept.get("c_not_here_yet", 0)) == 2 and not prof.cards.has("c_not_here_yet")
	apply_profile(JSON.parse_string(JSON.stringify(prof)))
	dev_check("這台裝置不認得的自訂卡：張數另外留著，不會在來回同步的時候弄丟", kept1 and int(prof.cards_kept.get("c_not_here_yet", 0)) == 2)
	prof.cards_kept = {}
	# 假的後端接上去
	dev_fk = {users = {}, tokens = {}, refresh = {}, saves = {}, seq = 0, ttl = 3600, down = false, calls = 0}
	cloud.fake = dev_fake_cloud
	cloud.load_session()
	acct_on = true
	apply_profile(null)
	dev_check("新玩家開遊戲：先看到登入畫面", account_ready() and account_gate() and prof_fresh())
	render_menu()
	await frames(2)
	var txt: String = dev_texts(start_layer)
	dev_check("登入畫面：登入、註冊新帳號、先不登入，沒有返回鍵", screen == "account" and txt.contains("登入\n") and txt.contains("註冊新帳號") and txt.contains("先不登入，用訪客玩")
		and not txt.contains("返回") and acct_gate)
	await shot(dir + "/uitest_account_gate.png")
	await dev_click(o + Vector2(640, 473))
	dev_check("按「先不登入」：進主畫面，之後不再問", screen == "menu" and cloud.skip and not account_gate() and not cloud.signed_in())
	txt = dev_texts(start_layer)
	dev_check("主畫面左上角有「登入／註冊」", txt.contains("登入／註冊"))
	await frames(2)
	await shot(dir + "/uitest_account_menu_guest.png")
	# 訪客先玩出一點進度，再註冊
	prof.coins = 2500
	prof.stats.games = 3
	prof.stats.wins = 2
	save_profile()
	dev_check("訪客存檔不會碰雲端", int(dev_fk.calls) == 0 and cloud_push_at == 0)
	await dev_click(o + Vector2(135, 39))
	txt = dev_texts(start_layer)
	dev_check("從主畫面點進帳號畫面：有返回鍵，沒有「先不登入」", screen == "account" and txt.contains("返回") and not txt.contains("先不登入") and not acct_gate)
	await dev_click(o + Vector2(640, 399))
	dev_check("按「註冊新帳號」：跳出三個欄位（帳號、密碼、再打一次），密碼不顯示", acct_box != null and acct_edits.size() == 3 and not acct_edits[0].secret
		and acct_edits[1].secret and acct_edits[2].secret)
	await frames(2)
	await shot(dir + "/uitest_account_signup.png")
	acct_edits[0].text = "Hanbao_Fan"
	acct_edits[1].text = "secret1"
	acct_edits[2].text = "secret2"
	account_form_ok("signup")
	await frames(2)
	txt = dev_texts(start_layer)
	dev_check("兩次密碼不一樣：不送出，視窗留著、帳號還在、說哪裡不對", acct_box != null and txt.contains("兩次打的密碼不一樣") and acct_edits[0].text == "Hanbao_Fan"
		and int(dev_fk.calls) == 0 and not cloud.signed_in())
	acct_edits[1].text = "123"
	acct_edits[2].text = "123"
	account_form_ok("signup")
	await frames(2)
	dev_check("密碼太短：不送出", dev_texts(start_layer).contains("密碼至少要 6 個字") and int(dev_fk.calls) == 0)
	acct_edits[1].text = "secret1"
	acct_edits[2].text = "secret1"
	account_form_ok("signup")
	for i in 40:
		await frames(1)
		if not cloud_busy and cloud.signed_in() and acct_veil == null:
			break
	await frames(3)
	var uid1: String = cloud.uid
	dev_check("註冊成功：直接是登入狀態", cloud.signed_in() and cloud.acct == "Hanbao_Fan" and dev_fk.users.has(uid1) and str(dev_fk.users[uid1].email) == "hanbao_fan@" + CLOUD.MAIL_DOMAIN)
	dev_check("註冊時把這台裝置的進度帶進帳號", dev_fk.saves.has(uid1) and int(dev_fk.saves[uid1].data.coins) == 2500 and int(dev_fk.saves[uid1].rev) == 1
		and int(cloud.rev) == 1 and not cloud.dirty and int(prof.coins) == 2500)
	txt = dev_texts(start_layer)
	dev_check("帳號畫面換成登入後的樣子：帳號名稱、同步狀態、換密碼、登出、刪除帳號", screen == "account" and txt.contains("Hanbao_Fan") and txt.contains("進度已經存到雲端")
		and txt.contains("換密碼") and txt.contains("登出") and txt.contains("刪除帳號"))
	await shot(dir + "/uitest_account_signed.png")
	render_menu()
	await frames(2)
	dev_check("主畫面左上角換成帳號名稱", dev_texts(start_layer).contains("Hanbao_Fan") and not dev_texts(start_layer).contains("登入／註冊"))
	await shot(dir + "/uitest_account_menu.png")
	# 存檔 → 自動上傳
	prof.coins = 2600
	save_profile()
	dev_check("登入後存檔：記下還沒上傳，排幾秒後傳", cloud.dirty and cloud_push_at != 0)
	save_profile()
	save_profile()
	cloud_push_at = 1
	for i in 20:
		await frames(1)
		if not cloud_busy and not cloud.dirty:
			break
	dev_check("時間到自動上傳：雲端是新的進度，版本加一", int(dev_fk.saves[uid1].data.coins) == 2600 and int(dev_fk.saves[uid1].rev) == 2 and int(cloud.rev) == 2
		and not cloud.dirty and cloud_push_at == 0 and cloud_state == "ok")
	# 斷線
	dev_fk.down = true
	prof.coins = 2700
	save_profile()
	await cloud_push()
	dev_check("連不上雲端：進度留在這台裝置，記著還沒上傳，等一下再試", cloud.dirty and cloud_state == "offline" and cloud_push_at != 0 and cloud.signed_in()
		and int(dev_fk.saves[uid1].data.coins) == 2600 and cloud_status_text().contains("連不上"))
	dev_fk.down = false
	await cloud_push()
	dev_check("連上之後補傳", not cloud.dirty and int(dev_fk.saves[uid1].data.coins) == 2700 and int(dev_fk.saves[uid1].rev) == 3 and cloud_state == "ok")
	# 別台裝置存過、這台沒改：直接接上雲端的
	dev_fk.saves[uid1].data.coins = 9000
	dev_fk.saves[uid1].rev = 4
	await cloud_sync()
	await frames(2)
	dev_check("別台裝置玩過、這台沒有新進度：直接接上雲端的，不用問", int(prof.coins) == 9000 and int(cloud.rev) == 4 and not cloud.dirty and cloud_wait.is_empty()
		and not cloud_asking() and screen == "menu")
	# 兩邊都改過：問玩家
	dev_fk.saves[uid1].data.coins = 9500
	dev_fk.saves[uid1].rev = 5
	prof.coins = 9100
	save_profile()
	await cloud_push()
	await frames(2)
	txt = dev_texts(start_layer)
	dev_check("兩邊都改過：不自己決定，跳出視窗列出兩份進度", cloud_asking() and txt.contains("要用哪一份進度") and txt.contains("金幣 9,500") and txt.contains("金幣 9,100")
		and int(dev_fk.saves[uid1].data.coins) == 9500 and int(prof.coins) == 9100)
	await shot(dir + "/uitest_account_choose.png")
	await dev_click(o + Vector2(435, 476))
	await frames(2)
	dev_check("選「用雲端的」：這台裝置換成雲端的進度", not cloud_asking() and int(prof.coins) == 9500 and int(cloud.rev) == 5 and not cloud.dirty and cloud_wait.is_empty())
	dev_fk.saves[uid1].data.coins = 9900
	dev_fk.saves[uid1].rev = 6
	prof.coins = 9600
	save_profile()
	await cloud_push()
	await frames(2)
	dev_check("再一次兩邊都改過：又跳出視窗", cloud_asking() and int(prof.coins) == 9600)
	await dev_click(o + Vector2(845, 476))
	for i in 20:
		await frames(1)
		if not cloud_busy and not cloud.dirty:
			break
	dev_check("選「用這台裝置的」：蓋掉雲端的", not cloud_asking() and int(prof.coins) == 9600 and int(dev_fk.saves[uid1].data.coins) == 9600 and int(dev_fk.saves[uid1].rev) == 7
		and int(cloud.rev) == 7)
	# 對戰中不換進度
	dev_fk.saves[uid1].data.coins = 100
	dev_fk.saves[uid1].rev = 8
	prof.coins = 9700
	cloud.dirty = true
	screen = "solo"
	await cloud_sync()
	dev_check("不在主畫面的時候發現雲端有另一份：先放著，不打斷", not cloud_wait.is_empty() and not cloud_asking() and int(prof.coins) == 9700)
	await cloud_push()
	dev_check("還沒挑之前不會把這台裝置的傳上去蓋掉雲端", int(dev_fk.saves[uid1].data.coins) == 100)
	render_menu()
	await frames(3)
	dev_check("回到主畫面才問", cloud_asking())
	cloud_keep_local()
	for i in 20:
		await frames(1)
		if not cloud_busy and not cloud.dirty:
			break
	# 換密碼
	open_account()
	await frames(1)
	account_submit("pass", "", "newpass9", "newpass9")
	for i in 20:
		await frames(1)
		if acct_veil == null:
			break
	await frames(2)
	dev_check("換密碼", str(dev_fk.users[uid1].pw) == "newpass9" and dev_texts(start_layer).contains("密碼換好了") and cloud.signed_in())
	# 登出：這台裝置的進度留著
	prof.coins = 9800
	save_profile()
	await account_logout()
	await frames(2)
	dev_check("登出：先把沒傳的傳上去；變回訪客，這台裝置的進度還在", not cloud.signed_in() and int(dev_fk.saves[uid1].data.coins) == 9800 and int(prof.coins) == 9800
		and screen == "account" and dev_texts(start_layer).contains("註冊新帳號") and not account_gate())
	# 登入：密碼不對、帳號重複
	account_submit("login", "hanbao_fan", "secret1", "secret1")
	for i in 20:
		await frames(1)
		if acct_box != null:
			break
	dev_check("舊密碼登不進去：說帳號或密碼不對，視窗留著", not cloud.signed_in() and acct_box != null and dev_texts(start_layer).contains("帳號或密碼不對"))
	await frames(2)
	await shot(dir + "/uitest_account_login_bad.png")
	account_form_close()
	account_submit("signup", "HANBAO_fan", "whatever1", "whatever1")
	for i in 20:
		await frames(1)
		if acct_box != null:
			break
	dev_check("註冊已經有人用的帳號（大小寫不同也算）：說換一個名字", not cloud.signed_in() and dev_texts(start_layer).contains("已經有人用了") and dev_fk.users.size() == 1)
	account_form_close()
	account_submit("login", "hanbao_fan", "newpass9", "")
	for i in 40:
		await frames(1)
		if cloud.signed_in() and not cloud_busy and acct_veil == null:
			break
	await frames(2)
	dev_check("用新密碼登入同一個帳號：直接接回去，不用挑", cloud.signed_in() and cloud.uid == uid1 and not cloud_asking() and int(prof.coins) == 9800 and int(cloud.rev) == int(dev_fk.saves[uid1].rev))
	# 第二個帳號：這台裝置有進度、雲端也有 → 要挑
	await account_logout()
	account_submit("signup", "second_one", "pass22", "pass22")
	for i in 40:
		await frames(1)
		if cloud.signed_in() and not cloud_busy and acct_veil == null:
			break
	await frames(2)
	var uid2: String = cloud.uid
	dev_check("同一台裝置再註冊一個帳號：兩個帳號各有各的存檔", uid2 != uid1 and dev_fk.saves.has(uid2) and dev_fk.saves.size() == 2 and int(cloud.rev) == 1)
	await account_logout()
	prof.coins = 1234   # 登出之後用訪客身分又玩了一下：這台裝置上的進度跟哪個帳號的雲端都不一樣
	account_submit("login", "Hanbao_Fan", "newpass9", "")
	for i in 40:
		await frames(1)
		if cloud.signed_in() and not cloud_busy and acct_veil == null:
			break
	await frames(2)
	dev_check("換登入另一個帳號、這台裝置上有別的進度：跳出視窗讓玩家挑", cloud.uid == uid1 and cloud_asking())
	cloud_take()
	await frames(2)
	# 在全新的裝置登入：直接拿雲端的
	await account_logout()
	apply_profile(null)
	cloud.load_session()
	dev_fk.saves[uid1].data.coins = 7777
	account_submit("login", "hanbao_fan", "newpass9", "")
	for i in 40:
		await frames(1)
		if cloud.signed_in() and not cloud_busy and acct_veil == null:
			break
	await frames(2)
	dev_check("在全新的裝置登入：直接接上雲端的進度", cloud.signed_in() and not cloud_asking() and int(prof.coins) == 7777 and int(prof.stats.games) == 3)
	# 憑證過期：自動換新的；換不到就變回訪客
	cloud.expires = 0.0
	var tok0: String = cloud.access
	prof.coins = 7800
	save_profile()
	await cloud_push()
	dev_check("存取憑證過期：自己換一張新的再上傳", cloud.access != tok0 and int(dev_fk.saves[uid1].data.coins) == 7800 and cloud.signed_in())
	cloud.expires = 0.0
	dev_fk.refresh.clear()
	prof.coins = 7900
	save_profile()
	render_menu()
	await cloud_push()
	await frames(2)
	dev_check("登入過期：變回訪客，進度留在這台裝置，主畫面提醒再登入一次", not cloud.signed_in() and int(prof.coins) == 7900 and dev_texts(start_layer).contains("登入過期") and screen == "menu")
	# 開遊戲時的同步
	account_submit("login", "hanbao_fan", "newpass9", "")
	for i in 40:
		await frames(1)
		if cloud.signed_in() and not cloud_busy and acct_veil == null and not cloud_asking():
			break
	if cloud_asking():
		cloud_keep_local()
	for i in 20:
		await frames(1)
		if not cloud_busy and not cloud.dirty:
			break
	dev_fk.saves[uid1].data.coins = 8888
	dev_fk.saves[uid1].rev = int(dev_fk.saves[uid1].rev) + 1
	cloud_boot = true
	render_menu()
	await frames(1)
	dev_check("開遊戲時已經登入：主畫面先蓋著「正在讀雲端的進度」", acct_veil != null and dev_texts(start_layer).contains("正在讀雲端的進度"))
	await cloud_boot_sync()
	await frames(2)
	dev_check("讀完接上雲端的進度，遮罩收掉", not cloud_boot and acct_veil == null and int(prof.coins) == 8888 and screen == "menu")
	# 刪除帳號
	open_account()
	await frames(1)
	account_delete()
	await frames(1)
	dev_check("刪除帳號要再按一次才算", cloud.signed_in() and dev_fk.users.has(uid1) and dev_texts(start_layer).contains("再按一次"))
	await shot(dir + "/uitest_account_delete.png")
	await account_delete()
	await frames(2)
	dev_check("刪除帳號：帳號和雲端存檔都沒了，這台裝置的進度還在", not cloud.signed_in() and not dev_fk.users.has(uid1) and not dev_fk.saves.has(uid1) and dev_fk.saves.has(uid2)
		and int(prof.coins) == 8888 and dev_texts(start_layer).contains("都刪掉了"))
	# 從開遊戲的登入畫面直接註冊
	cloud.load_session()
	render_menu()
	await frames(1)
	var gate_ok: bool = screen == "account" and acct_gate
	account_submit("signup", "gate_one", "pass33", "pass33")
	for i in 40:
		await frames(1)
		if cloud.signed_in() and not cloud_busy and acct_veil == null:
			break
	await frames(2)
	dev_check("從開遊戲的登入畫面註冊：註冊完直接進主畫面", gate_ok and screen == "menu" and cloud.signed_in() and dev_texts(start_layer).contains("gate_one")
		and dev_texts(start_layer).contains("歡迎，gate_one"))
	# 帳號連得上、資料表讀不到（網頁版把回應解壓縮兩次的那個毛病就是這個樣子）
	await account_logout()
	dev_fk.rest_down = true
	account_submit("login", "gate_one", "pass33", "")
	for i in 40:
		await frames(1)
		if cloud.signed_in() and not cloud_busy and acct_veil == null:
			break
	await frames(2)
	txt = dev_texts(start_layer)
	dev_check("登入成功但讀不到雲端的進度：照實說連不上，不說已經存好，排好等一下自己再試", cloud.signed_in() and cloud_state == "offline" and cloud_push_at != 0
		and txt.contains("現在連不上雲端") and not txt.contains("已經登入。") and cloud_status_text().contains("連不上"))
	dev_fk.rest_down = false
	cloud_push_at = 1
	for i in 40:
		await frames(1)
		if not cloud_busy and cloud_state == "ok":
			break
	dev_check("時間到自己再對一次：對上了", cloud_state == "ok" and cloud_push_at == 0 and int(cloud.rev) == int(dev_fk.saves[cloud.uid].rev) and not cloud.dirty)
	# 上傳其實成功、回音沒收到：下次對資料時認得出雲端那一版是自己傳的，不跳視窗
	var uid3: String = cloud.uid
	dev_fk.lost_reply = true
	prof.coins = int(prof.coins) + 5
	save_profile()
	await cloud_push()
	var srv_rev: int = int(dev_fk.saves[uid3].rev)
	dev_check("上傳寫進雲端了但回音沒收到：這台裝置以為沒傳成功", cloud_state == "offline" and cloud.dirty and srv_rev == int(cloud.rev) + 1
		and int(dev_fk.saves[uid3].data.coins) == int(prof.coins) and cloud.last_err != "")
	open_account()
	await frames(1)
	dev_check("帳號畫面的連不上訊息後面帶著原因代碼", dev_texts(start_layer).contains("連不上雲端") and dev_texts(start_layer).contains("（代碼 "))
	render_menu()
	dev_fk.lost_reply = false
	await cloud_sync()
	await frames(2)
	dev_check("下次對資料：認得出雲端那一版是自己傳的，直接接上，不用挑", not cloud_asking() and cloud_wait.is_empty() and int(cloud.rev) == srv_rev and not cloud.dirty
		and cloud_state == "ok" and int(dev_fk.saves[uid3].rev) == srv_rev)
	dev_fk.lost_reply = true
	prof.coins = int(prof.coins) + 5
	save_profile()
	await cloud_push()
	dev_fk.lost_reply = false
	prof.coins = int(prof.coins) + 5
	save_profile()
	await cloud_sync()
	await frames(2)
	dev_check("回音沒收到之後又玩了一下：接上之後把新的進度再傳上去，也不用挑", not cloud_asking() and not cloud.dirty and int(dev_fk.saves[uid3].data.coins) == int(prof.coins)
		and int(cloud.rev) == int(dev_fk.saves[uid3].rev) and int(cloud.rev) == srv_rev + 2)
	# 換一台裝置登入，兩邊的內容剛好一模一樣：不用挑
	await account_logout()
	cloud.load_session()
	cloud.skip = true
	account_submit("login", "gate_one", "pass33", "")
	for i in 40:
		await frames(1)
		if cloud.signed_in() and not cloud_busy and acct_veil == null:
			break
	await frames(2)
	dev_check("這台裝置的進度跟雲端一模一樣：直接接上，不跳視窗", cloud.signed_in() and not cloud_asking() and cloud_wait.is_empty() and int(cloud.rev) == int(dev_fk.saves[uid3].rev)
		and not cloud.dirty and not prof_fresh())
	# 收尾
	acct_on = false
	cloud.fake = Callable()
	cloud.load_session()
	cloud_wait = {}
	cloud_state = ""
	cloud_push_at = 0
	acct_note = ""
	prof = keep
	my_hero = prof.hero
	render_menu()
	await frames(2)


## 介面測試：攤販表情、黑白切加辣、多副牌組、牌組代碼（--uitest --only=books）。
func dev_uitest_books() -> void:
	var o: Vector2 = stage.global_position
	var dir := OS.get_user_data_dir()
	var keep: Dictionary = prof.duplicate(true)
	var keep_hero := my_hero
	var keep_meta := meta_on
	meta_on = true
	prof.login = {day = META.today(), n = 1}
	prof.tutor = true
	for n in fx.get_children():
		n.queue_free()

	# ---- 多副牌組
	for id in DB.pool("neutral") + DB.pool("chicken"):
		prof.cards[id] = 2
	prof.books = {}
	prof.decks.chicken = clean_deck("chicken", DB.starter_of("chicken"), false)
	var first: Array = prof.decks.chicken.duplicate()
	my_hero = "chicken"
	render_prep()
	await frames(2)
	await shot(dir + "/uitest_prep_books.png")
	dev_check("牌組本：舊存檔只有一副，叫「牌組 1」", book("chicken").list.size() == 1 and deck_name("chicken") == "牌組 1")
	open_decks("chicken", "prep")
	await frames(2)
	await dev_click(o + deck_btns["copy"].get_rect().get_center())
	dev_check("牌組本：複製一副，內容一樣，並且換成用它", book("chicken").list.size() == 2 and int(book("chicken").at) == 1 and prof.decks.chicken == first)
	prof.decks.chicken.remove_at(0)
	dev_check("牌組本：改這一副不會動到原來那一副", book("chicken").list[0].deck == first and book("chicken").list[1].deck.size() == first.size() - 1)
	render_decks()
	await frames(2)
	await dev_click(o + deck_btns["new"].get_rect().get_center())
	dev_check("牌組本：新增一副空的", book("chicken").list.size() == 3 and prof.decks.chicken.is_empty())
	var nb: Button = deck_btns["name2"]
	await dev_click(o + nb.get_global_rect().get_center() - stage.global_position)
	dev_check("改名：跳出輸入框，裡面是原本的名字", ask_edit != null and is_instance_valid(ask_edit) and ask_edit.text == deck_name("chicken"))
	await shot(dir + "/uitest_deck_rename.png")
	ask_edit.text = "媽媽說不可以放辣"
	ask_edit.text_submitted.emit(ask_edit.text)
	await frames(3)
	dev_check("改名：按確定就改好了", deck_name("chicken") == "媽媽說不可以放辣" and screen == "decks")
	dev_check("改名：去掉換行和前後空白、最多 %d 個字" % NAME_MAX, clean_name("  一二三\n四五六七八九十甲乙丙丁  ", "x") == "一二三四五六七八九十甲乙" and clean_name(" \n ", "x") == "x")
	book_rename("chicken", 2, "   ")
	dev_check("改名：空的就維持原來的名字", deck_name("chicken").begins_with("媽媽說"))
	await dev_click(o + Vector2(250, 84 + 38))
	dev_check("牌組本：點一列就換成用那一副", int(book("chicken").at) == 0 and prof.decks.chicken == first)
	await shot(dir + "/uitest_decks.png")
	# 存檔讀回來
	var saved: Dictionary = JSON.parse_string(JSON.stringify(prof.books))
	prof.books = {}
	load_books(saved)
	dev_check("牌組本：存檔讀回來，名字、張數、正在用哪一副都一樣", book("chicken").list.size() == 3 and int(book("chicken").at) == 0 and str(book("chicken").list[2].name).begins_with("媽媽說")
		and book("chicken").list[1].deck.size() == first.size() - 1)
	load_books({chicken = {at = 99, list = [{name = 5, deck = ["no_such", "pepper"]}, "x", {name = "a"}]}, tofu = 3})
	dev_check("牌組本：壞掉的存檔也讀得進來", book("chicken").list.size() == 1 and prof.decks.chicken == first)
	prof.books = {}
	load_books(saved)
	# 刪除
	render_decks()
	await frames(2)
	var db_: Button = deck_btns["del1"]
	await dev_click(db_.get_global_rect().get_center())
	dev_check("刪除：按第一次只是問，還沒刪", book("chicken").list.size() == 3 and db_.text == "真的刪除？")
	await dev_click(db_.get_global_rect().get_center())
	dev_check("刪除：再按一次才刪掉，正在用的那一副不變", book("chicken").list.size() == 2 and prof.decks.chicken == first and int(book("chicken").at) == 0)
	book_delete("chicken", 0)
	dev_check("刪除：刪掉正在用的就換成下一副", book("chicken").list.size() == 1 and prof.decks.chicken.is_empty() and deck_name("chicken").begins_with("媽媽說"))
	book_delete("chicken", 0)
	render_decks()
	dev_check("刪除：最後一副不能刪", book("chicken").list.size() == 1 and deck_btns["del0"].disabled)
	for i in 9:
		book_add("chicken", "", first)
	render_decks()
	await frames(2)
	dev_check("牌組本：最多 %d 副，滿了不能再加" % MAX_BOOK, book("chicken").list.size() == MAX_BOOK and deck_btns["new"].disabled and deck_btns["copy"].disabled and not deck_btns["paste"].disabled)
	await shot(dir + "/uitest_decks_full.png")
	open_editor("chicken")
	await frames(2)
	await shot(dir + "/uitest_editor_name.png")
	await dev_click(o + Vector2(320, 38))
	dev_check("編排牌組：按左上角的牌組名稱可以換一副", screen == "decks" and decks_from == "editor")

	# ---- 牌組代碼
	var nos := {}
	for id in DB.CARDS:
		nos[card_no(str(id))] = true
	dev_check("代碼：%d 張卡的號碼都不一樣" % DB.CARDS.size(), nos.size() == DB.CARDS.size())
	var all_ok := true
	for hid in DB.HEROES:
		var d: Array = clean_deck(str(hid), ai_deck(str(hid), [], 2), false)
		var r := read_code("哈囉\n【憨包戰紀】某某「我的 最愛」\n%s，快來用" % deck_code(str(hid), d))
		var a1 := d.duplicate()
		var b1: Array = r.get("deck", []).duplicate()
		a1.sort()
		b1.sort()
		all_ok = all_ok and r.err == "" and r.hid == str(hid) and a1 == b1 and r.unknown == 0 and r.name == "我的 最愛"
	dev_check("代碼：六位攤販的牌組都能原封不動還原，夾在別的字裡也找得到", all_ok)
	var code := deck_code("chicken", first)
	var spoiled := code.left(8) + ("A" if code[8] != "A" else "B") + code.substr(9)
	dev_check("代碼：少一段、改一個字、亂打，都會說看不懂", read_code(code.left(code.length() - 4)).err != "" and read_code(spoiled).err != "" and read_code("你好").err != "" and read_code("").err != "")
	print("代碼長度：", code.length())
	prof.books.chicken = {at = 0, list = [{name = "牌組 1", deck = first.duplicate()}]}
	prof.decks.chicken = prof.books.chicken.list[0].deck
	decks_from = "prep"
	render_decks()
	await frames(2)
	await dev_click(deck_btns["code0"].get_global_rect().get_center())
	await shot(dir + "/uitest_code_copy.png")
	dev_check("代碼：按「牌組代碼」就複製好了", find_code(copied) == code)
	ask_box.queue_free()
	await frames(2)
	# 貼上：少了一張
	var lost: String = first[0]
	prof.cards[lost] = 0
	await dev_click(o + deck_btns["paste"].get_rect().get_center())
	dev_check("貼上：跳出輸入框", is_instance_valid(ask_edit))
	ask_edit.text = "【憨包戰紀】雞排伯「阿寶的牌組」" + code
	ask_edit.text_submitted.emit(ask_edit.text)
	await frames(4)
	dev_check("貼上：先看內容", screen == "code" and code_deck.deck.size() == first.size())
	await shot(dir + "/uitest_code_view.png")
	await dev_click(o + deck_btns["save"].get_rect().get_center())
	await frames(2)
	dev_check("貼上：存成新的一副，用朋友取的名字，沒有的卡先空著", screen == "editor" and book("chicken").list.size() == 2 and deck_name("chicken") == "阿寶的牌組"
		and prof.decks.chicken.size() == first.size() - first.count(lost) and not prof.decks.chicken.has(lost))
	book_use("chicken", 0)
	paste_code(code)
	await frames(3)
	await dev_click(o + deck_btns["replace"].get_rect().get_center())
	dev_check("貼上：取代正在用的那一副，副數不變", book("chicken").list.size() == 2 and not prof.decks.chicken.has(lost) and deck_name("chicken") == "牌組 1")
	paste_code("亂七八糟")
	await frames(2)
	dev_check("貼上：看不懂就留在原地", screen == "editor" and code_deck.is_empty())

	# ---- 黑白切加辣
	prof.cut = cut_blank("chicken")
	prof.cut.on = false
	prof.stats.cut_spice = 0
	prof.stats.cut_clears = 0
	prof.coins = 5000
	cut_pick = 3
	cut_note = ""
	render_cut()
	await frames(2)
	dev_check("辣度：還沒全破過只能選原味", cut_pick == 0 and spice_open() == 0)
	await shot(dir + "/uitest_spice_lock.png")
	prof.stats.cut_clears = 2
	dev_check("辣度：以前全破過的玩家直接開放小辣", spice_open() == 1 and spice_title(spice_done()) == META.CUT_SPICE[0].title)
	prof.stats.cut_spice = 3
	render_cut()
	await frames(2)
	await dev_click(o + Vector2(64 + 3 * 292 + 138, 406))
	dev_check("辣度：全破中辣之後可以選大辣", cut_pick == 3)
	await shot(dir + "/uitest_spice.png")
	await dev_click(o + Vector2(640, 586))
	var c: Dictionary = prof.cut
	dev_check("辣度：開始之後這一趟就是大辣", c.on and int(c.spice) == 3)
	var sc = JSON.parse_string(JSON.stringify(c))
	load_cut(sc)
	c = prof.cut
	dev_check("辣度：關掉重開還是大辣", int(c.spice) == 3)
	var sid: String = str(c.hero)
	c.deck = clean_deck(sid, ai_deck(sid, [], 2), false)
	c.offer = []
	c.boons = {}
	c.phase = "map"
	c.pick = []
	cut_fix()
	var fi := -1
	for i in c.map.size():
		if str(c.map[i].t) == "fight" and fi < 0:
			fi = i
	c.at = fi
	var o3 := cut_fight_opts()
	c.spice = 0
	var o0 := cut_fight_opts()
	dev_check("大辣：對手多 %d 點生命，普通的攤子不叫幫手" % META.CUT_SPICE_HP, int(o3.foe_hp) - int(o0.foe_hp) == META.CUT_SPICE_HP and o3.sr.is_empty() and o0.sr.is_empty())
	dev_check("原味：打贏回 %d、廟口照舊" % META.CUT_WIN_HEAL, cut_win_heal() == META.CUT_WIN_HEAL and cut_shrine_rate() == META.CUT_SHRINE_HEAL)
	c.spice = 2
	dev_check("中辣：打贏不回血、廟口回兩成", cut_win_heal() == 0 and cut_shrine_amount() == ceili(int(c.max_hp) * META.CUT_SPICE_SHRINE))
	c.spice = 3
	c.map[fi].t = "fight"
	await shot(dir + "/uitest_spice_map.png")
	# 大辣的頭目：剩一半叫幫手
	c.act = 2
	c.at = c.map.size() - 1
	c.fight = true
	c.foe = str(c.boss)
	cut_fight()
	speed = 0.0
	await begin_play()
	var hf: Dictionary = P(1).hero
	dev_check("大辣：頭目帶著叫幫手的規則", G.sr.has("rage"))
	var ob := cut_fight_opts()
	prof.cut.spice = 2
	dev_check("大辣：頭目多一枚銅板", int(ob.foe_coin) == int(cut_fight_opts().foe_coin) + 1)
	prof.cut.spice = 3
	P(1).board.clear()
	hf.hp = int(hf.max_hp / 2.0)
	story_foe_turn()
	await frames(2)
	dev_check("大辣：頭目剩一半生命叫來兩個幫手，只叫一次", P(1).board.size() == META.CUT_SPICE_HELP.size() and G.get("raged", false))
	mull_layer.visible = false
	render()
	await shot(dir + "/uitest_spice_boss.png")
	var coin0 := int(prof.coins)
	var cr0 := int(prof.crumbs)
	prof.stats.cut_spice = 3
	hf.hp = 0
	check_over()
	dev_check("大辣全破：獎金 %d、屑屑 %d、拿到最高稱號" % [cut_prize(2, 3), int(META.CUT_SPICE[3].crumbs)], not prof.cut.on and int(prof.coins) >= coin0 + cut_prize(2, 3)
		and int(prof.crumbs) >= cr0 + int(META.CUT_SPICE[3].crumbs) and int(prof.stats.cut_spice) == 4 and spice_title(spice_done()) == "大辣傳說")
	speed = 1.0
	await show_game_over()
	await pause(1.2)
	await shot(dir + "/uitest_spice_win.png")
	show_start()
	await frames(2)
	await shot(dir + "/uitest_spice_menu.png")
	render_records()
	await frames(2)
	await shot(dir + "/uitest_spice_records.png")

	# ---- 攤販表情
	var miss: Array = []
	for hid in DB.HEROES:
		for k in MOOD_MARKS:
			if art_tex("face/%s_%s" % [hid, k]) == null:
				miss.append("%s_%s" % [hid, k])
	dev_check("表情：六位攤販各 %d 張圖都在 %s" % [MOOD_MARKS.size(), miss], miss.is_empty())
	meta_on = false
	new_game("chicken", "tofu")
	while G.first != 0:
		new_game("chicken", "tofu")
	speed = 0.0
	await begin_play()
	speed = 1.0
	mull_layer.visible = false
	P(0).hero.hp = 30
	P(1).hero.hp = 30
	render()
	mood_flash = [{}, {}]
	dev_check("表情：平常就是原本的臉", mood_now(0) == "" and mood_now(1) == "")
	P(1).hero.hp = 26
	render()
	dev_check("表情：生命變少就露出受傷的臉", mood_now(1) == "hurt" and mood_shown[1] == "hurt")
	await shot(dir + "/uitest_mood_hurt.png")
	await pause(1.6)
	dev_check("表情：過一下會恢復", mood_shown[1] == "")
	P(0).hero.hp = 8
	render()
	await pause(1.6)
	dev_check("表情：生命 10 點以下變緊張", mood_shown[0] == "worry")
	set_mood(1, "proud", 3000)
	await pause(0.5)
	await shot(dir + "/uitest_mood_worry.png")
	dev_check("表情：放大招得意", mood_shown[1] == "proud")
	P(1)["alias"] = STORY.CAST.robot
	mood_flash = [{}, {}]
	set_mood(1, "hurt", 3000)
	render()
	dev_check("表情：故事裡的對手沒有表情圖，用小記號也不會壞", mood_shown[1] == "hurt")
	await shot(dir + "/uitest_mood_npc.png")
	P(1).erase("alias")
	P(1).hero.hp = 0
	check_over()
	dev_check("表情：贏了笑、輸了哭", mood_now(0) == "happy" and mood_now(1) == "sad")
	await show_game_over()
	await pause(1.2)
	await shot(dir + "/uitest_mood_over.png")
	show_start()
	prof = keep
	my_hero = keep_hero
	meta_on = keep_meta
	cut_pick = 0
	speed = 1.0
	show_start()


## 編牌組的篩選、熟練度獎勵、攤販踢館。
func dev_uitest_story() -> void:
	var o: Vector2 = stage.global_position
	var dir := OS.get_user_data_dir()
	var keep: Dictionary = prof.duplicate(true)
	var keep_hero := my_hero
	var keep_meta := meta_on
	meta_on = true
	prof.login = {day = META.today(), n = 1}   # 不要跳出每日簽到
	prof.tutor = true
	for n in fx.get_children():
		n.queue_free()
	show_start()
	# ---- 篩選
	open_editor("chicken")
	await frames(2)
	var all_n: int = DB.pool("neutral").size()
	dev_check("篩選：一打開什麼都沒選，全部的卡都看得到", DB.pool("neutral").filter(filter_ok).size() == all_n and not filter_btns.has("clear"))
	grid_page = 2
	await dev_click(o + filter_btns["spell"].get_rect().get_center())
	var got: Array = DB.pool("neutral").filter(filter_ok)
	dev_check("篩選：按「法術」只剩法術，並且回到第一頁", not got.is_empty() and got.all(func(id) -> bool: return DB.CARDS[id].type == "spell") and grid_page == 0)
	await dev_click(o + filter_btns[1].get_rect().get_center())
	await dev_click(o + filter_btns[2].get_rect().get_center())
	got = DB.pool("neutral").filter(filter_ok)
	dev_check("篩選：再選 2 和 3，只剩 2、3 費的法術", not got.is_empty() and got.all(func(id) -> bool: return DB.CARDS[id].type == "spell" and int(DB.CARDS[id].cost) in [2, 3]))
	await shot(dir + "/uitest_filter.png")
	await dev_click(o + filter_btns["clear"].get_rect().get_center())
	dev_check("篩選：清除之後全部回來", pick_types.is_empty() and pick_costs.is_empty() and not filter_btns.has("clear"))
	await dev_click(o + filter_btns["field"].get_rect().get_center())
	await dev_click(o + filter_btns["minion"].get_rect().get_center())
	got = DB.pool("neutral").filter(filter_ok)
	dev_check("篩選：種類可以複選（手下＋領域）", got.any(func(id) -> bool: return DB.is_field(id)) and got.any(func(id) -> bool: return DB.CARDS[id].type == "minion") and not got.any(func(id) -> bool: return DB.CARDS[id].type == "spell"))
	pick_types = {field = true}
	pick_costs = {6: true}
	render_editor()
	await frames(2)
	dev_check("篩選：沒有符合的卡也不會壞掉，還能清除", DB.pool(grid_tab).filter(filter_ok).is_empty() and filter_btns.has("clear"))
	await shot(dir + "/uitest_filter_empty.png")
	open_editor("boba")
	dev_check("篩選：重新打開編牌組會清掉", pick_types.is_empty() and pick_costs.is_empty())
	pick_costs = {0: true}
	got = DB.pool("neutral").filter(filter_ok)
	pick_costs = {6: true}
	var big: Array = DB.pool("").filter(filter_ok)
	dev_check("篩選：0-1 和 7+ 的分法", got.all(func(id) -> bool: return int(DB.CARDS[id].cost) <= 1) and not big.is_empty() and big.all(func(id) -> bool: return int(DB.CARDS[id].cost) >= 7))
	pick_costs = {}

	# ---- 熟練度獎勵
	var full := 0
	for i in range(1, META.HERO_MAX_LV):
		full += META.xp_need(i)
	dev_check("星星：滿級之後每 %d 經驗一顆" % META.STAR_XP, META.hero_level(full).lv == 10 and META.hero_level(full).star == 0 and META.hero_level(full + META.STAR_XP * 3 + 7).star == 3
		and META.hero_level(full + META.STAR_XP * 3 + 7).cur == 7)
	var bad: Array = []
	for hid in DB.HEROES:
		for k in ["back", "table"]:
			for d in META.LOOKS[str(hid)][k]:
				if art_tex(str(d.img)) == null:
					bad.append(d.name)
		for m in META.MASTERY:
			if m.kind == "emote" and META.line(str(hid), m.key) == "":
				bad.append(str(hid) + m.key)
	dev_check("每位攤販的外觀都有圖、喊話都有台詞", bad.is_empty())
	prof.hero_xp = {chicken = META.xp_need(1) + META.xp_need(2), boba = full + META.STAR_XP * 2}
	prof.looks = {}
	prof.look_seen = {}
	prof.star_paid = {}
	dev_check("熟練度 3 級：解鎖第一款框，卡背還沒", META.unlocked("frame", 3) == 1 and META.unlocked("back", 3) == 0 and META.emotes_at(3).size() == 5)
	open_looks("chicken", "prep")
	set_look("back", 1)
	dev_check("還沒解鎖的外觀換不上去", int(prof.looks.get("chicken", {}).get("back", 0)) == 0)
	set_look("frame", 1)
	dev_check("解鎖的可以換上", look_of("chicken").frame == 1)
	dev_check("打開看過就沒有紅點，別位還有", not look_new("chicken") and look_new("boba"))
	await frames(2)
	await shot(dir + "/uitest_looks_low.png")
	dev_check("升級時自動換上剛解鎖的外觀", look_unlock("chicken", 3, 5).size() == 2 and int(prof.looks.chicken.back) == 1 and int(prof.looks.chicken.table) == 1)
	prof.looks["boba"] = {frame = 3, back = 2, table = 2}
	for hid in DB.HEROES:
		look_hero = str(hid)
		prof.hero_xp[str(hid)] = full + META.STAR_XP * 2
		prof.looks[str(hid)] = {frame = 3, back = 2, table = 1 + int(hash(str(hid))) % 2}
	open_looks("boba", "prep")
	await frames(2)
	await shot(dir + "/uitest_looks.png")
	render_records()
	await frames(2)
	await shot(dir + "/uitest_records2.png")
	render_prep()
	await frames(2)
	await shot(dir + "/uitest_prep2.png")
	prof.hero_xp["chicken"] = META.xp_need(1)
	dev_check("等級不夠的外觀不會出現在對戰裡", look_of("chicken") == {star = 0, frame = 0, back = 0, table = 0})
	dev_check("對手傳來的外觀會檢查", clean_cos({look = {frame = 99, back = -3, table = "x", star = 5}}).look == {frame = 3, back = 0, table = 0, star = 5})

	# ---- 故事的資料
	bad = []
	for hid in DB.HEROES:
		if STORY.stages(str(hid)).size() != 4:
			bad.append("%s 不是四關" % hid)
		for i in STORY.stages(str(hid)).size():
			var st: Dictionary = STORY.stages(str(hid))[i]
			var sr: Dictionary = st.get("sr", {})
			var ids: Array = sr.get("rage", []) + st.get("foe_board", [])
			if sr.has("wave"):
				ids.append(sr.wave)
			if st.has("field"):
				ids.append(st.field)
			if not ids.all(func(id) -> bool: return DB.CARDS.has(id)) or not st.get("rules", []).all(func(r) -> bool: return META.RULES.has(r)):
				bad.append(st.name)
			if not (st.before + st.after).all(func(l) -> bool: return l[0] in ["me", "foe"] or STORY.CAST.has(l[0])):
				bad.append(st.name)
			if art_tex(STORY.foe_of(st, DB.HEROES).img) == null or story_deck(str(hid), i).size() != 30 or story_foe_deck(st, i).size() != 30:
				bad.append(st.name)
			for l in st.before + st.after + [["", st.rule[1]]]:
				var w := 1020 if l[0] != "" else 682
				var fs := 28 if l[0] != "" else 16
				if font.get_multiline_string_size(l[1], HORIZONTAL_ALIGNMENT_LEFT, w, fs).y > (130 if l[0] != "" else 52):
					bad.append(l[1])
	if not bad.is_empty():
		print("故事資料有問題：", bad)
	dev_check("六篇故事各四關：卡片、規則、角色、牌組都對，字也放得下", bad.is_empty())
	dev_check("故事的牌組越後面越強", story_deck("wok", 0) == DB.starter_of("wok") and story_deck("wok", 3) == DB.deck_of("wok") and story_deck("wok", 2) != DB.starter_of("wok"))

	# ---- 從選單走進去、對話、開打
	prof.story = {done = {}, fails = {}}
	prof.coins = 100
	render_special()
	await frames(2)
	await shot(dir + "/uitest_special.png")
	await dev_click(o + Vector2(1035, 347))
	dev_check("特殊模式對戰裡的「明星夜市戰役」打得開", screen == "story")
	await frames(2)
	await dev_click(o + Vector2(430, 608))
	dev_check("首頁下面的「攤販外傳」打得開", screen == "sides")
	await frames(2)
	await shot(dir + "/uitest_story.png")
	await dev_click(o + Vector2(254, 250))
	dev_check("點一位攤販看他的四關", screen == "tale" and tale_hero == "chicken" and tale_at == 0)
	await shot(dir + "/uitest_tale.png")
	await dev_click(o + Vector2(250, 316))
	dev_check("還沒開放的關卡不能選", tale_at == 0)
	var sp := speed
	speed = 1.0
	sim = false   # 模擬時字不會一個一個跑出來
	await dev_click(o + Vector2(474 + 270, 112 + 504))
	dev_check("開始之後先播對話", screen == "talk" and int(talk.i) == 0)
	await dev_click(o + Vector2(640, 540))
	dev_check("字還沒跑完就點：先把整句顯示出來", int(talk.i) == 0 and talk_lbl.visible_ratio == 1.0)
	await get_tree().create_timer(0.3).timeout
	await shot(dir + "/uitest_talk.png")
	await dev_click(o + Vector2(640, 540))
	dev_check("再點一下換下一句", int(talk.i) == 1)
	speed = sp
	sim = true
	await dev_click(o + Vector2(1180, 95))
	dev_check("跳過對話就開打", not G.is_empty() and G.mode == "story" and P(0).hero_id == "chicken" and P(1).hero_id == "tofu" and prof.coins == 100)
	dev_check("開場的領域在場上（算對手的），被蓋掉就不回牌庫", str(G.field.get("id", "")) == "fd_smoke" and int(G.field.get("by", -1)) == 1 and G.field.get("stage", false) == true)
	dev_check("說明寫著這一關的特殊規則", mode_note().contains("油煙瀰漫"))
	var xp0 := int(prof.hero_xp.chicken)
	prof.streak = 3
	await begin_play()
	G.over = "lose"
	settle_game()
	dev_check("輸了：記一次、下次多一點生命、連勝不動", int(prof.story.fails.get("chicken:0", 0)) == 1 and tale_help("chicken", 0) == STORY.HELP_HP and int(prof.streak) == 3)
	dev_check("故事也有熟練度經驗", int(prof.hero_xp.chicken) > xp0)
	show_game_over()
	await frames(2)
	await shot(dir + "/uitest_story_lose.png")
	tale_fight()
	dev_check("再試一次：多 %d 點生命" % STORY.HELP_HP, P(0).hero.hp == 30 + STORY.HELP_HP and P(0).hero.max_hp == P(0).hero.hp)
	await begin_play()
	var c0 := int(prof.coins)
	prof.first_win = META.today()
	G.over = "win"
	settle_game()
	dev_check("第一次過關：開放下一關、給獎勵", tale_done("chicken") == 1 and int(prof.coins) >= c0 + int(STORY.PRIZES[0].coins) and tale_help("chicken", 0) == 0)
	tale_after()
	dev_check("打贏後播結尾的對話", screen == "talk" and talk.lines == STORY.stages("chicken")[0].after)
	talk_skip()
	dev_check("播完回到故事，停在下一關", screen == "tale" and tale_at == 1 and talk.is_empty())
	tale_at = 0
	tale_fight()
	await begin_play()
	c0 = int(prof.coins)
	G.over = "win"
	settle_game()
	dev_check("過關的關卡再打贏只有小獎", tale_done("chicken") == 1 and int(prof.coins) - c0 < int(STORY.PRIZES[0].coins))
	show_start()
	tale_hero = "wok"
	tale_at = 3
	tale_fight()
	dev_check("還沒開放的關卡打不了", G.is_empty() and screen == "tale")

	# ---- 特殊規則
	prof.story.done = {chicken = 3, boba = 3, tofu = 3, ice = 3, goldfish = 3, wok = 3}
	prof.hero_xp["boba"] = full + META.STAR_XP * 2
	await dev_story_at("boba", 3)
	dev_check("珍珠將軍：名字、頭像換掉，生命和場上的珍珠都在", hero_name(1) == "珍珠將軍" and hero_img(1) == "general" and P(1).hero.max_hp == 30 + int(STORY.stages("boba")[3].hp)
		and P(1).board.filter(func(m) -> bool: return m.id == "pearl").size() >= 2)
	P(1).board = []
	P(1).hero.hp = P(1).hero.max_hp / 2
	await story_foe_turn()
	var n1: int = P(1).board.size()
	await story_foe_turn()
	dev_check("生命剩一半就叫三顆珍珠來，只叫一次", n1 == 3 and P(1).board.size() == 3)
	render()
	start_layer.visible = false
	await get_tree().create_timer(1.6).timeout
	await shot(dir + "/uitest_story_boss.png")
	toggle_emotes()
	await frames(2)
	dev_check("滿級的攤販有七句喊話", emote_menu != null and emote_menu.get_child_count() == 7)
	await shot(dir + "/uitest_story_emote.png")
	toggle_emotes()
	await dev_story_at("boba", 2)
	dev_check("撐回合：上面顯示總共幾回合", turn_lbl.text.contains("／%d" % srule("survive")))
	G.turn = srule("survive") * 2
	dev_check("撐回合：時間還沒到", not story_clock())
	G.turn += 1
	dev_check("撐過去就贏了", story_clock() and G.over == "win" and tale_done("boba") == 3)
	await dev_story_at("wok", 1)
	dev_check("夜市管理員：名字和頭像", hero_name(1) == "夜市管理員" and P(1).hero_id == "tofu")
	G.turn = srule("deadline") * 2 + 1
	dev_check("時間到還沒打贏就輸了", story_clock() and G.over == "lose")
	await dev_story_at("wok", 2)
	P(1).board = []
	G.turn = 3 * 2
	await story_foe_turn()
	G.turn = 4 * 2
	await story_foe_turn()
	dev_check("野貓每三回合來一隻", P(1).board.size() == 1 and P(1).board[0].id == "cat")
	await dev_story_at("ice", 2)
	dev_check("火力加碼：雙方的攤販能力不用銅板", int(power_of(0).cost) == 0 and int(power_of(1).cost) == 0)
	await dev_story_at("chicken", 2)
	var hp0: int = P(0).hero.hp
	P(1).board = []
	P(0).board = []
	G.active = 0
	await end_turn(0)
	dev_check("火勢蔓延：自己的回合結束受到 1 點傷害", P(0).hero.hp <= hp0 - 1)
	show_start()
	dev_check("打到一半離開沒有處罰", int(prof.story.done.chicken) == 3 and not prof.story.fails.has("chicken:2"))
	prof.story.done = {chicken = 4, boba = 4}
	dev_check("成就算得出打完幾篇", stat_value("tales") == 2)
	render_sides()
	await frames(2)
	await shot(dir + "/uitest_story_done.png")
	# ---- 存檔
	var bag := {story = {done = {chicken = 9, nobody = 2}, fails = {"chicken:1": 2, "x:1": 3}}, looks = {chicken = {frame = 2}, zzz = {}}, star_paid = {boba = 2}}
	load_extras(bag)
	dev_check("讀存檔會檢查故事和外觀", int(prof.story.done.chicken) == 4 and not prof.story.done.has("nobody") and not prof.story.fails.has("x:1") and not prof.looks.has("zzz")
		and int(prof.looks.chicken.frame) == 2 and int(prof.star_paid.boba) == 2)
	prof = keep
	meta_on = keep_meta
	my_hero = keep_hero
	save_profile()
	show_start()


## 明星夜市戰役（--uitest --only=war）：寧夏夜市篇的資料、挑攤販和牌組、限定獎勵、卡片造型、十點以後不叫賣。
func dev_uitest_war() -> void:
	var o: Vector2 = stage.global_position
	var dir := OS.get_user_data_dir()
	var keep: Dictionary = prof.duplicate(true)
	var keep_hero := my_hero
	var keep_meta := meta_on
	meta_on = true
	prof.login = {day = META.today(), n = 1}   # 不要跳出每日簽到
	prof.tutor = true
	for n in fx.get_children():
		n.queue_free()
	show_start()
	var wid := "ningxia"
	var stages: Array = STORY.stages(wid)
	# ---- 資料
	var fixed: Array = []
	var bad: Array = dev_war_bad(wid, fixed)
	fixed.sort()
	var all_heroes: Array = DB.HEROES.keys().map(func(h) -> String: return str(h))
	all_heroes.sort()
	if not bad.is_empty():
		print("戰役資料有問題：", bad)
	dev_check("寧夏夜市篇八關：卡片、規則、角色、牌組、獎勵都對，字也放得下", stages.size() == 8 and bad.is_empty())
	dev_check("前六關六位攤販各上場一次，最後兩關自己挑", fixed == all_heroes and str(stages[6].hero) == "" and str(stages[7].hero) == "")
	var gifts: Array = ["nx_taro", "nx_belt", "nx_chef"]
	dev_check("限定卡不在卡包、兌換所、三選一和黑白切的卡池裡，圖鑑和編牌組看得到", gifts.all(func(id: String) -> bool:
		return not DB.pool().has(id) and not DB.pack_pool("base").has(id) and DB.pool("neutral", "", true).has(id) and art_tex(id) != null))
	dev_check("造型的圖和卡背的圖都在", art_tex(str(META.SKINS.nx_inspector.img)) != null and art_tex(str(META.WAR_BACKS[0].img)) != null and art_tex("fd_pinball") != null)
	dev_check("千歲宴總舖師有自己的登場動畫", ACTS.key_of("nx_chef") == "banquet")

	# ---- 從選單走進去、挑牌組
	prof.story = {done = {}, fails = {}}
	prof.extras = {}
	prof.skins = {}
	prof.title = ""
	for id in gifts:
		prof.cards.erase(id)
	prof.decks["chicken"] = DB.starter_of("chicken")
	prof.books = {}
	war_pick = {}
	render_special()
	await frames(2)
	await dev_click(o + Vector2(1035, 347))
	dev_check("特殊模式對戰裡的「明星夜市戰役」打得開", screen == "story")
	await frames(2)
	await shot(dir + "/uitest_war.png")
	await dev_click(o + Vector2(600, 150))
	dev_check("點章節進到第一關，上場的是劇情指定的雞排阿伯", screen == "tale" and tale_hero == wid and tale_at == 0 and tale_me() == "chicken")
	await frames(2)
	await shot(dir + "/uitest_war_tale.png")
	dev_check("一開始用預設牌組（那位攤販的完整牌組）", war_deck_at("chicken") == 0 and story_deck(wid, 0) == DB.deck_of("chicken"))
	await dev_click(o + Vector2(474 + 124 + 88 + 42, 112 + 308))
	dev_check("點第二顆換成自己排的牌組", war_deck_at("chicken") == 1 and story_deck(wid, 0) == prof.decks.chicken)
	await frames(2)
	prof.decks["chicken"] = prof.decks.chicken.slice(0, 29)
	dev_check("自己的牌組沒排滿：退回預設牌組", war_deck_at("chicken") == 0 and story_deck(wid, 0).size() == DB.DECK_SIZE)
	prof.decks["chicken"] = DB.starter_of("chicken")
	await dev_click(o + Vector2(250, 112 + 70 + 30))
	dev_check("還沒開放的關卡不能選", tale_at == 0)
	# ---- 第一關：對手是麻油伯，人擠人
	await dev_story_at(wid, 0)
	dev_check("第一關：雞排阿伯對麻油伯，用自己挑的牌組，說明寫著特殊規則", P(0).hero_id == "chicken" and P(1).hero_id == "tofu" and hero_name(1) == "麻油伯"
		and str(G.story.me) == "chicken" and G.rules.has("crowd") and mode_note().contains("人擠人")
		and (P(0).deck + P(0).hand).all(func(c) -> bool: return str(c.id) == "coin" or DB.starter_of("chicken").has(str(c.id))))
	var c0 := int(prof.coins)
	prof.first_win = META.today()
	G.over = "win"
	settle_game()
	dev_check("過關：開放下一關、給金幣", tale_done(wid) == 1 and int(prof.coins) >= c0 + int(stages[0].prize.coins))
	tale_after()
	dev_check("打贏後播結尾的對話，最後一句是同行的珍奶女王", screen == "talk" and str(talk.lines[-1][0]) == "boba")
	talk.i = talk.lines.size() - 1
	render_talk()
	await frames(2)
	await shot(dir + "/uitest_war_talk.png")
	talk_skip()
	dev_check("播完回到章節，停在第二關（換珍奶女王上場）", screen == "tale" and tale_at == 1 and tale_me() == "boba")
	# 每一句對話都畫得出來（夥伴、對手、路人）
	for i in stages.size():
		tale_at = i
		war_hero = "wok"
		for part in [stages[i].before, stages[i].after]:
			play_talk(part, func() -> void: pass)
			for k in part.size():
				talk.i = k
				render_talk()
		talk = {}
	dev_check("八關的對話每一句都畫得出來", true)
	# ---- 第二關：卡背
	await dev_war_win(wid, 1)
	dev_check("第二關過關拿到卡背「寧夏紅燈籠」，每位攤販都能換上", prof.extras.has("back:300") and look_open("ice", "back", 300) and META.look_name("ice", "back", 300) == "寧夏紅燈籠"
		and look_extras("back").has(300))
	# ---- 第三關：限定卡
	await dev_story_at(wid, 2)
	dev_check("第三關：開場就有領域「人手一鍋」", str(G.field.get("id", "")) == "fd_lids" and P(0).hero_id == "ice")
	G.over = "win"
	settle_game()
	dev_check("第三關過關拿到兩張蛋黃芋餅", owned("nx_taro") == 2)
	# ---- 第四關：彈珠台
	await dev_story_at(wid, 3)
	dev_check("第四關：開場就有領域「懷舊彈珠台」", str(G.field.get("id", "")) == "fd_pinball" and fld("gamble") == 2)
	G.over = "win"
	settle_game()
	# ---- 第五關：十點以後不叫賣、造型
	await dev_story_at(wid, 4)
	P(0).coins = 10
	P(0).power_used = false
	var ok_before: bool = power_block() == "" and srule("quiet") == 6
	G.turn = 6 * 2 - 1
	dev_check("十點以後不叫賣：第 6 回合開始雙方都不能用攤販能力", ok_before and power_block() != "" and not power_ready(0) and not power_ready(1))
	render()
	start_layer.visible = false
	await frames(3)
	await shot(dir + "/uitest_war_quiet.png")
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第五關過關拿到造型，直接換上：夜市管理員變成環保稽查員", prof.extras.has("skin:nx_inspector") and my_skins() == {guard = "nx_inspector"} and card_img("guard") == "nx_inspector" and card_img("cat") == "cat")
	toggle_skin("nx_inspector")
	var off_img := card_img("guard")
	toggle_skin("nx_inspector")
	dev_check("造型可以換回原本的、再換上", off_img == "guard" and card_img("guard") == "nx_inspector")
	dev_check("對手傳來的造型會檢查", clean_cos({skins = {guard = "nx_inspector", cat = "nx_inspector", egg = "zzz"}}).skins == {guard = "nx_inspector"})
	await dev_story_at(wid, 0)
	dev_check("對戰中各看各的造型：我換了，對手沒換", card_img("guard", 0) == "nx_inspector" and card_img("guard", 1) == "guard")
	show_start()
	# ---- 第六關：輸送帶
	await dev_story_at(wid, 5)
	P(1).board = []
	G.turn = 3 * 2
	await story_foe_turn()
	G.turn = 4 * 2
	await story_foe_turn()
	dev_check("第六關：蚵仔小兵每三回合來一個", P(1).board.size() == 1 and P(1).board[0].id == "oyster" and P(0).hero_id == "tofu")
	G.over = "win"
	settle_game()
	dev_check("第六關過關拿到兩張迴轉蚵仔煎", owned("nx_belt") == 2)
	# ---- 第七關：自己挑攤販
	show_start()
	open_tale(wid)
	await frames(2)
	dev_check("第七關可以自己挑攤販", tale_at == 6 and str(stages[6].hero) == "")
	await dev_click(o + Vector2(474 + 124 + 5 * 44 + 19, 112 + 266))
	dev_check("點第六個頭像換成熱炒大哥", war_hero == "wok" and tale_me() == "wok")
	await frames(2)
	await shot(dir + "/uitest_war_pick.png")
	await dev_story_at(wid, 6)
	dev_check("挑的攤販跟對手一樣：對手換人", P(0).hero_id == "wok" and P(1).hero_id == "chicken" and int(power_of(0).cost) == 0)
	show_start()
	war_hero = "boba"
	await dev_war_win(wid, 6)
	# ---- 第八關：頭目
	await dev_story_at(wid, 7)
	dev_check("頭目是圓環總舖師，生命比較多", hero_name(1) == "圓環總舖師" and hero_img(1) == "nx_chef" and P(1).hero.max_hp == 30 + int(stages[7].hp) and P(0).hero_id == "boba")
	G.over = "win"
	settle_game()
	dev_check("全破：拿到千歲宴總舖師和稱號", tale_done(wid) == 8 and owned("nx_chef") == 1 and title_have(META.title("war_ningxia")))
	show_game_over()
	await frames(2)
	await shot(dir + "/uitest_war_clear.png")
	c0 = int(prof.coins)
	await dev_war_win(wid, 7)
	dev_check("過關的關卡再打贏只有小獎，限定卡不會多給", int(prof.coins) - c0 < int(stages[7].prize.coins) and owned("nx_chef") == 1 and owned("nx_taro") == 2)
	dev_check("戰役不算在「打完幾篇外傳」裡", stat_value("tales") == 0)
	show_start()
	render_story()
	await frames(2)
	await shot(dir + "/uitest_war_done.png")
	dev_check("首頁的造型可以直接換", my_skins().has("guard"))
	await dev_click(o + Vector2(840 + 14 + 362 - 54, 120 + 64 + 78 * 2 + 21))
	dev_check("點「換回原本」造型就脫掉", not my_skins().has("guard"))
	# ---- 存檔
	var bag: Dictionary = JSON.parse_string(JSON.stringify(prof))
	bag.story.done["ningxia"] = 99
	bag["skins"] = {guard = "nx_inspector", cat = "nx_inspector"}
	prof.story.done = {}
	prof.skins = {}
	load_extras(bag)
	dev_check("讀存檔：戰役的進度留著（不超過關數），造型要對得上卡片", int(prof.story.done.get("ningxia", 0)) == 8 and prof.skins == {guard = "nx_inspector"})
	bag.extras.erase("skin:nx_inspector")
	prof.extras = {}
	prof.skins = {}
	load_extras(bag)
	dev_check("讀存檔：沒拿到的造型不會換上", prof.skins.is_empty())
	war_pick = {}
	prof = keep
	meta_on = keep_meta
	my_hero = keep_hero
	save_profile()
	show_start()


## 檢查主線一章的資料：卡片、規則、角色、對話、牌組、獎勵。回傳有問題的地方；fixed 收集劇情指定了哪幾位攤販。
func dev_war_bad(wid: String, fixed: Array) -> Array:
	var stages: Array = STORY.stages(wid)
	var bad: Array = []
	var font := font_bold
	for i in stages.size():
		var st: Dictionary = stages[i]
		var sr: Dictionary = st.get("sr", {})
		var ids: Array = sr.get("rage", []) + st.get("foe_board", [])
		if sr.has("wave"):
			ids.append(sr.wave)
		if st.has("field"):
			ids.append(st.field)
		if str(st.hero) != "":
			fixed.append(str(st.hero))
		if not ids.all(func(id) -> bool: return DB.CARDS.has(id) and not str(id).begins_with("c_")) or not st.get("rules", []).all(func(r) -> bool: return META.RULES.has(r)):
			bad.append(st.name)
		if not (st.before + st.after).all(func(l) -> bool: return l[0] in ["me", "foe"] or STORY.CAST.has(l[0]) or DB.HEROES.has(l[0])):
			bad.append(st.name)
		if str(st.hero) == "" and (st.before + st.after).any(func(l) -> bool: return l[0] == "me"):
			bad.append("%s：自選攤販的關卡不能用 me 說話" % st.name)
		for hid in DB.HEROES:
			war_hero = str(hid)
			var me := tale_me(wid, i)
			if art_tex(str(stage_foe(st, me).img)) == null or story_deck(wid, i).size() != DB.DECK_SIZE or story_foe_deck(st, i, me).size() != DB.DECK_SIZE or STORY.foe_hero(st, me) == me and not st.has("npc"):
				bad.append("%s（%s）" % [st.name, hid])
		for l in st.before + st.after + [["", st.rule[1]]]:
			var w := 1020 if l[0] != "" else 682
			var fs := 28 if l[0] != "" else 15
			if font.get_multiline_string_size(l[1], HORIZONTAL_ALIGNMENT_LEFT, w, fs).y > (130 if l[0] != "" else 48):
				bad.append(l[1])
		var pz: Dictionary = st.prize
		if pz.has("back") and META.look_extra("back", int(pz.back)).is_empty() or pz.has("card") and DB.only_of(str(pz.card)) != wid \
				or pz.has("skin") and not META.SKINS.has(str(pz.skin)) or pz.has("title") and META.title(str(pz.get("title", ""))).is_empty():
			bad.append("%s 的獎勵" % st.name)
	return bad


func dev_war_win(wid: String, i: int) -> void:
	await dev_story_at(wid, i)
	G.over = "win"
	settle_game()


## 明星夜市戰役第二章（艋舺夜市篇）：資料、章節照順序開放、首頁換章節、回合結束回血的規則、限定獎勵。
func dev_uitest_war2() -> void:
	var o: Vector2 = stage.global_position
	var dir := OS.get_user_data_dir()
	var keep: Dictionary = prof.duplicate(true)
	var keep_hero := my_hero
	var keep_meta := meta_on
	meta_on = true
	prof.login = {day = META.today(), n = 1}   # 不要跳出每日簽到
	prof.tutor = true
	for n in fx.get_children():
		n.queue_free()
	show_start()
	var wid := "bangka"
	var stages: Array = STORY.stages(wid)
	var fixed: Array = []
	var bad: Array = dev_war_bad(wid, fixed)
	fixed.sort()
	var all_heroes: Array = DB.HEROES.keys().map(func(h) -> String: return str(h))
	all_heroes.sort()
	if not bad.is_empty():
		print("戰役資料有問題：", bad)
	dev_check("艋舺夜市篇八關：卡片、規則、角色、牌組、獎勵都對，字也放得下", stages.size() == 8 and bad.is_empty())
	dev_check("艋舺篇前六關六位攤販各上場一次，最後兩關自己挑", fixed == all_heroes and str(stages[6].hero) == "" and str(stages[7].hero) == "")
	var gifts: Array = ["bk_tea", "bk_stew", "bk_snake"]
	dev_check("艋舺篇的限定卡不在卡池裡，圖鑑和編牌組看得到", gifts.all(func(id: String) -> bool:
		return not DB.pool().has(id) and not DB.pack_pool("base").has(id) and DB.pool("neutral", "", true).has(id) and art_tex(id) != null))
	dev_check("艋舺篇造型、卡背、小青蛇的圖都在", art_tex(str(META.SKINS.bk_pomp.img)) != null and art_tex(str(META.WAR_BACKS[1].img)) != null and art_tex("bk_viper") != null)
	dev_check("老蛇王有自己的登場動畫，小青蛇有毒", ACTS.key_of("bk_snake") == "snake" and DB.CARDS.bk_viper.kw.has("poison"))
	var wars: Array = STORY.WARS.keys()
	var order_ok := true
	for k in wars.size():
		order_ok = order_ok and int(STORY.WARS[wars[k]].stop) == k + 1 and not DB.HEROES.has(str(wars[k]))
	dev_check("章節照順序排：第幾站跟順序對得上，代號不跟攤販重複", order_ok and wars.size() == 10)

	# ---- 章節要照順序開放
	prof.story = {done = {}, fails = {}}
	prof.extras = {}
	prof.skins = {}
	prof.title = ""
	for id in gifts:
		prof.cards.erase(id)
	war_pick = {}
	tale_hero = ""
	dev_check("第二章要第一章全破才開放", not war_open(wid) and war_open("ningxia") and war_now() == "ningxia")
	render_special()
	await frames(2)
	await dev_click(o + Vector2(1035, 347))
	dev_check("從特殊模式進來：停在現在打到的那一章", screen == "story" and war_view == "ningxia")
	await dev_click(o + war_stop_pos("bangka"))
	await frames(2)
	dev_check("點路線上的艋舺夜市：換看第二章", screen == "story" and war_view == wid)
	await shot(dir + "/uitest_war2_lock.png")
	await dev_click(o + Vector2(600, 150))
	await frames(2)
	open_tale(wid)
	dev_check("還沒開放的章節進不去", screen == "story" and tale_hero != wid)
	await dev_click(o + Vector2(112, 512))
	await frames(2)
	dev_check("點回寧夏夜市：換回第一章", war_view == "ningxia")
	prof.story.done["ningxia"] = 8
	dev_check("第一章全破：第二章開放", war_open(wid) and war_now() == wid)
	show_start()
	render_special()
	await frames(2)
	await dev_click(o + Vector2(1035, 347))
	await frames(2)
	dev_check("第一章全破後進戰役：直接停在第二章", screen == "story" and war_view == wid)
	await shot(dir + "/uitest_war2.png")
	await dev_click(o + Vector2(600, 150))
	dev_check("點進第二章第一關：上場的是劇情指定的豆花阿嬤", screen == "tale" and tale_hero == wid and tale_at == 0 and tale_me() == "tofu")
	await frames(2)
	await shot(dir + "/uitest_war2_tale.png")

	# ---- 八關的規則和獎勵
	await dev_story_at(wid, 0)
	dev_check("第一關：對手是解籤阿婆，雙方一開始就有 3 枚銅板", hero_name(1) == "解籤阿婆" and rule("rich"))
	G.over = "win"
	settle_game()
	show_start()
	await dev_story_at(wid, 1)
	P(0).hero.hp = 20
	P(1).hero.hp = P(1).hero.max_hp
	await end_turn(0)
	dev_check("退火：自己的回合結束時回復 2 點生命", srule("tea") == 2 and P(0).hero.hp == 22 and P(1).hero.hp == P(1).hero.max_hp)
	P(0).hero.hp = P(0).hero.max_hp - 1
	await end_turn(0)
	dev_check("退火：回復不會超過生命上限", P(0).hero.hp == P(0).hero.max_hp)
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第二關過關拿到兩張青草茶", tale_done(wid) == 2 and owned("bk_tea") == 2)
	await dev_story_at(wid, 2)
	dev_check("第三關：所有手下上場時攻擊力 +1", rule("spicy"))
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第三關過關拿到造型，直接換上：麻糬力士梳了油頭", prof.extras.has("skin:bk_pomp") and my_skins() == {mochi = "bk_pomp"} and card_img("mochi") == "bk_pomp")
	await dev_story_at(wid, 3)
	dev_check("第四關：痛就是有效（回合結束自己受到 1 點傷害）", srule("heat") == 1)
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第四關過關拿到卡背「艋舺紅牌樓」", prof.extras.has("back:%d" % (META.WAR_N + 1)) and str(META.look_extra("back", META.WAR_N + 1).name) == "艋舺紅牌樓")
	await dev_story_at(wid, 4)
	var stew: Dictionary = mk_minion("bk_stew", 0)
	var pal: Dictionary = mk_minion("stinky", 0)
	var pal_hp := int(pal.hp)
	var stew_hp := int(stew.hp)
	P(0).board = [pal, stew]
	await run_effect(DB.CARDS.bk_stew.battlecry, 0, stew, null)
	dev_check("第五關：所有手下上場時生命 +2；藥燉排骨讓其他手下 +0/+2", rule("sturdy") and int(pal.hp) == pal_hp + 2 and int(stew.hp) == stew_hp and stew_hp == int(DB.CARDS.bk_stew.hp) + 2)
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第五關過關拿到兩張藥燉排骨", owned("bk_stew") == 2)
	await dev_story_at(wid, 5)
	dev_check("第六關：評審只等 %d 個回合" % int(stages[5].sr.deadline), srule("deadline") == int(stages[5].sr.deadline) and str(stages[5].rule[1]).contains("%d 個回合" % srule("deadline")))
	G.over = "win"
	settle_game()
	show_start()
	war_hero = "tofu"
	await dev_story_at(wid, 6)
	dev_check("第七關：自己挑的攤販跟對手一樣就換人，雙方生命只有 20", P(0).hero_id == "tofu" and P(1).hero_id == "ice" and int(P(0).hero.max_hp) == 20)
	G.over = "win"
	settle_game()
	show_start()
	await dev_story_at(wid, 7)
	var every := int(stages[7].sr.every)
	var boss_ok: bool = hero_name(1) == "老蛇王" and int(P(1).hero.max_hp) == 30 + int(stages[7].hp)
	P(1).board = []
	G.turn = every * 2
	await story_foe_turn()
	dev_check("頭目是老蛇王，每 %d 個回合爬出一條小青蛇" % every, boss_ok and P(1).board.size() == 1 and str(P(1).board[0].id) == "bk_viper")
	P(0).board = []
	await run_effect(DB.CARDS.bk_snake.battlecry, 0, null, null)
	dev_check("老蛇王登場：召喚兩條有毒的小青蛇", P(0).board.size() == 2 and P(0).board.all(func(m) -> bool: return str(m.id) == "bk_viper" and m.get("kw", DB.CARDS.bk_viper.kw).has("poison")))
	render()
	start_layer.visible = false
	await frames(3)
	await shot(dir + "/uitest_war2_boss.png")
	G.over = "win"
	settle_game()
	show_start()
	dev_check("全破：拿到老蛇王和稱號「艋舺明星攤」", tale_done(wid) == 8 and owned("bk_snake") == 1 and title_have(META.title("war_bangka")))
	render_story()
	await frames(2)
	await shot(dir + "/uitest_war2_done.png")
	dev_check("全破後下一章開放，首頁還停在剛打完的這一章", war_now() == "airfield" and war_view == wid)
	# ---- 存檔
	var bag: Dictionary = JSON.parse_string(JSON.stringify(prof))
	bag.story.done[wid] = 99
	prof.story.done = {}
	prof.skins = {}
	load_extras(bag)
	dev_check("讀存檔：第二章的進度和造型都留著", int(prof.story.done.get(wid, 0)) == 8 and prof.skins == {mochi = "bk_pomp"})
	war_pick = {}
	war_view = ""
	prof = keep
	meta_on = keep_meta
	my_hero = keep_hero
	save_profile()
	show_start()


## 明星夜市戰役第三章（南機場夜市篇）：資料、開放順序、銅板價的規則、限定獎勵。
func dev_uitest_war3() -> void:
	var o: Vector2 = stage.global_position
	var dir := OS.get_user_data_dir()
	var keep: Dictionary = prof.duplicate(true)
	var keep_hero := my_hero
	var keep_meta := meta_on
	meta_on = true
	prof.login = {day = META.today(), n = 1}   # 不要跳出每日簽到
	prof.tutor = true
	for n in fx.get_children():
		n.queue_free()
	show_start()
	var wid := "airfield"
	var stages: Array = STORY.stages(wid)
	var fixed: Array = []
	var bad: Array = dev_war_bad(wid, fixed)
	fixed.sort()
	var all_heroes: Array = DB.HEROES.keys().map(func(h) -> String: return str(h))
	all_heroes.sort()
	if not bad.is_empty():
		print("戰役資料有問題：", bad)
	dev_check("南機場夜市篇八關：卡片、規則、角色、牌組、獎勵都對，字也放得下", stages.size() == 8 and bad.is_empty())
	dev_check("南機場篇前六關六位攤販各上場一次，最後兩關自己挑", fixed == all_heroes and str(stages[6].hero) == "" and str(stages[7].hero) == "")
	var gifts: Array = ["nj_jiaozi", "nj_stinky", "nj_captain"]
	dev_check("南機場篇的限定卡不在卡池裡，圖鑑和編牌組看得到", gifts.all(func(id: String) -> bool:
		return not DB.pool().has(id) and not DB.pack_pool("base").has(id) and DB.pool("neutral", "", true).has(id) and art_tex(id) != null))
	dev_check("南機場篇造型、卡背、水餃、紙飛機、旋轉樓梯的圖都在", art_tex(str(META.SKINS.nj_pilot.img)) != null and art_tex(str(META.WAR_BACKS[2].img)) != null
		and art_tex("nj_dump") != null and art_tex("nj_plane") != null and art_tex("fd_stairs") != null)
	dev_check("老機長有自己的登場動畫，紙飛機上場就能攻擊", ACTS.key_of("nj_captain") == "airshow" and DB.CARDS.nj_plane.kw.has("charge"))

	# ---- 開放順序
	prof.story = {done = {ningxia = 8}, fails = {}}
	prof.extras = {}
	prof.skins = {}
	prof.title = ""
	for id in gifts:
		prof.cards.erase(id)
	war_pick = {}
	war_view = ""
	tale_hero = ""
	dev_check("第三章要第二章全破才開放", not war_open(wid) and war_now() == "bangka")
	prof.story.done["bangka"] = 8
	dev_check("第二章全破：第三章開放", war_open(wid) and war_now() == wid)
	render_special()
	await frames(2)
	await dev_click(o + Vector2(1035, 347))
	await frames(2)
	dev_check("進戰役直接停在第三章", screen == "story" and war_view == wid)
	await shot(dir + "/uitest_war3.png")
	await dev_click(o + war_stop_pos("bangka"))
	await frames(2)
	dev_check("點路線上的艋舺夜市：回頭看第二章", war_view == "bangka")
	await dev_click(o + war_stop_pos("airfield"))
	await frames(2)
	await dev_click(o + Vector2(600, 150))
	dev_check("點回南機場夜市、進第一關：上場的是劇情指定的雞排阿伯", screen == "tale" and tale_hero == wid and tale_at == 0 and tale_me() == "chicken")
	await frames(2)
	await shot(dir + "/uitest_war3_tale.png")

	# ---- 八關的規則和獎勵
	await dev_story_at(wid, 0)
	dev_check("第一關：對手是門神阿姨，雙方生命都是 40", hero_name(1) == "門神阿姨" and rule("feast") and int(P(0).hero.max_hp) == 40)
	G.over = "win"
	settle_game()
	show_start()
	await dev_story_at(wid, 1)
	dev_check("銅板價：回合開始時多 1 枚銅板", srule("bargain") == 1 and int(P(0).coins) == mini(MAX_COINS, int(P(0).max_coins) + 1))
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第二關過關拿到卡背「南機場紙飛機」", prof.extras.has("back:%d" % (META.WAR_N + 2)) and str(META.look_extra("back", META.WAR_N + 2).name) == "南機場紙飛機")
	await dev_story_at(wid, 2)
	P(1).board = []
	G.turn = int(stages[2].sr.every) * 2
	await story_foe_turn()
	var wave_ok: bool = P(1).board.size() == 1 and str(P(1).board[0].id) == "nj_dump"
	var jz: Dictionary = mk_minion("nj_jiaozi", 0)
	P(0).board = [jz]
	await run_effect(DB.CARDS.nj_jiaozi.battlecry, 0, jz, null)
	dev_check("第三關：每 %d 個回合多一顆水餃；手工水餃登場再包一顆" % int(stages[2].sr.every), wave_ok and P(0).board.size() == 2 and str(P(0).board[1].id) == "nj_dump")
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第三關過關拿到兩張手工水餃", owned("nj_jiaozi") == 2)
	await dev_story_at(wid, 3)
	dev_check("第四關：開場就有領域「旋轉樓梯」（抽對方的牌）", str(G.field.id) == "fd_stairs" and fld("swap_draw") > 0)
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第四關過關拿到造型，直接換上：雞蛋糕寶寶戴上飛行帽", prof.extras.has("skin:nj_pilot") and my_skins() == {eggcake = "nj_pilot"} and card_img("eggcake") == "nj_pilot")
	await dev_story_at(wid, 4)
	var st_tofu: Dictionary = mk_minion("nj_stinky", 0)
	var atk0 := int(st_tofu.atk)
	P(0).board = [st_tofu]
	await run_effect(DB.CARDS.nj_stinky.end_turn, 0, st_tofu, null)
	dev_check("第五關：撐過 %d 回合就贏；現蒸臭豆腐打烊時攻擊力 +1" % srule("survive"), srule("survive") == int(stages[4].sr.survive) and int(st_tofu.atk) == atk0 + 1
		and str(stages[4].rule[1]).contains("%d 回合" % srule("survive")))
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第五關過關拿到兩張現蒸臭豆腐", owned("nj_stinky") == 2)
	await dev_story_at(wid, 5)
	dev_check("第六關：開場就有領域「阿嬤的灶腳」", str(G.field.id) == "fd_kitchen" and fld("heal_up") == 2)
	G.over = "win"
	settle_game()
	show_start()
	war_hero = "boba"
	await dev_story_at(wid, 6)
	var egg: Dictionary = mk_minion("egg", 0)
	dev_check("第七關：挑的攤販跟對手一樣就換人，所有手下上場 +1/+2", P(0).hero_id == "boba" and P(1).hero_id == "wok"
		and int(egg.atk) == int(DB.CARDS.egg.atk) + 1 and int(egg.hp) == int(DB.CARDS.egg.hp) + 2)
	G.over = "win"
	settle_game()
	show_start()
	await dev_story_at(wid, 7)
	var every := int(stages[7].sr.every)
	var boss_ok: bool = hero_name(1) == "老機長" and int(P(1).hero.max_hp) == 30 + int(stages[7].hp)
	P(1).board = []
	G.turn = every * 2
	await story_foe_turn()
	dev_check("頭目是老機長，每 %d 個回合飛來一架紙飛機" % every, boss_ok and P(1).board.size() == 1 and str(P(1).board[0].id) == "nj_plane")
	P(0).board = []
	await run_effect(DB.CARDS.nj_captain.battlecry, 0, null, null)
	dev_check("老機長登場：召喚三架紙飛機", P(0).board.size() == 3 and P(0).board.all(func(m) -> bool: return str(m.id) == "nj_plane"))
	render()
	start_layer.visible = false
	await frames(3)
	await shot(dir + "/uitest_war3_boss.png")
	G.over = "win"
	settle_game()
	show_start()
	dev_check("全破：拿到老機長和稱號「南機場明星攤」", tale_done(wid) == 8 and owned("nj_captain") == 1 and title_have(META.title("war_airfield")))
	render_story()
	await frames(2)
	await shot(dir + "/uitest_war3_done.png")
	var bag: Dictionary = JSON.parse_string(JSON.stringify(prof))
	bag.story.done[wid] = 99
	prof.story.done = {}
	prof.skins = {}
	load_extras(bag)
	dev_check("讀存檔：第三章的進度和造型都留著", int(prof.story.done.get(wid, 0)) == 8 and prof.skins == {eggcake = "nj_pilot"})
	war_pick = {}
	war_view = ""
	prof = keep
	meta_on = keep_meta
	my_hero = keep_hero
	save_profile()
	show_start()


## 明星夜市戰役第四章（公館夜市篇）：資料、難度星星、開放順序、定時放水的規則、開場就在場上的手下、限定獎勵。
func dev_uitest_war4() -> void:
	var o: Vector2 = stage.global_position
	var dir := OS.get_user_data_dir()
	var keep: Dictionary = prof.duplicate(true)
	var keep_hero := my_hero
	var keep_meta := meta_on
	meta_on = true
	prof.login = {day = META.today(), n = 1}   # 不要跳出每日簽到
	prof.tutor = true
	for n in fx.get_children():
		n.queue_free()
	show_start()
	var wid := "gongguan"
	var stages: Array = STORY.stages(wid)
	var fixed: Array = []
	var bad: Array = dev_war_bad(wid, fixed)
	fixed.sort()
	var all_heroes: Array = DB.HEROES.keys().map(func(h) -> String: return str(h))
	all_heroes.sort()
	if not bad.is_empty():
		print("戰役資料有問題：", bad)
	dev_check("公館夜市篇八關：卡片、規則、角色、牌組、獎勵都對，字也放得下", stages.size() == 8 and bad.is_empty())
	dev_check("公館篇前六關六位攤販各上場一次，最後兩關自己挑", fixed == all_heroes and str(stages[6].hero) == "" and str(stages[7].hero) == "")
	var gifts: Array = ["gg_pancake", "gg_cat", "gg_prez"]
	dev_check("公館篇的限定卡不在卡池裡，圖鑑和編牌組看得到", gifts.all(func(id: String) -> bool:
		return not DB.pool().has(id) and not DB.pack_pool("base").has(id) and DB.pool("neutral", "", true).has(id) and art_tex(id) != null))
	dev_check("公館篇造型、卡背、社員、裝置藝術、舊書店的圖都在", art_tex(str(META.SKINS.gg_grad.img)) != null and art_tex(str(META.WAR_BACKS[3].img)) != null
		and art_tex("gg_member") != null and art_tex("gg_statue") != null and art_tex("fd_books") != null)
	dev_check("萬年社長有自己的登場動畫，社員和裝置藝術都會擋路", ACTS.key_of("gg_prez") == "exam" and DB.CARDS.gg_member.kw.has("taunt") and DB.CARDS.gg_statue.kw.has("taunt"))
	dev_check("難度星星：前三章一顆，公館篇兩顆", int(STORY.WARS[wid].get("stars", 1)) == 2
		and ["ningxia", "bangka", "airfield"].all(func(w: String) -> bool: return int(STORY.WARS[w].get("stars", 1)) == 1))

	# ---- 開放順序
	prof.story = {done = {ningxia = 8, bangka = 8}, fails = {}}
	prof.extras = {}
	prof.skins = {}
	prof.title = ""
	for id in gifts:
		prof.cards.erase(id)
	war_pick = {}
	war_view = ""
	tale_hero = ""
	dev_check("第四章要第三章全破才開放", not war_open(wid) and war_now() == "airfield")
	prof.story.done["airfield"] = 8
	dev_check("第三章全破：第四章開放", war_open(wid) and war_now() == wid)
	render_special()
	await frames(2)
	await dev_click(o + Vector2(1035, 347))
	await frames(2)
	dev_check("進戰役直接停在第四章", screen == "story" and war_view == wid)
	var stars_ok := false
	for nd in start_layer.find_children("*", "Label", true, false):
		if str(nd.text).contains("第 4 站") and str(nd.text).contains("難度 ★★"):
			stars_ok = true
	dev_check("首頁的章節寫著「難度 ★★」", stars_ok)
	await shot(dir + "/uitest_war4.png")
	await dev_click(o + war_stop_pos("airfield"))
	await frames(2)
	dev_check("點路線上的南機場夜市：回頭看第三章", war_view == "airfield")
	await dev_click(o + war_stop_pos("gongguan"))
	await frames(2)
	await dev_click(o + Vector2(600, 150))
	dev_check("點回公館夜市、進第一關：上場的是劇情指定的珍奶女王", screen == "tale" and tale_hero == wid and tale_at == 0 and tale_me() == "boba")
	await frames(2)
	await shot(dir + "/uitest_war4_tale.png")

	# ---- 八關的規則和獎勵
	await dev_story_at(wid, 0)
	dev_check("第一關：對手是粉圓鮮奶學姊，多抽一張牌、雙方生命只有 20", hero_name(1) == "粉圓鮮奶學姊" and rule("crowd") and rule("rush") and int(P(0).hero.max_hp) == 20)
	G.over = "win"
	settle_game()
	show_start()
	await dev_story_at(wid, 1)
	var egg: Dictionary = mk_minion("egg", 0)
	var cake: Dictionary = mk_minion("gg_pancake", 0)
	P(0).hand = []
	await run_effect(DB.CARDS.gg_pancake.deathrattle, 0, cake, null)
	dev_check("第二關：回合開始多 1 枚銅板，手下上場生命 +2；蔥抓餅收攤抽一張牌", srule("bargain") == 1 and int(P(0).coins) == mini(MAX_COINS, int(P(0).max_coins) + 1)
		and int(egg.hp) == int(DB.CARDS.egg.hp) + 2 and P(0).hand.size() == 1)
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第二關過關拿到兩張蔥抓餅", owned("gg_pancake") == 2)
	await dev_story_at(wid, 2)
	var cat: Dictionary = mk_minion("gg_cat", 0)
	P(0).hand = []
	P(0).board = [cat]
	await run_effect(DB.CARDS.gg_cat.battlecry, 0, cat, null)
	dev_check("第三關：開場就有領域「舊書店」，攤販能力不能用；舊書店的貓登場多一張對手的牌", str(G.field.id) == "fd_books" and power_block() != "" and P(0).hand.size() == 1)
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第三關過關拿到兩張舊書店的貓", owned("gg_cat") == 2)
	await dev_story_at(wid, 3)
	var every3 := srule("splash")
	var wet_a: Dictionary = mk_minion("egg", 0)
	var wet_b: Dictionary = mk_minion("egg", 1)
	P(0).board = [wet_a]
	P(1).board = [wet_b]
	var hp_a := int(wet_a.hp)
	G.turn = every3 * 2 - 3   # 不是放水的回合
	await start_turn(int(G.first))
	var dry_ok: bool = int(wet_a.hp) == hp_a and int(wet_b.hp) == hp_a
	G.turn = every3 * 2 - 2   # 下一個輪到先手的回合就是第 every3 回合
	await start_turn(int(G.first))
	dev_check("第四關：每 %d 個回合放一次水，場上所有手下受到 1 點傷害" % every3, every3 == int(stages[3].sr.splash) and dry_ok
		and int(wet_a.hp) == hp_a - 1 and int(wet_b.hp) == hp_a - 1 and str(stages[3].rule[1]).contains("每三個回合"))
	G.active = 0
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第四關過關拿到卡背「公館水源地」", prof.extras.has("back:%d" % (META.WAR_N + 3)) and str(META.look_extra("back", META.WAR_N + 3).name) == "公館水源地")
	await dev_story_at(wid, 4)
	dev_check("第五關：一開打對手場上就有兩座擋路的裝置藝術", P(1).board.filter(func(m) -> bool: return str(m.id) == "gg_statue" and int(m.hp) == 5).size() == 2)   # 對手先手時可能已經多放了別的手下
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第五關過關拿到造型，直接換上：滷蛋衛兵戴上學士帽", prof.extras.has("skin:gg_grad") and my_skins() == {egg = "gg_grad"} and card_img("egg") == "gg_grad")
	await dev_story_at(wid, 5)
	var hot: Dictionary = mk_minion("egg", 0)
	dev_check("第六關：攤販能力不用銅板，手下上場攻擊力 +1", srule("free_power") > 0 and rule("spicy") and int(hot.atk) == int(DB.CARDS.egg.atk) + 1)
	G.over = "win"
	settle_game()
	show_start()
	war_hero = "ice"
	await dev_story_at(wid, 6)
	dev_check("第七關：挑的攤販跟對手一樣就換人，開場 3 枚銅板，只有 %d 個回合" % srule("deadline"), P(0).hero_id == "ice" and P(1).hero_id == "tofu" and rule("rich")
		and srule("deadline") == int(stages[6].sr.deadline) and str(stages[6].rule[1]).contains("第 %d 回合" % srule("deadline")))
	G.over = "win"
	settle_game()
	show_start()
	await dev_story_at(wid, 7)
	var every := int(stages[7].sr.every)
	var boss_ok: bool = hero_name(1) == "萬年社長" and int(P(1).hero.max_hp) == 30 + int(stages[7].hp) and str(stages[7].rule[1]).contains("多 %d 點生命" % int(stages[7].hp))
	var seat_ok: bool = P(1).board.filter(func(m) -> bool: return str(m.id) == "gg_member").size() == 2   # 對手先手時可能已經多放了手下
	P(1).board = []
	G.turn = every * 2
	await story_foe_turn()
	dev_check("頭目是萬年社長，場上先坐著兩位社員，每 %d 個回合再來一位" % every, boss_ok and seat_ok and P(1).board.size() == 1 and str(P(1).board[0].id) == "gg_member")
	P(0).board = []
	P(0).hand = []
	await run_effect(DB.CARDS.gg_prez.battlecry, 0, null, null)
	dev_check("萬年社長登場：召喚兩位社員，抽 2 張牌", P(0).board.size() == 2 and P(0).board.all(func(m) -> bool: return str(m.id) == "gg_member") and P(0).hand.size() == 2)
	render()
	start_layer.visible = false
	await frames(3)
	await shot(dir + "/uitest_war4_boss.png")
	G.over = "win"
	settle_game()
	show_start()
	dev_check("全破：拿到萬年社長和稱號「公館明星攤」", tale_done(wid) == 8 and owned("gg_prez") == 1 and title_have(META.title("war_gongguan")))
	render_story()
	await frames(2)
	await shot(dir + "/uitest_war4_done.png")
	var bag: Dictionary = JSON.parse_string(JSON.stringify(prof))
	bag.story.done[wid] = 99
	prof.story.done = {}
	prof.skins = {}
	load_extras(bag)
	dev_check("讀存檔：第四章的進度和造型都留著", int(prof.story.done.get(wid, 0)) == 8 and prof.skins == {egg = "gg_grad"})
	war_pick = {}
	war_view = ""
	prof = keep
	meta_on = keep_meta
	my_hero = keep_hero
	save_profile()
	show_start()


## 明星夜市戰役第五章（景美夜市篇）：資料、開放順序、兩個新領域、頭目「一代傳一代」的規則、限定獎勵。
func dev_uitest_war5() -> void:
	var o: Vector2 = stage.global_position
	var dir := OS.get_user_data_dir()
	var keep: Dictionary = prof.duplicate(true)
	var keep_hero := my_hero
	var keep_meta := meta_on
	meta_on = true
	prof.login = {day = META.today(), n = 1}   # 不要跳出每日簽到
	prof.tutor = true
	for n in fx.get_children():
		n.queue_free()
	show_start()
	var wid := "jingmei"
	var stages: Array = STORY.stages(wid)
	var fixed: Array = []
	var bad: Array = dev_war_bad(wid, fixed)
	fixed.sort()
	var all_heroes: Array = DB.HEROES.keys().map(func(h) -> String: return str(h))
	all_heroes.sort()
	if not bad.is_empty():
		print("戰役資料有問題：", bad)
	dev_check("景美夜市篇八關：卡片、規則、角色、牌組、獎勵都對，字也放得下", stages.size() == 8 and bad.is_empty())
	dev_check("景美篇前六關六位攤販各上場一次，最後兩關自己挑", fixed == all_heroes and str(stages[6].hero) == "" and str(stages[7].hero) == "")
	var gifts: Array = ["jm_bao", "jm_skewer", "jm_grandpa"]
	dev_check("景美篇的限定卡不在卡池裡，圖鑑和編牌組看得到", gifts.all(func(id: String) -> bool:
		return not DB.pool().has(id) and not DB.pack_pool("base").has(id) and DB.pool("neutral", "", true).has(id) and art_tex(id) != null))
	dev_check("景美篇造型、卡背、阿爸、孫女、兩個領域的圖都在", art_tex(str(META.SKINS.jm_hiker.img)) != null and art_tex(str(META.WAR_BACKS[4].img)) != null
		and art_tex("jm_dad") != null and art_tex("jm_girl") != null and art_tex("fd_twobowl") != null and art_tex("fd_smokehouse") != null)
	dev_check("米粉湯阿公有自己的登場動畫，難度是兩顆星", ACTS.key_of("jm_grandpa") == "heirloom" and int(STORY.WARS[wid].get("stars", 1)) == 2)
	var heirs: Array = stages[7].sr.heirs
	dev_check("接手的兩代人都在角色表裡，帶來的手下是內建卡，說明寫的生命跟資料一樣", heirs.size() == 2 and heirs.all(func(hh: Dictionary) -> bool:
		return STORY.CAST.has(str(hh.npc)) and art_tex(str(STORY.CAST[str(hh.npc)].img)) != null and str(stages[7].rule[1]).contains("%d 點生命" % int(hh.hp)) and hh.get("help", []).all(func(id) -> bool: return DB.CARDS.has(id) and not str(id).begins_with("c_"))))

	# ---- 開放順序
	prof.story = {done = {ningxia = 8, bangka = 8, airfield = 8}, fails = {}}
	prof.extras = {}
	prof.skins = {}
	prof.title = ""
	for id in gifts:
		prof.cards.erase(id)
	war_pick = {}
	war_view = ""
	tale_hero = ""
	dev_check("第五章要第四章全破才開放", not war_open(wid) and war_now() == "gongguan")
	prof.story.done["gongguan"] = 8
	dev_check("第四章全破：第五章開放", war_open(wid) and war_now() == wid)
	render_special()
	await frames(2)
	await dev_click(o + Vector2(1035, 347))
	await frames(2)
	dev_check("進戰役直接停在第五章", screen == "story" and war_view == wid)
	var stars_ok := false
	for nd in start_layer.find_children("*", "Label", true, false):
		if str(nd.text).contains("第 5 站") and str(nd.text).contains("難度 ★★"):
			stars_ok = true
	dev_check("首頁的章節寫著「第 5 站」和「難度 ★★」", stars_ok)
	await shot(dir + "/uitest_war5.png")
	await dev_click(o + war_stop_pos("gongguan"))
	await frames(2)
	dev_check("點路線上的公館夜市：回頭看第四章", war_view == "gongguan")
	await dev_click(o + war_stop_pos("jingmei"))
	await frames(2)
	await dev_click(o + Vector2(600, 150))
	dev_check("點回景美夜市、進第一關：上場的是劇情指定的豆花阿嬤", screen == "tale" and tale_hero == wid and tale_at == 0 and tale_me() == "tofu")
	await frames(2)
	await shot(dir + "/uitest_war5_tale.png")

	# ---- 八關的規則和獎勵
	await dev_story_at(wid, 0)
	dev_check("第一關：對手是豆花小老闆，開場就有領域「兩種湯頭」，回合開始多 1 枚銅板", hero_name(1) == "豆花小老闆" and str(G.field.id) == "fd_twobowl" and fld("twin") > 0
		and srule("bargain") == 1 and int(P(0).coins) == mini(MAX_COINS, int(P(0).max_coins) + 1))
	G.over = "win"
	settle_game()
	show_start()
	await dev_story_at(wid, 1)
	var hot: Dictionary = mk_minion("egg", 0)
	var hit: Dictionary = mk_minion("egg", 1)
	var hit_hp := int(hit.hp)
	var sk: Dictionary = mk_minion("jm_skewer", 0)
	P(0).board = [sk]
	P(1).board = [hit]
	await run_effect(DB.CARDS.jm_skewer.battlecry, 0, sk, hit)
	dev_check("第二關：手下上場攻擊力 +1、回合結束自己受到 1 點傷害；炭烤雞腿串登場造成 2 點傷害", rule("spicy") and srule("heat") == 1
		and int(hot.atk) == int(DB.CARDS.egg.atk) + 1 and int(hit.hp) == hit_hp - 2)
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第二關過關拿到兩張炭烤雞腿串", owned("jm_skewer") == 2)
	await dev_story_at(wid, 2)
	dev_check("第三關：開場就有領域「煙燻爐」（打法術燒對方 1 點），雙方生命只有 20", str(G.field.id) == "fd_smokehouse" and fld("spell_burn") == 1 and rule("rush") and int(P(0).hero.max_hp) == 20)
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第三關過關拿到卡背「景美老水梘」", prof.extras.has("back:%d" % (META.WAR_N + 4)) and str(META.look_extra("back", META.WAR_N + 4).name) == "景美老水梘")
	await dev_story_at(wid, 3)
	var every3 := int(stages[3].sr.every)
	P(1).board = []
	G.turn = every3 * 2
	await story_foe_turn()
	dev_check("第四關：多抽一張牌，對手每 %d 個回合多一顆有鍋蓋的生煎包" % every3, rule("crowd") and P(1).board.size() == 1 and str(P(1).board[0].id) == "jm_bao"
		and DB.CARDS.jm_bao.kw.has("shield") and str(stages[3].rule[1]).contains("每%s個回合" % ["零", "一", "兩", "三", "四", "五", "六"][every3]))
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第四關過關拿到兩張生煎包", owned("jm_bao") == 2)
	await dev_story_at(wid, 4)
	dev_check("第五關：撐過 %d 回合就贏，說明寫的跟資料一樣" % srule("survive"), srule("survive") == int(stages[4].sr.survive) and str(stages[4].rule[1]).contains("撐過 %d 回合" % srule("survive"))
		and (int(stages[4].cards) == 0 or str(stages[4].rule[1]).contains("多 %d 張牌" % int(stages[4].cards)))
		and (int(stages[4].coin) == 0 or str(stages[4].rule[1]).contains("多 %d 枚銅板" % int(stages[4].coin))))
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第五關過關拿到造型，直接換上：烤玉米戰士戴上斗笠", prof.extras.has("skin:jm_hiker") and my_skins() == {corn = "jm_hiker"} and card_img("corn") == "jm_hiker")
	await dev_story_at(wid, 5)
	var fat: Dictionary = mk_minion("egg", 0)
	dev_check("第六關：手下上場生命 +2，攤販能力不用銅板", rule("sturdy") and srule("free_power") > 0 and int(fat.hp) == int(DB.CARDS.egg.hp) + 2)
	G.over = "win"
	settle_game()
	show_start()
	war_hero = "chicken"
	await dev_story_at(wid, 6)
	dev_check("第七關：挑的攤販跟對手一樣就換人，開場 3 枚銅板、多抽一張牌", P(0).hero_id == "chicken" and P(1).hero_id == "wok" and rule("rich") and rule("crowd"))
	G.over = "win"
	settle_game()
	show_start()
	await dev_story_at(wid, 7)
	var total := int(heirs[0].hp) + int(heirs[1].hp)
	var first_ok: bool = hero_name(1) == "米粉湯阿公" and heir_left(1) == total and heir_left(0) == 0
	P(1).board = []
	P(1).hero.hp = 0
	var go1 := check_over()
	var help0: Array = heirs[0].get("help", [])
	var dad_ok: bool = not go1 and G.over == "" and hero_name(1) == "米粉湯阿爸" and int(P(1).hero.hp) == int(heirs[0].hp) and int(P(1).hero.max_hp) == int(heirs[0].hp) and hero_img(1) == "jm_dad"
	dev_check("頭目是米粉湯阿公；阿公倒下後阿爸接手，生命回到 %d 點，帶著 %d 個手下上場" % [int(heirs[0].hp), help0.size()], first_ok and dad_ok
		and P(1).board.map(func(m) -> String: return str(m.id)) == help0.map(func(id) -> String: return str(id)))
	P(1).hero.hp = -3
	var go2 := check_over()
	dev_check("阿爸倒下後孫女接手，生命回到 %d 點；後面沒有人了" % int(heirs[1].hp), not go2 and G.over == "" and hero_name(1) == "米粉湯孫女" and int(P(1).hero.hp) == int(heirs[1].hp)
		and heir_left(1) == 0 and not story_heir())
	var gp: Dictionary = mk_minion("jm_grandpa", 0)
	P(0).board = []
	await run_effect(DB.CARDS.jm_grandpa.deathrattle, 0, gp, null)
	var son_ok: bool = P(0).board.size() == 1 and str(P(0).board[0].id) == "jm_dad"
	var son: Dictionary = P(0).board[0] if son_ok else gp
	P(0).board = []
	await run_effect(DB.CARDS.jm_dad.deathrattle, 0, son, null)
	dev_check("米粉湯阿公收攤換阿爸上場，阿爸收攤換孫女上場", son_ok and P(0).board.size() == 1 and str(P(0).board[0].id) == "jm_girl")
	render()
	start_layer.visible = false
	await frames(3)
	await shot(dir + "/uitest_war5_boss.png")
	G.over = "win"
	settle_game()
	show_start()
	dev_check("全破：拿到米粉湯阿公和稱號「景美明星攤」", tale_done(wid) == 8 and owned("jm_grandpa") == 1 and title_have(META.title("war_jingmei")))
	render_story()
	await frames(2)
	await shot(dir + "/uitest_war5_done.png")
	var bag: Dictionary = JSON.parse_string(JSON.stringify(prof))
	bag.story.done[wid] = 99
	prof.story.done = {}
	prof.skins = {}
	load_extras(bag)
	dev_check("讀存檔：第五章的進度和造型都留著", int(prof.story.done.get(wid, 0)) == 8 and prof.skins == {corn = "jm_hiker"})
	war_pick = {}
	war_view = ""
	prof = keep
	meta_on = keep_meta
	my_hero = keep_hero
	save_profile()
	show_start()


## 明星夜市戰役第六章（新店碧潭篇）：資料、開放順序、「過橋費」和「擺渡」兩條新規則、限定獎勵。
func dev_uitest_war6() -> void:
	var o: Vector2 = stage.global_position
	var dir := OS.get_user_data_dir()
	var keep: Dictionary = prof.duplicate(true)
	var keep_hero := my_hero
	var keep_meta := meta_on
	meta_on = true
	prof.login = {day = META.today(), n = 1}   # 不要跳出每日簽到
	prof.tutor = true
	for n in fx.get_children():
		n.queue_free()
	show_start()
	var wid := "bitan"
	var stages: Array = STORY.stages(wid)
	var fixed: Array = []
	var bad: Array = dev_war_bad(wid, fixed)
	fixed.sort()
	var all_heroes: Array = DB.HEROES.keys().map(func(h) -> String: return str(h))
	all_heroes.sort()
	if not bad.is_empty():
		print("戰役資料有問題：", bad)
	dev_check("新店碧潭篇八關：卡片、規則、角色、牌組、獎勵都對，字也放得下", stages.size() == 8 and bad.is_empty())
	dev_check("碧潭篇前六關六位攤販各上場一次，最後兩關自己挑", fixed == all_heroes and str(stages[6].hero) == "" and str(stages[7].hero) == "")
	var gifts: Array = ["bt_rice", "bt_boat", "bt_ferryman"]
	dev_check("碧潭篇的限定卡不在卡池裡，圖鑑和編牌組看得到", gifts.all(func(id: String) -> bool:
		return not DB.pool().has(id) and not DB.pack_pool("base").has(id) and DB.pool("neutral", "", true).has(id) and art_tex(id) != null))
	dev_check("碧潭篇造型、卡背和七位角色的圖都在", art_tex(str(META.SKINS.bt_rower.img)) != null and art_tex(str(META.WAR_BACKS[5].img)) != null
		and ["bt_duck", "bt_auntie", "bt_toll", "bt_swan", "bt_fountain", "bt_poet", "bt_ferryman"].all(func(id: String) -> bool:
			return STORY.CAST.has(id) and art_tex(str(STORY.CAST[id].img)) != null))
	dev_check("擺渡人有自己的登場動畫，難度是兩顆星", ACTS.key_of("bt_ferryman") == "ferry" and int(STORY.WARS[wid].get("stars", 1)) == 2)

	# ---- 開放順序
	prof.story = {done = {ningxia = 8, bangka = 8, airfield = 8, gongguan = 8}, fails = {}}
	prof.extras = {}
	prof.skins = {}
	prof.title = ""
	for id in gifts:
		prof.cards.erase(id)
	war_pick = {}
	war_view = ""
	tale_hero = ""
	dev_check("第六章要第五章全破才開放", not war_open(wid) and war_now() == "jingmei")
	prof.story.done["jingmei"] = 8
	dev_check("第五章全破：第六章開放", war_open(wid) and war_now() == wid)
	render_special()
	await frames(2)
	await dev_click(o + Vector2(1035, 347))
	await frames(2)
	dev_check("進戰役直接停在第六章", screen == "story" and war_view == wid)
	var head_ok := false
	var six_ok := true
	for nd in start_layer.find_children("*", "Label", true, false):
		if str(nd.text).contains("第 6 站") and str(nd.text).contains("新北") and str(nd.text).contains("難度 ★★"):
			head_ok = true
		if str(nd.text) == "？":
			six_ok = false
	dev_check("首頁的章節寫著「第 6 站」「新北」和「難度 ★★」，路線上看得到的站都有名字", head_ok and six_ok)
	await shot(dir + "/uitest_war6.png")
	await dev_click(o + war_stop_pos("jingmei"))
	await frames(2)
	dev_check("點路線上的景美夜市：回頭看第五章", war_view == "jingmei")
	await dev_click(o + war_stop_pos("bitan"))
	await frames(2)
	await dev_click(o + Vector2(600, 150))
	dev_check("點回新店碧潭、進第一關：上場的是劇情指定的熱炒大哥", screen == "tale" and tale_hero == wid and tale_at == 0 and tale_me() == "wok")
	await frames(2)
	await shot(dir + "/uitest_war6_tale.png")

	# ---- 八關的規則和獎勵
	await dev_story_at(wid, 0)
	dev_check("第一關：對手是鴨肉羹頭家，雙方生命 40，每回合多抽一張牌", hero_name(1) == "鴨肉羹頭家" and rule("feast") and rule("crowd") and int(P(0).hero.max_hp) == 40)
	G.over = "win"
	settle_game()
	show_start()
	await dev_story_at(wid, 1)
	var fat: Dictionary = mk_minion("egg", 0)
	var rice: Dictionary = mk_minion("bt_rice", 0)
	P(0).board = [fat, rice]
	var fat_hp := int(fat.hp)
	var fat_atk := int(fat.atk)
	await run_effect(DB.CARDS.bt_rice.battlecry, 0, rice, fat)
	dev_check("第二關：手下上場生命 +2、回合結束回復 %d 點生命；光明街油飯登場讓友方手下生命 +2" % srule("tea"), rule("sturdy") and srule("tea") == int(stages[1].sr.tea)
		and str(stages[1].rule[1]).contains("回復 %d 點生命" % srule("tea")) and fat_hp == int(DB.CARDS.egg.hp) + 2 and int(fat.hp) == fat_hp + 2 and int(fat.atk) == fat_atk)
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第二關過關拿到兩張光明街油飯", owned("bt_rice") == 2)
	await dev_story_at(wid, 2)
	var toll := srule("toll")
	P(0)["cplay"] = 0
	var first_cost := card_cost(0, "egg")
	var coin_cost := card_cost(0, "coin")
	P(0)["cplay"] = 1
	var next_cost := card_cost(0, "egg")
	P(0)["cplay"] = 0
	dev_check("第三關過橋費：每回合第一張牌多花 %d 枚銅板，第二張起照原價，紅包不算；開場 3 枚銅板" % toll, toll == 1 and rule("rich")
		and first_cost == int(DB.CARDS.egg.cost) + toll and next_cost == int(DB.CARDS.egg.cost) and coin_cost == int(DB.CARDS.coin.cost)
		and str(stages[2].rule[1]).contains("多花 %d 枚銅板" % toll))
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第三關過關拿到卡背「碧潭吊橋」", prof.extras.has("back:%d" % (META.WAR_N + 5)) and str(META.look_extra("back", META.WAR_N + 5).name) == "碧潭吊橋")
	await dev_story_at(wid, 3)
	var boats_ok: bool = P(1).board.filter(func(m: Dictionary) -> bool: return str(m.id) == "bt_boat").size() == 2   # 對手先手時可能已經多放了別的手下
	var boat: Dictionary = mk_minion("bt_boat", 0)
	P(1).board = []   # 不然對手開場的兩艘船可能在檢查途中先打過來
	P(0).board = [boat]
	await run_effect(DB.CARDS.bt_boat.battlecry, 0, boat, null)
	dev_check("第四關：對手開場就有兩艘天鵝船，每回合多一個紅包；天鵝船登場再召喚一艘", boats_ok and rule("redpack")
		and P(0).board.size() == 2 and str(P(0).board[1].id) == "bt_boat")
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第四關過關拿到兩張天鵝船", owned("bt_boat") == 2)
	await dev_story_at(wid, 4)
	dev_check("第五關水舞秀：每 %d 個回合放水，只演到第 %d 回合，說明寫的跟資料一樣" % [srule("splash"), srule("deadline")], srule("splash") == int(stages[4].sr.splash)
		and srule("deadline") == int(stages[4].sr.deadline) and str(stages[4].rule[1]).contains("第 %d 回合" % srule("deadline"))
		and str(stages[4].rule[1]).contains("每%s個回合" % ["零", "一", "兩", "三", "四"][srule("splash")]))
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第五關過關拿到造型，直接換上：烤魷魚船長戴上斗笠划船", prof.extras.has("skin:bt_rower") and my_skins() == {squid = "bt_rower"} and card_img("squid") == "bt_rower")
	await dev_story_at(wid, 5)
	var hot: Dictionary = mk_minion("egg", 0)
	var q_at := srule("quiet")
	G.turn = q_at * 2 - 3
	var loud: bool = power_block() == ""
	G.turn = q_at * 2 - 1
	dev_check("第六關：第 %d 回合開始不能用攤販能力，手下上場攻擊力 +1" % q_at, q_at == int(stages[5].sr.quiet) and loud and power_block() != "" and rule("spicy")
		and int(hot.atk) == int(DB.CARDS.egg.atk) + 1 and str(stages[5].rule[1]).contains("第 %d 回合" % q_at))
	G.over = "win"
	settle_game()
	show_start()
	war_hero = "ice"
	await dev_story_at(wid, 6)
	dev_check("第七關：挑的攤販跟對手一樣就換人，生命只有 20，攤販能力不用銅板", P(0).hero_id == "ice" and P(1).hero_id == "boba" and rule("rush") and srule("free_power") > 0)
	G.over = "win"
	settle_game()
	show_start()
	await dev_story_at(wid, 7)
	var every := srule("ferry")
	var mine_a: Dictionary = mk_minion("egg", 0)
	var mine_b: Dictionary = mk_minion("cat", 0)
	var his_a: Dictionary = mk_minion("corn", 1)
	var his_b: Dictionary = mk_minion("oyster", 1)
	mine_a.sick = false
	P(0).board = [mine_a, mine_b]
	P(1).board = [his_a, his_b]
	await story_ferry()
	var swap_ok: bool = P(0).board.map(func(m) -> int: return int(m.uid)) == [int(his_a.uid), int(mine_b.uid)]
	swap_ok = swap_ok and P(1).board.map(func(m) -> int: return int(m.uid)) == [int(mine_a.uid), int(his_b.uid)]
	swap_ok = swap_ok and int(mine_a.owner) == 1 and int(his_a.owner) == 0 and bool(mine_a.sick) and bool(his_a.sick)
	dev_check("頭目是擺渡人；渡船開一班：雙方最左邊的手下換邊站，剛下船不能攻擊", hero_name(1) == "擺渡人" and every == int(stages[7].sr.ferry) and swap_ok
		and str(stages[7].rule[1]).contains("每%s個回合" % ["零", "一", "兩", "三", "四", "五"][every]))
	render()
	start_layer.visible = false
	await frames(3)
	await shot(dir + "/uitest_war6_boss.png")
	P(0).board = []
	P(1).board = [his_b]
	await story_ferry()
	var solo_ok: bool = P(1).board.is_empty() and P(0).board.size() == 1 and int(his_b.owner) == 0
	P(0).board = []
	P(1).board = []
	await story_ferry()
	dev_check("只有一邊有手下就只過去一個；兩邊都沒有手下就不開船", solo_ok and P(0).board.is_empty() and P(1).board.is_empty())
	var big: Dictionary = mk_minion("steak", 1)
	var man: Dictionary = mk_minion("bt_ferryman", 0)
	P(0).board = [man]
	P(1).board = [big]
	var hand_n: int = P(1).hand.size()
	await run_effect(DB.CARDS.bt_ferryman.battlecry, 0, man, big)
	dev_check("擺渡人登場：把一個敵方手下送回對手的手牌", P(1).board.is_empty() and P(1).hand.size() == mini(MAX_HAND, hand_n + 1))
	G.over = "win"
	settle_game()
	show_start()
	dev_check("全破：拿到擺渡人和稱號「碧潭明星攤」", tale_done(wid) == 8 and owned("bt_ferryman") == 1 and title_have(META.title("war_bitan")))
	render_story()
	await frames(2)
	await shot(dir + "/uitest_war6_done.png")
	var bag: Dictionary = JSON.parse_string(JSON.stringify(prof))
	bag.story.done[wid] = 99
	prof.story.done = {}
	prof.skins = {}
	load_extras(bag)
	dev_check("讀存檔：第六章的進度和造型都留著", int(prof.story.done.get(wid, 0)) == 8 and prof.skins == {squid = "bt_rower"})
	war_pick = {}
	war_view = ""
	prof = keep
	meta_on = keep_meta
	my_hero = keep_hero
	save_profile()
	show_start()


## 明星夜市戰役第七章（桃園夜市篇）：資料、開放順序、排不下六格的巡迴路線、「機車穿梭」和「別家的牌」兩條新規則、限定獎勵。
func dev_uitest_war7() -> void:
	var o: Vector2 = stage.global_position
	var dir := OS.get_user_data_dir()
	var keep: Dictionary = prof.duplicate(true)
	var keep_hero := my_hero
	var keep_meta := meta_on
	meta_on = true
	prof.login = {day = META.today(), n = 1}   # 不要跳出每日簽到
	prof.tutor = true
	for n in fx.get_children():
		n.queue_free()
	show_start()
	var wid := "taoyuan"
	var wars: Array = STORY.WARS.keys().map(func(k) -> String: return str(k))
	var stages: Array = STORY.stages(wid)
	var fixed: Array = []
	var bad: Array = dev_war_bad(wid, fixed)
	fixed.sort()
	var all_heroes: Array = DB.HEROES.keys().map(func(h) -> String: return str(h))
	all_heroes.sort()
	if not bad.is_empty():
		print("戰役資料有問題：", bad)
	dev_check("桃園夜市篇八關：卡片、規則、角色、牌組、獎勵都對，字也放得下", stages.size() == 8 and bad.is_empty())
	dev_check("桃園篇前六關六位攤販各上場一次，最後兩關自己挑", fixed == all_heroes and str(stages[6].hero) == "" and str(stages[7].hero) == "")
	var gifts: Array = ["ty_shrimpcake", "ty_scooter", "ty_chief"]
	dev_check("桃園篇的限定卡不在卡池裡，圖鑑和編牌組看得到", gifts.all(func(id: String) -> bool:
		return not DB.pool().has(id) and not DB.pack_pool("base").has(id) and DB.pool("neutral", "", true).has(id) and art_tex(id) != null))
	dev_check("桃園篇造型、卡背、三個領域和七位角色的圖都在", art_tex(str(META.SKINS.ty_lace.img)) != null and art_tex(str(META.WAR_BACKS[6].img)) != null
		and art_tex("fd_sweetsoup") != null and art_tex("fd_bigpot") != null and art_tex("fd_poe") != null
		and ["ty_rider", "ty_sister", "ty_guotie", "ty_granny", "ty_ding", "ty_temple", "ty_chief"].all(func(id: String) -> bool:
			return STORY.CAST.has(id) and art_tex(str(STORY.CAST[id].img)) != null))
	dev_check("夜市會長有自己的登場動畫，難度是兩顆星", ACTS.key_of("ty_chief") == "parade" and int(STORY.WARS[wid].get("stars", 1)) == 2)

	# ---- 開放順序
	prof.story = {done = {ningxia = 8, bangka = 8, airfield = 8, gongguan = 8, jingmei = 8}, fails = {}}
	prof.extras = {}
	prof.skins = {}
	prof.title = ""
	for id in gifts:
		prof.cards.erase(id)
	war_pick = {}
	war_view = ""
	tale_hero = ""
	dev_check("第七章要第六章全破才開放", not war_open(wid) and war_now() == "bitan")
	prof.story.done["bitan"] = 8
	dev_check("第六章全破：第七章開放", war_open(wid) and war_now() == wid)
	render_special()
	await frames(2)
	await dev_click(o + Vector2(1035, 347))
	await frames(2)
	dev_check("進戰役直接停在第七章", screen == "story" and war_view == wid)

	# ---- 巡迴路線：一次排六格，站比較多就跟著正在看的章節移動
	var texts: Array = []
	for nd in start_layer.find_children("*", "Label", true, false):
		texts.append(str(nd.text))
	dev_check("首頁寫著「第 7 站」「桃園」「難度 ★★」，路線上看得到桃園夜市",
		texts.any(func(x: String) -> bool: return x.contains("第 7 站") and x.contains("桃園") and x.contains("難度 ★★")) and texts.has("桃園夜市"))
	await shot(dir + "/uitest_war7.png")
	await dev_click(o + war_stop_pos("jingmei"))
	await frames(2)
	dev_check("點路線上的景美夜市：回頭看第五章，路線跟著移動", war_view == "jingmei" and war_route_from() == 1)
	await dev_click(o + war_stop_pos(wid))
	await frames(2)
	await dev_click(o + Vector2(600, 150))
	dev_check("點回桃園夜市、進第一關：上場的是劇情指定的剉冰小妹", screen == "tale" and tale_hero == wid and tale_at == 0 and tale_me() == "ice")
	await frames(2)
	await shot(dir + "/uitest_war7_tale.png")

	# ---- 八關的規則和獎勵
	await dev_story_at(wid, 0)
	var sc := srule("scooter")
	var hit_a: Dictionary = mk_minion("egg", 0)
	var hit_b: Dictionary = mk_minion("egg", 1)
	hit_a.shield = false
	hit_b.shield = false
	P(0).board = [hit_a]
	P(1).board = [hit_b]
	var hp0 := int(hit_a.hp)
	await story_scooter()
	var sc_ok: bool = int(hit_a.hp) == hp0 - 2 and int(hit_b.hp) == hp0 - 2
	P(0).board = []
	P(1).board = []
	await story_scooter()
	dev_check("第一關：對手是外送騎士；機車穿梭每 %d 個回合一次，雙方各一個手下受到 2 點傷害；每回合多抽一張牌" % sc, hero_name(1) == "外送騎士" and sc == int(stages[0].sr.scooter)
		and sc_ok and rule("crowd") and str(stages[0].rule[1]).contains("每%s個回合" % ["零", "一", "兩", "三", "四", "五"][sc]))
	G.over = "win"
	settle_game()
	show_start()
	await dev_story_at(wid, 1)
	var pal: Dictionary = mk_minion("egg", 0)
	var cake: Dictionary = mk_minion("ty_shrimpcake", 0)
	P(1).board = []
	P(0).board = [pal, cake]
	var pal_atk := int(pal.atk)
	var pal_hp := int(pal.hp)
	await run_effect(DB.CARDS.ty_shrimpcake.battlecry, 0, cake, pal)
	dev_check("第二關：手下上場攻擊力 +1、回合開始多 1 枚銅板；煎蝦餅登場讓友方手下攻擊力 +2", rule("spicy") and srule("bargain") == 1
		and pal_atk == int(DB.CARDS.egg.atk) + 1 and int(pal.atk) == pal_atk + 2 and int(pal.hp) == pal_hp)
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第二關過關拿到兩張煎蝦餅", owned("ty_shrimpcake") == 2)
	await dev_story_at(wid, 2)
	var every3 := int(stages[2].sr.every)
	P(1).board = []
	G.turn = every3 * 2
	await story_foe_turn()
	dev_check("第三關：手下上場生命 +2，對手每 %d 個回合多一個鍋貼兄弟" % every3, rule("sturdy") and P(1).board.size() == 1 and str(P(1).board[0].id) == "dumpling"
		and str(stages[2].rule[1]).contains("每%s個回合" % ["零", "一", "兩", "三", "四", "五", "六"][every3]))
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第三關過關拿到造型，直接換上：鍋貼兄弟穿上冰花", prof.extras.has("skin:ty_lace") and my_skins() == {dumpling = "ty_lace"} and card_img("dumpling") == "ty_lace")
	await dev_story_at(wid, 3)
	dev_check("第四關：開場就有領域「甜湯鍋」（回復生命多 2 點），雙方生命只有 20", str(G.field.id) == "fd_sweetsoup" and fld("heal_up") == 2 and rule("rush") and int(P(0).hero.max_hp) == 20)
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第四關過關拿到兩張外送機車（一上場就能衝）", owned("ty_scooter") == 2 and DB.CARDS.ty_scooter.kw.has("charge"))
	await dev_story_at(wid, 4)
	var lidded: Dictionary = mk_minion("cat", 0)
	dev_check("第五關：開場就有領域「大鼎」（手下上場有鍋蓋），雙方生命 40", str(G.field.id) == "fd_bigpot" and fld("lid") > 0 and rule("feast") and int(P(0).hero.max_hp) == 40 and bool(lidded.shield))
	G.over = "win"
	settle_game()
	show_start()
	await dev_story_at(wid, 5)
	dev_check("第六關：開場就有領域「擲筊」（回合開始擲骰子），每回合多一個紅包", str(G.field.id) == "fd_poe" and fld("gamble") == 2 and rule("redpack"))
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第六關過關拿到卡背「桃園大廟」", prof.extras.has("back:%d" % (META.WAR_N + 6)) and str(META.look_extra("back", META.WAR_N + 6).name) == "桃園大廟")
	war_hero = "wok"
	await dev_story_at(wid, 6)
	var sc7 := srule("scooter")
	dev_check("第七關：挑的攤販跟對手一樣就換人；機車每 %d 個回合來一次，手下攻擊力 +1" % sc7, P(0).hero_id == "wok" and P(1).hero_id == "chicken" and rule("spicy")
		and sc7 == int(stages[6].sr.scooter) and str(stages[6].rule[1]).contains("每%s個回合" % ["零", "一", "兩", "三", "四", "五"][sc7]))
	G.over = "win"
	settle_game()
	show_start()
	await dev_story_at(wid, 7)
	P(0).hand = []
	guest_card(0)
	var got_ok: bool = P(0).hand.size() == 1
	if got_ok:
		var gid := str(P(0).hand[0].id)
		var gcls := str(DB.CARDS[gid].get("cls", "neutral"))
		got_ok = all_heroes.has(gcls) and gcls != str(P(0).hero_id) and not gid.begins_with("c_")
	while P(0).hand.size() < MAX_HAND:
		P(0).hand.append({uid = next_uid(), id = "coin"})
	guest_card(0)
	var full_ok: bool = P(0).hand.size() == MAX_HAND
	dev_check("頭目是夜市會長；每回合多拿 %d 張別家攤販的內建卡，手牌滿了就不拿" % srule("guest"), hero_name(1) == "夜市會長" and srule("guest") == int(stages[7].sr.guest) and got_ok and full_ok)
	P(0).hand = []
	var boss_card: Dictionary = mk_minion("ty_chief", 0)
	P(1).board = []
	P(0).board = [boss_card]
	await run_effect(DB.CARDS.ty_chief.battlecry, 0, boss_card, null)
	dev_check("夜市會長登場：從別家攤販的牌裡拿 2 張到手上", P(0).hand.size() == 2 and P(0).hand.all(func(c: Dictionary) -> bool:
		return str(DB.CARDS[str(c.id)].get("cls", "neutral")) != str(P(0).hero_id) and str(DB.CARDS[str(c.id)].get("cls", "neutral")) != "neutral"))
	render()
	start_layer.visible = false
	await frames(3)
	await shot(dir + "/uitest_war7_boss.png")
	G.over = "win"
	settle_game()
	show_start()
	dev_check("全破：拿到夜市會長和稱號「桃園明星攤」", tale_done(wid) == 8 and owned("ty_chief") == 1 and title_have(META.title("war_taoyuan")))
	render_story()
	await frames(2)
	await shot(dir + "/uitest_war7_done.png")
	var bag: Dictionary = JSON.parse_string(JSON.stringify(prof))
	bag.story.done[wid] = 99
	prof.story.done = {}
	prof.skins = {}
	load_extras(bag)
	dev_check("讀存檔：第七章的進度和造型都留著", int(prof.story.done.get(wid, 0)) == 8 and prof.skins == {dumpling = "ty_lace"})
	war_pick = {}
	war_view = ""
	prof = keep
	meta_on = keep_meta
	my_hero = keep_hero
	save_profile()
	show_start()


## 明星夜市戰役第八章（中壢夜市篇）：資料、開放順序、八站的巡迴路線、「銅板價」和「加湯不加價」兩條新規則、限定獎勵。
func dev_uitest_war8() -> void:
	var o: Vector2 = stage.global_position
	var dir := OS.get_user_data_dir()
	var keep: Dictionary = prof.duplicate(true)
	var keep_hero := my_hero
	var keep_meta := meta_on
	meta_on = true
	prof.login = {day = META.today(), n = 1}   # 不要跳出每日簽到
	prof.tutor = true
	for n in fx.get_children():
		n.queue_free()
	show_start()
	var wid := "zhongli"
	var wars: Array = STORY.WARS.keys().map(func(k) -> String: return str(k))
	var stages: Array = STORY.stages(wid)
	var fixed: Array = []
	var bad: Array = dev_war_bad(wid, fixed)
	fixed.sort()
	var all_heroes: Array = DB.HEROES.keys().map(func(h) -> String: return str(h))
	all_heroes.sort()
	if not bad.is_empty():
		print("戰役資料有問題：", bad)
	dev_check("中壢夜市篇八關：卡片、規則、角色、牌組、獎勵都對，字也放得下", stages.size() == 8 and bad.is_empty())
	dev_check("中壢篇前六關六位攤販各上場一次，最後兩關自己挑", fixed == all_heroes and str(stages[6].hero) == "" and str(stages[7].hero) == "")
	var gifts: Array = ["zl_caibao", "zl_beefnoodle", "zl_sergeant"]
	dev_check("中壢篇的限定卡不在卡池裡，圖鑑和編牌組看得到", gifts.all(func(id: String) -> bool:
		return not DB.pool().has(id) and not DB.pack_pool("base").has(id) and DB.pool("neutral", "", true).has(id) and art_tex(id) != null))
	dev_check("中壢篇造型、卡背和七位角色的圖都在", art_tex(str(META.SKINS.zl_wallcat.img)) != null and art_tex(str(META.WAR_BACKS[7].img)) != null
		and ["zl_qq", "zl_leicha", "zl_film", "zl_beef", "zl_mama", "zl_sunday", "zl_sergeant"].all(func(id: String) -> bool:
			return STORY.CAST.has(id) and art_tex(str(STORY.CAST[id].img)) != null))
	dev_check("米干老班長有自己的登場動畫，難度是兩顆星", ACTS.key_of("zl_sergeant") == "mess" and int(STORY.WARS[wid].get("stars", 1)) == 2)

	# ---- 開放順序
	prof.story = {done = {ningxia = 8, bangka = 8, airfield = 8, gongguan = 8, jingmei = 8, bitan = 8}, fails = {}}
	prof.extras = {}
	prof.skins = {}
	prof.title = ""
	for id in gifts:
		prof.cards.erase(id)
	war_pick = {}
	war_view = ""
	tale_hero = ""
	dev_check("第八章要第七章全破才開放", not war_open(wid) and war_now() == "taoyuan")
	prof.story.done["taoyuan"] = 8
	dev_check("第七章全破：第八章開放", war_open(wid) and war_now() == wid)
	render_special()
	await frames(2)
	await dev_click(o + Vector2(1035, 347))
	await frames(2)
	dev_check("進戰役直接停在第八章", screen == "story" and war_view == wid)

	# ---- 巡迴路線：八站加「準備中」一共九格，一次排六格
	var texts: Array = []
	for nd in start_layer.find_children("*", "Label", true, false):
		texts.append(str(nd.text))
	dev_check("首頁寫著「第 8 站」「桃園」「難度 ★★」，路線上看得到中壢夜市和桃園夜市",
		texts.any(func(x: String) -> bool: return x.contains("第 8 站") and x.contains("桃園") and x.contains("難度 ★★")) and texts.has("中壢夜市") and texts.has("桃園夜市"))
	await shot(dir + "/uitest_war8.png")
	await dev_click(o + Vector2(600, 150))
	dev_check("點中壢夜市、進第一關：上場的是劇情指定的豆花阿嬤", screen == "tale" and tale_hero == wid and tale_at == 0 and tale_me() == "tofu")
	await frames(2)
	await shot(dir + "/uitest_war8_tale.png")

	# ---- 八關的規則和獎勵
	await dev_story_at(wid, 0)
	P(0)["cplay"] = 0
	var c_first := card_cost(0, "egg")
	var c_free := card_cost(0, "pearl")
	P(0)["cplay"] = 1
	var c_next := card_cost(0, "egg")
	dev_check("第一關：對手是地瓜球小哥；每回合第一張牌少花 1 枚（不會變成負的），第二張恢復原價；每回合多抽一張牌", hero_name(1) == "地瓜球小哥" and srule("discount") == 1
		and c_first == int(DB.CARDS.egg.cost) - 1 and c_free == 0 and c_next == int(DB.CARDS.egg.cost) and rule("crowd"))
	G.over = "win"
	settle_game()
	show_start()
	await dev_story_at(wid, 1)
	var bun: Dictionary = mk_minion("zl_caibao", 0)
	P(0).board = [bun]
	P(0).hero.hp = 10
	await run_effect(DB.CARDS.zl_caibao.battlecry, 0, bun, null)
	dev_check("第二關：回合結束回復 2 點生命、雙方生命只有 20；客家菜包有【擋路】，登場讓英雄回復 2 點", srule("tea") == 2 and rule("rush") and int(P(0).hero.max_hp) == 20
		and DB.CARDS.zl_caibao.kw.has("taunt") and int(P(0).hero.hp) == 12)
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第二關過關拿到兩張客家菜包", owned("zl_caibao") == 2)
	await dev_story_at(wid, 2)
	var bench: Dictionary = mk_minion("egg", 0)
	dev_check("第三關：第 %d 回合起不能用攤販能力，手下上場生命 +2" % srule("quiet"), srule("quiet") == int(stages[2].sr.quiet) and rule("sturdy")
		and int(bench.hp) == int(DB.CARDS.egg.hp) + 2 and str(stages[2].rule[1]).contains("第 %d 回合" % srule("quiet")))
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第三關過關拿到造型，直接換上：夜市野貓變成眷村牆頭的貓", prof.extras.has("skin:zl_wallcat") and my_skins() == {cat = "zl_wallcat"} and card_img("cat") == "zl_wallcat")
	await dev_story_at(wid, 3)
	var hurt: Dictionary = mk_minion("mochi", 0)
	var fine: Dictionary = mk_minion("egg", 0)
	var other: Dictionary = mk_minion("mochi", 1)
	hurt.hp -= 3
	other.hp -= 3
	P(0).board = [hurt, fine]
	P(1).board = [other]
	var fed: bool = story_refill(0)
	var fed_ok: bool = fed and int(hurt.hp) == int(hurt.max_hp) - 2 and int(fine.hp) == int(fine.max_hp) and int(other.hp) == int(other.max_hp) - 3
	var again: bool = story_refill(0) and story_refill(0)
	var full_ok: bool = int(hurt.hp) == int(hurt.max_hp) and not story_refill(0)
	dev_check("第四關：回合開始時自己受傷的手下各回復 1 點（對手的不會），回滿就不再加；雙方生命 40", srule("refill") == 1 and rule("feast")
		and int(P(0).hero.max_hp) == 40 and fed_ok and again and full_ok)
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第四關過關拿到兩張加湯牛肉麵", owned("zl_beefnoodle") == 2)
	await dev_story_at(wid, 4)
	var bowl: Dictionary = mk_minion("zl_beefnoodle", 0)
	P(0).board = [bowl]
	P(0).hero.hp = 10
	await run_effect(DB.CARDS.zl_beefnoodle.end_turn, 0, bowl, null)
	var bowl_ok: bool = int(P(0).hero.hp) == 12
	P(1).board = []
	P(1).hero.hp = int(P(1).hero.max_hp) / 2
	G["raged"] = false
	await story_foe_turn()
	dev_check("第五關：每回合多一個紅包；眷村媽媽生命剩一半時叫套圈圈老闆和滷蛋衛兵來幫忙（只叫一次）；加湯牛肉麵打烊時英雄回復 2 點", rule("redpack") and bowl_ok and bool(G.get("raged", false))
		and P(1).board.filter(func(m: Dictionary) -> bool: return str(m.id) == "ring").size() == 1
		and P(1).board.filter(func(m: Dictionary) -> bool: return str(m.id) == "egg").size() == 1)
	G.over = "win"
	settle_game()
	show_start()
	await dev_story_at(wid, 5)
	dev_check("第六關：第 %d 回合結束前沒打贏就輸，開場 3 枚銅板" % srule("deadline"), srule("deadline") == int(stages[5].sr.deadline) and rule("rich")
		and str(stages[5].rule[1]).contains("第 %d 回合" % srule("deadline")))
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第六關過關拿到卡背「眷村紅門」", prof.extras.has("back:%d" % (META.WAR_N + 7)) and str(META.look_extra("back", META.WAR_N + 7).name) == "眷村紅門")
	war_hero = "ice"
	await dev_story_at(wid, 6)
	P(0)["cplay"] = 0
	dev_check("第七關：挑的攤販跟對手一樣就換人；回合結束攤販受到 1 點傷害，每回合第一張牌少花 1 枚", P(0).hero_id == "ice" and P(1).hero_id == "tofu"
		and srule("heat") == 1 and srule("discount") == 1 and card_cost(0, "egg") == int(DB.CARDS.egg.cost) - 1)
	G.over = "win"
	settle_game()
	show_start()
	await dev_story_at(wid, 7)
	var pal: Dictionary = mk_minion("egg", 0)
	var boss_card: Dictionary = mk_minion("zl_sergeant", 0)
	P(1).board = []
	P(0).board = [pal, boss_card]
	P(0).hero.hp = 10
	var pal_hp := int(pal.hp)
	var boss_hp := int(boss_card.hp)
	await run_effect(DB.CARDS.zl_sergeant.battlecry, 0, boss_card, null)
	dev_check("頭目是米干老班長：手下每回合回復 %d 點，生命剩一半會叫麻糬力士和滷蛋衛兵" % srule("refill"), hero_name(1) == "米干老班長" and srule("refill") == int(stages[7].sr.refill)
		and G.sr.rage == ["mochi", "egg"])
	dev_check("米干老班長登場：其他手下生命 +2（自己不加），英雄回復 4 點", int(pal.hp) == pal_hp + 2 and int(pal.max_hp) == pal_hp + 2 and int(boss_card.hp) == boss_hp and int(P(0).hero.hp) == 14)
	render()
	start_layer.visible = false
	await frames(3)
	await shot(dir + "/uitest_war8_boss.png")
	G.over = "win"
	settle_game()
	show_start()
	dev_check("全破：拿到米干老班長和稱號「中壢明星攤」", tale_done(wid) == 8 and owned("zl_sergeant") == 1 and title_have(META.title("war_zhongli")))
	render_story()
	await frames(2)
	await shot(dir + "/uitest_war8_done.png")
	var bag: Dictionary = JSON.parse_string(JSON.stringify(prof))
	bag.story.done[wid] = 99
	prof.story.done = {}
	prof.skins = {}
	load_extras(bag)
	dev_check("讀存檔：第八章的進度和造型都留著", int(prof.story.done.get(wid, 0)) == 8 and prof.skins == {cat = "zl_wallcat"})
	war_pick = {}
	war_view = ""
	prof = keep
	meta_on = keep_meta
	my_hero = keep_hero
	save_profile()
	show_start()


## 明星夜市戰役第九章（新竹城隍廟篇）：資料、開放順序、九站的巡迴路線、「九降風」和「風乾」兩條新規則、限定獎勵。
func dev_uitest_war9() -> void:
	var o: Vector2 = stage.global_position
	var dir := OS.get_user_data_dir()
	var keep: Dictionary = prof.duplicate(true)
	var keep_hero := my_hero
	var keep_meta := meta_on
	meta_on = true
	prof.login = {day = META.today(), n = 1}   # 不要跳出每日簽到
	prof.tutor = true
	for n in fx.get_children():
		n.queue_free()
	show_start()
	var wid := "hsinchu"
	var wars: Array = STORY.WARS.keys().map(func(k) -> String: return str(k))
	var stages: Array = STORY.stages(wid)
	var fixed: Array = []
	var bad: Array = dev_war_bad(wid, fixed)
	fixed.sort()
	var all_heroes: Array = DB.HEROES.keys().map(func(h) -> String: return str(h))
	all_heroes.sort()
	if not bad.is_empty():
		print("戰役資料有問題：", bad)
	dev_check("新竹城隍廟篇八關：卡片、規則、角色、牌組、獎勵都對，字也放得下", stages.size() == 8 and bad.is_empty())
	dev_check("新竹篇前六關六位攤販各上場一次，最後兩關自己挑", fixed == all_heroes and str(stages[6].hero) == "" and str(stages[7].hero) == "")
	var gifts: Array = ["hc_gongwan", "hc_persimmon", "hc_mifen"]
	dev_check("新竹篇的限定卡不在卡池裡，圖鑑和編牌組看得到", gifts.all(func(id: String) -> bool:
		return not DB.pool().has(id) and not DB.pack_pool("base").has(id) and DB.pool("neutral", "", true).has(id) and art_tex(id) != null))
	dev_check("新竹篇造型、卡背、領域和七位角色的圖都在", art_tex(str(META.SKINS.hc_marble.img)) != null and art_tex(str(META.WAR_BACKS[8].img)) != null and art_tex("fd_glass") != null
		and ["hc_vendor", "hc_meatball", "hc_runbing", "hc_dryer", "hc_engineer", "hc_glass", "hc_mifen"].all(func(id: String) -> bool:
			return STORY.CAST.has(id) and art_tex(str(STORY.CAST[id].img)) != null))
	dev_check("米粉當家有自己的登場動畫，難度是兩顆星", ACTS.key_of("hc_mifen") == "gale" and int(STORY.WARS[wid].get("stars", 1)) == 2)

	# ---- 開放順序
	prof.story = {done = {ningxia = 8, bangka = 8, airfield = 8, gongguan = 8, jingmei = 8, bitan = 8, taoyuan = 8}, fails = {}}
	prof.extras = {}
	prof.skins = {}
	prof.title = ""
	for id in gifts:
		prof.cards.erase(id)
	war_pick = {}
	war_view = ""
	tale_hero = ""
	dev_check("第九章要第八章全破才開放", not war_open(wid) and war_now() == "zhongli")
	prof.story.done["zhongli"] = 8
	dev_check("第八章全破：第九章開放", war_open(wid) and war_now() == wid)
	render_special()
	await frames(2)
	await dev_click(o + Vector2(1035, 347))
	await frames(2)
	dev_check("進戰役直接停在第九章", screen == "story" and war_view == wid)

	# ---- 巡迴路線：九站加「準備中」一共十格，一次排六格
	var texts: Array = []
	for nd in start_layer.find_children("*", "Label", true, false):
		texts.append(str(nd.text))
	dev_check("首頁寫著「第 9 站」「新竹」「難度 ★★」，路線上看得到新竹城隍廟和中壢夜市",
		texts.any(func(x: String) -> bool: return x.contains("第 9 站") and x.contains("新竹") and x.contains("難度 ★★")) and texts.has("新竹城隍廟") and texts.has("中壢夜市"))
	await shot(dir + "/uitest_war9.png")
	await dev_click(o + Vector2(600, 150))
	dev_check("進第一關：上場的是劇情指定的剉冰小妹", screen == "tale" and tale_hero == wid and tale_at == 0 and tale_me() == "ice")
	await frames(2)
	await shot(dir + "/uitest_war9_tale.png")

	# ---- 八關的規則和獎勵
	await dev_story_at(wid, 0)
	var a1: Dictionary = mk_minion("egg", 0)
	var a2: Dictionary = mk_minion("mochi", 0)
	var b1: Dictionary = mk_minion("mochi", 1)
	var b2: Dictionary = mk_minion("egg", 1)
	P(0).board = [a1, a2]
	P(1).board = [b1, b2]
	P(0).hand = []
	P(1).hand = []
	await story_wind()
	var wind_ok: bool = P(0).board.size() == 1 and str(P(0).board[0].id) == "egg" and P(0).hand.size() == 1 and str(P(0).hand[0].id) == "mochi" \
		and P(1).board.size() == 1 and str(P(1).board[0].id) == "mochi" and P(1).hand.size() == 1 and str(P(1).hand[0].id) == "egg"
	P(0).board = []
	P(1).board = []
	await story_wind()
	dev_check("第一關：對手是風車小販；九降風每 %d 個回合一次，雙方最右邊的手下被吹回手牌（場上沒人就沒事）；開場 3 枚銅板" % srule("wind"), hero_name(1) == "風車小販"
		and srule("wind") == int(stages[0].sr.wind) and wind_ok and rule("rich") and str(stages[0].rule[1]).contains("每%s個回合" % ["零", "一", "兩", "三", "四", "五"][srule("wind")]))
	G.over = "win"
	settle_game()
	show_start()
	await dev_story_at(wid, 1)
	var ball: Dictionary = mk_minion("hc_gongwan", 0)
	var dummy: Dictionary = mk_minion("mochi", 1)
	P(0).board = [ball]
	P(1).board = [dummy]
	var dummy_hp := int(dummy.hp)
	await run_effect(DB.CARDS.hc_gongwan.battlecry, 0, ball, dummy)
	dev_check("第二關：手下上場生命 +2，回合開始多 1 枚銅板，對手不會白拿手下；摔貢丸登場造成 1 點傷害", rule("sturdy") and srule("bargain") == 1
		and not G.sr.has("wave") and not stages[1].has("foe_board") and int(ball.hp) == int(DB.CARDS.hc_gongwan.hp) + 2 and int(dummy.hp) == dummy_hp - 1)
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第二關過關拿到兩張摔貢丸", owned("hc_gongwan") == 2)
	await dev_story_at(wid, 2)
	dev_check("第三關：每回合從別家攤販的牌裡多拿 %d 張，回合結束攤販回復 %d 點生命" % [srule("guest"), srule("tea")], srule("guest") == 1 and srule("tea") == 2
		and str(stages[2].rule[1]).contains("回復 %d 點生命" % srule("tea")))
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第三關過關拿到造型，直接換上：彈珠汽水槍手換成玻璃彈珠", prof.extras.has("skin:hc_marble") and my_skins() == {ramune = "hc_marble"} and card_img("ramune") == "hc_marble")
	await dev_story_at(wid, 3)
	var d1: Dictionary = mk_minion("egg", 0)
	var d2: Dictionary = mk_minion("mochi", 1)
	P(0).board = [d1]
	P(1).board = [d2]
	var d1_atk := int(d1.atk)
	var d1_hp := int(d1.hp)
	var d2_atk := int(d2.atk)
	var dried: bool = story_dry(0)
	P(0).board = []
	dev_check("第四關：回合開始時自己的手下攻擊力各 +1（生命不變、對手的不加，沒手下就沒事）；手下上場生命 +2", srule("dry") == 1 and rule("sturdy") and dried
		and int(d1.atk) == d1_atk + 1 and int(d1.hp) == d1_hp and int(d2.atk) == d2_atk and not story_dry(0) and d1_hp == int(DB.CARDS.egg.hp) + 2)
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第四關過關拿到兩張風乾柿餅", owned("hc_persimmon") == 2)
	await dev_story_at(wid, 4)
	var cake: Dictionary = mk_minion("hc_persimmon", 0)
	P(0).board = [cake]
	var cake_atk := int(cake.atk)
	await run_effect(DB.CARDS.hc_persimmon.end_turn, 0, cake, null)
	dev_check("第五關：每回合多抽一張牌，攤販能力不用銅板；風乾柿餅打烊時自己攻擊力 +1", rule("crowd") and srule("free_power") > 0 and int(cake.atk) == cake_atk + 1)
	G.over = "win"
	settle_game()
	show_start()
	await dev_story_at(wid, 5)
	var lidded: Dictionary = mk_minion("cat", 0)
	dev_check("第六關：開場就有領域「玻璃工坊」（手下上場有鍋蓋），雙方生命 40", str(G.field.id) == "fd_glass" and fld("lid") > 0 and rule("feast")
		and int(P(0).hero.max_hp) == 40 and bool(lidded.shield))
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第六關過關拿到卡背「新竹風車」", prof.extras.has("back:%d" % (META.WAR_N + 8)) and str(META.look_extra("back", META.WAR_N + 8).name) == "新竹風車")
	war_hero = "chicken"
	await dev_story_at(wid, 6)
	dev_check("第七關：挑的攤販跟對手一樣就換人；九降風每 %d 個回合一次，每回合多一個紅包" % srule("wind"), P(0).hero_id == "chicken" and P(1).hero_id == "boba"
		and srule("wind") == int(stages[6].sr.wind) and rule("redpack") and str(stages[6].rule[1]).contains("每%s個回合" % ["零", "一", "兩", "三", "四", "五"][srule("wind")]))
	G.over = "win"
	settle_game()
	show_start()
	await dev_story_at(wid, 7)
	var boss_card: Dictionary = mk_minion("hc_mifen", 0)
	var foe_a: Dictionary = mk_minion("mochi", 1)
	P(0).board = [boss_card]
	P(1).board = [foe_a]
	P(0).hand = []
	P(1).hand = []
	var deck_n: int = P(0).deck.size()
	await run_effect(DB.CARDS.hc_mifen.battlecry, 0, boss_card, null)
	dev_check("頭目是米粉當家：九降風每 %d 個回合一次，加上風乾" % srule("wind"), hero_name(1) == "米粉當家" and srule("wind") == int(stages[7].sr.wind) and srule("dry") == int(stages[7].sr.dry))
	dev_check("米粉當家登場：把一個敵方手下吹回對手的手牌，自己抽一張牌", P(1).board.is_empty() and P(1).hand.size() == 1 and str(P(1).hand[0].id) == "mochi"
		and P(0).hand.size() == mini(1, deck_n) and P(0).board.size() == 1)
	render()
	start_layer.visible = false
	await frames(3)
	await shot(dir + "/uitest_war9_boss.png")
	G.over = "win"
	settle_game()
	show_start()
	dev_check("全破：拿到米粉當家和稱號「新竹明星攤」", tale_done(wid) == 8 and owned("hc_mifen") == 1 and title_have(META.title("war_hsinchu")))
	render_story()
	await frames(2)
	await shot(dir + "/uitest_war9_done.png")
	var bag: Dictionary = JSON.parse_string(JSON.stringify(prof))
	bag.story.done[wid] = 99
	prof.story.done = {}
	prof.skins = {}
	load_extras(bag)
	dev_check("讀存檔：第九章的進度和造型都留著", int(prof.story.done.get(wid, 0)) == 8 and prof.skins == {ramune = "hc_marble"})
	war_pick = {}
	war_view = ""
	prof = keep
	meta_on = keep_meta
	my_hero = keep_hero
	save_profile()
	show_start()


## 巡迴路線：站比六格多的時候，路線跟著正在看的章節移動，可以按「前面的站／後面的站」換看排不下的章節。
## 用最後一章來量，數字都從章節數算出來，之後加章節不用改這裡。
func dev_uitest_war_route() -> void:
	var o: Vector2 = stage.global_position
	var dir := OS.get_user_data_dir()
	var keep: Dictionary = prof.duplicate(true)
	var keep_meta := meta_on
	meta_on = true
	prof.login = {day = META.today(), n = 1}   # 不要跳出每日簽到
	prof.tutor = true
	for nd in fx.get_children():
		nd.queue_free()
	show_start()
	var wars: Array = STORY.WARS.keys().map(func(k) -> String: return str(k))
	var n := wars.size()
	var last: String = wars[n - 1]
	var done := {}
	for k in n - 1:
		done[wars[k]] = 8
	prof.story = {done = done, fails = {}}
	war_pick = {}
	war_view = ""
	tale_hero = ""
	render_special()
	await frames(2)
	await dev_click(o + Vector2(1035, 347))
	await frames(2)
	var from_last := war_route_from()
	var texts: Array = []
	for nd in start_layer.find_children("*", "Label", true, false):
		texts.append(str(nd.text))
	var btns: Array = []
	for nd in start_layer.find_children("*", "Button", true, false):
		btns.append(str(nd.text))
	dev_check("巡迴路線：看最後一站（%s）時從第 %d 站排起，看得到它和「下一站準備中」，看不到第一站" % [str(STORY.WARS[last].place), from_last + 1],
		screen == "story" and war_view == last and n + 1 > WAR_SLOTS and from_last == n + 1 - WAR_SLOTS
		and texts.has(str(STORY.WARS[last].place)) and texts.has("下一站準備中") and not texts.has(str(STORY.WARS[wars[0]].place)))
	dev_check("前面有排不下的站：有「前面的站」按鈕，沒有「後面的站」按鈕", btns.has("‹ 前面的站") and not btns.has("後面的站 ›"))
	await shot(dir + "/uitest_war_route.png")
	await dev_click(o + Vector2(314, 465))
	await frames(2)
	var from_prev := war_route_from()
	btns = []
	for nd in start_layer.find_children("*", "Button", true, false):
		btns.append(str(nd.text))
	dev_check("按「前面的站」：換看前一格的那一站，路線往前移，出現「後面的站」按鈕", war_view == wars[from_last - 1] and from_prev < from_last and btns.has("後面的站 ›")
		and btns.has("‹ 前面的站") == (from_prev > 0))
	await shot(dir + "/uitest_war_route2.png")
	var want: String = wars[mini(n - 1, from_prev + WAR_SLOTS)]
	await dev_click(o + Vector2(426, 465))
	await frames(2)
	dev_check("按「後面的站」：換看排不下的第一站（%s）" % str(STORY.WARS[want].place), war_view == want and war_route_from() > from_prev)
	_war_view(last)
	await frames(2)
	dev_check("點回最後一站，路線回到原來的位置", war_view == last and war_route_from() == from_last)
	war_pick = {}
	war_view = ""
	prof = keep
	meta_on = keep_meta
	save_profile()
	show_start()


## 明星夜市戰役第十章（苗栗英才夜市篇）：資料、開放順序、「起霧」和「存進甕裡」兩條新規則、限定獎勵。
func dev_uitest_war10() -> void:
	var o: Vector2 = stage.global_position
	var dir := OS.get_user_data_dir()
	var keep: Dictionary = prof.duplicate(true)
	var keep_hero := my_hero
	var keep_meta := meta_on
	meta_on = true
	prof.login = {day = META.today(), n = 1}   # 不要跳出每日簽到
	prof.tutor = true
	for n in fx.get_children():
		n.queue_free()
	show_start()
	var wid := "miaoli"
	var stages: Array = STORY.stages(wid)
	var fixed: Array = []
	var bad: Array = dev_war_bad(wid, fixed)
	fixed.sort()
	var all_heroes: Array = DB.HEROES.keys().map(func(h) -> String: return str(h))
	all_heroes.sort()
	if not bad.is_empty():
		print("戰役資料有問題：", bad)
	dev_check("苗栗英才夜市篇八關：卡片、規則、角色、牌組、獎勵都對，字也放得下", stages.size() == 8 and bad.is_empty())
	dev_check("苗栗篇前六關六位攤販各上場一次，最後兩關自己挑", fixed == all_heroes and str(stages[6].hero) == "" and str(stages[7].hero) == "")
	var gifts: Array = ["ml_berry", "ml_woodlion", "ml_granny"]
	dev_check("苗栗篇的限定卡不在卡池裡，圖鑑和編牌組看得到", gifts.all(func(id: String) -> bool:
		return not DB.pool().has(id) and not DB.pack_pool("base").has(id) and DB.pool("neutral", "", true).has(id) and art_tex(id) != null))
	dev_check("苗栗篇造型、卡背和七位角色的圖都在", art_tex(str(META.SKINS.ml_firedragon.img)) != null and art_tex(str(META.WAR_BACKS[9].img)) != null
		and ["ml_station", "ml_picker", "ml_bomber", "ml_carver", "ml_milk", "ml_bantiao", "ml_granny"].all(func(id: String) -> bool:
			return STORY.CAST.has(id) and art_tex(str(STORY.CAST[id].img)) != null))
	dev_check("守甕阿婆有自己的登場動畫，難度是兩顆星", ACTS.key_of("ml_granny") == "jars" and int(STORY.WARS[wid].get("stars", 1)) == 2)

	# ---- 開放順序
	prof.story = {done = {ningxia = 8, bangka = 8, airfield = 8, gongguan = 8, jingmei = 8, bitan = 8, taoyuan = 8, zhongli = 8}, fails = {}}
	prof.extras = {}
	prof.skins = {}
	prof.title = ""
	for id in gifts:
		prof.cards.erase(id)
	war_pick = {}
	war_view = ""
	tale_hero = ""
	dev_check("第十章要第九章全破才開放", not war_open(wid) and war_now() == "hsinchu")
	prof.story.done["hsinchu"] = 8
	dev_check("第九章全破：第十章開放", war_open(wid) and war_now() == wid)
	render_special()
	await frames(2)
	await dev_click(o + Vector2(1035, 347))
	await frames(2)
	dev_check("進戰役直接停在第十章", screen == "story" and war_view == wid)
	var texts: Array = []
	for nd in start_layer.find_children("*", "Label", true, false):
		texts.append(str(nd.text))
	dev_check("首頁寫著「第 10 站」「苗栗」「難度 ★★」，路線上看得到英才夜市和新竹城隍廟",
		texts.any(func(x: String) -> bool: return x.contains("第 10 站") and x.contains("苗栗") and x.contains("難度 ★★")) and texts.has("英才夜市") and texts.has("新竹城隍廟"))
	await shot(dir + "/uitest_war10.png")
	await dev_click(o + Vector2(600, 150))
	dev_check("進第一關：上場的是劇情指定的豆花阿嬤", screen == "tale" and tale_hero == wid and tale_at == 0 and tale_me() == "tofu")
	await frames(2)
	await shot(dir + "/uitest_war10_tale.png")

	# ---- 八關的規則和獎勵
	await dev_story_at(wid, 0)
	var mine: Dictionary = mk_minion("egg", 0)
	var theirs: Dictionary = mk_minion("egg", 1)
	P(0).board = [mine]
	P(1).board = [theirs]
	dev_check("第一關：對手是老站長；起霧，手下上場時都有【躲攤下】（敵人指定不到），每回合多抽一張牌", hero_name(1) == "老站長" and srule("fog") == 1
		and bool(mine.stealth) and bool(theirs.stealth) and hidden(theirs) and rule("crowd"))
	render()
	start_layer.visible = false
	await frames(3)
	await shot(dir + "/uitest_war10_fog.png")
	G.over = "win"
	settle_game()
	show_start()
	await dev_story_at(wid, 1)
	P(0)["cplay"] = 0
	var cheap := card_cost(0, "mochi")
	P(0)["cplay"] = 1
	var berry: Dictionary = mk_minion("ml_berry", 0)
	dev_check("第二關：每回合第一張牌少花 1 枚，手下上場生命 +2（這關沒有霧）；大湖草莓有【躲攤下】", srule("discount") == 1 and cheap == int(DB.CARDS.mochi.cost) - 1
		and card_cost(0, "mochi") == int(DB.CARDS.mochi.cost) and rule("sturdy") and srule("fog") == 0 and not bool(mk_minion("egg", 0).stealth)
		and bool(berry.stealth) and int(berry.hp) == int(DB.CARDS.ml_berry.hp) + 2)
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第二關過關拿到兩張大湖草莓", owned("ml_berry") == 2)
	await dev_story_at(wid, 2)
	var say: Array = G.sr.get("splash_say", [])
	dev_check("第三關：每 %d 個回合場上所有手下受到 1 點傷害（畫面上寫的是炸龍），手下上場攻擊力 +1" % srule("splash"), srule("splash") == int(stages[2].sr.splash) and rule("spicy")
		and say.size() == 2 and str(say[1]) == "炸龍！" and str(stages[2].rule[1]).contains("每%s個回合" % ["零", "一", "兩", "三", "四", "五"][srule("splash")]))
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第三關過關拿到造型，直接換上：舞龍舞獅換成苗栗炸龍", prof.extras.has("skin:ml_firedragon") and my_skins() == {dragon = "ml_firedragon"} and card_img("dragon") == "ml_firedragon")
	await dev_story_at(wid, 3)
	var lion: Dictionary = mk_minion("ml_woodlion", 0)
	var hurt: Dictionary = mk_minion("mochi", 0)
	hurt.hp = int(hurt.max_hp) - 2
	P(0).board = [hurt]
	var mended: bool = story_refill(0)
	dev_check("第四關：回合開始時受傷的手下回復 %d 點，雙方生命只有 20；木雕小獅有【擋路】和【鍋蓋】" % srule("refill"), srule("refill") == 1 and rule("rush")
		and int(P(0).hero.max_hp) == 20 and mended and int(hurt.hp) == int(hurt.max_hp) - 1 and bool(lion.taunt) and bool(lion.shield))
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第四關過關拿到兩張木雕小獅", owned("ml_woodlion") == 2)
	await dev_story_at(wid, 4)
	dev_check("第五關：回合開始多 1 枚銅板，回合結束攤販回復 %d 點生命" % srule("tea"), srule("bargain") == 1 and int(P(0).coins) == mini(MAX_COINS, int(P(0).max_coins) + 1)
		and srule("tea") == 2 and str(stages[4].rule[1]).contains("回復 %d 點生命" % srule("tea")))
	G.over = "win"
	settle_game()
	show_start()
	await dev_story_at(wid, 5)
	var cap := srule("jar")
	P(0).coins = 5
	var saved_many := story_jar_save(0)
	var kept_many := int(P(0).get("jar", 0))
	P(0).coins = 1
	var saved_one := story_jar_save(0)
	var opened := story_jar_open(0)
	var opened_again := story_jar_open(0)
	P(0).coins = 0
	var saved_none := story_jar_save(0)
	dev_check("第六關：回合結束時沒花完的銅板最多留 %d 枚到下個回合（剩 5 枚留 %d 枚、剩 1 枚留 1 枚、沒剩就沒有，拿出來以後甕就空了）；開場 3 枚銅板" % [cap, cap],
		cap == int(stages[5].sr.jar) and saved_many == cap and kept_many == cap and saved_one == 1 and opened == 1 and opened_again == 0 and saved_none == 0
		and rule("rich") and str(stages[5].rule[1]).contains("最多 %d 枚" % cap))
	G.over = "win"
	settle_game()
	show_start()
	dev_check("第六關過關拿到卡背「苗栗桐花」", prof.extras.has("back:%d" % (META.WAR_N + 9)) and str(META.look_extra("back", META.WAR_N + 9).name) == "苗栗桐花")
	war_hero = "chicken"
	await dev_story_at(wid, 6)
	dev_check("第七關：挑的攤販跟對手一樣就換人；起霧，回合結束自己受到 1 點傷害", P(0).hero_id == "chicken" and P(1).hero_id == "wok" and srule("fog") == 1 and srule("heat") == 1
		and bool(mk_minion("egg", 1).stealth))
	G.over = "win"
	settle_game()
	show_start()
	await dev_story_at(wid, 7)
	var granny: Dictionary = mk_minion("ml_granny", 0)
	var old: Dictionary = mk_minion("egg", 0)
	old.born = int(G.turn) - 1
	var fresh: Dictionary = mk_minion("egg", 0)
	var foe_old: Dictionary = mk_minion("egg", 1)
	foe_old.born = int(G.turn) - 1
	P(0).board = [old, fresh, granny]
	P(1).board = [foe_old]
	var old_atk := int(old.atk)
	var old_hp := int(old.hp)
	var fresh_atk := int(fresh.atk)
	var granny_atk := int(granny.atk)
	var foe_atk := int(foe_old.atk)
	await run_effect(DB.CARDS.ml_granny.battlecry, 0, granny, null)
	dev_check("頭目是守甕阿婆：存進甕裡加上起霧", hero_name(1) == "守甕阿婆" and srule("jar") == int(stages[7].sr.jar) and srule("fog") == 1)
	dev_check("守甕阿婆登場：之前的回合就在場上的友方手下 +2/+2，這回合才上場的、她自己和對手的都不加", int(old.atk) == old_atk + 2 and int(old.hp) == old_hp + 2
		and int(fresh.atk) == fresh_atk and int(granny.atk) == granny_atk and int(foe_old.atk) == foe_atk)
	render()
	start_layer.visible = false
	await frames(3)
	await shot(dir + "/uitest_war10_boss.png")
	G.over = "win"
	settle_game()
	show_start()
	dev_check("全破：拿到守甕阿婆和稱號「苗栗明星攤」", tale_done(wid) == 8 and owned("ml_granny") == 1 and title_have(META.title("war_miaoli")))
	render_story()
	await frames(2)
	await shot(dir + "/uitest_war10_done.png")
	var bag: Dictionary = JSON.parse_string(JSON.stringify(prof))
	bag.story.done[wid] = 99
	prof.story.done = {}
	prof.skins = {}
	load_extras(bag)
	dev_check("讀存檔：第十章的進度和造型都留著", int(prof.story.done.get(wid, 0)) == 8 and prof.skins == {dragon = "ml_firedragon"})
	war_pick = {}
	war_view = ""
	prof = keep
	meta_on = keep_meta
	my_hero = keep_hero
	save_profile()
	show_start()


func dev_story_at(hid: String, i: int) -> void:
	show_start()
	tale_hero = hid
	tale_at = i
	tale_fight()
	await begin_play()
	var n := 0
	while (busy or G.active != 0) and G.over == "" and n < 900:
		n += 1
		await get_tree().process_frame


## 2026-12-23 這一批修正（--uitest --only=fix）：對手的暗招不外洩、變身後的加持、白扣銅板的動作、
## 任務算錯人、重複變身、踢館的領域、對手回合的三選一、連線回合計時、電腦怎麼看暗招。
func dev_uitest_fix() -> void:
	DB.load_custom()
	var keep_speed := speed
	speed = 0.0
	var cards := DB.CARDS
	var me := dev_alley_game()
	var foe := P(1)
	# ---- 對手的暗招
	dev_check("對手蓋著的暗招看不到是哪一張，自己的看得到", not secret_known(1, "c_al_peel") and secret_known(0, "c_al_peel"))
	# ---- 變身後：便宜的加持照樣有效
	me["boons"] = {gf_cheap = 1}
	me["form"] = "c_th_thief"
	dev_check("變身後「便宜撈」照樣讓能力少 1 枚銅板", int(power_of(0).cost) == int(cards.c_th_thief.power_cost) - 1)
	me["boons"] = {}
	dev_check("沒有加持：變身後的能力是原價", int(power_of(0).cost) == int(cards.c_th_thief.power_cost))
	# ---- 沒作用的動作不白扣銅板
	me["secrets"] = []
	for id in ["c_al_peel", "c_al_slap", "c_al_tip", "c_al_stray", "c_al_recipe", "c_al_check"]:
		me.secrets.append({uid = next_uid(), id = id})
	me.power_used = false
	dev_check("暗招蓋滿了：順手牽羊不能用", power_full(power_of(0), me) and ai_power(0) == null
		and not legal_actions(0).any(func(a: Dictionary) -> bool: return a.k == "power"))
	me.hand = [{uid = next_uid(), id = "c_th_deal"}, {uid = next_uid(), id = "c_th_backup"}]
	dev_check("暗招蓋滿了：黑市交易打不出去，備案還能打（還會抽牌）", why_unplayable(0, me.hand[0].uid) != "" and why_unplayable(0, me.hand[1].uid) == "")
	me.secrets.pop_back()
	dev_check("還有空位：順手牽羊和黑市交易都能用", not power_full(power_of(0), me) and why_unplayable(0, me.hand[0].uid) == "")
	me["form"] = "c_hero_liao"
	me.hand = []
	for i in MAX_HAND:
		me.hand.append({uid = next_uid(), id = "cat"})
	dev_check("手牌滿了：神出鬼沒不能用", power_full(power_of(0), me))
	me.hand.pop_back()
	dev_check("手牌有空位：神出鬼沒能用", not power_full(power_of(0), me))
	# ---- 重複變身
	me.hand = [{uid = next_uid(), id = "c_hero_liao"}, {uid = next_uid(), id = DB.upgrade("c_hero_liao", "cost")}]
	dev_check("已經是廖添丁：原版和升級版都不能再打", why_unplayable(0, me.hand[0].uid) != "" and why_unplayable(0, me.hand[1].uid) != "")
	foe["form"] = "c_hero_liao"
	foe.hand = [{uid = next_uid(), id = "c_hero_liao"}]
	dev_check("電腦已經變身了，不會再打同一張角色卡", ai_pick_card(1) == null)
	foe["form"] = ""
	# ---- 任務算在對的人身上
	me = dev_alley_game()
	foe = P(1)
	me["quest"] = {id = "c_al_q_ice", n = 0}
	foe["quest"] = {id = "c_al_q_ice", n = 0}
	var mine = summon(0, "cat")
	var theirs = summon(1, "cat")
	freeze(mine, 0)
	dev_check("凍結自己的手下：兩邊的凍結任務都不算", int(me.quest.n) == 0 and int(foe.quest.n) == 0)
	freeze(theirs, 0)
	dev_check("凍結敵人：算我的", int(me.quest.n) == 1 and int(foe.quest.n) == 0)
	freeze(theirs, 0)
	dev_check("已經凍住的再凍一次不算", int(me.quest.n) == 1)
	me["quest"] = {id = "c_al_q_tofu", n = 0}
	foe["quest"] = {id = "c_al_q_tofu", n = 0}
	theirs.hp = 1
	theirs.max_hp = 5
	heal(theirs, 3, 0)
	dev_check("補敵人的血：兩邊的回血任務都不算", int(me.quest.n) == 0 and int(foe.quest.n) == 0)
	me.hero.hp = 10
	heal(me.hero, 3, 0)
	dev_check("補自己的血：算我的", int(me.quest.n) == 3)
	# ---- 踢館關卡擺好的領域被蓋掉，不會跑進電腦的牌庫
	new_game("chicken", "boba", [], [], 0, 0, 1, {field = "fd_crowd"})
	mull_layer.visible = false
	G.phase = "play"
	G.active = 0
	var deck1: int = P(1).deck.size()
	set_field(0, "fd_blackout")
	dev_check("關卡擺好的領域被蓋掉：對手的牌庫沒有多一張", P(1).deck.size() == deck1 and str(G.field.id) == "fd_blackout")
	var deck0: int = P(0).deck.size()
	set_field(1, "fd_crowd")
	dev_check("自己打出的領域被蓋掉：照常洗回自己的牌庫", P(0).deck.size() == deck0 + 1)
	# ---- 對手回合跳出來的三選一：自己挑
	me = dev_alley_game()
	foe = P(1)
	G.active = 1
	bot_turn = true
	dev_check("對手的回合：我的三選一等我自己挑，電腦的自己挑", pick_by_hand(0) and not pick_by_hand(1))
	auto_me = true
	dev_check("開發用的自動對打：不停下來等", not pick_by_hand(0))
	auto_me = false
	speed = keep_speed
	me.hand = []
	do_pick.call(0, "secret")   # 不等它：它會停在三選一那裡等人挑
	await frames(3)
	var showing: bool = G.has("offer") and int(G.offer.pi) == 0 and pick_layer.visible
	choose_pick(1)
	await frames(3)
	dev_check("對手回合的三選一：跳出畫面，挑了就拿到", showing and me.hand.size() == 1 and cards[me.hand[0].id].type == "secret" and not G.has("offer"))
	bot_turn = false
	speed = 0.0
	# ---- 連線回合計時（假裝自己是房主）
	me = dev_alley_game()
	foe = P(1)
	net_mode = "host"
	peer_id = "test"
	G.active = 0
	clock_left = NET_TURN_SEC
	clock_acted = false
	clock_idle = [0, 0]
	render()
	dev_check("連線：回合那一行有倒數", turn_lbl.text.contains("剩 60 秒"))
	clock_tick(50.0)
	dev_check("連線：最後 15 秒還沒結束回合", int(G.active) == 0 and turn_lbl.text.contains("剩 10 秒"))
	clock_tick(11.0)
	await frames(4)
	dev_check("連線：時間到自動結束回合，記一次掛機", int(G.active) == 1 and int(clock_idle[0]) == 1 and clock_left > NET_TURN_SEC - 2.0)
	clock_acted = true
	clock_tick(61.0)
	await frames(4)
	dev_check("連線：有動作的回合時間到，不算掛機", int(G.active) == 0 and int(clock_idle[1]) == 0)
	clock_idle = [0, 2]
	G.active = 1
	clock_acted = false
	clock_left = 0.5
	clock_tick(1.0)
	await frames(2)
	dev_check("連線：對手連續三回合沒動作，算對手認輸", G.over == "win")
	over_layer.visible = false
	me = dev_alley_game()
	net_mode = "host"
	peer_id = "test"
	G.active = 1
	speed = keep_speed
	me.hand = []
	do_pick.call(0, "secret")
	await frames(3)
	dev_check("連線：對手回合的三選一限 15 秒", G.has("offer") and pick_left > NET_PICK_SEC - 2.0 and pick_left <= NET_PICK_SEC)
	var left0 := clock_left
	clock_tick(NET_PICK_SEC + 1.0)
	await frames(3)
	dev_check("連線：15 秒沒挑就自動挑，回合的時間沒被扣", me.hand.size() == 1 and not G.has("offer") and clock_left > left0 - 1.0)
	speed = 0.0
	var snap := snapshot_for_guest()
	dev_check("連線：傳給訪客的局面帶著倒數", snap.has("clock") and snap.has("pick_clock"))
	net_mode = ""
	peer_id = ""
	# ---- 電腦怎麼看暗招和任務
	me = dev_alley_game()
	foe = P(1)
	var plain_cat = summon(1, "cat")
	var base_v := minion_value(plain_cat)
	var rig = summon(1, "c_th_rigger")
	dev_check("電腦知道樁腳俠留在場上才有用", minion_value(rig) >= float(rig.atk + rig.hp) + 4.0 and base_v < float(plain_cat.atk + plain_cat.hp) + 2.0)
	foe.board = []
	var big = summon(1, "bao")
	var small = summon(1, "cat")
	dev_check("對手沒蓋暗招：出手不用多想", is_zero_approx(secret_risk(1, {k = "attack", u = big.uid, t = 0})))
	me["secrets"] = [{uid = next_uid(), id = "c_al_slap"}]
	dev_check("對手蓋著暗招：先拿小的去試", secret_risk(1, {k = "attack", u = big.uid, t = 0}) > secret_risk(1, {k = "attack", u = small.uid, t = 0})
		and secret_risk(1, {k = "attack", u = small.uid, t = 0}) > 0.0)
	me["quest"] = {id = "c_al_q_ice", n = 7}
	dev_check("對手的任務做到一半：電腦看得到進度", is_equal_approx(quest_near(0), 0.5) and is_zero_approx(quest_near(1)))
	var txt := card_text(cards.c_hero_liao)
	dev_check("角色卡上寫著換上的能力這回合就能用", txt.contains("這回合就能用")
		and font.get_multiline_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, 108, card_text_size(txt, 1.0)).y <= 49)
	# ---- 關閉閃光、打中頓一下
	speed = 1.0
	var kids := fx.get_child_count()
	prof.opt["flash"] = false
	flash(Color.WHITE)
	var none_added := fx.get_child_count() == kids
	prof.opt["flash"] = true
	flash(Color.WHITE)
	dev_check("設定關掉閃光：整個畫面的閃光就不出現，開著才有", none_added and fx.get_child_count() == kids + 1)
	sim = false
	hit_stop(120)
	var slowed := Engine.time_scale < 0.5 and hitstop_until > 0
	var until0 := hitstop_until
	hit_stop(150)   # 還在頓的時候又打中一下：不會再往後延
	var shared := hitstop_until == until0
	sim = true
	await get_tree().create_timer(0.4, true, false, true).timeout
	await dev_until(func() -> bool: return hitstop_until == 0, 30)   # 視窗被蓋住時一秒只畫幾格，多等幾格
	dev_check("打中的那一下會頓住，過一下自己恢復；連續打中共用同一次", slowed and shared and is_equal_approx(Engine.time_scale, 1.0) and hitstop_until == 0)
	# ---- 回饋分三級：震度、頓多久、粒子
	var fs := feel(FB_S)
	var fm := feel(FB_M)
	var fl := feel(FB_L, 1.0)
	dev_check("回饋三級：小的幾乎不晃也不頓，中的頓一下，大的最多頓 150 毫秒、40 顆粒子",
		float(fs.trauma) <= 0.2 and int(fs.stop) == 0 and int(fs.bits) <= 4
		and float(fm.trauma) >= 0.3 and float(fm.trauma) <= 0.5 and int(fm.stop) >= 40 and int(fm.stop) <= 60 and int(fm.bits) >= 6 and int(fm.bits) <= 12
		and is_equal_approx(float(fl.trauma), 1.0) and int(fl.stop) == 150 and int(fl.bits) == 40 and feel_bits(FB_L, 0.0) == 20)
	dev_check("傷害分級：手下 1 點是小、2～4 點是中、5 點以上是大；打在攤販身上至少是中",
		[hit_feel(1, false)[0], hit_feel(2, false)[0], hit_feel(4, false)[0], hit_feel(5, false)[0], hit_feel(1, true)[0], hit_feel(4, true)[0], hit_feel(6, true)[0]]
		== [FB_S, FB_M, FB_M, FB_L, FB_M, FB_M, FB_L])
	speed = 1.0
	trauma = 0.0
	add_trauma(0.4)
	add_trauma(0.4)
	var stacked := trauma
	for i in 20:
		add_trauma(0.9)
	var capped := trauma
	await frames(2)
	var moved := stage.position != stage_base or trauma < capped
	await get_tree().create_timer(1.0 / SHAKE_DECAY + 0.15, true, false, true).timeout
	await frames(3)
	dev_check("震動：連續幾下不會直接相加、最多到 1，過一秒內自己停下來、畫面回到原位",
		stacked > 0.4 and stacked < 0.5 and is_equal_approx(capped, 1.0) and moved and trauma == 0.0 and stage.position == stage_base)
	trauma = 0.0
	prof.opt.shake = false
	add_trauma(0.9)
	var off_ok := trauma == 0.0
	prof.opt.shake = true
	var kids2 := fx.get_child_count()
	feedback(FB_L, Vector2(640, 300), Color.WHITE, 0.5, false)
	var fb_ok := trauma > 0.8 and fx.get_child_count() == kids2 + 1 and hitstop_until == 0
	trauma = 0.0
	dev_check("設定關掉震動就完全不晃；一次回饋同時給震動和粒子，說不頓就不頓", off_ok and fb_ok)
	prof.opt.shake = false   # 截圖：三級的粒子並排（左小、中中、右大），不要晃
	clear(fx)
	await frames(2)
	for i in 3:
		feedback(i, Vector2(340.0 + i * 300.0, 300), PICK, 0.5, false)
		label(fx, Rect2(240.0 + i * 300.0, 420, 200, 30), ["小", "中", "大"][i], 24, CREAM, true)
	await get_tree().create_timer(0.16, true, false, true).timeout
	await shot(OS.get_user_data_dir() + "/uitest_feel.png")
	prof.opt.shake = true
	clear(fx)
	speed = 0.0
	show_options()
	await frames(2)
	await shot(OS.get_user_data_dir() + "/uitest_options.png")
	opt_layer.visible = false
	speed = 0.0
	# ---- 編牌組：卡片放大、搜尋卡名
	G = {}
	over_layer.visible = false
	var dir := OS.get_user_data_dir()
	open_editor("chicken")
	await frames(3)
	await shot(dir + "/uitest_editor_big.png")
	var all_n: int = DB.pool("neutral").size()
	dev_check("編牌組：一頁 12 張大卡，有搜尋卡名的按鈕", filter_btns.has("find") and not filter_btns.has("clear") and EDIT_K > GRID_K
		and DB.pool("neutral").filter(filter_ok).size() == all_n)
	_set_find("雞排")
	await frames(3)
	var found: Array = (DB.pool("neutral") + DB.pool("chicken")).filter(filter_ok)
	dev_check("搜尋卡名：只剩名字裡有那幾個字的卡，共用和專用一起找", not found.is_empty() and found.size() < 20
		and found.all(func(id) -> bool: return str(cards[id].name).contains("雞排")) and found.any(func(id) -> bool: return cards[id].get("cls", "") == "chicken"))
	await shot(dir + "/uitest_editor_find.png")
	var o := stage.global_position
	await dev_click(o + filter_btns["clear"].get_rect().get_center())
	await frames(2)
	dev_check("搜尋卡名：按清除就全部回來", grid_find == "" and not filter_btns.has("clear"))
	# ---- 夜市背景
	show_start()
	await frames(3)
	await shot(dir + "/uitest_bg_menu.png")
	dev_check("主選單有夜市背景，燈會閃；選單頁比其他頁亮", ResourceLoader.exists("res://art/bg/menu.png") and bg_glows.size() == 4
		and is_equal_approx(menu_tint.color.a, BG_MENU_DIM))
	render_special()
	await frames(2)
	await shot(dir + "/uitest_bg_special.png")
	render_prep()
	await frames(2)
	dev_check("內容多的頁面：背景壓得比較暗", is_equal_approx(menu_tint.color.a, BG_PAGE_DIM))
	await shot(dir + "/uitest_bg_prep.png")
	new_game("chicken", "tofu")
	mull_layer.visible = false
	start_layer.visible = false
	G.phase = "play"
	G.active = 0
	for id in ["cat", "bao", "squid"]:
		summon(0, id)
		summon(1, id)
	P(0)["secrets"] = [{uid = next_uid(), id = "c_al_peel"}]
	P(1)["secrets"] = [{uid = next_uid(), id = "c_al_slap"}, {uid = next_uid(), id = "c_al_tip"}]
	speed = 1.0
	render()
	await frames(4)
	await shot(dir + "/uitest_bg_arena.png")
	speed = keep_speed
	# ---- 音效和配樂
	var have_all := true
	for f in ["secret_flip", "music_cut", "music_tour", "music_story", "ui_back", "ui_open", "ui_tab"]:
		have_all = have_all and ResourceLoader.exists("res://audio/%s.wav" % f)
	dev_check("新的音效和三首配樂都在", have_all)
	var tracks: Array = []
	for m in ["", "cut", "wheel", "story"]:
		G.mode = m
		tracks.append(battle_track(false, {}))
	dev_check("對戰的配樂跟著模式換；黑白切的頭目和引趴斯波放頭目的曲子",
		tracks == ["music_battle", "music_cut", "music_tour", "music_story"] and battle_track(false, {big = true}) == "music_boss"
		and battle_track(true, {}) == "music_boss")
	G = {}
	var was_cut: bool = prof.cut.on
	var was_sim := sim
	var was_vol: float = audio.music_vol
	sim = false               # 測試平常不出聲；這一段要看到底播了什麼，暫時打開（音樂音量先關掉）
	audio.music_vol = 0.0
	audio.apply_volume()
	prof.cut.on = false
	render_cut()
	await frames(2)
	var cut_song: String = audio.music_name
	render_story()
	await frames(2)
	var story_song: String = audio.music_name
	var was_wheel: bool = prof.wheel.on
	prof.wheel.on = false
	render_wheel()
	await frames(2)
	var tour_song: String = audio.music_name
	prof.wheel.on = was_wheel
	show_start()
	await frames(2)
	dev_check("三個特殊模式的頁面各放各的配樂（車輪戰用收攤的夜市巡迴那一首），回主選單換回來",
		[cut_song, story_song, tour_song, audio.music_name] == ["music_cut", "music_story", "music_tour", "music_menu"])
	prof.cut.on = was_cut
	opt_layer.visible = false
	audio.last_ms.clear()
	show_options()
	var opened: bool = audio.last_ms.has("ui_open")
	audio.last_ms.clear()
	show_options()   # 已經開著、只是重畫
	dev_check("開視窗有自己的聲音，重畫的時候不會再響一次", opened and not audio.last_ms.has("ui_open"))
	var bt := mk_button(opt_layer, Rect2(0, 0, 10, 10), "關閉", 12, func() -> void: pass)
	var bt2 := mk_button(opt_layer, Rect2(0, 0, 10, 10), "分頁", 12, _set_rec_tab.bind(rec_tab))
	await frames(2)   # 開視窗的聲音是上一格的事
	audio.last_ms.clear()
	bt.pressed.emit()
	var back_ok: bool = audio.last_ms.has("ui_back") and not audio.last_ms.has("ui_click")
	await frames(2)
	audio.last_ms.clear()
	bt2.pressed.emit()
	dev_check("返回、關閉是往下掉的聲音；切分頁只響分頁的聲音", back_ok and audio.last_ms.has("ui_tab") and not audio.last_ms.has("ui_click"))
	await frames(2)
	close_options()
	show_start()
	music("")
	sim = was_sim
	audio.music_vol = was_vol
	audio.apply_volume()
	print("UITEST FIX DONE")


## 三選一、暗招、任務卡，以及夜市季、收藏家、稱號（--uitest --only=alley）。
func dev_uitest_alley() -> void:
	DB.load_custom()
	var dir := OS.get_user_data_dir()
	var cards := DB.CARDS
	var keep: Dictionary = prof
	var keep_meta := meta_on
	var keep_sim := sim
	var keep_hero := my_hero
	var keep_speed := speed
	save_enabled = false
	prof = new_profile()
	prof.login = {day = META.today(), n = 1}
	prof.tutor = true
	meta_on = false
	my_hero = "chicken"
	var all: Array = cards.keys().filter(func(id) -> bool: return str(cards[id].get("series", "")) == "s_alley" and not DB.is_up(str(id)))
	# 內建的 24 張是 c_al_ 開頭；工作室之後加進這個系列的卡也要有圖
	dev_check("夜市暗巷有內建的 24 張卡，每一張的圖和動畫都在", all.filter(func(id) -> bool: return str(id).begins_with("c_al_")).size() == 24 and all.all(func(id) -> bool:
		return ResourceLoader.exists("res://art/%s.png" % id) and ResourceLoader.exists("res://art/anim/%s.png" % id)))
	var long: Array = []
	for id in all:
		for k in [1.0, 2.0]:
			var txt := card_text(cards[id])
			if font.get_multiline_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, 108 * k, card_text_size(txt, k)).y > 49 * k:
				long.append(cards[id].name)
	if not long.is_empty():
		print("說明放不下的卡：", long)
	dev_check("暗巷的說明都放得下", long.is_empty())
	dev_check("每位攤販都有自己的任務卡", DB.HEROES.keys().all(func(h) -> bool: return cards.has("c_al_q_" + str(h)) and cards["c_al_q_" + str(h)].cls == str(h)))
	# ---- 牌組限制和起手
	dev_check("一副牌只能放一張任務", clean_deck("chicken", ["c_al_q_chicken", "cat", "c_al_q_chicken"], false) == ["c_al_q_chicken", "cat"] and DB.limit_of("c_al_q_chicken") == 1)
	var dq: Array = DB.deck_of("chicken").slice(0, 29) + ["c_al_q_chicken"]
	var always := true
	for i in 12:
		new_game("chicken", "boba", dq, [])
		always = always and P(0).hand.any(func(c: Dictionary) -> bool: return c.id == "c_al_q_chicken")
		for c in P(0).hand:
			mull_set[c.uid] = true
		do_mulligan(0, mull_set)
		always = always and P(0).hand.filter(func(c: Dictionary) -> bool: return c.id == "c_al_q_chicken").size() == 1
	dev_check("任務卡一定在起手，換牌也換不掉", always)
	show_mulligan()
	await frames(3)
	await shot(dir + "/uitest_alley_mull.png")
	dev_check("電腦的牌組還是 30 張、最多一張任務", range(40).all(func(i: int) -> bool:
		var hk := str(DB.HEROES.keys()[i % 6])
		var dk: Array = ai_deck(hk, DB.deck_of("chicken"), 1 + i % 3)
		var one: bool = dk.filter(func(x) -> bool: return cards[x].type == "quest").size() <= 1
		return dk.size() == 30 and one and dk.all(func(x) -> bool: return DB.usable(x, hk) and dk.count(x) <= DB.limit_of(x))))
	# ---- 三選一
	var me := dev_alley_game()
	var foe := P(1)
	me.hand = [{uid = next_uid(), id = "c_al_sampler"}]
	play_card(0, me.hand[0].uid, null)
	await dev_until(func() -> bool: return pick_layer.visible)
	var of: Dictionary = G.get("offer", {})
	dev_check("三選一：跳出三張不一樣的卡", pick_layer.visible and of.ids.size() == 3 and of.ids[0] != of.ids[1] and of.ids[1] != of.ids[2] and of.ids[0] != of.ids[2])
	dev_check("三選一：都是 2 費以下的卡", of.ids.all(func(x) -> bool: return int(cards[x].cost) <= 2))
	await pause(0.7)
	await shot(dir + "/uitest_alley_pick.png")
	_pick_peek()
	await frames(3)
	await shot(dir + "/uitest_alley_peek.png")
	dev_check("可以先看一下場面", pick_layer.visible and pick_peek)
	_pick_peek()
	await frames(3)
	var want := str(of.ids[1])
	await dev_click((pick_nodes[1] as Control).get_global_rect().get_center())
	await dev_until(func() -> bool: return not G.has("offer") and me.hand.size() == 1)
	dev_check("點中間那張就拿到那張", me.hand.size() == 1 and me.hand[0].id == want and not pick_layer.visible)
	await pause(0.6)
	var offer_view := {}
	G["offer"] = {pi = 1, ids = ["cat", "bao", "sage"], n = 7, from = "cheap"}
	offer_view = snapshot_for_guest().offer
	dev_check("連線：輪到對手挑的時候對手看得到三張", int(offer_view.pi) == 0 and offer_view.ids.size() == 3)
	G["offer"] = {pi = 0, ids = ["cat", "bao", "sage"], n = 8, from = "cheap"}
	offer_view = snapshot_for_guest().offer
	dev_check("連線：我在挑的時候對手看不到", int(offer_view.pi) == 1 and offer_view.ids.is_empty())
	G.erase("offer")
	foe.hand = [{uid = next_uid(), id = "c_al_menu"}]
	foe.coins = 10
	G.active = 1
	bot_turn = true
	await play_card(1, foe.hand[0].uid, null)
	bot_turn = false
	dev_check("電腦自己挑，不會停下來等", foe.hand.size() == 1 and cards[foe.hand[0].id].get("cls", "") == str(foe.hero_id))
	# ---- 暗招
	me = dev_alley_game()
	foe = P(1)
	me.hand = [{uid = next_uid(), id = "c_al_peel"}, {uid = next_uid(), id = "c_al_peel"}, {uid = next_uid(), id = "c_al_fake"}, {uid = next_uid(), id = "c_al_amulet"}, {uid = next_uid(), id = "c_al_tip"}]
	await play_card(0, me.hand[0].uid, null)
	dev_check("暗招蓋在桌上，同名的不能再蓋", me.secrets.size() == 1 and why_unplayable(0, me.hand[0].uid).contains("已經蓋著"))
	await play_card(0, me.hand[1].uid, null)
	await play_card(0, me.hand[1].uid, null)
	dev_check("不一樣的暗招可以一直蓋", me.secrets.size() == 3 and why_unplayable(0, me.hand[1].uid) == "")
	var sv: Dictionary = snapshot_for_guest()
	dev_check("連線：對手只看得到幾個，看不到是哪一張", sv.players[1].secrets.size() == 3 and sv.players[1].secrets.all(func(c: Dictionary) -> bool: return c.id == "")
		and not JSON.stringify(sv).contains("c_al_peel"))
	summon(0, "big_doll")
	summon(1, "big_doll")
	render()
	await pause(1.0)
	await shot(dir + "/uitest_alley_secret.png")
	G.active = 1
	var att: Dictionary = foe.board[0]
	var mine: Dictionary = me.board[0]
	att.attacks_left = 1
	await attack(att, mine)
	dev_check("香蕉皮：攻擊取消、對手的手下被凍結", is_frozen(att) and mine.hp == 3 and att.hp == 3 and me.secrets.size() == 2)
	foe.coins = 10
	var hp0: int = me.hero.hp
	foe.hand = [{uid = next_uid(), id = "sparks"}]
	var n_deck: int = me.deck.size()
	await play_card(1, foe.hand[0].uid, me.hero if cards.sparks.has("target") else null)
	dev_check("假鈔識破：法術失效、銅板照扣", me.hero.hp == hp0 and me.secrets.size() == 1 and foe.coins < 10 and me.deck.size() == n_deck)
	damage(me.hero, 99, null)
	await resolve_deaths()
	dev_check("平安符：快倒下時留一口氣再回血", G.over == "" and me.hero.hp == 11 and me.secrets.is_empty())
	damage(me.hero, 99, null)
	await resolve_deaths()
	dev_check("沒有平安符就真的輸了", G.over == "lose")
	# 其他幾種時機
	me = dev_alley_game()
	foe = P(1)
	me.secrets = [{uid = next_uid(), id = "c_al_recipe"}, {uid = next_uid(), id = "c_al_tip"}, {uid = next_uid(), id = "c_al_third"}]
	me.hand = []
	G.active = 1
	foe.coins = 20
	foe.hand = [{uid = next_uid(), id = "bao"}, {uid = next_uid(), id = "bao"}, {uid = next_uid(), id = "bao"}]
	await play_card(1, foe.hand[0].uid, null)
	dev_check("偷學手藝：複製對手打出的手下", me.hand.size() == 1 and me.hand[0].id == "bao")
	await play_card(1, foe.hand[0].uid, null)
	await play_card(1, foe.hand[0].uid, null)
	dev_check("滿三送一：第三張牌才翻開", me.board.any(func(m: Dictionary) -> bool: return m.id == "big_doll") and me.secrets.size() == 1)
	var h1: int = me.hand.size()
	await spring("foe_power")
	dev_check("小費罐：對手用攤販能力就抽牌", me.hand.size() == h1 + int(cards.c_al_tip.play[0].n) and me.secrets.is_empty())
	# ---- 任務
	me = dev_alley_game()
	foe = P(1)
	sim = false
	meta_on = true
	var q0 := stat_value("quest_cards")
	me.hand = [{uid = next_uid(), id = "c_al_q_chicken"}]
	await play_card(0, me.hand[0].uid, null)
	dev_check("任務接下來，掛在攤販旁邊", me.quest.id == "c_al_q_chicken" and int(me.quest.n) == 0)
	summon(1, "big_doll")
	var goal: int = int(cards.c_al_q_chicken.quest.n)
	var fh: int = foe.hero.hp
	me.hand = [{uid = next_uid(), id = "coin"}, {uid = next_uid(), id = "sparks"}]
	await play_card(0, me.hand[0].uid, null)
	dev_check("紅包不算法術", int(me.quest.n) == 0)
	quest_tick(0, "spell", goal - 1)
	me.coins = 10
	render()
	await pause(0.8)
	await shot(dir + "/uitest_alley_quest.png")
	await play_card(0, me.hand[0].uid, foe.hero if cards.sparks.has("target") else null)
	dev_check("打完法術就完成任務，所有敵人受傷", me.quest.is_empty() and foe.hero.hp <= fh - int(cards.c_al_q_chicken.play[0].n) and foe.board.is_empty())
	dev_check("完成任務會記到成就裡", stat_value("quest_cards") == q0 + 1)
	meta_on = false
	# ---- 夜市季
	show_start()
	prof.crumbs = 0
	prof.coins = 1000
	prof.season = {id = META.season_id(), pts = 0, lv = 0}
	prof.extras = {}
	var m: int = META.season_month(META.season_id())
	dev_check("99 分還沒升級", season_gain(99).is_empty() and season_lv() == 0)
	season_gain(1)
	dev_check("100 分升到 1 級，金幣直接入帳", season_lv() == 1 and prof.coins == 1000 + int(META.SEASON_REWARDS[0].coins))
	var got := season_gain(400)
	dev_check("升到 5 級拿到桌布和稱號", season_lv() == 5 and prof.extras.has("table:%d" % (100 + m)) and prof.extras.has("title:s%02d" % m) and got.size() == 3)
	meta_on = true
	render_season()
	await frames(3)
	await shot(dir + "/uitest_season.png")
	render_menu()
	await frames(3)
	await shot(dir + "/uitest_season_menu.png")
	await dev_click(stage.get_global_transform() * Vector2(1083, 222))
	dev_check("主選單的夜市季招牌打得開", screen == "season")
	season_gain(700)
	dev_check("滿 10 級拿到卡背和頭像框，之後繼續給金幣", season_lv() == 12 and prof.extras.has("back:%d" % (100 + m)) and prof.extras.has("frame:%d" % (100 + m)) and stat_value("season_best") == 10)
	prof.season.id = "2020-01"
	ensure_season()
	dev_check("換月份積分歸零，拿過的東西還在", season_lv() == 0 and int(prof.season.pts) == 0 and prof.extras.has("back:%d" % (100 + m)))
	var cr0: int = prof.crumbs
	season_gain(300)
	dev_check("明年同一季再拿到桌布就改給屑屑", int(prof.crumbs) == cr0 + 20 + int(META.SEASON_AGAIN.crumbs))
	dev_check("過季的月份算得對", META.seasons_past("2026-12").is_empty() and META.seasons_past("2027-02") == [12, 1] and META.seasons_past("2028-05").size() == 11
		and META.season_left("2026-12-20") == 12 and META.season_left("2027-02-28") == 1)
	var past: Array = META.seasons_past(META.season_id())
	prof.crumbs = 5000
	var other := m % 12 + 1
	buy_season("frame", other)
	dev_check("還沒過季的換不到，過季的換得到", prof.extras.has("frame:%d" % (100 + other)) == past.has(other))
	crumb_tab = "season"
	grid_page = 0
	render_crumbs()
	await frames(3)
	await shot(dir + "/uitest_season_old.png")
	# 換上夜市季的外觀
	for k in 12:
		for kind in ["frame", "back", "table"]:
			prof.extras["%s:%d" % [kind, 101 + k]] = true
	open_looks("boba", "season")
	look_hero = "boba"
	set_look("frame", 100 + m)
	set_look("back", 100 + m)
	set_look("table", 100 + m)
	await frames(3)
	await shot(dir + "/uitest_season_looks.png")
	dev_check("夜市季的外觀每位攤販都能換上", look_of("boba").frame == 100 + m and look_of("boba").back == 100 + m and look_of("boba").table == 100 + m)
	set_look("frame", META.MASTER_N)
	dev_check("沒拿到的外觀換不上", look_of("boba").frame == 100 + m)
	var cc := clean_cos({look = {frame = 100 + m, back = META.col_n("s_alley"), table = 999, star = 2}, title = "s%02d" % m})
	dev_check("對手傳來的夜市季外觀和稱號會檢查", cc.look.frame == 100 + m and cc.look.back == META.col_n("s_alley") and cc.look.table == 2 and cc.title == "s%02d" % m
		and clean_cos({title = "ai_boss"}).title == "" and clean_cos({title = "亂寫"}).title == "")
	# ---- 收藏家
	prof.extras.erase("title:c_s_alley")
	dev_check("還沒收集就不能領", col_can("s_alley") == "")
	for i in (all.size() + 1) / 2:   # 工作室可能又加了卡進這個系列：用實際張數的一半
		prof.cards[str(all[i])] = 1
	dev_check("收集到一半可以領一半的獎勵", col_can("s_alley") == "half" and col_ready() >= 1)
	claim_col("s_alley")
	dev_check("一半的獎勵只能領一次", col_can("s_alley") == "")
	for id in all:
		prof.cards[str(id)] = 1
	open_records("collect")
	await frames(3)
	await shot(dir + "/uitest_collect.png")
	claim_col("s_alley")
	dev_check("收齊拿到卡背和稱號", prof.extras.has("title:c_s_alley") and prof.extras.has("back:%d" % META.col_n("s_alley")) and title_have(META.title("c_s_alley")))
	dev_check("只收齊一個系列還不是圖鑑大師", col_can("*") == "")
	for id in DB.pool():
		prof.cards[id] = 1
	for ser in DB.open_series():
		claim_col(str(ser.id))
	claim_col("*")
	dev_check("全部收齊拿到大師框和稱號", prof.extras.has("title:master") and look_open("chicken", "frame", META.MASTER_N))
	await frames(3)
	await shot(dir + "/uitest_collect_done.png")
	# ---- 稱號
	prof.extras.erase("title:s%02d" % other)
	set_title("s%02d" % other)
	dev_check("沒拿到的稱號掛不上", my_title() == "")
	set_title("master")
	dev_check("拿到的稱號掛得上", my_title() == "master" and my_cos().title == "master")
	open_records("titles")
	await frames(3)
	await shot(dir + "/uitest_titles.png")
	dev_check("每個稱號都有名字和拿法", META.title_ids().all(func(x: String) -> bool: return str(META.title(x).name) != "" and title_how(META.title(x)) != ""))
	dev_check("特殊稱號的演出圖都在", (META.TITLES + META.AI_TITLES.values() + META.SEASONS).all(func(t) -> bool:
		return not t.has("show") or (str(t.say) != "" and (str(t.show.img) == "" or ResourceLoader.exists("res://art/%s.png" % t.show.img)))))
	speed = 1.0
	for id in ["master", "s12", "s01", "h_wok", "boss", "spice4"]:
		title_demo(id)
		await pause(1.25)
		await shot(dir + "/uitest_show_%s.png" % id)
		await dev_until(func() -> bool: return not intro_layer.visible)
	title_demo("master")
	await pause(0.3)
	await dev_click(stage.get_global_transform() * Vector2(640, 600))
	dev_check("演出點一下就跳過", not intro_layer.visible)
	prof.looks["chicken"] = {frame = META.MASTER_N, back = META.col_n("s_alley"), table = 112}
	new_game("chicken", "boba", [], [], 0, 0, LV_BOSS)
	confirm_mulligan()
	await frames(5)
	dev_check("開打前自動演出", intro_layer.visible and G.phase == "play" and int(G.turn) == 0)
	await dev_until(func() -> bool: return not intro_layer.visible and not busy and G.active == 0, 2400)
	dev_check("演完照常開打", int(G.turn) >= 1 and G.over == "")
	await pause(0.5)
	await shot(dir + "/uitest_title_battle.png")
	new_game("chicken", "boba", [], [], 0, 0, LV_BOSS)
	confirm_mulligan()
	await frames(5)
	show_start()
	await pause(0.4)
	dev_check("演到一半離開，不會卡住", not intro_layer.visible and G.is_empty() and screen == "menu")
	# ---- 存檔
	var js: Dictionary = JSON.parse_string(JSON.stringify(prof))
	prof = new_profile()
	load_extras(js)
	dev_check("夜市季、收藏、稱號都存得起來", prof.title == "master" and prof.extras.has("title:c_s_alley") and season_lv() == 3 and int(prof.season.pts) == 300)
	prof = new_profile()
	load_extras({stats = {cut_clears = 2, cut_spice = 3}})
	dev_check("以前黑白切拿到的稱號會留著", my_title() == "spice3")
	prof = keep
	meta_on = keep_meta
	sim = keep_sim
	my_hero = keep_hero
	speed = keep_speed
	show_start()


## 測試用：開一局空場地、輪到我、銅板很多。
## 效果演出的投擲物：隨機打的一下一下丟、冥紙和偷牌會飛、召喚的進場、連線時對手那邊也演。
func dev_uitest_shot() -> void:
	DB.load_custom()
	DB.add_custom({cards = [
		{id = "c_sx_cards", name = "測試丟牌", type = "minion", cost = 1.0, atk = 3.0, hp = 3.0, rar = 0.0, text = "【登場】對一個隨機敵人造成 1 點傷害，共 3 次。",
			battlecry = [{op = "damage_random_enemy", n = 1.0, times = 3.0, shot = "card"}]},
		{id = "c_sx_bad", name = "測試亂填", type = "spell", cost = 1.0, rar = 0.0, text = "對一個隨機敵人造成 1 點傷害。",
			play = [{op = "damage_random_enemy", n = 1.0, times = 1.0, shot = "nope"}]},
		{id = "c_sx_draw", name = "測試抽牌", type = "spell", cost = 1.0, rar = 0.0, text = "抽 1 張牌。",
			play = [{op = "draw", n = 1.0, shot = "card"}]},
		{id = "c_sx_snow", name = "測試雪球", type = "spell", cost = 1.0, rar = 0.0, target = "enemy", text = "造成 1 點傷害。",
			play = [{op = "damage_target", n = 1.0, shot = "snow"}]},
		{id = "c_sx_plain", name = "測試光球", type = "spell", cost = 1.0, rar = 0.0, target = "enemy", text = "造成 1 點傷害。",
			play = [{op = "damage_target", n = 1.0}]},
	]})
	var cards := DB.CARDS
	dev_check("每一種投擲物都有圖，預設的和可以指定的效果都對得上", DB.SHOTS.keys().all(func(k) -> bool: return shot_tex(str(k)) != null and SHOT_COL.has(str(k)))
		and shot_tex("cardback") != null and shot_tex("copy") != null and shot_tex("nope") == null
		and DB.SHOT_DEFAULT.values().all(func(v) -> bool: return DB.SHOTS.has(str(v))) and DB.SHOT_OPS.has("damage_random_enemy") and not DB.SHOT_OPS.has("draw"))
	dev_check("自訂卡讀得進投擲物；亂填的、不會飛的效果不留", str(cards.c_sx_cards.battlecry[0].get("shot", "")) == "card" and not cards.c_sx_bad.play[0].has("shot")
		and not cards.c_sx_draw.play[0].has("shot") and str(cards.c_sx_snow.play[0].get("shot", "")) == "snow")
	dev_check("沒指定的用那種效果的預設，沒有預設的就是光球", DB.shot_of(cards.c_sx_bad.play[0]) == "fire" and DB.shot_of({op = "curse"}) == "joss"
		and DB.shot_of({op = "freeze_random"}) == "ice" and DB.shot_of(cards.c_sx_plain.play[0]) == "" and DB.shot_of(cards.c_sx_cards.battlecry[0]) == "card")
	dev_check("內建的三張隨機打換上自己的投擲物", DB.shot_of(cards.bomb.deathrattle) == "ball" and DB.shot_of(cards.ramune.battlecry) == "marble" and DB.shot_of(cards.sparks.play) == "oil")
	dev_check("位置的寫法：換邊、檢查對手傳來的", spot_flip("deck0") == "deck1" and spot_flip("hand1") == "hand0" and spot_flip(12) == 12
		and spot_ok("deck1") and spot_ok("hero0") and spot_ok(7) and spot_ok(7.0) and not spot_ok("deckX") and not spot_ok("abc") and not spot_ok(0) and not spot_ok(null))
	# ---- 隨機打好幾下：一下一下丟
	var me := dev_alley_game()
	var foe_p := P(1)
	render()
	await frames(2)
	dev_check("位置算得出來：牌庫、手牌、攤販", spot_pos("deck1") == center_of(deck_boxes[1]) and spot_pos("hand0") == hand_origin(0, 0) and spot_pos("hero1") == char_pos(foe_p.hero.uid)
		and spot_pos(Vector2(3, 4)) == Vector2(3, 4))
	shot_log.clear()
	me.hand = [{uid = next_uid(), id = "c_sx_cards"}]
	var hp0: int = foe_p.hero.hp
	await play_card(0, me.hand[0].uid, null)
	var thrower: int = me.board[0].uid
	dev_check("隨機打 3 下：丟了 3 張撲克牌，都從那個手下身上丟向敵方攤販，一共 3 點", shot_log.size() == 3 and foe_p.hero.hp == hp0 - 3
		and shot_log.all(func(x: Array) -> bool: return str(x[2]) == "card" and x[0] is int and int(x[0]) == thrower and int(x[1]) == foe_p.hero.uid))
	# 手下不在場上了（收攤）：從攤販那邊丟
	shot_log.clear()
	await run_effect(cards.bomb.deathrattle, 0, mk_minion("bomb", 0), null)
	dev_check("發動的手下不在場上：改從自己的攤販丟出去", shot_log.size() == 1 and str(shot_log[0][0]) == "hero0" and str(shot_log[0][2]) == "ball")
	# ---- 隨機挑一個
	var cat1 = summon(1, "cat")
	render()
	await frames(2)
	shot_log.clear()
	await run_effect({op = "freeze_random"}, 0, null, null)
	dev_check("隨機凍結：先丟一顆冰晶過去才結凍", shot_log.size() == 1 and str(shot_log[0][2]) == "ice" and int(shot_log[0][1]) == cat1.uid and is_frozen(cat1))
	shot_log.clear()
	await run_effect([{op = "steal_minion", n = 9, shot = "claw"}], 0, null, null)
	dev_check("撈走手下：指定的夾爪先下來，手下才過來", shot_log.size() == 1 and str(shot_log[0][2]) == "claw" and me.board.any(func(x: Dictionary) -> bool: return x.uid == cat1.uid) and foe_p.board.is_empty())
	# ---- 冥紙
	shot_log.clear()
	await run_effect([{op = "curse", n = 7}], 0, null, null)
	dev_check("洗 7 張冥紙：飛 5 張進對手的牌庫（最多演 5 張），7 張都有進去", shot_log.size() == 5 and curse_n(1) == 7
		and shot_log.all(func(x: Array) -> bool: return str(x[2]) == "joss" and str(x[1]) == "deck1" and str(x[0]) == "hero0"))
	# ---- 偷牌、複製
	foe_p.deck = foe_p.deck.filter(func(x: Dictionary) -> bool: return not DB.is_curse(str(x.id)))
	foe_p.hand = [{uid = next_uid(), id = "cat"}, {uid = next_uid(), id = "cat"}]
	me.hand = []
	shot_log.clear()
	await run_effect([{op = "steal_hand", n = 3}], 0, null, null)
	dev_check("偷手牌：偷到幾張就飛幾張卡背（對手只有 2 張）", shot_log.size() == 2 and me.hand.size() == 2
		and shot_log.all(func(x: Array) -> bool: return str(x[2]) == "cardback" and str(x[0]) == "hand1" and str(x[1]) == "hand0"))
	shot_log.clear()
	await run_effect([{op = "steal_deck", n = 1}, {op = "copy_deck", n = 1}], 0, null, null)
	dev_check("偷牌庫飛卡背、複製飛分身，都是從對手的牌庫到自己手上", shot_log.size() == 2 and str(shot_log[0][2]) == "cardback" and str(shot_log[1][2]) == "copy"
		and str(shot_log[0][0]) == "deck1" and str(shot_log[1][0]) == "deck1" and str(shot_log[1][1]) == "hand0" and me.hand.size() == 4)
	# ---- 指定目標的：有指定就丟那個，沒指定照舊飛光球
	me.hand = [{uid = next_uid(), id = "c_sx_snow"}, {uid = next_uid(), id = "c_sx_plain"}]
	shot_log.clear()
	await play_card(0, me.hand[0].uid, foe_p.hero)
	await play_card(0, me.hand[0].uid, foe_p.hero)
	dev_check("指定目標的效果：指定了雪球就丟雪球，沒指定的還是光球", shot_log.size() == 2 and str(shot_log[0][2]) == "snow" and str(shot_log[1][2]) == "" and int(shot_log[0][1]) == foe_p.hero.uid)
	# ---- 電腦試算的時候不演
	shot_log.clear()
	dry = true
	await run_effect([{op = "curse", n = 2}, {op = "damage_random_enemy", n = 1, times = 2}], 0, null, null)
	dry = false
	dev_check("電腦試算的時候不丟東西", shot_log.is_empty())
	# ---- 召喚的進場
	me.board = []
	foe_p.board = []
	var g1 = summon(0, "ghost")
	var d1 = summon(0, "doll")
	var c1 = summon(0, "cat")
	var e1 = summon(0, "egg")
	me.hand = [{uid = next_uid(), id = "c_sx_cards"}]
	await play_card(0, me.hand[0].uid, null)
	render()
	await frames(2)
	dev_check("召喚出來的手下記著是召喚的，從手上打出來的沒有；都畫得出來", [g1, d1, c1, e1].all(func(x) -> bool: return x != null and str(x.get("via", "")) == "summon" and nodes.has(x.uid))
		and not me.board[4].has("via") and nodes.has(me.board[4].uid))
	# ---- 對手那邊（連線）收到也演得出來，亂傳的不理
	var kids0: int = fx.get_child_count()
	apply_fx({k = "shot", a = "hero1", b = "hero0", s = "card", d = 0.6, w = 0.0, c = "ff7a3d"})
	apply_fx({k = "shot", a = float(g1.uid), b = "deck0", s = "", d = 0.6, w = 0.0, c = "7dff8f"})
	var kids1: int = fx.get_child_count()
	apply_fx({k = "shot", a = "nowhere", b = "hero0", s = "card"})
	apply_fx({k = "shot", a = "hero1", b = "hero0", s = "not_a_shot"})
	apply_fx({k = "shot"})
	dev_check("連線：對手傳來的投擲物演得出來，位置或代號不對的不理", kids1 == kids0 + 2 and fx.get_child_count() == kids1)
	# 截圖：一次丟幾種出來看
	foe_p.board = []
	for id in ["cat", "cat", "cat"]:
		summon(1, id)
	render()
	await frames(2)
	var keep_speed := speed
	speed = 4.0
	var kinds := ["card", "marble", "dice", "knife", "wisp", "ice", "joss", "net", "claw", "cardback"]
	for i in kinds.size():
		var to = foe_p.board[i % 3].uid if i < 6 else (foe_p.hero.uid if i < 9 else "hand0")
		throw_shot(me.board[i % me.board.size()].uid if i < 9 else "hand1", "deck1" if kinds[i] == "joss" else to, kinds[i], 0.5)
	await get_tree().create_timer(0.9).timeout
	await shot(OS.get_user_data_dir() + "/uitest_shot.png")
	speed = keep_speed
	await get_tree().create_timer(1.4).timeout
	for id in ["c_sx_cards", "c_sx_bad", "c_sx_draw", "c_sx_snow", "c_sx_plain"]:
		DB.CARDS.erase(id)
	DB.load_custom()
	show_start()


func dev_alley_game() -> Dictionary:
	new_game("chicken", "boba")
	mull_layer.visible = false
	G.phase = "play"
	G.active = 0
	G.turn = 5
	for pi in 2:
		P(pi).hand = []
		P(pi).board = []
		P(pi).coins = 30
	return P(0)


## 捨棄手牌、燒掉牌庫：效果、電腦怎麼判斷、黑白切加量、連線同步的特效。
func dev_uitest_toss() -> void:
	DB.load_custom()
	var keep_speed := speed
	DB.add_custom({cards = [
		{id = "c_tx_redo", name = "測試重來", type = "spell", cost = 1.0, rar = 0.0, text = "捨棄你所有的手牌，抽 2 張牌。",
			play = [{op = "discard_all"}, {op = "draw", n = 2.0}]},
		{id = "c_tx_toss", name = "測試丟牌", type = "minion", cost = 1.0, atk = 3.0, hp = 3.0, rar = 0.0, text = "【登場】隨機捨棄你的一張手牌。",
			battlecry = [{op = "discard", n = 1.0}]},
		{id = "c_tx_burn", name = "測試燒牌", type = "spell", cost = 1.0, rar = 0.0, text = "燒掉對手牌庫最上面的 3 張牌。",
			play = [{op = "burn_deck", n = 3.0}]},
		{id = "c_tx_dump", name = "測試全丟", type = "spell", cost = 0.0, rar = 0.0, text = "捨棄你所有的手牌。",
			play = [{op = "discard_all"}]},
		{id = "c_tx_dice", name = "測試骰燒", type = "spell", cost = 1.0, rar = 0.0, text = "擲骰子，燒掉對手牌庫最上面（點數）張牌。",
			play = [{op = "roll"}, {op = "burn_deck", n = 1.0, dice = "n"}]},
	]})
	var cards := DB.CARDS
	dev_check("捨棄和燒牌庫的自訂卡讀得進來", cards.has("c_tx_redo") and cards.has("c_tx_toss") and cards.has("c_tx_burn") and cards.c_tx_dice.play[1].dice == "n")
	dev_check("捨棄手牌的卡會幫電腦加上判斷，燒牌庫的不用", str(cards.c_tx_redo.get("ai_cond", "")) == "discard:2:99"
		and str(cards.c_tx_toss.get("ai_cond", "")) == "discard:0:1" and not cards.c_tx_burn.has("ai_cond"))
	# ---- 捨棄所有手牌，再抽兩張
	var me := dev_alley_game()
	var foe_p := P(1)
	me.hand = [{uid = next_uid(), id = "c_tx_redo"}, {uid = next_uid(), id = "cat"}, {uid = next_uid(), id = "egg"}, {uid = next_uid(), id = "steak"}]
	var top2: Array = [str(me.deck[me.deck.size() - 1].id), str(me.deck[me.deck.size() - 2].id)]
	var deck0: int = me.deck.size()
	await play_card(0, me.hand[0].uid, null)
	var ids: Array = me.hand.map(func(c: Dictionary) -> String: return str(c.id))
	dev_check("捨棄所有手牌，再抽 2 張", ids == top2 and me.deck.size() == deck0 - 2)
	dev_check("丟掉的是哪幾張會記下來", G.log.any(func(x) -> bool: return str(x).contains("捨棄了 3 張手牌") and str(x).contains("【烤香腸】".replace("烤香腸", DB.CARDS.steak.name))))
	# ---- 登場時捨棄一張（自己這張已經在場上，不會被丟）
	me.hand = [{uid = next_uid(), id = "c_tx_toss"}, {uid = next_uid(), id = "cat"}]
	await play_card(0, me.hand[0].uid, null)
	dev_check("登場時隨機捨棄一張手牌", me.hand.is_empty() and me.board.size() == 1 and me.board[0].id == "c_tx_toss")
	me.hand = [{uid = next_uid(), id = "c_tx_toss"}]
	await play_card(0, me.hand[0].uid, null)
	dev_check("手上沒有別的牌也能打，不會出錯", me.hand.is_empty() and me.board.size() == 2)
	# ---- 燒牌庫：從最上面燒，之後抽到的是第 4 張
	var fd: Array = foe_p.deck.map(func(c: Dictionary) -> String: return str(c.id))
	var fd_n: int = fd.size()
	me.hand = [{uid = next_uid(), id = "c_tx_burn"}]
	await play_card(0, me.hand[0].uid, null)
	draw_card(1)
	dev_check("燒掉對手牌庫最上面的 3 張", foe_p.deck.size() == fd_n - 4 and foe_p.hand.size() == 1 and str(foe_p.hand[0].id) == str(fd[fd_n - 4]))
	foe_p.deck = foe_p.deck.slice(0, 2)
	foe_p.hand = []
	me.hand = [{uid = next_uid(), id = "c_tx_burn"}]
	await play_card(0, me.hand[0].uid, null)
	var hp0: int = foe_p.hero.hp
	draw_card(1)
	dev_check("燒的比剩下的多：牌庫燒光，之後抽牌會餓肚子", foe_p.deck.is_empty() and foe_p.hero.hp == hp0 - 1)
	me.hand = [{uid = next_uid(), id = "c_tx_burn"}]
	await play_card(0, me.hand[0].uid, null)
	dev_check("牌庫已經空了再燒也不會出錯", foe_p.deck.is_empty())
	# ---- 用骰子點數當張數
	me = dev_alley_game()
	foe_p = P(1)
	var dn: int = foe_p.deck.size()
	me.hand = [{uid = next_uid(), id = "c_tx_dice"}]
	await play_card(0, me.hand[0].uid, null)
	var rolled: int = dn - foe_p.deck.size()
	dev_check("用骰子點數當燒幾張", rolled >= 1 and rolled <= 6 and G.log.any(func(x) -> bool: return str(x).contains("燒掉 %d 張" % rolled)))
	# ---- 黑白切加量：燒牌庫 +1，捨棄的不加
	var up := DB.upgrade("c_tx_burn", "more")
	dev_check("黑白切加量：燒牌庫 3 → 4 張，說明也跟著改", up != "" and int(DB.CARDS[up].play[0].n) == 4 and str(DB.CARDS[up].text).contains("4 張"))
	dev_check("捨棄手牌的卡不能加量（越多越虧）", DB.upgrade("c_tx_dump", "more") == "")
	# ---- 簡單和普通的電腦：丟太多就不出
	me = dev_alley_game()
	foe_p = P(1)
	foe_p.hand = [{uid = next_uid(), id = "c_tx_redo"}, {uid = next_uid(), id = "steak"}, {uid = next_uid(), id = "cat"}, {uid = next_uid(), id = "egg"}, {uid = next_uid(), id = "bao"}]
	dev_check("普通的電腦：手上還有 4 張好牌，不會丟光重抽", not ai_cond(str(cards.c_tx_redo.ai_cond), 1))
	foe_p.hand = foe_p.hand.slice(0, 3)
	dev_check("普通的電腦：只剩 2 張，丟光抽 2 張可以", ai_cond(str(cards.c_tx_redo.ai_cond), 1))
	foe_p.hand = [{uid = next_uid(), id = "c_tx_toss"}, {uid = next_uid(), id = "cat"}]
	dev_check("普通的電腦：3/3 手下換一張手牌可以出", ai_cond(str(cards.c_tx_toss.ai_cond), 1))
	# ---- 困難的電腦：試打之後比較局面
	G.active = 1
	foe_p.hand = [{uid = next_uid(), id = "c_tx_burn"}]
	foe_p.power_used = true   # 只比「出這張」和「什麼都不做」
	var a1 = await think(1)
	if a1 == null or a1.k != "play":
		print("TOSS DEBUG a1=", a1, " base=", eval_state(1))
	dev_check("困難的電腦：會打燒牌庫的牌", a1 != null and a1.k == "play" and a1.u == foe_p.hand[0].uid)
	foe_p.hand = [{uid = next_uid(), id = "c_tx_dump"}, {uid = next_uid(), id = "steak"}, {uid = next_uid(), id = "cat"}, {uid = next_uid(), id = "egg"}]
	foe_p.coins = 0
	var a2 = await think(1)
	dev_check("困難的電腦：不會沒事把手牌丟光", a2 == null or a2.u != foe_p.hand[0].uid)
	# ---- 畫面：特效飛出來、連線時客人那邊也演
	me = dev_alley_game()
	speed = 1.0
	render()
	await frames(3)
	me.hand = [{uid = next_uid(), id = "c_tx_redo"}, {uid = next_uid(), id = "cat"}, {uid = next_uid(), id = "egg"}, {uid = next_uid(), id = "steak"}]
	render()
	await frames(3)
	play_card(0, me.hand[0].uid, null)
	await get_tree().create_timer(0.5).timeout
	await shot(OS.get_user_data_dir() + "/uitest_toss_hand.png")
	await dev_until(func() -> bool: return not busy, 400)
	me.hand = [{uid = next_uid(), id = "c_tx_burn"}]
	render()
	await frames(3)
	play_card(0, me.hand[0].uid, null)
	await get_tree().create_timer(0.45).timeout
	await shot(OS.get_user_data_dir() + "/uitest_toss_burn.png")
	await dev_until(func() -> bool: return not busy, 400)
	await dev_until(func() -> bool: return fx.get_child_count() == 0, 240)   # 等前面的粒子都飄完再數（視窗被蓋住時畫得慢，不等會數錯）
	var n0: int = fx.get_child_count()
	apply_fx({k = "toss", pi = 1, ids = ["cat", "egg"], deck = true})
	await dev_until(func() -> bool: return fx.get_child_count() > n0, 60)
	dev_check("連線時客人那邊也看得到燒牌的特效", fx.get_child_count() > n0)
	speed = keep_speed
	G = {}
	DB.load_custom()


## 本場紀錄（--uitest --only=count）：依照這場做過幾次來算的效果。十五項紀錄怎麼累積、每 N 次多一份、上限、門檻、
## 骰子點數再乘份數、打了沒效果會擋下來、電腦怎麼判斷、手牌上的小標和說明、連線的快照。
## 夜市怪談的三個機制：好兄弟（衍生物）、冥紙（洗進對手牌庫，抽到扣血再抽）、深夜（第 6 回合起才發動的效果）。
func dev_uitest_ghost() -> void:
	DB.load_custom()
	var keep_speed := speed
	DB.add_custom({cards = [
		{id = "c_gx_lamp", name = "測試提燈", type = "minion", cost = 1.0, atk = 1.0, hp = 1.0, rar = 0.0, text = "【收攤】召喚一個 1/1 的好兄弟。",
			deathrattle = [{op = "summon", count = 1.0, id = "ghost"}]},
		{id = "c_gx_clerk", name = "測試店員", type = "minion", cost = 2.0, atk = 2.0, hp = 2.0, rar = 0.0, text = "【登場】把 1 張【冥紙】洗進對手的牌庫。",
			battlecry = [{op = "curse", n = 1.0}]},
		{id = "c_gx_change", name = "測試找零", type = "spell", cost = 2.0, rar = 0.0, text = "把 2 張【冥紙】洗進對手的牌庫，抽 1 張牌。",
			play = [{op = "curse", n = 2.0}, {op = "draw", n = 1.0}]},
		{id = "c_gx_fire", name = "測試鬼火", type = "spell", cost = 1.0, rar = 0.0, target = "enemy", text = "造成 1 點傷害。【深夜】再造成 2 點傷害。",
			play = [{op = "damage_target", n = 1.0}, {op = "damage_target", n = 2.0, night = true}]},
		{id = "c_gx_moon", name = "測試月光", type = "spell", cost = 1.0, rar = 0.0, text = "【深夜】對敵方英雄造成 3 點傷害。",
			play = [{op = "damage_enemy_hero", n = 3.0, night = true}]},
		{id = "c_gx_stall", name = "測試空攤", type = "minion", cost = 5.0, atk = 0.0, hp = 7.0, rar = 0.0, text = "【打烊】召喚 1 個【好兄弟】。【深夜】再召喚 1 個。",
			end_turn = [{op = "summon", count = 1.0, id = "ghost"}, {op = "summon", count = 1.0, id = "ghost", night = true}]},
		{id = "c_gx_dice", name = "測試夜骰", type = "spell", cost = 1.0, rar = 0.0, text = "擲骰子。",
			play = [{op = "roll", night = true}, {op = "draw", n = 1.0}]},
	]})
	var cards := DB.CARDS
	dev_check("好兄弟是 1/1 的衍生物、冥紙是抽到就發動的壞牌：都不能放進牌組，圖和動畫都在", int(cards.ghost.atk) == 1 and int(cards.ghost.hp) == 1 and not cards.ghost.has("rar")
		and DB.is_curse("joss") and not cards.joss.has("rar") and not DB.is_curse("ghost") and art_tex("ghost") != null and art_tex("joss") != null
		and ResourceLoader.exists("res://art/anim/ghost.png") and ResourceLoader.exists("res://art/anim/joss.png"))
	dev_check("自訂卡讀得進「洗冥紙」和【深夜】；骰子本身不能掛深夜", str(cards.c_gx_clerk.battlecry[0].op) == "curse" and int(cards.c_gx_change.play[0].n) == 2
		and not cards.c_gx_fire.play[0].has("night") and cards.c_gx_fire.play[1].get("night", false) == true and not cards.c_gx_dice.play[0].has("night")
		and DB.has_night(cards.c_gx_fire) and DB.has_night(cards.c_gx_stall) and not DB.has_night(cards.c_gx_clerk))
	var tips := str(tips_for(cards.c_gx_stall)) + str(tips_for(cards.c_gx_clerk))
	dev_check("卡片說明會解釋好兄弟、冥紙、深夜", tips.contains(str(DB.KW.ghost.tip)) and tips.contains(str(DB.KW.joss.tip)) and tips.contains(str(DB.KW.night.tip))
		and str(tips_for(cards.c_gx_lamp)).contains(str(DB.KW.ghost.tip)) and tips_for(cards.c_gx_stall).count(DB.KW.ghost) == 1 and tips_for(cards.c_gx_stall).count(DB.KW.night) == 1)
	# ---- 好兄弟
	var me := dev_alley_game()
	var foe_p := P(1)
	me.hand = [{uid = next_uid(), id = "c_gx_lamp"}]
	await play_card(0, me.hand[0].uid, null)
	damage(me.board[0], 5)
	await resolve_deaths()
	dev_check("提燈的手下陣亡：留下一個 1/1 的好兄弟", me.board.size() == 1 and str(me.board[0].id) == "ghost" and int(me.board[0].atk) == 1 and int(me.board[0].hp) == 1)
	# ---- 冥紙：洗進對手的牌庫
	var deck0: int = foe_p.deck.size()
	me.hand = [{uid = next_uid(), id = "c_gx_clerk"}, {uid = next_uid(), id = "c_gx_change"}]
	await play_card(0, me.hand[0].uid, null)
	dev_check("登場洗 1 張冥紙進對手的牌庫", foe_p.deck.size() == deck0 + 1 and curse_n(1) == 1 and curse_n(0) == 0)
	var v0 := eval_state(0)
	await play_card(0, me.hand[0].uid, null)
	dev_check("法術再洗 2 張：對手牌庫共 3 張冥紙，自己照樣抽 1 張牌", curse_n(1) == 3 and foe_p.deck.size() == deck0 + 3 and me.hand.size() == 1)
	render()
	await frames(2)
	dev_check("牌庫旁邊寫著被塞了幾張冥紙", dev_text_list(deck_boxes[1]).any(func(t: String) -> bool: return t.contains("冥紙 3")) and not dev_text_list(deck_boxes[0]).any(func(t: String) -> bool: return t.contains("冥紙")))
	foe_p.deck = foe_p.deck.filter(func(x: Dictionary) -> bool: return not DB.is_curse(str(x.id)))
	var v_clean := eval_state(0)
	curse_deck(1, 2)
	dev_check("電腦知道對手牌庫裡有冥紙是好事（不會當成幫對手補牌）", eval_state(0) > v_clean + 1.0 and v0 > -99999.0)
	# ---- 冥紙：抽到就發動
	foe_p.deck = [{uid = next_uid(), id = "lil"}, {uid = next_uid(), id = "joss"}]
	foe_p.hand = []
	var hp0: int = foe_p.hero.hp
	draw_card(1)
	dev_check("抽到冥紙：受到 2 點傷害、再抽一張，冥紙不進手牌", foe_p.hero.hp == hp0 - DB.CURSE_DMG and foe_p.hand.size() == 1 and str(foe_p.hand[0].id) == "lil" and foe_p.deck.is_empty() and DB.CURSE_DMG == 2)
	foe_p.deck = [{uid = next_uid(), id = "lil"}, {uid = next_uid(), id = "joss"}, {uid = next_uid(), id = "joss"}]
	foe_p.hand = []
	hp0 = foe_p.hero.hp
	draw_card(1)
	dev_check("連續兩張冥紙：扣 4 點，抽到第三張才是真的牌", foe_p.hero.hp == hp0 - 4 and foe_p.hand.size() == 1 and foe_p.deck.is_empty())
	foe_p.deck = [{uid = next_uid(), id = "lil"}, {uid = next_uid(), id = "joss"}]
	foe_p.hand = []
	foe_p.hero.hp = 2
	draw_card(1)
	dev_check("冥紙剛好把攤販打倒：不再往下抽", foe_p.hero.hp <= 0 and foe_p.hand.is_empty() and foe_p.deck.size() == 1)
	foe_p.hero.hp = 20
	# ---- 冥紙偷不走、複製不到、三選一挑不到
	foe_p.deck = [{uid = next_uid(), id = "joss"}, {uid = next_uid(), id = "joss"}]
	G["jinx"] = true
	me.hand = []
	dev_check("對手牌庫只剩冥紙：偷不到牌，冥紙還在", not steal(0, true) and me.hand.is_empty() and foe_p.deck.size() == 2)
	await run_effect([{op = "copy_deck", n = 2}], 0, null, null)
	dev_check("複製對手牌庫的牌：複製不到冥紙", me.hand.is_empty())
	foe_p.deck.append({uid = next_uid(), id = "lil"})
	dev_check("牌庫裡有真的牌：偷到的一定是那一張", steal(0, true) and me.hand.size() == 1 and str(me.hand[0].id) == "lil" and curse_n(1) == 2)
	me.deck = [{uid = next_uid(), id = "joss"}, {uid = next_uid(), id = "cat"}]
	dev_check("從自己牌庫三選一：挑不到冥紙", pick_pool(0, "deck") == ["cat"])
	# ---- 深夜
	me = dev_alley_game()
	foe_p = P(1)
	G.turn = DB.NIGHT_ROUND * 2 - 2   # 第 5 回合的後手
	me.hand = [{uid = next_uid(), id = "c_gx_fire"}, {uid = next_uid(), id = "c_gx_moon"}, {uid = next_uid(), id = "c_gx_fire"}, {uid = next_uid(), id = "c_gx_moon"}]
	dev_check("第 5 回合還不是深夜：只有深夜效果的法術先擋下來並說明原因，小標是暗的", not is_night() and round_no() == 5 and why_unplayable(0, me.hand[1].uid).contains("深夜")
		and why_unplayable(0, me.hand[0].uid) == "" and cnt_chip("c_gx_moon", 0) == ["深夜", false] and cnt_chip("c_gx_fire", 0) == ["深夜", false])
	hp0 = foe_p.hero.hp
	await play_card(0, me.hand[0].uid, foe_p.hero)
	dev_check("深夜之前：鬼火只打 1 點", foe_p.hero.hp == hp0 - 1)
	me.board = [mk_minion("c_gx_stall", 0)]
	await run_effect(cards.c_gx_stall.end_turn, 0, me.board[0], null)
	dev_check("深夜之前：打烊只召喚 1 個好兄弟", me.board.size() == 2 and str(me.board[1].id) == "ghost")
	G.turn = DB.NIGHT_ROUND * 2 - 1   # 第 6 回合的先手
	dev_check("第 6 回合起是深夜：法術可以打了，小標亮起來", is_night() and round_no() == DB.NIGHT_ROUND and DB.NIGHT_ROUND == 6 and why_unplayable(0, me.hand[0].uid) == ""
		and cnt_chip("c_gx_moon", 0) == ["深夜", true])
	hp0 = foe_p.hero.hp
	await play_card(0, me.hand[0].uid, null)
	dev_check("深夜：月光打 3 點", foe_p.hero.hp == hp0 - 3)
	hp0 = foe_p.hero.hp
	await play_card(0, me.hand[0].uid, foe_p.hero)
	dev_check("深夜：鬼火 1 點再加 2 點", foe_p.hero.hp == hp0 - 3)
	await run_effect(cards.c_gx_stall.end_turn, 0, me.board[0], null)
	dev_check("深夜：打烊召喚 2 個好兄弟", me.board.size() == 4 and me.board.filter(func(m: Dictionary) -> bool: return str(m.id) == "ghost").size() == 3)
	render()
	await frames(2)
	dev_check("有深夜的卡在場：回合數後面掛「深夜」", turn_lbl.text.ends_with("・深夜") and night_in_play())
	speed = 0.3
	render()
	await frames(3)
	await shot(OS.get_user_data_dir() + "/uitest_ghost.png")
	speed = keep_speed
	# ---- 電腦：深夜之前不出只有深夜效果的法術，深夜就出
	me = dev_alley_game()
	foe_p = P(1)
	G.active = 1
	foe_p.power_used = true
	foe_p.hand = [{uid = next_uid(), id = "c_gx_moon"}]
	me.hero.hp = 3
	G.turn = 8
	dev_check("電腦：還沒深夜，只有深夜效果的法術不出", ai_pick_card(1) == null)
	G.turn = DB.NIGHT_ROUND * 2
	var act = await think(1)
	dev_check("電腦：深夜了、剛好能贏就會打", act != null and act.k == "play" and act.u == foe_p.hand[0].uid)
	foe_p.hand = [{uid = next_uid(), id = "c_gx_change"}]
	me.hero.hp = 30
	me.deck = [{uid = next_uid(), id = "lil"}, {uid = next_uid(), id = "lil"}, {uid = next_uid(), id = "lil"}]
	foe_p.deck = [{uid = next_uid(), id = "lil"}, {uid = next_uid(), id = "lil"}]
	act = await think(1)
	dev_check("電腦：會把冥紙塞進玩家的牌庫", act != null and act.k == "play" and act.u == foe_p.hand[0].uid)
	# ---- 三選一「指定的卡」：名單跟著效果走，名單裡的卡可以是只有這裡才拿得到的特殊卡
	var warn: Array = DB.add_custom({cards = [
		{id = "c_gx_k1", name = "測試無頭將軍", type = "minion", cost = 7.0, atk = 7.0, hp = 7.0, rar = 3.0, token = true, text = ""},
		{id = "c_gx_k2", name = "測試紅衣小孩", type = "minion", cost = 5.0, atk = 6.0, hp = 3.0, rar = 3.0, token = true, text = ""},
		{id = "c_gx_k3", name = "測試水鬼", type = "minion", cost = 6.0, atk = 4.0, hp = 8.0, rar = 3.0, token = true, text = ""},
		{id = "c_gx_k4", name = "測試大頭鬼", type = "minion", cost = 8.0, atk = 8.0, hp = 8.0, rar = 4.0, token = true, text = ""},
		{id = "c_gx_q", name = "測試任務", type = "quest", cost = 0.0, rar = 3.0, text = "", quest = {k = "summon", n = 3.0}, play = [{op = "draw", n = 1.0}]},
		{id = "c_gx_book", name = "測試怪談", type = "spell", cost = 2.0, rar = 1.0, text = "【三選一】怪談手下。",
			play = [{op = "pick", from = "list", pname = "怪談手下", ids = ["c_gx_k1", "c_gx_k2", "c_gx_k3", "c_gx_k4", "c_gx_k1", "c_gx_nope", "c_gx_q", "c_gx_book"]}]},
		{id = "c_gx_two", name = "測試兩張", type = "spell", cost = 1.0, rar = 1.0, text = "【三選一】特別的卡。",
			play = [{op = "pick", from = "list", ids = ["c_gx_k1", "cat"]}]},
		{id = "c_gx_none", name = "測試空名單", type = "spell", cost = 1.0, rar = 1.0, text = "抽 1 張牌。",
			play = [{op = "pick", from = "list", ids = ["c_gx_nope"]}, {op = "draw", n = 1.0}]},
		{id = "c_gx_king", name = "測試鬼王", type = "hero", cost = 3.0, rar = 4.0, token = true, text = "英雄能力變成「怪談大全」（2 費）：【三選一】怪談手下。",
			power_name = "怪談大全", power_cost = 2.0, power_text = "【三選一】怪談手下。",
			power = [{op = "pick", from = "list", pname = "怪談手下", ids = ["c_gx_k1", "c_gx_k2", "c_gx_k3", "c_gx_k4"]}]},
	]})
	var kings := ["c_gx_k1", "c_gx_k2", "c_gx_k3", "c_gx_k4"]
	var book: Dictionary = cards.c_gx_book.play[0]
	dev_check("指定的卡：名單讀得進來，重複的、不存在的、任務卡和自己都拿掉，名字留著", str(book.from) == "list" and book.ids == kings and str(book.pname) == "怪談手下"
		and not cards.c_gx_two.play[0].has("pname") and cards.c_gx_two.play[0].ids == ["c_gx_k1", "cat"])
	dev_check("名單全空的三選一整個拿掉（會提醒），其他效果留著", cards.c_gx_none.play.size() == 1 and str(cards.c_gx_none.play[0].op) == "draw" and not warn.is_empty())
	dev_check("特殊卡不在卡包和一般的三選一裡，只有指定的名單挑得到", kings.all(func(id: String) -> bool: return not DB.pool().has(id))
		and DB.PICKS.has("list") and DB.pick_lists(cards.c_gx_book).size() == 1 and DB.pick_lists(cards.c_gx_lamp).is_empty())
	me = dev_alley_game()
	foe_p = P(1)
	dev_check("一般的手下三選一挑不到特殊卡，指定的名單就是那幾張", kings.all(func(id: String) -> bool: return not pick_pool(0, "minion").has(id) and not pick_pool(0, "big").has(id))
		and pick_pool(0, "list", book.ids) == kings and pick_pool(0, "list", ["c_gx_k1", "c_gx_q", "nope_x"]) == ["c_gx_k1"] and pick_pool(0, "list").is_empty())
	var ptip := str(tips_for(cards.c_gx_book))
	dev_check("說明會列出這組卡有哪幾張", ptip.contains("怪談手下（4 張）") and ptip.contains("測試無頭將軍") and ptip.contains("測試大頭鬼") and ptip.contains(str(DB.KW.pick.tip))
		and str(tips_for(cards.c_gx_two)).contains("%s（2 張）" % DB.PICK_NAME))
	# 自己挑：畫面上寫這組卡的名字，亮出來的三張都在名單裡
	speed = keep_speed
	me.hand = []
	do_pick.call(0, "list", book.ids, "怪談手下")   # 不等它：會停在三選一那裡等人挑
	for i in 40:
		await frames(1)
		if G.has("offer"):
			break
	await frames(2)
	var of: Dictionary = G.get("offer", {})
	var offered: Array = of.get("ids", [])
	dev_check("自己挑：跳出三選一，三張都是名單裡的卡，標題寫這組卡的名字", pick_layer.visible and offered.size() == 3 and offered.all(func(id) -> bool: return kings.has(str(id)))
		and str(of.get("pname", "")) == "怪談手下" and dev_text_list(pick_layer).any(func(t: String) -> bool: return t.begins_with("怪談手下：點一張放進手牌")))
	dev_check("連線：客人那邊收到的三選一也帶著名字", str(snapshot_for_guest().get("offer", {}).get("pname", "")) == "怪談手下" or net_mode == "")
	speed = 0.3
	await frames(3)
	await shot(OS.get_user_data_dir() + "/uitest_ghost_pick.png")
	speed = keep_speed
	var want := str(offered[1]) if offered.size() > 1 else ""
	choose_pick(1)
	await frames(4)
	dev_check("挑了就拿到那張特殊卡", me.hand.size() == 1 and str(me.hand[0].id) == want and not G.has("offer") and not pick_layer.visible)
	# 從手牌打出那張法術（電腦幫忙挑）：效果會把名單帶進去
	bot_turn = true
	me.hand = [{uid = next_uid(), id = "c_gx_book"}]
	await play_card(0, me.hand[0].uid, null)
	dev_check("打出法術：手上換成名單裡的一張卡", me.hand.size() == 1 and kings.has(str(me.hand[0].id)))
	# 名單只有兩張：亮兩張
	me.hand = []
	await do_pick(0, "list", ["c_gx_k1", "cat"], DB.PICK_NAME)
	dev_check("名單只有兩張也能挑（電腦挑）", me.hand.size() == 1 and ["c_gx_k1", "cat"].has(str(me.hand[0].id)))
	me.hand = []
	await do_pick(0, "list", [], DB.PICK_NAME)
	dev_check("名單是空的：沒有卡可以挑，不會出錯", me.hand.is_empty())
	# 角色卡：能力是從指定的卡三選一
	me.hand = [{uid = next_uid(), id = "c_gx_king"}]
	me.power_used = true
	await play_card(0, me.hand[0].uid, null)
	var pw := power_of(0)
	dev_check("打出角色卡：變身，能力換成「怪談大全」，這回合就能用", form_of(0) == "c_gx_king" and str(pw.name) == "怪談大全" and int(pw.cost) == 2 and str(pw.eff.from) == "list"
		and pw.eff.ids == kings and me.hand.is_empty() and power_ready(0))
	var coins0: int = me.coins
	await use_power(0, null)
	dev_check("用能力：花 2 枚銅板，從名單挑一張強力手下", me.coins == coins0 - 2 and me.hand.size() == 1 and kings.has(str(me.hand[0].id)) and did_n(0, "pick") >= 2)
	me.hand = []
	for i in MAX_HAND:
		me.hand.append({uid = next_uid(), id = "lil"})
	me.power_used = false
	dev_check("手牌滿了：能力先擋下來", power_full(power_of(0), me))
	me.hand = []
	bot_turn = false
	# 電腦：把角色卡和這張法術都當成值得出的牌
	me = dev_alley_game()
	foe_p = P(1)
	G.active = 1
	foe_p.power_used = true
	foe_p.hand = [{uid = next_uid(), id = "c_gx_book"}]
	dev_check("電腦：指定名單的三選一照樣會出", ai_pick_card(1) != null and ai_pick_card(1).uid == foe_p.hand[0].uid)
	for id in ["c_gx_lamp", "c_gx_clerk", "c_gx_change", "c_gx_fire", "c_gx_moon", "c_gx_stall", "c_gx_dice",
			"c_gx_k1", "c_gx_k2", "c_gx_k3", "c_gx_k4", "c_gx_q", "c_gx_book", "c_gx_two", "c_gx_none", "c_gx_king"]:
		DB.CARDS.erase(id)
	DB.load_custom()
	show_start()


func dev_uitest_count() -> void:
	DB.load_custom()
	var keep_speed := speed
	DB.add_custom({cards = [
		{id = "c_cx_s1", name = "測試暗招甲", type = "secret", cost = 1.0, rar = 0.0, text = "對手使用攤販能力時，抽 1 張牌。",
			secret = {k = "foe_power"}, play = [{op = "draw", n = 1.0}]},
		{id = "c_cx_s2", name = "測試暗招乙", type = "secret", cost = 1.0, rar = 0.0, text = "對手的回合結束時，抽 1 張牌。",
			secret = {k = "foe_end"}, play = [{op = "draw", n = 1.0}]},
		{id = "c_cx_dart", name = "測試飛鏢", type = "spell", cost = 1.0, rar = 0.0, text = "你這場每設下過 1 個暗招，對一個隨機敵人造成 1 點傷害。",
			play = [{op = "damage_random_enemy", n = 1.0, times = 1.0, cnt = "secret", per = 1.0}]},
		{id = "c_cx_read", name = "測試讀書", type = "spell", cost = 1.0, rar = 0.0, text = "你這場每打出過 2 張法術，抽 1 張牌（最多 2 次）。",
			play = [{op = "draw", n = 1.0, cnt = "spell", per = 2.0, cap = 2.0}]},
		{id = "c_cx_need", name = "測試大招", type = "spell", cost = 1.0, rar = 0.0, text = "如果你這場打出過至少 3 張法術，對敵方英雄造成 5 點傷害。",
			play = [{op = "damage_enemy_hero", n = 5.0, cnt = "spell", need = 3.0}]},
		{id = "c_cx_grow", name = "測試老兵", type = "minion", cost = 1.0, atk = 1.0, hp = 1.0, rar = 0.0, text = "【登場】你這場每打出過 1 個手下，自己 +1/+1。",
			battlecry = [{op = "buff_self", a = 1.0, h = 1.0, cnt = "minion", per = 1.0}]},
		{id = "c_cx_wipe", name = "測試掃街", type = "spell", cost = 1.0, rar = 0.0, text = "如果你這場有至少 2 個友方手下陣亡，消滅所有敵方手下。",
			play = [{op = "destroy_enemies", cnt = "died", per = 1.0, need = 2.0}]},
		{id = "c_cx_snipe", name = "測試狙擊", type = "spell", cost = 1.0, rar = 0.0, target = "enemy", text = "你這場每用過 1 次攤販能力，對一個敵人造成 2 點傷害。",
			play = [{op = "damage_target", n = 2.0, cnt = "power", per = 1.0}]},
		{id = "c_cx_luck", name = "測試賭一把", type = "spell", cost = 1.0, rar = 0.0, text = "擲骰子，你這場每打出過 1 張法術，對敵方英雄造成等同點數的傷害。",
			play = [{op = "roll"}, {op = "damage_enemy_hero", n = 1.0, dice = "n", cnt = "spell", per = 1.0}]},
		{id = "c_cx_mix", name = "測試混搭", type = "spell", cost = 1.0, rar = 0.0, text = "抽 1 張牌；你這場每擲過 1 次骰子，獲得 1 枚銅板。",
			play = [{op = "draw", n = 1.0}, {op = "gain_coin", n = 1.0, cnt = "dice", per = 1.0}, {op = "coin_if", n = 1.0, cond = "hp_lower", cnt = "dice", per = 1.0}]},
		{id = "c_cx_ghost", name = "測試守靈", type = "minion", cost = 1.0, atk = 1.0, hp = 1.0, rar = 0.0, text = "【收攤】你這場每有 1 個友方手下陣亡，召喚一個小弟（最多 2 次）。",
			deathrattle = [{op = "summon", count = 1.0, id = "lil", cnt = "died", per = 1.0, cap = 2.0}]},
	]})
	var cards := DB.CARDS
	var dart: Dictionary = cards.c_cx_dart.play[0]
	dev_check("看本場紀錄的自訂卡讀得進來（紀錄、每幾次、上限、門檻）", str(dart.cnt) == "secret" and int(dart.per) == 1 and not dart.has("cap")
		and int(cards.c_cx_read.play[0].per) == 2 and int(cards.c_cx_read.play[0].cap) == 2 and int(cards.c_cx_need.play[0].need) == 3 and not cards.c_cx_need.play[0].has("per"))
	dev_check("沒有數字可以乘的效果只能用門檻；已經有條件的效果不能再看紀錄", int(cards.c_cx_wipe.play[0].need) == 2 and not cards.c_cx_wipe.play[0].has("per")
		and not cards.c_cx_mix.play[2].has("cnt") and str(cards.c_cx_mix.play[1].cnt) == "dice")
	# ---- 一次都沒做過：沒有效果，先擋下來
	var me := dev_alley_game()
	var foe_p := P(1)
	me.hand = [{uid = next_uid(), id = "c_cx_dart"}]
	dev_check("還沒設下過暗招：飛鏢打了沒效果，先擋下來並說明原因", why_unplayable(0, me.hand[0].uid).contains("設下的暗招") and cnt_chip("c_cx_dart", 0) == ["×0", false])
	# ---- 設下兩個暗招（一個從手牌打、一個用效果蓋），飛鏢打 2 點
	me.hand = [{uid = next_uid(), id = "c_cx_s1"}, {uid = next_uid(), id = "c_cx_dart"}]
	await play_card(0, me.hand[0].uid, null)
	me.deck.append({uid = next_uid(), id = "c_cx_s2"})
	await put_secret(0, true)
	dev_check("從手牌打出、用效果蓋下的暗招都算", did_n(0, "secret") == 2 and did_n(1, "secret") == 0 and secrets_of(0).size() == 2)
	var hp0: int = foe_p.hero.hp
	dev_check("手牌小標寫現在算幾份", cnt_chip("c_cx_dart", 0) == ["×2", true] and why_unplayable(0, me.hand[0].uid) == "")
	await play_card(0, me.hand[0].uid, null)
	dev_check("設下過 2 個暗招：飛鏢造成 2 次 1 點傷害", foe_p.hero.hp == hp0 - 2)
	dev_check("打出的法術等結算完才記一張", did_n(0, "spell") == 1)
	# ---- 暗招翻開
	G.active = 1
	await spring("foe_power")
	G.active = 0
	dev_check("暗招翻開算一次，只翻開條件符合的那張", did_n(0, "flip") == 1 and secrets_of(0).size() == 1 and did_n(0, "secret") == 2)
	# ---- 每 2 張一份、上限 2 份；自己這張不算
	me.hand = [{uid = next_uid(), id = "c_cx_read"}]
	dev_check("打出過 1 張法術、每 2 張才一份：還沒有效果", why_unplayable(0, me.hand[0].uid) != "")
	me.did["spell"] = 3
	var hand0: int = me.hand.size()
	await play_card(0, me.hand[0].uid, null)
	dev_check("打出過 3 張法術、每 2 張一份：抽 1 張", me.hand.size() == hand0 - 1 + 1 and did_n(0, "spell") == 4)
	me.did["spell"] = 9
	me.hand = [{uid = next_uid(), id = "c_cx_read"}]
	await play_card(0, me.hand[0].uid, null)
	dev_check("打出過 9 張法術：最多算 2 份，只抽 2 張", me.hand.size() == 2)
	# ---- 門檻
	me.did["spell"] = 2
	me.hand = [{uid = next_uid(), id = "c_cx_need"}]
	dev_check("門檻 3 張、只打過 2 張：小標寫 2/3，不能打", cnt_chip("c_cx_need", 0) == ["2/3", false] and why_unplayable(0, me.hand[0].uid) != "")
	me.did["spell"] = 5
	hp0 = foe_p.hero.hp
	dev_check("超過門檻：小標寫到門檻為止", cnt_chip("c_cx_need", 0) == ["3/3", true])
	await play_card(0, me.hand[0].uid, null)
	dev_check("打過 5 張、門檻 3 張：照原本的數字 5 點，不會乘", foe_p.hero.hp == hp0 - 5)
	# ---- 手下的登場：自己不算
	me.hand = [{uid = next_uid(), id = "c_cx_grow"}]
	await play_card(0, me.hand[0].uid, null)
	dev_check("第一個手下登場：還沒打出過別的手下，不強化", me.board[0].atk == 1 and me.board[0].hp == 1 and did_n(0, "minion") == 1)
	me.hand = [{uid = next_uid(), id = "cat"}, {uid = next_uid(), id = "c_cx_grow"}]
	await play_card(0, me.hand[0].uid, null)
	await play_card(0, me.hand[0].uid, null)
	dev_check("打出過 2 個手下：登場 +2/+2", me.board[2].atk == 3 and me.board[2].hp == 3 and did_n(0, "minion") == 3)
	# ---- 陣亡的紀錄、沒有數字的效果配門檻、收攤看自己也算
	me.board = [mk_minion("c_cx_ghost", 0)]
	foe_p.board = [mk_minion("cat", 1), mk_minion("egg", 1)]
	me.hand = [{uid = next_uid(), id = "c_cx_wipe"}]
	dev_check("友方還沒有手下陣亡：掃街不能打", why_unplayable(0, me.hand[0].uid) != "")
	me.board[0].hp = 0
	await resolve_deaths()
	dev_check("手下陣亡：自己這邊記陣亡、對手那邊記消滅", did_n(0, "died") == 1 and did_n(1, "kill") == 1 and did_n(0, "kill") == 0)
	dev_check("收攤看陣亡的紀錄：自己剛陣亡也算，召喚 1 個", me.board.size() == 1 and me.board[0].id == "lil")
	me.board[0].hp = 0
	await resolve_deaths()
	await play_card(0, me.hand[0].uid, null)
	dev_check("陣亡 2 個之後：掃街消滅所有敵方手下", foe_p.board.is_empty() and did_n(1, "died") == 2 and did_n(0, "kill") == 2)
	# ---- 其他幾項紀錄
	me = dev_alley_game()
	foe_p = P(1)
	foe_p.board = [mk_minion("steak", 1)]
	foe_p.hand = [{uid = next_uid(), id = "cat"}]
	me.hand = [{uid = next_uid(), id = "cat"}, {uid = next_uid(), id = "egg"}]
	me.hero.hp = 20
	await roll_die(0)
	discard_cards(0, 1)
	steal(0, false)
	freeze(foe_p.board[0], 0)
	heal(me.hero, 3, 0)
	fast_sim = true   # 三選一不要停下來等人挑
	await do_pick(0, "minion")
	fast_sim = false
	me.board = [mk_minion("cat", 0)]
	me.board[0].sick = false
	me.board[0].attacks_left = 1
	await attack(me.board[0], foe_p.hero)
	dev_check("擲骰子、捨棄、偷牌、凍結、回復、三選一、攻擊都各記一筆", did_n(0, "dice") == 1 and did_n(0, "discard") == 1 and did_n(0, "steal") == 1
		and did_n(0, "freeze") == 1 and did_n(0, "heal") == 3 and did_n(0, "pick") == 1 and did_n(0, "attack") == 1)
	await use_power(0, foe_p.hero)
	dev_check("用過攤販能力記一次", did_n(0, "power") == 1)
	# ---- 指定目標的效果：傷害乘份數，電腦也用乘過的數字挑目標
	await use_power(0, foe_p.hero)
	foe_p.board = [mk_minion("steak", 1)]
	foe_p.board[0].hp = 4
	foe_p.board[0].max_hp = 4
	me.hand = [{uid = next_uid(), id = "c_cx_snipe"}]
	var pick_t = ai_target(0, cards.c_cx_snipe.ai, valid_targets(0, "enemy"), false)
	dev_check("電腦挑目標時用乘過的傷害：2 次能力 × 2 點，剛好打掉 4 點生命的手下", pick_t != null and pick_t.uid == foe_p.board[0].uid)
	await play_card(0, me.hand[0].uid, foe_p.board[0])
	dev_check("用過 2 次能力：狙擊造成 4 點傷害", foe_p.board.is_empty())
	# ---- 骰子點數再乘份數；同一串裡不看紀錄的效果照常
	me.did["spell"] = 2
	dev_dice = [4]
	hp0 = foe_p.hero.hp
	me.hand = [{uid = next_uid(), id = "c_cx_luck"}]
	await play_card(0, me.hand[0].uid, null)
	dev_check("擲出 4 點、打出過 2 張法術：造成 8 點傷害", foe_p.hero.hp == hp0 - 8 and dev_dice.is_empty())
	me.did["dice"] = 0
	me.coins = 5
	me.hand = [{uid = next_uid(), id = "c_cx_mix"}]
	dev_check("有一個效果不看紀錄：照樣可以打", why_unplayable(0, me.hand[0].uid) == "")
	await play_card(0, me.hand[0].uid, null)
	dev_check("沒擲過骰子：只抽牌，不給銅板", me.hand.size() == 1 and me.coins == 4)
	# ---- 黑白切加量、說明、連線快照
	dev_check("看本場紀錄的卡不能加量（說明裡的數字會換錯），其他升級照常", DB.upgrade("c_cx_dart", "more") == "" and DB.upgrade("c_cx_mix", "more") == ""
		and DB.upgrade("c_cx_dart", "draw") != "" and DB.upgrade("c_cx_mix", "cost") != "")
	me.did["secret"] = 2
	foe_p["did"] = {secret = 1}
	var tip_text := str(tips_for(cards.c_cx_dart))
	dev_check("對戰中的說明寫出雙方現在各幾次", tip_text.contains("本場紀錄：設下的暗招") and tip_text.contains("你 2 個，對手 1 個"))
	dev_check("連線的客人拿得到雙方的本場紀錄", int(player_view(me, false).did.secret) == 2 and int(player_view(foe_p, true).did.secret) == 1)
	# ---- 電腦：有份數才打、沒有就不打；困難的電腦試打時不會動到真正的紀錄
	me = dev_alley_game()
	foe_p = P(1)
	G.active = 1
	foe_p.power_used = true
	foe_p.hand = [{uid = next_uid(), id = "c_cx_dart"}]
	me.hero.hp = 3   # 三支飛鏢剛好打倒：有份數的話一定值得出
	dev_check("電腦：一份都沒有的法術不出", ai_pick_card(1) == null and await think(1) == null)
	foe_p["did"] = {secret = 3}
	var act = await think(1)
	dev_check("電腦：有 3 份、剛好能贏就會打", ai_pick_card(1) != null and act != null and act.k == "play" and act.u == foe_p.hand[0].uid)
	dev_check("電腦試打之後，紀錄和手牌都沒被動到", did_n(1, "secret") == 3 and did_n(1, "spell") == 0 and foe_p.hand.size() == 1 and not dry)
	# ---- 畫面：手牌上的小標、滑過去的說明
	me = dev_alley_game()
	speed = 1.0
	me["did"] = {secret = 3, spell = 2}
	me.hand = [{uid = next_uid(), id = "c_cx_dart"}, {uid = next_uid(), id = "c_cx_need"}, {uid = next_uid(), id = "c_cx_grow"}, {uid = next_uid(), id = "cat"}]
	render()
	await frames(3)
	var chips := 0
	for c in me.hand:
		for ch in (nodes[c.uid] as Control).get_children():
			if ch is Label and ["×3", "2/3", "×0"].has(ch.text):
				chips += 1
	dev_check("手牌上看紀錄的三張卡各有一個小標，普通的卡沒有", chips == 3)
	await get_tree().create_timer(0.9).timeout   # 等手牌飛進來
	await shot(OS.get_user_data_dir() + "/uitest_count_hand.png")
	show_preview("c_cx_dart", nodes[me.hand[0].uid], "hand")
	await frames(3)
	await shot(OS.get_user_data_dir() + "/uitest_count.png")
	hide_preview()
	speed = keep_speed
	G = {}
	DB.load_custom()


## 頂級憨包的專屬登場動畫：每一張都有自己的一段、演出大約 5 秒、點一下可以跳過、設定可以改成簡短版。
## 截圖存成 uitest_show_1.png ～ uitest_show_4.png（開始、演到一半、快演完、對手那一邊）。
func dev_uitest_show() -> void:
	DB.load_custom()
	var keep_speed := speed
	var keep_fast: bool = prof.opt.fast
	var keep_show: bool = prof.opt.get("show", true)
	var dir := OS.get_user_data_dir()
	var tops: Array = DB.CARDS.keys().filter(func(id) -> bool: return DB.rar_of(id) >= 4 and not DB.CARDS[id].has("up"))
	var plain_ones: Array = tops.filter(func(id) -> bool: return ACTS.key_of(id) == "generic")
	dev_check("%d 張頂級憨包都有自己的登場動畫%s" % [tops.size(), "" if plain_ones.is_empty() else "：還沒做的 " + str(plain_ones.map(func(id) -> String: return str(DB.CARDS[id].name)))], tops.size() >= 7 and plain_ones.is_empty())
	var probe = ACTS.new()
	var keys := {}
	for id in tops:
		keys[ACTS.key_of(id)] = true
	dev_check("沒有兩張卡共用同一段動畫，每一段都寫了、聲音也排了", keys.size() == tops.size()
		and keys.keys().all(func(k) -> bool: return probe.has_method("_a_" + str(k)) and ACTS.CUES.has(k)))
	var missing: Array = []
	for k in ACTS.PICS:
		for pname in ACTS.PICS[k]:
			if art_tex(str(pname)) == null:
				missing.append(pname)
	dev_check("動畫用到的小圖都在%s" % ("" if missing.is_empty() else "：缺 " + str(missing)), missing.is_empty())
	probe.free()
	DB.add_custom({cards = [{id = "c_sx_new", name = "測試頂級", type = "minion", cost = 1.0, atk = 1.0, hp = 1.0, rar = 4.0, text = ""}]})
	dev_check("還沒做專屬動畫的新卡：演通用版", ACTS.key_of("c_sx_new") == "generic" and ACTS.dur_of("c_sx_new") < 4.0)
	# ---- 專屬背景
	var no_bg: Array = tops.filter(func(id) -> bool: return not ResourceLoader.exists("res://art/cardbg/%s.png" % id) or not ResourceLoader.exists("res://art/cardbg/%s_wide.png" % id))
	dev_check("%d 張頂級憨包都有自己的專屬背景（卡面一張、舞台用的寬版一張）%s" % [tops.size(), "" if no_bg.is_empty() else "：還沒畫的 " + str(no_bg.map(func(id) -> String: return str(DB.CARDS[id].name)))], no_bg.is_empty())
	dev_check("背景的大小：卡面 52x32、寬版 100x32；還沒畫的新頂級卡用通用的金光；不是頂級的卡沒有", scene_tex("fortune").get_size() == Vector2(52, 32) and scene_tex("fortune", true).get_size() == Vector2(100, 32)
		and scene_tex("c_sx_new") == load("res://art/cardbg/generic.png") and scene_tex("c_sx_new", true) == load("res://art/cardbg/generic_wide.png") and scene_tex("lil") == null and scene_tex("lil", true) == null)
	var face := make_card("fortune", 2.0)
	var face_bg: Array = face.get_children().filter(func(n) -> bool: return n is TextureRect and n.texture == scene_tex("fortune"))
	var face_art: Array = face.get_children().filter(func(n) -> bool: return n is TextureRect and n.texture != scene_tex("fortune"))
	var face2 := make_card("lil", 2.0)
	dev_check("卡面：頂級卡的圖框裡是專屬背景，在角色後面，框線再壓一次；一般的卡照舊", face_bg.size() == 1 and face_bg[0].size == Vector2(208, 128) and face_bg[0].position == Vector2(20, 38)
		and face.get_child(face_bg[0].get_index() + 1) is Panel and not face_art.is_empty() and face_art[0].get_index() > face_bg[0].get_index()
		and face2.get_children().filter(func(n) -> bool: return n is TextureRect and str(n.texture.resource_path).contains("cardbg")).is_empty())
	face.free()
	face2.free()
	# ---- 動畫的質感
	var lack: Array = ACTS.KEYS.values().filter(func(k) -> bool: return not ACTS.AMB.has(k) or not ACTS.AMB_KIND.has(ACTS.AMB[k]))
	dev_check("每一段動畫都排了飄在場上的小東西%s" % ("" if lack.is_empty() else "：缺 " + str(lack)), lack.is_empty() and ACTS.AMB_KIND.has(ACTS.AMB.generic))
	var feel = ACTS.new()
	feel.key = "inferno"
	feel.dur = ACTS.dur_of("inferno")
	feel.tex = art_tex("inferno")
	feel.font = font_bold
	feel.rate = 0.0
	fx.add_child(feel)
	var got: Array = []
	feel.cue.connect(func(kind: String, a, _b) -> void:
		if kind in ["stop", "flash", "shake"]:
			got.append("%s:%s" % [kind, str(a)]))
	feel.playing = true
	for i in 12:   # 一格一格往前走（主角已經從火裡升起來了）
		feel.t = 1.2 + i * 0.03
		await frames(1)
	dev_check("主角會留下前幾格的樣子（算速度、畫殘影用），重擊的時間點從震動的排程來", feel.trails.size() >= 1 and feel.trails[0].size() >= 5 and feel.vels.size() == feel.trails.size()
		and feel.hits.size() == 1 + ACTS.CUES.inferno.filter(func(c) -> bool: return str(c[1]) == "shake" and float(c[2]) >= 0.3).size())
	feel.t = 3.9
	await frames(2)
	dev_check("重擊會照力道頓一下（大的 100 毫秒、中的 50）；那個時間點已經排了閃光就不多閃", got.has("stop:100") and got.has("stop:50") and got.filter(func(x) -> bool: return str(x).begins_with("flash")).size() == 1
		and feel.flash_near(0.8) and not feel.flash_near(3.2))
	dev_check("擠壓的規則：落地壓成 1.25 x 0.8，0.22 秒彈回來；回位置之前先往反方向縮一下", ACTS.SQUASH == Vector2(1.25, 0.8) and is_equal_approx(ACTS.SQUASH_SEC, 0.22) and ACTS.ebi(0.3) < 0.0 and is_equal_approx(ACTS.ebi(1.0), 1.0))
	feel.queue_free()
	# ---- 設定和自動測試
	prof.opt["show"] = true
	dev_show = false
	dev_check("自動測試預設走簡短版（時間才抓得準）", not show_full())
	dev_show = true
	dev_check("設定是完整：演專屬登場動畫", show_full())
	prof.opt["show"] = false
	dev_check("設定改成簡短：不演", not show_full())
	prof.opt["show"] = true
	# ---- 實際演一次：財神爺，一般速度大約 5 秒
	prof.opt.fast = false
	speed = 1.0
	var me := dev_alley_game()
	start_layer.visible = false
	P(1).board = [mk_minion("sausage", 1), mk_minion("lil", 1), mk_minion("sausage", 1)]
	me.board = [mk_minion("lil", 0)]
	me.hand = [{uid = next_uid(), id = "fortune"}, {uid = next_uid(), id = "lil"}, {uid = next_uid(), id = "lil"}]
	render()
	await frames(3)
	busy = false
	var t0 := Time.get_ticks_msec()
	play_card(0, me.hand[0].uid, null)
	await pause(0.5)
	var act = fx.get_children().filter(func(n) -> bool: return n.get_script() == ACTS)
	dev_check("打出財神爺：牌桌上開始演它的登場動畫，卡面亮在左邊", show_on == "fortune" and act.size() == 1 and act[0].key == "fortune" and act[0].kind == "minion")
	var stg: Array = table_box.get_children().filter(func(n) -> bool: return n.has_meta("inner"))
	dev_check("專屬背景鋪在牌桌上當舞台（桌布上面、手下下面），從中間拉開到整張牌桌", stg.size() == 1 and stg[0].clip_contents and (stg[0].get_child(0) as TextureRect).texture == scene_tex("fortune", true)
		and absf(stg[0].size.x - (BOARD_RECT.size.x - 24)) < 2.0 and table_box.get_index() < rows[0].get_index())
	dev_check("主角最後要落的位置就是新手下站的那一格", act.size() == 1 and absf(act[0].goal.x - (96.0 + (1000.0 - 218.0) / 2 + 114.0 + 52.0)) < 1.0 and is_equal_approx(act[0].goal.y, 378.0))
	await shot(dir + "/uitest_show_1.png")
	await pause(1.6)
	await shot(dir + "/uitest_show_2.png")
	await pause(1.9)
	await shot(dir + "/uitest_show_3.png")
	while show_on != "" and Time.get_ticks_msec() - t0 < 9000:
		await get_tree().process_frame
	var took := (Time.get_ticks_msec() - t0) / 1000.0
	dev_check("演完大約 5 秒（實際 %.1f 秒，含中間三次截圖），動畫和接點擊的那一層都收乾淨了" % took, took > 4.2 and took < 5.8 and not intro_layer.visible
		and fx.get_children().filter(func(n) -> bool: return n.get_script() == ACTS and not n.is_queued_for_deletion()).is_empty())
	await pause(1.6)
	dev_check("演完舞台收起來了", table_box.get_children().filter(func(n) -> bool: return n.has_meta("inner") and not n.is_queued_for_deletion()).is_empty())
	dev_check("演完照常上場，【登場】也發動了", me.board.size() == 2 and me.board[1].id == "fortune" and int(me.max_coins) == 10)
	# ---- 快速模式短一點
	prof.opt.fast = true
	me.hand = [{uid = next_uid(), id = "koi"}]
	render()
	await frames(2)
	busy = false
	t0 = Time.get_ticks_msec()
	play_card(0, me.hand[0].uid, null)
	await pause(0.3)
	while show_on != "" and Time.get_ticks_msec() - t0 < 9000:
		await get_tree().process_frame
	took = (Time.get_ticks_msec() - t0) / 1000.0
	dev_check("快速模式：大約四分之三的時間（實際 %.1f 秒）" % took, took > 2.9 and took < 4.0)
	prof.opt.fast = false
	await pause(1.4)
	# ---- 點一下跳過
	me.hand = [{uid = next_uid(), id = "inferno"}]
	render()
	await frames(2)
	busy = false
	play_card(0, me.hand[0].uid, null)
	await pause(1.6)
	dev_check("地獄辣雞排王演到一半", show_on == "inferno")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	t0 = Time.get_ticks_msec()
	_intro_skip(click)
	while show_on != "" and Time.get_ticks_msec() - t0 < 3000:
		await get_tree().process_frame
	dev_check("點一下：動畫馬上收掉", Time.get_ticks_msec() - t0 < 300 and not intro_layer.visible)
	await pause(2.0)
	dev_check("跳過之後照常上場", me.board.any(func(m: Dictionary) -> bool: return m.id == "inferno"))
	# ---- 法術：演完卡面還在，後面的流程照舊
	me.hand = [{uid = next_uid(), id = "flood"}]
	me.board = []
	render()
	await frames(2)
	busy = false
	play_card(0, me.hand[0].uid, null)
	await pause(0.6)
	dev_check("頂級法術也演（千珠齊發），演完不會留在場上", show_on == "flood")
	while show_on != "" and Time.get_ticks_msec() - t0 < 20000:
		await get_tree().process_frame
	await pause(2.5)
	dev_check("法術演完效果照常發動：珍珠放滿了", me.board.size() == MAX_BOARD)
	# ---- 對手那一邊：上下顛倒過來演
	busy = true
	var theirs := func() -> void:
		fade_free(await show_play(1, "icelord", Vector2(W / 2, 90)))
	theirs.call()
	await pause(2.6)
	act = fx.get_children().filter(func(n) -> bool: return n.get_script() == ACTS)
	dev_check("對手打出八寶冰大帝：演在對手那一排，凍的是我這一排", show_on == "icelord" and act.size() == 1 and is_equal_approx(act[0].own_y, 218.0) and is_equal_approx(act[0].foe_y, 378.0) and act[0].up > 0.0)
	await shot(dir + "/uitest_show_4.png")
	while show_on != "" and Time.get_ticks_msec() - t0 < 30000:
		await get_tree().process_frame
	await pause(0.4)
	# ---- 連線：照房主說的版本演
	var short := func() -> void:
		await guest_play(1, "sage", false)
	short.call()
	await pause(0.5)
	dev_check("連線：房主說演簡短版，訪客就不演完整的", show_on == "")
	await pause(2.6)
	busy = false
	dev_show = false
	prof.opt.fast = keep_fast
	prof.opt["show"] = keep_show
	speed = keep_speed
	G = {}
	DB.load_custom()


## 把所有頂級憨包的卡面排在一起截圖（一頁 21 張），看專屬背景用：--shotstops=資料夾。
func dev_shots_tops(dir: String) -> void:
	sim = true
	DB.load_custom()
	start_layer.visible = false
	var ids: Array = DB.CARDS.keys().filter(func(id) -> bool: return DB.rar_of(id) >= 4 and not DB.CARDS[id].has("up"))
	var page := 0
	while page * 21 < ids.size():
		var veil := ColorRect.new()
		veil.color = Color("1c1430")
		veil.size = Vector2(W, H)
		fx.add_child(veil)
		for i in mini(21, ids.size() - page * 21):
			var c := make_card(str(ids[page * 21 + i]), 1.3, NO_COLOR, i % 2 == 1)
			veil.add_child(c)
			c.position = Vector2(26 + (i % 7) * 178, 8 + (i / 7) * 237)
		await frames(3)
		await shot("%s/tops_%d.png" % [dir, page])
		veil.queue_free()
		page += 1
	print("TOPS OK")
	get_tree().quit()


## 車輪戰逛夜市的動畫各截幾格，檢查畫面用：--shotswheel=資料夾。
func dev_shots_wheel(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	await frames(3)
	prof = new_profile()
	prof.opt.anim = true
	speed = 1.0
	G = {}
	show_start()
	prof.wheel = wheel_blank("wok")
	var w: Dictionary = prof.wheel
	w.phase = "road"
	for it in [["stall", 0, "goldfish", [0.5, 1.5, 1.9, 2.6]], ["strong", 2, "ice", [2.7]], ["boss", 9, "", [1.4, 2.1, 2.6, 2.9, 3.3, 4.2]], ["supply", 2, "", [0.4, 1.4]]]:
		w.stage = int(it[1])
		w.phase = "supply" if str(it[0]) == "supply" else "road"
		w.foe = str(it[2])
		w.last = ""
		w.hp = 17
		wheel_fix()
		wheel_seen = ""
		render_wheel()
		var t0 := Time.get_ticks_msec()
		for k in it[3].size():
			while (Time.get_ticks_msec() - t0) / 1000.0 < float(it[3][k]):
				await get_tree().process_frame
			await shot("%s/wheel_%s_%d.png" % [dir, it[0], k])


## 把每一張頂級憨包的登場動畫各截六格（第 10%、27%…93% 的地方），檢查畫面用：--shotsacts=資料夾，加 --acts=fortune,koi 只截指定的幾段，
## 加 --actside=1 改成對手打出的樣子。動畫是「時間的函式」，所以不用真的等它演，直接跳到那一秒畫出來就好。
func dev_shots_acts(dir: String) -> void:
	sim = true
	DB.load_custom()
	speed = 1.0
	var only: Array = []
	var side := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--acts="):
			only = Array(a.trim_prefix("--acts=").split(","))
		if a.begins_with("--actside="):
			side = clampi(int(a.trim_prefix("--actside=")), 0, 1)
	var me := dev_alley_game()
	start_layer.visible = false
	P(1).board = [mk_minion("sausage", 1), mk_minion("lil", 1), mk_minion("sausage", 1)]
	me.board = [mk_minion("lil", 0), mk_minion("sausage", 0)]
	me.hand = [{uid = next_uid(), id = "lil"}, {uid = next_uid(), id = "lil"}, {uid = next_uid(), id = "sausage"}, {uid = next_uid(), id = "lil"}]
	me.did = {flip = 6}
	render()
	await frames(4)
	var veil := ColorRect.new()
	veil.color = Color(0.03, 0.02, 0.08, 0.34)
	veil.size = Vector2(W, H)
	fx.add_child(veil)
	var ids: Array = DB.CARDS.keys().filter(func(id) -> bool: return DB.rar_of(id) >= 4 and not DB.CARDS[id].has("up"))
	ids.append("lil")   # 順便截通用版
	for id in ids:
		var k: String = ACTS.key_of(id)
		if not only.is_empty() and not only.has(k):
			continue
		var act = act_node(id, side)
		act.z_index = 26
		fx.add_child(act)
		var backdrop := stage_open(id, 0.01)   # 舞台直接拉開
		var marks: Array = [0.1, 0.27, 0.44, 0.61, 0.78, 0.93]
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--actat="):   # 指定截第幾秒（逗號分開），看重擊那一下用
				marks = Array(a.trim_prefix("--actat=").split(",")).map(func(x) -> float: return float(x) / float(act.dur))
		for i in marks.size():
			var at: float = float(act.dur) * float(marks[i])
			for back in [0.15, 0.125, 0.1, 0.075, 0.05, 0.025, 0.0]:   # 往前多走幾格：殘影和落地的灰塵要有前面幾格才畫得出來
				act.t = maxf(0.01, at - back)
				act.queue_redraw()
				await frames(1)
			await shot("%s/act_%s_%d.png" % [dir, k, i])
		act.queue_free()
		if backdrop != null:
			backdrop.queue_free()
	print("ACTS OK")
	get_tree().quit()


## 角色卡（廖添丁、夜市怪盜）、拿指定的卡、直接蓋暗招、暗招翻開的手下、新的翻開時機。
func dev_uitest_thief() -> void:
	DB.load_custom()
	var keep_speed := speed
	var cards := DB.CARDS
	var dir := OS.get_user_data_dir()
	var all: Array = DB.pool("", "s_thief")
	dev_check("夜市神偷幫至少有 25 張卡（之後在工作室加的也算），每一張的圖和動畫都在", all.size() >= 25 and all.all(func(id) -> bool:
		return ResourceLoader.exists("res://art/%s.png" % id) and ResourceLoader.exists("res://art/anim/%s.png" % id)))
	dev_check("角色卡廖添丁有圖，但不會出現在卡包、圖鑑和三選一", cards.has("c_hero_liao") and cards.c_hero_liao.type == "hero"
		and ResourceLoader.exists("res://art/c_hero_liao.png") and not DB.pool().has("c_hero_liao") and DB.is_solo("c_hero_liao"))
	var long: Array = []
	for id in all + ["c_hero_liao", "c_mxxbd9o8fu"]:
		for k in [1.0, 2.0]:
			var txt := card_text(cards[id])
			if font.get_multiline_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, 108 * k, card_text_size(txt, k)).y > 49 * k:
				long.append(cards[id].name)
	if not long.is_empty():
		print("說明放不下的卡：", long)
	dev_check("新卡的說明都放得下", long.is_empty())
	dev_check("新的翻開時機有 4 種", ["foe_first", "foe_big", "foe_swarm", "foe_end"].all(func(k) -> bool: return DB.SECRETS.has(k)))
	# ---- 挖西廖添丁：任務完成拿到角色卡
	var me := dev_alley_game()
	var foe := P(1)
	me["quest"] = {id = "c_mxxbd9o8fu", n = 0}
	quest_tick(0, "secret", 99)
	await quest_pay()
	dev_check("挖西廖添丁：任務完成，拿到角色卡廖添丁", me.hand.size() == 1 and me.hand[0].id == "c_hero_liao")
	# ---- 打出廖添丁：名字、頭像、能力都換掉，馬上三選一一張暗招
	me.power_used = true
	var hp0: int = me.hero.hp
	var deck0: int = me.deck.size()
	bot_turn = true   # 讓電腦幫忙挑，不用停下來等
	await play_card(0, me.hand[0].uid, null)
	dev_check("變成廖添丁：名字和頭像換掉，生命和牌庫不變", form_of(0) == "c_hero_liao" and hero_name(0) == "廖添丁" and hero_img(0) == "c_hero_liao"
		and me.hero.hp == hp0 and me.deck.size() == deck0)
	dev_check("變身時馬上三選一一張暗招", me.hand.size() == 1 and cards[me.hand[0].id].type == "secret")
	var pw := power_of(0)
	dev_check("英雄能力換成 1 費的暗招三選一，這回合可以馬上用", int(pw.cost) == 1 and pw.eff.op == "pick" and pw.eff.from == "secret" and power_ready(0))
	var c0: int = me.coins
	await use_power(0, null)
	bot_turn = false
	dev_check("用能力：花 1 枚銅板，拿到一張暗招", me.coins == c0 - 1 and me.hand.size() == 2 and cards[me.hand[1].id].type == "secret")
	me.hand.append({uid = next_uid(), id = "c_hero_liao"})
	dev_check("已經是廖添丁了，不能再變一次", why_unplayable(0, me.hand[2].uid).contains("已經是"))
	var sv: Dictionary = snapshot_for_guest()
	dev_check("連線：對手那邊也看得到你變身了", str(sv.players[1].form) == "c_hero_liao")
	speed = 1.0
	render()
	await pause(0.8)
	await shot(dir + "/uitest_thief_hero.png")
	speed = keep_speed
	var n0: int = fx.get_child_count()
	apply_fx({k = "form", pi = 1, id = "c_hero_liao"})
	await frames(2)
	dev_check("連線時客人那邊也演變身", fx.get_child_count() > n0)
	# ---- 夜市怪盜（可以收集的角色卡）：變身時蓋 2 張暗招，能力蓋 1 張
	me = dev_alley_game()
	foe = P(1)
	me.hand = [{uid = next_uid(), id = "c_th_thief"}]
	await play_card(0, me.hand[0].uid, null)
	dev_check("夜市怪盜：變身時隨機蓋下 2 張不一樣的暗招", hero_name(0) == "夜市怪盜" and me.secrets.size() == 2 and me.secrets[0].id != me.secrets[1].id)
	await use_power(0, null)
	dev_check("夜市怪盜的能力：再蓋 1 張，變成 3 張", me.secrets.size() == 3)
	me.secrets = ["c_al_peel", "c_al_slap", "c_al_tip", "c_al_recipe", "c_al_check", "c_al_third"].map(func(id: String) -> Dictionary: return {uid = next_uid(), id = id})
	await use_power(0, null)
	dev_check("蓋滿 6 個了再用也不會出錯", me.secrets.size() == 6)
	# ---- 直接蓋暗招、你每有一個暗招就強化、暗招便宜、有暗招才拿銅板
	me = dev_alley_game()
	foe = P(1)
	me.deck.append({uid = next_uid(), id = "c_al_peel"})
	var dn: int = me.deck.size()
	me.hand = [{uid = next_uid(), id = "c_th_lockpick"}]
	await play_card(0, me.hand[0].uid, null)
	dev_check("開鎖師傅：從牌庫拿暗招直接蓋上", me.secrets.size() == 1 and me.secrets[0].id == "c_al_peel" and me.deck.size() == dn - 1)
	me.hand = [{uid = next_uid(), id = "c_th_lockpick"}]
	await play_card(0, me.hand[0].uid, null)
	dev_check("牌庫沒有暗招了：只上場，不會出錯", me.secrets.size() == 1 and me.board.size() == 2)
	me.hand = [{uid = next_uid(), id = "c_th_deal"}]
	await play_card(0, me.hand[0].uid, null)
	var ss: Array = me.secrets.map(func(s: Dictionary) -> String: return str(s.id))
	dev_check("黑市交易：隨機蓋 2 張，不會和已經蓋的同名", ss.size() == 3 and ss[1] != ss[0] and ss[2] != ss[0] and ss[2] != ss[1])
	me.hand = [{uid = next_uid(), id = "c_th_lookout"}]
	await play_card(0, me.hand[0].uid, null)
	var look: Dictionary = me.board[me.board.size() - 1]
	dev_check("把風小弟：有 3 個暗招，變成 4/1", look.atk == 4 and look.hp == 1)
	var c1: int = me.coins
	me.hand = [{uid = next_uid(), id = "c_th_fence"}]
	await play_card(0, me.hand[0].uid, null)
	dev_check("贓物販子：有暗招就拿 2 枚銅板", me.coins == c1 - 3 + 2)
	summon(0, "c_th_advisor")
	dev_check("暗巷軍師：暗招少 1 費，手下不會", card_cost(0, "c_al_slap") == int(cards.c_al_slap.cost) - 1 and card_cost(0, "lil") == int(cards.lil.cost))
	# ---- 新的翻開時機
	me = dev_alley_game()
	foe = P(1)
	G.active = 1
	foe.coins = 30
	me.secrets = [{uid = next_uid(), id = "c_th_first"}]
	var h0: int = me.hand.size()
	foe.hand = [{uid = next_uid(), id = "lil"}, {uid = next_uid(), id = "lil"}]
	await play_card(1, foe.hand[0].uid, null)
	dev_check("先下手為強：對手打出第一張牌之後，抽 1 張、再蓋 1 張", me.hand.size() == h0 + 1 and me.secrets.size() == 1)
	me.secrets = [{uid = next_uid(), id = "c_th_first"}]
	await play_card(1, foe.hand[0].uid, null)
	dev_check("第二張牌不會翻開", me.secrets.size() == 1 and me.secrets[0].id == "c_th_first")
	var big := ""
	for id in DB.pool("neutral"):
		if cards[id].type == "minion" and int(cards[id].cost) >= 5 and not cards[id].has("battlecry"):
			big = str(id)
			break
	me.secrets = [{uid = next_uid(), id = "c_th_hijack"}]
	me.hand = []
	foe.hand = [{uid = next_uid(), id = big}]
	await play_card(1, foe.hand[0].uid, null)
	dev_check("黑吃黑：對手打出 5 費以上的牌，複製一張給你", big != "" and me.hand.size() == 1 and me.hand[0].id == big and me.secrets.is_empty())
	foe.board = []
	summon(1, "lil")
	summon(1, "lil")
	me.secrets = [{uid = next_uid(), id = "c_th_crowd"}]
	foe.hand = [{uid = next_uid(), id = "lil"}]
	await play_card(1, foe.hand[0].uid, null)
	dev_check("人多手雜：對手場上到 3 個手下，消滅剛上場的那個", foe.board.filter(func(m: Dictionary) -> bool: return m.hp > 0).size() == 2 and me.secrets.is_empty())
	summon(0, "c_th_flyer")
	summon(0, "c_th_pocket")
	var fly: Dictionary = me.board[0]
	me.secrets = [{uid = next_uid(), id = "c_th_closing"}]
	foe.hand = [{uid = next_uid(), id = "lil"}, {uid = next_uid(), id = "lil"}]
	me.hand = []
	await end_turn(1)
	dev_check("收攤突襲：對手的回合結束時，所有敵方手下受 2 點傷害", foe.board.filter(func(m: Dictionary) -> bool: return m.hp > 0).is_empty() and me.secrets.is_empty())
	dev_check("夜市飛賊：暗招翻開時 +1/+1", fly.atk == 3 + 1 and fly.hp == 2 + 1)
	dev_check("巷口扒手：暗招翻開時偷對手 1 張手牌", me.hand.size() == 1 and foe.hand.size() == 1)
	G.active = 1
	foe.board = []
	summon(1, "big_doll")
	var att: Dictionary = foe.board[0]
	att.attacks_left = 1
	var mhp: int = me.hero.hp
	me.secrets = [{uid = next_uid(), id = "c_th_net"}]
	await attack(att, me.hero)
	await resolve_deaths()
	dev_check("天羅地網：攻擊英雄的手下被消滅，攻擊取消", foe.board.is_empty() and me.hero.hp == mhp)
	# ---- 暗招最多 6 個
	me = dev_alley_game()
	foe = P(1)
	me.hand = ["c_al_peel", "c_al_slap", "c_al_tip", "c_al_recipe", "c_al_check", "c_al_third", "c_al_ice"].map(func(id: String) -> Dictionary: return {uid = next_uid(), id = id})
	for i in 6:
		await play_card(0, me.hand[0].uid, null)
	dev_check("暗招最多蓋 6 個，第 7 個不能蓋", me.secrets.size() == 6 and why_unplayable(0, me.hand[0].uid).contains("6 個"))
	dev_check("6 個暗招的小圓牌排得下，不會超出攤販那一欄", secret_x(6, 5) >= 0.0 and secret_x(6, 0) == secret_x(3, 0))
	render()
	await pause(0.8)
	await shot(dir + "/uitest_thief_six.png")
	# ---- 夜市樁腳俠：在場上時，打出的暗招不用蓋，直接發動
	me.secrets = []
	summon(0, "c_th_rigger")
	summon(0, "c_th_flyer")
	var fl2: Dictionary = me.board[1]
	summon(1, "big_doll")
	foe.hand = [{uid = next_uid(), id = "lil"}]
	me["quest"] = {id = "c_mxxbd9o8fu", n = 0}
	me.hand = ["c_th_crowd", "c_al_recipe", "c_al_recipe", "c_th_closing"].map(func(id: String) -> Dictionary: return {uid = next_uid(), id = id})
	dev_check("夜市樁腳俠：場上有它時，同名的暗招也能打", why_unplayable(0, me.hand[1].uid) == "")
	await play_card(0, me.hand[0].uid, null)
	dev_check("夜市樁腳俠：人多手雜不用蓋，直接消滅一個敵方手下", foe.board.filter(func(m: Dictionary) -> bool: return m.hp > 0).is_empty() and me.secrets.is_empty())
	dev_check("直接發動也算暗招翻開：夜市飛賊 +1/+1", fl2.atk == 4 and fl2.hp == 3)
	dev_check("直接發動也算設下暗招，任務會累積", int(me.quest.n) == 1)
	await play_card(0, me.hand[0].uid, null)
	dev_check("偷學手藝直接發動：從對手手牌隨機複製一張", me.hand.size() == 3 and me.hand[2].id == "lil" and me.secrets.is_empty() and foe.hand.size() == 1)
	destroy(me.board[0])
	await resolve_deaths()
	await play_card(0, me.hand[1].uid, null)
	dev_check("樁腳俠不在了：暗招照常蓋著", not secret_now(0) and me.secrets.size() == 1 and me.secrets[0].id == "c_th_closing")
	# ---- 黑白切：暗招加持、頭目帶暗招、神秘攤「暗巷交易」
	var plain_deck: Array = DB.deck_of("chicken").filter(func(id: String) -> bool: return cards[id].type != "secret")
	var no_cheap := true
	for k in 60:
		if META.roll_boons({}, "chicken", 9, plain_deck).has("sec_cheap"):
			no_cheap = false
	dev_check("牌組沒有暗招：不會抽到「熟門熟路」", no_cheap)
	dev_check("牌組有暗招：抽得到「熟門熟路」", META.roll_boons({}, "chicken", 99, plain_deck + ["c_al_peel"]).has("sec_cheap"))
	dev_check("三段的頭目各蓋著 1、2、3 個暗招", range(3).all(func(a: int) -> bool: return int(META.cut_foe_stage(a, META.CUT_COLS).get("secrets", 0)) == a + 1)
		and int(META.cut_foe_stage(0, 0).get("secrets", 0)) == 0)
	new_game("chicken", "boba", DB.deck_of("chicken"), DB.deck_of("boba"), 0, 0, 2, {mode = "cut", first = 0, boons = {sec_start = 1, sec_cheap = 1}, foe_secrets = 2})
	await begin_play()
	await dev_wait_idle()
	dev_check("暗巷埋伏：開場自己先蓋一張；頭目開場蓋著 2 個", secrets_of(0).size() == 1 and secrets_of(1).size() == 2)
	dev_check("熟門熟路：暗招少 1 費", card_cost(0, "c_al_slap") == int(cards.c_al_slap.cost) - 1 and card_cost(0, "lil") == int(cards.lil.cost))
	render()
	await pause(0.6)
	await shot(dir + "/uitest_cut_boss_secret.png")
	G = {}
	var keep_cut: Dictionary = prof.cut.duplicate(true)
	var cc := cut_blank("chicken")
	cc.deck = DB.deck_of("chicken").filter(func(id: String) -> bool: return cards[id].type != "secret")
	while cc.deck.size() < DB.DECK_SIZE:
		cc.deck.append("lil")
	cc.phase = "map"
	cc.change = 200
	cc.node = {t = "event", ev = "alley", done = false, res = "", mode = ""}
	prof.cut = cc
	cut_event(0)
	var nd: Dictionary = prof.cut.node
	dev_check("暗巷交易：擺出 3 張這位攤販能用的暗招，比小吃攤便宜", str(nd.t) == "shop" and nd.get("alley", false) and nd.items.size() == 3
		and nd.items.all(func(it: Dictionary) -> bool: return cards[it.id].type == "secret" and DB.usable(it.id, "chicken") and int(it.price) < int(META.CUT_PRICE[DB.rar_of(it.id)])))
	await frames(2)
	await shot(dir + "/uitest_cut_alley.png")
	var sid: String = nd.items[0].id
	var ch0 := int(prof.cut.change)
	cut_buy(0)
	dev_check("牌組滿 30 張：要選一張換掉", str(nd.mode) == "swap")
	var out_id: String = prof.cut.deck[0]
	var n_out: int = prof.cut.deck.count(out_id)
	cut_swap(out_id)
	dev_check("換進牌組、扣零錢，牌組還是 30 張", prof.cut.deck.has(sid) and prof.cut.deck.count(out_id) == n_out - 1 and prof.cut.deck.size() == DB.DECK_SIZE and int(prof.cut.change) == ch0 - int(nd.items[0].price))
	prof.cut = keep_cut
	# ---- 電腦會用角色卡
	me = dev_alley_game()
	foe = P(1)
	G.active = 1
	foe.coins = 5
	foe.hand = [{uid = next_uid(), id = "c_th_thief"}, {uid = next_uid(), id = "cat"}]
	var ap = ai_pick_card(1)
	dev_check("簡單和普通的電腦：有角色卡就先變身", ap != null and ap.uid == foe.hand[0].uid)
	foe.power_used = true
	var a1 = await think(1)
	dev_check("困難的電腦：也會先變身", a1 != null and a1.k == "play" and a1.u == foe.hand[0].uid)
	speed = keep_speed
	G = {}
	DB.load_custom()


## 測試用：等到條件成立（最多 n 格）。
func dev_until(ok: Callable, n: int = 900) -> void:
	while n > 0 and not ok.call():
		n -= 1
		await get_tree().process_frame


## 領域卡：規則、牌組限制、蓋掉、電腦、畫面。
func dev_uitest_field() -> void:
	DB.load_custom()
	var cards := DB.CARDS
	var all: Array = cards.keys().filter(func(id) -> bool: return DB.is_field(str(id)) and not DB.is_up(str(id)))
	dev_check("有 16 張領域卡，圖和動畫都在", all.size() >= 16 and all.all(func(id) -> bool:
		return ResourceLoader.exists("res://art/%s.png" % id) and ResourceLoader.exists("res://art/anim/%s.png" % id)))
	var long: Array = []
	for id in all:
		for k in [1.0, 2.0]:
			var txt := card_text(cards[id])
			if font.get_multiline_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, 108 * k, card_text_size(txt, k)).y > 49 * k:
				long.append(cards[id].name)
	if not long.is_empty():
		print("說明放不下的卡：", long)
	dev_check("領域卡的說明都放得下", long.is_empty())
	# 牌組限制
	var two: Array = ["fd_crowd", "fd_blackout", "cat", "fd_crowd"]
	dev_check("整理牌組時只留第一張領域卡", clean_deck("chicken", two, false) == ["fd_crowd", "cat"])
	dev_check("黑白切：已經有領域卡就不能再拿別張", cut_full(["fd_crowd"], "fd_blackout") and not cut_full(["cat"], "fd_blackout"))
	var offers: Array = []
	for i in 60:
		offers += cut_roll_cards("chicken", ["fd_crowd"], 3)
	dev_check("黑白切：不會再開出第二張領域卡", offers.size() == 180 and not offers.any(func(id) -> bool: return DB.is_field(str(id))))
	var owned_before = prof.cards.get("fd_blackout", 0)
	var deck_before: Array = prof.decks.chicken.duplicate()
	var hero_before := edit_hero
	prof.cards["fd_blackout"] = 2
	prof.cards["fd_crowd"] = 2
	edit_hero = "chicken"
	prof.decks.chicken = deck_before.slice(0, 27)
	prof.decks.chicken.append("fd_crowd")
	deck_add("fd_blackout")
	dev_check("編牌組時放不進第二張領域卡", prof.decks.chicken.size() == 28 and not prof.decks.chicken.has("fd_blackout"))
	deck_autofill()
	dev_check("自動補滿也只會有一張領域卡", prof.decks.chicken.filter(func(id) -> bool: return DB.is_field(str(id))).size() == 1)
	prof.decks.chicken = deck_before
	edit_hero = hero_before
	if owned_before == 0:
		prof.cards.erase("fd_blackout")
	dev_check("普通以上的電腦也帶一張領域卡，牌組還是 30 張", range(12).all(func(i: int) -> bool:
		var dk: Array = ai_deck(DB.HEROES.keys()[i % DB.HEROES.size()], deck_before, 1 + i % 3)
		return dk.size() == 30 and dk.filter(func(id) -> bool: return DB.is_field(str(id))).size() == 1))
	# 打出、蓋掉
	new_game("chicken", "boba")
	mull_layer.visible = false
	G.phase = "play"
	G.active = 0
	var me := P(0)
	var foe := P(1)
	me.hand = [{uid = next_uid(), id = "fd_crowd"}, {uid = next_uid(), id = "fd_blackout"}, {uid = next_uid(), id = "fd_crowd"}]
	me.coins = 30
	me.board = []
	foe.board = []
	for i in MAX_BOARD:
		summon(0, "cat")
	var lib: int = me.deck.size()
	await play_card(0, me.hand[0].uid, null)
	dev_check("場上站滿手下也能打領域，費用照扣", G.field == {id = "fd_crowd", by = 0} and me.coins == 30 - int(cards.fd_crowd.cost) and me.board.size() == MAX_BOARD)
	dev_check("同一個領域不能再打一次", why_unplayable(0, me.hand[1].uid).contains("已經是"))
	render()
	await frames(2)
	dev_check("場地上看得到領域的牌子", field_node != null and is_instance_valid(field_node))
	await get_tree().create_timer(1.5).timeout   # 等落地和換領域的字收掉再拍
	start_layer.visible = false
	await frames(2)
	await shot(OS.get_user_data_dir() + "/uitest_field.png")
	foe.hand = [{uid = next_uid(), id = "fd_blackout"}]
	foe.coins = 10
	G.active = 1
	await play_card(1, foe.hand[0].uid, null)
	dev_check("對手蓋掉：新的生效，舊的洗回我的牌庫", G.field == {id = "fd_blackout", by = 1} and me.deck.size() == lib + 1
		and me.deck.any(func(c: Dictionary) -> bool: return c.id == "fd_crowd"))
	var snap := snapshot_for_guest()
	dev_check("連線的客人看到的領域主人是反過來的", snap.field == {id = "fd_blackout", by = 0})
	# 每一條規則
	G.active = 0
	me.power_used = false
	me.hero.frozen = 0
	dev_check("夜市大停電：不能用攤販能力", not power_ready(0))
	G.field = {}
	dev_check("沒有領域就能用攤販能力", power_ready(0))
	me.board = []
	foe.board = []
	G.field = {id = "fd_crowd", by = 1}
	me.hand = []
	foe.hand = []
	await start_turn(0)
	var mine: int = me.hand.size()
	await start_turn(1)
	dev_check("人潮洶湧：雙方回合開始都多抽", mine == 1 + int(cards.fd_crowd.field.n) and foe.hand.size() == mine)
	G.active = 0
	var cheap := int(cards.c_fd_queue.field.n)
	G.field = {id = "c_fd_queue", by = 1}
	me.coins = 20
	me["mplay"] = 0
	me.hand = [{uid = next_uid(), id = "steak"}, {uid = next_uid(), id = "steak"}, {uid = next_uid(), id = "takeout"}]
	var cost := int(cards.steak.cost)
	var first_ok: bool = card_cost(0, "steak") == cost - cheap and card_cost(0, "takeout") == int(cards.takeout.cost)
	render()
	await frames(2)
	await shot(OS.get_user_data_dir() + "/uitest_field_cheap.png")
	await play_card(0, me.hand[0].uid, null)
	dev_check("排隊名店：每回合第一個手下比較便宜，法術和第二個不會", first_ok and me.coins == 20 - cost + cheap and card_cost(0, "steak") == cost)
	me.hand = []
	foe.hand = []
	G.field = {id = "c_fd_oil", by = 0}
	me.board = [mk_minion("steak", 0)]
	foe.board = [mk_minion("steak", 1), mk_minion("cat", 1)]
	var hp0: int = me.board[0].hp
	await end_turn(0)
	dev_check("油鍋沸騰：回合結束時雙方手下都受傷，會陣亡", me.board[0].hp == hp0 - int(cards.c_fd_oil.field.n) and foe.board.size() == 1 and foe.board[0].hp == hp0 - int(cards.c_fd_oil.field.n))
	G.active = 0
	G.field = {id = "c_fd_chill", by = 0}
	me.board = []
	foe.board = []
	var cold = summon(0, "steak")
	await end_turn(0)
	await start_turn(1)
	await end_turn(1)
	await start_turn(0)
	var stuck: bool = is_frozen(cold) and not can_attack(cold)
	await end_turn(0)
	await start_turn(1)
	await end_turn(1)
	await start_turn(0)
	dev_check("急凍夜市：剛上場的手下要多凍一個回合才能動", stuck and can_attack(cold))
	G.field = {id = "c_fd_fire", by = 1}
	dev_check("火力全開：手下一上場就能攻擊", can_attack(summon(0, "steak")))
	me.board = []
	foe.board = []
	G.active = 0
	G.field = {id = "c_fd_strays", by = 1}
	await end_turn(0)
	dev_check("浪浪樂園：自己的回合結束時召喚野貓", me.board.size() == int(cards.c_fd_strays.field.n) and me.board[0].id == "cat" and foe.board.is_empty())
	G.active = 0
	G.field = {id = "c_fd_truck", by = 0}
	me.board = [mk_minion("steak", 0)]
	foe.board = [mk_minion("cat", 1), mk_minion("steak", 1)]
	await end_turn(0)
	dev_check("垃圾車來了：只帶走生命最低的那一個", me.board.size() == 1 and foe.board.size() == 1 and foe.board[0].id == "steak")
	G.active = 0
	G.field = {id = "c_fd_luck", by = 1}
	me.board = []
	foe.board = []
	dev_dice = [3, 6]
	dev_check("手氣大爆發：雙方骰子 +1，最多 6 點", await roll_die(0) == 3 + int(cards.c_fd_luck.field.n) and await roll_die(1) == 6)
	G.field = {id = "c_fd_gamble", by = 1}
	var bet := int(cards.c_fd_gamble.field.n)
	me.hero.hp = 20
	me.hand = []
	dev_dice = [2]
	await start_turn(0)
	var lost: bool = me.hero.hp == 20 - bet and me.hand.size() == 1
	dev_dice = [4]
	await start_turn(0)
	var drew: bool = me.hand.size() == 3
	dev_dice = [5]
	await start_turn(0)
	dev_check("賭一把：1～2 受傷、3～4 抽牌、5～6 拿銅板", lost and drew and me.coins == me.max_coins + bet and dev_dice.is_empty())
	# 攤販專用的六張
	dev_check("專用領域：每位攤販各一張，別人不能帶", DB.HEROES.keys().all(func(h: String) -> bool:
		var own_f: Array = all.filter(func(id) -> bool: return cards[id].get("cls", "neutral") == h)
		return own_f.size() == 1 and DB.usable(own_f[0], h) and not DB.usable(own_f[0], "boba" if h != "boba" else "ice")))
	G.active = 0
	G.field = {id = "fd_smoke", by = 1}
	me.board = []
	foe.board = []
	me.coins = 20
	me.hand = [{uid = next_uid(), id = "sample"}, {uid = next_uid(), id = "coin"}, {uid = next_uid(), id = "cat"}]
	foe.hero.hp = 30
	await play_card(0, me.hand[0].uid, null)
	var burnt: int = foe.hero.hp
	await play_card(0, me.hand[0].uid, null)
	await play_card(0, me.hand[0].uid, null)
	dev_check("油煙瀰漫：打法術會燙對方攤販，紅包和手下不會", burnt == 30 - int(cards.fd_smoke.field.n) and foe.hero.hp == burnt)
	G.field = {id = "fd_twin", by = 1}
	me.board = []
	me["tplay"] = 0
	me.coins = 20
	me.hand = [{uid = next_uid(), id = "steak"}, {uid = next_uid(), id = "shaker"}, {uid = next_uid(), id = "cat"}]
	await play_card(0, me.hand[0].uid, null)
	var big_one: int = me.board.size()
	await play_card(0, me.hand[0].uid, null)
	var small_two: int = me.board.filter(func(m: Dictionary) -> bool: return m.id == "shaker").size()
	var pearls: int = me.board.filter(func(m: Dictionary) -> bool: return m.id == "pearl").size()
	await play_card(0, me.hand[0].uid, null)
	dev_check("買一送一：第一個便宜手下多來一個，登場只發動一次，大手下和第二個不送", big_one == 1 and small_two == 2 and pearls == 1 and me.board.size() == 5)
	me.board = []
	for i in MAX_BOARD - 1:
		summon(0, "steak")
	me["tplay"] = 0
	me.hand = [{uid = next_uid(), id = "cat"}]
	await play_card(0, me.hand[0].uid, null)
	dev_check("買一送一：場上滿了就不會多出來", me.board.size() == MAX_BOARD)
	G.field = {id = "fd_kitchen", by = 1}
	me.hero.hp = 10
	heal(me.hero, 2)
	var mended: int = me.hero.hp
	me.hero.hp = me.hero.max_hp - 1
	heal(me.hero, 2)
	dev_check("阿嬤的灶腳：回復多 2 點，不會超過上限", mended == 12 + int(cards.fd_kitchen.field.n) and me.hero.hp == me.hero.max_hp)
	G.field = {id = "fd_frost", by = 1}
	var stiff := mk_minion("steak", 1)
	var loose := mk_minion("steak", 1)
	stiff.frozen = 1
	foe.hero.frozen = 1
	foe.hero.hp = 30
	damage(stiff, 1)
	damage(loose, 1)
	damage(foe.hero, 1)
	dev_check("零下夜市：只有被凍結的手下多受傷，攤販不會", stiff.hp == 6 - int(cards.fd_frost.field.n) and loose.hp == 6 and foe.hero.hp == 29)
	foe.hero.frozen = 0
	G.field = {id = "fd_pond", by = 0}
	me.hand = []
	me.deck = [{uid = next_uid(), id = "egg"}]
	foe.deck = [{uid = next_uid(), id = "cat"}, {uid = next_uid(), id = "dragon"}]
	await start_turn(0)
	var fished: bool = me.hand.size() == 1 and me.hand[0].id == "dragon" and me.deck.size() == 1 and foe.deck.size() == 1
	foe.deck = []
	await start_turn(0)
	dev_check("水池大亂：抽對方牌庫的牌，對方沒牌了就抽自己的", fished and me.hand.size() == 2 and me.hand[1].id == "egg" and me.fatigue == 0)
	G.field = {id = "fd_lids", by = 1}
	dev_check("人手一鍋：所有手下上場都有鍋蓋", mk_minion("cat", 0).shield and mk_minion("cat", 1).shield)
	# 【登場】只有打出來的人拿得到
	var gave := {}
	for id in ["fd_smoke", "fd_twin", "fd_pond", "fd_lids"]:
		G.active = 0
		G.field = {}
		me.board = []
		foe.board = []
		me.coins = 20
		me.deck = [{uid = next_uid(), id = "egg"}, {uid = next_uid(), id = "egg"}]
		foe.deck = [{uid = next_uid(), id = "dragon"}]
		foe.hand = []
		me.hand = [{uid = next_uid(), id = id}]
		await play_card(0, me.hand[0].uid, null)
		gave[id] = G.field.get("id", "") == id and foe.board.is_empty() and foe.hand.is_empty() and foe.deck.size() == 1
		match id:
			"fd_smoke":
				gave[id] = gave[id] and me.hand.size() == 1 and me.hand[0].id == "egg"
			"fd_twin":
				gave[id] = gave[id] and me.board.size() == 2 and me.board.all(func(m: Dictionary) -> bool: return m.id == "pearl")
			"fd_pond":
				gave[id] = gave[id] and me.hand.size() == 1 and me.hand[0].id == "dragon" and me.deck.size() == 2
			"fd_lids":
				gave[id] = gave[id] and me.board.size() == 1 and me.board[0].id == "friedrice" and me.board[0].shield
	dev_check("專用領域的【登場】只給打出來的人 %s" % gave, gave.values().all(func(x: bool) -> bool: return x))
	dev_check("電腦帶領域時換掉最弱的一張，不會拿強卡去換", range(20).all(func(_i: int) -> bool:
		var full: Array = DB.deck_of("wok")
		var with_f: Array = ai_field("wok", full.duplicate())
		var low: int = full.map(func(x: String) -> int: return DB.rar_of(x)).min()
		var gone: Array = full.duplicate()
		for x in with_f:
			gone.erase(x)
		return with_f.size() == full.size() and DB.field_in(with_f) != "" and gone.size() == 1 and DB.rar_of(gone[0]) == low and DB.usable(DB.field_in(with_f), "wok")))
	# 電腦會看情況蓋
	G.active = 0
	G.field = {}
	me.board = []
	foe.board = [mk_minion("cat", 1), mk_minion("cat", 1), mk_minion("pearl", 1), mk_minion("cat", 1)]
	dev_check("電腦：對手一堆小手下時，覺得油鍋很划算；自己一堆時不划算", field_gain(0, "c_fd_oil") > 2.0 and field_gain(1, "c_fd_oil") < 2.0)
	dev_check("估價不會動到場上的領域", G.field.is_empty())
	me.board = []
	foe.board = []
	me.hand = [{uid = next_uid(), id = "c_fd_strays"}]
	me.coins = 10
	me.power_used = true
	await ai_turn(0)
	dev_check("電腦會自己打出領域卡", G.field.get("id", "") == "c_fd_strays")
	var lv: Array = DB.up_kinds("c_fd_oil")
	dev_check("黑白切升級領域卡只會變便宜", lv == ["cost"] and int(cards[DB.upgrade("c_fd_oil", "cost")].cost) == int(cards.c_fd_oil.cost) - 1)
	# 真的用滑鼠打、蓋掉的演出、說明
	var o := stage.global_position
	new_game("chicken", "boba")
	mull_layer.visible = false
	G.phase = "play"
	G.active = 0
	busy = false
	me = P(0)
	me.coins = 10
	me.hand = [{uid = next_uid(), id = "c_fd_fire"}]
	G.field = {id = "c_fd_chill", by = 1}
	me.board = [mk_minion("steak", 0), mk_minion("cat", 0)]
	P(1).board = [mk_minion("dragon", 1)]
	render()
	await frames(3)
	await shot(OS.get_user_data_dir() + "/uitest_field_chill.png")
	var slow := speed
	speed = 1.0
	click_hand(me.hand[0].uid)
	await frames(2)
	do_action("play", me.hand[0].uid, null)
	for i in 12:
		await get_tree().create_timer(0.16).timeout
		if i >= 3:
			await shot(OS.get_user_data_dir() + "/uitest_field_cover%d.png" % i)
	await dev_wait_idle()
	dev_check("把領域蓋掉，演完畫面換成新的", G.field.id == "c_fd_fire" and field_box.get_meta("key") == "c_fd_fire|0" and P(1).deck.any(func(c: Dictionary) -> bool: return c.id == "c_fd_chill"))
	hide_preview()
	await dev_mouse(o + BOARD_RECT.position + FIELD_AT.get_center())
	await frames(3)
	dev_check("滑鼠移到牌子上會看到說明", preview.visible)
	await shot(OS.get_user_data_dir() + "/uitest_field_tip.png")
	hide_preview()
	var kids := fx.get_child_count()
	apply_fx({k = "field", pi = 1, id = "c_fd_oil", old = {id = "c_fd_fire", by = 0}})
	apply_fx({k = "fpulse"})
	await get_tree().create_timer(0.3).timeout
	var more := fx.get_child_count() > kids
	await get_tree().create_timer(2.2).timeout
	dev_check("連線的客人也看得到換領域的演出，演完會收掉", more and fx.get_child_count() <= kids)
	speed = slow
	# 每一張領域的桌面
	for id in all:
		G.field = {id = id, by = 0}
		render()
		await frames(2)
		await shot(OS.get_user_data_dir() + "/uitest_table_%s.png" % id)
	G.field = {}
	render()
	dev_check("沒有領域時桌面恢復原樣", field_box.get_child_count() == 0)
	G.active = -1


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
	var tricks := OS.get_cmdline_user_args().has("--nettricks")   # 兩邊都帶任務、暗招、三選一和特殊稱號
	var seen_n := {pick = 0, flip = 0, quest = 0, intro = 0}
	if tricks:
		DB.load_custom()
		for hid in DB.HEROES:
			var dk: Array = ["c_al_q_" + str(hid)]
			for id in DB.pool("", "s_alley"):
				if DB.usable(id, str(hid)) and DB.CARDS[id].type != "quest":
					dk += [id, id].slice(0, DB.limit_of(id))
			prof.decks[hid] = dk.slice(0, DB.DECK_SIZE)
			while prof.decks[hid].size() < DB.DECK_SIZE:
				prof.decks[hid].append("bao")
		prof.extras = {"title:master": true, "frame:200": true, "back:112": true}
		prof.title = "master"
		for hid in DB.HEROES:
			prof.looks[str(hid)] = {frame = 200, back = 112, table = 0}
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
		if intro_layer.visible:
			seen_n.intro = int(seen_n.intro) + 1
		if pick_layer.visible and not G.get("offer", {}).is_empty() and int(G.offer.pi) == 0:
			seen_n.pick = int(seen_n.pick) + 1
			choose_pick(randi() % 3)
			continue
		if idle():
			steps += 1
			dev_bot_step()
	if tricks and not G.is_empty():
		for h in G.history:
			if h.kind in ["flip", "quest"]:
				seen_n[h.kind] = int(seen_n[h.kind]) + 1
		print("NET TRICKS 三選一 %d 次，開場演出 %s，對手的外觀 %s，對手的稱號 %s，最後看到的翻開 %d、任務完成 %d" % [seen_n.pick, "有" if int(seen_n.intro) > 0 else "沒有",
			str(cos_look(1)), str(title_on(1).get("name", "")), seen_n.flip, seen_n.quest])
	if not G.is_empty():
		print("NET RESULT mode=%s over=%s turn=%d my_hp=%d opp_hp=%d steps=%d stake=%d coins=%d" % [
			net_mode, G.over, G.turn, P(0).hero.hp, P(1).hero.hp, steps, int(G.get("stake", 0)), prof.coins])
	else:
		print("NET RESULT 沒有進入對局")
	await get_tree().create_timer(2.0).timeout   # 讓最後的訊息送出去

