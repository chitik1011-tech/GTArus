extends SceneTree

const TestCity = preload("res://tests/camera_test_city.gd")
var game

func _initialize() -> void:
	call_deferred("_run")

func settle() -> Vector3:
	for i in range(120):
		game._update_camera(1.0 / 60.0)
	return -game.camera.basis.z

func reset_mode(in_car: bool, first_person: bool) -> void:
	game.active = in_car
	game.first_person = first_person
	game.yaw = 0.0
	game.pitch = 0.0
	game.vehicle_heading = 0.0
	game.camera_orbit = 0.0
	game.camera_pitch = 0.0
	game.chase_initialized = false
	game.camera.remove_meta("initialized")
	settle()

func check_mode(label: String, in_car: bool, first_person: bool) -> bool:
	reset_mode(in_car, first_person)
	var baseline := settle()
	game.look_drag(Vector2(24, -24))
	var up_right := settle()
	if not (up_right.y > baseline.y + 0.02 and up_right.x > baseline.x + 0.02):
		push_error(label + ": up/right swipe has incorrect direction")
		return false
	game.look_drag(Vector2(-48, 48))
	var down_left := settle()
	if not (down_left.y < baseline.y - 0.02 and down_left.x < baseline.x - 0.02):
		push_error(label + ": down/left swipe has incorrect direction")
		return false
	print("PASS ", label)
	return true

func _run() -> void:
	game = TestCity.new()
	root.add_child(game)
	game.player = CharacterBody3D.new()
	game.add_child(game.player)
	game.vehicle = Node3D.new()
	game.add_child(game.vehicle)
	game.camera = Camera3D.new()
	game.add_child(game.camera)
	game.camera_shape.radius = 0.25
	var passed := true
	passed = check_mode("walking third person", false, false) and passed
	passed = check_mode("walking first person", false, true) and passed
	passed = check_mode("vehicle chase", true, false) and passed
	passed = check_mode("vehicle first person", true, true) and passed
	game.queue_free()
	if passed:
		print("CAMERA_DIRECTIONS_PASS")
	quit(0 if passed else 1)
