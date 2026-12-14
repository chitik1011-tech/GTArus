extends SceneTree
func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var city:=preload("res://tests/camera_test_city.gd").new()
	root.add_child(city)
	city.crashes=city.CrashSystem.new()
	city.add_child(city.crashes)
	city.player=CharacterBody3D.new()
	city.add_child(city.player)
	city.actor=Node3D.new()
	city.player.add_child(city.actor)
	city.player.position=Vector3(0,1,-3)
	city._solid(Vector3(0,-0.5,0),Vector3(100,1,100))
	city._spawn_car("sedan",Vector3(0,0.03,0),0)
	city._spawn_car("sedan",Vector3(8,0.03,0),0)
	var car:=city.parked[0]
	var original:MeshInstance3D=city.parked[1].find_child("Shell",true,false)
	var shell:MeshInstance3D=car.find_child("Shell",true,false)
	assert(shell.mesh==original.mesh)
	var fence:=city._breakable("fence",Vector3(0,0,4),Vector3(8,1.18,0.12),0,city)
	var barrier:=city.crashes
	assert(not barrier.break_prop(fence,1.0,Vector3.BACK))
	await physics_frame
	city.interact()
	city.car_velocity=Vector3.BACK*31
	for k in 8:
		city._drive(1.0/60,Vector2.UP)
		await physics_frame
	print("FENCE z=",car.position.z," debris=",barrier.debris.size()," hit=",car.has_meta("dent_Front"))
	assert(car.position.z>2.0 and not is_instance_valid(fence))
	assert(car.has_meta("shattered") and car.has_meta("dent_Front"))
	assert(shell.mesh!=original.mesh and not car.find_child("Bumper_Front",true,false))
	assert(city.parked[1].find_child("Bumper_Front",true,false))
	assert(barrier.debris.size()==15)
	var before:=shell.mesh
	city.interact()
	assert(not city.active)
	city.player.position=car.position+Vector3(1.8,1,0)
	city.interact()
	assert(city.vehicle==car and shell.mesh==before)
	for kind in ["tree","lamp","glass","glass"]:
		var body:=city._breakable(kind,Vector3(12,0,12),Vector3(0.4,4,0.2),0,city)
		assert(barrier.break_prop(body,16,Vector3.BACK*16))
		assert(body.collision_layer==0)
		if kind=="tree":
			var parts:Array=barrier.debris.back().find_children("*","MeshInstance3D",true,false)
			assert(parts.size()==2 and parts[0].mesh!=parts[1].mesh)
			assert(parts[0].visibility_range_begin==parts[1].visibility_range_end)
			assert(parts[1].visibility_range_end==barrier.TREE_SWITCH)
		await physics_frame
	assert(barrier.debris.size()==barrier.CAP)
	barrier._physics_process(8)
	await process_frame
	assert(barrier.debris.is_empty())
	city.interact()
	city._spawn_car("coupe",Vector3(-10,0.03,0),0)
	city.player.position=Vector3(-10,1,-3)
	city.interact()
	var coupe:=city.vehicle
	var detail:MeshInstance3D=city.hero_visual.find_child("Body",true,false)
	var clean:=detail.mesh
	barrier.impact(coupe,{},Vector3.FORWARD,Vector3.BACK*14)
	assert(clean!=detail.mesh and coupe.has_meta("shattered"))
	var bent:PackedVector3Array=detail.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	city.interact()
	await process_frame
	city.player.position=Vector3(-10,1,-3)
	city.interact()
	var restored:MeshInstance3D=city.hero_visual.find_child("Body",true,false)
	assert(restored.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]==bent)
	assert(restored.get_active_material(9)==barrier.absent)
	print("GTARUS_CRASH_OK deformation glass bumper lamp tree fence cap=",barrier.CAP)
	quit()
