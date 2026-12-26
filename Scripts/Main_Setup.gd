extends Node2D
## Ana pet sahnesi: mobil tam ekran gezinme, çoklu uzak Puro, sohbet.

const ACTOR_SCENE := preload("res://Scanes/puro_actor.tscn")

@onready var local_pet: Node2D = $LocalPet
var remote_pet: Node2D
@onready var menu: PopupMenu = $ContextMenu
@onready var mobile_bg: ColorRect = $MobileBg

var _settings: Window
var _chat: Window
var _screen_win: Window
var _screen_tex: TextureRect
var _remote_win: Window
var _screen_t := 0.0
var _screen_view_open := false
var _last_screen_jpg := PackedByteArray()
var _remote_name := "Karşı"
var _remote_pets: Dictionary = {}
var _hud: CanvasLayer
var _mobile_bar: HBoxContainer
var _last_speech_key := ""
var _last_speech_ms := 0
var _pass_sig := ""
var _last_screen_hash := 0


func _ready() -> void:
	add_to_group("pet_app")
	Global.apply_platform()
	_setup_windows_nodes()
	if Global.is_mobile():
		_setup_mobile()
	else:
		_setup_desktop()
	_setup_menu()
	if local_pet:
		local_pet.set_remote_mode(false)
	WebRTCLink.screen_received.connect(_on_screen_received)
	WebRTCLink.peers_changed.connect(_sync_remote_pets)
	WebRTCLink.peer_left.connect(_on_peer_left)
	if WebRTCLink.link_connected():
		on_link_connected()
	if Global.pending_chat:
		Global.pending_chat = false
		call_deferred("open_chat")
	call_deferred("_resume_room")


func _process(delta: float) -> void:
	_update_passthrough()
	_fit_mobile_bg()
	if not Global.share_screen or not WebRTCLink.link_connected():
		return
	_screen_t -= delta
	if _screen_t > 0.0:
		return
	_screen_t = 3.0 if Global.is_mobile() else 2.4
	_send_screen_snapshot()


func _setup_windows_nodes() -> void:
	pass


func _ensure_settings() -> void:
	if _settings != null:
		return
	_settings = load("res://Scanes/settings_window.tscn").instantiate()
	add_child(_settings)
	if _settings.has_method("setup") and local_pet:
		_settings.setup(local_pet.get_node_or_null("Mover"), local_pet)
	_settings.visible = false


func _ensure_chat() -> void:
	if _chat != null:
		return
	_chat = load("res://Scanes/chat_window.tscn").instantiate()
	add_child(_chat)
	if _chat.has_method("setup"):
		_chat.setup(local_pet)
	_chat.visible = false


func _setup_desktop() -> void:
	if mobile_bg:
		mobile_bg.visible = false
	var win := get_window()
	win.min_size = Vector2i(Global.MIN_WINDOW, Global.MIN_WINDOW)
	win.size = Global.pet_window_size()
	win.borderless = true
	win.always_on_top = true
	win.unresizable = true
	win.transparent = true
	get_viewport().transparent_bg = true
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_TRANSPARENT, true, win.get_window_id())
	win.position = Vector2i(160, 220)
	if local_pet:
		local_pet.position = Global.pet_origin()
		var mover := local_pet.get_node_or_null("Mover")
		if mover:
			mover.window_pos = Vector2(win.position)


func _setup_mobile() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	get_tree().auto_accept_quit = false
	get_viewport().transparent_bg = false
	RenderingServer.set_default_clear_color(ThemeHelper.BG)
	var vp := get_viewport().get_visible_rect().size
	var fit := clampf(vp.x / 280.0, Global.MIN_SCALE, 2.6)
	Global.char_scale = clampf(Global.char_scale, Global.MIN_SCALE, fit)
	if local_pet:
		local_pet.scale = Vector2(Global.char_scale, Global.char_scale)
		local_pet.position = Global.mobile_home()
		var mover := local_pet.get_node_or_null("Mover")
		if mover:
			mover.release_hold()
			mover.window_pos = local_pet.position
	_ensure_mobile_bg()
	_ensure_mobile_bar()


