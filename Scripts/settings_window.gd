extends Window
## Sade ayarlar: profil, boyut, ses, kısa oda kodu ve oda tablosu.

var mover: Node
var pet: Node

var _name_edit: LineEdit
var _avatar: TextureRect
var _scale_slider: HSlider
var _scale_value: Label
var _sound_check: CheckButton
var _listen_btn: Button
var _provider_btn: OptionButton
var _api_edit: LineEdit
var _model_btn: OptionButton
var _voice_check: CheckButton
var _auto_check: CheckButton
var _voice_btn: OptionButton
var _status: Label
var _model_http: HTTPRequest
var _code_label: Label
var _join_edit: LineEdit
var _room_box: VBoxContainer
var _file_dialog: FileDialog
var _wipe_armed := false
var _built := false
var _crop_win: Window
var _crop_img: Image
var _crop_view: Control
var _crop_tex: TextureRect
var _crop_zoom := 1.0
var _crop_offset := Vector2.ZERO
var _crop_drag := false
var _crop_last := Vector2.ZERO
var _char_buttons: Dictionary = {}
const CROP_VIEW := 280.0


func _ready() -> void:
	theme = ThemeHelper.make()
	close_requested.connect(_on_close)
	always_on_top = true
	title = "Puro"
	_hide_legacy()
	_ensure_background()
	_build_ui()
	_refresh_profile()
	_refresh_room()

	WebRTCLink.status_changed.connect(_on_status)
	WebRTCLink.code_ready.connect(_on_code_ready)
	WebRTCLink.connected.connect(_refresh_room)
	WebRTCLink.disconnected.connect(_refresh_room)
	WebRTCLink.peers_changed.connect(_refresh_room)


func setup(mover_node: Node, pet_node: Node) -> void:
	mover = mover_node
	pet = pet_node


func refresh_from_global() -> void:
	if not _built:
		return
	_refresh_profile()
	_refresh_room()
	_refresh_characters()
	if _provider_btn:
		_provider_btn.select(1 if Global.ai_provider == "openai" else 0)
	if _api_edit:
		_api_edit.text = Global.ai_api_key
	if _voice_check:
		_voice_check.set_pressed_no_signal(Global.voice_reply)
	if _auto_check:
		_auto_check.set_pressed_no_signal(Global.auto_listen)
	_select_voice(Global.voice_name)
	_refresh_models()
	if _scale_slider:
		_scale_slider.set_value_no_signal(Global.char_scale)
		_scale_value.text = "%.1fx" % Global.char_scale
	_refresh_listen_btn()


func focus_link() -> void:
	visible = true
	show()
	refresh_from_global()
	if _join_edit:
		_join_edit.grab_focus()


func _hide_legacy() -> void:
	var margin := get_node_or_null("Margin")
	if margin:
		margin.visible = false


func _ensure_background() -> void:
	var bg := ColorRect.new()
	bg.color = ThemeHelper.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	move_child(bg, 0)


func _build_ui() -> void:
	if _built:
		return
	_built = true

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	margin.add_child(scroll)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 10)
	scroll.add_child(col)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	col.add_child(header)

	var back := Button.new()
	back.text = "Geri"
	back.custom_minimum_size = Vector2(84, 40)
	back.pressed.connect(_on_close)
	header.add_child(back)

	var title := Label.new()
	title.text = "Ayarlar"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color("#ffd98a"))
	header.add_child(title)

	col.add_child(_profile_card())
	col.add_child(_look_card())
	col.add_child(_voice_card())
	col.add_child(_room_card())
	col.add_child(_data_card())

	_file_dialog = FileDialog.new()
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; Resim"])
	_file_dialog.use_native_dialog = true
	_file_dialog.file_selected.connect(_on_avatar_picked)
	add_child(_file_dialog)


func _card() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return panel


func _card_col(panel: PanelContainer) -> VBoxContainer:
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 12)
	pad.add_theme_constant_override("margin_right", 12)
	pad.add_theme_constant_override("margin_top", 10)
	pad.add_theme_constant_override("margin_bottom", 10)
	panel.add_child(pad)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	pad.add_child(col)
	return col


