extends Node2D
## Yerel Puro: pat, duygu, sürükleme, sohbet balonu ve WebRTC senkronu.

const RESUME_DELAY_SEC := 1.0
const STATE_INTERVAL := 0.08
const TYPING_HOLD := 1.6

@onready var sprite: AnimatedSprite2D = $Sprite
@onready var hand: AnimatedSprite2D = $Hand
@onready var bubble: AnimatedSprite2D = $Emotion
@onready var chat_bubble: Control = $ChatBubble
@onready var mover: Node = $Mover
@onready var drag: Control = $HitArea
@onready var pat1: AudioStreamPlayer = $Pat1
@onready var pat2: AudioStreamPlayer = $Pat2

var is_remote := false
var remote_name: String = "Karşı"
var _pat_toggle := false
var _squish: Tween
var _reaction_seq := 0
var _typing_t := -1.0
var _state_emit_t := 0.0
var _last_state := Vector2i(-9999, -9999)
var _last_anim := ""
var _last_hand := false
var _last_rot := 0.0
var _heart_t := 0.0
var _tag_text := ""
var _tag_visible := false
var _leaning := false
var _puro_frames: SpriteFrames
var character_id: String = "puro"
var display_size: Vector2 = Global.CHAR_SIZE
var _fit_scale := 1.0
var _hit_key := ""
var _hit_image: Image
var _hit_poly := PackedVector2Array()
var _hit_tex_size := Vector2.ZERO


func _ready() -> void:
	if name == "RemotePet":
		is_remote = true
	scale = Vector2(Global.char_scale, Global.char_scale)
	if sprite:
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_puro_frames = Global.CharacterDB.keyed_frames(sprite.sprite_frames)
		apply_character(Global.character_id if not is_remote else character_id)
		sprite.play("idle")
	_ensure_name_tag()
	_place_name_tag()
	_place_chat_bubble()
	if hand:
		hand.visible = false
	if bubble:
		bubble.visible = false
	if drag and drag.has_signal("tapped"):
		drag.tapped.connect(_on_tapped)
	if chat_bubble and chat_bubble.has_signal("message_submitted"):
		chat_bubble.message_submitted.connect(_on_bubble_message)
		chat_bubble.compose_typed.connect(_on_bubble_typed)
		chat_bubble.compose_closed.connect(_on_bubble_closed)
		chat_bubble.bubble_closed.connect(_on_bubble_hidden)
	_apply_sound()
	call_deferred("_connect_net")


func _exit_tree() -> void:
	if _leaning:
		_leaning = false
		Global.set_lean_fps(false)


func _connect_net() -> void:
	if is_remote:
		return
	if WebRTCLink.pat_received.is_connected(_on_pat_received):
		return
	WebRTCLink.pat_received.connect(_on_pat_received)
	WebRTCLink.chat_received.connect(_on_chat_received)
	WebRTCLink.typing_received.connect(_on_typing_received)
	WebRTCLink.emotion_received.connect(_on_emotion_received)
	WebRTCLink.hello_received.connect(_on_hello_received)
	WebRTCLink.state_received.connect(_on_state_received)
	WebRTCLink.connected.connect(_on_link_connected)
	WebRTCLink.disconnected.connect(_on_link_disconnected)


func _ensure_name_tag() -> void:
	if get_node_or_null("NameTag") != null:
		return
	var tag := Label.new()
	tag.name = "NameTag"
	tag.position = Vector2(-18, -24)
	tag.size = Vector2(148, 20)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tag.add_theme_font_size_override("font_size", 12)
	tag.add_theme_color_override("font_color", Color("#ffd98a"))
	tag.add_theme_color_override("font_outline_color", Color("#1c1612"))
	tag.add_theme_constant_override("outline_size", 4)
	tag.add_theme_font_override("font", ThemeHelper.ui_font())
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tag)
	refresh_name_tag()


