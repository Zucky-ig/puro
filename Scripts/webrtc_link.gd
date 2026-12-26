extends Node
## Çok kişilik WebRTC odası. Yönetici davet eder, diğerleri yöneticiye bağlanır.
## Yönetici mesajları diğer üyelere aktarır.

signal status_changed(text: String)
signal code_ready(code: String)
signal connected
signal disconnected
signal message_received(text: String)
signal pat_received(from_id: String, to_id: String)
signal typing_received(from_id: String, on: bool)
signal state_received(p: Dictionary)
signal chat_received(name: String, text: String, from_id: String)
signal emotion_received(from_id: String, emotion: String)
signal hello_received(name: String)
signal screen_received(jpg: PackedByteArray)
signal peers_changed
signal peer_joined(peer_id: String, peer_name: String)
signal peer_left(peer_id: String)

const CODE_PREFIX := "PRODA1:"
const CHANNEL_OPTS := {"negotiated": true, "id": 1}
const ICE_CONFIG := {
	"iceServers": [
		{"urls": ["stun:stun.l.google.com:19302"]},
		{"urls": ["stun:stun1.l.google.com:19302"]},
	]
}

class Slot:
	var id: String = ""
	var peer_name: String = ""
	var peer: WebRTCPeerConnection
	var channel: WebRTCDataChannel
	var ice: Array = []
	var local_type: String = ""
	var local_sdp: String = ""
	var code_emitted := false
	var was_connected := false
	var role: String = ""


var _slots: Array = []
var _pending: Slot
var local_id: String = ""
var admin_id: String = ""
var room_code: String = ""
var peer_avatars: Dictionary = {}
var peer_skins: Dictionary = {}
var peer_screens: Dictionary = {}

var _ws: WebSocketPeer
var _http: HTTPRequest
var _http_busy := false
var _http_jobs: Array = []
var _seen_msgs: Dictionary = {}
var _join_queue: Array = []
var _listening := false
var _resume_wait := 0.0
var _want_resume := false
const SIGNAL_HOST := "https://ntfy.sh"
const CODE_ALPHABET := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"


func _ready() -> void:
	local_id = _make_id()
	_http = HTTPRequest.new()
	_http.timeout = 12.0
	add_child(_http)
	_http.request_completed.connect(_on_http_done)


func _process(delta: float) -> void:
	if _slots.is_empty() and _pending == null and not _listening and not _want_resume and _http_jobs.is_empty() and not _http_busy:
		return
	for slot in _slots:
		_poll_slot(slot)
	if _pending != null and not _slots.has(_pending):
		_poll_slot(_pending)
	_poll_signal_socket()
	_pump_http()
	_try_next_join()
	if _want_resume and not link_connected():
		_resume_wait -= delta
		if _resume_wait <= 0.0:
			_resume_wait = 4.0
			resume_room()


func has_webrtc() -> bool:
	return ClassDB.class_exists("WebRTCPeerConnection")


func is_peer_connected() -> bool:
	return link_connected()


func link_connected() -> bool:
	for slot in _slots:
		if _slot_open(slot):
			return true
	return false


func is_admin() -> bool:
	return Global.is_admin


func get_peers() -> Array:
	var out: Array = [{
		"id": local_id,
		"name": Global.username,
		"admin": Global.is_admin,
		"self": true,
		"online": true,
	}]
	for slot in _slots:
		if _slot_open(slot):
			out.append({
				"id": slot.id,
				"name": slot.peer_name if not slot.peer_name.is_empty() else "Cihaz",
				"admin": slot.id == admin_id,
				"self": false,
				"online": true,
				"avatar": str(peer_avatars.get(slot.id, "")),
			})
	return out


func avatar_for(peer_id: String, is_self: bool) -> Texture2D:
	if is_self:
		return Global.avatar_texture()
	return Global.texture_from_jpg_b64(str(peer_avatars.get(peer_id, "")))


func start_as_host() -> Error:
	Global.is_admin = true
	if Global.room_id.is_empty():
		Global.room_id = _make_id()
	admin_id = local_id
	Global.save_settings()
	return create_invite()


