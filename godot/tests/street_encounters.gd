extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func tap() -> void:
	for pressed in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.index=3
		event.position=Vector2(40,205)
		event.pressed=pressed
		root.push_input(event,true)

func run() -> void:
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	await physics_frame
	game.set_physics_process(false)
	game.set_process(false)
	var encounters=game.get("encounters")
	if encounters==null:
		encounters=preload("res://street_encounters.gd").new()
		game.add_child(encounters)
		encounters.setup(game)
	encounters.set_physics_process(false)
	game.yaw=0
	var data:Dictionary=game.pedestrians[0]
	var npc:Node3D=data.node
	var speed:float=data.speed
	npc.visible=true
	npc.position=game.player.position+Vector3.BACK*0.63
	npc.position.y=0.12
	tap()
	assert(encounters.remaining>0 and game.hud.look_id<0)
	for i in 30:
		encounters._physics_process(1.0/60)
	assert(encounters.states.is_empty())
	npc.position.z=game.player.position.z-0.63
	for i in 2:
		tap()
		for frame in 30:
			encounters._physics_process(1.0/60)
			encounters._process(1.0/60)
		assert(encounters.wanted==i+1 and data.speed==0)
		assert(encounters.states[npc].has("rag")==bool(i))
	var s:Dictionary=encounters.states[npc]
	for frame in 100:
		encounters._physics_process(1.0/60)
	for point in s.p:
		assert(point.is_finite() and point.y>0.15)
	assert(s.p[0].y<0.5 and s.p.size()==20)
	for link in s.links:
		assert(absf(s.p[link[0]].distance_to(s.p[link[1]])-link[2])<0.06)
	for frame in 100:
		encounters._physics_process(1.0/60)
	assert(encounters.states.is_empty() and data.speed==speed)
	game.interact()
	assert(game.active)
	npc.position=game.vehicle.position+encounters._forward()
	game.vehicle_speed=8.0
	encounters._physics_process(1.0/60)
	assert(encounters.states[npc].has("rag") and game.vehicle_speed<8)
	print("STREET_ENCOUNTERS_OK joints=20 wanted=",encounters.wanted)
	quit()
