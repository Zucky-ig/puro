extends AnimatedSprite2D
@export var nekadar=0

const HOLD_SEC := 3.0
var _generation := 0
var _bob: Tween
var _rest_y := 0.0


func remember_rest() -> void:
	_rest_y = position.y

func _enter_tree() -> void:
	visible = false

func _ready() -> void:
	visible = false
	set_process(false)


func _start_bob() -> void:
	if _bob:
		_bob.kill()
	position.y = _rest_y
	_bob = create_tween().set_loops()
	_bob.tween_property(self, "position:y", _rest_y + float(nekadar), 1.0)
	_bob.tween_property(self, "position:y", _rest_y, 1.0)

## Shows one existing emotion frame, keeps it up for HOLD_SEC, then hides.
## Returns true only if this call is still the latest one when the hold ends.
func show_emotion(emotion_name: StringName) -> bool:
	_generation += 1
	var generation := _generation
	if sprite_frames == null or not sprite_frames.has_animation(emotion_name):
		push_warning("emotion bubble missing animation %s" % emotion_name)
		return false
	animation = emotion_name
	frame = 0
	visible = true
	_start_bob()
	await get_tree().create_timer(HOLD_SEC).timeout
	if generation != _generation:
		return false
	visible = false
	if _bob:
		_bob.kill()
		_bob = null
	position.y = _rest_y
	return true
