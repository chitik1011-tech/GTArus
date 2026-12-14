extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var city:=preload("res://tests/camera_test_city.gd").new()
	root.add_child(city)
	city.player=CharacterBody3D.new()
	city.add_child(city.player)
	city.actor=Node3D.new()
	city.player.add_child(city.actor)
	city.effects=city.DriveEffects.new()
	city.add_child(city.effects)
	for model in ["sedan","coupe"]:
		var car:=city._visual(model,1.5)
		car.set_meta("model_name",model)
		city.add_child(car)
		car.position.x=city.parked.size()*10
		city.parked.append(car)
	var count:=get_node_count()
	var stats:=city.ride
	for i in 50:
		var car:=city.parked[i%2]
		city.player.position=car.position
		city.interact()
		if city.vehicle!=car or stats.frames or city.active_wheels.size()!=4:
			quit(1)
			return
		var hero:WeakRef=weakref(city.hero_visual) if city.hero_visual else null
		if i==0:
			# The articulated sedan reuses its four physical pivots and spin nodes.
			assert(hero==null and car.get_meta("pivots").size()==4)
			count+=8
		var fx:=city.effects
		stats.tick(0)
		for j in (108000 if i==0 else 100):
			stats.tick(stats.total+(10000 if j%100<95 else (40000 if j%100<99 else 60000)))
			car.position.z+=0.25
			fx.update_car(car,true,false,true,2)
		if stats.percentile(95)!=10 or stats.percentile(99)!=40 or stats.slow*20!=stats.frames or stats.stalls*100!=stats.frames or stats.total!=stats.frames*11700:
			quit(2)
			return
		if not fx.emitters[0].emitting or not fx.lamps[1].visible:
			quit(3)
			return
		city.interact()
		await process_frame
		if (hero and hero.get_ref()!=null) or get_node_count()!=count or city.active or city.vehicle or city.active_wheels or fx.previous or fx.axle:
			quit(4)
			return
		for k in 2:
			if fx.emitters[k].visible or fx.emitters[k].emitting or fx.emitters[k].can_process() or fx.lamps[k].visible:
				quit(5)
				return
	print("GTARUS_RIDE_OK cycles=50 nodes=",count)
	quit()