func _section(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", ThemeHelper.MUTED)
	return label


func _profile_card() -> PanelContainer:
	var panel := _card()
	var col := _card_col(panel)
	col.add_child(_section("PROFİL"))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	col.add_child(row)

	var avatar_wrap := Control.new()
	avatar_wrap.custom_minimum_size = Vector2(64, 64)
	avatar_wrap.clip_contents = true
	row.add_child(avatar_wrap)
	_avatar = TextureRect.new()
	_avatar.set_anchors_preset(Control.PRESET_FULL_RECT)
	_avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	avatar_wrap.add_child(_avatar)
	var initial := Label.new()
	initial.name = "Initial"
	initial.set_anchors_preset(Control.PRESET_FULL_RECT)
	initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	initial.add_theme_font_size_override("font_size", 26)
	initial.add_theme_color_override("font_color", Color("#ffd98a"))
	avatar_wrap.add_child(initial)

	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_theme_constant_override("separation", 6)
	row.add_child(names)

	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "İsmin"
	_name_edit.max_length = 16
	_name_edit.text = Global.username
	_name_edit.text_submitted.connect(_on_name_submitted)
	_name_edit.focus_exited.connect(func() -> void: _on_name_submitted(_name_edit.text))
	names.add_child(_name_edit)

	var pick := Button.new()
	pick.text = "Profil resmi seç"
	pick.pressed.connect(func() -> void: _file_dialog.popup_centered(Vector2i(640, 420)))
	names.add_child(pick)
	return panel


func _look_card() -> PanelContainer:
	var panel := _card()
	var col := _card_col(panel)
	col.add_child(_section("GÖRÜNÜM"))

	var scale_row := HBoxContainer.new()
	scale_row.add_theme_constant_override("separation", 8)
	col.add_child(scale_row)
	var scale_lbl := Label.new()
	scale_lbl.text = "Boyut"
	scale_lbl.custom_minimum_size = Vector2(64, 0)
	scale_row.add_child(scale_lbl)
	_scale_slider = HSlider.new()
	_scale_slider.min_value = Global.MIN_SCALE
	_scale_slider.max_value = Global.MAX_SCALE
	_scale_slider.step = 0.1
	_scale_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scale_slider.value = Global.char_scale
	_scale_slider.value_changed.connect(_on_scale_changed)
	scale_row.add_child(_scale_slider)
	_scale_value = Label.new()
	_scale_value.custom_minimum_size = Vector2(48, 0)
	_scale_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_scale_value.text = "%.1fx" % Global.char_scale
	scale_row.add_child(_scale_value)

	col.add_child(_section("KARAKTER"))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	col.add_child(grid)
	for item in Global.CharacterDB.LIST:
		grid.add_child(_character_button(str(item["id"]), str(item["name"])))

	_sound_check = CheckButton.new()
	_sound_check.text = "Ses"
	_sound_check.button_pressed = Global.sound_enabled
	_sound_check.toggled.connect(_on_sound_toggled)
	col.add_child(_sound_check)

	_listen_btn = Button.new()
	_listen_btn.pressed.connect(_begin_listen_capture)
	col.add_child(_listen_btn)
	_refresh_listen_btn()
	return panel


func _voice_card() -> PanelContainer:
	var panel := _card()
	var col := _card_col(panel)
	col.add_child(_section("KONUŞMA"))

	_provider_btn = OptionButton.new()
	_provider_btn.add_item("Ollama", 0)
	_provider_btn.add_item("OpenAI", 1)
	_provider_btn.selected = 1 if Global.ai_provider == "openai" else 0
	_provider_btn.item_selected.connect(_on_provider_selected)
	col.add_child(_provider_btn)

	_api_edit = LineEdit.new()
	_api_edit.placeholder_text = "API anahtarı"
	_api_edit.secret = true
	_api_edit.text = Global.ai_api_key
	_api_edit.text_submitted.connect(_on_api_submitted)
	_api_edit.focus_exited.connect(func() -> void: _on_api_submitted(_api_edit.text))
	col.add_child(_api_edit)

	_model_btn = OptionButton.new()
	_model_btn.item_selected.connect(_on_model_selected)
	col.add_child(_model_btn)

	var refresh := Button.new()
	refresh.text = "Modelleri yenile"
	refresh.pressed.connect(_refresh_models)
	col.add_child(refresh)

	_voice_check = CheckButton.new()
	_voice_check.text = "Sesli cevap"
	_voice_check.button_pressed = Global.voice_reply
	_voice_check.toggled.connect(_on_voice_reply_toggled)
	col.add_child(_voice_check)

	_auto_check = CheckButton.new()
	_auto_check.text = "Hey Puro ile dinle"
	_auto_check.button_pressed = Global.auto_listen
	_auto_check.toggled.connect(_on_auto_listen_toggled)
	col.add_child(_auto_check)

	_voice_btn = OptionButton.new()
	for voice in ["marin", "cedar", "alloy", "ash", "ballad", "coral", "echo", "fable", "nova", "onyx", "sage", "shimmer", "verse"]:
		_voice_btn.add_item(voice)
	_select_voice(Global.voice_name)
	_voice_btn.item_selected.connect(_on_voice_selected)
	col.add_child(_voice_btn)

	var preview := Button.new()
	preview.text = "Sesi dene"
	preview.pressed.connect(_preview_voice)
	col.add_child(preview)

	_model_http = HTTPRequest.new()
	_model_http.timeout = 20.0
	add_child(_model_http)
	_model_http.request_completed.connect(_on_models_done)
	_refresh_models()
	return panel


func _room_card() -> PanelContainer:
	var panel := _card()
	var col := _card_col(panel)
	col.add_child(_section("ODA"))

	var hint := Label.new()
	hint.text = "Oda aç, kısa kodu gönder. Karşı taraf kodu yazınca bağlanır."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", ThemeHelper.MUTED)
	col.add_child(hint)

	var open_btn := Button.new()
	open_btn.text = "Oda aç"
	open_btn.pressed.connect(_on_open_room)
	col.add_child(open_btn)

	_code_label = Label.new()
	_code_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_code_label.add_theme_font_size_override("font_size", 28)
	_code_label.add_theme_color_override("font_color", Color("#ffd98a"))
	_code_label.text = Global.room_code if not Global.room_code.is_empty() else "------"
	col.add_child(_code_label)

	var copy := Button.new()
	copy.text = "Kodu kopyala"
	copy.pressed.connect(_on_copy_code)
	col.add_child(copy)

	_join_edit = LineEdit.new()
	_join_edit.placeholder_text = "Oda kodunu yaz"
	_join_edit.max_length = 12
	_join_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_join_edit.text_submitted.connect(func(_t: String) -> void: _on_join())
	col.add_child(_join_edit)

	var join_btn := Button.new()
	join_btn.text = "Bağlan"
	join_btn.pressed.connect(_on_join)
	col.add_child(join_btn)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_font_size_override("font_size", 12)
	_status.add_theme_color_override("font_color", ThemeHelper.MUTED)
	_status.text = "Bağlı değil."
	col.add_child(_status)

	col.add_child(_section("ODADAKİLER"))
	_room_box = VBoxContainer.new()
	_room_box.add_theme_constant_override("separation", 6)
	col.add_child(_room_box)

	var leave := Button.new()
	leave.text = "Odadan ayrıl"
	leave.pressed.connect(_on_leave)
	col.add_child(leave)
	return panel


func _data_card() -> PanelContainer:
	var panel := _card()
	var col := _card_col(panel)
	var wipe := Button.new()
	wipe.text = "Veriyi sil"
	wipe.pressed.connect(_on_wipe.bind(wipe))
	col.add_child(wipe)
	return panel


func _refresh_profile() -> void:
	if _name_edit:
		_name_edit.text = Global.username
	if _avatar == null:
		return
	var tex := Global.avatar_texture()
	var initial := _avatar.get_parent().get_node_or_null("Initial") as Label
	if tex:
		_avatar.texture = tex
		if initial:
			initial.visible = false
	else:
		_avatar.texture = _letter_avatar(Global.username)
		if initial:
			initial.visible = true
			initial.text = Global.username.substr(0, 1).to_upper()


var _letter_tex: Texture2D


func _letter_avatar(_text: String) -> Texture2D:
	if _letter_tex != null:
		return _letter_tex
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color("#3a2e24"))
	_letter_tex = ImageTexture.create_from_image(img)
	return _letter_tex