func _place_chat_bubble() -> void:
	if chat_bubble == null:
		return
	var bubble_w := clampf(maxf(display_size.x + 28.0, Global.BUBBLE_MIN_W), Global.BUBBLE_MIN_W, 220.0)
	if _text_is_long():
		bubble_w = 220.0
	var bubble_h := Global.BUBBLE_H
	if chat_bubble.size.y > Global.BUBBLE_H:
		bubble_h = chat_bubble.size.y
	chat_bubble.custom_minimum_size = Vector2(bubble_w, bubble_h)
	chat_bubble.size = Vector2(bubble_w, bubble_h)
	chat_bubble.position = Vector2((display_size.x - bubble_w) * 0.5, -(bubble_h + Global.NAME_H + 8.0))
	chat_bubble.pivot_offset = chat_bubble.size * 0.5
	chat_bubble.z_index = 8
	if chat_bubble.has_method("fit_to_size"):
		chat_bubble.fit_to_size()
	if chat_bubble.visible:
		var label := chat_bubble.get_node_or_null("Panel/VBox/Text") as Label
		if label and label.visible:
			var name_h := 16.0
			var text_h := label.get_minimum_size().y
			var fitted := maxf(Global.BUBBLE_H, name_h + text_h + 22.0)
			if fitted > bubble_h + 1.0:
				bubble_h = fitted
				chat_bubble.size.y = bubble_h
				chat_bubble.custom_minimum_size.y = bubble_h
				chat_bubble.position.y = -(bubble_h + Global.NAME_H + 8.0)
	if not is_remote and chat_bubble.visible:
		Global.set_bubble_extent(bubble_w, bubble_h)
		var app := get_tree().get_first_node_in_group("pet_app")
		if app and app.has_method("relayout_pet"):
			app.relayout_pet(self)


func _text_is_long() -> bool:
	var label := chat_bubble.get_node_or_null("Panel/VBox/Text") as Label
	if label == null:
		return false
	return label.text.length() > 42


func apply_character(id: String) -> void:
	if sprite == null:
		return
	character_id = id if Global.CharacterDB.has_id(id) else "puro"
	if character_id == "puro" or Global.CharacterDB.build(character_id) == null:
		if _puro_frames:
			sprite.sprite_frames = _puro_frames
		character_id = "puro"
	else:
		sprite.sprite_frames = Global.CharacterDB.build(character_id)
	sprite.flip_h = false
	_hit_key = ""
	_fit_character()
	if sprite.sprite_frames and sprite.sprite_frames.has_animation("idle"):
		sprite.play("idle")
	if not is_remote:
		Global.char_size = display_size
	_notify_layout()


func _fit_character() -> void:
	var raw := _max_frame_size()
	var fit := Global.FIT_HEIGHT / maxf(raw.y, 1.0)
	if raw.x * fit > Global.FIT_WIDTH:
		fit = Global.FIT_WIDTH / maxf(raw.x, 1.0)
	_fit_scale = fit
	sprite.scale = Vector2(fit, fit)
	display_size = raw * fit
	sprite.position = display_size * 0.5
	if drag:
		drag.size = display_size
		drag.position = Vector2.ZERO
	_place_accessories()
	_place_chat_bubble()
	_place_name_tag()


func _max_frame_size() -> Vector2:
	var raw := Global.CHAR_SIZE
	if sprite == null or sprite.sprite_frames == null:
		return raw
	var found := false
	for anim_name in sprite.sprite_frames.get_animation_names():
		var count := sprite.sprite_frames.get_frame_count(anim_name)
		for i in count:
			var tex := sprite.sprite_frames.get_frame_texture(anim_name, i)
			if tex == null:
				continue
			var size := tex.get_size()
			if not found:
				raw = size
				found = true
			else:
				raw.x = maxf(raw.x, size.x)
				raw.y = maxf(raw.y, size.y)
	return raw


