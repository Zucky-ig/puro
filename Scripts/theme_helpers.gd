class_name ThemeHelper
## Uygulama genelinde ortak görsel tema.

const BG := Color("#1c1612")
const PANEL := Color("#2a211b")
const PANEL2 := Color("#3a2e24")
const ACCENT := Color("#f0a43a")
const ACCENT_HOVER := Color("#ffbe66")
const ACCENT_PRESS := Color("#d98c22")
const TEXT := Color("#f6ecdf")
const MUTED := Color("#b09a86")
const BUBBLE := Color("#fff7ec")
const BUBBLE_TEXT := Color("#2a211b")


static var _font: Font
static var _theme: Theme


static func ui_font() -> Font:
	if _font != null:
		return _font
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Segoe UI", "Tahoma", "Noto Sans", "Arial"])
	_font = font
	return _font


static func make() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	var font := ui_font()
	t.default_font = font
	t.default_font_size = 15
	for type_name in ["Label", "Button", "LinkButton", "LineEdit", "TextEdit", "OptionButton", "CheckButton", "PopupMenu"]:
		t.set_font("font", type_name, font)
	_apply_button(t, "Button", ACCENT, ACCENT_HOVER, ACCENT_PRESS, BG)
	_apply_button(t, "LinkButton", ACCENT, ACCENT_HOVER, ACCENT_PRESS, BG)
	_apply_panel(t, "Panel", PANEL)
	_apply_panel(t, "PanelContainer", PANEL)
	_apply_panel(t, "ChatBubble", BUBBLE)
	t.set_stylebox("panel", "StartCard", _rounded(Color("#241c16"), 18, 18))

	_label_style(t, "Label", TEXT)
	t.set_font_size("font_size", "Label", 14)

	t.set_stylebox("normal", "LineEdit", _rounded(Color("#16110e"), 10, 10))
	t.set_stylebox("focus", "LineEdit", _rounded(Color("#3a2e24"), 10, 10))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", MUTED)
	t.set_font_size("font_size", "LineEdit", 15)

	t.set_stylebox("normal", "TextEdit", _rounded(Color("#16110e"), 10, 8))
	t.set_stylebox("focus", "TextEdit", _rounded(Color("#3a2e24"), 10, 8))
	t.set_color("font_color", "TextEdit", TEXT)
	t.set_color("font_placeholder_color", "TextEdit", MUTED)
	t.set_font_size("font_size", "TextEdit", 13)

	t.set_stylebox("slider", "HSlider", _rounded(Color("#16110e"), 6, 4))
	t.set_stylebox("grabber_area", "HSlider", _rounded(ACCENT, 6, 4))
	t.set_stylebox("grabber_area_highlight", "HSlider", _rounded(ACCENT_HOVER, 6, 4))

	t.set_stylebox("normal", "OptionButton", _rounded(PANEL2, 10, 8))
	t.set_stylebox("hover", "OptionButton", _rounded(Color("#4a3b2e"), 10, 8))
	t.set_stylebox("pressed", "OptionButton", _rounded(Color("#3a2e24"), 10, 8))
	t.set_color("font_color", "OptionButton", TEXT)
	t.set_font_size("font_size", "OptionButton", 14)

	t.set_color("font_color", "CheckButton", TEXT)
	t.set_font_size("font_size", "CheckButton", 14)

	t.set_stylebox("panel", "PopupMenu", _rounded(PANEL, 10, 8))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", BG)
	t.set_stylebox("hover", "PopupMenu", _rounded(ACCENT, 8, 6))
	_theme = t
	return t


static func apply_to(control: Control) -> void:
	control.theme = make()


static func _apply_button(t: Theme, name: String, base: Color, hover: Color, pressed: Color, font: Color) -> void:
	t.set_stylebox("normal", name, _rounded(base, 12, 10))
	t.set_stylebox("hover", name, _rounded(hover, 12, 10))
	t.set_stylebox("pressed", name, _rounded(pressed, 12, 10))
	t.set_stylebox("disabled", name, _rounded(Color("#5a4a3c"), 12, 10))
	t.set_stylebox("focus", name, StyleBoxEmpty.new())
	t.set_color("font_color", name, font)
	t.set_color("font_hover_color", name, font)
	t.set_color("font_pressed_color", name, BG)
	t.set_color("font_focus_color", name, font)
	t.set_color("font_disabled_color", name, Color("#d8c8b6"))
	t.set_font_size("font_size", name, 16)


static func _apply_panel(t: Theme, name: String, color: Color) -> void:
	t.set_stylebox("panel", name, _rounded(color, 14, 10))


static func _label_style(t: Theme, name: String, color: Color) -> void:
	t.set_color("font_color", name, color)


static func _rounded(color: Color, radius: int, margin: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = float(margin)
	sb.content_margin_right = float(margin)
	sb.content_margin_top = float(margin) * 0.7
	sb.content_margin_bottom = float(margin) * 0.7
	return sb