func _refresh_room() -> void:
	if _code_label:
		_code_label.text = Global.room_code if not Global.room_code.is_empty() else "------"
	if _room_box == null:
		return
	for child in _room_box.get_children():
		child.queue_free()
	var peers: Array = WebRTCLink.get_peers()
	var online_ids: Dictionary = {}
	for info in peers:
		if typeof(info) != TYPE_DICTIONARY:
			continue
		online_ids[str(info.get("id", ""))] = true
		_room_box.add_child(_peer_row(info, true))
	for saved in Global.saved_peers:
		if typeof(saved) != TYPE_DICTIONARY:
			continue
		var sid := str(saved.get("id", ""))
		if sid.is_empty() or online_ids.has(sid) or sid == WebRTCLink.local_id:
			continue
		_room_box.add_child(_peer_row({
			"id": sid,
			"name": str(saved.get("name", "Cihaz")),
			"admin": false,
			"self": false,
			"online": false,
		}, false))
	if _room_box.get_child_count() == 0:
		var empty := Label.new()
		empty.text = "Henüz kimse yok."
		_room_box.add_child(empty)


func _peer_row(info: Dictionary, online: bool) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var pic_wrap := Control.new()
	pic_wrap.custom_minimum_size = Vector2(36, 36)
	pic_wrap.clip_contents = true
	row.add_child(pic_wrap)
	var pic := TextureRect.new()
	pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var tex := WebRTCLink.avatar_for(str(info.get("id", "")), bool(info.get("self", false)))
	pic.texture = tex if tex else _letter_avatar(str(info.get("name", "")))
	pic_wrap.add_child(pic)

	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text)
	var name_lbl := Label.new()
	var suffix := " (sen)" if bool(info.get("self", false)) else ""
	name_lbl.text = "%s%s" % [str(info.get("name", "Cihaz")), suffix]
	text.add_child(name_lbl)
	var meta := Label.new()
	var role := "Yönetici" if bool(info.get("admin", false)) else "Üye"
	var state := "Aktif" if online else "Çevrimdışı"
	meta.text = "%s · %s" % [role, state]
	meta.add_theme_font_size_override("font_size", 12)
	meta.add_theme_color_override("font_color", Color("#8fdf8a") if online else ThemeHelper.MUTED)
	text.add_child(meta)

	if Global.is_admin and not bool(info.get("self", false)) and online:
		var kick := Button.new()
		kick.text = "At"
		kick.custom_minimum_size = Vector2(64, 36)
		var peer_id := str(info.get("id", ""))
		kick.pressed.connect(func() -> void: WebRTCLink.kick_peer(peer_id))
		row.add_child(kick)
	return row


