extends Node
## Kalıcı ayarlar, ilk kurulum, oda/admin ve platform yardımcıları.

const SAVE_PATH := "user://settings.json"
const PET_SIZE := Vector2i(176, 268)
const CHAR_SIZE := Vector2(112, 151)
const FIT_HEIGHT := 148.0
const FIT_WIDTH := 160.0
const PAD_X := 16.0
const PAD_TOP := 144.0
const PAD_BOTTOM := 10.0
const BUBBLE_MIN_W := 120.0
const BUBBLE_H := 72.0
const BUBBLE_MAX_H := 112.0
const NAME_H := 20.0
const DEFAULT_SCALE := 1.2
const MIN_SCALE := 0.2
const MAX_SCALE := 3.2
const MIN_WINDOW := 64
const SETTINGS_REV := 3
const AVATAR_PATH := "user://avatar.png"
const FIXED_SPEED := 80.0
const FIXED_INTERVAL := 10.0
const CharacterDB := preload("res://Scripts/characters.gd")

var username: String = "Purocu"
var sound_enabled: bool = true
var char_scale: float = DEFAULT_SCALE
var character_id: String = "puro"
var char_size: Vector2 = CHAR_SIZE
var share_screen: bool = false
var session_started: bool = false
var pending_chat: bool = false
var setup_complete: bool = false
var wander_speed: float = FIXED_SPEED
var wander_interval: float = FIXED_INTERVAL
var wander_mode: int = 1
var is_admin: bool = false
var room_id: String = ""
var room_code: String = ""
var auto_join: bool = false
var force_mobile: bool = false
var listen_keycode: int = KEY_I
var capturing_listen_key: bool = false
var ai_provider: String = "ollama"
var ai_api_key: String = ""
var ai_model: String = ""
var voice_reply: bool = false
var auto_listen: bool = true
var voice_name: String = "marin"
var bubble_w: float = BUBBLE_MIN_W
var bubble_h: float = BUBBLE_H
var saved_peers: Array = []
var avatar_rev: int = 0
var _avatar_b64 := ""
var _avatar_b64_rev := -1
var _lean_fps := 0


func _ready() -> void:
	if has_flag("mobile"):
		force_mobile = true
	load_settings()
	wander_mode = 1
	wander_speed = FIXED_SPEED
	wander_interval = FIXED_INTERVAL
	char_scale = clampf(char_scale, MIN_SCALE, MAX_SCALE)
	refresh_fps()


func has_flag(flag: String) -> bool:
	var dashed := "--" + flag
	for arg in OS.get_cmdline_user_args():
		if arg == flag or arg == dashed:
			return true
	for arg in OS.get_cmdline_args():
		if arg == flag or arg == dashed:
			return true
	return false


func is_mobile() -> bool:
	return force_mobile or OS.get_name() in ["Android", "iOS"] or OS.has_feature("mobile")


func refresh_fps() -> void:
	Engine.max_fps = 60 if is_mobile() or _lean_fps > 0 else 30


func set_lean_fps(on: bool) -> void:
	_lean_fps = maxi(0, _lean_fps + (1 if on else -1))
	refresh_fps()


func apply_platform() -> void:
	refresh_fps()
	if is_mobile():
		var root := get_tree().root
		if root:
			root.gui_embed_subwindows = true
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		DisplayServer.screen_set_keep_on(true)
	else:
		DisplayServer.screen_set_keep_on(false)


func pad_top_for(bubble_height: float = -1.0) -> float:
	var h := bubble_h if bubble_height < 0.0 else bubble_height
	if h <= BUBBLE_H:
		return PAD_TOP
	return maxf(PAD_TOP, h + NAME_H + 16.0)


func layout_size_for(display: Vector2, need_w: float = -1.0, need_h: float = -1.0) -> Vector2:
	var body := display if display.x > 1.0 and display.y > 1.0 else CHAR_SIZE
	var bw := bubble_w if need_w < 0.0 else need_w
	var bh := bubble_h if need_h < 0.0 else need_h
	return Vector2(
		maxf(body.x + PAD_X * 2.0, maxf(BUBBLE_MIN_W, bw) + 16.0),
		body.y + pad_top_for(bh) + PAD_BOTTOM
	)


