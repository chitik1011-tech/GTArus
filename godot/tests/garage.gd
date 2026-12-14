extends SceneTree
## Drive the actual garage imports twice through the same interactions as play.
const Dynamics = preload("res://vehicle_dynamics.gd")
var city
var campaign
var model: String
var failed := false

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> bool:
	if not ok:
		failed = true
		push_error(model+" — "+label)
	return ok

func setup() -> void:
	city = preload("res://tests/camera_test_city.gd").new()
	root.add_child(city)
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	floor_shape.shape = BoxShape3D.new()
	floor_shape.shape.size = Vector3(80,1,80)
	floor_shape.position.y = -0.5
	floor_body.add_child(floor_shape)
	city.add_child(floor_body)
	city._create_player()
	city.effects = city.DriveEffects.new()
	city.add_child(city.effects)
	city.hud = city.HUD_SCRIPT.new()
	city.hud.game = city
	city.hud.size = Vector2(960,540)
	city.add_child(city.hud)
	city.stunts = preload("res://stunt_ride.gd").new()
	city.add_child(city.stunts)
	city.stunts.setup(city)
	city.life = preload("res://street_life.gd").new()
	city.life.save_path = "user://garage-test-%d.cfg"%Time.get_ticks_usec()
	city.add_child(city.life)
	city.life.setup(city)
	city.life.money = 200000
	city.driver = preload("res://driver.gd").new()
	city.add_child(city.driver)
	city.driver.setup(city)
	campaign = preload("res://campaign.gd").new()
	city.campaign = campaign
	city.add_child(campaign)
	campaign.setup(city)
	campaign.set_process(false)

func paint_check(car: Node3D, color: Color) -> void:
	var painted := 0
	for part: MeshInstance3D in car.find_children("*","MeshInstance3D",true,false):
		for i in part.mesh.get_surface_count():
			var source := part.mesh.surface_get_material(i) as StandardMaterial3D
			if source and source.resource_name.to_lower().begins_with("paint"):
				var coat := part.get_active_material(i) as StandardMaterial3D
				check(coat!=source and coat.albedo_color.is_equal_approx(color),"Paint must be per car on "+part.name)
				painted += 1
	check(painted>0,"Missing painted bodywork")

func transition(car: Node3D, entering: bool) -> bool:
	var door := car.find_child("Door_L",true,false) as Node3D
	if not check(door!=null and car.find_child("Door_R",true,false)!=null,"Missing door"):
		return false
	var rest := door.basis
	city.interact()
	if not check(city.active==entering and city.driver.busy(),"Interaction failed, entering=%s"%entering):
		return false
	var gap := car.to_local(door.global_position).z-car.to_local(city.driver.stand_point).z
	check(gap>0.65 and gap<1.35,"Approach must line up with the cabin door")
	var opened := false
	for i in 100:
		city.driver.advance(1.0/30)
		if door.basis.x.dot(rest.x)<0.6:
			opened = true
		if not city.driver.busy():
			break
	return check(opened and not city.driver.busy() and door.basis.is_equal_approx(rest),"Door cycle, entering=%s"%entering)

func drive(car: Node3D, stage: int) -> void:
	var d: Dynamics = city.dynamics
	var stock := Dynamics.new(model,[],[])
	check(d.torque>stock.torque and is_equal_approx(d.torque,Dynamics.new(model,[],[],stage).torque),"Tuning lost")
	check(city.steering_wheel!=null and city.player.visible,"Driver and steering wheel")
	check(d.wheelbase>2.0 and d.track>1.1 and d.radius>0.22,"Invalid wheel geometry")
	var start := car.position
	for i in 45:
		city._drive(1.0/60,Vector2(0.22,-1))
		city.driver.follow_car()
	check(car.position.distance_to(start)>0.45 and city.vehicle_speed>1.0,"Cannot drive away")
	var front := 0
	for i in 4:
		if d.tires[i].front:
			front += 1
			check(city.active_wheels[i].rotation.y< -0.01,"Front steering")
		else:
			check(is_zero_approx(city.active_wheels[i].rotation.y),"Rear steering")
		check(not city.wheel_spin[i].basis.is_equal_approx(Basis.IDENTITY),"Wheel stopped")
	check(front==2 and city.effects.axle.size()==2,"Axle layout")
	city.effects.update_car(car,false,false,true,2)
	for lamp: SpotLight3D in city.effects.lamps:
		var local := car.to_local(lamp.global_position)
		check(lamp.visible and local.z>1 and -lamp.global_basis.z.dot(car.global_basis.z)>0.95,"Headlight placement")
	city.effects.update_car(car,false,false,false,2)
	check(not city.effects.lamps[0].visible and not city.effects.lamps[1].visible,"Daylight cutoff")
	for i in 120:
		city._drive(1.0/60,Vector2.DOWN)
		if city.car_velocity.length()<0.5:
			break
	check(city.car_velocity.length()<0.5,"Could not stop")

func run() -> void:
	setup()
	check(campaign.MODELS.size()>=30,"Garage catalog too small")
	for index: int in campaign.MODELS.size():
		model = campaign.MODELS[index]
		# Separate consecutive delivery zones while keeping replacement logic live.
		city.player.position = Vector3(-12 if index%2 else 12,0.9,-4)
		city.yaw = 0.4
		await physics_frame
		campaign.selected = index
		var stage := index%3+1
		campaign._garage_action("buy")
		for i in stage:
			campaign._garage_action("tune")
		campaign._garage_action("paint")
		campaign._garage_action("deploy")
		await physics_frame
		var car: Node3D = city.personal_car
		if not check(car and car.get_meta("model_name")==model,"Delivery failed"):
			continue
		check(city.parked.size()==1 and city.parked_colliders.size()==1,"Previous delivery still active")
		check(not city.model_cache.has(model) and not city.model_cache.has(model+"_parts"),"Delivery retained in city cache")
		var pivots: Array = []
		for visit in 2:
			if not transition(car,true):
				break
			if not check(city.active_wheels.size()==4 and city.wheel_spin.size()==4,"Wheel count"):
				break
			if visit==0:
				pivots = city.active_wheels.duplicate()
			else:
				check(city.active_wheels==pivots,"Remount duplicated wheels")
			paint_check(car,campaign.PAINT[0])
			drive(car,stage)
			if not transition(car,false):
				break
			check(city.player.collision_mask==1 and city.active_wheels.is_empty(),"Dismount cleanup")
			await physics_frame
		if city.active or city.driver.busy():
			break
	DirAccess.remove_absolute(ProjectSettings.globalize_path(city.life.save_path))
	if not failed:
		print("GTARUS_GARAGE_OK models=",campaign.MODELS.size()," visits=2 doors wheels lamps paint tune drive brake")
	quit(1 if failed else 0)
