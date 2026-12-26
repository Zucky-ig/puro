extends Control
## Açılış: kullanıcı adı + Gir / Ayarlar.

const CHAR_TEX := preload("res://Textures/PC _ Computer - Changed - Characters - Puro.png")

var _name_edit: LineEdit
var _preview: TextureRect
var _status: Label
var _settings: Window


func _ready() -> void:
	theme = ThemeHelper.make()
	mouse_filter = Control.MOUSE_FILTER_STOP
	Global.apply_platform()
	if Global.setup_complete:
		call_deferred("_enter_saved")
		return
	_setup_window()
	_build_ui()
	if Global.is_mobile():
		call_deferred("_fit_mobile")


func _setup_window() -> void:
	var win := get_window()
	if win == null:
		return
	if Global.is_mobile():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		win.transparent = false
		get_viewport().transparent_bg = false
		RenderingServer.set_default_clear_color(ThemeHelper.BG)
	else:
		win.borderless = false
		win.always_on_top = false
		win.transparent = false
		win.unresizable = false
		get_viewport().transparent_bg = false
		win.size = Vector2i(480, 820)
		win.position = Vector2i(220, 80)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_TRANSPARENT, false, win.get_window_id())
		DisplayServer.window_set_mouse_passthrough(PackedVector2Array(), win.get_window_id())


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = ThemeHelper.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var card := PanelContainer.new()
	card.theme_type_variation = "StartCard"
	card.set_anchors_preset(Control.PRESET_FULL_RECT)
	card.offset_left = 18
	card.offset_top = 18
	card.offset_right = -18
	card.offset_bottom = -18
	add_child(card)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	card.add_child(margin)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 8)
	margin.add_child(col)

	var title := Label.new()
	title.text = "PURO"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Color("#ffd98a"))
	col.add_child(title)

	var preview_wrap := CenterContainer.new()
	preview_wrap.custom_minimum_size = Vector2(0, 220 if Global.is_mobile() else 310)
	preview_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(preview_wrap)

	_preview = TextureRect.new()
	_preview.custom_minimum_size = Vector2(180, 246) if Global.is_mobile() else Vector2(222, 302)
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_preview.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
	_preview.texture = Global.CharacterDB.preview(Global.character_id)
	preview_wrap.add_child(_preview)

	var bob := create_tween().set_loops()
	bob.tween_property(_preview, "scale", Vector2(1.03, 0.98), 1.2).set_trans(Tween.TRANS_SINE)
	bob.tween_property(_preview, "scale", Vector2.ONE, 1.2).set_trans(Tween.TRANS_SINE)
	_preview.pivot_offset = _preview.custom_minimum_size * 0.5

	var name_lbl := Label.new()
	name_lbl.text = "Kullanıcı adın"
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(name_lbl)

	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Adını yaz..."
	_name_edit.text = Global.username
	_name_edit.max_length = 16
	_name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_edit.custom_minimum_size = Vector2(240, 40)
	_name_edit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_name_edit.text_submitted.connect(func(_t: String) -> void: _enter())
	col.add_child(_name_edit)

	col.add_child(_btn("Gir", _enter, 48))
	col.add_child(_btn("Ayarlar", _open_settings, 40))

	_status = Label.new()
	_status.text = ""
	_status.visible = false
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_font_size_override("font_size", 12)
	_status.add_theme_color_override("font_color", ThemeHelper.MUTED)
	col.add_child(_status)


func _btn(text: String, cb: Callable, height: int) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(250, height)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(cb)
	return b


func _save_name() -> bool:
	var n := _name_edit.text.strip_edges()
	if n.is_empty():
		_status.text = "Önce bir kullanıcı adı yaz."
		_status.visible = true
		_name_edit.grab_focus()
		return false
	Global.set_username(n)
	return true


func refresh_preview() -> void:
	if _preview:
		_preview.texture = Global.CharacterDB.preview(Global.character_id)


func _enter_saved() -> void:
	get_tree().change_scene_to_file("res://Scanes/char.tscn")


func _enter() -> void:
	if not _save_name():
		return
	Global.complete_setup()
	get_tree().change_scene_to_file("res://Scanes/char.tscn")


func _ensure_settings() -> void:
	if _settings != null:
		return
	_settings = load("res://Scanes/settings_window.tscn").instantiate()
	add_child(_settings)
	if _settings.has_method("setup"):
		_settings.setup(null, null)
	_settings.visible = false


func _open_settings() -> void:
	_save_name()
	_ensure_settings()
	if _settings.has_method("refresh_from_global"):
		_settings.refresh_from_global()
	_popup_settings(false)


func _fit_mobile() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _popup_settings(link_first: bool) -> void:
	_ensure_settings()
	if _settings == null:
		return
	if Global.is_mobile():
		_settings.size = Vector2i(get_viewport().get_visible_rect().size)
		_settings.position = Vector2i.ZERO
	else:
		_settings.size = Vector2i(400, 680)
		_settings.position = get_window().position + Vector2i(40, 20)
	if link_first and _settings.has_method("focus_link"):
		_settings.focus_link()
	_settings.visible = true
	_settings.show()