func _on_name_submitted(text: String) -> void:
	Global.set_username(text)
	_name_edit.text = Global.username
	_refresh_profile()
	_refresh_room()
	if WebRTCLink.link_connected():
		WebRTCLink.send_hello()


func _on_avatar_picked(path: String) -> void:
	var img := Image.new()
	if img.load(path) != OK:
		_status.text = "Resim okunamadı."
		return
	_open_crop(img)


func _open_crop(img: Image) -> void:
	_crop_img = img
	_crop_zoom = 1.0
	_crop_offset = Vector2.ZERO
	if _crop_win == null:
		_crop_win = Window.new()
		_crop_win.title = "Kare kırp"
		_crop_win.size = Vector2i(320, 420)
		_crop_win.always_on_top = true
		_crop_win.close_requested.connect(_crop_win.hide)
		add_child(_crop_win)
		var bg := ColorRect.new()
		bg.color = ThemeHelper.BG
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		_crop_win.add_child(bg)
		var col := VBoxContainer.new()
		col.set_anchors_preset(Control.PRESET_FULL_RECT)
		col.offset_left = 16
		col.offset_top = 12
		col.offset_right = -16
		col.offset_bottom = -12
		col.add_theme_constant_override("separation", 8)
		_crop_win.add_child(col)
		var hint := Label.new()
		hint.text = "Sürükleyerek yerleştir, yakınlaştır."
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(hint)
		_crop_view = Control.new()
		_crop_view.custom_minimum_size = Vector2(CROP_VIEW, CROP_VIEW)
		_crop_view.clip_contents = true
		_crop_view.gui_input.connect(_on_crop_input)
		col.add_child(_crop_view)
		var frame := ColorRect.new()
		frame.color = Color("#1c1612")
		frame.set_anchors_preset(Control.PRESET_FULL_RECT)
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_crop_view.add_child(frame)
		_crop_tex = TextureRect.new()
		_crop_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_crop_tex.stretch_mode = TextureRect.STRETCH_SCALE
		_crop_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_crop_view.add_child(_crop_tex)
		var zoom := HSlider.new()
		zoom.min_value = 1.0
		zoom.max_value = 3.0
		zoom.step = 0.05
		zoom.value = 1.0
		zoom.value_changed.connect(_on_crop_zoom)
		col.add_child(zoom)
		var save := Button.new()
		save.text = "Kareyi kaydet"
		save.pressed.connect(_save_crop)
		col.add_child(save)
	_crop_tex.texture = ImageTexture.create_from_image(_crop_img)
	_layout_crop()
	_crop_win.popup_centered()