func _ensure_mobile_bg() -> void:
	if mobile_bg == null:
		return
	mobile_bg.visible = true
	mobile_bg.color = ThemeHelper.BG
	mobile_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mobile_bg.set_anchors_preset(Control.PRESET_TOP_LEFT)
	mobile_bg.z_index = -10
	_fit_mobile_bg()


func _fit_mobile_bg() -> void:
	if not Global.is_mobile() or mobile_bg == null:
		return
	var vp := get_viewport().get_visible_rect().size
	mobile_bg.position = Vector2.ZERO
	mobile_bg.size = vp


func _ensure_mobile_bar() -> void:
	if _hud != null:
		return
	_hud = CanvasLayer.new()
	_hud.layer = 20
	add_child(_hud)
	_mobile_bar = HBoxContainer.new()
	_mobile_bar.position = Vector2(12, 12)
	_mobile_bar.add_theme_constant_override("separation", 8)
	_hud.add_child(_mobile_bar)
	for item in [["Sohbet", open_chat], ["Ayarlar", open_settings], ["Menü", open_context_menu]]:
		var b := Button.new()
		b.text = str(item[0])
		b.custom_minimum_size = Vector2(110, 44)
		b.theme = ThemeHelper.make()
		b.pressed.connect(item[1])
		_mobile_bar.add_child(b)


func _setup_menu() -> void:
	menu.clear()
	menu.add_item("Sohbet", 0)
	menu.add_item("Ayarlar", 1)
	menu.add_separator()
	menu.add_item("Çıkış", 3)
	if not menu.id_pressed.is_connected(_on_menu_id):
		menu.id_pressed.connect(_on_menu_id)


func open_context_menu() -> void:
	if local_pet and local_pet.mover:
		local_pet.mover.hold_facing_user()
	var pos := Vector2i(DisplayServer.mouse_get_position())
	if Global.is_mobile():
		pos = Vector2i(24, 72)
	menu.position = pos
	menu.popup()


func _on_menu_id(id: int) -> void:
	match id:
		0:
			open_chat()
		1:
			open_settings(false)
		3:
			get_tree().quit()
	var composing := false
	if local_pet != null and local_pet.chat_bubble != null and local_pet.chat_bubble.has_method("is_composing"):
		composing = bool(local_pet.chat_bubble.is_composing())
	if local_pet and local_pet.mover and not (_settings and _settings.visible) and not composing:
		local_pet.mover.release_hold()


func open_settings(link_first: bool = false) -> void:
	_ensure_settings()
	if _settings == null:
		return
	if local_pet and local_pet.mover:
		local_pet.mover.hold_facing_user()
	_place_overlay(_settings, Vector2i(360, 560))
	if _settings.has_method("refresh_from_global"):
		_settings.refresh_from_global()
	if link_first and _settings.has_method("focus_link"):
		_settings.focus_link()
	_settings.visible = true
	_settings.show()
	_settings.grab_focus()


func open_chat() -> void:
	if local_pet and local_pet.has_method("open_chat_compose"):
		local_pet.open_chat_compose()


func _place_overlay(win: Window, desktop_size: Vector2i) -> void:
	if Global.is_mobile():
		win.size = Vector2i(get_viewport().get_visible_rect().size)
		win.position = Vector2i.ZERO
	else:
		win.size = Vector2i(400, 680) if win == _settings else desktop_size
		var wp := get_window().position
		var pos := wp + Vector2i(get_window().size.x + 10, 0)
		var screen := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
		if pos.x + win.size.x > screen.position.x + screen.size.x:
			pos.x = wp.x - win.size.x - 10
		win.position = _clamp_popup(pos, win.size)


func _clamp_popup(pos: Vector2i, size: Vector2i) -> Vector2i:
	var screen := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	var max_x := screen.position.x + screen.size.x - size.x
	var max_y := screen.position.y + screen.size.y - size.y
	return Vector2i(
		clampi(pos.x, screen.position.x, maxi(screen.position.x, max_x)),
		clampi(pos.y, screen.position.y, maxi(screen.position.y, max_y))
	)


