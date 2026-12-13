extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var city=load("res://main.tscn").instantiate()
	root.add_child(city)
	await process_frame
	if city.imported_buildings==0 or city.roads.size()<1000:
		push_error("Incomplete city")
		quit(1)
		return
	var hud=city.hud
	for i in 16:
		var index:=i%4
		var before:int=city.quality
		hud._press(hud._buttons()[4])
		await process_frame
		assert(hud.settings_dialog.visible)
		hud.slider.value=1.4
		hud.presets[index].button_pressed=true
		hud.presets[index].pressed.emit()
		assert(city.quality==before)
		hud._close_settings(false)
		assert(city.quality==before)
		hud._open_settings()
		hud.presets[index].button_pressed=true
		hud.presets[index].pressed.emit()
		hud._close_settings(true)
		for j in 6:
			await process_frame
		assert(city.quality==index and not hud.settings_dialog.visible)
		var rss:="unknown"
		if FileAccess.file_exists("/proc/self/status"):
			var file:=FileAccess.open("/proc/self/status",FileAccess.READ)
			while not file.eof_reached():
				var line:=file.get_line()
				if line.begins_with("VmRSS"):
					rss=line
					break
		print("PRESET_CHECK ",index," ",rss," static=",OS.get_static_memory_usage())
	print("PRESET_STRESS_PASS")
	quit()
