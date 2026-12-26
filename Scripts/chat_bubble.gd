extends Control
## Puro'nun konuşma balonu. Sohbet de bu balonun içine yazılır.

signal bubble_closed
signal message_submitted(text: String)
signal compose_closed
signal compose_typed(text: String)

const MAX_WIDTH := 128.0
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
	_text_label.custom_minimum_size = Vector2(MAX_WIDTH, 0)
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
	fit_to_size()
	var name_h := _name_label.get_minimum_size().y if _name_label.visible else 0.0
	size.y = maxf(88.0, name_h + 52.0)
	custom_minimum_size = size
	pivot_offset = size * 0.5
	_input.custom_minimum_size = Vector2(maxf(80.0, size.x - 24.0), 28.0)
	var pet := get_parent()
	if pet and pet.has_method("_place_chat_bubble"):
		pet._place_chat_bubble()


func fit_to_size() -> void:
	if _panel == null:
		return
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.offset_left = 0.0
	_panel.offset_top = 0.0
	_panel.offset_right = 0.0
	_panel.offset_bottom = 0.0
	custom_minimum_size = size
	_text_label.custom_minimum_size = Vector2(maxf(80.0, size.x - 24.0), 0)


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
	_fit_height()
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
	_fit_height()
	modulate.a = 1.0
	scale = Vector2.ONE


func show_typing(speaker: String) -> void:
	if _composing:
		return
	show_text(speaker, "...")


func _fit_height() -> void:
	if _text_label.text.length() > 42:
		size.x = 220.0
	fit_to_size()
	var name_h := _name_label.get_minimum_size().y if _name_label.visible else 0.0
	var text_h := _measure_text_height()
	var need := name_h + text_h + 22.0
	size.y = maxf(Global.BUBBLE_H, need)
	custom_minimum_size = size
	pivot_offset = size * 0.5
	var pet := get_parent()
	if pet and pet.has_method("_place_chat_bubble"):
		pet._place_chat_bubble()


func _measure_text_height() -> float:
	var font := _text_label.get_theme_font("font")
	var font_size := _text_label.get_theme_font_size("font_size")
	var width := maxf(80.0, size.x - 24.0)
	if font != null:
		var measured := font.get_multiline_string_size(_text_label.text, HORIZONTAL_ALIGNMENT_LEFT, width, font_size).y
		if measured > 1.0:
			return measured
	var per_line := maxi(8, int(width / 7.0))
	var lines := int(ceil(float(_text_label.text.length()) / float(per_line)))
	return float(maxi(1, lines) * (font_size + 4))


func hide_now() -> void:
	if _hide_tween:
		_hide_tween.kill()
		_hide_tween = null
	modulate.a = 0.0
	visible = false
	size.y = Global.BUBBLE_H
	custom_minimum_size.y = Global.BUBBLE_H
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