func show_remote_speech(from_name: String, text: String, from_id: String = "") -> void:
	var key := "%s|%s|%s" % [from_id, from_name, text]
	var now := Time.get_ticks_msec()
	if key == _last_speech_key and now - _last_speech_ms < 400:
		return
	_last_speech_key = key
	_last_speech_ms = now
	var pet: Node2D = null
	if not from_id.is_empty():
		pet = _pet_for_id(from_id)
		if pet == null:
			pet = _ensure_remote_pet(from_id, from_name if not from_name.is_empty() else "Karşı")
	if pet == null:
		pet = _pet_for_name(from_name)
	if pet and pet.has_method("speak"):
		pet.remote_name = from_name if not from_name.is_empty() else pet.remote_name
		pet.speak(text)


func show_remote_typing(from_id: String, on: bool) -> void:
	var pet := _pet_for_id(from_id)
	if pet == null:
		return
	if on and pet.chat_bubble and pet.chat_bubble.has_method("show_typing"):
		pet.chat_bubble.show_typing(pet.remote_name)
	elif pet.chat_bubble and pet.chat_bubble.has_method("hide_now"):
		pet.chat_bubble.hide_now()


func show_remote_emotion(from_id: String, emotion: String) -> void:
	var pet := _pet_for_id(from_id)
	if pet and pet.has_method("_react"):
		pet._react(emotion)


func react_pet(peer_id: String, kind: String) -> void:
	var pet := _pet_for_id(peer_id)
	if pet == null:
		return
	if kind == "pat" and pet.has_method("_pat_local"):
		pet._pat_local()
	elif pet.has_method("_react"):
		pet._react(kind)


func peer_id_for_pet(pet: Node) -> String:
	for pid in _remote_pets.keys():
		if _remote_pets[pid] == pet:
			return str(pid)
	return ""


func set_remote_name(n: String) -> void:
	_remote_name = n if not n.is_empty() else "Karşı"


func apply_remote_state(p: Dictionary) -> void:
	_on_any_state(p)


func _on_any_state(p: Dictionary) -> void:
	var pid := str(p.get("from_id", ""))
	if pid.is_empty() or pid == WebRTCLink.local_id:
		return
	var pet := _ensure_remote_pet(pid, str(p.get("from", _remote_name)))
	if pet == null:
		return
	pet.apply_remote_state(p)


func on_link_connected() -> void:
	_sync_remote_pets()
	WebRTCLink.send_hello()
	if local_pet and local_pet.has_method("_send_state"):
		local_pet._send_state(true)


func on_link_disconnected() -> void:
	_clear_remote_pets()
	if _remote_win:
		_remote_win.visible = false
	_screen_view_open = false
	if _screen_win:
		_screen_win.visible = false


func _sync_remote_pets() -> void:
	var live: Dictionary = {}
	for info in WebRTCLink.get_peers():
		if bool(info.get("self", false)):
			continue
		var pid := str(info.get("id", ""))
		if pid.is_empty() or pid == WebRTCLink.local_id:
			continue
		live[pid] = true
		_ensure_remote_pet(pid, str(info.get("name", "Karşı")))
	for pid in _remote_pets.keys():
		if not live.has(pid):
			_remove_remote_pet(str(pid))


func _ensure_remote_pet(peer_id: String, peer_name: String) -> Node2D:
	if peer_id.is_empty():
		peer_id = "remote"
	if _remote_pets.has(peer_id) and is_instance_valid(_remote_pets[peer_id]):
		var existing: Node2D = _remote_pets[peer_id]
		existing.remote_name = peer_name
		existing.visible = true
		_apply_peer_skin(existing, peer_id)
		return existing
	var pet: Node2D = ACTOR_SCENE.instantiate()
	pet.set_remote_mode(true)
	add_child(pet)
	pet.remote_name = peer_name
	pet.visible = true
	_apply_peer_skin(pet, peer_id)
	if Global.is_mobile():
		pet.scale = Vector2(Global.char_scale, Global.char_scale)
		var idx := _remote_pets.size()
		pet.position = Global.mobile_home() + Vector2(idx * 30, idx * 40)
	else:
		_attach_remote_window(pet)
	_remote_pets[peer_id] = pet
	return pet


