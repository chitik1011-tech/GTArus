extends Control
var game
var move := Vector2.ZERO
var joystick_id := -1
var look_id := -1
var stick_origin := Vector2.ZERO
var stick_pos := Vector2.ZERO
var last_look := Vector2.ZERO
var mouse_look := false
var settings_dialog := ColorRect.new()
var slider:=HSlider.new()
var presets:Array[Button]=[]
var pending_quality:=0
var metrics:=Label.new()
var credits_dialog: AcceptDialog

func _ready() -> void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	settings_dialog.mouse_filter=Control.MOUSE_FILTER_STOP
	credits_dialog=AcceptDialog.new()
	credits_dialog.title="GTArus / Asset credits"
	var sources:=RichTextLabel.new()
	sources.custom_minimum_size=Vector2(560,245)
	sources.scroll_active=true
	sources.text="Urban models • vinish.dev • CC BY 4.0 • Blender edits\nhttps://vinish.dev/free-3d-models/ • https://creativecommons.org/licenses/by/4.0/\n"+FileAccess.get_file_as_string("res://garage/credits.txt")+"\n"+FileAccess.get_file_as_string("res://assets/credits.txt")
	credits_dialog.add_child(sources)
	credits_dialog.min_size=Vector2i(640,320)
	# Keep settings on the HUD canvas. Opening it never creates another Window.
	add_child(settings_dialog)
	settings_dialog.hide()
	settings_dialog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	settings_dialog.color=Color(0.02,0.03,0.05,0.78)
	var center:=CenterContainer.new()
	settings_dialog.add_child(center)
	center.mouse_filter=Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var options:=VBoxContainer.new()
	center.add_child(options)
	options.add_theme_constant_override("separation",12)
	var label:=Label.new()
	label.text="Чувствительность камеры"
	options.add_child(label)
	slider.min_value=0.4
	slider.max_value=2.0
	slider.step=0.1
	slider.value=game.camera_sensitivity
	slider.custom_minimum_size=Vector2(280,40)
	options.add_child(slider)
	var row:=HBoxContainer.new()
	options.add_child(row)
	var group:=ButtonGroup.new()
	for i in game.quality_names.size():
		var button:=Button.new()
		button.text=game.quality_names[i]
		button.toggle_mode=true
		button.button_group=group
		button.custom_minimum_size=Vector2(82,48)
		button.pressed.connect(func(): pending_quality=i)
		row.add_child(button)
		presets.append(button)
	metrics.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	metrics.add_theme_font_size_override("font_size",15)
	metrics.add_theme_color_override("font_color",Color("c2ece7"))
	options.add_child(metrics)
	for apply in [true,false]:
		var button:=Button.new()
		button.text="Применить" if apply else "Отмена"
		button.custom_minimum_size.y=48
		button.pressed.connect(_close_settings.bind(apply))
		options.add_child(button)
	add_child(credits_dialog)

func _metrics_text() -> String:
	var scale_pct:=roundi(get_viewport().scaling_3d_scale*100.0)
	var display:="3D %d%%  ·  %d FPS"%[scale_pct,Engine.get_frames_per_second()]
	# Read resident process memory only on menu open and only where exposed.
	if OS.get_name() in ["Linux","Android"] and FileAccess.file_exists("/proc/self/status"):
		var status:=FileAccess.open("/proc/self/status",FileAccess.READ)
		if status:
			while not status.eof_reached():
				var line:=status.get_line()
				if line.begins_with("VmRSS:"):
					var kb:=line.trim_prefix("VmRSS:").to_int()
					if kb>0:
						display+="  ·  RSS %d МиБ"%roundi(kb/1024.0)
					break
	var ride=game.ride
	if ride.frames>0:
		var p95:float=ride.percentile(95)
		var duration:="%.1f"%p95 if p95>=0 else ">1000"
		display+="\nПоездка  ·  %.1f FPS  ·  P95 %s мс"%[ride.frames*1e6/ride.total,duration]
	return display

func _open_settings() -> void:
	metrics.text=_metrics_text()
	game.handbrake=false
	get_tree().paused=true
	move=Vector2.ZERO
	joystick_id=-1
	look_id=-1
	mouse_look=false
	pending_quality=game.quality
	presets[pending_quality].button_pressed=true
	slider.value=game.camera_sensitivity
	settings_dialog.show()
	print("GTARUS_SETTINGS open ",game.quality)

func _close_settings(apply:bool) -> void:
	menu_finger=-1
	settings_dialog.hide()
	get_tree().paused=false
	if apply:
		game.camera_sensitivity=slider.value
		if pending_quality!=game.quality:
			game.apply_quality(pending_quality)
		else:
			game.save_settings()
	print("GTARUS_SETTINGS close ",game.quality)

