extends AnimatedSprite2D

func _enter_tree() -> void:
	visible = false

func _ready() -> void:
	if not animation_finished.is_connected(_on_animation_finished):
		animation_finished.connect(_on_animation_finished)
	stop()
	visible = false

func play_pat() -> void:
	visible = true
	frame = 0
	frame_progress = 0.0
	play(&"pat")

func _on_animation_finished() -> void:
	stop()
	visible = false
