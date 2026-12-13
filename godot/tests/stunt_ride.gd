extends SceneTree

var ride

func _initialize() -> void:
	call_deferred("run")

func touch(i:int,down:bool) -> void:
	var e:=InputEventScreenTouch.new()
	e.position=ride.buttons[i].get_global_rect().get_center()
	e.index=3
	e.pressed=down
	root.push_input(e,true)

func tap(i:int) -> void:
	touch(i,true)
	touch(i,false)

func run() -> void:
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	ride=get_first_node_in_group("stunt_ride")
	if not ride:
		ride=preload("res://stunt_ride.gd").new()
		game.add_child(ride)
		ride.setup(game)
	for i in 40:
		await physics_frame
	var original:Transform3D=game.actor.transform
	var start_yaw:float=game.yaw
	tap(0)
	assert(ride.is_riding and not game.is_physics_processing() and not ride.bicycle)
	assert(game.hud.look_id==-1 and not game.actor_anim.active)
	for i in 3:
		if i>0:
			tap(1)
		tap(3)
		assert(ride.airborne==i and not ride.jump())
		for j in 60:
			await physics_frame
			if j==27:
				assert(ride.rig.position.y>0.25)
		assert(ride.airborne==-1 and ride.tricks==i+1)
	assert(ride.score==600 and ride.money==60 and ride.combo==3)
	assert(absf(cos(game.yaw-start_yaw)+1)<0.001)
	tap(0)
	assert(not ride.is_riding and game.is_physics_processing())
	assert(game.actor.transform.is_equal_approx(original) and game.actor_anim.active)
	tap(1)
	assert(ride.bicycle and ride.is_riding)
	var stick:=InputEventScreenTouch.new()
	stick.position=Vector2(100,410)
	stick.pressed=true
	stick.index=1
	root.push_input(stick,true)
	var drag:=InputEventScreenDrag.new()
	drag.position=Vector2(100,350)
	drag.index=1
	root.push_input(drag,true)
	touch(2,true)
	for i in 70:
		await physics_frame
	assert(ride.manual>16 and ride.speed>1 and ride.pedal>0)
	assert(absf(ride.rig.to_local(ride.pedals[0].global_position).y-ride.rig.to_local(ride.pedals[1].global_position).y)>0.001)
	assert(game.hud.joystick_id==1 and game.hud.look_id==-1)
	touch(2,false)
	stick.pressed=false
	root.push_input(stick,true)
	await physics_frame
	assert(ride.score>600)
	tap(0)
	assert(game.is_physics_processing() and not ride.is_riding and game.hud.move==Vector2.ZERO)
	tap(0)
	for kind in [3,4]:
		tap(1)
		tap(3)
		assert(ride.airborne==kind)
		for tick in 60:
			await physics_frame
			if tick==25 and kind==3:
				assert(ride.steering.basis.x.x< -0.8)
	assert(ride.combo==2)
	ride.speed=5
	touch(4,true)
	for i in 45:
		await physics_frame
	assert(ride.manual< -15 and ride.banner.text.contains("Nose manual"))
	game.hud.move=Vector2.DOWN
	for i in 5:
		await physics_frame
	assert(ride.banner.text.contains("Stoppie"))
	touch(4,false)
	game.hud.move=Vector2.ZERO
	for i in 30:
		await physics_frame
	assert(ride.manual==0 and ride.combo==3)
	touch(2,true)
	var lean:=InputEventScreenDrag.new()
	lean.index=3
	lean.position=ride.buttons[2].get_global_rect().get_center()+Vector2.DOWN*65
	root.push_input(lean,true)
	assert(ride.weight==1)
	for i in 110:
		await physics_frame
	assert(not ride.is_riding and game.is_physics_processing() and ride.combo==0)
	print("STUNT_RIDE_PASS score=",ride.score," tricks=",ride.tricks)
	quit()