func _attach_remote_window(pet: Node2D) -> void:
	var win := Window.new()
	win.title = "Karşı Puro"
	win.borderless = true
	win.transparent = true
	win.always_on_top = true
	win.unresizable = true
	win.unfocusable = false
	win.size = _pet_window_size(pet)
	win.transparent_bg = true
	add_child(win)
	if pet.get_parent():
		pet.get_parent().remove_child(pet)
	win.add_child(pet)
	pet.position = _pet_origin(pet)
	win.position = get_window().position + Vector2i(_pet_window_size(pet).x + 16, 0)
	win.show()
	pet.set_meta("host_window", win)


func _remove_remote_pet(peer_id: String) -> void:
	if not _remote_pets.has(peer_id):
		return
	var pet: Node2D = _remote_pets[peer_id]
	_remote_pets.erase(peer_id)
	if pet == null:
		return
	if pet.has_meta("host_window"):
		var win: Window = pet.get_meta("host_window")
		if is_instance_valid(win):
			win.queue_free()
			return
	pet.queue_free()


func _clear_remote_pets() -> void:
	for pid in _remote_pets.keys():
		_remove_remote_pet(str(pid))
	_remote_pets.clear()


func _on_peer_left(_peer_id: String) -> void:
	_sync_remote_pets()


func _apply_peer_skin(pet: Node2D, peer_id: String) -> void:
	if pet == null or not pet.has_method("apply_character"):
		return
	var skin := str(WebRTCLink.peer_skins.get(peer_id, "puro"))
	if str(pet.get("character_id")) != skin:
		pet.apply_character(skin)
	relayout_pet(pet)


func relayout_remotes() -> void:
	for pet in _remote_pets.values():
		if pet:
			relayout_pet(pet)


func relayout_pet(pet: Node2D) -> void:
	if pet == null or Global.is_mobile():
		return
	if pet == local_pet:
		var win := get_window()
		if win and win.size != Global.pet_window_size():
			_grow_window(win, Global.pet_window_size())
		elif win:
			win.size = Global.pet_window_size()
		pet.position = Global.pet_origin()
		_pass_sig = ""
		return
	if not pet.has_meta("host_window"):
		return
	var remote_win: Window = pet.get_meta("host_window")
	if not is_instance_valid(remote_win):
		return
	var remote_wanted := _pet_window_size(pet)
	if remote_win.size != remote_wanted:
		_grow_window(remote_win, remote_wanted)
	else:
		remote_win.size = remote_wanted
	pet.position = _pet_origin(pet)
	_pass_sig = ""


func _pet_display(pet: Node2D) -> Vector2:
	if pet != null and pet.get("display_size") != null:
		return pet.display_size
	return Global.CHAR_SIZE


func _pet_window_size(pet: Node2D) -> Vector2i:
	if pet == local_pet or pet == null:
		return Global.pet_window_size()
	var bubble_w := Global.BUBBLE_MIN_W
	var bubble_h := Global.BUBBLE_H
	if pet.chat_bubble and pet.chat_bubble.visible:
		bubble_w = pet.chat_bubble.size.x
		bubble_h = pet.chat_bubble.size.y
	var layout := Global.layout_size_for(_pet_display(pet), bubble_w, bubble_h) * Global.char_scale
	return Vector2i(maxi(Global.MIN_WINDOW, int(round(layout.x))), maxi(Global.MIN_WINDOW, int(round(layout.y))))