func _on_crop_zoom(value: float) -> void:
	_crop_zoom = value
	_layout_crop()


func _on_crop_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_crop_drag = mb.pressed
			_crop_last = mb.position
	elif event is InputEventMouseMotion and _crop_drag:
		var mm := event as InputEventMouseMotion
		_crop_offset += mm.position - _crop_last
		_crop_last = mm.position
		_layout_crop()


func _crop_scale() -> float:
	if _crop_img == null:
		return 1.0
	var side := float(mini(_crop_img.get_width(), _crop_img.get_height()))
	return (CROP_VIEW / maxf(1.0, side)) * _crop_zoom


func _layout_crop() -> void:
	if _crop_img == null or _crop_tex == null:
		return
	var scale := _crop_scale()
	var drawn := Vector2(_crop_img.get_width(), _crop_img.get_height()) * scale
	var max_off := ((drawn - Vector2(CROP_VIEW, CROP_VIEW)) * 0.5).max(Vector2.ZERO)
	_crop_offset = _crop_offset.clamp(-max_off, max_off)
	_crop_tex.size = drawn
	_crop_tex.position = (Vector2(CROP_VIEW, CROP_VIEW) - drawn) * 0.5 + _crop_offset


func _save_crop() -> void:
	if _crop_img == null:
		return
	var scale := _crop_scale()
	var drawn_pos := _crop_tex.position
	var src := Vector2(-drawn_pos.x, -drawn_pos.y) / scale
	var side := int(round(CROP_VIEW / scale))
	side = clampi(side, 1, mini(_crop_img.get_width(), _crop_img.get_height()))
	var x := clampi(int(round(src.x)), 0, _crop_img.get_width() - side)
	var y := clampi(int(round(src.y)), 0, _crop_img.get_height() - side)
	var cropped := _crop_img.get_region(Rect2i(x, y, side, side))
	if Global.save_avatar_image(cropped):
		_refresh_profile()
		_refresh_room()
		if WebRTCLink.link_connected():
			WebRTCLink.send_hello()
		_status.text = "Profil resmi kaydedildi."
		if _crop_win:
			_crop_win.hide()
	else:
		_status.text = "Resim kaydedilemedi."


