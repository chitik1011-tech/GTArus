extends SceneTree

const TestCity = preload("res://tests/camera_test_city.gd")

func _initialize() -> void:
	call_deferred("run_checks")

func fail(message: String) -> void:
	push_error(message)
	quit(1)

func run_checks() -> void:
	var game = TestCity.new()
	root.add_child(game)
	var car := Node3D.new()
	game.add_child(car)
	var edge := {"from":Vector2(0,0),"to":Vector2(0,10),"width":7.0}
	var next := {"from":Vector2(0,10),"to":Vector2(10,10),"width":7.0}
	game.traffic_graph[Vector2(0,10)] = [next]
	var data := {"node":car,"edge":edge,"t":0.98,"speed":4.0,"actual_speed":4.0}
	game.moving_cars.append(data)
	game._place_traffic(data)
	var previous := car.position
	var saw_turn := false
	var finished_turn := false
	for i in 120:
		game._advance_traffic(data,1.0/60.0,Vector3(1000,0,1000))
		var step := previous.distance_to(car.position)
		if step > 0.08:
			fail("Vehicle teleported on a road transition: " + str(step))
			return
		previous=car.position
		if data.has("transition"):
			saw_turn=true
		elif saw_turn and data["edge"]["to"] == Vector2(10,10):
			finished_turn=true
			break
	if not saw_turn or not finished_turn:
		fail("Vehicle failed to complete the junction transition")
		return
	print("PASS smooth junction transition")
	# A long test move has clear endpoints but crosses an occupied lane.
	car.position=Vector3(-10,0.03,0)
	car.rotation.y=PI/2
	var blocker := Node3D.new()
	game.add_child(blocker)
	blocker.position=Vector3(0,0.03,0)
	blocker.rotation.y=PI/2
	game.parked.append(blocker)
	if not game._traffic_clear(Vector3(10,0.03,0),PI/2,car,0.0):
		fail("Test setup has a blocked destination")
		return
	if game._traffic_pose_clear(car,Vector3(10,0.03,0),PI/2):
		fail("Swept path passed through an occupied lane")
		return
	print("PASS intermediate obstacle detected")
	game.parked.clear()
	game.moving_cars.clear()
	var crossing := Node3D.new()
	game.add_child(crossing)
	var north := {"node":car,"edge":{"from":Vector2(0,-12),"to":Vector2(0,12),"width":7.0},"t":0.0,"speed":4.0,"actual_speed":0.0}
	var east := {"node":crossing,"edge":{"from":Vector2(-12,0),"to":Vector2(12,0),"width":7.0},"t":0.0,"speed":4.0,"actual_speed":0.0}
	game.moving_cars.append(north)
	game.moving_cars.append(east)
	game._place_traffic(north)
	game._place_traffic(east)
	for i in 300:
		game._advance_traffic(north,1.0/60.0,Vector3(1000,0,1000))
		game._advance_traffic(east,1.0/60.0,Vector3(1000,0,1000))
		if game._obb_overlap(Vector2(car.position.x,car.position.z),car.rotation.y,game._vehicle_half_extents(car),Vector2(crossing.position.x,crossing.position.z),crossing.rotation.y,game._vehicle_half_extents(crossing),0.0):
			fail("Crossing traffic vehicles overlap")
			return
	if float(north["t"]) < 0.6 and float(east["t"]) < 0.6:
		fail("Neither vehicle crossed the junction")
		return
	print("PASS crossing vehicles do not overlap")
	print("TRAFFIC_REGRESSION_OK")
	quit(0)