func _place_accessories() -> void:
	if hand:
		var hand_fit := display_size.y / Global.FIT_HEIGHT
		hand.scale = Vector2(0.53571427, 0.53571427) * hand_fit
		hand.position = Vector2(display_size.x * 0.46, display_size.y * 0.18)
	if bubble:
		bubble.scale = Vector2(1.1666666, 1.1666666) * (display_size.y / Global.FIT_HEIGHT)
		bubble.position = Vector2(display_size.x * 0.82, 6.0)
		if bubble.has_method("remember_rest"):
			bubble.remember_rest()


func _place_name_tag() -> void:
	var tag := get_node_or_null("NameTag") as Label
	if tag == null:
		return
	var tag_w := maxf(display_size.x, 96.0)
	tag.size = Vector2(tag_w, Global.NAME_H)
	tag.position = Vector2((display_size.x - tag_w) * 0.5, -(Global.NAME_H + 4.0))


func _notify_layout() -> void:
	if not is_inside_tree():
		return
	var app := get_tree().get_first_node_in_group("pet_app")
	if app and app.has_method("relayout_pet"):
		app.relayout_pet(self)


func refresh_name_tag() -> void:
	var tag := get_node_or_null("NameTag") as Label
	if tag == null:
		return
	var next_text := remote_name if is_remote else Global.username
	var next_visible := WebRTCLink.link_connected() or is_remote
	if next_text == _tag_text and next_visible == _tag_visible:
		return
	_tag_text = next_text
	_tag_visible = next_visible
	tag.text = next_text
	tag.visible = next_visible


func set_remote_mode(on: bool) -> void:
	is_remote = on
	if mover:
		mover.remote_driven = on
		if on and mover.has_method("hold_facing_user"):
			mover.hold_facing_user()


func _process(delta: float) -> void:
	refresh_name_tag()
	_update_lean_fps()
	if sprite:
		sprite.flip_h = Global.CharacterDB.flip_right(character_id) and str(sprite.animation) == "walk_right"
	if is_remote:
		return
	if _typing_t > 0.0:
		_typing_t -= delta
		if _typing_t <= 0.0 and WebRTCLink.link_connected():
			WebRTCLink.send_typing(false)
	if not WebRTCLink.link_connected():
		return
	_state_emit_t -= delta
	_heart_t -= delta
	if _state_emit_t > 0.0:
		return
	_state_emit_t = STATE_INTERVAL
	var beat := _heart_t <= 0.0
	if beat:
		_heart_t = 0.25
	_send_state(beat)


func _update_lean_fps() -> void:
	var leaning := sprite != null and absf(sprite.rotation) > 0.012
	if leaning == _leaning:
		return
	_leaning = leaning
	Global.set_lean_fps(leaning)


func current_sync_pos() -> Vector2:
	if Global.is_mobile():
		return global_position
	var win := get_window()
	if win:
		return Vector2(win.position)
	return global_position


func _send_state(force: bool) -> void:
	var pos := current_sync_pos()
	var norm := Global.pos_to_norm(pos)
	var anim := str(sprite.animation) if sprite else "idle"
	var frame := int(sprite.frame) if sprite else 0
	var hand_on := bool(hand and hand.visible)
	var rot := sprite.rotation if sprite else 0.0
	var packed := Vector2i(int(round(norm.x * 1000.0)), int(round(norm.y * 1000.0)))
	if not force and packed == _last_state and anim == _last_anim and hand_on == _last_hand and absf(rot - _last_rot) < 0.01:
		return
	WebRTCLink.emit_state({
		"nx": snappedf(norm.x, 0.001),
		"ny": snappedf(norm.y, 0.001),
		"anim": anim,
		"frame": frame,
		"hand": hand_on,
		"rot": snappedf(rot, 0.01),
		"skin": Global.character_id,
	})
	_last_state = packed
	_last_anim = anim
	_last_hand = hand_on
	_last_rot = rot


