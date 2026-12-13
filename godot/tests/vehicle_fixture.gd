extends "res://city.gd"

func _ready() -> void:
	body_shape = BoxShape3D.new()
	player = CharacterBody3D.new()
	add_child(player)
	vehicle = Node3D.new()
	add_child(vehicle)
	var own_body := StaticBody3D.new()
	var own_collider := CollisionShape3D.new()
	var own_shape := BoxShape3D.new()
	own_shape.size = Vector3(1.72, 1.34, 4.35)
	own_collider.shape = own_shape
	own_collider.position.y = 0.67
	own_body.add_child(own_collider)
	vehicle.add_child(own_body)
	parked_colliders[vehicle] = own_body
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
