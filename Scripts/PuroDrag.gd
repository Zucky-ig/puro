extends Control
## Karakteri kafasından / köşesinden tutup sürükler, yatay hızda hafif eğer.
## Kısa tıklama bölgeye göre pat / menü / tepki üretir.

signal tapped(region: String)
signal drag_started
signal drag_ended

const DRAG_THRESHOLD := 7.0
const TILT_MAX := 0.16

var pet: Node
var _pressed := false
var _dragging := false
var _press_pos := Vector2.ZERO
var _last_pos := Vector2.ZERO
var _sprite: AnimatedSprite2D
var _mover: Node
var _tilt_tw: Tween
var _grab_offset := Vector2.ZERO
var _last_screen := Vector2.ZERO
var _press_screen := Vector2.ZERO


func _has_point(point: Vector2) -> bool:
	if pet != null and pet.has_method("hit_opaque"):
		return pet.hit_opaque(point)
	return Rect2(Vector2.ZERO, size).has_point(point)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	pet = get_parent()
	if pet:
		_sprite = pet.get_node_or_null("Sprite") as AnimatedSprite2D
		_mover = pet.get_node_or_null("Mover")
	if _sprite:
		_sprite.centered = true
	set_process(false)


func _process(_delta: float) -> void:
	if _pressed and _dragging and not Global.is_mobile():
		_move(get_local_mouse_position())


func _gui_input(event: InputEvent) -> void:
	if pet and bool(pet.get("is_remote")):
		# Uzak Puro'ya tıklamak karşı tarafa pat gönderir.
		if _is_press(event):
			tapped.emit("pat")
			accept_event()
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			tapped.emit("menu")
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_begin(mb.position)
			else:
				_end(mb.position)
			accept_event()
	elif event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_begin(touch.position)
		else:
			_end(touch.position)
		accept_event()
	elif event is InputEventMouseMotion and _pressed:
		_move((event as InputEventMouseMotion).position)
		accept_event()
	elif event is InputEventScreenDrag and _pressed:
		_move((event as InputEventScreenDrag).position)
		accept_event()


func _is_press(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		return mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT
	if event is InputEventScreenTouch:
		return (event as InputEventScreenTouch).pressed
	return false


func _begin(at: Vector2) -> void:
	_pressed = true
	_dragging = false
	set_process(not Global.is_mobile())
	_press_pos = at
	_last_pos = at
	_last_screen = Vector2(DisplayServer.mouse_get_position())
	_press_screen = _last_screen
	if _mover:
		if Global.is_mobile():
			_grab_offset = at
		else:
			_grab_offset = get_viewport().get_mouse_position()
	if _tilt_tw:
		_tilt_tw.kill()
		_tilt_tw = null


func _move(at: Vector2) -> void:
	if not _pressed:
		return
	var delta := at - _last_pos
	_last_pos = at
	var screen := Vector2(DisplayServer.mouse_get_position())
	var screen_delta := screen - _last_screen
	_last_screen = screen
	if not Global.is_mobile():
		delta = screen_delta
	var moved := at.distance_to(_press_pos)
	if not Global.is_mobile():
		moved = screen.distance_to(_press_screen)
	if not _dragging and moved >= DRAG_THRESHOLD:
		_dragging = true
		if _mover:
			_mover.dragging = true
			if _mover.has_method("hold_facing_user"):
				_mover.hold_facing_user()
		drag_started.emit()
	if not _dragging or _mover == null:
		return
	if Global.is_mobile():
		var host := pet as Node2D
		if host:
			var next: Vector2 = host.position + delta
			_mover.set_external(next)
	else:
		var win := get_window()
		if win:
			var mouse := Vector2(DisplayServer.mouse_get_position())
			var next := mouse - _grab_offset
			_mover.set_external(next)
			_mover.window_pos = next
	if _sprite and absf(delta.x) >= 0.4:
		var target := clampf(delta.x * 0.028, -TILT_MAX, TILT_MAX)
		_sprite.rotation = lerpf(_sprite.rotation, target, 0.5)


func _end(at: Vector2) -> void:
	if not _pressed:
		return
	_pressed = false
	set_process(false)
	if _dragging:
		_dragging = false
		if _mover:
			_mover.dragging = false
			if _mover.has_method("release_hold"):
				_mover.release_hold()
		_spring_back()
		drag_ended.emit()
		return
	tapped.emit(_region_for(at))


func _region_for(at: Vector2) -> String:
	var h := size.y
	if h <= 1.0:
		return "pat"
	var ny := at.y / h
	if ny < 0.28:
		return "pat"
	if ny < 0.48:
		return "menu"
	if ny < 0.74:
		return "body"
	return "belly"


func _spring_back() -> void:
	if _sprite == null:
		return
	if _tilt_tw:
		_tilt_tw.kill()
	_tilt_tw = create_tween()
	_tilt_tw.tween_property(_sprite, "rotation", 0.0, 0.35)\
		.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