func typing_started() -> void:
	_typing_t = TYPING_HOLD
	if WebRTCLink.link_connected():
		WebRTCLink.send_typing(true)
	if chat_bubble and chat_bubble.has_method("is_composing") and chat_bubble.is_composing():
		return
	if chat_bubble and chat_bubble.has_method("show_typing"):
		chat_bubble.show_typing(Global.username)


func speak(text: String) -> void:
	if chat_bubble and chat_bubble.has_method("show_text"):
		chat_bubble.show_text(Global.username if not is_remote else remote_name, text)


func show_voice_hold(text: String) -> void:
	if mover and mover.has_method("hold_facing_user"):
		mover.hold_facing_user()
	if chat_bubble and chat_bubble.has_method("show_hold"):
		chat_bubble.show_hold(Global.CharacterDB.display_name(character_id), text)


func show_voice_reply(text: String) -> void:
	if chat_bubble and chat_bubble.has_method("show_text"):
		chat_bubble.show_text(Global.CharacterDB.display_name(character_id), text)


func open_chat_compose() -> void:
	if is_remote or chat_bubble == null or not chat_bubble.has_method("begin_compose"):
		return
	if mover and mover.has_method("hold_facing_user"):
		mover.hold_facing_user()
	chat_bubble.begin_compose(Global.username)
	var win := get_window()
	if win:
		win.grab_focus()


func _on_bubble_typed(_text: String) -> void:
	typing_started()


func _on_bubble_message(text: String) -> void:
	speak(text)
	if WebRTCLink.link_connected():
		WebRTCLink.send_chat_named(text)
		WebRTCLink.send_typing(false)
	_release_chat_hold()


func _on_bubble_hidden() -> void:
	if is_remote:
		return
	Global.clear_bubble_extent()
	var app := get_tree().get_first_node_in_group("pet_app")
	if app and app.has_method("relayout_pet"):
		app.relayout_pet(self)


func _on_bubble_closed() -> void:
	if WebRTCLink.link_connected():
		WebRTCLink.send_typing(false)
	_release_chat_hold()


func _release_chat_hold() -> void:
	if mover and mover.has_method("release_hold"):
		mover.release_hold()


func apply_remote_state(p: Dictionary) -> void:
	var skin := str(p.get("skin", ""))
	if not skin.is_empty() and skin != character_id:
		apply_character(skin)
	var mapped := Global.norm_to_pos(Vector2(float(p.get("nx", 0.0)), float(p.get("ny", 0.0))))
	if not p.has("nx"):
		mapped = Vector2(float(p.get("x", 0.0)), float(p.get("y", 0.0)))
	if mover and mover.has_method("set_external"):
		mover.set_external(mapped)
	var anim := str(p.get("anim", "idle"))
	if sprite and sprite.sprite_frames and sprite.sprite_frames.has_animation(anim):
		if sprite.animation != anim:
			sprite.animation = anim
		if not sprite.is_playing():
			sprite.play()
		var frame := int(p.get("frame", sprite.frame))
		var count := sprite.sprite_frames.get_frame_count(anim)
		if count > 0 and absi(frame - sprite.frame) > 1:
			sprite.frame = clampi(frame, 0, count - 1)
	if sprite:
		sprite.rotation = lerp_angle(sprite.rotation, float(p.get("rot", 0.0)), 0.4)
	var hand_on := bool(p.get("hand", false))
	if hand:
		if hand_on and hand.has_method("play_pat") and not hand.visible:
			hand.play_pat()
		elif not hand_on:
			hand.visible = false


func _on_tapped(region: String) -> void:
	if is_remote:
		_pat_local()
		if WebRTCLink.link_connected():
			var app := get_tree().get_first_node_in_group("pet_app")
			var target := ""
			if app and app.has_method("peer_id_for_pet"):
				target = str(app.peer_id_for_pet(self))
			WebRTCLink.send_pat(target)
		return
	match region:
		"pat":
			_on_patpat()
		"menu":
			_open_menu()
		"body":
			_react("gicik")
		"belly":
			_react("zzz")
		_:
			_on_patpat()


