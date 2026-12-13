extends "res://city.gd"

func _ready() -> void:
	body_shape = BoxShape3D.new()
	player = CharacterBody3D.new()
	add_child(player)
	vehicle = Node3D.new()
	add_child(vehicle)
	vehicle_heading = 0.0
	vehicle_speed = 0.0
	car_velocity = Vector3.ZERO
	var wall := StaticBody3D.new()
	wall.position = Vector3(0, 1, 25)
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(10, 2, 1)
	collider.shape = box
	wall.add_child(collider)
	add_child(wall)

func _physics_process(_delta: float) -> void:
	pass
