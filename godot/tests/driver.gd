extends SceneTree
## Exercise the imported skeleton and articulated starter with a clear floor.
var game
var driver
var car:Node3D
var capture_dir:=OS.get_environment("GTARUS_DRIVER_CAPTURE")

func _initialize() -> void:
	call_deferred("run")

func block(pos:Vector3,size:Vector3) -> StaticBody3D:
	var body:=StaticBody3D.new()
	game.add_child(body)
	body.position=pos
	var shape:=BoxShape3D.new()
	shape.size=size
	var col:=CollisionShape3D.new()
	col.shape=shape
	body.add_child(col)
	var mesh:=MeshInstance3D.new()
	mesh.mesh=BoxMesh.new()
	mesh.mesh.size=size
	body.add_child(mesh)
	return body

func capture(label:String) -> void:
	if capture_dir.is_empty():
		return
	game._update_camera(0.05)
	for i in 2:
		await physics_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(capture_dir+"/"+label+".png")

func run() -> void:
	game=preload("res://tests/camera_test_city.gd").new()
	root.add_child(game)
	game._setup_environment()
	block(Vector3(0,-0.5,0),Vector3(50,1,50))
	game.spawn=Vector3(0,0.9,-3.7)
	game._create_player()
	game.hud=preload("res://hud.gd").new()
	game.hud.game=game
	game.hud.size=Vector2(960,540)
	game.add_child(game.hud)
	game.stunts=preload("res://stunt_ride.gd").new()
	game.add_child(game.stunts)
	game.stunts.setup(game)
	game.encounters=preload("res://street_encounters.gd").new()
	game.add_child(game.encounters)
	game.encounters.setup(game)
	game.encounters.set_physics_process(false)
	game.life=preload("res://street_life.gd").new()
	game.add_child(game.life)
	game.life.setup(game)
	game.life.save_path="user://driver-test.cfg"
	driver=preload("res://driver.gd").new()
	game.driver=driver
	game.add_child(driver)
	driver.setup(game)
	car=preload("res://garage/executive-sedan.glb").instantiate()
	game.add_child(car)
	car.set_meta("body_size",Vector3(2.165,1.498,5.009))
	var own:=block(Vector3(0,0.74,0),Vector3(2.165,1.48,5.009))
	own.get_child(1).hide()
	game.parked_colliders[car]=own
	await physics_frame
	for i in 8:
		driver.walk(1.0/60,Vector3.ZERO)
	assert(game.player.is_on_floor())
	assert(driver.prepare(car,true) and driver.route.size()==2)
	game.active=true
	game.vehicle=car
	driver.transition(car,true)
	assert(driver.busy() and not game.stunts.mount(true))
	for i in 140:
		driver.advance(1.0/60)
		if driver.state==driver.State.ENTER:
			break
	assert(driver.state==driver.State.ENTER and driver.door)
	await capture("approach")
	driver.advance(0.46)
	assert(driver.door.rotation.y< -0.95)
	var rig:Skeleton3D=driver.rig
	var arm:=rig.find_bone("upperarm_l")
	var thigh:=rig.find_bone("thigh_l")
	var reach:=rig.get_bone_pose_rotation(arm)
	var leg:=rig.get_bone_pose_rotation(thigh)
	await capture("open")
	driver.advance(0.24)
	await capture("enter")
	driver.advance(0.78)
	assert(not driver.busy() and absf(driver.door.rotation.y)<0.001)
	assert(reach.angle_to(rig.get_bone_pose_rotation(arm))>0.1 and leg.angle_to(rig.get_bone_pose_rotation(thigh))>0.1)
	assert(game.player.visible and not game.actor_anim.active)
	await capture("seated")
	game.car_velocity=Vector3(0,0,10)
	assert(not driver.prepare(car,false))
	game.car_velocity=Vector3.ZERO
	var wall:=block(Vector3(1.73,1,0),Vector3(0.22,2,4))
	var other:=block(Vector3(-1.73,1,0),Vector3(0.22,2,4))
	await physics_frame
	assert(not driver.prepare(car,false))
	other.free()
	await physics_frame
	assert(driver.prepare(car,false) and driver.side<0)
	game.active=false
	game.vehicle=null
	driver.transition(car,false)
	driver.advance(0.71)
	assert(driver.door.rotation.y>0.95)
	await capture("exit")
	driver.advance(0.79)
	assert(not driver.busy() and game.player.collision_mask==1 and game.player.global_position.x< -1.45)
	assert(game.actor_anim.active and game.actor.visible)
	wall.free()
	for i in 20:
		driver.walk(1.0/60,Vector3.LEFT*0.38)
	assert(game.actor_anim.current_animation=="Walk_Relaxed")
	for i in 30:
		driver.walk(1.0/60,Vector3.LEFT)
	assert(game.actor_anim.current_animation=="Run")
	var y:float=game.player.position.y
	var tap:=InputEventScreenTouch.new()
	tap.index=3
	tap.position=driver.button.get_global_rect().get_center()
	tap.pressed=true
	root.push_input(tap,true)
	for i in 21:
		driver.walk(1.0/60,Vector3.ZERO)
	assert(game.player.position.y-y>0.94 and driver.jumping)
	await capture("jump")
	for i in 65:
		driver.walk(1.0/60,Vector3.ZERO)
	assert(game.player.is_on_floor() and not driver.jumping and game.actor_anim.active)
	car.position=game.player.global_position-Vector3(0,0.88,2.72)
	driver.traffic_hit(car,0.7)
	assert(not driver.busy())
	driver.traffic_hit(car,6.4)
	assert(driver.busy() and game.encounters.states[game.actor].p.size()==20)
	for i in 160:
		driver.advance(1.0/60)
		game.encounters._physics_process(1.0/60)
		if i==61:
			assert(game.encounters.states[game.actor].p[0].y<0.6)
			await capture("fall")
	assert(not driver.busy() and game.encounters.states.is_empty() and game.actor_anim.active)
	print("GTARUS_DRIVER_OK entry=left exit=right blocked=both walk run jump ragdoll=20")
	quit()
