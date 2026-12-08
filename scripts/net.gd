extends Node
## 連線模組：兩位玩家透過公開的 MQTT broker（走 WebSocket）互傳訊息。
##
## 不需要自己架伺服器：房主和訪客各自連到同一個 broker，用房號當頻道名稱。
## 房號第一碼代表用哪一個 broker（1 = BROKERS[0]…），其餘五碼是隨機數字。
## 公開 broker 沒有保證穩定，也沒有隱私可言，只適合雛型測試；
## 之後要正式上線，換成自己的伺服器時只需要改這一支檔案。

signal opened
signal closed(reason: String)
signal message(msg: Dictionary)

const BROKERS := [
	"wss://broker.emqx.io:8084/mqtt",
	"wss://broker.hivemq.com:8884/mqtt",
	"wss://test.mosquitto.org:8081/mqtt",
]
const TOPIC_ROOT := "hanbao-saga/v1/"
const CONNECT_TIMEOUT_MS := 8000
const PING_EVERY_MS := 20000

var ws: WebSocketPeer = null
var state := "idle"            # idle | connecting | handshake | subscribing | open
var client_id := ""
var topic_in := ""
var topic_out := ""
var buf := PackedByteArray()
var deadline := 0
var last_ping := 0
var debug := false          # 開發用：把收發的訊息印出來


func is_open() -> bool:
	return state == "open"


## 連到第 broker_index 個 broker 的房間。is_host 決定收發哪一個方向的頻道。
func start(broker_index: int, room: String, is_host: bool) -> void:
	stop()
	if client_id == "":
		client_id = "hb%08x%04x" % [randi(), randi() & 0xFFFF]   # 斷線重連時沿用同一個代號，對方才認得
	var base := TOPIC_ROOT + room
	topic_in = base + ("/g2h" if is_host else "/h2g")
	topic_out = base + ("/h2g" if is_host else "/g2h")
	buf = PackedByteArray()
	ws = WebSocketPeer.new()
	ws.supported_protocols = PackedStringArray(["mqtt"])
	ws.inbound_buffer_size = 1 << 20
	ws.outbound_buffer_size = 1 << 20
	var err := ws.connect_to_url(BROKERS[broker_index])
	if err != OK:
		ws = null
		closed.emit.call_deferred("connect_error")
		return
	state = "connecting"
	deadline = Time.get_ticks_msec() + CONNECT_TIMEOUT_MS


func stop() -> void:
	if ws != null:
		if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			ws.send(PackedByteArray([0xE0, 0x00]), WebSocketPeer.WRITE_MODE_BINARY)
			ws.close()
		ws = null
	state = "idle"


func send(msg: Dictionary) -> void:
	if state != "open":
		return
	msg["cid"] = client_id
	var payload := var_to_bytes(msg).compress(FileAccess.COMPRESSION_DEFLATE)
	var body := _str(topic_out)
	body.append_array(payload)
	if debug:
		print("TX %s %s %d bytes" % [msg.t, str(msg.get("k", "")), payload.size()])
	_send_packet(0x30, body)


func _process(_dt: float) -> void:
	if ws == null:
		return
	ws.poll()
	var now := Time.get_ticks_msec()
	var st := ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN:
		if state == "connecting":
			var body := _str("MQTT")
			body.append_array(PackedByteArray([4, 0x02, 0, 40]))   # MQTT 3.1.1、clean session、keepalive 40 秒
			body.append_array(_str(client_id))
			_send_packet(0x10, body)
			state = "handshake"
		while ws != null and ws.get_available_packet_count() > 0:
			buf.append_array(ws.get_packet())
			_parse()
		if state == "open" and now - last_ping > PING_EVERY_MS:
			last_ping = now
			ws.send(PackedByteArray([0xC0, 0x00]), WebSocketPeer.WRITE_MODE_BINARY)
	elif st == WebSocketPeer.STATE_CLOSED:
		ws = null
		state = "idle"
		closed.emit("closed")
		return
	if ws != null and state != "open" and now > deadline:
		stop()
		closed.emit("timeout")


func _fail(reason: String) -> void:
	stop()
	closed.emit(reason)


func _parse() -> void:
	while ws != null:
		if buf.size() < 2:
			return
		var length := 0
		var mult := 1
		var i := 1
		while true:
			if i >= buf.size():
				return
			var b := buf[i]
			length += (b & 127) * mult
			mult *= 128
			i += 1
			if b & 128 == 0:
				break
		if buf.size() < i + length:
			return
		var head := buf[0]
		var body := buf.slice(i, i + length)
		buf = buf.slice(i + length)
		match head >> 4:
			2:   # CONNACK
				if body.size() >= 2 and body[1] == 0:
					var sub := PackedByteArray([0, 1])
					sub.append_array(_str(topic_in))
					sub.append(0)
					_send_packet(0x82, sub)
					state = "subscribing"
				else:
					_fail("refused")
			9:   # SUBACK
				state = "open"
				last_ping = Time.get_ticks_msec()
				opened.emit()
			3:   # PUBLISH
				if body.size() < 2:
					continue
				var tl := (body[0] << 8) | body[1]
				var off := 2 + tl
				if (head >> 1) & 3 > 0:
					off += 2
				if off > body.size():
					continue
				var raw := body.slice(off).decompress_dynamic(1 << 21, FileAccess.COMPRESSION_DEFLATE)
				if raw.is_empty():
					if debug:
						print("RX 解不開的訊息 %d bytes" % (body.size() - off))
					continue
				var msg = bytes_to_var(raw)
				if debug and msg is Dictionary:
					print("RX %s %s %d bytes" % [str(msg.get("t", "")), str(msg.get("k", "")), raw.size()])
				if msg is Dictionary and msg.has("t") and msg.get("cid", "") != client_id:
					message.emit(msg)


func _str(s: String) -> PackedByteArray:
	var b := s.to_utf8_buffer()
	var out := PackedByteArray([b.size() >> 8, b.size() & 255])
	out.append_array(b)
	return out


func _send_packet(head: int, body: PackedByteArray) -> void:
	if ws == null:
		return
	var out := PackedByteArray([head])
	var n := body.size()
	while true:
		var d := n % 128
		n = n / 128
		if n > 0:
			d |= 128
		out.append(d)
		if n == 0:
			break
	out.append_array(body)
	ws.send(out, WebSocketPeer.WRITE_MODE_BINARY)