func origin_for(display: Vector2, need_w: float = -1.0, need_h: float = -1.0) -> Vector2:
	var body := display if display.x > 1.0 and display.y > 1.0 else CHAR_SIZE
	var layout := layout_size_for(body, need_w, need_h)
	var bh := bubble_h if need_h < 0.0 else need_h
	return Vector2((layout.x - body.x) * 0.5, pad_top_for(bh))


func set_bubble_extent(width: float, height: float) -> void:
	bubble_w = maxf(36.0, width)
	bubble_h = maxf(28.0, height)


func clear_bubble_extent() -> void:
	bubble_w = BUBBLE_MIN_W
	bubble_h = BUBBLE_H

func pet_window_size() -> Vector2i:
	return window_size_for(char_size)


func window_size_for(display: Vector2) -> Vector2i:
	var layout := layout_size_for(display) * char_scale
	return Vector2i(maxi(MIN_WINDOW, int(round(layout.x))), maxi(MIN_WINDOW, int(round(layout.y))))


func pet_origin() -> Vector2:
	return origin_in_window(char_size)


func origin_in_window(display: Vector2, need_w: float = -1.0, need_h: float = -1.0) -> Vector2:
	var layout := layout_size_for(display, need_w, need_h) * char_scale
	var win := Vector2(window_size_for(display))
	if need_w >= 0.0 or need_h >= 0.0:
		win = Vector2(
			maxi(MIN_WINDOW, int(round(layout.x))),
			maxi(MIN_WINDOW, int(round(layout.y)))
		)
	var origin := origin_for(display, need_w, need_h) * char_scale
	origin.x += maxf(0.0, win.x - layout.x) * 0.5
	origin.y += maxf(0.0, win.y - layout.y)
	return origin


func pet_pixel_size() -> Vector2:
	return char_size * char_scale


func mobile_home() -> Vector2:
	return Vector2(36.0, 64.0 + PAD_TOP * char_scale)


func set_character(id: String) -> void:
	character_id = id if CharacterDB.has_id(id) else "puro"
	save_settings()


func monitor_rect() -> Rect2:
	if is_mobile():
		var tree := get_tree()
		var vp := Vector2(1080, 1920)
		if tree and tree.root:
			vp = tree.root.get_visible_rect().size
		return Rect2(Vector2.ZERO, vp)
	var idx := DisplayServer.window_get_current_screen()
	return Rect2(Vector2(DisplayServer.screen_get_position(idx)), Vector2(DisplayServer.screen_get_size(idx)))


func monitor_size() -> Vector2:
	return monitor_rect().size


func shared_monitor_size() -> Vector2:
	var best := monitor_size()
	if WebRTCLink:
		for key in WebRTCLink.peer_screens.keys():
			var other: Vector2 = WebRTCLink.peer_screens[key]
			if other.x * other.y > best.x * best.y:
				best = other
	return best


func map_peer_to_local(sender_rel: Vector2, sender_size: Vector2) -> Vector2:
	if sender_size.x < 2.0 or sender_size.y < 2.0:
		sender_size = monitor_size()
	var shared := shared_monitor_size()
	var sender_off := (shared - sender_size) * 0.5
	var local_off := (shared - monitor_size()) * 0.5
	return sender_rel + sender_off - local_off


func sync_area() -> Rect2:
	return monitor_rect()


func sync_pet_size() -> Vector2:
	if is_mobile():
		return pet_pixel_size()
	return Vector2(pet_window_size())


func pos_to_norm(pos: Vector2) -> Vector2:
	var area := sync_area()
	var pet := sync_pet_size()
	var span := (area.size - pet).max(Vector2.ONE)
	return Vector2(
		clampf((pos.x - area.position.x) / span.x, 0.0, 1.0),
		clampf((pos.y - area.position.y) / span.y, 0.0, 1.0)
	)