func _process(_delta: float) -> void:
	if get_tree().paused:
		return
	game.handbrake=Input.is_physical_key_pressed(KEY_SPACE) or (game.active and move.y>0.5 and game.vehicle_speed>3.0)
	queue_redraw()

func _buttons() -> Array[Vector2]:
	return [Vector2(size.x-56,size.y-65),Vector2(size.x-56,size.y-142),Vector2(size.x-56,60),Vector2(size.x-56,132),Vector2(size.x-56,202)]

func _press(p: Vector2) -> bool:
	var buttons := _buttons()
	if p.distance_to(Vector2(30,77))<20:
		credits_dialog.popup_centered_ratio(0.85)
		return true
	if p.distance_to(buttons[0])<35:
		game.interact()
		return true
	if p.distance_to(buttons[1])<35:
		game.toggle_weather()
		return true
	if p.distance_to(buttons[2])<35:
		game.toggle_night()
		return true
	if p.distance_to(buttons[3])<35:
		game.toggle_view()
		return true
	if p.distance_to(buttons[4])<35:
		_open_settings()
		return true
	return false

var menu_finger:=-1

# Only the modal UI needs mouse emulation. Keep gameplay multi-touch native.
func _menu_touch(event:InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed and menu_finger==-1:
		menu_finger=event.index
	if event.index!=menu_finger:
		return
	var mouse:InputEventMouse
	if event is InputEventScreenTouch:
		var click:=InputEventMouseButton.new()
		click.button_index=MOUSE_BUTTON_LEFT
		click.pressed=event.pressed
		click.canceled=event.canceled
		if not click.pressed:
			menu_finger=-1
		mouse=click
	else:
		var motion:=InputEventMouseMotion.new()
		motion.relative=event.relative
		mouse=motion
	mouse.position=event.position
	mouse.global_position=event.position
	mouse.button_mask=MOUSE_BUTTON_MASK_LEFT if menu_finger!=-1 else 0
	get_viewport().push_input(mouse,true)

func _input(event: InputEvent) -> void:
	if get_tree().paused and not settings_dialog.visible:
		return
	if settings_dialog.visible:
		if event is InputEventScreenTouch or event is InputEventScreenDrag:
			_menu_touch(event)
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("ui_cancel"):
			_close_settings(false)
			get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			if _press(t.position):
				get_viewport().set_input_as_handled()
				return
			if t.position.x<size.x*0.45 and t.position.y>size.y*0.5 and joystick_id==-1:
				joystick_id=t.index
				stick_origin=t.position
				stick_pos=t.position
			elif look_id==-1:
				look_id=t.index
				last_look=t.position
		else:
			if t.index==joystick_id:
				joystick_id=-1
				move=Vector2.ZERO
			if t.index==look_id:
				look_id=-1
	elif event is InputEventScreenDrag:
		var t := event as InputEventScreenDrag
		if t.index==joystick_id:
			move=((t.position-stick_origin)/56.0).limit_length()
			stick_pos=stick_origin+move*56
		elif t.index==look_id:
			game.look_drag(t.relative)
	elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_RIGHT:
		mouse_look=event.pressed
	elif event is InputEventMouseMotion and mouse_look:
		game.look_drag(event.relative)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_E:
			game.interact()
		elif event.keycode==KEY_R:
			game.toggle_weather()
		elif event.keycode==KEY_N:
			game.toggle_night()
		elif event.keycode==KEY_C:
			game.toggle_view()
		elif event.keycode==KEY_Q:
			game.cycle_quality()
		elif event.keycode==KEY_SPACE:
			game.handbrake=true
		elif event.keycode==KEY_I:
			credits_dialog.popup_centered_ratio(0.85)

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		menu_finger=-1
		joystick_id=-1
		look_id=-1
		move=Vector2.ZERO
		mouse_look=false

func _circle(p: Vector2, radius: float) -> void:
	draw_circle(p,radius,Color(0.07,0.10,0.12,0.42))
	draw_arc(p,radius,0,TAU,48,Color(1,1,1,0.30),1.5,true)

func _radar_direction() -> Vector2:
	# World +X is right, +Z is down. Walking forward faces -Z at yaw zero.
	return Vector2(-sin(game.yaw),-cos(game.yaw))

func _minimap() -> void:
	if game==null or game.player==null:
		return
	var position := Vector2(game.vehicle.position.x,game.vehicle.position.z) if game.active else Vector2(game.player.position.x,game.player.position.z)
	var origin := Vector2(size.x-140,94)
	var radius := 63.0
	var scale_m := 0.63
	draw_circle(origin,radius,Color(0.04,0.06,0.08,0.72))
	for r: Array in game.suburbs.near_roads(position):
		if int(r[5])!=1:
			continue
		var a := (Vector2(float(r[0]),float(r[1]))-position)*scale_m
		var b := (Vector2(float(r[2]),float(r[3]))-position)*scale_m
		# Clip each segment to the radar circle, including long motorway spans.
		var dir := (b-a).normalized()
		var closest := a-dir*dir.dot(a)
		var half_chord := (radius-5)*(radius-5)-closest.length_squared()
		if half_chord<=0:
			continue
		var reach := sqrt(half_chord)
		var start := maxf(-reach,a.dot(dir))
		var end := minf(reach,b.dot(dir))
		if end>start:
			var tint := Color("#efb56b") if r[4]>=16 else Color(0.68,0.74,0.78,0.65)
			draw_line(origin+closest+dir*start,origin+closest+dir*end,tint,maxf(1.0,float(r[4])*scale_m*0.55),true)
	draw_string(ThemeDB.fallback_font,origin+Vector2(-90,80),game.suburbs.region.district(position),HORIZONTAL_ALIGNMENT_CENTER,180,14,Color("#e0efe6"))
	for car in game.moving_cars:
		var node: Node3D=car["node"]
		var delta := (Vector2(node.position.x,node.position.z)-position)*scale_m
		if delta.length()<radius-4:
			draw_circle(origin+delta,2.0,Color("#bbc0b6"))
	var direction := _radar_direction()
	draw_colored_polygon(PackedVector2Array([origin+direction*9,origin-direction*5+direction.orthogonal()*5,origin-direction*5-direction.orthogonal()*5]),Color("#f7d893"))
	draw_arc(origin,radius,0,TAU,60,Color(1,1,1,0.32),1.5,true)

func _draw() -> void:
	var c := Color(0.96,0.98,1,0.86)
	var base := stick_origin if joystick_id!=-1 else Vector2(94,size.y-94)
	_circle(base,62)
	draw_circle(stick_pos if joystick_id!=-1 else base,23,Color(0.92,0.96,1,0.28))
	var b := _buttons()
	for point in b:
		_circle(point,29)
	# Car / enter, water droplet, day-night icon.
	var p := b[0]
	draw_rect(Rect2(p-Vector2(13,5),Vector2(26,12)),c,false,2)
	draw_polyline(PackedVector2Array([p+Vector2(-10,-5),p+Vector2(-6,-12),p+Vector2(6,-12),p+Vector2(10,-5)]),c,2,true)
	draw_circle(p+Vector2(-8,8),3,c)
	draw_circle(p+Vector2(8,8),3,c)
	p=b[1]
	draw_polyline(PackedVector2Array([p+Vector2(0,-13),p+Vector2(-9,0),p+Vector2(-8,7),p+Vector2(0,12),p+Vector2(8,7),p+Vector2(9,0),p+Vector2(0,-13)]),c,2,true)
	p=b[2]
	draw_arc(p,10,0,TAU,32,c,2,true)
	for i in range(8):
		var d:=Vector2.from_angle(i*TAU/8)
		draw_line(p+d*14,p+d*19,c,2,true)
	p=b[3]
	draw_rect(Rect2(p-Vector2(13,9),Vector2(26,18)),c,false,2)
	draw_circle(p,5,c,false,2)
	p=b[4]
	for i in range(3):
		draw_line(p+Vector2(-12,-8+i*8),p+Vector2(12,-8+i*8),c,2,true)
		draw_circle(p+Vector2(-5+i*5,-8+i*8),3,c)
	_minimap()
	var font := ThemeDB.fallback_font
	draw_string(font,Vector2(20,31),"NOVOGRAD",HORIZONTAL_ALIGNMENT_LEFT,-1,19,c)
	draw_string(font,Vector2(20,51),"%d FPS  ·  %s" % [Engine.get_frames_per_second(),game.quality_names[game.quality]],HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color(1,1,1,.65))
	draw_circle(Vector2(30,77),11,Color(0,0,0,0.45))
	draw_string(font,Vector2(27,82),"i",HORIZONTAL_ALIGNMENT_LEFT,-1,15,c)
	if game.active:
		draw_string(font,Vector2(size.x/2-40,size.y-25),"%d km/h" % roundi(absf(game.vehicle_speed)*3.6),HORIZONTAL_ALIGNMENT_LEFT,-1,19,c)
