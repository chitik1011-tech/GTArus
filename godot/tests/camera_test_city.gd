extends "res://city.gd"

# Keep the real camera code while avoiding world generation in this focused test.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