func _character_button(id: String, title: String) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(78, 92)
	btn.toggle_mode = true
	btn.button_pressed = Global.character_id == id
	btn.pressed.connect(_on_character_picked.bind(id))
	_char_buttons[id] = btn
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	btn.add_child(col)
	var pic := TextureRect.new()
	pic.custom_minimum_size = Vector2(64, 56)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pic.texture = Global.CharacterDB.preview(id)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(pic)
	var label := Label.new()
	label.text = title
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 11)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(label)
	return btn


func _refresh_characters() -> void:
	for id in _char_buttons.keys():
		var btn: Button = _char_buttons[id]
		if btn:
			btn.set_pressed_no_signal(str(id) == Global.character_id)


func _on_character_picked(id: String) -> void:
	Global.set_character(id)
	if pet and pet.has_method("apply_character"):
		pet.apply_character(id)
	var start := get_tree().current_scene
	if start and start.has_method("refresh_preview"):
		start.refresh_preview()
	if WebRTCLink.link_connected():
		WebRTCLink.send_hello()
	_status.text = "%s seçildi." % Global.CharacterDB.display_name(id)
	refresh_from_global()


func _on_scale_changed(value: float) -> void:
	_scale_value.text = "%.1fx" % value
	Global.char_scale = clampf(value, Global.MIN_SCALE, Global.MAX_SCALE)
	Global.save_settings()
	if pet:
		pet.scale = Vector2(value, value)
	var app := get_tree().get_first_node_in_group("pet_app")
	if app and app.has_method("relayout_pet") and pet:
		app.relayout_pet(pet)
		if app.has_method("relayout_remotes"):
			app.relayout_remotes()
	elif pet and not Global.is_mobile():
		pet.position = Global.pet_origin()


func _on_provider_selected(index: int) -> void:
	Global.ai_provider = "openai" if index == 1 else "ollama"
	Global.save_settings()
	_refresh_models()


func _on_api_submitted(text: String) -> void:
	Global.ai_api_key = text.strip_edges()
	Global.save_settings()
	if Global.ai_provider == "openai":
		_refresh_models()


func _on_model_selected(index: int) -> void:
	if _model_btn == null or index < 0:
		return
	Global.ai_model = _model_btn.get_item_text(index)
	Global.save_settings()


func _on_voice_reply_toggled(on: bool) -> void:
	Global.voice_reply = on
	Global.save_settings()


func _on_auto_listen_toggled(on: bool) -> void:
	Global.auto_listen = on
	Global.save_settings()


func _on_voice_selected(index: int) -> void:
	if _voice_btn == null or index < 0:
		return
	Global.voice_name = _voice_btn.get_item_text(index)
	Global.save_settings()


func _select_voice(voice: String) -> void:
	if _voice_btn == null:
		return
	for i in _voice_btn.item_count:
		if _voice_btn.get_item_text(i) == voice:
			_voice_btn.select(i)
			return
	_voice_btn.select(0)


func _refresh_models() -> void:
	if _model_http == null:
		return
	if _model_http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	if Global.ai_provider == "openai":
		if Global.ai_api_key.is_empty():
			_fill_models(PackedStringArray(["gpt-4o-mini", "gpt-4o", "gpt-4.1-mini"]))
			return
		_model_http.request(
			"https://api.openai.com/v1/models",
			PackedStringArray(["Authorization: Bearer %s" % Global.ai_api_key])
		)
		return
	_model_http.request("http://127.0.0.1:11434/api/tags")