func _on_patpat() -> void:
	_pat_local()
	if WebRTCLink.link_connected():
		WebRTCLink.send_pat(WebRTCLink.local_id)
		WebRTCLink.send_emotion("kalp")


func _pat_local() -> void:
	if Global.sound_enabled:
		if _pat_toggle and pat1:
			pat1.play()
		elif pat2:
			pat2.play()
	_pat_toggle = not _pat_toggle
	if hand and hand.has_method("play_pat"):
		hand.play_pat()
	_squish_bounce()
	_react("kalp")


func _on_pat_received(from_id: String, to_id: String) -> void:
	var app := get_tree().get_first_node_in_group("pet_app")
	if to_id.is_empty() or to_id == WebRTCLink.local_id:
		_pat_local()
		return
	if app and app.has_method("react_pet"):
		app.react_pet(to_id, "pat")


func _react(emotion: String) -> void:
	_reaction_seq += 1
	var seq := _reaction_seq
	if mover and mover.has_method("hold_facing_user"):
		mover.hold_facing_user()
	if bubble and bubble.has_method("show_emotion"):
		var showed: bool = await bubble.show_emotion(emotion)
		if seq != _reaction_seq or not showed:
			return
	await get_tree().create_timer(RESUME_DELAY_SEC).timeout
	if seq != _reaction_seq:
		return
	if mover and mover.has_method("resume_wander") and not is_remote:
		mover.resume_wander()


func _on_chat_received(from_name: String, text: String, from_id: String = "") -> void:
	var app := get_tree().get_first_node_in_group("pet_app")
	if app and app.has_method("show_remote_speech"):
		app.show_remote_speech(from_name, text, from_id)


func _on_typing_received(from_id: String, on: bool) -> void:
	var app := get_tree().get_first_node_in_group("pet_app")
	if app and app.has_method("show_remote_typing"):
		app.show_remote_typing(from_id, on)


func _on_emotion_received(from_id: String, emotion: String) -> void:
	var app := get_tree().get_first_node_in_group("pet_app")
	if app and app.has_method("show_remote_emotion"):
		app.show_remote_emotion(from_id, emotion)


func _on_hello_received(from_name: String) -> void:
	remote_name = from_name if not from_name.is_empty() else "Karşı"
	var app := get_tree().get_first_node_in_group("pet_app")
	if app and app.has_method("set_remote_name"):
		app.set_remote_name(remote_name)


func _on_state_received(p: Dictionary) -> void:
	var app := get_tree().get_first_node_in_group("pet_app")
	if app and app.has_method("apply_remote_state"):
		app.apply_remote_state(p)


func _on_link_connected() -> void:
	_send_state(true)
	var app := get_tree().get_first_node_in_group("pet_app")
	if app and app.has_method("on_link_connected"):
		app.on_link_connected()


func _on_link_disconnected() -> void:
	var app := get_tree().get_first_node_in_group("pet_app")
	if app and app.has_method("on_link_disconnected"):
		app.on_link_disconnected()


func _open_menu() -> void:
	var app := get_tree().get_first_node_in_group("pet_app")
	if app and app.has_method("open_context_menu"):
		app.open_context_menu()