func create_invite() -> Error:
	if not has_webrtc():
		status_changed.emit("WebRTC eklentisi yok (addons/webrtc_native).")
		return ERR_UNAVAILABLE
	if not Global.is_admin and link_connected():
		status_changed.emit("Yeni kişiyi yalnızca yönetici ekleyebilir.")
		return ERR_UNAUTHORIZED
	Global.is_admin = true
	admin_id = local_id
	_drop_pending()
	var slot := Slot.new()
	slot.id = _make_id()
	slot.role = "host"
	var err := _setup_slot(slot)
	if err != OK:
		return err
	slot.channel = slot.peer.create_data_channel("chat", CHANNEL_OPTS)
	if slot.channel == null:
		status_changed.emit("Veri kanalı açılamadı.")
		return FAILED
	err = slot.peer.create_offer()
	if err != OK:
		status_changed.emit("Teklif oluşturulamadı: %s" % error_string(err))
		return err
	_pending = slot
	status_changed.emit("Davet ve ICE toplanıyor...")
	Global.save_settings()
	return OK


func apply_code(raw: String) -> Error:
	if not has_webrtc():
		status_changed.emit("WebRTC eklentisi yok (addons/webrtc_native).")
		return ERR_UNAVAILABLE
	var payload := decode_code(raw)
	if payload.is_empty():
		status_changed.emit("Kod okunamadı.")
		return ERR_INVALID_DATA
	var kind: String = str(payload.get("role", payload.get("type", "")))
	if kind == "offer":
		return _accept_offer(payload)
	if kind == "answer":
		return _accept_answer(payload)
	status_changed.emit("Bilinmeyen kod türü.")
	return ERR_INVALID_DATA


func send_chat_named(text: String) -> void:
	_broadcast({"t": "msg", "from": Global.username, "from_id": local_id, "text": text})


func send_pat(to_id: String = "") -> void:
	var target := to_id if not to_id.is_empty() else local_id
	_broadcast({"t": "pat", "from_id": local_id, "from": Global.username, "to_id": target})


func send_typing(on: bool) -> void:
	_broadcast({"t": "typing", "on": on, "from_id": local_id, "from": Global.username})


func send_emotion(emotion: String) -> void:
	_broadcast({"t": "emotion", "e": emotion, "from_id": local_id, "from": Global.username})


func _remember_peer_screen(peer_id: String, p: Dictionary) -> void:
	if peer_id.is_empty():
		return
	var sw := float(p.get("sw", 0.0))
	var sh := float(p.get("sh", 0.0))
	if sw >= 2.0 and sh >= 2.0:
		peer_screens[peer_id] = Vector2(sw, sh)


func send_hello() -> void:
	_broadcast({
		"t": "hello",
		"from": Global.username,
		"from_id": local_id,
		"admin": Global.is_admin,
		"room": Global.room_id,
		"avatar": Global.avatar_jpg_b64(),
		"skin": Global.character_id,
		"sw": Global.monitor_size().x,
		"sh": Global.monitor_size().y,
	})
	if Global.is_admin:
		_send_peer_list()


func emit_state(payload: Dictionary) -> void:
	var packet := payload.duplicate()
	packet["t"] = "state"
	packet["from_id"] = local_id
	packet["from"] = Global.username
	_broadcast(packet)


func send_screen(jpg: PackedByteArray) -> void:
	if jpg.is_empty():
		return
	_broadcast({"t": "screen", "jpg": Marshalls.raw_to_base64(jpg), "from_id": local_id})


func kick_peer(peer_id: String) -> void:
	if not Global.is_admin:
		status_changed.emit("Sadece yönetici cihaz çıkarabilir.")
		return
	for slot in _slots:
		if slot.id == peer_id:
			_send_slot(slot, {"t": "kick", "reason": "Yönetici odadan çıkardı."})
			_close_slot(slot)
			_slots.erase(slot)
			peer_screens.erase(peer_id)
			peer_left.emit(peer_id)
			peers_changed.emit()
			_send_peer_list()
			status_changed.emit("Cihaz odadan çıkarıldı.")
			return


func close_link() -> void:
	_want_resume = false
	_listening = false
	_close_signal_socket()
	_reset_peers()
	Global.auto_join = false
	Global.save_settings()
	status_changed.emit("Bağlantı kapandı.")
	disconnected.emit()
	peers_changed.emit()


func _reset_peers() -> void:
	_drop_pending()
	for slot in _slots:
		_close_slot(slot)
	_slots.clear()
	_join_queue.clear()
	peer_screens.clear()


static func encode_payload(payload: Dictionary) -> String:
	var json := JSON.stringify(payload)
	var compressed: PackedByteArray = json.to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP)
	return CODE_PREFIX + Marshalls.raw_to_base64(compressed)


