extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var city:=preload("res://tests/camera_test_city.gd").new()
	root.add_child(city)
	var effects:=city.DriveEffects.new()
	city.add_child(effects)
	for model in city.CAR_NAMES:
		var traffic:=city._visual(model,1.5)
		var hero:=city._visual(model+"_hero",1.5)
		if not traffic or not hero:
			quit(1)
			return
		city.vehicle=traffic
		city.add_child(traffic)
		traffic.add_child(hero)
		city._prepare_wheels(hero)
		var size:Vector3=traffic.get_meta("body_size")
		var detailed:Vector3=city._parts(model+"_hero")["bounds"].size
		print(model," ",size," hero=",detailed," wheels=",city.active_wheels.size())
		if size.distance_to(detailed)>0.025 or city.active_wheels.size()!=4 or size.z<3 or size.z>6:
			quit(2)
			return
		effects.attach(traffic,city.active_wheels)
		for step in 160:
			traffic.position.z=step*0.35
			effects.update_car(traffic,true,false,true,2)
		if effects.marks.visible_instance_count!=256 or not effects.lamps[1].visible or not effects.emitters[0].emitting:
			quit(3)
			return
		effects.detach()
		if effects.lamps[0].visible or effects.emitters[1].emitting:
			quit(4)
			return
		traffic.free()
		city.active_wheels.clear()
		city.wheel_base.clear()
		city.wheel_spin.clear()
		city.wheel_radii.clear()
		city.model_cache.clear()
	print("GTARUS_FLEET_OK")
	quit()