func _squish_bounce() -> void:
	if sprite == null:
		return
	if _squish:
		_squish.kill()
	sprite.scale = Vector2(_fit_scale, _fit_scale)
	_squish = create_tween()
	_squish.tween_property(sprite, "scale", Vector2(_fit_scale * 1.08, _fit_scale * 0.86), 0.08)
	_squish.tween_property(sprite, "scale", Vector2(_fit_scale, _fit_scale), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _apply_sound() -> void:
	var bus := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_mute(bus, not Global.sound_enabled)


func refresh_sound() -> void:
	_apply_sound()


func hit_signature() -> String:
	_ensure_hit()
	return _hit_key


func region_signature() -> String:
	_ensure_hit()
	var hand_bit := "0"
	if hand and hand.visible:
		hand_bit = "h%d:%.2f" % [hand.frame, hand.position.y]
	var bubble_bit := "0"
	if bubble and bubble.visible:
		bubble_bit = "b%.1f" % bubble.position.y
	var chat_bit := "0"
	if chat_bubble and chat_bubble.visible:
		chat_bit = "c%.0fx%.0f" % [chat_bubble.size.x, chat_bubble.size.y]
	var tag := get_node_or_null("NameTag") as CanvasItem
	var tag_bit := "1" if tag and tag.visible else "0"
	return "%s|%s|%s|%s|%s" % [_hit_key, hand_bit, bubble_bit, chat_bit, tag_bit]


func hit_polygon_local() -> PackedVector2Array:
	_ensure_hit()
	return _hit_poly


func region_polygon_local() -> PackedVector2Array:
	_ensure_hit()
	var extras := _accessory_rects()
	if extras.is_empty():
		return _hit_poly
	var pts := PackedVector2Array()
	for pt in _hit_poly:
		pts.append(pt)
	for rect in extras:
		pts.append(rect.position)
		pts.append(Vector2(rect.end.x, rect.position.y))
		pts.append(rect.end)
		pts.append(Vector2(rect.position.x, rect.end.y))
	var hull := Geometry2D.convex_hull(pts)
	if hull.size() >= 3:
		return hull
	return _hit_poly


func _accessory_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	if hand and hand.visible:
		rects.append(_sprite_rect(hand))
	if bubble and bubble.visible:
		rects.append(_sprite_rect(bubble))
	if chat_bubble and chat_bubble.visible:
		rects.append(Rect2(chat_bubble.position, chat_bubble.size).grow(3.0))
	var tag := get_node_or_null("NameTag") as Control
	if tag and tag.visible:
		rects.append(Rect2(tag.position, tag.size).grow(2.0))
	return rects


func _sprite_rect(node: AnimatedSprite2D) -> Rect2:
	var size := Vector2(32, 32)
	if node.sprite_frames and node.sprite_frames.has_animation(node.animation):
		var tex := node.sprite_frames.get_frame_texture(node.animation, node.frame)
		if tex:
			size = tex.get_size() * node.scale
	var top_left := node.position - size * 0.5
	if not node.centered:
		top_left = node.position
	return Rect2(top_left, size).grow(3.0)


func hit_opaque(local_point: Vector2) -> bool:
	_ensure_hit()
	if _hit_image == null or sprite == null:
		return Rect2(Vector2.ZERO, display_size).has_point(local_point)
	var p := local_point
	if absf(sprite.rotation) > 0.001:
		p = sprite.position + (local_point - sprite.position).rotated(-sprite.rotation)
	var scale := sprite.scale
	if absf(scale.x) < 0.001 or absf(scale.y) < 0.001:
		return false
	var drawn := _hit_tex_size * scale
	var top_left := sprite.position - drawn * 0.5
	var pix := (p - top_left) / scale
	if sprite.flip_h:
		pix.x = _hit_tex_size.x - pix.x
	var ix := int(floor(pix.x))
	var iy := int(floor(pix.y))
	for oy in range(-1, 2):
		for ox in range(-1, 2):
			var x := ix + ox
			var y := iy + oy
			if x < 0 or y < 0 or x >= _hit_image.get_width() or y >= _hit_image.get_height():
				continue
			if _hit_image.get_pixel(x, y).a >= 0.12:
				return true
	return false


func _ensure_hit() -> void:
	if sprite == null or sprite.sprite_frames == null:
		return
	var anim := str(sprite.animation)
	var key := "%s|%s|%d|%s|%.3f|%.3f|%.3f" % [
		character_id, anim, sprite.frame, sprite.flip_h, sprite.rotation, sprite.scale.x, sprite.scale.y
	]
	if key == _hit_key and _hit_image != null:
		return
	_hit_key = key
	_hit_image = _frame_image()
	_hit_poly = PackedVector2Array()
	if _hit_image == null:
		_hit_tex_size = display_size
		_hit_poly = PackedVector2Array([
			Vector2.ZERO, Vector2(display_size.x, 0.0), display_size, Vector2(0.0, display_size.y)
		])
		return
	_hit_tex_size = Vector2(_hit_image.get_width(), _hit_image.get_height())
	var outline := _outline_pixels(_hit_image)
	if outline.size() < 3:
		var box := _opaque_bounds(_hit_image)
		outline = PackedVector2Array([
			box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)
		])
	for pt in outline:
		_hit_poly.append(_map_pixel(pt))