func _pet_origin(pet: Node2D) -> Vector2:
	if pet == local_pet or pet == null:
		return Global.pet_origin()
	var bubble_w := Global.BUBBLE_MIN_W
	var bubble_h := Global.BUBBLE_H
	if pet.chat_bubble and pet.chat_bubble.visible:
		bubble_w = pet.chat_bubble.size.x
		bubble_h = pet.chat_bubble.size.y
	return Global.origin_in_window(_pet_display(pet), bubble_w, bubble_h)


func _pet_for_id(peer_id: String) -> Node2D:
	if peer_id.is_empty():
		return null
	if _remote_pets.has(peer_id) and is_instance_valid(_remote_pets[peer_id]):
		return _remote_pets[peer_id]
	return null


func _pet_for_name(from_name: String) -> Node2D:
	for pet in _remote_pets.values():
		if pet and str(pet.remote_name) == from_name:
			return pet
	if not _remote_pets.is_empty():
		return _remote_pets.values()[0]
	return null


func toggle_screen_view() -> void:
	if _screen_view_open:
		close_screen_view()
	else:
		open_screen_view()


func open_screen_view() -> void:
	_ensure_screen_window()
	_screen_view_open = true
	if _screen_win:
		_screen_win.visible = true
		_screen_win.show()
	if not _last_screen_jpg.is_empty():
		_show_screen_jpg(_last_screen_jpg)


func close_screen_view() -> void:
	_screen_view_open = false
	if _screen_win:
		_screen_win.visible = false
		_screen_win.hide()


func _ensure_screen_window() -> void:
	if _screen_win != null:
		return
	_screen_win = Window.new()
	_screen_win.title = "Karşı ekran"
	_screen_win.size = Vector2i(320, 200)
	_screen_win.always_on_top = true
	_screen_win.visible = false
	_screen_win.close_requested.connect(close_screen_view)
	add_child(_screen_win)
	_screen_tex = TextureRect.new()
	_screen_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_screen_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_screen_win.add_child(_screen_tex)
	if Global.is_mobile():
		_screen_win.position = Vector2i(12, 64)
	else:
		_screen_win.position = get_window().position + Vector2i(0, -210)


func _send_screen_snapshot() -> void:
	var img: Image = null
	if Global.is_mobile():
		img = get_viewport().get_texture().get_image()
	else:
		img = DisplayServer.screen_get_image(DisplayServer.window_get_current_screen())
	if img == null or img.is_empty():
		return
	var w := 240 if Global.is_mobile() else 280
	while img.get_width() > w * 2:
		img.shrink_x2()
	var h := int(round(float(img.get_height()) * (float(w) / maxf(1.0, float(img.get_width())))))
	img.resize(w, maxi(h, 1), Image.INTERPOLATE_BILINEAR)
	var jpg := img.save_jpg_to_buffer(0.28)
	var digest := hash(jpg)
	if digest == _last_screen_hash:
		return
	_last_screen_hash = digest
	WebRTCLink.send_screen(jpg)


func _on_screen_received(jpg: PackedByteArray) -> void:
	if jpg.is_empty():
		return
	_last_screen_jpg = jpg
	if _screen_view_open:
		_show_screen_jpg(jpg)


func _show_screen_jpg(jpg: PackedByteArray) -> void:
	_ensure_screen_window()
	if _screen_tex == null:
		return
	var img := Image.new()
	if img.load_jpg_from_buffer(jpg) != OK:
		return
	_screen_tex.texture = ImageTexture.create_from_image(img)