static func decode_code(raw: String) -> Dictionary:
	var text := raw.strip_edges()
	if text.is_empty():
		return {}
	if text.begins_with(CODE_PREFIX):
		text = text.substr(CODE_PREFIX.length())
	var parsed: Variant
	if text.begins_with("{"):
		parsed = JSON.parse_string(text)
	else:
		var bytes := Marshalls.base64_to_raw(text)
		if bytes.is_empty():
			return {}
		var json_bytes := bytes.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
		if json_bytes.is_empty():
			return {}
		parsed = JSON.parse_string(json_bytes.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed


func _broadcast(payload: Dictionary, except_id: String = "") -> void:
	var bytes := JSON.stringify(payload).to_utf8_buffer()
	for slot in _slots:
		if slot.id == except_id:
			continue
		_send_slot_bytes(slot, bytes)


func _send_slot(slot: Slot, payload: Dictionary) -> void:
	_send_slot_bytes(slot, JSON.stringify(payload).to_utf8_buffer())


func _send_slot_bytes(slot: Slot, bytes: PackedByteArray) -> void:
	if slot == null or not _slot_open(slot):
		return
	slot.channel.put_packet(bytes)


func _setup_slot(slot: Slot) -> Error:
	slot.peer = WebRTCPeerConnection.new()
	var err := slot.peer.initialize(ICE_CONFIG)
	if err != OK:
		status_changed.emit("WebRTC başlatılamadı: %s" % error_string(err))
		slot.peer = null
		return err
	slot.peer.session_description_created.connect(_on_session_description.bind(slot))
	slot.peer.ice_candidate_created.connect(_on_ice_candidate.bind(slot))
	return OK


func _on_session_description(type: String, sdp: String, slot: Slot) -> void:
	slot.local_type = type
	slot.local_sdp = sdp
	slot.peer.set_local_description(type, sdp)


func _on_ice_candidate(mid: String, index: int, sdp: String, slot: Slot) -> void:
	slot.ice.append({"mid": mid, "index": index, "sdp": sdp})


func _poll_slot(slot: Slot) -> void:
	if slot == null or slot.peer == null:
		return
	slot.peer.poll()
	_try_emit_code(slot)
	_poll_messages(slot)
	_poll_connection_state(slot)


func _accept_offer(payload: Dictionary) -> Error:
	_reset_peers()
	Global.is_admin = false
	Global.room_id = str(payload.get("room", ""))
	admin_id = str(payload.get("admin_id", ""))
	Global.save_settings()
	var slot := Slot.new()
	slot.id = str(payload.get("slot", _make_id()))
	slot.role = "guest"
	var err := _setup_slot(slot)
	if err != OK:
		return err
	slot.channel = slot.peer.create_data_channel("chat", CHANNEL_OPTS)
	if slot.channel == null:
		status_changed.emit("Veri kanalı açılamadı.")
		return FAILED
	err = slot.peer.set_remote_description("offer", str(payload.get("sdp", "")))
	if err != OK:
		status_changed.emit("Teklif uygulanamadı: %s" % error_string(err))
		return err
	_add_remote_ice(slot, payload.get("ice", []))
	_pending = slot
	status_changed.emit("Cevap ve ICE toplanıyor...")
	return OK


func _accept_answer(payload: Dictionary) -> Error:
	if _pending == null or _pending.role != "host":
		status_changed.emit("Önce bu cihazda davet kodu oluştur.")
		return ERR_INVALID_PARAMETER
	var err := _pending.peer.set_remote_description("answer", str(payload.get("sdp", "")))
	if err != OK:
		status_changed.emit("Cevap uygulanamadı: %s" % error_string(err))
		return err
	_add_remote_ice(_pending, payload.get("ice", []))
	status_changed.emit("Cevap uygulandı — bağlanıyor...")
	return OK


func _add_remote_ice(slot: Slot, ice_list: Variant) -> void:
	if typeof(ice_list) != TYPE_ARRAY or slot.peer == null:
		return
	for item in ice_list:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = item
		slot.peer.add_ice_candidate(str(d.get("mid", "")), int(d.get("index", 0)), str(d.get("sdp", "")))


func _poll_messages(slot: Slot) -> void:
	if slot.channel == null:
		return
	if slot.channel.get_ready_state() != WebRTCDataChannel.STATE_OPEN:
		return
	while slot.channel.get_available_packet_count() > 0:
		var raw := slot.channel.get_packet().get_string_from_utf8()
		_dispatch(raw, slot)


func _dispatch(raw: String, slot: Slot) -> void:
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		message_received.emit(raw)
		chat_received.emit("", raw, "")
		return
	var p: Dictionary = parsed
	if not p.has("from_id"):
		p["from_id"] = slot.id
	var from_id := str(p.get("from_id", ""))
	if from_id == local_id:
		return
	_bind_slot_peer(slot, p)
	if str(p.get("t", "")) == "hello":
		slot.peer_name = str(p.get("from", slot.peer_name))
		var avatar := str(p.get("avatar", ""))
		if not avatar.is_empty():
			peer_avatars[str(p.get("from_id", slot.id))] = avatar
		var skin := str(p.get("skin", ""))
		if not skin.is_empty():
			peer_skins[str(p.get("from_id", slot.id))] = skin
		_remember_peer_screen(str(p.get("from_id", slot.id)), p)
		if bool(p.get("admin", false)):
			admin_id = str(p.get("from_id", admin_id))
		Global.remember_peer(str(p.get("from_id", slot.id)), slot.peer_name)
		hello_received.emit(slot.peer_name)
		peers_changed.emit()
		if Global.is_admin:
			_relay(p, slot.id)
			_send_peer_list()
		return
	if str(p.get("t", "")) == "peers":
		_apply_peer_list(p.get("list", []))
		return
	if str(p.get("t", "")) == "kick":
		status_changed.emit(str(p.get("reason", "Odadan çıkarıldın.")))
		Global.auto_join = false
		Global.room_code = ""
		Global.save_settings()
		close_link()
		return
	if Global.is_admin:
		_relay(p, slot.id)
	match str(p.get("t", "")):
		"pat":
			pat_received.emit(str(p.get("from_id", "")), str(p.get("to_id", "")))
		"typing":
			typing_received.emit(str(p.get("from_id", "")), bool(p.get("on", false)))
		"state":
			_remember_peer_screen(from_id, p)
			state_received.emit(p)
		"msg":
			message_received.emit(str(p.get("text", "")))
			chat_received.emit(str(p.get("from", "")), str(p.get("text", "")), str(p.get("from_id", "")))
		"emotion":
			emotion_received.emit(str(p.get("from_id", "")), str(p.get("e", "")))
		"screen":
			var b64 := str(p.get("jpg", ""))
			if not b64.is_empty():
				screen_received.emit(Marshalls.base64_to_raw(b64))
		_:
			message_received.emit(raw)


func _bind_slot_peer(slot: Slot, payload: Dictionary) -> void:
	var fid := str(payload.get("from_id", ""))
	if slot == null or fid.is_empty() or fid == local_id:
		return
	var changed := false
	if slot.id != fid:
		slot.id = fid
		changed = true
	var pname := str(payload.get("from", ""))
	if not pname.is_empty() and slot.peer_name != pname:
		slot.peer_name = pname
		changed = true
	if changed:
		peers_changed.emit()


func _relay(payload: Dictionary, except_id: String) -> void:
	_broadcast(payload, except_id)


func _send_peer_list() -> void:
	if not Global.is_admin:
		return
	_broadcast({"t": "peers", "list": get_peers()})
	peers_changed.emit()


func _apply_peer_list(list: Variant) -> void:
	if typeof(list) != TYPE_ARRAY:
		return
	for item in list:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = item
		var pid := str(d.get("id", ""))
		if pid == local_id or pid.is_empty():
			continue
		Global.remember_peer(pid, str(d.get("name", "Cihaz")))
	peers_changed.emit()


func _poll_connection_state(slot: Slot) -> void:
	if slot.peer == null:
		return
	var state := slot.peer.get_connection_state()
	var now := _slot_open(slot)
	if now and not slot.was_connected:
		slot.was_connected = true
		if not _slots.has(slot):
			_slots.append(slot)
		if _pending == slot:
			_pending = null
		_want_resume = false
		status_changed.emit("Bağlandı. Odadaki cihaz: %d" % get_peers().size())
		connected.emit()
		peer_joined.emit(slot.id, slot.peer_name)
		peers_changed.emit()
		send_hello()
	elif slot.was_connected and state in [
		WebRTCPeerConnection.STATE_DISCONNECTED,
		WebRTCPeerConnection.STATE_FAILED,
		WebRTCPeerConnection.STATE_CLOSED,
	]:
		slot.was_connected = false
		_slots.erase(slot)
		peer_screens.erase(slot.id)
		peer_left.emit(slot.id)
		peers_changed.emit()
		if not link_connected():
			status_changed.emit("Bağlantı koptu.")
			disconnected.emit()
			if Global.auto_join:
				_want_resume = true
				_resume_wait = 2.0
		else:
			status_changed.emit("Bir cihaz ayrıldı.")
			if Global.is_admin:
				_send_peer_list()


func _slot_open(slot: Slot) -> bool:
	return (
		slot != null
		and slot.peer != null
		and slot.peer.get_connection_state() == WebRTCPeerConnection.STATE_CONNECTED
		and slot.channel != null
		and slot.channel.get_ready_state() == WebRTCDataChannel.STATE_OPEN
	)


func _drop_pending() -> void:
	if _pending == null:
		return
	if not _slots.has(_pending):
		_close_slot(_pending)
	_pending = null


func _close_slot(slot: Slot) -> void:
	if slot == null:
		return
	slot.channel = null
	if slot.peer != null:
		slot.peer.close()
		slot.peer = null


func _make_id() -> String:
	return "%d%02d" % [Time.get_ticks_msec() % 100000, randi() % 100]


func open_room() -> String:
	if not has_webrtc():
		status_changed.emit("WebRTC eklentisi yok.")
		return ""
	Global.is_admin = true
	admin_id = local_id
	if Global.room_id.is_empty():
		Global.room_id = _make_id()
	if Global.room_code.is_empty():
		Global.room_code = _make_room_code()
	room_code = Global.room_code
	Global.auto_join = true
	Global.save_settings()
	_want_resume = true
	_start_listening()
	status_changed.emit("Oda açık. Kod: %s" % room_code)
	code_ready.emit(room_code)
	return room_code


func join_room(raw_code: String) -> Error:
	if not has_webrtc():
		status_changed.emit("WebRTC eklentisi yok.")
		return ERR_UNAVAILABLE
	var code := _normalize_code(raw_code)
	if code.length() < 4:
		status_changed.emit("Oda kodu kısa.")
		return ERR_INVALID_DATA
	if link_connected() and room_code == code:
		return OK
	_reset_peers()
	Global.is_admin = false
	Global.room_code = code
	Global.auto_join = true
	Global.save_settings()
	room_code = code
	_want_resume = true
	_start_listening()
	_publish_join()
	status_changed.emit("Odaya bağlanılıyor: %s" % code)
	return OK


func _publish_join() -> void:
	_publish_signal({
		"k": "join",
		"from": local_id,
		"name": Global.username,
		"avatar": Global.avatar_jpg_b64(),
	})


func resume_room() -> void:
	if not Global.auto_join or Global.room_code.is_empty():
		return
	if link_connected():
		_want_resume = false
		return
	room_code = Global.room_code
	if not _listening or _ws == null:
		_start_listening()
	if Global.is_admin:
		Global.is_admin = true
		admin_id = local_id
		status_changed.emit("Oda açık. Kod: %s" % room_code)
	else:
		_publish_join()
		status_changed.emit("Odaya yeniden bağlanılıyor: %s" % room_code)


func _make_room_code() -> String:
	var code := ""
	for i in 6:
		code += CODE_ALPHABET[randi() % CODE_ALPHABET.length()]
	return code


func _normalize_code(raw: String) -> String:
	var text := raw.strip_edges().to_upper()
	text = text.replace("PURO-", "").replace(" ", "").replace("-", "")
	return text


func _topic() -> String:
	return "purooda%s" % room_code.to_lower()


func _start_listening() -> void:
	_listening = true
	_seen_msgs.clear()
	_close_signal_socket()
	_ws = WebSocketPeer.new()
	var url := "wss://ntfy.sh/%s/ws?since=2m" % _topic()
	var err := _ws.connect_to_url(url)
	_queue_http("poll", HTTPClient.METHOD_GET, "%s/%s/json?poll=1&since=2m" % [SIGNAL_HOST, _topic()], "")
	if err != OK:
		status_changed.emit("Sinyal bağlantısı açılamadı.")


func _close_signal_socket() -> void:
	if _ws != null:
		_ws.close()
		_ws = null


func _poll_signal_socket() -> void:
	if not _listening or _ws == null:
		return
	_ws.poll()
	var state := _ws.get_ready_state()
	if state == WebSocketPeer.STATE_OPEN:
		while _ws.get_available_packet_count() > 0:
			_handle_signal_line(_ws.get_packet().get_string_from_utf8())
	elif state == WebSocketPeer.STATE_CLOSED and _listening:
		_ws = null
		_queue_http("poll", HTTPClient.METHOD_GET, "%s/%s/json?poll=1&since=30s" % [SIGNAL_HOST, _topic()], "")
		_start_listening()


func _handle_signal_line(line: String) -> void:
	var parsed: Variant = JSON.parse_string(line)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var msg: Dictionary = parsed
	if str(msg.get("event", "")) != "message":
		return
	var mid := str(msg.get("id", ""))
	if mid.is_empty() or _seen_msgs.has(mid):
		return
	_seen_msgs[mid] = true
	if _seen_msgs.size() > 240:
		_seen_msgs.clear()
		_seen_msgs[mid] = true
	if msg.has("attachment") and typeof(msg.get("attachment")) == TYPE_DICTIONARY:
		var att: Dictionary = msg.get("attachment")
		var url := str(att.get("url", ""))
		if not url.is_empty():
			_queue_http("attach", HTTPClient.METHOD_GET, url, "")
			return
	_handle_signal_payload(str(msg.get("message", "")))


func _handle_signal_payload(raw: String) -> void:
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		var decoded := decode_code(raw)
		if decoded.is_empty():
			return
		parsed = decoded
	var p: Dictionary = parsed
	var from_id := str(p.get("from", ""))
	if from_id.is_empty() or from_id == local_id:
		return
	var to_id := str(p.get("to", ""))
	if not to_id.is_empty() and to_id != local_id:
		return
	match str(p.get("k", "")):
		"join":
			if Global.is_admin:
				_queue_guest_join(p)
		"offer":
			if not Global.is_admin:
				_accept_signal_offer(p)
		"answer":
			if Global.is_admin:
				_accept_signal_answer(p)


func _queue_guest_join(p: Dictionary) -> void:
	var guest_id := str(p.get("from", ""))
	for slot in _slots:
		if slot.id == guest_id and _slot_open(slot):
			return
	if _pending != null and _pending.id == guest_id:
		return
	for item in _join_queue:
		if typeof(item) == TYPE_DICTIONARY and str(item.get("from", "")) == guest_id:
			return
	peer_avatars[guest_id] = str(p.get("avatar", ""))
	_join_queue.append(p)
	_try_next_join()


func _try_next_join() -> void:
	if not Global.is_admin or _pending != null or _join_queue.is_empty():
		return
	var p: Dictionary = _join_queue.pop_front()
	var slot := Slot.new()
	slot.id = str(p.get("from", _make_id()))
	slot.peer_name = str(p.get("name", "Cihaz"))
	slot.role = "host"
	var err := _setup_slot(slot)
	if err != OK:
		return
	slot.channel = slot.peer.create_data_channel("chat", CHANNEL_OPTS)
	if slot.channel == null:
		status_changed.emit("Veri kanalı açılamadı.")
		return
	err = slot.peer.create_offer()
	if err != OK:
		status_changed.emit("Teklif oluşturulamadı.")
		return
	_pending = slot
	status_changed.emit("%s bağlanıyor..." % slot.peer_name)


func _publish_pending_signal() -> void:
	if _pending == null or _pending.local_sdp.is_empty():
		return
	if _pending.peer == null:
		return
	if _pending.peer.get_gathering_state() != WebRTCPeerConnection.GATHERING_STATE_COMPLETE:
		return
	if _pending.code_emitted:
		return
	_pending.code_emitted = true
	var kind := "offer" if _pending.local_type == "offer" else "answer"
	var payload := {
		"k": kind,
		"from": local_id,
		"to": _pending.id if kind == "offer" else admin_id,
		"slot": _pending.id,
		"sdp": _pending.local_sdp,
		"ice": _pending.ice.duplicate(true),
		"name": Global.username,
		"avatar": Global.avatar_jpg_b64(),
		"room": Global.room_id,
		"admin_id": admin_id if Global.is_admin else admin_id,
	}
	if kind == "answer":
		payload["to"] = admin_id
	_publish_signal(payload)
	status_changed.emit("Bağlantı bilgisi gönderildi, bekleniyor...")


func _accept_signal_offer(p: Dictionary) -> void:
	admin_id = str(p.get("from", p.get("admin_id", "")))
	Global.room_id = str(p.get("room", Global.room_id))
	Global.save_settings()
	_reset_peers()
	var slot := Slot.new()
	slot.id = admin_id
	slot.peer_name = str(p.get("name", "Yönetici"))
	slot.role = "guest"
	var avatar := str(p.get("avatar", ""))
	if not avatar.is_empty():
		peer_avatars[slot.id] = avatar
	var err := _setup_slot(slot)
	if err != OK:
		return
	slot.channel = slot.peer.create_data_channel("chat", CHANNEL_OPTS)
	if slot.channel == null:
		return
	err = slot.peer.set_remote_description("offer", str(p.get("sdp", "")))
	if err != OK:
		status_changed.emit("Davet alınamadı.")
		return
	_add_remote_ice(slot, p.get("ice", []))
	_pending = slot
	status_changed.emit("Yönetici bulundu, bağlanıyor...")


func _accept_signal_answer(p: Dictionary) -> void:
	if _pending == null or _pending.role != "host":
		return
	var err := _pending.peer.set_remote_description("answer", str(p.get("sdp", "")))
	if err != OK:
		status_changed.emit("Cevap alınamadı.")
		return
	_add_remote_ice(_pending, p.get("ice", []))
	status_changed.emit("Cevap geldi, bağlanıyor...")


func _publish_signal(payload: Dictionary) -> void:
	if room_code.is_empty():
		return
	var body := JSON.stringify(payload)
	if body.length() > 2800:
		_queue_http("pubfile", HTTPClient.METHOD_PUT, "%s/%s" % [SIGNAL_HOST, _topic()], body)
	else:
		_queue_http("pub", HTTPClient.METHOD_POST, "%s/%s" % [SIGNAL_HOST, _topic()], body)


func _queue_http(kind: String, method: int, url: String, body: String) -> void:
	_http_jobs.append({"kind": kind, "method": method, "url": url, "body": body})
	_pump_http()


func _pump_http() -> void:
	if _http_busy or _http_jobs.is_empty() or _http == null:
		return
	var job: Dictionary = _http_jobs.pop_front()
	_http_busy = true
	_http.set_meta("kind", str(job.get("kind", "")))
	var headers := PackedStringArray()
	var kind := str(job.get("kind", ""))
	if kind == "pubfile":
		headers.append("Filename: signal.json")
		headers.append("Content-Type: application/json")
	elif kind == "pub":
		headers.append("Content-Type: text/plain")
	var err := _http.request(str(job.get("url", "")), headers, int(job.get("method", HTTPClient.METHOD_GET)), str(job.get("body", "")))
	if err != OK:
		_http_busy = false
		status_changed.emit("Ağ isteği başlatılamadı.")


func _on_http_done(_result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_http_busy = false
	var kind := str(_http.get_meta("kind", ""))
	var text := body.get_string_from_utf8()
	if code < 200 or code >= 300:
		if kind == "poll" or kind == "attach" or kind.begins_with("pub"):
			status_changed.emit("Oda sunucusuna ulaşılamadı (%d)." % code)
		_pump_http()
		return
	if kind == "poll":
		for line in text.split("\n"):
			if not line.strip_edges().is_empty():
				_handle_signal_line(line)
	elif kind == "attach":
		_handle_signal_payload(text)
	_pump_http()


func _try_emit_code(slot: Slot) -> void:
	if room_code.is_empty():
		# Eski elle kod akışı duruyor; yeni oda kısa kod kullanır.
		if slot.code_emitted or slot.peer == null or slot.local_sdp.is_empty():
			return
		if slot.peer.get_gathering_state() != WebRTCPeerConnection.GATHERING_STATE_COMPLETE:
			return
		slot.code_emitted = true
		var role := "offer" if slot.local_type == "offer" else "answer"
		var payload := {
			"v": 2,
			"role": role,
			"type": slot.local_type,
			"sdp": slot.local_sdp,
			"ice": slot.ice.duplicate(true),
			"slot": slot.id,
			"room": Global.room_id,
			"admin_id": admin_id,
		}
		var code := encode_payload(payload)
		code_ready.emit(code)
		return
	if slot == _pending:
		_publish_pending_signal()