func norm_to_pos(norm: Vector2) -> Vector2:
	var area := sync_area()
	var pet := sync_pet_size()
	var span := (area.size - pet).max(Vector2.ONE)
	return area.position + Vector2(
		clampf(norm.x, 0.0, 1.0) * span.x,
		clampf(norm.y, 0.0, 1.0) * span.y
	)


func load_settings() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var data: Dictionary = parsed
	username = str(data.get("username", username)).strip_edges()
	if username.is_empty():
		username = "Purocu"
	sound_enabled = bool(data.get("sound_enabled", sound_enabled))
	var rev := int(data.get("rev", 0))
	var loaded_scale := float(data.get("char_scale", DEFAULT_SCALE))
	if rev < SETTINGS_REV:
		loaded_scale = DEFAULT_SCALE
	char_scale = clampf(loaded_scale, MIN_SCALE, MAX_SCALE)
	character_id = str(data.get("character_id", "puro"))
	if not CharacterDB.has_id(character_id):
		character_id = "puro"
	share_screen = bool(data.get("share_screen", false)) if rev >= SETTINGS_REV else false
	listen_keycode = int(data.get("listen_keycode", KEY_I))
	if listen_keycode <= 0:
		listen_keycode = KEY_I
	ai_provider = str(data.get("ai_provider", ai_provider))
	if ai_provider != "openai":
		ai_provider = "ollama"
	ai_api_key = str(data.get("ai_api_key", ai_api_key)).strip_edges()
	ai_model = str(data.get("ai_model", ai_model)).strip_edges()
	voice_reply = bool(data.get("voice_reply", voice_reply))
	auto_listen = bool(data.get("auto_listen", true))
	voice_name = str(data.get("voice_name", voice_name)).strip_edges()
	if voice_name.is_empty():
		voice_name = "marin"
	wander_speed = FIXED_SPEED
	wander_interval = FIXED_INTERVAL
	wander_mode = 1
	setup_complete = bool(data.get("setup_complete", false))
	is_admin = bool(data.get("is_admin", false))
	room_id = str(data.get("room_id", ""))
	room_code = str(data.get("room_code", "")).strip_edges().to_upper()
	auto_join = bool(data.get("auto_join", false))
	var peers: Variant = data.get("saved_peers", [])
	saved_peers = peers if typeof(peers) == TYPE_ARRAY else []
	if rev < SETTINGS_REV:
		save_settings()


func save_settings() -> void:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify({
		"username": username,
		"sound_enabled": sound_enabled,
		"char_scale": char_scale,
		"character_id": character_id,
		"share_screen": share_screen,
		"listen_keycode": listen_keycode,
		"ai_provider": ai_provider,
		"ai_api_key": ai_api_key,
		"ai_model": ai_model,
		"voice_reply": voice_reply,
		"auto_listen": auto_listen,
		"voice_name": voice_name,
		"wander_speed": wander_speed,
		"wander_interval": wander_interval,
		"wander_mode": wander_mode,
		"setup_complete": setup_complete,
		"is_admin": is_admin,
		"room_id": room_id,
		"room_code": room_code,
		"auto_join": auto_join,
		"saved_peers": saved_peers,
		"rev": SETTINGS_REV,
	}))


func set_listen_key(keycode: int) -> void:
	if keycode <= 0:
		return
	listen_keycode = keycode
	save_settings()


func listen_key_name() -> String:
	var label := OS.get_keycode_string(listen_keycode)
	if label.is_empty():
		return "I"
	return label


func set_username(v: String) -> void:
	username = v.strip_edges()
	if username.is_empty():
		username = "Purocu"
	if username.length() > 16:
		username = username.substr(0, 16)
	save_settings()


func complete_setup() -> void:
	setup_complete = true
	session_started = true
	save_settings()


