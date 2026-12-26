extends Node
## Puro hareketi: gezinme, fare takibi, sürükleme ve mobil konum.

enum Mode { FOLLOW_MOUSE = 0, RANDOM_WANDER = 1 }

const NO_AXIS := -1

@export var speed: float = 80.0
@export var wander_interval: float = 10.0
@export var mode: int = Mode.RANDOM_WANDER

var window_pos: Vector2 = Vector2(140, 220)
var dragging := false
var remote_driven := false

var _holding := false
var _leg: int = NO_AXIS
var _wander_target: Vector2 = Vector2.ZERO
var _wander_countdown: float = 0.0
var _host: Node2D
var _sprite: AnimatedSprite2D
var _remote_target: Vector2 = Vector2.ZERO
var _has_remote_target := false


func _ready() -> void:
	_host = get_parent() as Node2D
	if _host:
		_sprite = _host.get_node_or_null("Sprite") as AnimatedSprite2D
		if _host.name == "RemotePet" or bool(_host.get("is_remote")):
			remote_driven = true
	speed = Global.FIXED_SPEED
	wander_interval = Global.FIXED_INTERVAL
	mode = Mode.RANDOM_WANDER
	if _owns_window():
		if Global.is_mobile():
			window_pos = Global.mobile_home()
			_holding = false
			_apply_pos()
		else:
			var win := get_window()
			if win:
				window_pos = Vector2(win.position)
	_face_user()


func _process(delta: float) -> void:
	if remote_driven or _is_remote_host():
		if _has_remote_target:
			if window_pos.distance_to(_remote_target) <= 0.4:
				window_pos = _remote_target
			else:
				window_pos = window_pos.lerp(_remote_target, minf(1.0, delta * 10.0))
			_apply_pos()
		return
	if dragging or not _owns_window():
		return
	if _holding:
		_face_user()
		return
	if Global.is_mobile():
		_tick_mobile(delta)
		return
	if mode == Mode.FOLLOW_MOUSE:
		_follow_mouse(delta)
	else:
		_tick_wander(delta)
	_update_animation()
	_apply_pos()


func hold_facing_user() -> void:
	_holding = true
	_face_user()


func resume_wander() -> void:
	_holding = false
	_leg = NO_AXIS
	_wander_countdown = 0.4


func release_hold() -> void:
	_holding = false
	_leg = NO_AXIS


func set_external(pos: Vector2) -> void:
	if remote_driven or _is_remote_host():
		_remote_target = pos
		if not _has_remote_target:
			window_pos = pos
		_has_remote_target = true
		_apply_pos()
		return
	window_pos = pos
	if not Global.is_mobile():
		_clamp_desktop()
	_apply_pos()


func get_center() -> Vector2:
	return window_pos + Vector2(Global.pet_window_size()) * 0.5


func _tick_mobile(delta: float) -> void:
	if mode == Mode.FOLLOW_MOUSE:
		var mouse := get_viewport().get_mouse_position()
		var desired := mouse - Vector2(Global.pet_window_size()) * 0.5
		window_pos = window_pos.lerp(desired, minf(1.0, delta * 4.0))
	else:
		_tick_wander(delta)
	_clamp_mobile()
	_update_animation()
	_apply_pos()


func _follow_mouse(delta: float) -> void:
	var win := get_window()
	if win == null:
		return
	var mouse := Vector2(win.position) + get_viewport().get_mouse_position()
	var desired := mouse - Vector2(Global.pet_window_size()) * 0.5
	window_pos = window_pos.lerp(desired, minf(1.0, delta * 3.5))
	_clamp_desktop()


func _tick_wander(delta: float) -> void:
	_wander_countdown -= delta
	if _leg == NO_AXIS or window_pos.distance_to(_wander_target) < 4.0:
		if _wander_countdown > 0.0 and _leg != NO_AXIS:
			_face_user()
			return
		_pick_wander_target()
	var step := (_wander_target - window_pos)
	if step.length() > 0.1:
		window_pos += step.normalized() * speed * delta
	if Global.is_mobile():
		_clamp_mobile()
	else:
		_clamp_desktop()