func _on_models_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		if Global.ai_provider == "openai":
			_fill_models(PackedStringArray(["gpt-4o-mini", "gpt-4o", "gpt-4.1-mini"]))
		else:
			_fill_models(PackedStringArray())
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	var names := PackedStringArray()
	if typeof(parsed) == TYPE_DICTIONARY:
		var list_key := "data" if Global.ai_provider == "openai" else "models"
		var items: Variant = parsed.get(list_key, [])
		if typeof(items) == TYPE_ARRAY:
			for item in items:
				if typeof(item) != TYPE_DICTIONARY:
					continue
				var name := str(item.get("id", item.get("name", "")))
				if name.is_empty():
					continue
				if Global.ai_provider == "openai" and not (name.begins_with("gpt-") or name.begins_with("o")):
					continue
				names.append(name)
	names.sort()
	_fill_models(names)


func _fill_models(names: PackedStringArray) -> void:
	if _model_btn == null:
		return
	_model_btn.clear()
	var selected := 0
	for i in names.size():
		_model_btn.add_item(names[i])
		if names[i] == Global.ai_model:
			selected = i
	if names.is_empty():
		_model_btn.add_item("Model yok")
		return
	_model_btn.select(selected)
	if Global.ai_model.is_empty() or not names.has(Global.ai_model):
		Global.ai_model = names[selected]
		Global.save_settings()


func _preview_voice() -> void:
	if VoiceChat and VoiceChat.has_method("speak_text"):
		VoiceChat.speak_text("Merhaba, ben Puro. Sesim böyle.", true)


func _refresh_listen_btn() -> void:
	if _listen_btn == null:
		return
	if Global.capturing_listen_key:
		_listen_btn.text = "Bir tuşa bas"
	else:
		_listen_btn.text = "Dinleme tuşu: %s" % Global.listen_key_name()


func _begin_listen_capture() -> void:
	Global.capturing_listen_key = true
	_refresh_listen_btn()


func _input(event: InputEvent) -> void:
	if not Global.capturing_listen_key or not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode != KEY_ESCAPE:
			Global.set_listen_key(event.keycode)
		Global.capturing_listen_key = false
		_refresh_listen_btn()
		get_viewport().set_input_as_handled()


func _on_sound_toggled(on: bool) -> void:
	Global.sound_enabled = on
	Global.save_settings()
	if pet and pet.has_method("refresh_sound"):
		pet.refresh_sound()


func _on_open_room() -> void:
	_on_name_submitted(_name_edit.text)
	var code := WebRTCLink.open_room()
	if not code.is_empty():
		_code_label.text = code
		DisplayServer.clipboard_set(code)
		_status.text = "Kod kopyalandı: %s" % code


func _on_copy_code() -> void:
	var code := Global.room_code
	if code.is_empty():
		_status.text = "Önce oda aç."
		return
	DisplayServer.clipboard_set(code)
	_status.text = "Kod kopyalandı."


func _on_join() -> void:
	_on_name_submitted(_name_edit.text)
	var err := WebRTCLink.join_room(_join_edit.text)
	if err != OK:
		_status.text = "Kod kabul edilmedi."


func _on_leave() -> void:
	WebRTCLink.close_link()
	_refresh_room()


func _on_wipe(btn: Button) -> void:
	if not _wipe_armed:
		_wipe_armed = true
		btn.text = "Emin misin? Sil"
		_status.text = "Bir kez daha basınca kayıt silinir."
		return
	WebRTCLink.close_link()
	Global.wipe_data()
	get_tree().change_scene_to_file("res://Scanes/start.tscn")


func _on_status(text: String) -> void:
	if _status:
		_status.text = text
	_refresh_room()


func _on_code_ready(code: String) -> void:
	if _code_label and code.length() <= 12:
		_code_label.text = code


func _on_close() -> void:
	Global.capturing_listen_key = false
	if _name_edit and not _name_edit.text.strip_edges().is_empty():
		Global.set_username(_name_edit.text)
	hide()
	var app := get_tree().get_first_node_in_group("pet_app")
	if app:
		var pet_node := app.get_node_or_null("LocalPet")
		if pet_node and pet_node.mover:
			pet_node.mover.release_hold()
