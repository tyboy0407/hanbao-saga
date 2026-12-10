extends Node
## 憨包戰紀 — 音效與音樂。
## 音檔在 res://audio/<名稱>.wav，全部由 tools/gen_audio.py 用程式合成（原創、不含任何外部素材）。
## 找不到音檔時安靜略過，不會讓遊戲壞掉。

const VOICES := 12            # 同時最多幾個音效
const MUSIC_DB := -4.0        # 音樂本來就比音效小聲一點
## 持續音比較長的音效，量出來的平均音量偏大，播的時候壓小一點（倍率）。
const TRIM := {debuff = 0.65, ui_error = 0.65, steal = 0.75, buff = 0.75, bounce = 0.8, heal = 0.85, emote = 0.85}

var muted := false            # 模擬對戰、自動測試時整個關掉
var sfx_vol := 0.8
var music_vol := 0.6
var streams: Dictionary = {}
var voices: Array = []
var voice_i := 0
var last_ms: Dictionary = {}  # 音效名稱 -> 上次播放的時間（同一個音效太密集時略過）
var music_players: Array = []
var music_fades: Array = [null, null]
var music_cur := 0
var music_name := ""


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		muted = true   # 沒有畫面的模擬、檢查模式：不出聲
	for bus_name in ["SFX", "Music"]:
		if AudioServer.get_bus_index(bus_name) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus_name)
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		voices.append(p)
	for i in 2:
		var m := AudioStreamPlayer.new()
		m.bus = "Music"
		m.volume_db = MUSIC_DB
		add_child(m)
		music_players.append(m)
	apply_volume()


func _exit_tree() -> void:
	# 結束時把正在播的音樂放掉，才不會被當成沒釋放的資源
	for p in voices + music_players:
		p.stop()
		p.stream = null
	streams.clear()


func apply_volume() -> void:
	_set_bus("SFX", sfx_vol)
	_set_bus("Music", music_vol)


func _set_bus(bus_name: String, v: float) -> void:
	var i := AudioServer.get_bus_index(bus_name)
	if i < 0:
		return
	AudioServer.set_bus_mute(i, v <= 0.001)
	AudioServer.set_bus_volume_db(i, linear_to_db(clampf(v, 0.001, 1.0)))


func stream_of(sound: String) -> AudioStream:
	if not streams.has(sound):
		var path := "res://audio/%s.wav" % sound
		streams[sound] = load(path) if ResourceLoader.exists(path) else null
	return streams[sound]


## 播一個音效。vol：音量倍率；pitch：音高倍率；jitter：音高隨機抖動的幅度（同一個音效連續出現時才不會太死板）；
## gap_ms：同一個音效至少隔多久才會再響（範圍效果一次打到很多人時用）。
func play(sound: String, vol: float = 1.0, pitch: float = 1.0, jitter: float = 0.0, gap_ms: int = 40) -> void:
	if muted or sfx_vol <= 0.001 or vol <= 0.0:
		return
	var now := Time.get_ticks_msec()
	if now - int(last_ms.get(sound, -100000)) < gap_ms:
		return
	var s := stream_of(sound)
	if s == null:
		return
	last_ms[sound] = now
	var p: AudioStreamPlayer = voices[voice_i]
	voice_i = (voice_i + 1) % VOICES
	p.stream = s
	p.volume_db = linear_to_db(clampf(vol * float(TRIM.get(sound, 1.0)), 0.01, 2.0))
	p.pitch_scale = clampf(pitch * (1.0 + randf_range(-jitter, jitter)), 0.3, 3.0)
	p.play()


## 換背景音樂（同一首就不重播）；傳空字串＝停掉。
func music(track: String) -> void:
	if track == music_name:
		return
	music_name = track
	var old_i := music_cur
	var old: AudioStreamPlayer = music_players[old_i]
	music_cur = 1 - music_cur
	var cur: AudioStreamPlayer = music_players[music_cur]
	for i in 2:
		if music_fades[i] != null and music_fades[i].is_valid():
			music_fades[i].kill()
		music_fades[i] = null
	cur.stop()
	if old.playing:
		var tw := create_tween()
		tw.tween_property(old, "volume_db", -40.0, 0.5)
		tw.tween_callback(old.stop)
		music_fades[old_i] = tw
	if muted or track == "":
		cur.stop()
		return
	var s := stream_of(track)
	if s == null:
		return
	if s is AudioStreamWAV:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.get_length() * s.mix_rate)
	cur.stream = s
	cur.volume_db = MUSIC_DB
	cur.play()
