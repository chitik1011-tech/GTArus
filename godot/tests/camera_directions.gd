extends SceneTree

const TestCity = preload("res://tests/camera_test_city.gd")
var game

func _initialize() -> void:
	call_deferred("_run")

func settle() -> Vector3:
	for i in range(120):
		game._update_camera(1.0 / 60.0)
	return -game.camera.global_basis.z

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
	var screen_right:Vector3=game.camera.global_basis.x
	game.look_drag(Vector2(24, -24))
	var up_right := settle()
	if not (up_right.y > baseline.y + 0.02 and up_right.dot(screen_right) > 0.02):
		push_error(label + ": up/right swipe has incorrect direction")
		return false
	game.look_drag(Vector2(-48, 48))
	var down_left := settle()
	if not (down_left.y < baseline.y - 0.02 and down_left.dot(screen_right) < -0.02):
		push_error(label + ": down/left swipe has incorrect direction")
		return false
	print("PASS ", label)
	return true

func check_radar() -> bool:
	var hud := preload("res://hud.gd").new()
	hud.game = game
	game.add_child(hud)
	var passed := true
	for driving in [false,true]:
		reset_mode(driving,true)
		for compass: Vector2 in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
			if driving:
				game.vehicle_heading = atan2(compass.x,compass.y)
				game._drive(1.0/60,Vector2.ZERO)
			else:
				game.yaw = atan2(-compass.x,-compass.y)
			var forward := settle()
			if not hud._radar_direction().is_equal_approx(compass) or not Vector2(forward.x,forward.z).is_equal_approx(compass):
				push_error("Radar heading mismatch for %s, driving=%s"%[compass,driving])
				passed = false
	hud.free()
	if passed:
		print("PASS radar walking and driving in four directions")
	return passed

func check_motion() -> bool:
	reset_mode(true,false)
	var arm:=game.camera.get_parent() as SpringArm3D
	for i in 60:
		game._drive(1.0/60,Vector2.UP)
		game._update_camera(1.0/60)
		await physics_frame
	var lag:float=(game.vehicle.position.z+0.55-arm.position.z)/game.vehicle_speed
	var length_at_speed:float=arm.get_hit_length()
	var fov:float=game.camera.fov
	if lag<0.035 or lag>0.09 or length_at_speed<4.65 or length_at_speed>5.25 or fov<67:
		push_error("Lag, extension or FOV out of range: %s" % [Vector3(lag,length_at_speed,fov)])
		return false
	var initial_y:float=-game.camera.global_basis.z.y
	game.look_drag(Vector2(0,-50))
	for i in 8:
		game._drive(1.0/60,Vector2.UP)
		game._update_camera(1.0/60)
		await physics_frame
	var rise:float=-game.camera.global_basis.z.y-initial_y
	game.look_drag(Vector2(0,100))
	for i in 12:
		game._drive(1.0/60,Vector2.UP)
		game._update_camera(1.0/60)
		await physics_frame
	if rise<0.10 or rise>0.16 or -game.camera.global_basis.z.y>=initial_y:
		push_error("Swipe direction or smoothing failed during acceleration")
		return false
	game.look_drag(Vector2(0,-50))
	for i in 24:
		game._drive(1.0/60,Vector2.DOWN)
		game._update_camera(1.0/60)
		await physics_frame
	if arm.get_hit_length()>=length_at_speed or game.camera.fov>=fov:
		push_error("No camera response to braking")
		return false
	game.car_velocity=Vector3(4,0,0)
	settle()
	if arm.global_basis.z.x<0.08:
		push_error("No lateral offset in a slide")
		return false
	game.car_velocity=Vector3.ZERO
	settle()
	var wall:=StaticBody3D.new()
	var collider:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=Vector3(6,5,0.4)
	collider.shape=box
	wall.add_child(collider)
	wall.position=arm.position-Vector3(0,0,2)
	game.add_child(wall)
	for i in 5:
		game._update_camera(1.0/60)
		await physics_frame
	var blocked:=arm.get_hit_length()
	wall.queue_free()
	for i in 45:
		game._update_camera(1.0/60)
		await physics_frame
		if i==3 and arm.get_hit_length()>3.7:
			push_error("Abrupt return after wall")
			return false
	print("CHECK lag=",lag," boom=",length_at_speed," FOV=",fov," blocked=",blocked," recovered=",arm.get_hit_length())
	return blocked>1.0 and blocked<1.8 and arm.get_hit_length()>4.3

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
	passed = check_radar() and passed
	passed = await check_motion() and passed
	game.queue_free()
	if passed:
		print("CAMERA_DIRECTIONS_PASS")
	quit(0 if passed else 1)
