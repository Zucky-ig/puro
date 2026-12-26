extends Window
## Ayrı sohbet penceresi. Yazılanlar Puro balonu olarak görünür.

@onready var hint: Label = %Hint
@onready var input: LineEdit = %ChatInput
@onready var send_btn: Button = %SendBtn
@onready var log_label: Label = %MiniLog

var pet: Node
var _last_typing := 0.0
var _lines: PackedStringArray = []


func _ready() -> void:
	theme = ThemeHelper.make()
	close_requested.connect(hide)
	always_on_top = true
	var bg := ColorRect.new()
	bg.color = ThemeHelper.PANEL
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	move_child(bg, 0)
	send_btn.pressed.connect(_send)
	input.text_submitted.connect(func(_t: String) -> void: _send())
	input.text_changed.connect(_on_typed)
	WebRTCLink.chat_received.connect(_on_remote_chat)
	WebRTCLink.connected.connect(_refresh_hint)
	WebRTCLink.disconnected.connect(_refresh_hint)
	_refresh_hint()


func setup(pet_node: Node) -> void:
	pet = pet_node


func focus_input() -> void:
	visible = true
	show()
	input.grab_focus()


func _refresh_hint() -> void:
	if WebRTCLink.link_connected():
		hint.text = "Yazınca Puro konuşur. Karşı taraf balonu görür."
	else:
		hint.text = "Bağlantı yok. Yine de kendi Puro'n konuşur; karşıya gitmez."


func _on_typed(text: String) -> void:
	if pet and pet.has_method("typing_started") and not text.is_empty():
		var now := Time.get_ticks_msec() / 1000.0
		if now - _last_typing >= 0.7:
			_last_typing = now
			pet.typing_started()


func _send() -> void:
	var msg := input.text.strip_edges()
	if msg.is_empty():
		return
	if pet and pet.has_method("speak"):
		pet.speak(msg)
	if WebRTCLink.link_connected():
		WebRTCLink.send_chat_named(msg)
		WebRTCLink.send_typing(false)
	_push_log("%s: %s" % [Global.username, msg])
	input.text = ""
	input.grab_focus()


func _on_remote_chat(from_name: String, text: String, from_id: String = "") -> void:
	var who := from_name if not from_name.is_empty() else "Karşı"
	_push_log("%s: %s" % [who, text])
	var app := get_tree().get_first_node_in_group("pet_app")
	if app and app.has_method("show_remote_speech"):
		app.show_remote_speech(who, text, from_id)


func _push_log(line: String) -> void:
	_lines.append(line)
	while _lines.size() > 4:
		_lines.remove_at(0)
	log_label.text = "\n".join(_lines)
