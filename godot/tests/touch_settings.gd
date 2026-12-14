extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func tap(p:Vector2) -> void:
	for down in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.index=2
		event.position=p
		event.pressed=down
		root.push_input(event,true)

func run() -> void:
	var city=load("res://main.tscn").instantiate()
	root.add_child(city)
	var hud=city.hud
	await process_frame
	for index in [0,1,2,3,1]:
		for apply in [false,true]:
			var before:int=city.quality
			tap(hud._buttons()[4])
			await process_frame
			await process_frame
			assert(paused and not city.can_process() and hud.can_process())
			tap(hud._buttons()[0])
			assert(not city.active)
			var slider_rect:Rect2=hud.slider.get_global_rect()
			var old:float=city.camera_sensitivity
			tap(slider_rect.position+slider_rect.size*Vector2(0.75,0.5))
			assert(hud.slider.value>1.4 and city.camera_sensitivity==old)
			tap(hud.presets[index].get_global_rect().get_center())
			assert(hud.pending_quality==index, "Touch preset failed")
			var panel=hud.slider.get_parent()
			tap(panel.get_child(-2 if apply else -1).get_global_rect().get_center())
			assert(not paused and not hud.settings_dialog.visible, "Touch close failed")
			assert(city.camera_sensitivity==(hud.slider.value if apply else old))
			assert(city.quality==(index if apply else before))
			await process_frame
	city.ride.reset()
	city.ride.tick(1000)
	city.ride.tick(21000)
	tap(hud._buttons()[4])
	assert(paused and hud.metrics.text.contains("3D 82%"))
	assert(hud.metrics.text.contains("50.0 FPS") and hud.metrics.text.contains("P95 20.0"))
	hud._close_settings(false)
	city.ride.tick(10000000)
	assert(city.ride.frames==1 and city.ride.slow==0)
	print("TOUCH_SETTINGS_PASS")
	quit()
