extends Node
@export var konum:Vector2
var max_konum := Vector2(178.4,89.7)
var min_konum := Vector2.ZERO
# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	get_window().position= konum*10
	konum =clamp(konum,min_konum,max_konum)