func _pick_wander_target() -> void:
	_wander_countdown = wander_interval
	var bounds := _bounds()
	if _leg == NO_AXIS:
		_leg = Vector2.AXIS_X if randf() > 0.5 else Vector2.AXIS_Y
	else:
		_leg = Vector2.AXIS_Y if _leg == Vector2.AXIS_X else Vector2.AXIS_X
	_wander_target = window_pos
	if _leg == Vector2.AXIS_X:
		_wander_target.x = randf_range(bounds.position.x, bounds.end.x)
	else:
		_wander_target.y = randf_range(bounds.position.y, bounds.end.y)


func _update_animation() -> void:
	if _sprite == null:
		return
	var delta_pos := _wander_target - window_pos if not dragging else Vector2.ZERO
	if mode == Mode.FOLLOW_MOUSE:
		delta_pos = Vector2.ZERO
	if _holding or delta_pos.length() < 6.0:
		_face_user()
		return
	if absf(delta_pos.x) > absf(delta_pos.y):
		_play("walk_right" if delta_pos.x > 0.0 else "walk_left")
	else:
		_play("walk_down" if delta_pos.y > 0.0 else "walk_up")
	if not dragging:
		_sprite.rotation = 0.0


func _face_user() -> void:
	_play("idle")
	if _sprite and not dragging:
		_sprite.rotation = lerpf(_sprite.rotation, 0.0, 0.2)


func play_anim(anim_name: String) -> void:
	_play(anim_name)


func _play(anim_name: String) -> void:
	if _sprite == null or _sprite.sprite_frames == null:
		return
	if not _sprite.sprite_frames.has_animation(anim_name):
		return
	if _sprite.animation != anim_name:
		_sprite.animation = anim_name
	if not _sprite.is_playing():
		_sprite.play()


func _bounds() -> Rect2:
	if Global.is_mobile():
		var vp := get_viewport().get_visible_rect().size
		var pet := Global.pet_pixel_size()
		var top := 64.0 + Global.PAD_TOP * Global.char_scale
		var bottom := 36.0
		var side := maxf(pet.x, Global.BUBBLE_MIN_W * Global.char_scale)
		var max_pos := Vector2(vp.x - side - 8.0, vp.y - pet.y - bottom)
		return Rect2(Vector2(8, top), (max_pos - Vector2(8, top)).max(Vector2(8, 8)))
	var mon := Global.monitor_rect()
	var origin := _pet_origin()
	var body := _pet_body()
	var min_pos := mon.position - origin
	var max_pos := mon.end - origin - body
	if max_pos.x < min_pos.x:
		max_pos.x = min_pos.x
	if max_pos.y < min_pos.y:
		max_pos.y = min_pos.y
	return Rect2(min_pos, max_pos - min_pos)


func _pet_origin() -> Vector2:
	if _host:
		return _host.position
	return Global.pet_origin()


func _pet_body() -> Vector2:
	if _host and _host.get("display_size") != null:
		return _host.display_size * _host.scale
	return Global.pet_pixel_size()


func _clamp_desktop() -> void:
	var b := _bounds()
	window_pos = window_pos.clamp(b.position, b.end)


func _clamp_mobile() -> void:
	var b := _bounds()
	window_pos = window_pos.clamp(b.position, b.end)


func _is_remote_host() -> bool:
	if _host == null:
		return false
	return remote_driven or _host.name == "RemotePet" or bool(_host.get("is_remote"))


func _owns_window() -> bool:
	return _host != null and not _is_remote_host()


func _apply_pos() -> void:
	if _host == null:
		return
	if _is_remote_host() or remote_driven:
		if Global.is_mobile():
			_host.position = window_pos
			return
		var remote_win := _host.get_window()
		if remote_win and remote_win != get_tree().root:
			var remote_pos := Vector2i(window_pos.round())
			if remote_win.position != remote_pos:
				remote_win.position = remote_pos
		return
	if Global.is_mobile():
		if _host.position != window_pos:
			_host.position = window_pos
	else:
		var win := get_window()
		if win:
			_clamp_desktop()
			var next_pos := Vector2i(window_pos.round())
			if win.position != next_pos:
				win.position = next_pos
