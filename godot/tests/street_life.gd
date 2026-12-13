extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func tap(pos:Vector2) -> void:
	for down in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.index=4
		event.position=pos
		event.pressed=down
		root.push_input(event,true)

func run() -> void:
	var city=load("res://main.tscn").instantiate()
	root.add_child(city)
	var life=city.get("life")
	if life==null:
		life=load("res://street_life.gd").new()
		city.add_child(life)
		life.setup(city)
	life.save_path="user://street-test-%s.cfg"%Time.get_ticks_usec()
	await process_frame
	var origin:Vector2=life._origin()
	tap(Vector2(40,140))
	assert(paused and life.page==0 and not city.hud.is_processing_input())
	tap(origin+Vector2(95,130))
	tap(origin+Vector2(95,130))
	assert(life.money==1500 and life.debt==1200)
	tap(origin+Vector2(170,78))
	for i in 7:
		tap(origin+Vector2(80,130+i*46))
	assert(life.money==1070 and life.bag==[22,1,2,1,1,1,1])
	tap(origin+Vector2(320,78))
	tap(origin+Vector2(80,130))
	assert(not paused and life.bag[0]==21 and life.item==0)
	life._animate(1.21)
	assert(life.smoke.emitting and life.ik!=null)
	await process_frame
	for i in range(1,7):
		life._open()
		life.page=2
		life._action(i)
		assert(life.item==i and not paused)
		await process_frame
	life._stop_item()
	life._process(181.0)
	assert(life.ring>0 and life.due==0)
	life._open()
	life._action(2)
	assert(life.item==7 and life.ring==0)
	life._open()
	life._action(1)
	assert(life.debt==1200)
	life.page=3
	life._action(0)
	life.close()
	life.order=2
	city.player.position=Vector3(-8,1,-55)
	life._jobs()
	assert(life.completed==1 and life.money==1250)
	life._open()
	life._action(1)
	assert(life.debt==0 and life.money==50)
	life.close()
	life.mission=1
	for i in 3:
		life.record_trick(100)
	life._jobs()
	assert(life.money==330 and life.mission==2)
	city.player.position=life.valera.position
	life._talk()
	for npc in city.pedestrians:
		life.record_npc(0,npc.node)
		life.record_npc(0,npc.node)
	assert(life.progress==3)
	life._talk()
	assert(life.stage==1 and life.money==580)
	life.save()
	life.money=0
	life._restore()
	assert(life.money==580 and life.bag==[21,0,2,0,0,0,0])
	for i in 2:
		for car in city.parked:
			if car.get_meta("delivery",false):
				city.player.position=car.position+Vector3(0,1,0)
				city.interact()
				assert(city.active and city.vehicle==car)
				life.valera.position=car.position
				life._talk()
				break
	assert(life.stage==2)
	for npc in city.pedestrians:
		life.record_npc(2,npc.node)
	city.player.position=life.valera.position
	life._talk()
	assert(life.stage==3)
	for i in 20:
		city.player.position=Vector3(-8,1,-90+i*9)
		life._jobs()
	city.player.position=life.valera.position
	life._talk()
	assert(life.stage==4 and life.money==1330)
	print("STREET_LIFE_OK")
	quit()
