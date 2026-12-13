extends SceneTree

func _initialize() -> void:
	call_deferred("run_checks")

func run_checks() -> void:
	var game = load("res://tests/vehicle_fixture.gd").new()
	root.add_child(game)
	for i in 3:
		await physics_frame
	var query: PhysicsShapeQueryParameters3D = game._vehicle_query(game.vehicle, game.vehicle.position, 0.0, Vector3.ZERO)
	if not query.exclude.has(game.parked_colliders[game.vehicle].get_rid()):
		push_error("Vehicle collision query does not exclude its own collider")
		quit(1)
		return
	# A nearby vehicle or wall must not invalidate acceleration already observed.
	game.vehicle.position.z = 18.0
	var start: Vector3 = game.vehicle.position
	var moved := false
	for i in 100:
		game._drive(1.0 / 60.0, Vector2(0, -1))
		await physics_frame
		if game.vehicle.position.distance_to(start) > 1.0 and absf(game.vehicle_speed) > 1.0:
			moved = true
			break
	if not moved:
		push_error("Vehicle did not accelerate before reaching the nearby obstacle")
		quit(1)
		return
	print("CHECK short acceleration distance=",game.vehicle.position.distance_to(start)," speed=",game.vehicle_speed)
	game.vehicle.position = Vector3.ZERO
	game.vehicle_speed = 0.0
	game.car_velocity = Vector3.ZERO
	for i in 3:
		await physics_frame
	for i in 100:
		game._drive(1.0 / 60.0, Vector2(0, -1))
		await physics_frame
	print("CHECK acceleration speed=", game.vehicle_speed, " position=", game.vehicle.position)
	if game.vehicle_speed <= 5.0:
		push_error("Vehicle failed to accelerate on an empty test course")
		quit(1)
		return
	var prior: float = game.vehicle_speed
	for i in 30:
		game._drive(1.0 / 60.0, Vector2(0, 1))
		await physics_frame
	print("CHECK braking speed=", game.vehicle_speed)
	if game.vehicle_speed >= prior:
		push_error("Opposite input failed to brake the vehicle")
		quit(1)
		return
	for i in 400:
		game._drive(1.0 / 60.0, Vector2(0, -1))
		await physics_frame
	print("CHECK collision speed=", game.vehicle_speed, " position=", game.vehicle.position)
	if game.vehicle.position.z < 21.5 or game.vehicle.position.z >= 22.4 or absf(game.vehicle_speed) > 0.2:
		push_error("Vehicle did not stop at the wall as expected")
		quit(1)
		return
	var dry:=slide(game,false,false)
	var rain:=slide(game,true,false)
	var drift:=slide(game,false,true)
	var slow:=course(game,30)
	var fast:=course(game,120)
	print("CHECK lateral dry=",dry," wet=",rain," handbrake=",drift," course30=",slow," course120=",fast)
	if not (rain>dry and drift>dry and slow.distance_to(fast)<0.35 and slow.y>8 and slow.z>5):
		push_error("Grip, coasting or time step regression")
		quit(1)
		return
	print("VEHICLE_FIXTURE_OK")
	quit()

func reset_car(game) -> void:
	game.vehicle.position=Vector3.ZERO
	game.vehicle_heading=0.0
	game.vehicle_speed=0.0
	game.steering=0.0
	game.car_velocity=Vector3.ZERO
	game.chase_distance=5.2
	game.wet=false
	game.handbrake=false

func slide(game, wet:bool, brake:bool) -> float:
	reset_car(game)
	game.wet=wet
	game.handbrake=brake
	game.vehicle_speed=14.0
	game.car_velocity=Vector3(0,0,14)
	for i in 24:
		game._drive(1.0/60,Vector2(1,0))
	return absf(game.car_velocity.dot(game.vehicle.basis.x))

func course(game, hz:int) -> Vector3:
	reset_car(game)
	for i in 2*hz:
		game._drive(1.0/hz,Vector2.UP)
	for i in hz/2:
		game._drive(1.0/hz,Vector2.ZERO)
	return Vector3(game.vehicle.position.z,game.vehicle_speed,game.chase_distance)
