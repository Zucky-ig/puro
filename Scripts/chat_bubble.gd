extends Control
## Puro'nun konuşma balonu. Sohbet de bu balonun içine yazılır.

signal bubble_closed
signal message_submitted(text: String)
signal compose_closed
signal compose_typed(text: String)

const MAX_WIDTH := 168.0
const MIN_WIDTH := 36.0
const COMPOSE_WIDTH := 112.0
const PAD_X := 20.0
const PAD_Y := 16.0
const BASE_DURATION := 3.4

@onready var _panel: PanelContainer = $Panel
@onready var _name_label: Label = $Panel/VBox/Name
@onready var _text_label: Label = $Panel/VBox/Text

var _hide_tween: Tween
var _input: LineEdit
var _composing := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var font := ThemeHelper.ui_font()
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$Panel/VBox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_label.add_theme_font_override("font", font)
	_text_label.add_theme_font_override("font", font)
	_name_label.add_theme_font_size_override("font_size", 11)
	_name_label.add_theme_color_override("font_color", Color("#b06a16"))
	_text_label.add_theme_font_size_override("font_size", 13)
	_text_label.add_theme_color_override("font_color", ThemeHelper.BUBBLE_TEXT)
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_label.custom_minimum_size = Vector2(MIN_WIDTH, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = ThemeHelper.BUBBLE
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	sb.shadow_color = Color(0, 0, 0, 0.28)
	sb.shadow_size = 6
	_panel.add_theme_stylebox_override("panel", sb)
	_input = LineEdit.new()
	_input.name = "ComposeInput"
	_input.placeholder_text = "Yaz..."
	_input.visible = false
	_input.mouse_filter = Control.MOUSE_FILTER_STOP
	_input.max_length = 140
	_input.add_theme_font_override("font", font)
	_input.add_theme_font_size_override("font_size", 13)
	_input.add_theme_color_override("font_color", ThemeHelper.BUBBLE_TEXT)
	_input.add_theme_color_override("font_placeholder_color", Color("#8a7460"))
	var edit := StyleBoxFlat.new()
	edit.bg_color = Color("#fffdf8")
	edit.set_corner_radius_all(8)
	edit.content_margin_left = 6
	edit.content_margin_right = 6
	edit.content_margin_top = 4
	edit.content_margin_bottom = 4
	_input.add_theme_stylebox_override("normal", edit)
	_input.add_theme_stylebox_override("focus", edit)
	_input.text_submitted.connect(_on_submit)
	_input.text_changed.connect(_on_typed)
	_input.gui_input.connect(_on_input_gui)
	$Panel/VBox.add_child(_input)
	set_process_unhandled_input(true)
	fit_to_size()


func is_composing() -> bool:
	return _composing


func begin_compose(speaker: String) -> void:
	if _hide_tween:
		_hide_tween.kill()
		_hide_tween = null
	_composing = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	$Panel/VBox.mouse_filter = Control.MOUSE_FILTER_STOP
	_name_label.text = speaker
	_name_label.visible = not speaker.is_empty()
	_text_label.visible = false
	_input.visible = true
	_input.text = ""
	modulate.a = 1.0
	scale = Vector2.ONE
	visible = true
	_fit_compose()
	_input.grab_focus()
	_input.call_deferred("grab_focus")


func end_compose() -> void:
	if not _composing:
		return
	_composing = false
	_input.visible = false
	_input.release_focus()
	_text_label.visible = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$Panel/VBox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide_now()
	compose_closed.emit()


func _on_submit(text: String) -> void:
	var msg := text.strip_edges()
	if msg.is_empty():
		end_compose()
		return
	_composing = false
	_input.visible = false
	_text_label.visible = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$Panel/VBox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	message_submitted.emit(msg)


func _on_typed(text: String) -> void:
	if _composing and not text.is_empty():
		compose_typed.emit(text)


func _on_input_gui(event: InputEvent) -> void:
	if _composing and event.is_action_pressed("ui_cancel"):
		end_compose()
		_input.accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if not _composing:
		return
	if event.is_action_pressed("ui_cancel"):
		end_compose()
		get_viewport().set_input_as_handled()


func _fit_compose() -> void:
	_apply_fitted_size(_measure_compose_size())
	_input.custom_minimum_size = Vector2(maxf(72.0, size.x - PAD_X), 28.0)
	var pet := get_parent()
	if pet and pet.has_method("_place_chat_bubble"):
		pet._place_chat_bubble()


func fit_to_size() -> void:
	if _panel == null:
		return
	if _composing:
		_apply_fitted_size(_measure_compose_size())
	else:
		_apply_fitted_size(_measure_text_size())


func _apply_fitted_size(fitted: Vector2) -> void:
	size = fitted
	custom_minimum_size = fitted
	pivot_offset = fitted * 0.5
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.offset_left = 0.0
	_panel.offset_top = 0.0
	_panel.offset_right = 0.0
	_panel.offset_bottom = 0.0
	var inner := maxf(MIN_WIDTH, fitted.x - PAD_X)
	_text_label.custom_minimum_size = Vector2(inner, 0)
	_name_label.custom_minimum_size = Vector2(inner, 0)


func show_text(speaker: String, body: String) -> void:
	if _composing:
		_composing = false
		_input.visible = false
		_text_label.visible = true
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		$Panel/VBox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _hide_tween:
		_hide_tween.kill()
		_hide_tween = null
	if body.strip_edges().is_empty():
		hide_now()
		return
	_name_label.text = speaker
	_name_label.visible = not speaker.is_empty()
	_text_label.text = body
	_text_label.visible = true
	visible = true
	fit_to_size()
	var pet := get_parent()
	if pet and pet.has_method("_place_chat_bubble"):
		pet._place_chat_bubble()
	modulate.a = 0.0
	scale = Vector2(0.72, 0.72)
	var dur := BASE_DURATION + minf(10.0, body.length() * 0.055)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(self, "modulate:a", 1.0, 0.12)
	tw.tween_interval(dur)
	tw.tween_property(self, "modulate:a", 0.0, 0.28)
	tw.tween_callback(hide_now)
	_hide_tween = tw


func show_hold(speaker: String, body: String) -> void:
	if _composing:
		_composing = false
		_input.visible = false
		_text_label.visible = true
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		$Panel/VBox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _hide_tween:
		_hide_tween.kill()
		_hide_tween = null
	_name_label.text = speaker
	_name_label.visible = not speaker.is_empty()
	_text_label.text = body
	visible = true
	fit_to_size()
	var pet := get_parent()
	if pet and pet.has_method("_place_chat_bubble"):
		pet._place_chat_bubble()
	modulate.a = 1.0
	scale = Vector2.ONE


func show_typing(speaker: String) -> void:
	if _composing:
		return
	show_text(speaker, "...")


func _measure_text_size() -> Vector2:
	var name_size := _label_size(_name_label, _name_label.text if _name_label.visible else "")
	var body := _text_label.text
	var body_size := _label_size(_text_label, body)
	var wrap_w := MAX_WIDTH
	if body_size.x > wrap_w:
		body_size = _wrapped_size(_text_label, body, wrap_w)
	var content_w := maxf(name_size.x, body_size.x)
	var content_h := name_size.y + body_size.y
	if _name_label.visible and not body.is_empty():
		content_h += 2.0
	return Vector2(
		clampf(content_w + PAD_X, MIN_WIDTH + PAD_X, MAX_WIDTH + PAD_X),
		maxf(28.0, content_h + PAD_Y)
	)


func _measure_compose_size() -> Vector2:
	var name_size := _label_size(_name_label, _name_label.text if _name_label.visible else "")
	var width := maxf(COMPOSE_WIDTH, name_size.x + PAD_X)
	var height := name_size.y + 36.0 + PAD_Y
	return Vector2(width, height)


func _label_size(label: Label, text: String) -> Vector2:
	if text.is_empty():
		return Vector2.ZERO
	var font := label.get_theme_font("font")
	var font_size := label.get_theme_font_size("font_size")
	if font == null:
		return Vector2(float(text.length()) * 7.0, float(font_size + 4))
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)