func _frame_image() -> Image:
	if sprite == null or sprite.sprite_frames == null:
		return null
	var anim := str(sprite.animation)
	if not sprite.sprite_frames.has_animation(anim):
		return null
	var count := sprite.sprite_frames.get_frame_count(anim)
	if count <= 0:
		return null
	var tex := sprite.sprite_frames.get_frame_texture(anim, clampi(sprite.frame, 0, count - 1))
	if tex == null:
		return null
	var img := tex.get_image()
	if img == null:
		return null
	img = img.duplicate()
	Global.CharacterDB._key_sheet_bg(img)
	return img


func _outline_pixels(img: Image) -> PackedVector2Array:
	var dilated := img.duplicate()
	var w := img.get_width()
	var h := img.get_height()
	for y in h:
		for x in w:
			if img.get_pixel(x, y).a >= 0.12:
				continue
			var near := false
			for oy in range(-2, 3):
				for ox in range(-2, 3):
					var nx := x + ox
					var ny := y + oy
					if nx < 0 or ny < 0 or nx >= w or ny >= h:
						continue
					if img.get_pixel(nx, ny).a >= 0.12:
						near = true
						break
				if near:
					break
			if near:
				dilated.set_pixel(x, y, Color(1, 1, 1, 1))
	var bm := BitMap.new()
	bm.create_from_image_alpha(dilated, 0.12)
	var polys: Array = bm.opaque_to_polygons(Rect2i(Vector2i.ZERO, dilated.get_size()), 1.0)
	var best := PackedVector2Array()
	var best_area := 0.0
	var total_area := 0.0
	for item in polys:
		var poly: PackedVector2Array = item
		var area := absf(_poly_area(poly))
		total_area += area
		if area > best_area:
			best_area = area
			best = poly
	if best.size() < 3 or best_area < total_area * 0.82:
		return PackedVector2Array()
	return best


func _poly_area(poly: PackedVector2Array) -> float:
	var area := 0.0
	var n := poly.size()
	if n < 3:
		return 0.0
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		area += a.x * b.y - b.x * a.y
	return area * 0.5


func _opaque_bounds(img: Image) -> Rect2:
	var minx := img.get_width()
	var miny := img.get_height()
	var maxx := 0
	var maxy := 0
	var found := false
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).a < 0.12:
				continue
			found = true
			minx = mini(minx, x)
			miny = mini(miny, y)
			maxx = maxi(maxx, x)
			maxy = maxi(maxy, y)
	if not found:
		return Rect2(Vector2.ZERO, Vector2(img.get_width(), img.get_height()))
	return Rect2(float(minx), float(miny), float(maxx - minx + 1), float(maxy - miny + 1))


func _map_pixel(pix: Vector2) -> Vector2:
	var scale := sprite.scale
	var drawn := _hit_tex_size * scale
	var top_left := sprite.position - drawn * 0.5
	var local := pix
	if sprite.flip_h:
		local.x = _hit_tex_size.x - local.x
	var p := top_left + local * scale
	if absf(sprite.rotation) > 0.001:
		p = sprite.position + (p - sprite.position).rotated(sprite.rotation)
	return p