func _update_passthrough() -> void:
	if Global.is_mobile():
		return
	var win := get_window()
	if win == null:
		return
	var wanted := Global.pet_window_size()
	if win.size != wanted:
		_grow_window(win, wanted)
	if local_pet and local_pet.position != Global.pet_origin():
		local_pet.position = Global.pet_origin()
	var block := (_settings and _settings.visible) or menu.visible
	var bubble_on: bool = local_pet != null and local_pet.chat_bubble != null and local_pet.chat_bubble.visible
	var sig := "%s|%s|%s|%s|%s" % [wanted, block, bubble_on, Global.char_scale, _remote_pets.size()]
	if local_pet and local_pet.has_method("region_signature"):
		sig += "|" + str(local_pet.region_signature())
	elif local_pet and local_pet.has_method("hit_signature"):
		sig += "|" + str(local_pet.hit_signature())
	for pet in _remote_pets.values():
		if pet and pet.chat_bubble and pet.chat_bubble.visible:
			sig += "|r"
		if pet and pet.has_method("region_signature"):
			sig += "|" + str(pet.region_signature())
		elif pet and pet.has_method("hit_signature"):
			sig += "|" + str(pet.hit_signature())
	if sig == _pass_sig:
		return
	_pass_sig = sig
	_apply_pet_passthrough(win, local_pet, block)
	for pet in _remote_pets.values():
		if pet == null or not pet.has_meta("host_window"):
			continue
		var remote_win: Window = pet.get_meta("host_window")
		if is_instance_valid(remote_win):
			var remote_size := _pet_window_size(pet)
			var remote_origin := _pet_origin(pet)
			if pet.scale.x != Global.char_scale:
				pet.scale = Vector2(Global.char_scale, Global.char_scale)
			if pet.position != remote_origin:
				pet.position = remote_origin
			if remote_win.size != remote_size:
				_grow_window(remote_win, remote_size)
			_apply_pet_passthrough(remote_win, pet, false)


func _grow_window(win: Window, wanted: Vector2i) -> void:
	var old := win.size
	var pos := win.position
	win.min_size = Vector2i(Global.MIN_WINDOW, Global.MIN_WINDOW)
	win.size = wanted
	var actual := win.size
	if actual == old:
		return
	win.position = Vector2i(
		pos.x - int((actual.x - old.x) / 2.0),
		pos.y - (actual.y - old.y)
	)
	var host_pet := local_pet
	for pet in _remote_pets.values():
		if pet and pet.has_meta("host_window") and pet.get_meta("host_window") == win:
			host_pet = pet
			break
	if host_pet == local_pet:
		var mon := Global.monitor_rect()
		var origin := host_pet.position if host_pet else Global.pet_origin()
		var body := Global.pet_pixel_size()
		if host_pet and host_pet.get("display_size") != null:
			body = host_pet.display_size * host_pet.scale
		var min_pos := mon.position - origin
		var max_pos := mon.end - origin - body
		win.position = Vector2i(
			clampi(win.position.x, int(floor(min_pos.x)), int(ceil(maxf(min_pos.x, max_pos.x)))),
			clampi(win.position.y, int(floor(min_pos.y)), int(ceil(maxf(min_pos.y, max_pos.y))))
		)
	var host := local_pet
	for pet in _remote_pets.values():
		if pet and pet.has_meta("host_window") and pet.get_meta("host_window") == win:
			host = pet
			break
	if host and host.mover:
		host.mover.window_pos = Vector2(win.position)


func _apply_pet_passthrough(win: Window, pet: Node2D, block_all: bool) -> void:
	if win == null:
		return
	if block_all or pet == null:
		DisplayServer.window_set_mouse_passthrough(PackedVector2Array(), win.get_window_id())
		return
	var origin := pet.position
	var poly := PackedVector2Array()
	var local_poly := PackedVector2Array()
	if pet.has_method("region_polygon_local"):
		local_poly = pet.region_polygon_local()
	elif pet.has_method("hit_polygon_local"):
		local_poly = pet.hit_polygon_local()
	for pt in local_poly:
		poly.append(origin + pt * pet.scale)
	if poly.size() < 3:
		var raw_size := Global.CHAR_SIZE
		if pet.get("display_size") != null:
			raw_size = pet.display_size
		var rect := Rect2(origin, raw_size * pet.scale).grow(2.0)
		poly = PackedVector2Array([
			rect.position,
			Vector2(rect.end.x, rect.position.y),
			rect.end,
			Vector2(rect.position.x, rect.end.y),
		])
	DisplayServer.window_set_mouse_passthrough(poly, win.get_window_id())


func _resume_room() -> void:
	WebRTCLink.resume_room()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		get_tree().quit()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		open_context_menu()