func _wrapped_size(label: Label, text: String, width: float) -> Vector2:
	var font := label.get_theme_font("font")
	var font_size := label.get_theme_font_size("font_size")
	if font == null:
		var per_line := maxi(8, int(width / 7.0))
		var lines := int(ceil(float(text.length()) / float(per_line)))
		return Vector2(width, float(maxi(1, lines) * (font_size + 4)))
	var measured := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, font_size)
	if measured.y < 1.0:
		return Vector2(width, float(font_size + 4))
	return Vector2(minf(width, maxf(measured.x, 1.0)), measured.y)


func hide_now() -> void:
	if _hide_tween:
		_hide_tween.kill()
		_hide_tween = null
	modulate.a = 0.0
	visible = false
	if not is_remote_bubble():
		Global.clear_bubble_extent()
	bubble_closed.emit()


func is_remote_bubble() -> bool:
	var pet := get_parent()
	return pet != null and bool(pet.get("is_remote"))


func keep_open(seconds: float) -> void:
	if _hide_tween:
		_hide_tween.kill()
		_hide_tween = null
	var tw := create_tween()
	tw.tween_interval(maxf(1.2, seconds))
	tw.tween_property(self, "modulate:a", 0.0, 0.28)
	tw.tween_callback(hide_now)
	_hide_tween = tw