func remember_peer(peer_id: String, peer_name: String) -> void:
	if peer_id.is_empty():
		return
	for item in saved_peers:
		if typeof(item) == TYPE_DICTIONARY and str(item.get("id", "")) == peer_id:
			if str(item.get("name", "")) == peer_name:
				return
			item["name"] = peer_name
			save_settings()
			return
	saved_peers.append({"id": peer_id, "name": peer_name})
	save_settings()


func wipe_data() -> void:
	setup_complete = false
	session_started = false
	pending_chat = false
	is_admin = false
	room_id = ""
	saved_peers.clear()
	username = "Purocu"
	sound_enabled = true
	char_scale = DEFAULT_SCALE
	character_id = "puro"
	char_size = CHAR_SIZE
	share_screen = false
	listen_keycode = KEY_I
	capturing_listen_key = false
	ai_provider = "ollama"
	ai_api_key = ""
	ai_model = ""
	voice_reply = false
	auto_listen = true
	voice_name = "marin"
	clear_bubble_extent()
	wander_speed = FIXED_SPEED
	wander_interval = FIXED_INTERVAL
	wander_mode = 1
	room_code = ""
	auto_join = false
	if FileAccess.file_exists(AVATAR_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(AVATAR_PATH))
	avatar_rev += 1
	_avatar_b64 = ""
	_avatar_b64_rev = -1
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	save_settings()


func toggle_sound() -> bool:
	sound_enabled = not sound_enabled
	save_settings()
	return sound_enabled


func has_avatar() -> bool:
	return FileAccess.file_exists(AVATAR_PATH)


func load_avatar_image() -> Image:
	if not has_avatar():
		return null
	var img := Image.new()
	if img.load(AVATAR_PATH) != OK:
		return null
	return img


func avatar_texture() -> Texture2D:
	var img := load_avatar_image()
	if img == null:
		return null
	img = square_image(img)
	return ImageTexture.create_from_image(img)


func square_image(img: Image) -> Image:
	if img == null or img.is_empty():
		return img
	if img.get_width() == img.get_height():
		return img
	var side := mini(img.get_width(), img.get_height())
	var x := int((img.get_width() - side) / 2.0)
	var y := int((img.get_height() - side) / 2.0)
	return img.get_region(Rect2i(x, y, side, side))


func save_avatar_from_path(path: String) -> bool:
	var img := Image.new()
	if img.load(path) != OK:
		return false
	return save_avatar_image(img)


func save_avatar_image(img: Image) -> bool:
	if img == null or img.is_empty():
		return false
	var side := mini(img.get_width(), img.get_height())
	var x := int((img.get_width() - side) / 2.0)
	var y := int((img.get_height() - side) / 2.0)
	img = img.get_region(Rect2i(x, y, side, side))
	img.resize(128, 128, Image.INTERPOLATE_LANCZOS)
	var err := img.save_png(AVATAR_PATH)
	if err != OK:
		return false
	avatar_rev += 1
	_avatar_b64 = ""
	_avatar_b64_rev = -1
	save_settings()
	return true


func avatar_jpg_b64() -> String:
	if _avatar_b64_rev == avatar_rev:
		return _avatar_b64
	var img := load_avatar_image()
	if img == null:
		_avatar_b64 = ""
		_avatar_b64_rev = avatar_rev
		return ""
	img = square_image(img)
	img.resize(64, 64, Image.INTERPOLATE_BILINEAR)
	_avatar_b64 = Marshalls.raw_to_base64(img.save_jpg_to_buffer(0.72))
	_avatar_b64_rev = avatar_rev
	return _avatar_b64


func texture_from_jpg_b64(b64: String) -> Texture2D:
	if b64.is_empty():
		return null
	var img := Image.new()
	if img.load_jpg_from_buffer(Marshalls.base64_to_raw(b64)) != OK:
		return null
	img = square_image(img)
	img.resize(64, 64, Image.INTERPOLATE_BILINEAR)
	return ImageTexture.create_from_image(img)
