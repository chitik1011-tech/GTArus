extends SceneTree

var city
var campaign

func _initialize() -> void:
	call_deferred("run")

func tap(p: Vector2) -> void:
	for down in [true,false]:
		var touch := InputEventScreenTouch.new()
		touch.index = 3
		touch.position = p
		touch.pressed = down
		root.push_input(touch,true)

func goto_goal(node: Node3D) -> void:
	var p: Vector2 = campaign._goal()
	node.position = Vector3(p.x,node.position.y,p.y)

func scene() -> void:
	city.active = false
	goto_goal(city.player)
	campaign._open()
	campaign._talk()
	assert(paused and campaign.lens and campaign.lens.current)
	campaign._act("skip")
	assert(not paused and city.camera.current)

func start() -> void:
	city.active = true
	city.ride.reset()
	city.vehicle = city.parked[0]
	city.vehicle_speed = 8
	goto_goal(city.vehicle)
	campaign._tick_route(0.1)
	assert(campaign.checkpoint==0)

func finish() -> void:
	var chapter: int = campaign.chapter
	for gate in campaign.ROUTES[chapter]:
		assert(campaign._goal()==gate)
		goto_goal(city.vehicle)
		campaign._tick_route(0.1)
	assert(campaign.chapter==chapter+1 and campaign.checkpoint==-1)

func run() -> void:
	city = load("res://main.tscn").instantiate()
	root.add_child(city)
	campaign = city.campaign
	var life = city.life
	life.save_path = "user://campaign-test-%s.cfg"%Time.get_ticks_usec()
	life.money = 500
	life.campaign_state = {}
	campaign._restore()
	await process_frame
	await process_frame
	tap(campaign.PIN.get_center())
	assert(paused and not city.hud.is_processing_input())
	await process_frame
	await process_frame
	tap(campaign.actions.talk.get_center())
	assert(campaign.page==campaign.Page.SCENE and campaign.lens.current)
	var before: Vector3 = campaign.lens.position
	campaign._scene_frame(2.0)
	assert(before.distance_to(campaign.lens.position)>0.1)
	tap(city.hud._buttons()[0])
	assert(not city.active and paused)
	for i in 4:
		campaign._act("line")
	assert(not paused and city.camera.current and campaign.chapter==1)
	assert(city.hud.is_processing_input() and city.stunts.buttons[0].visible)
	goto_goal(city.player)
	campaign._process(0.1)
	assert(campaign.chapter==1)
	city.stunts.landed.emit(0,100)
	campaign._process(0.1)
	assert(campaign.chapter==1 and campaign.stunt)
	city.stunts.is_riding = true
	campaign._process(0.1)
	city.stunts.is_riding = false
	assert(campaign.chapter==2 and life.money==1100)
	scene()
	start()
	campaign._tick_route(96)
	assert(campaign.checkpoint==-1 and campaign.chapter==3 and life.money==1100)
	start()
	finish()
	scene()
	start()
	assert(campaign.tail!=null)
	var painted := false
	for part: MeshInstance3D in campaign.tail.find_children("*","MeshInstance3D",true,false):
		for i in part.mesh.get_surface_count():
			var source := part.mesh.surface_get_material(i) as StandardMaterial3D
			var active := part.get_active_material(i) as StandardMaterial3D
			if source.resource_name.begins_with("Traffic_Paint"):
				assert(active!=source and active.albedo_color==Color("101010"))
				assert(source.albedo_color!=active.albedo_color, "Keep ordinary traffic paint intact")
				painted = true
			else:
				assert(active==source, "Only the body paint should change")
	assert(painted, "Chase sedan must have a black body")
	city.vehicle_speed = 0
	for i in 85:
		campaign._tick_route(0.1)
	assert(campaign.checkpoint==-1 and not campaign.tail and campaign.chapter==5)
	start()
	for i in 75:
		city.vehicle.position.x += 2.7
		campaign._tick_route(0.1)
	assert(not campaign.tail and campaign.checkpoint==0)
	finish()
	scene()
	start()
	finish()
	scene()
	assert(campaign.chapter==9 and life.money==7650)
	city.vehicle = null
	city.player.position = city.spawn
	city.vehicle_speed = 0
	campaign._open()
	campaign._act("garage")
	var id: String = campaign.MODELS[0]
	campaign._garage_action("prev")
	campaign._garage_action("next")
	assert(campaign.selected==0)
	life.money = 100
	campaign._garage_action("buy")
	assert(campaign.fleet.is_empty() and life.money==100)
	life.money = 2000
	campaign._garage_action("buy")
	campaign._garage_action("buy")
	assert(campaign.fleet.has(id) and life.money==1550)
	for i in 4:
		campaign._garage_action("tune")
	campaign._garage_action("paint")
	assert(campaign.fleet[id]==[3,0] and life.money==350)
	life.money = 0
	campaign.chapter = 0
	campaign.fleet.clear()
	life._restore()
	campaign._restore()
	assert(life.money==350 and campaign.fleet[id]==[3,0] and campaign.chapter==9)
	campaign._garage_action("deploy")
	assert(not paused)
	var car: Node3D = city.parked.back()
	assert(car.get_meta("tune")==3 and car.get_meta("paint")==campaign.PAINT[0])
	assert(life.money==350)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(life.save_path))
	print("GTARUS_CAMPAIGN_OK scenes=5 chapters=9 chase=lost,escaped garage=buy,tune,paint,save,deploy")
	quit()
